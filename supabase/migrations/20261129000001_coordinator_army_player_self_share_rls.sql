-- ==============================================================================
-- 20261129000001_coordinator_army_player_self_share_rls.sql
-- مسودة ترحيل محلية لتمكين اللاعب المعتمد من مشاركة لقطة جيش قلعته في coordinator_army_records
-- دون السماح له بقراءة أو تعديل سجلات لاعبين آخرين أو ممالك أخرى
-- تنبيه أمني: ملف محلي جاهز للمراجعة، ولا يُطبق على خادم Supabase الحي دون موافقة مستقلة
-- ==============================================================================

DROP POLICY IF EXISTS "coordinator_army_player_self_share_insert" ON public.coordinator_army_records;
CREATE POLICY "coordinator_army_player_self_share_insert" ON public.coordinator_army_records
FOR INSERT TO authenticated
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.kingdom_memberships km
        JOIN public.kingdoms k ON k.id = km.kingdom_id
        WHERE km.user_id = auth.uid()
          AND k.kingdom_number = public.coordinator_army_records.kingdom_number
          AND km.membership_status IN ('active', 'approved')
    )
    AND EXISTS (
        SELECT 1 FROM public.player_castles pc
        WHERE pc.user_id = auth.uid()
          AND pc.player_uid = public.coordinator_army_records.player_uid
    )
);
