-- ============================================================================
-- Migration: 20261012000002_owner_bootstrap_and_policies.sql (مصحح ومنقح أمنياً)
-- Project: intiqam_flutter (Supabase Project: ojvavmvpddswjbjxhjzh)
-- Purpose: آلية اعتماد المالك الموثوقة (abdallahadid2001@icloud.com)،
--          حماية تعديل حالة الحساب من REST، قفل التزامن للدعوات (FOR UPDATE)،
--          حصر إنشاء الممالك بالمالك، وتقييد صلاحيات دعوات المنسق،
--          وسياسات RLS وأوامر GRANT/REVOKE الصريحة.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. دوال التحقق الموثوقة على الخادم (SECURITY DEFINER)
-- ----------------------------------------------------------------------------

-- التحقق هل المستخدم مالك النظام الحالي
CREATE OR REPLACE FUNCTION public.is_system_owner(p_user_id UUID DEFAULT auth.uid())
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
BEGIN
    IF p_user_id IS NULL THEN
        RETURN FALSE;
    END IF;
    
    RETURN EXISTS (
        SELECT 1
        FROM public.user_roles ur
        WHERE ur.user_id = p_user_id
          AND ur.role = 'owner'
          AND ur.scope_kingdom_id IS NULL
          AND (ur.expires_at IS NULL OR ur.expires_at > now())
    );
END;
$$;

-- التحقق من امتلاك دور محدد في نطاق مملكة معينة
CREATE OR REPLACE FUNCTION public.has_role(
    p_required_role TEXT,
    p_kingdom_id UUID DEFAULT NULL,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
BEGIN
    IF p_user_id IS NULL THEN
        RETURN FALSE;
    END IF;

    -- مالك النظام يمتلك الصلاحية الإدارية العامة
    IF public.is_system_owner(p_user_id) THEN
        RETURN TRUE;
    END IF;

    RETURN EXISTS (
        SELECT 1
        FROM public.user_roles ur
        WHERE ur.user_id = p_user_id
          AND ur.role = p_required_role
          AND (p_kingdom_id IS NULL OR ur.scope_kingdom_id = p_kingdom_id)
          AND (ur.expires_at IS NULL OR ur.expires_at > now())
    );
END;
$$;

-- ----------------------------------------------------------------------------
-- 2. حماية أعمدة الملف الشخصي الحساسة من التعديل عبر REST API (تريجر حماية)
-- يمنع أي مستخدم غير مالك النظام من تعديل account_status أو email
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.fn_protect_profile_sensitive_fields()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
BEGIN
    -- إذا تغيرت حالة الحساب ولم يكن المنفذ مالك النظام
    IF (NEW.account_status IS DISTINCT FROM OLD.account_status) THEN
        IF NOT public.is_system_owner(auth.uid()) THEN
            RAISE EXCEPTION 'غير مصرح بتعديل حالة الحساب إلا من قبل مالك النظام (Access Denied)';
        END IF;
    END IF;

    -- منع تغيير البريد الإلكتروني مباشرة من واجهة العميل
    IF (NEW.email IS DISTINCT FROM OLD.email) THEN
        IF NOT public.is_system_owner(auth.uid()) THEN
            RAISE EXCEPTION 'لا يمكن تعديل البريد الإلكتروني عبر واجهة الملف الشخصي';
        END IF;
    END IF;

    NEW.updated_at := now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_profile_fields ON public.profiles;
CREATE TRIGGER trg_protect_profile_fields
BEFORE UPDATE ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.fn_protect_profile_sensitive_fields();

-- ----------------------------------------------------------------------------
-- 3. مشغل إنشاء الملف الشخصي واعتماد المالك الأول المشروط بتأكيد البريد
-- يمنع منح دور owner قبل التحقق من تأكيد البريد (email_confirmed_at IS NOT NULL)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.fn_handle_new_auth_user()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
DECLARE
    v_is_target_owner BOOLEAN;
    v_is_confirmed BOOLEAN;
BEGIN
    v_is_target_owner := (LOWER(NEW.email) = LOWER('abdallahadid2001@icloud.com'));
    v_is_confirmed := (NEW.email_confirmed_at IS NOT NULL);

    -- إدراج الملف الشخصي (الحسابات غير المؤكدة أو العادية تكون pending_approval)
    INSERT INTO public.profiles (
        id,
        email,
        display_name,
        account_status
    ) VALUES (
        NEW.id,
        NEW.email,
        COALESCE(NEW.raw_user_meta_data->>'full_name', split_part(NEW.email, '@', 1)),
        CASE WHEN (v_is_target_owner AND v_is_confirmed) THEN 'active' ELSE 'pending_approval' END
    )
    ON CONFLICT (id) DO UPDATE
    SET email = EXCLUDED.email,
        updated_at = now();

    -- يمنح دور owner فقط إذا كان البريد هو المعتمد ومؤكداً فعلياً
    IF v_is_target_owner AND v_is_confirmed THEN
        INSERT INTO public.user_roles (
            user_id,
            role,
            scope_kingdom_id,
            granted_by
        )
        SELECT NEW.id, 'owner', NULL, NEW.id
        WHERE NOT EXISTS (
            SELECT 1 FROM public.user_roles
            WHERE user_id = NEW.id AND role = 'owner' AND scope_kingdom_id IS NULL
        );

        -- توثيق العملية في سجل التدقيق الأمني
        INSERT INTO public.security_audit_log (
            actor_id,
            actor_role,
            action,
            target_entity,
            target_id,
            details
        ) VALUES (
            NEW.id,
            'owner',
            'BOOTSTRAP_OWNER_ROLE_CONFIRMED',
            'user_roles',
            NEW.id::text,
            jsonb_build_object(
                'email', NEW.email,
                'confirmed_at', NEW.email_confirmed_at,
                'note', 'Owner role verified and granted after confirmed email validation'
            )
        );
    ELSE
        -- توثيق تسجيل الحساب العادي أو غير المؤكد
        INSERT INTO public.security_audit_log (
            actor_id,
            actor_role,
            action,
            target_entity,
            target_id,
            details
        ) VALUES (
            NEW.id,
            'guest',
            'USER_SIGNUP_REGISTERED',
            'profiles',
            NEW.id::text,
            jsonb_build_object(
                'email', NEW.email,
                'is_owner_target', v_is_target_owner,
                'is_confirmed', v_is_confirmed
            )
        );
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_on_auth_user_created ON auth.users;
CREATE TRIGGER trg_on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.fn_handle_new_auth_user();

-- معالجة تأكيد البريد في حال تم التأكيد بعد الإنشاء (Email Confirmation Hook)
CREATE OR REPLACE FUNCTION public.fn_handle_auth_user_confirmed()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
BEGIN
    -- إذا كان المستخدم هو المالك المعتمد وتم تأكيد بريده للتو
    IF (LOWER(NEW.email) = LOWER('abdallahadid2001@icloud.com'))
       AND (OLD.email_confirmed_at IS NULL AND NEW.email_confirmed_at IS NOT NULL) THEN
        
        -- تفعيل الحساب
        UPDATE public.profiles
        SET account_status = 'active',
            updated_at = now()
        WHERE id = NEW.id;

        -- منح دور المالك
        INSERT INTO public.user_roles (
            user_id,
            role,
            scope_kingdom_id,
            granted_by
        )
        SELECT NEW.id, 'owner', NULL, NEW.id
        WHERE NOT EXISTS (
            SELECT 1 FROM public.user_roles
            WHERE user_id = NEW.id AND role = 'owner' AND scope_kingdom_id IS NULL
        );

        INSERT INTO public.security_audit_log (
            actor_id,
            actor_role,
            action,
            target_entity,
            target_id,
            details
        ) VALUES (
            NEW.id,
            'owner',
            'BOOTSTRAP_OWNER_ROLE_ON_EMAIL_CONFIRMATION',
            'user_roles',
            NEW.id::text,
            jsonb_build_object(
                'email', NEW.email,
                'confirmed_at', NEW.email_confirmed_at
            )
        );
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_on_auth_user_confirmed ON auth.users;
CREATE TRIGGER trg_on_auth_user_confirmed
AFTER UPDATE OF email_confirmed_at ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.fn_handle_auth_user_confirmed();

-- ----------------------------------------------------------------------------
-- 4. دالة استهلاك الدعوات ورموز الربط الذرية والمحمية من التزامن (FOR UPDATE)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.redeem_invitation_code(p_raw_code TEXT)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_code_hash TEXT;
    v_invite RECORD;
    v_user_id UUID;
    v_user_email TEXT;
BEGIN
    v_user_id := auth.uid();
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً لاستخدام رمز الربط أو الدعوة';
    END IF;

    SELECT email INTO v_user_email FROM auth.users WHERE id = v_user_id;

    -- حساب تجزئة SHA-256 للرمز المدخل
    v_code_hash := encode(digest(p_raw_code, 'sha256'), 'hex');

    -- البحث عن الدعوة مع قفل الصف ذرّياً لمنع الاستهلاك المتزامن (FOR UPDATE)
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

    -- وسم الرمز كمستخدم فوراً داخل نفس المعاملة
    UPDATE public.invitations
    SET used_at = now(),
        used_by = v_user_id
    WHERE id = v_invite.id;

    -- تفعيل حساب المستخدم
    UPDATE public.profiles
    SET account_status = 'active',
        updated_at = now()
    WHERE id = v_user_id;

    -- منح الدور المحدد (مع مراعاة الفهارس الجزئية ومنع التكرار)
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

        -- ربط عضوية المستخدم بالمملكة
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
    ELSE
        INSERT INTO public.user_roles (
            user_id,
            role,
            scope_kingdom_id,
            granted_by
        )
        SELECT v_user_id, v_invite.target_role, NULL, v_invite.created_by
        WHERE NOT EXISTS (
            SELECT 1 FROM public.user_roles
            WHERE user_id = v_user_id
              AND role = v_invite.target_role
              AND scope_kingdom_id IS NULL
        );
    END IF;

    -- توثيق العملية في سجل التدقيق الأمني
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
        'REDEEM_INVITATION',
        'invitations',
        v_invite.id::text,
        jsonb_build_object(
            'target_role', v_invite.target_role,
            'kingdom_id', v_invite.kingdom_id,
            'invitation_id', v_invite.id
        )
    );

    RETURN jsonb_build_object(
        'success', true,
        'role', v_invite.target_role,
        'kingdom_id', v_invite.kingdom_id
    );
END;
$$;

-- ----------------------------------------------------------------------------
-- 5. تفعيل سياسات أمان مستوى الصفوف (Row Level Security - RLS)
-- ----------------------------------------------------------------------------

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.kingdoms ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.kingdom_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.security_audit_log ENABLE ROW LEVEL SECURITY;

-- ----------------------------------------------------------------------------
-- سياسات profiles
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "profiles_select_policy" ON public.profiles;
CREATE POLICY "profiles_select_policy" ON public.profiles
FOR SELECT TO authenticated
USING (
    id = auth.uid()
    OR public.is_system_owner(auth.uid())
    OR EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        JOIN public.user_roles ur ON ur.scope_kingdom_id = km.kingdom_id
        WHERE km.user_id = public.profiles.id
          AND ur.user_id = auth.uid()
          AND ur.role IN ('coordinator', 'kingdom_owner')
    )
);

DROP POLICY IF EXISTS "profiles_update_self" ON public.profiles;
CREATE POLICY "profiles_update_self" ON public.profiles
FOR UPDATE TO authenticated
USING (id = auth.uid())
WITH CHECK (id = auth.uid());

DROP POLICY IF EXISTS "profiles_update_owner" ON public.profiles;
CREATE POLICY "profiles_update_owner" ON public.profiles
FOR UPDATE TO authenticated
USING (public.is_system_owner(auth.uid()));

-- ----------------------------------------------------------------------------
-- سياسات user_roles
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "user_roles_select" ON public.user_roles;
CREATE POLICY "user_roles_select" ON public.user_roles
FOR SELECT TO authenticated
USING (
    user_id = auth.uid()
    OR public.is_system_owner(auth.uid())
    OR (
        scope_kingdom_id IS NOT NULL
        AND public.has_role('coordinator', scope_kingdom_id, auth.uid())
    )
);

DROP POLICY IF EXISTS "user_roles_admin_insert" ON public.user_roles;
CREATE POLICY "user_roles_admin_insert" ON public.user_roles
FOR INSERT TO authenticated
WITH CHECK (public.is_system_owner(auth.uid()));

DROP POLICY IF EXISTS "user_roles_admin_update" ON public.user_roles;
CREATE POLICY "user_roles_admin_update" ON public.user_roles
FOR UPDATE TO authenticated
USING (public.is_system_owner(auth.uid()));

DROP POLICY IF EXISTS "user_roles_admin_delete" ON public.user_roles;
CREATE POLICY "user_roles_admin_delete" ON public.user_roles
FOR DELETE TO authenticated
USING (public.is_system_owner(auth.uid()));

-- ----------------------------------------------------------------------------
-- سياسات kingdoms (إنشاء الممالك محصور بـ Owner فقط لمنع إنشاء أي مستخدم لمملكة)
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "kingdoms_select_all" ON public.kingdoms;
CREATE POLICY "kingdoms_select_all" ON public.kingdoms
FOR SELECT TO authenticated
USING (true);

DROP POLICY IF EXISTS "kingdoms_insert_owner_only" ON public.kingdoms;
CREATE POLICY "kingdoms_insert_owner_only" ON public.kingdoms
FOR INSERT TO authenticated
WITH CHECK (public.is_system_owner(auth.uid()));

DROP POLICY IF EXISTS "kingdoms_update_authorized" ON public.kingdoms;
CREATE POLICY "kingdoms_update_authorized" ON public.kingdoms
FOR UPDATE TO authenticated
USING (public.is_system_owner(auth.uid()) OR kingdom_owner_id = auth.uid());

DROP POLICY IF EXISTS "kingdoms_delete_owner_only" ON public.kingdoms;
CREATE POLICY "kingdoms_delete_owner_only" ON public.kingdoms
FOR DELETE TO authenticated
USING (public.is_system_owner(auth.uid()));

-- ----------------------------------------------------------------------------
-- سياسات kingdom_memberships
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "memberships_select" ON public.kingdom_memberships;
CREATE POLICY "memberships_select" ON public.kingdom_memberships
FOR SELECT TO authenticated
USING (
    user_id = auth.uid()
    OR public.is_system_owner(auth.uid())
    OR public.has_role('coordinator', kingdom_id, auth.uid())
    OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
);

-- ----------------------------------------------------------------------------
-- سياسات invitations (المنسق لا يدعو منسقاً؛ يدعو فقط مساعدين ولاعبين)
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "invitations_create_authorized" ON public.invitations;
CREATE POLICY "invitations_create_authorized" ON public.invitations
FOR INSERT TO authenticated
WITH CHECK (
    -- المالك يستطيع إنشاء أي دعوة مصرح بها بالجدول
    public.is_system_owner(auth.uid())
    OR (
        kingdom_id IS NOT NULL
        AND public.has_role('kingdom_owner', kingdom_id, auth.uid())
    )
    OR (
        kingdom_id IS NOT NULL
        AND public.has_role('coordinator', kingdom_id, auth.uid())
        AND target_role IN ('assistant', 'player', 'temp_player', 'external_player')
    )
);

DROP POLICY IF EXISTS "invitations_select_authorized" ON public.invitations;
CREATE POLICY "invitations_select_authorized" ON public.invitations
FOR SELECT TO authenticated
USING (
    created_by = auth.uid()
    OR public.is_system_owner(auth.uid())
);

-- ----------------------------------------------------------------------------
-- سياسات security_audit_log (محصورة بالقراءة لمالك النظام حصراً)
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "audit_log_select_owner_only" ON public.security_audit_log;
CREATE POLICY "audit_log_select_owner_only" ON public.security_audit_log
FOR SELECT TO authenticated
USING (public.is_system_owner(auth.uid()));

-- ----------------------------------------------------------------------------
-- 6. أوامر الصلاحيات الصريحة (Explicit GRANT / REVOKE)
-- ----------------------------------------------------------------------------

-- سحب الصلاحيات الكاملة من العامة والمجهولين
REVOKE ALL ON public.profiles FROM anon, public;
REVOKE ALL ON public.kingdoms FROM anon, public;
REVOKE ALL ON public.kingdom_memberships FROM anon, public;
REVOKE ALL ON public.user_roles FROM anon, public;
REVOKE ALL ON public.invitations FROM anon, public;
REVOKE ALL ON public.security_audit_log FROM anon, public;

-- منح الصلاحيات الدقيقة للمستخدمين المصادق عليهم (تخضع لـ RLS)
GRANT SELECT, UPDATE ON public.profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.kingdoms TO authenticated;
GRANT SELECT ON public.kingdom_memberships TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.user_roles TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.invitations TO authenticated;
GRANT SELECT ON public.security_audit_log TO authenticated;

-- حظر استدعاء دالة استهلاك الدعوات على المستخدم المجهول ومنحها للمصادق عليه فقط
REVOKE ALL ON FUNCTION public.redeem_invitation_code(TEXT) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.redeem_invitation_code(TEXT) TO authenticated;

-- دوال التحقق الأمنية
GRANT EXECUTE ON FUNCTION public.is_system_owner(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_role(TEXT, UUID, UUID) TO authenticated;
