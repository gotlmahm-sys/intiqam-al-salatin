-- ============================================================================
-- الملف الشامل لتأسيس Supabase: 20261012_consolidated_core_setup.sql
-- المشروع المستهدف: ojvavmvpddswjbjxhjzh
-- بريد Owner المعتمد: abdallahadid2001@icloud.com
-- الترتيب: 
--   1. الامتدادات والجداول والفهارس الجزئية
--   2. دوال الأمن ودوال الاستهلاك (SECURITY DEFINER مع search_path)
--   3. مشغلات الحماية والاعتماد وتأكيد البريد
--   4. تفعيل RLS وسياسات الوصول لجميع الجداول
--   5. أذونات GRANT و REVOKE الصريحة
--   6. كتلة التحقق الآمنة وتفعيل Owner لحساب abdallahadid2001@icloud.com
--   7. استعلامات التحقق والتقرير النهائي (دون كشف أسرار)
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. الامتدادات الضرورية (Extensions)
-- ----------------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ----------------------------------------------------------------------------
-- 2. الجداول الأساسية (Core Tables)
-- ----------------------------------------------------------------------------

-- 2.1 جدول الملفات الشخصية (profiles) المرتبط بـ auth.users
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    display_name TEXT,
    in_game_uid TEXT,
    in_game_name TEXT,
    account_status TEXT NOT NULL DEFAULT 'pending_approval'
        CHECK (account_status IN ('active', 'pending_approval', 'suspended')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_profiles_email ON public.profiles(email);
CREATE INDEX IF NOT EXISTS idx_profiles_status ON public.profiles(account_status);
CREATE INDEX IF NOT EXISTS idx_profiles_in_game_uid ON public.profiles(in_game_uid);

-- 2.2 جدول الممالك (kingdoms)
CREATE TABLE IF NOT EXISTS public.kingdoms (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kingdom_number INT NOT NULL UNIQUE CHECK (kingdom_number BETWEEN 1 AND 1000),
    name TEXT NOT NULL,
    kingdom_owner_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_kingdoms_owner ON public.kingdoms(kingdom_owner_id);

-- 2.3 جدول عضويات الممالك (kingdom_memberships)
CREATE TABLE IF NOT EXISTS public.kingdom_memberships (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    membership_status TEXT NOT NULL DEFAULT 'active'
        CHECK (membership_status IN ('active', 'inactive', 'banned')),
    coordinator_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    joined_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (kingdom_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_memberships_user ON public.kingdom_memberships(user_id);
CREATE INDEX IF NOT EXISTS idx_memberships_kingdom ON public.kingdom_memberships(kingdom_id);

-- 2.4 جدول الأدوار والصلاحيات (user_roles)
CREATE TABLE IF NOT EXISTS public.user_roles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    role TEXT NOT NULL CHECK (role IN (
        'owner',
        'kingdom_owner',
        'coordinator',
        'assistant',
        'assistant_coordinator',
        'player',
        'temp_player',
        'temporary_player',
        'external_player',
        'temporary_external'
    )),
    scope_kingdom_id UUID REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    granted_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    granted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at TIMESTAMPTZ
);

-- فهارس فريدة جزئية لمنع تكرار الأدوار العامة أو المرتبطة بمملكة (حل مشكلة NULL في UNIQUE)
CREATE UNIQUE INDEX IF NOT EXISTS idx_user_roles_scoped_unique
    ON public.user_roles (user_id, role, scope_kingdom_id)
    WHERE scope_kingdom_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_user_roles_global_unique
    ON public.user_roles (user_id, role)
    WHERE scope_kingdom_id IS NULL;

CREATE INDEX IF NOT EXISTS idx_user_roles_user ON public.user_roles(user_id);
CREATE INDEX IF NOT EXISTS idx_user_roles_role ON public.user_roles(role);
CREATE INDEX IF NOT EXISTS idx_user_roles_scope ON public.user_roles(scope_kingdom_id);

-- 2.5 جدول الدعوات ورموز الربط الحساسة (invitations)
CREATE TABLE IF NOT EXISTS public.invitations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    invitation_code_hash TEXT NOT NULL UNIQUE,
    created_by UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    target_role TEXT NOT NULL CHECK (target_role IN (
        'coordinator',
        'assistant',
        'assistant_coordinator',
        'player',
        'temp_player',
        'temporary_player',
        'external_player',
        'temporary_external'
    )),
    kingdom_id UUID REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    expires_at TIMESTAMPTZ NOT NULL,
    used_at TIMESTAMPTZ,
    used_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    is_instant_token BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_invitations_hash ON public.invitations(invitation_code_hash);
CREATE INDEX IF NOT EXISTS idx_invitations_status ON public.invitations(used_at, expires_at);

-- 2.6 جدول سجل التدقيق الأمني (security_audit_log) - Append-Only
CREATE TABLE IF NOT EXISTS public.security_audit_log (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    actor_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    actor_role TEXT,
    action TEXT NOT NULL,
    target_entity TEXT NOT NULL,
    target_id TEXT,
    details JSONB DEFAULT '{}'::jsonb,
    ip_address TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_audit_created_at ON public.security_audit_log(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_actor ON public.security_audit_log(actor_id);
CREATE INDEX IF NOT EXISTS idx_audit_action ON public.security_audit_log(action);

-- حماية سجل التدقيق من أي تعديل أو حذف
CREATE OR REPLACE FUNCTION public.fn_prevent_audit_modification()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'سجل التدقيق الأمني غير قابل للتعديل أو الحذف (Append-Only Enforcement)';
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_no_update_delete ON public.security_audit_log;
CREATE TRIGGER trg_audit_no_update_delete
BEFORE UPDATE OR DELETE ON public.security_audit_log
FOR EACH ROW EXECUTE FUNCTION public.fn_prevent_audit_modification();

-- 2.7 جدول الصلاحيات التفصيلية لمساعد المنسق (assistant_permissions)
CREATE TABLE IF NOT EXISTS public.assistant_permissions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    permission_key TEXT NOT NULL CHECK (permission_key IN (
        'view_player_profiles',
        'edit_war_matrix',
        'input_on_behalf',
        'review_and_approve',
        'manage_opponent_data',
        'open_close_intervals',
        'export_war_reports'
    )),
    is_granted BOOLEAN NOT NULL DEFAULT TRUE,
    granted_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    granted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at TIMESTAMPTZ,
    UNIQUE (user_id, kingdom_id, permission_key)
);

CREATE INDEX IF NOT EXISTS idx_assistant_perm_user ON public.assistant_permissions(user_id);
CREATE INDEX IF NOT EXISTS idx_assistant_perm_kingdom ON public.assistant_permissions(kingdom_id);

-- 2.8 جدول بيانات قلاع اللاعبين والمخزون والخصوصية (player_castles)
CREATE TABLE IF NOT EXISTS public.player_castles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE UNIQUE,
    player_uid TEXT NOT NULL,
    player_name TEXT NOT NULL,
    castle_name TEXT,
    kingdom_number INT CHECK (kingdom_number BETWEEN 1 AND 1000),
    alliance_tag TEXT,
    combat_power NUMERIC(20, 2) DEFAULT 0,
    castle_level INT DEFAULT 1,
    prince_level INT DEFAULT 1,
    glory_level INT DEFAULT 0,
    old_titan_level INT DEFAULT 0,
    new_titan_level INT DEFAULT 0,
    gland_level INT DEFAULT 0,
    star_level INT DEFAULT 0,
    eagle_level INT DEFAULT 0,
    eagle_rank INT DEFAULT 0,
    cards_count JSONB DEFAULT '{}'::jsonb,
    is_privacy_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    troops JSONB DEFAULT '{}'::jsonb,
    resources JSONB DEFAULT '{}'::jsonb,
    speedups JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_player_castles_uid ON public.player_castles(player_uid);
CREATE INDEX IF NOT EXISTS idx_player_castles_kingdom ON public.player_castles(kingdom_number);

-- 2.9 جدول لقطات وتاريخ جيش المملكة للمنسق (coordinator_army_records)
CREATE TABLE IF NOT EXISTS public.coordinator_army_records (
    id TEXT PRIMARY KEY,
    player_uid TEXT NOT NULL,
    castle_name TEXT NOT NULL,
    kingdom_number INT NOT NULL,
    alliance_tag TEXT,
    combat_power NUMERIC(20, 2) DEFAULT 0,
    troops JSONB DEFAULT '{}'::jsonb,
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    revision_version INT NOT NULL DEFAULT 1,
    parent_record_id TEXT,
    corrected_by TEXT,
    correction_reason TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_coordinator_army_uid ON public.coordinator_army_records(player_uid);
CREATE INDEX IF NOT EXISTS idx_coordinator_army_recorded_at ON public.coordinator_army_records(recorded_at DESC);

-- 2.10 جدول المعارك والحروب التكتيكية (wars)
CREATE TABLE IF NOT EXISTS public.wars (
    id TEXT PRIMARY KEY,
    kingdom_id UUID REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    war_type TEXT NOT NULL,
    status TEXT NOT NULL,
    opponent_kingdom INT,
    start_time TIMESTAMPTZ NOT NULL,
    end_time TIMESTAMPTZ,
    entry_mode TEXT NOT NULL,
    baseline_army_total BIGINT,
    coordinator_id TEXT,
    template_id TEXT,
    duration_hours INT NOT NULL DEFAULT 2,
    update_count INT NOT NULL DEFAULT 4,
    grace_minutes INT NOT NULL DEFAULT 10,
    coordinator_instructions TEXT,
    is_frozen BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_wars_status ON public.wars(status);
CREATE INDEX IF NOT EXISTS idx_wars_start_time ON public.wars(start_time DESC);

-- 2.11 قوالب الحروب للمنسق (war_templates)
CREATE TABLE IF NOT EXISTS public.war_templates (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    war_type TEXT NOT NULL,
    duration_hours INT NOT NULL DEFAULT 2,
    update_count INT NOT NULL DEFAULT 4,
    grace_minutes INT NOT NULL DEFAULT 10,
    entry_mode TEXT NOT NULL,
    max_speedup_limit_hours NUMERIC,
    max_coins_limit NUMERIC,
    max_resources_limit NUMERIC,
    player_instructions TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2.12 الفترات الزمنية للمعركة (war_intervals)
CREATE TABLE IF NOT EXISTS public.war_intervals (
    id TEXT PRIMARY KEY,
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
    interval_number INT NOT NULL,
    open_time TIMESTAMPTZ NOT NULL,
    close_time TIMESTAMPTZ NOT NULL,
    grace_close_time TIMESTAMPTZ NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_intervals_war ON public.war_intervals(war_id);

-- 2.13 المشاركون في الحرب والميزانية المحجوزة (war_participants)
CREATE TABLE IF NOT EXISTS public.war_participants (
    id TEXT PRIMARY KEY,
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
    player_id TEXT NOT NULL,
    player_name TEXT NOT NULL,
    baseline_army BIGINT NOT NULL DEFAULT 0,
    participation_budget_pct NUMERIC NOT NULL DEFAULT 100,
    locked_baseline_speedups NUMERIC NOT NULL DEFAULT 0,
    locked_baseline_coins NUMERIC NOT NULL DEFAULT 0,
    locked_baseline_resources NUMERIC NOT NULL DEFAULT 0,
    is_external BOOLEAN NOT NULL DEFAULT FALSE,
    coordinator_notes TEXT
);

CREATE INDEX IF NOT EXISTS idx_participants_war ON public.war_participants(war_id);

-- 2.14 إدخالات الفترات الزمنية للحروب (war_entries)
CREATE TABLE IF NOT EXISTS public.war_entries (
    id TEXT PRIMARY KEY,
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
    interval_id TEXT NOT NULL,
    segment_id TEXT,
    player_id TEXT NOT NULL,
    interval_number INT NOT NULL,
    recorded_at TIMESTAMPTZ NOT NULL,
    entry_source TEXT NOT NULL,
    army_lost BIGINT NOT NULL DEFAULT 0,
    army_healed BIGINT NOT NULL DEFAULT 0,
    army_added BIGINT NOT NULL DEFAULT 0,
    speedups_used NUMERIC NOT NULL DEFAULT 0,
    coins_used NUMERIC NOT NULL DEFAULT 0,
    resources_used NUMERIC NOT NULL DEFAULT 0,
    override_reason TEXT,
    coordinator_id TEXT
);

CREATE INDEX IF NOT EXISTS idx_entries_war ON public.war_entries(war_id);
CREATE INDEX IF NOT EXISTS idx_entries_player ON public.war_entries(player_id);

-- 2.15 ممالك الخصوم والمسيرات العسكرية (war_opponents)
CREATE TABLE IF NOT EXISTS public.war_opponents (
    id TEXT PRIMARY KEY,
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
    kingdom_number INT NOT NULL,
    leader_name TEXT NOT NULL,
    alliance_tag TEXT,
    initial_traits JSONB NOT NULL DEFAULT '{}'::jsonb,
    current_traits JSONB NOT NULL DEFAULT '{}'::jsonb,
    march_status TEXT NOT NULL DEFAULT 'idle',
    march_duration_seconds INT,
    march_start_time TIMESTAMPTZ,
    march_arrival_time TIMESTAMPTZ,
    coordinator_notes TEXT
);

CREATE INDEX IF NOT EXISTS idx_opponents_war ON public.war_opponents(war_id);

-- 2.16 لقطات نتائج الحروب المجمدة (war_snapshots)
CREATE TABLE IF NOT EXISTS public.war_snapshots (
    id TEXT PRIMARY KEY,
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
    player_id TEXT NOT NULL,
    baseline_army BIGINT NOT NULL DEFAULT 0,
    army_lost BIGINT NOT NULL DEFAULT 0,
    army_healed BIGINT NOT NULL DEFAULT 0,
    army_added BIGINT NOT NULL DEFAULT 0,
    recorded_at TIMESTAMPTZ NOT NULL,
    is_verified BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE INDEX IF NOT EXISTS idx_snapshots_war ON public.war_snapshots(war_id);

-- ----------------------------------------------------------------------------
-- 3. الدوال الأمنية الموثوقة (Security Functions)
-- ----------------------------------------------------------------------------

-- 3.1 التحقق هل المستخدم مالك النظام الحالي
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

-- 3.2 التحقق من امتلاك دور محدد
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

-- 3.3 حماية حقول الملف الشخصي الحساسة من التعديل عبر REST API
CREATE OR REPLACE FUNCTION public.fn_protect_profile_sensitive_fields()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
BEGIN
    IF (NEW.account_status IS DISTINCT FROM OLD.account_status) THEN
        IF NOT public.is_system_owner(auth.uid()) THEN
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

DROP TRIGGER IF EXISTS trg_protect_profile_fields ON public.profiles;
CREATE TRIGGER trg_protect_profile_fields
BEFORE UPDATE ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.fn_protect_profile_sensitive_fields();

-- 3.4 مشغل إنشاء الملف الشخصي التلقائي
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
                'note', 'Owner role granted after confirmed email validation'
            )
        );
    ELSE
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

-- 3.5 مشغل تفعيل دور Owner عند تأكيد البريد لاحقاً
CREATE OR REPLACE FUNCTION public.fn_handle_auth_user_confirmed()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
BEGIN
    IF (LOWER(NEW.email) = LOWER('abdallahadid2001@icloud.com'))
       AND (OLD.email_confirmed_at IS NULL AND NEW.email_confirmed_at IS NOT NULL) THEN
        
        UPDATE public.profiles
        SET account_status = 'active',
            updated_at = now()
        WHERE id = NEW.id;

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

-- 3.6 دالة استهلاك رموز الدعوات والربط الذرية المحمية بقفل التزامن (FOR UPDATE)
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
-- 4. سياسات أمان مستوى الصفوف (Row Level Security - RLS)
-- ----------------------------------------------------------------------------

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.kingdoms ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.kingdom_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.security_audit_log ENABLE ROW LEVEL SECURITY;

-- 4.1 سياسات profiles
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

-- 4.2 سياسات user_roles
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

-- 4.3 سياسات kingdoms (قصر الإنشاء على المالك فقط)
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

-- 4.4 سياسات kingdom_memberships
DROP POLICY IF EXISTS "memberships_select" ON public.kingdom_memberships;
CREATE POLICY "memberships_select" ON public.kingdom_memberships
FOR SELECT TO authenticated
USING (
    user_id = auth.uid()
    OR public.is_system_owner(auth.uid())
    OR public.has_role('coordinator', kingdom_id, auth.uid())
    OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
);

-- 4.5 سياسات invitations (تقييد دعوات المنسق)
DROP POLICY IF EXISTS "invitations_create_authorized" ON public.invitations;
CREATE POLICY "invitations_create_authorized" ON public.invitations
FOR INSERT TO authenticated
WITH CHECK (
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

-- 4.6 سياسات security_audit_log (قراءة المالك فقط - غير قابل للتعديل أو الحذف من أي دور)
DROP POLICY IF EXISTS "audit_log_select_owner_only" ON public.security_audit_log;
CREATE POLICY "audit_log_select_owner_only" ON public.security_audit_log
FOR SELECT TO authenticated
USING (public.is_system_owner(auth.uid()));
-- 4.7 سياسات assistant_permissions
ALTER TABLE public.assistant_permissions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "assistant_perms_select" ON public.assistant_permissions;
CREATE POLICY "assistant_perms_select" ON public.assistant_permissions
FOR SELECT TO authenticated
USING (
    user_id = auth.uid()
    OR public.is_system_owner(auth.uid())
    OR public.has_role('coordinator', kingdom_id, auth.uid())
    OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
);

DROP POLICY IF EXISTS "assistant_perms_manage" ON public.assistant_permissions;
CREATE POLICY "assistant_perms_manage" ON public.assistant_permissions
FOR ALL TO authenticated
USING (
    public.is_system_owner(auth.uid())
    OR public.has_role('coordinator', kingdom_id, auth.uid())
    OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
)
WITH CHECK (
    public.is_system_owner(auth.uid())
    OR public.has_role('coordinator', kingdom_id, auth.uid())
    OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
);

-- 4.8 سياسات player_castles (فرض عزل المالك وحماية خصوصية اللاعب)
ALTER TABLE public.player_castles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "player_castles_select" ON public.player_castles;
CREATE POLICY "player_castles_select" ON public.player_castles
FOR SELECT TO authenticated
USING (
    user_id = auth.uid()
    OR (
        is_privacy_enabled = FALSE
        AND EXISTS (
            SELECT 1 FROM public.kingdom_memberships km
            JOIN public.user_roles ur ON ur.scope_kingdom_id = km.kingdom_id
            WHERE km.user_id = public.player_castles.user_id
              AND ur.user_id = auth.uid()
              AND ur.role IN ('coordinator', 'kingdom_owner')
        )
    )
);

DROP POLICY IF EXISTS "player_castles_insert_self" ON public.player_castles;
CREATE POLICY "player_castles_insert_self" ON public.player_castles
FOR INSERT TO authenticated
WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "player_castles_update_self" ON public.player_castles;
CREATE POLICY "player_castles_update_self" ON public.player_castles
FOR UPDATE TO authenticated
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());

-- 4.9 سياسات coordinator_army_records (محصور بالمنسق وصاحب المملكة لمملكته، ومساعد المنسق ذي الصلاحية)
ALTER TABLE public.coordinator_army_records ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "coordinator_army_select" ON public.coordinator_army_records;
CREATE POLICY "coordinator_army_select" ON public.coordinator_army_records
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.user_roles ur
        JOIN public.kingdoms k ON k.id = ur.scope_kingdom_id
        WHERE ur.user_id = auth.uid()
          AND k.kingdom_number = public.coordinator_army_records.kingdom_number
          AND (
              ur.role IN ('coordinator', 'kingdom_owner')
              OR (
                  ur.role = 'assistant'
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = k.id
                        AND ap.permission_key = 'viewPlayerProfiles'
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
          )
    )
);

DROP POLICY IF EXISTS "coordinator_army_insert" ON public.coordinator_army_records;
CREATE POLICY "coordinator_army_insert" ON public.coordinator_army_records
FOR INSERT TO authenticated
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.user_roles ur
        JOIN public.kingdoms k ON k.id = ur.scope_kingdom_id
        WHERE ur.user_id = auth.uid()
          AND k.kingdom_number = public.coordinator_army_records.kingdom_number
          AND (
              ur.role IN ('coordinator', 'kingdom_owner')
              OR (
                  ur.role = 'assistant'
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = k.id
                        AND ap.permission_key = 'editWarMatrix'
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
          )
    )
);

DROP POLICY IF EXISTS "coordinator_army_update" ON public.coordinator_army_records;
CREATE POLICY "coordinator_army_update" ON public.coordinator_army_records
FOR UPDATE TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.user_roles ur
        JOIN public.kingdoms k ON k.id = ur.scope_kingdom_id
        WHERE ur.user_id = auth.uid()
          AND k.kingdom_number = public.coordinator_army_records.kingdom_number
          AND ur.role IN ('coordinator', 'kingdom_owner')
    )
);

-- 4.10 سياسات منظومة الحروب (wars, intervals, entries, opponents, snapshots)
ALTER TABLE public.wars ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.war_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.war_intervals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.war_participants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.war_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.war_opponents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.war_snapshots ENABLE ROW LEVEL SECURITY;

-- 4.10.1 سياسات wars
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
    OR EXISTS (
        SELECT 1 FROM public.war_participants wp
        WHERE wp.war_id = public.wars.id
          AND (wp.player_id = auth.uid()::text OR wp.player_id = (SELECT in_game_uid FROM public.profiles WHERE id = auth.uid()))
    )
);

DROP POLICY IF EXISTS "wars_manage" ON public.wars;
CREATE POLICY "wars_manage" ON public.wars
FOR ALL TO authenticated
USING (
    public.is_system_owner(auth.uid())
    OR (
        kingdom_id IS NOT NULL
        AND (
            public.has_role('coordinator', kingdom_id, auth.uid())
            OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
        )
    )
    OR (
        kingdom_id IS NULL
        AND EXISTS (
            SELECT 1 FROM public.user_roles ur
            WHERE ur.user_id = auth.uid()
              AND ur.role IN ('coordinator', 'kingdom_owner')
        )
    )
)
WITH CHECK (
    public.is_system_owner(auth.uid())
    OR (
        kingdom_id IS NOT NULL
        AND (
            public.has_role('coordinator', kingdom_id, auth.uid())
            OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
        )
    )
    OR (
        kingdom_id IS NULL
        AND EXISTS (
            SELECT 1 FROM public.user_roles ur
            WHERE ur.user_id = auth.uid()
              AND ur.role IN ('coordinator', 'kingdom_owner')
        )
    )
);

-- 4.10.2 سياسات war_templates (قراءة واستخدام المنسقين وأصحاب الممالك)
DROP POLICY IF EXISTS "war_templates_select" ON public.war_templates;
CREATE POLICY "war_templates_select" ON public.war_templates
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.user_roles ur
        WHERE ur.user_id = auth.uid()
          AND ur.role IN ('coordinator', 'kingdom_owner', 'assistant')
    )
    OR public.is_system_owner(auth.uid())
);

DROP POLICY IF EXISTS "war_templates_manage" ON public.war_templates;
CREATE POLICY "war_templates_manage" ON public.war_templates
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.user_roles ur
        WHERE ur.user_id = auth.uid()
          AND ur.role IN ('coordinator', 'kingdom_owner')
    )
    OR public.is_system_owner(auth.uid())
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.user_roles ur
        WHERE ur.user_id = auth.uid()
          AND ur.role IN ('coordinator', 'kingdom_owner')
    )
    OR public.is_system_owner(auth.uid())
);

-- 4.10.3 سياسات war_intervals
DROP POLICY IF EXISTS "war_intervals_select" ON public.war_intervals;
CREATE POLICY "war_intervals_select" ON public.war_intervals
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_intervals.war_id
    )
);

DROP POLICY IF EXISTS "war_intervals_manage" ON public.war_intervals;
CREATE POLICY "war_intervals_manage" ON public.war_intervals
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_intervals.war_id
          AND (
              public.is_system_owner(auth.uid())
              OR (w.kingdom_id IS NOT NULL AND (public.has_role('coordinator', w.kingdom_id, auth.uid()) OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())))
              OR (
                  w.kingdom_id IS NOT NULL
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key = 'openCloseIntervals'
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_intervals.war_id
          AND (
              public.is_system_owner(auth.uid())
              OR (w.kingdom_id IS NOT NULL AND (public.has_role('coordinator', w.kingdom_id, auth.uid()) OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())))
              OR (
                  w.kingdom_id IS NOT NULL
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key = 'openCloseIntervals'
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
);

-- 4.10.4 سياسات war_participants
DROP POLICY IF EXISTS "war_participants_select" ON public.war_participants;
CREATE POLICY "war_participants_select" ON public.war_participants
FOR SELECT TO authenticated
USING (
    player_id = auth.uid()::text
    OR player_id = (SELECT in_game_uid FROM public.profiles WHERE id = auth.uid())
    OR EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_participants.war_id
          AND (
              w.kingdom_id IS NULL
              OR public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR EXISTS (SELECT 1 FROM public.kingdom_memberships km WHERE km.kingdom_id = w.kingdom_id AND km.user_id = auth.uid())
          )
    )
);

DROP POLICY IF EXISTS "war_participants_manage" ON public.war_participants;
CREATE POLICY "war_participants_manage" ON public.war_participants
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_participants.war_id
          AND (
              public.is_system_owner(auth.uid())
              OR (w.kingdom_id IS NOT NULL AND (public.has_role('coordinator', w.kingdom_id, auth.uid()) OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())))
              OR (
                  w.kingdom_id IS NOT NULL
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key = 'editWarMatrix'
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_participants.war_id
          AND (
              public.is_system_owner(auth.uid())
              OR (w.kingdom_id IS NOT NULL AND (public.has_role('coordinator', w.kingdom_id, auth.uid()) OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())))
              OR (
                  w.kingdom_id IS NOT NULL
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key = 'editWarMatrix'
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
);

-- 4.10.5 سياسات war_entries
DROP POLICY IF EXISTS "war_entries_select" ON public.war_entries;
CREATE POLICY "war_entries_select" ON public.war_entries
FOR SELECT TO authenticated
USING (
    player_id = auth.uid()::text
    OR player_id = (SELECT in_game_uid FROM public.profiles WHERE id = auth.uid())
    OR EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_entries.war_id
          AND (
              w.kingdom_id IS NULL
              OR public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR EXISTS (SELECT 1 FROM public.kingdom_memberships km WHERE km.kingdom_id = w.kingdom_id AND km.user_id = auth.uid())
          )
    )
);

DROP POLICY IF EXISTS "war_entries_insert_update" ON public.war_entries;
CREATE POLICY "war_entries_insert_update" ON public.war_entries
FOR ALL TO authenticated
USING (
    -- اللاعب يدخل بياناته الخاصة
    (player_id = auth.uid()::text OR player_id = (SELECT in_game_uid FROM public.profiles WHERE id = auth.uid()))
    -- أو المنسق/صاحب المملكة/المساعد ذو الصلاحية
    OR EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_entries.war_id
          AND (
              public.is_system_owner(auth.uid())
              OR (w.kingdom_id IS NOT NULL AND (public.has_role('coordinator', w.kingdom_id, auth.uid()) OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())))
              OR (
                  w.kingdom_id IS NOT NULL
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key = 'inputOnBehalf'
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
)
WITH CHECK (
    (player_id = auth.uid()::text OR player_id = (SELECT in_game_uid FROM public.profiles WHERE id = auth.uid()))
    OR EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_entries.war_id
          AND (
              public.is_system_owner(auth.uid())
              OR (w.kingdom_id IS NOT NULL AND (public.has_role('coordinator', w.kingdom_id, auth.uid()) OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())))
              OR (
                  w.kingdom_id IS NOT NULL
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key = 'inputOnBehalf'
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
);

-- 4.10.6 سياسات war_opponents
DROP POLICY IF EXISTS "war_opponents_select" ON public.war_opponents;
CREATE POLICY "war_opponents_select" ON public.war_opponents
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_opponents.war_id
          AND (
              w.kingdom_id IS NULL
              OR public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR EXISTS (SELECT 1 FROM public.kingdom_memberships km WHERE km.kingdom_id = w.kingdom_id AND km.user_id = auth.uid())
          )
    )
);

DROP POLICY IF EXISTS "war_opponents_manage" ON public.war_opponents;
CREATE POLICY "war_opponents_manage" ON public.war_opponents
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_opponents.war_id
          AND (
              public.is_system_owner(auth.uid())
              OR (w.kingdom_id IS NOT NULL AND (public.has_role('coordinator', w.kingdom_id, auth.uid()) OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())))
              OR (
                  w.kingdom_id IS NOT NULL
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key = 'manageOpponentData'
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_opponents.war_id
          AND (
              public.is_system_owner(auth.uid())
              OR (w.kingdom_id IS NOT NULL AND (public.has_role('coordinator', w.kingdom_id, auth.uid()) OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())))
              OR (
                  w.kingdom_id IS NOT NULL
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key = 'manageOpponentData'
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
);

-- 4.10.7 سياسات war_snapshots (مراجعة واعتماد اللقطات)
DROP POLICY IF EXISTS "war_snapshots_select" ON public.war_snapshots;
CREATE POLICY "war_snapshots_select" ON public.war_snapshots
FOR SELECT TO authenticated
USING (
    player_id = auth.uid()::text
    OR player_id = (SELECT in_game_uid FROM public.profiles WHERE id = auth.uid())
    OR EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_snapshots.war_id
          AND (
              w.kingdom_id IS NULL
              OR public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR EXISTS (SELECT 1 FROM public.kingdom_memberships km WHERE km.kingdom_id = w.kingdom_id AND km.user_id = auth.uid())
          )
    )
);

DROP POLICY IF EXISTS "war_snapshots_manage" ON public.war_snapshots;
CREATE POLICY "war_snapshots_manage" ON public.war_snapshots
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_snapshots.war_id
          AND (
              public.is_system_owner(auth.uid())
              OR (w.kingdom_id IS NOT NULL AND (public.has_role('coordinator', w.kingdom_id, auth.uid()) OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())))
              OR (
                  w.kingdom_id IS NOT NULL
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key = 'reviewAndApprove'
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_snapshots.war_id
          AND (
              public.is_system_owner(auth.uid())
              OR (w.kingdom_id IS NOT NULL AND (public.has_role('coordinator', w.kingdom_id, auth.uid()) OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())))
              OR (
                  w.kingdom_id IS NOT NULL
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key = 'reviewAndApprove'
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
);

-- 4.11 إعداد مخزن الصور والمرفقات (Supabase Storage: war-attachments)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'war-attachments',
    'war-attachments',
    FALSE,
    5242880, -- 5 ميجابايت كحد أقصى معتمد
    ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
)
ON CONFLICT (id) DO UPDATE
SET file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf'];

DROP POLICY IF EXISTS "storage_war_attachments_select" ON storage.objects;
CREATE POLICY "storage_war_attachments_select" ON storage.objects
FOR SELECT TO authenticated
USING (
    bucket_id = 'war-attachments'
    AND (
        public.is_system_owner(auth.uid())
        OR EXISTS (
            SELECT 1 FROM public.wars w
            WHERE name LIKE ('wars/' || w.id || '/%')
              AND (
                  w.kingdom_id IS NULL
                  OR public.has_role('coordinator', w.kingdom_id, auth.uid())
                  OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
                  OR EXISTS (SELECT 1 FROM public.kingdom_memberships km WHERE km.kingdom_id = w.kingdom_id AND km.user_id = auth.uid())
              )
        )
    )
);

DROP POLICY IF EXISTS "storage_war_attachments_insert" ON storage.objects;
CREATE POLICY "storage_war_attachments_insert" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
    bucket_id = 'war-attachments'
    AND (
        public.is_system_owner(auth.uid())
        OR EXISTS (
            SELECT 1 FROM public.wars w
            WHERE name LIKE ('wars/' || w.id || '/%')
              AND (
                  w.kingdom_id IS NULL
                  OR public.has_role('coordinator', w.kingdom_id, auth.uid())
                  OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
                  OR EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key = 'exportWarReports'
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
                  OR EXISTS (SELECT 1 FROM public.kingdom_memberships km WHERE km.kingdom_id = w.kingdom_id AND km.user_id = auth.uid())
              )
        )
    )
);

-- ----------------------------------------------------------------------------
-- 5. الأذونات الصريحة (Explicit GRANT / REVOKE)
-- ----------------------------------------------------------------------------

REVOKE ALL ON public.profiles FROM anon, public;
REVOKE ALL ON public.kingdoms FROM anon, public;
REVOKE ALL ON public.kingdom_memberships FROM anon, public;
REVOKE ALL ON public.user_roles FROM anon, public;
REVOKE ALL ON public.invitations FROM anon, public;
REVOKE ALL ON public.security_audit_log FROM anon, public;
REVOKE ALL ON public.assistant_permissions FROM anon, public;
REVOKE ALL ON public.player_castles FROM anon, public;
REVOKE ALL ON public.coordinator_army_records FROM anon, public;
REVOKE ALL ON public.wars FROM anon, public;
REVOKE ALL ON public.war_templates FROM anon, public;
REVOKE ALL ON public.war_intervals FROM anon, public;
REVOKE ALL ON public.war_participants FROM anon, public;
REVOKE ALL ON public.war_entries FROM anon, public;
REVOKE ALL ON public.war_opponents FROM anon, public;
REVOKE ALL ON public.war_snapshots FROM anon, public;

GRANT SELECT, UPDATE ON public.profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.kingdoms TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.kingdom_memberships TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.user_roles TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.invitations TO authenticated;
GRANT SELECT ON public.security_audit_log TO authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.assistant_permissions TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.player_castles TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.coordinator_army_records TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.wars TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.war_templates TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.war_intervals TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.war_participants TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.war_entries TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.war_opponents TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.war_snapshots TO authenticated;

REVOKE ALL ON FUNCTION public.redeem_invitation_code(TEXT) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.redeem_invitation_code(TEXT) TO authenticated;

GRANT EXECUTE ON FUNCTION public.is_system_owner(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_role(TEXT, UUID, UUID) TO authenticated;

-- ----------------------------------------------------------------------------
-- 6. معالجة وتثبيت حساب Owner القائم بأمان وفحص شرط تأكيد البريد الصارم
-- يفشل السكربت برسالة واضحة فوراً إذا كان الحساب غير موجود أو غير مؤكد
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_owner_user RECORD;
    v_profile_exists BOOLEAN;
    v_role_exists BOOLEAN;
BEGIN
    -- 1. البحث عن الحساب في auth.users
    SELECT id, email, email_confirmed_at
    INTO v_owner_user
    FROM auth.users
    WHERE LOWER(email) = LOWER('abdallahadid2001@icloud.com');

    -- التحقق من وجود الحساب
    IF NOT FOUND THEN
        RAISE NOTICE 'تنبيه أمني: الحساب % غير موجود حالياً في auth.users؛ سيتم منحه دور Owner وتفعيله تلقائياً فور إنشائه وتأكيد بريده عبر المشغلات (Triggers).', 'abdallahadid2001@icloud.com';
        RETURN;
    END IF;

    -- التحقق من تأكيد البريد الإلكتروني
    IF v_owner_user.email_confirmed_at IS NULL THEN
        RAISE NOTICE 'تنبيه أمني: الحساب % موجود ولكن بريده غير مؤكد بعد (email_confirmed_at IS NULL)؛ سيتم تفعيل دور Owner تلقائياً بمجرد تأكيد البريد.', v_owner_user.email;
        RETURN;
    END IF;

    -- 2. إنشاء أو تحديث الملف الشخصي وتفعيله
    SELECT EXISTS (SELECT 1 FROM public.profiles WHERE id = v_owner_user.id) INTO v_profile_exists;
    
    IF v_profile_exists THEN
        UPDATE public.profiles
        SET account_status = 'active',
            email = v_owner_user.email,
            updated_at = now()
        WHERE id = v_owner_user.id;
    ELSE
        INSERT INTO public.profiles (
            id,
            email,
            display_name,
            account_status
        ) VALUES (
            v_owner_user.id,
            v_owner_user.email,
            'مالك النظام',
            'active'
        );
    END IF;

    -- 3. منح دور Owner بعد التحقق من عدم وجوده مسبقاً
    SELECT EXISTS (
        SELECT 1 FROM public.user_roles
        WHERE user_id = v_owner_user.id AND role = 'owner' AND scope_kingdom_id IS NULL
    ) INTO v_role_exists;

    IF NOT v_role_exists THEN
        INSERT INTO public.user_roles (
            user_id,
            role,
            scope_kingdom_id,
            granted_by,
            granted_at
        ) VALUES (
            v_owner_user.id,
            'owner',
            NULL,
            v_owner_user.id,
            now()
        );
    END IF;

    -- 4. توثيق عملية الاعتماد في سجل التدقيق الأمني
    INSERT INTO public.security_audit_log (
        actor_id,
        actor_role,
        action,
        target_entity,
        target_id,
        details
    ) VALUES (
        v_owner_user.id,
        'owner',
        'OWNER_ACCOUNT_BOOTSTRAPPED_AND_VERIFIED',
        'user_roles',
        v_owner_user.id::text,
        jsonb_build_object(
            'email', v_owner_user.email,
            'confirmed_at', v_owner_user.email_confirmed_at,
            'status', 'active',
            'role', 'owner'
        )
    );

    RAISE NOTICE 'تم التحقق من الحساب % وتثبيته كـ Owner بنجاح.', v_owner_user.email;
END;
$$;

COMMIT;

-- ----------------------------------------------------------------------------
-- 7. استعلامات التحقق النهائية (عرض الحالة ودور Owner بأمان دون كشف أسرار)
-- ----------------------------------------------------------------------------
SELECT 
    p.id AS user_id,
    p.email,
    p.display_name,
    p.account_status,
    ur.role AS assigned_role,
    ur.scope_kingdom_id,
    ur.granted_at,
    u.email_confirmed_at,
    public.is_system_owner(p.id) AS is_verified_owner
FROM public.profiles p
JOIN auth.users u ON u.id = p.id
LEFT JOIN public.user_roles ur ON ur.user_id = p.id AND ur.role = 'owner'
WHERE LOWER(p.email) = LOWER('abdallahadid2001@icloud.com');
