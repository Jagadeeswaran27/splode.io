-- Splode.io: Sync public.profiles when a Guest (anonymous) user links Google
--
-- Prerequisites in Supabase Dashboard:
--   Authentication -> Sign In / Providers -> Enable "Allow anonymous sign-ins"
--   Authentication -> Sign In / Providers -> Enable "Allow manual linking"
--   (Google provider configured with Web Client ID)
--
-- Behavior:
--   When `supabase.auth.linkIdentityWithIdToken(provider: OAuthProvider.google)`
--   upgrades an anonymous user in place (`is_anonymous: true -> false`),
--   `handle_new_user()` does NOT re-run because it is an INSERT trigger.
--   This AFTER UPDATE trigger keeps the same UUID and atomically:
--     1. Sets `public.profiles.is_guest = false`
--     2. Replaces `Guest_xxxxx` username with the Google display name
--        (appending a short UUID suffix on collision, matching migration 002)
--     3. Populates `avatar_url` from Google metadata if currently empty

begin;

create or replace function public.handle_guest_account_linked()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_identity_data jsonb;
  v_google_name text;
  v_google_avatar text;
  v_final_username text;
begin
  -- Prefer user metadata, falling back to the linked Google identity row.
  select i.identity_data
    into v_identity_data
    from auth.identities i
   where i.user_id = new.id
     and i.provider = 'google'
   order by i.created_at desc
   limit 1;

  v_google_name := coalesce(
    nullif(trim(new.raw_user_meta_data->>'full_name'), ''),
    nullif(trim(new.raw_user_meta_data->>'name'), ''),
    nullif(trim(v_identity_data->>'full_name'), ''),
    nullif(trim(v_identity_data->>'name'), '')
  );

  v_google_avatar := coalesce(
    nullif(trim(new.raw_user_meta_data->>'avatar_url'), ''),
    nullif(trim(new.raw_user_meta_data->>'picture'), ''),
    nullif(trim(v_identity_data->>'avatar_url'), ''),
    nullif(trim(v_identity_data->>'picture'), '')
  );

  if v_google_name is not null then
    v_final_username := v_google_name;
    if exists (
      select 1
        from public.profiles p
       where p.username = v_final_username
         and p.id <> new.id
    ) then
      v_final_username := v_google_name || '_' || substr(new.id::text, 1, 4);
    end if;
  end if;

  begin
    update public.profiles p
       set is_guest = false,
           username = coalesce(v_final_username, p.username),
           avatar_url = coalesce(nullif(trim(p.avatar_url), ''), v_google_avatar)
     where p.id = new.id;
  exception
    when unique_violation then
      update public.profiles p
         set is_guest = false,
             username = coalesce(
               v_google_name || '_' || substr(new.id::text, 1, 6),
               p.username
             ),
             avatar_url = coalesce(nullif(trim(p.avatar_url), ''), v_google_avatar)
       where p.id = new.id;
  end;

  return new;
end;
$$;

revoke execute on function public.handle_guest_account_linked()
  from public, anon, authenticated;

drop trigger if exists on_auth_user_linked on auth.users;

create trigger on_auth_user_linked
  after update of is_anonymous on auth.users
  for each row
  when (old.is_anonymous is true and new.is_anonymous is false)
  execute function public.handle_guest_account_linked();

commit;
