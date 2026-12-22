<template>
  <v-container fluid>
    <!-- Header -->
    <v-row align="center" class="mb-2">
      <v-col>
        <h1 class="text-h4">Benevolence &amp; Member Outreach CRM</h1>
        <p class="text-subtitle-1 text-medium-emphasis">
          Track members absent 2+ consecutive Sundays, Aged &amp; Sick care across all 4 zones, and log calls or home visits.
        </p>
      </v-col>
      <v-col cols="auto" class="d-flex flex-wrap ga-2">
        <v-btn
          v-if="canWrite"
          color="primary"
          prepend-icon="mdi-radar"
          :loading="syncing"
          @click="runAbsenteeScan"
        >
          Scan Absentees
        </v-btn>
        <v-btn
          v-if="canWrite"
          variant="outlined"
          prepend-icon="mdi-map-marker-check-outline"
          :loading="mappingZones"
          @click="runAutoZoneMap"
        >
          Auto-Map Zones
        </v-btn>
        <v-btn
          v-if="canWrite"
          color="orange-darken-2"
          variant="tonal"
          prepend-icon="mdi-account-plus-outline"
          @click="manualDialog = true"
        >
          New Care Case
        </v-btn>
        <v-btn
          color="success"
          variant="tonal"
          prepend-icon="mdi-whatsapp"
          :disabled="filteredCases.length === 0"
          @click="copyZoneWhatsAppList"
        >
          Copy Zone List
        </v-btn>
      </v-col>
    </v-row>

    <!-- Feedback -->
    <v-alert
      v-if="feedbackMessage"
      :type="feedbackType"
      variant="tonal"
      class="mb-4"
      closable
      @click:close="feedbackMessage = ''"
    >
      {{ feedbackMessage }}
    </v-alert>

    <!-- Error -->
    <v-alert v-if="loadError" type="error" variant="tonal" class="mb-4">
      <div class="d-flex align-center justify-space-between flex-wrap ga-2">
        <span>{{ loadError }}</span>
        <v-btn size="small" color="error" variant="outlined" @click="loadCases">Retry</v-btn>
      </div>
    </v-alert>

    <!-- Zone Filter Tabs (PM-D4: all 4 zones visible, default to own zone) -->
    <v-tabs v-model="selectedZone" color="primary" class="mb-3" show-arrows>
      <v-tab :value="0">
        All 4 Zones
        <v-chip size="x-small" class="ml-2" variant="tonal">{{ openCaseCountByZone(0) }}</v-chip>
      </v-tab>
      <v-tab v-for="z in zones" :key="z.id" :value="z.id">
        Zone {{ z.id }}
        <v-chip size="x-small" class="ml-2" variant="tonal">{{ openCaseCountByZone(z.id) }}</v-chip>
      </v-tab>
      <v-tab :value="-1">
        Unassigned Zone
        <v-chip size="x-small" class="ml-2" variant="tonal">{{ openCaseCountByZone(-1) }}</v-chip>
      </v-tab>
    </v-tabs>

    <!-- Filter Bar -->
    <v-row dense align="center" class="mb-4">
      <v-col cols="12" sm="5" md="4">
        <v-text-field
          v-model="search"
          label="Search member, church #, phone, or address"
          prepend-inner-icon="mdi-magnify"
          variant="outlined"
          density="compact"
          clearable
          hide-details
        />
      </v-col>
      <v-col cols="6" sm="4" md="3">
        <v-select
          v-model="statusFilter"
          :items="statusFilterOptions"
          label="Status"
          variant="outlined"
          density="compact"
          hide-details
        />
      </v-col>
      <v-col cols="6" sm="3" md="3">
        <v-select
          v-model="reasonFilter"
          :items="reasonFilterOptions"
          label="Category"
          variant="outlined"
          density="compact"
          hide-details
        />
      </v-col>
    </v-row>

    <!-- Loading -->
    <v-card v-if="loading && !hasLoaded" variant="outlined" class="pa-8 text-center">
      <v-progress-circular indeterminate color="primary" class="mb-3" />
      <div class="text-body-2 text-medium-emphasis">Loading Benevolence care cases...</div>
    </v-card>

    <!-- Empty -->
    <v-alert
      v-else-if="hasLoaded && !loadError && filteredCases.length === 0"
      type="info"
      variant="tonal"
    >
      No outreach cases match the current filters. Click <strong>Scan Absentees</strong> to flag members absent 2+ consecutive Sundays.
    </v-alert>

    <!-- Cases Table -->
    <v-card v-else variant="outlined">
      <v-table density="comfortable">
        <thead>
          <tr>
            <th>Member</th>
            <th>Zone</th>
            <th>Reason / Missed</th>
            <th>Status</th>
            <th>Last Seen</th>
            <th class="text-right">Care Actions</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="c in filteredCases" :key="c.id">
            <td>
              <div class="font-weight-medium">
                {{ c.member_name }}
                <span v-if="c.church_number" class="text-caption text-medium-emphasis">(#{{ c.church_number }})</span>
              </div>
              <div class="text-caption text-medium-emphasis">
                {{ c.phone || 'No phone' }}
                <span v-if="c.address"> · {{ c.address }}</span>
              </div>
            </td>
            <td>
              <v-chip size="small" variant="tonal" color="indigo">
                {{ c.zone_id ? `Zone ${c.zone_id}` : 'Unassigned' }}
              </v-chip>
            </td>
            <td>
              <v-chip :color="priorityColor(c.priority)" size="x-small" variant="flat" class="mr-1">
                {{ c.priority }}
              </v-chip>
              <span class="text-body-2">{{ reasonLabel(c.trigger_reason, c.consecutive_missed) }}</span>
            </td>
            <td>
              <v-chip :color="caseStatusColor(c.status)" size="small" variant="tonal">
                {{ c.status }}
              </v-chip>
            </td>
            <td class="text-body-2">{{ c.last_seen_date || '—' }}</td>
            <td class="text-right">
              <div class="d-inline-flex ga-1 align-center">
                <v-btn
                  v-if="telHref(c.phone)"
                  size="small"
                  variant="tonal"
                  color="primary"
                  icon="mdi-phone"
                  :href="telHref(c.phone)"
                  title="Call member"
                />
                <v-btn
                  v-if="waHref(c)"
                  size="small"
                  variant="tonal"
                  color="success"
                  icon="mdi-whatsapp"
                  :href="waHref(c)"
                  target="_blank"
                  rel="noopener"
                  title="WhatsApp check-in"
                />
                <v-btn
                  v-if="canWrite"
                  size="small"
                  color="primary"
                  variant="outlined"
                  @click="openCaseDetail(c)"
                >
                  Log Care
                </v-btn>
              </div>
            </td>
          </tr>
        </tbody>
      </v-table>
    </v-card>

    <!-- Case Detail & Log Follow-Up Dialog -->
    <v-dialog v-model="caseDialog" max-width="620">
      <v-card v-if="activeCase">
        <v-card-title class="text-h6">
          {{ activeCase.member_name }}
          <span v-if="activeCase.church_number" class="text-subtitle-2 text-medium-emphasis">(#{{ activeCase.church_number }})</span>
        </v-card-title>
        <v-card-subtitle>
          {{ activeCase.phone || 'No phone on file' }} · {{ activeCase.address || 'No address on file' }}
        </v-card-subtitle>
        <v-card-text>
          <v-row dense class="mb-3">
            <v-col cols="12" sm="6">
              <v-select
                v-model="logForm.newStatus"
                :items="['flagged', 'assigned', 'contacted', 'visited', 'returned', 'closed']"
                label="Case Status"
                variant="outlined"
                density="compact"
              />
            </v-col>
            <v-col cols="12" sm="6">
              <v-select
                v-model="logForm.zone_id"
                :items="zoneSelectOptions"
                item-title="label"
                item-value="value"
                label="Benevolence Zone"
                variant="outlined"
                density="compact"
                clearable
              />
            </v-col>
          </v-row>

          <v-divider class="mb-3" />
          <div class="text-subtitle-2 font-weight-bold mb-2">Log Call / Visit Outcome</div>

          <v-row dense>
            <v-col cols="12" sm="6">
              <v-select
                v-model="logForm.channel"
                :items="channelOptions"
                item-title="label"
                item-value="value"
                label="Contact Channel"
                variant="outlined"
                density="compact"
              />
            </v-col>
            <v-col cols="12" sm="6">
              <v-select
                v-model="logForm.outcome"
                :items="outcomeOptions"
                item-title="label"
                item-value="value"
                label="Outcome"
                variant="outlined"
                density="compact"
              />
            </v-col>
            <v-col cols="12">
              <v-textarea
                v-model="logForm.notes"
                label="Care Notes / Prayer Requests / Follow-Up Details"
                variant="outlined"
                rows="2"
                density="compact"
              />
            </v-col>
            <v-col cols="12" sm="6">
              <v-text-field
                v-model="logForm.follow_up_date"
                label="Next Follow-Up Date (optional)"
                type="date"
                variant="outlined"
                density="compact"
              />
            </v-col>
          </v-row>

          <!-- Timeline -->
          <div v-if="caseLogs.length > 0" class="mt-4">
            <div class="text-subtitle-2 font-weight-bold mb-2">Follow-Up History ({{ caseLogs.length }})</div>
            <v-list density="compact" class="border rounded">
              <v-list-item v-for="l in caseLogs" :key="l.id">
                <v-list-item-title class="text-body-2 font-weight-medium">
                  {{ l.channel }} → {{ l.outcome }}
                  <span class="text-caption text-medium-emphasis ml-2">{{ (l.created_at || '').slice(0, 10) }}</span>
                </v-list-item-title>
                <v-list-item-subtitle v-if="l.notes">{{ l.notes }}</v-list-item-subtitle>
              </v-list-item>
            </v-list>
          </div>
        </v-card-text>
        <v-card-actions>
          <v-spacer />
          <v-btn variant="text" :disabled="savingCase" @click="caseDialog = false">Close</v-btn>
          <v-btn color="primary" :loading="savingCase" @click="saveCareLog">Save Follow-Up</v-btn>
        </v-card-actions>
      </v-card>
    </v-dialog>

    <!-- Manual Care Case Dialog (Aged / Sick / Pastoral Referral) -->
    <v-dialog v-model="manualDialog" max-width="520">
      <v-card>
        <v-card-title class="text-h6">Open Manual Care Case</v-card-title>
        <v-card-text>
          <v-autocomplete
            v-model="manualForm.member_id"
            :items="memberOptions"
            item-title="label"
            item-value="id"
            label="Select Member"
            variant="outlined"
            density="comfortable"
            class="mb-3"
          />
          <v-select
            v-model="manualForm.trigger_reason"
            :items="manualReasonOptions"
            item-title="label"
            item-value="value"
            label="Care Type"
            variant="outlined"
            density="comfortable"
            class="mb-3"
          />
          <v-select
            v-model="manualForm.priority"
            :items="['normal', 'high', 'urgent']"
            label="Priority"
            variant="outlined"
            density="comfortable"
            class="mb-3"
          />
          <v-textarea
            v-model="manualForm.notes"
            label="Notes"
            variant="outlined"
            rows="2"
          />
        </v-card-text>
        <v-card-actions>
          <v-spacer />
          <v-btn variant="text" :disabled="savingCase" @click="manualDialog = false">Cancel</v-btn>
          <v-btn color="primary" :loading="savingCase" :disabled="!manualForm.member_id" @click="createManualCase">
            Create Case
          </v-btn>
        </v-card-actions>
      </v-card>
    </v-dialog>
  </v-container>
</template>

<script setup>
import { ref, computed, onMounted } from 'vue'
import { normalizeGhanaPhone } from '~/composables/useRosterFormatters'

definePageMeta({
  middleware: ['auth', 'role'],
  allowedRoles: ['super_admin', 'secretary', 'visitation_lead', 'ministry_leader'],
})

useHead({
  title: 'Benevolence Outreach CRM | Osu COC Admin',
})

const client = useSupabaseClient()
const user = useSupabaseUser()
const { profile, hasRole } = useUserRole()

const canWrite = computed(() => hasRole(['super_admin', 'secretary', 'visitation_lead']))

const zones = ref([])
const cases = ref([])
const memberOptions = ref([])
const loading = ref(true)
const hasLoaded = ref(false)
const loadError = ref('')
const syncing = ref(false)
const mappingZones = ref(false)
const feedbackMessage = ref('')
const feedbackType = ref('success')

const selectedZone = ref(0)
const search = ref('')
const statusFilter = ref('open')
const reasonFilter = ref('all')

const caseDialog = ref(false)
const activeCase = ref(null)
const caseLogs = ref([])
const savingCase = ref(false)
const logForm = ref({
  newStatus: 'contacted',
  zone_id: null,
  channel: 'call',
  outcome: 'reached_well',
  notes: '',
  follow_up_date: '',
})

const manualDialog = ref(false)
const manualForm = ref({
  member_id: null,
  trigger_reason: 'sick_care',
  priority: 'high',
  notes: '',
})

const statusFilterOptions = [
  { title: 'All Open Cases', value: 'open' },
  { title: 'Flagged', value: 'flagged' },
  { title: 'Assigned', value: 'assigned' },
  { title: 'Contacted', value: 'contacted' },
  { title: 'Visited', value: 'visited' },
  { title: 'Returned', value: 'returned' },
  { title: 'Closed', value: 'closed' },
  { title: 'All Statuses', value: 'all' },
]

const reasonFilterOptions = [
  { title: 'All Categories', value: 'all' },
  { title: '2+ Missed Sundays', value: 'missed_2_consecutive' },
  { title: 'Aged Quarterly Care', value: 'aged_quarterly' },
  { title: 'Sick Care', value: 'sick_care' },
  { title: 'Manual Referral', value: 'manual_referral' },
]

const manualReasonOptions = [
  { value: 'sick_care', label: 'Sick / Hospital Care' },
  { value: 'aged_quarterly', label: 'Aged Member Quarterly Visit' },
  { value: 'manual_referral', label: 'Pastoral / Family Follow-Up Referral' },
]

const channelOptions = [
  { value: 'call', label: 'Phone Call' },
  { value: 'whatsapp', label: 'WhatsApp' },
  { value: 'home_visit', label: 'Home Visit' },
  { value: 'church_followup', label: 'In-Church Follow-Up' },
]

const outcomeOptions = [
  { value: 'reached_well', label: 'Reached — Doing Well' },
  { value: 'sick', label: 'Sick / Needs Care Visit' },
  { value: 'travelled', label: 'Travelled / Temporarily Away' },
  { value: 'needs_prayer', label: 'Needs Prayer Support' },
  { value: 'financial_need', label: 'Needs Benevolence Support' },
  { value: 'no_answer', label: 'No Answer — Retry' },
  { value: 'returned_to_church', label: 'Returned to Church' },
]

const zoneSelectOptions = computed(() => zones.value.map((z) => ({ value: z.id, label: z.name })))

const priorityColor = (p) => (p === 'urgent' ? 'error' : p === 'high' ? 'warning' : 'blue-grey')
const caseStatusColor = (s) => {
  if (s === 'returned' || s === 'closed') return 'success'
  if (s === 'visited' || s === 'contacted') return 'info'
  return 'warning'
}

const reasonLabel = (reason, missed) => {
  if (reason === 'missed_2_consecutive') return `Missed ${missed || 2}+ Sundays`
  if (reason === 'aged_quarterly') return 'Aged Quarterly Visit'
  if (reason === 'sick_care') return 'Sick Care'
  if (reason === 'manual_referral') return 'Pastoral Referral'
  return reason
}

const telHref = (phone) => {
  const digits = normalizeGhanaPhone(phone)
  return digits ? `tel:+${digits}` : ''
}

const waHref = (c) => {
  const digits = normalizeGhanaPhone(c.phone)
  if (!digits) return ''
  const first = (c.member_name || 'Friend').split(' ')[0]
  const text = encodeURIComponent(
    `Hello ${first}, greetings from the Benevolence & Visitation Team at Church of Christ, Osu! We missed seeing you recently and wanted to check in on how you and your family are doing.`
  )
  return `https://wa.me/${digits}?text=${text}`
}

const openCaseCountByZone = (zId) => {
  return cases.value.filter((c) => {
    const isOpen = c.status !== 'returned' && c.status !== 'closed'
    if (!isOpen) return false
    if (zId === 0) return true
    if (zId === -1) return !c.zone_id
    return c.zone_id === zId
  }).length
}

const filteredCases = computed(() => {
  const q = (search.value || '').trim().toLowerCase()
  return cases.value.filter((c) => {
    if (selectedZone.value === -1 && c.zone_id) return false
    if (selectedZone.value > 0 && c.zone_id !== selectedZone.value) return false

    if (statusFilter.value === 'open') {
      if (c.status === 'returned' || c.status === 'closed') return false
    } else if (statusFilter.value !== 'all' && c.status !== statusFilter.value) {
      return false
    }

    if (reasonFilter.value !== 'all' && c.trigger_reason !== reasonFilter.value) return false

    if (!q) return true
    return (
      (c.member_name || '').toLowerCase().includes(q) ||
      String(c.church_number || '').toLowerCase().includes(q) ||
      (c.phone || '').toLowerCase().includes(q) ||
      (c.address || '').toLowerCase().includes(q)
    )
  })
})

const loadCases = async () => {
  loading.value = true
  loadError.value = ''
  try {
    const [zonesRes, casesRes, membersRes] = await Promise.all([
      client.from('zones').select('*').order('id', { ascending: true }),
      client
        .from('outreach_cases')
        .select('*, church_members(id, "Church Number", "Full Name", "Phone / Contact numbers", "Residential Address (location, Hse. No., Popular locations) or ", zone_id)')
        .order('priority', { ascending: false })
        .order('opened_at', { ascending: false })
        .limit(400),
      client
        .from('church_members')
        .select('id, "Church Number", "Full Name", zone_id')
        .eq('is_member_deceased', false)
        .order('Full Name', { ascending: true })
        .limit(500),
    ])

    if (zonesRes.error) throw zonesRes.error
    if (casesRes.error) throw casesRes.error

    zones.value = zonesRes.data || []
    cases.value = (casesRes.data || []).map((row) => ({
      ...row,
      member_name: row.church_members?.['Full Name'] || `Member #${row.member_id}`,
      church_number: row.church_members?.['Church Number'] || '',
      phone: row.church_members?.['Phone / Contact numbers'] || '',
      address: row.church_members?.['Residential Address (location, Hse. No., Popular locations) or '] || '',
      zone_id: row.zone_id ?? row.church_members?.zone_id ?? null,
    }))
    memberOptions.value = (membersRes.data || []).map((m) => ({
      id: m.id,
      zone_id: m.zone_id,
      label: m['Church Number'] ? `${m['Full Name']} (#${m['Church Number']})` : m['Full Name'],
    }))
    hasLoaded.value = true
  } catch (err) {
    console.error('Error loading outreach cases:', err)
    loadError.value = err?.message || 'Failed to load outreach cases.'
  } finally {
    loading.value = false
  }
}

const runAbsenteeScan = async () => {
  syncing.value = true
  feedbackMessage.value = ''
  try {
    const { data, error } = await client.rpc('sync_absentee_outreach_cases')
    if (error) throw error
    feedbackType.value = 'success'
    feedbackMessage.value =
      data?.message ||
      `Absentee scan complete (latest Sunday: ${data?.latest_sunday || '—'}): ${data?.opened || 0} new cases flagged, ${data?.updated || 0} updated, ${data?.returned || 0} marked returned.`
    await loadCases()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Absentee scan failed: ${err?.message || 'Unknown error'}`
  } finally {
    syncing.value = false
  }
}

const runAutoZoneMap = async () => {
  mappingZones.value = true
  feedbackMessage.value = ''
  try {
    const { data, error } = await client.rpc('auto_assign_member_zones')
    if (error) throw error
    feedbackType.value = 'success'
    feedbackMessage.value = `Auto-mapped ${data?.total_mapped || 0} member addresses to Zones 1–4 (Z1: ${data?.zone_1 || 0}, Z2: ${data?.zone_2 || 0}, Z3: ${data?.zone_3 || 0}, Z4: ${data?.zone_4 || 0}).`
    await loadCases()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Zone mapping failed: ${err?.message || 'Unknown error'}`
  } finally {
    mappingZones.value = false
  }
}

const openCaseDetail = async (c) => {
  activeCase.value = c
  logForm.value = {
    newStatus: c.status === 'flagged' ? 'contacted' : c.status,
    zone_id: c.zone_id || null,
    channel: 'call',
    outcome: 'reached_well',
    notes: '',
    follow_up_date: '',
  }
  caseLogs.value = []
  caseDialog.value = true

  const { data } = await client
    .from('outreach_logs')
    .select('*')
    .eq('case_id', c.id)
    .order('created_at', { ascending: false })
  caseLogs.value = data || []
}

const saveCareLog = async () => {
  if (!activeCase.value) return
  savingCase.value = true
  try {
    const { error: logErr } = await client.from('outreach_logs').insert({
      case_id: activeCase.value.id,
      logged_by: user.value?.id || null,
      channel: logForm.value.channel,
      outcome: logForm.value.outcome,
      notes: logForm.value.notes.trim() || null,
      follow_up_date: logForm.value.follow_up_date || null,
    })
    if (logErr) throw logErr

    const finalStatus =
      logForm.value.outcome === 'returned_to_church' ? 'returned' : logForm.value.newStatus
    const { error: upErr } = await client
      .from('outreach_cases')
      .update({
        status: finalStatus,
        zone_id: logForm.value.zone_id || null,
        resolved_at: finalStatus === 'returned' || finalStatus === 'closed' ? new Date().toISOString() : null,
        updated_at: new Date().toISOString(),
      })
      .eq('id', activeCase.value.id)
    if (upErr) throw upErr

    // Also update member's zone_id if set
    if (logForm.value.zone_id) {
      await client
        .from('church_members')
        .update({ zone_id: logForm.value.zone_id })
        .eq('id', activeCase.value.member_id)
    }

    caseDialog.value = false
    feedbackType.value = 'success'
    feedbackMessage.value = `Logged care update for ${activeCase.value.member_name}.`
    await loadCases()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to save care log: ${err?.message || 'Unknown error'}`
  } finally {
    savingCase.value = false
  }
}

const createManualCase = async () => {
  if (!manualForm.value.member_id) return
  savingCase.value = true
  try {
    const member = memberOptions.value.find((m) => m.id === manualForm.value.member_id)
    const { error } = await client.from('outreach_cases').insert({
      member_id: manualForm.value.member_id,
      zone_id: member?.zone_id || null,
      trigger_reason: manualForm.value.trigger_reason,
      priority: manualForm.value.priority,
      status: 'flagged',
      notes: manualForm.value.notes.trim() || null,
    })
    if (error) throw error
    manualDialog.value = false
    manualForm.value = { member_id: null, trigger_reason: 'sick_care', priority: 'high', notes: '' }
    feedbackType.value = 'success'
    feedbackMessage.value = 'Care case opened.'
    await loadCases()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = err?.message || 'Failed to open care case (member may already have an open case).'
  } finally {
    savingCase.value = false
  }
}

const copyZoneWhatsAppList = async () => {
  const zLabel =
    selectedZone.value === 0
      ? 'All 4 Zones'
      : selectedZone.value === -1
        ? 'Unassigned Zone'
        : `Zone ${selectedZone.value}`
  const lines = [
    `*OSU COC BENEVOLENCE & VISITATION — ${zLabel.toUpperCase()}*`,
    `_${filteredCases.value.length} member(s) for follow-up:_`,
    '',
  ]
  for (const c of filteredCases.value.slice(0, 40)) {
    lines.push(
      `• *${c.member_name}*${c.church_number ? ` (#${c.church_number})` : ''} — ${c.phone || 'No phone'} (${reasonLabel(c.trigger_reason, c.consecutive_missed)})`
    )
  }
  try {
    await navigator.clipboard.writeText(lines.join('\n'))
    feedbackType.value = 'success'
    feedbackMessage.value = `Copied ${zLabel} WhatsApp follow-up list to clipboard.`
  } catch {
    feedbackType.value = 'info'
    feedbackMessage.value = 'Clipboard unavailable on this browser.'
  }
}

onMounted(async () => {
  if (profile.value?.zone_id) {
    selectedZone.value = profile.value.zone_id
  }
  await loadCases()
})
</script>
