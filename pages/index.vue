<template>
  <v-container fluid>
    <div v-if="redirecting" class="pa-8 text-center">
      <v-progress-circular indeterminate color="primary" />
    </div>

    <template v-else>
      <v-row align="center" class="mb-4">
        <v-col>
          <h1 class="text-h4">Osu Church of Christ — Admin Hub</h1>
          <p class="text-subtitle-1 text-medium-emphasis">
            Signed in as <strong>{{ displayName }}</strong>
            <v-chip :color="roleMeta.color" size="small" variant="tonal" class="ml-2">
              {{ roleMeta.label }}
            </v-chip>
          </p>
        </v-col>
      </v-row>

      <v-row>
        <v-col
          v-for="card in visibleCards"
          :key="card.to"
          cols="12"
          sm="6"
          md="4"
        >
          <v-card :to="card.to" variant="outlined" class="h-100 pa-2" hover>
            <v-card-title class="d-flex align-center ga-2">
              <v-icon :icon="card.icon" :color="card.color" />
              <span>{{ card.title }}</span>
            </v-card-title>
            <v-card-text class="text-body-2 text-medium-emphasis">
              {{ card.description }}
            </v-card-text>
          </v-card>
        </v-col>
      </v-row>
    </template>
  </v-container>
</template>

<script setup>
import { ref, computed, onMounted } from 'vue'

definePageMeta({
  middleware: 'auth',
})

useHead({
  title: 'Home | Osu COC Admin',
})

const user = useSupabaseUser()
const { profile, role, roleMeta, hasRole, fetchProfile } = useUserRole()
const redirecting = ref(false)

const displayName = computed(
  () => profile.value?.full_name || profile.value?.email || user.value?.email || 'Member'
)

const allCards = [
  {
    title: 'Mark Attendance',
    description: 'Rapid check-in by new/old church number or name search.',
    icon: 'mdi-check-circle-outline',
    color: 'teal',
    to: '/mark-attendance',
    roles: ['super_admin', 'secretary', 'usher'],
  },
  {
    title: 'Attendance Report',
    description: 'View present & absent lists by date and export CSV/PDF.',
    icon: 'mdi-file-chart-outline',
    color: 'primary',
    to: '/attendance-report',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'ministry_leader'],
  },
  {
    title: 'Attendance Dashboard',
    description: 'Year-by-year monthly attendance ledger across the congregation.',
    icon: 'mdi-view-dashboard-outline',
    color: 'indigo',
    to: '/view/member_attendance_count',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'ministry_leader'],
  },
  {
    title: 'Order of Worship & Roster',
    description: 'Schedule Sunday & midweek officiators, detect clashes, export WhatsApp bulletins & OpenLP JSON.',
    icon: 'mdi-format-list-bulleted-square',
    color: 'indigo-darken-2',
    to: '/roster',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
  },
  {
    title: 'Benevolence Outreach CRM',
    description: '4-zone absentee tracking (2+ missed Sundays), calls, home visits & aged care.',
    icon: 'mdi-account-heart-outline',
    color: 'orange-darken-2',
    to: '/outreach',
    roles: ['super_admin', 'secretary', 'visitation_lead', 'ministry_leader'],
  },
  {
    title: 'Church Members',
    description: 'Browse and maintain the congregation directory.',
    icon: 'mdi-account-group-outline',
    color: 'deep-purple',
    to: '/view/church_members',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'ministry_leader'],
  },
  {
    title: 'Visitors Pipeline',
    description: 'Log in-person, website & TikTok Live visitors through Day 1/7/30 follow-up.',
    icon: 'mdi-account-star-outline',
    color: 'amber-darken-2',
    to: '/visitors',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
  },
  {
    title: 'Announcements & Wiki Desk',
    description: 'Publish weekly notices, Wed Bible & Fri Prayer topics, WhatsApp bulletin & Compass-Wiki archive.',
    icon: 'mdi-bullhorn-outline',
    color: 'deep-purple-darken-1',
    to: '/announcements',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
  },
  {
    title: '2027 Master Calendar',
    description: 'View and coordinate all 11 ministries’ 2027 programme dates synced to osucoc.org.',
    icon: 'mdi-calendar-month-outline',
    color: 'teal-darken-1',
    to: '/calendar',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
  },
  {
    title: 'Asset Custody & Pre-Flight',
    description: 'Check hardware in/out and complete the Sunday GoStream 8 & Media Booth pre-flight SOP.',
    icon: 'mdi-package-variant-closed-check',
    color: 'brown-darken-1',
    to: '/assets',
    roles: ['super_admin', 'secretary', 'media_lead', 'ministry_leader'],
  },
  {
    title: 'Stream Control',
    description: 'Start/stop the GCP Restreamer VM and monitor broadcast health.',
    icon: 'mdi-video-input-component',
    color: 'blue-darken-2',
    to: '/streaming',
    roles: ['super_admin', 'media_lead'],
  },
  {
    title: 'Users & Roles',
    description: 'Approve pending sign-ins, invite users, and manage RBAC permissions.',
    icon: 'mdi-account-cog-outline',
    color: 'purple-darken-2',
    to: '/users',
    roles: ['super_admin', 'secretary'],
  },
]

const visibleCards = computed(() =>
  allCards.filter((card) => hasRole(card.roles))
)

onMounted(async () => {
  await fetchProfile()
  // Ushers go straight to Mark Attendance for 1-tap Sunday speed
  if (role.value === 'usher') {
    redirecting.value = true
    await navigateTo('/mark-attendance', { replace: true })
  }
})
</script>
