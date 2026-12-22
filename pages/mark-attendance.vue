<template>
  <v-container fluid>
    <!-- Attendance Marking Section -->
    <v-row justify="center">
      <v-col cols="12" sm="10" md="7" lg="6">
        <v-card class="elevation-6 pa-4">
          <v-card-title class="text-center text-h5">
            Mark Attendance
          </v-card-title>
          <v-card-subtitle class="text-center mb-3">
            Enter current or legacy Church Number, or search by member name.
          </v-card-subtitle>

          <v-card-text>
            <!-- Date & Service Type -->
            <v-row dense class="mb-2">
              <v-col cols="12" sm="6">
                <v-text-field
                  v-model="markDate"
                  label="Attendance Date"
                  prepend-inner-icon="mdi-calendar"
                  type="date"
                  density="compact"
                  variant="outlined"
                  hide-details
                />
              </v-col>
              <v-col cols="12" sm="6">
                <v-select
                  v-model="serviceType"
                  :items="serviceTypeOptions"
                  item-title="title"
                  item-value="value"
                  label="Service"
                  prepend-inner-icon="mdi-church"
                  density="compact"
                  variant="outlined"
                  hide-details
                />
              </v-col>
            </v-row>

            <form @submit.prevent="submitAttendance">
              <v-alert
                v-if="responseMessage"
                :type="responseType"
                variant="tonal"
                class="my-3"
                closable
                @click:close="responseMessage = ''"
              >
                <div class="font-weight-medium">{{ responseMessage }}</div>
                <div v-if="lastMarkedDetail" class="text-caption mt-1">
                  {{ lastMarkedDetail }}
                </div>
              </v-alert>

              <!-- Fast Church Number Input (current OR old number during Feb cutover) -->
              <v-text-field
                ref="numberInputRef"
                v-model="churchNumber"
                label="Church Member Number (New or Old #)"
                prepend-inner-icon="mdi-card-account-details-outline"
                variant="outlined"
                inputmode="numeric"
                required
                autofocus
                clearable
                :disabled="loading"
                class="mt-3 mb-2"
              />

              <!-- Optional Quick Name / Old-Number Autocomplete -->
              <v-autocomplete
                v-model="selectedLookupMember"
                v-model:search="memberSearchQuery"
                :items="lookupMembers"
                :loading="lookupLoading"
                item-title="displayLabel"
                item-value="church_number"
                return-object
                no-filter
                clearable
                density="compact"
                variant="outlined"
                prepend-inner-icon="mdi-account-search-outline"
                label="Or search by Member Name / Old #"
                placeholder="Type at least 2 characters..."
                class="mb-4"
                @update:model-value="onSelectLookupMember"
              >
                <template #no-data>
                  <v-list-item>
                    <v-list-item-title class="text-caption text-medium-emphasis">
                      {{
                        memberSearchQuery && memberSearchQuery.trim().length >= 2
                          ? 'No matching members found'
                          : 'Type a name or old number to search'
                      }}
                    </v-list-item-title>
                  </v-list-item>
                </template>
              </v-autocomplete>

              <v-row dense>
                <v-col>
                  <v-btn
                    type="submit"
                    color="primary"
                    block
                    size="large"
                    :loading="loading"
                    :disabled="!churchNumber || !churchNumber.trim() || loading"
                  >
                    Mark Present
                  </v-btn>
                </v-col>
                <v-col cols="auto">
                  <v-btn
                    size="large"
                    icon="mdi-refresh"
                    title="Refresh current tab"
                    :loading="presentLoading || absentLoading"
                    @click="refreshActiveTab"
                  />
                </v-col>
              </v-row>
            </form>
          </v-card-text>
        </v-card>
      </v-col>
    </v-row>

    <v-divider class="my-6" />

    <!-- Attendance Reports Section -->
    <v-row>
      <v-col cols="12">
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
          <!-- Present Tab -->
          <v-window-item value="present">
            <v-card flat>
              <v-card-text>
                <v-alert v-if="presentError" type="error" variant="tonal" class="mb-4">
                  <div class="d-flex align-center justify-space-between flex-wrap ga-2">
                    <span>{{ presentError }}</span>
                    <v-btn size="small" color="error" variant="outlined" @click="fetchPresent(markDate)">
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
                  table-name="present_members"
                  show-delete
                  @delete-item="handleDelete"
                />

                <v-alert v-else-if="hasLoadedPresent && !presentError" type="info" variant="tonal">
                  No attendance records found for {{ markDate }}.
                </v-alert>
              </v-card-text>
            </v-card>
          </v-window-item>

          <!-- Absent Tab (Lazy Loaded — Audit 8.2) -->
          <v-window-item value="absent">
            <v-card flat>
              <v-card-text>
                <v-alert v-if="absentError" type="error" variant="tonal" class="mb-4">
                  <div class="d-flex align-center justify-space-between flex-wrap ga-2">
                    <span>{{ absentError }}</span>
                    <v-btn size="small" color="error" variant="outlined" @click="fetchAbsent(markDate)">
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
                  table-name="absent_members"
                />

                <v-alert v-else-if="hasLoadedAbsent && !absentError" type="info" variant="tonal">
                  No absentee records found for {{ markDate }}.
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
import { ref, onMounted, watch, nextTick } from 'vue'
import ReportDataTable from '~/components/ReportDataTable.vue'

definePageMeta({
  middleware: ['auth', 'role'],
  allowedRoles: ['super_admin', 'secretary', 'usher'],
})

useHead({
  title: 'Mark Attendance | Osu COC Admin',
})

const client = useSupabaseClient()

const numberInputRef = ref(null)
const churchNumber = ref('')
const loading = ref(false)
const responseMessage = ref('')
const lastMarkedDetail = ref('')
const responseType = ref('success')

const markDate = ref(new Date().toISOString().slice(0, 10))
const serviceType = ref('sunday')
const serviceTypeOptions = [
  { title: 'Sunday Worship', value: 'sunday' },
  { title: 'Wednesday Bible Class', value: 'midweek_wed' },
  { title: 'Friday Prayer', value: 'midweek_fri' },
  { title: 'Special Service', value: 'special' },
]

// Quick Name / Old-Number Search state
const memberSearchQuery = ref('')
const selectedLookupMember = ref(null)
const lookupMembers = ref([])
const lookupLoading = ref(false)
let searchDebounceTimer = null

// Report tab states (separated to eliminate false-empty flash & lazy-load absentees)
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

const getNextIsoDate = (dateStr) => {
  const [y, m, d] = dateStr.split('-').map(Number)
  const dt = new Date(Date.UTC(y, m - 1, d + 1))
  return dt.toISOString().slice(0, 10)
}

const focusNumberInput = () => {
  nextTick(() => {
    const el = numberInputRef.value?.$el?.querySelector('input')
    if (el) el.focus()
  })
}

watch(memberSearchQuery, (val) => {
  if (searchDebounceTimer) clearTimeout(searchDebounceTimer)
  const q = (val || '').trim()
  if (q.length < 2) {
    lookupMembers.value = []
    return
  }

  searchDebounceTimer = setTimeout(async () => {
    lookupLoading.value = true
    try {
      const { data, error } = await client.rpc('search_members_for_attendance', {
        search_query: q,
      })
      if (error) {
        // Fallback if RPC not pushed yet
        const { data: fallbackRows } = await client
          .from('church_members')
          .select('"Church Number", "Full Name"')
          .ilike('Full Name', `%${q}%`)
          .limit(15)
        lookupMembers.value = (fallbackRows || []).map((r) => ({
          church_number: r['Church Number'],
          old_church_number: null,
          full_name: r['Full Name'],
          displayLabel: `${r['Full Name']} (#${r['Church Number']})`,
        }))
      } else {
        lookupMembers.value = (data || []).map((r) => ({
          ...r,
          displayLabel: r.old_church_number
            ? `${r.full_name} — #${r.church_number} (was #${r.old_church_number})`
            : `${r.full_name} — #${r.church_number}`,
        }))
      }
    } catch (err) {
      console.error('Member search error:', err)
    } finally {
      lookupLoading.value = false
    }
  }, 250)
})

const onSelectLookupMember = (member) => {
  if (!member || !member.church_number) return
  churchNumber.value = String(member.church_number)
  selectedLookupMember.value = null
  memberSearchQuery.value = ''
  focusNumberInput()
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
    await fetchAbsent(markDate.value)
  } else {
    await fetchPresent(markDate.value)
  }
}

const submitAttendance = async () => {
  const inputVal = (churchNumber.value || '').trim()
  if (!inputVal) return

  loading.value = true
  responseMessage.value = ''
  lastMarkedDetail.value = ''

  try {
    let rpcRes = await client.rpc('mark_attendance', {
      member_church_number: inputVal,
      target_date: markDate.value,
      p_service_type: serviceType.value,
    })

    // Graceful fallback if DB still runs legacy 2-arg mark_attendance
    if (rpcRes.error && rpcRes.error.message && rpcRes.error.message.includes('p_service_type')) {
      rpcRes = await client.rpc('mark_attendance', {
        member_church_number: inputVal,
        target_date: markDate.value,
      })
    }

    if (rpcRes.error) throw rpcRes.error
    const payload = rpcRes.data

    if (payload && typeof payload === 'object') {
      if (payload.status === 'marked' || payload.ok === true) {
        responseType.value = 'success'
        responseMessage.value = payload.message || `Marked: ${payload.member_name} (#${payload.church_number})`
        lastMarkedDetail.value =
          payload.matched_via === 'old'
            ? `Matched via legacy number #${payload.old_church_number} → current #${payload.church_number}`
            : ''
        churchNumber.value = ''
        absentStale.value = true
        await fetchPresent(markDate.value)
      } else if (payload.status === 'already_exists') {
        responseType.value = 'warning'
        responseMessage.value = payload.message || 'Member is already marked present for this date.'
        churchNumber.value = ''
      } else {
        responseType.value = 'error'
        responseMessage.value = payload.message || `Member not found for "${inputVal}".`
      }
    } else if (typeof payload === 'string') {
      // Legacy text-response fallback
      if (payload.startsWith('Success')) {
        responseType.value = 'success'
        churchNumber.value = ''
        absentStale.value = true
        await fetchPresent(markDate.value)
      } else {
        responseType.value = 'warning'
      }
      responseMessage.value = payload
    }
  } catch (err) {
    console.error('Error marking attendance:', err)
    responseType.value = 'error'
    if (err?.message && (err.message.includes('JWT') || err.message.includes('session'))) {
      responseMessage.value = 'Your session has expired. Please log in again.'
      setTimeout(() => navigateTo('/login'), 2000)
    } else {
      responseMessage.value = `Error: ${err?.message || 'Unable to mark attendance.'}`
    }
  } finally {
    loading.value = false
    focusNumberInput()
  }
}

const handleDelete = async (item) => {
  if (!confirm('Are you sure you want to remove this attendance record?')) return

  const rawMemberId = item['Church Number'] ?? item.church_member_church_number ?? item.church_number
  const memberId = rawMemberId !== undefined && rawMemberId !== null ? String(rawMemberId) : null

  presentLoading.value = true
  responseMessage.value = ''
  lastMarkedDetail.value = ''

  try {
    let query = client.from('attendance').delete()

    if (memberId) {
      // Audit 8.3: Half-open UTC bounds so 23:59:59.xxx records are never missed
      const targetDate = markDate.value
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
    await fetchPresent(markDate.value)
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

watch(markDate, (newDate) => {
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
    fetchAbsent(markDate.value)
  }
})

onMounted(() => {
  fetchPresent(markDate.value)
})
</script>
