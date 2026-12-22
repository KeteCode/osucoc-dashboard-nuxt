-- =============================================================================
-- Wave 2: 52-Week Worship Roster, Order of Sunday Program Service & Notifier Log
-- Repo: osucoc-dashboard-nuxt (admin.osucoc.org)
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. Service Rosters (Sunday Worship, Wed Bible Class, Fri Prayer, Special)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.service_rosters (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  service_date date NOT NULL,
  service_type text NOT NULL DEFAULT 'sunday_worship' CHECK (
    service_type IN ('sunday_worship', 'wed_bible_class', 'fri_prayer', 'special_event')
  ),
  title text NOT NULL,
  theme text,
  sermon_title text,
  scripture_reading text,
  lords_supper_team text CHECK (lords_supper_team IS NULL OR lords_supper_team IN ('Team A', 'Team B')),
  songs_list jsonb NOT NULL DEFAULT '[]'::jsonb,
  notes text,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'completed')),
  published_at timestamptz,
  openlp_synced_at timestamptz,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (service_date, service_type)
);

CREATE INDEX IF NOT EXISTS idx_service_rosters_date
  ON public.service_rosters (service_date DESC);

CREATE INDEX IF NOT EXISTS idx_service_rosters_status_date
  ON public.service_rosters (status, service_date);

-- -----------------------------------------------------------------------------
-- 2. Roster Assignments (Pulpit Programme + Media/Usher Operations Crew)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.roster_assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  roster_id uuid NOT NULL REFERENCES public.service_rosters(id) ON DELETE CASCADE,
  section text NOT NULL DEFAULT 'pulpit' CHECK (section IN ('pulpit', 'operations')),
  display_order integer NOT NULL DEFAULT 0,
  role_slot text NOT NULL CHECK (
    role_slot IN (
      -- Official Osu COC "Order of Sunday Program Service" Pulpit Slots
      'songs_leader',
      'opening_prayer',
      'bible_reading_ga',
      'bible_reading_twi',
      'bible_reading_eng',
      'sermon',
      'sermon_interpreter',
      'intercessory_prayer',
      'lords_supper_giving',
      'lords_supper_interpreter',
      'closing_prayer',
      -- Midweek / Special Pulpit Slots
      'moderator',
      'bible_class_teacher',
      'prayer_leader',
      -- Internal Operations & Media Booth Slots
      'announcements',
      'usher_lead',
      'media_switcher',
      'media_openlp',
      'media_stream_tiktok',
      'media_sound'
    )
  ),
  member_id bigint REFERENCES public.church_members(id) ON DELETE SET NULL,
  assignee_name text NOT NULL DEFAULT '',
  assignee_phone text,
  confirmation_status text NOT NULL DEFAULT 'assigned' CHECK (
    confirmation_status IN ('assigned', 'confirmed', 'swap_requested', 'declined')
  ),
  reminded_at timestamptz,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (roster_id, role_slot)
);

CREATE INDEX IF NOT EXISTS idx_roster_assignments_roster
  ON public.roster_assignments (roster_id, display_order);

CREATE INDEX IF NOT EXISTS idx_roster_assignments_member
  ON public.roster_assignments (member_id)
  WHERE member_id IS NOT NULL;

-- -----------------------------------------------------------------------------
-- 3. Notification Audit Log (WhatsApp Copy/Direct + Future Ghana SMS R6)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.notification_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  channel text NOT NULL CHECK (channel IN ('whatsapp_copy', 'whatsapp_direct', 'sms', 'email')),
  recipient_name text,
  recipient_phone text,
  template_key text NOT NULL,
  entity_type text,
  entity_id text,
  message_preview text,
  status text NOT NULL DEFAULT 'sent',
  cost_estimate_ghs numeric(10, 4) NOT NULL DEFAULT 0,
  provider_ref text,
  sent_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_notification_logs_created
  ON public.notification_logs (created_at DESC);

-- -----------------------------------------------------------------------------
-- 4. Clash Detection RPC (check_roster_clashes)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.check_roster_clashes(p_roster_id uuid)
RETURNS TABLE(
  severity text,
  person_label text,
  slots text[],
  message text
)
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  WITH normalized AS (
    SELECT
      ra.role_slot,
      ra.section,
      ra.assignee_name,
      COALESCE(
        'member:' || ra.member_id::text,
        'name:' || lower(trim(regexp_replace(ra.assignee_name, '^(bro\.?|sis\.?|elder|deacon|mr\.?|mrs\.?|ms\.?)\s+', '', 'i')))
      ) AS person_key
    FROM public.roster_assignments ra
    WHERE ra.roster_id = p_roster_id
      AND trim(COALESCE(ra.assignee_name, '')) <> ''
  ),
  grouped AS (
    SELECT
      person_key,
      MIN(assignee_name) AS display_name,
      array_agg(role_slot ORDER BY role_slot) AS assigned_slots,
      bool_or(section = 'pulpit') AS has_pulpit,
      bool_or(section = 'operations' AND role_slot LIKE 'media_%') AS has_media,
      COUNT(*) AS slot_count
    FROM normalized
    GROUP BY person_key
    HAVING COUNT(*) > 1
  )
  SELECT
    CASE
      WHEN 'sermon' = ANY(g.assigned_slots) AND 'sermon_interpreter' = ANY(g.assigned_slots) THEN 'error'
      WHEN 'lords_supper_giving' = ANY(g.assigned_slots) AND 'lords_supper_interpreter' = ANY(g.assigned_slots) THEN 'error'
      WHEN g.has_pulpit AND g.has_media THEN 'error'
      ELSE 'warning'
    END::text AS severity,
    g.display_name::text AS person_label,
    g.assigned_slots AS slots,
    CASE
      WHEN 'sermon' = ANY(g.assigned_slots) AND 'sermon_interpreter' = ANY(g.assigned_slots)
        THEN g.display_name || ' cannot be both Sermon speaker and Sermon Interpreter.'
      WHEN 'lords_supper_giving' = ANY(g.assigned_slots) AND 'lords_supper_interpreter' = ANY(g.assigned_slots)
        THEN g.display_name || ' cannot lead Lord''s Supper/Giving and interpret it simultaneously.'
      WHEN g.has_pulpit AND g.has_media
        THEN g.display_name || ' is assigned to both a Pulpit role and a Media Booth role (' || array_to_string(g.assigned_slots, ', ') || ').'
      ELSE g.display_name || ' has multiple assignments on this service (' || array_to_string(g.assigned_slots, ', ') || ').'
    END::text AS message
  FROM grouped g
  ORDER BY
    CASE
      WHEN 'sermon' = ANY(g.assigned_slots) AND 'sermon_interpreter' = ANY(g.assigned_slots) THEN 0
      WHEN 'lords_supper_giving' = ANY(g.assigned_slots) AND 'lords_supper_interpreter' = ANY(g.assigned_slots) THEN 0
      WHEN g.has_pulpit AND g.has_media THEN 1
      ELSE 2
    END,
    g.display_name ASC;
END;
$$;

-- -----------------------------------------------------------------------------
-- 5. Grants & Role-Scoped RLS Policies (Zero Anon Access)
-- -----------------------------------------------------------------------------
ALTER TABLE public.service_rosters ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.roster_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notification_logs ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.service_rosters FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.roster_assignments FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.notification_logs FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.check_roster_clashes(uuid) FROM PUBLIC, anon;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.service_rosters TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.roster_assignments TO authenticated;
GRANT SELECT, INSERT ON TABLE public.notification_logs TO authenticated;
GRANT EXECUTE ON FUNCTION public.check_roster_clashes(uuid) TO authenticated, service_role;

GRANT ALL ON TABLE public.service_rosters TO service_role;
GRANT ALL ON TABLE public.roster_assignments TO service_role;
GRANT ALL ON TABLE public.notification_logs TO service_role;

-- service_rosters policies
DROP POLICY IF EXISTS "service_rosters_select_active" ON public.service_rosters;
CREATE POLICY "service_rosters_select_active"
  ON public.service_rosters FOR SELECT
  TO authenticated
  USING (
    private.has_role(ARRAY['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'])
  );

DROP POLICY IF EXISTS "service_rosters_insert_editors" ON public.service_rosters;
CREATE POLICY "service_rosters_insert_editors"
  ON public.service_rosters FOR INSERT
  TO authenticated
  WITH CHECK (
    private.has_role(ARRAY['super_admin', 'secretary', 'media_lead', 'ministry_leader'])
  );

DROP POLICY IF EXISTS "service_rosters_update_editors" ON public.service_rosters;
CREATE POLICY "service_rosters_update_editors"
  ON public.service_rosters FOR UPDATE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'media_lead', 'ministry_leader']))
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary', 'media_lead', 'ministry_leader']));

DROP POLICY IF EXISTS "service_rosters_delete_admins" ON public.service_rosters;
CREATE POLICY "service_rosters_delete_admins"
  ON public.service_rosters FOR DELETE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary']));

-- roster_assignments policies
DROP POLICY IF EXISTS "roster_assignments_select_active" ON public.roster_assignments;
CREATE POLICY "roster_assignments_select_active"
  ON public.roster_assignments FOR SELECT
  TO authenticated
  USING (
    private.has_role(ARRAY['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'])
  );

DROP POLICY IF EXISTS "roster_assignments_insert_editors" ON public.roster_assignments;
CREATE POLICY "roster_assignments_insert_editors"
  ON public.roster_assignments FOR INSERT
  TO authenticated
  WITH CHECK (
    private.has_role(ARRAY['super_admin', 'secretary', 'media_lead', 'ministry_leader'])
  );

DROP POLICY IF EXISTS "roster_assignments_update_editors" ON public.roster_assignments;
CREATE POLICY "roster_assignments_update_editors"
  ON public.roster_assignments FOR UPDATE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'media_lead', 'ministry_leader']))
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary', 'media_lead', 'ministry_leader']));

DROP POLICY IF EXISTS "roster_assignments_delete_editors" ON public.roster_assignments;
CREATE POLICY "roster_assignments_delete_editors"
  ON public.roster_assignments FOR DELETE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'media_lead', 'ministry_leader']));

-- notification_logs policies
DROP POLICY IF EXISTS "notification_logs_select_roles" ON public.notification_logs;
CREATE POLICY "notification_logs_select_roles"
  ON public.notification_logs FOR SELECT
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'visitation_lead', 'media_lead']));

DROP POLICY IF EXISTS "notification_logs_insert_roles" ON public.notification_logs;
CREATE POLICY "notification_logs_insert_roles"
  ON public.notification_logs FOR INSERT
  TO authenticated
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary', 'visitation_lead', 'media_lead', 'ministry_leader']));

COMMIT;
