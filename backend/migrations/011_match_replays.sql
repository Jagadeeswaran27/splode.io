-- Hybrid Replay Storage (Phase 1: additive, zero-downtime)
--
-- Creates `public.match_replays` storing all online match moves as a single
-- compact JSONB tuple array (`[[seat_index, row, col], ...]`), backfills
-- existing data from `public.match_moves`, and updates
-- `public.record_match_result` (same 7-arg signature) to write 1 row per match
-- into `public.match_replays` while leaving `public.match_moves` untouched for
-- rollback safety.
--
-- Run manually in the Supabase SQL Editor (backend/migrations/** is excluded
-- from Backend CI).

begin;

-- 1. Narrow immutable replay table (separate from `matches` so archive lists stay hot).
create table if not exists public.match_replays (
  match_id uuid primary key references public.matches(id) on delete cascade,
  schema_version smallint not null default 1 check (schema_version >= 1),
  moves jsonb not null default '[]'::jsonb
    check (jsonb_typeof(moves) = 'array')
);

alter table public.match_replays enable row level security;

drop policy if exists "match_replays_select_participant" on public.match_replays;
create policy "match_replays_select_participant"
  on public.match_replays for select
  to authenticated
  using (private.is_match_participant(match_replays.match_id));

-- 2. Backfill existing matches from `public.match_moves` as compact tuples.
insert into public.match_replays (match_id, schema_version, moves)
select
  mm.match_id,
  1,
  coalesce(
    jsonb_agg(
      jsonb_build_array(mp.seat_index, mm.row, mm.col)
      order by mm.turn_number asc
    ),
    '[]'::jsonb
  )
from public.match_moves mm
join public.match_players mp
  on mp.match_id = mm.match_id
 and mp.user_id = mm.user_id
group by mm.match_id
on conflict (match_id) do nothing;

-- 3. Update atomic finalizer (keeps exact 7-arg signature for zero-downtime rollout).
--    Accepts BOTH compact `[seat_index, row, col]` tuples and legacy move objects
--    (`{"user_id", "row", "col", ...}`) during the Go backend transition.
create or replace function public.record_match_result(
  p_match_id uuid,
  p_winner_id uuid,
  p_end_reason text,
  p_turn_count integer,
  p_players jsonb,
  p_moves jsonb default '[]'::jsonb,
  p_eliminations jsonb default '[]'::jsonb
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_mode public.match_mode;
  v_player jsonb;
  v_move jsonb;
  v_user_id uuid;
  v_rating_delta integer;
  v_result public.match_result;
  v_new_bp integer;
  v_safe_eliminations jsonb := '[]'::jsonb;
  v_replay_moves jsonb := '[]'::jsonb;
  v_seat smallint;
begin
  select m.mode
    into v_mode
    from public.matches m
   where m.id = p_match_id
     and m.status = 'in_progress'::public.match_status
   for update;

  if not found then
    raise exception 'match % not found or already finalized', p_match_id;
  end if;

  if p_eliminations is not null and jsonb_typeof(p_eliminations) = 'array' then
    v_safe_eliminations := p_eliminations;
  end if;

  update public.matches
     set status = case
                    when p_end_reason = 'abandon' then 'abandoned'::public.match_status
                    else 'finished'::public.match_status
                  end,
         winner_id = p_winner_id,
         end_reason = p_end_reason::public.match_end_reason,
         turn_count = p_turn_count,
         eliminations = v_safe_eliminations,
         ended_at = now()
   where id = p_match_id;

  for v_player in select * from jsonb_array_elements(p_players)
  loop
    v_user_id := (v_player->>'user_id')::uuid;
    v_rating_delta := coalesce((v_player->>'rating_delta')::integer, 0);
    v_result := (v_player->>'result')::public.match_result;

    if v_mode = 'ranked'::public.match_mode then
      update public.profiles
         set blast_points = greatest(0, least(99999, blast_points + v_rating_delta)),
             total_wins = total_wins + case when v_result = 'win'::public.match_result then 1 else 0 end,
             total_losses = total_losses + case when v_result = 'loss'::public.match_result then 1 else 0 end
       where id = v_user_id
       returning blast_points into v_new_bp;
    else
      select p.blast_points
        into v_new_bp
        from public.profiles p
       where p.id = v_user_id;
      v_rating_delta := 0;
    end if;

    update public.match_players
       set rating_after = v_new_bp,
           rating_delta = v_rating_delta,
           result = v_result
     where match_id = p_match_id
       and user_id = v_user_id;
  end loop;

  -- Normalize incoming moves into compact `[[seat_index, row, col], ...]` tuples.
  if p_moves is not null and jsonb_typeof(p_moves) = 'array' then
    for v_move in select * from jsonb_array_elements(p_moves)
    loop
      if jsonb_typeof(v_move) = 'array' and jsonb_array_length(v_move) >= 3 then
        v_replay_moves := v_replay_moves || jsonb_build_array(
          jsonb_build_array(
            (v_move->>0)::smallint,
            (v_move->>1)::smallint,
            (v_move->>2)::smallint
          )
        );
      elsif jsonb_typeof(v_move) = 'object' then
        select mp.seat_index
          into v_seat
          from public.match_players mp
         where mp.match_id = p_match_id
           and mp.user_id = (v_move->>'user_id')::uuid;

        if v_seat is not null then
          v_replay_moves := v_replay_moves || jsonb_build_array(
            jsonb_build_array(
              v_seat,
              (v_move->>'row')::smallint,
              (v_move->>'col')::smallint
            )
          );
        end if;
      end if;
    end loop;
  end if;

  insert into public.match_replays (match_id, schema_version, moves)
  values (p_match_id, 1, v_replay_moves)
  on conflict (match_id) do update
    set moves = excluded.moves,
        schema_version = excluded.schema_version;
end;
$$;

revoke execute on function public.record_match_result(uuid, uuid, text, integer, jsonb, jsonb, jsonb)
  from public, anon, authenticated;
grant execute on function public.record_match_result(uuid, uuid, text, integer, jsonb, jsonb, jsonb)
  to service_role;

commit;
