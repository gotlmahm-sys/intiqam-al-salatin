-- Forward-Only migration: add opponent_uid and roster_group_name to war_opponents_directory
-- Supports Opponent Roster (Name + UID) & named group splits without creating new tables.

ALTER TABLE public.war_opponents_directory
  ADD COLUMN IF NOT EXISTS opponent_uid TEXT,
  ADD COLUMN IF NOT EXISTS roster_group_name TEXT;

CREATE INDEX IF NOT EXISTS idx_war_opponents_directory_roster
  ON public.war_opponents_directory (kingdom_id, opponent_kingdom_number, roster_group_name);
