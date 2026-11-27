-- ==============================================================================
-- 20261126000001_coordinator_data_requests_and_responses.sql
-- مسودة ترحيل محلية لدعم طلبات واستجابات بيانات اللاعبين التكتيكية للمنسق (Phase 3)
-- ملاحظة أمنية: هذا الملف محلي ومجهز للاعتماد المستقبلي ولا يُطبق على السيرفر الحي حالياً
-- ==============================================================================

-- 1. جدول طلبات إدخال البيانات الميدانية من المنسق
CREATE TABLE IF NOT EXISTS public.coordinator_data_requests (
    id TEXT PRIMARY KEY,
    kingdom_number INT NOT NULL,
    coordinator_id TEXT NOT NULL,
    coordinator_name TEXT NOT NULL,
    type TEXT NOT NULL CHECK (type IN ('army_formations', 'speedups_balance', 'resources_and_hospital')),
    title TEXT NOT NULL,
    instructions TEXT,
    target_player_uids JSONB DEFAULT '[]'::jsonb,
    deadline TIMESTAMPTZ,
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'completed', 'expired', 'cancelled')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_coordinator_req_kd ON public.coordinator_data_requests(kingdom_number);
CREATE INDEX IF NOT EXISTS idx_coordinator_req_status ON public.coordinator_data_requests(status);
CREATE INDEX IF NOT EXISTS idx_coordinator_req_created ON public.coordinator_data_requests(created_at DESC);

-- 2. جدول استجابات اللاعبين على الطلبات الميدانية
CREATE TABLE IF NOT EXISTS public.coordinator_data_responses (
    id TEXT PRIMARY KEY,
    request_id TEXT NOT NULL REFERENCES public.coordinator_data_requests(id) ON DELETE CASCADE,
    player_uid TEXT NOT NULL,
    player_name TEXT NOT NULL,
    castle_name TEXT NOT NULL,
    kingdom_number INT NOT NULL,
    type TEXT NOT NULL CHECK (type IN ('army_formations', 'speedups_balance', 'resources_and_hospital')),
    submitted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    is_late BOOLEAN NOT NULL DEFAULT false,
    troops_data JSONB DEFAULT NULL,
    speedups_data JSONB DEFAULT NULL,
    resources_data JSONB DEFAULT NULL,
    hospital_wounded INT DEFAULT NULL,
    combat_power NUMERIC(20, 2) DEFAULT 0,
    CONSTRAINT uq_player_request_response UNIQUE (request_id, player_uid)
);

CREATE INDEX IF NOT EXISTS idx_coordinator_resp_req ON public.coordinator_data_responses(request_id);
CREATE INDEX IF NOT EXISTS idx_coordinator_resp_kd ON public.coordinator_data_responses(kingdom_number);
CREATE INDEX IF NOT EXISTS idx_coordinator_resp_uid ON public.coordinator_data_responses(player_uid);

-- 3. تفعيل وحراسة سياسات RLS
ALTER TABLE public.coordinator_data_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.coordinator_data_responses ENABLE ROW LEVEL SECURITY;

-- 3.1 سياسات طلبات البيانات
DROP POLICY IF EXISTS "coord_requests_select" ON public.coordinator_data_requests;
CREATE POLICY "coord_requests_select" ON public.coordinator_data_requests
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        JOIN public.kingdoms k ON k.id = km.kingdom_id
        WHERE km.user_id = auth.uid()
          AND k.kingdom_number = public.coordinator_data_requests.kingdom_number
          AND km.membership_status = 'approved'
    )
);

DROP POLICY IF EXISTS "coord_requests_insert" ON public.coordinator_data_requests;
CREATE POLICY "coord_requests_insert" ON public.coordinator_data_requests
FOR INSERT TO authenticated
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.user_roles ur
        JOIN public.kingdoms k ON k.id = ur.scope_kingdom_id
        WHERE ur.user_id = auth.uid()
          AND k.kingdom_number = public.coordinator_data_requests.kingdom_number
          AND ur.role IN ('coordinator', 'kingdom_owner', 'owner')
    )
);

-- 3.2 سياسات استجابات اللاعبين
DROP POLICY IF EXISTS "coord_responses_select" ON public.coordinator_data_responses;
CREATE POLICY "coord_responses_select" ON public.coordinator_data_responses
FOR SELECT TO authenticated
USING (
    -- المنسق وصاحب المملكة يرون كافة الاستجابات لمملكتهم
    EXISTS (
        SELECT 1 FROM public.user_roles ur
        JOIN public.kingdoms k ON k.id = ur.scope_kingdom_id
        WHERE ur.user_id = auth.uid()
          AND k.kingdom_number = public.coordinator_data_responses.kingdom_number
          AND ur.role IN ('coordinator', 'kingdom_owner', 'owner')
    )
    OR
    -- اللاعب يرى استجابته الخاصة فقط
    EXISTS (
        SELECT 1 FROM public.player_castles pc
        WHERE pc.user_id = auth.uid()
          AND pc.player_uid = public.coordinator_data_responses.player_uid
    )
);

DROP POLICY IF EXISTS "coord_responses_insert" ON public.coordinator_data_responses;
CREATE POLICY "coord_responses_insert" ON public.coordinator_data_responses
FOR INSERT TO authenticated
WITH CHECK (
    -- اللاعب يستجيب لطلبات مملكته المصرح له بها
    EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        JOIN public.kingdoms k ON k.id = km.kingdom_id
        WHERE km.user_id = auth.uid()
          AND k.kingdom_number = public.coordinator_data_responses.kingdom_number
          AND km.membership_status = 'approved'
    )
);
