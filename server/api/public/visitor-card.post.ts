import type { H3Event } from 'h3'
import { getServiceRoleClient } from '~/server/utils/authGuard'

// Lightweight in-memory IP rate limit (serverless best-effort)
const rateMap = new Map<string, { count: number; resetAt: number }>()

export default defineEventHandler(async (event: H3Event) => {
  setResponseHeaders(event, {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type',
  })

  if (getMethod(event) === 'OPTIONS') {
    return ''
  }

  const ip =
    getHeader(event, 'x-forwarded-for')?.split(',')[0]?.trim() ||
    event.node.req.socket?.remoteAddress ||
    'unknown'
  const now = Date.now()
  const entry = rateMap.get(ip)
  if (entry && entry.resetAt > now) {
    if (entry.count >= 5) {
      throw createError({ statusCode: 429, statusMessage: 'Too many submissions. Please try again shortly.' })
    }
    entry.count += 1
  } else {
    rateMap.set(ip, { count: 1, resetAt: now + 15 * 60 * 1000 })
  }

  const body = await readBody(event)

  // Honeypot field for bots
  if (body?.website_hp) {
    return { ok: true, message: 'Thank you for reaching out to Church of Christ, Osu!' }
  }

  const fullName = typeof body?.full_name === 'string' ? body.full_name.trim() : ''
  const phone = typeof body?.phone_number === 'string' ? body.phone_number.trim() : ''
  const email = typeof body?.email === 'string' ? body.email.trim() : ''
  const comingFrom = typeof body?.coming_from === 'string' ? body.coming_from.trim() : ''
  const prayerRequest = typeof body?.prayer_request === 'string' ? body.prayer_request.trim() : ''
  const wantsVisit = Boolean(body?.wants_visit)
  const source = body?.source === 'tiktok_live' ? 'tiktok_live' : 'website'

  if (!fullName || fullName.length < 2) {
    throw createError({ statusCode: 400, statusMessage: 'Please enter your full name.' })
  }

  if (!phone && !email) {
    throw createError({ statusCode: 400, statusMessage: 'Please provide a phone number or email address.' })
  }

  const serviceClient = getServiceRoleClient(event)
  const { error } = await serviceClient.from('church_visitors').insert({
    full_name: fullName.slice(0, 120),
    phone_number: phone ? phone.slice(0, 40) : null,
    email: email ? email.slice(0, 120) : null,
    coming_from: comingFrom ? comingFrom.slice(0, 160) : null,
    prayer_request: prayerRequest ? prayerRequest.slice(0, 1000) : null,
    wants_visit: wantsVisit,
    source,
    visit_date: new Date().toISOString().slice(0, 10),
    followup_status: 'new',
  })

  if (error) {
    console.error('[public visitor-card] Insert error:', error.message)
    throw createError({ statusCode: 500, statusMessage: 'Unable to submit your card right now. Please try again.' })
  }

  return {
    ok: true,
    message: 'Thank you! Our Benevolence & Welcome team at Church of Christ, Osu has received your note.',
  }
})
