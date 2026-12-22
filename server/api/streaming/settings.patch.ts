import type { H3Event } from 'h3'
import { requireRole } from '~/server/utils/authGuard'

export default defineEventHandler(async (event: H3Event) => {
  const { user, serviceClient } = await requireRole(event, ['super_admin', 'media_lead'])
  const body = await readBody(event)

  const updates: Record<string, any> = {
    updated_by: user.id,
    updated_at: new Date().toISOString(),
  }

  if (body?.auto_title_enabled !== undefined) updates.auto_title_enabled = Boolean(body.auto_title_enabled)
  if (body?.auto_reset_youtube_enabled !== undefined) updates.auto_reset_youtube_enabled = Boolean(body.auto_reset_youtube_enabled)
  if (typeof body?.title_template === 'string' && body.title_template.trim()) {
    updates.title_template = body.title_template.trim().slice(0, 180)
  }
  if (body?.primary_ingest_source === 'gcp_vm' || body?.primary_ingest_source === 'local_server') {
    updates.primary_ingest_source = body.primary_ingest_source
  }

  const { data, error } = await serviceClient
    .from('streaming_settings')
    .update(updates)
    .eq('id', 1)
    .select('id, auto_title_enabled, title_template, auto_reset_youtube_enabled, primary_ingest_source, youtube_channel_id, youtube_connected, updated_at')
    .single()

  if (error) {
    throw createError({ statusCode: 500, statusMessage: error.message })
  }

  return { status: 200, message: 'Streaming automation settings saved.', settings: data }
})
