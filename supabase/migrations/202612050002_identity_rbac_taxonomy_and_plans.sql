-- 0002_identity_rbac_taxonomy_and_plans.sql
-- Identity, RBAC (app_metadata synced), Notifications, Master Taxonomy, Plans, CMS & Settings

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name text NOT NULL DEFAULT '',
  email text NOT NULL DEFAULT '',
  phone text,
  phone_verified boolean NOT NULL DEFAULT false,
  email_verified boolean NOT NULL DEFAULT false,
  avatar_url text,
  active_role text NOT NULL DEFAULT 'seeker' CHECK (active_role IN ('seeker', 'recruiter', 'admin')),
  account_status text NOT NULL DEFAULT 'active' CHECK (account_status IN ('active', 'suspended', 'deleted_pending', 'anonymized')),
  last_seen_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX profiles_email_idx ON public.profiles (lower(email));
CREATE INDEX profiles_account_status_idx ON public.profiles (account_status);

CREATE TRIGGER trg_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE public.user_roles (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN (
    'seeker', 'recruiter', 'admin', 'super_admin',
    'kyc_officer', 'moderator', 'finance_admin', 'taxonomy_editor', 'support_agent'
  )),
  granted_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, role)
);

CREATE INDEX user_roles_user_id_idx ON public.user_roles (user_id);

-- Sync roles to auth.users.raw_app_meta_data so JWT claims reflect authoritative roles
CREATE OR REPLACE FUNCTION private.sync_role_to_app_metadata()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  target_uid uuid;
  role_list text[];
  primary_role text;
BEGIN
  target_uid := COALESCE(NEW.user_id, OLD.user_id);

  SELECT COALESCE(array_agg(DISTINCT role ORDER BY role), ARRAY['seeker'])
    INTO role_list
  FROM public.user_roles
  WHERE user_id = target_uid;

  IF role_list && ARRAY['super_admin', 'admin', 'kyc_officer', 'moderator', 'finance_admin', 'taxonomy_editor', 'support_agent'] THEN
    primary_role := 'admin';
  ELSIF 'recruiter' = ANY(role_list) THEN
    primary_role := 'recruiter';
  ELSE
    primary_role := 'seeker';
  END IF;

  UPDATE auth.users
  SET raw_app_meta_data = COALESCE(raw_app_meta_data, '{}'::jsonb)
    || jsonb_build_object('app_role', primary_role, 'roles', to_jsonb(role_list))
  WHERE id = target_uid;

  RETURN NULL;
END;
$$;

CREATE TRIGGER trg_sync_user_roles_meta
  AFTER INSERT OR UPDATE OR DELETE ON public.user_roles
  FOR EACH ROW EXECUTE FUNCTION private.sync_role_to_app_metadata();

-- Private RBAC Helper Functions (used inside RLS policies; always reads auth.uid() directly)
CREATE OR REPLACE FUNCTION private.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_roles
    WHERE user_id = (SELECT auth.uid())
      AND role IN ('admin', 'super_admin', 'kyc_officer', 'moderator', 'finance_admin', 'taxonomy_editor', 'support_agent')
  );
$$;

CREATE OR REPLACE FUNCTION private.has_admin_role(allowed_roles text[])
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_roles
    WHERE user_id = (SELECT auth.uid())
      AND role = ANY(allowed_roles)
  );
$$;

-- Secure first-admin bootstrap (only succeeds if NO super_admin exists yet)
CREATE OR REPLACE FUNCTION private.bootstrap_first_admin(target_email text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  target_uid uuid;
BEGIN
  IF EXISTS (SELECT 1 FROM public.user_roles WHERE role = 'super_admin') THEN
    RAISE EXCEPTION 'A super_admin already exists';
  END IF;

  SELECT id INTO target_uid FROM auth.users WHERE lower(email) = lower(target_email) LIMIT 1;
  IF target_uid IS NULL THEN
    RAISE EXCEPTION 'User not found: %', target_email;
  END IF;

  INSERT INTO public.user_roles (user_id, role)
  VALUES (target_uid, 'super_admin')
  ON CONFLICT (user_id, role) DO NOTHING;

  UPDATE public.profiles SET active_role = 'admin' WHERE id = target_uid;
  RETURN target_uid;
END;
$$;

-- Auto-create profile and non-admin default role on auth.users signup
CREATE OR REPLACE FUNCTION private.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  requested_intent text;
  initial_role text;
  display_name text;
BEGIN
  requested_intent := COALESCE(NEW.raw_user_meta_data ->> 'requested_role', 'seeker');
  -- Strictly restrict self-signup roles to seeker or recruiter (never admin!)
  IF requested_intent = 'recruiter' THEN
    initial_role := 'recruiter';
  ELSE
    initial_role := 'seeker';
  END IF;

  display_name := COALESCE(
    NULLIF(trim(NEW.raw_user_meta_data ->> 'full_name'), ''),
    NULLIF(trim(NEW.raw_user_meta_data ->> 'name'), ''),
    split_part(COALESCE(NEW.email, 'User'), '@', 1)
  );

  INSERT INTO public.profiles (
    id, full_name, email, phone, phone_verified, email_verified, avatar_url, active_role
  ) VALUES (
    NEW.id,
    display_name,
    COALESCE(NEW.email, ''),
    NEW.phone,
    NEW.phone_confirmed_at IS NOT NULL,
    NEW.email_confirmed_at IS NOT NULL,
    NEW.raw_user_meta_data ->> 'avatar_url',
    initial_role
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.user_roles (user_id, role)
  VALUES (NEW.id, initial_role)
  ON CONFLICT (user_id, role) DO NOTHING;

  RETURN NEW;
END;
$$;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION private.handle_new_user();

REVOKE ALL ON FUNCTION private.sync_role_to_app_metadata() FROM PUBLIC;
REVOKE ALL ON FUNCTION private.handle_new_user() FROM PUBLIC;
REVOKE ALL ON FUNCTION private.bootstrap_first_admin(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.is_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.is_admin() TO authenticated;
REVOKE ALL ON FUNCTION private.has_admin_role(text[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.has_admin_role(text[]) TO authenticated;

-- Notifications
CREATE TABLE public.notifications (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  type text NOT NULL,
  title text NOT NULL,
  body text NOT NULL DEFAULT '',
  action_route text,
  payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  is_read boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX notifications_user_unread_idx ON public.notifications (user_id, is_read, created_at DESC, id DESC);

-- Master Taxonomy
CREATE TABLE public.skills_master (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL UNIQUE,
  slug text NOT NULL UNIQUE,
  category text NOT NULL DEFAULT 'Technical',
  aliases text[] NOT NULL DEFAULT ARRAY[]::text[],
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX skills_master_trgm_idx ON public.skills_master USING gin (name extensions.gin_trgm_ops);
CREATE INDEX skills_master_aliases_idx ON public.skills_master USING gin (aliases);

CREATE TABLE public.locations_master (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  city text NOT NULL,
  state text NOT NULL DEFAULT '',
  country text NOT NULL DEFAULT 'India',
  metro_cluster text,
  is_popular boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  UNIQUE (city, state, country)
);
CREATE INDEX locations_master_city_trgm_idx ON public.locations_master USING gin (city extensions.gin_trgm_ops);

CREATE TABLE public.industries_master (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL UNIQUE,
  slug text NOT NULL UNIQUE,
  is_active boolean NOT NULL DEFAULT true
);

CREATE TABLE public.departments_master (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL UNIQUE,
  slug text NOT NULL UNIQUE,
  is_active boolean NOT NULL DEFAULT true
);

CREATE TABLE public.roles_master (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  department_id bigint REFERENCES public.departments_master(id) ON DELETE CASCADE,
  name text NOT NULL,
  slug text NOT NULL UNIQUE,
  is_active boolean NOT NULL DEFAULT true
);
CREATE INDEX roles_master_dept_idx ON public.roles_master (department_id);

CREATE TABLE public.institutes_master (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL UNIQUE,
  city text NOT NULL DEFAULT '',
  tier text NOT NULL DEFAULT 'standard' CHECK (tier IN ('tier_1', 'tier_2', 'standard')),
  is_active boolean NOT NULL DEFAULT true
);
CREATE INDEX institutes_master_trgm_idx ON public.institutes_master USING gin (name extensions.gin_trgm_ops);

-- Subscription Plans & FastForward Packs
CREATE TABLE public.subscription_plans (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  code text NOT NULL UNIQUE,
  name text NOT NULL,
  audience text NOT NULL CHECK (audience IN ('recruiter', 'seeker')),
  tier text NOT NULL,
  price_inr numeric(12,2) NOT NULL DEFAULT 0,
  price_usd numeric(12,2) NOT NULL DEFAULT 0,
  duration_days int NOT NULL DEFAULT 30,
  quotas jsonb NOT NULL DEFAULT '{}'::jsonb,
  features text[] NOT NULL DEFAULT ARRAY[]::text[],
  is_popular boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  sort_order int NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.promo_codes (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  code text NOT NULL UNIQUE,
  discount_pct numeric(5,2) NOT NULL CHECK (discount_pct > 0 AND discount_pct <= 100),
  audience text NOT NULL DEFAULT 'all' CHECK (audience IN ('all', 'recruiter', 'seeker')),
  max_uses int NOT NULL DEFAULT 100,
  used_count int NOT NULL DEFAULT 0,
  expires_at timestamptz,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- CMS: Hero Banners, Naukri 360/Minis, Blogs, Campus Contests & Webinars
CREATE TABLE public.cms_minis_banners (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  kind text NOT NULL CHECK (kind IN ('hero_banner', 'mini_news', 'career_blog', 'campus_contest', 'webinar')),
  title text NOT NULL,
  subtitle text NOT NULL DEFAULT '',
  body_md text NOT NULL DEFAULT '',
  tag text NOT NULL DEFAULT '',
  image_url text,
  action_route text,
  meta jsonb NOT NULL DEFAULT '{}'::jsonb,
  is_published boolean NOT NULL DEFAULT true,
  sort_order int NOT NULL DEFAULT 0,
  published_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX cms_minis_kind_pub_idx ON public.cms_minis_banners (kind, is_published, sort_order, published_at DESC);

-- Feature Flags & Global System Settings
CREATE TABLE public.system_settings (
  key text PRIMARY KEY,
  value jsonb NOT NULL DEFAULT '{}'::jsonb,
  description text NOT NULL DEFAULT '',
  updated_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);
