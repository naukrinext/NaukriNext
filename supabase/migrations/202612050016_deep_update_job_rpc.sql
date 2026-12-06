-- 202612050016_deep_update_job_rpc.sql
DROP FUNCTION IF EXISTS public.update_recruiter_job(
  bigint, text, text, text, text, text, text, int, int, numeric, numeric, text, boolean,
  int, text[], text[], text[], jsonb, text, text, text[], text[], int, boolean, boolean, text, text, jsonb, int, jsonb
);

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
  p_screening_questions jsonb DEFAULT '[]'::jsonb,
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
    work_shift = COALESCE(NULLIF(trim(p_work_shift), ''), work_shift),
    application_deadline = p_application_deadline,
    relocation_assistance = COALESCE(p_relocation_assistance, relocation_assistance),
    visa_sponsored = COALESCE(p_visa_sponsored, visa_sponsored),
    premier_institutes_only = COALESCE(p_premier_institutes_only, premier_institutes_only),
    graduation_year_min = p_graduation_year_min,
    graduation_year_max = p_graduation_year_max,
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
        p_job_id, idx, q_item ->> 'question_text',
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
  int, text[], text[], text[], jsonb, text, text, text[], text[], int, boolean, boolean, text, text, jsonb, int, jsonb,
  text, date, boolean, boolean, boolean, int, int
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_recruiter_job(
  bigint, text, text, text, text, text, text, int, int, numeric, numeric, text, boolean,
  int, text[], text[], text[], jsonb, text, text, text[], text[], int, boolean, boolean, text, text, jsonb, int, jsonb,
  text, date, boolean, boolean, boolean, int, int
) TO authenticated;
