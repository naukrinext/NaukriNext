-- 202612050018_performance_indexes_and_lean_rpcs.sql
-- Adds covering composite/expression indexes for instant job feed/search,
-- following lookups, notifications, applications, and optimizes get_seeker_profile_bundle()
-- so normal reads avoid redundant write locks and large resume parsed_text payloads.

CREATE INDEX IF NOT EXISTS jobs_active_feed_sort_idx
  ON public.jobs ((CASE WHEN job_type = 'hot_vacancy' THEN 0 ELSE 1 END), published_at DESC, id DESC)
  WHERE status = 'active';

CREATE INDEX IF NOT EXISTS jobs_org_published_idx
  ON public.jobs (organization_id, published_at DESC)
  WHERE status = 'active';

CREATE INDEX IF NOT EXISTS jobs_posted_by_active_idx
  ON public.jobs (posted_by, status)
  WHERE status = 'active';

CREATE INDEX IF NOT EXISTS org_followers_user_org_idx
  ON public.org_followers (user_id, organization_id, created_at DESC);

CREATE INDEX IF NOT EXISTS recruiter_followers_cand_rec_idx
  ON public.recruiter_followers (candidate_id, recruiter_user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS feed_post_likes_user_post_idx
  ON public.feed_post_likes (user_id, post_id);

CREATE INDEX IF NOT EXISTS job_applications_candidate_created_idx
  ON public.job_applications (candidate_id, created_at DESC);

CREATE INDEX IF NOT EXISTS candidate_resumes_user_default_idx
  ON public.candidate_resumes (user_id, is_default DESC, id DESC);

CREATE INDEX IF NOT EXISTS notifications_user_created_idx
  ON public.notifications (user_id, created_at DESC);

-- Lean get_seeker_profile_bundle(): avoid write lock unless row is missing,
-- and exclude oversized parsed_text blobs from payload transfer.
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

  SELECT to_jsonb(cp.*) INTO cp_json
  FROM public.candidate_profiles cp
  WHERE cp.user_id = uid;

  IF cp_json IS NULL THEN
    INSERT INTO public.candidate_profiles (user_id)
    VALUES (uid)
    ON CONFLICT (user_id) DO NOTHING;

    SELECT to_jsonb(cp.*) INTO cp_json
    FROM public.candidate_profiles cp
    WHERE cp.user_id = uid;
  END IF;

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
      SELECT jsonb_agg((to_jsonb(cr.*) - 'parsed_text') ORDER BY cr.is_default DESC, cr.id DESC)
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
