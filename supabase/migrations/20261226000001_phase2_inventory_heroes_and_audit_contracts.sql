-- ============================================================================
-- Phase 2 Forward-Only Schema & RLS Contracts (NO LIVE EXECUTION IN PHASE 2)
-- Covers: Dynamic Inventory Tiers, Box Conversion Options, Evolution Experts,
--         Hero Catalog & Stages, Player Hero Ownership, and Append-Only Audit
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.inventory_item_definitions (
    item_key TEXT PRIMARY KEY,
    title_arabic TEXT NOT NULL,
    group_arabic TEXT NOT NULL,
    entry_type TEXT NOT NULL CHECK (
        entry_type IN (
            'directCount',
            'numericTiers',
            'durationTiers',
            'percentageSpeedups',
            'optionalBoxes',
            'multiContentBoxes'
        )
    ),
    unit_arabic TEXT NOT NULL DEFAULT 'قطعة',
    display_order INTEGER NOT NULL DEFAULT 0,
    is_enabled BOOLEAN NOT NULL DEFAULT true,
    calculator_linked BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

CREATE TABLE IF NOT EXISTS public.inventory_tier_definitions (
    item_key TEXT NOT NULL REFERENCES public.inventory_item_definitions(item_key) ON DELETE RESTRICT,
    tier_key TEXT NOT NULL,
    label_arabic TEXT NOT NULL,
    unit_value NUMERIC,
    duration_seconds INTEGER CHECK (duration_seconds IS NULL OR duration_seconds >= 0),
    display_order INTEGER NOT NULL DEFAULT 0,
    is_enabled BOOLEAN NOT NULL DEFAULT true,
    PRIMARY KEY (item_key, tier_key)
);

CREATE TABLE IF NOT EXISTS public.box_conversion_options (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    item_key TEXT NOT NULL REFERENCES public.inventory_item_definitions(item_key) ON DELETE RESTRICT,
    tier_key TEXT NOT NULL,
    resource_key TEXT NOT NULL,
    amount_per_box NUMERIC NOT NULL CHECK (amount_per_box > 0),
    FOREIGN KEY (item_key, tier_key) REFERENCES public.inventory_tier_definitions(item_key, tier_key) ON DELETE RESTRICT,
    UNIQUE (item_key, tier_key, resource_key)
);

CREATE TABLE IF NOT EXISTS public.player_inventory_entries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    item_key TEXT NOT NULL,
    tier_key TEXT NOT NULL,
    quantity INTEGER CHECK (quantity IS NULL OR quantity >= 0),
    is_hidden BOOLEAN NOT NULL DEFAULT false,
    is_excluded_from_calc BOOLEAN NOT NULL DEFAULT false,
    revision_version INTEGER NOT NULL DEFAULT 1,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
    FOREIGN KEY (item_key, tier_key) REFERENCES public.inventory_tier_definitions(item_key, tier_key) ON DELETE RESTRICT,
    UNIQUE (user_id, kingdom_id, item_key, tier_key)
);

CREATE TABLE IF NOT EXISTS public.evolution_experts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name_arabic TEXT NOT NULL,
    bio TEXT,
    source_label TEXT,
    avatar_url TEXT,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

CREATE TABLE IF NOT EXISTS public.hero_catalog (
    hero_id TEXT PRIMARY KEY,
    name_arabic TEXT NOT NULL,
    category TEXT NOT NULL CHECK (category IN ('infantry', 'archers', 'cavalry', 'other')),
    rank TEXT CHECK (rank IS NULL OR rank IN ('B', 'A', 'S', 'SS', 'SSS')),
    image_url TEXT,
    general_info TEXT,
    status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'preview', 'published', 'archived')),
    is_partial_data BOOLEAN NOT NULL DEFAULT true,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

CREATE TABLE IF NOT EXISTS public.hero_stage_definitions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    hero_id TEXT NOT NULL REFERENCES public.hero_catalog(hero_id) ON DELETE RESTRICT,
    stage_number INTEGER NOT NULL CHECK (stage_number BETWEEN 1 AND 4),
    stage_title_arabic TEXT NOT NULL,
    attributes_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    UNIQUE (hero_id, stage_number)
);

CREATE TABLE IF NOT EXISTS public.player_hero_ownership (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    hero_id TEXT NOT NULL REFERENCES public.hero_catalog(hero_id) ON DELETE RESTRICT,
    is_owned BOOLEAN, -- NULL = مجهولة (Null != False)
    hero_level INTEGER CHECK (hero_level IS NULL OR hero_level >= 1),
    shards_count INTEGER CHECK (shards_count IS NULL OR shards_count >= 0),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
    UNIQUE (user_id, kingdom_id, hero_id)
);

CREATE TABLE IF NOT EXISTS public.player_data_audit_log (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    actor_user_id UUID NOT NULL DEFAULT auth.uid(),
    target_user_id UUID NOT NULL,
    kingdom_id UUID NOT NULL REFERENCES public.kingdoms(id) ON DELETE CASCADE,
    domain_key TEXT NOT NULL,
    field_key TEXT NOT NULL,
    previous_value JSONB,
    new_value JSONB,
    source TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

ALTER TABLE public.hero_catalog ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hero_stage_definitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_hero_ownership ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_inventory_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_data_audit_log ENABLE ROW LEVEL SECURITY;

-- لا تظهر المسودات لغير المالك، ولا تسمح بقراءة مراحل بطل غير منشور مباشرة
CREATE POLICY hero_catalog_read_published ON public.hero_catalog
    FOR SELECT USING (
        status = 'published' OR public.has_role('owner', NULL, auth.uid())
    );

CREATE POLICY hero_stages_read_published ON public.hero_stage_definitions
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM public.hero_catalog hc
            WHERE hc.hero_id = hero_stage_definitions.hero_id
              AND (hc.status = 'published' OR public.has_role('owner', NULL, auth.uid()))
        )
    );

-- سجل التغييرات Append-only: يُحظر التعديل والحذف من اللاعب
CREATE POLICY player_audit_insert_self ON public.player_data_audit_log
    FOR INSERT WITH CHECK (actor_user_id = auth.uid());

CREATE POLICY player_audit_select_own ON public.player_data_audit_log
    FOR SELECT USING (target_user_id = auth.uid());
