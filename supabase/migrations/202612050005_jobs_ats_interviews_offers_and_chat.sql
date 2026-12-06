-- 0005_jobs_ats_interviews_offers_and_chat.sql
-- Jobs, Screening Questions, Applications, ATS Events/Notes, NVites, Interviews, Offers, QR Walk-Ins & Realtime Chat

CREATE TABLE public.jobs (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  slug text NOT NULL UNIQUE,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  client_org_name text,
  posted_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  title text NOT NULL,
  department_name text NOT NULL DEFAULT 'Engineering',
  industry_name text NOT NULL DEFAULT 'IT Services & Consulting',
  role_category text NOT NULL DEFAULT 'Software Development',
  job_type text NOT NULL DEFAULT 'standard' CHECK (job_type IN ('standard', 'hot_vacancy', 'walk_in', 'internship', 'confidential')),
  employment_type text NOT NULL DEFAULT 'full_time' CHECK (employment_type IN ('full_time', 'part_time', 'contract', 'internship')),
  work_mode text NOT NULL DEFAULT 'hybrid' CHECK (work_mode IN ('wfo', 'hybrid', 'wfh')),
  exp_min_months int NOT NULL DEFAULT 0 CHECK (exp_min_months >= 0),
  exp_max_months int NOT NULL DEFAULT 60 CHECK (exp_max_months >= exp_min_months),
  salary_min numeric(12,2) NOT NULL DEFAULT 0,
  salary_max numeric(12,2) NOT NULL DEFAULT 0,
  salary_currency text NOT NULL DEFAULT 'INR',
  hide_salary boolean NOT NULL DEFAULT false,
  openings_count int NOT NULL DEFAULT 1,
  city_names text[] NOT NULL DEFAULT ARRAY[]::text[],
  must_have_skills text[] NOT NULL DEFAULT ARRAY[]::text[],
  good_to_have_skills text[] NOT NULL DEFAULT ARRAY[]::text[],
  education_reqs jsonb NOT NULL DEFAULT '[]'::jsonb,
  description_md text NOT NULL DEFAULT '',
  responsibilities_md text NOT NULL DEFAULT '',
  perks text[] NOT NULL DEFAULT ARRAY[]::text[],
  diversity_tags text[] NOT NULL DEFAULT ARRAY[]::text[],
  notice_period_max_days int NOT NULL DEFAULT 90,
  buyout_supported boolean NOT NULL DEFAULT false,
  blind_hiring boolean NOT NULL DEFAULT false,
  external_apply_url text,
  auto_refresh_days int NOT NULL DEFAULT 0,
  walkin_details jsonb NOT NULL DEFAULT '{}'::jsonb,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('draft', 'pending_moderation', 'active', 'paused', 'closed', 'rejected', 'expired')),
  moderation_risk_score smallint NOT NULL DEFAULT 0,
  moderation_flags text[] NOT NULL DEFAULT ARRAY[]::text[],
  applicants_count int NOT NULL DEFAULT 0,
  views_count int NOT NULL DEFAULT 0,
  last_recruiter_activity_at timestamptz NOT NULL DEFAULT now(),
  search_vector tsvector,
  job_embedding extensions.vector(384),
  published_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '30 days'),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX jobs_active_pub_idx ON public.jobs (published_at DESC, id DESC) WHERE status = 'active';
CREATE INDEX jobs_org_status_idx ON public.jobs (organization_id, status, published_at DESC);
CREATE INDEX jobs_search_gin_idx ON public.jobs USING gin (search_vector);
CREATE INDEX jobs_skills_gin_idx ON public.jobs USING gin (must_have_skills);
CREATE INDEX jobs_cities_gin_idx ON public.jobs USING gin (city_names);
CREATE INDEX jobs_title_trgm_idx ON public.jobs USING gin (title extensions.gin_trgm_ops);

CREATE TRIGGER trg_jobs_updated_at
  BEFORE UPDATE ON public.jobs
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE OR REPLACE FUNCTION private.maintain_job_search_vector()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  org_name text := '';
BEGIN
  SELECT COALESCE(name, '') INTO org_name FROM public.organizations WHERE id = NEW.organization_id;
  NEW.search_vector := to_tsvector(
    'english',
    COALESCE(NEW.title, '') || ' ' ||
    CASE WHEN NEW.job_type = 'confidential' THEN '' ELSE COALESCE(org_name, '') END || ' ' ||
    COALESCE(NEW.department_name, '') || ' ' ||
    COALESCE(NEW.industry_name, '') || ' ' ||
    COALESCE(NEW.role_category, '') || ' ' ||
    array_to_string(NEW.must_have_skills, ' ') || ' ' ||
    array_to_string(NEW.good_to_have_skills, ' ') || ' ' ||
    array_to_string(NEW.city_names, ' ') || ' ' ||
    left(COALESCE(NEW.description_md, ''), 4000)
  );
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_jobs_search_vector
  BEFORE INSERT OR UPDATE OF title, organization_id, department_name, industry_name, role_category, must_have_skills, good_to_have_skills, city_names, description_md, job_type ON public.jobs
  FOR EACH ROW EXECUTE FUNCTION private.maintain_job_search_vector();

CREATE TABLE public.job_screening_questions (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id bigint NOT NULL REFERENCES public.jobs(id) ON DELETE CASCADE,
  sort_order int NOT NULL DEFAULT 0,
  question_text text NOT NULL,
  question_type text NOT NULL CHECK (question_type IN ('yes_no', 'numeric', 'single_choice', 'multi_choice', 'text')),
  options jsonb NOT NULL DEFAULT '[]'::jsonb,
  is_knockout boolean NOT NULL DEFAULT false,
  expected_rule jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX job_screening_q_job_idx ON public.job_screening_questions (job_id, sort_order);

CREATE TABLE public.saved_jobs (
  candidate_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  job_id bigint NOT NULL REFERENCES public.jobs(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (candidate_id, job_id)
);

CREATE TABLE public.job_applications (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id bigint NOT NULL REFERENCES public.jobs(id) ON DELETE CASCADE,
  candidate_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  resume_id bigint REFERENCES public.candidate_resumes(id) ON DELETE SET NULL,
  resume_storage_path text,
  cover_note text NOT NULL DEFAULT '',
  screening_answers jsonb NOT NULL DEFAULT '[]'::jsonb,
  knockout_passed boolean NOT NULL DEFAULT true,
  is_priority_applicant boolean NOT NULL DEFAULT false,
  match_score smallint NOT NULL DEFAULT 60 CHECK (match_score BETWEEN 0 AND 100),
  match_breakdown jsonb NOT NULL DEFAULT '{}'::jsonb,
  stage text NOT NULL DEFAULT 'applied' CHECK (stage IN (
    'applied', 'auto_filtered', 'viewed', 'downloaded', 'shortlisted',
    'assessment', 'phone_screen', 'tech_round', 'hr_round',
    'offer_approval', 'offered', 'hired', 'rejected', 'withdrawn', 'on_hold'
  )),
  rejection_feedback_code text,
  rejection_feedback_note text,
  recruiter_rating smallint CHECK (recruiter_rating IS NULL OR recruiter_rating BETWEEN 1 AND 5),
  tags text[] NOT NULL DEFAULT ARRAY[]::text[],
  source_channel text NOT NULL DEFAULT 'organic' CHECK (source_channel IN ('organic', 'recommended', 'nvite', 'referral', 'qr_drive', 'agency')),
  source_vendor_org_id bigint REFERENCES public.organizations(id) ON DELETE SET NULL,
  assigned_recruiter_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  viewed_at timestamptz,
  downloaded_at timestamptz,
  last_stage_changed_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (job_id, candidate_id)
);

CREATE INDEX job_apps_job_stage_idx ON public.job_applications (job_id, stage, is_priority_applicant DESC, match_score DESC, id DESC);
CREATE INDEX job_apps_cand_idx ON public.job_applications (candidate_id, created_at DESC, id DESC);
CREATE INDEX job_apps_org_idx ON public.job_applications (organization_id, stage);

CREATE TABLE public.application_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  application_id bigint NOT NULL REFERENCES public.job_applications(id) ON DELETE CASCADE,
  from_stage text,
  to_stage text NOT NULL,
  actor_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  actor_role text NOT NULL DEFAULT 'system',
  note text NOT NULL DEFAULT '',
  is_candidate_visible boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX app_events_app_idx ON public.application_events (application_id, created_at DESC);

CREATE TABLE public.application_internal_notes (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  application_id bigint NOT NULL REFERENCES public.job_applications(id) ON DELETE CASCADE,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  author_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  body text NOT NULL,
  mentioned_user_ids uuid[] NOT NULL DEFAULT ARRAY[]::uuid[],
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX app_internal_notes_app_idx ON public.application_internal_notes (application_id, created_at DESC);

CREATE TABLE public.nvites (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id bigint NOT NULL REFERENCES public.jobs(id) ON DELETE CASCADE,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  recruiter_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  candidate_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  nvite_type text NOT NULL DEFAULT 'direct' CHECK (nvite_type IN ('direct', 'pro_auto')),
  message text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'sent' CHECK (status IN ('sent', 'opened', 'accepted', 'declined')),
  decline_reason text,
  sent_at timestamptz NOT NULL DEFAULT now(),
  responded_at timestamptz,
  UNIQUE (job_id, candidate_id)
);
CREATE INDEX nvites_cand_idx ON public.nvites (candidate_id, status, sent_at DESC);

CREATE TABLE public.interviews (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  application_id bigint NOT NULL REFERENCES public.job_applications(id) ON DELETE CASCADE,
  job_id bigint NOT NULL REFERENCES public.jobs(id) ON DELETE CASCADE,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  candidate_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  round_number int NOT NULL DEFAULT 1,
  round_title text NOT NULL DEFAULT 'Technical Discussion',
  mode text NOT NULL DEFAULT 'video' CHECK (mode IN ('video', 'phone', 'in_person')),
  meeting_link_or_venue text NOT NULL DEFAULT '',
  proposed_slots jsonb NOT NULL DEFAULT '[]'::jsonb,
  confirmed_start_at timestamptz,
  confirmed_end_at timestamptz,
  interviewer_ids uuid[] NOT NULL DEFAULT ARRAY[]::uuid[],
  status text NOT NULL DEFAULT 'slots_proposed' CHECK (status IN ('slots_proposed', 'confirmed', 'reschedule_requested', 'completed', 'cancelled')),
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX interviews_app_idx ON public.interviews (application_id);
CREATE INDEX interviews_cand_idx ON public.interviews (candidate_id, status);
CREATE INDEX interviews_org_idx ON public.interviews (organization_id, confirmed_start_at);

CREATE TABLE public.interview_scorecards (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  interview_id bigint NOT NULL REFERENCES public.interviews(id) ON DELETE CASCADE,
  interviewer_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  criteria_scores jsonb NOT NULL DEFAULT '{}'::jsonb,
  overall_recommendation text NOT NULL CHECK (overall_recommendation IN ('strong_hire', 'hire', 'no_hire', 'strong_no_hire')),
  strengths text NOT NULL DEFAULT '',
  concerns text NOT NULL DEFAULT '',
  submitted_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (interview_id, interviewer_id)
);

CREATE TABLE public.job_offers (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  application_id bigint NOT NULL REFERENCES public.job_applications(id) ON DELETE CASCADE,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  candidate_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  role_title text NOT NULL,
  fixed_ctc numeric(12,2) NOT NULL,
  variable_ctc numeric(12,2) NOT NULL DEFAULT 0,
  joining_bonus numeric(12,2) NOT NULL DEFAULT 0,
  esop_value numeric(12,2) NOT NULL DEFAULT 0,
  currency text NOT NULL DEFAULT 'INR',
  joining_date date NOT NULL,
  expiry_date date NOT NULL,
  approval_chain jsonb NOT NULL DEFAULT '[]'::jsonb,
  status text NOT NULL DEFAULT 'pending_approval' CHECK (status IN ('pending_approval', 'released', 'accepted', 'revision_requested', 'declined', 'expired')),
  candidate_response_note text,
  offer_pdf_path text,
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX job_offers_cand_idx ON public.job_offers (candidate_id, status);
CREATE INDEX job_offers_org_idx ON public.job_offers (organization_id, status);

CREATE TABLE public.qr_walkin_drives (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id bigint NOT NULL REFERENCES public.jobs(id) ON DELETE CASCADE,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  title text NOT NULL,
  drive_code text NOT NULL UNIQUE,
  venue text NOT NULL,
  drive_date date NOT NULL,
  start_time text NOT NULL DEFAULT '09:30 AM',
  end_time text NOT NULL DEFAULT '04:00 PM',
  is_active boolean NOT NULL DEFAULT true,
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.walkin_checkins (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  drive_id bigint NOT NULL REFERENCES public.qr_walkin_drives(id) ON DELETE CASCADE,
  candidate_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  token_number int NOT NULL,
  status text NOT NULL DEFAULT 'checked_in' CHECK (status IN ('checked_in', 'in_queue', 'interviewing', 'completed', 'no_show')),
  assigned_room text NOT NULL DEFAULT '',
  checked_in_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (drive_id, candidate_id)
);

CREATE TABLE public.conversations (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  recruiter_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  candidate_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  job_id bigint REFERENCES public.jobs(id) ON DELETE SET NULL,
  last_message_preview text NOT NULL DEFAULT '',
  last_message_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (organization_id, recruiter_id, candidate_id, job_id)
);
CREATE INDEX conversations_cand_idx ON public.conversations (candidate_id, last_message_at DESC);
CREATE INDEX conversations_rec_idx ON public.conversations (recruiter_id, last_message_at DESC);

CREATE TABLE public.messages (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  conversation_id bigint NOT NULL REFERENCES public.conversations(id) ON DELETE CASCADE,
  sender_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  message_type text NOT NULL DEFAULT 'text' CHECK (message_type IN ('text', 'file', 'interview_card', 'offer_card', 'fraud_warning')),
  body text NOT NULL,
  payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  attachment_path text,
  has_scam_warning boolean NOT NULL DEFAULT false,
  read_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX messages_conv_idx ON public.messages (conversation_id, created_at DESC, id DESC);

-- Automatic scam keyword flagging + conversation preview update on new message
CREATE OR REPLACE FUNCTION private.on_new_message_guard()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NEW.body ~* '(registration\s*fee|security\s*deposit|pay\s*via\s*upi|processing\s*charge|refundable\s*fee|send\s*money|pay\s*₹)' THEN
    NEW.has_scam_warning := true;
  END IF;

  UPDATE public.conversations
  SET last_message_preview = left(NEW.body, 140),
      last_message_at = NEW.created_at
  WHERE id = NEW.conversation_id;

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_messages_guard
  BEFORE INSERT ON public.messages
  FOR EACH ROW EXECUTE FUNCTION private.on_new_message_guard();

REVOKE ALL ON FUNCTION private.maintain_job_search_vector() FROM PUBLIC;
REVOKE ALL ON FUNCTION private.on_new_message_guard() FROM PUBLIC;
