# Osu COC Admin Dashboard (`admin.osucoc.org`) — Unified 2027 Execution Plan

> **Master Spec:** [`docs/UNIFIED_2027_SPEC.md`](docs/UNIFIED_2027_SPEC.md) (Locked v1.1 · 2026-12-22)
> **Rule:** Every completed wave must pass fresh-eyes audit (live SQL/RLS checks + `yarn build` + UI/API verification), commit with conventional commit message, and update this checklist.

---

## Wave 0 — Repo Sync & Safety Hygiene
- [x] **0.1** Fast-forward local `main` to `origin/main` (`ea1c479` VM Stream Control) cleanly.
- [x] **0.2** Move `key.json` outside repo (`~/.config/osucoc/gcp-key.json`, `chmod 600`) and verify `.gitignore` excludes `key.json`, `supabase/backups/`, `.hermes/` while keeping `!supabase/migrations/*.sql` tracked.
- [x] **0.3** Take fresh live Supabase schema + data backup (`supabase/backups/20261222_schema.sql` & `20261222_data.sql`).
- [x] **0.4** Verify baseline `yarn build` succeeds cleanly (15.75s, Node v22.22.3).
- [x] **0.5** Commit Wave 0 baseline (`docs/UNIFIED_2027_SPEC.md`, `PLAN.md`, `.gitignore`) — `439add2`.

---

## Wave 1 — Security Lockdown, RBAC & Pre-Cutover Attendance Hardening *(Implemented & Verified Locally — Ready for `supabase db push` + Vercel Deploy)*
*(Target: Complete ahead of 17 Jan Prep / 31 Jan Dry Run / 7 Feb Cutover)*

### Stream 1A — Database Security, RBAC Schema & RPC Fixes
- [x] **1A.1** Create `private` schema + `private.current_user_role()` & `private.has_role(text[])` (`SECURITY DEFINER`, `SET search_path = public, auth`, revoked from `PUBLIC`/`anon`).
- [x] **1A.2** Seed `zones` (4 Benevolence zones); extend `profiles` (`email`, `role`, `is_active`, `zone_id`, `ministry_slug`, `member_id`, `invited_by`, `created_at`) + `pending_invites` table + `protect_profile_role_columns()` (`SECURITY INVOKER`) trigger + updated `handle_new_user()` trigger; promote all 9 existing `profiles` users to active roles (`super_admin`/`usher`) so nobody is locked out.
- [x] **1A.3** Lock down RLS on `attendance`, `church_members`, `church_visitors`, `profiles`, `zones`, `pending_invites` using `TO authenticated` + `private.has_role(...)`; drop `"play"` & anon policies; revoke `anon` table/function grants AND `ALTER DEFAULT PRIVILEGES ... TO anon` (Audit 5.1).
- [x] **1A.4** Archive orphan attendance rows & same-day duplicates into `attendance_orphan_archive` cleanly before creating unique attendance index (Audit 6.3).
- [x] **1A.5** Extend `church_members` (`old_church_number`, `zone_id`, `membership_status`, `email`, `ministry_tags`, `notes`) + add hot-path indexes on `attendance` & `church_members` + unique expression index on `(church_member_church_number, ((created_at AT TIME ZONE 'UTC')::date), service_type)` (Audit 6.5).
- [x] **1A.6** Fix `get_absentees_by_date` 5-column return shape (`#`, `Name`, `Church Number`, `Phone Number`, `Last Seen`) (Audit 6.1) + align `is_member_away`/`is_member_deceased` in `get_member_attendance_by_year` (Audit 6.6).
- [x] **1A.7** Upgrade `mark_attendance` with member existence check, dual-lookup (`"Church Number"` OR `old_church_number`), atomic duplicate handling, and structured JSONB response `{ ok, status, church_number, old_church_number, member_name, matched_via, message }` (Audit 6.2 & 7.7) + `search_members_for_attendance` RPC.
- [x] **1A.8** Recreate `member_attendance_count` view as **year-agnostic** with `WITH (security_invoker = true)` (Audit 6.4 — Locked).

### Stream 1B — Auth Hardening, RBAC Middleware & `/users` Management
- [x] **1B.1** Build `composables/useUserRole.ts` (loads profile + role + `is_active`, provides `can()`, `hasRole()`, refresh helper) + `/pending-approval` page for unapproved Google OAuth signups.
- [x] **1B.2** Harden `middleware/auth.js` (cached user ref, try/catch fallback, pending-approval redirect — Audit 7.11) + add `middleware/role.js`.
- [x] **1B.3** Fix `server/api/invite.post.ts` (`serverSupabaseServiceRole`, verified `super_admin` gate, writes `pending_invites` + sends invite — Audit 5.4) + add `server/api/users/index.get.ts` & `server/api/users/[id].patch.ts` + `server/utils/authGuard.ts`.
- [x] **1B.4** Build `/users` RBAC management page (list users, approve pending OAuth accounts, change role, assign zone, toggle active) + upgrade `/invite-user` to all 6 roles.
- [x] **1B.5** Standardise `useSupabaseClient()` across `login.vue`, `logout.vue`, `forgot-password.vue`, `new-password.vue` (Audit 7.13) + remove broken no-op "Remember me" in `login.vue` (Audit 7.6) while keeping Google Sign-In enabled.
- [x] **1B.6** Make `NavigationList.vue`, `layouts/default.vue`, `pages/streaming.vue`, and `pages/index.vue` role-aware (Ushers → `/mark-attendance`; other roles → Ops Overview).

### Stream 1C — Attendance UX, Dual-Lookup & Table Hardening
- [x] **1C.1** Add `middleware: ['auth', 'role']` to `pages/attendance-report.vue` & `pages/weeklyOutreach.vue` (Audit 5.2).
- [x] **1C.2** Upgrade `pages/mark-attendance.vue`: structured JSONB toast showing **Member Full Name + New/Old Number**, quick name/old-number search autocomplete, service-type selector, lazy absentee fetch on tab view (Audit 8.2), eliminate false-empty flash (Audit 7.9), half-open UTC timezone-safe delete (Audit 8.3).
- [x] **1C.3** Fix `components/ReportDataTable.vue`: CSV `'\n'` row separator + RFC-4180 escaping (Audit 7.1), exclude `actions` from CSV/PDF exports (Audit 7.2), numeric Church Number sort (Audit 7.12).
- [x] **1C.4** Harden `components/DataTableJs.client.vue`: server-side range pagination (Audit 8.1), visible CRUD alerts (Audit 7.3), error+retry & empty states (Audit 7.4), reactive `filterYear` cache key (Audit 7.8), numeric Church Number sort (Audit 7.12).
- [x] **1C.5** Update `pages/view/[table].vue` to redirect `/view/users` → `/users` and render clean planned-module cards for `/view/announcements` & `/view/order_of_worship` + table allowlist (Audit 7.5 — Keep).

---

## Wave 2 — 52-Week Worship Roster & Order of Sunday Program Service *(Implemented & Verified Locally — Ready for `supabase db push` + Vercel Deploy)*
- [x] **2A.1** Migrations (`20261222000003_wave2_service_rosters.sql`) for `service_rosters`, `roster_assignments` (exact Osu COC Sunday Program Service slots: Songs Leader, Opening Prayer, Bible Reading Ga/Twi/Eng, Sermon, Interpreter, Intercessory Prayer, Lord's Supper/Giving, Interpreter, Closing Prayer + Operations crew), `notification_logs`, and `check_roster_clashes()` RPC with full role-scoped RLS.
- [x] **2A.2** Build `composables/useRosterFormatters.ts`, `server/utils/notifier.ts` (WhatsApp bullet formatter + `wa.me/233...` direct links; pluggable Arkesel/Hubtel SMS adapter stub ready for R6) + `server/api/integrations/openlp/service.get.ts` (token-gated OpenLP Studio service JSON).
- [x] **2B.1** Build `pages/roster.vue` + `components/RosterBulletinPreview.vue` + `/public/osucoc-logo.png`: 52-week list planner, Sunday & Midweek templates, live clash warnings, 1-click **"Copy WhatsApp"** + individual `wa.me` remind links, **"OpenLP JSON"** export, and **Official Printable / PDF / High-DPI PNG "Order of Sunday Program Service"** matching Osu COC's navy header + highlighted Sermon row graphic layout; redirect `/view/order_of_worship` → `/roster`.

---

## Wave 3 — Member Outreach Mini-CRM & Visitor Pipeline *(Implemented & Build-Verified Locally)*
- [x] **3A.1** Migrations (`20261222000004_wave3_outreach_and_visitors.sql`) for `outreach_cases`, `outreach_logs`, `visitor_followups` (auto-seeded trigger), `church_visitors` extensions, `sync_absentee_outreach_cases(date)` RPC (flags ≥2 consecutive missed Sundays, marks returned), and `promote_visitor_to_member()` RPC.
- [x] **3A.2** `auto_assign_member_zones()` RPC mapping Accra residential addresses to Benevolence Zones 1–4.
- [x] **3B.1** Built `pages/outreach.vue`: all 4 zones visible to `visitation_lead` (default-filtered to assigned zone for cover), 1-click Scan Absentees & Auto-Map Zones, 1-tap Call / WhatsApp, structured outcome logging (`Sick`, `Travelled`, `Needs Prayer`, `Returned`), manual Aged/Sick care cases, and Zone WhatsApp Copy list.
- [x] **3B.2** Built `pages/visitors.vue` (redirecting `/view/church_visitors` → `/visitors`): in-person + website + TikTok Live Digital Usher intake, Day 1 / Day 7 / Day 30 follow-up milestone toggles, Welcome WhatsApp link, and 1-click Promote to Member.

---

## Wave 4 — Secretary's Desk, 2027 Master Calendar & Compass-Wiki Bridge *(Implemented & Build-Verified Locally)*
- [x] **4A.1** Migrations (`20261222000005_wave4_announcements_calendar_audit.sql`) for `announcements`, `church_events` (pre-seeded with 14 confirmed 2027 Master Calendar dates), and `audit_log` with strict role-scoped RLS.
- [x] **4A.2** Built `server/api/public/feed.get.ts` (CORS, 60s cached, zero PII for `www.osucoc.org`), `server/api/public/visitor-card.post.ts` (rate-limited + honeypot), and `server/api/wiki/push.post.ts` (`multipart/form-data` → `COMPASS_WIKI_URL/api/v1/upload` with `pending_sync` + Markdown download fallback).
- [x] **4B.1** Built `pages/announcements.vue` (structured Wed Bible & Fri Prayer fields, publish/expiry, channel toggles, WhatsApp bullet copy, Compass-Wiki archive sync badge, printable bulletin; redirects `/view/announcements` → `/announcements`) and `pages/calendar.vue` (2027 ministry-filterable schedule).

---

## Wave 5 — Asset Custody, Media Pre-Flight & YouTube Streaming Automation *(Implemented & Build-Verified Locally)*
- [x] **5A.1** Migrations (`20261222000006_wave5_assets_and_streaming.sql`) + `pages/assets.vue` for `church_assets` (pre-seeded with GoStream Duet 8, Usher iPad, MacBook Pro M2, FoMaKo PTZ #1/#2), `asset_custody_logs`, and `media_preflight_logs` (GoStream 8 UPS/strain-relief pre-flight checklist).
- [x] **5B.1** Migrations for `streaming_settings` (service-role-only RLS protecting refresh token) & `streaming_logs`; updated `../church_stream_setup/gcs-daemon/core_api.py` & `requirements.txt` for GCP Secret Manager `church-stream-webhook-secret` + ingest `0 → 1` webhook + dynamic YouTube process stop/start reset.
- [x] **5B.2** Nitro routes `/api/streaming/webhook`, `/api/streaming/auth/{login,callback}`, `/api/streaming/settings.{get,patch}`, `server/utils/youtube.ts` (`Africa/Accra` dynamic title) + upgraded `pages/streaming.vue` with 3 tabs (VM/Ingest Control · YouTube Automation & OAuth · Stream Event Logs).

---

## Wave 6 — `www.osucoc.org` Live Wire-Up & 6-Role E2E Audit *(Implemented & Verified Locally)*
- [x] **6.1** Wired `../osucoc_website/index.html` to `GET https://admin.osucoc.org/api/public/feed` (announcements, official Order of Sunday Program Service, upcoming 2027 events — gracefully hidden when empty/offline) + `POST https://admin.osucoc.org/api/public/visitor-card` (First-Timer & Prayer Request Card inside Plan Your Visit) + Ministry Portal footer link.
- [x] **6.2** Ran full 6-role Postgres 15 E2E verification across all 6 migrations & all 19 tables (7/7 probes PASS), ran `yarn build`, verified `church_stream_setup` Python syntax, and updated `USER_GUIDE.md`, `README.md`, `PLAN.md`, and `docs/BUGLOG.md`.
