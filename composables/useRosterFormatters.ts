export interface RosterSlotDef {
  slot: string
  label: string
  section: 'pulpit' | 'operations'
  displayOrder: number
  highlight?: boolean
  bulletinGroup?: 'bible_reading'
  langPrefix?: 'Ga' | 'Twi' | 'Eng'
  serviceTypes: Array<'sunday_worship' | 'wed_bible_class' | 'fri_prayer' | 'special_event'>
}

// Exact Osu COC "Order of Sunday Program Service" slots + Operations crew
export const ROSTER_SLOT_DEFS: RosterSlotDef[] = [
  // Sunday Pulpit Programme (matches Osu COC official bulletin verbatim)
  { slot: 'songs_leader', label: 'Songs Leader', section: 'pulpit', displayOrder: 1, serviceTypes: ['sunday_worship', 'wed_bible_class', 'fri_prayer', 'special_event'] },
  { slot: 'opening_prayer', label: 'Opening Prayer', section: 'pulpit', displayOrder: 2, serviceTypes: ['sunday_worship', 'wed_bible_class', 'fri_prayer', 'special_event'] },
  { slot: 'bible_reading_ga', label: 'Bible Reading (Ga)', section: 'pulpit', displayOrder: 3, bulletinGroup: 'bible_reading', langPrefix: 'Ga', serviceTypes: ['sunday_worship', 'special_event'] },
  { slot: 'bible_reading_twi', label: 'Bible Reading (Twi)', section: 'pulpit', displayOrder: 4, bulletinGroup: 'bible_reading', langPrefix: 'Twi', serviceTypes: ['sunday_worship', 'special_event'] },
  { slot: 'bible_reading_eng', label: 'Bible Reading (Eng)', section: 'pulpit', displayOrder: 5, bulletinGroup: 'bible_reading', langPrefix: 'Eng', serviceTypes: ['sunday_worship', 'special_event'] },
  { slot: 'sermon', label: 'Sermon', section: 'pulpit', displayOrder: 6, highlight: true, serviceTypes: ['sunday_worship', 'special_event'] },
  { slot: 'sermon_interpreter', label: 'Interpreter', section: 'pulpit', displayOrder: 7, serviceTypes: ['sunday_worship', 'special_event'] },
  { slot: 'intercessory_prayer', label: 'Intercessory Prayer', section: 'pulpit', displayOrder: 8, serviceTypes: ['sunday_worship', 'special_event'] },
  { slot: 'lords_supper_giving', label: "Lord's Supper/Giving", section: 'pulpit', displayOrder: 9, serviceTypes: ['sunday_worship', 'special_event'] },
  { slot: 'lords_supper_interpreter', label: 'Interpreter', section: 'pulpit', displayOrder: 10, serviceTypes: ['sunday_worship', 'special_event'] },
  // Midweek Pulpit Slots
  { slot: 'moderator', label: 'Moderator / Chairman', section: 'pulpit', displayOrder: 3, serviceTypes: ['wed_bible_class', 'fri_prayer'] },
  { slot: 'bible_class_teacher', label: 'Bible Class Resource Person', section: 'pulpit', displayOrder: 6, highlight: true, serviceTypes: ['wed_bible_class'] },
  { slot: 'prayer_leader', label: 'Prayer Session Leader', section: 'pulpit', displayOrder: 6, highlight: true, serviceTypes: ['fri_prayer'] },
  // Closing
  { slot: 'closing_prayer', label: 'Closing Prayer', section: 'pulpit', displayOrder: 11, serviceTypes: ['sunday_worship', 'wed_bible_class', 'fri_prayer', 'special_event'] },
  // Internal Operations & Media Booth Crew
  { slot: 'announcements', label: 'Announcements / Secretary', section: 'operations', displayOrder: 20, serviceTypes: ['sunday_worship', 'wed_bible_class', 'fri_prayer', 'special_event'] },
  { slot: 'usher_lead', label: 'Usher Lead', section: 'operations', displayOrder: 21, serviceTypes: ['sunday_worship', 'special_event'] },
  { slot: 'media_switcher', label: 'Video Switcher (GoStream 8)', section: 'operations', displayOrder: 22, serviceTypes: ['sunday_worship', 'wed_bible_class', 'fri_prayer', 'special_event'] },
  { slot: 'media_openlp', label: 'Projection / OpenLP Operator', section: 'operations', displayOrder: 23, serviceTypes: ['sunday_worship', 'wed_bible_class', 'fri_prayer', 'special_event'] },
  { slot: 'media_stream_tiktok', label: 'Livestream & TikTok Digital Usher', section: 'operations', displayOrder: 24, serviceTypes: ['sunday_worship', 'wed_bible_class', 'fri_prayer', 'special_event'] },
  { slot: 'media_sound', label: 'Sound Engineer', section: 'operations', displayOrder: 25, serviceTypes: ['sunday_worship', 'wed_bible_class', 'fri_prayer', 'special_event'] },
]

export const SERVICE_TYPE_META: Record<string, { label: string; titlePrefix: string; color: string }> = {
  sunday_worship: {
    label: 'Sunday Worship Service',
    titlePrefix: 'Order of Sunday Program Service',
    color: 'indigo',
  },
  wed_bible_class: {
    label: 'Wednesday Bible Class',
    titlePrefix: 'Wednesday Bible Class Service',
    color: 'teal',
  },
  fri_prayer: {
    label: 'Friday Prayer Fellowship',
    titlePrefix: 'Friday Prayer Fellowship',
    color: 'deep-purple',
  },
  special_event: {
    label: 'Special Service / Lectureship',
    titlePrefix: 'Order of Special Program Service',
    color: 'amber-darken-3',
  },
}

export function formatOrdinalDate(isoDate: string): string {
  if (!isoDate) return ''
  const [y, m, d] = isoDate.slice(0, 10).split('-').map(Number)
  if (!y || !m || !d) return isoDate
  const months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ]
  let suffix = 'th'
  if (d < 11 || d > 13) {
    if (d % 10 === 1) suffix = 'st'
    else if (d % 10 === 2) suffix = 'nd'
    else if (d % 10 === 3) suffix = 'rd'
  }
  return `${d}${suffix} ${months[m - 1]} ${y}`
}

export function defaultRosterTitle(serviceDate: string, serviceType: string): string {
  const prefix = SERVICE_TYPE_META[serviceType]?.titlePrefix || 'Order of Sunday Program Service'
  return `${prefix}, ${formatOrdinalDate(serviceDate)}.`
}

export function normalizeGhanaPhone(raw?: string | null): string {
  if (!raw) return ''
  const first = String(raw).split(/[/,;]/)[0].replace(/[^\d+]/g, '')
  if (!first) return ''
  if (first.startsWith('+')) return first.slice(1)
  if (first.startsWith('233')) return first
  if (first.startsWith('0') && first.length === 10) return `233${first.slice(1)}`
  if (first.length === 9) return `233${first}`
  return first
}

export function getSlotLabel(slot: string): string {
  if (slot === 'sermon_interpreter') return 'Interpreter (Sermon)'
  if (slot === 'lords_supper_interpreter') return "Interpreter (Lord's Supper/Giving)"
  return ROSTER_SLOT_DEFS.find((d) => d.slot === slot)?.label || slot
}

export function buildIndividualWhatsAppUrl(params: {
  assigneeName: string
  assigneePhone?: string | null
  roleSlot: string
  serviceDate: string
  serviceType: string
  sermonTitle?: string | null
}): string {
  const digits = normalizeGhanaPhone(params.assigneePhone)
  if (!digits) return ''
  const roleLabel = getSlotLabel(params.roleSlot)
  const datePretty = formatOrdinalDate(params.serviceDate)
  const serviceName = SERVICE_TYPE_META[params.serviceType]?.label || 'Sunday Service'
  const lines = [
    `Hello ${params.assigneeName}, greetings from Church of Christ, Osu!`,
    '',
    `Friendly reminder of your assignment for *${serviceName}* (${datePretty}):`,
    `• Role: *${roleLabel}*`,
  ]
  if (params.sermonTitle && (params.roleSlot === 'sermon' || params.roleSlot === 'sermon_interpreter')) {
    lines.push(`• Topic: ${params.sermonTitle}`)
  }
  lines.push('', 'Kindly reply to confirm or let Edification/Secretary know early if a swap is needed. God bless you!')
  return `https://wa.me/${digits}?text=${encodeURIComponent(lines.join('\n'))}`
}

// Mobile bullet-style WhatsApp Broadcast (matches Osu COC communication convention)
export function buildWhatsAppRosterBroadcast(
  roster: {
    title: string
    service_date: string
    service_type: string
    sermon_title?: string | null
    scripture_reading?: string | null
    lords_supper_team?: string | null
  },
  assignments: Array<{ role_slot: string; section: string; assignee_name: string }>
): string {
  const bySlot = new Map<string, string>()
  for (const a of assignments) {
    if (a.assignee_name?.trim()) {
      bySlot.set(a.role_slot, a.assignee_name.trim())
    }
  }

  const lines: string[] = [
    `*CHURCH OF CHRIST, OSU*`,
    `_${roster.title || defaultRosterTitle(roster.service_date, roster.service_type)}_`,
    '',
  ]

  if (roster.sermon_title) lines.push(`• *Sermon / Topic:* ${roster.sermon_title}`)
  if (roster.scripture_reading) lines.push(`• *Scripture:* ${roster.scripture_reading}`)
  if (roster.sermon_title || roster.scripture_reading) lines.push('')

  const pushIf = (label: string, slot: string) => {
    const name = bySlot.get(slot)
    if (name) lines.push(`• *${label}:* ${name}`)
  }

  if (roster.service_type === 'sunday_worship' || roster.service_type === 'special_event') {
    pushIf('Songs Leader', 'songs_leader')
    pushIf('Opening Prayer', 'opening_prayer')

    const ga = bySlot.get('bible_reading_ga')
    const twi = bySlot.get('bible_reading_twi')
    const eng = bySlot.get('bible_reading_eng')
    if (ga || twi || eng) {
      lines.push(`• *Bible Reading:*`)
      if (ga) lines.push(`   – Ga: ${ga}`)
      if (twi) lines.push(`   – Twi: ${twi}`)
      if (eng) lines.push(`   – Eng: ${eng}`)
    }

    pushIf('Sermon', 'sermon')
    pushIf('Interpreter (Sermon)', 'sermon_interpreter')
    pushIf('Intercessory Prayer', 'intercessory_prayer')
    pushIf("Lord's Supper / Giving", 'lords_supper_giving')
    pushIf("Interpreter (Lord's Supper)", 'lords_supper_interpreter')
    if (roster.lords_supper_team) {
      lines.push(`• *Lord's Supper Serving Team:* ${roster.lords_supper_team}`)
    }
    pushIf('Closing Prayer', 'closing_prayer')
  } else {
    pushIf('Songs Leader', 'songs_leader')
    pushIf('Opening Prayer', 'opening_prayer')
    pushIf('Moderator', 'moderator')
    pushIf('Resource Person', 'bible_class_teacher')
    pushIf('Prayer Leader', 'prayer_leader')
    pushIf('Closing Prayer', 'closing_prayer')
  }

  const opsSlots: Array<[string, string]> = [
    ['Announcements', 'announcements'],
    ['Usher Lead', 'usher_lead'],
    ['Video Switcher', 'media_switcher'],
    ['Projection / OpenLP', 'media_openlp'],
    ['Livestream / Digital Usher', 'media_stream_tiktok'],
    ['Sound', 'media_sound'],
  ]
  const activeOps = opsSlots.filter(([, s]) => bySlot.has(s))
  if (activeOps.length > 0) {
    lines.push('', '*Operations & Media Crew*')
    for (const [label, slot] of activeOps) {
      lines.push(`• *${label}:* ${bySlot.get(slot)}`)
    }
  }

  lines.push('', 'Church of Christ, Osu — www.osucoc.org')
  return lines.join('\n')
}
