-- 202612050015_deep_job_rpcs_and_search.sql
DROP FUNCTION IF EXISTS public.post_job_with_credits(
  bigint, text, text, text, text, text, text, text, int, int, numeric, numeric, text, boolean,
  int, text[], text[], text[], text, text, text[], text[], int, boolean, boolean, text, text, jsonb, jsonb, jsonb, int, text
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
  p_status text DEFAULT 'active',
  p_work_shift text DEFAULT 'Day Shift',
  p_application_deadline date DEFAULT NULL,
  p_relocation_assistance boolean DEFAULT false,
  p_visa_sponsored boolean DEFAULT false,
  p_premier_institutes_only boolean DEFAULT false,
  p_graduation_year_min int DEFAULT NULL,
  p_graduation_year_max int DEFAULT NULL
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
    moderation_risk_score, moderation_flags,
    work_shift, application_deadline, relocation_assistance, visa_sponsored,
    premier_institutes_only, graduation_year_min, graduation_year_max
  ) VALUES (
    regexp_replace(lower(trim(p_title)), '[^a-z0-9]+', '-', 'g') || '-' || substr(gen_random_uuid()::text, 1, 6),
    p_org_id, p_client_org_name, uid, trim(p_title),
    COALESCE(p_department_name, 'Engineering - Software & QA'),
    COALESCE(p_industry_name, 'Software Product & SaaS'),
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
    risk_flags,
    COALESCE(NULLIF(trim(p_work_shift), ''), 'Day Shift'),
    p_application_deadline,
    COALESCE(p_relocation_assistance, false),
    COALESCE(p_visa_sponsored, false),
    COALESCE(p_premier_institutes_only, false),
    p_graduation_year_min,
    p_graduation_year_max
  )
  RETURNING id INTO new_job_id;

  IF jsonb_typeof(p_screening_questions) = 'array' THEN
    FOR q_item IN SELECT * FROM jsonb_array_elements(p_screening_questions)
    LOOP
      idx := idx + 1;
      INSERT INTO public.job_screening_questions (
        job_id, sort_order, question_text, question_type, options, is_knockout, expected_rule
      ) VALUES (
        new_job_id, idx, q_item ->> 'question_text',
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
  int, text[], text[], text[], text, text, text[], text[], int, boolean, boolean, text, text, jsonb, jsonb, jsonb, int, text,
  text, date, boolean, boolean, boolean, int, int
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.post_job_with_credits(
  bigint, text, text, text, text, text, text, text, int, int, numeric, numeric, text, boolean,
  int, text[], text[], text[], text, text, text[], text[], int, boolean, boolean, text, text, jsonb, jsonb, jsonb, int, text,
  text, date, boolean, boolean, boolean, int, int
) TO authenticated;
