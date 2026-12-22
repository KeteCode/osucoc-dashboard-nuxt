# Church of Christ, Osu — Admin Portal User Guide (2027 Edition)

**Live URL:** [https://admin.osucoc.org](https://admin.osucoc.org)  
**Public Website:** [https://www.osucoc.org](https://www.osucoc.org)

---

## 1. Logging In & Approval Gate

1. Go to **[https://admin.osucoc.org](https://admin.osucoc.org)**.
2. Sign in with **Email & Password** or **Sign in with Google**.
3. **Approval Gate:** Any new unsolicited Google sign-in starts in **`pending`** status (`/pending-approval`) with zero data access until a `super_admin` activates the account and assigns a role under **Users & Roles (`/users`)**.

---

## 2. Roles & Permissions Matrix

| Module | `super_admin` | `secretary` | `usher` | `visitation_lead` | `media_lead` | `ministry_leader` |
|---|:---:|:---:|:---:|:---:|:---:|:---:|
| **Mark Attendance (`/mark-attendance`)** | Full | Full | Full | Read | — | — |
| **Attendance Reports (`/attendance-report`)** | Full | Full | Full | Read | — | Read |
| **Church Members (`/view/church_members`)** | Full | Create/Edit | Read (incl. phone for PDF export) | Read/Zone | — | Read |
| **Order of Worship & Roster (`/roster`)** | Full | Full | Read & Export | Read | Edit Media/Export | Edit |
| **Benevolence Outreach CRM (`/outreach`)** | Full | Full | — | Full (all 4 zones; default own) | — | Read |
| **Visitors Pipeline (`/visitors`)** | Full | Full + Promote | Create/Read | Full Follow-Up | Create (TikTok) | Read |
| **Announcements & Wiki (`/announcements`)** | Full + Publish/Wiki | Full + Publish/Wiki | Read | Read | Read | Draft |
| **2027 Master Calendar (`/calendar`)** | Full | Full | Read | Read | Read | Add/Edit |
| **Asset Custody & Pre-Flight (`/assets`)** | Full | Read | — | — | Full | Read |
| **Stream & YouTube Auto (`/streaming`)** | Full | — | — | — | Full | — |
| **Users & Invites (`/users`, `/invite-user`)** | Full | — | — | — | — | — |

---

## 3. Weekly Ministry Workflows

### Ushers (Sunday Morning — Feb 7, 2027 Cutover Ready)
1. Open **Mark Attendance (`/mark-attendance`)** on the Usher iPad.
2. Enter a member's **new Church Number**, **legacy Church Number**, or **Full Name** — dual-lookup resolves both seamlessly and prevents same-day duplicates.
3. Export Sunday Present/Absent PDFs or CSVs from **Attendance Reports (`/attendance-report`)**.
4. Log first-time visitors under **Visitors Pipeline (`/visitors`)** — Day 1, Day 7, and Day 30 follow-up reminders are created automatically.

### Secretary & Edification Committee
1. Open **Order of Worship (`/roster`)** → click **New Service Roster** (optionally clones last week's Media Booth crew).
2. Fill the 9 official Osu COC pulpit slots (including **Ga / Twi / Eng Bible Reading**, **Sermon**, **Interpreters**, **Lord's Supper/Giving** + Team A/B) and planned hymns.
3. Resolve any red **Clash Errors** before clicking **Publish**.
4. Share in 1 click:
   - **Copy WhatsApp** for the mobile bullet-style group message.
   - Green WhatsApp icon per row for individual `wa.me` reminders.
   - **Official Bulletin Preview** tab → **Download PNG (WhatsApp)**, **Download PDF**, or **Print**.
5. Open **Announcements (`/announcements`)** to publish weekly announcements (including Wednesday Bible Class topic + resource person & Friday Prayer topics). Click **Compass-Wiki** to archive directly to Compass-Wiki (or auto-download Markdown if offline). Published items appear live on `https://www.osucoc.org`.

### Benevolence & Visitation Leaders (4-Zone Follow-Up)
1. Open **Outreach CRM (`/outreach`)** — defaults to your assigned zone with tabs for all 4 zones so leaders can cover for one another.
2. Click **Scan Absentees** after Sunday attendance to flag active members absent 2+ consecutive Sundays (and auto-close anyone who returned).
3. Tap **Call** or **WhatsApp**, then click **Log Care** to save outcomes (`Reached Well`, `Sick`, `Travelled`, `Needs Prayer`, `Returned`).
4. Review **Visitors Pipeline (`/visitors`)** weekly to complete **Day 1 / Day 7 / Day 30** milestones.

### Media & Tech Team (Sunday Pre-Flight & Streaming)
1. At 08:30 AM, open **Asset Custody & Pre-Flight (`/assets`)** → **Sunday GoStream 8 Pre-Flight Checklist** tab and verify Marstek UPS, HDMI/SDI strain-relief pigtails (before power-on), zero liquids, audio chain, Starlink speed, OpenLP EDID lock, and RTMP preview.
2. In **Order of Worship (`/roster`)**, click **OpenLP JSON** (or pull `GET /api/integrations/openlp/service`) to load today's service into OpenLP Studio.
3. Open **Stream Control (`/streaming`)** to start/stop the GCP Restreamer VM (6-hour auto-shutdown), manage YouTube OAuth auto-titling (`Africa/Accra` date) and freeze-prevention resets, and check live webhook logs.
4. During TikTok Live, the Digital Usher logs online newcomers into **Visitors Pipeline (`/visitors`)** with source `TikTok Live`.
