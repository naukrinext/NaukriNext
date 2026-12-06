-- 202612050013_deep_jobs_profile_and_following_feed.sql
-- Adds Recruiter/Company Social Hiring Feed (feed_posts, likes, comments),
-- rich multi-parameter job posting + edit RPCs, extended candidate IT skills
-- & certifications in get_seeker_profile_bundle, and single-round-trip Following Feed RPCs.

-- 1. Recruiter / Company Social Hiring Feed Tables
CREATE TABLE IF NOT EXISTS public.feed_posts (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  author_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  job_id bigint REFERENCES public.jobs(id) ON DELETE SET NULL,
  post_type text NOT NULL DEFAULT 'hiring_alert' CHECK (post_type IN (
    'hiring_alert', 'walkin_update', 'company_culture', 'interview_tip', 'leadership_note', 'referral_open'
  )),
  title text NOT NULL,
  body text NOT NULL,
  tags text[] NOT NULL DEFAULT ARRAY[]::text[],
  highlights jsonb NOT NULL DEFAULT '{}'::jsonb,
  likes_count int NOT NULL DEFAULT 0,
  comments_count int NOT NULL DEFAULT 0,
  is_pinned boolean NOT NULL DEFAULT false,
  is_published boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS feed_posts_org_pub_idx
  ON public.feed_posts (organization_id, is_published, is_pinned DESC, created_at DESC);
CREATE INDEX IF NOT EXISTS feed_posts_author_idx
  ON public.feed_posts (author_id, created_at DESC);
CREATE INDEX IF NOT EXISTS feed_posts_job_idx
  ON public.feed_posts (job_id) WHERE job_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS feed_posts_pub_created_idx
  ON public.feed_posts (created_at DESC, id DESC) WHERE is_published = true;

CREATE TRIGGER trg_feed_posts_updated_at
  BEFORE UPDATE ON public.feed_posts
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE IF NOT EXISTS public.feed_post_likes (
  post_id bigint NOT NULL REFERENCES public.feed_posts(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (post_id, user_id)
);

CREATE INDEX IF NOT EXISTS feed_post_likes_user_idx
  ON public.feed_post_likes (user_id, post_id);

CREATE TABLE IF NOT EXISTS public.feed_post_comments (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  post_id bigint NOT NULL REFERENCES public.feed_posts(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  body text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS feed_post_comments_post_idx
  ON public.feed_post_comments (post_id, created_at ASC);
CREATE INDEX IF NOT EXISTS feed_post_comments_user_idx
  ON public.feed_post_comments (user_id);

-- Triggers to keep likes_count, comments_count, and follower notifications accurate
CREATE OR REPLACE FUNCTION private.sync_feed_post_likes()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  pid bigint;
BEGIN
  pid := COALESCE(NEW.post_id, OLD.post_id);
  UPDATE public.feed_posts
  SET likes_count = (SELECT count(*) FROM public.feed_post_likes WHERE post_id = pid)
  WHERE id = pid;
  RETURN NULL;
END;
$$;

CREATE TRIGGER trg_feed_post_likes_cnt
  AFTER INSERT OR DELETE ON public.feed_post_likes
  FOR EACH ROW EXECUTE FUNCTION private.sync_feed_post_likes();

CREATE OR REPLACE FUNCTION private.sync_feed_post_comments()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  pid bigint;
BEGIN
  pid := COALESCE(NEW.post_id, OLD.post_id);
  UPDATE public.feed_posts
  SET comments_count = (SELECT count(*) FROM public.feed_post_comments WHERE post_id = pid)
  WHERE id = pid;
  RETURN NULL;
END;
$$;

CREATE TRIGGER trg_feed_post_comments_cnt
  AFTER INSERT OR DELETE ON public.feed_post_comments
  FOR EACH ROW EXECUTE FUNCTION private.sync_feed_post_comments();

CREATE OR REPLACE FUNCTION private.notify_followers_on_feed_post()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  org_name text;
  author_name text;
BEGIN
  IF NOT NEW.is_published THEN
    RETURN NULL;
  END IF;

  SELECT name INTO org_name FROM public.organizations WHERE id = NEW.organization_id;
  SELECT full_name INTO author_name FROM public.profiles WHERE id = NEW.author_id;

  INSERT INTO public.notifications (user_id, type, title, body, action_route, payload)
  SELECT DISTINCT follower_id,
    'followed_job_alert',
    COALESCE(author_name, 'Recruiter') || ' (' || COALESCE(org_name, 'Company') || ') posted',
    left(NEW.title, 120),
    CASE WHEN NEW.job_id IS NOT NULL THEN '/seeker/jobs/' || NEW.job_id::text ELSE '/seeker/inbox' END,
    jsonb_build_object('post_id', NEW.id, 'org_id', NEW.organization_id, 'job_id', NEW.job_id)
  FROM (
    SELECT user_id AS follower_id FROM public.org_followers WHERE organization_id = NEW.organization_id
    UNION
    SELECT candidate_id AS follower_id FROM public.recruiter_followers WHERE recruiter_user_id = NEW.author_id
  ) sub
  WHERE follower_id <> NEW.author_id
  LIMIT 250;

  RETURN NULL;
END;
$$;

CREATE TRIGGER trg_feed_posts_notify
  AFTER INSERT ON public.feed_posts
  FOR EACH ROW EXECUTE FUNCTION private.notify_followers_on_feed_post();

REVOKE ALL ON FUNCTION private.sync_feed_post_likes() FROM PUBLIC;
REVOKE ALL ON FUNCTION private.sync_feed_post_comments() FROM PUBLIC;
REVOKE ALL ON FUNCTION private.notify_followers_on_feed_post() FROM PUBLIC;

-- Strict, non-overlapping RLS for feed tables
ALTER TABLE public.feed_posts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.feed_post_likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.feed_post_comments ENABLE ROW LEVEL SECURITY;

CREATE POLICY "feed_posts_select" ON public.feed_posts
  FOR SELECT TO anon, authenticated
  USING (
    (
      is_published = true
      AND EXISTS (
        SELECT 1 FROM public.organizations o
        WHERE o.id = feed_posts.organization_id AND o.kyc_status <> 'suspended'
      )
    )
    OR (SELECT private.is_org_member(organization_id))
    OR (SELECT private.is_admin())
  );

CREATE POLICY "feed_posts_insert" ON public.feed_posts
  FOR INSERT TO authenticated
  WITH CHECK (
    author_id = (SELECT auth.uid())
    AND (SELECT private.is_org_member(organization_id))
  );

CREATE POLICY "feed_posts_update" ON public.feed_posts
  FOR UPDATE TO authenticated
  USING (
    author_id = (SELECT auth.uid())
    OR (SELECT private.has_org_role(organization_id, ARRAY['owner', 'lead_recruiter']))
    OR (SELECT private.is_admin())
  )
  WITH CHECK (
    (SELECT private.is_org_member(organization_id))
    OR (SELECT private.is_admin())
  );

CREATE POLICY "feed_posts_delete" ON public.feed_posts
  FOR DELETE TO authenticated
  USING (
    author_id = (SELECT auth.uid())
    OR (SELECT private.has_org_role(organization_id, ARRAY['owner', 'lead_recruiter']))
    OR (SELECT private.is_admin())
  );

CREATE POLICY "feed_post_likes_select" ON public.feed_post_likes
  FOR SELECT TO anon, authenticated
  USING (true);

CREATE POLICY "feed_post_likes_insert" ON public.feed_post_likes
  FOR INSERT TO authenticated
  WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "feed_post_likes_delete" ON public.feed_post_likes
  FOR DELETE TO authenticated
  USING (user_id = (SELECT auth.uid()));

CREATE POLICY "feed_post_comments_select" ON public.feed_post_comments
  FOR SELECT TO anon, authenticated
  USING (true);

CREATE POLICY "feed_post_comments_insert" ON public.feed_post_comments
  FOR INSERT TO authenticated
  WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "feed_post_comments_delete" ON public.feed_post_comments
  FOR DELETE TO authenticated
  USING (user_id = (SELECT auth.uid()) OR (SELECT private.is_admin()));

GRANT SELECT ON public.feed_posts, public.feed_post_likes, public.feed_post_comments TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.feed_posts, public.feed_post_likes, public.feed_post_comments TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.feed_posts_id_seq, public.feed_post_comments_id_seq TO authenticated;

-- Allow authenticated/anon safe reads of profiles ONLY if public recruiter / feed author or previously authorized
DROP POLICY IF EXISTS "profiles_select_authorized" ON public.profiles;
CREATE POLICY "profiles_select_authorized" ON public.profiles FOR SELECT TO authenticated
USING (
  profiles.id = (SELECT auth.uid())
  OR (SELECT private.is_admin())
  OR EXISTS (
    SELECT 1 FROM public.org_members om
    WHERE om.user_id = profiles.id AND om.is_public_recruiter = true AND om.status = 'active'
  )
  OR EXISTS (
    SELECT 1 FROM public.feed_posts fp
    WHERE fp.author_id = profiles.id AND fp.is_published = true
  )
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

-- 2. Upgrade post_job_with_credits cleanly with education_reqs, auto_refresh_days & draft mode
DROP FUNCTION IF EXISTS public.post_job_with_credits(
  bigint, text, text, text, text, text, text, text, int, int, numeric, numeric, text, boolean,
  int, text[], text[], text[], text, text, text[], text[], int, boolean, boolean, text, text, jsonb, jsonb
);

CREATE OR REPLACE FUNCTION public.post_job_with_credits(
  p_org_id bigint,
  p_title text,
  p_department_name text,
  p_industry_name text,
  p_role_category text,
  p_job_type text,
  p_employment_type text,
  p_work_mode text,
  p_exp_min_months int,
  p_exp_max_months int,
  p_salary_min numeric,
  p_salary_max numeric,
  p_salary_currency text,
  p_hide_salary boolean,
  p_openings_count int,
  p_city_names text[],
  p_must_have_skills text[],
  p_good_to_have_skills text[],
  p_description_md text,
  p_responsibilities_md text,
  p_perks text[],
  p_diversity_tags text[],
  p_notice_period_max_days int,
  p_buyout_supported boolean,
  p_blind_hiring boolean,
  p_client_org_name text DEFAULT NULL,
  p_external_apply_url text DEFAULT NULL,
  p_walkin_details jsonb DEFAULT '{}'::jsonb,
  p_screening_questions jsonb DEFAULT '[]'::jsonb,
  p_education_reqs jsonb DEFAULT '[]'::jsonb,
  p_auto_refresh_days int DEFAULT 0,
  p_status text DEFAULT 'active'
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  org_rec record;
  credit_needed text;
  cur_bal int;
  risk_score int := 0;
  risk_flags text[] := ARRAY[]::text[];
  target_status text := CASE WHEN p_status = 'draft' THEN 'draft' ELSE 'active' END;
  new_job_id bigint;
  q_item jsonb;
  idx int := 0;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF NOT (SELECT private.has_org_role(p_org_id, ARRAY['owner', 'lead_recruiter', 'agency_recruiter'])) THEN
    RAISE EXCEPTION 'Insufficient org permissions to post job';
  END IF;

  SELECT * INTO org_rec FROM public.organizations WHERE id = p_org_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Organization not found'; END IF;
  IF org_rec.kyc_status = 'suspended' THEN RAISE EXCEPTION 'Organization is suspended'; END IF;

  credit_needed := CASE WHEN p_job_type = 'hot_vacancy' THEN 'hot_vacancy' ELSE 'job_post' END;

  IF target_status <> 'draft' THEN
    PERFORM id FROM public.organizations WHERE id = p_org_id FOR UPDATE;
    SELECT COALESCE(
      (SELECT balance_after FROM public.credit_ledger WHERE organization_id = p_org_id AND credit_type = credit_needed ORDER BY id DESC LIMIT 1),
      0
    ) INTO cur_bal;

    IF cur_bal < 1 THEN
      RAISE EXCEPTION 'Insufficient % credits. Please upgrade or top up credits.', credit_needed;
    END IF;
  END IF;

  -- Automated anti-scam / fraud scoring
  IF p_description_md ~* '(registration\s*fee|security\s*deposit|pay\s*via\s*upi|processing\s*fee|refundable\s*fee)' THEN
    risk_score := risk_score + 65;
    risk_flags := array_append(risk_flags, 'suspicious_fee_solicitation');
  END IF;
  IF p_description_md ~* '(whatsapp\s*only|telegram\s*only|dm\s*on\s*whatsapp)' THEN
    risk_score := risk_score + 25;
    risk_flags := array_append(risk_flags, 'unverified_messaging_channel');
  END IF;
  IF p_exp_max_months <= 12 AND p_salary_max >= 4500000 THEN
    risk_score := risk_score + 30;
    risk_flags := array_append(risk_flags, 'anomalous_fresher_salary');
  END IF;

  IF target_status <> 'draft' AND (risk_score >= 50 OR org_rec.kyc_status IN ('unverified', 'rejected')) THEN
    target_status := 'pending_moderation';
  END IF;

  INSERT INTO public.jobs (
    slug, organization_id, client_org_name, posted_by, title,
    department_name, industry_name, role_category, job_type, employment_type,
    work_mode, exp_min_months, exp_max_months, salary_min, salary_max,
    salary_currency, hide_salary, openings_count, city_names,
    must_have_skills, good_to_have_skills, education_reqs, description_md, responsibilities_md,
    perks, diversity_tags, notice_period_max_days, buyout_supported,
    blind_hiring, external_apply_url, auto_refresh_days, walkin_details, status,
    moderation_risk_score, moderation_flags
  ) VALUES (
    regexp_replace(lower(trim(p_title)), '[^a-z0-9]+', '-', 'g') || '-' || substr(gen_random_uuid()::text, 1, 6),
    p_org_id, p_client_org_name, uid, trim(p_title),
    COALESCE(p_department_name, 'Engineering'),
    COALESCE(p_industry_name, 'IT Services & Consulting'),
    COALESCE(p_role_category, 'Software Development'),
    COALESCE(p_job_type, 'standard'),
    COALESCE(p_employment_type, 'full_time'),
    COALESCE(p_work_mode, 'hybrid'),
    GREATEST(0, COALESCE(p_exp_min_months, 0)),
    GREATEST(COALESCE(p_exp_min_months, 0), COALESCE(p_exp_max_months, 60)),
    COALESCE(p_salary_min, 0), COALESCE(p_salary_max, 0),
    COALESCE(p_salary_currency, 'INR'), COALESCE(p_hide_salary, false),
    GREATEST(1, COALESCE(p_openings_count, 1)),
    COALESCE(p_city_names, ARRAY['Bengaluru']),
    COALESCE(p_must_have_skills, ARRAY[]::text[]),
    COALESCE(p_good_to_have_skills, ARRAY[]::text[]),
    COALESCE(p_education_reqs, '[]'::jsonb),
    COALESCE(p_description_md, ''),
    COALESCE(p_responsibilities_md, ''),
    COALESCE(p_perks, ARRAY[]::text[]),
    COALESCE(p_diversity_tags, ARRAY[]::text[]),
    COALESCE(p_notice_period_max_days, 90),
    COALESCE(p_buyout_supported, false),
    COALESCE(p_blind_hiring, false),
    p_external_apply_url,
    GREATEST(0, COALESCE(p_auto_refresh_days, 0)),
    COALESCE(p_walkin_details, '{}'::jsonb),
    target_status,
    risk_score,
    risk_flags
  )
  RETURNING id INTO new_job_id;

  IF jsonb_typeof(p_screening_questions) = 'array' THEN
    FOR q_item IN SELECT * FROM jsonb_array_elements(p_screening_questions)
    LOOP
      idx := idx + 1;
      INSERT INTO public.job_screening_questions (
        job_id, sort_order, question_text, question_type, options, is_knockout, expected_rule
      ) VALUES (
        new_job_id,
        idx,
        q_item ->> 'question_text',
        COALESCE(q_item ->> 'question_type', 'yes_no'),
        COALESCE(q_item -> 'options', '[]'::jsonb),
        COALESCE((q_item ->> 'is_knockout')::boolean, false),
        COALESCE(q_item -> 'expected_rule', '{}'::jsonb)
      );
    END LOOP;
  END IF;

  IF target_status <> 'draft' THEN
    INSERT INTO public.credit_ledger (
      organization_id, credit_type, delta, balance_after, reference_type, reference_id, actor_id, note
    ) VALUES (
      p_org_id, credit_needed, -1, cur_bal - 1, 'job_post', new_job_id::text, uid, 'Posted job: ' || trim(p_title)
    );
  END IF;

  IF target_status = 'active' THEN
    INSERT INTO public.notifications (user_id, type, title, body, action_route, payload)
    SELECT DISTINCT follower_id, 'followed_job_alert',
      'New role at ' || org_rec.name,
      trim(p_title) || ' (' || array_to_string(COALESCE(p_city_names, ARRAY['Remote']), ', ') || ')',
      '/seeker/jobs/' || new_job_id::text,
      jsonb_build_object('job_id', new_job_id, 'org_id', p_org_id)
    FROM (
      SELECT user_id AS follower_id FROM public.org_followers WHERE organization_id = p_org_id
      UNION
      SELECT candidate_id AS follower_id FROM public.recruiter_followers WHERE recruiter_user_id = uid
    ) sub
    LIMIT 200;
  END IF;

  RETURN new_job_id;
END;
$$;

REVOKE ALL ON FUNCTION public.post_job_with_credits(
  bigint, text, text, text, text, text, text, text, int, int, numeric, numeric, text, boolean,
  int, text[], text[], text[], text, text, text[], text[], int, boolean, boolean, text, text, jsonb, jsonb, jsonb, int, text
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.post_job_with_credits(
  bigint, text, text, text, text, text, text, text, int, int, numeric, numeric, text, boolean,
  int, text[], text[], text[], text, text, text[], text[], int, boolean, boolean, text, text, jsonb, jsonb, jsonb, int, text
) TO authenticated;

-- Update existing job & screening questions cleanly
CREATE OR REPLACE FUNCTION public.update_recruiter_job(
  p_job_id bigint,
  p_title text,
  p_department_name text,
  p_industry_name text,
  p_role_category text,
  p_employment_type text,
  p_work_mode text,
  p_exp_min_months int,
  p_exp_max_months int,
  p_salary_min numeric,
  p_salary_max numeric,
  p_salary_currency text,
  p_hide_salary boolean,
  p_openings_count int,
  p_city_names text[],
  p_must_have_skills text[],
  p_good_to_have_skills text[],
  p_education_reqs jsonb,
  p_description_md text,
  p_responsibilities_md text,
  p_perks text[],
  p_diversity_tags text[],
  p_notice_period_max_days int,
  p_buyout_supported boolean,
  p_blind_hiring boolean,
  p_client_org_name text DEFAULT NULL,
  p_external_apply_url text DEFAULT NULL,
  p_walkin_details jsonb DEFAULT '{}'::jsonb,
  p_auto_refresh_days int DEFAULT 0,
  p_screening_questions jsonb DEFAULT '[]'::jsonb
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  job_rec record;
  q_item jsonb;
  idx int := 0;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  SELECT * INTO job_rec FROM public.jobs WHERE id = p_job_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Job not found'; END IF;

  IF NOT (SELECT private.has_org_role(job_rec.organization_id, ARRAY['owner', 'lead_recruiter', 'hiring_manager', 'agency_recruiter'])) THEN
    RAISE EXCEPTION 'Insufficient org permissions to edit job';
  END IF;

  UPDATE public.jobs
  SET
    title = trim(p_title),
    department_name = COALESCE(p_department_name, department_name),
    industry_name = COALESCE(p_industry_name, industry_name),
    role_category = COALESCE(p_role_category, role_category),
    employment_type = COALESCE(p_employment_type, employment_type),
    work_mode = COALESCE(p_work_mode, work_mode),
    exp_min_months = GREATEST(0, COALESCE(p_exp_min_months, exp_min_months)),
    exp_max_months = GREATEST(COALESCE(p_exp_min_months, exp_min_months), COALESCE(p_exp_max_months, exp_max_months)),
    salary_min = COALESCE(p_salary_min, salary_min),
    salary_max = COALESCE(p_salary_max, salary_max),
    salary_currency = COALESCE(p_salary_currency, salary_currency),
    hide_salary = COALESCE(p_hide_salary, hide_salary),
    openings_count = GREATEST(1, COALESCE(p_openings_count, openings_count)),
    city_names = COALESCE(p_city_names, city_names),
    must_have_skills = COALESCE(p_must_have_skills, must_have_skills),
    good_to_have_skills = COALESCE(p_good_to_have_skills, good_to_have_skills),
    education_reqs = COALESCE(p_education_reqs, education_reqs),
    description_md = COALESCE(p_description_md, description_md),
    responsibilities_md = COALESCE(p_responsibilities_md, responsibilities_md),
    perks = COALESCE(p_perks, perks),
    diversity_tags = COALESCE(p_diversity_tags, diversity_tags),
    notice_period_max_days = COALESCE(p_notice_period_max_days, notice_period_max_days),
    buyout_supported = COALESCE(p_buyout_supported, buyout_supported),
    blind_hiring = COALESCE(p_blind_hiring, blind_hiring),
    client_org_name = p_client_org_name,
    external_apply_url = p_external_apply_url,
    walkin_details = COALESCE(p_walkin_details, walkin_details),
    auto_refresh_days = GREATEST(0, COALESCE(p_auto_refresh_days, 0)),
    last_recruiter_activity_at = now()
  WHERE id = p_job_id;

  IF jsonb_typeof(p_screening_questions) = 'array' THEN
    DELETE FROM public.job_screening_questions WHERE job_id = p_job_id;
    FOR q_item IN SELECT * FROM jsonb_array_elements(p_screening_questions)
    LOOP
      idx := idx + 1;
      INSERT INTO public.job_screening_questions (
        job_id, sort_order, question_text, question_type, options, is_knockout, expected_rule
      ) VALUES (
        p_job_id,
        idx,
        q_item ->> 'question_text',
        COALESCE(q_item ->> 'question_type', 'yes_no'),
        COALESCE(q_item -> 'options', '[]'::jsonb),
        COALESCE((q_item ->> 'is_knockout')::boolean, false),
        COALESCE(q_item -> 'expected_rule', '{}'::jsonb)
      );
    END LOOP;
  END IF;

  RETURN p_job_id;
END;
$$;

REVOKE ALL ON FUNCTION public.update_recruiter_job(
  bigint, text, text, text, text, text, text, int, int, numeric, numeric, text, boolean,
  int, text[], text[], text[], jsonb, text, text, text[], text[], int, boolean, boolean, text, text, jsonb, int, jsonb
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_recruiter_job(
  bigint, text, text, text, text, text, text, int, int, numeric, numeric, text, boolean,
  int, text[], text[], text[], jsonb, text, text, text[], text[], int, boolean, boolean, text, text, jsonb, int, jsonb
) TO authenticated;

-- 3. Expand get_seeker_profile_bundle() to also include it_skills & certifications & follow counts
CREATE OR REPLACE FUNCTION public.get_seeker_profile_bundle()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  cp_json jsonb;
BEGIN
  IF uid IS NULL THEN
    RETURN NULL;
  END IF;

  INSERT INTO public.candidate_profiles (user_id)
  VALUES (uid)
  ON CONFLICT (user_id) DO NOTHING;

  SELECT to_jsonb(cp.*) INTO cp_json
  FROM public.candidate_profiles cp
  WHERE cp.user_id = uid;

  RETURN jsonb_build_object(
    'profile', cp_json,
    'skills', COALESCE((
      SELECT jsonb_agg(to_jsonb(cs.*) ORDER BY cs.is_verified_badge DESC, cs.id ASC)
      FROM public.candidate_skills cs
      WHERE cs.user_id = uid
    ), '[]'::jsonb),
    'it_skills', COALESCE((
      SELECT jsonb_agg(to_jsonb(its.*) ORDER BY its.id DESC)
      FROM public.candidate_it_skills its
      WHERE its.user_id = uid
    ), '[]'::jsonb),
    'experiences', COALESCE((
      SELECT jsonb_agg(to_jsonb(ce.*) ORDER BY ce.is_current DESC, ce.start_date DESC)
      FROM public.candidate_experiences ce
      WHERE ce.user_id = uid
    ), '[]'::jsonb),
    'career_breaks', COALESCE((
      SELECT jsonb_agg(to_jsonb(cb.*) ORDER BY cb.start_date DESC)
      FROM public.candidate_career_breaks cb
      WHERE cb.user_id = uid
    ), '[]'::jsonb),
    'educations', COALESCE((
      SELECT jsonb_agg(to_jsonb(ed.*) ORDER BY ed.passing_year DESC NULLS LAST, ed.id DESC)
      FROM public.candidate_educations ed
      WHERE ed.user_id = uid
    ), '[]'::jsonb),
    'projects', COALESCE((
      SELECT jsonb_agg(to_jsonb(pr.*) ORDER BY pr.id DESC)
      FROM public.candidate_projects pr
      WHERE pr.user_id = uid
    ), '[]'::jsonb),
    'certifications', COALESCE((
      SELECT jsonb_agg(to_jsonb(cc.*) ORDER BY cc.id DESC)
      FROM public.candidate_certifications cc
      WHERE cc.user_id = uid
    ), '[]'::jsonb),
    'resumes', COALESCE((
      SELECT jsonb_agg(to_jsonb(cr.*) ORDER BY cr.is_default DESC, cr.id DESC)
      FROM public.candidate_resumes cr
      WHERE cr.user_id = uid
    ), '[]'::jsonb),
    'blocked_companies', COALESCE((
      SELECT jsonb_agg(to_jsonb(bc.*) ORDER BY bc.created_at DESC)
      FROM public.blocked_companies bc
      WHERE bc.candidate_id = uid
    ), '[]'::jsonb),
    'recent_viewers', COALESCE((
      SELECT jsonb_agg(
        (to_jsonb(pv.*) || jsonb_build_object('organizations', jsonb_build_object('name', o.name)))
        ORDER BY pv.viewed_at DESC
      )
      FROM (
        SELECT * FROM public.profile_views
        WHERE candidate_id = uid
        ORDER BY viewed_at DESC
        LIMIT 20
      ) pv
      LEFT JOIN public.organizations o ON o.id = pv.organization_id
    ), '[]'::jsonb),
    'following_counts', jsonb_build_object(
      'orgs', (SELECT count(*) FROM public.org_followers WHERE user_id = uid),
      'recruiters', (SELECT count(*) FROM public.recruiter_followers WHERE candidate_id = uid)
    )
  );
END;
$$;

-- 4. Upgrade get_company_public_details to also return company feed_posts, is_following & live follower count
CREATE OR REPLACE FUNCTION public.get_company_public_details(p_org_id bigint)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH ctx AS (
    SELECT (SELECT auth.uid()) AS uid
  )
  SELECT jsonb_build_object(
    'is_following', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN false ELSE EXISTS (
      SELECT 1 FROM public.org_followers ofl, ctx WHERE ofl.organization_id = p_org_id AND ofl.user_id = ctx.uid
    ) END,
    'followers_count', COALESCE((SELECT followers_count FROM public.organizations WHERE id = p_org_id), 0),
    'reviews', COALESCE((
      SELECT jsonb_agg(to_jsonb(cr.*) ORDER BY cr.created_at DESC)
      FROM public.company_reviews cr
      WHERE cr.organization_id = p_org_id AND cr.moderation_status = 'approved'
    ), '[]'::jsonb),
    'salaries', COALESCE((
      SELECT jsonb_agg(to_jsonb(cs.*) ORDER BY cs.total_ctc DESC)
      FROM public.company_salaries cs
      WHERE cs.organization_id = p_org_id AND cs.moderation_status = 'approved'
    ), '[]'::jsonb),
    'interviews', COALESCE((
      SELECT jsonb_agg(to_jsonb(ie.*) ORDER BY ie.created_at DESC)
      FROM public.interview_experiences ie
      WHERE ie.organization_id = p_org_id AND ie.moderation_status = 'approved'
    ), '[]'::jsonb),
    'jobs', COALESCE((
      SELECT jsonb_agg((to_jsonb(j.*) || jsonb_build_object('organizations', to_jsonb(o.*))) ORDER BY j.published_at DESC)
      FROM public.jobs j
      JOIN public.organizations o ON o.id = j.organization_id
      WHERE j.organization_id = p_org_id AND j.status = 'active' AND o.kyc_status <> 'suspended'
    ), '[]'::jsonb),
    'posts', COALESCE((
      SELECT jsonb_agg(
        (to_jsonb(fp.*) || jsonb_build_object(
          'author_name', COALESCE(pr.full_name, 'Talent Team'),
          'author_designation', COALESCE(om.designation, 'Hiring Lead'),
          'org_name', o.name,
          'org_kyc_status', o.kyc_status,
          'job_title', jb.title,
          'is_liked', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN false ELSE EXISTS (
            SELECT 1 FROM public.feed_post_likes fpl, ctx WHERE fpl.post_id = fp.id AND fpl.user_id = ctx.uid
          ) END
        ))
        ORDER BY fp.is_pinned DESC, fp.created_at DESC
      )
      FROM public.feed_posts fp
      JOIN public.organizations o ON o.id = fp.organization_id
      LEFT JOIN public.profiles pr ON pr.id = fp.author_id
      LEFT JOIN public.org_members om ON om.organization_id = fp.organization_id AND om.user_id = fp.author_id
      LEFT JOIN public.jobs jb ON jb.id = fp.job_id
      WHERE fp.organization_id = p_org_id AND fp.is_published = true
    ), '[]'::jsonb),
    'referrers', COALESCE((
      SELECT jsonb_agg((to_jsonb(rp.*) || jsonb_build_object('profiles', jsonb_build_object('full_name', p.full_name))) ORDER BY rp.id ASC)
      FROM public.referral_profiles rp
      LEFT JOIN public.profiles p ON p.id = rp.user_id
      WHERE rp.organization_id = p_org_id AND rp.is_active = true
    ), '[]'::jsonb)
  );
$$;

-- 5. Following Network & Social Feed RPC (returns followed entities, following posts, following jobs, & discover posts)
CREATE OR REPLACE FUNCTION public.get_following_feed(p_limit int DEFAULT 30)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH ctx AS (
    SELECT (SELECT auth.uid()) AS uid
  ),
  lim AS (
    SELECT LEAST(50, GREATEST(5, COALESCE(p_limit, 30))) AS val
  )
  SELECT jsonb_build_object(
    'followed_orgs', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN '[]'::jsonb ELSE COALESCE((
      SELECT jsonb_agg((to_jsonb(o.*) || jsonb_build_object(
        'active_jobs_count', (SELECT count(*) FROM public.jobs j WHERE j.organization_id = o.id AND j.status = 'active'),
        'posts_count', (SELECT count(*) FROM public.feed_posts fp WHERE fp.organization_id = o.id AND fp.is_published = true)
      )) ORDER BY ofl.created_at DESC)
      FROM public.org_followers ofl
      JOIN public.organizations o ON o.id = ofl.organization_id
      CROSS JOIN ctx
      WHERE ofl.user_id = ctx.uid AND o.kyc_status <> 'suspended'
    ), '[]'::jsonb) END,
    'followed_recruiters', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN '[]'::jsonb ELSE COALESCE((
      SELECT jsonb_agg((to_jsonb(om.*) || jsonb_build_object(
        'profiles', jsonb_build_object('full_name', pr.full_name, 'avatar_url', pr.avatar_url),
        'organizations', jsonb_build_object('name', o.name, 'kyc_status', o.kyc_status),
        'active_jobs_count', (SELECT count(*) FROM public.jobs j WHERE j.posted_by = om.user_id AND j.status = 'active'),
        'posts_count', (SELECT count(*) FROM public.feed_posts fp WHERE fp.author_id = om.user_id AND fp.is_published = true)
      )) ORDER BY rf.created_at DESC)
      FROM public.recruiter_followers rf
      JOIN public.org_members om ON om.user_id = rf.recruiter_user_id AND om.status = 'active'
      JOIN public.organizations o ON o.id = om.organization_id
      LEFT JOIN public.profiles pr ON pr.id = om.user_id
      CROSS JOIN ctx
      WHERE rf.candidate_id = ctx.uid
    ), '[]'::jsonb) END,
    'following_posts', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN '[]'::jsonb ELSE COALESCE((
      SELECT jsonb_agg(sub.row_json ORDER BY sub.is_pinned DESC, sub.created_at DESC)
      FROM (
        SELECT
          fp.is_pinned,
          fp.created_at,
          (to_jsonb(fp.*) || jsonb_build_object(
            'author_name', COALESCE(pr.full_name, 'Recruiter'),
            'author_designation', COALESCE(om.designation, 'Talent Acquisition'),
            'org_name', o.name,
            'org_kyc_status', o.kyc_status,
            'job_title', jb.title,
            'is_following_org', EXISTS (SELECT 1 FROM public.org_followers ofl2, ctx WHERE ofl2.organization_id = fp.organization_id AND ofl2.user_id = ctx.uid),
            'is_following_author', EXISTS (SELECT 1 FROM public.recruiter_followers rf2, ctx WHERE rf2.recruiter_user_id = fp.author_id AND rf2.candidate_id = ctx.uid),
            'is_liked', EXISTS (SELECT 1 FROM public.feed_post_likes fpl, ctx WHERE fpl.post_id = fp.id AND fpl.user_id = ctx.uid)
          )) AS row_json
        FROM public.feed_posts fp
        JOIN public.organizations o ON o.id = fp.organization_id
        LEFT JOIN public.profiles pr ON pr.id = fp.author_id
        LEFT JOIN public.org_members om ON om.organization_id = fp.organization_id AND om.user_id = fp.author_id
        LEFT JOIN public.jobs jb ON jb.id = fp.job_id
        CROSS JOIN ctx
        WHERE fp.is_published = true
          AND o.kyc_status <> 'suspended'
          AND (
            EXISTS (SELECT 1 FROM public.org_followers ofl WHERE ofl.organization_id = fp.organization_id AND ofl.user_id = ctx.uid)
            OR EXISTS (SELECT 1 FROM public.recruiter_followers rf WHERE rf.recruiter_user_id = fp.author_id AND rf.candidate_id = ctx.uid)
          )
        ORDER BY fp.is_pinned DESC, fp.created_at DESC
        LIMIT (SELECT val FROM lim)
      ) sub
    ), '[]'::jsonb) END,
    'following_jobs', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN '[]'::jsonb ELSE COALESCE((
      SELECT jsonb_agg(sub.row_json ORDER BY sub.published_at DESC)
      FROM (
        SELECT
          j.published_at,
          (to_jsonb(j.*) || jsonb_build_object(
            'organizations', to_jsonb(o.*),
            'is_saved', EXISTS (SELECT 1 FROM public.saved_jobs sj, ctx WHERE sj.job_id = j.id AND sj.candidate_id = ctx.uid),
            'has_applied', EXISTS (SELECT 1 FROM public.job_applications ja, ctx WHERE ja.job_id = j.id AND ja.candidate_id = ctx.uid)
          )) AS row_json
        FROM public.jobs j
        JOIN public.organizations o ON o.id = j.organization_id
        CROSS JOIN ctx
        WHERE j.status = 'active'
          AND o.kyc_status <> 'suspended'
          AND (
            EXISTS (SELECT 1 FROM public.org_followers ofl WHERE ofl.organization_id = j.organization_id AND ofl.user_id = ctx.uid)
            OR (j.posted_by IS NOT NULL AND EXISTS (SELECT 1 FROM public.recruiter_followers rf WHERE rf.recruiter_user_id = j.posted_by AND rf.candidate_id = ctx.uid))
          )
        ORDER BY j.published_at DESC
        LIMIT (SELECT val FROM lim)
      ) sub
    ), '[]'::jsonb) END,
    'discover_posts', COALESCE((
      SELECT jsonb_agg(sub.row_json ORDER BY sub.created_at DESC)
      FROM (
        SELECT
          fp.created_at,
          (to_jsonb(fp.*) || jsonb_build_object(
            'author_name', COALESCE(pr.full_name, 'Recruiter'),
            'author_designation', COALESCE(om.designation, 'Talent Acquisition'),
            'org_name', o.name,
            'org_kyc_status', o.kyc_status,
            'job_title', jb.title,
            'is_following_org', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN false ELSE EXISTS (
              SELECT 1 FROM public.org_followers ofl2, ctx WHERE ofl2.organization_id = fp.organization_id AND ofl2.user_id = ctx.uid
            ) END,
            'is_following_author', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN false ELSE EXISTS (
              SELECT 1 FROM public.recruiter_followers rf2, ctx WHERE rf2.recruiter_user_id = fp.author_id AND rf2.candidate_id = ctx.uid
            ) END,
            'is_liked', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN false ELSE EXISTS (
              SELECT 1 FROM public.feed_post_likes fpl, ctx WHERE fpl.post_id = fp.id AND fpl.user_id = ctx.uid
            ) END
          )) AS row_json
        FROM public.feed_posts fp
        JOIN public.organizations o ON o.id = fp.organization_id
        LEFT JOIN public.profiles pr ON pr.id = fp.author_id
        LEFT JOIN public.org_members om ON om.organization_id = fp.organization_id AND om.user_id = fp.author_id
        LEFT JOIN public.jobs jb ON jb.id = fp.job_id
        WHERE fp.is_published = true AND o.kyc_status <> 'suspended'
        ORDER BY fp.created_at DESC
        LIMIT 20
      ) sub
    ), '[]'::jsonb)
  );
$$;

REVOKE ALL ON FUNCTION public.get_following_feed(int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_following_feed(int) TO anon, authenticated;

-- 6. Enriched Public Recruiters Directory RPC (real names, jobs count, posts count, follow state)
CREATE OR REPLACE FUNCTION public.get_discover_recruiters(p_limit int DEFAULT 30)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH ctx AS (
    SELECT (SELECT auth.uid()) AS uid
  )
  SELECT COALESCE((
    SELECT jsonb_agg(sub.row_json ORDER BY sub.followers_count DESC, sub.id ASC)
    FROM (
      SELECT
        om.id,
        om.followers_count,
        (to_jsonb(om.*) || jsonb_build_object(
          'profiles', jsonb_build_object('full_name', pr.full_name, 'avatar_url', pr.avatar_url),
          'organizations', jsonb_build_object('name', o.name, 'kyc_status', o.kyc_status),
          'active_jobs_count', (SELECT count(*) FROM public.jobs j WHERE j.posted_by = om.user_id AND j.status = 'active'),
          'posts_count', (SELECT count(*) FROM public.feed_posts fp WHERE fp.author_id = om.user_id AND fp.is_published = true),
          'is_following', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN false ELSE EXISTS (
            SELECT 1 FROM public.recruiter_followers rf, ctx WHERE rf.recruiter_user_id = om.user_id AND rf.candidate_id = ctx.uid
          ) END
        )) AS row_json
      FROM public.org_members om
      JOIN public.organizations o ON o.id = om.organization_id
      LEFT JOIN public.profiles pr ON pr.id = om.user_id
      WHERE om.is_public_recruiter = true AND om.status = 'active' AND o.kyc_status <> 'suspended'
      ORDER BY om.followers_count DESC, om.id ASC
      LIMIT LEAST(50, GREATEST(5, COALESCE(p_limit, 30)))
    ) sub
  ), '[]'::jsonb);
$$;

REVOKE ALL ON FUNCTION public.get_discover_recruiters(int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_discover_recruiters(int) TO anon, authenticated;

-- 7. Single-Recruiter VCard Profile, Active Jobs & Hiring Posts RPC
CREATE OR REPLACE FUNCTION public.get_recruiter_vcard_details(p_recruiter_user_id uuid)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH ctx AS (
    SELECT (SELECT auth.uid()) AS uid
  )
  SELECT COALESCE((
    SELECT jsonb_build_object(
      'vcard', (to_jsonb(om.*) || jsonb_build_object(
        'profiles', jsonb_build_object('full_name', pr.full_name, 'avatar_url', pr.avatar_url),
        'organizations', to_jsonb(o.*)
      )),
      'is_following_recruiter', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN false ELSE EXISTS (
        SELECT 1 FROM public.recruiter_followers rf, ctx WHERE rf.recruiter_user_id = om.user_id AND rf.candidate_id = ctx.uid
      ) END,
      'is_following_org', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN false ELSE EXISTS (
        SELECT 1 FROM public.org_followers ofl, ctx WHERE ofl.organization_id = om.organization_id AND ofl.user_id = ctx.uid
      ) END,
      'jobs', COALESCE((
        SELECT jsonb_agg((to_jsonb(j.*) || jsonb_build_object('organizations', to_jsonb(o.*))) ORDER BY j.published_at DESC)
        FROM public.jobs j
        WHERE (j.posted_by = om.user_id OR j.organization_id = om.organization_id) AND j.status = 'active'
      ), '[]'::jsonb),
      'posts', COALESCE((
        SELECT jsonb_agg(
          (to_jsonb(fp.*) || jsonb_build_object(
            'author_name', COALESCE(pr.full_name, 'Recruiter'),
            'author_designation', COALESCE(om.designation, 'Talent Lead'),
            'org_name', o.name,
            'org_kyc_status', o.kyc_status,
            'job_title', jb.title,
            'is_liked', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN false ELSE EXISTS (
              SELECT 1 FROM public.feed_post_likes fpl, ctx WHERE fpl.post_id = fp.id AND fpl.user_id = ctx.uid
            ) END
          ))
          ORDER BY fp.is_pinned DESC, fp.created_at DESC
        )
        FROM public.feed_posts fp
        LEFT JOIN public.jobs jb ON jb.id = fp.job_id
        WHERE fp.author_id = om.user_id AND fp.is_published = true
      ), '[]'::jsonb)
    )
    FROM public.org_members om
    JOIN public.organizations o ON o.id = om.organization_id
    LEFT JOIN public.profiles pr ON pr.id = om.user_id
    WHERE om.user_id = p_recruiter_user_id AND om.status = 'active'
    ORDER BY om.id ASC
    LIMIT 1
  ), '{}'::jsonb);
$$;

REVOKE ALL ON FUNCTION public.get_recruiter_vcard_details(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_recruiter_vcard_details(uuid) TO anon, authenticated;

-- 8. Recruiter Org Feed & Follower Stats RPC (for Recruiter Dashboard & Social Tab)
CREATE OR REPLACE FUNCTION public.get_recruiter_org_feed_and_followers(p_org_id bigint)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH ctx AS (
    SELECT
      (SELECT auth.uid()) AS uid,
      ((SELECT private.is_org_member(p_org_id)) OR (SELECT private.is_admin())) AS allowed
  )
  SELECT jsonb_build_object(
    'org_followers_count', CASE WHEN (SELECT allowed FROM ctx) THEN COALESCE((SELECT followers_count FROM public.organizations WHERE id = p_org_id), 0) ELSE 0 END,
    'my_followers_count', CASE WHEN (SELECT allowed FROM ctx) THEN COALESCE((SELECT followers_count FROM public.org_members, ctx WHERE organization_id = p_org_id AND user_id = ctx.uid LIMIT 1), 0) ELSE 0 END,
    'posts', CASE WHEN (SELECT allowed FROM ctx) THEN COALESCE((
      SELECT jsonb_agg(
        (to_jsonb(fp.*) || jsonb_build_object(
          'author_name', COALESCE(pr.full_name, 'Recruiter'),
          'author_designation', COALESCE(om.designation, 'Talent Lead'),
          'org_name', o.name,
          'org_kyc_status', o.kyc_status,
          'job_title', jb.title
        ))
        ORDER BY fp.is_pinned DESC, fp.created_at DESC
      )
      FROM public.feed_posts fp
      JOIN public.organizations o ON o.id = fp.organization_id
      LEFT JOIN public.profiles pr ON pr.id = fp.author_id
      LEFT JOIN public.org_members om ON om.organization_id = fp.organization_id AND om.user_id = fp.author_id
      LEFT JOIN public.jobs jb ON jb.id = fp.job_id
      WHERE fp.organization_id = p_org_id
    ), '[]'::jsonb) ELSE '[]'::jsonb END
  );
$$;

REVOKE ALL ON FUNCTION public.get_recruiter_org_feed_and_followers(bigint) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_recruiter_org_feed_and_followers(bigint) TO authenticated;
