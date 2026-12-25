-- Fix infinite recursion (42P17) in `match_players` RLS policies.
--
-- In 001_multiplayer.sql, `match_players_select_participant` queried
-- `public.match_players` inside a policy on `public.match_players`, which
-- causes Postgres to raise:
--   42P17: infinite recursion detected in policy for relation "match_players"
-- for reads against `matches`, `match_players`, and `match_moves`.
--
-- Moving the participant lookup into a SECURITY DEFINER helper in a non-exposed
-- `private` schema safely breaks the recursion while preserving strict
-- participant-only access scoped to `auth.uid()`.

create schema if not exists private;

create or replace function private.is_match_participant(p_match_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.match_players mp
    where mp.match_id = p_match_id
      and mp.user_id = (select auth.uid())
  );
$$;

revoke all on function private.is_match_participant(uuid) from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.is_match_participant(uuid) to authenticated;

drop policy if exists "matches_select_participant" on public.matches;
create policy "matches_select_participant"
  on public.matches for select
  to authenticated
  using (private.is_match_participant(matches.id));

drop policy if exists "match_players_select_participant" on public.match_players;
create policy "match_players_select_participant"
  on public.match_players for select
  to authenticated
  using (private.is_match_participant(match_players.match_id));

drop policy if exists "match_moves_select_participant" on public.match_moves;
create policy "match_moves_select_participant"
  on public.match_moves for select
  to authenticated
  using (private.is_match_participant(match_moves.match_id));

-- Supports fast paginated history queries (`where status in ('finished', 'abandoned') order by ended_at desc`).
create index if not exists idx_matches_completed_ended_at
  on public.matches (ended_at desc)
  where status in ('finished', 'abandoned');
