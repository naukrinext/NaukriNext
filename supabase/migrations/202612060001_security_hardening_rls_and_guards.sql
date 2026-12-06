-- 202612060001_security_hardening_rls_and_guards.sql
-- Hardens system_settings visibility, private storage bucket isolation, and
-- tamper-proof protection of sensitive profile security attributes.

-- 1. Restrict public/seeker/recruiter reads on public.system_settings strictly
--    to whitelisted public config keys; internal Admin configs stay Admin-only.
DROP POLICY IF EXISTS "settings_public_read" ON public.system_settings;
CREATE POLICY "settings_public_read" ON public.system_settings
FOR SELECT TO anon, authenticated
USING (
  key IN (
    'feature_flags',
    'platform_announcement',
    'maintenance_mode',
    'homepage_layout',
    'seo_pages',
    'ad_slots',
    'domain_rules'
  )
  OR (SELECT private.is_admin())
);

-- 2. Protect critical security columns on public.profiles against direct REST tampering.
--    Only SECURITY DEFINER RPCs (current_user = postgres), service_role, or verified Admins
--    may change account_status, email_verified, phone_verified, or active_role.
CREATE OR REPLACE FUNCTION private.protect_sensitive_profile_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') AND NOT (SELECT private.is_admin()) THEN
    IF NEW.account_status IS DISTINCT FROM OLD.account_status
       OR NEW.email_verified IS DISTINCT FROM OLD.email_verified
       OR NEW.phone_verified IS DISTINCT FROM OLD.phone_verified
       OR NEW.active_role IS DISTINCT FROM OLD.active_role THEN
      RAISE EXCEPTION 'Forbidden: protected account security attributes cannot be modified directly'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_sensitive_profile_columns ON public.profiles;
CREATE TRIGGER trg_protect_sensitive_profile_columns
BEFORE UPDATE ON public.profiles
FOR EACH ROW
EXECUTE FUNCTION private.protect_sensitive_profile_columns();

-- 3. Lock down Storage bucket policies so users cannot read/clobber other tenants' files.
DROP POLICY IF EXISTS "private_media_owner_read" ON storage.objects;
CREATE POLICY "private_media_owner_read" ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id IN ('profile-videos', 'offer-letters', 'chat-attachments')
  AND (
    (storage.foldername(name))[1] = (SELECT auth.uid())::text
    OR owner = (SELECT auth.uid())
    OR (SELECT private.is_admin())
  )
);

DROP POLICY IF EXISTS "private_media_owner_insert" ON storage.objects;
CREATE POLICY "private_media_owner_insert" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id IN ('profile-videos', 'offer-letters', 'chat-attachments')
  AND (
    (storage.foldername(name))[1] = (SELECT auth.uid())::text
    OR (
      bucket_id = 'offer-letters'
      AND (storage.foldername(name))[1] ~ '^[0-9]+$'
      AND (SELECT private.is_org_member(((storage.foldername(name))[1])::bigint))
    )
  )
);

DROP POLICY IF EXISTS "kyc_docs_insert" ON storage.objects;
CREATE POLICY "kyc_docs_insert" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'kyc-documents'
  AND (storage.foldername(name))[1] ~ '^[0-9]+$'
  AND (SELECT private.is_org_member(((storage.foldername(name))[1])::bigint))
);

DROP POLICY IF EXISTS "company_assets_insert" ON storage.objects;
CREATE POLICY "company_assets_insert" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id IN ('company-logos', 'company-media')
  AND (storage.foldername(name))[1] ~ '^[0-9]+$'
  AND (SELECT private.is_org_member(((storage.foldername(name))[1])::bigint))
);
