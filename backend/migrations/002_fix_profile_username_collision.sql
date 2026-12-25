-- Splode.io: Handle duplicate usernames during new user profile creation
-- Fixes HTTP 500 ("Database error saving new user") when OAuth signups share
-- a Google display name with an existing row in public.profiles.

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  google_name text;
  base_username text;
  final_username text;
begin
  google_name := nullif(trim(new.raw_user_meta_data->>'full_name'), '');
  base_username := coalesce(google_name, 'Guest_' || substr(new.id::text, 1, 5));
  final_username := base_username;

  if exists (select 1 from public.profiles where username = final_username) then
    final_username := base_username || '_' || substr(new.id::text, 1, 4);
  end if;

  begin
    insert into public.profiles (id, username, avatar_url, is_guest)
    values (
      new.id,
      final_username,
      new.raw_user_meta_data->>'avatar_url',
      google_name is null
    )
    on conflict (id) do nothing;
  exception
    when unique_violation then
      insert into public.profiles (id, username, avatar_url, is_guest)
      values (
        new.id,
        base_username || '_' || substr(new.id::text, 1, 6),
        new.raw_user_meta_data->>'avatar_url',
        google_name is null
      )
      on conflict (id) do nothing;
  end;

  return new;
end;
$$;
