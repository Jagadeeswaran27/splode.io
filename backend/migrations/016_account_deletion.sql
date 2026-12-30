-- Issue #41: Account deletion support & opponent match anonymization.
--
-- Ensures:
--   1. `public.profiles(id) -> auth.users(id)` uses ON DELETE CASCADE.
--   2. `public.bot_match_history(user_id) -> profiles/auth.users` uses ON DELETE CASCADE.
--   3. `public.match_players` switches PK from `(match_id, user_id)` to `(match_id, seat_index)`,
--      makes `user_id` nullable with ON DELETE SET NULL, and keeps a partial unique index
--      preventing duplicate non-null players inside the same match.
--   4. `public.get_online_match_history(...)` labels anonymized rows (`user_id is null`)
--      as `'Deleted Player'` and handles NULL `user_id` safely in search filters.
--
-- Run this manually in the Supabase SQL Editor before shipping DELETE /v1/account.

begin;

-- 1. Ensure `public.profiles.id` cascades from `auth.users(id)`.
do $$
declare
  v_con record;
begin
  for v_con in
    select c.conname
      from pg_constraint c
      join pg_class rel on rel.oid = c.conrelid
      join pg_namespace ns on ns.oid = rel.relnamespace
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any(c.conkey)
     where ns.nspname = 'public'
       and rel.relname = 'profiles'
       and c.contype = 'f'
       and a.attname = 'id'
       and c.confdeltype <> 'c'
  loop
    execute format('alter table public.profiles drop constraint %I', v_con.conname);
    alter table public.profiles
      add constraint profiles_id_fkey
      foreign key (id) references auth.users(id) on delete cascade;
  end loop;
end $$;

-- 2. Ensure `public.bot_match_history.user_id` cascades on user/profile deletion.
do $$
declare
  v_con record;
  v_ref_schema text;
  v_ref_table text;
begin
  if to_regclass('public.bot_match_history') is null then
    return;
  end if;

  for v_con in
    select c.conname, rns.nspname as ref_schema, rrel.relname as ref_table
      from pg_constraint c
      join pg_class rel on rel.oid = c.conrelid
      join pg_namespace ns on ns.oid = rel.relnamespace
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any(c.conkey)
      join pg_class rrel on rrel.oid = c.confrelid
      join pg_namespace rns on rns.oid = rrel.relnamespace
     where ns.nspname = 'public'
       and rel.relname = 'bot_match_history'
       and c.contype = 'f'
       and a.attname = 'user_id'
       and c.confdeltype <> 'c'
  loop
    v_ref_schema := v_con.ref_schema;
    v_ref_table := v_con.ref_table;
    execute format('alter table public.bot_match_history drop constraint %I', v_con.conname);
    execute format(
      'alter table public.bot_match_history add constraint bot_match_history_user_id_fkey ' ||
      'foreign key (user_id) references %I.%I(id) on delete cascade',
      v_ref_schema,
      v_ref_table
    );
  end loop;
end $$;

-- 3. Anonymize `public.match_players.user_id` on account deletion (preserve opponent archives & replays).
do $$
declare
  v_pk_name text;
  v_uq_name text;
  v_fk_name text;
begin
  -- Find existing primary key if it includes user_id.
  select c.conname into v_pk_name
    from pg_constraint c
    join pg_class rel on rel.oid = c.conrelid
    join pg_namespace ns on ns.oid = rel.relnamespace
    join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any(c.conkey)
   where ns.nspname = 'public'
     and rel.relname = 'match_players'
     and c.contype = 'p'
     and a.attname = 'user_id'
   limit 1;

  if v_pk_name is not null then
    execute format('alter table public.match_players drop constraint %I', v_pk_name);

    -- Drop redundant unique constraint on (match_id, seat_index) before promoting it to PK.
    for v_uq_name in
      select c.conname
        from pg_constraint c
        join pg_class rel on rel.oid = c.conrelid
        join pg_namespace ns on ns.oid = rel.relnamespace
       where ns.nspname = 'public'
         and rel.relname = 'match_players'
         and c.contype = 'u'
         and (
           select array_agg(a.attname::text order by a.attname)
             from pg_attribute a
            where a.attrelid = c.conrelid
              and a.attnum = any(c.conkey)
         ) = array['match_id', 'seat_index']
    loop
      execute format('alter table public.match_players drop constraint %I', v_uq_name);
    end loop;

    alter table public.match_players
      add constraint match_players_pkey primary key (match_id, seat_index);
  end if;

  -- Swap `user_id` FK from CASCADE to SET NULL.
  for v_fk_name in
    select c.conname
      from pg_constraint c
      join pg_class rel on rel.oid = c.conrelid
      join pg_namespace ns on ns.oid = rel.relnamespace
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any(c.conkey)
     where ns.nspname = 'public'
       and rel.relname = 'match_players'
       and c.contype = 'f'
       and a.attname = 'user_id'
       and c.confdeltype <> 'n'
  loop
    execute format('alter table public.match_players drop constraint %I', v_fk_name);
  end loop;

  alter table public.match_players
    alter column user_id drop not null;

  if not exists (
    select 1
      from pg_constraint c
      join pg_class rel on rel.oid = c.conrelid
      join pg_namespace ns on ns.oid = rel.relnamespace
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any(c.conkey)
     where ns.nspname = 'public'
       and rel.relname = 'match_players'
       and c.contype = 'f'
       and a.attname = 'user_id'
  ) then
    alter table public.match_players
      add constraint match_players_user_id_fkey
      foreign key (user_id) references public.profiles(id) on delete set null;
  end if;
end $$;

create unique index if not exists idx_match_players_match_user_unique
  on public.match_players (match_id, user_id)
  where user_id is not null;

-- 4. Update `get_online_match_history` to label anonymized players as 'Deleted Player'.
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
              and op.user_id is not null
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
                              'username', case
                                when mp.user_id is null then 'Deleted Player'
                                else p.username
                              end,
                              'avatar_url', case
                                when mp.user_id is null then null
                                else p.avatar_url
                              end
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
