-- Splode.io Online Multiplayer Schema (Phase 1)
-- Compatible with existing `public.profiles` and `public.bot_match_history`.
--
-- Notes:
--   - Hot live game state stays in Go server memory; Postgres stores match
--     milestones (start, finish, optional move log for replay).
--   - All writes from the Go backend use the server-only secret key
--     (sb_secret_...), while end-user reads are scoped by RLS.

-- ============================================================================
-- 1. Tables
-- ============================================================================

create table if not exists public.matches (
  id uuid primary key default gen_random_uuid(),
  mode text not null check (mode in ('ranked', 'casual')),
  rows smallint not null check (rows in (6, 9, 12)),
  cols smallint not null check (cols in (4, 6, 8)),
  turn_seconds smallint not null check (turn_seconds between 5 and 300),
  status text not null default 'in_progress'
    check (status in ('in_progress', 'finished', 'abandoned')),
  winner_id uuid references public.profiles(id) on delete set null,
  end_reason text
    check (end_reason is null or end_reason in ('elimination', 'resign', 'timeout', 'abandon', 'draw')),
  turn_count integer not null default 0 check (turn_count >= 0),
  started_at timestamptz not null default now(),
  ended_at timestamptz
);

create index if not exists idx_matches_status_started_at
  on public.matches (status, started_at desc);

create table if not exists public.match_players (
  match_id uuid not null references public.matches(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  seat_index smallint not null check (seat_index >= 0),
  color text not null,
  rating_before integer not null,
  rating_after integer,
  rating_delta integer,
  result text check (result is null or result in ('win', 'loss', 'draw')),
  primary key (match_id, user_id),
  unique (match_id, seat_index)
);

create index if not exists idx_match_players_user_id
  on public.match_players (user_id, match_id);

create table if not exists public.match_moves (
  match_id uuid not null references public.matches(id) on delete cascade,
  turn_number integer not null check (turn_number > 0),
  user_id uuid not null references public.profiles(id) on delete cascade,
  row smallint not null check (row >= 0),
  col smallint not null check (col >= 0),
  caused_explosion boolean not null default false,
  played_at timestamptz not null default now(),
  primary key (match_id, turn_number)
);

-- ============================================================================
-- 2. Row Level Security (RLS)
-- ============================================================================

alter table public.matches enable row level security;
alter table public.match_players enable row level security;
alter table public.match_moves enable row level security;

-- Authenticated players can only view matches they participated in.
create policy "matches_select_participant"
  on public.matches for select
  to authenticated
  using (
    exists (
      select 1
      from public.match_players mp
      where mp.match_id = matches.id
        and mp.user_id = (select auth.uid())
    )
  );

-- Authenticated players can view player rows for matches they participated in.
create policy "match_players_select_participant"
  on public.match_players for select
  to authenticated
  using (
    exists (
      select 1
      from public.match_players mine
      where mine.match_id = match_players.match_id
        and mine.user_id = (select auth.uid())
    )
  );

-- Authenticated players can view move logs for matches they participated in.
create policy "match_moves_select_participant"
  on public.match_moves for select
  to authenticated
  using (
    exists (
      select 1
      from public.match_players mp
      where mp.match_id = match_moves.match_id
        and mp.user_id = (select auth.uid())
    )
  );

-- ============================================================================
-- 3. Atomic Match Finish RPC (called strictly by Go backend with secret key)
-- ============================================================================

create or replace function public.record_match_result(
  p_match_id uuid,
  p_winner_id uuid,
  p_end_reason text,
  p_turn_count integer,
  p_players jsonb,
  p_moves jsonb default '[]'::jsonb
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_mode text;
  v_player jsonb;
  v_move jsonb;
  v_user_id uuid;
  v_rating_delta integer;
  v_result text;
  v_new_bp integer;
begin
  select m.mode
    into v_mode
    from public.matches m
   where m.id = p_match_id
     and m.status = 'in_progress'
   for update;

  if not found then
    raise exception 'match % not found or already finalized', p_match_id;
  end if;

  update public.matches
     set status = case when p_end_reason = 'abandon' then 'abandoned' else 'finished' end,
         winner_id = p_winner_id,
         end_reason = p_end_reason,
         turn_count = p_turn_count,
         ended_at = now()
   where id = p_match_id;

  for v_player in select * from jsonb_array_elements(p_players)
  loop
    v_user_id := (v_player->>'user_id')::uuid;
    v_rating_delta := coalesce((v_player->>'rating_delta')::integer, 0);
    v_result := v_player->>'result';

    if v_mode = 'ranked' then
      update public.profiles
         set blast_points = greatest(0, least(99999, blast_points + v_rating_delta)),
             total_wins = total_wins + case when v_result = 'win' then 1 else 0 end,
             total_losses = total_losses + case when v_result = 'loss' then 1 else 0 end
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

-- Restrict RPC execution from public/anon/authenticated roles so only the
-- server-side secret key (service_role) can finalize matches.
revoke execute on function public.record_match_result(uuid, uuid, text, integer, jsonb, jsonb)
  from public, anon, authenticated;
grant execute on function public.record_match_result(uuid, uuid, text, integer, jsonb, jsonb)
  to service_role;
