-- Phase 2 Social: Head-to-Head Stats & Friends Leaderboard
--
-- Derives competitive stats directly from existing `public.matches`,
-- `public.match_players`, `public.friendships`, and `public.profiles` tables
-- (zero new tables required).
--
-- Run this manually in the Supabase SQL Editor BEFORE shipping the updated
-- Flutter client (`backend/migrations/**` is excluded from Backend CI).

begin;

-- ============================================================================
-- 1. Head-to-head W-L-D stats against an accepted friend
-- ============================================================================

create or replace function public.get_friend_h2h_stats(p_friend_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_wins integer := 0;
  v_losses integer := 0;
  v_draws integer := 0;
  v_ranked_wins integer := 0;
  v_ranked_losses integer := 0;
  v_ranked_draws integer := 0;
  v_last_played_at timestamptz;
  v_last_result text;
begin
  v_uid := (select auth.uid());
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  if p_friend_id is null or p_friend_id = v_uid then
    raise exception 'Invalid friend id';
  end if;

  if not exists (
    select 1
    from public.friendships f
    where least(f.requester_id, f.addressee_id) = least(v_uid, p_friend_id)
      and greatest(f.requester_id, f.addressee_id) = greatest(v_uid, p_friend_id)
      and f.status = 'accepted'::public.friendship_status
  ) then
    raise exception 'Not friends with this player';
  end if;

  select
    count(*) filter (where me.result = 'win'::public.match_result),
    count(*) filter (where me.result = 'loss'::public.match_result),
    count(*) filter (where me.result = 'draw'::public.match_result),
    count(*) filter (
      where m.mode = 'ranked'::public.match_mode
        and me.result = 'win'::public.match_result
    ),
    count(*) filter (
      where m.mode = 'ranked'::public.match_mode
        and me.result = 'loss'::public.match_result
    ),
    count(*) filter (
      where m.mode = 'ranked'::public.match_mode
        and me.result = 'draw'::public.match_result
    )
  into
    v_wins,
    v_losses,
    v_draws,
    v_ranked_wins,
    v_ranked_losses,
    v_ranked_draws
  from public.match_players me
  join public.match_players opp
    on opp.match_id = me.match_id
   and opp.user_id = p_friend_id
  join public.matches m
    on m.id = me.match_id
  where me.user_id = v_uid
    and me.result is not null
    and m.status in (
      'finished'::public.match_status,
      'abandoned'::public.match_status
    );

  select
    coalesce(m.ended_at, m.started_at),
    me.result::text
  into v_last_played_at, v_last_result
  from public.match_players me
  join public.match_players opp
    on opp.match_id = me.match_id
   and opp.user_id = p_friend_id
  join public.matches m
    on m.id = me.match_id
  where me.user_id = v_uid
    and me.result is not null
    and m.status in (
      'finished'::public.match_status,
      'abandoned'::public.match_status
    )
  order by coalesce(m.ended_at, m.started_at) desc
  limit 1;

  return jsonb_build_object(
    'wins', v_wins,
    'losses', v_losses,
    'draws', v_draws,
    'total_matches', v_wins + v_losses + v_draws,
    'ranked_wins', v_ranked_wins,
    'ranked_losses', v_ranked_losses,
    'ranked_draws', v_ranked_draws,
    'last_played_at', v_last_played_at,
    'last_result', v_last_result
  );
end;
$$;

revoke all on function public.get_friend_h2h_stats(uuid) from public, anon;
grant execute on function public.get_friend_h2h_stats(uuid) to authenticated;

-- ============================================================================
-- 2. Friends Leaderboard (self + accepted friends, sorted by BP) with H2H
-- ============================================================================

create or replace function public.get_friends_leaderboard()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_rows jsonb;
begin
  v_uid := (select auth.uid());
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  with circle as (
    select v_uid as user_id
    union
    select case
      when f.requester_id = v_uid then f.addressee_id
      else f.requester_id
    end as user_id
    from public.friendships f
    where f.status = 'accepted'::public.friendship_status
      and (f.requester_id = v_uid or f.addressee_id = v_uid)
  ),
  h2h as (
    select
      opp.user_id as friend_id,
      count(*) filter (where me.result = 'win'::public.match_result) as h2h_wins,
      count(*) filter (where me.result = 'loss'::public.match_result) as h2h_losses,
      count(*) filter (where me.result = 'draw'::public.match_result) as h2h_draws
    from public.match_players me
    join public.match_players opp
      on opp.match_id = me.match_id
     and opp.user_id <> v_uid
    join public.matches m
      on m.id = me.match_id
    where me.user_id = v_uid
      and me.result is not null
      and m.status in (
        'finished'::public.match_status,
        'abandoned'::public.match_status
      )
    group by opp.user_id
  ),
  ranked as (
    select
      rank() over (order by p.blast_points desc, p.total_wins desc) as board_rank,
      p.id as user_id,
      p.username,
      p.avatar_url,
      p.blast_points,
      p.total_wins,
      p.total_losses,
      p.is_guest,
      (p.id = v_uid) as is_me,
      coalesce(h.h2h_wins, 0) as h2h_wins,
      coalesce(h.h2h_losses, 0) as h2h_losses,
      coalesce(h.h2h_draws, 0) as h2h_draws
    from circle c
    join public.profiles p on p.id = c.user_id
    left join h2h h on h.friend_id = p.id
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'rank', board_rank,
        'user_id', user_id,
        'username', username,
        'avatar_url', avatar_url,
        'blast_points', blast_points,
        'total_wins', total_wins,
        'total_losses', total_losses,
        'is_guest', is_guest,
        'is_me', is_me,
        'h2h_wins', h2h_wins,
        'h2h_losses', h2h_losses,
        'h2h_draws', h2h_draws
      )
      order by board_rank asc, lower(username) asc
    ),
    '[]'::jsonb
  )
  into v_rows
  from ranked;

  return v_rows;
end;
$$;

revoke all on function public.get_friends_leaderboard() from public, anon;
grant execute on function public.get_friends_leaderboard() to authenticated;

commit;
