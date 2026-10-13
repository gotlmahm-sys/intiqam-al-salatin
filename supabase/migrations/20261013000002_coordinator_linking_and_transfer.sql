-- ============================================================================
-- Migration: 20261013000002_coordinator_linking_and_transfer.sql
-- Description: 
--   1. إضافة عمود target_coordinator_id و revoked_at إلى جدول invitations.
--   2. تمكين صاحب المملكة والمنسق من استعراض وإلغاء الرموز وفق الصلاحيات (RLS).
--   3. دالة RPC آمنة لإلغاء الرمز (revoke_invitation_code) مع تسجيل التدقيق.
--   4. ترقية redeem_invitation_code لدعم نقل المنسق للاعب الحالي فورياً 
--      وفق القرار D-67 مع حماية السجلات التاريخية وبيانات القلعة.
-- ============================================================================

-- 1. إضافة الأعمدة الجديدة لجدول الدعوات
ALTER TABLE public.invitations 
ADD COLUMN IF NOT EXISTS target_coordinator_id UUID REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE public.invitations 
ADD COLUMN IF NOT EXISTS revoked_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_invitations_revoked ON public.invitations(revoked_at);

-- 2. تحديث سياسة قراءة الدعوات لتشمل صاحب المملكة
DROP POLICY IF EXISTS "invitations_select_authorized" ON public.invitations;
CREATE POLICY "invitations_select_authorized" ON public.invitations
FOR SELECT TO authenticated
USING (
    created_by = auth.uid()
    OR public.is_system_owner(auth.uid())
    OR (
        kingdom_id IS NOT NULL
        AND public.has_role('kingdom_owner', kingdom_id, auth.uid())
    )
);

-- 3. دالة RPC آمنة لإلغاء الرمز (Revoke)
CREATE OR REPLACE FUNCTION public.revoke_invitation_code(p_invite_id UUID)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_caller UUID;
    v_invite RECORD;
    v_is_owner BOOLEAN;
    v_is_king_owner BOOLEAN := FALSE;
BEGIN
    v_caller := auth.uid();
    IF v_caller IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً لإلغاء الرمز';
    END IF;

    SELECT * INTO v_invite
    FROM public.invitations
    WHERE id = p_invite_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'رمز الدعوة أو الربط غير موجود';
    END IF;

    IF v_invite.used_at IS NOT NULL THEN
        RAISE EXCEPTION 'لا يمكن إلغاء رمز تم استخدامه مسبقاً';
    END IF;

    IF v_invite.revoked_at IS NOT NULL THEN
        RAISE EXCEPTION 'تم إلغاء هذا الرمز مسبقاً';
    END IF;

    v_is_owner := public.is_system_owner(v_caller);
    IF v_invite.kingdom_id IS NOT NULL THEN
        v_is_king_owner := public.has_role('kingdom_owner', v_invite.kingdom_id, v_caller);
    END IF;

    IF NOT (v_is_owner OR v_invite.created_by = v_caller OR v_is_king_owner) THEN
        RAISE EXCEPTION 'غير مصرح لك بإلغاء هذا الرمز';
    END IF;

    UPDATE public.invitations
    SET revoked_at = now()
    WHERE id = p_invite_id;

    INSERT INTO public.security_audit_log (
        actor_id,
        actor_role,
        action,
        target_entity,
        target_id,
        details
    ) VALUES (
        v_caller,
        CASE 
            WHEN v_is_owner THEN 'owner'
            WHEN v_is_king_owner THEN 'kingdom_owner'
            ELSE 'coordinator'
        END,
        'INVITATION_CODE_REVOKED',
        'invitations',
        p_invite_id::text,
        jsonb_build_object(
            'revoked_by', v_caller,
            'kingdom_id', v_invite.kingdom_id,
            'target_role', v_invite.target_role,
            'target_coordinator_id', v_invite.target_coordinator_id
        )
    );

    RETURN jsonb_build_object(
        'success', true,
        'id', p_invite_id,
        'revoked_at', now()
    );
END;
$$;

REVOKE ALL ON FUNCTION public.revoke_invitation_code(UUID) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.revoke_invitation_code(UUID) TO authenticated;

-- 4. ترقية redeem_invitation_code للتعامل مع نقل المنسق للاعبين الحاليين
CREATE OR REPLACE FUNCTION public.redeem_invitation_code(p_raw_code TEXT)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_code_hash TEXT;
    v_invite RECORD;
    v_user_id UUID;
    v_target_coord UUID;
    v_existing_mem RECORD;
    v_prev_coord UUID;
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

    IF v_invite.revoked_at IS NOT NULL THEN
        RAISE EXCEPTION 'تم إلغاء هذا الرمز ولم يعد صالحاً للاستخدام';
    END IF;

    IF v_invite.expires_at < now() THEN
        RAISE EXCEPTION 'انتهت صلاحية هذا الرمز';
    END IF;

    -- تحديد المنسق المستهدف: إما المحدد صراحة أو المنشئ للرمز
    v_target_coord := COALESCE(v_invite.target_coordinator_id, v_invite.created_by);

    -- تفعيل سياق الاعتماد الموثوق للعملية الحالية
    PERFORM set_config('app.trusted_approval', 'true', true);

    -- استعلام عن عضوية المستخدم الحالية في المملكة
    SELECT * INTO v_existing_mem
    FROM public.kingdom_memberships
    WHERE kingdom_id = v_invite.kingdom_id
      AND user_id = v_user_id;

    IF FOUND THEN
        -- الحالة أ: اللاعب عضو حالي بالفعل في هذه المملكة -> تغيير المنسق المرتبط
        v_prev_coord := v_existing_mem.coordinator_id;

        UPDATE public.kingdom_memberships
        SET coordinator_id = v_target_coord,
            membership_status = 'active'
        WHERE id = v_existing_mem.id;

        UPDATE public.invitations
        SET used_at = now(),
            used_by = v_user_id
        WHERE id = v_invite.id;

        INSERT INTO public.security_audit_log (
            actor_id,
            actor_role,
            action,
            target_entity,
            target_id,
            details
        ) VALUES (
            v_user_id,
            'player',
            'COORDINATOR_CHANGED',
            'kingdom_memberships',
            v_existing_mem.id::text,
            jsonb_build_object(
                'previous_coordinator_id', v_prev_coord,
                'new_coordinator_id', v_target_coord,
                'kingdom_id', v_invite.kingdom_id,
                'code_hash', v_code_hash
            )
        );

        RETURN jsonb_build_object(
            'success', true,
            'action', 'coordinator_changed',
            'previous_coordinator_id', v_prev_coord,
            'coordinator_id', v_target_coord,
            'kingdom_id', v_invite.kingdom_id,
            'status', 'active'
        );
    ELSE
        -- الحالة ب: مستخدم جديد أو غير مرتبط بعد -> تفعيل الحساب والعضوية والدور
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
                v_target_coord
            )
            ON CONFLICT (kingdom_id, user_id) DO UPDATE
            SET membership_status = 'active',
                coordinator_id = v_target_coord;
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
                'redeemed_by', v_user_id,
                'coordinator_id', v_target_coord
            )
        );

        RETURN jsonb_build_object(
            'success', true,
            'action', 'account_activated',
            'role', v_invite.target_role,
            'kingdom_id', v_invite.kingdom_id,
            'coordinator_id', v_target_coord,
            'status', 'active'
        );
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.redeem_invitation_code(TEXT) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.redeem_invitation_code(TEXT) TO authenticated;
