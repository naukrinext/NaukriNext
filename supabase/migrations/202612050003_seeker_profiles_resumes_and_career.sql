-- 0003_seeker_profiles_resumes_and_career.sql
-- Complete Seeker & Campus profile tables, FastForward credits, Career Breaks, Resumes, Offer Vault, Privacy Blocklist

CREATE TABLE public.candidate_profiles (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  work_status text NOT NULL DEFAULT 'experienced' CHECK (work_status IN ('experienced', 'fresher')),
  headline text NOT NULL DEFAULT '',
  summary text NOT NULL DEFAULT '',
  current_designation text NOT NULL DEFAULT '',
  current_company text NOT NULL DEFAULT '',
  total_experience_months int NOT NULL DEFAULT 0 CHECK (total_experience_months >= 0),
  current_ctc_amount numeric(12,2) NOT NULL DEFAULT 0,
  expected_ctc_amount numeric(12,2) NOT NULL DEFAULT 0,
  ctc_currency text NOT NULL DEFAULT 'INR',
  notice_period_days int NOT NULL DEFAULT 30 CHECK (notice_period_days >= 0),
  is_serving_notice boolean NOT NULL DEFAULT false,
  last_working_day date,
  notice_buyout_negotiable boolean NOT NULL DEFAULT false,
  current_city_name text NOT NULL DEFAULT '',
  preferred_city_names text[] NOT NULL DEFAULT ARRAY[]::text[],
  preferred_work_modes text[] NOT NULL DEFAULT ARRAY['wfo', 'hybrid', 'wfh']::text[],
  open_to_relocate boolean NOT NULL DEFAULT true,
  job_search_status text NOT NULL DEFAULT 'active' CHECK (job_search_status IN ('active', 'passive', 'not_looking')),
  visibility_mode text NOT NULL DEFAULT 'public' CHECK (visibility_mode IN ('public', 'hide_blocked', 'stealth')),
  mask_contact_details boolean NOT NULL DEFAULT true,
  is_spotlight_active boolean NOT NULL DEFAULT false,
  spotlight_expires_at timestamptz,
  priority_credits int NOT NULL DEFAULT 3,
  recruiter_connect_credits int NOT NULL DEFAULT 2,
  video_intro_path text,
  completeness_score smallint NOT NULL DEFAULT 10 CHECK (completeness_score BETWEEN 0 AND 100),
  career_prefs jsonb NOT NULL DEFAULT '{}'::jsonb,
  personal_details jsonb NOT NULL DEFAULT '{}'::jsonb,
  campus_details jsonb NOT NULL DEFAULT '{}'::jsonb,
  skills_flat text NOT NULL DEFAULT '',
  search_vector tsvector,
  profile_embedding extensions.vector(384),
  profile_refreshed_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX candidate_profiles_search_gin_idx ON public.candidate_profiles USING gin (search_vector);
CREATE INDEX candidate_profiles_refreshed_idx ON public.candidate_profiles (profile_refreshed_at DESC, user_id);
CREATE INDEX candidate_profiles_exp_ctc_idx ON public.candidate_profiles (total_experience_months, current_ctc_amount, notice_period_days);
CREATE INDEX candidate_profiles_visibility_idx ON public.candidate_profiles (visibility_mode, job_search_status);

CREATE TRIGGER trg_candidate_profiles_updated_at
  BEFORE UPDATE ON public.candidate_profiles
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE public.candidate_resumes (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  title text NOT NULL DEFAULT 'Primary Resume',
  storage_path text NOT NULL,
  file_name text NOT NULL,
  file_size_bytes int NOT NULL DEFAULT 0,
  mime_type text NOT NULL DEFAULT 'application/pdf',
  parsed_text text NOT NULL DEFAULT '',
  parsed_json jsonb NOT NULL DEFAULT '{}'::jsonb,
  ats_score_cache jsonb NOT NULL DEFAULT '{}'::jsonb,
  is_default boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX candidate_resumes_user_idx ON public.candidate_resumes (user_id, is_default DESC);

CREATE TABLE public.candidate_experiences (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  company_name text NOT NULL,
  designation text NOT NULL,
  employment_type text NOT NULL DEFAULT 'full_time' CHECK (employment_type IN ('full_time', 'part_time', 'contract', 'internship', 'freelance')),
  is_current boolean NOT NULL DEFAULT false,
  start_date date NOT NULL,
  end_date date,
  notice_period_days int,
  description text NOT NULL DEFAULT '',
  skills_used text[] NOT NULL DEFAULT ARRAY[]::text[],
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX candidate_experiences_user_idx ON public.candidate_experiences (user_id, is_current DESC, start_date DESC);

CREATE TABLE public.candidate_career_breaks (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  reason text NOT NULL CHECK (reason IN ('parenting_family', 'education_upskilling', 'medical_health', 'layoff_restructuring', 'entrepreneurship', 'competitive_exams', 'sabbatical_travel')),
  start_date date NOT NULL,
  end_date date,
  is_ongoing boolean NOT NULL DEFAULT false,
  description text NOT NULL DEFAULT '',
  is_returner_eligible boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX candidate_career_breaks_user_idx ON public.candidate_career_breaks (user_id);

CREATE TABLE public.candidate_educations (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  level text NOT NULL CHECK (level IN ('10th', '12th', 'diploma', 'graduation', 'post_graduation', 'doctorate')),
  degree_name text NOT NULL,
  specialization text NOT NULL DEFAULT '',
  institute_name text NOT NULL,
  is_tier1_institute boolean NOT NULL DEFAULT false,
  course_type text NOT NULL DEFAULT 'full_time' CHECK (course_type IN ('full_time', 'part_time', 'distance')),
  passing_year int,
  grade_type text NOT NULL DEFAULT 'cgpa' CHECK (grade_type IN ('cgpa', 'percentage', 'pass')),
  grade_value text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX candidate_educations_user_idx ON public.candidate_educations (user_id, passing_year DESC);

CREATE TABLE public.candidate_skills (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  skill_id bigint REFERENCES public.skills_master(id) ON DELETE SET NULL,
  skill_name text NOT NULL,
  proficiency text NOT NULL DEFAULT 'intermediate' CHECK (proficiency IN ('beginner', 'intermediate', 'expert')),
  experience_months int NOT NULL DEFAULT 12,
  last_used_year int,
  is_verified_badge boolean NOT NULL DEFAULT false,
  verified_percentile numeric(5,2),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, skill_name)
);
CREATE INDEX candidate_skills_user_idx ON public.candidate_skills (user_id);
CREATE INDEX candidate_skills_name_idx ON public.candidate_skills (lower(skill_name));

CREATE TABLE public.candidate_it_skills (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  skill_name text NOT NULL,
  version text NOT NULL DEFAULT '',
  last_used_year int,
  experience_months int NOT NULL DEFAULT 12,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX candidate_it_skills_user_idx ON public.candidate_it_skills (user_id);

CREATE TABLE public.candidate_projects (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  title text NOT NULL,
  role_name text NOT NULL DEFAULT '',
  client_name text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'finished' CHECK (status IN ('in_progress', 'finished')),
  start_date date,
  end_date date,
  description text NOT NULL DEFAULT '',
  tech_stack text[] NOT NULL DEFAULT ARRAY[]::text[],
  project_url text,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX candidate_projects_user_idx ON public.candidate_projects (user_id);

CREATE TABLE public.candidate_certifications (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  kind text NOT NULL DEFAULT 'certification' CHECK (kind IN ('certification', 'award', 'patent', 'publication', 'online_profile')),
  title text NOT NULL,
  issuer text NOT NULL DEFAULT '',
  credential_id text,
  url text,
  issued_at date,
  expires_at date,
  description text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX candidate_certifications_user_idx ON public.candidate_certifications (user_id);

CREATE TABLE public.blocked_companies (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  candidate_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  organization_id bigint,
  blocked_term text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (candidate_id, blocked_term)
);
CREATE INDEX blocked_companies_candidate_idx ON public.blocked_companies (candidate_id);

CREATE TABLE public.saved_search_alerts (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  candidate_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  name text NOT NULL,
  query_text text NOT NULL DEFAULT '',
  filter_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  frequency text NOT NULL DEFAULT 'daily' CHECK (frequency IN ('instant', 'daily', 'weekly', 'paused')),
  last_sent_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX saved_search_alerts_cand_idx ON public.saved_search_alerts (candidate_id);

CREATE TABLE public.offer_vault_items (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  candidate_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  company_name text NOT NULL,
  role_title text NOT NULL,
  location text NOT NULL DEFAULT '',
  fixed_ctc numeric(12,2) NOT NULL DEFAULT 0,
  variable_ctc numeric(12,2) NOT NULL DEFAULT 0,
  joining_bonus numeric(12,2) NOT NULL DEFAULT 0,
  esop_value numeric(12,2) NOT NULL DEFAULT 0,
  tax_regime text NOT NULL DEFAULT 'new' CHECK (tax_regime IN ('new', 'old')),
  joining_date date,
  status text NOT NULL DEFAULT 'evaluating' CHECK (status IN ('evaluating', 'accepted', 'declined')),
  offer_pdf_path text,
  notes text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX offer_vault_cand_idx ON public.offer_vault_items (candidate_id);

-- Auto-ensure candidate_profiles exists for seekers
CREATE OR REPLACE FUNCTION private.ensure_candidate_profile_on_role()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NEW.role = 'seeker' THEN
    INSERT INTO public.candidate_profiles (user_id)
    VALUES (NEW.user_id)
    ON CONFLICT (user_id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_ensure_candidate_profile
  AFTER INSERT ON public.user_roles
  FOR EACH ROW EXECUTE FUNCTION private.ensure_candidate_profile_on_role();

-- Maintain candidate search_vector & completeness_score automatically
CREATE OR REPLACE FUNCTION private.recompute_candidate_metrics(target_uid uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  p_rec record;
  cp_rec record;
  skills_str text := '';
  resumes_cnt int := 0;
  skills_cnt int := 0;
  exp_cnt int := 0;
  edu_cnt int := 0;
  proj_cnt int := 0;
  cert_cnt int := 0;
  it_cnt int := 0;
  resume_text_agg text := '';
  score int := 0;
BEGIN
  SELECT * INTO cp_rec FROM public.candidate_profiles WHERE user_id = target_uid;
  IF NOT FOUND THEN RETURN; END IF;

  SELECT * INTO p_rec FROM public.profiles WHERE id = target_uid;

  SELECT COALESCE(string_agg(skill_name, ' '), ''), count(*)
    INTO skills_str, skills_cnt
  FROM public.candidate_skills WHERE user_id = target_uid;

  SELECT count(*), COALESCE(string_agg(left(parsed_text, 4000), ' '), '')
    INTO resumes_cnt, resume_text_agg
  FROM public.candidate_resumes WHERE user_id = target_uid;

  SELECT count(*) INTO exp_cnt FROM public.candidate_experiences WHERE user_id = target_uid;
  SELECT count(*) INTO edu_cnt FROM public.candidate_educations WHERE user_id = target_uid;
  SELECT count(*) INTO proj_cnt FROM public.candidate_projects WHERE user_id = target_uid;
  SELECT count(*) INTO cert_cnt FROM public.candidate_certifications WHERE user_id = target_uid;
  SELECT count(*) INTO it_cnt FROM public.candidate_it_skills WHERE user_id = target_uid;

  IF p_rec.email_verified THEN score := score + 5; END IF;
  IF p_rec.phone_verified THEN score := score + 5; END IF;
  IF NULLIF(trim(p_rec.avatar_url), '') IS NOT NULL THEN score := score + 6; END IF;
  IF resumes_cnt > 0 THEN score := score + 15; END IF;
  IF length(trim(cp_rec.headline)) >= 8 THEN score := score + 8; END IF;
  IF length(trim(cp_rec.summary)) >= 20 THEN score := score + 7; END IF;
  IF skills_cnt >= 5 THEN score := score + 12; ELSIF skills_cnt >= 1 THEN score := score + 6; END IF;
  IF exp_cnt > 0 OR cp_rec.work_status = 'fresher' THEN score := score + 14; END IF;
  IF edu_cnt > 0 THEN score := score + 10; END IF;
  IF proj_cnt > 0 OR cert_cnt > 0 THEN score := score + 8; END IF;
  IF it_cnt > 0 THEN score := score + 5; END IF;
  IF COALESCE(array_length(cp_rec.preferred_city_names, 1), 0) > 0 THEN score := score + 5; END IF;

  score := LEAST(100, GREATEST(10, score));

  UPDATE public.candidate_profiles
  SET
    skills_flat = skills_str,
    completeness_score = score,
    search_vector = to_tsvector(
      'english',
      COALESCE(p_rec.full_name, '') || ' ' ||
      COALESCE(cp_rec.headline, '') || ' ' ||
      COALESCE(cp_rec.summary, '') || ' ' ||
      COALESCE(cp_rec.current_designation, '') || ' ' ||
      COALESCE(cp_rec.current_company, '') || ' ' ||
      COALESCE(cp_rec.current_city_name, '') || ' ' ||
      COALESCE(skills_str, '') || ' ' ||
      COALESCE(resume_text_agg, '')
    )
  WHERE user_id = target_uid;
END;
$$;

CREATE OR REPLACE FUNCTION private.trg_recompute_candidate()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid;
BEGIN
  IF pg_trigger_depth() > 1 THEN
    RETURN NULL;
  END IF;
  uid := COALESCE(NEW.user_id, OLD.user_id);
  PERFORM private.recompute_candidate_metrics(uid);
  RETURN NULL;
END;
$$;

CREATE TRIGGER trg_cp_recompute
  AFTER INSERT OR UPDATE OF headline, summary, current_designation, current_company, current_city_name, preferred_city_names, work_status ON public.candidate_profiles
  FOR EACH ROW EXECUTE FUNCTION private.trg_recompute_candidate();

CREATE TRIGGER trg_resumes_recompute
  AFTER INSERT OR UPDATE OR DELETE ON public.candidate_resumes
  FOR EACH ROW EXECUTE FUNCTION private.trg_recompute_candidate();

CREATE TRIGGER trg_exp_recompute
  AFTER INSERT OR UPDATE OR DELETE ON public.candidate_experiences
  FOR EACH ROW EXECUTE FUNCTION private.trg_recompute_candidate();

CREATE TRIGGER trg_edu_recompute
  AFTER INSERT OR UPDATE OR DELETE ON public.candidate_educations
  FOR EACH ROW EXECUTE FUNCTION private.trg_recompute_candidate();

CREATE TRIGGER trg_skills_recompute
  AFTER INSERT OR UPDATE OR DELETE ON public.candidate_skills
  FOR EACH ROW EXECUTE FUNCTION private.trg_recompute_candidate();

CREATE TRIGGER trg_proj_recompute
  AFTER INSERT OR UPDATE OR DELETE ON public.candidate_projects
  FOR EACH ROW EXECUTE FUNCTION private.trg_recompute_candidate();

CREATE TRIGGER trg_cert_recompute
  AFTER INSERT OR UPDATE OR DELETE ON public.candidate_certifications
  FOR EACH ROW EXECUTE FUNCTION private.trg_recompute_candidate();

CREATE TRIGGER trg_it_skills_recompute
  AFTER INSERT OR UPDATE OR DELETE ON public.candidate_it_skills
  FOR EACH ROW EXECUTE FUNCTION private.trg_recompute_candidate();

REVOKE ALL ON FUNCTION private.ensure_candidate_profile_on_role() FROM PUBLIC;
REVOKE ALL ON FUNCTION private.recompute_candidate_metrics(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION private.trg_recompute_candidate() FROM PUBLIC;
