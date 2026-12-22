import type { H3Event } from 'h3'
import { requireRole } from '~/server/utils/authGuard'

export default defineEventHandler(async (event: H3Event) => {
  await requireRole(event, ['super_admin', 'media_lead'])

  const clientId = process.env.GOOGLE_OAUTH_CLIENT_ID
  if (!clientId) {
    throw createError({
      statusCode: 500,
      statusMessage: 'GOOGLE_OAUTH_CLIENT_ID is not configured in Vercel environment variables.',
    })
  }

  const origin = getRequestURL(event).origin
  const redirectUri = process.env.GOOGLE_OAUTH_REDIRECT_URI || `${origin}/api/streaming/auth/callback`

  const params = new URLSearchParams({
    client_id: clientId,
    redirect_uri: redirectUri,
    response_type: 'code',
    scope: 'https://www.googleapis.com/auth/youtube.force-ssl',
    access_type: 'offline',
    prompt: 'consent',
  })

  return sendRedirect(event, `https://accounts.google.com/o/oauth2/v2/auth?${params.toString()}`, 302)
})
