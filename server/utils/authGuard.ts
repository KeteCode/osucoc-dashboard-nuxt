import { serverSupabaseServiceRole, serverSupabaseUser } from '#supabase/server'
import type { H3Event } from 'h3'

export const ALLOWED_APP_ROLES = [
  'super_admin',
  'secretary',
  'usher',
  'visitation_lead',
  'media_lead',
  'ministry_leader',
] as const

export type ValidAppRole = (typeof ALLOWED_APP_ROLES)[number]

export function getServiceRoleClient(event: H3Event) {
  try {
    return serverSupabaseServiceRole(event)
  } catch (err: any) {
    console.error('[authGuard] SUPABASE_SERVICE_KEY missing or invalid:', err?.message)
    throw createError({
      statusCode: 500,
      statusMessage: 'Server configuration error: SUPABASE_SERVICE_KEY is not configured.',
    })
  }
}

export async function requireRole(event: H3Event, allowedRoles: ValidAppRole[]) {
  const user = await serverSupabaseUser(event)

  if (!user) {
    throw createError({
      statusCode: 401,
      statusMessage: 'Unauthorized: please sign in.',
    })
  }

  const serviceClient = getServiceRoleClient(event)

  const { data: profile, error } = await serviceClient
    .from('profiles')
    .select('id, email, full_name, role, is_active, zone_id, ministry_slug')
    .eq('id', user.id)
    .maybeSingle()

  if (error) {
    console.error('[authGuard] Failed to read caller profile:', error.message)
    throw createError({
      statusCode: 500,
      statusMessage: 'Failed to verify user permissions.',
    })
  }

  if (!profile || !profile.is_active || !allowedRoles.includes(profile.role as ValidAppRole)) {
    throw createError({
      statusCode: 403,
      statusMessage: 'Forbidden: you do not have permission to perform this action.',
    })
  }

  return { user, profile, serviceClient }
}
