import type { H3Event } from 'h3'
import { requireRole } from '~/server/utils/authGuard'

/**
 * Secretary's Desk -> Compass-Wiki Bridge (Wave 4, Spec PM-3)
 *
 * Compiles an announcement into clean Markdown and POSTs multipart/form-data to
 * `${COMPASS_WIKI_URL}/api/v1/upload` (matching ChurchAssistant/app/routers/upload.py).
 * If COMPASS_WIKI_URL is unconfigured or offline, sets wiki_sync_status='pending_sync'
 * and returns the ready-to-download Markdown bundle cleanly.
 */
export default defineEventHandler(async (event: H3Event) => {
  const { user, profile, serviceClient } = await requireRole(event, ['super_admin', 'secretary'])

  const body = await readBody(event)
  const announcementId = typeof body?.announcementId === 'string' ? body.announcementId : ''
  if (!announcementId) {
    throw createError({ statusCode: 400, statusMessage: 'announcementId is required.' })
  }

  const { data: ann, error: fetchErr } = await serviceClient
    .from('announcements')
    .select('*')
    .eq('id', announcementId)
    .single()

  if (fetchErr || !ann) {
    throw createError({ statusCode: 404, statusMessage: 'Announcement not found.' })
  }

  const mdLines = [
    `# ${ann.title}`,
    '',
    `- **Date:** ${ann.publish_from}`,
    `- **Category:** ${ann.category}`,
    ann.resource_person ? `- **Resource Person:** ${ann.resource_person}` : null,
    `- **Status:** ${ann.status}`,
    `- **Source:** Osu COC Admin Portal (Secretary's Desk)`,
    '',
    '## Announcement Details',
    '',
    ann.body,
    '',
  ].filter((l) => l !== null)

  const markdown = mdLines.join('\n')
  const safeSlug = ann.title.toLowerCase().replace(/[^a-z0-9]+/g, '-').slice(0, 48)
  const filename = `announcement-${ann.publish_from}-${safeSlug}.md`
  const wikiBase = (process.env.COMPASS_WIKI_URL || '').replace(/\/$/, '')

  if (!wikiBase) {
    await serviceClient
      .from('announcements')
      .update({
        wiki_sync_status: 'pending_sync',
        wiki_sync_error: 'COMPASS_WIKI_URL not configured — downloaded Markdown ready for manual upload.',
        updated_at: new Date().toISOString(),
      })
      .eq('id', ann.id)

    return {
      synced: false,
      status: 'pending_sync',
      filename,
      markdown,
      message: 'Compass-Wiki URL is not configured yet. Marked as pending_sync and prepared Markdown export.',
    }
  }

  try {
    const formData = new FormData()
    formData.append('file', new Blob([markdown], { type: 'text/markdown' }), filename)
    formData.append('category', 'announcement')
    formData.append('approximate_date', String(ann.publish_from || new Date().toISOString().slice(0, 10)))
    formData.append('scanned_by', profile.full_name || profile.email || user.email || 'secretary')

    const headers: Record<string, string> = {}
    if (process.env.COMPASS_WIKI_TOKEN) {
      headers['Authorization'] = `Bearer ${process.env.COMPASS_WIKI_TOKEN}`
    }

    const res = await fetch(`${wikiBase}/api/v1/upload`, {
      method: 'POST',
      headers,
      body: formData,
    })

    const resJson: any = await res.json().catch(() => ({}))

    if (!res.ok && res.status !== 409) {
      throw new Error(resJson?.message || resJson?.detail || `HTTP ${res.status}`)
    }

    const docId = resJson?.id || resJson?.existing_id || null
    await serviceClient
      .from('announcements')
      .update({
        wiki_sync_status: 'synced',
        wiki_doc_id: docId,
        wiki_sync_error: null,
        updated_at: new Date().toISOString(),
      })
      .eq('id', ann.id)

    return {
      synced: true,
      status: 'synced',
      wiki_doc_id: docId,
      message: docId
        ? `Archived in Compass-Wiki as ${docId}.`
        : 'Archived in Compass-Wiki successfully.',
    }
  } catch (err: any) {
    const errMsg = err?.message || 'Compass-Wiki unreachable'
    await serviceClient
      .from('announcements')
      .update({
        wiki_sync_status: 'pending_sync',
        wiki_sync_error: errMsg,
        updated_at: new Date().toISOString(),
      })
      .eq('id', ann.id)

    return {
      synced: false,
      status: 'pending_sync',
      filename,
      markdown,
      message: `Compass-Wiki unreachable (${errMsg}). Saved as pending_sync with Markdown download fallback.`,
    }
  }
})
