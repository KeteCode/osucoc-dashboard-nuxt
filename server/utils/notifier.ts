/**
 * Notification Adapter for Osu COC Admin Portal (Wave 2 -> R6 SMS ready)
 *
 * Tier 1 (Live now, GHS 0): WhatsApp Broadcast Copy Cards + wa.me/233... direct links
 * Tier 2 (Plug-in ready for R6 budget): Ghana SMS via Arkesel or Hubtel
 */

export interface SmsDispatchRequest {
  recipientPhone: string
  recipientName?: string
  message: string
  senderId?: string
}

export interface SmsDispatchResult {
  ok: boolean
  provider: 'arkesel' | 'hubtel' | 'unconfigured'
  providerRef?: string
  costEstimateGhs: number
  error?: string
}

export function normalizePhoneForGhanaSms(raw?: string | null): string {
  if (!raw) return ''
  const first = String(raw).split(/[/,;]/)[0].replace(/[^\d+]/g, '')
  if (!first) return ''
  if (first.startsWith('+')) return first.slice(1)
  if (first.startsWith('233')) return first
  if (first.startsWith('0') && first.length === 10) return `233${first.slice(1)}`
  if (first.length === 9) return `233${first}`
  return first
}

export function getSmsProviderStatus() {
  const hasArkesel = Boolean(process.env.ARKESEL_API_KEY)
  const hasHubtel = Boolean(process.env.HUBTEL_CLIENT_ID && process.env.HUBTEL_CLIENT_SECRET)
  return {
    configured: hasArkesel || hasHubtel,
    provider: hasArkesel ? 'arkesel' : hasHubtel ? 'hubtel' : 'unconfigured',
  }
}

export async function sendSmsViaProvider(req: SmsDispatchRequest): Promise<SmsDispatchResult> {
  const recipient = normalizePhoneForGhanaSms(req.recipientPhone)
  if (!recipient) {
    return { ok: false, provider: 'unconfigured', costEstimateGhs: 0, error: 'Missing valid phone number.' }
  }

  const sender = req.senderId || process.env.SMS_SENDER_ID || 'OsuCOC'

  if (process.env.ARKESEL_API_KEY) {
    try {
      const res: any = await $fetch('https://sms.arkesel.com/api/v2/sms/send', {
        method: 'POST',
        headers: {
          'api-key': process.env.ARKESEL_API_KEY,
          'Content-Type': 'application/json',
        },
        body: {
          sender,
          message: req.message,
          recipients: [recipient],
        },
      })
      return {
        ok: res?.status === 'success',
        provider: 'arkesel',
        providerRef: res?.data?.[0]?.id || undefined,
        costEstimateGhs: 0.035,
        error: res?.status === 'success' ? undefined : res?.message || 'Arkesel SMS failed.',
      }
    } catch (err: any) {
      return {
        ok: false,
        provider: 'arkesel',
        costEstimateGhs: 0,
        error: err?.message || 'Arkesel request failed.',
      }
    }
  }

  return {
    ok: false,
    provider: 'unconfigured',
    costEstimateGhs: 0,
    error: 'No Ghana SMS provider key configured yet. Use WhatsApp Copy Cards or wa.me direct links.',
  }
}
