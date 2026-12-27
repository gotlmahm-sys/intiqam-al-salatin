-- Forward-only. Requires the preceding schema to have been installed successfully.
begin;
create table public.reference_domain_definitions (
  domain_key text primary key check (btrim(domain_key)<>''),
  title_arabic text not null check (btrim(title_arabic)<>''),
  field_schema jsonb not null default '[]' check (jsonb_typeof(field_schema)='array')
);
insert into public.reference_domain_definitions(domain_key,title_arabic)
values ('weapon','الأسلحة'), ('super_skill_card','بطاقات المهارة الخارقة'), ('power_source','مصادر القوة');
alter table public.unified_reference_catalog
  drop constraint unified_reference_catalog_domain_type_check,
  add constraint reference_domain_fk foreign key(domain_type) references public.reference_domain_definitions(domain_key);
alter table public.reference_domain_definitions enable row level security;
create policy visible_domains on public.reference_domain_definitions for select to authenticated
using (exists(select 1 from public.unified_reference_catalog r where r.domain_type=domain_key and r.status='published'));
do $$
declare rel text;
begin
  foreach rel in array array['hero_catalog','hero_stage_definitions','reference_domain_definitions','combat_buff_definitions'] loop
    execute format('create policy content_owner on public.%I for all to authenticated using(public.is_system_owner(auth.uid())) with check(public.is_system_owner(auth.uid()))',rel);
  end loop;
end $$;
create policy published_buffs on public.combat_buff_definitions for select to authenticated using(status='published');

create function public.active_player_in(k uuid, u uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select u=auth.uid() and not public.is_system_owner(u) and exists(
    select from public.kingdom_memberships m where m.user_id=u and m.kingdom_id=k and m.membership_status='active')
$$;
revoke all on function public.active_player_in(uuid,uuid) from public,anon;
grant execute on function public.active_player_in(uuid,uuid) to authenticated;
create policy own_buffs on public.player_combat_buffs for all to authenticated
using(public.active_player_in(kingdom_id,user_id))
with check(public.active_player_in(kingdom_id,user_id) and ends_at_utc>started_at_utc and exists(
select from public.combat_buff_definitions b where b.buff_key=player_combat_buffs.buff_key and b.status='published'));

create function public.order_access(k uuid, w text, scope text, targets text[], manage boolean, writing boolean)
returns boolean language sql stable security definer set search_path='' as $$
 select public.active_player_in(k,auth.uid()) and exists(
 select from public.wars a where a.id::text=w and a.kingdom_id=k
 and (not writing or (a.status='active' and a.start_time<=now() and (a.end_time is null or now()<a.end_time)))
 and ((manage and public.has_role('coordinator',k,auth.uid())) or
 (not manage and (scope='all' or (scope='player' and auth.uid()::text=any(targets)))
 and exists(select from public.war_participants p where p.war_id=a.id and p.player_id=auth.uid()::text and not p.is_external))))
$$;
revoke all on function public.order_access(uuid,text,text,text[],boolean,boolean) from public,anon;
grant execute on function public.order_access(uuid,text,text,text[],boolean,boolean) to authenticated;
create policy read_orders on public.war_tactical_orders for select to authenticated
using(public.order_access(kingdom_id,war_id::text,target_scope,target_ids,false,false)
or public.order_access(kingdom_id,war_id::text,target_scope,target_ids,true,false));
create policy issue_orders on public.war_tactical_orders for insert to authenticated
with check(created_by=auth.uid() and public.order_access(kingdom_id,war_id::text,target_scope,target_ids,true,true));
create policy revise_orders on public.war_tactical_orders for update to authenticated
using(created_by=auth.uid() and public.order_access(kingdom_id,war_id::text,target_scope,target_ids,true,true))
with check(created_by=auth.uid() and public.order_access(kingdom_id,war_id::text,target_scope,target_ids,true,true));
create policy record_attempt on public.war_order_attempts for insert to authenticated
with check(player_user_id=auth.uid() and (confirmed_consumption is null or confirmed_consumption>=0)
and exists(select from public.war_tactical_orders o where o.id=order_id and o.status in ('pending','in_progress')
and public.order_access(o.kingdom_id,o.war_id::text,o.target_scope,o.target_ids,false,true)));
create policy read_attempts on public.war_order_attempts for select to authenticated
using(exists(select from public.war_tactical_orders o where o.id=order_id and
(player_user_id=auth.uid() or public.order_access(o.kingdom_id,o.war_id::text,o.target_scope,o.target_ids,true,false))));
create policy own_settlements on public.war_atomic_settlements for select to authenticated
using(public.active_player_in(kingdom_id,player_user_id) and exists(select from public.wars w where w.id::text=war_id::text and w.kingdom_id=war_atomic_settlements.kingdom_id));
revoke insert,update,delete,truncate on public.war_atomic_settlements, public.player_data_audit_log from anon,authenticated,public;
drop policy player_audit_insert_verified on public.player_data_audit_log;
create function public.assert_audit_members() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if (auth.uid() is not null and new.actor_user_id is distinct from auth.uid())
 or not exists(select from public.kingdom_memberships m where m.kingdom_id=new.kingdom_id and m.user_id=new.actor_user_id and m.membership_status='active')
 or not exists(select from public.kingdom_memberships m where m.kingdom_id=new.kingdom_id and m.user_id=new.target_user_id and m.membership_status='active')
 then raise exception 'Invalid audit membership'; end if;
 return new;
end $$;
create trigger audit_members before insert on public.player_data_audit_log for each row execute function public.assert_audit_members();
commit;
