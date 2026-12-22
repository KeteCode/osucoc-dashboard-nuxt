# Osu Church of Christ — `admin.osucoc.org` Unified 2027 Product Spec & Execution Plan

> **Status:** Locked v1.1 — Approved by Nathan Fletcher (2026-12-22); Execution Underway
> **Repo:** `~/Documents/DEVELOPER/osucoc-dashboard-nuxt` (`https://admin.osucoc.org`, Vercel + Supabase `lvdxolnestfefqcumzhx`)
> **Date:** 2026-12-22
> **Hard Calendar Anchor:** **Sunday, 7 February 2027** (Attendance Register Cutover — Dry Run **Sun 31 Jan**, Prep **Sun 17 Jan**)
> **Locked Product Decisions (2026-12-22):**
> - **Audit Item 7.5:** **KEEP** sidebar destinations (`users`, `announcements`, `order_of_worship`) — replace dead generic `/view/...` routes with dedicated 2027 workflow pages (with redirects from old paths).
> - **Audit Item 6.4:** **RECREATE** `member_attendance_count` view as year-agnostic (replacing the hardcoded `2023` filter) with `WITH (security_invoker = true)`.
> - **PM-D1 (Google OAuth):** **KEEP** Google Sign-In enabled behind the new `/pending-approval` RBAC gate (`role='pending'`, `is_active=false` until approved by `super_admin`).
> - **PM-D2 (Usher Phone Visibility):** Ushers **CAN** view member phone numbers on Attendance/Absentee reports so they can export PDFs directly to Stephen Eklo (Benevolence Lead).
> - **PM-D3 (Messaging Wave 2):** Ship Wave 2 with **WhatsApp Broadcast Copy Cards + `wa.me/233...` direct links** first (`GHS 0`), leaving `server/utils/notifier.ts` SMS adapter plug-in ready for Arkesel/Hubtel once line R6 is funded.
> - **PM-D4 (Benevolence Zone Scoping):** `visitation_lead` sees **all 4 zones** (default-filtered to their assigned zone) so zone leaders can cover for each other.
> - **PM-D5 (`key.json`):** Moved safely outside the repo to `~/.config/osucoc/gcp-key.json` (`chmod 600`) and gitignored; old GCP key rotation deferred until `manage-vm` usage is audited.

---

## 1. Executive Summary & What This Spec Unifies

This document folds **three separate planning threads** into one authoritative, agent-executable blueprint for `admin.osucoc.org`:

1. **Sept 6 Plan (`PLAN.md` Phases 1–4):** Automated YouTube Live Orchestration (webhook, Google OAuth, dynamic `Africa/Accra` dated titles, Restreamer freeze-reset) — reconciled with `origin/main`'s existing **VM Stream Control** (`ea1c479`, `pages/streaming.vue`) and the 2027 Local Church Server plan.
2. **Sept 7 Codebase Audit (`PLAN.md` Phases 5–8):** 26 live-verified security, DB/RPC, frontend, and scalability fixes (wide-open anon RLS, broken `get_absentees_by_date` `42804` error, unauthenticated PII routes, `key.json` in repo root, broken CSV `'\\n'` export, silent CRUD failures, etc.).
3. **Dec 15/19 2027 IT & Media Strategy Roadmap:** Evolving `admin.osucoc.org` from a basic attendance logger into the unified **Osu COC Operations Hub** serving all 11 ministries:
   - **RBAC User Management** (6 operational roles + approval gate)
   - **52-Week Service Roster & Order of Worship** (Edification + Media + OpenLP export)
   - **Member Outreach Mini-CRM & Visitor Pipeline** (Benevolence 4-Zone Care + Evangelism)
   - **Secretary's Desk + Compass-Wiki Bridge + 2027 Master Calendar**
   - **Church Asset Custody Register + Media Pre-Flight Checklist** (GoStream 8 stewardship)
   - **Public Feed API for `www.osucoc.org`** (zero-manual-HTML announcements, roster, calendar, and visitor/prayer card intake)

---

## 2. Product Manager & Architecture Audit (10 Critical Findings)

Before spinning up coding agents, these 10 findings reshape sequencing, security, and architecture:

### PM-1 [CRITICAL SECURITY] — The Google OAuth Backdoor + `ALTER DEFAULT PRIVILEGES` Trap
- **Finding 1:** `pages/login.vue:128` enables `signInWithOAuth({ provider: 'google' })`. If RLS is only locked from `anon` → `authenticated`, **anyone on the internet with a Gmail account** can click "Sign in with Google", become `authenticated`, and read all 454+ members' phone numbers and home addresses.
- **Finding 2:** `supabase/schema.sql:852–875` has `ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES/FUNCTIONS/SEQUENCES TO "anon"`. Any new table we add in 2027 would automatically leak to `anon` unless we revoke those default privileges in Wave 1!
- **Finding 3:** `server/api/invite.post.ts:20` calls `client.auth.admin.inviteUserByEmail(email, { data: { role } })` using `serverSupabaseClient` (not `serverSupabaseServiceRole`) and puts `role` inside `user_metadata` — which any logged-in user can self-edit via `supabase.auth.updateUser()` to escalate to `super_admin`.
- **Mandatory Fix:**
  1. Revoke `ALTER DEFAULT PRIVILEGES ... TO anon` and all existing `anon` grants/policies.
  2. Store authoritative `role` and `is_active` on `public.profiles` (default `role = 'pending'`, `is_active = false`), locked so users cannot update their own `role` or `is_active` (enforced via RLS + trigger).
  3. Create a `SECURITY DEFINER` helper `public.current_user_role()` that returns `profiles.role` only when `is_active = true` (else `'pending'`). Every RLS policy gates on explicit roles — **never** bare `authenticated`.
  4. Unapproved Google logins land on `/pending-approval` with zero data access until a `super_admin` assigns a role.
  5. Rewrite `/api/invite` using `serverSupabaseServiceRole(event)`, verified `super_admin` role check, and pre-seeding `profiles` with the invited role.

### PM-2 [CRITICAL DEADLINE] — Sync Wave 1 Directly to the Feb 7, 2027 Register Cutover
- Today is **22 Dec 2026**: **3.5 weeks** until Prep Sunday (**17 Jan**), **5.5 weeks** until Dual-Lookup Dry Run (**31 Jan**), and **6.5 weeks** until Official Cutover (**7 Feb**).
- **High-leverage product addition (almost zero extra effort):** Add `old_church_number text` and `membership_status text` (`active`, `aged_sick_protected`, `watchlist`, `occasional`, `inactive`, `away`, `deceased`) to `church_members` in Wave 1.
- Upgrade `mark_attendance` + `/mark-attendance` so ushers can enter **new number, old number, OR search by member name**:
  - If an usher types old `#401` during Dry Run or February Help Desk, it auto-resolves to their new number and confirms: **`Marked: Abigail Mamle Teye — New #14 (was #401)`**.
  - Eliminates entrance bottlenecks and embarrassment during the 4-week February transition.

### PM-3 [ARCHITECTURAL] — Cloud-to-LAN Reachability (Vercel ↔ Local Church Server)
- `admin.osucoc.org` is hosted on **Vercel** (`nuxt.config.ts:10`, `nitro: { preset: 'vercel' }` — note `PLAN.md` line 7 inaccurately said "PM2 on the server").
- **OpenLP Studio** (`:4315`) and **Compass-Wiki** (`:8000`) run on the **Local Church Mini PC** (or NAS) behind ISP CGNAT / local LAN. A Vercel serverless function **cannot** reach private LAN IPs (`192.168.x.x`).
- **Clean Architecture (Resilient When Offline):**
  - **Admin → OpenLP Studio (Pull / Export):** Admin Dashboard exposes a downloadable **OpenLP Service Plan JSON** (matching `openlp-studio`'s `/api/service/add` schema) AND a token-gated `GET /api/integrations/openlp/service?date=YYYY-MM-DD` endpoint so OpenLP Studio in the booth pulls the Sunday order + announcement slides over outbound HTTPS!
  - **Admin → Compass-Wiki (Configurable Push + Fallback):** Server route `POST /api/wiki/push` posts `multipart/form-data` (`file`, `category`, `approximate_date`, `scanned_by`) to `COMPASS_WIKI_URL/api/v1/upload` (pointing to either Cloudflare Tunnel `wiki.osucoc.org` or the GCP Cloud Run standby container). If Compass-Wiki is unreachable or unconfigured, Admin queues the export status as `pending_sync` and lets the Secretary download the clean Markdown/OKF file with 1 click.
  - **Daemon → Admin (Streaming Webhook):** Outbound HTTPS POST from either the GCP VM `gcs-daemon` OR the Local Mini PC daemon to `https://admin.osucoc.org/api/streaming/webhook` with `X-Webhook-Secret`. Outbound works seamlessly from both cloud and CGNAT LAN!

### PM-4 [ARCHITECTURAL] — Scheduled Jobs Must Not Depend on Vercel Hobby Crons
- Vercel Hobby limits crons and serverless execution times.
- **Recommended scheduler:** **Supabase `pg_cron` + Edge Functions** (or a single lightweight GitHub Actions cron workflow calling signed Nitro endpoints) for:
  - **Thursday 09:00 GMT:** Roster reminder dispatch (SMS / WhatsApp summary)
  - **Sunday 16:00 GMT:** Post-service absentee scan → auto-create/escalate Benevolence `outreach_cases` for members hitting 2+ consecutive missed Sundays
  - **Daily 06:00 GMT:** Expire past announcements (`status = 'archived'`) and flag overdue Visitor follow-ups (Day 1 / Day 7 / Day 30)

### PM-5 [PRODUCT / COST] — Ghana Messaging Reality (WhatsApp vs SMS)
- Budget line R6 allocates **~GHS 110/mo** for SMS/WhatsApp alerts.
- Meta WhatsApp Business Cloud API requires business verification, template pre-approvals, and per-conversation billing — high friction for a church.
- **Recommended 2-Tier Messaging Engine (`server/utils/notifier.ts`):**
  - **Tier 1 (Zero-cost, Day 1):** One-click **WhatsApp Broadcast Copy Cards** (mobile bullet-style formatting matching Osu COC style) + direct **`wa.me/233...`** deep links per rostered person, absentee, or zone leader. Works immediately with zero external dependencies.
  - **Tier 2 (Automated, inside R6 budget):** Ghana SMS adapter supporting **Arkesel** or **Hubtel** (~GHS 0.035/SMS → ~3,000 SMS/mo within GHS 110) with an `sms_logs` audit table and monthly cap guard so costs can never run away.

### PM-6 [SCHEMA DEBT] — Do Not Break Legacy `church_members` Columns
- Existing `church_members` uses quoted, quirky column names (`"Church Number"`, `"Full Name"`, `"Phone / Contact numbers"`, `"Marital Status "` with trailing space, `"Residential Address (location, Hse. No., Popular locations) or "`).
- External scripts (`scripts/generate-register-report.py`) and existing RPCs depend on these column names.
- **Strategy:** **Keep existing columns intact** (additive migrations only!), add clean snake_case columns (`old_church_number`, `zone_id`, `membership_status`, `email`, `ministry_tags`), normalize phone numbers via a helper view/function (`+233...`), and add a unique index on `"Church Number"` (once register duplicates from consolidation §6.4 are cleared).

### PM-7 [UX ARCHITECTURE] — Replace Generic `DataTableJs` for Workflows; Keep It for Raw Tables
- `DataTableJs.client.vue` is a generic schema-less CRUD table. It is fine (once hardened with pagination, error states, and numeric sorting) for `church_members` and `church_visitors` admin editing, but unusable for RBAC, 52-week rosters, Benevolence case tracking, or announcements.
- **Route Strategy (honouring Keep decision on 7.5):**
  - `/users` (redirect `/view/users` → `/users`) — dedicated RBAC User Management
  - `/roster` (redirect `/view/order_of_worship` → `/roster`) — dedicated 52-Week Service Roster & Order of Worship
  - `/announcements` (redirect `/view/announcements` → `/announcements`) — dedicated Secretary's Desk + Compass-Wiki Bridge
  - `/outreach` (redirect `/weeklyOutreach` → `/outreach`) — dedicated Benevolence 4-Zone Care CRM
  - `/visitors` (keep `/view/church_visitors` redirecting or upgrading to `/visitors`) — Visitor Follow-Up Pipeline
  - `/assets` — Church Asset Custody Register & Media Pre-Flight Checklist
  - `/calendar` — 2027 Master Church Calendar
  - `/streaming` — Unified Stream Control (merging `origin/main`'s VM Control + YouTube Auto-Start/Reset)

### PM-8 [TECH DEBT] — Freeze Nuxt 3.6 / `@nuxtjs/supabase` v0.3.8 During Q1
- Repo currently runs `nuxt: ^3.6.2`, `vue: ^3.3.4`, `@nuxtjs/supabase: ^0.3.8`, `@invictus.codes/nuxt-vuetify: ^0.3.0`.
- Upgrading to Nuxt 3.15+ / `@nuxtjs/supabase` v1+ mid-delivery risks breaking Vuetify SSR bundling and Vercel deployment right before Feb 7.
- **Rule:** Keep dependencies pinned during Waves 0–5. Use Vue 3 `<script setup>` consistently, standardise on `useSupabaseClient()` (remove deprecated `useSupabaseAuthClient()`), and handle SSR safely (no pre-hydration auth mismatches). Defer framework upgrade to a dedicated post-Q1 maintenance PR.

### PM-9 [INTEGRATION] — Public API Contract for `www.osucoc.org`
- `osucoc_website` is static HTML/JS on Vercel (`api/live.js` serverless function).
- Rather than giving `osucoc_website` Supabase credentials, `admin.osucoc.org` exposes **two clean public endpoints**:
  1. `GET /api/public/feed` (CORS allowed for `osucoc.org`, cached 60s): returns `{ announcements, thisWeekRoster, upcomingEvents }` — zero member PII (first name / title only for roster, e.g., `"Bro. George Sarpong"`).
  2. `POST /api/public/visitor-card` (rate-limited + honeypot/Turnstile): accepts public visitor check-in / prayer requests from `osucoc.org` & TikTok Digital Ushers and inserts into `church_visitors` + creates a Day-1 `visitor_followups` task!

### PM-10 [ADOPTION] — Role-Scoped Mobile-First Navigation & All UI States
- Ushers run on an **iPad** at the door; Benevolence zone leaders run on **phones**; Secretary runs on **laptop/phone**.
- Sidebar dynamically renders ONLY sections the user's role can access (an Usher sees *Mark Attendance*, *Attendance Report*, *Visitors* — zero clutter).
- Every view implements all 5 UI states: **Loading**, **Success**, **Empty**, **Not-Found**, and **Error + Retry**, with zero silent `console.error`-only failures.
- Dashboard Home (`/`) upgrades from a blind redirect to `/mark-attendance` into a **Role-Aware Home** (Ushers still land straight on `/mark-attendance` for 1-tap Sunday speed; Admin/Secretary/Visitation/Media land on an executive operations summary card for their role!).

---

## 3. Unified Role-Based Access Control (RBAC) Matrix

### Roles (`profiles.role`)
1. `super_admin` — Church Elders / IT Lead (full system & user administration)
2. `secretary` — Church Secretary / Business Committee Admin (members, announcements, roster, calendar, Wiki bridge)
3. `usher` — Sunday & Midweek Ushers (mark attendance, view present/absent for day, log visitors)
4. `visitation_lead` — Benevolence & Visitation Leaders (4 zones: absentee CRM, visitor follow-up, read-only member contact details scoped optionally by zone)
5. `media_lead` — Media & IT Booth Operators (streaming control, YouTube automation, asset custody, pre-flight checklist, read roster & announcements for OpenLP)
6. `ministry_leader` — Ministry Leads (Edification, Youth, Men, Women, Evangelism, etc.: propose/view roster slots, submit draft announcements, view 2027 calendar, view attendance summary stats)
7. `pending` *(default for any uninvited / OAuth signup)* — Zero table access; redirected to `/pending-approval`.

### Permission Matrix (`R` Read · `W` Write · `A` Admin/Approve · `—` Denied)

| Module / Table | `super_admin` | `secretary` | `usher` | `visitation_lead` | `media_lead` | `ministry_leader` | `pending` |
|---|---|---|---|---|---|---|---|
| **Users & Roles (`/users`, `/api/invite`)** | **A** | R | — | — | — | — | — |
| **Church Members (`church_members`)** | **A** | **W** | R (minimal lookup) | R (care contacts) | — | R (name/ministry) | — |
| **Mark Attendance (`attendance`, RPCs)** | **A** | **W** | **W** | R | — | R (summary) | — |
| **Attendance Reports & Yearly Stats** | **A** | **W** | R | R | — | R | — |
| **Weekly Service Roster (`/roster`)** | **A** | **A** | R | R | R + Media slots | **W** (Edif/own) | — |
| **Outreach CRM (`/outreach`)** | **A** | R | — | **W** (all/own zone) | — | R (own ministry) | — |
| **Visitors & Follow-Up (`/visitors`)** | **A** | **W** | **W** (create) | **W** (follow-up) | **W** (Digital Usher) | R | — |
| **Announcements & Wiki Bridge (`/announcements`)** | **A** | **A** | R | R | R (for slides) | **W** (drafts) | — |
| **2027 Calendar (`/calendar`)** | **A** | **W** | R | R | R | **W** (propose) | — |
| **Asset Custody & Pre-Flight (`/assets`)** | **A** | R | — | — | **W** | R (custodian) | — |
| **Streaming & YouTube Auto (`/streaming`)** | **A** | — | — | — | **A** | — | — |

> **Security Enforcement:** Every rule above is enforced in **Postgres RLS** first (via `public.current_user_role()`), second in **Nitro server endpoints**, and third in **Vue route middleware + sidebar filtering**.

---

## 4. Unified Data Model (Additive Supabase Migrations)

All migrations live under `supabase/migrations/` in strict chronological order, idempotent where possible, with zero destructive drops on live member/attendance data.

### A. Existing Tables — Hardened & Extended
1. **`profiles`** *(extend)*
   - Add: `email text`, `role text NOT NULL DEFAULT 'pending' CHECK (role IN ('super_admin','secretary','usher','visitation_lead','media_lead','ministry_leader','pending'))`, `is_active boolean NOT NULL DEFAULT false`, `zone_id int REFERENCES zones(id)`, `ministry_slug text`, `member_id bigint REFERENCES church_members(id)`, `invited_by uuid`, `created_at timestamptz DEFAULT now()`.
   - Trigger `protect_profile_role_columns()` prevents non-`super_admin` users from mutating `role` or `is_active`.
   - Update `handle_new_user()` so invited users inherit their pre-assigned role from a server-side `pending_invites` table (NOT client-editable `user_metadata`), while unsolicited OAuth signups get `role='pending', is_active=false`.
2. **`church_members`** *(extend — keep all legacy quoted columns untouched!)*
   - Add: `old_church_number text`, `zone_id int REFERENCES zones(id)`, `membership_status text NOT NULL DEFAULT 'active' CHECK (membership_status IN ('active','aged_sick_protected','watchlist','occasional','away','deceased','inactive'))`, `email text`, `ministry_tags text[] DEFAULT '{}'`, `notes text`.
   - Indexes: `idx_church_members_number` on `("Church Number")`, `idx_church_members_old_number` on `(old_church_number)`, `idx_church_members_zone` on `(zone_id)`.
3. **`attendance`** *(harden)*
   - Purge junk rows (`999`, `318254`, `456428`, and any orphan numbers — archived first to `attendance_orphan_archive` for auditability, never blindly lost!).
   - Add: `service_type text NOT NULL DEFAULT 'sunday' CHECK (service_type IN ('sunday','midweek_wed','midweek_fri','special'))`, `marked_by uuid REFERENCES auth.users(id)`.
   - Indexes: `idx_attendance_member_num` on `(church_member_church_number)`, `idx_attendance_date_utc` on `((created_at AT TIME ZONE 'UTC')::date)`, and **UNIQUE expression index** `uq_attendance_member_day_service` on `(church_member_church_number, ((created_at AT TIME ZONE 'UTC')::date), service_type)`.
4. **`church_visitors`** *(extend)*
   - Add: `email text`, `visit_date date DEFAULT CURRENT_DATE`, `source text DEFAULT 'in_person' CHECK (source IN ('in_person','website','tiktok_live','referral','other'))`, `prayer_request text`, `wants_visit boolean DEFAULT false`, `zone_id int REFERENCES zones(id)`, `followup_status text DEFAULT 'new' CHECK (followup_status IN ('new','day1_welcomed','day7_checked','day30_integrated','converted_member','closed'))`, `assigned_to uuid REFERENCES profiles(id)`, `notes text`.
5. **Views & RPCs (Fixed + Upgraded)**
   - `member_attendance_count` **(Item 6.4 — Recreated Year-Agnostic):** Returns `(year, church_number, member_name, jan..dec, total)` across ALL years, excluding `is_member_away` & `is_member_deceased` consistently.
   - `get_absentees_by_date(target_date date)` **(Item 6.1):** Fixed to return all 5 declared columns (`#`, `Name`, `Church Number`, `Phone Number`, `Last Seen`), excluding away/deceased & non-active register tiers cleanly.
   - `get_member_attendance_by_year(target_year int)` **(Item 6.6):** Aligned away/deceased filter + returns `church_number` and `zone_name`.
   - `mark_attendance(member_input text, target_date date DEFAULT CURRENT_DATE, p_service_type text DEFAULT 'sunday')` **(Item 6.2 + 7.7 + Dual-Lookup):** Returns structured `JSONB` `{ ok, status: 'marked'|'already_exists'|'not_found'|'ambiguous', church_number, old_church_number, member_name, matched_via: 'current'|'old', message }`. Validates existence against `church_members` (`"Church Number"` first, then `old_church_number` fallback during Feb cutover!).

### B. New Feature Tables (2027 Operations Hub)
1. **`zones`** *(Seeded with Osu COC's 4 real Benevolence zones)*
   - `id (1..4)`, `name`, `areas text[]`, `lead_profile_id uuid`, `whatsapp_group_label text`
   - Zone 1: Osu, La, Cantonments, Labone, Burma Camp
   - Zone 2 (Diaspora): Ofankor, Pokuase, Oyarifa, Amasaman, Medie
   - Zone 3: Lashibi, Teshie, Nungua, Spintex, Tema
   - Zone 4: Adabraka, Asylum Down, Kaneshie, Odorkor, Achimota, Dansoman
2. **`service_rosters` & `roster_assignments`** *(Phase 2 — 52-Week Worship Roster, matching Osu COC's official "Order of Sunday Program Service" bulletin)*
   - `service_rosters`: `id uuid`, `service_date date UNIQUE`, `service_type` (`sunday_worship`, `wed_bible_class`, `fri_prayer`, `special_event`), `title text` *(default: `"Order of Sunday Program Service, <Date>"`)*, `theme text`, `sermon_title text`, `scripture_reading text`, `lords_supper_team text` (`Team A` / `Team B`), `songs_list jsonb`, `status` (`draft`, `published`, `completed`), `published_at timestamptz`, `openlp_synced_at timestamptz`, `created_by uuid`.
   - `roster_assignments`: `id uuid`, `roster_id uuid`, `section` (`pulpit` | `operations`), `display_order int`, `role_slot` (exact Osu COC Sunday Program Service order for `pulpit`:
     1. `songs_leader` — **Songs Leader**
     2. `opening_prayer` — **Opening Prayer**
     3. `bible_reading_ga` — **Bible Reading (Ga)**
     4. `bible_reading_twi` — **Bible Reading (Twi)**
     5. `bible_reading_eng` — **Bible Reading (Eng)**
     6. `sermon` — **Sermon** *(visually highlighted row on bulletin: light pastel blue fill + dark navy left accent bar + bold)*
     7. `sermon_interpreter` — **Interpreter** *(Sermon)*
     8. `intercessory_prayer` — **Intercessory Prayer**
     9. `lords_supper_giving` — **Lord's Supper/Giving**
     10. `lords_supper_interpreter` — **Interpreter** *(Lord's Supper/Giving)*
     11. `closing_prayer` — **Closing Prayer**
     And internal `operations` slots: `announcements`, `usher_lead`, `media_switcher`, `media_openlp`, `media_stream_tiktok`, `media_sound`; plus Midweek slots: `bible_class_teacher`, `prayer_leader`), `member_id bigint`, `assignee_name text` *(e.g. `"Bro. Kwesi Sekyere"`)*, `assignee_phone text`, `confirmation_status` (`assigned`, `confirmed`, `swap_requested`, `declined`), `reminded_at timestamptz`, `notes text`.
   - **Official Bulletin Print / Image Export:** One-click clean print/PDF/PNG generator matching Osu COC's official **"Order of Sunday Program Service, `<Date>`."** layout (centered Church of Christ Osu open-Bible logo, bold italic serif title, solid navy `PROGRAMME | PERSONNEL` header, grouped `Ga- / Twi- / Eng-` Bible Reading cell, highlighted pastel-blue `Sermon` row with dark navy left stripe).
   - **Clash Detection RPC (`check_roster_clashes(p_roster_id)`):** Flags if the same person is assigned to incompatible simultaneous slots (e.g., Sermon + Sermon Interpreter, Lord's Supper + Lord's Supper Interpreter, or Preacher + Media Switcher) or double-booked on the same date.
3. **`outreach_cases` & `outreach_logs` & `visitor_followups`** *(Phase 3 — Benevolence Mini-CRM)*
   - `outreach_cases`: `id uuid`, `member_id bigint`, `zone_id int`, `trigger_reason` (`missed_2_consecutive`, `below_2_per_month`, `manual_referral`, `aged_quarterly`, `sick_care`), `consecutive_missed int`, `last_seen_date date`, `status` (`flagged`, `assigned`, `contacted`, `visited`, `returned`, `closed`), `priority` (`normal`, `high`, `urgent`), `assigned_to uuid`, `opened_at timestamptz`, `resolved_at timestamptz`.
   - `outreach_logs`: `id uuid`, `case_id uuid`, `logged_by uuid`, `channel` (`call`, `whatsapp`, `home_visit`, `church_followup`), `outcome` (`reached_well`, `sick`, `travelled`, `needs_prayer`, `financial_need`, `no_answer`, `returned_to_church`), `notes text`, `follow_up_date date`, `created_at timestamptz`.
   - `visitor_followups`: `id uuid`, `visitor_id bigint`, `milestone` (`day_1_welcome`, `day_7_checkin`, `day_30_integration`), `due_date date`, `completed_at timestamptz`, `completed_by uuid`, `notes text`.
4. **`announcements` & `church_events`** *(Phase 4 — Secretary's Desk + 2027 Calendar)*
   - `announcements`: `id uuid`, `title text`, `body text`, `category` (`general`, `wed_bible_class`, `fri_prayer`, `ministry_event`, `bereavement`, `thanksgiving`, `urgent`), `resource_person text`, `publish_from date`, `publish_until date`, `show_on_website boolean`, `show_on_slides boolean`, `show_in_bulletin boolean`, `status` (`draft`, `approved`, `published`, `archived`), `wiki_sync_status` (`not_sent`, `pending_sync`, `synced`, `failed`), `wiki_doc_id text`, `created_by uuid`, `approved_by uuid`.
   - `church_events`: `id uuid`, `title text`, `ministry_slug text`, `start_date date`, `end_date date`, `start_time time`, `location text`, `description text`, `is_public boolean DEFAULT true`, `budget_ref text`, `status` (`tentative`, `confirmed`, `completed`, `cancelled`). *(Pre-seeded with confirmed 2027 Master Calendar items!)*
5. **`church_assets` & `asset_custody_logs` & `media_preflight_logs`** *(Phase 5 — Custody & Stewardship)*
   - `church_assets`: `id uuid`, `asset_tag text UNIQUE`, `name text`, `category` (`switcher`, `camera`, `audio`, `laptop`, `tablet`, `server`, `networking`, `lighting`, `cctv`, `building_tool`, `other`), `serial_number text`, `purchase_date date`, `purchase_cost_ghs numeric`, `condition` (`excellent`, `good`, `needs_repair`, `retired`), `home_location text`, `current_custodian_id bigint REFERENCES church_members(id)`, `current_custodian_name text`, `status` (`in_booth`, `checked_out`, `in_repair`, `missing`), `requires_certification boolean DEFAULT false`.
   - `asset_custody_logs`: `id uuid`, `asset_id uuid`, `action` (`check_out`, `check_in`, `inspection`, `repair_sent`, `repair_returned`), `custodian_name text`, `recorded_by uuid`, `condition_note text`, `expected_return_date date`, `created_at timestamptz`.
   - `media_preflight_logs`: `id uuid`, `service_date date`, `operator_id uuid`, `checklist jsonb` *(Marstek UPS on, SDI/HDMI strain-relief verified before GoStream 8 power-on, Focusrite/dbx gain check, Starlink uplink >20Mbps, OpenLP EDID display ok, TikTok + YouTube RTMP ready, zero liquids on desk)*, `passed boolean`, `notes text`, `created_at timestamptz`.
6. **`streaming_settings` & `streaming_logs`** *(Phase 5 — Reconciled from `PLAN.md` Phases 1–4)*
   - `streaming_settings` (single-row): `auto_title_enabled`, `title_template`, `auto_reset_youtube_enabled`, `primary_ingest_source` (`local_server` | `gcp_vm`), `youtube_channel_id`, `youtube_refresh_token_encrypted` *(stored via server env/Vault, never exposed to client!)*, `updated_at`.
   - `streaming_logs`: `id uuid`, `source` (`gcp_vm` | `local_server` | `manual`), `event_type`, `broadcast_title`, `youtube_reset_triggered boolean`, `status`, `details jsonb`, `created_at timestamptz`.
7. **`notification_logs` & `audit_log`** *(Cross-cutting Observability)*
   - `notification_logs`: `channel` (`sms`, `whatsapp_copy`, `email`), `recipient_name`, `recipient_phone`, `template_key`, `status`, `cost_estimate_ghs`, `provider_ref`, `created_at`.
   - `audit_log`: `actor_id uuid`, `action text`, `entity_type text`, `entity_id text`, `payload jsonb`, `created_at timestamptz`.

---

## 5. Master Phased Execution Plan (Waves 0–6) — Agent-Parallelized

Designed for **parallel isolated coding subagents** (strict non-overlapping file ownership per stream) + **fresh-eyes architect audit** after every wave.

### Wave 0 — Repo Sync & Safety Hygiene *(~30 min · Sequential, Pre-Flight)*
- **0.1** Commit or stash local `PLAN.md` changes, pull `origin/main` (`ea1c479` VM Stream Control) cleanly so local `main` is up-to-date.
- **0.2** **Security Cleanup (Audit 5.3):** Add `key.json` to `.gitignore`, move/delete `key.json` from repo root, and rotate GCP service-account key `85bbffbb...` in project `ketecode-java`. *(⚠️ Irreversible IAM key deletion — verify no service uses old key first; confirm with user before deleting key.)*
- **0.3** Take a full timestamped Supabase schema + data backup (`supabase/backups/pre-2027-upgrade-YYYYMMDD.sql`) before running any migration.
- **0.4** Verify local dev loop (`yarn dev`, `yarn build && yarn preview`, and Supabase migration dry-run).

---

### Wave 1 — Security Lockdown, RBAC & Pre-Cutover Attendance Hardening *(Target: Complete by 12 Jan 2027 — 5 days before Prep Sunday!)*
**Parallelizable into 3 zero-conflict streams:**

- **Stream 1A — Database Security, RPC Fixes & Register-Cutover Readiness**
  - *Owns:* `supabase/migrations/20261223000001_rls_and_rbac.sql` through `20261223000005_attendance_rpcs_and_view.sql`
  - *Scope:*
    - Revoke `anon` grants & `ALTER DEFAULT PRIVILEGES ... TO anon` (Audit 5.1)
    - Seed `zones` (4 zones); extend `profiles` (RBAC + `pending_invites` + role-protection trigger) + `current_user_role()` helper
    - Lock down RLS on `church_members`, `attendance`, `church_visitors`, `profiles` by explicit role matrix
    - Archive & purge junk attendance rows (`999`, `318254`, `456428`, etc.) into `attendance_orphan_archive` (Audit 6.3)
    - Add `old_church_number`, `zone_id`, `membership_status`, `email`, `ministry_tags` to `church_members` + indexes (Audit 6.5)
    - Fix `get_absentees_by_date` 5-column shape (Audit 6.1) + align `is_member_away`/`is_member_deceased` across RPCs (Audit 6.6)
    - Upgrade `mark_attendance` with existence check + dual-lookup (`"Church Number"` OR `old_church_number`) + structured JSONB return + atomic unique index (Audit 6.2 & 7.7)
    - Recreate `member_attendance_count` view as **year-agnostic** (Audit 6.4 — locked decision)
  - *Verify:* Bare anon `curl` to `church_members`/`attendance` returns `401`/empty; unapproved Google user (`pending`) returns empty; `get_absentees_by_date` returns valid rows (no `42804`); marking `999` returns `status: 'not_found'`; marking an `old_church_number` resolves to new number + member name; `EXPLAIN` confirms index scans.

- **Stream 1B — Auth Hardening, RBAC Middleware & `/users` Management**
  - *Owns:* `composables/useUserRole.ts`, `middleware/auth.js`, `middleware/role.js`, `server/api/invite.post.ts`, `server/api/users/**`, `pages/login.vue`, `pages/logout.vue`, `pages/forgot-password.vue`, `pages/new-password.vue`, `pages/pending-approval.vue`, `pages/users.vue`, `pages/invite-user.vue`, `pages/index.vue`, `components/NavigationList.vue`
  - *Scope:*
    - Harden `middleware/auth.js` (no per-route `getUser()` storm; try/catch fallback) (Audit 7.11) + add `middleware/role.js`
    - Build `composables/useUserRole.ts` (loads active profile + role once post-auth; exposes `role`, `isActive`, `can(capability)`)
    - Build `/pending-approval` gate for unapproved OAuth logins
    - Rewrite `/api/invite` using `serverSupabaseServiceRole`, `super_admin`-only gate, and `pending_invites` (Audit 5.4)
    - Build `/users` page (list users, assign/change role, assign Benevolence Zone, toggle active/suspended, resend invite) + redirect `/view/users` → `/users` (Audit 7.5 — Keep)
    - Standardise on `useSupabaseClient()` across auth pages (Audit 7.13) + fix/remove broken "Remember me" option cleanly (Audit 7.6)
    - Make `NavigationList.vue` role-aware + make `/` role-aware landing (Ushers → `/mark-attendance`; other roles → Ops Overview)
  - *Verify:* Non-admin POST `/api/invite` returns `403`; incognito `/attendance-report` & `/weeklyOutreach` redirect to `/login`; pending OAuth user lands on `/pending-approval`; `yarn build && yarn preview` zero SSR hydration warnings.

- **Stream 1C — Attendance UX, Dual-Lookup & Table Hardening**
  - *Owns:* `pages/mark-attendance.vue`, `pages/attendance-report.vue`, `components/ReportDataTable.vue`, `components/DataTableJs.client.vue`, `pages/view/[table].vue`
  - *Scope:*
    - Add `middleware: 'auth'` + role gate to `attendance-report.vue` (Audit 5.2)
    - Upgrade `mark-attendance.vue`: structured JSONB handling showing **Member Full Name + New/Old Number**, optional quick name-search autocomplete, service-type selector (Sunday/Wed/Fri), lazy absentee tab fetch (Audit 8.2), eliminate false-empty flash (Audit 7.9), half-open UTC timezone-safe delete (Audit 8.3)
    - Fix `ReportDataTable.vue`: CSV `'\n'` separator (Audit 7.1), exclude `actions` column from CSV/PDF exports (Audit 7.2), numeric Church Number sort (Audit 7.12)
    - Harden `DataTableJs.client.vue`: server-side range pagination (Audit 8.1), visible CRUD success/error alerts (Audit 7.3), error+retry & clean empty states (Audit 7.4), reactive `filterYear` cache key (Audit 7.8), numeric Church Number sort (Audit 7.12)
    - Update `pages/view/[table].vue`: route redirects for `users` → `/users`, `announcements` → `/announcements`, `order_of_worship` → `/roster`
  - *Verify:* Export CSV opens multi-line with no `Actions` column; marking valid/old/invalid numbers shows exact name/status; `DataTableJs` loads 1 page at a time; Church Number `9` sorts before `100`; switching years on Attendance Dashboard shows distinct totals.

---

### Wave 2 — 52-Week Worship Roster & Order of Worship *(Target: 13–26 Jan 2027)*
- **Stream 2A (DB + API + Messaging Adapter):**
  - Migrations for `service_rosters`, `roster_assignments`, `notification_logs`, and `check_roster_clashes()` RPC
  - `server/utils/notifier.ts` (WhatsApp bullet formatter + `wa.me` deep links + pluggable Ghana SMS provider Arkesel/Hubtel with monthly spend cap)
  - `server/api/roster/remind.post.ts` (Thursday reminder trigger) + `server/api/integrations/openlp/service.get.ts` (token-gated JSON matching `openlp-studio` service items)
- **Stream 2B (Frontend `/roster`):**
  - Weekly/monthly roster planner (Sunday Worship + Wed Bible Class + Fri Prayer), 2 rotating Lord's Supper teams, Media/IT booth crew slots, real-time clash badge, status flow (`Draft → Published → Completed`), 1-click **"Copy WhatsApp Roster"** + **"Send SMS Reminders"** + **"Export to OpenLP Studio"** buttons.
- *Verify:* Assign same member to 2 conflicting Sunday slots → clash alert blocks/warns; publish roster → appears in `/api/integrations/openlp/service` and `/api/public/feed`; WhatsApp copy output formats cleanly on mobile.

---

### Wave 3 — Member Outreach Mini-CRM & Visitor Pipeline *(Target: 27 Jan – 14 Feb 2027)*
- **Stream 3A (DB + Automation):**
  - Migrations for `outreach_cases`, `outreach_logs`, `visitor_followups`, and `church_visitors` extensions
  - RPC `sync_absentee_outreach_cases(p_sunday_date date)` — detects members absent **2+ consecutive Sundays** or **<2×/month** (aligned with Osu COC's active-register criteria!) and opens/updates zone-tagged cases without duplicates
  - Bulk member zone assignment helper (auto-maps residential address keywords like *"Osu"*, *"Spintex"*, *"Achimota"*, *"Pokuase"* → Zones 1–4 as suggested defaults for Secretary/Benevolence review!)
- **Stream 3B (Frontend `/outreach` & `/visitors`):**
  - Rebuild `/outreach` (replaces `/weeklyOutreach`, Audit 7.10): Zone 1–4 tabs, status filter (`Flagged`, `Assigned`, `Contacted`, `Visited`, `Returned`), 1-tap **Call** / **WhatsApp Check-In**, structured outcome log modal (`Sick`, `Travelled`, `Needs Prayer`, `Financial Need`, `Returned`), and quarterly Aged-Member visit tracker.
  - Build `/visitors`: First-Timer log (captures in-person + website + TikTok Live Digital Usher leads), automated Day 1 / Day 7 / Day 30 checklist cards, and 1-click **"Promote to Member"** wizard.
- *Verify:* Run `sync_absentee_outreach_cases` against live attendance → flags exact 2-week absentees grouped by Zone 1–4; Visitation Lead logs outcome → status moves to `Contacted` and persists; Digital Usher submits visitor → Day-1 card appears immediately.

---

### Wave 4 — Secretary's Desk, 2027 Calendar & Compass-Wiki Bridge *(Target: 15–28 Feb 2027)*
- **Stream 4A (DB + API + Integrations):**
  - Migrations for `announcements`, `church_events`, `audit_log` + seed script importing confirmed 2027 Master Calendar dates
  - `server/api/public/feed.get.ts` (CORS-enabled, 60s cached public payload for `www.osucoc.org`: active announcements, this Sunday's roster, upcoming 30-day events — zero PII!)
  - `server/api/public/visitor-card.post.ts` (rate-limited public visitor/prayer intake for `www.osucoc.org`)
  - `server/api/wiki/push.post.ts` (compiles approved announcement / meeting notice into Markdown and POSTs `multipart/form-data` to `COMPASS_WIKI_URL/api/v1/upload`, storing returned `doc_id` or marking `pending_sync` if offline)
- **Stream 4B (Frontend `/announcements` & `/calendar`):**
  - `/announcements`: Composer with category presets (including **Wed Bible Class topic + speaker** & **Fri Prayer topics** per 12 Dec Edification directive), publish/expiry dates, channel toggles (Website / Sunday Slides / Bulletin), 1-click **"Copy Sunday WhatsApp Bulletin"**, **"Push to Compass-Wiki"** button with sync badge, and printable Sunday Bulletin view.
  - `/calendar`: Monthly + list view of 2027 church events filtered by ministry, highlighting clashes and public vs internal events.
- *Verify:* Publish announcement → immediately appears in `GET /api/public/feed` and hides after `publish_until`; push to Compass-Wiki returns real `doc_id` (or clean `pending_sync` + Markdown download when offline).

---

### Wave 5 — Asset Custody, Media Pre-Flight & YouTube Streaming Automation *(Target: 1–15 Mar 2027)*
- **Stream 5A (Asset Custody Register & Pre-Flight — `/assets`):**
  - Migrations for `church_assets`, `asset_custody_logs`, `media_preflight_logs`
  - Seed initial inventory (GoStream Duet 8 ISO, Usher iPad, Pulpit Tablet, ThinkPads, MacBook Pro M2, PTZ Cameras, DJI Osmo Pocket 3, Marstek UPS, Hollyland kits, Building tools)
  - `/assets` page: Custody table (custodian, location, condition, certification flag), Check-Out / Check-In modal with timestamped history, and **Sunday Media Pre-Flight Checklist** tab (mandatory GoStream 8 UPS & strain-relief verification before power-on).
- **Stream 5B (Unified `/streaming` — Merging `origin/main` + `PLAN.md` Phases 1–4):**
  - Migrations for `streaming_settings`, `streaming_logs`
  - Provision `church-stream-webhook-secret` in GCP Secret Manager (`ketecode-java`) + update `church_stream_setup/gcs-daemon` (`daemon.py`, `core_api.py`) to fire webhook on ingest `0 → 1` and execute Restreamer YouTube stop/start reset on `{ reset_youtube: true }`
  - Nitro endpoints: `POST /api/streaming/webhook`, `GET /api/streaming/auth/login`, `GET /api/streaming/auth/callback`, `server/utils/youtube.ts` (`Africa/Accra` dated broadcast title updater)
  - Extend existing `pages/streaming.vue` with tabs: **1. VM & Local Server Status** (existing `RestreamerControl`), **2. YouTube Automation & OAuth**, **3. Stream Event Logs**.
- *Verify:* Mock POST `/api/streaming/webhook` with bad secret → `401`; valid secret → `200`, logs event, updates YouTube title, returns `{ reset_youtube: true }`; asset check-out/check-in updates custodian and audit trail.

---

### Wave 6 — `www.osucoc.org` Live Wire-Up & Full E2E Audit *(Target: 16–31 Mar 2027)*
- Wire `osucoc_website` (`index.html` + lightweight JS modules) to:
  - Fetch `https://admin.osucoc.org/api/public/feed` → render Live Announcements, This Week's Service Roster, and Upcoming 2027 Events
  - Add **First-Timer / Prayer Request Form** posting to `POST https://admin.osucoc.org/api/public/visitor-card`
  - Add **Online Giving** section (Osu COC MoMo & Bank details — verified with Finance)
- Run full **6-Role E2E Verification Suite** (automated API/RLS probes + Playwright/browser walkthrough on desktop & mobile viewports) + update `USER_GUIDE.md`, `README.md`, and `BUGLOG.md`.

---

## 6. Deployment Readiness Register (Tracked Pre-Deploy Gates)

| ID | Gate / Dependency | Owner | Target Wave | Status |
|---|---|---|---|---|
| **R1** | Pull `origin/main` (`ea1c479`) cleanly into local `main` before Wave 1 edits | Agent/Dev | Wave 0 | Pending |
| **R2** | Remove `key.json` from repo root, add to `.gitignore`, rotate GCP key `85bbffbb...` | Nathan + Agent | Wave 0 | Pending |
| **R3** | Verify Vercel env vars include `SUPABASE_SERVICE_ROLE_KEY` (required for `/api/invite`, `/api/public/*`, `/api/streaming/webhook`) | Nathan | Wave 1 | Pending |
| **R4** | Seed Nathan + existing active users as `super_admin` (`is_active=true`) **in the same migration** as RLS lockdown so nobody is locked out! | Agent | Wave 1 | Pending |
| **R5** | Confirm existing duplicate church numbers (§6.4 of register consolidation report) before adding `UNIQUE` constraint on `"Church Number"` | Committee + Nathan | Wave 1 / Pre-Feb 7 | Pending |
| **R6** | Decide Ghana SMS provider (**Arkesel** vs **Hubtel**) + API key in Vercel env (or launch Wave 2 with WhatsApp copy-cards + `wa.me` first) | Nathan | Wave 2 | Open Decision |
| **R7** | Confirm `COMPASS_WIKI_URL` endpoint (Cloudflare Tunnel on Mini PC vs GCP Cloud Run standby) + auth token for `POST /api/v1/upload` | Nathan | Wave 4 | Open Decision |
| **R8** | GCP Secret Manager `church-stream-webhook-secret` + Google OAuth Consent Screen / Client ID for `youtube.force-ssl` (`ketecode-java`) | Nathan + Agent | Wave 5 | Pending |

---

## 7. Agent Execution Protocol (How We Run This Fast & Cleanly)

1. **One Wave at a Time, Parallel Streams Inside Each Wave:** Spawn 2–3 isolated subagents per wave with strict non-overlapping file lists (above) so zero merge conflicts occur.
2. **Database First Within Each Wave:** Stream A applies & tests migrations against a local Supabase branch/test DB first (or verifies SQL dry-run) so Streams B & C build against real, verified schemas and RPC contracts.
3. **Fresh-Eyes Architect Audit After Every Wave:** Before committing a wave:
   - Reproduce every `Verify:` check (never trust self-reports).
   - Run live `curl` RLS security probes (`anon` key + `pending` user + role-scoped users).
   - Run `yarn build && yarn preview` and verify zero console/hydration errors on desktop + mobile viewports.
4. **Commit & SemVer Tag per Wave:** Conventional commits (`feat:`, `fix:`, `security:`), updated `PLAN.md` checklist & `docs/BUGLOG.md`, and push/deploy only on explicit user sign-off.
