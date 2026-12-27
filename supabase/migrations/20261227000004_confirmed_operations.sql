begin;
create or replace function public.log_phase2_audit_event() returns trigger
language plpgsql security definer set search_path='' as $$
declare record_json jsonb:=case when tg_op='DELETE' then to_jsonb(old) else to_jsonb(new) end;
begin
 insert into public.security_audit_log(actor_id,action,target_entity,target_id,details)
 values(auth.uid(),tg_op||'_'||tg_table_name,tg_table_name,record_json->>'id',
 jsonb_build_object('kingdom_id',record_json->>'kingdom_id','edited_at_utc',now()));
 if tg_op='DELETE' then return old;end if;
 return new;
end $$;
-- Legacy calls accept totals from the client. Retain records but disable this entry point.
revoke execute on function public.execute_atomic_training_or_healing(uuid,uuid,text,text,text,integer,jsonb,numeric)
from public,anon,authenticated;
alter table public.player_castles add column inventory_revision bigint not null default 0;
create function public.bump_inventory_revision() returns trigger language plpgsql set search_path='' as $$
begin
  new.inventory_revision := old.inventory_revision +
    case when (new.resources,new.speedups,new.troops,new.glory_coins) is distinct from
      (old.resources,old.speedups,old.troops,old.glory_coins) then 1 else 0 end;
  return new;
end $$;
create trigger castle_revision before update on public.player_castles
for each row execute function public.bump_inventory_revision();
alter table public.calculator_execution_log add column request_contract jsonb;
alter table public.player_rates
 add column training_crystal numeric check(training_crystal>=0),
 add column training_meteor numeric check(training_meteor>=0),
 add column training_antidote numeric check(training_antidote>=0);
-- Costs are per soldier, in base units. Require an explicit rate version.
create function public.confirm_calculation_v2(
 p_kingdom uuid,p_operation uuid,p_revision bigint,p_rate uuid,p_version timestamptz,
 p_kind text,p_units integer,p_sources text[],p_pools text[]
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
 u uuid:=auth.uid(); c public.player_castles%rowtype; r public.player_rates%rowtype;
 prior public.calculator_execution_log%rowtype; request jsonb; amounts jsonb:='{}';
 k text; src text; pool text; v_resources jsonb; speeds jsonb;
 cost numeric; required numeric; balance numeric; used numeric; seconds numeric; coins numeric:=0;
begin
 if not public.active_player_in(p_kingdom,u) or p_operation is null or p_revision is null or p_kind is null
 or p_kind not in ('training','healing') or coalesce(p_units,0)<=0
 or coalesce(cardinality(p_sources),0)=0 or coalesce(cardinality(p_pools),0)=0
 then raise exception 'Invalid operation'; end if;
 request:=jsonb_build_array(p_kingdom,p_revision,p_rate,p_version,p_kind,p_units,p_sources,p_pools);
 select pc.* into strict c from public.player_castles pc join public.kingdoms kd on kd.kingdom_number=pc.kingdom_number
 where pc.user_id=u and kd.id=p_kingdom for update of pc;
 select * into prior from public.calculator_execution_log where owner_user_id=u and idempotency_key=p_operation::text;
 if found then
   if prior.request_contract is distinct from request then raise exception 'Operation reused';end if;
   return jsonb_build_object('id',prior.id,'idempotency_hit',true);
 end if;
 if c.inventory_revision<>p_revision then raise exception 'Stale inventory';end if;
 select * into strict r from public.player_rates where id=p_rate and user_id=u and kingdom_id=p_kingdom and updated_at=p_version for share;
 if p_kind='training' and lower(r.troop_subtype)='armored' then raise exception 'Conversion required';end if;
 v_resources:=coalesce(c.resources,'{}'); speeds:=coalesce(c.speedups,'{}');
 foreach k in array array['wheat','wood','iron','silver','crystal','meteor','antidote'] loop
   cost:=(to_jsonb(r)->>(p_kind||'_'||k))::numeric;
   if cost is null then continue;end if;
   if cost<0 or cost::text in ('NaN','Infinity') then raise exception 'Invalid resource cost';end if;
   required:=ceil(cost*p_units);
   if required=0 then continue; end if;
   amounts:=amounts||jsonb_build_object(k,required);
   foreach src in array p_sources loop
     if src is null or src not in ('direct','bag') then raise exception 'Invalid resource source';end if;
     balance:=coalesce((v_resources#>>array[k,src])::numeric,0);
     if balance<0 or balance::text in ('NaN','Infinity') then raise exception 'Invalid balance';end if;
     used:=least(balance,required);
     if used>0 then v_resources:=jsonb_set(v_resources,array[k,src],to_jsonb(balance-used),false);end if;
     required:=required-used;
   end loop;
   if required<>0 then raise exception 'Insufficient resource %',k;end if;
 end loop;
 if p_kind='healing' then coins:=ceil(coalesce(r.healing_glory_coins,0)*p_units);end if;
 if coins<0 or coins::text in ('NaN','Infinity') then raise exception 'Invalid healing currency';end if;
 if coins>coalesce(c.glory_coins,0) then raise exception 'Insufficient healing currency';end if;
 seconds:=(case when p_kind='training' then r.training_time_sec else r.healing_time_sec end)*p_units;
 if seconds is null or seconds<0 or (seconds=0 and amounts='{}' and coins=0) then raise exception 'Incomplete rate';end if;
 required:=seconds;
 foreach pool in array p_pools loop
   if pool is null or pool not in ('universal',p_kind) then raise exception 'Ineligible speedup';end if;
   balance:=coalesce((speeds#>>array['seconds_by_scope',pool])::numeric,0);
   if balance<0 or balance::text in ('NaN','Infinity') then raise exception 'Invalid speedup balance';end if;
   used:=least(required,balance);
   if used>0 then speeds:=jsonb_set(speeds,array['seconds_by_scope',pool],to_jsonb(balance-used),false);end if;
   required:=required-used;
 end loop;
 if required<>0 then raise exception 'Insufficient eligible speedups';end if;
 update public.player_castles set resources=v_resources,speedups=speeds,glory_coins=coalesce(glory_coins,0)-coins,updated_at=now() where id=c.id;
 insert into public.calculator_execution_log(idempotency_key,owner_user_id,actor_user_id,kingdom_id,operation_type,army_tier,units_count,resources_deducted,speedup_minutes_deducted,status,request_contract)
 values(p_operation::text,u,u,p_kingdom,p_kind,r.troop_subtype,p_units,amounts||jsonb_build_object('glory_coins',coins),seconds/60,'committed',request) returning * into prior;
 return jsonb_build_object('id',prior.id,'idempotency_hit',false);
end $$;
revoke all on function public.confirm_calculation_v2(uuid,uuid,bigint,uuid,timestamptz,text,integer,text[],text[]) from public,anon;
grant execute on function public.confirm_calculation_v2(uuid,uuid,bigint,uuid,timestamptz,text,integer,text[],text[]) to authenticated;

-- The trusted close workflow stages the reviewed snapshot. The player only confirms return.
create function public.confirm_return_v2(p_kingdom uuid,p_war text,p_operation uuid)
returns text language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); s public.war_atomic_settlements%rowtype; c public.player_castles%rowtype;
begin
 if not public.active_player_in(p_kingdom,u) or p_operation is null then raise exception 'Not eligible';end if;
 select * into strict s from public.war_atomic_settlements where war_id::text=p_war and player_user_id=u and kingdom_id=p_kingdom and idempotency_key=p_operation::text for update;
 if s.status='settled' then return 'settled'; end if;
 if s.status<>'pending_player_confirmation' or jsonb_typeof(s.settled_troops_json) is distinct from 'object'
 or not exists(select from public.wars w join public.war_participants p on p.war_id=w.id where w.id::text=p_war and w.kingdom_id=p_kingdom and w.status='finished' and p.player_id=u::text and not p.is_external)
 then raise exception 'Not ready';end if;
 select pc.* into strict c from public.player_castles pc join public.kingdoms k on k.kingdom_number=pc.kingdom_number where pc.user_id=u and k.id=p_kingdom for update of pc;
 if c.inventory_revision is distinct from s.expected_profile_revision or c.troops is distinct from s.previous_troops_json then raise exception 'Stale army';end if;
 update public.player_castles set troops=s.settled_troops_json,updated_at=now() where id=c.id;
 update public.war_atomic_settlements set status='settled',settled_at_utc=now() where id=s.id;
 return 'settled';
end $$;
revoke all on function public.confirm_return_v2(uuid,text,uuid) from public,anon;
grant execute on function public.confirm_return_v2(uuid,text,uuid) to authenticated;
commit;
