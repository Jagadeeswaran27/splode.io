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
  add column if not exists host_id uuid references public.profiles(id) on delete set null;

create index if not exists idx_matches_room_code
  on public.matches (room_code)
  where room_code is not null;

commit;
