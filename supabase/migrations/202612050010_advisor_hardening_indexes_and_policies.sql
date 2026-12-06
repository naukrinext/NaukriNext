-- 0010_advisor_hardening_indexes_and_policies.sql
-- Eliminates multiple_permissive_policies, anon SECURITY DEFINER warning on search_jobs_cursor, and unindexed FKs

-- 1. Switch public.search_jobs_cursor to SECURITY INVOKER (respects native RLS for anon & authenticated)
ALTER FUNCTION public.search_jobs_cursor(
  text, text, int, text[], numeric, boolean, int, text[], text[], text[], text[], int, boolean, text, timestamptz, bigint, int
) SECURITY INVOKER;

-- 2. Split FOR ALL write policies into explicit INSERT / UPDATE / DELETE to avoid overlapping SELECT evaluations
DO $$
BEGIN
  -- Candidate child tables
  DROP POLICY IF EXISTS "cand_exp_write" ON public.candidate_experiences;
  CREATE POLICY "cand_exp_ins" ON public.candidate_experiences FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_exp_upd" ON public.candidate_experiences FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_exp_del" ON public.candidate_experiences FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

  DROP POLICY IF EXISTS "cand_breaks_write" ON public.candidate_career_breaks;
  CREATE POLICY "cand_breaks_ins" ON public.candidate_career_breaks FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_breaks_upd" ON public.candidate_career_breaks FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_breaks_del" ON public.candidate_career_breaks FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

  DROP POLICY IF EXISTS "cand_edu_write" ON public.candidate_educations;
  CREATE POLICY "cand_edu_ins" ON public.candidate_educations FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_edu_upd" ON public.candidate_educations FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_edu_del" ON public.candidate_educations FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

  DROP POLICY IF EXISTS "cand_skills_write" ON public.candidate_skills;
  CREATE POLICY "cand_skills_ins" ON public.candidate_skills FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_skills_upd" ON public.candidate_skills FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_skills_del" ON public.candidate_skills FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

  DROP POLICY IF EXISTS "cand_it_skills_write" ON public.candidate_it_skills;
  CREATE POLICY "cand_it_skills_ins" ON public.candidate_it_skills FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_it_skills_upd" ON public.candidate_it_skills FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_it_skills_del" ON public.candidate_it_skills FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

  DROP POLICY IF EXISTS "cand_proj_write" ON public.candidate_projects;
  CREATE POLICY "cand_proj_ins" ON public.candidate_projects FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_proj_upd" ON public.candidate_projects FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_proj_del" ON public.candidate_projects FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

  DROP POLICY IF EXISTS "cand_cert_write" ON public.candidate_certifications;
  CREATE POLICY "cand_cert_ins" ON public.candidate_certifications FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_cert_upd" ON public.candidate_certifications FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "cand_cert_del" ON public.candidate_certifications FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

  -- Taxonomy, Plans, Promos, CMS, Settings, Assessments
  DROP POLICY IF EXISTS "taxonomy_admin_skills" ON public.skills_master;
  CREATE POLICY "taxonomy_admin_skills_ins" ON public.skills_master FOR INSERT TO authenticated WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "taxonomy_admin_skills_upd" ON public.skills_master FOR UPDATE TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "taxonomy_admin_skills_del" ON public.skills_master FOR DELETE TO authenticated USING ((SELECT private.is_admin()));

  DROP POLICY IF EXISTS "taxonomy_admin_locs" ON public.locations_master;
  CREATE POLICY "taxonomy_admin_locs_ins" ON public.locations_master FOR INSERT TO authenticated WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "taxonomy_admin_locs_upd" ON public.locations_master FOR UPDATE TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "taxonomy_admin_locs_del" ON public.locations_master FOR DELETE TO authenticated USING ((SELECT private.is_admin()));

  DROP POLICY IF EXISTS "taxonomy_admin_ind" ON public.industries_master;
  CREATE POLICY "taxonomy_admin_ind_ins" ON public.industries_master FOR INSERT TO authenticated WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "taxonomy_admin_ind_upd" ON public.industries_master FOR UPDATE TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "taxonomy_admin_ind_del" ON public.industries_master FOR DELETE TO authenticated USING ((SELECT private.is_admin()));

  DROP POLICY IF EXISTS "taxonomy_admin_dept" ON public.departments_master;
  CREATE POLICY "taxonomy_admin_dept_ins" ON public.departments_master FOR INSERT TO authenticated WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "taxonomy_admin_dept_upd" ON public.departments_master FOR UPDATE TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "taxonomy_admin_dept_del" ON public.departments_master FOR DELETE TO authenticated USING ((SELECT private.is_admin()));

  DROP POLICY IF EXISTS "taxonomy_admin_roles" ON public.roles_master;
  CREATE POLICY "taxonomy_admin_roles_ins" ON public.roles_master FOR INSERT TO authenticated WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "taxonomy_admin_roles_upd" ON public.roles_master FOR UPDATE TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "taxonomy_admin_roles_del" ON public.roles_master FOR DELETE TO authenticated USING ((SELECT private.is_admin()));

  DROP POLICY IF EXISTS "taxonomy_admin_inst" ON public.institutes_master;
  CREATE POLICY "taxonomy_admin_inst_ins" ON public.institutes_master FOR INSERT TO authenticated WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "taxonomy_admin_inst_upd" ON public.institutes_master FOR UPDATE TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "taxonomy_admin_inst_del" ON public.institutes_master FOR DELETE TO authenticated USING ((SELECT private.is_admin()));

  DROP POLICY IF EXISTS "plans_admin_write" ON public.subscription_plans;
  CREATE POLICY "plans_admin_ins" ON public.subscription_plans FOR INSERT TO authenticated WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "plans_admin_upd" ON public.subscription_plans FOR UPDATE TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "plans_admin_del" ON public.subscription_plans FOR DELETE TO authenticated USING ((SELECT private.is_admin()));

  DROP POLICY IF EXISTS "promo_admin_write" ON public.promo_codes;
  CREATE POLICY "promo_admin_ins" ON public.promo_codes FOR INSERT TO authenticated WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "promo_admin_upd" ON public.promo_codes FOR UPDATE TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "promo_admin_del" ON public.promo_codes FOR DELETE TO authenticated USING ((SELECT private.is_admin()));

  DROP POLICY IF EXISTS "cms_admin_write" ON public.cms_minis_banners;
  CREATE POLICY "cms_admin_ins" ON public.cms_minis_banners FOR INSERT TO authenticated WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "cms_admin_upd" ON public.cms_minis_banners FOR UPDATE TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "cms_admin_del" ON public.cms_minis_banners FOR DELETE TO authenticated USING ((SELECT private.is_admin()));

  DROP POLICY IF EXISTS "settings_admin_write" ON public.system_settings;
  CREATE POLICY "settings_admin_ins" ON public.system_settings FOR INSERT TO authenticated WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "settings_admin_upd" ON public.system_settings FOR UPDATE TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "settings_admin_del" ON public.system_settings FOR DELETE TO authenticated USING ((SELECT private.is_admin()));

  DROP POLICY IF EXISTS "assessments_admin" ON public.skill_assessments;
  CREATE POLICY "assessments_admin_ins" ON public.skill_assessments FOR INSERT TO authenticated WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "assessments_admin_upd" ON public.skill_assessments FOR UPDATE TO authenticated USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));
  CREATE POLICY "assessments_admin_del" ON public.skill_assessments FOR DELETE TO authenticated USING ((SELECT private.is_admin()));

  -- Org Members, Followers, Vendors, Screening Qs, QR Drives, Referral Profiles
  DROP POLICY IF EXISTS "org_members_manage" ON public.org_members;
  CREATE POLICY "org_members_ins" ON public.org_members FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()) OR (SELECT private.has_org_role(organization_id, ARRAY['owner'])) OR (SELECT private.is_admin()));
  CREATE POLICY "org_members_upd" ON public.org_members FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid()) OR (SELECT private.has_org_role(organization_id, ARRAY['owner'])) OR (SELECT private.is_admin())) WITH CHECK (user_id = (SELECT auth.uid()) OR (SELECT private.has_org_role(organization_id, ARRAY['owner'])) OR (SELECT private.is_admin()));
  CREATE POLICY "org_members_del" ON public.org_members FOR DELETE TO authenticated USING ((SELECT private.has_org_role(organization_id, ARRAY['owner'])) OR (SELECT private.is_admin()));

  DROP POLICY IF EXISTS "org_followers_write" ON public.org_followers;
  CREATE POLICY "org_followers_ins" ON public.org_followers FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "org_followers_del" ON public.org_followers FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

  DROP POLICY IF EXISTS "rec_followers_write" ON public.recruiter_followers;
  CREATE POLICY "rec_followers_ins" ON public.recruiter_followers FOR INSERT TO authenticated WITH CHECK (candidate_id = (SELECT auth.uid()));
  CREATE POLICY "rec_followers_del" ON public.recruiter_followers FOR DELETE TO authenticated USING (candidate_id = (SELECT auth.uid()));

  DROP POLICY IF EXISTS "vendor_links_manage" ON public.org_vendor_links;
  CREATE POLICY "vendor_links_ins" ON public.org_vendor_links FOR INSERT TO authenticated WITH CHECK ((SELECT private.has_org_role(client_org_id, ARRAY['owner', 'lead_recruiter'])) OR (SELECT private.is_admin()));
  CREATE POLICY "vendor_links_upd" ON public.org_vendor_links FOR UPDATE TO authenticated USING ((SELECT private.has_org_role(client_org_id, ARRAY['owner', 'lead_recruiter'])) OR (SELECT private.is_admin())) WITH CHECK ((SELECT private.has_org_role(client_org_id, ARRAY['owner', 'lead_recruiter'])) OR (SELECT private.is_admin()));
  CREATE POLICY "vendor_links_del" ON public.org_vendor_links FOR DELETE TO authenticated USING ((SELECT private.has_org_role(client_org_id, ARRAY['owner', 'lead_recruiter'])) OR (SELECT private.is_admin()));

  DROP POLICY IF EXISTS "screening_q_write" ON public.job_screening_questions;
  CREATE POLICY "screening_q_ins" ON public.job_screening_questions FOR INSERT TO authenticated WITH CHECK (EXISTS (SELECT 1 FROM public.jobs j WHERE j.id = job_screening_questions.job_id AND (SELECT private.has_org_role(j.organization_id, ARRAY['owner', 'lead_recruiter', 'agency_recruiter']))));
  CREATE POLICY "screening_q_upd" ON public.job_screening_questions FOR UPDATE TO authenticated USING (EXISTS (SELECT 1 FROM public.jobs j WHERE j.id = job_screening_questions.job_id AND (SELECT private.has_org_role(j.organization_id, ARRAY['owner', 'lead_recruiter', 'agency_recruiter'])))) WITH CHECK (EXISTS (SELECT 1 FROM public.jobs j WHERE j.id = job_screening_questions.job_id AND (SELECT private.has_org_role(j.organization_id, ARRAY['owner', 'lead_recruiter', 'agency_recruiter']))));
  CREATE POLICY "screening_q_del" ON public.job_screening_questions FOR DELETE TO authenticated USING (EXISTS (SELECT 1 FROM public.jobs j WHERE j.id = job_screening_questions.job_id AND (SELECT private.has_org_role(j.organization_id, ARRAY['owner', 'lead_recruiter', 'agency_recruiter']))));

  DROP POLICY IF EXISTS "qr_drives_write" ON public.qr_walkin_drives;
  CREATE POLICY "qr_drives_ins" ON public.qr_walkin_drives FOR INSERT TO authenticated WITH CHECK ((SELECT private.is_org_member(organization_id)));
  CREATE POLICY "qr_drives_upd" ON public.qr_walkin_drives FOR UPDATE TO authenticated USING ((SELECT private.is_org_member(organization_id))) WITH CHECK ((SELECT private.is_org_member(organization_id)));
  CREATE POLICY "qr_drives_del" ON public.qr_walkin_drives FOR DELETE TO authenticated USING ((SELECT private.is_org_member(organization_id)));

  DROP POLICY IF EXISTS "ref_profiles_own" ON public.referral_profiles;
  CREATE POLICY "ref_profiles_ins" ON public.referral_profiles FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "ref_profiles_upd" ON public.referral_profiles FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
  CREATE POLICY "ref_profiles_del" ON public.referral_profiles FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));
END $$;

-- 3. Add covering indexes for all foreign keys
CREATE INDEX IF NOT EXISTS fk_admin_audit_logs_actor_idx ON public.admin_audit_logs (actor_id);
CREATE INDEX IF NOT EXISTS fk_app_events_actor_idx ON public.application_events (actor_id);
CREATE INDEX IF NOT EXISTS fk_app_notes_author_idx ON public.application_internal_notes (author_id);
CREATE INDEX IF NOT EXISTS fk_app_notes_org_idx ON public.application_internal_notes (organization_id);
CREATE INDEX IF NOT EXISTS fk_attempts_app_idx ON public.assessment_attempts (application_id);
CREATE INDEX IF NOT EXISTS fk_attempts_assess_idx ON public.assessment_attempts (assessment_id);
CREATE INDEX IF NOT EXISTS fk_cand_skills_skill_idx ON public.candidate_skills (skill_id);
CREATE INDEX IF NOT EXISTS fk_reviews_author_idx ON public.company_reviews (author_id);
CREATE INDEX IF NOT EXISTS fk_reviews_reply_by_idx ON public.company_reviews (official_reply_by);
CREATE INDEX IF NOT EXISTS fk_salaries_author_idx ON public.company_salaries (author_id);
CREATE INDEX IF NOT EXISTS fk_conv_job_idx ON public.conversations (job_id);
CREATE INDEX IF NOT EXISTS fk_credit_actor_idx ON public.credit_ledger (actor_id);
CREATE INDEX IF NOT EXISTS fk_fraud_reporter_idx ON public.fraud_reports (reporter_id);
CREATE INDEX IF NOT EXISTS fk_fraud_resolved_idx ON public.fraud_reports (resolved_by);
CREATE INDEX IF NOT EXISTS fk_int_exp_author_idx ON public.interview_experiences (author_id);
CREATE INDEX IF NOT EXISTS fk_scorecards_int_idx ON public.interview_scorecards (interviewer_id);
CREATE INDEX IF NOT EXISTS fk_interviews_created_idx ON public.interviews (created_by);
CREATE INDEX IF NOT EXISTS fk_interviews_job_idx ON public.interviews (job_id);
CREATE INDEX IF NOT EXISTS fk_apps_assigned_rec_idx ON public.job_applications (assigned_recruiter_id);
CREATE INDEX IF NOT EXISTS fk_apps_resume_idx ON public.job_applications (resume_id);
CREATE INDEX IF NOT EXISTS fk_apps_vendor_idx ON public.job_applications (source_vendor_org_id);
CREATE INDEX IF NOT EXISTS fk_offers_app_idx ON public.job_offers (application_id);
CREATE INDEX IF NOT EXISTS fk_offers_created_idx ON public.job_offers (created_by);
CREATE INDEX IF NOT EXISTS fk_jobs_posted_by_idx ON public.jobs (posted_by);
CREATE INDEX IF NOT EXISTS fk_messages_sender_idx ON public.messages (sender_id);
CREATE INDEX IF NOT EXISTS fk_nvites_org_idx ON public.nvites (organization_id);
CREATE INDEX IF NOT EXISTS fk_nvites_rec_idx ON public.nvites (recruiter_id);
CREATE INDEX IF NOT EXISTS fk_org_followers_user_idx ON public.org_followers (user_id);
CREATE INDEX IF NOT EXISTS fk_kyc_reviewer_idx ON public.org_kyc_documents (reviewer_id);
CREATE INDEX IF NOT EXISTS fk_org_members_inv_idx ON public.org_members (invited_by);
CREATE INDEX IF NOT EXISTS fk_org_subs_plan_idx ON public.org_subscriptions (plan_id);
CREATE INDEX IF NOT EXISTS fk_vendor_agency_idx ON public.org_vendor_links (agency_org_id);
CREATE INDEX IF NOT EXISTS fk_orgs_created_by_idx ON public.organizations (created_by);
CREATE INDEX IF NOT EXISTS fk_orgs_industry_idx ON public.organizations (industry_id);
CREATE INDEX IF NOT EXISTS fk_pviews_org_idx ON public.profile_views (organization_id);
CREATE INDEX IF NOT EXISTS fk_pviews_rec_idx ON public.profile_views (viewer_recruiter_id);
CREATE INDEX IF NOT EXISTS fk_qr_created_idx ON public.qr_walkin_drives (created_by);
CREATE INDEX IF NOT EXISTS fk_qr_job_idx ON public.qr_walkin_drives (job_id);
CREATE INDEX IF NOT EXISTS fk_qr_org_idx ON public.qr_walkin_drives (organization_id);
CREATE INDEX IF NOT EXISTS fk_rec_followers_cand_idx ON public.recruiter_followers (candidate_id);
CREATE INDEX IF NOT EXISTS fk_ref_req_job_idx ON public.referral_requests (job_id);
CREATE INDEX IF NOT EXISTS fk_ref_req_org_idx ON public.referral_requests (organization_id);
CREATE INDEX IF NOT EXISTS fk_resdex_saved_org_idx ON public.resdex_saved_searches (organization_id);
CREATE INDEX IF NOT EXISTS fk_resdex_saved_rec_idx ON public.resdex_saved_searches (recruiter_id);
CREATE INDEX IF NOT EXISTS fk_resdex_unlocks_cand_idx ON public.resdex_unlocks (candidate_id);
CREATE INDEX IF NOT EXISTS fk_resdex_unlocks_by_idx ON public.resdex_unlocks (unlocked_by);
CREATE INDEX IF NOT EXISTS fk_saved_jobs_job_idx ON public.saved_jobs (job_id);
CREATE INDEX IF NOT EXISTS fk_assess_skill_idx ON public.skill_assessments (skill_id);
CREATE INDEX IF NOT EXISTS fk_settings_upd_idx ON public.system_settings (updated_by);
CREATE INDEX IF NOT EXISTS fk_tp_members_added_idx ON public.talent_pool_members (added_by);
CREATE INDEX IF NOT EXISTS fk_tp_members_cand_idx ON public.talent_pool_members (candidate_id);
CREATE INDEX IF NOT EXISTS fk_tp_created_idx ON public.talent_pools (created_by);
CREATE INDEX IF NOT EXISTS fk_user_roles_granted_idx ON public.user_roles (granted_by);
CREATE INDEX IF NOT EXISTS fk_walkin_cand_idx ON public.walkin_checkins (candidate_id);
