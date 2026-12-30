-- Issue #41 (follow-up): Anonymize deleted users inside `public.matches.eliminations`.
--
-- Rewrites matching `user_id` entries inside `matches.eliminations` from the
-- deleted UUID to `'deleted-seat-<seat_index>'` right before `ON DELETE SET NULL`
-- clears `match_players.user_id`. This removes the last dangling UUID and keeps
-- 3-4 player custom room replays aligned with `OnlineHistoryPlayer.userId`.
--
-- Run this manually in the Supabase SQL Editor after 016_account_deletion.sql.

begin;

create schema if not exists private;

create or replace function private.anonymize_match_eliminations()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.matches m
     set eliminations = (
       select coalesce(
         jsonb_agg(
           case
             when t.elem->>'user_id' = old.id::text then
               jsonb_set(
                 t.elem,
                 '{user_id}',
                 to_jsonb('deleted-seat-' || mp.seat_index::text)
               )
             else t.elem
           end
           order by t.ord
         ),
         '[]'::jsonb
       )
       from jsonb_array_elements(m.eliminations) with ordinality as t(elem, ord)
     )
    from public.match_players mp
   where mp.match_id = m.id
     and mp.user_id = old.id
     and jsonb_typeof(m.eliminations) = 'array'
     and exists (
       select 1
         from jsonb_array_elements(m.eliminations) as elem
        where elem->>'user_id' = old.id::text
     );

  return old;
end;
$$;

revoke all on function private.anonymize_match_eliminations() from public, anon, authenticated;

drop trigger if exists trg_anonymize_match_eliminations on public.profiles;
create trigger trg_anonymize_match_eliminations
  before delete on public.profiles
  for each row
  execute function private.anonymize_match_eliminations();

commit;
