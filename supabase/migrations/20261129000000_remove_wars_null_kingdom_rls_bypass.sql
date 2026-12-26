-- ==============================================================================
-- 20261129000000_remove_wars_null_kingdom_rls_bypass.sql
-- مسودة ترحيل تصحيحية محلية لإغلاق ثغرة kingdom_id IS NULL في سياسات الحروب (RLS)
-- المرجع: ARCHITECTURE.md (§4.2) و MVP_IMPLEMENTATION_PLAN.md (§3)
-- تنبيه أمني: ملف محلي جاهز للمراجعة، ولا يُطبق على خادم Supabase الحي دون موافقة مستقلة
-- ==============================================================================

-- 1. سياسات جدول wars: إلزام وجود kingdom_id ومنع أي قراءة أو كتابة لسجلات غير مرتبطة بمملكة
DROP POLICY IF EXISTS "wars_select" ON public.wars;
CREATE POLICY "wars_select" ON public.wars
FOR SELECT TO authenticated
USING (
    kingdom_id IS NOT NULL
    AND (
        public.has_role('coordinator', kingdom_id, auth.uid())
        OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
        OR public.has_role('assistant', kingdom_id, auth.uid())
        OR EXISTS (
            SELECT 1 FROM public.kingdom_memberships km
            WHERE km.kingdom_id = public.wars.kingdom_id
              AND km.user_id = auth.uid()
              AND km.membership_status IN ('active', 'approved')
        )
        OR EXISTS (
            SELECT 1 FROM public.war_participants wp
            WHERE wp.war_id = public.wars.id
              AND (wp.player_id = auth.uid()::text OR wp.player_id = (SELECT in_game_uid FROM public.profiles WHERE id = auth.uid()))
        )
    )
);

DROP POLICY IF EXISTS "wars_manage" ON public.wars;
CREATE POLICY "wars_manage" ON public.wars
FOR ALL TO authenticated
USING (
    public.is_system_owner(auth.uid())
    OR (
        kingdom_id IS NOT NULL
        AND (
            public.has_role('coordinator', kingdom_id, auth.uid())
            OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
        )
    )
)
WITH CHECK (
    public.is_system_owner(auth.uid())
    OR (
        kingdom_id IS NOT NULL
        AND (
            public.has_role('coordinator', kingdom_id, auth.uid())
            OR public.has_role('kingdom_owner', kingdom_id, auth.uid())
        )
    )
);

-- 2. سياسات war_intervals: إزالة w.kingdom_id IS NULL
DROP POLICY IF EXISTS "war_intervals_select" ON public.war_intervals;
CREATE POLICY "war_intervals_select" ON public.war_intervals
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_intervals.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR public.has_role('assistant', w.kingdom_id, auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.kingdom_memberships km
                  WHERE km.kingdom_id = w.kingdom_id
                    AND km.user_id = auth.uid()
                    AND km.membership_status IN ('active', 'approved')
              )
          )
    )
);

DROP POLICY IF EXISTS "war_intervals_manage" ON public.war_intervals;
CREATE POLICY "war_intervals_manage" ON public.war_intervals
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_intervals.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR (
                  public.has_role('assistant', w.kingdom_id, auth.uid())
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key IN ('open_close_intervals', 'openCloseIntervals')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
          )
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_intervals.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR (
                  public.has_role('assistant', w.kingdom_id, auth.uid())
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key IN ('open_close_intervals', 'openCloseIntervals')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
          )
    )
);

-- 3. سياسات war_participants: إزالة w.kingdom_id IS NULL
DROP POLICY IF EXISTS "war_participants_select" ON public.war_participants;
CREATE POLICY "war_participants_select" ON public.war_participants
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_participants.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR public.has_role('assistant', w.kingdom_id, auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.kingdom_memberships km
                  WHERE km.kingdom_id = w.kingdom_id
                    AND km.user_id = auth.uid()
                    AND km.membership_status IN ('active', 'approved')
              )
          )
    )
);

DROP POLICY IF EXISTS "war_participants_manage" ON public.war_participants;
CREATE POLICY "war_participants_manage" ON public.war_participants
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_participants.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR (
                  public.has_role('assistant', w.kingdom_id, auth.uid())
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key IN ('edit_war_matrix', 'editWarMatrix')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
          )
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_participants.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR (
                  public.has_role('assistant', w.kingdom_id, auth.uid())
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key IN ('edit_war_matrix', 'editWarMatrix')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
          )
    )
);

-- 4. سياسات war_entries: إزالة w.kingdom_id IS NULL
DROP POLICY IF EXISTS "war_entries_select" ON public.war_entries;
CREATE POLICY "war_entries_select" ON public.war_entries
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_entries.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR public.has_role('assistant', w.kingdom_id, auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.kingdom_memberships km
                  WHERE km.kingdom_id = w.kingdom_id
                    AND km.user_id = auth.uid()
                    AND km.membership_status IN ('active', 'approved')
              )
          )
    )
);

DROP POLICY IF EXISTS "war_entries_insert_update" ON public.war_entries;
CREATE POLICY "war_entries_insert_update" ON public.war_entries
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_entries.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR (
                  public.has_role('assistant', w.kingdom_id, auth.uid())
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key IN ('input_on_behalf', 'inputOnBehalf', 'review_and_approve', 'reviewAndApprove')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (
                  (player_id = auth.uid()::text OR player_id = (SELECT in_game_uid FROM public.profiles WHERE id = auth.uid()))
                  AND EXISTS (
                      SELECT 1 FROM public.kingdom_memberships km
                      WHERE km.kingdom_id = w.kingdom_id
                        AND km.user_id = auth.uid()
                        AND km.membership_status IN ('active', 'approved')
                  )
              )
          )
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_entries.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR (
                  public.has_role('assistant', w.kingdom_id, auth.uid())
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key IN ('input_on_behalf', 'inputOnBehalf', 'review_and_approve', 'reviewAndApprove')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
              OR (
                  (player_id = auth.uid()::text OR player_id = (SELECT in_game_uid FROM public.profiles WHERE id = auth.uid()))
                  AND EXISTS (
                      SELECT 1 FROM public.kingdom_memberships km
                      WHERE km.kingdom_id = w.kingdom_id
                        AND km.user_id = auth.uid()
                        AND km.membership_status IN ('active', 'approved')
                  )
              )
          )
    )
);

-- 5. سياسات war_opponents و war_snapshots: إزالة w.kingdom_id IS NULL
DROP POLICY IF EXISTS "war_opponents_select" ON public.war_opponents;
CREATE POLICY "war_opponents_select" ON public.war_opponents
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_opponents.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR public.has_role('assistant', w.kingdom_id, auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.kingdom_memberships km
                  WHERE km.kingdom_id = w.kingdom_id
                    AND km.user_id = auth.uid()
                    AND km.membership_status IN ('active', 'approved')
              )
          )
    )
);

DROP POLICY IF EXISTS "war_opponents_manage" ON public.war_opponents;
CREATE POLICY "war_opponents_manage" ON public.war_opponents
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_opponents.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR (
                  public.has_role('assistant', w.kingdom_id, auth.uid())
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key IN ('manage_opponent_data', 'manageOpponentData')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
          )
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_opponents.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR (
                  public.has_role('assistant', w.kingdom_id, auth.uid())
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key IN ('manage_opponent_data', 'manageOpponentData')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
          )
    )
);

DROP POLICY IF EXISTS "war_snapshots_select" ON public.war_snapshots;
CREATE POLICY "war_snapshots_select" ON public.war_snapshots
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_snapshots.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR public.has_role('assistant', w.kingdom_id, auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.kingdom_memberships km
                  WHERE km.kingdom_id = w.kingdom_id
                    AND km.user_id = auth.uid()
                    AND km.membership_status IN ('active', 'approved')
              )
          )
    )
);

DROP POLICY IF EXISTS "war_snapshots_manage" ON public.war_snapshots;
CREATE POLICY "war_snapshots_manage" ON public.war_snapshots
FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_snapshots.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR (
                  public.has_role('assistant', w.kingdom_id, auth.uid())
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key IN ('review_and_approve', 'reviewAndApprove', 'edit_war_matrix', 'editWarMatrix')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
          )
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_snapshots.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR (
                  public.has_role('assistant', w.kingdom_id, auth.uid())
                  AND EXISTS (
                      SELECT 1 FROM public.assistant_permissions ap
                      WHERE ap.user_id = auth.uid()
                        AND ap.kingdom_id = w.kingdom_id
                        AND ap.permission_key IN ('review_and_approve', 'reviewAndApprove', 'edit_war_matrix', 'editWarMatrix')
                        AND (ap.expires_at IS NULL OR ap.expires_at > now())
                  )
              )
          )
    )
);

-- 6. سياسات war_objectives و war_objective_assignments: إزالة w.kingdom_id IS NULL
DROP POLICY IF EXISTS "war_objectives_select" ON public.war_objectives;
CREATE POLICY "war_objectives_select" ON public.war_objectives
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_objectives.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.kingdom_memberships km
                  WHERE km.kingdom_id = w.kingdom_id
                    AND km.user_id = auth.uid()
                    AND km.membership_status IN ('active', 'approved')
              )
          )
    )
);

DROP POLICY IF EXISTS "war_assignments_select" ON public.war_objective_assignments;
CREATE POLICY "war_assignments_select" ON public.war_objective_assignments
FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = public.war_objective_assignments.war_id
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.kingdom_memberships km
                  WHERE km.kingdom_id = w.kingdom_id
                    AND km.user_id = auth.uid()
                    AND km.membership_status IN ('active', 'approved')
              )
          )
    )
);

-- 7. سياسات مرفقات الحروب في storage.objects: إزالة w.kingdom_id IS NULL
DROP POLICY IF EXISTS "storage_war_attachments_select" ON storage.objects;
CREATE POLICY "storage_war_attachments_select" ON storage.objects
FOR SELECT TO authenticated
USING (
    bucket_id = 'war-attachments'
    AND EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = (storage.foldername(name))[1]
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.kingdom_memberships km
                  WHERE km.kingdom_id = w.kingdom_id
                    AND km.user_id = auth.uid()
                    AND km.membership_status IN ('active', 'approved')
              )
          )
    )
);

DROP POLICY IF EXISTS "storage_war_attachments_insert" ON storage.objects;
CREATE POLICY "storage_war_attachments_insert" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
    bucket_id = 'war-attachments'
    AND EXISTS (
        SELECT 1 FROM public.wars w
        WHERE w.id = (storage.foldername(name))[1]
          AND w.kingdom_id IS NOT NULL
          AND (
              public.has_role('coordinator', w.kingdom_id, auth.uid())
              OR public.has_role('kingdom_owner', w.kingdom_id, auth.uid())
              OR EXISTS (
                  SELECT 1 FROM public.kingdom_memberships km
                  WHERE km.kingdom_id = w.kingdom_id
                    AND km.user_id = auth.uid()
                    AND km.membership_status IN ('active', 'approved')
              )
          )
    )
);
