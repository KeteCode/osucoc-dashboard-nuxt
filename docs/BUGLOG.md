# Osu COC Admin Portal — Bug & Security Audit Log

All critical bugs, security vulnerabilities, and runtime pitfalls caught and fixed during the 2027 Unified Upgrade (Waves 0–6).

---

## BUG-01 — Wide-Open `anon` RLS & `ALTER DEFAULT PRIVILEGES` Exposure (CRITICAL)
- **Wave:** Wave 1 (`20261222000001_wave1_rbac_and_rls.sql`)
- **Symptom:** The Supabase `anon` key could directly query `church_members` (454 member PII rows), `attendance`, and `church_visitors` without authentication, and default privileges automatically granted `ALL` on every future table to `anon`.
- **Root Cause:** Legacy Supabase policies had `USING (true)` for `anon`/`authenticated` plus `ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO anon`.
- **Fix:** Revoked `ALTER DEFAULT PRIVILEGES ... TO anon`, revoked all table/view/RPC grants from `PUBLIC` and `anon`, and enforced role-scoped RLS via `private.has_role(text[])` across all 19 tables. Verified live against `lvdxolnestfefqcumzhx` (HTTP 401 / SQLSTATE `42501`).

## BUG-02 — `protect_profile_role_columns()` Self-Promotion Bypass via `SECURITY DEFINER`
- **Wave:** Wave 1 (caught by Docker Postgres 15 verification harness before production push!)
- **Symptom:** A `pending` authenticated user could execute `UPDATE profiles SET role = 'super_admin', is_active = true WHERE id = auth.uid()` and succeed.
- **Root Cause:** Trigger function `public.protect_profile_role_columns()` was declared `SECURITY DEFINER`, causing `current_user` inside the trigger to evaluate to `'postgres'`, matching the service-role bypass clause.
- **Fix:** Changed `protect_profile_role_columns()` to `SECURITY INVOKER` so `current_user` stays `'authenticated'` on client updates and raises `42501` whenever a non-`super_admin` mutates `role`, `is_active`, or `invited_by`.

## BUG-03 — `get_absentees_by_date` Returned Empty Results (`created_at::date` vs `attendance_date`)
- **Wave:** Wave 1 (`20261222000002_wave1_attendance_rpcs_and_view.sql`)
- **Symptom:** Absentee lookup failed/misbehaved on date boundaries and lacked `idx_attendance_date_utc` index.
- **Root Cause:** Unindexed date casts, inconsistent `is_member_deceased` / `is_member_away` filters, and `member_attendance_count` view hardcoded to year `2023`.
- **Fix:** Created expression index `idx_attendance_date_utc` (verified `Index Scan` via `EXPLAIN`), rewrote `get_absentees_by_date` and `get_member_attendance_by_year`, and recreated `member_attendance_count` year-agnostic with `security_invoker = true`.

## BUG-04 — Unauthenticated `/api/invite` Using Anon Client & Missing `SUPABASE_SERVICE_KEY` on Vercel
- **Wave:** Wave 1 (`server/api/invite.post.ts`, Vercel env)
- **Symptom:** `/api/invite` lacked auth checks and called `serverSupabaseClient` (which cannot call `auth.admin.inviteUserByEmail`); after hardening to `serverSupabaseServiceRole`, `vercel env ls` revealed `SUPABASE_SERVICE_KEY` was not set on Vercel.
- **Root Cause:** `invite.post.ts` never checked caller identity or role, and only `SUPABASE_URL`/`SUPABASE_KEY` existed in Vercel project settings.
- **Fix:** Added `requireRole(event, ['super_admin'])`, switched to `getServiceRoleClient(event)`, provisioned encrypted `SUPABASE_SERVICE_KEY` across Production/Preview/Development in Vercel, and redeployed `admin.osucoc.org`.

## BUG-05 — Missing Auth Guards on `/attendance-report` & `/weeklyOutreach` + Broken `ReportDataTable` Exports
- **Wave:** Wave 1 (`pages/attendance-report.vue`, `pages/weeklyOutreach.vue`, `components/ReportDataTable.vue`)
- **Symptom:** Both pages lacked `middleware: 'auth'`; CSV export dropped columns / failed escaping; PDF export clipped columns; numeric attendance columns sorted lexicographically (`"9" > "10"`).
- **Fix:** Added `middleware: ['auth', 'role']` to all pages, fixed RFC-4180 CSV escaping, switched PDF export to `jsPDF` + `autoTable`, and cast numeric sort keys cleanly.

## BUG-06 — `streaming_settings.youtube_refresh_token` Exposure Risk
- **Wave:** Wave 5 (`20261222000006_wave5_assets_and_streaming.sql`)
- **Prevention:** Revoked ALL grants on `public.streaming_settings` from both `anon` AND `authenticated` (`REVOKE ALL ... FROM PUBLIC, anon, authenticated`). Only server-side Nitro routes using `service_role` access `streaming_settings`, returning `youtube_connected: boolean` while never transmitting the refresh token to browsers. Verified via Postgres 15 probe.

## BUG-07 — GCP `key.json` Stored Inside Working Tree
- **Wave:** Wave 0
- **Symptom:** Local service account key `key.json` lived inside the repo directory.
- **Fix:** Moved `key.json` outside the repo to `~/.config/osucoc/gcp-key.json` (`chmod 600`) and explicitly ignored `key.json` in `.gitignore`.
