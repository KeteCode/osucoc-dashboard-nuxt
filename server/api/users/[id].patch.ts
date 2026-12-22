import type { H3Event } from 'h3'
import { ALLOWED_APP_ROLES, requireRole } from '~/server/utils/authGuard'

export default defineEventHandler(async (event: H3Event) => {
  const { user, serviceClient } = await requireRole(event, ['super_admin'])

  const targetId = getRouterParam(event, 'id')
  if (!targetId) {
    throw createError({ statusCode: 400, statusMessage: 'Missing user ID.' })
  }

  const body = await readBody(event)
  const updates: Record<string, any> = {
    updated_at: new Date().toISOString(),
  }

  if (body?.role !== undefined) {
    const allowedWithPending = [...ALLOWED_APP_ROLES, 'pending']
    if (!allowedWithPending.includes(body.role)) {
      throw createError({ statusCode: 400, statusMessage: `Invalid role "${body.role}".` })
    }
    if (targetId === user.id && body.role !== 'super_admin') {
      throw createError({
        statusCode: 400,
        statusMessage: 'You cannot demote your own super_admin account.',
      })
    }
    updates.role = body.role
  }

  if (body?.is_active !== undefined) {
    const activeBool = Boolean(body.is_active)
    if (targetId === user.id && !activeBool) {
      throw createError({
        statusCode: 400,
        statusMessage: 'You cannot deactivate your own account.',
      })
    }
    updates.is_active = activeBool
  }

  if (body?.zone_id !== undefined) {
    if (body.zone_id === null || body.zone_id === '') {
      updates.zone_id = null
    } else {
      const z = Number(body.zone_id)
      if (![1, 2, 3, 4].includes(z)) {
        throw createError({ statusCode: 400, statusMessage: 'Zone must be 1, 2, 3, or 4.' })
      }
      updates.zone_id = z
    }
  }

  if (body?.full_name !== undefined) {
    updates.full_name = typeof body.full_name === 'string' ? body.full_name.trim() || null : null
  }

  if (body?.ministry_slug !== undefined) {
    updates.ministry_slug =
      typeof body.ministry_slug === 'string' ? body.ministry_slug.trim() || null : null
  }

  // Prevent activating a user while still set to 'pending'
  if (updates.is_active === true && updates.role === 'pending') {
    throw createError({
      statusCode: 400,
      statusMessage: 'Assign an active role before activating this account.',
    })
  }

  const { data, error } = await serviceClient
    .from('profiles')
    .update(updates)
    .eq('id', targetId)
    .select('id, email, full_name, role, is_active, zone_id, ministry_slug, updated_at')
    .single()

  if (error) {
    console.error('[users PATCH] Update failed:', error.message)
    throw createError({
      statusCode: 500,
      statusMessage: `Failed to update user: ${error.message}`,
    })
  }

  return {
    status: 200,
    message: `Updated ${data.full_name || data.email || 'user'} successfully.`,
    user: data,
  }
})
