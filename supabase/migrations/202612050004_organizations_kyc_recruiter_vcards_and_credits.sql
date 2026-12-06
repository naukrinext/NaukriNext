-- 0004_organizations_kyc_recruiter_vcards_and_credits.sql
-- Organizations, KYC Docs, Team RBAC + Public Recruiter vCards, Followers, Agency Links, Atomic Credit Ledger, Resdex & Talent Pools

CREATE TABLE public.organizations (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  slug text NOT NULL UNIQUE,
  name text NOT NULL,
  legal_name text NOT NULL DEFAULT '',
  logo_url text,
  banner_url text,
  website_url text,
  official_domain text NOT NULL DEFAULT '',
  is_agency boolean NOT NULL DEFAULT false,
  company_type text NOT NULL DEFAULT 'startup' CHECK (company_type IN ('foreign_mnc', 'indian_mnc', 'startup', 'unicorn', 'corporate', 'agency', 'psu')),
  industry_id bigint REFERENCES public.industries_master(id) ON DELETE SET NULL,
  industry_name text NOT NULL DEFAULT '',
  headcount_range text NOT NULL DEFAULT '11-50',
  hq_city text NOT NULL DEFAULT '',
  about text NOT NULL DEFAULT '',
  perks text[] NOT NULL DEFAULT ARRAY[]::text[],
  media_gallery jsonb NOT NULL DEFAULT '[]'::jsonb,
  kyc_status text NOT NULL DEFAULT 'unverified' CHECK (kyc_status IN ('unverified', 'pending', 'verified', 'rejected', 'suspended')),
  kyc_rejection_reason text,
  verified_at timestamptz,
  avg_rating numeric(3,2) NOT NULL DEFAULT 0.0,
  reviews_count int NOT NULL DEFAULT 0,
  followers_count int NOT NULL DEFAULT 0,
  avg_response_hours numeric(6,2) NOT NULL DEFAULT 24.0,
  response_rate_pct numeric(5,2) NOT NULL DEFAULT 85.0,
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX organizations_name_trgm_idx ON public.organizations USING gin (name extensions.gin_trgm_ops);
CREATE INDEX organizations_kyc_status_idx ON public.organizations (kyc_status);
CREATE INDEX organizations_company_type_idx ON public.organizations (company_type);

CREATE TRIGGER trg_organizations_updated_at
  BEFORE UPDATE ON public.organizations
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE public.org_kyc_documents (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  doc_type text NOT NULL CHECK (doc_type IN ('gstin', 'cin', 'pan', 'incorporation_cert', 'auth_letter')),
  doc_number_masked text NOT NULL DEFAULT '',
  storage_path text NOT NULL,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'verified', 'rejected')),
  reviewer_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  reviewer_note text,
  submitted_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz
);
CREATE INDEX org_kyc_docs_org_idx ON public.org_kyc_documents (organization_id, status);

CREATE TABLE public.org_members (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  org_role text NOT NULL DEFAULT 'lead_recruiter' CHECK (org_role IN ('owner', 'lead_recruiter', 'hiring_manager', 'interviewer', 'agency_recruiter')),
  designation text NOT NULL DEFAULT 'Talent Acquisition Specialist',
  bio text NOT NULL DEFAULT '',
  hiring_domains text[] NOT NULL DEFAULT ARRAY[]::text[],
  closed_roles_count int NOT NULL DEFAULT 0,
  followers_count int NOT NULL DEFAULT 0,
  is_public_recruiter boolean NOT NULL DEFAULT true,
  vcard_theme text NOT NULL DEFAULT 'cobalt',
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('invited', 'active', 'deactivated')),
  invited_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  joined_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (organization_id, user_id)
);
CREATE INDEX org_members_user_idx ON public.org_members (user_id, status);
CREATE INDEX org_members_org_idx ON public.org_members (organization_id, status);

CREATE TABLE public.org_followers (
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (organization_id, user_id)
);

CREATE OR REPLACE FUNCTION private.sync_org_followers_count()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  oid bigint;
BEGIN
  oid := COALESCE(NEW.organization_id, OLD.organization_id);
  UPDATE public.organizations
  SET followers_count = (SELECT count(*) FROM public.org_followers WHERE organization_id = oid)
  WHERE id = oid;
  RETURN NULL;
END;
$$;

CREATE TRIGGER trg_org_followers_cnt
  AFTER INSERT OR DELETE ON public.org_followers
  FOR EACH ROW EXECUTE FUNCTION private.sync_org_followers_count();

CREATE TABLE public.recruiter_followers (
  recruiter_user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  candidate_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (recruiter_user_id, candidate_id)
);

CREATE OR REPLACE FUNCTION private.sync_recruiter_followers_count()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  rid uuid;
BEGIN
  rid := COALESCE(NEW.recruiter_user_id, OLD.recruiter_user_id);
  UPDATE public.org_members
  SET followers_count = (SELECT count(*) FROM public.recruiter_followers WHERE recruiter_user_id = rid)
  WHERE user_id = rid;
  RETURN NULL;
END;
$$;

CREATE TRIGGER trg_recruiter_followers_cnt
  AFTER INSERT OR DELETE ON public.recruiter_followers
  FOR EACH ROW EXECUTE FUNCTION private.sync_recruiter_followers_count();

-- Vendor / Agency Management (Naukri RMS / eHire)
CREATE TABLE public.org_vendor_links (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  client_org_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  agency_org_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  ownership_window_days int NOT NULL DEFAULT 90,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('pending', 'active', 'paused', 'terminated')),
  submitted_count int NOT NULL DEFAULT 0,
  hired_count int NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (client_org_id, agency_org_id)
);

CREATE TABLE public.org_subscriptions (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  plan_id bigint NOT NULL REFERENCES public.subscription_plans(id),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'expired', 'cancelled')),
  starts_at timestamptz NOT NULL DEFAULT now(),
  ends_at timestamptz NOT NULL,
  amount_paid numeric(12,2) NOT NULL DEFAULT 0,
  currency text NOT NULL DEFAULT 'INR',
  payment_ref text,
  invoice_number text,
  invoice_pdf_path text,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX org_subs_org_status_idx ON public.org_subscriptions (organization_id, status, ends_at DESC);

CREATE TABLE public.credit_ledger (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  credit_type text NOT NULL CHECK (credit_type IN ('job_post', 'hot_vacancy', 'resdex_unlock', 'nvite', 'ai_match')),
  delta int NOT NULL,
  balance_after int NOT NULL CHECK (balance_after >= 0),
  reference_type text,
  reference_id text,
  actor_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  note text NOT NULL DEFAULT '',
  expires_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX credit_ledger_org_type_idx ON public.credit_ledger (organization_id, credit_type, id DESC);

CREATE TABLE public.resdex_unlocks (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  candidate_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  unlocked_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  unlocked_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '30 days'),
  UNIQUE (organization_id, candidate_id)
);
CREATE INDEX resdex_unlocks_org_cand_idx ON public.resdex_unlocks (organization_id, candidate_id, expires_at);

CREATE TABLE public.resdex_saved_searches (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  recruiter_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  name text NOT NULL,
  boolean_query text NOT NULL DEFAULT '',
  filters jsonb NOT NULL DEFAULT '{}'::jsonb,
  alert_enabled boolean NOT NULL DEFAULT true,
  last_run_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.profile_views (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  candidate_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  organization_id bigint REFERENCES public.organizations(id) ON DELETE SET NULL,
  viewer_recruiter_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  source text NOT NULL DEFAULT 'resdex' CHECK (source IN ('search', 'resdex', 'application')),
  viewed_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX profile_views_cand_idx ON public.profile_views (candidate_id, viewed_at DESC);

CREATE TABLE public.talent_pools (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id bigint NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  name text NOT NULL,
  description text NOT NULL DEFAULT '',
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX talent_pools_org_idx ON public.talent_pools (organization_id);

CREATE TABLE public.talent_pool_members (
  pool_id bigint NOT NULL REFERENCES public.talent_pools(id) ON DELETE CASCADE,
  candidate_id uuid NOT NULL REFERENCES public.candidate_profiles(user_id) ON DELETE CASCADE,
  added_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  tag text NOT NULL DEFAULT 'Silver Medalist',
  note text NOT NULL DEFAULT '',
  added_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (pool_id, candidate_id)
);

-- Private Org Membership Helpers (always reads caller's auth.uid())
CREATE OR REPLACE FUNCTION private.is_org_member(target_org_id bigint)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.org_members
    WHERE organization_id = target_org_id
      AND user_id = (SELECT auth.uid())
      AND status = 'active'
  );
$$;

CREATE OR REPLACE FUNCTION private.has_org_role(target_org_id bigint, allowed_roles text[])
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.org_members
    WHERE organization_id = target_org_id
      AND user_id = (SELECT auth.uid())
      AND status = 'active'
      AND org_role = ANY(allowed_roles)
  );
$$;

CREATE OR REPLACE FUNCTION private.get_org_credit_balance(target_org_id bigint, ctype text)
RETURNS int
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT COALESCE(
    (SELECT balance_after FROM public.credit_ledger
     WHERE organization_id = target_org_id AND credit_type = ctype
     ORDER BY id DESC LIMIT 1),
    0
  );
$$;

REVOKE ALL ON FUNCTION private.sync_org_followers_count() FROM PUBLIC;
REVOKE ALL ON FUNCTION private.sync_recruiter_followers_count() FROM PUBLIC;
REVOKE ALL ON FUNCTION private.is_org_member(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.is_org_member(bigint) TO authenticated;
REVOKE ALL ON FUNCTION private.has_org_role(bigint, text[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.has_org_role(bigint, text[]) TO authenticated;
REVOKE ALL ON FUNCTION private.get_org_credit_balance(bigint, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.get_org_credit_balance(bigint, text) TO authenticated;
