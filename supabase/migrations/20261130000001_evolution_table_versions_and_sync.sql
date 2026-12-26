-- ==============================================================================
-- 20261130000001_evolution_table_versions_and_sync.sql
-- Migration محلية: دعم إصدارات جداول التطوير المنشورة الثابتة (Immutable Published Versions)
-- الترتيب: يُطبّق بعد 20261126000000_evolution_tables_cloud_schema_and_rls.sql
-- الهدف: فصل مسودات المالك القابلة للتعديل عن الإصدارات المنشورة الثابتة التي تستخدمها
--         حاسبات اللاعبين، وضمان بقاء الإصدارات التاريخية قابلة للقراءة.
-- تنبيه أمني: ملف محلي جاهز للمراجعة، ولا يُطبق على Supabase الحي دون موافقة صريحة.
-- ==============================================================================

BEGIN;

-- 1. أعمدة ربط الإصدار المنشور والأرشفة على public.evolution_tables
ALTER TABLE public.evolution_tables
    ADD COLUMN IF NOT EXISTS published_version INTEGER NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS active_published_version_id TEXT,
    ADD COLUMN IF NOT EXISTS archived_at TIMESTAMPTZ;

-- تحديث القيد ليشمل حالة 'archived' عند إيقاف الإتاحة والأرشفة
ALTER TABLE public.evolution_tables
    DROP CONSTRAINT IF EXISTS evolution_tables_status_check;

ALTER TABLE public.evolution_tables
    ADD CONSTRAINT evolution_tables_status_check
    CHECK (status IN ('draft', 'approved', 'published', 'hidden', 'archived'));

-- 2. جدول لقطات الإصدارات المنشورة الثابتة (Immutable Published Snapshots)
CREATE TABLE IF NOT EXISTS public.evolution_table_versions (
    id TEXT PRIMARY KEY,
    table_id TEXT NOT NULL REFERENCES public.evolution_tables(id) ON DELETE RESTRICT,
    version_number INTEGER NOT NULL CHECK (version_number >= 1),
    snapshot JSONB NOT NULL,
    changelog TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    published_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    published_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),

    CONSTRAINT uq_evolution_table_version UNIQUE (table_id, version_number),
    CONSTRAINT chk_evolution_table_version_snapshot_obj CHECK (jsonb_typeof(snapshot) = 'object')
);

CREATE INDEX IF NOT EXISTS idx_evolution_table_versions_table
    ON public.evolution_table_versions(table_id, version_number DESC);

CREATE INDEX IF NOT EXISTS idx_evolution_table_versions_active
    ON public.evolution_table_versions(table_id, is_active);

-- 3. تفعيل أمان الصفوف (RLS): المالك فقط يدير الإصدارات، والمستخدمون المصادقون يقرؤونها
ALTER TABLE public.evolution_table_versions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "evolution_table_versions_read_authenticated" ON public.evolution_table_versions;
CREATE POLICY "evolution_table_versions_read_authenticated"
    ON public.evolution_table_versions
    FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.evolution_tables t
            WHERE t.id = public.evolution_table_versions.table_id
              AND (
                  t.status IN ('published', 'archived')
                  OR public.is_system_owner(auth.uid())
              )
        )
    );

DROP POLICY IF EXISTS "evolution_table_versions_owner_insert" ON public.evolution_table_versions;
CREATE POLICY "evolution_table_versions_owner_insert"
    ON public.evolution_table_versions
    FOR INSERT
    TO authenticated
    WITH CHECK (public.is_system_owner(auth.uid()));

DROP POLICY IF EXISTS "evolution_table_versions_owner_update" ON public.evolution_table_versions;
CREATE POLICY "evolution_table_versions_owner_update"
    ON public.evolution_table_versions
    FOR UPDATE
    TO authenticated
    USING (public.is_system_owner(auth.uid()))
    WITH CHECK (public.is_system_owner(auth.uid()));

-- منع حذف الإصدارات التاريخية المنشورة حتى من المالك للحفاظ على حسابات اللاعبين السابقة
REVOKE DELETE ON public.evolution_table_versions FROM authenticated;
REVOKE ALL ON public.evolution_table_versions FROM anon;
GRANT SELECT, INSERT, UPDATE ON public.evolution_table_versions TO authenticated;

COMMIT;
