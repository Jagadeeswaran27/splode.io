-- Phase 1 Social / In-App Friends Core
--
-- Adds:
--   1. `public.friendship_status` enum ('pending', 'accepted', 'blocked')
--   2. Immutable 6-char unambiguous alphanumeric `friend_code` on `public.profiles`
--      (alphabet omits 0/O/1/I/L; ~887M combinations; stored without display prefix)
--   3. `public.friendships` table with canonical unique-pair index and strict RLS
--   4. SECURITY DEFINER RPCs for all social reads/mutations (mutual auto-accept,
--      blocking semantics, max 200 friends, max 50 outgoing pending requests)
--
-- Run this manually in the Supabase SQL Editor BEFORE shipping the updated
-- Flutter client (`backend/migrations/**` is excluded from Backend CI).

begin;

-- ============================================================================
-- 1. Enum
-- ============================================================================

do $$
begin
  create type public.friendship_status as enum ('pending', 'accepted', 'blocked');
exception
  when duplicate_object then null;
end;
$$;

-- ============================================================================
-- 2. Immutable 6-char Friend Code on public.profiles
-- ============================================================================

create schema if not exists private;

create or replace function private.generate_friend_code()
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_len constant integer := length(v_alphabet);
  v_code text;
  v_i integer;
  v_attempts integer := 0;
begin
  loop
    v_attempts := v_attempts + 1;
    if v_attempts > 25 then
      raise exception 'could not generate unique friend code';
    end if;

    v_code := '';
    for v_i in 1..6 loop
      v_code := v_code || substr(v_alphabet, floor(random() * v_len)::integer + 1, 1);
    end loop;

    exit when not exists (
      select 1 from public.profiles where friend_code = v_code
    );
  end loop;

  return v_code;
end;
$$;

revoke all on function private.generate_friend_code() from public, anon, authenticated;

alter table public.profiles
  add column if not exists friend_code text;

-- Backfill existing profiles without a friend code.
do $$
declare
  v_row record;
begin
  for v_row in select id from public.profiles where friend_code is null loop
    update public.profiles
       set friend_code = private.generate_friend_code()
     where id = v_row.id;
  end loop;
end;
$$;

alter table public.profiles
  alter column friend_code set not null;

do $$
begin
  alter table public.profiles
    add constraint profiles_friend_code_unique unique (friend_code);
exception
  when duplicate_object then null;
end;
$$;

do $$
begin
  alter table public.profiles
    add constraint profiles_friend_code_format
    check (friend_code ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$');
exception
  when duplicate_object then null;
end;
$$;

create or replace function private.set_profile_friend_code()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.friend_code is null then
    new.friend_code := private.generate_friend_code();
  end if;
  return new;
end;
$$;

revoke all on function private.set_profile_friend_code() from public, anon, authenticated;

drop trigger if exists trg_profiles_set_friend_code on public.profiles;
create trigger trg_profiles_set_friend_code
  before insert on public.profiles
  for each row
  execute function private.set_profile_friend_code();

-- Index for case-insensitive username prefix/lookup queries.
create index if not exists idx_profiles_username_lower
  on public.profiles (lower(username) text_pattern_ops);

-- ============================================================================
-- 3. Friendships Table & Strict RLS
-- ============================================================================

create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles(id) on delete cascade,
  addressee_id uuid not null references public.profiles(id) on delete cascade,
  status public.friendship_status not null default 'pending',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (requester_id <> addressee_id)
);

-- Canonical unordered pair uniqueness prevents duplicate A->B and B->A rows.
create unique index if not exists idx_friendships_unique_pair
  on public.friendships (
    least(requester_id, addressee_id),
    greatest(requester_id, addressee_id)
  );

create index if not exists idx_friendships_requester_status
  on public.friendships (requester_id, status);

create index if not exists idx_friendships_addressee_status
  on public.friendships (addressee_id, status);

alter table public.friendships enable row level security;

-- Hide 'blocked' rows from the blocked user.
drop policy if exists "friendships_select_participant" on public.friendships;
create policy "friendships_select_participant"
  on public.friendships for select
  to authenticated
  using (
    requester_id = (select auth.uid())
    or (
      addressee_id = (select auth.uid())
      and status <> 'blocked'::public.friendship_status
    )
  );

-- All writes go through SECURITY DEFINER RPCs below.
revoke insert, update, delete on public.friendships from public, anon, authenticated;

-- ============================================================================
-- 4. Social RPCs
-- ============================================================================

-- 4a. Single round-trip overview snapshot for the signed-in user.
create or replace function public.get_social_snapshot()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_my_code text;
  v_friends jsonb;
  v_incoming jsonb;
  v_outgoing jsonb;
  v_blocked jsonb;
begin
  v_uid := (select auth.uid());
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  select p.friend_code into v_my_code
  from public.profiles p
  where p.id = v_uid;

  select coalesce(jsonb_agg(row_json order by lower(row_json->>'username')), '[]'::jsonb)
    into v_friends
  from (
    select jsonb_build_object(
      'friendship_id', f.id,
      'user_id', p.id,
      'username', p.username,
      'avatar_url', p.avatar_url,
      'blast_points', p.blast_points,
      'total_wins', p.total_wins,
      'total_losses', p.total_losses,
      'is_guest', p.is_guest,
      'since', f.updated_at
    ) as row_json
    from public.friendships f
    join public.profiles p
      on p.id = case when f.requester_id = v_uid then f.addressee_id else f.requester_id end
    where f.status = 'accepted'::public.friendship_status
      and (f.requester_id = v_uid or f.addressee_id = v_uid)
  ) sub;

  select coalesce(jsonb_agg(row_json order by created_ts desc), '[]'::jsonb)
    into v_incoming
  from (
    select f.created_at as created_ts,
      jsonb_build_object(
        'friendship_id', f.id,
        'user_id', p.id,
        'username', p.username,
        'avatar_url', p.avatar_url,
        'blast_points', p.blast_points,
        'is_guest', p.is_guest,
        'created_at', f.created_at
      ) as row_json
    from public.friendships f
    join public.profiles p on p.id = f.requester_id
    where f.addressee_id = v_uid
      and f.status = 'pending'::public.friendship_status
  ) sub;

  select coalesce(jsonb_agg(row_json order by created_ts desc), '[]'::jsonb)
    into v_outgoing
  from (
    select f.created_at as created_ts,
      jsonb_build_object(
        'friendship_id', f.id,
        'user_id', p.id,
        'username', p.username,
        'avatar_url', p.avatar_url,
        'blast_points', p.blast_points,
        'is_guest', p.is_guest,
        'created_at', f.created_at
      ) as row_json
    from public.friendships f
    join public.profiles p on p.id = f.addressee_id
    where f.requester_id = v_uid
      and f.status = 'pending'::public.friendship_status
  ) sub;

  select coalesce(jsonb_agg(row_json order by blocked_ts desc), '[]'::jsonb)
    into v_blocked
  from (
    select f.updated_at as blocked_ts,
      jsonb_build_object(
        'user_id', p.id,
        'username', p.username,
        'avatar_url', p.avatar_url,
        'blocked_at', f.updated_at
      ) as row_json
    from public.friendships f
    join public.profiles p on p.id = f.addressee_id
    where f.requester_id = v_uid
      and f.status = 'blocked'::public.friendship_status
  ) sub;

  return jsonb_build_object(
    'my_friend_code', coalesce(v_my_code, ''),
    'friends', v_friends,
    'incoming_requests', v_incoming,
    'outgoing_requests', v_outgoing,
    'blocked_users', v_blocked
  );
end;
$$;

revoke all on function public.get_social_snapshot() from public, anon;
grant execute on function public.get_social_snapshot() to authenticated;

-- 4b. Search by exact 6-char friend code (optionally prefixed with SPL-) or username.
create or replace function public.search_players(p_query text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_trimmed text;
  v_code text;
  v_like_pattern text;
  v_results jsonb;
begin
  v_uid := (select auth.uid());
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  v_trimmed := trim(coalesce(p_query, ''));
  if length(v_trimmed) < 2 then
    return '[]'::jsonb;
  end if;

  -- Strip optional display prefix ('SPL-') and separators for friend code lookup.
  v_code := upper(replace(replace(v_trimmed, '-', ''), ' ', ''));
  if left(v_code, 3) = 'SPL' and length(v_code) = 9 then
    v_code := substr(v_code, 4, 6);
  end if;

  v_like_pattern := '%' || replace(
    replace(replace(lower(v_trimmed), '\', '\\'), '%', '\%'),
    '_',
    '\_'
  ) || '%';

  select coalesce(jsonb_agg(row_json order by sort_rank, lower(row_json->>'username')), '[]'::jsonb)
    into v_results
  from (
    select
      case
        when p.friend_code = v_code then 0
        when lower(p.username) = lower(v_trimmed) then 1
        when lower(p.username) like lower(v_trimmed) || '%' then 2
        else 3
      end as sort_rank,
      jsonb_build_object(
        'user_id', p.id,
        'username', p.username,
        'avatar_url', p.avatar_url,
        'blast_points', p.blast_points,
        'is_guest', p.is_guest,
        'friendship_id', f.id,
        'relation', case
          when f.id is null then 'none'
          when f.status = 'accepted'::public.friendship_status then 'friends'
          when f.status = 'pending'::public.friendship_status and f.requester_id = v_uid then 'outgoing_pending'
          when f.status = 'pending'::public.friendship_status and f.addressee_id = v_uid then 'incoming_pending'
          else 'none'
        end
      ) as row_json
    from public.profiles p
    left join public.friendships f
      on least(f.requester_id, f.addressee_id) = least(v_uid, p.id)
     and greatest(f.requester_id, f.addressee_id) = greatest(v_uid, p.id)
    where p.id <> v_uid
      and (f.status is null or f.status <> 'blocked'::public.friendship_status)
      and (
        (length(v_code) = 6 and p.friend_code = v_code)
        or lower(p.username) like v_like_pattern escape '\'
      )
    limit 20
  ) sub;

  return v_results;
end;
$$;

revoke all on function public.search_players(text) from public, anon;
grant execute on function public.search_players(text) to authenticated;

-- 4c. Send a friend request (auto-accepts mutual pending requests; enforces caps).
create or replace function public.send_friend_request(p_target_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_existing public.friendships%rowtype;
  v_my_friends integer;
  v_target_friends integer;
  v_my_outgoing integer;
  v_max_friends constant integer := 200;
  v_max_outgoing constant integer := 50;
begin
  v_uid := (select auth.uid());
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  if p_target_id is null or p_target_id = v_uid then
    raise exception 'Cannot send a friend request to yourself';
  end if;

  if not exists (select 1 from public.profiles where id = p_target_id) then
    raise exception 'Player not found';
  end if;

  select * into v_existing
  from public.friendships
  where least(requester_id, addressee_id) = least(v_uid, p_target_id)
    and greatest(requester_id, addressee_id) = greatest(v_uid, p_target_id)
  for update;

  if found then
    if v_existing.status = 'blocked'::public.friendship_status then
      raise exception 'Unable to send friend request to this player';
    end if;

    if v_existing.status = 'accepted'::public.friendship_status then
      return 'accepted';
    end if;

    if v_existing.requester_id = v_uid then
      return 'pending';
    end if;

    -- Mutual pending request: auto-accept both sides if under friend caps.
    select count(*) into v_my_friends
    from public.friendships
    where status = 'accepted'::public.friendship_status
      and (requester_id = v_uid or addressee_id = v_uid);

    if v_my_friends >= v_max_friends then
      raise exception 'Friend limit reached (max %)', v_max_friends;
    end if;

    select count(*) into v_target_friends
    from public.friendships
    where status = 'accepted'::public.friendship_status
      and (requester_id = p_target_id or addressee_id = p_target_id);

    if v_target_friends >= v_max_friends then
      raise exception 'This player has reached their friend limit';
    end if;

    update public.friendships
       set status = 'accepted'::public.friendship_status,
           updated_at = now()
     where id = v_existing.id;

    return 'accepted';
  end if;

  select count(*) into v_my_friends
  from public.friendships
  where status = 'accepted'::public.friendship_status
    and (requester_id = v_uid or addressee_id = v_uid);

  if v_my_friends >= v_max_friends then
    raise exception 'Friend limit reached (max %)', v_max_friends;
  end if;

  select count(*) into v_my_outgoing
  from public.friendships
  where status = 'pending'::public.friendship_status
    and requester_id = v_uid;

  if v_my_outgoing >= v_max_outgoing then
    raise exception 'Too many pending requests (max %)', v_max_outgoing;
  end if;

  insert into public.friendships (requester_id, addressee_id, status)
  values (v_uid, p_target_id, 'pending'::public.friendship_status);

  return 'pending';
end;
$$;

revoke all on function public.send_friend_request(uuid) from public, anon;
grant execute on function public.send_friend_request(uuid) to authenticated;

-- 4d. Accept or decline an incoming pending request.
create or replace function public.respond_friend_request(
  p_friendship_id uuid,
  p_accept boolean
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_row public.friendships%rowtype;
  v_my_friends integer;
  v_other_friends integer;
  v_max_friends constant integer := 200;
begin
  v_uid := (select auth.uid());
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  select * into v_row
  from public.friendships
  where id = p_friendship_id
  for update;

  if not found or v_row.addressee_id <> v_uid
     or v_row.status <> 'pending'::public.friendship_status then
    raise exception 'Friend request not found';
  end if;

  if not coalesce(p_accept, false) then
    delete from public.friendships where id = v_row.id;
    return 'declined';
  end if;

  select count(*) into v_my_friends
  from public.friendships
  where status = 'accepted'::public.friendship_status
    and (requester_id = v_uid or addressee_id = v_uid);

  if v_my_friends >= v_max_friends then
    raise exception 'Friend limit reached (max %)', v_max_friends;
  end if;

  select count(*) into v_other_friends
  from public.friendships
  where status = 'accepted'::public.friendship_status
    and (requester_id = v_row.requester_id or addressee_id = v_row.requester_id);

  if v_other_friends >= v_max_friends then
    raise exception 'This player has reached their friend limit';
  end if;

  update public.friendships
     set status = 'accepted'::public.friendship_status,
         updated_at = now()
   where id = v_row.id;

  return 'accepted';
end;
$$;

revoke all on function public.respond_friend_request(uuid, boolean) from public, anon;
grant execute on function public.respond_friend_request(uuid, boolean) to authenticated;

-- 4e. Cancel an outgoing pending request.
create or replace function public.cancel_friend_request(p_friendship_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
begin
  v_uid := (select auth.uid());
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  delete from public.friendships
  where id = p_friendship_id
    and requester_id = v_uid
    and status = 'pending'::public.friendship_status;
end;
$$;

revoke all on function public.cancel_friend_request(uuid) from public, anon;
grant execute on function public.cancel_friend_request(uuid) to authenticated;

-- 4f. Remove an accepted friend.
create or replace function public.remove_friend(p_friend_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
begin
  v_uid := (select auth.uid());
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  delete from public.friendships
  where least(requester_id, addressee_id) = least(v_uid, p_friend_id)
    and greatest(requester_id, addressee_id) = greatest(v_uid, p_friend_id)
    and status = 'accepted'::public.friendship_status;
end;
$$;

revoke all on function public.remove_friend(uuid) from public, anon;
grant execute on function public.remove_friend(uuid) to authenticated;

-- 4g. Block a player (removes existing friendship/pending request; hides blocker).
create or replace function public.block_user(p_target_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_existing public.friendships%rowtype;
begin
  v_uid := (select auth.uid());
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  if p_target_id is null or p_target_id = v_uid then
    raise exception 'Cannot block yourself';
  end if;

  if not exists (select 1 from public.profiles where id = p_target_id) then
    raise exception 'Player not found';
  end if;

  select * into v_existing
  from public.friendships
  where least(requester_id, addressee_id) = least(v_uid, p_target_id)
    and greatest(requester_id, addressee_id) = greatest(v_uid, p_target_id)
  for update;

  if found then
    -- Do not overwrite an existing block created by the other player.
    if v_existing.status = 'blocked'::public.friendship_status
       and v_existing.requester_id <> v_uid then
      return;
    end if;

    delete from public.friendships where id = v_existing.id;
  end if;

  insert into public.friendships (requester_id, addressee_id, status)
  values (v_uid, p_target_id, 'blocked'::public.friendship_status);
end;
$$;

revoke all on function public.block_user(uuid) from public, anon;
grant execute on function public.block_user(uuid) to authenticated;

-- 4h. Unblock a previously blocked player (does not auto-re-friend).
create or replace function public.unblock_user(p_target_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
begin
  v_uid := (select auth.uid());
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  delete from public.friendships
  where requester_id = v_uid
    and addressee_id = p_target_id
    and status = 'blocked'::public.friendship_status;
end;
$$;

revoke all on function public.unblock_user(uuid) from public, anon;
grant execute on function public.unblock_user(uuid) to authenticated;

commit;
