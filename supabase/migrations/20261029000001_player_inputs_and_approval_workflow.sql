-- ============================================================================
-- الهجرة السحابية: دعم حقول إدخال اللاعبين المخصصة ودورة الاعتماد والمراجعة
-- الملف: 20261029000001_player_inputs_and_approval_workflow.sql
-- المشروع المستهدف: ojvavmvpddswjbjxhjzh
-- ============================================================================

BEGIN;

-- 1. إضافة حقول ديناميكية لقواعد إدخال اللاعبين وتوقيتها في جدول الحروب
ALTER TABLE public.wars 
ADD COLUMN IF NOT EXISTS required_fields JSONB NOT NULL DEFAULT '["army_lost", "army_healed", "speedups"]'::jsonb;

ALTER TABLE public.wars 
ADD COLUMN IF NOT EXISTS optional_fields JSONB NOT NULL DEFAULT '["army_added", "coins", "resources"]'::jsonb;

ALTER TABLE public.wars 
ADD COLUMN IF NOT EXISTS submission_frequency TEXT NOT NULL DEFAULT 'perInterval';

-- 2. إضافة أعمدة اعتماد ومراجعة إدخالات اللاعبين في جدول إدخالات الحرب
ALTER TABLE public.war_entries
ADD COLUMN IF NOT EXISTS sync_status TEXT NOT NULL DEFAULT 'synced',
ADD COLUMN IF NOT EXISTS is_approved BOOLEAN NOT NULL DEFAULT FALSE,
ADD COLUMN IF NOT EXISTS approved_by TEXT,
ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ;

-- 3. توثيق الأعمدة
COMMENT ON COLUMN public.wars.required_fields IS 'الحقول الإلزامية المطلوبة من اللاعبين وفق إعداد المنسق وتصنيف الحرب';
COMMENT ON COLUMN public.wars.optional_fields IS 'الحقول الاختيارية المتاحة للاعبين';
COMMENT ON COLUMN public.wars.submission_frequency IS 'توقيت وتكرار طلب البيانات: perInterval (فترات محددة), onceAtEnd (مرة واحدة), recurring (متكرر)';
COMMENT ON COLUMN public.war_entries.is_approved IS 'هل تم مراجعة الإدخال واعتماده رسمياً من قبل المنسق أو المساعد';
COMMENT ON COLUMN public.war_entries.approved_by IS 'معرّف المنسق أو المساعد الذي اعتمد السجل';

COMMIT;
