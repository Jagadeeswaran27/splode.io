-- Issue #26: Bot Match Review / Replay
--
-- Extends existing `public.bot_match_history` (no new table needed) with board
-- dimensions, ranked flag, authoritative BP delta, turn count, and a compact
-- JSONB move list (`[{"p":0,"r":0,"c":0}, ...]`).
--
-- Replaces the 4-arg `public.record_bot_match` overload cleanly so PostgREST
-- has no ambiguous overload resolution, while keeping defaults for all new
-- parameters for backward compatibility with older app builds.
--
-- Run this manually in the Supabase SQL Editor BEFORE shipping the updated
-- Flutter client (`backend/migrations/**` is excluded from Backend CI).

begin;

alter table public.bot_match_history
  add column if not exists rows smallint check (rows is null or rows between 2 and 20),
  add column if not exists cols smallint check (cols is null or cols between 2 and 20),
  add column if not exists is_ranked boolean not null default false,
  add column if not exists bp_delta integer not null default 0,
  add column if not exists turn_count integer not null default 0 check (turn_count >= 0),
  add column if not exists moves jsonb not null default '[]'::jsonb
    check (jsonb_typeof(moves) = 'array');

drop function if exists public.record_bot_match(
  public.bot_difficulty,
  public.match_result,
  boolean,
  timestamptz
);

create or replace function public.record_bot_match(
  p_difficulty public.bot_difficulty,
  p_result public.match_result,
  p_is_ranked boolean default false,
  p_played_at timestamptz default now(),
  p_rows smallint default null,
  p_cols smallint default null,
  p_turn_count integer default 0,
  p_moves jsonb default '[]'::jsonb
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_delta integer := 0;
  v_safe_moves jsonb := '[]'::jsonb;
  v_turn_count integer := greatest(coalesce(p_turn_count, 0), 0);
begin
  v_user_id := (select auth.uid());
  if v_user_id is null then
    raise exception 'not authenticated';
  end if;

  if p_rows is not null and (p_rows < 2 or p_rows > 20) then
    raise exception 'invalid rows: %', p_rows;
  end if;
  if p_cols is not null and (p_cols < 2 or p_cols > 20) then
    raise exception 'invalid cols: %', p_cols;
  end if;

  if p_moves is not null
     and jsonb_typeof(p_moves) = 'array'
     and jsonb_array_length(p_moves) <= 500 then
    v_safe_moves := p_moves;
  end if;

  if p_is_ranked then
    if p_difficulty = 'hard'::public.bot_difficulty then
      v_delta := case
        when p_result = 'win'::public.match_result then 10
        when p_result = 'loss'::public.match_result then -5
        else 0
      end;
    elsif p_difficulty = 'expert'::public.bot_difficulty then
      v_delta := case
        when p_result = 'win'::public.match_result then 20
        when p_result = 'loss'::public.match_result then -5
        else 0
      end;
    end if;
  end if;

  insert into public.bot_match_history (
    user_id,
    difficulty,
    result,
    played_at,
    rows,
    cols,
    is_ranked,
    bp_delta,
    turn_count,
    moves
  )
  values (
    v_user_id,
    p_difficulty,
    p_result,
    coalesce(p_played_at, now()),
    p_rows,
    p_cols,
    coalesce(p_is_ranked, false),
    v_delta,
    v_turn_count,
    v_safe_moves
  );

  if v_delta <> 0 then
    update public.profiles
       set blast_points = greatest(0, least(99999, blast_points + v_delta))
     where id = v_user_id;
  end if;

  return v_delta;
end;
$$;

revoke all on function public.record_bot_match(
  public.bot_difficulty,
  public.match_result,
  boolean,
  timestamptz,
  smallint,
  smallint,
  integer,
  jsonb
) from public, anon;

grant execute on function public.record_bot_match(
  public.bot_difficulty,
  public.match_result,
  boolean,
  timestamptz,
  smallint,
  smallint,
  integer,
  jsonb
) to authenticated;

commit;
