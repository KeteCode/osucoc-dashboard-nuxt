import type { H3Event } from 'h3'
import { getServiceRoleClient } from '~/server/utils/authGuard'

/**
 * Public Read-Only Feed for https://www.osucoc.org (Spec PM-9)
 * Zero PII: exposes only published public announcements, upcoming public events,
 * and this Sunday's published pulpit programme (display names only, no phone numbers).
 */
export default defineEventHandler(async (event: H3Event) => {
  setResponseHeaders(event, {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, OPTIONS',
    'Cache-Control': 'public, max-age=60, s-maxage=60, stale-while-revalidate=120',
    'CDN-Cache-Control': 'public, s-maxage=60, stale-while-revalidate=120',
  })

  if (getMethod(event) === 'OPTIONS') {
    return ''
  }

  const serviceClient = getServiceRoleClient(event)
  const today = new Date().toISOString().slice(0, 10)

  const [annRes, rosterRes, eventsRes] = await Promise.all([
    serviceClient
      .from('announcements')
      .select('id, title, body, category, resource_person, publish_from, publish_until')
      .eq('status', 'published')
      .eq('show_on_website', true)
      .lte('publish_from', today)
      .or(`publish_until.is.null,publish_until.gte.${today}`)
      .order('publish_from', { ascending: false })
      .limit(12),

    serviceClient
      .from('service_rosters')
      .select('id, service_date, service_type, title, theme, sermon_title, scripture_reading')
      .eq('status', 'published')
      .eq('service_type', 'sunday_worship')
      .gte('service_date', today)
      .order('service_date', { ascending: true })
      .limit(1),

    serviceClient
      .from('church_events')
      .select('id, title, ministry_slug, start_date, end_date, start_time, location, description')
      .eq('is_public', true)
      .in('status', ['confirmed', 'tentative'])
      .gte('start_date', today)
      .order('start_date', { ascending: true })
      .limit(10),
  ])

  let thisWeekRoster: any = null
  const upcomingRoster = rosterRes.data?.[0] || null
  if (upcomingRoster) {
    const { data: pulpitSlots } = await serviceClient
      .from('roster_assignments')
      .select('role_slot, display_order, assignee_name')
      .eq('roster_id', upcomingRoster.id)
      .eq('section', 'pulpit')
      .order('display_order', { ascending: true })

    thisWeekRoster = {
      ...upcomingRoster,
      assignments: (pulpitSlots || []).map((s) => ({
        role_slot: s.role_slot,
        assignee_name: s.assignee_name,
      })),
    }
  }

  return {
    generated_at: new Date().toISOString(),
    announcements: annRes.data || [],
    thisWeekRoster,
    upcomingEvents: eventsRes.data || [],
  }
})
