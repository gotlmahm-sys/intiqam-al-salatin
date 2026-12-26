-- Forward-only migration: Feature Dependency Registry, Kingdom Feature Flags,
-- Owner Usage Metrics RPC, Scoped Comparison RPC & Template Versioning columns.

-- 1. جدول سجل علاقات الميزات وملفات المشروع (Feature Dependency Registry)
CREATE TABLE IF NOT EXISTS public.feature_dependency_registry (
  feature_id TEXT NOT NULL,
  feature_key TEXT PRIMARY KEY,
  parent_feature_id TEXT,
  ui_routes TEXT[] NOT NULL DEFAULT '{}',
  player_ui_files TEXT[] NOT NULL DEFAULT '{}',
  coordinator_ui_files TEXT[] NOT NULL DEFAULT '{}',
  assistant_ui_files TEXT[] NOT NULL DEFAULT '{}',
  owner_ui_files TEXT[] NOT NULL DEFAULT '{}',
  frontend_services TEXT[] NOT NULL DEFAULT '{}',
  backend_services TEXT[] NOT NULL DEFAULT '{}',
  repositories TEXT[] NOT NULL DEFAULT '{}',
  database_tables TEXT[] NOT NULL DEFAULT '{}',
  database_columns TEXT[] NOT NULL DEFAULT '{}',
  database_functions TEXT[] NOT NULL DEFAULT '{}',
  edge_functions TEXT[] NOT NULL DEFAULT '{}',
  permission_dependencies TEXT[] NOT NULL DEFAULT '{}',
  statistics_dependencies TEXT[] NOT NULL DEFAULT '{}',
  ranking_dependencies TEXT[] NOT NULL DEFAULT '{}',
  comparison_dependencies TEXT[] NOT NULL DEFAULT '{}',
  war_dependencies TEXT[] NOT NULL DEFAULT '{}',
  tests TEXT[] NOT NULL DEFAULT '{}',
  dependency_type TEXT[] NOT NULL DEFAULT '{}',
  impact_description TEXT NOT NULL DEFAULT '',
  registry_version INT NOT NULL DEFAULT 1,
  last_verified_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.feature_dependency_registry ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "feature_dep_reg_read_auth" ON public.feature_dependency_registry;
CREATE POLICY "feature_dep_reg_read_auth"
  ON public.feature_dependency_registry
  FOR SELECT
  TO authenticated
  USING (true);

DROP POLICY IF EXISTS "feature_dep_reg_owner_write" ON public.feature_dependency_registry;
CREATE POLICY "feature_dep_reg_owner_write"
  ON public.feature_dependency_registry
  FOR ALL
  TO authenticated
  USING (public.is_system_owner(auth.uid()))
  WITH CHECK (public.is_system_owner(auth.uid()));

-- 2. جدول تفعيل/تعطيل الميزات لكل مملكة (منفصل عن خصوصية اللاعب الفردية)
CREATE TABLE IF NOT EXISTS public.kingdom_feature_flags (
  kingdom_number INT NOT NULL,
  feature_key TEXT NOT NULL,
  is_enabled BOOLEAN NOT NULL DEFAULT true,
  updated_by UUID REFERENCES auth.users(id),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (kingdom_number, feature_key)
);

ALTER TABLE public.kingdom_feature_flags ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "kingdom_feature_flags_read_auth" ON public.kingdom_feature_flags;
CREATE POLICY "kingdom_feature_flags_read_auth"
  ON public.kingdom_feature_flags
  FOR SELECT
  TO authenticated
  USING (true);

DROP POLICY IF EXISTS "kingdom_feature_flags_owner_write" ON public.kingdom_feature_flags;
CREATE POLICY "kingdom_feature_flags_owner_write"
  ON public.kingdom_feature_flags
  FOR ALL
  TO authenticated
  USING (public.is_system_owner(auth.uid()))
  WITH CHECK (public.is_system_owner(auth.uid()));

-- 3. RPC لتفعيل/تعطيل ميزة على مستوى المملكة (Owner-only)
CREATE OR REPLACE FUNCTION public.set_kingdom_feature_enabled(
  p_kingdom_number INT,
  p_feature_key TEXT,
  p_is_enabled BOOLEAN
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.is_system_owner(auth.uid()) THEN
    RAISE EXCEPTION 'Only platform owner can toggle kingdom feature flags';
  END IF;

  INSERT INTO public.kingdom_feature_flags (kingdom_number, feature_key, is_enabled, updated_by, updated_at)
  VALUES (p_kingdom_number, p_feature_key, p_is_enabled, auth.uid(), now())
  ON CONFLICT (kingdom_number, feature_key)
  DO UPDATE SET
    is_enabled = EXCLUDED.is_enabled,
    updated_by = auth.uid(),
    updated_at = now();
END;
$$;

-- 4. RPC مؤشرات استخدام الميزات للأونر (إحصائيات مجمعة فقط دون كشف بيانات اللاعبين الخاصة)
CREATE OR REPLACE FUNCTION public.get_owner_feature_usage_metrics()
RETURNS TABLE (
  feature_key TEXT,
  active_players_count BIGINT,
  total_entries_count BIGINT,
  active_kingdoms_count BIGINT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.is_system_owner(auth.uid()) THEN
    RAISE EXCEPTION 'Only platform owner can access aggregated feature usage metrics';
  END IF;

  RETURN QUERY
  SELECT
    v.feature_key,
    COUNT(DISTINCT v.owner_user_id)::BIGINT AS active_players_count,
    COUNT(v.id)::BIGINT AS total_entries_count,
    COUNT(DISTINCT v.kingdom_id)::BIGINT AS active_kingdoms_count
  FROM public.player_feature_values v
  GROUP BY v.feature_key
  ORDER BY total_entries_count DESC;
END;
$$;

-- 5. RPC مقارنة لاعبين مع فرض الصلاحيات على كل جانب ومنع التسريب
CREATE OR REPLACE FUNCTION public.get_feature_comparison_scoped(
  p_kingdom_id UUID,
  p_feature_key TEXT,
  p_left_user_id UUID,
  p_right_user_id UUID
)
RETURNS TABLE (
  target_user_id UUID,
  access_state TEXT,
  canonical_value NUMERIC
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_caller UUID := auth.uid();
  v_target UUID;
  v_can_view BOOLEAN;
  v_val NUMERIC;
BEGIN
  IF v_caller IS NULL OR public.is_system_owner(v_caller) THEN
    RAISE EXCEPTION 'Unauthorized comparison caller';
  END IF;

  FOREACH v_target IN ARRAY ARRAY[p_left_user_id, p_right_user_id] LOOP
    IF v_target = v_caller THEN
      v_can_view := true;
    ELSE
      SELECT EXISTS (
        SELECT 1 FROM public.player_feature_grants g
        WHERE g.owner_user_id = v_target
          AND g.grantee_user_id = v_caller
          AND g.kingdom_id = p_kingdom_id
          AND g.feature_key = p_feature_key
          AND g.can_view = true
          AND g.explicit_deny = false
          AND g.revoked_at IS NULL
          AND (g.expires_at IS NULL OR g.expires_at > now())
      ) AND NOT EXISTS (
        SELECT 1 FROM public.player_feature_grants d
        WHERE d.owner_user_id = v_target
          AND d.grantee_user_id = v_caller
          AND d.kingdom_id = p_kingdom_id
          AND d.feature_key = p_feature_key
          AND d.explicit_deny = true
          AND d.revoked_at IS NULL
          AND (d.expires_at IS NULL OR d.expires_at > now())
      ) INTO v_can_view;
    END IF;

    IF NOT v_can_view THEN
      target_user_id := v_target;
      access_state := 'blocked';
      canonical_value := NULL;
      RETURN NEXT;
    ELSE
      SELECT fv.canonical_value INTO v_val
      FROM public.player_feature_values fv
      WHERE fv.owner_user_id = v_target
        AND fv.kingdom_id = p_kingdom_id
        AND fv.feature_key = p_feature_key
        AND fv.context_type = 'general'
      ORDER BY fv.updated_at DESC
      LIMIT 1;

      target_user_id := v_target;
      access_state := CASE WHEN v_val IS NULL THEN 'not_entered' ELSE 'available' END;
      canonical_value := v_val;
      RETURN NEXT;
    END IF;
  END LOOP;
END;
$$;

-- 6. توسيع جدول القوالب والمنح بدعم الإصدارات ومصدر المنح
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'player_feature_grants'
  ) THEN
    ALTER TABLE public.player_feature_grants
      ADD COLUMN IF NOT EXISTS source_type TEXT NOT NULL DEFAULT 'individual',
      ADD COLUMN IF NOT EXISTS template_id TEXT,
      ADD COLUMN IF NOT EXISTS template_version INT;
  END IF;
END $$;

-- 7. تعبئة أولية لسجل علاقات الميزات
INSERT INTO public.feature_dependency_registry (
  feature_id, feature_key, parent_feature_id,
  player_ui_files, coordinator_ui_files, owner_ui_files,
  frontend_services, database_tables, database_functions,
  dependency_type, impact_description, registry_version
)
VALUES
  (
    'feat_gold_count', 'gold_count', NULL,
    ARRAY['lib/features/screens/gold_count_feature_screen.dart', 'lib/features/widgets/feature_shell_scaffold.dart', 'lib/features/widgets/workflow_action_menu.dart'],
    ARRAY['lib/coordinator/widgets/coordinator_feature_overview_panel.dart', 'lib/coordinator/screens/dynamic_table_designer_screen.dart'],
    ARRAY['lib/owner/screens/owner_dashboard_screen.dart'],
    ARRAY['lib/features/services/unified_feature_service.dart'],
    ARRAY['player_feature_values', 'player_feature_history', 'player_feature_privacy'],
    ARRAY['upsert_feature_value', 'get_feature_leaderboard_scoped', 'get_coordinator_feature_overview'],
    ARRAY['يملك بيانات الميزة', 'يعرض الميزة', 'يدخل بياناتها', 'يحفظ بياناتها', 'يفرض صلاحياتها', 'يعرض ترتيبها'],
    'الميزة المرجعية للذهب المرتبطة بكامل مسار الـ Workflow.', 1
  ),
  (
    'feat_player_troops', 'player_troops', NULL,
    ARRAY['lib/profile/screens/player_profile_screen.dart', 'lib/profile/widgets/player_army_section.dart', 'lib/features/widgets/workflow_action_menu.dart'],
    ARRAY['lib/coordinator/screens/coordinator_army_screen.dart'],
    ARRAY['lib/owner/screens/owner_dashboard_screen.dart'],
    ARRAY['lib/features/services/unified_feature_service.dart'],
    ARRAY['player_profiles', 'player_feature_values'],
    ARRAY['upsert_feature_value', 'get_coordinator_feature_overview'],
    ARRAY['يملك بيانات الميزة', 'يعرض الميزة', 'يدخل بياناتها', 'يستخدمها في الحرب'],
    'الميزة الأم للجيش وفروع المشاة والرماة والفرسان والعربات.', 1
  ),
  (
    'feat_super_12_infantry', 'super_12_infantry', 'infantry',
    ARRAY['lib/profile/widgets/player_army_section.dart', 'lib/features/widgets/workflow_action_menu.dart'],
    ARRAY['lib/coordinator/widgets/coordinator_feature_overview_panel.dart'],
    ARRAY['lib/owner/screens/owner_dashboard_screen.dart'],
    ARRAY['lib/features/services/unified_feature_service.dart'],
    ARRAY['player_feature_values', 'player_feature_history'],
    ARRAY['upsert_feature_value'],
    ARRAY['يملك بيانات الميزة', 'يعرض الميزة', 'يحفظ بياناتها'],
    'ميزة فرعية مضافة عبر Registry دون إعادة برمجة الوظائف المشتركة.', 1
  )
ON CONFLICT (feature_key) DO UPDATE SET
  parent_feature_id = EXCLUDED.parent_feature_id,
  player_ui_files = EXCLUDED.player_ui_files,
  coordinator_ui_files = EXCLUDED.coordinator_ui_files,
  owner_ui_files = EXCLUDED.owner_ui_files,
  frontend_services = EXCLUDED.frontend_services,
  database_tables = EXCLUDED.database_tables,
  database_functions = EXCLUDED.database_functions,
  dependency_type = EXCLUDED.dependency_type,
  impact_description = EXCLUDED.impact_description,
  last_verified_at = now();
