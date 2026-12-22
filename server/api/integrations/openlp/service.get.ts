import crypto from 'node:crypto'
import type { H3Event } from 'h3'
import { getServiceRoleClient, requireRole } from '~/server/utils/authGuard'
import { formatOrdinalDate } from '~/composables/useRosterFormatters'

function timingSafeMatch(expected: string, supplied: string): boolean {
  const a = Buffer.from(expected)
  const b = Buffer.from(supplied)
  return a.length === b.length && crypto.timingSafeEqual(a, b)
}

/**
 * OpenLP Studio Pull Endpoint (Cloud -> Booth LAN Pull Pattern — Spec PM-3)
 *
 * Auth: accepts EITHER:
 *  - Header `X-Integration-Token` or query `?token=` matching `OPENLP_INTEGRATION_TOKEN`
 *  - OR an authenticated ACTIVE Admin Portal user session (enforced via requireRole)
 *
 * Query params:
 *  - `date=YYYY-MM-DD` (optional; defaults to next upcoming/today published sunday_worship)
 *  - `service_type=sunday_worship|wed_bible_class|fri_prayer|special_event` (optional)
 *
 * Returns an OpenLP Studio compatible JSON service payload ready for `/api/service/add`.
 */
export default defineEventHandler(async (event: H3Event) => {
  const query = getQuery(event)
  const expectedToken = process.env.OPENLP_INTEGRATION_TOKEN || ''
  const suppliedToken =
    getHeader(event, 'x-integration-token') ||
    (typeof query.token === 'string' ? query.token : '')

  const tokenOk = Boolean(expectedToken && suppliedToken && timingSafeMatch(expectedToken, suppliedToken))
  if (!tokenOk) {
    await requireRole(event, [
      'super_admin',
      'secretary',
      'usher',
      'visitation_lead',
      'media_lead',
      'ministry_leader',
    ])
  }

  const serviceClient = getServiceRoleClient(event)
  const requestedDate = typeof query.date === 'string' ? query.date.slice(0, 10) : null
  const requestedType = typeof query.service_type === 'string' ? query.service_type : 'sunday_worship'

  let rosterQuery = serviceClient
    .from('service_rosters')
    .select('*')
    .eq('service_type', requestedType)

  if (requestedDate) {
    rosterQuery = rosterQuery.eq('service_date', requestedDate)
  } else {
    const today = new Date().toISOString().slice(0, 10)
    rosterQuery = rosterQuery
      .eq('status', 'published')
      .gte('service_date', today)
      .order('service_date', { ascending: true })
      .limit(1)
  }

  const { data: rosters, error: rosterErr } = await rosterQuery
  if (rosterErr) {
    throw createError({ statusCode: 500, statusMessage: `Failed to fetch roster: ${rosterErr.message}` })
  }

  const roster = rosters?.[0]
  if (!roster) {
    throw createError({ statusCode: 404, statusMessage: 'No matching service roster found.' })
  }

  const { data: assignments, error: assignErr } = await serviceClient
    .from('roster_assignments')
    .select('*')
    .eq('roster_id', roster.id)
    .order('display_order', { ascending: true })

  if (assignErr) {
    throw createError({ statusCode: 500, statusMessage: `Failed to load assignments: ${assignErr.message}` })
  }

  const bySlot = new Map<string, string>()
  for (const a of assignments || []) {
    if (a.assignee_name?.trim()) bySlot.set(a.role_slot, a.assignee_name.trim())
  }

  const datePretty = formatOrdinalDate(roster.service_date)
  const serviceItems: Array<{
    type: 'custom' | 'song'
    title: string
    slides: Array<{ tag: string; text: string }>
    metadata?: Record<string, any>
  }> = []

  // 1. Welcome / Service Title Slide
  serviceItems.push({
    type: 'custom',
    title: `Welcome — ${datePretty}`,
    slides: [
      {
        tag: 'Welcome',
        text: `Church of Christ, Osu\n${roster.title}${roster.theme ? `\n\n${roster.theme}` : ''}`,
      },
    ],
  })

  // 2. Order of Service Summary Slide
  const summaryLines: string[] = []
  if (bySlot.has('songs_leader')) summaryLines.push(`Songs Leader: ${bySlot.get('songs_leader')}`)
  if (bySlot.has('opening_prayer')) summaryLines.push(`Opening Prayer: ${bySlot.get('opening_prayer')}`)
  const readings = [
    bySlot.get('bible_reading_ga') ? `Ga: ${bySlot.get('bible_reading_ga')}` : null,
    bySlot.get('bible_reading_twi') ? `Twi: ${bySlot.get('bible_reading_twi')}` : null,
    bySlot.get('bible_reading_eng') ? `Eng: ${bySlot.get('bible_reading_eng')}` : null,
  ].filter(Boolean)
  if (readings.length) summaryLines.push(`Bible Reading: ${readings.join(' · ')}`)
  if (bySlot.has('sermon')) {
    summaryLines.push(
      `Sermon: ${bySlot.get('sermon')}${bySlot.has('sermon_interpreter') ? ` (Interp: ${bySlot.get('sermon_interpreter')})` : ''}`
    )
  }
  if (bySlot.has('intercessory_prayer')) summaryLines.push(`Intercessory Prayer: ${bySlot.get('intercessory_prayer')}`)
  if (bySlot.has('lords_supper_giving')) {
    summaryLines.push(
      `Lord's Supper/Giving: ${bySlot.get('lords_supper_giving')}${bySlot.has('lords_supper_interpreter') ? ` (Interp: ${bySlot.get('lords_supper_interpreter')})` : ''}`
    )
  }
  if (bySlot.has('closing_prayer')) summaryLines.push(`Closing Prayer: ${bySlot.get('closing_prayer')}`)

  if (summaryLines.length) {
    serviceItems.push({
      type: 'custom',
      title: `Order of Service (${datePretty})`,
      slides: [{ tag: 'Order', text: summaryLines.join('\n') }],
    })
  }

  // 3. Planned Songs (for quick OpenLP Studio library lookup)
  const songs = Array.isArray(roster.songs_list) ? roster.songs_list : []
  for (const song of songs) {
    if (!song?.title) continue
    serviceItems.push({
      type: 'song',
      title: song.number ? `${song.number} — ${song.title}` : song.title,
      slides: [{ tag: 'Song', text: `${song.title}${song.notes ? `\n${song.notes}` : ''}` }],
      metadata: { number: song.number || null, notes: song.notes || null },
    })
  }

  // 4. Bible Reading Slide
  if (readings.length || roster.scripture_reading) {
    serviceItems.push({
      type: 'custom',
      title: `Bible Reading${roster.scripture_reading ? ` — ${roster.scripture_reading}` : ''}`,
      slides: [
        {
          tag: 'Scripture',
          text: [roster.scripture_reading || 'Scripture Reading', '', ...readings].join('\n'),
        },
      ],
    })
  }

  // 5. Sermon Slide
  if (roster.sermon_title || bySlot.has('sermon')) {
    serviceItems.push({
      type: 'custom',
      title: `Sermon — ${roster.sermon_title || bySlot.get('sermon')}`,
      slides: [
        {
          tag: 'Sermon',
          text: [
            roster.sermon_title || 'Sermon',
            bySlot.get('sermon') ? `\nSpeaker: ${bySlot.get('sermon')}` : '',
            bySlot.get('sermon_interpreter') ? `Interpreter: ${bySlot.get('sermon_interpreter')}` : '',
          ]
            .filter(Boolean)
            .join('\n'),
        },
      ],
    })
  }

  // 6. Lord's Supper & Giving Slide
  if (bySlot.has('lords_supper_giving')) {
    serviceItems.push({
      type: 'custom',
      title: "Lord's Supper & Giving",
      slides: [
        {
          tag: 'Communion',
          text: [
            "Lord's Supper & Giving",
            bySlot.get('lords_supper_giving') || '',
            bySlot.get('lords_supper_interpreter') ? `Interpreter: ${bySlot.get('lords_supper_interpreter')}` : '',
          ]
            .filter(Boolean)
            .join('\n'),
        },
      ],
    })
  }

  return {
    schema: 'openlp-studio.service.v1',
    generated_at: new Date().toISOString(),
    service_name: roster.title,
    service_date: roster.service_date,
    service_type: roster.service_type,
    status: roster.status,
    service_items: serviceItems,
  }
})
