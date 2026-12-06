-- 202612050014_deep_profile_job_fields_and_connections.sql
-- Guarantee candidate_profiles row creation for all accounts, sync completeness triggers on profiles,
-- and add deep Seeker Profile + Recruiter Job columns.

CREATE OR REPLACE FUNCTION private.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  requested_intent text;
  initial_role text;
  display_name text;
BEGIN
  requested_intent := COALESCE(NEW.raw_user_meta_data ->> 'requested_role', 'seeker');
  IF requested_intent = 'recruiter' THEN
    initial_role := 'recruiter';
  ELSE
    initial_role := 'seeker';
  END IF;

  display_name := COALESCE(
    NULLIF(trim(NEW.raw_user_meta_data ->> 'full_name'), ''),
    NULLIF(trim(NEW.raw_user_meta_data ->> 'name'), ''),
    split_part(COALESCE(NEW.email, 'User'), '@', 1)
  );

  INSERT INTO public.profiles (
    id, full_name, email, phone, phone_verified, email_verified, avatar_url, active_role
  ) VALUES (
    NEW.id,
    display_name,
    COALESCE(NEW.email, ''),
    NEW.phone,
    NEW.phone_confirmed_at IS NOT NULL,
    NEW.email_confirmed_at IS NOT NULL,
    NEW.raw_user_meta_data ->> 'avatar_url',
    initial_role
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.user_roles (user_id, role)
  VALUES (NEW.id, initial_role)
  ON CONFLICT (user_id, role) DO NOTHING;

  INSERT INTO public.candidate_profiles (user_id)
  VALUES (NEW.id)
  ON CONFLICT (user_id) DO NOTHING;

  RETURN NEW;
END;
$$;

INSERT INTO public.candidate_profiles (user_id)
SELECT id FROM public.profiles
ON CONFLICT (user_id) DO NOTHING;

CREATE OR REPLACE FUNCTION private.trg_profile_row_recompute()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF pg_trigger_depth() > 1 THEN
    RETURN NULL;
  END IF;
  PERFORM private.recompute_candidate_metrics(NEW.id);
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_profiles_recompute ON public.profiles;
CREATE TRIGGER trg_profiles_recompute
  AFTER UPDATE OF full_name, phone, avatar_url, phone_verified, email_verified ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION private.trg_profile_row_recompute();

REVOKE ALL ON FUNCTION private.trg_profile_row_recompute() FROM PUBLIC;

ALTER TABLE public.candidate_educations
  ADD COLUMN IF NOT EXISTS start_year integer,
  ADD COLUMN IF NOT EXISTS board_name text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS medium text NOT NULL DEFAULT '';

ALTER TABLE public.candidate_experiences
  ADD COLUMN IF NOT EXISTS department_name text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS industry_name text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS annual_ctc_amount numeric DEFAULT 0;

ALTER TABLE public.candidate_projects
  ADD COLUMN IF NOT EXISTS associated_with text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS team_size text NOT NULL DEFAULT '1';

ALTER TABLE public.candidate_career_breaks
  ADD COLUMN IF NOT EXISTS is_current boolean NOT NULL DEFAULT false;

ALTER TABLE public.jobs
  ADD COLUMN IF NOT EXISTS work_shift text NOT NULL DEFAULT 'Day Shift',
  ADD COLUMN IF NOT EXISTS application_deadline date,
  ADD COLUMN IF NOT EXISTS relocation_assistance boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS visa_sponsored boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS premier_institutes_only boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS graduation_year_min integer,
  ADD COLUMN IF NOT EXISTS graduation_year_max integer;
