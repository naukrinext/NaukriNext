-- 202612050012_fast_bootstrap_and_bundle_rpcs.sql
-- Eliminates client-side sequential HTTP waterfalls, browser connection queuing,
-- inline FutureBuilder storms, and PGRST201 join errors by coalescing session,
-- taxonomy, seeker profile bundle, company public details, org credits, funnel stats,
-- and admin user governance into single-round-trip RPCs.

-- 1. Single-call Session Bootstrap (replaces 4 sequential HTTP calls x2 on app startup)
CREATE OR REPLACE FUNCTION public.get_my_session_bootstrap()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH ctx AS (
    SELECT (SELECT auth.uid()) AS uid
  ),
  flags AS (
    SELECT COALESCE(
      (SELECT value FROM public.system_settings WHERE key = 'feature_flags' LIMIT 1),
      '{}'::jsonb
    ) AS val
  ),
  prof AS (
    SELECT to_jsonb(p.*) AS val
    FROM public.profiles p, ctx
    WHERE ctx.uid IS NOT NULL AND p.id = ctx.uid
    LIMIT 1
  ),
  roles_agg AS (
    SELECT COALESCE(jsonb_agg(ur.role ORDER BY ur.role), '[]'::jsonb) AS val
    FROM public.user_roles ur, ctx
    WHERE ctx.uid IS NOT NULL AND ur.user_id = ctx.uid
  ),
  org_mem AS (
    SELECT om.org_role, to_jsonb(o.*) AS org_json
    FROM public.org_members om
    JOIN public.organizations o ON o.id = om.organization_id
    CROSS JOIN ctx
    WHERE ctx.uid IS NOT NULL
      AND om.user_id = ctx.uid
      AND om.status = 'active'
    ORDER BY om.id ASC
    LIMIT 1
  )
  SELECT jsonb_build_object(
    'feature_flags', (SELECT val FROM flags),
    'profile', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN NULL ELSE (SELECT val FROM prof) END,
    'roles', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN '[]'::jsonb ELSE (SELECT val FROM roles_agg) END,
    'active_org', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN NULL ELSE (SELECT org_json FROM org_mem) END,
    'org_role', CASE WHEN (SELECT uid FROM ctx) IS NULL THEN NULL ELSE (SELECT org_role FROM org_mem) END
  );
$$;

REVOKE ALL ON FUNCTION public.get_my_session_bootstrap() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_my_session_bootstrap() TO anon, authenticated;

-- 2. Single-call Master Taxonomy Bundle (replaces 5 separate table fetches + 5 OPTIONS)
CREATE OR REPLACE FUNCTION public.get_taxonomy_bundle()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'skills', COALESCE((SELECT jsonb_agg(name ORDER BY name) FROM public.skills_master WHERE is_active = true), '[]'::jsonb),
    'cities', COALESCE((SELECT jsonb_agg(city ORDER BY is_popular DESC, city ASC) FROM public.locations_master WHERE is_active = true), '[]'::jsonb),
    'industries', COALESCE((SELECT jsonb_agg(name ORDER BY name) FROM public.industries_master WHERE is_active = true), '[]'::jsonb),
    'departments', COALESCE((SELECT jsonb_agg(name ORDER BY name) FROM public.departments_master WHERE is_active = true), '[]'::jsonb),
    'institutes', COALESCE((SELECT jsonb_agg(name ORDER BY name) FROM public.institutes_master WHERE is_active = true), '[]'::jsonb)
  );
$$;

REVOKE ALL ON FUNCTION public.get_taxonomy_bundle() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_taxonomy_bundle() TO anon, authenticated;

-- 3. Single-call Seeker Profile Bundle (replaces 9 queries in 2 phases)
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
      SELECT jsonb_agg(to_jsonb(ed.*) ORDER BY ed.passing_year DESC)
      FROM public.candidate_educations ed
      WHERE ed.user_id = uid
    ), '[]'::jsonb),
    'projects', COALESCE((
      SELECT jsonb_agg(to_jsonb(pr.*) ORDER BY pr.id DESC)
      FROM public.candidate_projects pr
      WHERE pr.user_id = uid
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
    ), '[]'::jsonb)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_seeker_profile_bundle() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_seeker_profile_bundle() TO authenticated;

-- 4. Single-call Company Microsite Details (replaces 5 queries on company inspection)
CREATE OR REPLACE FUNCTION public.get_company_public_details(p_org_id bigint)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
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
    'referrers', COALESCE((
      SELECT jsonb_agg((to_jsonb(rp.*) || jsonb_build_object('profiles', jsonb_build_object('full_name', p.full_name))) ORDER BY rp.id ASC)
      FROM public.referral_profiles rp
      LEFT JOIN public.profiles p ON p.id = rp.user_id
      WHERE rp.organization_id = p_org_id AND rp.is_active = true
    ), '[]'::jsonb)
  );
$$;

REVOKE ALL ON FUNCTION public.get_company_public_details(bigint) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_company_public_details(bigint) TO anon, authenticated;

-- 5. Single-call Recruiter Credit Balances (replaces 5 separate credit_ledger queries)
CREATE OR REPLACE FUNCTION public.get_org_credit_balances(p_org_id bigint)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH allowed AS (
    SELECT ((SELECT private.is_org_member(p_org_id)) OR (SELECT private.is_admin())) AS ok
  ),
  latest AS (
    SELECT DISTINCT ON (cl.credit_type)
      cl.credit_type,
      cl.balance_after
    FROM public.credit_ledger cl, allowed a
    WHERE a.ok AND cl.organization_id = p_org_id
    ORDER BY cl.credit_type, cl.id DESC
  )
  SELECT jsonb_build_object(
    'job_post', COALESCE((SELECT balance_after FROM latest WHERE credit_type = 'job_post'), 0),
    'hot_vacancy', COALESCE((SELECT balance_after FROM latest WHERE credit_type = 'hot_vacancy'), 0),
    'resdex_unlock', COALESCE((SELECT balance_after FROM latest WHERE credit_type = 'resdex_unlock'), 0),
    'nvite', COALESCE((SELECT balance_after FROM latest WHERE credit_type = 'nvite'), 0),
    'ai_match', COALESCE((SELECT balance_after FROM latest WHERE credit_type = 'ai_match'), 0)
  );
$$;

REVOKE ALL ON FUNCTION public.get_org_credit_balances(bigint) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_org_credit_balances(bigint) TO authenticated;

-- 6. Single-call Recruiter Hiring Funnel Aggregates (avoids pulling all application rows)
CREATE OR REPLACE FUNCTION public.get_recruiter_funnel_counts(p_org_id bigint)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH allowed AS (
    SELECT ((SELECT private.is_org_member(p_org_id)) OR (SELECT private.is_admin())) AS ok
  ),
  agg AS (
    SELECT
      count(*) AS total,
      count(*) FILTER (WHERE ja.stage = 'applied') AS applied,
      count(*) FILTER (WHERE ja.stage = 'shortlisted') AS shortlisted,
      count(*) FILTER (WHERE ja.stage = 'tech_round') AS tech_round,
      count(*) FILTER (WHERE ja.stage = 'hr_round') AS hr_round,
      count(*) FILTER (WHERE ja.stage = 'offered') AS offered,
      count(*) FILTER (WHERE ja.stage = 'hired') AS hired
    FROM public.job_applications ja, allowed a
    WHERE a.ok AND ja.organization_id = p_org_id
  )
  SELECT to_jsonb(agg.*) FROM agg;
$$;

REVOKE ALL ON FUNCTION public.get_recruiter_funnel_counts(bigint) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_recruiter_funnel_counts(bigint) TO authenticated;

-- 7. Admin List Users With Roles (fixes PGRST200/PGRST201 400 error on user_roles join)
CREATE OR REPLACE FUNCTION public.admin_list_users_with_roles(p_limit int DEFAULT 100)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT CASE
    WHEN NOT (SELECT private.is_admin()) THEN '[]'::jsonb
    ELSE COALESCE((
      SELECT jsonb_agg(
        (to_jsonb(p.*) || jsonb_build_object(
          'user_roles', COALESCE((
            SELECT jsonb_agg(jsonb_build_object('role', ur.role) ORDER BY ur.role)
            FROM public.user_roles ur
            WHERE ur.user_id = p.id
          ), '[]'::jsonb)
        ))
        ORDER BY p.created_at DESC
      )
      FROM (
        SELECT * FROM public.profiles
        ORDER BY created_at DESC
        LIMIT LEAST(200, GREATEST(1, COALESCE(p_limit, 100)))
      ) p
    ), '[]'::jsonb)
  END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_users_with_roles(int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_list_users_with_roles(int) TO authenticated;
