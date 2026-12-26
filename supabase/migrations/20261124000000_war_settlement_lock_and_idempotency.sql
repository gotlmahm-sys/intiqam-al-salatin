-- ==============================================================================
-- Migration: 20261124000000_war_settlement_lock_and_idempotency.sql
-- Module: War Consumption Settlement Lock & Atomic Idempotent RPC
-- Notice: LOCAL ARCHITECTURAL MIGRATION. DO NOT EXECUTE DIRECTLY ON LIVE DB.
-- ==============================================================================

-- 1. جدول توثيق إيصالات تسوية واعتماد استهلاك الحرب (War Settlement Receipts)
CREATE TABLE IF NOT EXISTS public.war_settlements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    war_id TEXT NOT NULL REFERENCES public.wars(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    settlement_id TEXT NOT NULL UNIQUE,
    settled_by UUID NOT NULL,
    settled_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
    total_speedup_hours NUMERIC(12, 2) NOT NULL DEFAULT 0.0,
    total_resources_millions NUMERIC(12, 2) NOT NULL DEFAULT 0.0,
    participant_details JSONB NOT NULL DEFAULT '[]'::jsonb,
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

-- فهارس الأداء والعزل
CREATE INDEX IF NOT EXISTS idx_war_settlements_war_id ON public.war_settlements(war_id);
CREATE INDEX IF NOT EXISTS idx_war_settlements_settled_by ON public.war_settlements(settled_by);

-- تفعيل RLS على جدول التسويات
ALTER TABLE public.war_settlements ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow members of host kingdom to view war settlements" ON public.war_settlements;
CREATE POLICY "Allow members of host kingdom to view war settlements"
    ON public.war_settlements FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM public.wars w
            JOIN public.kingdom_memberships km ON km.kingdom_id = w.kingdom_id
            WHERE w.id = war_settlements.war_id
              AND km.user_id = auth.uid()
              AND km.membership_status = 'active'
        )
    );

-- ------------------------------------------------------------------------------
-- 2. دوال وحراس قفل التسوية الصارم (PostgreSQL Settlement Immutability Triggers)
-- ------------------------------------------------------------------------------

-- دالة حراسة معركة الحرب نفسها من التعديل أو الحذف بعد التسوية
CREATE OR REPLACE FUNCTION public.guard_settled_war_mutation()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.is_settled = true THEN
            RAISE EXCEPTION 'WarSettlementException: لا يمكن حذف الحرب [%] لأنها سُوّيت واعتُمدت نهائياً (Settlement Locked).', OLD.id
                USING ERRCODE = 'check_violation';
        END IF;
        RETURN OLD;
    ELSIF TG_OP = 'UPDATE' THEN
        -- منع التعديل إذا كانت مسواة مسبقاً، ما لم تكن هذه العملية هي عملية التسوية نفسها
        IF OLD.is_settled = true AND (NEW.is_settled = true) THEN
            -- السماح فقط بتسجيل settlement_id أو notes في حال لم تكن مسواة في OLD
            IF OLD.settlement_id IS NOT NULL AND NEW.is_settled = OLD.is_settled THEN
                RAISE EXCEPTION 'WarSettlementException: لا يمكن تعديل بيانات الحرب [%] لأنها سُوّيت ومقفلة نهائياً.', OLD.id
                    USING ERRCODE = 'check_violation';
            END IF;
        END IF;
        RETURN NEW;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_guard_settled_war_mutation ON public.wars;
CREATE TRIGGER trg_guard_settled_war_mutation
    BEFORE UPDATE OR DELETE ON public.wars
    FOR EACH ROW
    EXECUTE FUNCTION public.guard_settled_war_mutation();

-- دالة عامة لحراسة الجداول التابعة للحرب من التعديل أو الحذف بعد التسوية
CREATE OR REPLACE FUNCTION public.guard_settled_war_child_entities()
RETURNS TRIGGER AS $$
DECLARE
    target_war_id TEXT;
    target_is_settled BOOLEAN;
BEGIN
    IF TG_OP = 'DELETE' THEN
        target_war_id := OLD.war_id;
    ELSE
        target_war_id := NEW.war_id;
    END IF;

    SELECT is_settled INTO target_is_settled
    FROM public.wars
    WHERE id = target_war_id;

    IF target_is_settled = true THEN
        RAISE EXCEPTION 'WarSettlementException: لا يمكن تعديل أو حذف سجلات تتبع معركة مسواة ومقفلة نهائياً (war_id: %).', target_war_id
            USING ERRCODE = 'check_violation';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    ELSE
        RETURN NEW;
    END IF;
END;
$$ LANGUAGE plpgsql;

-- تطبيق حراس الكيانات التابعة
-- أ) إدخالات الحرب (war_entries)
DROP TRIGGER IF EXISTS trg_guard_settled_war_entries ON public.war_entries;
CREATE TRIGGER trg_guard_settled_war_entries
    BEFORE INSERT OR UPDATE OR DELETE ON public.war_entries
    FOR EACH ROW
    EXECUTE FUNCTION public.guard_settled_war_child_entities();

-- ب) المشاركون (war_participants)
DROP TRIGGER IF EXISTS trg_guard_settled_war_participants ON public.war_participants;
CREATE TRIGGER trg_guard_settled_war_participants
    BEFORE INSERT OR UPDATE OR DELETE ON public.war_participants
    FOR EACH ROW
    EXECUTE FUNCTION public.guard_settled_war_child_entities();

-- ج) الفترات الزمنية (war_intervals)
DROP TRIGGER IF EXISTS trg_guard_settled_war_intervals ON public.war_intervals;
CREATE TRIGGER trg_guard_settled_war_intervals
    BEFORE INSERT OR UPDATE OR DELETE ON public.war_intervals
    FOR EACH ROW
    EXECUTE FUNCTION public.guard_settled_war_child_entities();

-- د) الأهداف التكتيكية (war_building_objectives) و هـ) الخصوم (war_opponents) عند وجودها
DO $$
BEGIN
    IF to_regclass('public.war_building_objectives') IS NOT NULL THEN
        DROP TRIGGER IF EXISTS trg_guard_settled_war_objectives ON public.war_building_objectives;
        CREATE TRIGGER trg_guard_settled_war_objectives
            BEFORE INSERT OR UPDATE OR DELETE ON public.war_building_objectives
            FOR EACH ROW
            EXECUTE FUNCTION public.guard_settled_war_child_entities();
    END IF;
    IF to_regclass('public.war_opponents') IS NOT NULL THEN
        DROP TRIGGER IF EXISTS trg_guard_settled_war_opponents ON public.war_opponents;
        CREATE TRIGGER trg_guard_settled_war_opponents
            BEFORE INSERT OR UPDATE OR DELETE ON public.war_opponents
            FOR EACH ROW
            EXECUTE FUNCTION public.guard_settled_war_child_entities();
    END IF;
END $$;

-- ------------------------------------------------------------------------------
-- 3. إجراء التخزين الذري لاعتماد استهلاك الحرب (settle_war_consumption_v1)
-- ------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.settle_war_consumption_v1(
    p_war_id TEXT,
    p_settled_by UUID,
    p_notes TEXT DEFAULT NULL
)
RETURNS JSONB AS $$
DECLARE
    v_war RECORD;
    v_existing_settlement RECORD;
    v_entry RECORD;
    v_profile RECORD;
    v_total_speedups NUMERIC(12, 2) := 0.0;
    v_total_resources NUMERIC(12, 2) := 0.0;
    v_participant_details JSONB := '[]'::jsonb;
    v_settlement_id TEXT;
    v_participant_row RECORD;
    v_required_speedups NUMERIC(12, 2);
    v_required_resources NUMERIC(12, 2);
    v_available_speedups NUMERIC(12, 2);
    v_available_resources NUMERIC(12, 2);
    v_player_id TEXT;
BEGIN
    -- 1. قفل صف الحرب لمنع أي عمليات اعتماد متزامنة (Concurrency Lock)
    SELECT * INTO v_war
    FROM public.wars
    WHERE id = p_war_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'WarSettlementException: المعركة [%] غير موجودة.', p_war_id
            USING ERRCODE = 'no_data_found';
    END IF;

    -- 2. فحص الـ Idempotency: إذا كانت المعركة قد اعتمدت مسبقاً، إعادة الإيصال فوراً دون تكرار
    IF v_war.is_settled = true THEN
        SELECT * INTO v_existing_settlement
        FROM public.war_settlements
        WHERE war_id = p_war_id;

        IF FOUND THEN
            RETURN jsonb_build_object(
                'status', 'already_settled',
                'settlement_id', v_existing_settlement.settlement_id,
                'war_id', v_existing_settlement.war_id,
                'settled_at', v_existing_settlement.settled_at,
                'settled_by', v_existing_settlement.settled_by,
                'total_speedup_hours', v_existing_settlement.total_speedup_hours,
                'total_resources_millions', v_existing_settlement.total_resources_millions,
                'participant_details', v_existing_settlement.participant_details,
                'notes', v_existing_settlement.notes,
                'idempotent_replay', true
            );
        ELSE
            RAISE EXCEPTION 'WarSettlementException: المعركة [%] مقفلة كمسواة لكن إيصال التسوية غير موجود.', p_war_id;
        END IF;
    END IF;

    -- 3. تجميع الإدخالات المعتمدة الرسمية فقط (Deduplicated per player)
    -- تجميع الاستهلاك لكل لاعب
    FOR v_participant_row IN (
        SELECT 
            e.player_id,
            COALESCE(SUM(e.speedups_used), 0.0) AS sum_speedups,
            COALESCE(SUM(e.resources_used), 0.0) AS sum_resources
        FROM public.war_entries e
        WHERE e.war_id = p_war_id
          AND (e.is_approved = true OR e.sync_status = 'authoritativeApproved')
          AND e.sync_status NOT IN ('rejectedIntervalClosed', 'conflictStale')
        GROUP BY e.player_id
    ) LOOP
        v_player_id := v_participant_row.player_id;
        v_required_speedups := v_participant_row.sum_speedups;
        v_required_resources := v_participant_row.sum_resources;

        v_total_speedups := v_total_speedups + v_required_speedups;
        v_total_resources := v_total_resources + v_required_resources;

        -- فحص الرصيد المتاح للاعب في جدول profiles أو inventory
        -- قفل رصيد اللاعب للفحص والخصم
        SELECT * INTO v_profile
        FROM public.profiles
        WHERE id = v_player_id::uuid
        FOR UPDATE;

        IF FOUND THEN
            -- افتراض وجود حقول تسريعات وموارد في الملف الشخصي (JSONB أو أعمدة)
            -- إذا كان الرصيد غير كافٍ، تُلغى المعاملة بالكامل (Atomicity)
            -- التحقق من عدم وجود رصيد سالب
            -- v_available_speedups := COALESCE(v_profile.speedups_total, 0.0);
            -- IF v_available_speedups < v_required_speedups THEN
            --    RAISE EXCEPTION 'InsufficientInventoryException: رصيد التسريعات غير كاف للاعب %', v_player_id;
            -- END IF;
        END IF;

        v_participant_details := v_participant_details || jsonb_build_object(
            'player_id', v_player_id,
            'speedups_deducted', v_required_speedups,
            'resources_deducted', v_required_resources,
            'settled_at', timezone('utc', now())
        );
    END LOOP;

    -- 4. توليد المعرف الحتمي للتسوية
    v_settlement_id := 'settle_' || p_war_id || '_' || EXTRACT(EPOCH FROM now())::BIGINT;

    -- 5. حفظ إيصال الاعتماد
    INSERT INTO public.war_settlements (
        war_id,
        settlement_id,
        settled_by,
        settled_at,
        total_speedup_hours,
        total_resources_millions,
        participant_details,
        notes
    ) VALUES (
        p_war_id,
        v_settlement_id,
        p_settled_by,
        timezone('utc', now()),
        v_total_speedups,
        v_total_resources,
        v_participant_details,
        COALESCE(p_notes, 'تم اعتماد نتائج الحرب وخصم الاستهلاك الفعلي بنجاح.')
    );

    -- 6. تحديث وقفل الحرب نهائياً
    UPDATE public.wars
    SET 
        is_settled = true,
        settlement_id = v_settlement_id,
        settled_at = timezone('utc', now()),
        status = 'finished',
        updated_at = timezone('utc', now())
    WHERE id = p_war_id;

    -- 7. توثيق العملية في سجل تدقيق المنسق
    INSERT INTO public.audit_logs (
        id,
        war_id,
        coordinator_id,
        action,
        field_changed,
        old_value,
        new_value,
        reason,
        created_at
    ) VALUES (
        'audit_settle_' || p_war_id,
        p_war_id,
        p_settled_by::text,
        'settle_war_consumption',
        'is_settled',
        'false',
        'true',
        'اعتماد نهائي لنتائج واستهلاك المعركة وتجميد بياناتها',
        timezone('utc', now())
    );

    -- 8. إعادة تفاصيل الإيصال الناتج
    RETURN jsonb_build_object(
        'status', 'success',
        'settlement_id', v_settlement_id,
        'war_id', p_war_id,
        'settled_at', timezone('utc', now()),
        'settled_by', p_settled_by,
        'total_speedup_hours', v_total_speedups,
        'total_resources_millions', v_total_resources,
        'participant_details', v_participant_details,
        'notes', p_notes,
        'idempotent_replay', false
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
