-- =============================================================================
-- Migration: 202612080001_deep_security_lockdown
-- Purpose: Close every remaining privilege-escalation, credit-bypass, impersonation,
--          XSS upload, and data-tampering vector across NaukriNext.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Notifications: Block forged client-side notification inserts
-- -----------------------------------------------------------------------------
REVOKE INSERT ON public.notifications FROM anon, authenticated;

-- -----------------------------------------------------------------------------
-- 2. Storage Buckets: Enforce strict file size limits & MIME allowlists at edge
--    (Blocks Stored XSS via SVG / HTML / JS payloads uploaded directly to REST)
-- -----------------------------------------------------------------------------
UPDATE storage.buckets
SET
  file_size_limit = 3145728, -- 3 MB
  allowed_mime_types = ARRAY['image/png', 'image/jpeg', 'image/webp']
WHERE id IN ('avatars', 'company-logos', 'company-media');

UPDATE storage.buckets
SET
  file_size_limit = 8388608, -- 8 MB
  allowed_mime_types = ARRAY[
    'application/pdf',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/rtf',
    'text/plain'
  ]
WHERE id = 'resumes';

UPDATE storage.buckets
SET
  file_size_limit = 10485760, -- 10 MB
  allowed_mime_types = ARRAY['application/pdf', 'image/png', 'image/jpeg']
WHERE id IN ('kyc-documents', 'offer-letters', 'chat-attachments');

UPDATE storage.buckets
SET
  file_size_limit = 26214400, -- 25 MB
  allowed_mime_types = ARRAY['video/mp4', 'video/webm', 'video/quicktime']
WHERE id = 'profile-videos';

DROP POLICY IF EXISTS "company_assets_update" ON storage.objects;
CREATE POLICY "company_assets_update" ON storage.objects
FOR UPDATE TO authenticated
USING (
  bucket_id IN ('company-logos', 'company-media')
  AND (storage.foldername(name))[1] ~ '^[0-9]+$'
  AND (SELECT private.is_org_member(((storage.foldername(name))[1])::bigint))
)
WITH CHECK (
  bucket_id IN ('company-logos', 'company-media')
  AND (storage.foldername(name))[1] ~ '^[0-9]+$'
  AND (SELECT private.is_org_member(((storage.foldername(name))[1])::bigint))
);

DROP POLICY IF EXISTS "company_assets_delete" ON storage.objects;
CREATE POLICY "company_assets_delete" ON storage.objects
FOR DELETE TO authenticated
USING (
  bucket_id IN ('company-logos', 'company-media')
  AND (storage.foldername(name))[1] ~ '^[0-9]+$'
  AND (SELECT private.is_org_member(((storage.foldername(name))[1])::bigint))
);

-- -----------------------------------------------------------------------------
-- 3. Jobs: Prevent direct REST credit bypass, KYC bypass, & scam score tampering
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.protect_job_security_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  org_kyc text;
BEGIN
  IF current_user IN ('authenticated', 'anon') AND NOT (SELECT private.is_admin()) THEN
    IF TG_OP = 'INSERT' THEN
      RAISE EXCEPTION 'Forbidden: jobs must be created via post_job_with_credits'
        USING ERRCODE = '42501';
    END IF;

    IF TG_OP = 'UPDATE' THEN
      IF NEW.organization_id IS DISTINCT FROM OLD.organization_id
         OR NEW.posted_by IS DISTINCT FROM OLD.posted_by
         OR NEW.moderation_risk_score IS DISTINCT FROM OLD.moderation_risk_score
         OR NEW.moderation_flags IS DISTINCT FROM OLD.moderation_flags
         OR NEW.applicants_count IS DISTINCT FROM OLD.applicants_count
         OR NEW.views_count IS DISTINCT FROM OLD.views_count THEN
        RAISE EXCEPTION 'Forbidden: protected job metrics and moderation attributes cannot be altered directly'
          USING ERRCODE = '42501';
      END IF;

      IF NEW.status IS DISTINCT FROM OLD.status THEN
        SELECT kyc_status INTO org_kyc FROM public.organizations WHERE id = OLD.organization_id;
        IF org_kyc = 'suspended' THEN
          RAISE EXCEPTION 'Forbidden: suspended organization cannot modify job status'
            USING ERRCODE = '42501';
        END IF;
        IF NEW.status = 'active' THEN
          IF org_kyc IN ('unverified', 'rejected', 'pending') OR OLD.status IN ('pending_moderation', 'rejected', 'draft') OR OLD.moderation_risk_score >= 50 THEN
            RAISE EXCEPTION 'Forbidden: unverified, draft, or moderated jobs cannot be activated directly'
              USING ERRCODE = '42501';
          END IF;
        END IF;
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_job_security_columns ON public.jobs;
CREATE TRIGGER trg_protect_job_security_columns
  BEFORE INSERT OR UPDATE ON public.jobs
  FOR EACH ROW EXECUTE FUNCTION private.protect_job_security_columns();

REVOKE ALL ON FUNCTION private.protect_job_security_columns() FROM PUBLIC;

-- -----------------------------------------------------------------------------
-- 4. Conversations & Messages: Prevent org impersonation, credit bypass & body edits
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "conversations_insert" ON public.conversations;
CREATE POLICY "conversations_insert" ON public.conversations
FOR INSERT TO authenticated
WITH CHECK (
  recruiter_id = (SELECT auth.uid())
  AND (SELECT private.is_org_member(organization_id))
);

CREATE OR REPLACE FUNCTION private.protect_message_immutability()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
BEGIN
  IF current_user IN ('authenticated', 'anon') AND NOT (SELECT private.is_admin()) THEN
    IF NEW.conversation_id IS DISTINCT FROM OLD.conversation_id
       OR NEW.sender_id IS DISTINCT FROM OLD.sender_id
       OR NEW.message_type IS DISTINCT FROM OLD.message_type
       OR NEW.body IS DISTINCT FROM OLD.body
       OR NEW.attachment_path IS DISTINCT FROM OLD.attachment_path
       OR NEW.has_scam_warning IS DISTINCT FROM OLD.has_scam_warning
       OR NEW.scam_reason IS DISTINCT FROM OLD.scam_reason
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
      RAISE EXCEPTION 'Forbidden: message content and scam flags are immutable'
        USING ERRCODE = '42501';
    END IF;
    IF OLD.sender_id = uid AND NEW.is_read IS DISTINCT FROM OLD.is_read THEN
      RAISE EXCEPTION 'Forbidden: only the recipient can mark a message as read'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_message_immutability ON public.messages;
CREATE TRIGGER trg_protect_message_immutability
  BEFORE UPDATE ON public.messages
  FOR EACH ROW EXECUTE FUNCTION private.protect_message_immutability();

REVOKE ALL ON FUNCTION private.protect_message_immutability() FROM PUBLIC;

-- -----------------------------------------------------------------------------
-- 5. Interviews, NVites, Walk-In Check-ins, Referrals & Profile Views
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.protect_interview_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon')
     AND NOT (SELECT private.is_admin())
     AND NOT (SELECT private.is_org_member(OLD.organization_id)) THEN
    RAISE EXCEPTION 'Forbidden: candidates must confirm interview slots via pick_interview_slot'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_interview_columns ON public.interviews;
CREATE TRIGGER trg_protect_interview_columns
  BEFORE UPDATE ON public.interviews
  FOR EACH ROW EXECUTE FUNCTION private.protect_interview_columns();

REVOKE ALL ON FUNCTION private.protect_interview_columns() FROM PUBLIC;

CREATE OR REPLACE FUNCTION private.protect_nvite_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon')
     AND NOT (SELECT private.is_admin())
     AND NOT (SELECT private.is_org_member(OLD.organization_id)) THEN
    IF NEW.job_id IS DISTINCT FROM OLD.job_id
       OR NEW.organization_id IS DISTINCT FROM OLD.organization_id
       OR NEW.recruiter_id IS DISTINCT FROM OLD.recruiter_id
       OR NEW.candidate_id IS DISTINCT FROM OLD.candidate_id
       OR NEW.nvite_type IS DISTINCT FROM OLD.nvite_type
       OR NEW.message IS DISTINCT FROM OLD.message
       OR NEW.status NOT IN ('opened', 'accepted', 'declined') THEN
      RAISE EXCEPTION 'Forbidden: candidates may only update NVite response status'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_nvite_columns ON public.nvites;
CREATE TRIGGER trg_protect_nvite_columns
  BEFORE UPDATE ON public.nvites
  FOR EACH ROW EXECUTE FUNCTION private.protect_nvite_columns();

REVOKE ALL ON FUNCTION private.protect_nvite_columns() FROM PUBLIC;

CREATE OR REPLACE FUNCTION private.protect_walkin_checkin_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') AND NOT (SELECT private.is_admin()) THEN
    IF NOT EXISTS (SELECT 1 FROM public.qr_walkin_drives d WHERE d.id = NEW.drive_id AND d.is_active = true) THEN
      RAISE EXCEPTION 'Walk-in drive is inactive or not found'
        USING ERRCODE = '42501';
    END IF;
    NEW.status := 'checked_in';
    NEW.assigned_room := NULL;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_walkin_checkin_insert ON public.walkin_checkins;
CREATE TRIGGER trg_protect_walkin_checkin_insert
  BEFORE INSERT ON public.walkin_checkins
  FOR EACH ROW EXECUTE FUNCTION private.protect_walkin_checkin_insert();

REVOKE ALL ON FUNCTION private.protect_walkin_checkin_insert() FROM PUBLIC;

DROP POLICY IF EXISTS "ref_requests_update" ON public.referral_requests;
CREATE POLICY "ref_requests_update" ON public.referral_requests
FOR UPDATE TO authenticated
USING (referrer_user_id = (SELECT auth.uid()) OR (SELECT private.is_admin()))
WITH CHECK (referrer_user_id = (SELECT auth.uid()) OR (SELECT private.is_admin()));

DROP POLICY IF EXISTS "profile_views_insert" ON public.profile_views;
CREATE POLICY "profile_views_insert" ON public.profile_views
FOR INSERT TO authenticated
WITH CHECK (
  viewer_recruiter_id = (SELECT auth.uid())
  AND (SELECT private.is_org_member(organization_id))
);

-- -----------------------------------------------------------------------------
-- 6. Prevent Self-Forged Verified Skill Badges & Pre-Forged Review Replies
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.protect_candidate_skill_badges()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') AND NOT (SELECT private.is_admin()) THEN
    IF TG_OP = 'INSERT' THEN
      NEW.is_verified_badge := false;
      NEW.verified_percentile := NULL;
    ELSIF TG_OP = 'UPDATE' THEN
      IF NEW.is_verified_badge IS DISTINCT FROM OLD.is_verified_badge
         OR NEW.verified_percentile IS DISTINCT FROM OLD.verified_percentile THEN
        RAISE EXCEPTION 'Forbidden: verified skill badges are granted only upon passing assessments'
          USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_candidate_skill_badges ON public.candidate_skills;
CREATE TRIGGER trg_protect_candidate_skill_badges
  BEFORE INSERT OR UPDATE ON public.candidate_skills
  FOR EACH ROW EXECUTE FUNCTION private.protect_candidate_skill_badges();

REVOKE ALL ON FUNCTION private.protect_candidate_skill_badges() FROM PUBLIC;

CREATE OR REPLACE FUNCTION private.protect_ugc_insert_defaults()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') AND NOT (SELECT private.is_admin()) THEN
    IF TG_TABLE_NAME IN ('company_reviews', 'interview_experiences') THEN
      NEW.official_reply := NULL;
      NEW.official_reply_by := NULL;
      NEW.official_replied_at := NULL;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_company_reviews_insert ON public.company_reviews;
CREATE TRIGGER trg_protect_company_reviews_insert
  BEFORE INSERT ON public.company_reviews
  FOR EACH ROW EXECUTE FUNCTION private.protect_ugc_insert_defaults();

DROP TRIGGER IF EXISTS trg_protect_interview_exp_insert ON public.interview_experiences;
CREATE TRIGGER trg_protect_interview_exp_insert
  BEFORE INSERT ON public.interview_experiences
  FOR EACH ROW EXECUTE FUNCTION private.protect_ugc_insert_defaults();

REVOKE ALL ON FUNCTION private.protect_ugc_insert_defaults() FROM PUBLIC;

-- -----------------------------------------------------------------------------
-- 7. Harden RPCs: Recruiter Onboarding, Job Post/Edit URLs, Resdex & NVites
-- -----------------------------------------------------------------------------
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
  clean_domain text := lower(trim(COALESCE(p_official_domain, '')));
  clean_web text := trim(COALESCE(p_website_url, ''));
  org_cnt int;
  block_free boolean := true;
  free_domains text[] := ARRAY[
    'gmail.com', 'yahoo.com', 'yahoo.co.in', 'hotmail.com', 'outlook.com',
    'live.com', 'aol.com', 'icloud.com', 'proton.me', 'protonmail.com',
    'rediffmail.com', 'mailinator.com', '10minutemail.com', 'guerrillamail.com',
    'tempmail.com', 'yopmail.com'
  ];
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF length(trim(COALESCE(p_name, ''))) < 2 THEN
    RAISE EXCEPTION 'Organization name is required';
  END IF;
  IF clean_domain = '' OR clean_domain !~ '^[a-z0-9.\-]+\.[a-z]{2,}$' THEN
    RAISE EXCEPTION 'Valid official corporate domain is required';
  END IF;

  SELECT COALESCE(((value ->> 'block_free_domains')::boolean), true) INTO block_free
  FROM public.system_settings WHERE key = 'domain_rules';
  IF COALESCE(block_free, true) AND clean_domain = ANY(free_domains) THEN
    RAISE EXCEPTION 'Free consumer or disposable domains cannot be used for employer onboarding';
  END IF;

  IF clean_web <> '' AND clean_web !~* '^https?://' THEN
    RAISE EXCEPTION 'Company website URL must start with http:// or https://';
  END IF;

  SELECT count(*) INTO org_cnt FROM public.organizations WHERE created_by = uid;
  IF org_cnt >= 3 AND NOT (SELECT private.is_admin()) THEN
    RAISE EXCEPTION 'Maximum organization creation limit reached for this account';
  END IF;

  base_slug := regexp_replace(lower(trim(p_name)), '[^a-z0-9]+', '-', 'g') || '-' || substr(gen_random_uuid()::text, 1, 6);

  INSERT INTO public.organizations (
    slug, name, legal_name, website_url, official_domain, is_agency,
    company_type, industry_name, headcount_range, hq_city, about,
    kyc_status, created_by
  ) VALUES (
    base_slug, trim(p_name), COALESCE(NULLIF(trim(p_legal_name), ''), trim(p_name)),
    NULLIF(clean_web, ''), clean_domain,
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
  clean_msg text := trim(COALESCE(p_message, ''));
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF clean_msg = '' THEN RAISE EXCEPTION 'Message cannot be empty'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.organizations o
    WHERE o.id = p_org_id AND o.kyc_status <> 'suspended'
  ) THEN
    RAISE EXCEPTION 'Organization is unavailable';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.org_members om
    WHERE om.organization_id = p_org_id AND om.user_id = p_recruiter_id AND om.status = 'active'
  ) THEN
    RAISE EXCEPTION 'Target recruiter does not belong to this organization';
  END IF;

  IF p_job_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.jobs j
    WHERE j.id = p_job_id AND j.organization_id = p_org_id AND j.status = 'active'
  ) THEN
    RAISE EXCEPTION 'Target job does not belong to this organization';
  END IF;

  SELECT recruiter_connect_credits INTO cur_credits
  FROM public.candidate_profiles WHERE user_id = uid FOR UPDATE;
  IF COALESCE(cur_credits, 0) < 1 THEN
    RAISE EXCEPTION 'No Recruiter Connection credits remaining';
  END IF;

  INSERT INTO public.conversations (organization_id, recruiter_id, candidate_id, job_id)
  VALUES (p_org_id, p_recruiter_id, uid, p_job_id)
  ON CONFLICT (organization_id, recruiter_id, candidate_id, job_id) DO UPDATE SET last_message_at = now()
  RETURNING id INTO conv_id;

  INSERT INTO public.messages (conversation_id, sender_id, message_type, body)
  VALUES (conv_id, uid, 'text', left(clean_msg, 2000));

  UPDATE public.candidate_profiles SET recruiter_connect_credits = recruiter_connect_credits - 1 WHERE user_id = uid;
  RETURN conv_id;
END;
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
  org_rec record;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF NOT (SELECT private.is_org_member(p_org_id)) THEN
    RAISE EXCEPTION 'Unauthorized org access';
  END IF;
  IF p_candidate_id IS NULL OR p_candidate_id = uid THEN
    RAISE EXCEPTION 'You cannot unlock your own account via Resdex';
  END IF;

  SELECT * INTO org_rec FROM public.organizations WHERE id = p_org_id;
  IF NOT FOUND OR org_rec.kyc_status = 'suspended' THEN
    RAISE EXCEPTION 'Organization is suspended or unavailable';
  END IF;

  -- Respect candidate Privacy Shield blocklist strictly even on direct RPC calls
  IF EXISTS (
    SELECT 1 FROM public.blocked_companies bc
    WHERE bc.candidate_id = p_candidate_id
      AND (
        bc.organization_id = org_rec.id
        OR lower(org_rec.name) LIKE '%' || lower(bc.blocked_term) || '%'
        OR (NULLIF(lower(org_rec.official_domain), '') IS NOT NULL AND lower(org_rec.official_domain) = lower(bc.blocked_term))
      )
  ) OR EXISTS (
    SELECT 1 FROM public.candidate_profiles cp
    WHERE cp.user_id = p_candidate_id AND (cp.visibility_mode = 'stealth' OR cp.job_search_status = 'not_looking')
  ) THEN
    RAISE EXCEPTION 'Candidate profile is private or unavailable for this organization';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = p_candidate_id AND p.account_status = 'active' AND p.active_role = 'seeker'
  ) OR EXISTS (
    SELECT 1 FROM public.org_members om WHERE om.user_id = p_candidate_id AND om.status = 'active'
  ) OR EXISTS (
    SELECT 1 FROM public.user_roles ur
    WHERE ur.user_id = p_candidate_id
      AND ur.role IN ('recruiter', 'super_admin', 'admin', 'kyc_officer', 'moderator', 'finance_admin', 'taxonomy_editor', 'support_agent')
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

    INSERT INTO public.profile_views (candidate_id, organization_id, viewer_recruiter_id, source)
    VALUES (p_candidate_id, p_org_id, uid, 'resdex');

    INSERT INTO public.notifications (user_id, type, title, body, action_route, payload)
    VALUES (
      p_candidate_id,
      'profile_viewed',
      COALESCE(org_rec.name, 'A recruiter') || ' unlocked your profile',
      'A verified recruiter viewed your profile via Resdex',
      '/seeker/privacy',
      jsonb_build_object('org_id', p_org_id, 'target_role', 'seeker')
    );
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
  job_rec record;
  org_rec record;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF NOT (SELECT private.is_org_member(p_org_id)) THEN RAISE EXCEPTION 'Unauthorized'; END IF;
  IF COALESCE(array_length(p_candidate_ids, 1), 0) > 50 THEN
    RAISE EXCEPTION 'Maximum 50 NVites per batch';
  END IF;

  SELECT * INTO org_rec FROM public.organizations WHERE id = p_org_id;
  IF NOT FOUND OR org_rec.kyc_status = 'suspended' THEN
    RAISE EXCEPTION 'Organization is suspended or unavailable';
  END IF;

  SELECT * INTO job_rec FROM public.jobs WHERE id = p_job_id AND organization_id = p_org_id AND status = 'active';
  IF NOT FOUND THEN RAISE EXCEPTION 'Active job not found in org'; END IF;

  PERFORM id FROM public.organizations WHERE id = p_org_id FOR UPDATE;
  SELECT COALESCE(
    (SELECT balance_after FROM public.credit_ledger WHERE organization_id = p_org_id AND credit_type = 'nvite' ORDER BY id DESC LIMIT 1),
    0
  ) INTO cur_bal;

  FOREACH cid IN ARRAY COALESCE(p_candidate_ids, ARRAY[]::uuid[]) LOOP
    IF cid <> uid
       AND EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = cid AND p.account_status = 'active' AND p.active_role = 'seeker')
       AND NOT EXISTS (
         SELECT 1 FROM public.blocked_companies bc
         WHERE bc.candidate_id = cid
           AND (bc.organization_id = org_rec.id OR lower(org_rec.name) LIKE '%' || lower(bc.blocked_term) || '%' OR (NULLIF(lower(org_rec.official_domain), '') IS NOT NULL AND lower(org_rec.official_domain) = lower(bc.blocked_term)))
       )
       AND NOT EXISTS (SELECT 1 FROM public.nvites WHERE job_id = p_job_id AND candidate_id = cid) THEN
      IF cur_bal - cnt < 1 THEN
        RAISE EXCEPTION 'Insufficient NVite credits after sending % invites', cnt;
      END IF;
      INSERT INTO public.nvites (job_id, organization_id, recruiter_id, candidate_id, nvite_type, message)
      VALUES (p_job_id, p_org_id, uid, cid, 'direct', COALESCE(NULLIF(trim(p_message), ''), 'We found your profile relevant for ' || job_rec.title));
      INSERT INTO public.notifications (user_id, type, title, body, action_route, payload)
      VALUES (cid, 'nvite', 'New NVite from ' || org_rec.name, 'Invited to apply for ' || job_rec.title, '/seeker/inbox', jsonb_build_object('job_id', p_job_id));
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

-- Also prevent stored XSS external URLs & post-approval scam injection on job edits
CREATE OR REPLACE FUNCTION private.enforce_job_url_and_scam_rescore()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  risk_score int := COALESCE(NEW.moderation_risk_score, 0);
  risk_flags text[] := COALESCE(NEW.moderation_flags, ARRAY[]::text[]);
BEGIN
  IF NEW.external_apply_url IS NOT NULL AND trim(NEW.external_apply_url) <> '' THEN
    IF trim(NEW.external_apply_url) !~* '^https?://' THEN
      RAISE EXCEPTION 'External apply URL must use http:// or https://'
        USING ERRCODE = '22023';
    END IF;
  END IF;

  IF TG_OP = 'UPDATE' AND NOT (SELECT private.is_admin()) THEN
    IF NEW.description_md IS DISTINCT FROM OLD.description_md THEN
      IF NEW.description_md ~* '(registration\s*fee|security\s*deposit|pay\s*via\s*upi|processing\s*fee|refundable\s*fee)' THEN
        risk_score := GREATEST(risk_score, 65);
        IF NOT ('suspicious_fee_solicitation' = ANY(risk_flags)) THEN
          risk_flags := array_append(risk_flags, 'suspicious_fee_solicitation');
        END IF;
        NEW.moderation_risk_score := risk_score;
        NEW.moderation_flags := risk_flags;
        IF NEW.status = 'active' THEN
          NEW.status := 'pending_moderation';
        END IF;
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enforce_job_url_and_scam_rescore ON public.jobs;
CREATE TRIGGER trg_enforce_job_url_and_scam_rescore
  BEFORE INSERT OR UPDATE ON public.jobs
  FOR EACH ROW EXECUTE FUNCTION private.enforce_job_url_and_scam_rescore();

REVOKE ALL ON FUNCTION private.enforce_job_url_and_scam_rescore() FROM PUBLIC;
