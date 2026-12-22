-- =============================================================================
-- Hotfix Migration: Wrap All RLS private.has_role() Calls in (SELECT ...) InitPlan
-- + Add Covering Index for Attendance Last-Seen Aggregation
--
-- Root Cause (BUG-08):
--   Unwrapped `private.has_role(...)` in RLS policies caused Postgres to execute
--   the SECURITY DEFINER role lookup PER ROW (42,756 times inside
--   get_absentees_by_date over 21,151 attendance rows) AND blocked index pushdown
--   on `idx_attendance_date_utc` due to security_barrier evaluation, exceeding
--   Supabase's 8-second authenticated statement_timeout.
--
-- Fix:
--   1. Dynamically rewrite EVERY policy in schema `public` that references
--      `private.has_role(...)` so it evaluates inside `(SELECT private.has_role(...))`
--      once per statement as a cached InitPlan (One-Time Filter).
--   2. Add composite covering index `idx_attendance_member_created_desc` for fast
--      per-member `MAX(created_at)` aggregation in `get_absentees_by_date` and
--      `sync_absentee_outreach_cases`.
-- =============================================================================

BEGIN;

-- 1. Covering index for fast per-member last_seen / absentee scans
CREATE INDEX IF NOT EXISTS idx_attendance_member_created_desc
  ON public.attendance (church_member_church_number, created_at DESC);

-- 2. Rewrite ALL public RLS policies using unwrapped private.has_role(...) into InitPlan form
DO $$
DECLARE
  pol record;
  new_qual text;
  new_with_check text;
  cmd_sql text;
  updated_count integer := 0;
BEGIN
  FOR pol IN
    SELECT
      schemaname,
      tablename,
      policyname,
      qual,
      with_check
    FROM pg_policies
    WHERE schemaname = 'public'
      AND (
        (qual IS NOT NULL AND qual LIKE '%private.has_role(%' AND qual NOT LIKE '%( SELECT private.has_role(%' AND qual NOT LIKE '%(SELECT private.has_role(%')
        OR
        (with_check IS NOT NULL AND with_check LIKE '%private.has_role(%' AND with_check NOT LIKE '%( SELECT private.has_role(%' AND with_check NOT LIKE '%(SELECT private.has_role(%')
      )
  LOOP
    new_qual := pol.qual;
    new_with_check := pol.with_check;

    IF new_qual IS NOT NULL THEN
      new_qual := regexp_replace(
        new_qual,
        'private\.has_role\(([^)]*)\)',
        '(SELECT private.has_role(\1))',
        'g'
      );
    END IF;

    IF new_with_check IS NOT NULL THEN
      new_with_check := regexp_replace(
        new_with_check,
        'private\.has_role\(([^)]*)\)',
        '(SELECT private.has_role(\1))',
        'g'
      );
    END IF;

    cmd_sql := format('ALTER POLICY %I ON %I.%I', pol.policyname, pol.schemaname, pol.tablename);
    IF new_qual IS NOT NULL THEN
      cmd_sql := cmd_sql || format(' USING (%s)', new_qual);
    END IF;
    IF new_with_check IS NOT NULL THEN
      cmd_sql := cmd_sql || format(' WITH CHECK (%s)', new_with_check);
    END IF;

    EXECUTE cmd_sql;
    updated_count := updated_count + 1;
  END LOOP;

  RAISE NOTICE 'Rewrote % RLS policies to cached InitPlan (SELECT private.has_role(...))', updated_count;
END $$;

-- 3. Refresh planner statistics on hot tables
ANALYZE public.attendance;
ANALYZE public.church_members;
ANALYZE public.profiles;

COMMIT;
