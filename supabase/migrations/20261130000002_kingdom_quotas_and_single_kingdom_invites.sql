-- ============================================================================
-- Migration: 20261130000002_kingdom_quotas_and_single_kingdom_invites.sql
-- Purpose (Phase 2 — Operational Roles, Single-Kingdom, Quotas & Invitations):
--   1. توسيع نطاق kingdom_number (>= 1) وإضافة حصص الممالك وإعداد صلاحية الدعوات.
--   2. دعم دور 'kingdom_owner' في جدول public.invitations.
--   3. فرض قيد المملكة الواحدة النشطة للعضويات التشغيلية (Kingdom Owner / Coordinator / Player).
--   4. دوال RPC ذرية بقفل FOR UPDATE:
--      - owner_upsert_kingdom
--      - get_kingdom_quota_usage
--      - create_invitation_with_quota (حجز المقعد بالدعوة النشطة)
--      - validate_invitation_code (فحص مسبق قبل التسجيل)
--      - redeem_invitation_code (استهلاك ذري + ربط Kingdom Owner بالمملكة)
--      - redeem_invitation_for_new_user (للاستخدام الآمن من Edge Function مع تعويض الفشل)
-- ============================================================================

BEGIN;

-- 1. توسيع نطاق أرقام الممالك وإضافة أعمدة الحصص على public.kingdoms
ALTER TABLE public.kingdoms
    DROP CONSTRAINT IF EXISTS kingdoms_kingdom_number_check;

ALTER TABLE public.kingdoms
    ADD CONSTRAINT kingdoms_kingdom_number_check CHECK (kingdom_number >= 1);

ALTER TABLE public.kingdoms
    ADD COLUMN IF NOT EXISTS max_users INT NOT NULL DEFAULT 200 CHECK (max_users >= 1),
    ADD COLUMN IF NOT EXISTS max_coordinators INT NOT NULL DEFAULT 10 CHECK (max_coordinators >= 1),
    ADD COLUMN IF NOT EXISTS max_players INT NOT NULL DEFAULT 190 CHECK (max_players >= 0),
    ADD COLUMN IF NOT EXISTS max_active_invitations INT NOT NULL DEFAULT 50 CHECK (max_active_invitations >= 1),
    ADD COLUMN IF NOT EXISTS default_invite_ttl_hours INT NOT NULL DEFAULT 168 CHECK (default_invite_ttl_hours BETWEEN 1 AND 720),
    ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;

-- 2. تحديث قيد target_role في invitations ليشمل 'kingdom_owner'
ALTER TABLE public.invitations
    DROP CONSTRAINT IF EXISTS invitations_target_role_check;

ALTER TABLE public.invitations
    ADD CONSTRAINT invitations_target_role_check CHECK (target_role IN (
        'kingdom_owner',
        'coordinator',
        'assistant',
        'assistant_coordinator',
        'player',
        'temp_player',
        'temporary_player',
        'external_player',
        'temporary_external'
    ));

-- 3. قيد المملكة الواحدة النشطة للمستخدمين التشغيليين (يمنع انتماء عضو لأكثر من مملكة نشطة)
CREATE UNIQUE INDEX IF NOT EXISTS uq_single_active_kingdom_per_user
    ON public.kingdom_memberships (user_id)
    WHERE membership_status = 'active';

-- 4. دالة حساب الحصص والمحجوز والمستهلك للمملكة
CREATE OR REPLACE FUNCTION public.get_kingdom_quota_usage(p_kingdom_id UUID)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_caller UUID;
    v_kingdom RECORD;
    v_reg_users INT := 0;
    v_reg_coords INT := 0;
    v_reg_players INT := 0;
    v_res_active INT := 0;
    v_res_coords INT := 0;
    v_res_players INT := 0;
    v_consumed INT := 0;
    v_revoked_or_expired INT := 0;
BEGIN
    v_caller := auth.uid();
    IF v_caller IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول لاستعراض حصص المملكة';
    END IF;

    SELECT * INTO v_kingdom FROM public.kingdoms WHERE id = p_kingdom_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'المملكة غير موجودة';
    END IF;

    IF NOT (
        public.is_system_owner(v_caller)
        OR public.has_role('kingdom_owner', p_kingdom_id, v_caller)
        OR public.has_role('coordinator', p_kingdom_id, v_caller)
    ) THEN
        RAISE EXCEPTION 'غير مصرح لك بالاطلاع على حصص هذه المملكة';
    END IF;

    SELECT COUNT(*) INTO v_reg_users
    FROM public.kingdom_memberships
    WHERE kingdom_id = p_kingdom_id AND membership_status = 'active';

    SELECT COUNT(DISTINCT user_id) INTO v_reg_coords
    FROM public.user_roles
    WHERE scope_kingdom_id = p_kingdom_id AND role = 'coordinator';

    SELECT COUNT(DISTINCT user_id) INTO v_reg_players
    FROM public.user_roles
    WHERE scope_kingdom_id = p_kingdom_id AND role = 'player';

    SELECT
        COUNT(*) FILTER (WHERE used_at IS NULL AND revoked_at IS NULL AND expires_at > now()),
        COUNT(*) FILTER (WHERE used_at IS NULL AND revoked_at IS NULL AND expires_at > now() AND target_role = 'coordinator'),
        COUNT(*) FILTER (WHERE used_at IS NULL AND revoked_at IS NULL AND expires_at > now() AND target_role = 'player'),
        COUNT(*) FILTER (WHERE used_at IS NOT NULL),
        COUNT(*) FILTER (WHERE used_at IS NULL AND (revoked_at IS NOT NULL OR expires_at <= now()))
    INTO v_res_active, v_res_coords, v_res_players, v_consumed, v_revoked_or_expired
    FROM public.invitations
    WHERE kingdom_id = p_kingdom_id;

    RETURN jsonb_build_object(
        'kingdom_id', p_kingdom_id,
        'kingdom_number', v_kingdom.kingdom_number,
        'max_users', v_kingdom.max_users,
        'max_coordinators', v_kingdom.max_coordinators,
        'max_players', v_kingdom.max_players,
        'max_active_invitations', v_kingdom.max_active_invitations,
        'default_invite_ttl_hours', v_kingdom.default_invite_ttl_hours,
        'registered_users', v_reg_users,
        'registered_coordinators', v_reg_coords,
        'registered_players', v_reg_players,
        'reserved_active_invites', v_res_active,
        'reserved_coordinator_invites', v_res_coords,
        'reserved_player_invites', v_res_players,
        'consumed_invites', v_consumed,
        'revoked_or_expired_invites', v_revoked_or_expired
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_kingdom_quota_usage(UUID) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.get_kingdom_quota_usage(UUID) TO authenticated;

-- 5. دالة إنشاء وتحديث المملكة والحصص بواسطة Owner فقط
CREATE OR REPLACE FUNCTION public.owner_upsert_kingdom(
    p_kingdom_number INT,
    p_name TEXT,
    p_max_users INT DEFAULT 200,
    p_max_coordinators INT DEFAULT 10,
    p_max_players INT DEFAULT 190,
    p_max_active_invitations INT DEFAULT 50,
    p_default_invite_ttl_hours INT DEFAULT 168,
    p_is_active BOOLEAN DEFAULT TRUE
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_caller UUID;
    v_row RECORD;
BEGIN
    v_caller := auth.uid();
    IF v_caller IS NULL OR NOT public.is_system_owner(v_caller) THEN
        RAISE EXCEPTION 'غير مصرح: إنشاء وتعديل الممالك والحصص محصور بـ Owner فقط';
    END IF;

    INSERT INTO public.kingdoms (
        kingdom_number,
        name,
        max_users,
        max_coordinators,
        max_players,
        max_active_invitations,
        default_invite_ttl_hours,
        is_active
    ) VALUES (
        p_kingdom_number,
        p_name,
        p_max_users,
        p_max_coordinators,
        p_max_players,
        p_max_active_invitations,
        p_default_invite_ttl_hours,
        p_is_active
    )
    ON CONFLICT (kingdom_number) DO UPDATE SET
        name = EXCLUDED.name,
        max_users = EXCLUDED.max_users,
        max_coordinators = EXCLUDED.max_coordinators,
        max_players = EXCLUDED.max_players,
        max_active_invitations = EXCLUDED.max_active_invitations,
        default_invite_ttl_hours = EXCLUDED.default_invite_ttl_hours,
        is_active = EXCLUDED.is_active,
        updated_at = now()
    RETURNING * INTO v_row;

    INSERT INTO public.security_audit_log (
        actor_id, actor_role, action, target_entity, target_id, details
    ) VALUES (
        v_caller,
        'owner',
        'OWNER_UPSERT_KINGDOM',
        'kingdoms',
        v_row.id::text,
        jsonb_build_object(
            'kingdom_number', v_row.kingdom_number,
            'max_users', v_row.max_users,
            'max_coordinators', v_row.max_coordinators,
            'max_players', v_row.max_players,
            'max_active_invitations', v_row.max_active_invitations
        )
    );

    RETURN jsonb_build_object(
        'id', v_row.id,
        'kingdom_number', v_row.kingdom_number,
        'name', v_row.name,
        'max_users', v_row.max_users,
        'max_coordinators', v_row.max_coordinators,
        'max_players', v_row.max_players,
        'max_active_invitations', v_row.max_active_invitations,
        'default_invite_ttl_hours', v_row.default_invite_ttl_hours,
        'is_active', v_row.is_active
    );
END;
$$;

REVOKE ALL ON FUNCTION public.owner_upsert_kingdom(INT, TEXT, INT, INT, INT, INT, INT, BOOLEAN) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.owner_upsert_kingdom(INT, TEXT, INT, INT, INT, INT, INT, BOOLEAN) TO authenticated;

-- 6. دالة ذرية لإنشاء كود دعوة مع حجز مقعد وفحص الحصة بقفل FOR UPDATE
CREATE OR REPLACE FUNCTION public.create_invitation_with_quota(
    p_kingdom_id UUID,
    p_target_role TEXT,
    p_code_hash TEXT,
    p_expires_at TIMESTAMPTZ DEFAULT NULL,
    p_is_instant_token BOOLEAN DEFAULT FALSE,
    p_target_coordinator_id UUID DEFAULT NULL
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_caller UUID;
    v_is_owner BOOLEAN;
    v_is_ko BOOLEAN := FALSE;
    v_kingdom RECORD;
    v_reg_users INT := 0;
    v_reg_role INT := 0;
    v_res_active INT := 0;
    v_res_role INT := 0;
    v_effective_expires TIMESTAMPTZ;
    v_invite_id UUID;
BEGIN
    v_caller := auth.uid();
    IF v_caller IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول لإنشاء أكواد الدعوة';
    END IF;

    -- حصر الأدوار التشغيلية المعتمدة فقط في الدعوات الجديدة
    IF p_target_role NOT IN ('kingdom_owner', 'coordinator', 'player') THEN
        RAISE EXCEPTION 'الدور المستهدف (%) غير متاح في التشغيل الحالي', p_target_role;
    END IF;

    -- قفل صف المملكة لمنع تجاوز الحصص المتزامن
    SELECT * INTO v_kingdom
    FROM public.kingdoms
    WHERE id = p_kingdom_id
    FOR UPDATE;

    IF NOT FOUND OR NOT v_kingdom.is_active THEN
        RAISE EXCEPTION 'المملكة غير موجودة أو موقوفة';
    END IF;

    v_is_owner := public.is_system_owner(v_caller);
    v_is_ko := public.has_role('kingdom_owner', p_kingdom_id, v_caller);

    IF p_target_role = 'kingdom_owner' THEN
        IF NOT v_is_owner THEN
            RAISE EXCEPTION 'غير مصرح: إنشاء دعوة قائد المملكة محصور بـ Owner فقط';
        END IF;
        IF v_kingdom.kingdom_owner_id IS NOT NULL THEN
            RAISE EXCEPTION 'هذه المملكة لديها قائد معتمد بالفعل';
        END IF;
    ELSE
        IF NOT (v_is_ko OR v_is_owner) THEN
            RAISE EXCEPTION 'غير مصرح: إنشاء دعوات المنسقين واللاعبين محصور بقائد المملكة';
        END IF;
    END IF;

    SELECT COUNT(*) INTO v_res_active
    FROM public.invitations
    WHERE kingdom_id = p_kingdom_id
      AND used_at IS NULL
      AND revoked_at IS NULL
      AND expires_at > now();

    IF v_res_active >= v_kingdom.max_active_invitations THEN
        RAISE EXCEPTION 'تم بلوغ الحد الأقصى للدعوات النشطة المسموحة للمملكة (%)', v_kingdom.max_active_invitations;
    END IF;

    SELECT COUNT(*) INTO v_reg_users
    FROM public.kingdom_memberships
    WHERE kingdom_id = p_kingdom_id AND membership_status = 'active';

    IF (v_reg_users + v_res_active) >= v_kingdom.max_users THEN
        RAISE EXCEPTION 'تم بلوغ الحد الأقصى لإجمالي المستخدمين والمقاعد المحجوزة بالمملكة (%)', v_kingdom.max_users;
    END IF;

    IF p_target_role = 'coordinator' THEN
        SELECT COUNT(DISTINCT user_id) INTO v_reg_role
        FROM public.user_roles WHERE scope_kingdom_id = p_kingdom_id AND role = 'coordinator';
        SELECT COUNT(*) INTO v_res_role
        FROM public.invitations
        WHERE kingdom_id = p_kingdom_id AND target_role = 'coordinator'
          AND used_at IS NULL AND revoked_at IS NULL AND expires_at > now();
        IF (v_reg_role + v_res_role) >= v_kingdom.max_coordinators THEN
            RAISE EXCEPTION 'تم بلوغ حصة المنسقين للمملكة (%)', v_kingdom.max_coordinators;
        END IF;
    ELSIF p_target_role = 'player' THEN
        SELECT COUNT(DISTINCT user_id) INTO v_reg_role
        FROM public.user_roles WHERE scope_kingdom_id = p_kingdom_id AND role = 'player';
        SELECT COUNT(*) INTO v_res_role
        FROM public.invitations
        WHERE kingdom_id = p_kingdom_id AND target_role = 'player'
          AND used_at IS NULL AND revoked_at IS NULL AND expires_at > now();
        IF (v_reg_role + v_res_role) >= v_kingdom.max_players THEN
            RAISE EXCEPTION 'تم بلوغ حصة اللاعبين للمملكة (%)', v_kingdom.max_players;
        END IF;
    END IF;

    v_effective_expires := COALESCE(
        p_expires_at,
        now() + make_interval(hours => v_kingdom.default_invite_ttl_hours)
    );

    INSERT INTO public.invitations (
        invitation_code_hash,
        created_by,
        target_role,
        kingdom_id,
        target_coordinator_id,
        expires_at,
        is_instant_token
    ) VALUES (
        p_code_hash,
        v_caller,
        p_target_role,
        p_kingdom_id,
        p_target_coordinator_id,
        v_effective_expires,
        p_is_instant_token
    )
    RETURNING id INTO v_invite_id;

    INSERT INTO public.security_audit_log (
        actor_id, actor_role, action, target_entity, target_id, details
    ) VALUES (
        v_caller,
        CASE WHEN v_is_owner THEN 'owner' ELSE 'kingdom_owner' END,
        'CREATE_INVITATION_WITH_QUOTA',
        'invitations',
        v_invite_id::text,
        jsonb_build_object('kingdom_id', p_kingdom_id, 'target_role', p_target_role, 'expires_at', v_effective_expires)
    );

    RETURN jsonb_build_object(
        'id', v_invite_id,
        'kingdom_id', p_kingdom_id,
        'target_role', p_target_role,
        'expires_at', v_effective_expires
    );
END;
$$;

REVOKE ALL ON FUNCTION public.create_invitation_with_quota(UUID, TEXT, TEXT, TIMESTAMPTZ, BOOLEAN, UUID) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.create_invitation_with_quota(UUID, TEXT, TEXT, TIMESTAMPTZ, BOOLEAN, UUID) TO authenticated;

-- 7. دالة فحص صلاحية الكود قبل بدء إنشاء الحساب
CREATE OR REPLACE FUNCTION public.validate_invitation_code(p_raw_code TEXT)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_code_hash TEXT;
    v_invite RECORD;
    v_kingdom RECORD;
BEGIN
    v_code_hash := encode(digest(trim(p_raw_code), 'sha256'), 'hex');

    SELECT * INTO v_invite
    FROM public.invitations
    WHERE invitation_code_hash = v_code_hash;

    IF NOT FOUND THEN
        RETURN jsonb_build_object('valid', false, 'error', 'رمز الدعوة غير صحيح أو غير موجود');
    END IF;
    IF v_invite.revoked_at IS NOT NULL THEN
        RETURN jsonb_build_object('valid', false, 'error', 'تم إلغاء هذا الرمز ولم يعد صالحاً');
    END IF;
    IF v_invite.used_at IS NOT NULL THEN
        RETURN jsonb_build_object('valid', false, 'error', 'تم استخدام هذا الرمز مسبقاً ولا يمكن إعادة استخدامه');
    END IF;
    IF v_invite.expires_at <= now() THEN
        RETURN jsonb_build_object('valid', false, 'error', 'انتهت صلاحية هذا الرمز');
    END IF;
    IF v_invite.target_role NOT IN ('kingdom_owner', 'coordinator', 'player') THEN
        RETURN jsonb_build_object('valid', false, 'error', 'الدور المرتبط بهذه الدعوة غير متاح حالياً');
    END IF;

    IF v_invite.kingdom_id IS NOT NULL THEN
        SELECT * INTO v_kingdom FROM public.kingdoms WHERE id = v_invite.kingdom_id;
        IF NOT FOUND OR NOT v_kingdom.is_active THEN
            RETURN jsonb_build_object('valid', false, 'error', 'المملكة المرتبطة بهذا الرمز غير نشطة');
        END IF;
    END IF;

    RETURN jsonb_build_object(
        'valid', true,
        'target_role', v_invite.target_role,
        'kingdom_id', v_invite.kingdom_id,
        'kingdom_number', v_kingdom.kingdom_number,
        'kingdom_name', v_kingdom.name,
        'expires_at', v_invite.expires_at
    );
END;
$$;

REVOKE ALL ON FUNCTION public.validate_invitation_code(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.validate_invitation_code(TEXT) TO anon, authenticated;

-- 8. دالة الاستهلاك الذري لمستخدم محدد (تستخدمها redeem_invitation_code و Edge Function)
CREATE OR REPLACE FUNCTION public.redeem_invitation_for_user(p_raw_code TEXT, p_user_id UUID)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_code_hash TEXT;
    v_invite RECORD;
    v_kingdom RECORD;
    v_other_kingdom UUID;
    v_reg_users INT := 0;
BEGIN
    IF p_user_id IS NULL THEN
        RAISE EXCEPTION 'معرف المستخدم مطلوب لاستهلاك الدعوة';
    END IF;

    v_code_hash := encode(digest(trim(p_raw_code), 'sha256'), 'hex');

    SELECT * INTO v_invite
    FROM public.invitations
    WHERE invitation_code_hash = v_code_hash
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'رمز الدعوة أو الربط غير صحيح أو غير موجود';
    END IF;
    IF v_invite.revoked_at IS NOT NULL THEN
        RAISE EXCEPTION 'تم إلغاء هذا الرمز ولم يعد صالحاً للاستخدام';
    END IF;
    IF v_invite.used_at IS NOT NULL THEN
        RAISE EXCEPTION 'تم استخدام هذا الرمز مسبقاً ولا يمكن إعادة استخدامه';
    END IF;
    IF v_invite.expires_at <= now() THEN
        RAISE EXCEPTION 'انتهت صلاحية هذا الرمز';
    END IF;
    IF v_invite.target_role NOT IN ('kingdom_owner', 'coordinator', 'player') THEN
        RAISE EXCEPTION 'الدور المرتبط بالدعوة غير متاح في التشغيل الحالي';
    END IF;

    IF v_invite.kingdom_id IS NOT NULL THEN
        SELECT * INTO v_kingdom FROM public.kingdoms WHERE id = v_invite.kingdom_id FOR UPDATE;
        IF NOT FOUND OR NOT v_kingdom.is_active THEN
            RAISE EXCEPTION 'المملكة المرتبطة بالدعوة غير متاحة';
        END IF;

        -- منع انتماء المستخدم التشغيلي لأكثر من مملكة واحدة
        SELECT kingdom_id INTO v_other_kingdom
        FROM public.kingdom_memberships
        WHERE user_id = p_user_id AND membership_status = 'active' AND kingdom_id <> v_invite.kingdom_id
        LIMIT 1;
        IF v_other_kingdom IS NOT NULL THEN
            RAISE EXCEPTION 'المستخدم مرتبط بمملكة أخرى بالفعل ولا يُسمح بتعدد الممالك';
        END IF;

        SELECT COUNT(*) INTO v_reg_users
        FROM public.kingdom_memberships
        WHERE kingdom_id = v_invite.kingdom_id AND membership_status = 'active';
        IF v_reg_users >= v_kingdom.max_users THEN
            RAISE EXCEPTION 'تم بلوغ الحد الأقصى لمستخدمي المملكة';
        END IF;
    END IF;

    UPDATE public.invitations
    SET used_at = now(), used_by = p_user_id
    WHERE id = v_invite.id;

    UPDATE public.profiles
    SET account_status = 'active', updated_at = now()
    WHERE id = p_user_id;

    IF v_invite.kingdom_id IS NOT NULL THEN
        IF v_invite.target_role = 'kingdom_owner' THEN
            UPDATE public.kingdoms
            SET kingdom_owner_id = p_user_id, updated_at = now()
            WHERE id = v_invite.kingdom_id AND (kingdom_owner_id IS NULL OR kingdom_owner_id = p_user_id);
        END IF;

        INSERT INTO public.user_roles (user_id, role, scope_kingdom_id, granted_by)
        SELECT p_user_id, v_invite.target_role, v_invite.kingdom_id, v_invite.created_by
        WHERE NOT EXISTS (
            SELECT 1 FROM public.user_roles
            WHERE user_id = p_user_id AND role = v_invite.target_role AND scope_kingdom_id = v_invite.kingdom_id
        );

        INSERT INTO public.kingdom_memberships (kingdom_id, user_id, membership_status, coordinator_id)
        VALUES (v_invite.kingdom_id, p_user_id, 'active', COALESCE(v_invite.target_coordinator_id, v_invite.created_by))
        ON CONFLICT (kingdom_id, user_id) DO UPDATE
        SET membership_status = 'active',
            coordinator_id = COALESCE(EXCLUDED.coordinator_id, public.kingdom_memberships.coordinator_id);
    END IF;

    INSERT INTO public.security_audit_log (
        actor_id, actor_role, action, target_entity, target_id, details
    ) VALUES (
        p_user_id,
        v_invite.target_role,
        'REDEEM_INVITATION',
        'invitations',
        v_invite.id::text,
        jsonb_build_object(
            'target_role', v_invite.target_role,
            'kingdom_id', v_invite.kingdom_id,
            'kingdom_number', v_kingdom.kingdom_number
        )
    );

    RETURN jsonb_build_object(
        'success', true,
        'role', v_invite.target_role,
        'kingdom_id', v_invite.kingdom_id,
        'kingdom_number', v_kingdom.kingdom_number
    );
END;
$$;

REVOKE ALL ON FUNCTION public.redeem_invitation_for_user(TEXT, UUID) FROM anon, authenticated, public;
GRANT EXECUTE ON FUNCTION public.redeem_invitation_for_user(TEXT, UUID) TO service_role;

CREATE OR REPLACE FUNCTION public.redeem_invitation_code(p_raw_code TEXT)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_user_id UUID;
BEGIN
    v_user_id := auth.uid();
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً لاستخدام رمز الربط أو الدعوة';
    END IF;
    RETURN public.redeem_invitation_for_user(p_raw_code, v_user_id);
END;
$$;

REVOKE ALL ON FUNCTION public.redeem_invitation_code(TEXT) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.redeem_invitation_code(TEXT) TO authenticated;

COMMIT;
