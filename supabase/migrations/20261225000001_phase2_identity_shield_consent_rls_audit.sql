-- Forward-only Migration: Phase 2 (Identity, Kingdom Join Toggle, Shield/Anti-Spy, War Consent Lock, RLS & Audit)
-- Date: 2026-12-25
-- Note: Never edit or delete previous migrations.

BEGIN;

-- 1. الهوية الداخلية الثابتة (internal_player_id)، الهيبة (prestige_level)، ومضاد التجسس (anti_spy_expires_at)
ALTER TABLE IF EXISTS public.player_castles
  ADD COLUMN IF NOT EXISTS internal_player_id UUID NOT NULL DEFAULT gen_random_uuid(),
  ADD COLUMN IF NOT EXISTS prestige_level INTEGER CHECK (prestige_level IS NULL OR (prestige_level BETWEEN 1 AND 10)),
  ADD COLUMN IF NOT EXISTS anti_spy_expires_at TIMESTAMPTZ;

CREATE UNIQUE INDEX IF NOT EXISTS idx_player_castles_internal_player_id
  ON public.player_castles (internal_player_id);

-- 2. إعدادات المملكة: فتح/إغلاق طلبات الانضمام وحدود الماكس
ALTER TABLE IF EXISTS public.kingdoms
  ADD COLUMN IF NOT EXISTS join_requests_open BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS max_castle_level INTEGER NOT NULL DEFAULT 30 CHECK (max_castle_level BETWEEN 1 AND 30),
  ADD COLUMN IF NOT EXISTS max_prestige_level INTEGER NOT NULL DEFAULT 10 CHECK (max_prestige_level BETWEEN 1 AND 10),
  ADD COLUMN IF NOT EXISTS max_glory_level INTEGER NOT NULL DEFAULT 70 CHECK (max_glory_level BETWEEN 1 AND 70),
  ADD COLUMN IF NOT EXISTS max_prince_level INTEGER NOT NULL DEFAULT 110 CHECK (max_prince_level BETWEEN 1 AND 110);

-- 3. قفل موافقة الحرب حتى انتهاء الحرب (#9 / OP-07)
ALTER TABLE IF EXISTS public.feature_hierarchical_rules
  ADD COLUMN IF NOT EXISTS locked_war_id TEXT,
  ADD COLUMN IF NOT EXISTS pending_revoke_after_war BOOLEAN NOT NULL DEFAULT FALSE;

-- 4. عزل Owner عن مخزون القلاع (D-05) في RLS
ALTER TABLE IF EXISTS public.player_castles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS phase2_player_castles_owner_isolation ON public.player_castles;
CREATE POLICY phase2_player_castles_owner_isolation
  ON public.player_castles
  AS RESTRICTIVE
  FOR SELECT
  USING (
    NOT EXISTS (
      SELECT 1 FROM public.user_roles ur
      WHERE ur.user_id = auth.uid()
        AND ur.role = 'owner'
    )
  );

-- 5. دالة وتريغر تدقيق التعديلات (من عدّل ومتى) على القلاع والموافقات
CREATE OR REPLACE FUNCTION public.log_phase2_audit_event()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.security_audit_log (
    actor_user_id,
    action,
    target_table,
    target_id,
    details,
    created_at
  ) VALUES (
    auth.uid(),
    TG_OP || '_' || TG_TABLE_NAME,
    TG_TABLE_NAME,
    COALESCE(NEW.id::text, OLD.id::text),
    jsonb_build_object(
      'kingdom_id', COALESCE(to_jsonb(NEW)->>'kingdom_id', to_jsonb(OLD)->>'kingdom_id'),
      'edited_at_utc', NOW()
    ),
    NOW()
  );
  RETURN COALESCE(NEW, OLD);
EXCEPTION
  WHEN undefined_table THEN
    RETURN COALESCE(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_player_castles_phase2 ON public.player_castles;
CREATE TRIGGER trg_audit_player_castles_phase2
  AFTER INSERT OR UPDATE ON public.player_castles
  FOR EACH ROW EXECUTE FUNCTION public.log_phase2_audit_event();

DROP TRIGGER IF EXISTS trg_audit_feature_rules_phase2 ON public.feature_hierarchical_rules;
CREATE TRIGGER trg_audit_feature_rules_phase2
  AFTER INSERT OR UPDATE ON public.feature_hierarchical_rules
  FOR EACH ROW EXECUTE FUNCTION public.log_phase2_audit_event();

COMMIT;
