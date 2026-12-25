-- Issue #11: Convert constrained text columns to native PostgreSQL ENUM types.
--
-- Safe & atomic migration:
--   - Keeps Go backend and Flutter client 100% unchanged (PostgREST serializes
--     Postgres enums as JSON strings, and `record_match_result` keeps its
--     existing parameter signature).
--   - Reuses `public.match_result` across both `match_players` and
--     `bot_match_history`.
--   - Remember: backend/migrations/** is excluded from Backend CI, so run this
--     manually in the Supabase SQL Editor.

begin;

-- ============================================================================
-- 1. Create enum types (idempotent)
-- ============================================================================

do $$ begin
  create type public.match_mode as enum ('ranked', 'casual');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type public.match_status as enum ('in_progress', 'finished', 'abandoned');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type public.match_end_reason as enum ('elimination', 'resign', 'timeout', 'abandon', 'draw');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type public.match_result as enum ('win', 'loss', 'draw');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type public.bot_difficulty as enum ('easy', 'medium', 'hard', 'expert');
exception when duplicate_object then null;
end $$;

-- ============================================================================
-- 2. Drop dependent CHECK constraints, defaults, and status indexes
-- ============================================================================

do $$
declare
  r record;
begin
  for r in
    select
      c.conname,
      n.nspname,
      t.relname
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    join pg_attribute a
      on a.attrelid = t.oid
     and a.attnum = any(c.conkey)
    where c.contype = 'c'
      and n.nspname = 'public'
      and (
        (t.relname = 'matches' and a.attname in ('mode', 'status', 'end_reason'))
        or (t.relname = 'match_players' and a.attname = 'result')
        or (t.relname = 'bot_match_history' and a.attname in ('difficulty', 'result'))
      )
  loop
    execute format('alter table %I.%I drop constraint if exists %I', r.nspname, r.relname, r.conname);
  end loop;
end $$;

drop index if exists public.idx_matches_completed_ended_at;
drop index if exists public.idx_matches_status_started_at;

alter table public.matches
  alter column status drop default;

-- ============================================================================
-- 3. Convert columns to native enum types
-- ============================================================================

alter table public.matches
  alter column mode type public.match_mode
    using mode::text::public.match_mode,
  alter column status type public.match_status
    using status::text::public.match_status,
  alter column end_reason type public.match_end_reason
    using end_reason::text::public.match_end_reason;

alter table public.matches
  alter column status set default 'in_progress'::public.match_status;

alter table public.match_players
  alter column result type public.match_result
    using result::text::public.match_result;

do $$
begin
  if to_regclass('public.bot_match_history') is not null then
    alter table public.bot_match_history
      alter column difficulty type public.bot_difficulty
        using difficulty::text::public.bot_difficulty,
      alter column result type public.match_result
        using result::text::public.match_result;
  end if;
end $$;

-- ============================================================================
-- 4. Recreate status indexes with explicit enum comparisons
-- ============================================================================

create index if not exists idx_matches_status_started_at
  on public.matches (status, started_at desc);

create index if not exists idx_matches_completed_ended_at
  on public.matches (ended_at desc)
  where status in (
    'finished'::public.match_status,
    'abandoned'::public.match_status
  );

-- ============================================================================
-- 5. Update record_match_result() to cast into the new enum types
--    (keeps the exact same parameter signature for the Go backend)
-- ============================================================================

create or replace function public.record_match_result(
  p_match_id uuid,
  p_winner_id uuid,
  p_end_reason text,
  p_turn_count integer,
  p_players jsonb,
  p_moves jsonb default '[]'::jsonb
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_mode public.match_mode;
  v_player jsonb;
  v_move jsonb;
  v_user_id uuid;
  v_rating_delta integer;
  v_result public.match_result;
  v_new_bp integer;
begin
  select m.mode
    into v_mode
    from public.matches m
   where m.id = p_match_id
     and m.status = 'in_progress'::public.match_status
   for update;

  if not found then
    raise exception 'match % not found or already finalized', p_match_id;
  end if;

  update public.matches
     set status = case
                    when p_end_reason = 'abandon' then 'abandoned'::public.match_status
                    else 'finished'::public.match_status
                  end,
         winner_id = p_winner_id,
         end_reason = p_end_reason::public.match_end_reason,
         turn_count = p_turn_count,
         ended_at = now()
   where id = p_match_id;

  for v_player in select * from jsonb_array_elements(p_players)
  loop
    v_user_id := (v_player->>'user_id')::uuid;
    v_rating_delta := coalesce((v_player->>'rating_delta')::integer, 0);
    v_result := (v_player->>'result')::public.match_result;

    if v_mode = 'ranked'::public.match_mode then
      update public.profiles
         set blast_points = greatest(0, least(99999, blast_points + v_rating_delta)),
             total_wins = total_wins + case when v_result = 'win'::public.match_result then 1 else 0 end,
             total_losses = total_losses + case when v_result = 'loss'::public.match_result then 1 else 0 end
       where id = v_user_id
       returning blast_points into v_new_bp;
    else
      select p.blast_points
        into v_new_bp
        from public.profiles p
       where p.id = v_user_id;
      v_rating_delta := 0;
    end if;

    update public.match_players
       set rating_after = v_new_bp,
           rating_delta = v_rating_delta,
           result = v_result
     where match_id = p_match_id
       and user_id = v_user_id;
  end loop;

  for v_move in select * from jsonb_array_elements(coalesce(p_moves, '[]'::jsonb))
  loop
    insert into public.match_moves (
      match_id,
      turn_number,
      user_id,
      row,
      col,
      caused_explosion,
      played_at
    )
    values (
      p_match_id,
      (v_move->>'turn_number')::integer,
      (v_move->>'user_id')::uuid,
      (v_move->>'row')::smallint,
      (v_move->>'col')::smallint,
      coalesce((v_move->>'caused_explosion')::boolean, false),
      coalesce((v_move->>'played_at')::timestamptz, now())
    )
    on conflict (match_id, turn_number) do nothing;
  end loop;
end;
$$;

revoke execute on function public.record_match_result(uuid, uuid, text, integer, jsonb, jsonb)
  from public, anon, authenticated;
grant execute on function public.record_match_result(uuid, uuid, text, integer, jsonb, jsonb)
  to service_role;

commit;
