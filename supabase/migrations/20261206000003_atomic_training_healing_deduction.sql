-- ============================================================================
-- Migration: 20261206000003_atomic_training_healing_deduction.sql
-- Purpose (Forward-Only):
--   1. Create append-only calculator_execution_log with unique
--      (owner_user_id, idempotency_key) to prevent duplicate deductions.
--   2. Provide execute_atomic_training_or_healing() SECURITY DEFINER RPC
--      with row-level lock (FOR UPDATE), armored training guard, strict
--      resource & speedup sufficiency checks, atomic deduction, and audit log.
-- ============================================================================

BEGIN;

CREATE TABLE IF NOT EXISTS public.calculator_execution_log (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    idempotency_key TEXT NOT NULL,
    owner_user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    actor_user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    kingdom_id UUID REFERENCES public.kingdoms(id) ON DELETE SET NULL,
    operation_type TEXT NOT NULL CHECK (operation_type IN ('training', 'healing')),
    army_tier TEXT,
    units_count INT NOT NULL CHECK (units_count > 0),
    resources_deducted JSONB NOT NULL DEFAULT '{}'::jsonb,
    speedup_minutes_deducted NUMERIC NOT NULL DEFAULT 0 CHECK (speedup_minutes_deducted >= 0),
    status TEXT NOT NULL DEFAULT 'committed',
    executed_at_utc TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (owner_user_id, idempotency_key)
);

CREATE INDEX IF NOT EXISTS idx_cel_owner_time
    ON public.calculator_execution_log (owner_user_id, executed_at_utc DESC);

ALTER TABLE public.calculator_execution_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "cel_select_scoped" ON public.calculator_execution_log;
CREATE POLICY "cel_select_scoped" ON public.calculator_execution_log
FOR SELECT TO authenticated
USING (
    owner_user_id = auth.uid()
    OR public.check_data_share_grant_access(
        owner_user_id,
        auth.uid(),
        CASE WHEN operation_type = 'training' THEN 'player_troops' ELSE 'player_speedups' END,
        'view',
        'all',
        NULL,
        kingdom_id
    )
);

CREATE OR REPLACE FUNCTION public.fn_prevent_calculator_log_mutation()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'calculator_execution_log is append-only and cannot be modified or deleted.';
END;
$$;

DROP TRIGGER IF EXISTS trg_prevent_calculator_log_mutation ON public.calculator_execution_log;
CREATE TRIGGER trg_prevent_calculator_log_mutation
BEFORE UPDATE OR DELETE ON public.calculator_execution_log
FOR EACH ROW EXECUTE FUNCTION public.fn_prevent_calculator_log_mutation();

CREATE OR REPLACE FUNCTION public.execute_atomic_training_or_healing(
    p_owner_user_id UUID,
    p_kingdom_id UUID,
    p_idempotency_key TEXT,
    p_operation_type TEXT,
    p_army_tier TEXT DEFAULT NULL,
    p_units_count INT DEFAULT 0,
    p_resources_required JSONB DEFAULT '{}'::jsonb,
    p_speedup_minutes_required NUMERIC DEFAULT 0
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql AS $$
DECLARE
    v_actor UUID;
    v_existing RECORD;
    v_castle RECORD;
    v_res JSONB;
    v_spd JSONB;
    v_res_key TEXT;
    v_req_val NUMERIC;
    v_cur_val NUMERIC;
    v_cur_node JSONB;
    v_avail_minutes NUMERIC := 0;
    v_deduct_minutes NUMERIC := GREATEST(0, COALESCE(p_speedup_minutes_required, 0));
    v_new_id UUID;
BEGIN
    v_actor := auth.uid();
    IF v_actor IS NULL THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_owner_user_id IS NULL OR p_idempotency_key IS NULL OR length(trim(p_idempotency_key)) = 0 THEN
        RAISE EXCEPTION 'idempotency_key and owner_user_id are required';
    END IF;

    IF p_operation_type NOT IN ('training', 'healing') THEN
        RAISE EXCEPTION 'Invalid operation_type: %', p_operation_type;
    END IF;

    IF p_operation_type = 'training' AND p_army_tier = 'armored' THEN
        RAISE EXCEPTION 'Forbidden: Armored troops cannot be trained directly; convert Super12 using Meteor.';
    END IF;

    IF p_units_count IS NULL OR p_units_count <= 0 THEN
        RAISE EXCEPTION 'units_count must be > 0';
    END IF;

    -- Authorization check (owner or explicit edit_others grant)
    IF p_owner_user_id <> v_actor THEN
        IF NOT public.check_data_share_grant_access(
            p_owner_user_id,
            v_actor,
            'player_resources',
            'edit_others',
            'all',
            NULL,
            p_kingdom_id
        ) THEN
            RAISE EXCEPTION 'Forbidden: lacks permission to deduct player inventory.';
        END IF;
    END IF;

    -- Idempotency check
    SELECT * INTO v_existing
    FROM public.calculator_execution_log
    WHERE owner_user_id = p_owner_user_id
      AND idempotency_key = p_idempotency_key;

    IF FOUND THEN
        RETURN jsonb_build_object(
            'id', v_existing.id,
            'idempotency_hit', TRUE,
            'status', v_existing.status,
            'executed_at_utc', v_existing.executed_at_utc
        );
    END IF;

    -- Lock player_castles row for atomic check & deduction
    SELECT * INTO v_castle
    FROM public.player_castles
    WHERE user_id = p_owner_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Player castle inventory not found';
    END IF;

    v_res := COALESCE(v_castle.resources, '{}'::jsonb);
    v_spd := COALESCE(v_castle.speedups, '{}'::jsonb);

    -- Validate and deduct each required resource
    FOR v_res_key IN SELECT unnest(ARRAY['wheat','wood','iron','silver','crystal','meteor','antidote']) LOOP
        v_req_val := GREATEST(0, COALESCE((p_resources_required ->> v_res_key)::numeric, 0));
        IF v_req_val > 0 THEN
            v_cur_node := v_res -> v_res_key;
            IF v_cur_node IS NULL THEN
                v_cur_val := 0;
            ELSIF jsonb_typeof(v_cur_node) = 'object' THEN
                v_cur_val := COALESCE((v_cur_node ->> 'top_bar')::numeric, 0)
                           + COALESCE((v_cur_node ->> 'bag')::numeric, 0);
                IF v_cur_val = 0 AND (v_cur_node ? 'total') THEN
                    v_cur_val := COALESCE((v_cur_node ->> 'total')::numeric, 0);
                END IF;
            ELSE
                v_cur_val := COALESCE((v_res ->> v_res_key)::numeric, 0);
            END IF;

            IF v_cur_val < v_req_val THEN
                RAISE EXCEPTION 'Insufficient %: required %, available %', v_res_key, v_req_val, v_cur_val;
            END IF;

            -- Deduct from top_bar/bag or scalar cleanly
            IF jsonb_typeof(v_cur_node) = 'object' THEN
                DECLARE
                    v_top NUMERIC := COALESCE((v_cur_node ->> 'top_bar')::numeric, 0);
                    v_bag NUMERIC := COALESCE((v_cur_node ->> 'bag')::numeric, 0);
                    v_rem NUMERIC := v_req_val;
                    v_take_top NUMERIC := LEAST(v_top, v_rem);
                BEGIN
                    v_top := v_top - v_take_top;
                    v_rem := v_rem - v_take_top;
                    v_bag := GREATEST(0, v_bag - v_rem);
                    v_res := jsonb_set(
                        v_res,
                        ARRAY[v_res_key],
                        v_cur_node || jsonb_build_object('top_bar', v_top, 'bag', v_bag, 'total', v_top + v_bag)
                    );
                END;
            ELSE
                v_res := jsonb_set(v_res, ARRAY[v_res_key], to_jsonb(v_cur_val - v_req_val));
            END IF;
        END IF;
    END LOOP;

    -- Validate and deduct speedup minutes if required
    IF v_deduct_minutes > 0 THEN
        v_avail_minutes := COALESCE((v_spd ->> 'total_minutes')::numeric, 0);
        IF v_avail_minutes = 0 THEN
            v_avail_minutes :=
                COALESCE((v_spd ->> 'm1')::numeric, 0) * 1
              + COALESCE((v_spd ->> 'm5')::numeric, 0) * 5
              + COALESCE((v_spd ->> 'm15')::numeric, 0) * 15
              + COALESCE((v_spd ->> 'm30')::numeric, 0) * 30
              + COALESCE((v_spd ->> 'h1')::numeric, 0) * 60
              + COALESCE((v_spd ->> 'h2')::numeric, 0) * 120
              + COALESCE((v_spd ->> 'h8')::numeric, 0) * 480
              + COALESCE((v_spd ->> 'h12')::numeric, 0) * 720
              + COALESCE((v_spd ->> 'h24')::numeric, 0) * 1440
              + COALESCE((v_spd ->> 'boxes2h')::numeric, 0) * 120;
        END IF;

        IF v_avail_minutes < v_deduct_minutes THEN
            RAISE EXCEPTION 'Insufficient speedups: required % min, available % min', v_deduct_minutes, v_avail_minutes;
        END IF;

        v_spd := v_spd || jsonb_build_object('total_minutes', v_avail_minutes - v_deduct_minutes);
    END IF;

    UPDATE public.player_castles
    SET resources = v_res,
        speedups = v_spd,
        updated_at = now()
    WHERE user_id = p_owner_user_id;

    INSERT INTO public.calculator_execution_log (
        idempotency_key, owner_user_id, actor_user_id, kingdom_id,
        operation_type, army_tier, units_count,
        resources_deducted, speedup_minutes_deducted, status, executed_at_utc
    ) VALUES (
        p_idempotency_key, p_owner_user_id, v_actor, p_kingdom_id,
        p_operation_type, p_army_tier, p_units_count,
        COALESCE(p_resources_required, '{}'::jsonb), v_deduct_minutes, 'committed', now()
    )
    RETURNING id INTO v_new_id;

    RETURN jsonb_build_object(
        'id', v_new_id,
        'idempotency_hit', FALSE,
        'status', 'committed',
        'executed_at_utc', now()
    );
END;
$$;

REVOKE ALL ON FUNCTION public.execute_atomic_training_or_healing(UUID, UUID, TEXT, TEXT, TEXT, INT, JSONB, NUMERIC) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.execute_atomic_training_or_healing(UUID, UUID, TEXT, TEXT, TEXT, INT, JSONB, NUMERIC) TO authenticated;

COMMIT;
