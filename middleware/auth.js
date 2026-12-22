export default defineNuxtRouteMiddleware(async (to) => {
  const user = useSupabaseUser()
  const client = useSupabaseClient()

  let activeUser = user.value

  // Avoid per-navigation network calls when cached user ref is present (Audit 7.11)
  if (!activeUser) {
    try {
      const { data, error } = await client.auth.getUser()
      if (error || !data?.user) {
        return navigateTo('/login')
      }
      activeUser = data.user
    } catch (err) {
      console.error('[auth middleware] Auth check failed:', err)
      return navigateTo('/login')
    }
  }

  // Enforce RBAC activation gate (keeps Google OAuth safe — PM-1)
  const { fetchProfile, isActive } = useUserRole()
  await fetchProfile()

  if (!isActive.value && to.path !== '/pending-approval' && to.path !== '/logout') {
    return navigateTo('/pending-approval')
  }
})
