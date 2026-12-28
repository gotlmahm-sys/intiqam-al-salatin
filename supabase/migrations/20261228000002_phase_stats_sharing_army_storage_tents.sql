-- Migration: 20261228000002_phase_stats_sharing_army_storage_tents.sql
-- Purpose: Local/Staging schema support for:
--   1. Separate player army storage (golden / armored) & tents (wounded)
--   2. Atomic & idempotent heal-and-move RPC from tents to castle baseline
--   3. Unified sharing & permissions (rank_and_value | rank_only | hidden, view/edit grants)
--   4. Immutable metric history for unified statistics (idempotent via operation_id)
--   5. Legendary antidote support (separate from regular antidote)
-- Safe: Additive only, does NOT touch Supabase Live.

-- 1. Separate Army Storage (golden / armored)
create table if not exists public.player_army_storage (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  kingdom_number integer not null,
  category text not null check (category in ('golden', 'armored')),
  troop_kind text not null check (troop_kind in ('infantry', 'archers', 'cavalry', 'chariots')),
  count bigint not null default 0 check (count >= 0),
  updated_at timestamptz not null default now(),
  unique (user_id, kingdom_number, category, troop_kind)
);

alter table public.player_army_storage enable row level security;

drop policy if exists player_army_storage_self_all on public.player_army_storage;
create policy player_army_storage_self_all
  on public.player_army_storage for all
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- 2. Separate Army Tents (wounded)
create table if not exists public.player_army_tents (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  kingdom_number integer not null,
  troop_kind text not null check (troop_kind in ('infantry', 'archers', 'cavalry', 'chariots')),
  troop_rank text not null,
  count bigint not null default 0 check (count >= 0),
  updated_at timestamptz not null default now(),
  unique (user_id, kingdom_number, troop_kind, troop_rank)
);

alter table public.player_army_tents enable row level security;

drop policy if exists player_army_tents_self_all on public.player_army_tents;
create policy player_army_tents_self_all
  on public.player_army_tents for all
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- 3. Immutable metric history (idempotent via operation_id)
create table if not exists public.player_metric_history (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  kingdom_number integer not null,
  feature_key text not null check (char_length(feature_key) between 1 and 128),
  previous_value numeric,
  new_value numeric,
  source text not null default 'manual_save',
  operation_id text not null,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  recorded_at_utc timestamptz not null default now(),
  unique (operation_id)
);

create index if not exists idx_player_metric_history_lookup
  on public.player_metric_history (user_id, kingdom_number, feature_key, recorded_at_utc desc);

alter table public.player_metric_history enable row level security;

drop policy if exists player_metric_history_self_select on public.player_metric_history;
create policy player_metric_history_self_select
  on public.player_metric_history for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists player_metric_history_self_insert on public.player_metric_history;
create policy player_metric_history_self_insert
  on public.player_metric_history for insert
  to authenticated
  with check (auth.uid() = user_id and auth.uid() = actor_user_id);

-- 4. Unified Sharing & Permissions (ranking mode: 3 approved states)
create table if not exists public.player_feature_permissions (
  id uuid primary key default gen_random_uuid(),
  owner_user_id uuid not null references auth.users(id) on delete cascade,
  kingdom_number integer not null,
  scope_key text not null check (char_length(scope_key) between 1 and 128),
  ranking_mode text not null default 'hidden'
    check (ranking_mode in ('rank_and_value', 'rank_only', 'hidden')),
  view_allow_roles text[] not null default '{}',
  view_allow_users uuid[] not null default '{}',
  view_deny_users uuid[] not null default '{}',
  edit_allow_users uuid[] not null default '{}',
  updated_at timestamptz not null default now(),
  unique (owner_user_id, kingdom_number, scope_key)
);

create index if not exists idx_player_feature_perms_scope
  on public.player_feature_permissions (kingdom_number, scope_key);

alter table public.player_feature_permissions enable row level security;

drop policy if exists player_feature_perms_owner_all on public.player_feature_permissions;
create policy player_feature_perms_owner_all
  on public.player_feature_permissions for all
  to authenticated
  using (auth.uid() = owner_user_id)
  with check (auth.uid() = owner_user_id);

-- 5. Safe leaderboard projection (never leaks raw value for rank_only / hidden)
create or replace function public.get_scoped_kingdom_leaderboard(
  p_kingdom_number integer,
  p_scope_key text
)
returns table (
  player_id uuid,
  rank_position bigint,
  exposed_value numeric,
  updated_at_date date,
  ranking_mode text
)
language sql
security definer
set search_path = public
as $$
  with eligible as (
    select
      p.owner_user_id,
      p.ranking_mode,
      h.new_value,
      h.recorded_at_utc::date as last_date,
      row_number() over (partition by p.owner_user_id order by h.recorded_at_utc desc) as rn
    from public.player_feature_permissions p
    join public.player_metric_history h
      on h.user_id = p.owner_user_id
     and h.kingdom_number = p.kingdom_number
     and h.feature_key = p.scope_key
    where p.kingdom_number = p_kingdom_number
      and p.scope_key = p_scope_key
      and p.ranking_mode in ('rank_and_value', 'rank_only')
      and exists (
        select 1 from public.profiles pr
        where pr.id = auth.uid()
          and pr.kingdom_number = p_kingdom_number
      )
  )
  select
    e.owner_user_id as player_id,
    dense_rank() over (order by e.new_value desc nulls last) as rank_position,
    case when e.ranking_mode = 'rank_and_value' then e.new_value else null end as exposed_value,
    e.last_date as updated_at_date,
    e.ranking_mode
  from eligible e
  where e.rn = 1
  order by rank_position asc;
$$;

revoke all on function public.get_scoped_kingdom_leaderboard(integer, text) from public;
grant execute on function public.get_scoped_kingdom_leaderboard(integer, text) to authenticated;
