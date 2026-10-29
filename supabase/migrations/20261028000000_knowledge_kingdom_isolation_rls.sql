-- ============================================================================
-- الهجرة السحابية: فرض عزل الممالك على مستوى خادم Supabase وقواعد RLS وStorage
-- الملف: 20261028000000_knowledge_kingdom_isolation_rls.sql
-- المشروع المستهدف: ojvavmvpddswjbjxhjzh
-- التاريخ: 2026-10-28
-- ============================================================================
-- الهدف:
--   1. سد الثغرة الأمنية المكتشفة في سياسة القراءة لجدول knowledge_posts
--   2. منع استرجاع المنشورات المقيدة بممالك معينة إلا للمستخدمين الذين يملكون
--      عضوية نشطة وموثقة على الخادم في تلك الممالك، أو لمالك النظام
--   3. حماية الصور في Storage بحيث لا يمكن تحميل صورة منشور مقيد من قبل لاعب
--      في مملكة أخرى
--   4. عدم الاعتماد على أي رقم مملكة يرسله العميل دون التحقق من جدول kingdom_memberships
-- ============================================================================

BEGIN;

-- ============================================================================
-- 1. دالة أمنية: التحقق من صلاحية قراءة المنشور وعزل الممالك (SECURITY DEFINER)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.fn_can_user_read_knowledge_post(
    p_status TEXT,
    p_owner_user_id UUID,
    p_display_options JSONB
)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_caller_id UUID;
    v_target_kingdoms JSONB;
BEGIN
    v_caller_id := auth.uid();

    -- إذا لم يكن المستخدم مصادقاً عليه (anon)، يُمنع من القراءة
    IF v_caller_id IS NULL THEN
        RETURN FALSE;
    END IF;

    -- 1. المالك الحقيقي للمنشور أو مالك النظام: يرى كل شيء (مسودات + منشورة)
    IF v_caller_id = p_owner_user_id OR public.fn_is_system_owner() THEN
        RETURN TRUE;
    END IF;

    -- 2. لغير المالك: يجب أن تكون حالة المنشور 'published' حصراً
    IF p_status <> 'published' THEN
        RETURN FALSE;
    END IF;

    -- 3. فحص الممالك المستهدفة داخل display_options
    v_target_kingdoms := p_display_options->'targetKingdoms';

    -- إذا كان الحقل غير موجود، أو فارغاً، أو ليس مصفوفة: فالمنشور عام متاح لجميع المستخدمين المسجلين
    IF v_target_kingdoms IS NULL 
       OR jsonb_typeof(v_target_kingdoms) <> 'array' 
       OR jsonb_array_length(v_target_kingdoms) = 0 THEN
        RETURN TRUE;
    END IF;

    -- 4. إذا كان المنشور مقيداً بممالك معينة: نتحقق من وجود عضوية نشطة للمستخدم
    --    في جدول kingdom_memberships لمملكة يكون رقمها موجوداً داخل المصفوفة targetKingdoms
    RETURN EXISTS (
        SELECT 1
        FROM public.kingdom_memberships km
        JOIN public.kingdoms k ON k.id = km.kingdom_id
        WHERE km.user_id = v_caller_id
          AND km.membership_status = 'active'
          AND v_target_kingdoms @> to_jsonb(k.kingdom_number)
    );
END;
$$;

COMMENT ON FUNCTION public.fn_can_user_read_knowledge_post IS
    'تفحص صلاحية المستخدم المصادق لقراءة المنشور بناء على عضويات الممالك النشطة على الخادم ودور المالك';

-- ============================================================================
-- 2. تحديث سياسات RLS على جدول knowledge_posts
-- ============================================================================

-- حذف السياسات القديمة الأوسع التي كانت تسمح بقراءة جميع المنشورات المنشورة دون عزل الممالك
DROP POLICY IF EXISTS "knowledge_posts_read_published" ON public.knowledge_posts;
DROP POLICY IF EXISTS "knowledge_posts_owner_read_own" ON public.knowledge_posts;
DROP POLICY IF EXISTS "knowledge_posts_read_policy" ON public.knowledge_posts;

-- سياسة القراءة الموحدة والمحمية أمنياً على مستوى الخادم
CREATE POLICY "knowledge_posts_read_policy"
    ON public.knowledge_posts
    FOR SELECT
    TO authenticated
    USING (
        public.fn_can_user_read_knowledge_post(status, owner_user_id, display_options)
    );

-- ============================================================================
-- 3. تحديث سياسات Storage لدلو «knowledge-images»
-- ============================================================================

-- حذف سياسة القراءة القديمة الأوسع
DROP POLICY IF EXISTS "knowledge_images_authenticated_read_published" ON storage.objects;
DROP POLICY IF EXISTS "knowledge_images_authenticated_read_scoped" ON storage.objects;

-- سياسة قراءة الصور المقيدة بالممالك والمنشورات المعتمدة
CREATE POLICY "knowledge_images_authenticated_read_scoped"
    ON storage.objects
    FOR SELECT
    TO authenticated
    USING (
        bucket_id = 'knowledge-images'
        AND (
            -- صوره الخاصة كمالك للنظام في مجلده
            (public.fn_is_system_owner() AND (storage.foldername(name))[1] = auth.uid()::TEXT)
            OR
            -- أو صورة مرتبطة بمنشور يملك المستخدم صلاحية قراءته وفق عزل الممالك
            EXISTS (
                SELECT 1 FROM public.knowledge_posts kp
                WHERE kp.image_storage_path = name
                  AND public.fn_can_user_read_knowledge_post(kp.status, kp.owner_user_id, kp.display_options)
            )
        )
    );

-- 3.3 سياسة تحديث واستبدال الصور للمالك (upsert)
DROP POLICY IF EXISTS "knowledge_images_owner_update" ON storage.objects;
CREATE POLICY "knowledge_images_owner_update"
    ON storage.objects
    FOR UPDATE
    TO authenticated
    USING (
        bucket_id = 'knowledge-images'
        AND public.fn_is_system_owner()
        AND (storage.foldername(name))[1] = auth.uid()::TEXT
    )
    WITH CHECK (
        bucket_id = 'knowledge-images'
        AND public.fn_is_system_owner()
        AND (storage.foldername(name))[1] = auth.uid()::TEXT
    );

COMMIT;
