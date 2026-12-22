export default defineNuxtRouteMiddleware(async (to) => {
  const allowedRoles = to.meta?.allowedRoles
  if (!Array.isArray(allowedRoles) || allowedRoles.length === 0) {
    return
  }

  const { fetchProfile, isActive, role, hasRole } = useUserRole()
  await fetchProfile()

  if (!isActive.value) {
    return navigateTo('/pending-approval')
  }

  if (!hasRole(allowedRoles)) {
    const fallback = role.value === 'usher' ? '/mark-attendance' : '/'
    if (to.path !== fallback) {
      return navigateTo(fallback)
    }
  }
})
