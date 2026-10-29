BEGIN;

-- 1. إضافة سياسة UPDATE لصور المالك في Storage لحل مشكلة upsert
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

-- 2. السماح للـ anon بقراءة الأقسام النشطة والمنشورات المنشورة فقط
GRANT SELECT ON public.knowledge_categories TO anon;
GRANT SELECT ON public.knowledge_posts TO anon;

DROP POLICY IF EXISTS "knowledge_categories_read_active" ON public.knowledge_categories;
CREATE POLICY "knowledge_categories_read_active"
    ON public.knowledge_categories
    FOR SELECT
    TO anon, authenticated
    USING (is_active = true);

DROP POLICY IF EXISTS "knowledge_posts_read_published" ON public.knowledge_posts;
CREATE POLICY "knowledge_posts_read_published"
    ON public.knowledge_posts
    FOR SELECT
    TO anon, authenticated
    USING (status = 'published');

COMMIT;
