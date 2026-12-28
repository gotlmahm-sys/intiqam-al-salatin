-- ============================================================================
-- Migration: 20261228000004_confirm_calculation_v3_multi_rate.sql
-- Purpose:   Backward-compatible atomic multi-rate calculation commit RPC.
--            Does NOT modify historical migrations or re-enable confirm_return_v2.
-- Guarantees:
--   1. Single atomic transaction for multiple rates / troop kinds.
--   2. Active kingdom player check + system owner isolation.
--   3. Idempotency check via calculator_execution_log(owner_user_id, idempotency_key)
--      with exact request_contract match (rejects reused key with altered payload).
--   4. Optimistic concurrency via player_castles.inventory_revision.
--   5. Per-item rate_version verification (FOR SHARE) before any deduction.
--   6. Aggregated single-pass resource & speedup deduction (no partial deduction,
--      no double allocation across items).
--   7. Explicit eligibility for boxes2h and extra healing categories only.
-- ============================================================================

BEGIN;

CREATE OR REPLACE FUNCTION public.confirm_calculation_v3(
  p_kingdom uuid,
  p_operation uuid,
  p_revision bigint,
  p_mode text,
  p_items jsonb,
  p_sources text[] DEFAULT ARRAY['direct', 'bag'],
  p_pools text[] DEFAULT NULL,
  p_allow_boxes2h boolean DEFAULT false,
  p_extra_healing_category text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_caller uuid := auth.uid();
  v_castle public.player_castles%ROWTYPE;
  v_existing public.calculator_execution_log%ROWTYPE;
  v_contract jsonb;
  v_pools text[];
  v_item jsonb;
  v_rate public.player_rates%ROWTYPE;
  v_rate_id uuid;
  v_rate_ver timestamptz;
  v_units bigint;
  v_kind text;
  v_subtype text;
  v_need_wheat numeric := 0;
  v_need_wood numeric := 0;
  v_need_iron numeric := 0;
  v_need_silver numeric := 0;
  v_need_crystal numeric := 0;
  v_need_meteor numeric := 0;
  v_need_antidote numeric := 0;
  v_need_glory numeric := 0;
  v_need_seconds numeric := 0;
  v_resources jsonb;
  v_speedups jsonb;
  v_res_keys text[] := ARRAY['wheat','wood','iron','silver','crystal','meteor','antidote'];
  v_res_needs numeric[];
  v_res_key text;
  v_need numeric;
  v_src text;
  v_avail numeric;
  v_take numeric;
  v_remaining numeric;
  v_pool text;
  v_pool_avail numeric;
  v_exec_id uuid;
  v_kd_number integer;
BEGIN
  IF v_caller IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF public.is_system_owner(v_caller) THEN
    RAISE EXCEPTION 'System owner isolation: cannot execute player calculations';
  END IF;

  IF NOT public.active_player_in(p_kingdom, v_caller) THEN
    RAISE EXCEPTION 'Access denied: not an active player in this kingdom';
  END IF;

  IF p_mode NOT IN ('training', 'healing') THEN
    RAISE EXCEPTION 'Unsupported mode: %', p_mode;
  END IF;

  IF p_operation IS NULL THEN
    RAISE EXCEPTION 'Operation idempotency key is required';
  END IF;

  IF jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'p_items must be a non-empty JSON array';
  END IF;

  v_pools := COALESCE(p_pools, ARRAY[p_mode, 'universal']);
  IF EXISTS (
    SELECT 1 FROM unnest(v_pools) AS pl
    WHERE pl NOT IN ('universal', p_mode)
      AND NOT (p_allow_boxes2h AND pl = 'boxes2h')
      AND NOT (p_mode = 'healing' AND p_extra_healing_category IS NOT NULL AND pl = p_extra_healing_category)
  ) THEN
    RAISE EXCEPTION 'Ineligible speedup pool requested for mode %', p_mode;
  END IF;

  v_contract := jsonb_build_object(
    'rpc', 'confirm_calculation_v3',
    'kingdom', p_kingdom,
    'revision', p_revision,
    'mode', p_mode,
    'items', p_items,
    'sources', p_sources,
    'pools', v_pools,
    'allow_boxes2h', p_allow_boxes2h,
    'extra_healing_category', p_extra_healing_category
  );

  -- Resolve kingdom_number for player_castles lookup
  SELECT k.kingdom_number INTO v_kd_number
  FROM public.kingdoms k
  WHERE k.id = p_kingdom;

  IF v_kd_number IS NULL THEN
    RAISE EXCEPTION 'Kingdom not found';
  END IF;

  -- Lock player castle row for atomic update
  SELECT * INTO v_castle
  FROM public.player_castles c
  WHERE c.user_id = v_caller
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Player castle not found';
  END IF;

  -- Check idempotency key first
  SELECT * INTO v_existing
  FROM public.calculator_execution_log l
  WHERE l.owner_user_id = v_caller
    AND l.idempotency_key = p_operation::text
  LIMIT 1;

  IF FOUND THEN
    IF v_existing.request_contract IS DISTINCT FROM v_contract THEN
      RAISE EXCEPTION 'Operation reused with different contract payload';
    END IF;
    RETURN jsonb_build_object(
      'id', v_existing.id,
      'idempotency_hit', true,
      'inventory_revision', v_castle.inventory_revision
    );
  END IF;

  -- Optimistic concurrency check
  IF v_castle.inventory_revision <> p_revision THEN
    RAISE EXCEPTION 'Stale inventory: expected %, current %', p_revision, v_castle.inventory_revision;
  END IF;

  -- Validate every item & aggregate total required resources/time once
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_rate_id := (v_item->>'rate_id')::uuid;
    v_rate_ver := (v_item->>'rate_version')::timestamptz;
    v_units := (v_item->>'units')::bigint;
    v_kind := COALESCE(v_item->>'troop_kind', '');
    v_subtype := COALESCE(v_item->>'troop_subtype', '');

    IF v_units IS NULL OR v_units <= 0 THEN
      RAISE EXCEPTION 'Each item must have units > 0';
    END IF;

    IF p_mode = 'training' AND lower(v_subtype) IN ('armored', 'مدرع') THEN
      RAISE EXCEPTION 'Conversion required: armored troops cannot be trained directly';
    END IF;

    SELECT * INTO v_rate
    FROM public.player_rates r
    WHERE r.id = v_rate_id
      AND r.user_id = v_caller
      AND r.kingdom_id = p_kingdom
    FOR SHARE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Rate not found or not owned by caller: %', v_rate_id;
    END IF;

    IF v_rate.updated_at IS DISTINCT FROM v_rate_ver THEN
      RAISE EXCEPTION 'Stale rate version for rate %', v_rate_id;
    END IF;

    IF p_mode = 'training' THEN
      v_need_wheat := v_need_wheat + (COALESCE(v_rate.training_wheat, 0) * v_units);
      v_need_wood := v_need_wood + (COALESCE(v_rate.training_wood, 0) * v_units);
      v_need_iron := v_need_iron + (COALESCE(v_rate.training_iron, 0) * v_units);
      v_need_silver := v_need_silver + (COALESCE(v_rate.training_silver, 0) * v_units);
      v_need_crystal := v_need_crystal + (COALESCE(v_rate.training_crystal, 0) * v_units);
      v_need_meteor := v_need_meteor + (COALESCE(v_rate.training_meteor, 0) * v_units);
      v_need_antidote := v_need_antidote + (COALESCE(v_rate.training_antidote, 0) * v_units);
      v_need_seconds := v_need_seconds + (COALESCE(v_rate.training_time_sec, 0) * v_units);
    ELSE
      v_need_wheat := v_need_wheat + (COALESCE(v_rate.healing_wheat, 0) * v_units);
      v_need_wood := v_need_wood + (COALESCE(v_rate.healing_wood, 0) * v_units);
      v_need_iron := v_need_iron + (COALESCE(v_rate.healing_iron, 0) * v_units);
      v_need_silver := v_need_silver + (COALESCE(v_rate.healing_silver, 0) * v_units);
      v_need_glory := v_need_glory + (COALESCE(v_rate.healing_glory_coins, 0) * v_units);
      v_need_seconds := v_need_seconds + (COALESCE(v_rate.healing_time_sec, 0) * v_units);
    END IF;
  END LOOP;

  -- Check glory coins (healing)
  IF v_need_glory > COALESCE(v_castle.glory_coins, 0) THEN
    RAISE EXCEPTION 'Insufficient glory coins: required %, available %',
      v_need_glory, COALESCE(v_castle.glory_coins, 0);
  END IF;

  -- Sequential atomic resource deduction across direct/bag
  v_resources := COALESCE(v_castle.resources, '{}'::jsonb);
  v_res_needs := ARRAY[
    v_need_wheat, v_need_wood, v_need_iron, v_need_silver,
    v_need_crystal, v_need_meteor, v_need_antidote
  ];

  FOR i IN 1..array_length(v_res_keys, 1) LOOP
    v_res_key := v_res_keys[i];
    v_remaining := v_res_needs[i];
    IF v_remaining <= 0 THEN
      CONTINUE;
    END IF;

    FOREACH v_src IN ARRAY p_sources LOOP
      IF v_remaining <= 0 THEN
        EXIT;
      END IF;
      v_avail := COALESCE((v_resources -> v_res_key ->> v_src)::numeric, 0);
      v_take := LEAST(v_avail, v_remaining);
      IF v_take > 0 THEN
        v_resources := jsonb_set(
          v_resources,
          ARRAY[v_res_key, v_src],
          to_jsonb(v_avail - v_take),
          true
        );
        v_remaining := v_remaining - v_take;
      END IF;
    END LOOP;

    IF v_remaining > 0 THEN
      RAISE EXCEPTION 'Insufficient resource % (shortage: %)', v_res_key, v_remaining;
    END IF;
  END LOOP;

  -- Sequential atomic speedup deduction strictly from eligible pools
  v_speedups := COALESCE(v_castle.speedups, '{}'::jsonb);
  v_remaining := v_need_seconds;
  IF v_remaining > 0 THEN
    FOREACH v_pool IN ARRAY v_pools LOOP
      IF v_remaining <= 0 THEN
        EXIT;
      END IF;
      v_pool_avail := COALESCE((v_speedups ->> (v_pool || '_seconds'))::numeric, 0);
      v_take := LEAST(v_pool_avail, v_remaining);
      IF v_take > 0 THEN
        v_speedups := jsonb_set(
          v_speedups,
          ARRAY[v_pool || '_seconds'],
          to_jsonb(v_pool_avail - v_take),
          true
        );
        v_remaining := v_remaining - v_take;
      END IF;
    END LOOP;

    IF v_remaining > 0 THEN
      RAISE EXCEPTION 'Insufficient eligible speedups (shortage seconds: %)', v_remaining;
    END IF;
  END IF;

  -- Apply update atomically (trigger castle_revision increments inventory_revision)
  UPDATE public.player_castles
  SET
    resources = v_resources,
    speedups = v_speedups,
    glory_coins = COALESCE(glory_coins, 0) - v_need_glory,
    updated_at = now()
  WHERE id = v_castle.id
  RETURNING inventory_revision INTO v_castle.inventory_revision;

  INSERT INTO public.calculator_execution_log (
    owner_user_id,
    idempotency_key,
    operation_type,
    request_contract,
    executed_at_utc
  ) VALUES (
    v_caller,
    p_operation::text,
    p_mode,
    v_contract,
    now()
  )
  RETURNING id INTO v_exec_id;

  RETURN jsonb_build_object(
    'id', v_exec_id,
    'idempotency_hit', false,
    'inventory_revision', v_castle.inventory_revision
  );
END;
$$;

REVOKE ALL ON FUNCTION public.confirm_calculation_v3(uuid, uuid, bigint, text, jsonb, text[], text[], boolean, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.confirm_calculation_v3(uuid, uuid, bigint, text, jsonb, text[], text[], boolean, text)
  TO authenticated;

COMMIT;
