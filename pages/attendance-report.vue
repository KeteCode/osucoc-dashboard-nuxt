<template>
  <v-container fluid>
    <v-row align="center">
      <v-col>
        <h1 class="text-h4">Attendance Report</h1>
        <p class="text-subtitle-1 text-medium-emphasis">
          Select a date to view present and absent members and export CSV or PDF reports.
        </p>
      </v-col>
    </v-row>

    <!-- Date Picker Row -->
    <v-row align="center" class="mb-2">
      <v-col cols="12" sm="6" md="4">
        <v-text-field
          v-model="selectedDate"
          label="Report Date"
          prepend-inner-icon="mdi-calendar"
          type="date"
          variant="outlined"
          density="compact"
          hide-details
        />
      </v-col>
      <v-col cols="auto">
        <v-btn
          variant="outlined"
          prepend-icon="mdi-refresh"
          :loading="presentLoading || absentLoading"
          @click="refreshActiveTab"
        >
          Refresh
        </v-btn>
      </v-col>
    </v-row>

    <!-- Tabs and Data Tables Row -->
    <v-row>
      <v-col cols="12">
        <v-alert
          v-if="responseMessage"
          :type="responseType"
          variant="tonal"
          class="mb-4"
          closable
          @click:close="responseMessage = ''"
        >
          {{ responseMessage }}
        </v-alert>

        <v-tabs v-model="tab" color="primary">
          <v-tab value="present">
            Present
            <v-chip v-if="hasLoadedPresent" size="x-small" color="success" variant="tonal" class="ml-2">
              {{ presentData.length }}
            </v-chip>
          </v-tab>
          <v-tab value="absent">
            Absent
            <v-chip v-if="hasLoadedAbsent && !absentStale" size="x-small" color="warning" variant="tonal" class="ml-2">
              {{ absentData.length }}
            </v-chip>
          </v-tab>
        </v-tabs>

        <v-window v-model="tab" class="mt-4">
          <v-window-item value="present">
            <v-card flat>
              <v-card-text>
                <v-alert v-if="presentError" type="error" variant="tonal" class="mb-4">
                  <div class="d-flex align-center justify-space-between flex-wrap ga-2">
                    <span>{{ presentError }}</span>
                    <v-btn size="small" color="error" variant="outlined" @click="fetchPresent(selectedDate)">
                      Retry
                    </v-btn>
                  </div>
                </v-alert>

                <div v-if="presentLoading && !hasLoadedPresent" class="py-6 text-center">
                  <v-progress-circular indeterminate color="primary" />
                </div>

                <ReportDataTable
                  v-else-if="presentData.length"
                  :items="presentData"
                  :loading="presentLoading"
                  :table-name="`present_members_${selectedDate}`"
                  :show-delete="canDelete"
                  @delete-item="handleDelete"
                />

                <v-alert v-else-if="hasLoadedPresent && !presentError" type="info" variant="tonal">
                  No attendance records found for {{ selectedDate }}.
                </v-alert>
              </v-card-text>
            </v-card>
          </v-window-item>

          <v-window-item value="absent">
            <v-card flat>
              <v-card-text>
                <v-alert v-if="absentError" type="error" variant="tonal" class="mb-4">
                  <div class="d-flex align-center justify-space-between flex-wrap ga-2">
                    <span>{{ absentError }}</span>
                    <v-btn size="small" color="error" variant="outlined" @click="fetchAbsent(selectedDate)">
                      Retry
                    </v-btn>
                  </div>
                </v-alert>

                <div v-if="absentLoading && !hasLoadedAbsent" class="py-6 text-center">
                  <v-progress-circular indeterminate color="primary" />
                </div>

                <ReportDataTable
                  v-else-if="absentData.length"
                  :items="absentData"
                  :loading="absentLoading"
                  :table-name="`absent_members_${selectedDate}`"
                />

                <v-alert v-else-if="hasLoadedAbsent && !absentError" type="info" variant="tonal">
                  No absentee records found for {{ selectedDate }}.
                </v-alert>
              </v-card-text>
            </v-card>
          </v-window-item>
        </v-window>
      </v-col>
    </v-row>
  </v-container>
</template>

<script setup>
import { ref, computed, watch, onMounted } from 'vue'
import ReportDataTable from '~/components/ReportDataTable.vue'

// Audit 5.2: Require authentication & allowed role
definePageMeta({
  middleware: ['auth', 'role'],
  allowedRoles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'ministry_leader'],
})

useHead({
  title: 'Attendance Report | Osu COC Admin',
})

const client = useSupabaseClient()
const { can } = useUserRole()
const canDelete = computed(() => can('attendance:delete'))

const selectedDate = ref(new Date().toISOString().slice(0, 10))
const tab = ref('present')

const presentData = ref([])
const absentData = ref([])
const presentLoading = ref(true)
const absentLoading = ref(false)
const hasLoadedPresent = ref(false)
const hasLoadedAbsent = ref(false)
const absentStale = ref(true)
const presentError = ref('')
const absentError = ref('')

const responseMessage = ref('')
const responseType = ref('success')

const getNextIsoDate = (dateStr) => {
  const [y, m, d] = dateStr.split('-').map(Number)
  const dt = new Date(Date.UTC(y, m - 1, d + 1))
  return dt.toISOString().slice(0, 10)
}

const fetchPresent = async (date) => {
  if (!date) return
  presentLoading.value = true
  presentError.value = ''
  try {
    const { data, error } = await client.rpc('get_attendance_by_date', { target_date: date })
    if (error) throw error
    presentData.value = data || []
    hasLoadedPresent.value = true
  } catch (err) {
    console.error('Error fetching present report:', err)
    presentError.value = err?.message || 'Failed to load present list.'
  } finally {
    presentLoading.value = false
  }
}

const fetchAbsent = async (date) => {
  if (!date) return
  absentLoading.value = true
  absentError.value = ''
  try {
    const { data, error } = await client.rpc('get_absentees_by_date', { target_date: date })
    if (error) throw error
    absentData.value = data || []
    hasLoadedAbsent.value = true
    absentStale.value = false
  } catch (err) {
    console.error('Error fetching absentee report:', err)
    absentError.value = err?.message || 'Failed to load absentee list.'
  } finally {
    absentLoading.value = false
  }
}

const refreshActiveTab = async () => {
  if (tab.value === 'absent') {
    await fetchAbsent(selectedDate.value)
  } else {
    await fetchPresent(selectedDate.value)
  }
}

const handleDelete = async (item) => {
  if (!confirm('Are you sure you want to remove this attendance record?')) return

  const rawMemberId = item['Church Number'] ?? item.church_member_church_number ?? item.church_number
  const memberId = rawMemberId !== undefined && rawMemberId !== null ? String(rawMemberId) : null

  presentLoading.value = true
  responseMessage.value = ''

  try {
    let query = client.from('attendance').delete()

    if (memberId) {
      const targetDate = selectedDate.value
      const nextDate = getNextIsoDate(targetDate)
      query = query
        .eq('church_member_church_number', memberId)
        .gte('created_at', `${targetDate}T00:00:00+00:00`)
        .lt('created_at', `${nextDate}T00:00:00+00:00`)
    } else if (item.id) {
      query = query.eq('id', item.id)
    } else {
      throw new Error('Could not identify member to delete.')
    }

    const { error } = await query
    if (error) throw error

    responseType.value = 'success'
    responseMessage.value = 'Attendance record removed successfully.'
    absentStale.value = true
    await fetchPresent(selectedDate.value)
  } catch (err) {
    console.error('Error removing attendance:', err)
    responseType.value = 'error'
    if (err?.message && (err.message.includes('JWT') || err.message.includes('session'))) {
      responseMessage.value = 'Your session has expired. Please log in again.'
      setTimeout(() => navigateTo('/login'), 2000)
    } else {
      responseMessage.value = `Error removing attendance: ${err?.message || 'Unknown error'}`
    }
  } finally {
    presentLoading.value = false
  }
}

watch(selectedDate, (newDate) => {
  hasLoadedPresent.value = false
  hasLoadedAbsent.value = false
  absentStale.value = true
  presentData.value = []
  absentData.value = []
  fetchPresent(newDate)
  if (tab.value === 'absent') {
    fetchAbsent(newDate)
  }
})

watch(tab, (newTab) => {
  if (newTab === 'absent' && absentStale.value) {
    fetchAbsent(selectedDate.value)
  }
})

onMounted(() => {
  fetchPresent(selectedDate.value)
})
</script>
