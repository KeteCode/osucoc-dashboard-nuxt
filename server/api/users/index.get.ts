import type { H3Event } from 'h3'
import { requireRole } from '~/server/utils/authGuard'

export default defineEventHandler(async (event: H3Event) => {
  const { serviceClient } = await requireRole(event, ['super_admin', 'secretary'])

  const [profilesRes, zonesRes, invitesRes] = await Promise.all([
    serviceClient
      .from('profiles')
      .select('id, email, full_name, avatar_url, role, is_active, zone_id, ministry_slug, created_at, updated_at')
      .order('is_active', { ascending: true })
      .order('full_name', { ascending: true }),
    serviceClient
      .from('zones')
      .select('id, name, areas')
      .order('id', { ascending: true }),
    serviceClient
      .from('pending_invites')
      .select('email, role, full_name, zone_id, ministry_slug, invited_at, accepted_at')
      .is('accepted_at', null)
      .order('invited_at', { ascending: false }),
  ])

  if (profilesRes.error) {
    throw createError({
      statusCode: 500,
      statusMessage: `Failed to load users: ${profilesRes.error.message}`,
    })
  }

  return {
    users: profilesRes.data || [],
    zones: zonesRes.data || [],
    pendingInvites: invitesRes.data || [],
  }
})
