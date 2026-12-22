export const VALID_ROLES = [
  'super_admin',
  'secretary',
  'usher',
  'visitation_lead',
  'media_lead',
  'ministry_leader',
] as const

export type AppRole = (typeof VALID_ROLES)[number] | 'pending'

export interface UserProfile {
  id: string
  email: string | null
  full_name: string | null
  avatar_url: string | null
  role: AppRole
  is_active: boolean
  zone_id: number | null
  ministry_slug: string | null
}

export const ROLE_META: Record<AppRole, { label: string; color: string; description: string }> = {
  super_admin: {
    label: 'Super Admin',
    color: 'deep-purple',
    description: 'Full system access, user roles, RBAC approvals, and all church operations.',
  },
  secretary: {
    label: 'Secretary',
    color: 'indigo',
    description: 'Manage members, attendance, announcements, rosters, calendar, and Wiki exports.',
  },
  usher: {
    label: 'Usher',
    color: 'teal',
    description: 'Mark attendance, view & export present/absent reports (with phones), and log visitors.',
  },
  visitation_lead: {
    label: 'Visitation Lead',
    color: 'orange-darken-2',
    description: 'Benevolence & Visitation across all 4 zones (absentee outreach CRM & visitor follow-up).',
  },
  media_lead: {
    label: 'Media Lead',
    color: 'blue-darken-2',
    description: 'Streaming & VM control, YouTube automation, asset custody, pre-flight checklist, and Digital Usher visitor intake.',
  },
  ministry_leader: {
    label: 'Ministry Leader',
    color: 'green-darken-2',
    description: 'View attendance summaries, contribute to service rosters, draft announcements, and view calendar.',
  },
  pending: {
    label: 'Pending Approval',
    color: 'grey',
    description: 'Awaiting role assignment and approval by a Super Admin.',
  },
}

const CAPABILITY_ROLES: Record<string, AppRole[]> = {
  'users:manage': ['super_admin'],
  'users:view': ['super_admin', 'secretary'],
  'members:view': ['super_admin', 'secretary', 'usher', 'visitation_lead', 'ministry_leader'],
  'members:edit': ['super_admin', 'secretary'],
  'attendance:mark': ['super_admin', 'secretary', 'usher'],
  'attendance:delete': ['super_admin', 'secretary', 'usher'],
  'attendance:reports': ['super_admin', 'secretary', 'usher', 'visitation_lead', 'ministry_leader'],
  'visitors:view': ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
  'visitors:create': ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead'],
  'outreach:view': ['super_admin', 'secretary', 'visitation_lead'],
  'roster:view': ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
  'roster:edit': ['super_admin', 'secretary', 'media_lead', 'ministry_leader'],
  'announcements:view': ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
  'announcements:edit': ['super_admin', 'secretary', 'ministry_leader'],
  'streaming:manage': ['super_admin', 'media_lead'],
  'assets:manage': ['super_admin', 'media_lead'],
}

export const useUserRole = () => {
  const client = useSupabaseClient()
  const user = useSupabaseUser()

  const profile = useState<UserProfile | null>('osucoc_user_profile', () => null)
  const loadedUserId = useState<string | null>('osucoc_profile_user_id', () => null)
  const loading = useState<boolean>('osucoc_profile_loading', () => false)
  const error = useState<string | null>('osucoc_profile_error', () => null)

  const role = computed<AppRole>(() => {
    if (!profile.value || !profile.value.is_active) return 'pending'
    return (profile.value.role || 'pending') as AppRole
  })

  const isActive = computed<boolean>(() => {
    return Boolean(profile.value?.is_active && profile.value?.role && profile.value.role !== 'pending')
  })

  const roleMeta = computed(() => ROLE_META[role.value] || ROLE_META.pending)

  const clearProfile = () => {
    profile.value = null
    loadedUserId.value = null
    error.value = null
  }

  const fetchProfile = async (force = false): Promise<UserProfile | null> => {
    let uid = user.value?.id || null

    if (!uid) {
      try {
        const { data } = await client.auth.getUser()
        uid = data?.user?.id || null
      } catch {
        uid = null
      }
    }

    if (!uid) {
      clearProfile()
      return null
    }

    if (!force && profile.value && loadedUserId.value === uid) {
      return profile.value
    }

    loading.value = true
    error.value = null

    try {
      const { data, error: fetchErr } = await client
        .from('profiles')
        .select('id, email, full_name, avatar_url, role, is_active, zone_id, ministry_slug')
        .eq('id', uid)
        .maybeSingle()

      if (fetchErr) {
        // Graceful fallback if Wave 1 RBAC columns haven't been pushed to DB yet
        if (fetchErr.message && fetchErr.message.includes('column')) {
          const { data: legacyData } = await client
            .from('profiles')
            .select('id, full_name, avatar_url')
            .eq('id', uid)
            .maybeSingle()
          profile.value = {
            id: uid,
            email: user.value?.email || null,
            full_name: legacyData?.full_name || null,
            avatar_url: legacyData?.avatar_url || null,
            role: 'super_admin',
            is_active: true,
            zone_id: null,
            ministry_slug: null,
          }
          loadedUserId.value = uid
          return profile.value
        }
        throw fetchErr
      }

      if (!data) {
        profile.value = {
          id: uid,
          email: user.value?.email || null,
          full_name: null,
          avatar_url: null,
          role: 'pending',
          is_active: false,
          zone_id: null,
          ministry_slug: null,
        }
      } else {
        profile.value = data as UserProfile
      }

      loadedUserId.value = uid
      return profile.value
    } catch (err: any) {
      error.value = err?.message || 'Unable to load user profile.'
      console.error('[useUserRole] Failed to load profile:', err)
      return null
    } finally {
      loading.value = false
    }
  }

  const hasRole = (allowedRoles?: string[]): boolean => {
    if (!allowedRoles || allowedRoles.length === 0) return isActive.value
    return isActive.value && allowedRoles.includes(role.value)
  }

  const can = (capability: string): boolean => {
    const allowed = CAPABILITY_ROLES[capability]
    if (!allowed) return false
    return hasRole(allowed)
  }

  return {
    profile,
    role,
    roleMeta,
    isActive,
    loading,
    error,
    fetchProfile,
    clearProfile,
    hasRole,
    can,
  }
}
