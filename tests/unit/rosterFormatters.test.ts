import { describe, it, expect } from 'vitest'
import {
  ROSTER_SLOT_DEFS,
  SERVICE_TYPE_META,
  formatOrdinalDate,
  defaultRosterTitle,
  normalizeGhanaPhone,
  getSlotLabel,
  buildIndividualWhatsAppUrl,
  buildWhatsAppRosterBroadcast,
} from '~/composables/useRosterFormatters'

describe('Wave 2 — Roster Formatters & Official Sunday Bulletin Helpers', () => {
  describe('formatOrdinalDate', () => {
    it('formats ordinal suffixes accurately including 11th/12th/13th exceptions', () => {
      expect(formatOrdinalDate('2026-12-01')).toBe('1st December 2026')
      expect(formatOrdinalDate('2026-12-02')).toBe('2nd December 2026')
      expect(formatOrdinalDate('2026-12-03')).toBe('3rd December 2026')
      expect(formatOrdinalDate('2026-12-04')).toBe('4th December 2026')
      expect(formatOrdinalDate('2026-12-11')).toBe('11th December 2026')
      expect(formatOrdinalDate('2026-12-12')).toBe('12th December 2026')
      expect(formatOrdinalDate('2026-12-13')).toBe('13th December 2026')
      expect(formatOrdinalDate('2027-01-21')).toBe('21st January 2027')
      expect(formatOrdinalDate('2027-01-22')).toBe('22nd January 2027')
      expect(formatOrdinalDate('2027-01-23')).toBe('23rd January 2027')
      expect(formatOrdinalDate('2027-01-31')).toBe('31st January 2027')
    })

    it('handles full ISO timestamps and empty strings gracefully', () => {
      expect(formatOrdinalDate('2026-12-13T09:00:00.000Z')).toBe('13th December 2026')
      expect(formatOrdinalDate('')).toBe('')
    })
  })

  describe('defaultRosterTitle', () => {
    it('matches the exact Osu COC Order of Sunday Program Service title format', () => {
      expect(defaultRosterTitle('2026-12-13', 'sunday_worship')).toBe(
        'Order of Sunday Program Service, 13th December 2026.'
      )
      expect(defaultRosterTitle('2027-01-06', 'wed_bible_class')).toBe(
        'Wednesday Bible Class Service, 6th January 2027.'
      )
      expect(defaultRosterTitle('2027-01-08', 'fri_prayer')).toBe(
        'Friday Prayer Fellowship, 8th January 2027.'
      )
    })
  })

  describe('normalizeGhanaPhone', () => {
    it('normalizes Ghanaian local, international, spaced, and multi-number strings', () => {
      expect(normalizeGhanaPhone('024 464 2586')).toBe('233244642586')
      expect(normalizeGhanaPhone('+233 24 464 2586')).toBe('233244642586')
      expect(normalizeGhanaPhone('233244642586')).toBe('233244642586')
      expect(normalizeGhanaPhone('244642586')).toBe('233244642586')
      expect(normalizeGhanaPhone('0244642586 / 0509998888')).toBe('233244642586')
      expect(normalizeGhanaPhone('024-464-2586, 020-111-2222')).toBe('233244642586')
      expect(normalizeGhanaPhone(null)).toBe('')
      expect(normalizeGhanaPhone('')).toBe('')
    })
  })

  describe('ROSTER_SLOT_DEFS integrity', () => {
    it('includes all 11 Sunday pulpit slots + 6 operations slots with unique keys', () => {
      const sundaySlots = ROSTER_SLOT_DEFS.filter((s) => s.serviceTypes.includes('sunday_worship'))
      const keys = sundaySlots.map((s) => s.slot)
      expect(new Set(keys).size).toBe(keys.length)

      const requiredSundayPulpit = [
        'songs_leader',
        'opening_prayer',
        'bible_reading_ga',
        'bible_reading_twi',
        'bible_reading_eng',
        'sermon',
        'sermon_interpreter',
        'intercessory_prayer',
        'lords_supper_giving',
        'lords_supper_interpreter',
        'closing_prayer',
      ]
      for (const slot of requiredSundayPulpit) {
        expect(keys).toContain(slot)
      }
      expect(sundaySlots.find((s) => s.slot === 'sermon')?.highlight).toBe(true)
      expect(Object.keys(SERVICE_TYPE_META)).toHaveLength(4)
    })

    it('returns unambiguous labels for both Interpreter slots', () => {
      expect(getSlotLabel('sermon_interpreter')).toBe('Interpreter (Sermon)')
      expect(getSlotLabel('lords_supper_interpreter')).toBe("Interpreter (Lord's Supper/Giving)")
    })
  })

  describe('buildIndividualWhatsAppUrl', () => {
    it('builds wa.me link with sermon topic only for sermon/interpreter slots', () => {
      const sermonUrl = buildIndividualWhatsAppUrl({
        assigneeName: 'Bro. Kwesi Sekyere',
        assigneePhone: '0244642586',
        roleSlot: 'sermon',
        serviceDate: '2026-12-13',
        serviceType: 'sunday_worship',
        sermonTitle: 'Walking in Wisdom',
      })
      expect(sermonUrl.startsWith('https://wa.me/233244642586?text=')).toBe(true)
      const decoded = decodeURIComponent(sermonUrl.split('?text=')[1])
      expect(decoded).toContain('Bro. Kwesi Sekyere')
      expect(decoded).toContain('13th December 2026')
      expect(decoded).toContain('Walking in Wisdom')

      const prayerUrl = buildIndividualWhatsAppUrl({
        assigneeName: 'Bro. Osman Ali',
        assigneePhone: '0244642586',
        roleSlot: 'opening_prayer',
        serviceDate: '2026-12-13',
        serviceType: 'sunday_worship',
        sermonTitle: 'Walking in Wisdom',
      })
      expect(decodeURIComponent(prayerUrl.split('?text=')[1])).not.toContain('Walking in Wisdom')
    })

    it('returns empty string when assignee phone is missing', () => {
      expect(
        buildIndividualWhatsAppUrl({
          assigneeName: 'Guest',
          assigneePhone: '',
          roleSlot: 'sermon',
          serviceDate: '2026-12-13',
          serviceType: 'sunday_worship',
        })
      ).toBe('')
    })
  })

  describe('buildWhatsAppRosterBroadcast', () => {
    it('formats mobile bullet-style Sunday broadcast with nested Ga/Twi/Eng Bible Reading & Media crew', () => {
      const text = buildWhatsAppRosterBroadcast(
        {
          title: 'Order of Sunday Program Service, 13th December 2026.',
          service_date: '2026-12-13',
          service_type: 'sunday_worship',
          sermon_title: 'Steadfast in Faith',
          scripture_reading: 'Colossians 3:16',
          lords_supper_team: 'Team A',
        },
        [
          { role_slot: 'songs_leader', section: 'pulpit', assignee_name: 'Bro. Peter Arthur' },
          { role_slot: 'opening_prayer', section: 'pulpit', assignee_name: 'Bro. Osman Ali' },
          { role_slot: 'bible_reading_ga', section: 'pulpit', assignee_name: 'Bro. Peter Lokko' },
          { role_slot: 'bible_reading_twi', section: 'pulpit', assignee_name: 'Bro. Eric Darko' },
          { role_slot: 'bible_reading_eng', section: 'pulpit', assignee_name: 'Bro. Theodore Essuman' },
          { role_slot: 'sermon', section: 'pulpit', assignee_name: 'Bro. Kwesi Sekyere' },
          { role_slot: 'sermon_interpreter', section: 'pulpit', assignee_name: 'Bro. Osei Owusu' },
          { role_slot: 'closing_prayer', section: 'pulpit', assignee_name: 'Bro. Henry Nana Essien' },
          { role_slot: 'media_switcher', section: 'operations', assignee_name: 'Bro. Nathan' },
        ]
      )
      expect(text).toContain('*CHURCH OF CHRIST, OSU*')
      expect(text).toContain('• *Songs Leader:* Bro. Peter Arthur')
      expect(text).toContain('– Ga: Bro. Peter Lokko')
      expect(text).toContain('– Twi: Bro. Eric Darko')
      expect(text).toContain('– Eng: Bro. Theodore Essuman')
      expect(text).toContain("• *Lord's Supper Serving Team:* Team A")
      expect(text).toContain('*Operations & Media Crew*')
      expect(text).toContain('• *Video Switcher:* Bro. Nathan')
    })

    it('formats Wednesday Bible Class broadcast cleanly', () => {
      const text = buildWhatsAppRosterBroadcast(
        {
          title: 'Wednesday Bible Class Service, 6th January 2027.',
          service_date: '2027-01-06',
          service_type: 'wed_bible_class',
        },
        [
          { role_slot: 'moderator', section: 'pulpit', assignee_name: 'Bro. Samuel' },
          { role_slot: 'bible_class_teacher', section: 'pulpit', assignee_name: 'Elder Mensah' },
        ]
      )
      expect(text).toContain('• *Moderator:* Bro. Samuel')
      expect(text).toContain('• *Resource Person:* Elder Mensah')
    })
  })
})
