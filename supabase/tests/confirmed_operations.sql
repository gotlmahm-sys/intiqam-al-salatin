-- Run only in an isolated scratch database with Supabase schemas.
begin;
do $$
declare
 u uuid:=gen_random_uuid(); k uuid:=gen_random_uuid(); other uuid:=gen_random_uuid();
 rate uuid:=gen_random_uuid(); op uuid:=gen_random_uuid(); army_op uuid:=gen_random_uuid();
 v timestamptz; result jsonb; pc public.player_castles%rowtype;
begin
 set local session_replication_role=replica;
 insert into auth.users(id,email,raw_user_meta_data) values(u,'qa-'||u||'@example.invalid','{}');
 insert into public.profiles(id,email,account_status) values(u,'qa-'||u||'@example.invalid','active');
 set local session_replication_role=origin;
 insert into public.kingdoms(id,kingdom_number,name) values(k,781,'QA'),(other,782,'QA2');
 insert into public.kingdom_memberships(user_id,kingdom_id,membership_status) values(u,k,'active');
 insert into public.player_castles(user_id,kingdom_number,player_uid,player_name,resources,speedups,troops)
 values(u,781,'71001234','QA','{"wheat":{"direct":7,"bag":12}}','{"seconds_by_scope":{"training":40,"healing":100,"universal":0}}','{"sample":8}');
 insert into public.player_rates(id,user_id,kingdom_id,troop_kind,troop_subtype,training_time_sec,training_wheat,training_wood,training_iron,training_silver)
 values(rate,u,k,'infantry','super12',3,2,0,0,0) returning updated_at into v;
 perform set_config('request.jwt.claim.sub',u::text,true);
 if not public.active_player_in(k,u) or public.active_player_in(other,u) then raise exception 'scope';end if;
 result:=public.confirm_calculation_v2(k,op,0,rate,v,'training',5,array['direct','bag'],array['training']);
 if (result->>'idempotency_hit')::boolean then raise exception 'first call';end if;
 result:=public.confirm_calculation_v2(k,op,0,rate,v,'training',5,array['direct','bag'],array['training']);
 if not (result->>'idempotency_hit')::boolean then raise exception 'duplicate';end if;
 begin
   perform public.confirm_calculation_v2(k,op,0,rate,v,'training',6,array['direct','bag'],array['training']);
   raise exception 'changed request accepted';
 exception when raise_exception then if sqlerrm<>'Operation reused' then raise;end if; end;
 begin
   perform public.confirm_calculation_v2(other,gen_random_uuid(),1,rate,v,'training',1,array['bag'],array['training']);
   raise exception 'wrong kingdom accepted';
 exception when raise_exception then if sqlerrm<>'Invalid operation' then raise;end if; end;
 begin
   perform public.confirm_calculation_v2(k,gen_random_uuid(),1,rate,v,'training',5,array['bag'],array['training']);
   raise exception 'overdraft accepted';
 exception when raise_exception then if sqlerrm<>'Insufficient resource wheat' then raise;end if; end;
 select * into strict pc from public.player_castles where user_id=u;
 if pc.inventory_revision<>1 or pc.resources#>>'{wheat,bag}' is distinct from '9' or pc.speedups#>>'{seconds_by_scope,training}' is distinct from '25' or pc.speedups#>>'{seconds_by_scope,healing}' is distinct from '100' then raise exception 'wrong stock % %',pc.resources,pc.speedups;end if;
 begin
 perform public.confirm_calculation_v2(k,gen_random_uuid(),1,rate,v,'training',1,array['bag'],array['healing']);
 raise exception 'cross pool';
 exception when raise_exception then if sqlerrm<>'Ineligible speedup' then raise;end if; end;
 begin
 perform public.confirm_calculation_v2(k,gen_random_uuid(),0,rate,v,'training',1,array['bag'],array['training']);
 raise exception 'stale accepted';
 exception when raise_exception then if sqlerrm<>'Stale inventory' then raise;end if; end;
 insert into public.wars(id,kingdom_id,title,war_type,status,start_time,entry_mode) values('qa_w',k,'QA','kingdom','finished',now(),'manual');
 insert into public.war_participants(id,war_id,player_id,player_name) values('qa_p','qa_w',u::text,'QA');
 insert into public.war_atomic_settlements(war_id,kingdom_id,player_user_id,idempotency_key,previous_troops_json,settled_troops_json,expected_profile_revision) values('qa_w',k,u,army_op::text,pc.troops,'{"sample":7}',1);
 perform public.confirm_return_v2(k,'qa_w',army_op);
 perform public.confirm_return_v2(k,'qa_w',army_op);
 if not exists(select from public.player_castles where user_id=u and inventory_revision=2 and troops='{"sample":7}') then raise exception 'settlement';end if;
end $$;
set local role authenticated;
do $$ begin
 if has_table_privilege('public.player_data_audit_log','INSERT') or has_table_privilege('public.war_atomic_settlements','UPDATE') then raise exception 'direct writes';end if;
end $$;
rollback;
