-- =============================================================================
-- Migration: 202612060004_fix_search_jobs_invoker_anon_helpers
-- Purpose:
--   Keep `public.search_jobs_cursor` as SECURITY INVOKER (respecting native
--   RLS on `jobs` and `organizations`) without granting `anon` direct table
--   privileges on `saved_jobs`, `job_applications`, or `blocked_companies`.
-- =============================================================================

CREATE OR REPLACE FUNCTION private.caller_is_saved_job(p_job_id bigint)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT CASE
    WHEN (SELECT auth.uid()) IS NULL THEN false
    ELSE EXISTS (
      SELECT 1 FROM public.saved_jobs sj
      WHERE sj.candidate_id = (SELECT auth.uid())
        AND sj.job_id = p_job_id
    )
  END;
$$;

CREATE OR REPLACE FUNCTION private.caller_has_applied_job(p_job_id bigint)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT CASE
    WHEN (SELECT auth.uid()) IS NULL THEN false
    ELSE EXISTS (
      SELECT 1 FROM public.job_applications ja
      WHERE ja.candidate_id = (SELECT auth.uid())
        AND ja.job_id = p_job_id
    )
  END;
$$;

CREATE OR REPLACE FUNCTION private.caller_blocked_org(
  p_org_id bigint,
  p_org_name text,
  p_org_domain text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT CASE
    WHEN (SELECT auth.uid()) IS NULL THEN false
    ELSE EXISTS (
      SELECT 1 FROM public.blocked_companies bc
      WHERE bc.candidate_id = (SELECT auth.uid())
        AND (
          bc.organization_id = p_org_id
          OR lower(COALESCE(p_org_name, '')) LIKE '%' || lower(bc.blocked_term) || '%'
          OR (
            NULLIF(lower(COALESCE(p_org_domain, '')), '') IS NOT NULL
            AND lower(p_org_domain) = lower(bc.blocked_term)
          )
        )
    )
  END;
$$;

REVOKE ALL ON FUNCTION private.caller_is_saved_job(bigint) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.caller_is_saved_job(bigint) TO anon, authenticated;

REVOKE ALL ON FUNCTION private.caller_has_applied_job(bigint) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.caller_has_applied_job(bigint) TO anon, authenticated;

REVOKE ALL ON FUNCTION private.caller_blocked_org(bigint, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.caller_blocked_org(bigint, text, text) TO anon, authenticated;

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
  education_reqs jsonb,
  description_md text,
  responsibilities_md text,
  perks text[],
  diversity_tags text[],
  notice_period_max_days int,
  buyout_supported boolean,
  blind_hiring boolean,
  external_apply_url text,
  auto_refresh_days int,
  walkin_details jsonb,
  work_shift text,
  application_deadline date,
  relocation_assistance boolean,
  visa_sponsored boolean,
  premier_institutes_only boolean,
  graduation_year_min int,
  graduation_year_max int,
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
SECURITY INVOKER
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
    j.education_reqs,
    j.description_md,
    j.responsibilities_md,
    j.perks,
    j.diversity_tags,
    j.notice_period_max_days,
    j.buyout_supported,
    j.blind_hiring,
    j.external_apply_url,
    j.auto_refresh_days,
    j.walkin_details,
    j.work_shift,
    j.application_deadline,
    j.relocation_assistance,
    j.visa_sponsored,
    j.premier_institutes_only,
    j.graduation_year_min,
    j.graduation_year_max,
    j.applicants_count,
    j.views_count,
    j.last_recruiter_activity_at,
    j.published_at,
    CASE WHEN ctx.uid IS NULL THEN false ELSE private.caller_is_saved_job(j.id) END AS is_saved,
    CASE WHEN ctx.uid IS NULL THEN false ELSE private.caller_has_applied_job(j.id) END AS has_applied,
    CASE WHEN pq.tsq IS NOT NULL THEN ts_rank(j.search_vector, pq.tsq) ELSE 1.0::real END AS relevance_rank
  FROM public.jobs j
  JOIN public.organizations o ON o.id = j.organization_id
  CROSS JOIN current_ctx ctx
  CROSS JOIN parsed_q pq
  WHERE j.status = 'active'
    AND o.kyc_status <> 'suspended'
    AND (
      ctx.uid IS NULL
      OR NOT private.caller_blocked_org(o.id, o.name, o.official_domain)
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

REVOKE ALL ON FUNCTION public.search_jobs_cursor(
  text, text, int, text[], numeric, boolean, int, text[], text[], text[], text[], int, boolean, text, timestamptz, bigint, int
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_jobs_cursor(
  text, text, int, text[], numeric, boolean, int, text[], text[], text[], text[], int, boolean, text, timestamptz, bigint, int
) TO anon, authenticated;
