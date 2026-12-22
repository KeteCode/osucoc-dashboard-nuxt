<template>
  <v-container fluid>
    <v-row align="center" class="mb-2">
      <v-col>
        <h1 class="text-h4">Asset Custody &amp; Media Pre-Flight</h1>
        <p class="text-subtitle-1 text-medium-emphasis">
          Track church hardware check-in/out custody and run the mandatory Sunday GoStream 8 &amp; Media Booth Pre-Flight checklist.
        </p>
      </v-col>
      <v-col cols="auto" class="d-flex ga-2">
        <v-btn variant="outlined" prepend-icon="mdi-refresh" :loading="loading" @click="loadAll">
          Refresh
        </v-btn>
        <v-btn v-if="canManage" color="primary" prepend-icon="mdi-plus" @click="addAssetDialog = true">
          Register Asset
        </v-btn>
      </v-col>
    </v-row>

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

    <v-alert v-if="loadError" type="error" variant="tonal" class="mb-4">
      <div class="d-flex align-center justify-space-between flex-wrap ga-2">
        <span>{{ loadError }}</span>
        <v-btn size="small" color="error" variant="outlined" @click="loadAll">Retry</v-btn>
      </div>
    </v-alert>

    <v-tabs v-model="activeTab" color="primary" class="mb-4">
      <v-tab value="assets">Equipment Custody Register ({{ assets.length }})</v-tab>
      <v-tab value="preflight">Sunday GoStream 8 Pre-Flight Checklist</v-tab>
    </v-tabs>

    <v-window v-model="activeTab">
      <!-- TAB 1: Assets -->
      <v-window-item value="assets">
        <v-card v-if="loading && !hasLoaded" variant="outlined" class="pa-8 text-center">
          <v-progress-circular indeterminate color="primary" />
        </v-card>

        <v-card v-else variant="outlined">
          <v-table density="comfortable">
            <thead>
              <tr>
                <th>Tag &amp; Asset</th>
                <th>Category</th>
                <th>Condition</th>
                <th>Custodian</th>
                <th>Status</th>
                <th v-if="canManage" class="text-right">Custody</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="a in assets" :key="a.id">
                <td>
                  <div class="font-weight-medium">
                    <span class="text-primary mr-1">{{ a.asset_tag }}</span>
                    {{ a.name }}
                    <v-chip v-if="a.requires_certification" size="x-small" color="deep-orange" variant="tonal" class="ml-1">
                      Certified Only
                    </v-chip>
                  </div>
                  <div v-if="a.notes" class="text-caption text-medium-emphasis">{{ a.notes }}</div>
                </td>
                <td>
                  <v-chip size="x-small" variant="tonal">{{ a.category }}</v-chip>
                </td>
                <td>
                  <v-chip size="x-small" :color="conditionColor(a.condition)" variant="outlined">
                    {{ a.condition }}
                  </v-chip>
                </td>
                <td class="text-body-2">{{ a.current_custodian_name || a.home_location }}</td>
                <td>
                  <v-chip size="small" :color="assetStatusColor(a.status)" variant="flat">
                    {{ a.status }}
                  </v-chip>
                </td>
                <td v-if="canManage" class="text-right">
                  <v-btn size="small" variant="outlined" color="primary" @click="openCustodyDialog(a)">
                    {{ a.status === 'checked_out' ? 'Check In' : 'Check Out / Log' }}
                  </v-btn>
                </td>
              </tr>
            </tbody>
          </v-table>
        </v-card>
      </v-window-item>

      <!-- TAB 2: Sunday GoStream 8 Pre-Flight Checklist -->
      <v-window-item value="preflight">
        <v-row>
          <v-col cols="12" md="7">
            <v-card variant="outlined">
              <v-card-title class="text-subtitle-1 font-weight-bold">
                Mandatory Sunday Pre-Flight SOP (08:30 AM before Power-On)
              </v-card-title>
              <v-card-text>
                <v-row dense class="mb-3">
                  <v-col cols="6">
                    <v-text-field
                      v-model="preflightForm.service_date"
                      label="Service Date"
                      type="date"
                      variant="outlined"
                      density="compact"
                    />
                  </v-col>
                  <v-col cols="6">
                    <v-text-field
                      v-model="preflightForm.operator_name"
                      label="Certified Operator Name *"
                      variant="outlined"
                      density="compact"
                    />
                  </v-col>
                </v-row>

                <v-list density="compact" class="border rounded mb-3">
                  <v-list-item v-for="item in preflightItems" :key="item.key">
                    <template #prepend>
                      <v-checkbox
                        v-model="preflightForm.checklist[item.key]"
                        density="compact"
                        hide-details
                        :disabled="!canManage"
                      />
                    </template>
                    <v-list-item-title class="text-body-2 text-wrap">{{ item.label }}</v-list-item-title>
                  </v-list-item>
                </v-list>

                <v-textarea
                  v-model="preflightForm.notes"
                  label="Observations / Faults (optional)"
                  variant="outlined"
                  rows="2"
                  density="compact"
                />

                <div class="d-flex align-center justify-space-between mt-2">
                  <v-chip :color="allPreflightChecked ? 'success' : 'warning'" variant="tonal">
                    {{ checkedPreflightCount }} / {{ preflightItems.length }} Checks Passed
                  </v-chip>
                  <v-btn
                    v-if="canManage"
                    color="primary"
                    prepend-icon="mdi-check-decagram"
                    :loading="saving"
                    :disabled="!preflightForm.operator_name.trim()"
                    @click="submitPreflight"
                  >
                    Submit Pre-Flight Sign-Off
                  </v-btn>
                </div>
              </v-card-text>
            </v-card>
          </v-col>

          <v-col cols="12" md="5">
            <v-card variant="outlined">
              <v-card-title class="text-subtitle-1 font-weight-bold">Recent Pre-Flight Sign-Offs</v-card-title>
              <v-divider />
              <v-list v-if="preflightLogs.length > 0" density="compact">
                <v-list-item v-for="pl in preflightLogs" :key="pl.id">
                  <v-list-item-title class="text-body-2 font-weight-medium">
                    {{ pl.service_date }} — {{ pl.operator_name }}
                  </v-list-item-title>
                  <v-list-item-subtitle>
                    <v-chip size="x-small" :color="pl.passed ? 'success' : 'warning'" variant="flat" class="mr-1">
                      {{ pl.passed ? 'ALL PASSED' : 'PARTIAL' }}
                    </v-chip>
                    {{ pl.notes || 'No faults noted.' }}
                  </v-list-item-subtitle>
                </v-list-item>
              </v-list>
              <div v-else class="pa-4 text-body-2 text-medium-emphasis">No pre-flight logs recorded yet.</div>
            </v-card>
          </v-col>
        </v-row>
      </v-window-item>
    </v-window>

    <!-- Custody Action Dialog -->
    <v-dialog v-model="custodyDialog" max-width="540">
      <v-card v-if="selectedAsset">
        <v-card-title class="text-h6">{{ selectedAsset.asset_tag }} — {{ selectedAsset.name }}</v-card-title>
        <v-card-text>
          <v-select
            v-model="custodyForm.action"
            :items="custodyActions"
            item-title="label"
            item-value="value"
            label="Custody Action"
            variant="outlined"
            density="comfortable"
            class="mb-2"
          />
          <v-text-field
            v-model="custodyForm.custodian_name"
            label="Custodian / Sign-Out Recipient *"
            variant="outlined"
            density="comfortable"
            class="mb-2"
          />
          <v-text-field
            v-if="custodyForm.action === 'check_out'"
            v-model="custodyForm.expected_return_date"
            label="Expected Return Date"
            type="date"
            variant="outlined"
            density="comfortable"
            class="mb-2"
          />
          <v-textarea
            v-model="custodyForm.condition_note"
            label="Condition & Handover Notes"
            variant="outlined"
            rows="2"
          />

          <div v-if="custodyLogs.length > 0" class="mt-3">
            <div class="text-subtitle-2 font-weight-bold mb-1">Custody Audit Trail</div>
            <v-list density="compact" class="border rounded">
              <v-list-item v-for="l in custodyLogs" :key="l.id">
                <v-list-item-title class="text-body-2">
                  <strong>{{ l.action }}</strong> — {{ l.custodian_name }}
                  <span class="text-caption text-medium-emphasis ml-1">{{ (l.created_at || '').slice(0, 10) }}</span>
                </v-list-item-title>
                <v-list-item-subtitle v-if="l.condition_note">{{ l.condition_note }}</v-list-item-subtitle>
              </v-list-item>
            </v-list>
          </div>
        </v-card-text>
        <v-card-actions>
          <v-spacer />
          <v-btn variant="text" :disabled="saving" @click="custodyDialog = false">Close</v-btn>
          <v-btn color="primary" :loading="saving" :disabled="!custodyForm.custodian_name.trim()" @click="saveCustodyAction">
            Record Handover
          </v-btn>
        </v-card-actions>
      </v-card>
    </v-dialog>

    <!-- Register Asset Dialog -->
    <v-dialog v-model="addAssetDialog" max-width="520">
      <v-card>
        <v-card-title class="text-h6">Register Church Asset</v-card-title>
        <v-card-text>
          <v-row dense>
            <v-col cols="5">
              <v-text-field v-model="newAsset.asset_tag" label="Asset Tag *" placeholder="OCOC-AUD-01" variant="outlined" density="compact" />
            </v-col>
            <v-col cols="7">
              <v-select v-model="newAsset.category" :items="assetCategories" label="Category" variant="outlined" density="compact" />
            </v-col>
            <v-col cols="12">
              <v-text-field v-model="newAsset.name" label="Asset Name *" variant="outlined" density="compact" />
            </v-col>
            <v-col cols="6">
              <v-text-field v-model="newAsset.serial_number" label="Serial Number" variant="outlined" density="compact" />
            </v-col>
            <v-col cols="6">
              <v-text-field v-model="newAsset.home_location" label="Home Location" variant="outlined" density="compact" />
            </v-col>
            <v-col cols="12">
              <v-textarea v-model="newAsset.notes" label="Notes / Care Rules" variant="outlined" rows="2" density="compact" />
            </v-col>
            <v-col cols="12">
              <v-checkbox v-model="newAsset.requires_certification" label="Requires Certified Media Operator" density="compact" hide-details />
            </v-col>
          </v-row>
        </v-card-text>
        <v-card-actions>
          <v-spacer />
          <v-btn variant="text" :disabled="saving" @click="addAssetDialog = false">Cancel</v-btn>
          <v-btn color="primary" :loading="saving" :disabled="!newAsset.asset_tag.trim() || !newAsset.name.trim()" @click="createAsset">
            Register
          </v-btn>
        </v-card-actions>
      </v-card>
    </v-dialog>
  </v-container>
</template>

<script setup>
import { ref, computed, onMounted } from 'vue'

definePageMeta({
  middleware: ['auth', 'role'],
  allowedRoles: ['super_admin', 'secretary', 'media_lead', 'ministry_leader'],
})

useHead({
  title: 'Assets & Media Pre-Flight | Osu COC Admin',
})

const client = useSupabaseClient()
const user = useSupabaseUser()
const { profile, hasRole } = useUserRole()

const canManage = computed(() => hasRole(['super_admin', 'media_lead']))

const activeTab = ref('assets')
const assets = ref([])
const preflightLogs = ref([])
const loading = ref(true)
const hasLoaded = ref(false)
const loadError = ref('')
const feedbackMessage = ref('')
const feedbackType = ref('success')
const saving = ref(false)

const assetCategories = ['switcher', 'camera', 'audio', 'laptop', 'tablet', 'server', 'networking', 'lighting', 'cctv', 'building_tool', 'other']
const custodyActions = [
  { value: 'check_out', label: 'Check Out to Custodian' },
  { value: 'check_in', label: 'Check In to Media Booth' },
  { value: 'inspection', label: 'Condition Inspection' },
  { value: 'repair_sent', label: 'Sent for Repair' },
  { value: 'repair_returned', label: 'Returned from Repair' },
]

const preflightItems = [
  { key: 'ups_on', label: 'Marstek UPS powered on & battery healthy BEFORE switching on GoStream 8' },
  { key: 'strain_relief', label: 'All HDMI/SDI strain-relief pigtails seated cleanly BEFORE power-on (no hot-plugging)' },
  { key: 'no_liquids', label: 'Zero liquids or open bottles on the Media Booth desk' },
  { key: 'audio_check', label: 'Focusrite 2i2 / dbx AFS2 audio chain verified (clean -12dB to -6dB peaks, zero feedback)' },
  { key: 'starlink_speed', label: 'Starlink primary link verified >20 Mbps upload (MTN/Telecel 4G failover ready)' },
  { key: 'openlp_ready', label: 'OpenLP Studio loaded with today’s Order of Service & EDID projector signal locked' },
  { key: 'rtmp_ingest', label: 'Restreamer RTMP ingest + YouTube & TikTok Live preview verified' },
]

const preflightForm = ref({
  service_date: new Date().toISOString().slice(0, 10),
  operator_name: '',
  checklist: {},
  notes: '',
})

const checkedPreflightCount = computed(
  () => preflightItems.filter((i) => Boolean(preflightForm.value.checklist[i.key])).length
)
const allPreflightChecked = computed(() => checkedPreflightCount.value === preflightItems.length)

const custodyDialog = ref(false)
const selectedAsset = ref(null)
const custodyLogs = ref([])
const custodyForm = ref({
  action: 'check_out',
  custodian_name: '',
  expected_return_date: '',
  condition_note: '',
})

const addAssetDialog = ref(false)
const newAsset = ref({
  asset_tag: '',
  name: '',
  category: 'audio',
  serial_number: '',
  home_location: 'Media Booth',
  requires_certification: false,
  notes: '',
})

const conditionColor = (c) => (c === 'excellent' || c === 'good' ? 'success' : c === 'needs_repair' ? 'warning' : 'grey')
const assetStatusColor = (s) => (s === 'in_booth' ? 'success' : s === 'checked_out' ? 'warning' : 'error')

const loadAll = async () => {
  loading.value = true
  loadError.value = ''
  try {
    const [aRes, pRes] = await Promise.all([
      client.from('church_assets').select('*').order('asset_tag', { ascending: true }),
      client.from('media_preflight_logs').select('*').order('created_at', { ascending: false }).limit(20),
    ])
    if (aRes.error) throw aRes.error
    assets.value = aRes.data || []
    preflightLogs.value = pRes.data || []
    hasLoaded.value = true
  } catch (err) {
    loadError.value = err?.message || 'Failed to load asset register.'
  } finally {
    loading.value = false
  }
}

const openCustodyDialog = async (asset) => {
  selectedAsset.value = asset
  custodyForm.value = {
    action: asset.status === 'checked_out' ? 'check_in' : 'check_out',
    custodian_name: asset.status === 'checked_out' ? 'Media Booth (On Premises)' : '',
    expected_return_date: '',
    condition_note: '',
  }
  custodyLogs.value = []
  custodyDialog.value = true

  const { data } = await client
    .from('asset_custody_logs')
    .select('*')
    .eq('asset_id', asset.id)
    .order('created_at', { ascending: false })
    .limit(15)
  custodyLogs.value = data || []
}

const saveCustodyAction = async () => {
  if (!selectedAsset.value) return
  saving.value = true
  try {
    const { error: logErr } = await client.from('asset_custody_logs').insert({
      asset_id: selectedAsset.value.id,
      action: custodyForm.value.action,
      custodian_name: custodyForm.value.custodian_name.trim(),
      recorded_by: user.value?.id || null,
      condition_note: custodyForm.value.condition_note.trim() || null,
      expected_return_date: custodyForm.value.expected_return_date || null,
    })
    if (logErr) throw logErr

    const statusMap = {
      check_out: 'checked_out',
      check_in: 'in_booth',
      repair_sent: 'in_repair',
      repair_returned: 'in_booth',
    }
    const nextStatus = statusMap[custodyForm.value.action] || selectedAsset.value.status

    const { error: upErr } = await client
      .from('church_assets')
      .update({
        status: nextStatus,
        current_custodian_name: custodyForm.value.custodian_name.trim(),
        updated_at: new Date().toISOString(),
      })
      .eq('id', selectedAsset.value.id)
    if (upErr) throw upErr

    custodyDialog.value = false
    feedbackType.value = 'success'
    feedbackMessage.value = `Recorded ${custodyForm.value.action} for ${selectedAsset.value.asset_tag}.`
    await loadAll()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Custody update failed: ${err?.message || 'Unknown error'}`
  } finally {
    saving.value = false
  }
}

const createAsset = async () => {
  saving.value = true
  try {
    const { error } = await client.from('church_assets').insert({
      asset_tag: newAsset.value.asset_tag.trim().toUpperCase(),
      name: newAsset.value.name.trim(),
      category: newAsset.value.category,
      serial_number: newAsset.value.serial_number.trim() || null,
      home_location: newAsset.value.home_location.trim() || 'Media Booth',
      current_custodian_name: `${newAsset.value.home_location.trim() || 'Media Booth'} (On Premises)`,
      requires_certification: newAsset.value.requires_certification,
      notes: newAsset.value.notes.trim() || null,
    })
    if (error) throw error
    addAssetDialog.value = false
    newAsset.value = { asset_tag: '', name: '', category: 'audio', serial_number: '', home_location: 'Media Booth', requires_certification: false, notes: '' }
    feedbackType.value = 'success'
    feedbackMessage.value = 'Church asset registered.'
    await loadAll()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to register asset: ${err?.message || 'Unknown error'}`
  } finally {
    saving.value = false
  }
}

const submitPreflight = async () => {
  saving.value = true
  try {
    const { error } = await client.from('media_preflight_logs').insert({
      service_date: preflightForm.value.service_date,
      operator_id: user.value?.id || null,
      operator_name: preflightForm.value.operator_name.trim(),
      checklist: preflightForm.value.checklist,
      passed: allPreflightChecked.value,
      notes: preflightForm.value.notes.trim() || null,
    })
    if (error) throw error
    feedbackType.value = allPreflightChecked.value ? 'success' : 'warning'
    feedbackMessage.value = allPreflightChecked.value
      ? 'Sunday Pre-Flight Checklist PASSED and signed off!'
      : 'Partial Pre-Flight Checklist logged — resolve unchecked items before going live.'
    preflightForm.value.checklist = {}
    preflightForm.value.notes = ''
    await loadAll()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to save pre-flight log: ${err?.message || 'Unknown error'}`
  } finally {
    saving.value = false
  }
}

onMounted(() => {
  if (profile.value?.full_name) {
    preflightForm.value.operator_name = profile.value.full_name
  }
  loadAll()
})
</script>
