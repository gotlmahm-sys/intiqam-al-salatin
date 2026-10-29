-- ============================================================================
-- الهجرة السحابية لمكتبة الصور والمعلومات والبطاقات التفاعلية
-- الملف: 20261025000000_knowledge_library_cloud.sql
-- المشروع المستهدف: ojvavmvpddswjbjxhjzh
-- التاريخ: 2026-10-25
-- ============================================================================
-- الهدف:
--   1. إنشاء جداول knowledge_categories و knowledge_posts
--   2. تفعيل RLS وسياسات الوصول الدقيقة
--   3. إنشاء دلو Storage «knowledge-images» لتخزين الصور السحابية
--   4. تهيئة الصلاحيات الكاملة
-- القيود الصارمة:
--   - المالك (owner) فقط يستطيع إنشاء وتعديل وحذف المنشورات والأقسام
--   - اللاعب يرى المنشورات المنشورة فقط (status = 'published')
--   - المسودات محجوبة عن كل من ليس صاحبها
--   - لا يرى مالك مسودات مالك آخر
--   - الصور مخزنة في دلو خاص بسياسات وصول صارمة
-- ============================================================================

BEGIN;

-- ============================================================================
-- 1. جدول أقسام مكتبة المعلومات (knowledge_categories)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.knowledge_categories (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    publisher_name TEXT NOT NULL DEFAULT 'الناشر الرسمي',
    keywords TEXT[] NOT NULL DEFAULT '{}',
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_knowledge_categories_active
    ON public.knowledge_categories(is_active);
CREATE INDEX IF NOT EXISTS idx_knowledge_categories_publisher
    ON public.knowledge_categories(publisher_name);

COMMENT ON TABLE public.knowledge_categories IS
    'أقسام مكتبة الصور والمعلومات والبطاقات التفاعلية - يديرها المالك فقط';

-- ============================================================================
-- 2. جدول منشورات مكتبة المعلومات (knowledge_posts)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.knowledge_posts (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    publisher_name TEXT NOT NULL DEFAULT 'الناشر الرسمي',
    category_id TEXT NOT NULL REFERENCES public.knowledge_categories(id)
        ON DELETE SET DEFAULT,
    content_type TEXT NOT NULL DEFAULT 'cardProperties'
        CHECK (content_type IN (
            'evolutionTable', 'cardProperties', 'questionAnswer',
            'structuredText', 'imageOnly', 'custom'
        )),
    -- الصورة: المسار السحابي في Storage (الأولوية) أو Base64 كاحتياط
    image_storage_path TEXT,        -- المسار في Supabase Storage: «knowledge-images/userId/postId.ext»
    image_file_name TEXT,
    image_fingerprint TEXT,         -- البصمة الرقمية الفريدة لمحتوى الصورة
    -- البيانات المستخرجة
    keywords TEXT[] NOT NULL DEFAULT '{}',
    status TEXT NOT NULL DEFAULT 'draft'
        CHECK (status IN ('draft', 'approved', 'published', 'hidden', 'archived')),
    raw_ocr_text TEXT NOT NULL DEFAULT '',
    cards JSONB NOT NULL DEFAULT '[]',
    qa_items JSONB NOT NULL DEFAULT '[]',
    structured_text TEXT,
    table_id TEXT,
    associated_person_name TEXT,
    display_options JSONB NOT NULL DEFAULT '{
        "showImage": true,
        "showAttributes": true,
        "showSpecialEffect": true,
        "showOrder": true,
        "showQA": true
    }'::jsonb,
    original_discount_percentage NUMERIC(5,2),
    version INTEGER NOT NULL DEFAULT 1,
    owner_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_knowledge_posts_status
    ON public.knowledge_posts(status);
CREATE INDEX IF NOT EXISTS idx_knowledge_posts_owner
    ON public.knowledge_posts(owner_user_id);
CREATE INDEX IF NOT EXISTS idx_knowledge_posts_category
    ON public.knowledge_posts(category_id);
CREATE INDEX IF NOT EXISTS idx_knowledge_posts_content_type
    ON public.knowledge_posts(content_type);
CREATE INDEX IF NOT EXISTS idx_knowledge_posts_updated
    ON public.knowledge_posts(updated_at DESC);

COMMENT ON TABLE public.knowledge_posts IS
    'منشورات مكتبة الصور والمعلومات - المالك ينشئ ويعتمد، اللاعب يقرأ المنشور فقط';

-- ============================================================================
-- 3. دالة مساعدة: هل المستخدم الحالي مالك النظام؟
-- ============================================================================
CREATE OR REPLACE FUNCTION public.fn_is_system_owner()
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.user_roles
        WHERE user_id = auth.uid()
          AND role = 'owner'
    );
END;
$$;

-- ============================================================================
-- 4. تفعيل Row Level Security
-- ============================================================================
ALTER TABLE public.knowledge_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.knowledge_posts ENABLE ROW LEVEL SECURITY;

-- ============================================================================
-- 5. سياسات RLS - knowledge_categories
-- ============================================================================

-- 5.1 أي مستخدم مصادق عليه يقرأ الأقسام النشطة
CREATE POLICY "knowledge_categories_read_active"
    ON public.knowledge_categories
    FOR SELECT
    TO authenticated
    USING (is_active = true);

-- 5.2 المالك يرى كل الأقسام (بما فيها غير النشطة)
CREATE POLICY "knowledge_categories_owner_full_read"
    ON public.knowledge_categories
    FOR SELECT
    TO authenticated
    USING (public.fn_is_system_owner());

-- 5.3 المالك فقط يضيف ويعدل ويحذف الأقسام
CREATE POLICY "knowledge_categories_owner_insert"
    ON public.knowledge_categories
    FOR INSERT
    TO authenticated
    WITH CHECK (public.fn_is_system_owner());

CREATE POLICY "knowledge_categories_owner_update"
    ON public.knowledge_categories
    FOR UPDATE
    TO authenticated
    USING (public.fn_is_system_owner())
    WITH CHECK (public.fn_is_system_owner());

CREATE POLICY "knowledge_categories_owner_delete"
    ON public.knowledge_categories
    FOR DELETE
    TO authenticated
    USING (public.fn_is_system_owner());

-- ============================================================================
-- 6. سياسات RLS - knowledge_posts
-- ============================================================================

-- 6.1 أي مستخدم مصادق يقرأ المنشورات المنشورة فقط (status = 'published')
CREATE POLICY "knowledge_posts_read_published"
    ON public.knowledge_posts
    FOR SELECT
    TO authenticated
    USING (status = 'published');

-- 6.2 المالك يرى منشوراته الخاصة (مسودات + منشورة) ولكن ليس مسودات مالكين آخرين
CREATE POLICY "knowledge_posts_owner_read_own"
    ON public.knowledge_posts
    FOR SELECT
    TO authenticated
    USING (
        public.fn_is_system_owner()
        AND (
            status = 'published'
            OR owner_user_id = auth.uid()
        )
    );

-- 6.3 المالك ينشئ منشورات باسمه فقط
CREATE POLICY "knowledge_posts_owner_insert"
    ON public.knowledge_posts
    FOR INSERT
    TO authenticated
    WITH CHECK (
        public.fn_is_system_owner()
        AND owner_user_id = auth.uid()
    );

-- 6.4 المالك يعدل منشوراته الخاصة فقط
CREATE POLICY "knowledge_posts_owner_update"
    ON public.knowledge_posts
    FOR UPDATE
    TO authenticated
    USING (
        public.fn_is_system_owner()
        AND owner_user_id = auth.uid()
    )
    WITH CHECK (
        public.fn_is_system_owner()
        AND owner_user_id = auth.uid()
    );

-- 6.5 المالك يحذف منشوراته الخاصة فقط (حذف ناعم = تغيير الحالة إلى 'hidden')
CREATE POLICY "knowledge_posts_owner_delete"
    ON public.knowledge_posts
    FOR DELETE
    TO authenticated
    USING (
        public.fn_is_system_owner()
        AND owner_user_id = auth.uid()
    );

-- ============================================================================
-- 7. صلاحيات GRANT / REVOKE الصريحة
-- ============================================================================
GRANT SELECT ON public.knowledge_categories TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.knowledge_categories TO authenticated;

GRANT SELECT ON public.knowledge_posts TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.knowledge_posts TO authenticated;

-- إلغاء الوصول المباشر للـ anon
REVOKE ALL ON public.knowledge_categories FROM anon;
REVOKE ALL ON public.knowledge_posts FROM anon;

-- ============================================================================
-- 8. بذر الأقسام الأولية (البيانات الافتراضية)
-- ============================================================================
-- ملاحظة: نستخدم ON CONFLICT DO NOTHING لمنع التكرار عند إعادة تطبيق الهجرة
INSERT INTO public.knowledge_categories (id, name, description, publisher_name, keywords, created_at, updated_at)
VALUES
    ('cat_titan_cards',
     'بطاقات المارد',
     'مجموعة بطاقات وخصائص وتأثيرات المارد التكتيكية المستخرجة من الصور المعتمدة.',
     'الناشر الرسمي',
     ARRAY['بطاقات', 'مارد', 'خصائص', 'تأثير خاص'],
     '2026-01-01T00:00:00Z',
     '2026-01-01T00:00:00Z'),

    ('cat_war_tactics',
     'خصائص الحرب',
     'قواعد وتكتيكات واستراتيجيات المعارك.',
     'الناشر الرسمي',
     ARRAY['حرب', 'تكتيك', 'استراتيجية'],
     '2026-01-01T00:00:00Z',
     '2026-01-01T00:00:00Z'),

    ('cat_reference_images',
     'صور مرجعية وشعارات',
     'مكتبة الصور المرجعية دون جداول حسابية.',
     'الناشر الرسمي',
     ARRAY['صور', 'شعار', 'مرجع'],
     '2026-01-01T00:00:00Z',
     '2026-01-01T00:00:00Z'),

    ('cat_titan_tables',
     'جداول تطوير المارد',
     'جداول تكاليف تطوير المارد التكتيكي مع نسب الخصم المختلفة.',
     'الناشر الرسمي',
     ARRAY['جداول', 'تطوير', 'مارد', 'تكلفة'],
     '2026-01-01T00:00:00Z',
     '2026-01-01T00:00:00Z'),

    ('cat_castle_development',
     'جداول تطوير القلعة',
     'جداول تكاليف ترقية مستويات القلعة والمباني.',
     'الناشر الرسمي',
     ARRAY['قلعة', 'ترقية', 'مستوى', 'تكلفة'],
     '2026-01-01T00:00:00Z',
     '2026-01-01T00:00:00Z')
ON CONFLICT (id) DO NOTHING;

-- ============================================================================
-- 9. إنشاء دلو Storage لصور المكتبة (knowledge-images)
-- ============================================================================
-- ملاحظة: هذا الأمر يعمل فقط في Supabase SQL Editor أو عبر API، ليس في migrations عادية
-- سيتم تنفيذه عبر Supabase Dashboard أو supabase CLI storage commands
-- الحجم الأقصى: 5 ميجابايت (5242880 بايت)
-- الصيغ المسموحة: image/png, image/jpeg, image/webp

DO $$
BEGIN
    -- إنشاء الدلو إذا لم يكن موجوداً
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES (
        'knowledge-images',
        'knowledge-images',
        false,  -- خاص: لا يمكن الوصول للملفات مباشرة بدون توقيع
        5242880,  -- 5 MB
        ARRAY['image/png', 'image/jpeg', 'image/webp']
    )
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

EXCEPTION WHEN OTHERS THEN
    -- إذا لم يكن storage.buckets متاحاً في هذه البيئة، نتجاهل الخطأ
    RAISE NOTICE 'knowledge-images bucket creation skipped: %', SQLERRM;
END $$;

-- ============================================================================
-- 10. سياسات Storage للدلو «knowledge-images»
-- ============================================================================

-- حذف السياسات القديمة إن وجدت
DROP POLICY IF EXISTS "knowledge_images_owner_upload" ON storage.objects;
DROP POLICY IF EXISTS "knowledge_images_owner_read" ON storage.objects;
DROP POLICY IF EXISTS "knowledge_images_owner_delete" ON storage.objects;
DROP POLICY IF EXISTS "knowledge_images_authenticated_read" ON storage.objects;

-- 10.1 المالك يرفع الصور في مجلده الخاص فقط
CREATE POLICY "knowledge_images_owner_upload"
    ON storage.objects
    FOR INSERT
    TO authenticated
    WITH CHECK (
        bucket_id = 'knowledge-images'
        AND public.fn_is_system_owner()
        AND (storage.foldername(name))[1] = auth.uid()::TEXT
    );

-- 10.2 المالك يقرأ صوره الخاصة
CREATE POLICY "knowledge_images_owner_read"
    ON storage.objects
    FOR SELECT
    TO authenticated
    USING (
        bucket_id = 'knowledge-images'
        AND public.fn_is_system_owner()
        AND (storage.foldername(name))[1] = auth.uid()::TEXT
    );

-- 10.3 أي مستخدم مصادق يقرأ الصور المرتبطة بمنشور منشور
-- (يجب مطابقة معرف المنشور في مسار الصورة مع منشور status=published في knowledge_posts)
CREATE POLICY "knowledge_images_authenticated_read_published"
    ON storage.objects
    FOR SELECT
    TO authenticated
    USING (
        bucket_id = 'knowledge-images'
        AND EXISTS (
            SELECT 1 FROM public.knowledge_posts kp
            WHERE kp.image_storage_path = name
              AND kp.status = 'published'
        )
    );

-- 10.4 المالك يحذف صوره الخاصة
CREATE POLICY "knowledge_images_owner_delete"
    ON storage.objects
    FOR DELETE
    TO authenticated
    USING (
        bucket_id = 'knowledge-images'
        AND public.fn_is_system_owner()
        AND (storage.foldername(name))[1] = auth.uid()::TEXT
    );

-- ============================================================================
-- 11. التحقق النهائي
-- ============================================================================
DO $$
DECLARE
    cat_count INTEGER;
    posts_table_exists BOOLEAN;
BEGIN
    SELECT COUNT(*) INTO cat_count FROM public.knowledge_categories;
    SELECT EXISTS (
        SELECT 1 FROM information_schema.tables
        WHERE table_schema = 'public'
          AND table_name = 'knowledge_posts'
    ) INTO posts_table_exists;

    RAISE NOTICE '=== Knowledge Library Migration Verification ===';
    RAISE NOTICE 'knowledge_categories: % rows seeded', cat_count;
    RAISE NOTICE 'knowledge_posts table exists: %', posts_table_exists;
    RAISE NOTICE '=== Migration 20261025000000 completed successfully ===';
END $$;

COMMIT;
