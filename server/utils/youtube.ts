/**
 * YouTube Live Data API v3 Utility (Wave 5 — Africa/Accra dynamic broadcast titles)
 */

export function formatAccraDate(date = new Date()): string {
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Africa/Accra',
    day: 'numeric',
    month: 'long',
    year: 'numeric',
  }).formatToParts(date)

  const dayNum = Number(parts.find((p) => p.type === 'day')?.value || '1')
  const month = parts.find((p) => p.type === 'month')?.value || ''
  const year = parts.find((p) => p.type === 'year')?.value || ''

  let suffix = 'th'
  if (dayNum < 11 || dayNum > 13) {
    if (dayNum % 10 === 1) suffix = 'st'
    else if (dayNum % 10 === 2) suffix = 'nd'
    else if (dayNum % 10 === 3) suffix = 'rd'
  }
  return `${dayNum}${suffix} ${month} ${year}`
}

export function renderBroadcastTitle(template: string, date = new Date()): string {
  const accraDate = formatAccraDate(date)
  const dayName = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Africa/Accra',
    weekday: 'long',
  }).format(date)

  return (template || 'Sunday Worship Service — {date} | Church of Christ, Osu')
    .replace(/\{date\}/g, accraDate)
    .replace(/\{day\}/g, dayName)
}

export async function exchangeRefreshToken(refreshToken: string): Promise<string> {
  const clientId = process.env.GOOGLE_OAUTH_CLIENT_ID
  const clientSecret = process.env.GOOGLE_OAUTH_CLIENT_SECRET
  if (!clientId || !clientSecret) {
    throw new Error('GOOGLE_OAUTH_CLIENT_ID / GOOGLE_OAUTH_CLIENT_SECRET not configured.')
  }

  const params = new URLSearchParams({
    client_id: clientId,
    client_secret: clientSecret,
    refresh_token: refreshToken,
    grant_type: 'refresh_token',
  })

  const res: any = await $fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: params.toString(),
  })

  if (!res?.access_token) {
    throw new Error('Failed to obtain Google OAuth access token.')
  }
  return res.access_token
}

export async function updateActiveYoutubeBroadcastTitle(
  refreshToken: string,
  newTitle: string
): Promise<{ updated: boolean; broadcastId?: string; reason?: string }> {
  const accessToken = await exchangeRefreshToken(refreshToken)
  const authHeader = 'Bearer ' + accessToken

  // Find active or upcoming broadcast on the authenticated YouTube channel
  const listRes: any = await $fetch(
    'https://www.googleapis.com/youtube/v3/liveBroadcasts?part=id,snippet,status&broadcastStatus=active&broadcastType=all',
    { headers: { Authorization: authHeader } }
  )

  let broadcast = listRes?.items?.[0]
  if (!broadcast) {
    const upRes: any = await $fetch(
      'https://www.googleapis.com/youtube/v3/liveBroadcasts?part=id,snippet,status&broadcastStatus=upcoming&broadcastType=all',
      { headers: { Authorization: authHeader } }
    )
    broadcast = upRes?.items?.[0]
  }

  if (!broadcast) {
    return { updated: false, reason: 'No active or upcoming YouTube broadcast found.' }
  }

  await $fetch('https://www.googleapis.com/youtube/v3/liveBroadcasts?part=snippet', {
    method: 'PUT',
    headers: {
      Authorization: authHeader,
      'Content-Type': 'application/json',
    },
    body: {
      id: broadcast.id,
      snippet: {
        ...broadcast.snippet,
        title: newTitle,
      },
    },
  })

  return { updated: true, broadcastId: broadcast.id }
}
