import { describe, it, expect } from 'vitest'
import { readdirSync, readFileSync, statSync } from 'node:fs'
import { join, relative } from 'node:path'

const ROOT = process.cwd()
const VALID_ROLES = new Set([
  'super_admin',
  'secretary',
  'usher',
  'visitation_lead',
  'media_lead',
  'ministry_leader',
])

function walk(dir: string, ext: string): string[] {
  const out: string[] = []
  for (const entry of readdirSync(dir)) {
    const full = join(dir, entry)
    if (statSync(full).isDirectory()) {
      out.push(...walk(full, ext))
    } else if (full.endsWith(ext)) {
      out.push(full)
    }
  }
  return out.sort()
}

describe('Waves 1–6 — Structural Security, RBAC & Route Integrity Audit', () => {
  const PUBLIC_OR_AUTH_PAGES = new Set([
    'pages/login.vue',
    'pages/forgot-password.vue',
    'pages/new-password.vue',
    'pages/logout.vue',
    'pages/pending-approval.vue',
  ])

  const allPages = walk(join(ROOT, 'pages'), '.vue')

  it('every non-public page enforces auth + role middleware with valid allowedRoles', () => {
    const failures: string[] = []

    for (const file of allPages) {
      const rel = relative(ROOT, file)
      if (PUBLIC_OR_AUTH_PAGES.has(rel)) continue

      const src = readFileSync(file, 'utf8')
      const hasAuthMiddleware =
        /middleware:\s*\[[^\]]*['"]auth['"]/.test(src) || /middleware:\s*['"]auth['"]/.test(src)
      const hasRoleMiddleware = /middleware:\s*\[[^\]]*['"]role['"]/.test(src)
      const rolesMatch = src.match(/allowedRoles:\s*\[([^\]]+)\]/)

      if (!hasAuthMiddleware) failures.push(`${rel}: missing auth middleware`)
      if (rel !== 'pages/index.vue') {
        if (!hasRoleMiddleware) failures.push(`${rel}: missing role middleware`)
        if (!rolesMatch) {
          failures.push(`${rel}: missing allowedRoles array`)
        } else {
          const roles = [...rolesMatch[1].matchAll(/['"]([^'"]+)['"]/g)].map((m) => m[1])
          if (roles.length === 0) failures.push(`${rel}: empty allowedRoles`)
          for (const r of roles) {
            if (!VALID_ROLES.has(r)) failures.push(`${rel}: invalid role "${r}"`)
          }
        }
      }
    }

    expect(failures).toEqual([])
  })

  it('every protected server/api endpoint enforces requireRole (not bare serverSupabaseUser)', () => {
    const PUBLIC_OR_TOKEN_ROUTES = new Set([
      'server/api/public/feed.get.ts',
      'server/api/public/visitor-card.post.ts',
      'server/api/streaming/webhook.post.ts',
    ])

    const allRoutes = walk(join(ROOT, 'server/api'), '.ts')
    const failures: string[] = []

    for (const file of allRoutes) {
      const rel = relative(ROOT, file)
      const src = readFileSync(file, 'utf8')

      // Check for accidental literal redaction corruption
      if (src.includes('***')) {
        failures.push(`${rel}: contains literal "***" redaction artifact`)
      }

      if (PUBLIC_OR_TOKEN_ROUTES.has(rel)) continue

      if (!src.includes('requireRole(')) {
        failures.push(`${rel}: missing requireRole() RBAC guard (pending OAuth users could bypass!)`)
      }
    }

    expect(failures).toEqual([])
  })

  it('NavigationList.vue links point to real existing pages (zero dead routes)', () => {
    const navSrc = readFileSync(join(ROOT, 'components/NavigationList.vue'), 'utf8')
    const values = [...navSrc.matchAll(/value:\s*['"]([^'"]+)['"]/g)].map((m) => m[1])
    expect(values.length).toBeGreaterThanOrEqual(10)

    const existingRoutePaths = new Set(
      allPages.map((f) => {
        const rel = relative(join(ROOT, 'pages'), f).replace(/\.vue$/, '')
        return rel === 'index' ? '/' : `/${rel}`
      })
    )

    const broken: string[] = []
    for (const v of values) {
      if (v.startsWith('/view/')) {
        if (!existingRoutePaths.has('/view/[table]')) broken.push(v)
      } else if (!existingRoutePaths.has(v)) {
        broken.push(v)
      }
    }

    expect(broken).toEqual([])
  })

  it('uses unified useSupabaseClient() instead of deprecated useSupabaseAuthClient()', () => {
    const allVueAndTs = [
      ...walk(join(ROOT, 'pages'), '.vue'),
      ...walk(join(ROOT, 'components'), '.vue'),
      ...walk(join(ROOT, 'composables'), '.ts'),
    ]
    const offenders = allVueAndTs
      .filter((f) => readFileSync(f, 'utf8').includes('useSupabaseAuthClient'))
      .map((f) => relative(ROOT, f))
    expect(offenders).toEqual([])
  })
})
