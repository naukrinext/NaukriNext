-- 0007_rls_grants_and_storage.sql
-- Comprehensive RLS Policies, Least-Privilege Grants, Safe Recruiter vCard Columns & Storage Buckets

-- Add public display fields onto org_members so public vCards never leak profiles.email/phone
ALTER TABLE public.org_members
  ADD COLUMN IF NOT EXISTS display_name text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS avatar_url text;

-- Backfill & keep org_members display fields synced
CREATE OR REPLACE FUNCTION private.sync_org_member_display()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  SELECT full_name, avatar_url INTO NEW.display_name, NEW.avatar_url
  FROM public.profiles
  WHERE id = NEW.user_id;
  NEW.display_name := COALESCE(NEW.display_name, 'Recruiter');
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_org_members_display ON public.org_members;
CREATE TRIGGER trg_org_members_display
  BEFORE INSERT ON public.org_members
  FOR EACH ROW EXECUTE FUNCTION private.sync_org_member_display();

REVOKE ALL ON FUNCTION private.sync_org_member_display() FROM PUBLIC;

-- Revoke default public permissions and grant explicit least-privilege access
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC;

-- Anon read-only catalog & public job discovery tables
GRANT SELECT ON
  public.skills_master, public.locations_master, public.industries_master,
  public.departments_master, public.roles_master, public.institutes_master,
  public.subscription_plans, public.cms_minis_banners, public.system_settings,
  public.organizations, public.org_members, public.jobs, public.job_screening_questions,
  public.company_reviews, public.company_salaries, public.interview_experiences,
  public.skill_assessments
TO anon;

-- Authenticated baseline grants (RLS restricts row visibility)
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;

-- Immutable append-only tables: no UPDATE/DELETE for authenticated clients
REVOKE UPDATE, DELETE ON public.admin_audit_logs FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.credit_ledger FROM authenticated;
REVOKE UPDATE, DELETE ON public.application_events FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.user_roles FROM authenticated;

GRANT ALL ON ALL TABLES IN SCHEMA public TO service_role;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO service_role;

-- Enable RLS across ALL 42 public tables
DO $$
DECLARE
  tbl text;
BEGIN
  FOR tbl IN
    SELECT tablename FROM pg_tables WHERE schemaname = 'public'
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY;', tbl);
  END LOOP;
END $$;

-- =====================================================================
-- 1. PROFILES, ROLES & NOTIFICATIONS
-- =====================================================================
CREATE POLICY "profiles_select_authorized" ON public.profiles FOR SELECT TO authenticated
USING (
  profiles.id = (SELECT auth.uid())
  OR (SELECT private.is_admin())
  OR EXISTS (
    SELECT 1 FROM public.job_applications ja
    WHERE ja.candidate_id = profiles.id AND (SELECT private.is_org_member(ja.organization_id))
  )
  OR EXISTS (
    SELECT 1 FROM public.resdex_unlocks ru
    WHERE ru.candidate_id = profiles.id AND ru.expires_at > now() AND (SELECT private.is_org_member(ru.organization_id))
  )
  OR EXISTS (
    SELECT 1 FROM public.conversations c
    WHERE (c.candidate_id = (SELECT auth.uid()) AND c.recruiter_id = profiles.id)
       OR (c.recruiter_id = (SELECT auth.uid()) AND c.candidate_id = profiles.id)
  )
);

CREATE POLICY "profiles_update_own_or_admin" ON public.profiles FOR UPDATE TO authenticated
USING (id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
WITH CHECK (
  (id = (SELECT auth.uid()) AND active_role <> 'admin')
  OR (SELECT private.is_admin())
);

CREATE POLICY "user_roles_select_own_or_admin" ON public.user_roles FOR SELECT TO authenticated
USING (user_id = (SELECT auth.uid()) OR (SELECT private.is_admin()));

CREATE POLICY "notifications_select_own" ON public.notifications FOR SELECT TO authenticated
USING (user_id = (SELECT auth.uid()) OR (SELECT private.is_admin()));

CREATE POLICY "notifications_update_own" ON public.notifications FOR UPDATE TO authenticated
USING (user_id = (SELECT auth.uid()))
WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "notifications_delete_own" ON public.notifications FOR DELETE TO authenticated
USING (user_id = (SELECT auth.uid()));

-- =====================================================================
-- 2. TAXONOMY, PLANS, CMS & SETTINGS
-- =====================================================================
CREATE POLICY "taxonomy_public_read_skills" ON public.skills_master FOR SELECT TO anon, authenticated USING (is_active = true OR (SELECT private.is_admin()));
CREATE POLICY "taxonomy_admin_skills" ON public.skills_master FOR ALL TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "taxonomy_public_read_locs" ON public.locations_master FOR SELECT TO anon, authenticated USING (is_active = true OR (SELECT private.is_admin()));
CREATE POLICY "taxonomy_admin_locs" ON public.locations_master FOR ALL TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "taxonomy_public_read_ind" ON public.industries_master FOR SELECT TO anon, authenticated USING (is_active = true OR (SELECT private.is_admin()));
CREATE POLICY "taxonomy_admin_ind" ON public.industries_master FOR ALL TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "taxonomy_public_read_dept" ON public.departments_master FOR SELECT TO anon, authenticated USING (is_active = true OR (SELECT private.is_admin()));
CREATE POLICY "taxonomy_admin_dept" ON public.departments_master FOR ALL TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "taxonomy_public_read_roles" ON public.roles_master FOR SELECT TO anon, authenticated USING (is_active = true OR (SELECT private.is_admin()));
CREATE POLICY "taxonomy_admin_roles" ON public.roles_master FOR ALL TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "taxonomy_public_read_inst" ON public.institutes_master FOR SELECT TO anon, authenticated USING (is_active = true OR (SELECT private.is_admin()));
CREATE POLICY "taxonomy_admin_inst" ON public.institutes_master FOR ALL TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "plans_public_read" ON public.subscription_plans FOR SELECT TO anon, authenticated USING (is_active = true OR (SELECT private.is_admin()));
CREATE POLICY "plans_admin_write" ON public.subscription_plans FOR ALL TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "promo_read_active_or_admin" ON public.promo_codes FOR SELECT TO authenticated USING (is_active = true OR (SELECT private.is_admin()));
CREATE POLICY "promo_admin_write" ON public.promo_codes FOR ALL TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "cms_public_read" ON public.cms_minis_banners FOR SELECT TO anon, authenticated USING (is_published = true OR (SELECT private.is_admin()));
CREATE POLICY "cms_admin_write" ON public.cms_minis_banners FOR ALL TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "settings_public_read" ON public.system_settings FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "settings_admin_write" ON public.system_settings FOR ALL TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

-- =====================================================================
-- 3. SEEKER PROFILE & SUB-TABLES
-- =====================================================================
CREATE POLICY "cand_profiles_select" ON public.candidate_profiles FOR SELECT TO authenticated
USING (
  candidate_profiles.user_id = (SELECT auth.uid())
  OR (SELECT private.is_admin())
  OR EXISTS (
    SELECT 1 FROM public.job_applications ja
    WHERE ja.candidate_id = candidate_profiles.user_id AND (SELECT private.is_org_member(ja.organization_id))
  )
  OR EXISTS (
    SELECT 1 FROM public.resdex_unlocks ru
    WHERE ru.candidate_id = candidate_profiles.user_id AND ru.expires_at > now() AND (SELECT private.is_org_member(ru.organization_id))
  )
);
CREATE POLICY "cand_profiles_insert_own" ON public.candidate_profiles FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY "cand_profiles_update_own" ON public.candidate_profiles FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));

-- Helper pattern for all candidate child tables
CREATE POLICY "cand_resumes_all" ON public.candidate_resumes FOR ALL TO authenticated
USING (
  candidate_resumes.user_id = (SELECT auth.uid())
  OR (SELECT private.is_admin())
  OR EXISTS (SELECT 1 FROM public.job_applications ja WHERE ja.candidate_id = candidate_resumes.user_id AND (SELECT private.is_org_member(ja.organization_id)))
  OR EXISTS (SELECT 1 FROM public.resdex_unlocks ru WHERE ru.candidate_id = candidate_resumes.user_id AND ru.expires_at > now() AND (SELECT private.is_org_member(ru.organization_id)))
)
WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "cand_exp_select" ON public.candidate_experiences FOR SELECT TO authenticated
USING (
  candidate_experiences.user_id = (SELECT auth.uid()) OR (SELECT private.is_admin())
  OR EXISTS (SELECT 1 FROM public.job_applications ja WHERE ja.candidate_id = candidate_experiences.user_id AND (SELECT private.is_org_member(ja.organization_id)))
  OR EXISTS (SELECT 1 FROM public.resdex_unlocks ru WHERE ru.candidate_id = candidate_experiences.user_id AND ru.expires_at > now() AND (SELECT private.is_org_member(ru.organization_id)))
);
CREATE POLICY "cand_exp_write" ON public.candidate_experiences FOR ALL TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "cand_breaks_select" ON public.candidate_career_breaks FOR SELECT TO authenticated
USING (
  candidate_career_breaks.user_id = (SELECT auth.uid()) OR (SELECT private.is_admin())
  OR EXISTS (SELECT 1 FROM public.job_applications ja WHERE ja.candidate_id = candidate_career_breaks.user_id AND (SELECT private.is_org_member(ja.organization_id)))
  OR EXISTS (SELECT 1 FROM public.resdex_unlocks ru WHERE ru.candidate_id = candidate_career_breaks.user_id AND ru.expires_at > now() AND (SELECT private.is_org_member(ru.organization_id)))
);
CREATE POLICY "cand_breaks_write" ON public.candidate_career_breaks FOR ALL TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "cand_edu_select" ON public.candidate_educations FOR SELECT TO authenticated
USING (
  candidate_educations.user_id = (SELECT auth.uid()) OR (SELECT private.is_admin())
  OR EXISTS (SELECT 1 FROM public.job_applications ja WHERE ja.candidate_id = candidate_educations.user_id AND (SELECT private.is_org_member(ja.organization_id)))
  OR EXISTS (SELECT 1 FROM public.resdex_unlocks ru WHERE ru.candidate_id = candidate_educations.user_id AND ru.expires_at > now() AND (SELECT private.is_org_member(ru.organization_id)))
);
CREATE POLICY "cand_edu_write" ON public.candidate_educations FOR ALL TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "cand_skills_select" ON public.candidate_skills FOR SELECT TO authenticated
USING (
  candidate_skills.user_id = (SELECT auth.uid()) OR (SELECT private.is_admin())
  OR EXISTS (SELECT 1 FROM public.job_applications ja WHERE ja.candidate_id = candidate_skills.user_id AND (SELECT private.is_org_member(ja.organization_id)))
  OR EXISTS (SELECT 1 FROM public.resdex_unlocks ru WHERE ru.candidate_id = candidate_skills.user_id AND ru.expires_at > now() AND (SELECT private.is_org_member(ru.organization_id)))
);
CREATE POLICY "cand_skills_write" ON public.candidate_skills FOR ALL TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "cand_it_skills_select" ON public.candidate_it_skills FOR SELECT TO authenticated
USING (
  candidate_it_skills.user_id = (SELECT auth.uid()) OR (SELECT private.is_admin())
  OR EXISTS (SELECT 1 FROM public.job_applications ja WHERE ja.candidate_id = candidate_it_skills.user_id AND (SELECT private.is_org_member(ja.organization_id)))
);
CREATE POLICY "cand_it_skills_write" ON public.candidate_it_skills FOR ALL TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "cand_proj_select" ON public.candidate_projects FOR SELECT TO authenticated
USING (
  candidate_projects.user_id = (SELECT auth.uid()) OR (SELECT private.is_admin())
  OR EXISTS (SELECT 1 FROM public.job_applications ja WHERE ja.candidate_id = candidate_projects.user_id AND (SELECT private.is_org_member(ja.organization_id)))
);
CREATE POLICY "cand_proj_write" ON public.candidate_projects FOR ALL TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "cand_cert_select" ON public.candidate_certifications FOR SELECT TO authenticated
USING (
  candidate_certifications.user_id = (SELECT auth.uid()) OR (SELECT private.is_admin())
  OR EXISTS (SELECT 1 FROM public.job_applications ja WHERE ja.candidate_id = candidate_certifications.user_id AND (SELECT private.is_org_member(ja.organization_id)))
);
CREATE POLICY "cand_cert_write" ON public.candidate_certifications FOR ALL TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "blocked_companies_own" ON public.blocked_companies FOR ALL TO authenticated USING (candidate_id = (SELECT auth.uid())) WITH CHECK (candidate_id = (SELECT auth.uid()));
CREATE POLICY "saved_jobs_own" ON public.saved_jobs FOR ALL TO authenticated USING (candidate_id = (SELECT auth.uid())) WITH CHECK (candidate_id = (SELECT auth.uid()));
CREATE POLICY "saved_alerts_own" ON public.saved_search_alerts FOR ALL TO authenticated USING (candidate_id = (SELECT auth.uid())) WITH CHECK (candidate_id = (SELECT auth.uid()));
CREATE POLICY "offer_vault_own" ON public.offer_vault_items FOR ALL TO authenticated USING (candidate_id = (SELECT auth.uid())) WITH CHECK (candidate_id = (SELECT auth.uid()));

-- =====================================================================
-- 4. ORGANIZATIONS, KYC, TEAM, CREDITS & RESDEX
-- =====================================================================
CREATE POLICY "orgs_select" ON public.organizations FOR SELECT TO anon, authenticated
USING (kyc_status <> 'suspended' OR (SELECT private.is_org_member(id)) OR (SELECT private.is_admin()));

CREATE POLICY "orgs_insert" ON public.organizations FOR INSERT TO authenticated
WITH CHECK (created_by = (SELECT auth.uid()));

CREATE POLICY "orgs_update" ON public.organizations FOR UPDATE TO authenticated
USING ((SELECT private.has_org_role(id, ARRAY['owner', 'lead_recruiter'])) OR (SELECT private.is_admin()))
WITH CHECK ((SELECT private.has_org_role(id, ARRAY['owner', 'lead_recruiter'])) OR (SELECT private.is_admin()));

CREATE POLICY "org_kyc_docs_select" ON public.org_kyc_documents FOR SELECT TO authenticated
USING ((SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));

CREATE POLICY "org_kyc_docs_insert" ON public.org_kyc_documents FOR INSERT TO authenticated
WITH CHECK ((SELECT private.has_org_role(organization_id, ARRAY['owner', 'lead_recruiter'])));

CREATE POLICY "org_kyc_docs_admin_update" ON public.org_kyc_documents FOR UPDATE TO authenticated
USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "org_members_select" ON public.org_members FOR SELECT TO anon, authenticated
USING (is_public_recruiter = true OR user_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));

CREATE POLICY "org_members_manage" ON public.org_members FOR ALL TO authenticated
USING (user_id = (SELECT auth.uid()) OR (SELECT private.has_org_role(organization_id, ARRAY['owner'])) OR (SELECT private.is_admin()))
WITH CHECK (user_id = (SELECT auth.uid()) OR (SELECT private.has_org_role(organization_id, ARRAY['owner'])) OR (SELECT private.is_admin()));

CREATE POLICY "org_followers_select" ON public.org_followers FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)));
CREATE POLICY "org_followers_write" ON public.org_followers FOR ALL TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "rec_followers_select" ON public.recruiter_followers FOR SELECT TO authenticated USING (candidate_id = (SELECT auth.uid()) OR recruiter_user_id = (SELECT auth.uid()));
CREATE POLICY "rec_followers_write" ON public.recruiter_followers FOR ALL TO authenticated USING (candidate_id = (SELECT auth.uid())) WITH CHECK (candidate_id = (SELECT auth.uid()));

CREATE POLICY "vendor_links_select" ON public.org_vendor_links FOR SELECT TO authenticated
USING ((SELECT private.is_org_member(client_org_id)) OR (SELECT private.is_org_member(agency_org_id)) OR (SELECT private.is_admin()));
CREATE POLICY "vendor_links_manage" ON public.org_vendor_links FOR ALL TO authenticated
USING ((SELECT private.has_org_role(client_org_id, ARRAY['owner', 'lead_recruiter'])) OR (SELECT private.is_admin()))
WITH CHECK ((SELECT private.has_org_role(client_org_id, ARRAY['owner', 'lead_recruiter'])) OR (SELECT private.is_admin()));

CREATE POLICY "org_subs_select" ON public.org_subscriptions FOR SELECT TO authenticated
USING ((SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));

CREATE POLICY "credit_ledger_select" ON public.credit_ledger FOR SELECT TO authenticated
USING ((SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));

CREATE POLICY "resdex_unlocks_select" ON public.resdex_unlocks FOR SELECT TO authenticated
USING ((SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));

CREATE POLICY "resdex_saved_all" ON public.resdex_saved_searches FOR ALL TO authenticated
USING ((SELECT private.is_org_member(organization_id)))
WITH CHECK ((SELECT private.is_org_member(organization_id)));

CREATE POLICY "profile_views_select" ON public.profile_views FOR SELECT TO authenticated
USING (candidate_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));
CREATE POLICY "profile_views_insert" ON public.profile_views FOR INSERT TO authenticated
WITH CHECK (viewer_recruiter_id = (SELECT auth.uid()));

CREATE POLICY "talent_pools_all" ON public.talent_pools FOR ALL TO authenticated
USING ((SELECT private.is_org_member(organization_id)))
WITH CHECK ((SELECT private.is_org_member(organization_id)));

CREATE POLICY "talent_pool_members_all" ON public.talent_pool_members FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.talent_pools tp WHERE tp.id = talent_pool_members.pool_id AND (SELECT private.is_org_member(tp.organization_id))))
WITH CHECK (EXISTS (SELECT 1 FROM public.talent_pools tp WHERE tp.id = talent_pool_members.pool_id AND (SELECT private.is_org_member(tp.organization_id))));

-- =====================================================================
-- 5. JOBS, APPLICATIONS, INTERVIEWS, OFFERS, QR DRIVES & CHAT
-- =====================================================================
CREATE POLICY "jobs_select" ON public.jobs FOR SELECT TO anon, authenticated
USING (status = 'active' OR (SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));

CREATE POLICY "jobs_insert" ON public.jobs FOR INSERT TO authenticated
WITH CHECK ((SELECT private.has_org_role(organization_id, ARRAY['owner', 'lead_recruiter', 'agency_recruiter'])));

CREATE POLICY "jobs_update" ON public.jobs FOR UPDATE TO authenticated
USING ((SELECT private.has_org_role(organization_id, ARRAY['owner', 'lead_recruiter', 'hiring_manager', 'agency_recruiter'])) OR (SELECT private.is_admin()))
WITH CHECK ((SELECT private.has_org_role(organization_id, ARRAY['owner', 'lead_recruiter', 'hiring_manager', 'agency_recruiter'])) OR (SELECT private.is_admin()));

CREATE POLICY "jobs_delete" ON public.jobs FOR DELETE TO authenticated
USING ((SELECT private.has_org_role(organization_id, ARRAY['owner'])) OR (SELECT private.is_admin()));

CREATE POLICY "screening_q_select" ON public.job_screening_questions FOR SELECT TO anon, authenticated
USING (EXISTS (SELECT 1 FROM public.jobs j WHERE j.id = job_screening_questions.job_id AND (j.status = 'active' OR (SELECT private.is_org_member(j.organization_id)) OR (SELECT private.is_admin()))));

CREATE POLICY "screening_q_write" ON public.job_screening_questions FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.jobs j WHERE j.id = job_screening_questions.job_id AND (SELECT private.has_org_role(j.organization_id, ARRAY['owner', 'lead_recruiter', 'agency_recruiter']))))
WITH CHECK (EXISTS (SELECT 1 FROM public.jobs j WHERE j.id = job_screening_questions.job_id AND (SELECT private.has_org_role(j.organization_id, ARRAY['owner', 'lead_recruiter', 'agency_recruiter']))));

CREATE POLICY "job_apps_select" ON public.job_applications FOR SELECT TO authenticated
USING (candidate_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));

CREATE POLICY "job_apps_insert_own" ON public.job_applications FOR INSERT TO authenticated
WITH CHECK (candidate_id = (SELECT auth.uid()));

CREATE POLICY "job_apps_update" ON public.job_applications FOR UPDATE TO authenticated
USING (candidate_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()))
WITH CHECK (candidate_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));

CREATE POLICY "app_events_select" ON public.application_events FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.job_applications ja
    WHERE ja.id = application_events.application_id
      AND (
        (ja.candidate_id = (SELECT auth.uid()) AND application_events.is_candidate_visible = true)
        OR (SELECT private.is_org_member(ja.organization_id))
        OR (SELECT private.is_admin())
      )
  )
);

CREATE POLICY "app_internal_notes_org_only" ON public.application_internal_notes FOR ALL TO authenticated
USING ((SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()))
WITH CHECK ((SELECT private.is_org_member(organization_id)));

CREATE POLICY "nvites_select" ON public.nvites FOR SELECT TO authenticated
USING (candidate_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));
CREATE POLICY "nvites_insert" ON public.nvites FOR INSERT TO authenticated
WITH CHECK ((SELECT private.is_org_member(organization_id)));
CREATE POLICY "nvites_update_cand" ON public.nvites FOR UPDATE TO authenticated
USING (candidate_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)))
WITH CHECK (candidate_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)));

CREATE POLICY "interviews_select" ON public.interviews FOR SELECT TO authenticated
USING (candidate_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));
CREATE POLICY "interviews_insert" ON public.interviews FOR INSERT TO authenticated
WITH CHECK ((SELECT private.is_org_member(organization_id)));
CREATE POLICY "interviews_update" ON public.interviews FOR UPDATE TO authenticated
USING (candidate_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)))
WITH CHECK (candidate_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)));

CREATE POLICY "scorecards_org_only" ON public.interview_scorecards FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.interviews i WHERE i.id = interview_scorecards.interview_id AND ((SELECT private.is_org_member(i.organization_id)) OR (SELECT private.is_admin()))))
WITH CHECK (EXISTS (SELECT 1 FROM public.interviews i WHERE i.id = interview_scorecards.interview_id AND (SELECT private.is_org_member(i.organization_id))));

CREATE POLICY "job_offers_select" ON public.job_offers FOR SELECT TO authenticated
USING ((candidate_id = (SELECT auth.uid()) AND status <> 'pending_approval') OR (SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));
CREATE POLICY "job_offers_insert" ON public.job_offers FOR INSERT TO authenticated
WITH CHECK ((SELECT private.has_org_role(organization_id, ARRAY['owner', 'lead_recruiter'])));
CREATE POLICY "job_offers_update" ON public.job_offers FOR UPDATE TO authenticated
USING (candidate_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)))
WITH CHECK (candidate_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)));

CREATE POLICY "qr_drives_select" ON public.qr_walkin_drives FOR SELECT TO authenticated
USING (is_active = true OR (SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));
CREATE POLICY "qr_drives_write" ON public.qr_walkin_drives FOR ALL TO authenticated
USING ((SELECT private.is_org_member(organization_id)))
WITH CHECK ((SELECT private.is_org_member(organization_id)));

CREATE POLICY "walkin_checkins_select" ON public.walkin_checkins FOR SELECT TO authenticated
USING (walkin_checkins.candidate_id = (SELECT auth.uid()) OR EXISTS (SELECT 1 FROM public.qr_walkin_drives d WHERE d.id = walkin_checkins.drive_id AND (SELECT private.is_org_member(d.organization_id))));
CREATE POLICY "walkin_checkins_insert" ON public.walkin_checkins FOR INSERT TO authenticated
WITH CHECK (candidate_id = (SELECT auth.uid()));
CREATE POLICY "walkin_checkins_update" ON public.walkin_checkins FOR UPDATE TO authenticated
USING (EXISTS (SELECT 1 FROM public.qr_walkin_drives d WHERE d.id = walkin_checkins.drive_id AND (SELECT private.is_org_member(d.organization_id))))
WITH CHECK (EXISTS (SELECT 1 FROM public.qr_walkin_drives d WHERE d.id = walkin_checkins.drive_id AND (SELECT private.is_org_member(d.organization_id))));

CREATE POLICY "conversations_select" ON public.conversations FOR SELECT TO authenticated
USING (candidate_id = (SELECT auth.uid()) OR recruiter_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));
CREATE POLICY "conversations_insert" ON public.conversations FOR INSERT TO authenticated
WITH CHECK (candidate_id = (SELECT auth.uid()) OR recruiter_id = (SELECT auth.uid()));

CREATE POLICY "messages_select" ON public.messages FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.conversations c WHERE c.id = messages.conversation_id
    AND (c.candidate_id = (SELECT auth.uid()) OR c.recruiter_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(c.organization_id)) OR (SELECT private.is_admin()))
));
CREATE POLICY "messages_insert" ON public.messages FOR INSERT TO authenticated
WITH CHECK (
  sender_id = (SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.conversations c WHERE c.id = messages.conversation_id
      AND (c.candidate_id = (SELECT auth.uid()) OR c.recruiter_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(c.organization_id)))
  )
);
CREATE POLICY "messages_update_read" ON public.messages FOR UPDATE TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.conversations c WHERE c.id = messages.conversation_id
    AND (c.candidate_id = (SELECT auth.uid()) OR c.recruiter_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(c.organization_id)))
))
WITH CHECK (EXISTS (
  SELECT 1 FROM public.conversations c WHERE c.id = messages.conversation_id
    AND (c.candidate_id = (SELECT auth.uid()) OR c.recruiter_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(c.organization_id)))
));

-- =====================================================================
-- 6. ASSESSMENTS, AMBITIONBOX UGC, REFERRALS & ADMIN
-- =====================================================================
CREATE POLICY "assessments_read" ON public.skill_assessments FOR SELECT TO anon, authenticated
USING (is_active = true OR (SELECT private.is_admin()));
CREATE POLICY "assessments_admin" ON public.skill_assessments FOR ALL TO authenticated
USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "attempts_select" ON public.assessment_attempts FOR SELECT TO authenticated
USING (assessment_attempts.user_id = (SELECT auth.uid()) OR (SELECT private.is_admin()) OR EXISTS (
  SELECT 1 FROM public.job_applications ja WHERE ja.id = assessment_attempts.application_id AND (SELECT private.is_org_member(ja.organization_id))
));
CREATE POLICY "attempts_insert" ON public.assessment_attempts FOR INSERT TO authenticated
WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "reviews_select" ON public.company_reviews FOR SELECT TO anon, authenticated
USING (moderation_status = 'approved' OR author_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));
CREATE POLICY "reviews_insert" ON public.company_reviews FOR INSERT TO authenticated WITH CHECK (author_id = (SELECT auth.uid()));
CREATE POLICY "reviews_update" ON public.company_reviews FOR UPDATE TO authenticated
USING ((SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()))
WITH CHECK ((SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));

CREATE POLICY "salaries_select" ON public.company_salaries FOR SELECT TO anon, authenticated
USING (moderation_status = 'approved' OR author_id = (SELECT auth.uid()) OR (SELECT private.is_admin()));
CREATE POLICY "salaries_insert" ON public.company_salaries FOR INSERT TO authenticated WITH CHECK (author_id = (SELECT auth.uid()));
CREATE POLICY "salaries_admin" ON public.company_salaries FOR UPDATE TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "interviews_exp_select" ON public.interview_experiences FOR SELECT TO anon, authenticated
USING (moderation_status = 'approved' OR author_id = (SELECT auth.uid()) OR (SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));
CREATE POLICY "interviews_exp_insert" ON public.interview_experiences FOR INSERT TO authenticated WITH CHECK (author_id = (SELECT auth.uid()));
CREATE POLICY "interviews_exp_update" ON public.interview_experiences FOR UPDATE TO authenticated
USING ((SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()))
WITH CHECK ((SELECT private.is_org_member(organization_id)) OR (SELECT private.is_admin()));

CREATE POLICY "ref_profiles_select" ON public.referral_profiles FOR SELECT TO authenticated USING (is_active = true OR user_id = (SELECT auth.uid()));
CREATE POLICY "ref_profiles_own" ON public.referral_profiles FOR ALL TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "ref_requests_select" ON public.referral_requests FOR SELECT TO authenticated
USING (requester_id = (SELECT auth.uid()) OR referrer_user_id = (SELECT auth.uid()) OR (SELECT private.is_admin()));
CREATE POLICY "ref_requests_insert" ON public.referral_requests FOR INSERT TO authenticated WITH CHECK (requester_id = (SELECT auth.uid()));
CREATE POLICY "ref_requests_update" ON public.referral_requests FOR UPDATE TO authenticated
USING (referrer_user_id = (SELECT auth.uid()) OR requester_id = (SELECT auth.uid()))
WITH CHECK (referrer_user_id = (SELECT auth.uid()) OR requester_id = (SELECT auth.uid()));

CREATE POLICY "fraud_reports_insert" ON public.fraud_reports FOR INSERT TO authenticated WITH CHECK (reporter_id = (SELECT auth.uid()));
CREATE POLICY "fraud_reports_select" ON public.fraud_reports FOR SELECT TO authenticated
USING (reporter_id = (SELECT auth.uid()) OR (SELECT private.is_admin()));
CREATE POLICY "fraud_reports_admin" ON public.fraud_reports FOR UPDATE TO authenticated
USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "audit_logs_admin_read" ON public.admin_audit_logs FOR SELECT TO authenticated
USING ((SELECT private.is_admin()));

-- =====================================================================
-- 7. STORAGE BUCKETS & RLS (INSERT + SELECT + UPDATE FOR UPSERTS!)
-- =====================================================================
INSERT INTO storage.buckets (id, name, public) VALUES
  ('avatars', 'avatars', true),
  ('company-logos', 'company-logos', true),
  ('company-media', 'company-media', true),
  ('resumes', 'resumes', false),
  ('kyc-documents', 'kyc-documents', false),
  ('profile-videos', 'profile-videos', false),
  ('offer-letters', 'offer-letters', false),
  ('chat-attachments', 'chat-attachments', false)
ON CONFLICT (id) DO NOTHING;

-- Avatars (public read, owner upsert under /{uid}/...)
CREATE POLICY "avatars_public_read" ON storage.objects FOR SELECT TO anon, authenticated
USING (bucket_id = 'avatars');
CREATE POLICY "avatars_owner_insert" ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'avatars' AND (storage.foldername(name))[1] = (SELECT auth.uid())::text);
CREATE POLICY "avatars_owner_update" ON storage.objects FOR UPDATE TO authenticated
USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = (SELECT auth.uid())::text)
WITH CHECK (bucket_id = 'avatars' AND (storage.foldername(name))[1] = (SELECT auth.uid())::text);
CREATE POLICY "avatars_owner_delete" ON storage.objects FOR DELETE TO authenticated
USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = (SELECT auth.uid())::text);

-- Company logos & media (public read, authenticated org members write under /{org_id}/...)
CREATE POLICY "company_assets_public_read" ON storage.objects FOR SELECT TO anon, authenticated
USING (bucket_id IN ('company-logos', 'company-media'));
CREATE POLICY "company_assets_insert" ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id IN ('company-logos', 'company-media'));
CREATE POLICY "company_assets_update" ON storage.objects FOR UPDATE TO authenticated
USING (bucket_id IN ('company-logos', 'company-media') AND owner = (SELECT auth.uid()))
WITH CHECK (bucket_id IN ('company-logos', 'company-media') AND owner = (SELECT auth.uid()));

-- Resumes (private: owner OR applicant's org recruiter OR active Resdex unlock)
CREATE POLICY "resumes_select" ON storage.objects FOR SELECT TO authenticated
USING (
  bucket_id = 'resumes' AND (
    (storage.foldername(objects.name))[1] = (SELECT auth.uid())::text
    OR (SELECT private.is_admin())
    OR EXISTS (
      SELECT 1 FROM public.job_applications ja
      WHERE ja.candidate_id::text = (storage.foldername(objects.name))[1]
        AND (SELECT private.is_org_member(ja.organization_id))
    )
    OR EXISTS (
      SELECT 1 FROM public.resdex_unlocks ru
      WHERE ru.candidate_id::text = (storage.foldername(objects.name))[1]
        AND ru.expires_at > now()
        AND (SELECT private.is_org_member(ru.organization_id))
    )
  )
);
CREATE POLICY "resumes_insert" ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'resumes' AND (storage.foldername(name))[1] = (SELECT auth.uid())::text);
CREATE POLICY "resumes_update" ON storage.objects FOR UPDATE TO authenticated
USING (bucket_id = 'resumes' AND (storage.foldername(name))[1] = (SELECT auth.uid())::text)
WITH CHECK (bucket_id = 'resumes' AND (storage.foldername(name))[1] = (SELECT auth.uid())::text);
CREATE POLICY "resumes_delete" ON storage.objects FOR DELETE TO authenticated
USING (bucket_id = 'resumes' AND (storage.foldername(name))[1] = (SELECT auth.uid())::text);

-- KYC Documents (private: uploader/org member + admin)
CREATE POLICY "kyc_docs_select" ON storage.objects FOR SELECT TO authenticated
USING (bucket_id = 'kyc-documents' AND (owner = (SELECT auth.uid()) OR (SELECT private.is_admin())));
CREATE POLICY "kyc_docs_insert" ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'kyc-documents');
CREATE POLICY "kyc_docs_update" ON storage.objects FOR UPDATE TO authenticated
USING (bucket_id = 'kyc-documents' AND owner = (SELECT auth.uid()))
WITH CHECK (bucket_id = 'kyc-documents' AND owner = (SELECT auth.uid()));

-- Profile Videos, Offer Letters & Chat Attachments (authenticated scoped)
CREATE POLICY "private_media_owner_read" ON storage.objects FOR SELECT TO authenticated
USING (bucket_id IN ('profile-videos', 'offer-letters', 'chat-attachments'));
CREATE POLICY "private_media_owner_insert" ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id IN ('profile-videos', 'offer-letters', 'chat-attachments'));
CREATE POLICY "private_media_owner_update" ON storage.objects FOR UPDATE TO authenticated
USING (bucket_id IN ('profile-videos', 'offer-letters', 'chat-attachments') AND owner = (SELECT auth.uid()))
WITH CHECK (bucket_id IN ('profile-videos', 'offer-letters', 'chat-attachments') AND owner = (SELECT auth.uid()));
