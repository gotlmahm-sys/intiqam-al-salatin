BEGIN;

ALTER TABLE public.user_roles
    DROP CONSTRAINT IF EXISTS user_roles_role_check;

ALTER TABLE public.user_roles
    ADD CONSTRAINT user_roles_role_check CHECK (role IN (
        'owner',
        'kingdom_owner',
        'coordinator',
        'assistant',
        'assistant_coordinator',
        'assistant_kingdom',
        'player',
        'temp_player',
        'temporary_player',
        'external_player',
        'temporary_external'
    ));

ALTER TABLE public.invitations
    DROP CONSTRAINT IF EXISTS invitations_target_role_check;

ALTER TABLE public.invitations
    ADD CONSTRAINT invitations_target_role_check CHECK (target_role IN (
        'kingdom_owner',
        'coordinator',
        'assistant',
        'assistant_coordinator',
        'assistant_kingdom',
        'player',
        'temp_player',
        'temporary_player',
        'external_player',
        'temporary_external'
    ));

ALTER TABLE public.kingdoms
    ADD COLUMN IF NOT EXISTS max_assistants INT NOT NULL DEFAULT 5 CHECK (max_assistants >= 0),
    ADD COLUMN IF NOT EXISTS leader_name TEXT,
    ADD COLUMN IF NOT EXISTS leader_game_uid TEXT,
    ADD COLUMN IF NOT EXISTS leader_line_id TEXT,
    ADD COLUMN IF NOT EXISTS leader_whatsapp TEXT,
    ADD COLUMN IF NOT EXISTS leader_qr_code_url TEXT,
    ADD COLUMN IF NOT EXISTS leader_notes TEXT;

ALTER TABLE public.invitations
    ADD COLUMN IF NOT EXISTS invitee_name TEXT,
    ADD COLUMN IF NOT EXISTS invitee_game_uid TEXT,
    ADD COLUMN IF NOT EXISTS kingdom_name TEXT,
    ADD COLUMN IF NOT EXISTS kingdom_number INT,
    ADD COLUMN IF NOT EXISTS leader_line_id TEXT,
    ADD COLUMN IF NOT EXISTS leader_whatsapp TEXT,
    ADD COLUMN IF NOT EXISTS leader_qr_code_url TEXT,
    ADD COLUMN IF NOT EXISTS leader_notes TEXT,
    ADD COLUMN IF NOT EXISTS max_users INT,
    ADD COLUMN IF NOT EXISTS max_coordinators INT,
    ADD COLUMN IF NOT EXISTS max_assistants INT,
    ADD COLUMN IF NOT EXISTS max_players INT,
    ADD COLUMN IF NOT EXISTS max_active_invitations INT,
    ADD COLUMN IF NOT EXISTS default_invite_ttl_hours INT;

CREATE TABLE IF NOT EXISTS public.game_uid_conflicts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    game_uid TEXT NOT NULL,
    claimant_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
    existing_profile_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'resolved', 'rejected')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_game_uid_conflicts_uid ON public.game_uid_conflicts(game_uid);
CREATE INDEX IF NOT EXISTS idx_game_uid_conflicts_status ON public.game_uid_conflicts(status);

ALTER TABLE public.game_uid_conflicts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "game_uid_conflicts_select_owner" ON public.game_uid_conflicts;
CREATE POLICY "game_uid_conflicts_select_owner" ON public.game_uid_conflicts
FOR SELECT TO authenticated
USING (public.is_system_owner(auth.uid()));

CREATE UNIQUE INDEX IF NOT EXISTS uq_profiles_in_game_uid
    ON public.profiles (lower(btrim(in_game_uid)))
    WHERE in_game_uid IS NOT NULL;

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

    IF (NEW.in_game_uid IS DISTINCT FROM OLD.in_game_uid) THEN
        IF NOT public.is_system_owner(auth.uid())
           AND COALESCE(current_setting('app.allow_game_uid_update', true), '') <> 'on' THEN
            RAISE EXCEPTION 'لا يمكن تعديل Game UID مباشرة. استخدم ربط Game UID الآمن.';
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

CREATE OR REPLACE FUNCTION public.fn_reject_open_signup()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.raw_user_meta_data->>'invited_role' IS NULL
       AND LOWER(NEW.email) <> 'abdallahadid2001@icloud.com' THEN
        RAISE EXCEPTION 'التسجيل المفتوح غير مسموح. إنشاء الحساب يتطلب كود دعوة صالح.';
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_reject_open_signup ON auth.users;
CREATE TRIGGER trg_reject_open_signup
BEFORE INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.fn_reject_open_signup();

CREATE OR REPLACE FUNCTION public.claim_game_uid(p_game_uid TEXT)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth, extensions
LANGUAGE plpgsql AS $$
DECLARE
    v_caller UUID := auth.uid();
    v_clean TEXT := lower(btrim(p_game_uid));
    v_existing UUID;
BEGIN
    IF v_caller IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول أولاً لربط Game UID.';
    END IF;
    IF v_clean = '' THEN
        RAISE EXCEPTION 'Game UID مطلوب.';
    END IF;

    PERFORM pg_advisory_xact_lock(hashtext(v_clean));

    SELECT id INTO v_existing
    FROM public.profiles
    WHERE lower(btrim(in_game_uid)) = v_clean
      AND id <> v_caller
    LIMIT 1;

    IF v_existing IS NOT NULL THEN
        INSERT INTO public.game_uid_conflicts(game_uid, claimant_id, existing_profile_id)
        VALUES (v_clean, v_caller, v_existing);
        INSERT INTO public.security_audit_log(actor_id, actor_role, action, target_entity, target_id, details)
        VALUES (v_caller, 'pending', 'GAME_UID_CONFLICT', 'profiles', v_caller::text,
                jsonb_build_object('game_uid', v_clean, 'existing_profile_id', v_existing));
        RETURN jsonb_build_object(
            'success', false,
            'requires_review', true,
            'error', 'Game UID مستخدم بالفعل بحساب آخر. تم تعليق الربط للمراجعة وإشعار Owner.'
        );
    END IF;

    PERFORM set_config('app.allow_game_uid_update', 'on', true);
    UPDATE public.profiles
    SET in_game_uid = v_clean, updated_at = now()
    WHERE id = v_caller;

    INSERT INTO public.security_audit_log(actor_id, actor_role, action, target_entity, target_id, details)
    VALUES (v_caller, 'self', 'CLAIM_GAME_UID', 'profiles', v_caller::text,
            jsonb_build_object('game_uid', v_clean));

    RETURN jsonb_build_object('success', true, 'game_uid', v_clean);
END;
$$;

REVOKE ALL ON FUNCTION public.claim_game_uid(TEXT) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.claim_game_uid(TEXT) TO authenticated;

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
          AND ur.role IN ('coordinator', 'kingdom_owner', 'assistant_kingdom')
    )
);

DROP POLICY IF EXISTS "invitations_create_authorized" ON public.invitations;
CREATE POLICY "invitations_create_authorized" ON public.invitations
FOR INSERT TO authenticated
WITH CHECK (
    public.is_system_owner(auth.uid())
    OR (
        kingdom_id IS NOT NULL
        AND public.has_role('kingdom_owner', kingdom_id, auth.uid())
        AND target_role IN ('coordinator', 'assistant', 'assistant_kingdom', 'player')
    )
    OR (
        kingdom_id IS NOT NULL
        AND public.has_role('coordinator', kingdom_id, auth.uid())
        AND target_role IN ('assistant', 'player', 'temp_player', 'external_player')
    )
);

REVOKE UPDATE ON public.kingdoms FROM authenticated;
GRANT UPDATE(name, is_active) ON public.kingdoms TO authenticated;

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
    v_reg_assistants INT := 0;
    v_reg_players INT := 0;
    v_res_active INT := 0;
    v_res_coords INT := 0;
    v_res_assistants INT := 0;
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

    SELECT COUNT(DISTINCT user_id) INTO v_reg_assistants
    FROM public.user_roles
    WHERE scope_kingdom_id = p_kingdom_id AND role = 'assistant_kingdom';

    SELECT COUNT(DISTINCT user_id) INTO v_reg_players
    FROM public.user_roles
    WHERE scope_kingdom_id = p_kingdom_id AND role = 'player';

    SELECT
        COUNT(*) FILTER (WHERE used_at IS NULL AND revoked_at IS NULL AND expires_at > now()),
        COUNT(*) FILTER (WHERE used_at IS NULL AND revoked_at IS NULL AND expires_at > now() AND target_role = 'coordinator'),
        COUNT(*) FILTER (WHERE used_at IS NULL AND revoked_at IS NULL AND expires_at > now() AND target_role = 'assistant_kingdom'),
        COUNT(*) FILTER (WHERE used_at IS NULL AND revoked_at IS NULL AND expires_at > now() AND target_role = 'player'),
        COUNT(*) FILTER (WHERE used_at IS NOT NULL),
        COUNT(*) FILTER (WHERE used_at IS NULL AND (revoked_at IS NOT NULL OR expires_at <= now()))
    INTO v_res_active, v_res_coords, v_res_assistants, v_res_players, v_consumed, v_revoked_or_expired
    FROM public.invitations
    WHERE kingdom_id = p_kingdom_id;

    RETURN jsonb_build_object(
        'kingdom_id', p_kingdom_id,
        'kingdom_number', v_kingdom.kingdom_number,
        'max_users', v_kingdom.max_users,
        'max_coordinators', v_kingdom.max_coordinators,
        'max_assistants', v_kingdom.max_assistants,
        'max_players', v_kingdom.max_players,
        'max_active_invitations', v_kingdom.max_active_invitations,
        'default_invite_ttl_hours', v_kingdom.default_invite_ttl_hours,
        'registered_users', v_reg_users,
        'registered_coordinators', v_reg_coords,
        'registered_assistants', v_reg_assistants,
        'registered_players', v_reg_players,
        'reserved_active_invites', v_res_active,
        'reserved_coordinator_invites', v_res_coords,
        'reserved_assistant_invites', v_res_assistants,
        'reserved_player_invites', v_res_players,
        'consumed_invites', v_consumed,
        'revoked_or_expired_invites', v_revoked_or_expired
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_kingdom_quota_usage(UUID) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.get_kingdom_quota_usage(UUID) TO authenticated;

DROP FUNCTION IF EXISTS public.owner_upsert_kingdom(INT, TEXT, INT, INT, INT, INT, INT, BOOLEAN);

CREATE OR REPLACE FUNCTION public.owner_upsert_kingdom(
    p_kingdom_number INT,
    p_name TEXT,
    p_max_users INT DEFAULT 200,
    p_max_coordinators INT DEFAULT 10,
    p_max_assistants INT DEFAULT 5,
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
        max_assistants,
        max_players,
        max_active_invitations,
        default_invite_ttl_hours,
        is_active
    ) VALUES (
        p_kingdom_number,
        p_name,
        p_max_users,
        p_max_coordinators,
        p_max_assistants,
        p_max_players,
        p_max_active_invitations,
        p_default_invite_ttl_hours,
        p_is_active
    )
    ON CONFLICT (kingdom_number) DO UPDATE SET
        name = EXCLUDED.name,
        max_users = EXCLUDED.max_users,
        max_coordinators = EXCLUDED.max_coordinators,
        max_assistants = EXCLUDED.max_assistants,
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
            'max_assistants', v_row.max_assistants,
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
        'max_assistants', v_row.max_assistants,
        'max_players', v_row.max_players,
        'max_active_invitations', v_row.max_active_invitations,
        'default_invite_ttl_hours', v_row.default_invite_ttl_hours,
        'is_active', v_row.is_active
    );
END;
$$;

REVOKE ALL ON FUNCTION public.owner_upsert_kingdom(INT, TEXT, INT, INT, INT, INT, INT, INT, BOOLEAN) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.owner_upsert_kingdom(INT, TEXT, INT, INT, INT, INT, INT, INT, BOOLEAN) TO authenticated;

DROP FUNCTION IF EXISTS public.create_invitation_with_quota(UUID, TEXT, TEXT, TIMESTAMPTZ, BOOLEAN, UUID);

CREATE OR REPLACE FUNCTION public.create_invitation_with_quota(
    p_kingdom_id UUID,
    p_target_role TEXT,
    p_code_hash TEXT,
    p_expires_at TIMESTAMPTZ DEFAULT NULL,
    p_is_instant_token BOOLEAN DEFAULT FALSE,
    p_target_coordinator_id UUID DEFAULT NULL,
    p_invitee_name TEXT DEFAULT NULL,
    p_invitee_game_uid TEXT DEFAULT NULL,
    p_kingdom_name TEXT DEFAULT NULL,
    p_kingdom_number INT DEFAULT NULL,
    p_leader_line_id TEXT DEFAULT NULL,
    p_leader_whatsapp TEXT DEFAULT NULL,
    p_leader_qr_code_url TEXT DEFAULT NULL,
    p_leader_notes TEXT DEFAULT NULL,
    p_max_users INT DEFAULT NULL,
    p_max_coordinators INT DEFAULT NULL,
    p_max_assistants INT DEFAULT NULL,
    p_max_players INT DEFAULT NULL,
    p_max_active_invitations INT DEFAULT NULL,
    p_default_invite_ttl_hours INT DEFAULT NULL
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

    IF p_target_role NOT IN ('kingdom_owner', 'coordinator', 'assistant_kingdom', 'player') THEN
        RAISE EXCEPTION 'الدور المستهدف (%) غير متاح في التشغيل الحالي', p_target_role;
    END IF;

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
            RAISE EXCEPTION 'غير مصرح: إنشاء دعوات المنسقين والمساعدين واللاعبين محصور بقائد المملكة';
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
    ELSIF p_target_role = 'assistant_kingdom' THEN
        SELECT COUNT(DISTINCT user_id) INTO v_reg_role
        FROM public.user_roles WHERE scope_kingdom_id = p_kingdom_id AND role = 'assistant_kingdom';
        SELECT COUNT(*) INTO v_res_role
        FROM public.invitations
        WHERE kingdom_id = p_kingdom_id AND target_role = 'assistant_kingdom'
          AND used_at IS NULL AND revoked_at IS NULL AND expires_at > now();
        IF (v_reg_role + v_res_role) >= v_kingdom.max_assistants THEN
            RAISE EXCEPTION 'تم بلوغ حصة مساعدي المملكة (%)', v_kingdom.max_assistants;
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
        now() + make_interval(hours => COALESCE(p_default_invite_ttl_hours, v_kingdom.default_invite_ttl_hours))
    );

    INSERT INTO public.invitations (
        invitation_code_hash,
        created_by,
        target_role,
        kingdom_id,
        target_coordinator_id,
        expires_at,
        is_instant_token,
        invitee_name,
        invitee_game_uid,
        kingdom_name,
        kingdom_number,
        leader_line_id,
        leader_whatsapp,
        leader_qr_code_url,
        leader_notes,
        max_users,
        max_coordinators,
        max_assistants,
        max_players,
        max_active_invitations,
        default_invite_ttl_hours
    ) VALUES (
        p_code_hash,
        v_caller,
        p_target_role,
        p_kingdom_id,
        p_target_coordinator_id,
        v_effective_expires,
        p_is_instant_token,
        p_invitee_name,
        p_invitee_game_uid,
        p_kingdom_name,
        p_kingdom_number,
        p_leader_line_id,
        p_leader_whatsapp,
        p_leader_qr_code_url,
        p_leader_notes,
        p_max_users,
        p_max_coordinators,
        p_max_assistants,
        p_max_players,
        p_max_active_invitations,
        p_default_invite_ttl_hours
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

REVOKE ALL ON FUNCTION public.create_invitation_with_quota(UUID, TEXT, TEXT, TIMESTAMPTZ, BOOLEAN, UUID, TEXT, TEXT, TEXT, INT, TEXT, TEXT, TEXT, TEXT, INT, INT, INT, INT, INT, INT) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.create_invitation_with_quota(UUID, TEXT, TEXT, TIMESTAMPTZ, BOOLEAN, UUID, TEXT, TEXT, TEXT, INT, TEXT, TEXT, TEXT, TEXT, INT, INT, INT, INT, INT, INT) TO authenticated;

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
    IF v_invite.target_role NOT IN ('kingdom_owner', 'coordinator', 'assistant_kingdom', 'player') THEN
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
        'kingdom_number', COALESCE(v_invite.kingdom_number, v_kingdom.kingdom_number),
        'kingdom_name', COALESCE(v_invite.kingdom_name, v_kingdom.name),
        'invitee_name', v_invite.invitee_name,
        'invitee_game_uid', v_invite.invitee_game_uid,
        'leader_line_id', v_invite.leader_line_id,
        'leader_whatsapp', v_invite.leader_whatsapp,
        'leader_qr_code_url', v_invite.leader_qr_code_url,
        'leader_notes', v_invite.leader_notes,
        'max_users', v_invite.max_users,
        'max_coordinators', v_invite.max_coordinators,
        'max_assistants', v_invite.max_assistants,
        'max_players', v_invite.max_players,
        'max_active_invitations', v_invite.max_active_invitations,
        'default_invite_ttl_hours', v_invite.default_invite_ttl_hours,
        'expires_at', v_invite.expires_at
    );
END;
$$;

REVOKE ALL ON FUNCTION public.validate_invitation_code(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.validate_invitation_code(TEXT) TO authenticated, service_role;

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
    IF v_invite.target_role NOT IN ('kingdom_owner', 'coordinator', 'assistant_kingdom', 'player') THEN
        RAISE EXCEPTION 'الدور المرتبط بالدعوة غير متاح في التشغيل الحالي';
    END IF;

    IF v_invite.kingdom_id IS NOT NULL THEN
        SELECT * INTO v_kingdom FROM public.kingdoms WHERE id = v_invite.kingdom_id FOR UPDATE;
        IF NOT FOUND OR NOT v_kingdom.is_active THEN
            RAISE EXCEPTION 'المملكة المرتبطة بالدعوة غير متاحة';
        END IF;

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
    SET account_status = 'active',
        display_name = COALESCE(NULLIF(btrim(v_invite.invitee_name), ''), display_name),
        updated_at = now()
    WHERE id = p_user_id;

    IF v_invite.kingdom_id IS NOT NULL THEN
        IF v_invite.target_role = 'kingdom_owner' THEN
            UPDATE public.kingdoms
            SET kingdom_owner_id = p_user_id,
                name = COALESCE(NULLIF(btrim(v_invite.kingdom_name), ''), name),
                leader_name = COALESCE(NULLIF(btrim(v_invite.invitee_name), ''), leader_name),
                leader_game_uid = COALESCE(NULLIF(btrim(v_invite.invitee_game_uid), ''), leader_game_uid),
                leader_line_id = COALESCE(v_invite.leader_line_id, leader_line_id),
                leader_whatsapp = COALESCE(v_invite.leader_whatsapp, leader_whatsapp),
                leader_qr_code_url = COALESCE(v_invite.leader_qr_code_url, leader_qr_code_url),
                leader_notes = COALESCE(v_invite.leader_notes, leader_notes),
                updated_at = now()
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
        'kingdom_number', v_kingdom.kingdom_number,
        'coordinator_id', COALESCE(v_invite.target_coordinator_id, v_invite.created_by),
        'action', CASE WHEN v_invite.target_role = 'coordinator' THEN 'coordinator_changed' ELSE 'account_created' END
    );
END;
$$;

REVOKE ALL ON FUNCTION public.redeem_invitation_for_user(TEXT, UUID) FROM anon, authenticated, public;
GRANT EXECUTE ON FUNCTION public.redeem_invitation_for_user(TEXT, UUID) TO service_role;

COMMIT;