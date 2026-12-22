import type { H3Event } from 'h3'
import { ALLOWED_APP_ROLES, requireRole } from '~/server/utils/authGuard'

export default defineEventHandler(async (event: H3Event) => {
  // Audit 5.4: Only active super_admin users may invite new accounts
  const { user, serviceClient } = await requireRole(event, ['super_admin'])

  const body = await readBody(event)
  const rawEmail = typeof body?.email === 'string' ? body.email.trim().toLowerCase() : ''
  const role = typeof body?.role === 'string' ? body.role.trim() : ''
  const fullName = typeof body?.fullName === 'string' ? body.fullName.trim() || null : null
  const zoneId = body?.zoneId ? Number(body.zoneId) : null
  const ministrySlug = typeof body?.ministrySlug === 'string' ? body.ministrySlug.trim() || null : null

  if (!rawEmail || !rawEmail.includes('@')) {
    throw createError({ statusCode: 400, statusMessage: 'A valid email address is required.' })
  }

  if (!ALLOWED_APP_ROLES.includes(role as any)) {
    throw createError({
      statusCode: 400,
      statusMessage: `Invalid role "${role}". Allowed roles: ${ALLOWED_APP_ROLES.join(', ')}.`,
    })
  }

  if (zoneId !== null && ![1, 2, 3, 4].includes(zoneId)) {
    throw createError({ statusCode: 400, statusMessage: 'Zone must be between 1 and 4.' })
  }

  // Record authoritative role in server-side pending_invites (never trust user_metadata)
  const { error: inviteRecordError } = await serviceClient
    .from('pending_invites')
    .upsert(
      {
        email: rawEmail,
        role,
        full_name: fullName,
        zone_id: zoneId,
        ministry_slug: ministrySlug,
        invited_by: user.id,
        invited_at: new Date().toISOString(),
        accepted_at: null,
      },
      { onConflict: 'email' }
    )

  if (inviteRecordError) {
    console.error('[invite] Failed to save pending_invites row:', inviteRecordError.message)
    throw createError({
      statusCode: 500,
      statusMessage: `Failed to record pending invite: ${inviteRecordError.message}`,
    })
  }

  // Use service-role admin client to send the invitation email
  const { data, error } = await serviceClient.auth.admin.inviteUserByEmail(rawEmail)

  if (error) {
    console.error('[invite] Supabase inviteUserByEmail error:', error.message)
    throw createError({
      statusCode: 500,
      statusMessage: `Failed to send invitation email: ${error.message}`,
    })
  }

  return {
    status: 200,
    message: `Invitation sent to ${rawEmail} with role "${role}".`,
    user: data.user,
  }
})
