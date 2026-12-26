-- Forward-only Migration: Phase 5 (Server-Side Progressive Login Rate Limiting, Multi-Session Registry & Revocation, Optimistic Concurrency)
-- Date: 2026-12-25
-- Note: Forward-only only. Do NOT edit or delete previous migrations.

BEGIN;

-- 1. جدول تقييد محاولات تسجيل الدخول من جهة الخادم (Progressive Rate Limiting)
-- يُفهرس بالبريد المطبّع (أو المعرّف) ولا يعتمد على الجلسة لمنع التجاوز بتغيير الجلسة أو مسح التخزين المحلي.
CREATE TABLE IF NOT EXISTS public.auth_login_rate_limits (
  identifier_hash TEXT PRIMARY KEY,
  failed_attempts INTEGER NOT NULL DEFAULT 0,
  first_failed_at_utc TIMESTAMPTZ,
  last_failed_at_utc TIMESTAMPTZ,
  locked_until_utc TIMESTAMPTZ,
  updated_at_utc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.auth_login_rate_limits ENABLE ROW LEVEL SECURITY;

-- منع القراءة أو التعديل المباشر من العميل (التعامل حصراً عبر دوال RPC SECURITY DEFINER)
DROP POLICY IF EXISTS phase5_login_rate_limits_deny_all ON public.auth_login_rate_limits;
CREATE POLICY phase5_login_rate_limits_deny_all
  ON public.auth_login_rate_limits
  AS RESTRICTIVE
  FOR ALL
  USING (FALSE)
  WITH CHECK (FALSE);

-- دالة فحص حالة التقييد قبل محاولة تسجيل الدخول
-- التقييد التدريجي بعد 10 محاولات فاشلة خلال نافذة 24 ساعة:
-- 10..11 => انتظار 1 دقيقة
-- 12..13 => انتظار 5 دقائق
-- 14     => انتظار 15 دقيقة
-- 15+    => انتظار 60 دقيقة (تصاعدي)
CREATE OR REPLACE FUNCTION public.check_login_rate_limit(p_identifier TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_norm TEXT := lower(trim(coalesce(p_identifier, '')));
  v_hash TEXT;
  v_row public.auth_login_rate_limits%ROWTYPE;
  v_now TIMESTAMPTZ := NOW();
  v_wait_seconds INTEGER := 0;
BEGIN
  IF v_norm = '' THEN
    RETURN jsonb_build_object(
      'allowed', TRUE,
      'failed_attempts', 0,
      'wait_seconds', 0
    );
  END IF;

  v_hash := encode(digest(v_norm, 'sha256'), 'hex');

  SELECT * INTO v_row
  FROM public.auth_login_rate_limits
  WHERE identifier_hash = v_hash;

  IF NOT FOUND THEN
    RETURN jsonb_build_object(
      'allowed', TRUE,
      'failed_attempts', 0,
      'wait_seconds', 0
    );
  END IF;

  -- تصفير النافذة إذا مر أكثر من 24 ساعة على آخر محاولة فاشلة
  IF v_row.last_failed_at_utc IS NOT NULL
     AND v_row.last_failed_at_utc < (v_now - interval '24 hours') THEN
    DELETE FROM public.auth_login_rate_limits WHERE identifier_hash = v_hash;
    RETURN jsonb_build_object(
      'allowed', TRUE,
      'failed_attempts', 0,
      'wait_seconds', 0
    );
  END IF;

  IF v_row.locked_until_utc IS NOT NULL AND v_row.locked_until_utc > v_now THEN
    v_wait_seconds := GREATEST(1, CEIL(EXTRACT(EPOCH FROM (v_row.locked_until_utc - v_now)))::INTEGER);
    RETURN jsonb_build_object(
      'allowed', FALSE,
      'failed_attempts', v_row.failed_attempts,
      'wait_seconds', v_wait_seconds,
      'locked_until_utc', v_row.locked_until_utc
    );
  END IF;

  RETURN jsonb_build_object(
    'allowed', TRUE,
    'failed_attempts', v_row.failed_attempts,
    'wait_seconds', 0
  );
END;
$$;

REVOKE ALL ON FUNCTION public.check_login_rate_limit(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.check_login_rate_limit(TEXT) TO anon, authenticated;

-- دالة تسجيل نتيجة محاولة تسجيل الدخول (نجاح أو فشل) مع تطبيق التقييد التدريجي بعد 10 محاولات
CREATE OR REPLACE FUNCTION public.record_login_attempt(
  p_identifier TEXT,
  p_success BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_norm TEXT := lower(trim(coalesce(p_identifier, '')));
  v_hash TEXT;
  v_now TIMESTAMPTZ := NOW();
  v_failed INTEGER := 0;
  v_backoff_seconds INTEGER := 0;
  v_locked_until TIMESTAMPTZ := NULL;
BEGIN
  IF v_norm = '' THEN
    RETURN jsonb_build_object('allowed', TRUE, 'failed_attempts', 0, 'wait_seconds', 0);
  END IF;

  v_hash := encode(digest(v_norm, 'sha256'), 'hex');

  IF p_success THEN
    DELETE FROM public.auth_login_rate_limits WHERE identifier_hash = v_hash;
    RETURN jsonb_build_object('allowed', TRUE, 'failed_attempts', 0, 'wait_seconds', 0);
  END IF;

  INSERT INTO public.auth_login_rate_limits (
    identifier_hash, failed_attempts, first_failed_at_utc, last_failed_at_utc, updated_at_utc
  ) VALUES (
    v_hash, 1, v_now, v_now, v_now
  )
  ON CONFLICT (identifier_hash) DO UPDATE SET
    failed_attempts = CASE
      WHEN public.auth_login_rate_limits.last_failed_at_utc < (v_now - interval '24 hours') THEN 1
      ELSE public.auth_login_rate_limits.failed_attempts + 1
    END,
    first_failed_at_utc = CASE
      WHEN public.auth_login_rate_limits.last_failed_at_utc < (v_now - interval '24 hours') THEN v_now
      ELSE COALESCE(public.auth_login_rate_limits.first_failed_at_utc, v_now)
    END,
    last_failed_at_utc = v_now,
    updated_at_utc = v_now
  RETURNING failed_attempts INTO v_failed;

  -- التقييد التدريجي بعد 10 محاولات فاشلة
  IF v_failed >= 15 THEN
    v_backoff_seconds := 3600; -- 60 دقيقة
  ELSIF v_failed = 14 THEN
    v_backoff_seconds := 900;  -- 15 دقيقة
  ELSIF v_failed >= 12 THEN
    v_backoff_seconds := 300;  -- 5 دقائق
  ELSIF v_failed >= 10 THEN
    v_backoff_seconds := 60;   -- 1 دقيقة
  END IF;

  IF v_backoff_seconds > 0 THEN
    v_locked_until := v_now + make_interval(secs => v_backoff_seconds);
    UPDATE public.auth_login_rate_limits
    SET locked_until_utc = v_locked_until,
        updated_at_utc = v_now
    WHERE identifier_hash = v_hash;
  END IF;

  RETURN jsonb_build_object(
    'allowed', v_backoff_seconds = 0,
    'failed_attempts', v_failed,
    'wait_seconds', v_backoff_seconds,
    'locked_until_utc', v_locked_until
  );
END;
$$;

REVOKE ALL ON FUNCTION public.record_login_attempt(TEXT, BOOLEAN) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.record_login_attempt(TEXT, BOOLEAN) TO anon, authenticated;

-- 2. جدول إدارة جلسات المستخدم المتعددة (تسجيل، إلغاء، انتهاء صلاحية)
CREATE TABLE IF NOT EXISTS public.user_sessions_registry (
  session_token TEXT PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  device_label TEXT,
  created_at_utc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  last_seen_at_utc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at_utc TIMESTAMPTZ NOT NULL DEFAULT (NOW() + interval '12 hours'),
  revoked_at_utc TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_usr_sessions_user_active
  ON public.user_sessions_registry (user_id, revoked_at_utc, expires_at_utc DESC);

ALTER TABLE public.user_sessions_registry ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS phase5_user_sessions_own_select ON public.user_sessions_registry;
CREATE POLICY phase5_user_sessions_own_select
  ON public.user_sessions_registry
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS phase5_user_sessions_own_update ON public.user_sessions_registry;
CREATE POLICY phase5_user_sessions_own_update
  ON public.user_sessions_registry
  FOR UPDATE
  TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS phase5_user_sessions_own_insert ON public.user_sessions_registry;
CREATE POLICY phase5_user_sessions_own_insert
  ON public.user_sessions_registry
  FOR INSERT
  TO authenticated
  WITH CHECK (user_id = auth.uid());

-- دالة إلغاء جلسة محددة أو كل الجلسات الأخرى للمستخدم الحالي
CREATE OR REPLACE FUNCTION public.revoke_user_session(
  p_session_token TEXT DEFAULT NULL,
  p_revoke_all_others BOOLEAN DEFAULT FALSE,
  p_keep_session_token TEXT DEFAULT NULL
)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_count INTEGER := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;

  IF p_revoke_all_others THEN
    UPDATE public.user_sessions_registry
    SET revoked_at_utc = NOW()
    WHERE user_id = v_uid
      AND revoked_at_utc IS NULL
      AND (p_keep_session_token IS NULL OR session_token <> p_keep_session_token);
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
  END IF;

  IF p_session_token IS NOT NULL THEN
    UPDATE public.user_sessions_registry
    SET revoked_at_utc = NOW()
    WHERE user_id = v_uid
      AND session_token = p_session_token
      AND revoked_at_utc IS NULL;
    GET DIAGNOSTICS v_count = ROW_COUNT;
  END IF;

  RETURN v_count;
END;
$$;

REVOKE ALL ON FUNCTION public.revoke_user_session(TEXT, BOOLEAN, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.revoke_user_session(TEXT, BOOLEAN, TEXT) TO authenticated;

COMMIT;
