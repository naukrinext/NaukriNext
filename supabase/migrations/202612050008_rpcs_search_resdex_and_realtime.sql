-- 0008_rpcs_search_resdex_and_realtime.sql
-- High-performance RPCs (Job Search, Apply, ATS Transitions, Resdex, Atomic Credits, Admin Governance) & Realtime

-- 1. Switch Active Role Safely (only to roles user actually holds)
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

-- 2. Recruiter Organization Onboarding (creates org, owner seat, trial credits, assigns recruiter role)
CREATE OR REPLACE FUNCTION public.onboard_recruiter_organization(
  p_name text,
  p_legal_name text,
  p_website_url text,
  p_official_domain text,
  p_is_agency boolean,
  p_company_type text,
  p_industry_name text,
  p_headcount_range text,
  p_hq_city text,
  p_about text,
  p_designation text DEFAULT 'Talent Acquisition Lead'
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  new_org_id bigint;
  base_slug text;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  base_slug := regexp_replace(lower(trim(p_name)), '[^a-z0-9]+', '-', 'g') || '-' || substr(gen_random_uuid()::text, 1, 6);

  INSERT INTO public.organizations (
    slug, name, legal_name, website_url, official_domain, is_agency,
    company_type, industry_name, headcount_range, hq_city, about,
    kyc_status, created_by
  ) VALUES (
    base_slug, trim(p_name), COALESCE(p_legal_name, trim(p_name)),
    p_website_url, lower(trim(COALESCE(p_official_domain, ''))),
    COALESCE(p_is_agency, false), COALESCE(p_company_type, 'startup'),
    COALESCE(p_industry_name, 'IT Services & Consulting'), COALESCE(p_headcount_range, '11-50'),
    COALESCE(p_hq_city, 'Bengaluru'), COALESCE(p_about, ''),
    'pending', uid
  )
  RETURNING id INTO new_org_id;

  INSERT INTO public.org_members (
    organization_id, user_id, org_role, designation, is_public_recruiter, status
  ) VALUES (
    new_org_id, uid, 'owner', COALESCE(NULLIF(trim(p_designation), ''), 'Talent Acquisition Lead'), true, 'active'
  );

  INSERT INTO public.user_roles (user_id, role)
  VALUES (uid, 'recruiter')
  ON CONFLICT (user_id, role) DO NOTHING;

  UPDATE public.profiles SET active_role = 'recruiter' WHERE id = uid;

  -- Starter trial credits so recruiter can immediately test posting, Resdex, and NVites
  INSERT INTO public.credit_ledger (organization_id, credit_type, delta, balance_after, reference_type, reference_id, actor_id, note)
  VALUES
    (new_org_id, 'job_post', 5, 5, 'onboarding_grant', new_org_id::text, uid, 'Welcome Trial Job Credits'),
    (new_org_id, 'hot_vacancy', 1, 1, 'onboarding_grant', new_org_id::text, uid, 'Welcome Hot Vacancy Credit'),
    (new_org_id, 'resdex_unlock', 20, 20, 'onboarding_grant', new_org_id::text, uid, 'Welcome Resdex Unlock Credits'),
    (new_org_id, 'nvite', 30, 30, 'onboarding_grant', new_org_id::text, uid, 'Welcome NVite Credits'),
    (new_org_id, 'ai_match', 25, 25, 'onboarding_grant', new_org_id::text, uid, 'Welcome AI REX Match Credits');

  RETURN new_org_id;
END;
$$;

-- 3. Post Job with Atomic Credit Debit & Automated Anti-Fraud Risk Scoring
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
  p_screening_questions jsonb DEFAULT '[]'::jsonb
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
  target_status text := 'active';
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

  -- Lock org row to serialize credit deductions safely
  PERFORM id FROM public.organizations WHERE id = p_org_id FOR UPDATE;
  SELECT COALESCE(
    (SELECT balance_after FROM public.credit_ledger WHERE organization_id = p_org_id AND credit_type = credit_needed ORDER BY id DESC LIMIT 1),
    0
  ) INTO cur_bal;

  IF cur_bal < 1 THEN
    RAISE EXCEPTION 'Insufficient % credits. Please upgrade or top up credits.', credit_needed;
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

  IF risk_score >= 50 OR org_rec.kyc_status IN ('unverified', 'rejected') THEN
    target_status := 'pending_moderation';
  END IF;

  INSERT INTO public.jobs (
    slug, organization_id, client_org_name, posted_by, title,
    department_name, industry_name, role_category, job_type, employment_type,
    work_mode, exp_min_months, exp_max_months, salary_min, salary_max,
    salary_currency, hide_salary, openings_count, city_names,
    must_have_skills, good_to_have_skills, description_md, responsibilities_md,
    perks, diversity_tags, notice_period_max_days, buyout_supported,
    blind_hiring, external_apply_url, walkin_details, status,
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
    COALESCE(p_description_md, ''),
    COALESCE(p_responsibilities_md, ''),
    COALESCE(p_perks, ARRAY[]::text[]),
    COALESCE(p_diversity_tags, ARRAY[]::text[]),
    COALESCE(p_notice_period_max_days, 90),
    COALESCE(p_buyout_supported, false),
    COALESCE(p_blind_hiring, false),
    p_external_apply_url,
    COALESCE(p_walkin_details, '{}'::jsonb),
    target_status,
    risk_score,
    risk_flags
  )
  RETURNING id INTO new_job_id;

  -- Insert screening questions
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

  INSERT INTO public.credit_ledger (
    organization_id, credit_type, delta, balance_after, reference_type, reference_id, actor_id, note
  ) VALUES (
    p_org_id, credit_needed, -1, cur_bal - 1, 'job_post', new_job_id::text, uid, 'Posted job: ' || trim(p_title)
  );

  -- Notify followers if active immediately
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

-- 4. Naukri-Exact Job Search with Keyset Cursor Pagination & Blocked Company Exclusion
CREATE OR REPLACE FUNCTION public.search_jobs_cursor(
  p_query text DEFAULT NULL,
  p_city text DEFAULT NULL,
  p_exp_months int DEFAULT NULL,
  p_work_modes text[] DEFAULT NULL,
  p_salary_min numeric DEFAULT NULL,
  p_hide_undisclosed boolean DEFAULT false,
  p_freshness_days int DEFAULT NULL,
  p_industries text[] DEFAULT NULL,
  p_departments text[] DEFAULT NULL,
  p_company_types text[] DEFAULT NULL,
  p_job_types text[] DEFAULT NULL,
  p_notice_max_days int DEFAULT NULL,
  p_buyout_only boolean DEFAULT false,
  p_sort text DEFAULT 'date',
  p_cursor_published_at timestamptz DEFAULT NULL,
  p_cursor_id bigint DEFAULT NULL,
  p_limit int DEFAULT 20
)
RETURNS TABLE (
  id bigint,
  slug text,
  organization_id bigint,
  company_name text,
  company_logo_url text,
  company_rating numeric,
  company_reviews_count int,
  company_type text,
  company_kyc_status text,
  company_is_agency boolean,
  avg_response_hours numeric,
  response_rate_pct numeric,
  client_org_name text,
  posted_by uuid,
  title text,
  department_name text,
  industry_name text,
  role_category text,
  job_type text,
  employment_type text,
  work_mode text,
  exp_min_months int,
  exp_max_months int,
  salary_min numeric,
  salary_max numeric,
  salary_currency text,
  hide_salary boolean,
  openings_count int,
  city_names text[],
  must_have_skills text[],
  good_to_have_skills text[],
  description_md text,
  perks text[],
  diversity_tags text[],
  notice_period_max_days int,
  buyout_supported boolean,
  blind_hiring boolean,
  applicants_count int,
  views_count int,
  last_recruiter_activity_at timestamptz,
  published_at timestamptz,
  is_saved boolean,
  has_applied boolean,
  relevance_rank real
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH current_ctx AS (
    SELECT (SELECT auth.uid()) AS uid
  ),
  parsed_q AS (
    SELECT
      CASE WHEN NULLIF(trim(p_query), '') IS NOT NULL
        THEN websearch_to_tsquery('english', trim(p_query))
        ELSE NULL::tsquery
      END AS tsq,
      NULLIF(trim(p_query), '') AS raw_q
  )
  SELECT
    j.id,
    j.slug,
    j.organization_id,
    CASE WHEN j.job_type = 'confidential' THEN 'Confidential Hiring Client' ELSE o.name END AS company_name,
    CASE WHEN j.job_type = 'confidential' THEN NULL ELSE o.logo_url END AS company_logo_url,
    o.avg_rating AS company_rating,
    o.reviews_count AS company_reviews_count,
    o.company_type,
    o.kyc_status AS company_kyc_status,
    o.is_agency AS company_is_agency,
    o.avg_response_hours,
    o.response_rate_pct,
    j.client_org_name,
    j.posted_by,
    j.title,
    j.department_name,
    j.industry_name,
    j.role_category,
    j.job_type,
    j.employment_type,
    j.work_mode,
    j.exp_min_months,
    j.exp_max_months,
    j.salary_min,
    j.salary_max,
    j.salary_currency,
    j.hide_salary,
    j.openings_count,
    j.city_names,
    j.must_have_skills,
    j.good_to_have_skills,
    j.description_md,
    j.perks,
    j.diversity_tags,
    j.notice_period_max_days,
    j.buyout_supported,
    j.blind_hiring,
    j.applicants_count,
    j.views_count,
    j.last_recruiter_activity_at,
    j.published_at,
    CASE WHEN ctx.uid IS NULL THEN false ELSE EXISTS (SELECT 1 FROM public.saved_jobs sj WHERE sj.candidate_id = ctx.uid AND sj.job_id = j.id) END AS is_saved,
    CASE WHEN ctx.uid IS NULL THEN false ELSE EXISTS (SELECT 1 FROM public.job_applications ja WHERE ja.candidate_id = ctx.uid AND ja.job_id = j.id) END AS has_applied,
    CASE WHEN pq.tsq IS NOT NULL THEN ts_rank(j.search_vector, pq.tsq) ELSE 1.0::real END AS relevance_rank
  FROM public.jobs j
  JOIN public.organizations o ON o.id = j.organization_id
  CROSS JOIN current_ctx ctx
  CROSS JOIN parsed_q pq
  WHERE j.status = 'active'
    AND o.kyc_status <> 'suspended'
    AND (
      ctx.uid IS NULL OR NOT EXISTS (
        SELECT 1 FROM public.blocked_companies bc
        WHERE bc.candidate_id = ctx.uid
          AND (bc.organization_id = o.id OR lower(o.name) LIKE '%' || lower(bc.blocked_term) || '%' OR lower(o.official_domain) = lower(bc.blocked_term))
      )
    )
    AND (
      pq.raw_q IS NULL
      OR j.search_vector @@ pq.tsq
      OR lower(j.title) LIKE '%' || lower(pq.raw_q) || '%'
      OR lower(o.name) LIKE '%' || lower(pq.raw_q) || '%'
    )
    AND (NULLIF(trim(p_city), '') IS NULL OR EXISTS (SELECT 1 FROM unnest(j.city_names) c WHERE lower(c) LIKE '%' || lower(trim(p_city)) || '%'))
    AND (p_exp_months IS NULL OR (j.exp_min_months <= p_exp_months AND j.exp_max_months >= p_exp_months))
    AND (p_work_modes IS NULL OR array_length(p_work_modes, 1) IS NULL OR j.work_mode = ANY(p_work_modes))
    AND (p_salary_min IS NULL OR j.salary_max >= p_salary_min OR j.salary_max = 0)
    AND (NOT COALESCE(p_hide_undisclosed, false) OR (NOT j.hide_salary AND j.salary_max > 0))
    AND (p_freshness_days IS NULL OR j.published_at >= now() - make_interval(days => p_freshness_days))
    AND (p_industries IS NULL OR array_length(p_industries, 1) IS NULL OR j.industry_name = ANY(p_industries))
    AND (p_departments IS NULL OR array_length(p_departments, 1) IS NULL OR j.department_name = ANY(p_departments))
    AND (p_company_types IS NULL OR array_length(p_company_types, 1) IS NULL OR o.company_type = ANY(p_company_types))
    AND (p_job_types IS NULL OR array_length(p_job_types, 1) IS NULL OR j.job_type = ANY(p_job_types))
    AND (p_notice_max_days IS NULL OR j.notice_period_max_days >= p_notice_max_days)
    AND (NOT COALESCE(p_buyout_only, false) OR j.buyout_supported = true)
    AND (
      p_cursor_published_at IS NULL
      OR (j.published_at, j.id) < (p_cursor_published_at, p_cursor_id)
    )
  ORDER BY
    CASE WHEN j.job_type = 'hot_vacancy' THEN 0 ELSE 1 END,
    CASE WHEN p_sort = 'salary_desc' THEN j.salary_max ELSE 0 END DESC,
    CASE WHEN p_sort = 'rating_desc' THEN o.avg_rating ELSE 0 END DESC,
    CASE WHEN p_sort = 'relevance' AND pq.tsq IS NOT NULL THEN ts_rank(j.search_vector, pq.tsq) ELSE 0 END DESC,
    j.published_at DESC,
    j.id DESC
  LIMIT LEAST(50, GREATEST(1, COALESCE(p_limit, 20)));
$$;

-- 5. Atomic Submit Job Application (Knockout Screening + Match Breakdown + Priority Applicant)
CREATE OR REPLACE FUNCTION public.submit_job_application(
  p_job_id bigint,
  p_resume_id bigint DEFAULT NULL,
  p_cover_note text DEFAULT '',
  p_screening_answers jsonb DEFAULT '[]'::jsonb,
  p_use_priority boolean DEFAULT false,
  p_source_channel text DEFAULT 'organic'
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  job_rec record;
  cp_rec record;
  res_path text;
  cand_skills_arr text[];
  matched_skills text[] := ARRAY[]::text[];
  missing_skills text[] := ARRAY[]::text[];
  sk text;
  skill_score int := 40;
  exp_score int := 20;
  loc_score int := 15;
  notice_score int := 15;
  total_match int := 0;
  knockout_ok boolean := true;
  q_rec record;
  ans_item jsonb;
  ans_val text;
  use_prio boolean := false;
  new_app_id bigint;
  init_stage text := 'applied';
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  SELECT * INTO job_rec FROM public.jobs WHERE id = p_job_id AND status = 'active';
  IF NOT FOUND THEN RAISE EXCEPTION 'Job is no longer active'; END IF;

  IF EXISTS (SELECT 1 FROM public.job_applications WHERE job_id = p_job_id AND candidate_id = uid) THEN
    RAISE EXCEPTION 'You have already applied to this job';
  END IF;

  SELECT * INTO cp_rec FROM public.candidate_profiles WHERE user_id = uid;
  IF NOT FOUND THEN
    INSERT INTO public.candidate_profiles (user_id) VALUES (uid) RETURNING * INTO cp_rec;
  END IF;

  IF p_resume_id IS NOT NULL THEN
    SELECT storage_path INTO res_path FROM public.candidate_resumes WHERE id = p_resume_id AND user_id = uid;
  ELSE
    SELECT id, storage_path INTO p_resume_id, res_path
    FROM public.candidate_resumes WHERE user_id = uid ORDER BY is_default DESC, id DESC LIMIT 1;
  END IF;

  -- Evaluate knockout screening questions
  FOR q_rec IN SELECT * FROM public.job_screening_questions WHERE job_id = p_job_id AND is_knockout = true
  LOOP
    ans_val := NULL;
    FOR ans_item IN SELECT * FROM jsonb_array_elements(COALESCE(p_screening_answers, '[]'::jsonb))
    LOOP
      IF (ans_item ->> 'question_id')::bigint = q_rec.id THEN
        ans_val := ans_item ->> 'answer';
      END IF;
    END LOOP;
    IF q_rec.expected_rule ? 'expected' AND lower(COALESCE(ans_val, '')) <> lower(q_rec.expected_rule ->> 'expected') THEN
      knockout_ok := false;
    END IF;
  END LOOP;

  IF NOT knockout_ok THEN
    init_stage := 'auto_filtered';
  END IF;

  -- Match Breakdown Calculation
  SELECT COALESCE(array_agg(lower(skill_name)), ARRAY[]::text[]) INTO cand_skills_arr
  FROM public.candidate_skills WHERE user_id = uid;

  IF COALESCE(array_length(job_rec.must_have_skills, 1), 0) > 0 THEN
    FOREACH sk IN ARRAY job_rec.must_have_skills LOOP
      IF lower(sk) = ANY(cand_skills_arr) OR lower(cp_rec.skills_flat) LIKE '%' || lower(sk) || '%' THEN
        matched_skills := array_append(matched_skills, sk);
      ELSE
        missing_skills := array_append(missing_skills, sk);
      END IF;
    END LOOP;
    skill_score := round((COALESCE(array_length(matched_skills, 1), 0)::numeric / GREATEST(1, array_length(job_rec.must_have_skills, 1))) * 50)::int;
  ELSE
    skill_score := 42;
  END IF;

  IF cp_rec.total_experience_months BETWEEN job_rec.exp_min_months AND job_rec.exp_max_months THEN
    exp_score := 25;
  ELSIF cp_rec.total_experience_months > job_rec.exp_max_months THEN
    exp_score := 18;
  ELSE
    exp_score := 10;
  END IF;

  IF cp_rec.notice_period_days <= job_rec.notice_period_max_days OR (cp_rec.notice_buyout_negotiable AND job_rec.buyout_supported) THEN
    notice_score := 15;
  ELSE
    notice_score := 5;
  END IF;

  IF job_rec.work_mode = 'wfh' OR cp_rec.open_to_relocate OR lower(cp_rec.current_city_name) = ANY(SELECT lower(x) FROM unnest(job_rec.city_names) x) THEN
    loc_score := 10;
  ELSE
    loc_score := 4;
  END IF;

  total_match := LEAST(100, GREATEST(25, skill_score + exp_score + notice_score + loc_score));

  -- FastForward Priority Applicant credit debit
  IF COALESCE(p_use_priority, false) AND cp_rec.priority_credits > 0 THEN
    UPDATE public.candidate_profiles SET priority_credits = priority_credits - 1 WHERE user_id = uid;
    use_prio := true;
  END IF;

  INSERT INTO public.job_applications (
    job_id, candidate_id, organization_id, resume_id, resume_storage_path,
    cover_note, screening_answers, knockout_passed, is_priority_applicant,
    match_score, match_breakdown, stage, source_channel
  ) VALUES (
    p_job_id, uid, job_rec.organization_id, p_resume_id, res_path,
    COALESCE(p_cover_note, ''), COALESCE(p_screening_answers, '[]'::jsonb), knockout_ok, use_prio,
    total_match,
    jsonb_build_object(
      'matched_skills', matched_skills,
      'missing_skills', missing_skills,
      'skill_score', skill_score,
      'exp_score', exp_score,
      'notice_score', notice_score,
      'loc_score', loc_score
    ),
    init_stage,
    COALESCE(p_source_channel, 'organic')
  )
  RETURNING id INTO new_app_id;

  INSERT INTO public.application_events (application_id, from_stage, to_stage, actor_id, actor_role, note, is_candidate_visible)
  VALUES (
    new_app_id,
    NULL,
    init_stage,
    uid,
    'seeker',
    CASE WHEN knockout_ok THEN 'Application submitted' ELSE 'Application did not pass automatic knockout criteria' END,
    true
  );

  UPDATE public.jobs SET applicants_count = applicants_count + 1 WHERE id = p_job_id;

  -- Mark NVite accepted if any existed
  UPDATE public.nvites SET status = 'accepted', responded_at = now()
  WHERE job_id = p_job_id AND candidate_id = uid AND status IN ('sent', 'opened');

  -- Notify recruiter
  IF job_rec.posted_by IS NOT NULL THEN
    INSERT INTO public.notifications (user_id, type, title, body, action_route, payload)
    VALUES (
      job_rec.posted_by,
      'new_application',
      'New applicant for ' || job_rec.title,
      'Match score ' || total_match || '%' || CASE WHEN use_prio THEN ' (Priority Applicant)' ELSE '' END,
      '/recruiter/ats/' || p_job_id::text,
      jsonb_build_object('job_id', p_job_id, 'application_id', new_app_id)
    );
  END IF;

  RETURN new_app_id;
END;
$$;

-- 6. ATS Stage Transition & Authentic Activity Pulse
CREATE OR REPLACE FUNCTION public.transition_application_stage(
  p_application_id bigint,
  p_to_stage text,
  p_note text DEFAULT '',
  p_rejection_code text DEFAULT NULL,
  p_rejection_note text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  app_rec record;
  job_title text;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  SELECT * INTO app_rec FROM public.job_applications WHERE id = p_application_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Application not found'; END IF;

  -- Candidate can only withdraw own application; recruiters can transition within their org
  IF p_to_stage = 'withdrawn' AND app_rec.candidate_id = uid THEN
    NULL;
  ELSIF NOT (SELECT private.is_org_member(app_rec.organization_id)) THEN
    RAISE EXCEPTION 'Unauthorized stage transition';
  END IF;

  SELECT title INTO job_title FROM public.jobs WHERE id = app_rec.job_id;

  UPDATE public.job_applications
  SET stage = p_to_stage,
      viewed_at = CASE WHEN p_to_stage = 'viewed' AND viewed_at IS NULL THEN now() ELSE viewed_at END,
      downloaded_at = CASE WHEN p_to_stage = 'downloaded' AND downloaded_at IS NULL THEN now() ELSE downloaded_at END,
      rejection_feedback_code = COALESCE(p_rejection_code, rejection_feedback_code),
      rejection_feedback_note = COALESCE(p_rejection_note, rejection_feedback_note),
      last_stage_changed_at = now()
  WHERE id = p_application_id;

  IF p_to_stage <> 'withdrawn' THEN
    UPDATE public.jobs SET last_recruiter_activity_at = now() WHERE id = app_rec.job_id;
  END IF;

  INSERT INTO public.application_events (application_id, from_stage, to_stage, actor_id, actor_role, note, is_candidate_visible)
  VALUES (
    p_application_id,
    app_rec.stage,
    p_to_stage,
    uid,
    CASE WHEN app_rec.candidate_id = uid THEN 'seeker' ELSE 'recruiter' END,
    COALESCE(NULLIF(trim(p_note), ''), 'Moved from ' || app_rec.stage || ' to ' || p_to_stage),
    true
  );

  IF app_rec.candidate_id <> uid THEN
    INSERT INTO public.notifications (user_id, type, title, body, action_route, payload)
    VALUES (
      app_rec.candidate_id,
      'application_status',
      'Application update: ' || COALESCE(job_title, 'Role'),
      'Your status moved to ' || replace(initcap(replace(p_to_stage, '_', ' ')), 'Hr', 'HR'),
      '/seeker/applications',
      jsonb_build_object('application_id', p_application_id, 'stage', p_to_stage)
    );
  END IF;
END;
$$;

-- 7. Resdex Candidate Search RPC (Respects Stealth, Blocked Companies & Masks PII unless Unlocked!)
CREATE OR REPLACE FUNCTION public.search_resdex_candidates(
  p_org_id bigint,
  p_query text DEFAULT NULL,
  p_must_skills text[] DEFAULT NULL,
  p_exp_min_months int DEFAULT NULL,
  p_exp_max_months int DEFAULT NULL,
  p_ctc_max numeric DEFAULT NULL,
  p_notice_max_days int DEFAULT NULL,
  p_serving_notice_only boolean DEFAULT false,
  p_buyout_only boolean DEFAULT false,
  p_active_days int DEFAULT NULL,
  p_city text DEFAULT NULL,
  p_tier1_only boolean DEFAULT false,
  p_verified_skill_only boolean DEFAULT false,
  p_has_video_only boolean DEFAULT false,
  p_limit int DEFAULT 25
)
RETURNS TABLE (
  user_id uuid,
  display_name text,
  headline text,
  current_designation text,
  current_company text,
  total_experience_months int,
  current_ctc_amount numeric,
  expected_ctc_amount numeric,
  notice_period_days int,
  is_serving_notice boolean,
  last_working_day date,
  notice_buyout_negotiable boolean,
  current_city_name text,
  preferred_city_names text[],
  skills_flat text,
  completeness_score smallint,
  is_spotlight_active boolean,
  has_video_intro boolean,
  has_verified_badge boolean,
  is_tier1_edu boolean,
  profile_refreshed_at timestamptz,
  is_unlocked boolean,
  unlocked_email text,
  unlocked_phone text,
  relevance_score real
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH auth_check AS (
    SELECT
      (SELECT auth.uid()) AS uid,
      (SELECT private.is_org_member(p_org_id)) AS allowed
  ),
  org_info AS (
    SELECT id, lower(name) AS org_name_l, lower(official_domain) AS org_dom_l
    FROM public.organizations WHERE id = p_org_id
  ),
  parsed_q AS (
    SELECT CASE WHEN NULLIF(trim(p_query), '') IS NOT NULL
      THEN websearch_to_tsquery('english', trim(p_query))
      ELSE NULL::tsquery END AS tsq,
      NULLIF(trim(p_query), '') AS raw_q
  )
  SELECT
    cp.user_id,
    CASE WHEN unlocked.is_unlk OR NOT cp.mask_contact_details
      THEN p.full_name
      ELSE split_part(p.full_name, ' ', 1) || ' ***'
    END AS display_name,
    cp.headline,
    cp.current_designation,
    cp.current_company,
    cp.total_experience_months,
    cp.current_ctc_amount,
    cp.expected_ctc_amount,
    cp.notice_period_days,
    cp.is_serving_notice,
    cp.last_working_day,
    cp.notice_buyout_negotiable,
    cp.current_city_name,
    cp.preferred_city_names,
    cp.skills_flat,
    cp.completeness_score,
    cp.is_spotlight_active,
    (cp.video_intro_path IS NOT NULL) AS has_video_intro,
    EXISTS (SELECT 1 FROM public.candidate_skills cs WHERE cs.user_id = cp.user_id AND cs.is_verified_badge = true) AS has_verified_badge,
    EXISTS (SELECT 1 FROM public.candidate_educations ce WHERE ce.user_id = cp.user_id AND ce.is_tier1_institute = true) AS is_tier1_edu,
    cp.profile_refreshed_at,
    unlocked.is_unlk AS is_unlocked,
    CASE WHEN unlocked.is_unlk THEN p.email ELSE NULL END AS unlocked_email,
    CASE WHEN unlocked.is_unlk THEN p.phone ELSE NULL END AS unlocked_phone,
    CASE WHEN pq.tsq IS NOT NULL THEN ts_rank(cp.search_vector, pq.tsq) ELSE 1.0::real END AS relevance_score
  FROM public.candidate_profiles cp
  JOIN public.profiles p ON p.id = cp.user_id
  CROSS JOIN auth_check ac
  CROSS JOIN org_info oi
  CROSS JOIN parsed_q pq
  CROSS JOIN LATERAL (
    SELECT EXISTS (
      SELECT 1 FROM public.resdex_unlocks ru
      WHERE ru.organization_id = p_org_id AND ru.candidate_id = cp.user_id AND ru.expires_at > now()
    ) AS is_unlk
  ) unlocked
  WHERE ac.allowed = true
    AND p.account_status = 'active'
    AND cp.visibility_mode <> 'stealth'
    AND cp.job_search_status <> 'not_looking'
    -- Strictly exclude candidates who blocked this organization!
    AND NOT EXISTS (
      SELECT 1 FROM public.blocked_companies bc
      WHERE bc.candidate_id = cp.user_id
        AND (
          bc.organization_id = oi.id
          OR oi.org_name_l LIKE '%' || lower(bc.blocked_term) || '%'
          OR (oi.org_dom_l <> '' AND oi.org_dom_l = lower(bc.blocked_term))
        )
    )
    AND (
      pq.raw_q IS NULL
      OR cp.search_vector @@ pq.tsq
      OR lower(cp.headline) LIKE '%' || lower(pq.raw_q) || '%'
      OR lower(cp.skills_flat) LIKE '%' || lower(pq.raw_q) || '%'
    )
    AND (
      p_must_skills IS NULL OR array_length(p_must_skills, 1) IS NULL
      OR NOT EXISTS (
        SELECT 1 FROM unnest(p_must_skills) req
        WHERE lower(cp.skills_flat) NOT LIKE '%' || lower(req) || '%'
      )
    )
    AND (p_exp_min_months IS NULL OR cp.total_experience_months >= p_exp_min_months)
    AND (p_exp_max_months IS NULL OR cp.total_experience_months <= p_exp_max_months)
    AND (p_ctc_max IS NULL OR cp.current_ctc_amount <= p_ctc_max)
    AND (p_notice_max_days IS NULL OR cp.notice_period_days <= p_notice_max_days)
    AND (NOT COALESCE(p_serving_notice_only, false) OR cp.is_serving_notice = true)
    AND (NOT COALESCE(p_buyout_only, false) OR cp.notice_buyout_negotiable = true)
    AND (p_active_days IS NULL OR cp.profile_refreshed_at >= now() - make_interval(days => p_active_days))
    AND (NULLIF(trim(p_city), '') IS NULL OR lower(cp.current_city_name) LIKE '%' || lower(trim(p_city)) || '%' OR EXISTS (SELECT 1 FROM unnest(cp.preferred_city_names) pc WHERE lower(pc) LIKE '%' || lower(trim(p_city)) || '%'))
    AND (NOT COALESCE(p_tier1_only, false) OR EXISTS (SELECT 1 FROM public.candidate_educations ce WHERE ce.user_id = cp.user_id AND ce.is_tier1_institute = true))
    AND (NOT COALESCE(p_verified_skill_only, false) OR EXISTS (SELECT 1 FROM public.candidate_skills cs WHERE cs.user_id = cp.user_id AND cs.is_verified_badge = true))
    AND (NOT COALESCE(p_has_video_only, false) OR cp.video_intro_path IS NOT NULL)
  ORDER BY
    cp.is_spotlight_active DESC,
    relevance_score DESC,
    cp.completeness_score DESC,
    cp.profile_refreshed_at DESC
  LIMIT LEAST(50, GREATEST(1, COALESCE(p_limit, 25)));
$$;

-- 8. Atomic Resdex Contact Unlock (1 Credit / 30-day team deduplication)
CREATE OR REPLACE FUNCTION public.unlock_resdex_candidate(p_org_id bigint, p_candidate_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  already_unlocked boolean;
  cur_bal int;
  cand_email text;
  cand_phone text;
  cand_name text;
  org_name text;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF NOT (SELECT private.is_org_member(p_org_id)) THEN
    RAISE EXCEPTION 'Unauthorized org access';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.resdex_unlocks
    WHERE organization_id = p_org_id AND candidate_id = p_candidate_id AND expires_at > now()
  ) INTO already_unlocked;

  IF NOT already_unlocked THEN
    PERFORM id FROM public.organizations WHERE id = p_org_id FOR UPDATE;
    SELECT COALESCE(
      (SELECT balance_after FROM public.credit_ledger WHERE organization_id = p_org_id AND credit_type = 'resdex_unlock' ORDER BY id DESC LIMIT 1),
      0
    ) INTO cur_bal;

    IF cur_bal < 1 THEN
      RAISE EXCEPTION 'Insufficient Resdex contact unlock credits';
    END IF;

    INSERT INTO public.resdex_unlocks (organization_id, candidate_id, unlocked_by)
    VALUES (p_org_id, p_candidate_id, uid)
    ON CONFLICT (organization_id, candidate_id) DO UPDATE
      SET unlocked_by = uid, unlocked_at = now(), expires_at = now() + interval '30 days';

    INSERT INTO public.credit_ledger (organization_id, credit_type, delta, balance_after, reference_type, reference_id, actor_id, note)
    VALUES (p_org_id, 'resdex_unlock', -1, cur_bal - 1, 'resdex_unlock', p_candidate_id::text, uid, 'Unlocked candidate contact');

    SELECT name INTO org_name FROM public.organizations WHERE id = p_org_id;
    INSERT INTO public.profile_views (candidate_id, organization_id, viewer_recruiter_id, source)
    VALUES (p_candidate_id, p_org_id, uid, 'resdex');

    INSERT INTO public.notifications (user_id, type, title, body, action_route)
    VALUES (p_candidate_id, 'profile_viewed', COALESCE(org_name, 'A recruiter') || ' unlocked your profile', 'A verified recruiter viewed your profile via Resdex', '/seeker/privacy');
  END IF;

  SELECT full_name, email, phone INTO cand_name, cand_email, cand_phone FROM public.profiles WHERE id = p_candidate_id;
  RETURN jsonb_build_object(
    'full_name', cand_name,
    'email', cand_email,
    'phone', cand_phone,
    'already_unlocked', already_unlocked
  );
END;
$$;

-- 9. Bulk Send NVites (Direct Job Invites) with Atomic Credit Check
CREATE OR REPLACE FUNCTION public.send_bulk_nvites(
  p_org_id bigint,
  p_job_id bigint,
  p_candidate_ids uuid[],
  p_message text
)
RETURNS int
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  cid uuid;
  cnt int := 0;
  cur_bal int;
  job_title text;
  org_name text;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF NOT (SELECT private.is_org_member(p_org_id)) THEN RAISE EXCEPTION 'Unauthorized'; END IF;

  SELECT title INTO job_title FROM public.jobs WHERE id = p_job_id AND organization_id = p_org_id;
  IF job_title IS NULL THEN RAISE EXCEPTION 'Job not found in org'; END IF;
  SELECT name INTO org_name FROM public.organizations WHERE id = p_org_id;

  PERFORM id FROM public.organizations WHERE id = p_org_id FOR UPDATE;
  SELECT COALESCE(
    (SELECT balance_after FROM public.credit_ledger WHERE organization_id = p_org_id AND credit_type = 'nvite' ORDER BY id DESC LIMIT 1),
    0
  ) INTO cur_bal;

  FOREACH cid IN ARRAY COALESCE(p_candidate_ids, ARRAY[]::uuid[]) LOOP
    IF NOT EXISTS (SELECT 1 FROM public.nvites WHERE job_id = p_job_id AND candidate_id = cid) THEN
      IF cur_bal - cnt < 1 THEN
        RAISE EXCEPTION 'Insufficient NVite credits after sending % invites', cnt;
      END IF;
      INSERT INTO public.nvites (job_id, organization_id, recruiter_id, candidate_id, nvite_type, message)
      VALUES (p_job_id, p_org_id, uid, cid, 'direct', COALESCE(p_message, 'We found your profile relevant for ' || job_title));
      INSERT INTO public.notifications (user_id, type, title, body, action_route, payload)
      VALUES (cid, 'nvite', 'New NVite from ' || org_name, 'Invited to apply for ' || job_title, '/seeker/inbox', jsonb_build_object('job_id', p_job_id));
      cnt := cnt + 1;
    END IF;
  END LOOP;

  IF cnt > 0 THEN
    INSERT INTO public.credit_ledger (organization_id, credit_type, delta, balance_after, reference_type, reference_id, actor_id, note)
    VALUES (p_org_id, 'nvite', -cnt, cur_bal - cnt, 'bulk_nvite', p_job_id::text, uid, 'Sent ' || cnt || ' NVites');
  END IF;

  RETURN cnt;
END;
$$;

-- 10. FastForward Recruiter Connection (Seeker initiates direct message to active recruiter)
CREATE OR REPLACE FUNCTION public.consume_recruiter_connect(
  p_org_id bigint,
  p_recruiter_id uuid,
  p_job_id bigint,
  p_message text
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  cur_credits int;
  conv_id bigint;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  SELECT recruiter_connect_credits INTO cur_credits FROM public.candidate_profiles WHERE user_id = uid FOR UPDATE;
  IF COALESCE(cur_credits, 0) < 1 THEN
    RAISE EXCEPTION 'No Recruiter Connection credits remaining';
  END IF;

  INSERT INTO public.conversations (organization_id, recruiter_id, candidate_id, job_id)
  VALUES (p_org_id, p_recruiter_id, uid, p_job_id)
  ON CONFLICT (organization_id, recruiter_id, candidate_id, job_id) DO UPDATE SET last_message_at = now()
  RETURNING id INTO conv_id;

  INSERT INTO public.messages (conversation_id, sender_id, message_type, body)
  VALUES (conv_id, uid, 'text', trim(p_message));

  UPDATE public.candidate_profiles SET recruiter_connect_credits = recruiter_connect_credits - 1 WHERE user_id = uid;
  RETURN conv_id;
END;
$$;

-- 11. Admin Governance RPCs (Strict Admin Guard + Immutable Audit Trail)
CREATE OR REPLACE FUNCTION public.admin_review_kyc(p_org_id bigint, p_decision text, p_note text DEFAULT '')
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  old_status text;
BEGIN
  IF NOT (SELECT private.has_admin_role(ARRAY['super_admin', 'admin', 'kyc_officer'])) THEN
    RAISE EXCEPTION 'Unauthorized: Admin KYC privilege required';
  END IF;
  IF p_decision NOT IN ('verified', 'rejected', 'suspended', 'pending') THEN
    RAISE EXCEPTION 'Invalid KYC decision';
  END IF;

  SELECT kyc_status INTO old_status FROM public.organizations WHERE id = p_org_id;
  UPDATE public.organizations
  SET kyc_status = p_decision,
      kyc_rejection_reason = CASE WHEN p_decision IN ('rejected', 'suspended') THEN p_note ELSE NULL END,
      verified_at = CASE WHEN p_decision = 'verified' THEN now() ELSE verified_at END
  WHERE id = p_org_id;

  UPDATE public.org_kyc_documents
  SET status = CASE WHEN p_decision = 'verified' THEN 'verified' ELSE 'rejected' END,
      reviewer_id = uid,
      reviewer_note = p_note,
      reviewed_at = now()
  WHERE organization_id = p_org_id AND status = 'pending';

  IF p_decision = 'suspended' THEN
    UPDATE public.jobs SET status = 'paused' WHERE organization_id = p_org_id AND status = 'active';
  ELSIF p_decision = 'verified' THEN
    UPDATE public.jobs SET status = 'active' WHERE organization_id = p_org_id AND status = 'pending_moderation' AND moderation_risk_score < 50;
  END IF;

  INSERT INTO public.admin_audit_logs (actor_id, action, entity_type, entity_id, reason, diff_before, diff_after)
  VALUES (uid, 'admin_review_kyc', 'organization', p_org_id::text, COALESCE(p_note, ''), jsonb_build_object('kyc_status', old_status), jsonb_build_object('kyc_status', p_decision));
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_moderate_job(p_job_id bigint, p_status text, p_note text DEFAULT '')
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  old_status text;
BEGIN
  IF NOT (SELECT private.has_admin_role(ARRAY['super_admin', 'admin', 'moderator'])) THEN
    RAISE EXCEPTION 'Unauthorized: Moderator privilege required';
  END IF;

  SELECT status INTO old_status FROM public.jobs WHERE id = p_job_id;
  UPDATE public.jobs SET status = p_status WHERE id = p_job_id;

  INSERT INTO public.admin_audit_logs (actor_id, action, entity_type, entity_id, reason, diff_before, diff_after)
  VALUES (uid, 'admin_moderate_job', 'job', p_job_id::text, COALESCE(p_note, ''), jsonb_build_object('status', old_status), jsonb_build_object('status', p_status));
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_adjust_org_credits(p_org_id bigint, p_credit_type text, p_delta int, p_reason text)
RETURNS int
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  cur_bal int;
  new_bal int;
BEGIN
  IF NOT (SELECT private.has_admin_role(ARRAY['super_admin', 'admin', 'finance_admin'])) THEN
    RAISE EXCEPTION 'Unauthorized: Finance Admin privilege required';
  END IF;

  PERFORM id FROM public.organizations WHERE id = p_org_id FOR UPDATE;
  SELECT COALESCE((SELECT balance_after FROM public.credit_ledger WHERE organization_id = p_org_id AND credit_type = p_credit_type ORDER BY id DESC LIMIT 1), 0)
    INTO cur_bal;
  new_bal := GREATEST(0, cur_bal + p_delta);

  INSERT INTO public.credit_ledger (organization_id, credit_type, delta, balance_after, reference_type, reference_id, actor_id, note)
  VALUES (p_org_id, p_credit_type, new_bal - cur_bal, new_bal, 'admin_adjustment', p_org_id::text, uid, COALESCE(p_reason, 'Admin adjustment'));

  INSERT INTO public.admin_audit_logs (actor_id, action, entity_type, entity_id, reason, diff_before, diff_after)
  VALUES (uid, 'admin_adjust_credits', 'organization', p_org_id::text, COALESCE(p_reason, ''), jsonb_build_object(p_credit_type, cur_bal), jsonb_build_object(p_credit_type, new_bal));

  RETURN new_bal;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_get_platform_stats()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT CASE WHEN NOT (SELECT private.is_admin()) THEN NULL::jsonb
  ELSE jsonb_build_object(
    'total_users', (SELECT count(*) FROM public.profiles),
    'total_seekers', (SELECT count(*) FROM public.candidate_profiles),
    'total_orgs', (SELECT count(*) FROM public.organizations),
    'pending_kyc', (SELECT count(*) FROM public.organizations WHERE kyc_status = 'pending'),
    'verified_orgs', (SELECT count(*) FROM public.organizations WHERE kyc_status = 'verified'),
    'active_jobs', (SELECT count(*) FROM public.jobs WHERE status = 'active'),
    'flagged_jobs', (SELECT count(*) FROM public.jobs WHERE status = 'pending_moderation' OR moderation_risk_score >= 50),
    'total_applications', (SELECT count(*) FROM public.job_applications),
    'open_fraud_reports', (SELECT count(*) FROM public.fraud_reports WHERE status IN ('open', 'investigating')),
    'revenue_inr', (SELECT COALESCE(sum(amount_paid), 0) FROM public.org_subscriptions WHERE currency = 'INR')
  )
  END;
$$;

-- Grant execute permissions on public RPCs strictly to authenticated (and search_jobs_cursor to anon too!)
REVOKE ALL ON FUNCTION public.switch_active_role(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.switch_active_role(text) TO authenticated;

REVOKE ALL ON FUNCTION public.onboard_recruiter_organization(text, text, text, text, boolean, text, text, text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.onboard_recruiter_organization(text, text, text, text, boolean, text, text, text, text, text, text) TO authenticated;

REVOKE ALL ON FUNCTION public.post_job_with_credits(bigint, text, text, text, text, text, text, text, int, int, numeric, numeric, text, boolean, int, text[], text[], text[], text, text, text[], text[], int, boolean, boolean, text, text, jsonb, jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.post_job_with_credits(bigint, text, text, text, text, text, text, text, int, int, numeric, numeric, text, boolean, int, text[], text[], text[], text, text, text[], text[], int, boolean, boolean, text, text, jsonb, jsonb) TO authenticated;

REVOKE ALL ON FUNCTION public.search_jobs_cursor(text, text, int, text[], numeric, boolean, int, text[], text[], text[], text[], int, boolean, text, timestamptz, bigint, int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_jobs_cursor(text, text, int, text[], numeric, boolean, int, text[], text[], text[], text[], int, boolean, text, timestamptz, bigint, int) TO anon, authenticated;

REVOKE ALL ON FUNCTION public.submit_job_application(bigint, bigint, text, jsonb, boolean, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.submit_job_application(bigint, bigint, text, jsonb, boolean, text) TO authenticated;

REVOKE ALL ON FUNCTION public.transition_application_stage(bigint, text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.transition_application_stage(bigint, text, text, text, text) TO authenticated;

REVOKE ALL ON FUNCTION public.search_resdex_candidates(bigint, text, text[], int, int, numeric, int, boolean, boolean, int, text, boolean, boolean, boolean, int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_resdex_candidates(bigint, text, text[], int, int, numeric, int, boolean, boolean, int, text, boolean, boolean, boolean, int) TO authenticated;

REVOKE ALL ON FUNCTION public.unlock_resdex_candidate(bigint, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.unlock_resdex_candidate(bigint, uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.send_bulk_nvites(bigint, bigint, uuid[], text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.send_bulk_nvites(bigint, bigint, uuid[], text) TO authenticated;

REVOKE ALL ON FUNCTION public.consume_recruiter_connect(bigint, uuid, bigint, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.consume_recruiter_connect(bigint, uuid, bigint, text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_review_kyc(bigint, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_review_kyc(bigint, text, text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_moderate_job(bigint, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_moderate_job(bigint, text, text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_adjust_org_credits(bigint, text, int, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_adjust_org_credits(bigint, text, int, text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_get_platform_stats() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_get_platform_stats() TO authenticated;

-- Enable Supabase Realtime on interactive operational tables
ALTER PUBLICATION supabase_realtime ADD TABLE
  public.messages,
  public.notifications,
  public.job_applications,
  public.interviews,
  public.nvites,
  public.walkin_checkins;
