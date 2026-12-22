<template>
  <v-container fluid>
    <!-- Planned 2027 Module Placeholder (Audit 7.5: Keep nav items cleanly without perpetual loaders) -->
    <v-card v-if="plannedModule" variant="outlined" class="pa-6 text-center mx-auto" max-width="640">
      <v-icon :icon="plannedModule.icon" size="56" color="primary" class="mb-3" />
      <h1 class="text-h5 mb-2">{{ plannedModule.title }}</h1>
      <v-chip color="primary" variant="tonal" size="small" class="mb-4">
        {{ plannedModule.wave }}
      </v-chip>
      <p class="text-body-1 text-medium-emphasis mb-4">
        {{ plannedModule.description }}
      </p>
      <v-btn color="primary" variant="outlined" to="/">
        Back to Home
      </v-btn>
    </v-card>

    <!-- Unknown / Disallowed Table Name -->
    <v-card v-else-if="!isAllowedTable" variant="outlined" class="pa-6 text-center mx-auto" max-width="540">
      <v-icon icon="mdi-table-alert" size="56" color="warning" class="mb-3" />
      <h1 class="text-h5 mb-2">Table Not Found</h1>
      <p class="text-body-2 text-medium-emphasis mb-4">
        "{{ tableName }}" is not an available view in the Admin Portal.
      </p>
      <v-btn color="primary" to="/">Return Home</v-btn>
    </v-card>

    <!-- Active Data Table View -->
    <div v-else>
      <h1 class="text-h4 mb-3">{{ pageTitle }}</h1>

      <!-- Conditional Year Picker -->
      <v-row v-if="tableName === 'member_attendance_count'" class="mb-2">
        <v-col cols="12" sm="4" md="3">
          <v-select
            v-model="selectedYear"
            :items="yearOptions"
            label="Select Year"
            variant="outlined"
            density="compact"
            hide-details
          />
        </v-col>
      </v-row>

      <DataTableJs
        :supabase-table-name="tableName"
        :filter-year="selectedYear"
        :disable-crud="isCrudDisabled"
      />
    </div>
  </v-container>
</template>

<script setup>
import { ref, computed, watchEffect } from 'vue'
import { capitalCase } from 'change-case'

definePageMeta({
  middleware: 'auth',
})

const route = useRoute()
const { can } = useUserRole()

const ALLOWED_TABLES = [
  'church_members',
  'church_visitors',
  'attendance',
  'member_attendance_count',
]

const PLANNED_MODULES = {
  order_of_worship: {
    title: 'Order of Sunday Program Service & 52-Week Roster',
    wave: 'Scheduled for Wave 2',
    icon: 'mdi-format-list-bulleted-square',
    description:
      'Dedicated Sunday & Midweek service roster builder with Ga/Twi/English Bible Reading slots, clash detection, WhatsApp reminders, OpenLP Studio export, and official printable Sunday Program Service bulletins.',
  },
  announcements: {
    title: 'Secretary Announcements & Compass-Wiki Desk',
    wave: 'Scheduled for Wave 4',
    icon: 'mdi-bullhorn-outline',
    description:
      'Structured church announcements (including Wednesday Bible Class & Friday Prayer topics) with website/slide publishing, WhatsApp bulletin copy, and automatic archiving into Compass-Wiki.',
  },
}

const tableName = computed(() => String(route.params.table || ''))

// Redirect /view/users straight to the dedicated RBAC /users page
watchEffect(() => {
  if (tableName.value === 'users') {
    navigateTo('/users', { replace: true })
  }
})

const plannedModule = computed(() => PLANNED_MODULES[tableName.value] || null)
const isAllowedTable = computed(() => ALLOWED_TABLES.includes(tableName.value))

const pageTitle = computed(() => {
  const spacedName = tableName.value.replace(/_/g, ' ')
  return capitalCase(spacedName)
})

const isCrudDisabled = computed(() => {
  if (tableName.value === 'member_attendance_count') return true
  if (tableName.value === 'church_members') return !can('members:edit')
  if (tableName.value === 'church_visitors') return !can('visitors:create')
  if (tableName.value === 'attendance') return !can('attendance:mark')
  return true
})

const currentYear = new Date().getFullYear()
const selectedYear = ref(currentYear)
const yearOptions = computed(() => {
  const years = []
  for (let i = 0; i < 10; i++) {
    years.push(currentYear - i)
  }
  return years
})
</script>
