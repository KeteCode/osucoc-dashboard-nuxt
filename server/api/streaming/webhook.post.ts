import crypto from 'node:crypto'
import type { H3Event } from 'h3'
import { getServiceRoleClient } from '~/server/utils/authGuard'
import { renderBroadcastTitle, updateActiveYoutubeBroadcastTitle } from '~/server/utils/youtube'

/**
 * Stream-Start Webhook Endpoint (Wave 5 — accepts GCP VM or Local Mini PC Daemon)
 * Verifies X-Webhook-Secret with constant-time compare, updates YouTube title if enabled,
 * logs to streaming_logs, and returns { reset_youtube: boolean }.
 */
export default defineEventHandler(async (event: H3Event) => {
  const expectedSecret = process.env.STREAM_WEBHOOK_SECRET
  const providedSecret = getHeader(event, 'x-webhook-secret') || ''

  if (!expectedSecret) {
    throw createError({
      statusCode: 500,
      statusMessage: 'STREAM_WEBHOOK_SECRET is not configured on the server.',
    })
  }

  const a = Buffer.from(expectedSecret)
  const b = Buffer.from(providedSecret)
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) {
    throw createError({ statusCode: 401, statusMessage: 'Invalid webhook secret.' })
  }

  const body = (await readBody(event).catch(() => ({}))) || {}
  const source = body.source === 'local_server' ? 'local_server' : body.source === 'manual' ? 'manual' : 'gcp_vm'
  const streamName = typeof body.stream_name === 'string' ? body.stream_name : 'live'
  const eventType = typeof body.event_type === 'string' ? body.event_type : 'ingest_started'

  const serviceClient = getServiceRoleClient(event)
  const { data: settings } = await serviceClient
    .from('streaming_settings')
    .select('*')
    .eq('id', 1)
    .single()

  const broadcastTitle = renderBroadcastTitle(
    settings?.title_template || 'Sunday Worship Service — {date} | Church of Christ, Osu'
  )

  let youtubeResult: { updated: boolean; broadcastId?: string; reason?: string } = {
    updated: false,
    reason: 'Auto-title disabled or YouTube not linked.',
  }

  if (settings?.auto_title_enabled && settings?.youtube_refresh_token) {
    try {
      youtubeResult = await updateActiveYoutubeBroadcastTitle(
        settings.youtube_refresh_token,
        broadcastTitle
      )
    } catch (err: any) {
      youtubeResult = { updated: false, reason: err?.message || 'YouTube API error' }
    }
  }

  const resetYoutube = Boolean(settings?.auto_reset_youtube_enabled)

  await serviceClient.from('streaming_logs').insert({
    source,
    event_type: eventType,
    stream_name: streamName,
    broadcast_title: broadcastTitle,
    youtube_reset_triggered: resetYoutube,
    status: youtubeResult.updated ? 'title_updated' : 'webhook_logged',
    details: {
      youtube: youtubeResult,
      raw_payload: body,
    },
  })

  return {
    ok: true,
    reset_youtube: resetYoutube,
    broadcast_title: broadcastTitle,
    youtube_updated: youtubeResult.updated,
    youtube_note: youtubeResult.reason || null,
  }
})
