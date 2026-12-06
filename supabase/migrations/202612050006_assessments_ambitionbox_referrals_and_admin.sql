-- 0006_assessments_ambitionbox_referrals_and_admin.sql
-- Skill Assessments, AmbitionBox Company Reviews/Salaries/Interviews, Referral Exchange, Fraud Reports & Immutable Audit Logs

CREATE TABLE public.skill_assessments (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  skill_id bigint REFERENCES public.skills_master(id) ON DELETE SET NULL,
  skill_name text NOT NULL,
  title text NOT NULL,
  description text NOT NULL DEFAULT '',
  difficulty text NOT NULL DEFAULT 'intermediate' CHECK (difficulty IN ('beginner', 'intermediate', 'advanced')),
  duration_minutes int NOT NULL DEFAULT 15,
  pass_score_pct int NOT NULL DEFAULT 70,
  questions jsonb NOT NULL DEFAULT '[]'::jsonb,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX skill_assessments_active_idx ON public.skill_assessments (is_active, skill_name);

CREATE TABLE public.assessment_attempts (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  assessment_id bigint NOT NULL REFERENCES public.skill_assessments(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  application_id bigint REFERENCES public.job_applications(id) ON DELETE SET NULL,
  score_pct numeric(5,2) NOT NULL DEFAULT 0,
  percentile numeric(5,2) NOT NULL DEFAULT 50,
  passed boolean NOT NULL DEFAULT false,
  tab_switch_count int NOT NULL DEFAULT 0,
  answers jsonb NOT NULL DEFAULT '[]'::jsonb,
  started_at timestamptz NOT NULL DEFAULT now(),
  submitted_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX assessment_attempts_user_idx ON public.assessment_attempts (user_id, assessment_id, submitted_at DESC);

CREATE OR REPLACE FUNCTION private.grant_verified_skill_on_pass()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  s_id bigint;
  s_name text;
BEGIN
  IF NEW.passed THEN
    SELECT skill_id, skill_name INTO s_id, s_name
    FROM public.skill_assessments
    WHERE id = NEW.assessment_id;

    IF s_name IS NOT NULL THEN
      INSERT INTO public.candidate_skills (user_id, skill_id, skill_name, proficiency, is_verified_badge, verified_percentile)
      VALUES (NEW.user_id, s_id, s_name, 'expert', true, NEW.percentile)
      ON CONFLICT (user_id, skill_name) DO UPDATE
        SET is_verified_badge = true,
            verified_percentile = GREATEST(COALESCE(public.candidate_skills.verified_percentile, 0), NEW.percentile);
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_grant_verified_skill
  AFTER INSERT ON public.assessment_attempts
  FOR EACH ROW EXECUTE FUNCTION private.grant_verified_skill_on_pass();

CREATE TABLE public.company_reviews (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  author_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  role_title text NOT NULL DEFAULT '',
  employment_status text NOT NULL DEFAULT 'current' CHECK (employment_status IN ('current', 'former')),
  overall_rating numeric(2,1) NOT NULL CHECK (overall_rating BETWEEN 1 AND 5),
  wlb_rating numeric(2,1) NOT NULL DEFAULT 4.0 CHECK (wlb_rating BETWEEN 1 AND 5),
  salary_rating numeric(2,1) NOT NULL DEFAULT 4.0 CHECK (salary_rating BETWEEN 1 AND 5),
  security_rating numeric(2,1) NOT NULL DEFAULT 4.0 CHECK (security_rating BETWEEN 1 AND 5),
  growth_rating numeric(2,1) NOT NULL DEFAULT 4.0 CHECK (growth_rating BETWEEN 1 AND 5),
  culture_rating numeric(2,1) NOT NULL DEFAULT 4.0 CHECK (culture_rating BETWEEN 1 AND 5),
  pros text NOT NULL,
  cons text NOT NULL,
  official_reply text,
  official_reply_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  official_replied_at timestamptz,
  moderation_status text NOT NULL DEFAULT 'approved' CHECK (moderation_status IN ('pending', 'approved', 'rejected')),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX company_reviews_org_idx ON public.company_reviews (organization_id, moderation_status, created_at DESC);

CREATE OR REPLACE FUNCTION private.sync_org_rating()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  oid bigint;
BEGIN
  oid := COALESCE(NEW.organization_id, OLD.organization_id);
  UPDATE public.organizations
  SET avg_rating = COALESCE((
        SELECT round(avg(overall_rating)::numeric, 2)
        FROM public.company_reviews
        WHERE organization_id = oid AND moderation_status = 'approved'
      ), 0.0),
      reviews_count = (
        SELECT count(*)
        FROM public.company_reviews
        WHERE organization_id = oid AND moderation_status = 'approved'
      )
  WHERE id = oid;
  RETURN NULL;
END;
$$;

CREATE TRIGGER trg_company_reviews_rating
  AFTER INSERT OR UPDATE OF overall_rating, moderation_status OR DELETE ON public.company_reviews
  FOR EACH ROW EXECUTE FUNCTION private.sync_org_rating();

CREATE TABLE public.company_salaries (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  author_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  role_title text NOT NULL,
  city text NOT NULL DEFAULT 'Bengaluru',
  experience_years numeric(4,1) NOT NULL DEFAULT 2.0,
  fixed_ctc numeric(12,2) NOT NULL,
  variable_ctc numeric(12,2) NOT NULL DEFAULT 0,
  total_ctc numeric(12,2) NOT NULL,
  currency text NOT NULL DEFAULT 'INR',
  moderation_status text NOT NULL DEFAULT 'approved' CHECK (moderation_status IN ('pending', 'approved', 'rejected')),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX company_salaries_org_idx ON public.company_salaries (organization_id, moderation_status, role_title);

CREATE TABLE public.interview_experiences (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  author_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  role_title text NOT NULL,
  difficulty text NOT NULL DEFAULT 'medium' CHECK (difficulty IN ('easy', 'medium', 'hard')),
  outcome text NOT NULL DEFAULT 'selected' CHECK (outcome IN ('selected', 'rejected', 'awaiting')),
  rounds_count int NOT NULL DEFAULT 3,
  process_summary text NOT NULL,
  questions_asked text[] NOT NULL DEFAULT ARRAY[]::text[],
  tips text NOT NULL DEFAULT '',
  official_reply text,
  moderation_status text NOT NULL DEFAULT 'approved' CHECK (moderation_status IN ('pending', 'approved', 'rejected')),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX interview_experiences_org_idx ON public.interview_experiences (organization_id, moderation_status, created_at DESC);

CREATE TABLE public.referral_profiles (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL UNIQUE REFERENCES public.profiles(id) ON DELETE CASCADE,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  designation text NOT NULL,
  departments text[] NOT NULL DEFAULT ARRAY[]::text[],
  max_referrals_month int NOT NULL DEFAULT 5,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX referral_profiles_org_idx ON public.referral_profiles (organization_id, is_active);

CREATE TABLE public.referral_requests (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  job_id bigint REFERENCES public.jobs(id) ON DELETE SET NULL,
  requester_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  referrer_user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  pitch_note text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'referred', 'declined')),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX referral_requests_req_idx ON public.referral_requests (requester_id, created_at DESC);
CREATE INDEX referral_requests_ref_idx ON public.referral_requests (referrer_user_id, status);

CREATE TABLE public.fraud_reports (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  reporter_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  target_type text NOT NULL CHECK (target_type IN ('job', 'organization', 'user', 'message', 'review')),
  target_id text NOT NULL,
  reason text NOT NULL,
  details text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'investigating', 'resolved', 'dismissed')),
  resolution_note text,
  resolved_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz
);
CREATE INDEX fraud_reports_status_idx ON public.fraud_reports (status, created_at DESC);

CREATE TABLE public.admin_audit_logs (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  actor_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  actor_role text NOT NULL DEFAULT 'admin',
  action text NOT NULL,
  entity_type text NOT NULL,
  entity_id text NOT NULL,
  reason text NOT NULL DEFAULT '',
  diff_before jsonb NOT NULL DEFAULT '{}'::jsonb,
  diff_after jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX admin_audit_logs_created_idx ON public.admin_audit_logs (created_at DESC, id DESC);
CREATE INDEX admin_audit_logs_entity_idx ON public.admin_audit_logs (entity_type, entity_id);

REVOKE ALL ON FUNCTION private.grant_verified_skill_on_pass() FROM PUBLIC;
REVOKE ALL ON FUNCTION private.sync_org_rating() FROM PUBLIC;
