-- =============================================================================
-- Wave 1A-1: RBAC Foundation, Benevolence Zones & Zero-Anon RLS Lockdown
-- Repo: osucoc-dashboard-nuxt (admin.osucoc.org)
-- Audit Items: 5.1 (RLS Lockdown), 5.4 (Invite Role-Gate support), PM-1 (OAuth Gate)
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. Benevolence & Visitation Zones (Osu COC's 4 Official Zones)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.zones (
  id integer PRIMARY KEY,
  name text NOT NULL UNIQUE,
  areas text[] NOT NULL DEFAULT '{}',
  whatsapp_group_label text,
  created_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO public.zones (id, name, areas) VALUES
  (1, 'Zone 1 — Osu & Environs', ARRAY['Osu', 'La', 'Cantonments', 'Labone', 'Burma Camp']),
  (2, 'Zone 2 — Diaspora / North-West', ARRAY['Ofankor', 'Pokuase', 'Oyarifa', 'Amasaman', 'Medie']),
  (3, 'Zone 3 — East / Tema Corridor', ARRAY['Lashibi', 'Teshie', 'Nungua', 'Spintex', 'Tema']),
  (4, 'Zone 4 — Central / West Accra', ARRAY['Adabraka', 'Asylum Down', 'Kaneshie', 'Odorkor', 'Achimota', 'Dansoman'])
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  areas = EXCLUDED.areas;

-- -----------------------------------------------------------------------------
-- 2. Extend public.profiles with Authoritative RBAC Columns
-- -----------------------------------------------------------------------------
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS email text,
  ADD COLUMN IF NOT EXISTS role text NOT NULL DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS zone_id integer REFERENCES public.zones(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS ministry_slug text,
  ADD COLUMN IF NOT EXISTS member_id bigint REFERENCES public.church_members(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS invited_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'profiles_role_check' AND conrelid = 'public.profiles'::regclass
  ) THEN
    ALTER TABLE public.profiles
      ADD CONSTRAINT profiles_role_check
      CHECK (role IN (
        'super_admin',
        'secretary',
        'usher',
        'visitation_lead',
        'media_lead',
        'ministry_leader',
        'pending'
      ));
  END IF;
END $$;

-- Backfill email from auth.users for all existing profiles
UPDATE public.profiles p
SET email = u.email
FROM auth.users u
WHERE p.id = u.id
  AND (p.email IS NULL OR p.email = '');

-- Ensure every existing auth.users row has a matching profile row
INSERT INTO public.profiles (id, email, full_name, avatar_url, role, is_active)
SELECT
  u.id,
  u.email,
  COALESCE(u.raw_user_meta_data->>'full_name', u.raw_user_meta_data->>'name'),
  u.raw_user_meta_data->>'avatar_url',
  'pending',
  false
FROM auth.users u
WHERE NOT EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = u.id);

-- Promote verified existing Osu COC accounts so no active operator is locked out
UPDATE public.profiles
SET role = 'super_admin', is_active = true, updated_at = now()
WHERE lower(COALESCE(email, '')) IN (
  'fletcher.nathan.a@gmail.com',
  'nathan@osucoc.org',
  '0544058811@awayb.us',
  'faa018a@hcuc.edu.gh',
  'freddiecom10@gmail.com',
  'desmond2275@gmail.com'
);

UPDATE public.profiles
SET role = 'usher', is_active = true, updated_at = now()
WHERE lower(COALESCE(email, '')) IN (
  'ushers@osucoc.org',
  'aidoo.amos@gmail.com',
  'gyamfi.padu@gmail.com'
)
AND role = 'pending';

-- -----------------------------------------------------------------------------
-- 3. Server-Managed Pending Invites (Never Trust Client-Editable user_metadata)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.pending_invites (
  email text PRIMARY KEY,
  role text NOT NULL CHECK (role IN (
    'super_admin',
    'secretary',
    'usher',
    'visitation_lead',
    'media_lead',
    'ministry_leader'
  )),
  full_name text,
  zone_id integer REFERENCES public.zones(id) ON DELETE SET NULL,
  ministry_slug text,
  invited_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  invited_at timestamptz NOT NULL DEFAULT now(),
  accepted_at timestamptz
);

-- -----------------------------------------------------------------------------
-- 4. Private Schema for SECURITY DEFINER Role Helpers (Supabase Best Practice)
-- -----------------------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon;
GRANT USAGE ON SCHEMA private TO authenticated, service_role;

CREATE OR REPLACE FUNCTION private.current_user_role()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
  SELECT COALESCE(
    (
      SELECT p.role
      FROM public.profiles p
      WHERE p.id = auth.uid()
        AND p.is_active = true
      LIMIT 1
    ),
    'pending'
  );
$$;

CREATE OR REPLACE FUNCTION private.has_role(allowed_roles text[])
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
  SELECT auth.uid() IS NOT NULL
    AND private.current_user_role() = ANY(allowed_roles);
$$;

REVOKE ALL ON FUNCTION private.current_user_role() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.has_role(text[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.current_user_role() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.has_role(text[]) TO authenticated, service_role;

-- -----------------------------------------------------------------------------
-- 5. Triggers: Protect Role Columns & Handle New Auth Users Safely
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.protect_profile_role_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, auth
AS $$
BEGIN
  -- Allow postgres/supabase_admin migrations, service_role server APIs, or active super_admin
  IF current_user IN ('postgres', 'supabase_admin', 'service_role')
     OR COALESCE(current_setting('request.jwt.claim.role', true), '') = 'service_role'
     OR private.has_role(ARRAY['super_admin']) THEN
    RETURN NEW;
  END IF;

  -- Non-super_admin users cannot change their own role, active status, or invited_by
  IF NEW.role IS DISTINCT FROM OLD.role
     OR NEW.is_active IS DISTINCT FROM OLD.is_active
     OR NEW.invited_by IS DISTINCT FROM OLD.invited_by THEN
    RAISE EXCEPTION 'Only super_admin can modify role or activation status'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_profile_role_columns ON public.profiles;
CREATE TRIGGER trg_protect_profile_role_columns
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.protect_profile_role_columns();

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  inv public.pending_invites%ROWTYPE;
  resolved_role text := 'pending';
  resolved_active boolean := false;
  resolved_name text;
  resolved_zone integer := NULL;
  resolved_ministry text := NULL;
  resolved_invited_by uuid := NULL;
BEGIN
  SELECT * INTO inv
  FROM public.pending_invites
  WHERE lower(email) = lower(COALESCE(NEW.email, ''))
    AND accepted_at IS NULL
  LIMIT 1;

  IF FOUND THEN
    resolved_role := inv.role;
    resolved_active := true;
    resolved_name := COALESCE(inv.full_name, NEW.raw_user_meta_data->>'full_name', NEW.raw_user_meta_data->>'name');
    resolved_zone := inv.zone_id;
    resolved_ministry := inv.ministry_slug;
    resolved_invited_by := inv.invited_by;

    UPDATE public.pending_invites
    SET accepted_at = now()
    WHERE lower(email) = lower(COALESCE(NEW.email, ''));
  ELSE
    resolved_name := COALESCE(NEW.raw_user_meta_data->>'full_name', NEW.raw_user_meta_data->>'name');
  END IF;

  INSERT INTO public.profiles (
    id, email, full_name, avatar_url, role, is_active, zone_id, ministry_slug, invited_by
  )
  VALUES (
    NEW.id,
    NEW.email,
    resolved_name,
    NEW.raw_user_meta_data->>'avatar_url',
    resolved_role,
    resolved_active,
    resolved_zone,
    resolved_ministry,
    resolved_invited_by
  )
  ON CONFLICT (id) DO UPDATE SET
    email = COALESCE(EXCLUDED.email, public.profiles.email),
    full_name = COALESCE(public.profiles.full_name, EXCLUDED.full_name),
    avatar_url = COALESCE(EXCLUDED.avatar_url, public.profiles.avatar_url),
    updated_at = now();

  RETURN NEW;
END;
$$;

-- -----------------------------------------------------------------------------
-- 6. Revoke All Anon Grants + Fix Default Privileges (Audit 5.1)
-- -----------------------------------------------------------------------------
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE ALL ON TABLES FROM anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE ALL ON SEQUENCES FROM anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE ALL ON FUNCTIONS FROM anon;

REVOKE ALL ON TABLE public.attendance FROM anon;
REVOKE ALL ON TABLE public.church_members FROM anon;
REVOKE ALL ON TABLE public.church_visitors FROM anon;
REVOKE ALL ON TABLE public.profiles FROM anon;
REVOKE ALL ON TABLE public.zones FROM anon;
REVOKE ALL ON TABLE public.pending_invites FROM anon;
REVOKE ALL ON SEQUENCE public.attendance_id_seq FROM anon;
REVOKE ALL ON SEQUENCE public.church_members_id_seq FROM anon;
REVOKE ALL ON SEQUENCE public.church_visitors_id_seq FROM anon;

-- Ensure authenticated + service_role have explicit table/sequence grants
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.attendance TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.church_members TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.church_visitors TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.profiles TO authenticated;
GRANT SELECT ON TABLE public.zones TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.pending_invites TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.attendance_id_seq TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.church_members_id_seq TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.church_visitors_id_seq TO authenticated;

GRANT ALL ON TABLE public.zones TO service_role;
GRANT ALL ON TABLE public.pending_invites TO service_role;

-- -----------------------------------------------------------------------------
-- 7. Drop All Legacy Wide-Open Policies & Apply Role-Scoped RLS
-- -----------------------------------------------------------------------------
ALTER TABLE public.attendance ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.church_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.church_visitors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.zones ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pending_invites ENABLE ROW LEVEL SECURITY;

-- Drop insecure legacy policies
DROP POLICY IF EXISTS "Enable read access for all users" ON public.attendance;
DROP POLICY IF EXISTS "play" ON public.attendance;
DROP POLICY IF EXISTS "play" ON public.church_members;
DROP POLICY IF EXISTS "play" ON public.church_visitors;
DROP POLICY IF EXISTS "Public profiles are viewable by everyone." ON public.profiles;
DROP POLICY IF EXISTS "Users can insert their own profile." ON public.profiles;
DROP POLICY IF EXISTS "Users can update own profile." ON public.profiles;

-- --- profiles ---
DROP POLICY IF EXISTS "profiles_select_self_or_admin" ON public.profiles;
CREATE POLICY "profiles_select_self_or_admin"
  ON public.profiles FOR SELECT
  TO authenticated
  USING (
    (SELECT auth.uid()) = id
    OR private.has_role(ARRAY['super_admin', 'secretary'])
  );

DROP POLICY IF EXISTS "profiles_update_self_or_super_admin" ON public.profiles;
CREATE POLICY "profiles_update_self_or_super_admin"
  ON public.profiles FOR UPDATE
  TO authenticated
  USING (
    (SELECT auth.uid()) = id
    OR private.has_role(ARRAY['super_admin'])
  )
  WITH CHECK (
    (SELECT auth.uid()) = id
    OR private.has_role(ARRAY['super_admin'])
  );

-- --- zones ---
DROP POLICY IF EXISTS "zones_select_active_roles" ON public.zones;
CREATE POLICY "zones_select_active_roles"
  ON public.zones FOR SELECT
  TO authenticated
  USING (
    private.has_role(ARRAY['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'])
  );

-- --- pending_invites ---
DROP POLICY IF EXISTS "pending_invites_admin_all" ON public.pending_invites;
CREATE POLICY "pending_invites_admin_all"
  ON public.pending_invites FOR ALL
  TO authenticated
  USING (private.has_role(ARRAY['super_admin']))
  WITH CHECK (private.has_role(ARRAY['super_admin']));

DROP POLICY IF EXISTS "pending_invites_secretary_select" ON public.pending_invites;
CREATE POLICY "pending_invites_secretary_select"
  ON public.pending_invites FOR SELECT
  TO authenticated
  USING (private.has_role(ARRAY['secretary']));

-- --- church_members ---
-- Note: Ushers CAN view phone numbers (PM-D2) to export PDFs for Stephen Eklo;
-- Visitation Leads can view all 4 zones (PM-D4).
DROP POLICY IF EXISTS "church_members_select_roles" ON public.church_members;
CREATE POLICY "church_members_select_roles"
  ON public.church_members FOR SELECT
  TO authenticated
  USING (
    private.has_role(ARRAY['super_admin', 'secretary', 'usher', 'visitation_lead', 'ministry_leader'])
  );

DROP POLICY IF EXISTS "church_members_insert_roles" ON public.church_members;
CREATE POLICY "church_members_insert_roles"
  ON public.church_members FOR INSERT
  TO authenticated
  WITH CHECK (
    private.has_role(ARRAY['super_admin', 'secretary'])
  );

DROP POLICY IF EXISTS "church_members_update_roles" ON public.church_members;
CREATE POLICY "church_members_update_roles"
  ON public.church_members FOR UPDATE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary']))
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary']));

DROP POLICY IF EXISTS "church_members_delete_super_admin" ON public.church_members;
CREATE POLICY "church_members_delete_super_admin"
  ON public.church_members FOR DELETE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin']));

-- --- attendance ---
DROP POLICY IF EXISTS "attendance_select_roles" ON public.attendance;
CREATE POLICY "attendance_select_roles"
  ON public.attendance FOR SELECT
  TO authenticated
  USING (
    private.has_role(ARRAY['super_admin', 'secretary', 'usher', 'visitation_lead', 'ministry_leader'])
  );

DROP POLICY IF EXISTS "attendance_insert_roles" ON public.attendance;
CREATE POLICY "attendance_insert_roles"
  ON public.attendance FOR INSERT
  TO authenticated
  WITH CHECK (
    private.has_role(ARRAY['super_admin', 'secretary', 'usher'])
  );

DROP POLICY IF EXISTS "attendance_update_roles" ON public.attendance;
CREATE POLICY "attendance_update_roles"
  ON public.attendance FOR UPDATE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary']))
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary']));

DROP POLICY IF EXISTS "attendance_delete_roles" ON public.attendance;
CREATE POLICY "attendance_delete_roles"
  ON public.attendance FOR DELETE
  TO authenticated
  USING (
    private.has_role(ARRAY['super_admin', 'secretary', 'usher'])
  );

-- --- church_visitors ---
DROP POLICY IF EXISTS "church_visitors_select_roles" ON public.church_visitors;
CREATE POLICY "church_visitors_select_roles"
  ON public.church_visitors FOR SELECT
  TO authenticated
  USING (
    private.has_role(ARRAY['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'])
  );

DROP POLICY IF EXISTS "church_visitors_insert_roles" ON public.church_visitors;
CREATE POLICY "church_visitors_insert_roles"
  ON public.church_visitors FOR INSERT
  TO authenticated
  WITH CHECK (
    private.has_role(ARRAY['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead'])
  );

DROP POLICY IF EXISTS "church_visitors_update_roles" ON public.church_visitors;
CREATE POLICY "church_visitors_update_roles"
  ON public.church_visitors FOR UPDATE
  TO authenticated
  USING (
    private.has_role(ARRAY['super_admin', 'secretary', 'visitation_lead'])
  )
  WITH CHECK (
    private.has_role(ARRAY['super_admin', 'secretary', 'visitation_lead'])
  );

DROP POLICY IF EXISTS "church_visitors_delete_admin" ON public.church_visitors;
CREATE POLICY "church_visitors_delete_admin"
  ON public.church_visitors FOR DELETE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary']));

COMMIT;
