-- =============================================================================
-- Wave 4: Secretary's Desk (Announcements, 2027 Master Calendar & Audit Log)
-- Repo: osucoc-dashboard-nuxt (admin.osucoc.org)
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. Announcements (with Wed Bible Class & Fri Prayer Structured Support)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.announcements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL,
  body text NOT NULL,
  category text NOT NULL DEFAULT 'general' CHECK (
    category IN (
      'general',
      'wed_bible_class',
      'fri_prayer',
      'ministry_event',
      'bereavement',
      'thanksgiving',
      'urgent'
    )
  ),
  resource_person text,
  publish_from date NOT NULL DEFAULT CURRENT_DATE,
  publish_until date,
  show_on_website boolean NOT NULL DEFAULT true,
  show_on_slides boolean NOT NULL DEFAULT true,
  show_in_bulletin boolean NOT NULL DEFAULT true,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'approved', 'published', 'archived')),
  wiki_sync_status text NOT NULL DEFAULT 'not_sent' CHECK (
    wiki_sync_status IN ('not_sent', 'pending_sync', 'synced', 'failed')
  ),
  wiki_doc_id text,
  wiki_sync_error text,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  approved_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_announcements_status_dates
  ON public.announcements (status, publish_from, publish_until);

-- -----------------------------------------------------------------------------
-- 2. 2027 Master Church Calendar (church_events)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.church_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL,
  ministry_slug text NOT NULL DEFAULT 'general',
  start_date date NOT NULL,
  end_date date,
  start_time time,
  location text DEFAULT 'Church Auditorium, Osu',
  description text,
  is_public boolean NOT NULL DEFAULT true,
  budget_ref text,
  status text NOT NULL DEFAULT 'confirmed' CHECK (status IN ('tentative', 'confirmed', 'completed', 'cancelled')),
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (title, start_date)
);

CREATE INDEX IF NOT EXISTS idx_church_events_start_date
  ON public.church_events (start_date ASC);

-- Pre-seed confirmed 2027 Osu COC Master Calendar milestones
INSERT INTO public.church_events (title, ministry_slug, start_date, end_date, location, description, is_public, status) VALUES
  ('First Sunday Thanksgiving Service', 'edification', '2027-01-03', '2027-01-03', 'Church Auditorium, Osu', 'Opening Sunday Thanksgiving for 2027.', true, 'confirmed'),
  ('2027 Revival Week', 'edification', '2027-01-04', '2027-01-08', 'Church Auditorium, Osu', 'Annual Revival Week (in-person 6–8 Jan).', true, 'confirmed'),
  ('Attendance Register Cutover Prep (Lookup Boards)', 'media', '2027-01-17', '2027-01-17', 'Church Lobby, Osu', 'Week 1 prep: A1 alphabetical Old→New Church Number boards & announcements.', false, 'confirmed'),
  ('Attendance Register Dual-Lookup Dry Run', 'media', '2027-01-31', '2027-01-31', 'Church Entrance, Osu', 'Week 3 dry run using Usher iPad dual-lookup before official cutover.', false, 'confirmed'),
  ('Official Attendance Register Cutover (New Church Numbers)', 'media', '2027-02-07', '2027-02-07', 'Church Auditorium, Osu', 'Official SQL cutover to consolidated active register with entrance Help Desk.', false, 'confirmed'),
  ('Q1 End-of-Quarter Half-Night Prayer', 'edification', '2027-03-19', '2027-03-19', 'Church Auditorium, Osu', 'Quarterly congregation half-night prayer fellowship.', true, 'confirmed'),
  ('Bring a Friend Day', 'edification', '2027-04-25', '2027-04-25', 'Church Auditorium, Osu', 'Congregation-wide evangelistic Sunday.', true, 'confirmed'),
  ('1 May Church Fellowship', 'edification', '2027-05-01', '2027-05-01', 'Church of Christ, Osu', 'Annual 1 May Fellowship led by Foster & team.', true, 'confirmed'),
  ('Q2 Half-Night Prayer', 'edification', '2027-06-25', '2027-06-25', 'Church Auditorium, Osu', 'Mid-year quarterly half-night prayer.', true, 'confirmed'),
  ('Mid-Year Family Meeting', 'edification', '2027-07-04', '2027-07-04', 'Church Auditorium, Osu', 'Congregational family meeting (moved from Jun 27 to 1st Sunday of July).', false, 'confirmed'),
  ('Q3 Half-Night Prayer', 'edification', '2027-09-17', '2027-09-17', 'Church Auditorium, Osu', 'Third-quarter half-night prayer.', true, 'confirmed'),
  ('CSR Clean-Up Programme — Impacting Osu', 'edification', '2027-09-25', '2027-09-25', 'Osu Community, Accra', 'Community sanitation partnership (proposed with BuzStopBoys).', true, 'confirmed'),
  ('Annual Lectureship Series (November)', 'evangelism', '2027-11-14', '2027-11-14', 'Church Auditorium, Osu', 'Joint Edification & Evangelism Annual Lectureship.', true, 'tentative'),
  ('Thanksgiving & Homecoming Day', 'edification', '2027-12-26', '2027-12-26', 'Church Auditorium, Osu', 'Year-end congregational Thanksgiving and Homecoming service.', true, 'confirmed')
ON CONFLICT (title, start_date) DO NOTHING;

-- -----------------------------------------------------------------------------
-- 3. System Audit Log
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.audit_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  action text NOT NULL,
  entity_type text NOT NULL,
  entity_id text,
  payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_audit_log_created
  ON public.audit_log (created_at DESC);

-- -----------------------------------------------------------------------------
-- 4. Grants & Role-Scoped RLS (Zero Anon Access — Public Feed Uses Service Role)
-- -----------------------------------------------------------------------------
ALTER TABLE public.announcements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.church_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_log ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.announcements FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.church_events FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.audit_log FROM PUBLIC, anon;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.announcements TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.church_events TO authenticated;
GRANT SELECT, INSERT ON TABLE public.audit_log TO authenticated;

GRANT ALL ON TABLE public.announcements TO service_role;
GRANT ALL ON TABLE public.church_events TO service_role;
GRANT ALL ON TABLE public.audit_log TO service_role;

-- announcements policies
DROP POLICY IF EXISTS "announcements_select_active" ON public.announcements;
CREATE POLICY "announcements_select_active"
  ON public.announcements FOR SELECT
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader']));

DROP POLICY IF EXISTS "announcements_insert_editors" ON public.announcements;
CREATE POLICY "announcements_insert_editors"
  ON public.announcements FOR INSERT
  TO authenticated
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary', 'ministry_leader']));

DROP POLICY IF EXISTS "announcements_update_editors" ON public.announcements;
CREATE POLICY "announcements_update_editors"
  ON public.announcements FOR UPDATE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'ministry_leader']))
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary', 'ministry_leader']));

DROP POLICY IF EXISTS "announcements_delete_admins" ON public.announcements;
CREATE POLICY "announcements_delete_admins"
  ON public.announcements FOR DELETE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary']));

-- church_events policies
DROP POLICY IF EXISTS "church_events_select_active" ON public.church_events;
CREATE POLICY "church_events_select_active"
  ON public.church_events FOR SELECT
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader']));

DROP POLICY IF EXISTS "church_events_insert_editors" ON public.church_events;
CREATE POLICY "church_events_insert_editors"
  ON public.church_events FOR INSERT
  TO authenticated
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary', 'ministry_leader']));

DROP POLICY IF EXISTS "church_events_update_editors" ON public.church_events;
CREATE POLICY "church_events_update_editors"
  ON public.church_events FOR UPDATE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'ministry_leader']))
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary', 'ministry_leader']));

DROP POLICY IF EXISTS "church_events_delete_admins" ON public.church_events;
CREATE POLICY "church_events_delete_admins"
  ON public.church_events FOR DELETE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary']));

-- audit_log policies
DROP POLICY IF EXISTS "audit_log_select_admins" ON public.audit_log;
CREATE POLICY "audit_log_select_admins"
  ON public.audit_log FOR SELECT
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary']));

DROP POLICY IF EXISTS "audit_log_insert_active" ON public.audit_log;
CREATE POLICY "audit_log_insert_active"
  ON public.audit_log FOR INSERT
  TO authenticated
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader']));

COMMIT;
