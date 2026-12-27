-- Enable Supabase Realtime Postgres Changes on `public.friendships`.
--
-- Keeps `REPLICA IDENTITY DEFAULT` (primary key only on DELETE payloads) so
-- other users' IDs are never exposed on deletes; the Flutter client matches
-- deleted `id` values against its already-loaded snapshot and filters
-- INSERT/UPDATE events by `addressee_id` / `requester_id`.
--
-- Run this manually in the Supabase SQL Editor (`backend/migrations/**` is
-- excluded from Backend CI).

begin;

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'friendships'
  ) then
    alter publication supabase_realtime add table public.friendships;
  end if;
end;
$$;

commit;
