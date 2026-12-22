import { describe, it, expect } from 'vitest'
import { existsSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const ENV_FILE = resolve(process.cwd(), '.env.local')
const BASE_URL = process.env.TEST_BASE_URL || 'https://admin.osucoc.org'

function loadEnvLocal(): Record<string, string> {
  const out: Record<string, string> = {}
  if (!existsSync(ENV_FILE)) return out
  for (const raw of readFileSync(ENV_FILE, 'utf8').split('\n')) {
    const line = raw.trim()
    if (!line || line.startsWith('#') || !line.includes('=')) continue
    const idx = line.indexOf('=')
    out[line.slice(0, idx)] = line.slice(idx + 1).trim().replace(/^"|"$/g, '')
  }
  return out
}

const envLocal = loadEnvLocal()
const HAS_LIVE_ENV = Boolean(envLocal.SUPABASE_URL && envLocal.SUPABASE_KEY && envLocal.SUPABASE_SERVICE_KEY)

describe('Live Production Integration Suite (admin.osucoc.org + Supabase)', () => {
  it('GET /api/public/feed returns 200 with CORS, cache headers, events, and ZERO PII', async () => {
    const res = await fetch(`${BASE_URL}/api/public/feed`)
    expect(res.status).toBe(200)
    expect(res.headers.get('access-control-allow-origin')).toBe('*')
    expect(res.headers.get('cache-control')).toContain('public')
    expect(res.headers.get('cache-control')).toContain('max-age=60')

    const body = await res.json()
    expect(Array.isArray(body.announcements)).toBe(true)
    expect(Array.isArray(body.upcomingEvents)).toBe(true)
    expect(body.upcomingEvents.length).toBeGreaterThanOrEqual(1)

    const raw = JSON.stringify(body)
    expect(raw).not.toContain('Phone / Contact numbers')
    expect(raw).not.toContain('assignee_phone')
    expect(raw).not.toContain('youtube_refresh_token')
  })

  it('POST /api/public/visitor-card rejects missing fields (400) and silently absorbs honeypot bots (200)', async () => {
    const badRes = await fetch(`${BASE_URL}/api/public/visitor-card`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ full_name: '' }),
    })
    expect(badRes.status).toBe(400)

    const botRes = await fetch(`${BASE_URL}/api/public/visitor-card`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        full_name: 'Spam Bot',
        phone_number: '0240000000',
        website_hp: 'http://spam.invalid',
      }),
    })
    expect(botRes.status).toBe(200)
    const botJson = await botRes.json()
    expect(botJson.ok).toBe(true)
  })

  it('rejects unauthenticated requests to all protected server APIs with 401', async () => {
    const checks: Array<[string, string, Record<string, string>?]> = [
      ['GET', '/api/users'],
      ['POST', '/api/invite'],
      ['POST', '/api/wiki/push'],
      ['GET', '/api/streaming/settings'],
      ['PATCH', '/api/streaming/settings'],
      ['GET', '/api/integrations/openlp/service'],
      ['POST', '/api/streaming/webhook', { 'X-Webhook-Secret': 'definitely-wrong' }],
    ]

    for (const [method, path, extraHeaders] of checks) {
      const res = await fetch(`${BASE_URL}${path}`, {
        method,
        headers: { 'Content-Type': 'application/json', ...(extraHeaders || {}) },
        body: method === 'GET' ? undefined : JSON.stringify({}),
      })
      expect(res.status, `${method} ${path} should return 401`).toBe(401)
    }
  })

  it('redirects unauthenticated browser requests on all Wave 1–5 pages to /login', async () => {
    const pages = [
      '/mark-attendance',
      '/attendance-report',
      '/roster',
      '/outreach',
      '/visitors',
      '/announcements',
      '/calendar',
      '/assets',
      '/streaming',
      '/users',
      '/invite-user',
    ]
    for (const p of pages) {
      const res = await fetch(`${BASE_URL}${p}`, { redirect: 'manual' })
      expect(res.status, `GET ${p} should 302`).toBe(302)
      expect(res.headers.get('location'), `GET ${p} should redirect to /login`).toBe('/login')
    }
  })

  it.skipIf(!HAS_LIVE_ENV)('live Supabase anon key is blocked (401) on all core tables & authenticated RPCs complete < 2.5s', async () => {
    const sbUrl = envLocal.SUPABASE_URL.replace(/\/$/, '')
    const anonKey = envLocal.SUPABASE_KEY
    const svcKey = envLocal.SUPABASE_SERVICE_KEY

    // 1. Anon blocked on critical tables
    for (const t of ['church_members', 'attendance', 'service_rosters', 'outreach_cases', 'announcements', 'church_assets', 'streaming_settings']) {
      const r = await fetch(`${sbUrl}/rest/v1/${t}?select=*&limit=1`, {
        headers: { apikey: anonKey, Authorization: 'Bearer ' + anonKey },
      })
      expect(r.status, `anon should get 401 on ${t}`).toBe(401)
    }

    // 2. Mint authenticated user session via admin magiclink + verify
    const linkRes = await fetch(`${sbUrl}/auth/v1/admin/generate_link`, {
      method: 'POST',
      headers: { apikey: svcKey, Authorization: 'Bearer ' + svcKey, 'Content-Type': 'application/json' },
      body: JSON.stringify({ type: 'magiclink', email: 'fletcher.nathan.a@gmail.com' }),
    })
    expect(linkRes.status).toBe(200)
    const { hashed_token } = await linkRes.json()

    const verRes = await fetch(`${sbUrl}/auth/v1/verify`, {
      method: 'POST',
      headers: { apikey: anonKey, 'Content-Type': 'application/json' },
      body: JSON.stringify({ type: 'magiclink', token_hash: hashed_token }),
    })
    expect(verRes.status).toBe(200)
    const { access_token } = await verRes.json()

    // 3. Verify BUG-08 fix: authenticated get_absentees_by_date completes quickly without timeout
    const t0 = Date.now()
    const absRes = await fetch(`${sbUrl}/rest/v1/rpc/get_absentees_by_date`, {
      method: 'POST',
      headers: { apikey: anonKey, Authorization: 'Bearer ' + access_token, 'Content-Type': 'application/json' },
      body: JSON.stringify({ target_date: '2026-12-20' }),
    })
    const elapsed = Date.now() - t0
    expect(absRes.status).toBe(200)
    const absRows = await absRes.json()
    expect(absRows.length).toBeGreaterThan(0)
    expect(elapsed, `get_absentees_by_date took ${elapsed}ms (expected < 2500ms)`).toBeLessThan(2500)

    // 4. Verify streaming_settings blocked even for super_admin authenticated JWT (BUG-06)
    const ssRes = await fetch(`${sbUrl}/rest/v1/streaming_settings?select=*`, {
      headers: { apikey: anonKey, Authorization: 'Bearer ' + access_token },
    })
    expect(ssRes.status).toBe(403)
  })
})
