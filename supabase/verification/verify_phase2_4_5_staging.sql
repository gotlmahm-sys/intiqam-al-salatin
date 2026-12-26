-- ============================================================================
-- Staging Verification Script: Phases 2, 4, and 5 Migrations
-- Targets (in mandatory dependency order):
--   1. supabase/migrations/20261225000001_phase2_identity_shield_consent_rls_audit.sql
--   2. supabase/migrations/20261225000002_phase4_war_post_feedback_march_audit_and_shield_rls.sql
--   3. supabase/migrations/20261225000003_phase5_server_rate_limit_sessions_concurrency.sql
--
-- Usage: Run ONLY against an isolated Supabase Staging / local test database.
-- NEVER run against Supabase Live without explicit owner approval.
-- ============================================================================

BEGIN;

-- 1. التحقق من وجود الأعمدة والجداول والدوال المستحدثة
SELECT
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'player_castles' AND column_name = 'internal_player_id'
  ) AS has_internal_player_id,
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'kingdoms' AND column_name = 'join_requests_open'
  ) AS has_join_requests_open,
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'feature_hierarchical_rules' AND column_name = 'locked_war_id'
  ) AS has_war_consent_lock,
  EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'war_post_feedback'
  ) AS has_war_post_feedback,
  EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'war_march_audit_logs'
  ) AS has_war_march_audit_logs,
  EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'auth_login_rate_limits'
  ) AS has_auth_login_rate_limits,
  EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'user_sessions_registry'
  ) AS has_user_sessions_registry;

-- 2. التحقق من تفعيل RLS على جميع الجداول الحساسة
SELECT
  relname AS table_name,
  relrowsecurity AS rls_enabled
FROM pg_class
WHERE relnamespace = 'public'::regnamespace
  AND relname IN (
    'player_castles',
    'war_post_feedback',
    'war_march_audit_logs',
    'auth_login_rate_limits',
    'user_sessions_registry'
  )
ORDER BY relname;

-- 3. اختبار التقييد التدريجي لتسجيل الدخول (Progressive Rate Limiting) بعد 10 محاولات
DO $$
DECLARE
  v_res JSONB;
  i INTEGER;
BEGIN
  PERFORM public.record_login_attempt('staging.probe@example.com', TRUE);
  FOR i IN 1..9 LOOP
    v_res := public.record_login_attempt('staging.probe@example.com', FALSE);
    IF (v_res->>'allowed')::boolean IS NOT TRUE THEN
      RAISE EXCEPTION 'Expected allowed=true at attempt %', i;
    END IF;
  END LOOP;

  -- المحاولة العاشرة يجب أن تفعّل القفل التدريجي (60 ثانية)
  v_res := public.record_login_attempt('staging.probe@example.com', FALSE);
  IF (v_res->>'allowed')::boolean IS NOT FALSE OR (v_res->>'wait_seconds')::int <> 60 THEN
    RAISE EXCEPTION 'Expected progressive lockout 60s at attempt 10, got %', v_res;
  END IF;

  -- تنظيف سجل الفحص
  PERFORM public.record_login_attempt('staging.probe@example.com', TRUE);
END $$;

-- 4. اختبار عزل RLS باستخدام أدوار مختلفة (Owner vs Player) داخل المعاملة
-- ملاحظة: يتطلب وجود مستخدمين تجريبيين في auth.users و user_roles / kingdom_memberships على Staging
-- مثال محاكاة هوية Owner عبر set_config('request.jwt.claims', ...):
-- SELECT set_config('request.jwt.claims', '{"sub":"<OWNER_UUID>","role":"authenticated"}', true);
-- SET LOCAL ROLE authenticated;
-- SELECT count(*) FROM public.player_castles; -- يجب أن يرجع 0 صفوف بسبب phase2_player_castles_owner_isolation
-- SELECT count(*) FROM public.war_post_feedback; -- يجب أن يرجع 0 صفوف بسبب phase4_feedback_owner_isolation
-- RESET ROLE;

ROLLBACK;
