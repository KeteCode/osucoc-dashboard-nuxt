import { describe, it, expect, beforeEach, afterEach } from 'vitest'
import { formatAccraDate, renderBroadcastTitle } from '~/server/utils/youtube'
import {
  normalizePhoneForGhanaSms,
  getSmsProviderStatus,
  sendSmsViaProvider,
} from '~/server/utils/notifier'

describe('Wave 2 & Wave 5 — YouTube Title Formatting & Notification Adapter', () => {
  describe('YouTube Africa/Accra title formatting', () => {
    it('formats Africa/Accra date with proper ordinal suffix', () => {
      expect(formatAccraDate(new Date('2026-12-20T10:15:00Z'))).toBe('20th December 2026')
      expect(formatAccraDate(new Date('2027-01-03T09:00:00Z'))).toBe('3rd January 2027')
      expect(formatAccraDate(new Date('2027-02-21T09:00:00Z'))).toBe('21st February 2027')
      expect(formatAccraDate(new Date('2027-03-12T09:00:00Z'))).toBe('12th March 2027')
    })

    it('interpolates {date} and {day} tokens', () => {
      const dt = new Date('2027-01-03T10:15:00Z') // Sunday
      expect(
        renderBroadcastTitle('{day} Worship Service — {date} | Church of Christ, Osu', dt)
      ).toBe('Sunday Worship Service — 3rd January 2027 | Church of Christ, Osu')
    })

    it('falls back to default template when empty string supplied', () => {
      const dt = new Date('2027-01-03T10:15:00Z')
      expect(renderBroadcastTitle('', dt)).toBe(
        'Sunday Worship Service — 3rd January 2027 | Church of Christ, Osu'
      )
    })
  })

  describe('Ghana SMS Notifier Adapter', () => {
    const prevArkesel = process.env.ARKESEL_API_KEY
    const prevHubtelId = process.env.HUBTEL_CLIENT_ID
    const prevHubtelSecret = process.env.HUBTEL_CLIENT_SECRET

    beforeEach(() => {
      delete process.env.ARKESEL_API_KEY
      delete process.env.HUBTEL_CLIENT_ID
      delete process.env.HUBTEL_CLIENT_SECRET
    })

    afterEach(() => {
      if (prevArkesel) process.env.ARKESEL_API_KEY = prevArkesel
      if (prevHubtelId) process.env.HUBTEL_CLIENT_ID = prevHubtelId
      if (prevHubtelSecret) process.env.HUBTEL_CLIENT_SECRET = prevHubtelSecret
    })

    it('normalizes Ghana numbers for SMS gateways', () => {
      expect(normalizePhoneForGhanaSms('0244642586')).toBe('233244642586')
      expect(normalizePhoneForGhanaSms('+233244642586')).toBe('233244642586')
      expect(normalizePhoneForGhanaSms('')).toBe('')
    })

    it('reports unconfigured gracefully when no provider env vars are set', async () => {
      expect(getSmsProviderStatus()).toEqual({ configured: false, provider: 'unconfigured' })
      const res = await sendSmsViaProvider({
        recipientPhone: '0244642586',
        message: 'Test reminder',
      })
      expect(res.ok).toBe(false)
      expect(res.provider).toBe('unconfigured')
      expect(res.costEstimateGhs).toBe(0)
    })

    it('rejects empty phone numbers before making any external call', async () => {
      const res = await sendSmsViaProvider({ recipientPhone: '', message: 'Hi' })
      expect(res.ok).toBe(false)
      expect(res.error).toContain('phone')
    })
  })
})
