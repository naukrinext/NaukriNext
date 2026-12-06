-- =============================================================================
-- Migration: 202612060003_fix_resdex_exclude_recruiters_and_role_notifications
-- Purpose:
--   1. Exclude recruiter/admin accounts, organization members, and the caller's
--      own profile from Resdex search results (`search_resdex_candidates`).
--   2. Reject self-unlock or unlocking non-seeker/org-member accounts inside
--      `unlock_resdex_candidate`, and ensure `profile_viewed` notifications go
--      strictly to `p_candidate_id` (`p_candidate_id <> uid`) with org metadata.
--   3. Mark any legacy misplaced `profile_viewed` notifications on non-seeker /
--      recruiter accounts as read (non-destructive UPDATE).
-- =============================================================================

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
    AND p.active_role = 'seeker'
    AND cp.user_id <> ac.uid
    AND cp.visibility_mode <> 'stealth'
    AND cp.job_search_status <> 'not_looking'
    -- Exclude recruiter/admin accounts and active hiring organization members from Resdex
    AND NOT EXISTS (
      SELECT 1 FROM public.org_members om
      WHERE om.user_id = cp.user_id AND om.status = 'active'
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.user_roles ur
      WHERE ur.user_id = cp.user_id
        AND ur.role IN (
          'recruiter', 'super_admin', 'admin', 'kyc_officer',
          'moderator', 'finance_admin', 'taxonomy_editor', 'support_agent'
        )
    )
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
    AND (
      NULLIF(trim(p_city), '') IS NULL
      OR lower(cp.current_city_name) LIKE '%' || lower(trim(p_city)) || '%'
      OR EXISTS (
        SELECT 1 FROM unnest(cp.preferred_city_names) pc
        WHERE lower(pc) LIKE '%' || lower(trim(p_city)) || '%'
      )
    )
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
  IF p_candidate_id IS NULL OR p_candidate_id = uid THEN
    RAISE EXCEPTION 'You cannot unlock your own account via Resdex';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = p_candidate_id
      AND p.account_status = 'active'
      AND p.active_role = 'seeker'
  ) OR EXISTS (
    SELECT 1 FROM public.org_members om
    WHERE om.user_id = p_candidate_id AND om.status = 'active'
  ) OR EXISTS (
    SELECT 1 FROM public.user_roles ur
    WHERE ur.user_id = p_candidate_id
      AND ur.role IN (
        'recruiter', 'super_admin', 'admin', 'kyc_officer',
        'moderator', 'finance_admin', 'taxonomy_editor', 'support_agent'
      )
  ) THEN
    RAISE EXCEPTION 'Target account is not an eligible candidate profile';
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

    IF p_candidate_id <> uid THEN
      INSERT INTO public.profile_views (candidate_id, organization_id, viewer_recruiter_id, source)
      VALUES (p_candidate_id, p_org_id, uid, 'resdex');

      INSERT INTO public.notifications (user_id, type, title, body, action_route, payload)
      VALUES (
        p_candidate_id,
        'profile_viewed',
        COALESCE(org_name, 'A recruiter') || ' unlocked your profile',
        'A verified recruiter from ' || COALESCE(org_name, 'a hiring team') || ' unlocked your contact via Resdex',
        '/seeker/privacy',
        jsonb_build_object('organization_id', p_org_id, 'candidate_id', p_candidate_id)
      );
    END IF;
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

-- Non-destructively silence any historical misplaced self-unlock / recruiter-targeted
-- `profile_viewed` notifications stored before role guards were added.
UPDATE public.notifications n
SET is_read = true
WHERE n.type = 'profile_viewed'
  AND n.is_read = false
  AND (
    EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE p.id = n.user_id AND p.active_role <> 'seeker'
    )
    OR EXISTS (
      SELECT 1 FROM public.org_members om
      WHERE om.user_id = n.user_id AND om.status = 'active'
    )
    OR EXISTS (
      SELECT 1 FROM public.user_roles ur
      WHERE ur.user_id = n.user_id
        AND ur.role IN (
          'recruiter', 'super_admin', 'admin', 'kyc_officer',
          'moderator', 'finance_admin', 'taxonomy_editor', 'support_agent'
        )
    )
  );

REVOKE ALL ON FUNCTION public.search_resdex_candidates(bigint, text, text[], int, int, numeric, int, boolean, boolean, int, text, boolean, boolean, boolean, int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_resdex_candidates(bigint, text, text[], int, int, numeric, int, boolean, boolean, int, text, boolean, boolean, boolean, int) TO authenticated;

REVOKE ALL ON FUNCTION public.unlock_resdex_candidate(bigint, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.unlock_resdex_candidate(bigint, uuid) TO authenticated;
