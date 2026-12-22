# Church of Christ, Osu — 2027 Unified Operations Portal (`admin.osucoc.org`)

Nuxt 3 + Vuetify 3 + Supabase + Vercel operations hub for Church of Christ, Osu (Accra, Ghana).

## Key Modules (Waves 0–6 Complete)
- **Security & 6-Role RBAC (`/users`, `/invite-user`, `/pending-approval`)**: Zero `anon` database access, `profiles.role` + `is_active` enforcement via `private.has_role()`, self-promotion trigger guard, and Google OAuth approval gate.
- **Attendance & Feb 7, 2027 Cutover (`/mark-attendance`, `/attendance-report`)**: Dual-lookup (new `#`, legacy `old_church_number`, or name search), same-day duplicate protection, indexed date queries, RFC-4180 CSV & `jsPDF` PDF export, and year-agnostic `member_attendance_count` view.
- **52-Week Worship Roster & Official Bulletin (`/roster`)**: Exact Osu COC Sunday Program Service slots (Ga/Twi/Eng Bible Reading, highlighted Sermon, Interpreters, Lord's Supper Team A/B) + Media Booth crew, SQL clash detection (`check_roster_clashes`), WhatsApp bullet copy + `wa.me` reminders, High-DPI PNG & A4 PDF bulletin generator, and OpenLP Studio JSON pull endpoint (`/api/integrations/openlp/service`).
- **4-Zone Benevolence Outreach CRM & Visitor Pipeline (`/outreach`, `/visitors`)**: Auto-zone address mapper, consecutive-Sunday absentee scanner (`sync_absentee_outreach_cases`), 4-zone cross-cover, call/visit outcome logs, Day 1/7/30 visitor follow-up milestones, and 1-click member promotion.
- **Secretary's Desk & 2027 Calendar (`/announcements`, `/calendar`)**: Structured Wed Bible Class & Fri Prayer topics, Compass-Wiki archive bridge (`/api/wiki/push`), pre-seeded 2027 Master Calendar, and zero-PII public feed (`/api/public/feed`, `/api/public/visitor-card`) powering `www.osucoc.org`.
- **Asset Custody, GoStream 8 Pre-Flight & YouTube Automation (`/assets`, `/streaming`)**: Hardware custody audit trail, mandatory Sunday GoStream 8 pre-flight SOP, GCP Restreamer VM control, YouTube OAuth auto-title (`Africa/Accra`), and ingest `0 → 1` freeze-prevention webhook (`/api/streaming/webhook`).

## Environment Variables (Vercel)

| Variable | Required For | Notes |
|---|---|---|
| `SUPABASE_URL` | All | Live Supabase URL (`lvdxolnestfefqcumzhx`) |
| `SUPABASE_KEY` | All | Supabase anon key |
| `SUPABASE_SERVICE_KEY` | `/api/users`, `/api/invite`, `/api/public/*`, `/api/streaming/*`, `/api/integrations/*` | Encrypted server-only `service_role` key |
| `OPENLP_INTEGRATION_TOKEN` | Optional | Shared token for Booth OpenLP Studio pull (`/api/integrations/openlp/service`) |
| `COMPASS_WIKI_URL` | Optional | Base URL of Compass-Wiki for `/api/wiki/push` (falls back to Markdown download if unset) |
| `COMPASS_WIKI_TOKEN` | Optional | Bearer token for Compass-Wiki upload API |
| `STREAM_WEBHOOK_SECRET` | Wave 5 Streaming | Shared secret matching GCP Secret Manager `church-stream-webhook-secret` |
| `GOOGLE_OAUTH_CLIENT_ID` / `GOOGLE_OAUTH_CLIENT_SECRET` | Wave 5 YouTube OAuth | Google OAuth web credentials for YouTube Live auto-titling |
| `ARKESEL_API_KEY` / `SMS_SENDER_ID` | Optional (R6) | Future Ghana SMS dispatch upgrade |

## Local Development

```bash
yarn install
yarn dev        # http://localhost:3000
yarn build      # Production build check (Node v22+)
```

## Documentation
- `docs/UNIFIED_2027_SPEC.md` — Master 2027 architecture, PM audit & wave specs
- `PLAN.md` — Wave 0–6 execution checklist
- `USER_GUIDE.md` — Role permission matrix & weekly ministry SOPs
- `docs/BUGLOG.md` — Security & runtime bug root-cause log
