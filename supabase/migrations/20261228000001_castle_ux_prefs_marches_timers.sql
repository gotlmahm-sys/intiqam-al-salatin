-- Migration: 20261228000001_castle_ux_prefs_marches_timers.sql
-- Purpose: Local/Staging schema support for:
--   1. Per-user, per-tab display preferences (separated from data & permissions)
--   2. Central march type registry (Owner-managed) & player march counts
--   3. Independent protection timers (shield / anti_spy) with UTC expiry & alert scheduling
-- Safe: Additive only, does not drop or modify existing live data.

-- 1. Display preferences per user & tab
create table if not exists public.user_display_preferences (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  kingdom_number integer,
  tab_key text not null check (char_length(tab_key) between 1 and 64),
  config jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  unique (user_id, kingdom_number, tab_key)
);

create index if not exists idx_user_display_prefs_user_tab
  on public.user_display_preferences (user_id, tab_key);

alter table public.user_display_preferences enable row level security;

drop policy if exists user_display_prefs_self_select on public.user_display_preferences;
create policy user_display_prefs_self_select
  on public.user_display_preferences for select
  using (auth.uid() = user_id);

drop policy if exists user_display_prefs_self_upsert on public.user_display_preferences;
create policy user_display_prefs_self_upsert
  on public.user_display_preferences for insert
  with check (auth.uid() = user_id);

drop policy if exists user_display_prefs_self_update on public.user_display_preferences;
create policy user_display_prefs_self_update
  on public.user_display_preferences for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists user_display_prefs_self_delete on public.user_display_preferences;
create policy user_display_prefs_self_delete
  on public.user_display_preferences for delete
  using (auth.uid() = user_id);

-- 2. Central march type registry
create table if not exists public.march_type_registry (
  id text primary key check (char_length(id) between 1 and 64),
  label_ar text not null check (char_length(label_ar) between 1 and 100),
  is_core boolean not null default false,
  is_active boolean not null default true,
  sort_order integer not null default 100,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

insert into public.march_type_registry (id, label_ar, is_core, is_active, sort_order)
values
  ('pct_25', '25%', true, true, 1),
  ('pct_50', '50%', true, true, 2),
  ('cloud', 'سحاب', false, true, 10),
  ('legendary', 'أسطوري', false, true, 20),
  ('mystic_desert', 'صحراء غامضة', false, true, 30),
  ('pyramid', 'هرم', false, true, 40)
on conflict (id) do nothing;

alter table public.march_type_registry enable row level security;

drop policy if exists march_type_registry_read_all on public.march_type_registry;
create policy march_type_registry_read_all
  on public.march_type_registry for select
  to authenticated
  using (true);

drop policy if exists march_type_registry_owner_write on public.march_type_registry;
create policy march_type_registry_owner_write
  on public.march_type_registry for all
  to authenticated
  using (
    exists (
      select 1 from public.user_roles ur
      where ur.user_id = auth.uid() and ur.role = 'owner'
    )
  )
  with check (
    exists (
      select 1 from public.user_roles ur
      where ur.user_id = auth.uid() and ur.role = 'owner'
    )
  );

-- 3. Player march counts (non-negative integers, no duplicates per player + type)
create table if not exists public.player_march_counts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  kingdom_number integer not null,
  march_type_id text not null references public.march_type_registry(id) on delete restrict,
  count integer check (count is null or count >= 0),
  updated_at timestamptz not null default now(),
  unique (user_id, kingdom_number, march_type_id)
);

create index if not exists idx_player_march_counts_user
  on public.player_march_counts (user_id, kingdom_number);

alter table public.player_march_counts enable row level security;

drop policy if exists player_march_counts_self_all on public.player_march_counts;
create policy player_march_counts_self_all
  on public.player_march_counts for all
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- 4. Independent protection timers (shield / anti_spy) with UTC expiry & alert scheduling
create table if not exists public.player_protection_timers (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  kingdom_number integer not null,
  timer_type text not null check (timer_type in ('shield', 'anti_spy')),
  started_at_utc timestamptz,
  expires_at_utc timestamptz,
  alert_minutes integer not null default 0 check (alert_minutes >= 0),
  alert_scheduled_at_utc timestamptz,
  alert_sent_at_utc timestamptz,
  updated_at timestamptz not null default now(),
  unique (user_id, kingdom_number, timer_type)
);

create index if not exists idx_protection_timers_due_alerts
  on public.player_protection_timers (alert_scheduled_at_utc)
  where alert_sent_at_utc is null and alert_scheduled_at_utc is not null;

alter table public.player_protection_timers enable row level security;

drop policy if exists protection_timers_self_all on public.player_protection_timers;
create policy protection_timers_self_all
  on public.player_protection_timers for all
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);
