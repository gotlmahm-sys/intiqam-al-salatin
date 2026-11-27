-- ============================================================================
-- هجرة سحابية محلية: تصميم البنية السحابية لمنظومة جداول التطوير والحاسبات
-- الملف: 20261126000000_evolution_tables_cloud_schema_and_rls.sql
-- المرجع المعماري: Online-First + Feature-First + Extensible Architecture
-- ملاحظة أمنية: هذا الملف للتصميم والمراجعة المحلية فقط (لم يُطبق على البيئة الحية)
-- ============================================================================

BEGIN;

-- ============================================================================
-- 1. جدول أقسام جداول التطوير (evolution_categories)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.evolution_categories (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    description TEXT,
    publisher_name TEXT NOT NULL DEFAULT 'الناشر الرسمي',
    keywords TEXT[] NOT NULL DEFAULT '{}',
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_evolution_categories_active
    ON public.evolution_categories(is_active);

CREATE INDEX IF NOT EXISTS idx_evolution_categories_created_at
    ON public.evolution_categories(created_at DESC);

COMMENT ON TABLE public.evolution_categories IS
    'أقسام وتصنيفات جداول التطوير التكتيكية (يديرها المالك فقط ويقرأها الجميع)';

-- ============================================================================
-- 2. جدول جداول التطوير الديناميكية (evolution_tables)
-- ============================================================================
-- الخيار A المعتمد: جدول موحد يحتوي على كافة التعريفات والصفوف داخل JSONB
-- لضمان ذرية الحفظ (Atomic Upsert) وتوافق 100% مع نموذج EvolutionTable
-- وسرعة استعلامات الحاسبة التراكمية بطلب شبكي واحد دون الحاجة لـ JOIN معقد.
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.evolution_tables (
    id TEXT PRIMARY KEY,
    category_id TEXT NOT NULL REFERENCES public.evolution_categories(id) ON DELETE RESTRICT,
    table_name TEXT NOT NULL,
    evolution_type TEXT NOT NULL DEFAULT 'عام',
    publisher_name TEXT NOT NULL DEFAULT 'الموقع',
    source_url TEXT,
    description TEXT,
    keywords TEXT[] NOT NULL DEFAULT '{}',
    synonyms TEXT[] NOT NULL DEFAULT '{}',
    
    -- حالة النشر ودورة الاعتماد
    status TEXT NOT NULL DEFAULT 'draft'
        CHECK (status IN ('draft', 'approved', 'published', 'hidden')),
    
    -- دلالة رقم المستوى في الحساب التراكمي
    level_meaning TEXT NOT NULL DEFAULT 'transitionToLevel'
        CHECK (level_meaning IN ('transitionToLevel', 'costOfLevelItself')),
        
    sort_order INTEGER NOT NULL DEFAULT 0,
    
    -- إصدار مخطط البيانات وإصدار المحتوى الداخلي
    schema_version INTEGER NOT NULL DEFAULT 2,
    content_version INTEGER NOT NULL DEFAULT 1,
    
    -- نسبة الخصم الأصلية بالصورة المرجعية إن وجدت
    original_discount_percentage NUMERIC(5,2),
    
    -- تعريفات الموارد الديناميكية ووحدات القياس
    resources TEXT[] NOT NULL DEFAULT '{}',
    resource_definitions JSONB NOT NULL DEFAULT '[]'::jsonb,
    
    -- تعريفات الحقول والمدخلات التفاعلية المخصصة
    field_definitions JSONB NOT NULL DEFAULT '[]'::jsonb,
    
    -- طرق الحساب المدعومة في هذا الجدول (rangeCost, reachableLevel, discountDiscovery)
    supported_calculation_methods TEXT[] NOT NULL DEFAULT '{rangeCost,reachableLevel,discountDiscovery}',
    
    -- معدلات التطوير ونسب التخفيض المقترنة
    rates JSONB NOT NULL DEFAULT '[]'::jsonb,
    
    -- صفوف ومستويات الجدول وتكاليفها التفصيلية (JSON Array)
    rows JSONB NOT NULL DEFAULT '[]'::jsonb,
    
    -- المستويات المعتمدة صراحة بتكلفة صفرية (لتمييز الصفر الحقيقي عن فجوات البيانات)
    explicit_zero_cost_levels INTEGER[] NOT NULL DEFAULT '{}',
    
    -- مسار الصورة المرجعية في Supabase Storage (دلو knowledge-images أو bucket مخصص)
    reference_image_path TEXT,
    image_file_name TEXT,
    
    -- بيانات إضافية وسياقية
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    
    -- هوية المالك المنشئ وأوقات التحديث (حماية من الحذف المتتالي للحفاظ على بيانات المنظومة الحيوية)
    owner_user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),

    -- قيود سلامة البيانات
    CONSTRAINT chk_evolution_tables_rows_array 
        CHECK (jsonb_typeof(rows) = 'array'),
    CONSTRAINT chk_evolution_tables_res_defs_array 
        CHECK (jsonb_typeof(resource_definitions) = 'array'),
    CONSTRAINT chk_evolution_tables_field_defs_array 
        CHECK (jsonb_typeof(field_definitions) = 'array'),
    CONSTRAINT chk_evolution_tables_rates_array 
        CHECK (jsonb_typeof(rates) = 'array')
);

-- ============================================================================
-- 3. الفهارس التحسينية (Performance Indexes)
-- ============================================================================
CREATE INDEX IF NOT EXISTS idx_evolution_tables_status
    ON public.evolution_tables(status);

CREATE INDEX IF NOT EXISTS idx_evolution_tables_category
    ON public.evolution_tables(category_id);

CREATE INDEX IF NOT EXISTS idx_evolution_tables_sort_order
    ON public.evolution_tables(sort_order);

CREATE INDEX IF NOT EXISTS idx_evolution_tables_updated_at
    ON public.evolution_tables(updated_at DESC);

CREATE INDEX IF NOT EXISTS idx_evolution_tables_owner
    ON public.evolution_tables(owner_user_id);

-- فهرس GIN للبحث الذكي في الكلمات المفتاحية والمرادفات
CREATE INDEX IF NOT EXISTS idx_evolution_tables_keywords_gin
    ON public.evolution_tables USING GIN(keywords);

CREATE INDEX IF NOT EXISTS idx_evolution_tables_synonyms_gin
    ON public.evolution_tables USING GIN(synonyms);

COMMENT ON TABLE public.evolution_tables IS
    'جداول التطوير الديناميكية للحاسبات: المالك ينشئ ويعتمد، اللاعب يقرأ المنشور فقط';

-- ============================================================================
-- 4. تفعيل أمان الصفوف (Row Level Security - RLS)
-- ============================================================================
ALTER TABLE public.evolution_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.evolution_tables ENABLE ROW LEVEL SECURITY;

-- ============================================================================
-- 5. سياسات RLS لجدول الأقسام (evolution_categories)
-- ============================================================================

-- 5.1 قراءة الأقسام: أي مستخدم مسجل يقرأ الأقسام النشطة
CREATE POLICY "evolution_categories_read_active"
    ON public.evolution_categories
    FOR SELECT
    TO authenticated
    USING (is_active = true);

-- 5.2 قراءة الأقسام للمالك: المالك يرى جميع الأقسام بما فيها المعطلة
CREATE POLICY "evolution_categories_owner_read_all"
    ON public.evolution_categories
    FOR SELECT
    TO authenticated
    USING (public.is_system_owner(auth.uid()));

-- 5.3 إدارة الأقسام: المالك فقط ينشئ ويعدل ويحذف الأقسام
CREATE POLICY "evolution_categories_owner_insert"
    ON public.evolution_categories
    FOR INSERT
    TO authenticated
    WITH CHECK (public.is_system_owner(auth.uid()));

CREATE POLICY "evolution_categories_owner_update"
    ON public.evolution_categories
    FOR UPDATE
    TO authenticated
    USING (public.is_system_owner(auth.uid()))
    WITH CHECK (public.is_system_owner(auth.uid()));

CREATE POLICY "evolution_categories_owner_delete"
    ON public.evolution_categories
    FOR DELETE
    TO authenticated
    USING (public.is_system_owner(auth.uid()));

-- ============================================================================
-- 6. سياسات RLS لجدول جداول التطوير (evolution_tables)
-- ============================================================================

-- 6.1 قراءة الجداول للاعبين: قراءة الجداول المنشورة فقط (status = 'published')
-- يُمنع اللاعب منعاً باتاً من قراءة المسودات أو الجداول المعتمدة غير المنشورة
CREATE POLICY "evolution_tables_player_read_published"
    ON public.evolution_tables
    FOR SELECT
    TO authenticated
    USING (status = 'published');

-- 6.2 قراءة الجداول للمالك: يرى جميع الجداول (مسودات + معتمدة + منشورة + مخفية)
CREATE POLICY "evolution_tables_owner_read_all"
    ON public.evolution_tables
    FOR SELECT
    TO authenticated
    USING (public.is_system_owner(auth.uid()));

-- 6.3 إنشاء الجداول: مالك النظام فقط يستطيع إضافة جدول جديد باسمه
CREATE POLICY "evolution_tables_owner_insert"
    ON public.evolution_tables
    FOR INSERT
    TO authenticated
    WITH CHECK (
        public.is_system_owner(auth.uid())
        AND owner_user_id = auth.uid()
    );

-- 6.4 تعديل الجداول: مالك النظام فقط يستطيع تعديل بيانات الجداول أو تغيير حالتها
CREATE POLICY "evolution_tables_owner_update"
    ON public.evolution_tables
    FOR UPDATE
    TO authenticated
    USING (public.is_system_owner(auth.uid()))
    WITH CHECK (public.is_system_owner(auth.uid()));

-- 6.5 حذف الجداول: مالك النظام فقط يستطيع حذف جدول
CREATE POLICY "evolution_tables_owner_delete"
    ON public.evolution_tables
    FOR DELETE
    TO authenticated
    USING (public.is_system_owner(auth.uid()));

-- ============================================================================
-- 7. حراسة الصلاحيات ومنع الوصول غير المسجل (Grants & Revokes)
-- ============================================================================
GRANT SELECT ON public.evolution_categories TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.evolution_categories TO authenticated;

GRANT SELECT ON public.evolution_tables TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.evolution_tables TO authenticated;

-- حظر الوصول العام للمستخدمين غير المسجلين (anon) كلياً
REVOKE ALL ON public.evolution_categories FROM anon;
REVOKE ALL ON public.evolution_tables FROM anon;

-- ============================================================================
-- 8. تريغر التحديث التلقائي لوقت التعديل (updated_at) وزيادة content_version
-- ============================================================================
CREATE OR REPLACE FUNCTION public.fn_evolution_tables_before_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
BEGIN
    NEW.updated_at := now();

    -- زيادة content_version تلقائياً عند تغيير أي محتوى يؤثر على نتيجة الحاسبة الرياضية
    -- (الصفوف، تعريفات الموارد، تعريفات الحقول، طرق الحساب، المعدلات، الأصفار المعتمدة، دلالة المستوى، مصفوفة الموارد، نسبة الخصم الأصلية)
    -- والتعديلات الوصفية والتجميلية البحتة (كالاسم، والوصف، والكلمات المفتاحية، والمرادفات، والصور) لا تزيد هذا الإصدار
    IF (
        NEW.rows IS DISTINCT FROM OLD.rows
        OR NEW.resource_definitions IS DISTINCT FROM OLD.resource_definitions
        OR NEW.field_definitions IS DISTINCT FROM OLD.field_definitions
        OR NEW.supported_calculation_methods IS DISTINCT FROM OLD.supported_calculation_methods
        OR NEW.rates IS DISTINCT FROM OLD.rates
        OR NEW.explicit_zero_cost_levels IS DISTINCT FROM OLD.explicit_zero_cost_levels
        OR NEW.level_meaning IS DISTINCT FROM OLD.level_meaning
        OR NEW.resources IS DISTINCT FROM OLD.resources
        OR NEW.original_discount_percentage IS DISTINCT FROM OLD.original_discount_percentage
    ) THEN
        NEW.content_version := OLD.content_version + 1;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_evolution_tables_before_update ON public.evolution_tables;
CREATE TRIGGER trg_evolution_tables_before_update
BEFORE UPDATE ON public.evolution_tables
FOR EACH ROW
EXECUTE FUNCTION public.fn_evolution_tables_before_update();

COMMIT;
