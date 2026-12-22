-- =============================================================================
-- Wave 5: Church Asset Custody Register, Media Pre-Flight & YouTube Automation
-- Repo: osucoc-dashboard-nuxt (admin.osucoc.org)
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. Church Asset Custody Register & History (Solves Grilling Q3.3)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.church_assets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  asset_tag text NOT NULL UNIQUE,
  name text NOT NULL,
  category text NOT NULL DEFAULT 'other' CHECK (
    category IN ('switcher', 'camera', 'audio', 'laptop', 'tablet', 'server', 'networking', 'lighting', 'cctv', 'building_tool', 'other')
  ),
  serial_number text,
  purchase_date date,
  purchase_cost_ghs numeric(12, 2),
  condition text NOT NULL DEFAULT 'good' CHECK (condition IN ('excellent', 'good', 'needs_repair', 'retired')),
  home_location text DEFAULT 'Media Booth',
  current_custodian_id bigint REFERENCES public.church_members(id) ON DELETE SET NULL,
  current_custodian_name text DEFAULT 'Media Booth (On Premises)',
  status text NOT NULL DEFAULT 'in_booth' CHECK (status IN ('in_booth', 'checked_out', 'in_repair', 'missing')),
  requires_certification boolean NOT NULL DEFAULT false,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Pre-seed Osu COC core verified equipment inventory
INSERT INTO public.church_assets (asset_tag, name, category, condition, home_location, current_custodian_name, status, requires_certification, notes) VALUES
  ('OCOC-SW-01', 'Osee GoStream Duet 8 ISO Switcher', 'switcher', 'excellent', 'Media Booth', 'Media Booth (On Premises)', 'in_booth', true, 'MANDATORY: Always run on Marstek UPS + cable strain-relief pigtails; certified operators only.'),
  ('OCOC-TAB-01', 'Usher Attendance & Social Editing iPad', 'tablet', 'good', 'Media Booth', 'Ushers / Media Team', 'in_booth', false, 'Dual-use Usher attendance check-in & CapCut social editing.'),
  ('OCOC-LAP-01', 'Apple MacBook Pro M2 (32GB RAM — Video Editing Rig)', 'laptop', 'excellent', 'Media Booth', 'Media Booth (On Premises)', 'in_booth', true, 'Dedicated sermon video editing workstation.'),
  ('OCOC-CAM-01', 'FoMaKo PTZ Camera #1 (Auditorium Front)', 'camera', 'good', 'Auditorium', 'Media Booth (On Premises)', 'in_booth', true, 'Primary stage PTZ camera.'),
  ('OCOC-CAM-02', 'FoMaKo PTZ Camera #2 (Auditorium Side)', 'camera', 'good', 'Auditorium', 'Media Booth (On Premises)', 'in_booth', true, 'Secondary angle PTZ camera.')
ON CONFLICT (asset_tag) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.asset_custody_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  asset_id uuid NOT NULL REFERENCES public.church_assets(id) ON DELETE CASCADE,
  action text NOT NULL CHECK (action IN ('check_out', 'check_in', 'inspection', 'repair_sent', 'repair_returned')),
  custodian_name text NOT NULL,
  recorded_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  condition_note text,
  expected_return_date date,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_asset_custody_logs_asset
  ON public.asset_custody_logs (asset_id, created_at DESC);

-- -----------------------------------------------------------------------------
-- 2. Sunday Media Pre-Flight Checklist (GoStream 8 Care SOP)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.media_preflight_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  service_date date NOT NULL DEFAULT CURRENT_DATE,
  operator_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  operator_name text NOT NULL,
  checklist jsonb NOT NULL DEFAULT '{}'::jsonb,
  passed boolean NOT NULL DEFAULT false,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_media_preflight_date
  ON public.media_preflight_logs (service_date DESC);

-- -----------------------------------------------------------------------------
-- 3. Automated YouTube Live Orchestration (Reconciled PLAN.md Phases 1-4)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.streaming_settings (
  id integer PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  auto_title_enabled boolean NOT NULL DEFAULT true,
  title_template text NOT NULL DEFAULT 'Sunday Worship Service — {date} | Church of Christ, Osu',
  auto_reset_youtube_enabled boolean NOT NULL DEFAULT true,
  primary_ingest_source text NOT NULL DEFAULT 'gcp_vm' CHECK (primary_ingest_source IN ('gcp_vm', 'local_server')),
  youtube_channel_id text DEFAULT 'UCa_yO-vx9AN86NJqpvyWQHw',
  youtube_refresh_token text,
  youtube_connected boolean NOT NULL DEFAULT false,
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO public.streaming_settings (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.streaming_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  source text NOT NULL DEFAULT 'gcp_vm' CHECK (source IN ('gcp_vm', 'local_server', 'manual')),
  event_type text NOT NULL,
  stream_name text,
  broadcast_title text,
  youtube_reset_triggered boolean NOT NULL DEFAULT false,
  status text NOT NULL DEFAULT 'ok',
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_streaming_logs_created
  ON public.streaming_logs (created_at DESC);

-- -----------------------------------------------------------------------------
-- 4. Grants & Role-Scoped RLS (Zero Anon Access; Refresh Token Never Exposed)
-- -----------------------------------------------------------------------------
ALTER TABLE public.church_assets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.asset_custody_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.media_preflight_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.streaming_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.streaming_logs ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.church_assets FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.asset_custody_logs FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.media_preflight_logs FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.streaming_settings FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.streaming_logs FROM PUBLIC, anon;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.church_assets TO authenticated;
GRANT SELECT, INSERT ON TABLE public.asset_custody_logs TO authenticated;
GRANT SELECT, INSERT ON TABLE public.media_preflight_logs TO authenticated;
GRANT SELECT ON TABLE public.streaming_logs TO authenticated;

-- streaming_settings is accessed ONLY via server API routes using service_role
-- so youtube_refresh_token is NEVER readable by browser clients!
GRANT ALL ON TABLE public.church_assets TO service_role;
GRANT ALL ON TABLE public.asset_custody_logs TO service_role;
GRANT ALL ON TABLE public.media_preflight_logs TO service_role;
GRANT ALL ON TABLE public.streaming_settings TO service_role;
GRANT ALL ON TABLE public.streaming_logs TO service_role;

-- church_assets policies
DROP POLICY IF EXISTS "church_assets_select_roles" ON public.church_assets;
CREATE POLICY "church_assets_select_roles"
  ON public.church_assets FOR SELECT
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'media_lead', 'ministry_leader']));

DROP POLICY IF EXISTS "church_assets_write_media" ON public.church_assets;
CREATE POLICY "church_assets_write_media"
  ON public.church_assets FOR INSERT
  TO authenticated
  WITH CHECK (private.has_role(ARRAY['super_admin', 'media_lead']));

DROP POLICY IF EXISTS "church_assets_update_media" ON public.church_assets;
CREATE POLICY "church_assets_update_media"
  ON public.church_assets FOR UPDATE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'media_lead']))
  WITH CHECK (private.has_role(ARRAY['super_admin', 'media_lead']));

DROP POLICY IF EXISTS "church_assets_delete_admin" ON public.church_assets;
CREATE POLICY "church_assets_delete_admin"
  ON public.church_assets FOR DELETE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin']));

-- asset_custody_logs policies
DROP POLICY IF EXISTS "asset_custody_logs_select_roles" ON public.asset_custody_logs;
CREATE POLICY "asset_custody_logs_select_roles"
  ON public.asset_custody_logs FOR SELECT
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'media_lead', 'ministry_leader']));

DROP POLICY IF EXISTS "asset_custody_logs_insert_media" ON public.asset_custody_logs;
CREATE POLICY "asset_custody_logs_insert_media"
  ON public.asset_custody_logs FOR INSERT
  TO authenticated
  WITH CHECK (private.has_role(ARRAY['super_admin', 'media_lead']));

-- media_preflight_logs policies
DROP POLICY IF EXISTS "media_preflight_select_roles" ON public.media_preflight_logs;
CREATE POLICY "media_preflight_select_roles"
  ON public.media_preflight_logs FOR SELECT
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'media_lead']));

DROP POLICY IF EXISTS "media_preflight_insert_media" ON public.media_preflight_logs;
CREATE POLICY "media_preflight_insert_media"
  ON public.media_preflight_logs FOR INSERT
  TO authenticated
  WITH CHECK (private.has_role(ARRAY['super_admin', 'media_lead']));

-- streaming_logs policies
DROP POLICY IF EXISTS "streaming_logs_select_media" ON public.streaming_logs;
CREATE POLICY "streaming_logs_select_media"
  ON public.streaming_logs FOR SELECT
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'media_lead']));

COMMIT;
