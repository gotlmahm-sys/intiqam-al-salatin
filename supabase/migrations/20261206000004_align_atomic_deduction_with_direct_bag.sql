-- ============================================================================
-- Migration: 20261206000004_align_atomic_deduction_with_direct_bag.sql
-- Purpose (Forward-Only):
--   Align execute_atomic_training_or_healing() with ResourceBalance.toMap()
--   fields (direct + bag), strictly excluding un-opened boxes from direct
--   available inventory.
-- ============================================================================

BEGIN;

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

    SELECT * INTO v_castle
    FROM public.player_castles
    WHERE user_id = p_owner_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Player castle inventory not found';
    END IF;

    v_res := COALESCE(v_castle.resources, '{}'::jsonb);
    v_spd := COALESCE(v_castle.speedups, '{}'::jsonb);

    FOR v_res_key IN SELECT unnest(ARRAY['wheat','wood','iron','silver','crystal','meteor','antidote']) LOOP
        v_req_val := GREATEST(0, COALESCE((p_resources_required ->> v_res_key)::numeric, 0));
        IF v_req_val > 0 THEN
            v_cur_node := v_res -> v_res_key;
            IF v_cur_node IS NULL THEN
                v_cur_val := 0;
            ELSIF jsonb_typeof(v_cur_node) = 'object' THEN
                v_cur_val := COALESCE((v_cur_node ->> 'direct')::numeric, COALESCE((v_cur_node ->> 'top_bar')::numeric, 0))
                           + COALESCE((v_cur_node ->> 'bag')::numeric, 0);
            ELSE
                v_cur_val := COALESCE((v_res ->> v_res_key)::numeric, 0);
            END IF;

            IF v_cur_val < v_req_val THEN
                RAISE EXCEPTION 'Insufficient %: required %, available %', v_res_key, v_req_val, v_cur_val;
            END IF;

            IF jsonb_typeof(v_cur_node) = 'object' THEN
                DECLARE
                    v_direct NUMERIC := COALESCE((v_cur_node ->> 'direct')::numeric, COALESCE((v_cur_node ->> 'top_bar')::numeric, 0));
                    v_bag NUMERIC := COALESCE((v_cur_node ->> 'bag')::numeric, 0);
                    v_rem NUMERIC := v_req_val;
                    v_take_direct NUMERIC := LEAST(v_direct, v_rem);
                BEGIN
                    v_direct := v_direct - v_take_direct;
                    v_rem := v_rem - v_take_direct;
                    v_bag := GREATEST(0, v_bag - v_rem);
                    v_res := jsonb_set(
                        v_res,
                        ARRAY[v_res_key],
                        v_cur_node || jsonb_build_object('direct', v_direct, 'bag', v_bag)
                    );
                END;
            ELSE
                v_res := jsonb_set(v_res, ARRAY[v_res_key], to_jsonb(v_cur_val - v_req_val));
            END IF;
        END IF;
    END LOOP;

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

COMMIT;
