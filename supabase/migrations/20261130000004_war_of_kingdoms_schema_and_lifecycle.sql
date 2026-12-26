-- Phase 5: War of Kingdoms Lifecycle, Dynamic Entry Fields & Custom Field Values
-- NOTE: Local migration only — NOT executed against live Supabase in this environment.

ALTER TABLE public.wars
  ADD COLUMN IF NOT EXISTS lifecycle_stage TEXT NOT NULL DEFAULT 'draft'
    CHECK (lifecycle_stage IN (
      'draft',
      'setup',
      'preview',
      'approved',
      'published',
      'entry',
      'review',
      'close_intervals',
      'finish',
      'settlement',
      'archived'
    )),
  ADD COLUMN IF NOT EXISTS entry_field_definitions JSONB NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS required_inputs_spec JSONB NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS approved_by UUID REFERENCES auth.users(id),
  ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS published_at TIMESTAMPTZ;

ALTER TABLE public.war_entries
  ADD COLUMN IF NOT EXISTS custom_field_values JSONB NOT NULL DEFAULT '{}'::jsonb;

-- Ensure players only see published or active/finished/archived wars in their kingdom,
-- while kingdom_owner and coordinator can also view draft/setup/preview/approved wars.
DROP POLICY IF EXISTS wars_select_kingdom_members ON public.wars;
CREATE POLICY wars_select_kingdom_members
  ON public.wars
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.user_roles ur
      WHERE ur.user_id = auth.uid()
        AND ur.scope_kingdom_id = public.wars.kingdom_id
        AND (
          ur.role IN ('kingdom_owner', 'coordinator')
          OR (
            ur.role = 'player'
            AND public.wars.lifecycle_stage IN (
              'published',
              'entry',
              'review',
              'close_intervals',
              'finish',
              'settlement',
              'archived'
            )
          )
        )
    )
  );
