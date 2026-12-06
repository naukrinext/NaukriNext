-- 202612050011_comprehensive_rls_anon_resumes_and_clean_seed.sql
-- 1. Fix anon & authenticated job visibility (private helper grants + SECURITY DEFINER search_jobs_cursor)
-- 2. Auto-provision candidate_profiles on signup and backfill existing profiles
-- 3. Expand interview_scorecards & profiles_select_authorized for org notes/walk-ins
-- 4. Remove synthetic seeded sample organizations & sample jobs while keeping real user data & taxonomy

-- 1A. Grant EXECUTE on safe RLS helper functions in private schema to anon + authenticated
-- (Each function safely returns false when auth.uid() is NULL, preventing 42501 errors on anon RLS checks)
GRANT USAGE ON SCHEMA private TO anon, authenticated;

REVOKE ALL ON FUNCTION private.is_admin() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.is_admin() TO anon, authenticated;

REVOKE ALL ON FUNCTION private.has_admin_role(text[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.has_admin_role(text[]) TO anon, authenticated;

REVOKE ALL ON FUNCTION private.is_org_member(bigint) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.is_org_member(bigint) TO anon, authenticated;

REVOKE ALL ON FUNCTION private.has_org_role(bigint, text[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.has_org_role(bigint, text[]) TO anon, authenticated;

-- 1B. Ensure public.search_jobs_cursor executes as SECURITY DEFINER with safe search_path
-- so anon visitors do not hit "permission denied for table saved_jobs" during query planning.
ALTER FUNCTION public.search_jobs_cursor(
  text, text, int, text[], numeric, boolean, int, text[], text[], text[], text[], int, boolean, text, timestamptz, bigint, int
) SECURITY DEFINER;

-- 2. Auto-create candidate_profiles on user signup + backfill existing users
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

  -- Always provision candidate_profiles so seekers/switchers never hit FK failures on save/apply/vault
  INSERT INTO public.candidate_profiles (user_id)
  VALUES (NEW.id)
  ON CONFLICT (user_id) DO NOTHING;

  RETURN NEW;
END;
$$;

INSERT INTO public.candidate_profiles (user_id)
SELECT id FROM public.profiles
ON CONFLICT (user_id) DO NOTHING;

-- Also allow signed-in users switching roles to keep their candidate_profile ensured
CREATE OR REPLACE FUNCTION public.switch_active_role(p_target_role text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  has_access boolean := false;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  IF p_target_role = 'seeker' THEN
    has_access := true;
    INSERT INTO public.user_roles (user_id, role) VALUES (uid, 'seeker') ON CONFLICT DO NOTHING;
    INSERT INTO public.candidate_profiles (user_id) VALUES (uid) ON CONFLICT DO NOTHING;
  ELSIF p_target_role = 'recruiter' THEN
    SELECT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = uid AND role = 'recruiter') INTO has_access;
  ELSIF p_target_role = 'admin' THEN
    SELECT (SELECT private.is_admin()) INTO has_access;
  END IF;

  IF NOT has_access THEN
    RAISE EXCEPTION 'Unauthorized role switch to %', p_target_role;
  END IF;

  UPDATE public.profiles SET active_role = p_target_role WHERE id = uid;
  RETURN p_target_role;
END;
$$;

-- 3. Align interview_scorecards recommendation options with ATS Scorecard dialog ('hold' included)
ALTER TABLE public.interview_scorecards
  DROP CONSTRAINT IF EXISTS interview_scorecards_overall_recommendation_check;

ALTER TABLE public.interview_scorecards
  ADD CONSTRAINT interview_scorecards_overall_recommendation_check
  CHECK (overall_recommendation IN ('strong_hire', 'hire', 'hold', 'no_hire', 'strong_no_hire'));

-- Expand profiles_select_authorized for org teammates (internal notes) & QR walk-in check-in hosts
DROP POLICY IF EXISTS "profiles_select_authorized" ON public.profiles;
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

-- 4. Remove synthetic sample organizations & seeded sample jobs (created_by IS NULL)
-- Cascades clean sample jobs, screening questions, QR drives, reviews, salaries & interview experiences,
-- preserving ALL real recruiter-created organizations, jobs, profiles, applications & resumes.
DELETE FROM public.organizations WHERE created_by IS NULL;
