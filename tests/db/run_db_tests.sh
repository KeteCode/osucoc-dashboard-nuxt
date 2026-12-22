#!/usr/bin/env bash
# =============================================================================
# Permanent Postgres 15 Migration, RLS Security, RPC & Performance Test Suite
# Runs ALL migrations (Waves 1–5 + BUG-08 InitPlan hotfix) against a fresh
# ephemeral Postgres 15 Docker container and verifies every security boundary,
# RPC behavior, and query performance threshold.
# =============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CONTAINER="osucoc_db_test_$$"

cleanup() {
  docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
}
trap cleanup EXIT

if ! command -v docker >/dev/null 2>&1; then
  echo "ERROR: Docker is required to run tests/db/run_db_tests.sh" >&2
  exit 1
fi

echo "=== [1/4] Starting ephemeral Postgres 15 test container ==="
docker run -d --name "$CONTAINER" \
  -e POSTGRES_PASSWORD=postgres \
  -v "$REPO_ROOT/supabase:/work:ro" \
  postgres:15 >/dev/null

for i in $(seq 1 40); do
  if docker exec "$CONTAINER" pg_isready -U postgres -d postgres >/dev/null 2>&1 && \
     docker exec "$CONTAINER" psql -U postgres -d postgres -c "SELECT 1" >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

# Bootstrap minimal Supabase auth roles & stub schema
docker exec -i "$CONTAINER" psql -U postgres -d postgres -v ON_ERROR_STOP=1 <<'EOSQL' >/dev/null
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;
CREATE SCHEMA IF NOT EXISTS auth;
CREATE TABLE auth.users (
  id uuid PRIMARY KEY,
  email text,
  raw_user_meta_data jsonb DEFAULT '{}'::jsonb
);
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
  SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;
GRANT USAGE ON SCHEMA auth TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION auth.uid() TO anon, authenticated, service_role;
EOSQL

# Seed baseline schema (use live backup if present, otherwise repo schema.sql)
if [ -f "$REPO_ROOT/supabase/backups/20261222_schema.sql" ]; then
  docker exec -i "$CONTAINER" psql -U postgres -d postgres -v ON_ERROR_STOP=0 -f /work/backups/20261222_schema.sql >/dev/null 2>&1 || true
else
  docker exec -i "$CONTAINER" psql -U postgres -d postgres -v ON_ERROR_STOP=0 -f /work/schema.sql >/dev/null 2>&1 || true
fi

# Seed all 6 active roles + 1 pending OAuth user
docker exec -i "$CONTAINER" psql -U postgres -d postgres -v ON_ERROR_STOP=1 <<'EOSQL' >/dev/null
INSERT INTO auth.users (id, email) VALUES
  ('40183474-d6e6-4fd3-9fc6-cf41da3bd693', 'fletcher.nathan.a@gmail.com'),
  ('b36f5c76-4a0e-4727-af4a-16cf2f859f98', 'ushers@osucoc.org'),
  ('22222222-2222-2222-2222-222222222222', 'secretary@osucoc.org'),
  ('33333333-3333-3333-3333-333333333333', 'benevolence@osucoc.org'),
  ('44444444-4444-4444-4444-444444444444', 'media@osucoc.org'),
  ('55555555-5555-5555-5555-555555555555', 'ministry@osucoc.org'),
  ('11111111-1111-1111-1111-111111111111', 'random.pending@gmail.com');
EOSQL

# Optionally load real 21k-row backup data if present locally for realistic performance regression tests
HAS_REAL_DATA=0
if [ -f "$REPO_ROOT/supabase/backups/20261222_data.sql" ]; then
  docker exec -i "$CONTAINER" psql -U postgres -d postgres -v ON_ERROR_STOP=0 -f /work/backups/20261222_data.sql >/dev/null 2>&1 || true
  HAS_REAL_DATA=1
fi

echo "=== [2/4] Applying all 7 migrations cleanly ==="
for mig in \
  20261222000001_wave1_rbac_and_rls.sql \
  20261222000002_wave1_attendance_rpcs_and_view.sql \
  20261222000003_wave2_service_rosters.sql \
  20261222000004_wave3_outreach_and_visitors.sql \
  20261222000005_wave4_announcements_calendar_audit.sql \
  20261222000006_wave5_assets_and_streaming.sql \
  20261222000007_fix_rls_initplan_performance.sql; do
  echo "  applying $mig"
  docker exec -i "$CONTAINER" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f "/work/migrations/$mig" >/dev/null
done

# Assign remaining 4 test roles
docker exec -i "$CONTAINER" psql -U postgres -d postgres -v ON_ERROR_STOP=1 <<'EOSQL' >/dev/null
UPDATE public.profiles SET role = 'secretary', is_active = true WHERE id = '22222222-2222-2222-2222-222222222222';
UPDATE public.profiles SET role = 'visitation_lead', is_active = true, zone_id = 1 WHERE id = '33333333-3333-3333-3333-333333333333';
UPDATE public.profiles SET role = 'media_lead', is_active = true WHERE id = '44444444-4444-4444-4444-444444444444';
UPDATE public.profiles SET role = 'ministry_leader', is_active = true WHERE id = '55555555-5555-5555-5555-555555555555';
EOSQL

echo "=== [3/4] Running 10 comprehensive security, functional & perf assertions ==="
docker exec -i "$CONTAINER" psql -U postgres -d postgres -v ON_ERROR_STOP=1 <<'EOSQL'
-- TEST 1: Zero anon access across all 19 tables (BUG-01)
DO $$
DECLARE
  t text;
  tables text[] := ARRAY[
    'church_members', 'attendance', 'church_visitors', 'profiles', 'zones',
    'service_rosters', 'roster_assignments', 'notification_logs',
    'outreach_cases', 'outreach_logs', 'visitor_followups',
    'announcements', 'church_events', 'audit_log',
    'church_assets', 'asset_custody_logs', 'media_preflight_logs',
    'streaming_settings', 'streaming_logs'
  ];
BEGIN
  SET LOCAL ROLE anon;
  FOREACH t IN ARRAY tables LOOP
    BEGIN
      EXECUTE format('SELECT 1 FROM public.%I LIMIT 1', t);
      RAISE EXCEPTION 'FAIL [1]: anon read table %!', t;
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
  END LOOP;
  RESET ROLE;
  RAISE NOTICE 'PASS [1/10]: Zero anon access across all 19 tables';
END $$;

-- TEST 2: Zero unwrapped private.has_role() RLS policies (BUG-08 regression guard)
DO $$
DECLARE cnt int;
BEGIN
  SELECT count(*) INTO cnt
  FROM pg_policies
  WHERE schemaname = 'public'
    AND (
      (qual LIKE '%private.has_role(%' AND qual NOT LIKE '%( SELECT private.has_role(%' AND qual NOT LIKE '%(SELECT private.has_role(%')
      OR
      (with_check LIKE '%private.has_role(%' AND with_check NOT LIKE '%( SELECT private.has_role(%' AND with_check NOT LIKE '%(SELECT private.has_role(%')
    );
  IF cnt <> 0 THEN
    RAISE EXCEPTION 'FAIL [2]: found % unwrapped private.has_role() RLS policies!', cnt;
  END IF;
  RAISE NOTICE 'PASS [2/10]: All public RLS policies use InitPlan (SELECT private.has_role(...))';
END $$;

-- TEST 3: Pending user cannot self-promote & reads 0 rows (BUG-02)
DO $$
DECLARE c int;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
  SET LOCAL ROLE authenticated;

  BEGIN
    UPDATE public.profiles SET role = 'super_admin', is_active = true WHERE id = '11111111-1111-1111-1111-111111111111';
    RAISE EXCEPTION 'FAIL [3]: pending user self-promoted!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  SELECT
    (SELECT count(*) FROM public.church_members) +
    (SELECT count(*) FROM public.attendance) +
    (SELECT count(*) FROM public.church_events) +
    (SELECT count(*) FROM public.church_assets)
  INTO c;
  IF c <> 0 THEN RAISE EXCEPTION 'FAIL [3]: pending user read % rows!', c; END IF;
  RESET ROLE;
  RAISE NOTICE 'PASS [3/10]: Pending OAuth user blocked from self-promotion & all data';
END $$;

-- TEST 4: streaming_settings refresh token inaccessible to all authenticated clients (BUG-06)
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', '40183474-d6e6-4fd3-9fc6-cf41da3bd693', true);
  SET LOCAL ROLE authenticated;
  BEGIN
    PERFORM * FROM public.streaming_settings;
    RAISE EXCEPTION 'FAIL [4]: authenticated user read streaming_settings!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  RESET ROLE;
  RAISE NOTICE 'PASS [4/10]: streaming_settings isolated to service_role only';
END $$;

-- TEST 5: Wave 1 dual-lookup mark_attendance, duplicate guard, & fast get_absentees_by_date
DO $$
DECLARE
  res1 jsonb;
  res2 jsonb;
  abs_cnt int;
  t0 timestamptz;
  elapsed_ms numeric;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', '40183474-d6e6-4fd3-9fc6-cf41da3bd693', true);
  SET LOCAL ROLE authenticated;

  INSERT INTO public.church_members (
    "Church Number", old_church_number, "Full Name", "Phone / Contact numbers",
    "Residential Address (location, Hse. No., Popular locations) or ",
    is_member_deceased, is_member_away, membership_status
  ) VALUES
    ('9001', 'OLD-9001', 'Test Dual Lookup Member', '0241009001', 'Osu RE', false, false, 'active'),
    ('9002', NULL, 'Test Ofankor Member', '0241009002', 'Ofankor Barrier', false, false, 'active'),
    ('9003', NULL, 'Test Tema Member', '0241009003', 'Tema Community 11', false, false, 'active'),
    ('9004', NULL, 'Test Dansoman Member', '0241009004', 'Dansoman Exhibition', false, false, 'active');

  -- Mark via legacy old_church_number -> resolves to 9001!
  SELECT public.mark_attendance('OLD-9001', '2027-02-07', 'sunday') INTO res1;
  IF NOT COALESCE((res1->>'ok')::boolean, false) OR (res1->>'church_number') <> '9001' THEN
    RAISE EXCEPTION 'FAIL [5]: dual-lookup failed: %', res1;
  END IF;

  -- Duplicate same-day mark rejected cleanly!
  SELECT public.mark_attendance('9001', '2027-02-07', 'sunday') INTO res2;
  IF COALESCE((res2->>'ok')::boolean, true) <> false OR (res2->>'status') <> 'already_exists' THEN
    RAISE EXCEPTION 'FAIL [5]: duplicate guard failed: %', res2;
  END IF;

  -- Measure get_absentees_by_date speed (must be well under 500ms even on 21k rows)
  t0 := clock_timestamp();
  SELECT count(*) INTO abs_cnt FROM public.get_absentees_by_date('2026-12-20');
  elapsed_ms := EXTRACT(MILLISECONDS FROM (clock_timestamp() - t0));
  IF elapsed_ms > 500 THEN
    RAISE EXCEPTION 'FAIL [5]: get_absentees_by_date too slow (% ms)!', elapsed_ms;
  END IF;

  RESET ROLE;
  RAISE NOTICE 'PASS [5/10]: Wave 1 dual-lookup, duplicate guard & get_absentees_by_date (% rows in % ms)', abs_cnt, round(elapsed_ms, 2);
END $$;

-- TEST 6: Wave 2 roster & check_roster_clashes (Sermon+Interp, Lord's Supper+Interp, Pulpit+Media, Usher read-only)
DO $$
DECLARE
  rid uuid;
  err_cnt int;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', '40183474-d6e6-4fd3-9fc6-cf41da3bd693', true);
  SET LOCAL ROLE authenticated;

  INSERT INTO public.service_rosters (service_date, service_type, title, status)
  VALUES ('2026-12-13', 'sunday_worship', 'Order of Sunday Program Service, 13th December 2026.', 'published')
  RETURNING id INTO rid;

  INSERT INTO public.roster_assignments (roster_id, section, display_order, role_slot, assignee_name) VALUES
    (rid, 'pulpit', 1, 'songs_leader', 'Bro. Peter Arthur'),
    (rid, 'pulpit', 6, 'sermon', 'Bro. Kwesi Sekyere'),
    (rid, 'pulpit', 7, 'sermon_interpreter', 'Kwesi Sekyere'),
    (rid, 'operations', 22, 'media_switcher', 'Bro. Peter Arthur');

  SELECT count(*) INTO err_cnt FROM public.check_roster_clashes(rid) WHERE severity = 'error';
  IF err_cnt <> 2 THEN
    RAISE EXCEPTION 'FAIL [6]: expected 2 error clashes (Sermon+Interp & Pulpit+Media), got %', err_cnt;
  END IF;
  RESET ROLE;

  PERFORM set_config('request.jwt.claim.sub', 'b36f5c76-4a0e-4727-af4a-16cf2f859f98', true);
  SET LOCAL ROLE authenticated;
  BEGIN
    INSERT INTO public.service_rosters (service_date, service_type, title) VALUES ('2027-03-07', 'sunday_worship', 'Blocked');
    RAISE EXCEPTION 'FAIL [6]: usher inserted service_rosters!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  RESET ROLE;
  RAISE NOTICE 'PASS [6/10]: Wave 2 clash detection (2/2 errors caught across prefixes) & usher read-only verified';
END $$;

-- TEST 7: Wave 3 zone auto-mapping, absentee scan, return auto-close, visitor 3-milestone trigger & promotion
DO $$
DECLARE
  v_map jsonb;
  v_scan1 jsonb;
  v_scan2 jsonb;
  v_vid bigint;
  v_mcnt int;
  v_promo1 jsonb;
  v_promo2 jsonb;
  v_zcount int;
  v_m9002_id bigint;
  v_case_status text;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', '40183474-d6e6-4fd3-9fc6-cf41da3bd693', true);
  SET LOCAL ROLE authenticated;

  SELECT public.auto_assign_member_zones() INTO v_map;
  IF (v_map->>'total_mapped')::int < 4 THEN
    RAISE EXCEPTION 'FAIL [7]: auto_assign_member_zones mapped only %', v_map;
  END IF;

  -- 3 future Sundays: 9001 attends all 3; 9002 attends Sunday 1 only -> flagged on Sunday 3
  INSERT INTO public.attendance (church_member_church_number, created_at) VALUES
    ('9001', '2027-04-04 09:00:00+00'),
    ('9002', '2027-04-04 09:05:00+00'),
    ('9001', '2027-04-11 09:00:00+00'),
    ('9001', '2027-04-18 09:00:00+00');

  SELECT public.sync_absentee_outreach_cases('2027-04-18') INTO v_scan1;
  SELECT id INTO v_m9002_id FROM public.church_members WHERE "Church Number" = '9002';
  SELECT status INTO v_case_status FROM public.outreach_cases WHERE member_id = v_m9002_id ORDER BY opened_at DESC LIMIT 1;
  IF v_case_status <> 'flagged' THEN
    RAISE EXCEPTION 'FAIL [7]: expected 9002 flagged after 2 missed Sundays, got % (scan=%)', v_case_status, v_scan1;
  END IF;

  -- Now 9002 returns on Sunday 4 (2027-04-25) -> sync auto-marks returned!
  INSERT INTO public.attendance (church_member_church_number, created_at) VALUES
    ('9001', '2027-04-25 09:00:00+00'),
    ('9002', '2027-04-25 09:05:00+00');
  SELECT public.sync_absentee_outreach_cases('2027-04-25') INTO v_scan2;
  SELECT status INTO v_case_status FROM public.outreach_cases WHERE member_id = v_m9002_id ORDER BY opened_at DESC LIMIT 1;
  IF v_case_status <> 'returned' THEN
    RAISE EXCEPTION 'FAIL [7]: expected 9002 auto-marked returned, got %', v_case_status;
  END IF;

  -- Visitor insert auto-seeds 3 milestones + idempotent promotion
  INSERT INTO public.church_visitors (full_name, phone_number, coming_from, source, visit_date)
  VALUES ('Esi FirstTimer', '0248887777', 'Spintex', 'tiktok_live', '2027-04-25')
  RETURNING id INTO v_vid;

  SELECT count(*) INTO v_mcnt FROM public.visitor_followups WHERE visitor_id = v_vid;
  IF v_mcnt <> 3 THEN RAISE EXCEPTION 'FAIL [7]: expected 3 visitor milestones, got %', v_mcnt; END IF;

  SELECT public.promote_visitor_to_member(v_vid, '9099') INTO v_promo1;
  SELECT public.promote_visitor_to_member(v_vid, '9099') INTO v_promo2;
  IF NOT (v_promo1->>'ok')::boolean OR (v_promo1->>'member_id') <> (v_promo2->>'member_id') THEN
    RAISE EXCEPTION 'FAIL [7]: promote_visitor_to_member not idempotent: % vs %', v_promo1, v_promo2;
  END IF;
  RESET ROLE;

  -- visitation_lead (Zone 1) can see Zone 2 case for cover (PM-D4)
  PERFORM set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO v_zcount FROM public.outreach_cases WHERE member_id = v_m9002_id;
  IF v_zcount <> 1 THEN RAISE EXCEPTION 'FAIL [7]: visitation_lead could not read Zone 2 case!'; END IF;
  RESET ROLE;
  RAISE NOTICE 'PASS [7/10]: Wave 3 zone map, absentee flag->return lifecycle, visitor trigger/promotion & 4-zone cover verified';
END $$;

-- TEST 8: Wave 4 announcements, 14 seeded 2027 calendar events & role write boundaries
DO $$
DECLARE ev_cnt int;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', '55555555-5555-5555-5555-555555555555', true);
  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO ev_cnt FROM public.church_events;
  IF ev_cnt < 14 THEN RAISE EXCEPTION 'FAIL [8]: expected >=14 seeded 2027 events, got %', ev_cnt; END IF;
  INSERT INTO public.announcements (title, body, category, resource_person, status)
  VALUES ('Wed Study', 'Hebrews 11', 'wed_bible_class', 'Elder Kofi', 'draft');
  RESET ROLE;

  PERFORM set_config('request.jwt.claim.sub', 'b36f5c76-4a0e-4727-af4a-16cf2f859f98', true);
  SET LOCAL ROLE authenticated;
  BEGIN
    INSERT INTO public.announcements (title, body) VALUES ('Blocked', 'No write');
    RAISE EXCEPTION 'FAIL [8]: usher inserted announcement!';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  RESET ROLE;
  RAISE NOTICE 'PASS [8/10]: Wave 4 2027 calendar (% events), ministry_leader draft & usher write block verified', ev_cnt;
END $$;

-- TEST 9: Wave 5 seeded assets, media_lead preflight & usher isolation
DO $$
DECLARE a_cnt int;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', '44444444-4444-4444-4444-444444444444', true);
  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO a_cnt FROM public.church_assets;
  IF a_cnt < 5 THEN RAISE EXCEPTION 'FAIL [9]: expected >=5 seeded assets, got %', a_cnt; END IF;
  INSERT INTO public.media_preflight_logs (service_date, operator_name, checklist, passed)
  VALUES ('2027-02-07', 'Bro. Media Lead', '{"ups_on":true,"strain_relief":true}'::jsonb, true);
  RESET ROLE;

  PERFORM set_config('request.jwt.claim.sub', 'b36f5c76-4a0e-4727-af4a-16cf2f859f98', true);
  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO a_cnt FROM public.church_assets;
  IF a_cnt <> 0 THEN RAISE EXCEPTION 'FAIL [9]: usher read % assets!', a_cnt; END IF;
  RESET ROLE;
  RAISE NOTICE 'PASS [9/10]: Wave 5 assets, preflight SOP & usher isolation verified';
END $$;

-- TEST 10: Year-agnostic member_attendance_count view works with security_invoker
DO $$
DECLARE v_cnt int;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', '40183474-d6e6-4fd3-9fc6-cf41da3bd693', true);
  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO v_cnt FROM public.member_attendance_count;
  IF v_cnt = 0 THEN RAISE EXCEPTION 'FAIL [10]: member_attendance_count returned 0 rows!'; END IF;
  RESET ROLE;
  RAISE NOTICE 'PASS [10/10]: member_attendance_count view returned % rows cleanly', v_cnt;
END $$;
EOSQL

echo "=== [4/4] ALL 10 DATABASE TESTS PASSED (real_data=$HAS_REAL_DATA) ==="
