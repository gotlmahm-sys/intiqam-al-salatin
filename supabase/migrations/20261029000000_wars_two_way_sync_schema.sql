-- ============================================================================
-- الهجرة السحابية التكميلية: دعم المزامنة ثنائية الاتجاه، أنواع الحروب، والمباني التكتيكية
-- الملف: 20261029000000_wars_two_way_sync_schema.sql
-- المشروع المستهدف: ojvavmvpddswjbjxhjzh
-- الحالة: مُعد محلياً فقط — بانتظار موافقة المالك قبل التطبيق السحابي
-- ============================================================================
-- الهدف والمسوغات المعمارية:
--   1. إضافة عمود `category` لجدول `public.wars` لتمييز أنواع الحروب الثمانية (حرب الممالك،
--      حرب السحاب، الأسطورية، المجد، القصر، الصحراء، الهرم، الآثار).
--   2. إضافة عمود `version` لجدول `public.wars` لدعم القفل التفاؤلي (Optimistic Locking)
--      ومنع الكتابة الفوقية العشوائية عند تزامن تعديلات أكثر من منسق.
--   3. إضافة عمود `conflict_log` بصيغة JSONB لجدول `public.wars` لحفظ سجل التدقيق
--      الدائم لفض التعارضات بالدمج الثلاثي (3-Way Merge) دون فقدان أي بيانات تاريخية.
--   4. إضافة عمود `version` لجدول `public.war_entries` لمتابعة تسلسل تحديثات إدخالات
--      اللاعبين والمنسقين.
--   5. إنشاء جدولي `public.war_objectives` و `public.war_objective_assignments` لإدارة
--      معالم الحرب وهجوم/دفاع القصر وتعيينات اللاعبين مع الاحتفاظ بسجل التغييرات الكامل.
--   6. تطبيق سياسات RLS المحكمة المعتمدة على عزل الممالك (Kingdom Isolation).
--   7. إضافة فهارس تكتيكية مركبة لتحسين أداء استعلامات عزل الممالك والمشاركين.
-- ============================================================================

BEGIN;

-- 1. إضافة أعمدة النوع والإصدار وسجل التعارض لجدول الحروب
ALTER TABLE public.wars 
ADD COLUMN IF NOT EXISTS category TEXT NOT NULL DEFAULT 'kingdomWar';

ALTER TABLE public.wars 
ADD COLUMN IF NOT EXISTS version INTEGER NOT NULL DEFAULT 1;

ALTER TABLE public.wars 
ADD COLUMN IF NOT EXISTS conflict_log JSONB NOT NULL DEFAULT '[]'::jsonb;

-- 2. إضافة عمود الإصدار لجدول إدخالات فترات الحروب
ALTER TABLE public.war_entries 
ADD COLUMN IF NOT EXISTS version INTEGER NOT NULL DEFAULT 1;

-- 3. جدول المباني والمعالم والأهداف التكتيكية (War Building Objectives)
CREATE TABLE IF NOT EXISTS public.war_objectives (
    id TEXT PRIMARY KEY,
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    type TEXT NOT NULL, -- palace, lighthouse, throne, lion, eagle, relicTarget, pyramidTarget, custom
    role TEXT NOT NULL DEFAULT 'attack', -- attack, defense, rally, reinforce, support
    status TEXT NOT NULL DEFAULT 'idle', -- idle, active, secured, contested, lost
    assigned_coordinator_id TEXT,
    assigned_coordinator_name TEXT,
    target_kingdom_number INTEGER,
    instructions TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ
);

-- 4. جدول تعيينات اللاعبين للمباني مع الاحتفاظ بسجل التدقيق التاريخي
CREATE TABLE IF NOT EXISTS public.war_objective_assignments (
    id TEXT PRIMARY KEY,
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE CASCADE,
    objective_id TEXT NOT NULL REFERENCES public.war_objectives(id) ON DELETE CASCADE,
    player_id TEXT NOT NULL,
    player_name TEXT NOT NULL,
    player_group TEXT, -- كتيبة الصقور، درع المملكة، صف أول
    assigned_role TEXT NOT NULL,
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    assigned_by TEXT NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    reassigned_at TIMESTAMPTZ,
    reassignment_reason TEXT
);

-- 5. تفعيل أمان RLS لجداول الأهداف والتعيينات
ALTER TABLE public.war_objectives ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.war_objective_assignments ENABLE ROW LEVEL SECURITY;

-- سياسة القراءة: أعضاء المملكة المعتمدون والمشاركون في الحرب فقط
DROP POLICY IF EXISTS "war_objectives_select" ON public.war_objectives;
CREATE POLICY "war_objectives_select" ON public.war_objectives
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_objectives.war_id
          AND (
              w.kingdom_id IS NULL
              OR public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.kingdom_memberships km
                  WHERE km.kingdom_id = w.kingdom_id
                    AND km.user_id = auth.uid()
                    AND km.membership_status = 'active'
              )
              OR public.is_war_participant(w.id, auth.uid())
          )
    )
);

-- سياسة التعديل والكتابة: المنسقون وأصحاب المملكة فقط
DROP POLICY IF EXISTS "war_objectives_write" ON public.war_objectives;
CREATE POLICY "war_objectives_write" ON public.war_objectives
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_objectives.war_id
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR public.is_system_owner(auth.uid())
          )
    )
);

DROP POLICY IF EXISTS "war_assignments_select" ON public.war_objective_assignments;
CREATE POLICY "war_assignments_select" ON public.war_objective_assignments
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_objective_assignments.war_id
          AND (
              w.kingdom_id IS NULL
              OR public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.kingdom_memberships km
                  WHERE km.kingdom_id = w.kingdom_id
                    AND km.user_id = auth.uid()
                    AND km.membership_status = 'active'
              )
              OR public.is_war_participant(w.id, auth.uid())
          )
    )
);

DROP POLICY IF EXISTS "war_assignments_write" ON public.war_objective_assignments;
CREATE POLICY "war_assignments_write" ON public.war_objective_assignments
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_objective_assignments.war_id
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR public.is_system_owner(auth.uid())
          )
    )
);

-- 6. فهارس الأداء وعزل الممالك
CREATE INDEX IF NOT EXISTS idx_wars_kingdom_id 
ON public.wars(kingdom_id);

CREATE INDEX IF NOT EXISTS idx_wars_category 
ON public.wars(category);

CREATE INDEX IF NOT EXISTS idx_war_entries_war_player 
ON public.war_entries(war_id, player_id);

CREATE INDEX IF NOT EXISTS idx_war_participants_war_player 
ON public.war_participants(war_id, player_id);

CREATE INDEX IF NOT EXISTS idx_war_objectives_war_id 
ON public.war_objectives(war_id);

CREATE INDEX IF NOT EXISTS idx_war_assignments_war_obj 
ON public.war_objective_assignments(war_id, objective_id, player_id);

-- 7. تعليقات التوثيق للأعمدة المضافة
COMMENT ON COLUMN public.wars.category IS 'نوع الحرب التكتيكي من الأنواع الثمانية المعتمدة';
COMMENT ON COLUMN public.wars.version IS 'رقم الإصدار التفاؤلي للمزامنة وتفادي تضارب التعديلات المتزامنة';
COMMENT ON COLUMN public.wars.conflict_log IS 'سجل تدقيق فض التعارضات غير القابل للمحو بنتيجة الدمج الثلاثي 3-Way Merge';
COMMENT ON COLUMN public.war_entries.version IS 'رقم إصدار الإدخال لضمان عدم الكتابة فوق إدخال أحدث';
COMMENT ON TABLE public.war_objectives IS 'أهداف ومباني الحرب التكتيكية ومعارك القصر والمنارات';
COMMENT ON TABLE public.war_objective_assignments IS 'سجل تعيينات اللاعبين للمهام والمباني وتاريخ النقل وإعادة التعيين';

COMMIT;
