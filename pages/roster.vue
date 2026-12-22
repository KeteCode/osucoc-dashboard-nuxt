<template>
  <v-container fluid>
    <!-- Header -->
    <v-row align="center" class="mb-2">
      <v-col>
        <h1 class="text-h4">Order of Worship &amp; 52-Week Roster</h1>
        <p class="text-subtitle-1 text-medium-emphasis">
          Plan Sunday &amp; midweek officiators, detect role clashes, export the official Sunday bulletin for WhatsApp, and feed OpenLP Studio.
        </p>
      </v-col>
      <v-col cols="auto" class="d-flex flex-wrap ga-2">
        <v-btn
          variant="outlined"
          prepend-icon="mdi-refresh"
          :loading="listLoading"
          @click="loadRosters"
        >
          Refresh
        </v-btn>
        <v-btn
          v-if="canEdit"
          color="primary"
          prepend-icon="mdi-calendar-plus"
          @click="openNewRosterDialog"
        >
          New Service Roster
        </v-btn>
      </v-col>
    </v-row>

    <!-- Feedback Alert -->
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

    <!-- Error State -->
    <v-alert v-if="loadError" type="error" variant="tonal" class="mb-4">
      <div class="d-flex align-center justify-space-between flex-wrap ga-2">
        <span>{{ loadError }}</span>
        <v-btn size="small" color="error" variant="outlined" @click="loadRosters">Retry</v-btn>
      </div>
    </v-alert>

    <v-row>
      <!-- Left Column: Service Schedule List -->
      <v-col cols="12" md="4" lg="3">
        <v-card variant="outlined">
          <v-card-title class="d-flex align-center justify-space-between text-subtitle-1 font-weight-bold">
            <span>Services ({{ rosters.length }})</span>
            <v-select
              v-model="typeFilter"
              :items="typeFilterItems"
              density="compact"
              variant="outlined"
              hide-details
              style="max-width: 145px"
            />
          </v-card-title>
          <v-divider />

          <div v-if="listLoading && !hasLoadedList" class="pa-6 text-center">
            <v-progress-circular indeterminate color="primary" />
          </div>

          <div v-else-if="filteredRosters.length === 0" class="pa-5 text-center text-body-2 text-medium-emphasis">
            No service rosters yet.
            <div v-if="canEdit" class="mt-3">
              <v-btn size="small" color="primary" @click="openNewRosterDialog">
                Create Next Sunday
              </v-btn>
            </div>
          </div>

          <v-list v-else density="compact" nav class="pa-1" style="max-height: 70vh; overflow-y: auto">
            <v-list-item
              v-for="r in filteredRosters"
              :key="r.id"
              :active="selectedRoster?.id === r.id"
              color="primary"
              rounded="lg"
              class="mb-1"
              @click="selectRoster(r)"
            >
              <v-list-item-title class="font-weight-medium">
                {{ formatOrdinalDate(r.service_date) }}
              </v-list-item-title>
              <v-list-item-subtitle class="d-flex align-center ga-1 mt-1">
                <v-chip :color="serviceMeta(r.service_type).color" size="x-small" variant="tonal">
                  {{ serviceMeta(r.service_type).label }}
                </v-chip>
                <v-chip :color="statusColor(r.status)" size="x-small" variant="flat">
                  {{ r.status }}
                </v-chip>
              </v-list-item-subtitle>
            </v-list-item>
          </v-list>
        </v-card>
      </v-col>

      <!-- Right Column: Selected Roster Workspace -->
      <v-col cols="12" md="8" lg="9">
        <v-card v-if="!selectedRoster" variant="outlined" class="pa-8 text-center">
          <v-icon icon="mdi-format-list-bulleted-square" size="56" color="primary" class="mb-3" />
          <h2 class="text-h6 mb-2">Select or Create a Service Roster</h2>
          <p class="text-body-2 text-medium-emphasis mb-4">
            Create Sunday Worship, Wednesday Bible Class, or Friday Prayer rosters with automatic clash checks and printable WhatsApp bulletins.
          </p>
          <v-btn v-if="canEdit" color="primary" prepend-icon="mdi-calendar-plus" @click="openNewRosterDialog">
            Create Sunday Roster
          </v-btn>
        </v-card>

        <template v-else>
          <!-- Clash Detection Banner -->
          <v-alert
            v-for="(clash, idx) in clashes"
            :key="idx"
            :type="clash.severity === 'error' ? 'error' : 'warning'"
            variant="tonal"
            border="start"
            class="mb-3"
          >
            <strong>{{ clash.severity === 'error' ? 'Clash Error:' : 'Double-Duty Warning:' }}</strong>
            {{ clash.message }}
          </v-alert>

          <v-card variant="outlined">
            <!-- Roster Header Bar -->
            <v-card-title class="d-flex flex-wrap align-center justify-space-between ga-2 pa-4">
              <div>
                <div class="text-h6">{{ selectedRoster.title }}</div>
                <div class="text-caption text-medium-emphasis">
                  {{ serviceMeta(selectedRoster.service_type).label }} · {{ selectedRoster.service_date }}
                </div>
              </div>

              <div class="d-flex flex-wrap ga-2 align-center">
                <v-chip :color="statusColor(selectedRoster.status)" variant="flat" size="small">
                  {{ selectedRoster.status.toUpperCase() }}
                </v-chip>

                <v-btn
                  size="small"
                  variant="tonal"
                  color="success"
                  prepend-icon="mdi-whatsapp"
                  @click="copyWhatsAppBroadcast"
                >
                  Copy WhatsApp
                </v-btn>

                <v-btn
                  size="small"
                  variant="outlined"
                  prepend-icon="mdi-projector-screen-outline"
                  :loading="exportingOpenlp"
                  @click="exportOpenLpJson"
                >
                  OpenLP JSON
                </v-btn>

                <v-btn
                  v-if="canEdit"
                  size="small"
                  color="primary"
                  prepend-icon="mdi-content-save"
                  :loading="saving"
                  @click="saveAllChanges"
                >
                  Save
                </v-btn>

                <v-btn
                  v-if="canEdit && selectedRoster.status === 'draft'"
                  size="small"
                  color="success"
                  prepend-icon="mdi-publish"
                  :loading="saving"
                  :disabled="hasHardClash"
                  @click="publishRoster"
                >
                  Publish
                </v-btn>

                <v-btn
                  v-if="canDelete"
                  size="small"
                  icon="mdi-delete-outline"
                  variant="text"
                  color="error"
                  title="Delete roster"
                  @click="deleteRoster"
                />
              </div>
            </v-card-title>

            <v-divider />

            <v-tabs v-model="activeTab" color="primary">
              <v-tab value="pulpit">Pulpit Programme</v-tab>
              <v-tab value="operations">Operations, Media &amp; Songs</v-tab>
              <v-tab value="bulletin">Official Bulletin Preview</v-tab>
            </v-tabs>

            <v-divider />

            <div v-if="detailLoading" class="pa-8 text-center">
              <v-progress-circular indeterminate color="primary" />
            </div>

            <v-window v-else v-model="activeTab" class="pa-4">
              <!-- TAB 1: Pulpit Programme -->
              <v-window-item value="pulpit">
                <v-row dense class="mb-4">
                  <v-col cols="12" sm="6">
                    <v-text-field
                      v-model="rosterForm.title"
                      label="Bulletin Title"
                      variant="outlined"
                      density="compact"
                      :readonly="!canEdit"
                    />
                  </v-col>
                  <v-col cols="12" sm="6">
                    <v-text-field
                      v-model="rosterForm.sermon_title"
                      label="Sermon / Bible Class Topic"
                      variant="outlined"
                      density="compact"
                      :readonly="!canEdit"
                    />
                  </v-col>
                  <v-col cols="12" sm="6">
                    <v-text-field
                      v-model="rosterForm.scripture_reading"
                      label="Scripture Reading Text (e.g. Matthew 16:13-19)"
                      variant="outlined"
                      density="compact"
                      :readonly="!canEdit"
                    />
                  </v-col>
                  <v-col cols="12" sm="6">
                    <v-select
                      v-model="rosterForm.lords_supper_team"
                      :items="['Team A', 'Team B']"
                      label="Lord's Supper Serving Team"
                      variant="outlined"
                      density="compact"
                      clearable
                      :readonly="!canEdit"
                    />
                  </v-col>
                </v-row>

                <v-table density="comfortable" class="border rounded">
                  <thead>
                    <tr>
                      <th style="width: 24%">Programme Slot</th>
                      <th style="width: 30%">Assigned Personnel</th>
                      <th style="width: 20%">Phone (for WhatsApp)</th>
                      <th style="width: 14%">Status</th>
                      <th style="width: 12%" class="text-right">Remind</th>
                    </tr>
                  </thead>
                  <tbody>
                    <tr
                      v-for="row in pulpitRows"
                      :key="row.role_slot"
                      :class="{ 'bg-blue-lighten-5': row.highlight }"
                    >
                      <td class="font-weight-medium">
                        {{ row.label }}
                        <v-chip v-if="row.highlight" size="x-small" color="primary" variant="tonal" class="ml-1">
                          Key
                        </v-chip>
                      </td>
                      <td>
                        <v-combobox
                          v-model="row.assignee_name"
                          :items="memberDirectoryOptions"
                          item-title="label"
                          item-value="displayName"
                          :return-object="false"
                          density="compact"
                          variant="outlined"
                          hide-details
                          placeholder="e.g. Bro. Kwesi Sekyere"
                          :readonly="!canEdit"
                          @update:model-value="(val) => onAssigneePicked(row, val)"
                        />
                      </td>
                      <td>
                        <v-text-field
                          v-model="row.assignee_phone"
                          density="compact"
                          variant="outlined"
                          hide-details
                          placeholder="024..."
                          :readonly="!canEdit"
                        />
                      </td>
                      <td>
                        <v-select
                          v-model="row.confirmation_status"
                          :items="confirmationStatuses"
                          density="compact"
                          variant="outlined"
                          hide-details
                          :readonly="!canEdit"
                        />
                      </td>
                      <td class="text-right">
                        <v-btn
                          v-if="row.assignee_name && row.assignee_phone && buildRowWaUrl(row)"
                          size="small"
                          color="success"
                          variant="tonal"
                          icon="mdi-whatsapp"
                          :href="buildRowWaUrl(row)"
                          target="_blank"
                          rel="noopener"
                          title="Send individual WhatsApp reminder"
                          @click="logWhatsAppDirect(row)"
                        />
                        <span v-else class="text-caption text-medium-emphasis">—</span>
                      </td>
                    </tr>
                  </tbody>
                </v-table>
              </v-window-item>

              <!-- TAB 2: Operations, Media Crew & Planned Songs -->
              <v-window-item value="operations">
                <h3 class="text-subtitle-1 font-weight-bold mb-2">Media Booth &amp; Sunday Operations Crew</h3>
                <v-table density="comfortable" class="border rounded mb-6">
                  <thead>
                    <tr>
                      <th style="width: 28%">Operations Slot</th>
                      <th style="width: 30%">Assigned Operator</th>
                      <th style="width: 20%">Phone</th>
                      <th style="width: 12%">Status</th>
                      <th style="width: 10%" class="text-right">Remind</th>
                    </tr>
                  </thead>
                  <tbody>
                    <tr v-for="row in operationsRows" :key="row.role_slot">
                      <td class="font-weight-medium">{{ row.label }}</td>
                      <td>
                        <v-combobox
                          v-model="row.assignee_name"
                          :items="memberDirectoryOptions"
                          item-title="label"
                          item-value="displayName"
                          :return-object="false"
                          density="compact"
                          variant="outlined"
                          hide-details
                          placeholder="Operator name"
                          :readonly="!canEdit"
                          @update:model-value="(val) => onAssigneePicked(row, val)"
                        />
                      </td>
                      <td>
                        <v-text-field
                          v-model="row.assignee_phone"
                          density="compact"
                          variant="outlined"
                          hide-details
                          placeholder="024..."
                          :readonly="!canEdit"
                        />
                      </td>
                      <td>
                        <v-select
                          v-model="row.confirmation_status"
                          :items="confirmationStatuses"
                          density="compact"
                          variant="outlined"
                          hide-details
                          :readonly="!canEdit"
                        />
                      </td>
                      <td class="text-right">
                        <v-btn
                          v-if="row.assignee_name && row.assignee_phone && buildRowWaUrl(row)"
                          size="small"
                          color="success"
                          variant="tonal"
                          icon="mdi-whatsapp"
                          :href="buildRowWaUrl(row)"
                          target="_blank"
                          rel="noopener"
                          title="Send individual WhatsApp reminder"
                          @click="logWhatsAppDirect(row)"
                        />
                        <span v-else class="text-caption text-medium-emphasis">—</span>
                      </td>
                    </tr>
                  </tbody>
                </v-table>

                <!-- Songs List for OpenLP Studio -->
                <div class="d-flex align-center justify-space-between mb-2">
                  <h3 class="text-subtitle-1 font-weight-bold">Planned Songs (Exports to OpenLP Studio)</h3>
                  <v-btn
                    v-if="canEdit"
                    size="small"
                    variant="tonal"
                    color="primary"
                    prepend-icon="mdi-music-note-plus"
                    @click="addSongRow"
                  >
                    Add Song
                  </v-btn>
                </div>

                <v-alert v-if="rosterForm.songs_list.length === 0" type="info" variant="tonal" density="compact" class="mb-4">
                  No songs added yet. Add hymn numbers &amp; titles so the Media Booth can pull them straight into OpenLP Studio.
                </v-alert>

                <v-row v-for="(song, idx) in rosterForm.songs_list" :key="idx" dense class="mb-2" align="center">
                  <v-col cols="3" sm="2">
                    <v-text-field
                      v-model="song.number"
                      label="Hymn #"
                      density="compact"
                      variant="outlined"
                      hide-details
                      :readonly="!canEdit"
                    />
                  </v-col>
                  <v-col cols="7" sm="5">
                    <v-text-field
                      v-model="song.title"
                      label="Song Title"
                      density="compact"
                      variant="outlined"
                      hide-details
                      :readonly="!canEdit"
                    />
                  </v-col>
                  <v-col cols="10" sm="4">
                    <v-text-field
                      v-model="song.notes"
                      label="Moment (e.g. Before Sermon)"
                      density="compact"
                      variant="outlined"
                      hide-details
                      :readonly="!canEdit"
                    />
                  </v-col>
                  <v-col v-if="canEdit" cols="2" sm="1" class="text-right">
                    <v-btn icon="mdi-close" size="small" variant="text" color="error" @click="removeSongRow(idx)" />
                  </v-col>
                </v-row>

                <v-textarea
                  v-model="rosterForm.notes"
                  label="Service Notes / Special Instructions"
                  variant="outlined"
                  rows="2"
                  class="mt-4"
                  :readonly="!canEdit"
                />
              </v-window-item>

              <!-- TAB 3: Official Bulletin Preview & Export -->
              <v-window-item value="bulletin">
                <RosterBulletinPreview
                  :roster="previewRosterObj"
                  :assignments="allEditableRows"
                />
              </v-window-item>
            </v-window>
          </v-card>
        </template>
      </v-col>
    </v-row>

    <!-- New Service Roster Dialog -->
    <v-dialog v-model="newDialog" max-width="500">
      <v-card>
        <v-card-title class="text-h6">Create Service Roster</v-card-title>
        <v-card-text>
          <v-text-field
            v-model="newForm.service_date"
            label="Service Date"
            type="date"
            variant="outlined"
            density="comfortable"
            class="mb-3"
          />

          <v-select
            v-model="newForm.service_type"
            :items="serviceTypeOptions"
            item-title="label"
            item-value="value"
            label="Service Type"
            variant="outlined"
            density="comfortable"
            class="mb-3"
          />

          <v-text-field
            v-model="newForm.title"
            label="Bulletin Title"
            variant="outlined"
            density="comfortable"
            class="mb-3"
          />

          <v-checkbox
            v-if="rosters.length > 0"
            v-model="newForm.cloneOperationsFromLatest"
            label="Copy Media/Operations crew from most recent roster"
            density="compact"
            hide-details
          />
        </v-card-text>
        <v-card-actions>
          <v-spacer />
          <v-btn variant="text" :disabled="creating" @click="newDialog = false">Cancel</v-btn>
          <v-btn color="primary" :loading="creating" @click="createRoster">Create</v-btn>
        </v-card-actions>
      </v-card>
    </v-dialog>
  </v-container>
</template>

<script setup>
import { ref, computed, watch, onMounted } from 'vue'
import {
  ROSTER_SLOT_DEFS,
  SERVICE_TYPE_META,
  formatOrdinalDate,
  defaultRosterTitle,
  buildIndividualWhatsAppUrl,
  buildWhatsAppRosterBroadcast,
} from '~/composables/useRosterFormatters'

definePageMeta({
  middleware: ['auth', 'role'],
  allowedRoles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
})

useHead({
  title: 'Order of Worship & Roster | Osu COC Admin',
})

const client = useSupabaseClient()
const user = useSupabaseUser()
const { can, hasRole } = useUserRole()

const canEdit = computed(() => can('roster:edit'))
const canDelete = computed(() => hasRole(['super_admin', 'secretary']))

const rosters = ref([])
const selectedRoster = ref(null)
const listLoading = ref(true)
const hasLoadedList = ref(false)
const detailLoading = ref(false)
const loadError = ref('')
const feedbackMessage = ref('')
const feedbackType = ref('success')

const typeFilter = ref('all')
const activeTab = ref('pulpit')
const saving = ref(false)
const exportingOpenlp = ref(false)
const clashes = ref([])

const memberDirectory = ref([])
const rosterForm = ref({
  title: '',
  theme: '',
  sermon_title: '',
  scripture_reading: '',
  lords_supper_team: null,
  songs_list: [],
  notes: '',
})
const pulpitRows = ref([])
const operationsRows = ref([])

const newDialog = ref(false)
const creating = ref(false)
const getNextSundayIso = () => {
  const now = new Date()
  const day = now.getUTCDay()
  const add = day === 0 ? 7 : 7 - day
  const dt = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + add))
  return dt.toISOString().slice(0, 10)
}
const newForm = ref({
  service_date: getNextSundayIso(),
  service_type: 'sunday_worship',
  title: defaultRosterTitle(getNextSundayIso(), 'sunday_worship'),
  cloneOperationsFromLatest: true,
})

watch(
  () => [newForm.value.service_date, newForm.value.service_type],
  ([d, t]) => {
    if (d && t) {
      newForm.value.title = defaultRosterTitle(d, t)
    }
  }
)

const serviceTypeOptions = Object.entries(SERVICE_TYPE_META).map(([value, meta]) => ({
  value,
  label: meta.label,
}))

const typeFilterItems = [
  { title: 'All Types', value: 'all' },
  { title: 'Sundays', value: 'sunday_worship' },
  { title: 'Wed Bible', value: 'wed_bible_class' },
  { title: 'Fri Prayer', value: 'fri_prayer' },
  { title: 'Special', value: 'special_event' },
]

const confirmationStatuses = ['assigned', 'confirmed', 'swap_requested', 'declined']

const serviceMeta = (type) => SERVICE_TYPE_META[type] || SERVICE_TYPE_META.sunday_worship
const statusColor = (status) => {
  if (status === 'published') return 'success'
  if (status === 'completed') return 'blue-grey'
  return 'warning'
}

const filteredRosters = computed(() => {
  if (typeFilter.value === 'all') return rosters.value
  return rosters.value.filter((r) => r.service_type === typeFilter.value)
})

const memberDirectoryOptions = computed(() =>
  memberDirectory.value.map((m) => {
    const prefix = m.sex === 'F' ? 'Sis.' : 'Bro.'
    const displayName = `${prefix} ${m.fullName}`
    return {
      id: m.id,
      displayName,
      phone: m.phone || '',
      label: m.churchNumber ? `${displayName} (#${m.churchNumber})` : displayName,
    }
  })
)

const allEditableRows = computed(() => [...pulpitRows.value, ...operationsRows.value])
const hasHardClash = computed(() => clashes.value.some((c) => c.severity === 'error'))
const previewRosterObj = computed(() => ({
  ...(selectedRoster.value || {}),
  ...rosterForm.value,
}))

const onAssigneePicked = (row, val) => {
  if (!val) {
    row.member_id = null
    return
  }
  const match = memberDirectoryOptions.value.find(
    (opt) => opt.displayName === val || opt.label === val
  )
  if (match) {
    row.member_id = match.id
    row.assignee_name = match.displayName
    if (match.phone && !row.assignee_phone) {
      row.assignee_phone = match.phone
    }
  } else {
    row.member_id = null
  }
}

const buildRowWaUrl = (row) => {
  if (!selectedRoster.value) return ''
  return buildIndividualWhatsAppUrl({
    assigneeName: row.assignee_name,
    assigneePhone: row.assignee_phone,
    roleSlot: row.role_slot,
    serviceDate: selectedRoster.value.service_date,
    serviceType: selectedRoster.value.service_type,
    sermonTitle: rosterForm.value.sermon_title,
  })
}

const loadMemberDirectory = async () => {
  try {
    const { data } = await client
      .from('church_members')
      .select('id, "Church Number", "Full Name", "Phone / Contact numbers", sex')
      .eq('is_member_deceased', false)
      .order('Full Name', { ascending: true })
      .limit(500)
    memberDirectory.value = (data || [])
      .filter((m) => m['Full Name'])
      .map((m) => ({
        id: m.id,
        churchNumber: m['Church Number'],
        fullName: m['Full Name'],
        phone: m['Phone / Contact numbers'],
        sex: m.sex,
      }))
  } catch (err) {
    console.warn('Could not preload member directory:', err)
  }
}

const loadRosters = async () => {
  listLoading.value = true
  loadError.value = ''
  try {
    const { data, error } = await client
      .from('service_rosters')
      .select('*')
      .order('service_date', { ascending: false })
      .limit(100)
    if (error) throw error
    rosters.value = data || []
    hasLoadedList.value = true

    if (selectedRoster.value) {
      const updated = rosters.value.find((r) => r.id === selectedRoster.value.id)
      if (updated) {
        await selectRoster(updated)
      } else {
        selectedRoster.value = rosters.value[0] || null
        if (selectedRoster.value) await selectRoster(selectedRoster.value)
      }
    } else if (rosters.value.length > 0) {
      await selectRoster(rosters.value[0])
    }
  } catch (err) {
    console.error('Error loading rosters:', err)
    loadError.value = err?.message || 'Failed to load service rosters.'
  } finally {
    listLoading.value = false
  }
}

const buildRowsForRoster = (roster, existingAssignments) => {
  const existingBySlot = new Map()
  for (const a of existingAssignments || []) {
    existingBySlot.set(a.role_slot, a)
  }

  const defs = ROSTER_SLOT_DEFS.filter((d) => d.serviceTypes.includes(roster.service_type))
    .sort((a, b) => a.displayOrder - b.displayOrder)

  const makeRow = (d) => {
    const saved = existingBySlot.get(d.slot)
    return {
      role_slot: d.slot,
      label: d.slot === 'sermon_interpreter'
        ? 'Interpreter (Sermon)'
        : d.slot === 'lords_supper_interpreter'
          ? "Interpreter (Lord's Supper/Giving)"
          : d.label,
      section: d.section,
      display_order: d.displayOrder,
      highlight: Boolean(d.highlight),
      member_id: saved?.member_id || null,
      assignee_name: saved?.assignee_name || '',
      assignee_phone: saved?.assignee_phone || '',
      confirmation_status: saved?.confirmation_status || 'assigned',
      notes: saved?.notes || '',
    }
  }

  pulpitRows.value = defs.filter((d) => d.section === 'pulpit').map(makeRow)
  operationsRows.value = defs.filter((d) => d.section === 'operations').map(makeRow)
}

const runClashCheck = async (rosterId) => {
  try {
    const { data, error } = await client.rpc('check_roster_clashes', { p_roster_id: rosterId })
    if (!error) clashes.value = data || []
  } catch (err) {
    console.warn('Clash check failed:', err)
  }
}

const selectRoster = async (roster) => {
  selectedRoster.value = roster
  detailLoading.value = true
  clashes.value = []

  rosterForm.value = {
    title: roster.title || defaultRosterTitle(roster.service_date, roster.service_type),
    theme: roster.theme || '',
    sermon_title: roster.sermon_title || '',
    scripture_reading: roster.scripture_reading || '',
    lords_supper_team: roster.lords_supper_team || null,
    songs_list: Array.isArray(roster.songs_list) ? JSON.parse(JSON.stringify(roster.songs_list)) : [],
    notes: roster.notes || '',
  }

  try {
    const { data, error } = await client
      .from('roster_assignments')
      .select('*')
      .eq('roster_id', roster.id)
      .order('display_order', { ascending: true })
    if (error) throw error
    buildRowsForRoster(roster, data || [])
    await runClashCheck(roster.id)
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to load assignments: ${err?.message || 'Unknown error'}`
  } finally {
    detailLoading.value = false
  }
}

const openNewRosterDialog = () => {
  const nextSun = getNextSundayIso()
  newForm.value = {
    service_date: nextSun,
    service_type: 'sunday_worship',
    title: defaultRosterTitle(nextSun, 'sunday_worship'),
    cloneOperationsFromLatest: rosters.value.length > 0,
  }
  newDialog.value = true
}

const createRoster = async () => {
  creating.value = true
  feedbackMessage.value = ''
  try {
    const { data: created, error } = await client
      .from('service_rosters')
      .insert({
        service_date: newForm.value.service_date,
        service_type: newForm.value.service_type,
        title: newForm.value.title.trim() || defaultRosterTitle(newForm.value.service_date, newForm.value.service_type),
        status: 'draft',
        created_by: user.value?.id || null,
        updated_by: user.value?.id || null,
      })
      .select('*')
      .single()

    if (error) throw error

    // Optionally clone media/operations crew from most recent roster
    if (newForm.value.cloneOperationsFromLatest && rosters.value.length > 0) {
      const latestId = rosters.value[0].id
      const { data: prevOps } = await client
        .from('roster_assignments')
        .select('role_slot, section, display_order, member_id, assignee_name, assignee_phone')
        .eq('roster_id', latestId)
        .eq('section', 'operations')
      if (prevOps && prevOps.length > 0) {
        await client.from('roster_assignments').insert(
          prevOps.map((op) => ({
            roster_id: created.id,
            role_slot: op.role_slot,
            section: op.section,
            display_order: op.display_order,
            member_id: op.member_id,
            assignee_name: op.assignee_name,
            assignee_phone: op.assignee_phone,
            confirmation_status: 'assigned',
          }))
        )
      }
    }

    newDialog.value = false
    feedbackType.value = 'success'
    feedbackMessage.value = `Created ${created.title}`
    await loadRosters()
    await selectRoster(created)
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = err?.message || 'Failed to create roster (check if date+type already exists).'
  } finally {
    creating.value = false
  }
}

const saveAllChanges = async (nextStatus) => {
  if (!selectedRoster.value) return false
  saving.value = true
  feedbackMessage.value = ''

  try {
    const updatePayload = {
      title: rosterForm.value.title.trim(),
      theme: rosterForm.value.theme.trim() || null,
      sermon_title: rosterForm.value.sermon_title.trim() || null,
      scripture_reading: rosterForm.value.scripture_reading.trim() || null,
      lords_supper_team: rosterForm.value.lords_supper_team || null,
      songs_list: rosterForm.value.songs_list.filter((s) => s.title && s.title.trim()),
      notes: rosterForm.value.notes.trim() || null,
      updated_by: user.value?.id || null,
      updated_at: new Date().toISOString(),
    }

    if (typeof nextStatus === 'string') {
      updatePayload.status = nextStatus
      if (nextStatus === 'published') {
        updatePayload.published_at = new Date().toISOString()
      }
    }

    const { data: updatedRoster, error: rErr } = await client
      .from('service_rosters')
      .update(updatePayload)
      .eq('id', selectedRoster.value.id)
      .select('*')
      .single()
    if (rErr) throw rErr

    const upsertPayload = allEditableRows.value.map((row) => ({
      roster_id: selectedRoster.value.id,
      section: row.section,
      display_order: row.display_order,
      role_slot: row.role_slot,
      member_id: row.member_id || null,
      assignee_name: (row.assignee_name || '').trim(),
      assignee_phone: (row.assignee_phone || '').trim() || null,
      confirmation_status: row.confirmation_status || 'assigned',
      notes: row.notes || null,
      updated_at: new Date().toISOString(),
    }))

    const { error: aErr } = await client
      .from('roster_assignments')
      .upsert(upsertPayload, { onConflict: 'roster_id,role_slot' })
    if (aErr) throw aErr

    selectedRoster.value = updatedRoster
    const listIdx = rosters.value.findIndex((r) => r.id === updatedRoster.id)
    if (listIdx >= 0) rosters.value[listIdx] = updatedRoster

    await runClashCheck(updatedRoster.id)

    feedbackType.value = 'success'
    feedbackMessage.value =
      nextStatus === 'published'
        ? 'Roster published! Ready for WhatsApp, website feed, and OpenLP Studio.'
        : 'Roster saved successfully.'
    return true
  } catch (err) {
    console.error('Error saving roster:', err)
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to save roster: ${err?.message || 'Unknown error'}`
    return false
  } finally {
    saving.value = false
  }
}

const publishRoster = async () => {
  await saveAllChanges('published')
}

const deleteRoster = async () => {
  if (!selectedRoster.value) return
  if (!confirm(`Delete "${selectedRoster.value.title}" and all its assignments?`)) return
  try {
    const { error } = await client.from('service_rosters').delete().eq('id', selectedRoster.value.id)
    if (error) throw error
    feedbackType.value = 'success'
    feedbackMessage.value = 'Service roster deleted.'
    selectedRoster.value = null
    await loadRosters()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to delete roster: ${err?.message || 'Unknown error'}`
  }
}

const addSongRow = () => {
  rosterForm.value.songs_list.push({ number: '', title: '', notes: '' })
}

const removeSongRow = (idx) => {
  rosterForm.value.songs_list.splice(idx, 1)
}

const copyWhatsAppBroadcast = async () => {
  if (!selectedRoster.value) return
  const text = buildWhatsAppRosterBroadcast(previewRosterObj.value, allEditableRows.value)
  try {
    await navigator.clipboard.writeText(text)
    feedbackType.value = 'success'
    feedbackMessage.value = 'WhatsApp roster copied to clipboard! Ready to paste into the church group.'
    await client.from('notification_logs').insert({
      channel: 'whatsapp_copy',
      template_key: 'roster_broadcast',
      entity_type: 'service_roster',
      entity_id: selectedRoster.value.id,
      message_preview: text.slice(0, 300),
      sent_by: user.value?.id || null,
    })
  } catch {
    feedbackType.value = 'info'
    feedbackMessage.value = 'Could not access clipboard automatically — copy from Bulletin tab.'
  }
}

const logWhatsAppDirect = async (row) => {
  if (!selectedRoster.value) return
  try {
    await client.from('notification_logs').insert({
      channel: 'whatsapp_direct',
      recipient_name: row.assignee_name,
      recipient_phone: row.assignee_phone,
      template_key: 'roster_individual_reminder',
      entity_type: 'service_roster',
      entity_id: selectedRoster.value.id,
      message_preview: `WhatsApp reminder opened for ${row.role_slot}`,
      sent_by: user.value?.id || null,
    })
  } catch {
    // Non-blocking audit log
  }
}

const exportOpenLpJson = async () => {
  if (!selectedRoster.value) return
  exportingOpenlp.value = true
  try {
    const payload = await $fetch('/api/integrations/openlp/service', {
      query: {
        date: selectedRoster.value.service_date,
        service_type: selectedRoster.value.service_type,
      },
    })
    const blob = new Blob([JSON.stringify(payload, null, 2)], { type: 'application/json' })
    const url = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = url
    a.download = `openlp-service-${selectedRoster.value.service_date}.json`
    a.click()
    URL.revokeObjectURL(url)

    feedbackType.value = 'success'
    feedbackMessage.value = `Exported OpenLP Studio service JSON (${payload.service_items?.length || 0} items).`
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = err?.data?.statusMessage || err?.message || 'Failed to export OpenLP JSON (save roster first).'
  } finally {
    exportingOpenlp.value = false
  }
}

onMounted(async () => {
  await Promise.all([loadMemberDirectory(), loadRosters()])
})
</script>
