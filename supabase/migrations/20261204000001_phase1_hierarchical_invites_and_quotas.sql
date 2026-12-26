-- ============================================================================
-- Migration: 20261204000001_phase1_hierarchical_invites_and_quotas.sql
-- Purpose (Phase 1 — Hierarchical Invitations, Atomic Quotas & Strict RLS):
--   1. إنشاء جدول public.kingdom_quotas وتعبئته تلقائياً للممالك الحالية.
--   2. تحديث جدول public.invitations لدعم token_hash (SHA-256 لـ 32 بايت)،
--      target_email، invitation_type، status، ووسم الدعوات القديمة بـ expired.
--   3. دوال RPC ذرية بقفل FOR UPDATE:
--      - owner_create_kingdom_invitation
--      - owner_update_kingdom_quotas
--      - kingdom_owner_create_member_invitation
--      - revoke_invitation
--      - verify_invitation_token
--   4. سحب أي صلاحية INSERT/SELECT للمنسق على public.invitations في RLS.
-- ============================================================================

BEGIN;

-- 1. جدول حصص الممالك المستقل (kingdom_quotas)
CREATE TABLE IF NOT EXISTS public.kingdom_quotas (
    kingdom_id UUID PRIMARY KEY REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    max_total_accounts INT NOT NULL DEFAULT 200 CHECK (max_total_accounts >= 1),
    role_limits JSONB NOT NULL DEFAULT '{"kingdom_owner": 1, "coordinator": 10, "player": 189}'::jsonb,
    updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.kingdom_quotas ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "kingdom_quotas_select_scoped" ON public.kingdom_quotas;
CREATE POLICY "kingdom_quotas_select_scoped" ON public.kingdom_quotas
FOR SELECT TO authenticated
USING (
    public.is_system_owner(auth.uid())
    OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
);

DROP POLICY IF EXISTS "kingdom_quotas_manage_owner" ON public.kingdom_quotas;
CREATE POLICY "kingdom_quotas_manage_owner" ON public.kingdom_quotas
FOR ALL TO authenticated
USING (public.is_system_owner(auth.uid()))
WITH CHECK (public.is_system_owner(auth.uid()));

-- تعبئة الحصص تلقائياً للممالك الحالية بحيث لا يقل السقف عن عدد أعضائها الحاليين
INSERT INTO public.kingdom_quotas (kingdom_id, max_total_accounts, role_limits)
SELECT
    k.id,
    GREATEST(
        COALESCE(k.max_users, 200),
        (SELECT COUNT(*)::INT FROM public.kingdom_memberships km
         WHERE km.kingdom_id = k.id AND km.membership_status = 'active'),
        1
    ),
    jsonb_build_object(
        'kingdom_owner', 1,
        'coordinator', GREATEST(COALESCE(k.max_coordinators, 10), 1),
        'player', GREATEST(COALESCE(k.max_players, 189), 0)
    )
FROM public.kingdoms k
ON CONFLICT (kingdom_id) DO NOTHING;

-- 2. تحديث جدول الدعوات (public.invitations)
ALTER TABLE public.invitations
    ADD COLUMN IF NOT EXISTS token_hash TEXT,
    ADD COLUMN IF NOT EXISTS target_email TEXT,
    ADD COLUMN IF NOT EXISTS invitation_type TEXT NOT NULL DEFAULT 'member_invite'
        CHECK (invitation_type IN ('kingdom_owner_invite', 'member_invite')),
    ADD COLUMN IF NOT EXISTS target_kingdom_id UUID REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    ADD COLUMN IF NOT EXISTS target_kingdom_number INT,
    ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'consumed', 'revoked', 'expired')),
    ADD COLUMN IF NOT EXISTS consumed_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS consumed_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS idempotency_key TEXT;

-- مزامنة الحقول التاريخية دون حذف أي دعوات قديمة
UPDATE public.invitations
SET
    target_kingdom_id = COALESCE(target_kingdom_id, kingdom_id),
    target_kingdom_number = COALESCE(target_kingdom_number, kingdom_number),
    consumed_at = COALESCE(consumed_at, used_at),
    consumed_by = COALESCE(consumed_by, used_by),
    status = CASE
        WHEN used_at IS NOT NULL THEN 'consumed'
        WHEN revoked_at IS NOT NULL THEN 'revoked'
        WHEN expires_at <= now() THEN 'expired'
        -- وسم الدعوات القديمة (مثل 6 أرقام أو بدون token_hash بطول SHA-256) بحالة expired دون حذفها
        WHEN token_hash IS NULL OR length(btrim(token_hash)) < 64 THEN 'expired'
        ELSE 'active'
    END;

CREATE UNIQUE INDEX IF NOT EXISTS uq_invitations_token_hash
    ON public.invitations (token_hash)
    WHERE token_hash IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_invitations_idempotency_key
    ON public.invitations (idempotency_key)
    WHERE idempotency_key IS NOT NULL;

-- 3. جدول حفظ مفاتيح Idempotency لـ Edge Function accept-invitation
CREATE TABLE IF NOT EXISTS public.invitation_acceptance_idempotency (
    idempotency_key TEXT PRIMARY KEY,
    invitation_id UUID NOT NULL REFERENCES public.invitations(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    response_payload JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.invitation_acceptance_idempotency ENABLE ROW LEVEL SECURITY;

-- 4. سحب أي صلاحية للمنسق على public.invitations في RLS
DROP POLICY IF EXISTS "invitations_select_authorized" ON public.invitations;
DROP POLICY IF EXISTS "invitations_create_authorized" ON public.invitations;
DROP POLICY IF EXISTS "invitations_update_authorized" ON public.invitations;
DROP POLICY IF EXISTS "invitations_delete_authorized" ON public.invitations;

CREATE POLICY "invitations_select_authorized" ON public.invitations
FOR SELECT TO authenticated
USING (
    public.is_system_owner(auth.uid())
    OR (
        public.has_role('kingdom_owner', COALESCE(target_kingdom_id, kingdom_id), auth.uid())
        AND invitation_type = 'member_invite'
    )
);

CREATE POLICY "invitations_create_authorized" ON public.invitations
FOR INSERT TO authenticated
WITH CHECK (
    public.is_system_owner(auth.uid())
    OR (
        public.has_role('kingdom_owner', COALESCE(target_kingdom_id, kingdom_id), auth.uid())
        AND invitation_type = 'member_invite'
        AND target_role IN ('coordinator', 'player')
    )
);

CREATE POLICY "invitations_update_authorized" ON public.invitations
FOR UPDATE TO authenticated
USING (
    public.is_system_owner(auth.uid())
    OR (
        public.has_role('kingdom_owner', COALESCE(target_kingdom_id, kingdom_id), auth.uid())
        AND invitation_type = 'member_invite'
    )
);

-- 5. دالة التحقق من الرمز دون استهلاك (verify_invitation_token)
CREATE OR REPLACE FUNCTION public.verify_invitation_token(p_raw_token TEXT)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_hash TEXT;
    v_inv RECORD;
    v_kingdom RECORD;
BEGIN
    IF p_raw_token IS NULL OR length(btrim(p_raw_token)) < 16 THEN
        RETURN jsonb_build_object('valid', false, 'error', 'صيغة رمز الدعوة غير صالحة.');
    END IF;

    v_hash := encode(extensions.digest(btrim(p_raw_token), 'sha256'), 'hex');

    SELECT * INTO v_inv
    FROM public.invitations
    WHERE token_hash = v_hash
    LIMIT 1;

    IF NOT FOUND THEN
        RETURN jsonb_build_object('valid', false, 'error', 'رمز الدعوة غير موجود.');
    END IF;

    IF v_inv.status = 'consumed' OR v_inv.consumed_at IS NOT NULL THEN
        RETURN jsonb_build_object('valid', false, 'error', 'تم استخدام هذه الدعوة مسبقاً.');
    END IF;

    IF v_inv.status = 'revoked' OR v_inv.revoked_at IS NOT NULL THEN
        RETURN jsonb_build_object('valid', false, 'error', 'تم إلغاء هذه الدعوة.');
    END IF;

    IF v_inv.status = 'expired' OR v_inv.expires_at <= now() THEN
        RETURN jsonb_build_object('valid', false, 'error', 'انتهت صلاحية هذه الدعوة.');
    END IF;

    SELECT * INTO v_kingdom
    FROM public.kingdoms
    WHERE id = COALESCE(v_inv.target_kingdom_id, v_inv.kingdom_id);

    RETURN jsonb_build_object(
        'valid', true,
        'invitation_id', v_inv.id,
        'invitation_type', v_inv.invitation_type,
        'target_email', v_inv.target_email,
        'target_role', v_inv.target_role,
        'kingdom_id', COALESCE(v_inv.target_kingdom_id, v_inv.kingdom_id),
        'kingdom_number', COALESCE(v_inv.target_kingdom_number, v_kingdom.kingdom_number),
        'kingdom_name', COALESCE(v_inv.kingdom_name, v_kingdom.name),
        'expires_at', v_inv.expires_at
    );
END;
$$;

-- 6. RPC للأونر: إصدار دعوة قائد مملكة (owner_create_kingdom_invitation)
CREATE OR REPLACE FUNCTION public.owner_create_kingdom_invitation(
    p_kingdom_id UUID,
    p_target_email TEXT,
    p_ttl_hours INT DEFAULT 48
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_caller UUID;
    v_kingdom RECORD;
    v_raw_token TEXT;
    v_hash TEXT;
    v_inv_id UUID;
    v_expires TIMESTAMPTZ;
BEGIN
    v_caller := auth.uid();
    IF v_caller IS NULL OR NOT public.is_system_owner(v_caller) THEN
        RAISE EXCEPTION 'غير مصرح: إصدار دعوات قادة الممالك محصور بـ Owner فقط.';
    END IF;

    IF p_target_email IS NULL OR btrim(p_target_email) = '' THEN
        RAISE EXCEPTION 'البريد الإلكتروني المستهدف مطلوب لإصدار الدعوة.';
    END IF;

    SELECT * INTO v_kingdom FROM public.kingdoms WHERE id = p_kingdom_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'المملكة المستهدفة غير موجودة.';
    END IF;

    PERFORM 1 FROM public.kingdom_quotas WHERE kingdom_id = p_kingdom_id FOR UPDATE;

    v_raw_token := encode(extensions.gen_random_bytes(32), 'hex');
    v_hash := encode(extensions.digest(v_raw_token, 'sha256'), 'hex');
    v_expires := now() + make_interval(hours => GREATEST(1, LEAST(COALESCE(p_ttl_hours, 48), 720)));

    INSERT INTO public.invitations (
        code_hash,
        token_hash,
        target_email,
        invitation_type,
        kingdom_id,
        target_kingdom_id,
        target_kingdom_number,
        kingdom_number,
        kingdom_name,
        target_role,
        status,
        expires_at,
        created_by
    ) VALUES (
        v_hash,
        v_hash,
        lower(btrim(p_target_email)),
        'kingdom_owner_invite',
        p_kingdom_id,
        p_kingdom_id,
        v_kingdom.kingdom_number,
        v_kingdom.kingdom_number,
        v_kingdom.name,
        'kingdom_owner',
        'active',
        v_expires,
        v_caller
    )
    RETURNING id INTO v_inv_id;

    INSERT INTO public.security_audit_log (actor_id, action_type, target_type, target_id, details)
    VALUES (
        v_caller,
        'owner_create_kingdom_invitation',
        'invitation',
        v_inv_id::TEXT,
        jsonb_build_object('kingdom_id', p_kingdom_id, 'target_email', lower(btrim(p_target_email)))
    );

    RETURN jsonb_build_object(
        'invitation_id', v_inv_id,
        'raw_token', v_raw_token,
        'target_email', lower(btrim(p_target_email)),
        'kingdom_id', p_kingdom_id,
        'kingdom_number', v_kingdom.kingdom_number,
        'target_role', 'kingdom_owner',
        'expires_at', v_expires
    );
END;
$$;

-- 7. RPC للأونر: تحديث حصص المملكة (owner_update_kingdom_quotas)
CREATE OR REPLACE FUNCTION public.owner_update_kingdom_quotas(
    p_kingdom_id UUID,
    p_max_total_accounts INT,
    p_role_limits JSONB DEFAULT NULL
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_caller UUID;
    v_active_count INT := 0;
    v_limits JSONB;
BEGIN
    v_caller := auth.uid();
    IF v_caller IS NULL OR NOT public.is_system_owner(v_caller) THEN
        RAISE EXCEPTION 'غير مصرح: تعديل الحصص محصور بـ Owner فقط.';
    END IF;

    IF p_max_total_accounts < 1 THEN
        RAISE EXCEPTION 'الحد الأقصى للحسابات يجب أن يكون 1 على الأقل.';
    END IF;

    PERFORM 1 FROM public.kingdoms WHERE id = p_kingdom_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'المملكة غير موجودة.';
    END IF;

    v_limits := COALESCE(
        p_role_limits,
        jsonb_build_object('kingdom_owner', 1, 'coordinator', 10, 'player', GREATEST(p_max_total_accounts - 11, 0))
    );

    INSERT INTO public.kingdom_quotas (kingdom_id, max_total_accounts, role_limits, updated_by, updated_at)
    VALUES (p_kingdom_id, p_max_total_accounts, v_limits, v_caller, now())
    ON CONFLICT (kingdom_id) DO UPDATE
    SET max_total_accounts = EXCLUDED.max_total_accounts,
        role_limits = EXCLUDED.role_limits,
        updated_by = v_caller,
        updated_at = now();

    UPDATE public.kingdoms
    SET max_users = p_max_total_accounts,
        max_coordinators = COALESCE((v_limits->>'coordinator')::INT, max_coordinators),
        max_players = COALESCE((v_limits->>'player')::INT, max_players)
    WHERE id = p_kingdom_id;

    SELECT COUNT(*)::INT INTO v_active_count
    FROM public.kingdom_memberships
    WHERE kingdom_id = p_kingdom_id AND membership_status = 'active';

    RETURN jsonb_build_object(
        'kingdom_id', p_kingdom_id,
        'max_total_accounts', p_max_total_accounts,
        'active_accounts', v_active_count,
        'over_quota_warning', (v_active_count > p_max_total_accounts),
        'role_limits', v_limits
    );
END;
$$;

-- 8. RPC لقائد المملكة: إصدار دعوة عضو ذرياً (kingdom_owner_create_member_invitation)
CREATE OR REPLACE FUNCTION public.kingdom_owner_create_member_invitation(
    p_kingdom_id UUID,
    p_target_email TEXT,
    p_target_role TEXT DEFAULT 'player',
    p_ttl_hours INT DEFAULT 48
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_caller UUID;
    v_quota RECORD;
    v_kingdom RECORD;
    v_active_total INT := 0;
    v_pending_total INT := 0;
    v_active_role INT := 0;
    v_pending_role INT := 0;
    v_role_limit INT;
    v_raw_token TEXT;
    v_hash TEXT;
    v_inv_id UUID;
    v_expires TIMESTAMPTZ;
BEGIN
    v_caller := auth.uid();
    IF v_caller IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول.';
    END IF;

    IF NOT public.has_role('kingdom_owner', p_kingdom_id, v_caller) THEN
        RAISE EXCEPTION 'غير مصرح: إصدار دعوات الأعضاء محصور بقائد المملكة فقط (مرفوض للمنسق واللاعب).';
    END IF;

    IF p_target_role NOT IN ('coordinator', 'player') THEN
        RAISE EXCEPTION 'الدور المطلوب غير مدعوم لدعوات الأعضاء في النسخة الحالية.';
    END IF;

    IF p_target_email IS NULL OR btrim(p_target_email) = '' THEN
        RAISE EXCEPTION 'البريد الإلكتروني المستهدف مطلوب.';
    END IF;

    SELECT * INTO v_kingdom FROM public.kingdoms WHERE id = p_kingdom_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'المملكة غير موجودة.';
    END IF;

    SELECT * INTO v_quota FROM public.kingdom_quotas WHERE kingdom_id = p_kingdom_id FOR UPDATE;
    IF NOT FOUND THEN
        INSERT INTO public.kingdom_quotas (kingdom_id, max_total_accounts)
        VALUES (p_kingdom_id, COALESCE(v_kingdom.max_users, 200))
        RETURNING * INTO v_quota;
    END IF;

    -- قفل الدعوات القائمة لمنع التجاوز المتزامن
    PERFORM id FROM public.invitations
    WHERE COALESCE(target_kingdom_id, kingdom_id) = p_kingdom_id AND status = 'active'
    FOR UPDATE;

    SELECT COUNT(*)::INT INTO v_active_total
    FROM public.kingdom_memberships
    WHERE kingdom_id = p_kingdom_id AND membership_status = 'active';

    SELECT COUNT(*)::INT INTO v_pending_total
    FROM public.invitations
    WHERE COALESCE(target_kingdom_id, kingdom_id) = p_kingdom_id
      AND status = 'active'
      AND expires_at > now();

    IF (v_active_total + v_pending_total + 1) > v_quota.max_total_accounts THEN
        RAISE EXCEPTION 'تم استنفاد حصة المملكة الإجمالية (%/%).', (v_active_total + v_pending_total), v_quota.max_total_accounts;
    END IF;

    v_role_limit := (v_quota.role_limits->>p_target_role)::INT;
    IF v_role_limit IS NOT NULL THEN
        SELECT COUNT(DISTINCT user_id)::INT INTO v_active_role
        FROM public.user_roles
        WHERE scope_kingdom_id = p_kingdom_id AND role = p_target_role;

        SELECT COUNT(*)::INT INTO v_pending_role
        FROM public.invitations
        WHERE COALESCE(target_kingdom_id, kingdom_id) = p_kingdom_id
          AND status = 'active'
          AND expires_at > now()
          AND target_role = p_target_role;

        IF (v_active_role + v_pending_role + 1) > v_role_limit THEN
            RAISE EXCEPTION 'تم استنفاد حصة الدور (%) داخل المملكة (%/%).', p_target_role, (v_active_role + v_pending_role), v_role_limit;
        END IF;
    END IF;

    v_raw_token := encode(extensions.gen_random_bytes(32), 'hex');
    v_hash := encode(extensions.digest(v_raw_token, 'sha256'), 'hex');
    v_expires := now() + make_interval(hours => GREATEST(1, LEAST(COALESCE(p_ttl_hours, 48), 720)));

    INSERT INTO public.invitations (
        code_hash,
        token_hash,
        target_email,
        invitation_type,
        kingdom_id,
        target_kingdom_id,
        target_kingdom_number,
        kingdom_number,
        kingdom_name,
        target_role,
        status,
        expires_at,
        created_by
    ) VALUES (
        v_hash,
        v_hash,
        lower(btrim(p_target_email)),
        'member_invite',
        p_kingdom_id,
        p_kingdom_id,
        v_kingdom.kingdom_number,
        v_kingdom.kingdom_number,
        v_kingdom.name,
        p_target_role,
        'active',
        v_expires,
        v_caller
    )
    RETURNING id INTO v_inv_id;

    INSERT INTO public.security_audit_log (actor_id, action_type, target_type, target_id, details)
    VALUES (
        v_caller,
        'kingdom_owner_create_member_invitation',
        'invitation',
        v_inv_id::TEXT,
        jsonb_build_object('kingdom_id', p_kingdom_id, 'target_role', p_target_role, 'target_email', lower(btrim(p_target_email)))
    );

    RETURN jsonb_build_object(
        'invitation_id', v_inv_id,
        'raw_token', v_raw_token,
        'target_email', lower(btrim(p_target_email)),
        'kingdom_id', p_kingdom_id,
        'kingdom_number', v_kingdom.kingdom_number,
        'target_role', p_target_role,
        'expires_at', v_expires
    );
END;
$$;

-- 9. RPC لإلغاء الدعوة وتحرير الحصة (revoke_invitation)
CREATE OR REPLACE FUNCTION public.revoke_invitation(p_invitation_id UUID)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_caller UUID;
    v_inv RECORD;
    v_kd_id UUID;
BEGIN
    v_caller := auth.uid();
    IF v_caller IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول.';
    END IF;

    SELECT * INTO v_inv FROM public.invitations WHERE id = p_invitation_id FOR UPDATE;
    IF NOT FOUND THEN
        RETURN FALSE;
    END IF;

    v_kd_id := COALESCE(v_inv.target_kingdom_id, v_inv.kingdom_id);
    IF NOT (
        public.is_system_owner(v_caller)
        OR (public.has_role('kingdom_owner', v_kd_id, v_caller) AND v_inv.invitation_type = 'member_invite')
    ) THEN
        RAISE EXCEPTION 'غير مصرح بإلغاء هذه الدعوة.';
    END IF;

    IF v_inv.status <> 'active' THEN
        RETURN FALSE;
    END IF;

    UPDATE public.invitations
    SET status = 'revoked',
        revoked_at = now()
    WHERE id = p_invitation_id;

    INSERT INTO public.security_audit_log (actor_id, action_type, target_type, target_id, details)
    VALUES (v_caller, 'revoke_invitation', 'invitation', p_invitation_id::TEXT, jsonb_build_object('kingdom_id', v_kd_id));

    RETURN TRUE;
END;
$$;

REVOKE ALL ON FUNCTION public.verify_invitation_token(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.verify_invitation_token(TEXT) TO anon, authenticated;

REVOKE ALL ON FUNCTION public.owner_create_kingdom_invitation(UUID, TEXT, INT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.owner_create_kingdom_invitation(UUID, TEXT, INT) TO authenticated;

REVOKE ALL ON FUNCTION public.owner_update_kingdom_quotas(UUID, INT, JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.owner_update_kingdom_quotas(UUID, INT, JSONB) TO authenticated;

REVOKE ALL ON FUNCTION public.kingdom_owner_create_member_invitation(UUID, TEXT, TEXT, INT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.kingdom_owner_create_member_invitation(UUID, TEXT, TEXT, INT) TO authenticated;

REVOKE ALL ON FUNCTION public.revoke_invitation(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.revoke_invitation(UUID) TO authenticated;

COMMIT;
