-- Issue #48: Add last_seen_at for accepted friends.
--
-- Adds:
--   1. Nullable `last_seen_at timestamptz` column on `public.profiles`
--      (written exclusively by the Go backend on WebSocket disconnect).
--   2. Updates `public.get_social_snapshot()` to expose `last_seen_at`
--      only for accepted friends (never strangers, requests, or blocked users).

begin;

alter table public.profiles
  add column if not exists last_seen_at timestamptz;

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
      'since', f.updated_at,
      'last_seen_at', p.last_seen_at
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

commit;
