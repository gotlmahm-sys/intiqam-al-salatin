-- ============================================================================
-- Migration: 20261013000000_unify_assistant_permissions.sql
-- Project: Intiqam Al-Salateen (ojvavmvpddswjbjxhjzh)
-- Purpose: 
--   1. [REQ-38] توحيد مفاتيح صلاحيات المساعد بين قيود الجدول وسياسات RLS
--      بدعم الصيغة المعتمدة (snake_case) مع استمرار التوافق المزدوج.
--   2. [REQ-41] فرض فحص انتهاء الصلاحيات الصارم (expires_at > now()) في RLS.
--   3. حماية سياسات RLS لجداول الحروب ومخزن المرفقات war-attachments.
--
-- تنبيه أمني: هذا الملف تم إعداده تكميلياً داخل المستودع للفحص المحلي،
-- ولا يتم تطبيقه على قاعدة البيانات الحية إلا بإذن واعتماد صريح من المستخدم.
-- ============================================================================

-- 1. تحديث قيد التحقق في جدول assistant_permissions ليدعم كلا الصيغتين مع اعتماد snake_case
ALTER TABLE public.assistant_permissions
DROP CONSTRAINT IF EXISTS assistant_permissions_permission_key_check;

ALTER TABLE public.assistant_permissions
ADD CONSTRAINT assistant_permissions_permission_key_check
CHECK (permission_key IN (
    -- الصيغة القياسية المعتمدة (snake_case)
    'view_player_profiles',
    'edit_war_matrix',
    'input_on_behalf',
    'review_and_approve',
    'manage_opponent_data',
    'open_close_intervals',
    'export_war_reports',
    -- الصيغة التوافقية السابقة (camelCase)
    'viewPlayerProfiles',
    'editWarMatrix',
    'inputOnBehalf',
    'reviewAndApprove',
    'manageOpponentData',
    'openCloseIntervals',
    'exportWarReports'
));

-- 2. تحديث سياسات coordinator_army_records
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
                        AND ap.permission_key IN ('view_player_profiles', 'viewPlayerProfiles')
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
                        AND ap.permission_key IN ('edit_war_matrix', 'editWarMatrix')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
          )
    )
);

-- 3. تحديث سياسات war_intervals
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
                        AND ap.permission_key IN ('open_close_intervals', 'openCloseIntervals')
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
                        AND ap.permission_key IN ('open_close_intervals', 'openCloseIntervals')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
);

-- 4. تحديث سياسات war_participants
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
                        AND ap.permission_key IN ('edit_war_matrix', 'editWarMatrix')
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
                        AND ap.permission_key IN ('edit_war_matrix', 'editWarMatrix')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
);

-- 5. تحديث سياسات war_entries
DROP POLICY IF EXISTS "war_entries_manage" ON public.war_entries;
CREATE POLICY "war_entries_manage" ON public.war_entries
FOR ALL TO authenticated
USING (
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
                        AND ap.permission_key IN ('input_on_behalf', 'inputOnBehalf')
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
                        AND ap.permission_key IN ('input_on_behalf', 'inputOnBehalf')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
);

-- 6. تحديث سياسات war_opponents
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
                        AND ap.permission_key IN ('manage_opponent_data', 'manageOpponentData')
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
                        AND ap.permission_key IN ('manage_opponent_data', 'manageOpponentData')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
);

-- 7. تحديث سياسات war_snapshots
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
                        AND ap.permission_key IN ('review_and_approve', 'reviewAndApprove')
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
                        AND ap.permission_key IN ('review_and_approve', 'reviewAndApprove')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (w.kingdom_id IS NULL AND EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = auth.uid() AND ur.role IN ('coordinator', 'kingdom_owner')))
          )
    )
);

-- 8. ضمان وجود مخزن المرفقات war-attachments وتحديث سياساته
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'war-attachments',
    'war-attachments',
    FALSE,
    5242880,
    ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
)
ON CONFLICT (id) DO UPDATE
SET file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf'];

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
                        AND ap.permission_key IN ('export_war_reports', 'exportWarReports')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
                  OR EXISTS (SELECT 1 FROM public.kingdom_memberships km WHERE km.kingdom_id = w.kingdom_id AND km.user_id = auth.uid())
              )
        )
    )
);

-- 8.5 تعديل قيد التحقق من رقم المملكة في جدول kingdoms ليدعم الأرقام فوق 1000 بأمان
ALTER TABLE public.kingdoms DROP CONSTRAINT IF EXISTS kingdoms_kingdom_number_check;
ALTER TABLE public.kingdoms ADD CONSTRAINT kingdoms_kingdom_number_check CHECK (kingdom_number > 0);

-- 8.6 إسقاط أي توقيعات قديمة للدالة لمنع تكرار التحميل الزائد (Overload Conflict)
DROP FUNCTION IF EXISTS public.approve_pending_user(UUID, TEXT, UUID);
DROP FUNCTION IF EXISTS public.approve_pending_user(UUID, TEXT, TEXT);

-- 9. دالة اعتماد الحساب وتعيين الدور للمنسق وصاحب المملكة والمالك
CREATE OR REPLACE FUNCTION public.approve_pending_user(
    p_target_user_id UUID,
    p_assigned_role TEXT DEFAULT 'player',
    p_kingdom_id TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
    v_caller UUID := auth.uid();
    v_is_owner BOOLEAN;
    v_is_coord BOOLEAN;
    v_is_king_owner BOOLEAN;
    v_resolved_kingdom_id UUID := NULL;
    v_kd_num INT := NULL;
    v_existing_owner_id UUID := NULL;
BEGIN
    -- 1. التحقق من المصادقة
    IF v_caller IS NULL THEN
        RAISE EXCEPTION 'يجب تسجيل الدخول لتنفيذ هذه العملية';
    END IF;

    -- 2. منع المستخدم من اعتماد نفسه
    IF p_target_user_id = v_caller THEN
        RAISE EXCEPTION 'لا يمكن للمستخدم اعتماد حسابه بنفسه';
    END IF;

    -- 3. التحقق من وجود المستخدم المراد اعتماده
    IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = p_target_user_id) THEN
        RAISE EXCEPTION 'المستخدم المراد اعتماده غير موجود في النظام';
    END IF;

    -- 4. التحقق من هوية المنفذ
    v_is_owner := public.is_system_owner(v_caller);

    -- استخراج ومعالجة رقم المملكة أو UUID المعطى
    IF p_kingdom_id IS NOT NULL AND trim(p_kingdom_id) <> '' THEN
        IF p_kingdom_id ~ '^[0-9]+$' THEN
            v_kd_num := p_kingdom_id::INT;
            SELECT id INTO v_resolved_kingdom_id FROM public.kingdoms WHERE kingdom_number = v_kd_num;
        ELSIF p_kingdom_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
            SELECT id, kingdom_number INTO v_resolved_kingdom_id, v_kd_num FROM public.kingdoms WHERE id = p_kingdom_id::UUID;
        ELSE
            SELECT id, kingdom_number INTO v_resolved_kingdom_id, v_kd_num FROM public.kingdoms WHERE name = p_kingdom_id;
        END IF;

        IF v_resolved_kingdom_id IS NOT NULL THEN
            v_is_coord := public.has_role('coordinator', v_resolved_kingdom_id, v_caller);
            v_is_king_owner := public.has_role('kingdom_owner', v_resolved_kingdom_id, v_caller);
        ELSE
            v_is_coord := false;
            v_is_king_owner := false;
        END IF;
    ELSE
        v_is_coord := false;
        v_is_king_owner := false;
    END IF;

    -- التحقق من صلاحية المنفذ: المالك العام، أو منسق/صاحب المملكة للمملكة المحددة
    IF NOT (v_is_owner OR v_is_coord OR v_is_king_owner) THEN
        RAISE EXCEPTION 'غير مصرح لك باعتماد حسابات المستخدمين في هذه المملكة';
    END IF;

    -- 5. منع تصعيد الصلاحيات (Privilege Escalation Prevention)
    IF p_assigned_role = 'owner' THEN
        RAISE EXCEPTION 'لا يمكن منح دور مالك النظام عبر دالة اعتماد المستخدم';
    END IF;

    IF p_assigned_role = 'kingdom_owner' AND NOT v_is_owner THEN
        RAISE EXCEPTION 'دور صاحب المملكة يمنحه مالك النظام حصراً';
    END IF;

    -- غير المالك لا يمكنه الاعتماد خارج نطاق مملكته
    IF NOT v_is_owner AND v_resolved_kingdom_id IS NULL THEN
        RAISE EXCEPTION 'يجب تحديد المملكة المصرح لك بها لاعتماد المستخدم';
    END IF;

    -- 6. إنشاء أو ربط سجل المملكة عند اعتماد صاحب مملكة جديد من قِبل المالك (Q-27 / Req 5)
    -- مع حظر الاستيلاء على مملكة مسجلة لصاحب آخر ومنع نقل الملكية تلقائياً
    IF v_is_owner AND p_assigned_role = 'kingdom_owner' THEN
        IF v_resolved_kingdom_id IS NOT NULL THEN
            SELECT kingdom_owner_id INTO v_existing_owner_id
            FROM public.kingdoms
            WHERE id = v_resolved_kingdom_id;

            IF v_existing_owner_id IS NOT NULL AND v_existing_owner_id <> p_target_user_id THEN
                RAISE EXCEPTION 'المملكة المحددة مسجلة بالفعل لصاحب مملكة آخر ولا يمكن نقل ملكيتها تلقائياً';
            END IF;

            UPDATE public.kingdoms
            SET kingdom_owner_id = p_target_user_id,
                updated_at = now()
            WHERE id = v_resolved_kingdom_id;
        ELSIF v_kd_num IS NOT NULL THEN
            SELECT id, kingdom_owner_id INTO v_resolved_kingdom_id, v_existing_owner_id
            FROM public.kingdoms
            WHERE kingdom_number = v_kd_num;

            IF v_resolved_kingdom_id IS NOT NULL THEN
                IF v_existing_owner_id IS NOT NULL AND v_existing_owner_id <> p_target_user_id THEN
                    RAISE EXCEPTION 'المملكة رقم % مسجلة بالفعل لصاحب مملكة آخر ولا يمكن نقل ملكيتها تلقائياً', v_kd_num;
                END IF;

                UPDATE public.kingdoms
                SET kingdom_owner_id = p_target_user_id,
                    updated_at = now()
                WHERE id = v_resolved_kingdom_id;
            ELSE
                INSERT INTO public.kingdoms (
                    kingdom_number,
                    name,
                    kingdom_owner_id
                ) VALUES (
                    v_kd_num,
                    'مملكة #' || v_kd_num,
                    p_target_user_id
                )
                RETURNING id INTO v_resolved_kingdom_id;
            END IF;
        END IF;
    END IF;

    -- 7. تفعيل الحساب
    UPDATE public.profiles
    SET account_status = 'active',
        updated_at = now()
    WHERE id = p_target_user_id;

    -- 8. تعيين الدور
    INSERT INTO public.user_roles (
        user_id,
        role,
        scope_kingdom_id,
        granted_by
    )
    SELECT p_target_user_id, p_assigned_role, v_resolved_kingdom_id, v_caller
    WHERE NOT EXISTS (
        SELECT 1 FROM public.user_roles
        WHERE user_id = p_target_user_id
          AND role = p_assigned_role
          AND (scope_kingdom_id IS NOT DISTINCT FROM v_resolved_kingdom_id)
    );

    -- 9. إضافة عضوية المملكة إن وُجدت
    IF v_resolved_kingdom_id IS NOT NULL THEN
        INSERT INTO public.kingdom_memberships (
            kingdom_id,
            user_id,
            membership_status,
            coordinator_id
        ) VALUES (
            v_resolved_kingdom_id,
            p_target_user_id,
            'active',
            v_caller
        )
        ON CONFLICT (kingdom_id, user_id) DO UPDATE
        SET membership_status = 'active';
    END IF;

    -- 10. تحديث سجل طلب اعتماد صاحب المملكة إن وُجد
    UPDATE public.kingdom_owner_requests
    SET status = 'approved',
        reviewed_at = now(),
        reviewed_by = v_caller
    WHERE user_id = p_target_user_id
      AND status = 'pending_approval';

    -- 11. تسجيل التدقيق الأمني (Append-Only Enforcement بمطابقة أعمدة الجدول)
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
        'USER_ACCOUNT_APPROVED',
        'profiles',
        p_target_user_id::text,
        jsonb_build_object(
            'role', p_assigned_role,
            'kingdom_id', v_resolved_kingdom_id,
            'kingdom_number', v_kd_num,
            'approved_by', v_caller
        )
    );

    RETURN jsonb_build_object(
        'success', true,
        'user_id', p_target_user_id,
        'role', p_assigned_role,
        'kingdom_id', v_resolved_kingdom_id,
        'status', 'active'
    );
END;
$$;

REVOKE ALL ON FUNCTION public.approve_pending_user(UUID, TEXT, TEXT) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.approve_pending_user(UUID, TEXT, TEXT) TO authenticated;

-- ============================================================================
-- 10. جدول طلبات اعتماد أصحاب الممالك وسياسات الأمان والحماية ضد التكرار
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.kingdom_owner_requests (
    id TEXT PRIMARY KEY DEFAULT ('req-' || extract(epoch from now())::bigint || '-' || substr(gen_random_uuid()::text, 1, 8)),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    user_email TEXT NOT NULL,
    user_display_name TEXT,
    kingdom_id TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending_approval' CHECK (status IN ('draft', 'pending_approval', 'approved', 'rejected', 'expired', 'suspended')),
    requested_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    reviewed_at TIMESTAMPTZ,
    reviewed_by UUID REFERENCES public.profiles(id),
    notes TEXT,
    rejection_reason TEXT
);

-- منع التكرار غير المقصود: لا يجوز وجود أكثر من طلب معلق لنفس المستخدم ونفس المملكة
CREATE UNIQUE INDEX IF NOT EXISTS idx_pending_kingdom_owner_requests 
ON public.kingdom_owner_requests(user_id, kingdom_id) 
WHERE (status = 'pending_approval');

-- فهرس لتسريع استعلامات المالك للطلبات المعلقة
CREATE INDEX IF NOT EXISTS idx_kingdom_owner_requests_status 
ON public.kingdom_owner_requests(status);

-- تفعيل سياسات الأمان على مستوى الصفوف (RLS)
ALTER TABLE public.kingdom_owner_requests ENABLE ROW LEVEL SECURITY;

-- سياسة القراءة: مقدم الطلب يرى طلبه الخاص، ومالك النظام (Owner) يرى كافة الطلبات
DROP POLICY IF EXISTS "kingdom_owner_requests_select" ON public.kingdom_owner_requests;
CREATE POLICY "kingdom_owner_requests_select" ON public.kingdom_owner_requests
FOR SELECT TO authenticated
USING (
    auth.uid() = user_id
    OR public.is_system_owner(auth.uid())
);

-- سياسة الإنشاء: المستخدم يقدم طلباً لنفسه فقط وبحالة معلقة دون تحديد مراجع
DROP POLICY IF EXISTS "kingdom_owner_requests_insert" ON public.kingdom_owner_requests;
CREATE POLICY "kingdom_owner_requests_insert" ON public.kingdom_owner_requests
FOR INSERT TO authenticated
WITH CHECK (
    auth.uid() = user_id
    AND status = 'pending_approval'
    AND reviewed_at IS NULL
    AND reviewed_by IS NULL
);

-- سياسة التحديث: مالك النظام (Owner) وحده المخول باعتماد أو رفض الطلبات
DROP POLICY IF EXISTS "kingdom_owner_requests_update" ON public.kingdom_owner_requests;
CREATE POLICY "kingdom_owner_requests_update" ON public.kingdom_owner_requests
FOR UPDATE TO authenticated
USING (
    public.is_system_owner(auth.uid())
)
WITH CHECK (
    public.is_system_owner(auth.uid())
);

-- سياسة الحذف: مالك النظام فقط
DROP POLICY IF EXISTS "kingdom_owner_requests_delete" ON public.kingdom_owner_requests;
CREATE POLICY "kingdom_owner_requests_delete" ON public.kingdom_owner_requests
FOR DELETE TO authenticated
USING (
    public.is_system_owner(auth.uid())
);

