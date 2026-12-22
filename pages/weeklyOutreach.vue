<template>
  <v-container fluid>
    <v-row align="center" class="mb-2">
      <v-col>
        <h1 class="text-h4">Weekly Outreach</h1>
        <p class="text-subtitle-1 text-medium-emphasis">
          Members without attendance on the selected service date — call or send a WhatsApp check-in directly.
        </p>
      </v-col>
    </v-row>

    <!-- Controls -->
    <v-row align="center" class="mb-4">
      <v-col cols="12" sm="4" md="3">
        <v-text-field
          v-model="selectedDate"
          label="Service Date"
          prepend-inner-icon="mdi-calendar"
          type="date"
          variant="outlined"
          density="compact"
          hide-details
        />
      </v-col>
      <v-col cols="12" sm="5" md="4">
        <v-text-field
          v-model="search"
          label="Search name, number, phone, or location"
          prepend-inner-icon="mdi-magnify"
          variant="outlined"
          density="compact"
          clearable
          hide-details
        />
      </v-col>
      <v-col cols="auto" class="d-flex align-center ga-2">
        <v-btn
          variant="outlined"
          prepend-icon="mdi-refresh"
          :loading="loading"
          @click="fetchOutreach(selectedDate)"
        >
          Refresh
        </v-btn>
        <v-chip v-if="hasLoaded && !loadError" color="primary" variant="tonal">
          {{ filteredMembers.length }} member(s)
        </v-chip>
      </v-col>
    </v-row>

    <!-- Error State -->
    <v-alert v-if="loadError" type="error" variant="tonal" class="mb-4">
      <div class="d-flex align-center justify-space-between flex-wrap ga-2">
        <span>{{ loadError }}</span>
        <v-btn size="small" color="error" variant="outlined" @click="fetchOutreach(selectedDate)">
          Retry
        </v-btn>
      </div>
    </v-alert>

    <!-- Loading State -->
    <v-card v-if="loading && !hasLoaded" variant="outlined" class="pa-8 text-center">
      <v-progress-circular indeterminate color="primary" class="mb-3" />
      <div class="text-body-2 text-medium-emphasis">Loading outreach list...</div>
    </v-card>

    <!-- Empty State -->
    <v-alert
      v-else-if="hasLoaded && !loadError && filteredMembers.length === 0"
      type="info"
      variant="tonal"
    >
      No members match the current date and search filter.
    </v-alert>

    <!-- Responsive Outreach Table -->
    <v-card v-else variant="outlined">
      <v-table density="comfortable">
        <thead>
          <tr>
            <th>#</th>
            <th>Member Name</th>
            <th>Phone</th>
            <th>Location / Address</th>
            <th class="text-right">Quick Actions</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="member in filteredMembers" :key="`${member['Church Number']}-${member.name}`">
            <td class="font-weight-medium">{{ member['Church Number'] || '—' }}</td>
            <td>{{ formatName(member.name) }}</td>
            <td>{{ member.phone_number || '—' }}</td>
            <td class="text-body-2 text-medium-emphasis">{{ member.location || '—' }}</td>
            <td class="text-right">
              <div class="d-inline-flex ga-1">
                <v-btn
                  v-if="cleanPhone(member.phone_number)"
                  size="small"
                  variant="tonal"
                  color="primary"
                  icon="mdi-phone"
                  :href="`tel:${cleanPhone(member.phone_number)}`"
                  title="Call member"
                />
                <v-btn
                  v-if="whatsappUrl(member)"
                  size="small"
                  variant="tonal"
                  color="success"
                  icon="mdi-whatsapp"
                  :href="whatsappUrl(member)"
                  target="_blank"
                  rel="noopener"
                  title="WhatsApp check-in"
                />
                <span v-if="!cleanPhone(member.phone_number)" class="text-caption text-medium-emphasis">
                  No phone
                </span>
              </div>
            </td>
          </tr>
        </tbody>
      </v-table>
    </v-card>
  </v-container>
</template>

<script setup>
import { ref, computed, watch, onMounted } from 'vue'
import { capitalCase } from 'change-case'

// Audit 5.2 & 7.10: Require auth & role gate; rebuild unusable text-h1 page
definePageMeta({
  middleware: ['auth', 'role'],
  allowedRoles: ['super_admin', 'secretary', 'visitation_lead'],
})

useHead({
  title: 'Weekly Outreach | Osu COC Admin',
})

const client = useSupabaseClient()

const getMostRecentSunday = () => {
  const now = new Date()
  const day = now.getUTCDay()
  const diff = day === 0 ? 0 : day
  const sunday = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() - diff))
  return sunday.toISOString().slice(0, 10)
}

const selectedDate = ref(getMostRecentSunday())
const search = ref('')
const members = ref([])
const loading = ref(true)
const hasLoaded = ref(false)
const loadError = ref('')

const formatName = (name) => {
  if (!name) return 'Unnamed Member'
  try {
    return capitalCase(name)
  } catch {
    return name
  }
}

const cleanPhone = (raw) => {
  if (!raw) return ''
  // Take first number if multiple are listed (e.g. "024... / 020...")
  const first = String(raw).split(/[/,;]/)[0].replace(/[^\d+]/g, '')
  if (!first) return ''
  if (first.startsWith('+')) return first
  if (first.startsWith('233')) return `+${first}`
  if (first.startsWith('0') && first.length === 10) return `+233${first.slice(1)}`
  if (first.length === 9) return `+233${first}`
  return first
}

const whatsappUrl = (member) => {
  const phone = cleanPhone(member.phone_number).replace(/^\+/, '')
  if (!phone) return ''
  const firstName = formatName(member.name).split(' ')[0]
  const text = encodeURIComponent(
    `Hello ${firstName}, greetings from Church of Christ, Osu! We missed you at service on ${selectedDate.value} and wanted to check in on how you and your family are doing.`
  )
  return `https://wa.me/${phone}?text=${text}`
}

const filteredMembers = computed(() => {
  const q = (search.value || '').trim().toLowerCase()
  if (!q) return members.value
  return members.value.filter((m) =>
    (m.name || '').toLowerCase().includes(q) ||
    String(m['Church Number'] || '').toLowerCase().includes(q) ||
    (m.phone_number || '').toLowerCase().includes(q) ||
    (m.location || '').toLowerCase().includes(q)
  )
})

const fetchOutreach = async (date) => {
  if (!date) return
  loading.value = true
  loadError.value = ''
  try {
    const { data, error } = await client.rpc('get_members_without_attendance', {
      date_param: date,
    })
    if (error) throw error
    members.value = data || []
    hasLoaded.value = true
  } catch (err) {
    console.error('Error fetching weekly outreach:', err)
    loadError.value = err?.message || 'Failed to load weekly outreach list.'
  } finally {
    loading.value = false
  }
}

watch(selectedDate, (newDate) => {
  hasLoaded.value = false
  members.value = []
  fetchOutreach(newDate)
})

onMounted(() => {
  fetchOutreach(selectedDate.value)
})
</script>
