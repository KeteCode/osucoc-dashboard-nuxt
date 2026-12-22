<template>
  <v-list nav density="compact">
    <!-- Home -->
    <NuxtLink to="/" class="nav-link">
      <v-list-item prepend-icon="mdi-home-outline" title="Home" value="/" />
    </NuxtLink>

    <!-- Attendance Section -->
    <template v-if="visibleAttendance.length">
      <v-list-subheader>Attendance</v-list-subheader>
      <NuxtLink v-for="item in visibleAttendance" :key="item.title" :to="item.value" class="nav-link">
        <v-list-item :prepend-icon="item.icon" :title="item.title" :value="item.value" />
      </NuxtLink>
    </template>

    <!-- Management Section -->
    <template v-if="visibleManagement.length">
      <v-list-subheader>Management</v-list-subheader>
      <NuxtLink v-for="item in visibleManagement" :key="item.title" :to="item.value" class="nav-link">
        <v-list-item :prepend-icon="item.icon" :title="item.title" :value="item.value" />
      </NuxtLink>
    </template>

    <!-- Streaming Section -->
    <template v-if="visibleStreaming.length">
      <v-list-subheader>Streaming &amp; Media</v-list-subheader>
      <NuxtLink v-for="item in visibleStreaming" :key="item.title" :to="item.value" class="nav-link">
        <v-list-item :prepend-icon="item.icon" :title="item.title" :value="item.value" />
      </NuxtLink>
    </template>

    <!-- User Administration Section -->
    <template v-if="visibleUsers.length">
      <v-list-subheader>User Administration</v-list-subheader>
      <NuxtLink v-for="item in visibleUsers" :key="item.title" :to="item.value" class="nav-link">
        <v-list-item :prepend-icon="item.icon" :title="item.title" :value="item.value" />
      </NuxtLink>
    </template>

    <!-- Logout -->
    <v-divider class="my-2" />
    <NuxtLink to="/logout" class="nav-link">
      <v-list-item prepend-icon="mdi-logout" title="Logout" value="/logout" />
    </NuxtLink>
  </v-list>
</template>

<script setup>
import { computed } from 'vue'

const { hasRole } = useUserRole()

const attendanceItems = [
  {
    title: 'Mark Attendance',
    value: '/mark-attendance',
    icon: 'mdi-check-circle-outline',
    roles: ['super_admin', 'secretary', 'usher'],
  },
  {
    title: 'Attendance Report',
    value: '/attendance-report',
    icon: 'mdi-file-chart-outline',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'ministry_leader'],
  },
  {
    title: 'Attendance Dashboard',
    value: '/view/member_attendance_count',
    icon: 'mdi-view-dashboard-outline',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'ministry_leader'],
  },
]

const managementItems = [
  {
    title: 'Church Members',
    value: '/view/church_members',
    icon: 'mdi-account-group-outline',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'ministry_leader'],
  },
  {
    title: 'Visitors Pipeline',
    value: '/visitors',
    icon: 'mdi-account-star-outline',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
  },
  {
    title: 'Outreach CRM',
    value: '/outreach',
    icon: 'mdi-account-heart-outline',
    roles: ['super_admin', 'secretary', 'visitation_lead', 'ministry_leader'],
  },
  {
    title: 'Order of Worship',
    value: '/roster',
    icon: 'mdi-format-list-bulleted-square',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
  },
  {
    title: 'Announcements',
    value: '/announcements',
    icon: 'mdi-bullhorn-outline',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
  },
  {
    title: '2027 Calendar',
    value: '/calendar',
    icon: 'mdi-calendar-month-outline',
    roles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
  },
]

const streamingItems = [
  {
    title: 'Asset Custody',
    value: '/assets',
    icon: 'mdi-package-variant-closed-check',
    roles: ['super_admin', 'secretary', 'media_lead', 'ministry_leader'],
  },
  {
    title: 'Stream Control',
    value: '/streaming',
    icon: 'mdi-video-input-component',
    roles: ['super_admin', 'media_lead'],
  },
]

const userItems = [
  {
    title: 'Users & Roles',
    value: '/users',
    icon: 'mdi-account-cog-outline',
    roles: ['super_admin', 'secretary'],
  },
  {
    title: 'Invite User',
    value: '/invite-user',
    icon: 'mdi-account-plus-outline',
    roles: ['super_admin'],
  },
]

const visibleAttendance = computed(() => attendanceItems.filter((i) => hasRole(i.roles)))
const visibleManagement = computed(() => managementItems.filter((i) => hasRole(i.roles)))
const visibleStreaming = computed(() => streamingItems.filter((i) => hasRole(i.roles)))
const visibleUsers = computed(() => userItems.filter((i) => hasRole(i.roles)))
</script>

<style scoped>
.nav-link {
  text-decoration: none;
  color: inherit;
}
.router-link-exact-active .v-list-item {
  background-color: rgba(var(--v-theme-primary), 0.1);
  color: rgb(var(--v-theme-primary));
}
.v-list-item:hover {
  background-color: rgba(var(--v-theme-on-surface), 0.05);
}
</style>
