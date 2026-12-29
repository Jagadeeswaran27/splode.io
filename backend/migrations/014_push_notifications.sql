-- Issue #38: Push Notifications (Android FCM HTTP v1)
--
-- Adds:
--   1. Notification preference booleans on `public.profiles`:
--        - `notify_friend_requests` (covers both new requests & accepted requests)
--        - `notify_match_invites`   (covers casual friend duel invites)
--   2. `public.device_tokens` table storing per-device FCM tokens with owner RLS.
--   3. Authenticated RPCs:
--        - `public.upsert_device_token(p_token, p_platform)`
--        - `public.delete_device_token(p_token)`
--        - `public.update_notification_preferences(p_friend_requests, p_match_invites)`
--
-- After running this migration, configure a Supabase Database Webhook:
--   Table: public.friendships | Events: INSERT, UPDATE
--   URL:   https://<your-fly-app>.fly.dev/internal/push/social
--   Header: X-Webhook-Secret: <same value as Fly.io PUSH_WEBHOOK_SECRET>

begin;

alter table public.profiles
  add column if not exists notify_friend_requests boolean not null default true,
  add column if not exists notify_match_invites boolean not null default true;

create table if not exists public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  token text not null unique,
  platform text not null check (platform in ('android', 'ios')),
  updated_at timestamptz not null default now()
);

create index if not exists idx_device_tokens_user_id
  on public.device_tokens (user_id);

alter table public.device_tokens enable row level security;

drop policy if exists "device_tokens_select_own" on public.device_tokens;
create policy "device_tokens_select_own"
  on public.device_tokens for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "device_tokens_delete_own" on public.device_tokens;
create policy "device_tokens_delete_own"
  on public.device_tokens for delete
  to authenticated
  using ((select auth.uid()) = user_id);

create or replace function public.upsert_device_token(
  p_token text,
  p_platform text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_token text := nullif(trim(coalesce(p_token, '')), '');
  v_platform text := lower(trim(coalesce(p_platform, '')));
begin
  v_user_id := (select auth.uid());
  if v_user_id is null then
    raise exception 'not authenticated';
  end if;
  if v_token is null then
    raise exception 'token is required';
  end if;
  if v_platform not in ('android', 'ios') then
    raise exception 'invalid platform: %', v_platform;
  end if;

  insert into public.device_tokens (user_id, token, platform, updated_at)
  values (v_user_id, v_token, v_platform, now())
  on conflict (token) do update
     set user_id = excluded.user_id,
         platform = excluded.platform,
         updated_at = now();
end;
$$;

create or replace function public.delete_device_token(p_token text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_token text := nullif(trim(coalesce(p_token, '')), '');
begin
  v_user_id := (select auth.uid());
  if v_user_id is null or v_token is null then
    return;
  end if;

  delete from public.device_tokens
   where user_id = v_user_id
     and token = v_token;
end;
$$;

create or replace function public.update_notification_preferences(
  p_friend_requests boolean,
  p_match_invites boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
begin
  v_user_id := (select auth.uid());
  if v_user_id is null then
    raise exception 'not authenticated';
  end if;

  update public.profiles
     set notify_friend_requests = coalesce(p_friend_requests, notify_friend_requests),
         notify_match_invites = coalesce(p_match_invites, notify_match_invites)
   where id = v_user_id;
end;
$$;

revoke all on function public.upsert_device_token(text, text) from public, anon;
grant execute on function public.upsert_device_token(text, text) to authenticated;

revoke all on function public.delete_device_token(text) from public, anon;
grant execute on function public.delete_device_token(text) to authenticated;

revoke all on function public.update_notification_preferences(boolean, boolean) from public, anon;
grant execute on function public.update_notification_preferences(boolean, boolean) to authenticated;

commit;
