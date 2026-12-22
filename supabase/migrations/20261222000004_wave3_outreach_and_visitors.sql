-- =============================================================================
-- Wave 3: Benevolence 4-Zone Outreach Mini-CRM & Visitor Follow-Up Pipeline
-- Repo: osucoc-dashboard-nuxt (admin.osucoc.org)
-- Decisions: PM-D4 (visitation_lead sees all 4 zones, default-filtered to own)
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. Extend church_visitors for Multi-Channel Intake & Follow-Up Pipeline
-- -----------------------------------------------------------------------------
ALTER TABLE public.church_visitors
  ADD COLUMN IF NOT EXISTS email text,
  ADD COLUMN IF NOT EXISTS visit_date date DEFAULT CURRENT_DATE,
  ADD COLUMN IF NOT EXISTS source text NOT NULL DEFAULT 'in_person',
  ADD COLUMN IF NOT EXISTS prayer_request text,
  ADD COLUMN IF NOT EXISTS wants_visit boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS zone_id integer REFERENCES public.zones(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS followup_status text NOT NULL DEFAULT 'new',
  ADD COLUMN IF NOT EXISTS assigned_to uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS notes text,
  ADD COLUMN IF NOT EXISTS promoted_member_id bigint REFERENCES public.church_members(id) ON DELETE SET NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'church_visitors_source_check' AND conrelid = 'public.church_visitors'::regclass
  ) THEN
    ALTER TABLE public.church_visitors
      ADD CONSTRAINT church_visitors_source_check
      CHECK (source IN ('in_person', 'website', 'tiktok_live', 'referral', 'other'));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'church_visitors_followup_status_check' AND conrelid = 'public.church_visitors'::regclass
  ) THEN
    ALTER TABLE public.church_visitors
      ADD CONSTRAINT church_visitors_followup_status_check
      CHECK (followup_status IN (
        'new',
        'day1_welcomed',
        'day7_checked',
        'day30_integrated',
        'converted_member',
        'closed'
      ));
  END IF;
END $$;

UPDATE public.church_visitors
SET visit_date = (created_at AT TIME ZONE 'UTC')::date
WHERE visit_date IS NULL AND created_at IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_church_visitors_visit_date
  ON public.church_visitors (visit_date DESC);

CREATE INDEX IF NOT EXISTS idx_church_visitors_status
  ON public.church_visitors (followup_status);

-- -----------------------------------------------------------------------------
-- 2. Visitor Follow-Up Milestones (Day 1 Welcome / Day 7 Check-in / Day 30)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.visitor_followups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  visitor_id bigint NOT NULL REFERENCES public.church_visitors(id) ON DELETE CASCADE,
  milestone text NOT NULL CHECK (milestone IN ('day_1_welcome', 'day_7_checkin', 'day_30_integration')),
  due_date date NOT NULL,
  completed_at timestamptz,
  completed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (visitor_id, milestone)
);

CREATE INDEX IF NOT EXISTS idx_visitor_followups_due
  ON public.visitor_followups (due_date)
  WHERE completed_at IS NULL;

CREATE OR REPLACE FUNCTION public.seed_visitor_followups()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  base_date date := COALESCE(NEW.visit_date, CURRENT_DATE);
BEGIN
  INSERT INTO public.visitor_followups (visitor_id, milestone, due_date) VALUES
    (NEW.id, 'day_1_welcome', base_date + 1),
    (NEW.id, 'day_7_checkin', base_date + 7),
    (NEW.id, 'day_30_integration', base_date + 30)
  ON CONFLICT (visitor_id, milestone) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_seed_visitor_followups ON public.church_visitors;
CREATE TRIGGER trg_seed_visitor_followups
  AFTER INSERT ON public.church_visitors
  FOR EACH ROW
  EXECUTE FUNCTION public.seed_visitor_followups();

-- -----------------------------------------------------------------------------
-- 3. Benevolence 4-Zone Outreach Cases & Follow-Up Logs
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.outreach_cases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  member_id bigint NOT NULL REFERENCES public.church_members(id) ON DELETE CASCADE,
  zone_id integer REFERENCES public.zones(id) ON DELETE SET NULL,
  trigger_reason text NOT NULL DEFAULT 'missed_2_consecutive' CHECK (
    trigger_reason IN ('missed_2_consecutive', 'below_2_per_month', 'manual_referral', 'aged_quarterly', 'sick_care')
  ),
  consecutive_missed integer NOT NULL DEFAULT 0,
  last_seen_date date,
  status text NOT NULL DEFAULT 'flagged' CHECK (
    status IN ('flagged', 'assigned', 'contacted', 'visited', 'returned', 'closed')
  ),
  priority text NOT NULL DEFAULT 'normal' CHECK (priority IN ('normal', 'high', 'urgent')),
  assigned_to uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  notes text,
  opened_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Only one open outreach case per member at a time
CREATE UNIQUE INDEX IF NOT EXISTS uq_outreach_cases_open_member
  ON public.outreach_cases (member_id)
  WHERE status NOT IN ('returned', 'closed');

CREATE INDEX IF NOT EXISTS idx_outreach_cases_zone_status
  ON public.outreach_cases (zone_id, status);

CREATE TABLE IF NOT EXISTS public.outreach_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id uuid NOT NULL REFERENCES public.outreach_cases(id) ON DELETE CASCADE,
  logged_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  channel text NOT NULL CHECK (channel IN ('call', 'whatsapp', 'home_visit', 'church_followup')),
  outcome text NOT NULL CHECK (
    outcome IN ('reached_well', 'sick', 'travelled', 'needs_prayer', 'financial_need', 'no_answer', 'returned_to_church')
  ),
  notes text,
  follow_up_date date,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_outreach_logs_case
  ON public.outreach_logs (case_id, created_at DESC);

-- -----------------------------------------------------------------------------
-- 4. Auto-Map Member Residential Addresses to Osu COC's 4 Benevolence Zones
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.auto_assign_member_zones()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_z1 integer := 0;
  v_z2 integer := 0;
  v_z3 integer := 0;
  v_z4 integer := 0;
BEGIN
  -- Zone 1: Osu, La, Cantonments, Labone, Burma Camp
  UPDATE public.church_members
  SET zone_id = 1
  WHERE zone_id IS NULL
    AND COALESCE("Residential Address (location, Hse. No., Popular locations) or ", '') ~* '(osu|cantonments|labone|burma\s*camp|labadi|\bla\b|danquah|christiansborg|ringway)';
  GET DIAGNOSTICS v_z1 = ROW_COUNT;

  -- Zone 2 (Diaspora): Ofankor, Pokuase, Oyarifa, Amasaman, Medie
  UPDATE public.church_members
  SET zone_id = 2
  WHERE zone_id IS NULL
    AND COALESCE("Residential Address (location, Hse. No., Popular locations) or ", '') ~* '(ofankor|pokuase|oyarifa|amasaman|medie|kwabenya|taifa|dome|haatso|madina|adenta|legon|east\s*legon|kasoa)';
  GET DIAGNOSTICS v_z2 = ROW_COUNT;

  -- Zone 3: Lashibi, Teshie, Nungua, Spintex, Tema
  UPDATE public.church_members
  SET zone_id = 3
  WHERE zone_id IS NULL
    AND COALESCE("Residential Address (location, Hse. No., Popular locations) or ", '') ~* '(lashibi|teshie|nungua|spintex|tema|sakumono|baatsona|ashaiman|prampram|community\s*[0-9])';
  GET DIAGNOSTICS v_z3 = ROW_COUNT;

  -- Zone 4: Adabraka, Asylum Down, Kaneshie, Odorkor, Achimota, Dansoman
  UPDATE public.church_members
  SET zone_id = 4
  WHERE zone_id IS NULL
    AND COALESCE("Residential Address (location, Hse. No., Popular locations) or ", '') ~* '(adabraka|asylum\s*down|kaneshie|odorkor|achimota|dansoman|lapaz|abeka|kokomlemle|circle|mamprobi|korle|mataheko|awoshie|weija|bubuashie|tesano|dzorwulu|airport)';
  GET DIAGNOSTICS v_z4 = ROW_COUNT;

  RETURN jsonb_build_object(
    'zone_1', v_z1,
    'zone_2', v_z2,
    'zone_3', v_z3,
    'zone_4', v_z4,
    'total_mapped', v_z1 + v_z2 + v_z3 + v_z4
  );
END;
$$;

-- -----------------------------------------------------------------------------
-- 5. Sync Absentee Outreach Cases RPC (>= 2 consecutive missed Sundays)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.sync_absentee_outreach_cases(p_reference_date date DEFAULT CURRENT_DATE)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_sunday_dates date[];
  v_latest_sunday date;
  v_opened integer := 0;
  v_updated integer := 0;
  v_returned integer := 0;
BEGIN
  -- Find the last 4 recorded Sunday service dates on or before p_reference_date
  SELECT array_agg(d ORDER BY d DESC)
  INTO v_sunday_dates
  FROM (
    SELECT DISTINCT (created_at AT TIME ZONE 'UTC')::date AS d
    FROM public.attendance
    WHERE (created_at AT TIME ZONE 'UTC')::date <= p_reference_date
      AND EXTRACT(DOW FROM (created_at AT TIME ZONE 'UTC')) = 0
    ORDER BY d DESC
    LIMIT 4
  ) recent_sundays;

  IF v_sunday_dates IS NULL OR array_length(v_sunday_dates, 1) < 2 THEN
    RETURN jsonb_build_object(
      'ok', true,
      'opened', 0,
      'updated', 0,
      'returned', 0,
      'message', 'Need at least 2 recorded Sunday services to detect consecutive absences.'
    );
  END IF;

  v_latest_sunday := v_sunday_dates[1];

  -- 1. Auto-mark open absentee cases as 'returned' if member attended on latest Sunday
  UPDATE public.outreach_cases oc
  SET
    status = 'returned',
    resolved_at = now(),
    updated_at = now(),
    last_seen_date = v_latest_sunday
  FROM public.church_members cm
  WHERE oc.member_id = cm.id
    AND oc.status NOT IN ('returned', 'closed')
    AND oc.trigger_reason IN ('missed_2_consecutive', 'below_2_per_month')
    AND EXISTS (
      SELECT 1
      FROM public.attendance a
      WHERE a.church_member_church_number = cm."Church Number"
        AND (a.created_at AT TIME ZONE 'UTC')::date = v_latest_sunday
    );
  GET DIAGNOSTICS v_returned = ROW_COUNT;

  -- 2. Detect active members (who attended at least once in last 180 days) missing the last 2+ Sundays
  WITH member_stats AS (
    SELECT
      cm.id AS member_id,
      cm.zone_id,
      MAX((a.created_at AT TIME ZONE 'UTC')::date) AS last_seen,
      COUNT(DISTINCT CASE WHEN (a.created_at AT TIME ZONE 'UTC')::date = v_sunday_dates[1] THEN 1 END) AS attended_s1,
      COUNT(DISTINCT CASE WHEN (a.created_at AT TIME ZONE 'UTC')::date = v_sunday_dates[2] THEN 1 END) AS attended_s2,
      COUNT(DISTINCT CASE WHEN array_length(v_sunday_dates, 1) >= 3 AND (a.created_at AT TIME ZONE 'UTC')::date = v_sunday_dates[3] THEN 1 END) AS attended_s3,
      COUNT(DISTINCT CASE WHEN array_length(v_sunday_dates, 1) >= 4 AND (a.created_at AT TIME ZONE 'UTC')::date = v_sunday_dates[4] THEN 1 END) AS attended_s4
    FROM public.church_members cm
    JOIN public.attendance a
      ON a.church_member_church_number = cm."Church Number"
      AND (a.created_at AT TIME ZONE 'UTC')::date >= (v_latest_sunday - 180)
      AND (a.created_at AT TIME ZONE 'UTC')::date <= v_latest_sunday
    WHERE cm."Church Number" IS NOT NULL
      AND trim(cm."Church Number") <> ''
      AND COALESCE(cm.is_member_deceased, false) = false
      AND COALESCE(cm.is_member_away, false) = false
      AND cm.membership_status NOT IN ('deceased', 'away', 'inactive')
    GROUP BY cm.id, cm.zone_id
  ),
  flagged AS (
    SELECT
      ms.member_id,
      ms.zone_id,
      ms.last_seen,
      CASE
        WHEN ms.attended_s1 = 0 AND ms.attended_s2 = 0 AND ms.attended_s3 = 0 AND ms.attended_s4 = 0 THEN 4
        WHEN ms.attended_s1 = 0 AND ms.attended_s2 = 0 AND ms.attended_s3 = 0 THEN 3
        WHEN ms.attended_s1 = 0 AND ms.attended_s2 = 0 THEN 2
        ELSE 0
      END AS consecutive_missed
    FROM member_stats ms
    WHERE ms.attended_s1 = 0 AND ms.attended_s2 = 0
  ),
  upd AS (
    UPDATE public.outreach_cases oc
    SET
      consecutive_missed = f.consecutive_missed,
      last_seen_date = f.last_seen,
      zone_id = COALESCE(oc.zone_id, f.zone_id),
      priority = CASE WHEN f.consecutive_missed >= 3 THEN 'high' ELSE oc.priority END,
      updated_at = now()
    FROM flagged f
    WHERE oc.member_id = f.member_id
      AND oc.status NOT IN ('returned', 'closed')
    RETURNING oc.id
  ),
  ins AS (
    INSERT INTO public.outreach_cases (
      member_id, zone_id, trigger_reason, consecutive_missed, last_seen_date, status, priority
    )
    SELECT
      f.member_id,
      f.zone_id,
      'missed_2_consecutive',
      f.consecutive_missed,
      f.last_seen,
      'flagged',
      CASE WHEN f.consecutive_missed >= 3 THEN 'high' ELSE 'normal' END
    FROM flagged f
    WHERE NOT EXISTS (
      SELECT 1 FROM public.outreach_cases oc
      WHERE oc.member_id = f.member_id
        AND oc.status NOT IN ('returned', 'closed')
    )
    RETURNING id
  )
  SELECT
    (SELECT count(*) FROM ins),
    (SELECT count(*) FROM upd)
  INTO v_opened, v_updated;

  RETURN jsonb_build_object(
    'ok', true,
    'latest_sunday', v_latest_sunday,
    'opened', v_opened,
    'updated', v_updated,
    'returned', v_returned
  );
END;
$$;

-- -----------------------------------------------------------------------------
-- 6. Promote Visitor to Church Member RPC
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.promote_visitor_to_member(
  p_visitor_id bigint,
  p_church_number text DEFAULT ''
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_visitor public.church_visitors%ROWTYPE;
  v_new_member_id bigint;
BEGIN
  SELECT * INTO v_visitor FROM public.church_visitors WHERE id = p_visitor_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'message', 'Visitor not found.');
  END IF;

  IF v_visitor.promoted_member_id IS NOT NULL THEN
    RETURN jsonb_build_object(
      'ok', true,
      'member_id', v_visitor.promoted_member_id,
      'message', 'Visitor was already promoted to a member.'
    );
  END IF;

  INSERT INTO public.church_members (
    "Church Number",
    "Full Name",
    "Phone / Contact numbers",
    "Residential Address (location, Hse. No., Popular locations) or ",
    email,
    zone_id,
    membership_status,
    notes
  )
  VALUES (
    trim(COALESCE(p_church_number, '')),
    COALESCE(v_visitor.full_name, 'New Member'),
    COALESCE(v_visitor.phone_number, ''),
    COALESCE(v_visitor.coming_from, ''),
    v_visitor.email,
    v_visitor.zone_id,
    'active',
    COALESCE('Promoted from visitor #' || v_visitor.id::text || '. ' || COALESCE(v_visitor.notes, ''), '')
  )
  RETURNING id INTO v_new_member_id;

  UPDATE public.church_visitors
  SET
    followup_status = 'converted_member',
    promoted_member_id = v_new_member_id
  WHERE id = p_visitor_id;

  RETURN jsonb_build_object(
    'ok', true,
    'member_id', v_new_member_id,
    'message', COALESCE(v_visitor.full_name, 'Visitor') || ' promoted to Church Member!'
  );
END;
$$;

-- -----------------------------------------------------------------------------
-- 7. Grants & Role-Scoped RLS (Zero Anon Access)
-- -----------------------------------------------------------------------------
ALTER TABLE public.outreach_cases ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.outreach_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.visitor_followups ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.outreach_cases FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.outreach_logs FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.visitor_followups FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.auto_assign_member_zones() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.sync_absentee_outreach_cases(date) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.promote_visitor_to_member(bigint, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.seed_visitor_followups() FROM PUBLIC, anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.outreach_cases TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.outreach_logs TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.visitor_followups TO authenticated;
GRANT EXECUTE ON FUNCTION public.auto_assign_member_zones() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.sync_absentee_outreach_cases(date) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.promote_visitor_to_member(bigint, text) TO authenticated, service_role;

GRANT ALL ON TABLE public.outreach_cases TO service_role;
GRANT ALL ON TABLE public.outreach_logs TO service_role;
GRANT ALL ON TABLE public.visitor_followups TO service_role;

-- outreach_cases policies (PM-D4: visitation_lead sees all 4 zones)
DROP POLICY IF EXISTS "outreach_cases_select_roles" ON public.outreach_cases;
CREATE POLICY "outreach_cases_select_roles"
  ON public.outreach_cases FOR SELECT
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'visitation_lead', 'ministry_leader']));

DROP POLICY IF EXISTS "outreach_cases_write_roles" ON public.outreach_cases;
CREATE POLICY "outreach_cases_write_roles"
  ON public.outreach_cases FOR INSERT
  TO authenticated
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary', 'visitation_lead']));

DROP POLICY IF EXISTS "outreach_cases_update_roles" ON public.outreach_cases;
CREATE POLICY "outreach_cases_update_roles"
  ON public.outreach_cases FOR UPDATE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'visitation_lead']))
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary', 'visitation_lead']));

DROP POLICY IF EXISTS "outreach_cases_delete_admin" ON public.outreach_cases;
CREATE POLICY "outreach_cases_delete_admin"
  ON public.outreach_cases FOR DELETE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary']));

-- outreach_logs policies
DROP POLICY IF EXISTS "outreach_logs_select_roles" ON public.outreach_logs;
CREATE POLICY "outreach_logs_select_roles"
  ON public.outreach_logs FOR SELECT
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'visitation_lead', 'ministry_leader']));

DROP POLICY IF EXISTS "outreach_logs_insert_roles" ON public.outreach_logs;
CREATE POLICY "outreach_logs_insert_roles"
  ON public.outreach_logs FOR INSERT
  TO authenticated
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary', 'visitation_lead']));

-- visitor_followups policies
DROP POLICY IF EXISTS "visitor_followups_select_roles" ON public.visitor_followups;
CREATE POLICY "visitor_followups_select_roles"
  ON public.visitor_followups FOR SELECT
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader']));

DROP POLICY IF EXISTS "visitor_followups_write_roles" ON public.visitor_followups;
CREATE POLICY "visitor_followups_write_roles"
  ON public.visitor_followups FOR INSERT
  TO authenticated
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead']));

DROP POLICY IF EXISTS "visitor_followups_update_roles" ON public.visitor_followups;
CREATE POLICY "visitor_followups_update_roles"
  ON public.visitor_followups FOR UPDATE
  TO authenticated
  USING (private.has_role(ARRAY['super_admin', 'secretary', 'visitation_lead']))
  WITH CHECK (private.has_role(ARRAY['super_admin', 'secretary', 'visitation_lead']));

COMMIT;
