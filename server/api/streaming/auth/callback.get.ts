import type { H3Event } from 'h3'
import { requireRole } from '~/server/utils/authGuard'

export default defineEventHandler(async (event: H3Event) => {
  const { user, serviceClient } = await requireRole(event, ['super_admin', 'media_lead'])

  const query = getQuery(event)
  const code = typeof query.code === 'string' ? query.code : ''
  if (!code) {
    return sendRedirect(event, '/streaming?yt_error=missing_code', 302)
  }

  const clientId = process.env.GOOGLE_OAUTH_CLIENT_ID
  const clientSecret = process.env.GOOGLE_OAUTH_CLIENT_SECRET
  if (!clientId || !clientSecret) {
    return sendRedirect(event, '/streaming?yt_error=missing_oauth_config', 302)
  }

  const origin = getRequestURL(event).origin
  const redirectUri = process.env.GOOGLE_OAUTH_REDIRECT_URI || `${origin}/api/streaming/auth/callback`

  try {
    const params = new URLSearchParams({
      code,
      client_id: clientId,
      client_secret: clientSecret,
      redirect_uri: redirectUri,
      grant_type: 'authorization_code',
    })

    const tokenRes: any = await $fetch('https://oauth2.googleapis.com/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: params.toString(),
    })

    if (!tokenRes?.refresh_token) {
      return sendRedirect(event, '/streaming?yt_error=no_refresh_token', 302)
    }

    await serviceClient
      .from('streaming_settings')
      .update({
        youtube_refresh_token: tokenRes.refresh_token,
        youtube_connected: true,
        updated_by: user.id,
        updated_at: new Date().toISOString(),
      })
      .eq('id', 1)

    return sendRedirect(event, '/streaming?yt_connected=1', 302)
  } catch (err: any) {
    console.error('[youtube oauth callback]', err?.message)
    return sendRedirect(event, '/streaming?yt_error=token_exchange_failed', 302)
  }
})
