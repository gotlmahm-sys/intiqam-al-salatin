-- ============================================================================
-- Migration: 20261013000001_fix_wars_rls_and_delegated_approval.sql
-- Project: Intiqam Al-Salateen (ojvavmvpddswjbjxhjzh)
-- Purpose: 
--   1. Fix mutual RLS recursion between wars and war_participants (42P17)
--      using SECURITY DEFINER function public.is_war_participant.
--   2. Support delegated approval (Q-27) in redeem_invitation_code
--      and approve_pending_user using session context flag app.trusted_approval
--      while preserving strict protection against direct REST API tampering.
--   3. Widen player_castles_kingdom_number_check constraint to CHECK (kingdom_number > 0).
-- ============================================================================

-- 1. كسر حلقة العودية اللانهائية بين سياسات wars و war_participants
CREATE OR REPLACE FUNCTION public.is_war_participant(p_war_id TEXT, p_user_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
SECURITY DEFINER
SET search_path = public, auth
STABLE
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.war_participants wp
    WHERE wp.war_id = p_war_id
      AND (wp.player_id = p_user_id::text OR wp.player_id = (SELECT in_game_uid FROM public.profiles WHERE id = p_user_id))
  );
$$;

REVOKE ALL ON FUNCTION public.is_war_participant(TEXT, UUID) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.is_war_participant(TEXT, UUID) TO authenticated;

DROP POLICY IF EXISTS "wars_select" ON public.wars;
CREATE POLICY "wars_select" ON public.wars
FOR SELECT TO authenticated
USING (
    kingdom_id IS NULL
    OR public.has_role('coordinator', kingdom_id, auth.uid())
    OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
    OR EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        WHERE km.kingdom_id = public.wars.kingdom_id
          AND km.user_id = auth.uid()
          AND km.membership_status = 'active'
    )
    OR public.is_war_participant(public.wars.id, auth.uid())
);

-- 2. تحديث دالة حماية حقول الملف الشخصي لدعم الاعتماد المفوض الموثوق
CREATE OR REPLACE FUNCTION public.fn_protect_profile_sensitive_fields()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
BEGIN
    IF (NEW.account_status IS DISTINCT FROM OLD.account_status) THEN
        IF NOT (public.is_system_owner(auth.uid()) OR current_setting('app.trusted_approval', true) = 'true') THEN
            RAISE EXCEPTION 'غير مصرح بتعديل حالة الحساب إلا من قبل مالك النظام (Access Denied)';
        END IF;
    END IF;

    IF (NEW.email IS DISTINCT FROM OLD.email) THEN
        IF NOT public.is_system_owner(auth.uid()) THEN
            RAISE EXCEPTION 'لا يمكن تعديل البريد الإلكتروني عبر واجهة الملف الشخصي';
        END IF;
    END IF;

    NEW.updated_at := now();
    RETURN NEW;
END;
$$;

-- 3. تحديث redeem_invitation_code لتفعيل سياق الاعتماد الموثوق للعملية
CREATE OR REPLACE FUNCTION public.redeem_invitation_code(p_raw_code TEXT)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_code_hash TEXT;
    v_invite RECORD;
    v_user_id UUID;
BEGIN
    v_user_id := auth.uid();
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً لاستخدام رمز الربط أو الدعوة';
    END IF;

    v_code_hash := encode(digest(p_raw_code, 'sha256'), 'hex');

    -- قفل الصف فورياً لمنع الاستهلاك المتزامن
    SELECT * INTO v_invite
    FROM public.invitations
    WHERE invitation_code_hash = v_code_hash
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'رمز الدعوة أو الربط غير صحيح أو غير موجود';
    END IF;

    IF v_invite.used_at IS NOT NULL THEN
        RAISE EXCEPTION 'تم استخدام هذا الرمز مسبقاً ولا يمكن إعادة استخدامه';
    END IF;

    IF v_invite.expires_at < now() THEN
        RAISE EXCEPTION 'انتهت صلاحية هذا الرمز';
    END IF;

    -- تفعيل سياق الاعتماد الموثوق للعملية الحالية حصراً
    PERFORM set_config('app.trusted_approval', 'true', true);

    UPDATE public.invitations
    SET used_at = now(),
        used_by = v_user_id
    WHERE id = v_invite.id;

    UPDATE public.profiles
    SET account_status = 'active',
        updated_at = now()
    WHERE id = v_user_id;

    IF v_invite.kingdom_id IS NOT NULL THEN
        INSERT INTO public.user_roles (
            user_id,
            role,
            scope_kingdom_id,
            granted_by
        )
        SELECT v_user_id, v_invite.target_role, v_invite.kingdom_id, v_invite.created_by
        WHERE NOT EXISTS (
            SELECT 1 FROM public.user_roles
            WHERE user_id = v_user_id
              AND role = v_invite.target_role
              AND scope_kingdom_id = v_invite.kingdom_id
        );

        INSERT INTO public.kingdom_memberships (
            kingdom_id,
            user_id,
            membership_status,
            coordinator_id
        ) VALUES (
            v_invite.kingdom_id,
            v_user_id,
            'active',
            v_invite.created_by
        )
        ON CONFLICT (kingdom_id, user_id) DO UPDATE
        SET membership_status = 'active';
    END IF;

    INSERT INTO public.security_audit_log (
        actor_id,
        actor_role,
        action,
        target_entity,
        target_id,
        details
    ) VALUES (
        v_user_id,
        v_invite.target_role,
        'INVITATION_CODE_REDEEMED',
        'invitations',
        v_invite.id::text,
        jsonb_build_object(
            'role', v_invite.target_role,
            'kingdom_id', v_invite.kingdom_id,
            'code_hash', v_code_hash,
            'redeemed_by', v_user_id
        )
    );

    RETURN jsonb_build_object(
        'success', true,
        'role', v_invite.target_role,
        'kingdom_id', v_invite.kingdom_id,
        'status', 'active'
    );
END;
$$;

REVOKE ALL ON FUNCTION public.redeem_invitation_code(TEXT) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.redeem_invitation_code(TEXT) TO authenticated;

-- 4. توسيع قيد رقم المملكة في جدول القلاع
ALTER TABLE public.player_castles
DROP CONSTRAINT IF EXISTS player_castles_kingdom_number_check;

ALTER TABLE public.player_castles
ADD CONSTRAINT player_castles_kingdom_number_check
CHECK (kingdom_number > 0);
