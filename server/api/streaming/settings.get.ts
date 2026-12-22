import type { H3Event } from 'h3'
import { requireRole } from '~/server/utils/authGuard'

export default defineEventHandler(async (event: H3Event) => {
  const { serviceClient } = await requireRole(event, ['super_admin', 'media_lead'])

  const [settingsRes, logsRes] = await Promise.all([
    serviceClient
      .from('streaming_settings')
      .select('id, auto_title_enabled, title_template, auto_reset_youtube_enabled, primary_ingest_source, youtube_channel_id, youtube_connected, updated_at')
      .eq('id', 1)
      .single(),
    serviceClient
      .from('streaming_logs')
      .select('*')
      .order('created_at', { ascending: false })
      .limit(50),
  ])

  if (settingsRes.error) {
    throw createError({ statusCode: 500, statusMessage: settingsRes.error.message })
  }

  return {
    settings: settingsRes.data,
    logs: logsRes.data || [],
    oauthConfigured: Boolean(process.env.GOOGLE_OAUTH_CLIENT_ID && process.env.GOOGLE_OAUTH_CLIENT_SECRET),
    webhookConfigured: Boolean(process.env.STREAM_WEBHOOK_SECRET),
  }
})
