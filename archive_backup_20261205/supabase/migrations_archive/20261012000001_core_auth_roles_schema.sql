-- ============================================================================
-- Migration: 20261012000001_core_auth_roles_schema.sql (مصحح ومنقح أمنياً)
-- Project: intiqam_flutter (Supabase Project: ojvavmvpddswjbjxhjzh)
-- Purpose: مخطط النواة للمصادقة، الملفات الشخصية، الأدوار السبعة، الممالك،
--          الدعوات ورموز الربط، وسجل التدقيق الأمني (Append-Only).
-- ============================================================================

-- تفعيل الامتدادات الضرورية
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ----------------------------------------------------------------------------
-- 1. جدول الملفات الشخصية (profiles) المرتبط بـ auth.users
-- ----------------------------------------------------------------------------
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

-- ----------------------------------------------------------------------------
-- 2. جدول الممالك (kingdoms)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.kingdoms (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kingdom_number INT NOT NULL UNIQUE CHECK (kingdom_number BETWEEN 1 AND 1000),
    name TEXT NOT NULL,
    kingdom_owner_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_kingdoms_owner ON public.kingdoms(kingdom_owner_id);

-- ----------------------------------------------------------------------------
-- 3. جدول عضويات الممالك (kingdom_memberships)
-- ----------------------------------------------------------------------------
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

-- ----------------------------------------------------------------------------
-- 4. جدول الأدوار والصلاحيات (user_roles)
-- الأدوار السبعة المعتمدة: owner, kingdom_owner, coordinator, assistant,
--                         player, temp_player, external_player
-- معالجة قيم NULL: استخدام فهارس فريدة جزئية بدلاً من UNIQUE البسيط
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.user_roles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    role TEXT NOT NULL CHECK (role IN (
        'owner',
        'kingdom_owner',
        'coordinator',
        'assistant',
        'player',
        'temp_player',
        'external_player'
    )),
    scope_kingdom_id UUID REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    granted_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    granted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at TIMESTAMPTZ -- للصلاحيات المؤقتة والمساعدين
);

-- فهارس فريدة جزئية تضمن عدم تكرار الأدوار سواء كانت عامة (scope IS NULL) أو مقيدة بمملكة
CREATE UNIQUE INDEX IF NOT EXISTS idx_user_roles_scoped_unique
    ON public.user_roles (user_id, role, scope_kingdom_id)
    WHERE scope_kingdom_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_user_roles_global_unique
    ON public.user_roles (user_id, role)
    WHERE scope_kingdom_id IS NULL;

CREATE INDEX IF NOT EXISTS idx_user_roles_user ON public.user_roles(user_id);
CREATE INDEX IF NOT EXISTS idx_user_roles_role ON public.user_roles(role);
CREATE INDEX IF NOT EXISTS idx_user_roles_scope ON public.user_roles(scope_kingdom_id);

-- ----------------------------------------------------------------------------
-- 5. جدول الدعوات ورموز الربط الحساسة (invitations)
-- تخزين تجزئة الرمز SHA-256 لمنع كشف الرموز الصريحة في قاعدة البيانات
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.invitations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    invitation_code_hash TEXT NOT NULL UNIQUE,
    created_by UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    target_role TEXT NOT NULL CHECK (target_role IN (
        'coordinator',
        'assistant',
        'player',
        'temp_player',
        'external_player'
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

-- ----------------------------------------------------------------------------
-- 6. جدول سجل التدقيق الأمني (security_audit_log) - Append-Only
-- ----------------------------------------------------------------------------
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

-- منع التعديل أو الحذف من جدول سجل التدقيق قطعياً (Append-Only Guard)
CREATE OR REPLACE FUNCTION public.fn_prevent_audit_modification()
RETURNS TRIGGER AS $$
BEGIN
    RAISE EXCEPTION 'سجل التدقيق الأمني غير قابل للتعديل أو الحذف (Append-Only Enforcement)';
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_audit_no_update_delete ON public.security_audit_log;
CREATE TRIGGER trg_audit_no_update_delete
BEFORE UPDATE OR DELETE ON public.security_audit_log
FOR EACH ROW EXECUTE FUNCTION public.fn_prevent_audit_modification();
