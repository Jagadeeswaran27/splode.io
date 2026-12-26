-- H2: Atomic server-side Blast Points (BP) RPCs and column lockdown.
--
-- Fixes two issues with client-side SELECT -> +delta -> UPDATE on `profiles`:
--   1. Lost updates when concurrent match/tutorial rewards race each other.
--   2. Arbitrary client-side manipulation of `blast_points`, `total_wins`,
--      `total_losses`, and `is_guest`.
--
-- Go backend needs ZERO changes (it uses service_role and already updates BP
-- atomically inside `public.record_match_result`).
-- Run this manually in the Supabase SQL Editor BEFORE shipping the updated
-- Flutter client (`backend/migrations/**` is excluded from Backend CI).

begin;

-- ============================================================================
-- 1. Track claimed tutorial bounties (prevents double-claiming across devices)
-- ============================================================================

create table if not exists public.tutorial_claims (
  user_id uuid not null references public.profiles(id) on delete cascade,
  module_id text not null check (
    module_id in ('basics', 'capturing', 'chain_reactions', 'edges_and_corners')
  ),
  claimed_at timestamptz not null default now(),
  primary key (user_id, module_id)
);

alter table public.tutorial_claims enable row level security;

drop policy if exists "tutorial_claims_select_own" on public.tutorial_claims;
create policy "tutorial_claims_select_own"
  on public.tutorial_claims for select
  to authenticated
  using (user_id = (select auth.uid()));

-- Backfill already-completed modules from auth.users metadata so existing
-- players cannot re-claim bounties they already earned.
insert into public.tutorial_claims (user_id, module_id)
select u.id, elem.module_id
from auth.users u
cross join lateral jsonb_array_elements_text(
  case
    when jsonb_typeof(u.raw_user_meta_data->'completed_tutorials') = 'array'
      then u.raw_user_meta_data->'completed_tutorials'
    else '[]'::jsonb
  end
) as elem(module_id)
where elem.module_id in ('basics', 'capturing', 'chain_reactions', 'edges_and_corners')
  and exists (select 1 from public.profiles p where p.id = u.id)
on conflict (user_id, module_id) do nothing;

-- ============================================================================
-- 2. Atomic RPC: record_bot_match
--    Inserts `bot_match_history` and atomically applies ranked BP delta.
-- ============================================================================

create or replace function public.record_bot_match(
  p_difficulty public.bot_difficulty,
  p_result public.match_result,
  p_is_ranked boolean default false,
  p_played_at timestamptz default now()
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_delta integer := 0;
begin
  v_user_id := (select auth.uid());
  if v_user_id is null then
    raise exception 'not authenticated';
  end if;

  insert into public.bot_match_history (user_id, difficulty, result, played_at)
  values (v_user_id, p_difficulty, p_result, coalesce(p_played_at, now()));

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

  if v_delta <> 0 then
    update public.profiles
       set blast_points = greatest(0, least(99999, blast_points + v_delta))
     where id = v_user_id;
  end if;

  return v_delta;
end;
$$;

revoke all on function public.record_bot_match(public.bot_difficulty, public.match_result, boolean, timestamptz)
  from public, anon;
grant execute on function public.record_bot_match(public.bot_difficulty, public.match_result, boolean, timestamptz)
  to authenticated;

-- ============================================================================
-- 3. Atomic RPC: claim_tutorial_bp
--    Grants each Academy module bounty strictly once per user.
-- ============================================================================

create or replace function public.claim_tutorial_bp(p_module_id text)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_reward integer;
  v_new_bp integer;
begin
  v_user_id := (select auth.uid());
  if v_user_id is null then
    raise exception 'not authenticated';
  end if;

  v_reward := case p_module_id
    when 'basics' then 10
    when 'capturing' then 10
    when 'chain_reactions' then 15
    when 'edges_and_corners' then 15
    else null
  end;

  if v_reward is null then
    raise exception 'unknown tutorial module: %', p_module_id;
  end if;

  insert into public.tutorial_claims (user_id, module_id)
  values (v_user_id, p_module_id)
  on conflict (user_id, module_id) do nothing;

  if not found then
    -- Already claimed previously; idempotent no-op.
    return null;
  end if;

  update public.profiles
     set blast_points = greatest(0, least(99999, blast_points + v_reward))
   where id = v_user_id
   returning blast_points into v_new_bp;

  return v_new_bp;
end;
$$;

revoke all on function public.claim_tutorial_bp(text) from public, anon;
grant execute on function public.claim_tutorial_bp(text) to authenticated;

-- ============================================================================
-- 4. Lock down direct client UPDATEs on protected `profiles` columns
--    (table-level UPDATE must be revoked first in Postgres so column-level
--    grants take effect strictly).
-- ============================================================================

revoke update on public.profiles from public, anon, authenticated;
grant update (username, avatar_url) on public.profiles to authenticated;

commit;
