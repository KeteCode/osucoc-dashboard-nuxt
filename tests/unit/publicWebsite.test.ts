import { describe, it, expect } from 'vitest'
import { existsSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const WEBSITE_INDEX = resolve(process.cwd(), '../osucoc_website/index.html')

describe('Wave 6 — www.osucoc.org Public Portal Integration Contract', () => {
  it.skipIf(!existsSync(WEBSITE_INDEX))('wires live feed + visitor card safely without XSS or redacted phone links', () => {
    const html = readFileSync(WEBSITE_INDEX, 'utf8')

    // Live feed + visitor card endpoints
    expect(html).toContain("var PORTAL_API = 'https://admin.osucoc.org/api/public'")
    expect(html).toContain("fetch(PORTAL_API + '/feed')")
    expect(html).toContain("fetch(PORTAL_API + '/visitor-card'")

    // Hidden by default so homepage stays clean when empty/offline
    expect(html).toContain('.portal-updates {\n  background: var(--white);\n  display: none;\n}')
    expect(html).toContain('id="updates"')
    expect(html).toContain('id="visitorCardForm"')

    // Honeypot bot guard + HTML escaping for feed fields
    expect(html).toContain('name="website_hp"')
    expect(html).toContain('function esc(str)')

    // Ensure no redacted placeholder stars broke phone tel: links
    expect(html).not.toContain('tel:+233****')
    expect(html).toContain('https://admin.osucoc.org')
  })
})
