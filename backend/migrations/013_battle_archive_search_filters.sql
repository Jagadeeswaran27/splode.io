-- Issue #39: Battle Archive redesign (infinite scroll + server-side search, filters & date range)
--
-- Adds:
--   1. Composite index `idx_bot_match_history_user_played_at` for fast Bot tab
--      pagination & filtering.
--   2. Composite index `idx_match_players_user_result_match` for fast Online
--      result filtering per participant.
--   3. `public.get_online_match_history(...)` SECURITY DEFINER RPC returning
--      completed matches, embedded `match_players` enriched with profile
--      `username` / `avatar_url` in a single round-trip, keyset cursor
--      pagination, type (`ranked`/`casual`/`room`), result, date-range filters,
--      and case-insensitive search over opponent usernames and room codes.
--
-- Run this manually in the Supabase SQL Editor before shipping the updated client.

begin;

create index if not exists idx_bot_match_history_user_played_at
  on public.bot_match_history (user_id, played_at desc);

create index if not exists idx_match_players_user_result_match
  on public.match_players (user_id, result, match_id);

-- Drop the earlier 7-arg signature (if previously applied) to avoid overloads.
drop function if exists public.get_online_match_history(
  integer,
  integer,
  text,
  text,
  text,
  timestamptz,
  uuid
);

create or replace function public.get_online_match_history(
  p_limit integer default 20,
  p_offset integer default 0,
  p_type text default null,
  p_result text default null,
  p_search text default null,
  p_cursor_ended_at timestamptz default null,
  p_cursor_id uuid default null,
  p_from timestamptz default null,
  p_to timestamptz default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_limit integer := greatest(1, least(coalesce(p_limit, 20), 50));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_type text := nullif(lower(trim(coalesce(p_type, ''))), '');
  v_result text := nullif(lower(trim(coalesce(p_result, ''))), '');
  v_search_raw text := nullif(trim(coalesce(p_search, '')), '');
  v_search_like text;
  v_payload jsonb;
begin
  v_user_id := (select auth.uid());
  if v_user_id is null then
    raise exception 'not authenticated';
  end if;

  if v_search_raw is not null then
    -- Escape LIKE wildcards so user input is matched literally.
    v_search_like := '%' ||
      replace(
        replace(
          replace(v_search_raw, '\', '\\'),
          '%',
          '\%'
        ),
        '_',
        '\_'
      ) || '%';
  end if;

  with filtered_matches as (
    select m.*
      from public.matches m
      join public.match_players me
        on me.match_id = m.id
       and me.user_id = v_user_id
     where m.status in (
             'finished'::public.match_status,
             'abandoned'::public.match_status
           )
       and (
         v_type is null
         or (v_type = 'ranked' and m.mode = 'ranked'::public.match_mode and m.room_code is null)
         or (v_type = 'casual' and m.mode = 'casual'::public.match_mode and m.room_code is null)
         or (v_type = 'room' and m.room_code is not null)
       )
       and (
         v_result is null
         or (
           v_result in ('win', 'loss', 'draw')
           and me.result = v_result::public.match_result
         )
       )
       and (p_from is null or m.ended_at >= p_from)
       and (p_to is null or m.ended_at <= p_to)
       and (
         v_search_like is null
         or m.room_code ilike v_search_like escape '\'
         or exists (
           select 1
             from public.match_players op
             join public.profiles p on p.id = op.user_id
            where op.match_id = m.id
              and op.user_id <> v_user_id
              and p.username ilike v_search_like escape '\'
         )
       )
       and (
         p_cursor_ended_at is null
         or p_cursor_id is null
         or (m.ended_at, m.id) < (p_cursor_ended_at, p_cursor_id)
       )
     order by m.ended_at desc nulls last, m.id desc
     limit v_limit
    offset case
             when p_cursor_ended_at is not null and p_cursor_id is not null
               then 0
             else v_offset
           end
  )
  select coalesce(
           jsonb_agg(
             jsonb_build_object(
               'id', fm.id,
               'mode', fm.mode,
               'room_code', fm.room_code,
               'rows', fm.rows,
               'cols', fm.cols,
               'turn_seconds', fm.turn_seconds,
               'status', fm.status,
               'winner_id', fm.winner_id,
               'end_reason', fm.end_reason,
               'turn_count', fm.turn_count,
               'eliminations', fm.eliminations,
               'started_at', fm.started_at,
               'ended_at', fm.ended_at,
               'match_players', coalesce(
                 (
                   select jsonb_agg(
                            jsonb_build_object(
                              'match_id', mp.match_id,
                              'user_id', mp.user_id,
                              'seat_index', mp.seat_index,
                              'color', mp.color,
                              'rating_before', mp.rating_before,
                              'rating_after', mp.rating_after,
                              'rating_delta', mp.rating_delta,
                              'result', mp.result,
                              'username', p.username,
                              'avatar_url', p.avatar_url
                            )
                            order by mp.seat_index asc
                          )
                     from public.match_players mp
                     left join public.profiles p on p.id = mp.user_id
                    where mp.match_id = fm.id
                 ),
                 '[]'::jsonb
               )
             )
             order by fm.ended_at desc nulls last, fm.id desc
           ),
           '[]'::jsonb
         )
    into v_payload
    from filtered_matches fm;

  return v_payload;
end;
$$;

revoke all on function public.get_online_match_history(
  integer,
  integer,
  text,
  text,
  text,
  timestamptz,
  uuid,
  timestamptz,
  timestamptz
) from public, anon;

grant execute on function public.get_online_match_history(
  integer,
  integer,
  text,
  text,
  text,
  timestamptz,
  uuid,
  timestamptz,
  timestamptz
) to authenticated;

commit;
