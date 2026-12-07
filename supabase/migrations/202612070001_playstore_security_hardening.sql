-- =============================================================================
-- Migration: 202612070001_playstore_security_hardening
-- Purpose:
--   1. Fix org_members privilege escalation (prevent arbitrary self-join / role escalation).
--   2. Protect sensitive columns on candidate_profiles, organizations, job_applications,
--      job_offers, company_reviews, and interview_experiences via SECURITY DEFINER triggers.
--   3. Tighten profiles_select_authorized so public feed/vCard listings never expose
--      recruiter email/phone PII to strangers.
--   4. Add user_fcm_tokens table with strict owner-only RLS for Firebase FCM push tokens.
-- =============================================================================

-- 1. Lock down org_members INSERT/UPDATE against self-enrollment & role escalation
DROP POLICY IF EXISTS "org_members_ins" ON public.org_members;
CREATE POLICY "org_members_ins" ON public.org_members
FOR INSERT TO authenticated
WITH CHECK (
  (SELECT private.has_org_role(organization_id, ARRAY['owner']))
  OR (SELECT private.is_admin())
);

CREATE OR REPLACE FUNCTION private.protect_org_member_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon')
     AND NOT (SELECT private.is_admin())
     AND NOT (SELECT private.has_org_role(OLD.organization_id, ARRAY['owner'])) THEN
    IF NEW.organization_id IS DISTINCT FROM OLD.organization_id
       OR NEW.user_id IS DISTINCT FROM OLD.user_id
       OR NEW.org_role IS DISTINCT FROM OLD.org_role
       OR NEW.status IS DISTINCT FROM OLD.status
       OR NEW.closed_roles_count IS DISTINCT FROM OLD.closed_roles_count
       OR NEW.followers_count IS DISTINCT FROM OLD.followers_count THEN
      RAISE EXCEPTION 'Forbidden: only organization owners or admins may change membership role or status'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_org_member_columns ON public.org_members;
CREATE TRIGGER trg_protect_org_member_columns
  BEFORE UPDATE ON public.org_members
  FOR EACH ROW EXECUTE FUNCTION private.protect_org_member_columns();

REVOKE ALL ON FUNCTION private.protect_org_member_columns() FROM PUBLIC;

-- 2. Protect candidate_profiles credits, spotlight & completeness score from REST tampering
CREATE OR REPLACE FUNCTION private.protect_candidate_profile_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') AND NOT (SELECT private.is_admin()) THEN
    IF TG_OP = 'INSERT' THEN
      NEW.priority_credits := 3;
      NEW.recruiter_connect_credits := 2;
      NEW.is_spotlight_active := false;
      NEW.spotlight_expires_at := NULL;
    ELSIF TG_OP = 'UPDATE' THEN
      IF NEW.priority_credits IS DISTINCT FROM OLD.priority_credits
         OR NEW.recruiter_connect_credits IS DISTINCT FROM OLD.recruiter_connect_credits
         OR NEW.is_spotlight_active IS DISTINCT FROM OLD.is_spotlight_active
         OR NEW.spotlight_expires_at IS DISTINCT FROM OLD.spotlight_expires_at THEN
        RAISE EXCEPTION 'Forbidden: protected candidate credits or spotlight attributes cannot be modified directly'
          USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_candidate_profile_columns ON public.candidate_profiles;
CREATE TRIGGER trg_protect_candidate_profile_columns
  BEFORE INSERT OR UPDATE ON public.candidate_profiles
  FOR EACH ROW EXECUTE FUNCTION private.protect_candidate_profile_columns();

REVOKE ALL ON FUNCTION private.protect_candidate_profile_columns() FROM PUBLIC;

-- 3. Protect organizations KYC verification & aggregate ratings from non-admin tampering
CREATE OR REPLACE FUNCTION private.protect_organization_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') AND NOT (SELECT private.is_admin()) THEN
    IF NEW.kyc_status IS DISTINCT FROM OLD.kyc_status
       OR NEW.kyc_rejection_reason IS DISTINCT FROM OLD.kyc_rejection_reason
       OR NEW.verified_at IS DISTINCT FROM OLD.verified_at
       OR NEW.avg_rating IS DISTINCT FROM OLD.avg_rating
       OR NEW.reviews_count IS DISTINCT FROM OLD.reviews_count
       OR NEW.followers_count IS DISTINCT FROM OLD.followers_count
       OR NEW.created_by IS DISTINCT FROM OLD.created_by THEN
      RAISE EXCEPTION 'Forbidden: KYC status and verified aggregate metrics are admin/system managed'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_organization_columns ON public.organizations;
CREATE TRIGGER trg_protect_organization_columns
  BEFORE UPDATE ON public.organizations
  FOR EACH ROW EXECUTE FUNCTION private.protect_organization_columns();

REVOKE ALL ON FUNCTION private.protect_organization_columns() FROM PUBLIC;

-- 4. Protect job_applications stage/score/rating against candidate tampering
CREATE OR REPLACE FUNCTION private.protect_job_application_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') AND NOT (SELECT private.is_admin()) THEN
    IF TG_OP = 'INSERT' THEN
      NEW.stage := 'applied';
      NEW.is_priority_applicant := false;
      NEW.recruiter_rating := NULL;
      NEW.assigned_recruiter_id := NULL;
    ELSIF TG_OP = 'UPDATE' AND NOT (SELECT private.is_org_member(OLD.organization_id)) THEN
      IF NEW.organization_id IS DISTINCT FROM OLD.organization_id
         OR NEW.job_id IS DISTINCT FROM OLD.job_id
         OR NEW.candidate_id IS DISTINCT FROM OLD.candidate_id
         OR NEW.match_score IS DISTINCT FROM OLD.match_score
         OR NEW.match_breakdown IS DISTINCT FROM OLD.match_breakdown
         OR NEW.knockout_passed IS DISTINCT FROM OLD.knockout_passed
         OR NEW.is_priority_applicant IS DISTINCT FROM OLD.is_priority_applicant
         OR NEW.recruiter_rating IS DISTINCT FROM OLD.recruiter_rating
         OR NEW.assigned_recruiter_id IS DISTINCT FROM OLD.assigned_recruiter_id
         OR NEW.rejection_feedback_code IS DISTINCT FROM OLD.rejection_feedback_code
         OR NEW.rejection_feedback_note IS DISTINCT FROM OLD.rejection_feedback_note
         OR (NEW.stage IS DISTINCT FROM OLD.stage AND NEW.stage <> 'withdrawn') THEN
        RAISE EXCEPTION 'Forbidden: candidates may only withdraw an application or edit their cover note'
          USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_job_application_columns ON public.job_applications;
CREATE TRIGGER trg_protect_job_application_columns
  BEFORE INSERT OR UPDATE ON public.job_applications
  FOR EACH ROW EXECUTE FUNCTION private.protect_job_application_columns();

REVOKE ALL ON FUNCTION private.protect_job_application_columns() FROM PUBLIC;

-- 5. Protect job_offers compensation & terms against candidate tampering
CREATE OR REPLACE FUNCTION private.protect_job_offer_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon')
     AND NOT (SELECT private.is_admin())
     AND NOT (SELECT private.is_org_member(OLD.organization_id)) THEN
    IF NEW.application_id IS DISTINCT FROM OLD.application_id
       OR NEW.organization_id IS DISTINCT FROM OLD.organization_id
       OR NEW.candidate_id IS DISTINCT FROM OLD.candidate_id
       OR NEW.role_title IS DISTINCT FROM OLD.role_title
       OR NEW.fixed_ctc IS DISTINCT FROM OLD.fixed_ctc
       OR NEW.variable_ctc IS DISTINCT FROM OLD.variable_ctc
       OR NEW.joining_bonus IS DISTINCT FROM OLD.joining_bonus
       OR NEW.esop_value IS DISTINCT FROM OLD.esop_value
       OR NEW.currency IS DISTINCT FROM OLD.currency
       OR NEW.joining_date IS DISTINCT FROM OLD.joining_date
       OR NEW.expiry_date IS DISTINCT FROM OLD.expiry_date
       OR NEW.offer_pdf_path IS DISTINCT FROM OLD.offer_pdf_path
       OR (
         NEW.status IS DISTINCT FROM OLD.status
         AND (OLD.status <> 'released' OR NEW.status NOT IN ('accepted', 'declined', 'revision_requested'))
       ) THEN
      RAISE EXCEPTION 'Forbidden: candidates may only accept, decline, or request revision on released offers'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_job_offer_columns ON public.job_offers;
CREATE TRIGGER trg_protect_job_offer_columns
  BEFORE UPDATE ON public.job_offers
  FOR EACH ROW EXECUTE FUNCTION private.protect_job_offer_columns();

REVOKE ALL ON FUNCTION private.protect_job_offer_columns() FROM PUBLIC;

-- 6. Protect company_reviews & interview_experiences from org rewriting ratings/moderation
CREATE OR REPLACE FUNCTION private.protect_ugc_review_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') AND NOT (SELECT private.is_admin()) THEN
    IF NEW.moderation_status IS DISTINCT FROM OLD.moderation_status
       OR NEW.organization_id IS DISTINCT FROM OLD.organization_id
       OR NEW.author_id IS DISTINCT FROM OLD.author_id
       OR NEW.role_title IS DISTINCT FROM OLD.role_title THEN
      RAISE EXCEPTION 'Forbidden: moderation status and core review fields cannot be modified'
        USING ERRCODE = '42501';
    END IF;
    IF TG_TABLE_NAME = 'company_reviews' THEN
      IF NEW.overall_rating IS DISTINCT FROM OLD.overall_rating
         OR NEW.pros IS DISTINCT FROM OLD.pros
         OR NEW.cons IS DISTINCT FROM OLD.cons THEN
        RAISE EXCEPTION 'Forbidden: employers may only post an official reply'
          USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_company_reviews_columns ON public.company_reviews;
CREATE TRIGGER trg_protect_company_reviews_columns
  BEFORE UPDATE ON public.company_reviews
  FOR EACH ROW EXECUTE FUNCTION private.protect_ugc_review_columns();

DROP TRIGGER IF EXISTS trg_protect_interview_exp_columns ON public.interview_experiences;
CREATE TRIGGER trg_protect_interview_exp_columns
  BEFORE UPDATE ON public.interview_experiences
  FOR EACH ROW EXECUTE FUNCTION private.protect_ugc_review_columns();

REVOKE ALL ON FUNCTION private.protect_ugc_review_columns() FROM PUBLIC;

-- 7. Tighten profiles_select_authorized (remove stranger PII access via public recruiters/feed_posts)
DROP POLICY IF EXISTS "profiles_select_authorized" ON public.profiles;
CREATE POLICY "profiles_select_authorized" ON public.profiles
FOR SELECT TO authenticated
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
  OR EXISTS (
    SELECT 1 FROM public.org_members om
    WHERE om.user_id = profiles.id AND (SELECT private.is_org_member(om.organization_id))
  )
  OR EXISTS (
    SELECT 1 FROM public.walkin_checkins wc
    JOIN public.qr_walkin_drives d ON d.id = wc.drive_id
    WHERE wc.candidate_id = profiles.id AND (SELECT private.is_org_member(d.organization_id))
  )
);

-- 8. Firebase Cloud Messaging (FCM) Device Tokens table with strict owner-only RLS
CREATE TABLE IF NOT EXISTS public.user_fcm_tokens (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  token text NOT NULL,
  platform text NOT NULL DEFAULT 'android' CHECK (platform IN ('android', 'ios', 'web')),
  device_label text NOT NULL DEFAULT '',
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, token)
);

CREATE INDEX IF NOT EXISTS user_fcm_tokens_user_idx ON public.user_fcm_tokens (user_id);

ALTER TABLE public.user_fcm_tokens ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.user_fcm_tokens FROM PUBLIC;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.user_fcm_tokens TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.user_fcm_tokens_id_seq TO authenticated;
GRANT ALL ON public.user_fcm_tokens TO service_role;

DROP POLICY IF EXISTS "fcm_tokens_own_select" ON public.user_fcm_tokens;
CREATE POLICY "fcm_tokens_own_select" ON public.user_fcm_tokens
FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "fcm_tokens_own_insert" ON public.user_fcm_tokens;
CREATE POLICY "fcm_tokens_own_insert" ON public.user_fcm_tokens
FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "fcm_tokens_own_update" ON public.user_fcm_tokens;
CREATE POLICY "fcm_tokens_own_update" ON public.user_fcm_tokens
FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "fcm_tokens_own_delete" ON public.user_fcm_tokens;
CREATE POLICY "fcm_tokens_own_delete" ON public.user_fcm_tokens
FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));
