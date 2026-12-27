-- Custom Room Mode metadata (always unranked / mode = 'casual').
--
-- Notes:
--   - Keeps public.match_mode as ('ranked', 'casual') so record_match_result()
--     strictly never mutates blast_points, total_wins, or total_losses for
--     custom rooms.
--   - Run manually in the Supabase SQL Editor (backend/migrations/** is
--     excluded from Backend CI).

begin;

alter table public.matches
  add column if not exists room_code text
    check (room_code is null or room_code ~ '^[0-9]{5}$'),
  add column if not exists host_id uuid references public.profiles(id) on delete set null,
  add column if not exists eliminations jsonb not null default '[]'::jsonb
    check (jsonb_typeof(eliminations) = 'array');

create index if not exists idx_matches_room_code
  on public.matches (room_code)
  where room_code is not null;

-- Replace 6-arg overload cleanly so PostgREST has no ambiguous resolution.
drop function if exists public.record_match_result(uuid, uuid, text, integer, jsonb, jsonb);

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

  for v_move in select * from jsonb_array_elements(coalesce(p_moves, '[]'::jsonb))
  loop
    insert into public.match_moves (
      match_id,
      turn_number,
      user_id,
      row,
      col,
      caused_explosion,
      played_at
    )
    values (
      p_match_id,
      (v_move->>'turn_number')::integer,
      (v_move->>'user_id')::uuid,
      (v_move->>'row')::smallint,
      (v_move->>'col')::smallint,
      coalesce((v_move->>'caused_explosion')::boolean, false),
      coalesce((v_move->>'played_at')::timestamptz, now())
    )
    on conflict (match_id, turn_number) do nothing;
  end loop;
end;
$$;

revoke execute on function public.record_match_result(uuid, uuid, text, integer, jsonb, jsonb, jsonb)
  from public, anon, authenticated;
grant execute on function public.record_match_result(uuid, uuid, text, integer, jsonb, jsonb, jsonb)
  to service_role;

commit;
