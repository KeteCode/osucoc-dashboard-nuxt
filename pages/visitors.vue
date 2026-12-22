<template>
  <v-container fluid>
    <v-row align="center" class="mb-2">
      <v-col>
        <h1 class="text-h4">Visitor Follow-Up Pipeline</h1>
        <p class="text-subtitle-1 text-medium-emphasis">
          Capture in-person, website &amp; TikTok Live visitors and guide them through Day 1 → Day 7 → Day 30 integration.
        </p>
      </v-col>
      <v-col cols="auto" class="d-flex ga-2">
        <v-btn variant="outlined" prepend-icon="mdi-refresh" :loading="loading" @click="loadVisitors">
          Refresh
        </v-btn>
        <v-btn v-if="canCreate" color="primary" prepend-icon="mdi-account-plus" @click="addDialog = true">
          Log Visitor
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
        <v-btn size="small" color="error" variant="outlined" @click="loadVisitors">Retry</v-btn>
      </div>
    </v-alert>

    <!-- Filters -->
    <v-row dense class="mb-4">
      <v-col cols="12" sm="5" md="4">
        <v-text-field
          v-model="search"
          label="Search visitor name, phone, or area"
          prepend-inner-icon="mdi-magnify"
          variant="outlined"
          density="compact"
          clearable
          hide-details
        />
      </v-col>
      <v-col cols="6" sm="4" md="3">
        <v-select
          v-model="sourceFilter"
          :items="sourceFilterItems"
          label="Source"
          variant="outlined"
          density="compact"
          hide-details
        />
      </v-col>
      <v-col cols="6" sm="3" md="3">
        <v-select
          v-model="statusFilter"
          :items="statusFilterItems"
          label="Stage"
          variant="outlined"
          density="compact"
          hide-details
        />
      </v-col>
    </v-row>

    <v-card v-if="loading && !hasLoaded" variant="outlined" class="pa-8 text-center">
      <v-progress-circular indeterminate color="primary" />
    </v-card>

    <v-alert v-else-if="hasLoaded && !loadError && filteredVisitors.length === 0" type="info" variant="tonal">
      No visitors match the current filter.
    </v-alert>

    <v-card v-else variant="outlined">
      <v-table density="comfortable">
        <thead>
          <tr>
            <th>Visitor</th>
            <th>Source &amp; Date</th>
            <th>Milestones (Day 1 · 7 · 30)</th>
            <th>Stage</th>
            <th class="text-right">Actions</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="v in filteredVisitors" :key="v.id">
            <td>
              <div class="font-weight-medium">{{ v.full_name || 'Unnamed Visitor' }}</div>
              <div class="text-caption text-medium-emphasis">
                {{ v.phone_number || 'No phone' }}
                <span v-if="v.coming_from"> · {{ v.coming_from }}</span>
              </div>
              <div v-if="v.prayer_request" class="text-caption text-indigo mt-1">
                Prayer: {{ v.prayer_request }}
              </div>
            </td>
            <td>
              <v-chip size="x-small" :color="sourceColor(v.source)" variant="tonal" class="mr-1">
                {{ v.source || 'in_person' }}
              </v-chip>
              <div class="text-caption text-medium-emphasis mt-1">
                {{ v.visit_date || (v.created_at || '').slice(0, 10) }}
              </div>
            </td>
            <td>
              <div class="d-flex flex-wrap ga-1">
                <v-chip
                  v-for="m in v.followups"
                  :key="m.id"
                  size="x-small"
                  :color="m.completed_at ? 'success' : isOverdue(m.due_date) ? 'error' : 'default'"
                  :variant="m.completed_at ? 'flat' : 'outlined'"
                  :disabled="!canManageFollowup"
                  @click="toggleMilestone(v, m)"
                >
                  <v-icon start size="14" :icon="m.completed_at ? 'mdi-check-circle' : 'mdi-clock-outline'" />
                  {{ milestoneLabel(m.milestone) }}
                </v-chip>
              </div>
            </td>
            <td>
              <v-chip size="small" :color="stageColor(v.followup_status)" variant="tonal">
                {{ v.followup_status || 'new' }}
              </v-chip>
            </td>
            <td class="text-right">
              <div class="d-inline-flex ga-1">
                <v-btn
                  v-if="waWelcomeUrl(v)"
                  size="small"
                  color="success"
                  variant="tonal"
                  icon="mdi-whatsapp"
                  :href="waWelcomeUrl(v)"
                  target="_blank"
                  rel="noopener"
                  title="Send Welcome WhatsApp"
                />
                <v-btn
                  v-if="canPromote && v.followup_status !== 'converted_member'"
                  size="small"
                  color="primary"
                  variant="outlined"
                  @click="openPromote(v)"
                >
                  Promote
                </v-btn>
              </div>
            </td>
          </tr>
        </tbody>
      </v-table>
    </v-card>

    <!-- Add Visitor Dialog -->
    <v-dialog v-model="addDialog" max-width="540">
      <v-card>
        <v-card-title class="text-h6">Log First-Time Visitor</v-card-title>
        <v-card-text>
          <v-text-field v-model="newVisitor.full_name" label="Full Name *" variant="outlined" density="comfortable" class="mb-2" />
          <v-text-field v-model="newVisitor.phone_number" label="Phone / WhatsApp Number" variant="outlined" density="comfortable" class="mb-2" />
          <v-text-field v-model="newVisitor.coming_from" label="Residential Area / Coming From" variant="outlined" density="comfortable" class="mb-2" />
          <v-row dense>
            <v-col cols="6">
              <v-select
                v-model="newVisitor.source"
                :items="sourceOptions"
                item-title="label"
                item-value="value"
                label="Source"
                variant="outlined"
                density="comfortable"
              />
            </v-col>
            <v-col cols="6">
              <v-text-field v-model="newVisitor.visit_date" label="Visit Date" type="date" variant="outlined" density="comfortable" />
            </v-col>
          </v-row>
          <v-textarea v-model="newVisitor.prayer_request" label="Prayer Request / Notes" variant="outlined" rows="2" class="mt-2" />
          <v-checkbox v-model="newVisitor.wants_visit" label="Requested a home visit" density="compact" hide-details />
        </v-card-text>
        <v-card-actions>
          <v-spacer />
          <v-btn variant="text" :disabled="saving" @click="addDialog = false">Cancel</v-btn>
          <v-btn color="primary" :loading="saving" :disabled="!newVisitor.full_name.trim()" @click="createVisitor">
            Save Visitor
          </v-btn>
        </v-card-actions>
      </v-card>
    </v-dialog>

    <!-- Promote to Member Dialog -->
    <v-dialog v-model="promoteDialog" max-width="460">
      <v-card v-if="promotingVisitor">
        <v-card-title class="text-h6">Promote to Church Member</v-card-title>
        <v-card-text>
          <p class="text-body-2 mb-3">
            Create a permanent <strong>church_members</strong> record for <strong>{{ promotingVisitor.full_name }}</strong>.
          </p>
          <v-text-field
            v-model="promoteChurchNumber"
            label="Assigned Church Number (optional)"
            variant="outlined"
            density="comfortable"
          />
        </v-card-text>
        <v-card-actions>
          <v-spacer />
          <v-btn variant="text" :disabled="saving" @click="promoteDialog = false">Cancel</v-btn>
          <v-btn color="primary" :loading="saving" @click="confirmPromote">Promote Member</v-btn>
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
  allowedRoles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
})

useHead({
  title: 'Visitor Pipeline | Osu COC Admin',
})

const client = useSupabaseClient()
const user = useSupabaseUser()
const { can, hasRole } = useUserRole()

const canCreate = computed(() => can('visitors:create'))
const canManageFollowup = computed(() => hasRole(['super_admin', 'secretary', 'visitation_lead']))
const canPromote = computed(() => hasRole(['super_admin', 'secretary']))

const visitors = ref([])
const loading = ref(true)
const hasLoaded = ref(false)
const loadError = ref('')
const feedbackMessage = ref('')
const feedbackType = ref('success')

const search = ref('')
const sourceFilter = ref('all')
const statusFilter = ref('all')

const addDialog = ref(false)
const saving = ref(false)
const newVisitor = ref({
  full_name: '',
  phone_number: '',
  coming_from: '',
  source: 'in_person',
  visit_date: new Date().toISOString().slice(0, 10),
  prayer_request: '',
  wants_visit: false,
})

const promoteDialog = ref(false)
const promotingVisitor = ref(null)
const promoteChurchNumber = ref('')

const sourceOptions = [
  { value: 'in_person', label: 'In-Person Sunday' },
  { value: 'tiktok_live', label: 'TikTok Live (Digital Usher)' },
  { value: 'website', label: 'osucoc.org Website' },
  { value: 'referral', label: 'Member Referral' },
  { value: 'other', label: 'Other' },
]

const sourceFilterItems = [
  { title: 'All Sources', value: 'all' },
  ...sourceOptions.map((s) => ({ title: s.label, value: s.value })),
]

const statusFilterItems = [
  { title: 'All Stages', value: 'all' },
  { title: 'New', value: 'new' },
  { title: 'Day 1 Welcomed', value: 'day1_welcomed' },
  { title: 'Day 7 Checked', value: 'day7_checked' },
  { title: 'Day 30 Integrated', value: 'day30_integrated' },
  { title: 'Converted Member', value: 'converted_member' },
]

const sourceColor = (s) => (s === 'tiktok_live' ? 'pink' : s === 'website' ? 'indigo' : 'teal')
const stageColor = (s) => (s === 'converted_member' || s === 'day30_integrated' ? 'success' : s === 'new' ? 'warning' : 'info')
const milestoneLabel = (m) => (m === 'day_1_welcome' ? 'Day 1' : m === 'day_7_checkin' ? 'Day 7' : 'Day 30')
const isOverdue = (due) => due && due < new Date().toISOString().slice(0, 10)

const waWelcomeUrl = (v) => {
  const digits = normalizeGhanaPhone(v.phone_number)
  if (!digits) return ''
  const first = (v.full_name || 'Friend').split(' ')[0]
  const text = encodeURIComponent(
    `Hello ${first}, thank you for worshipping with Church of Christ, Osu! We are glad to have you with us. Visit www.osucoc.org anytime for service times and updates — we would love to see you again this Sunday!`
  )
  return `https://wa.me/${digits}?text=${text}`
}

const filteredVisitors = computed(() => {
  const q = (search.value || '').trim().toLowerCase()
  return visitors.value.filter((v) => {
    if (sourceFilter.value !== 'all' && (v.source || 'in_person') !== sourceFilter.value) return false
    if (statusFilter.value !== 'all' && (v.followup_status || 'new') !== statusFilter.value) return false
    if (!q) return true
    return (
      (v.full_name || '').toLowerCase().includes(q) ||
      (v.phone_number || '').toLowerCase().includes(q) ||
      (v.coming_from || '').toLowerCase().includes(q)
    )
  })
})

const loadVisitors = async () => {
  loading.value = true
  loadError.value = ''
  try {
    const { data, error } = await client
      .from('church_visitors')
      .select('*, visitor_followups(*)')
      .order('created_at', { ascending: false })
      .limit(200)
    if (error) throw error
    visitors.value = (data || []).map((v) => ({
      ...v,
      followups: (v.visitor_followups || []).sort((a, b) => (a.due_date || '').localeCompare(b.due_date || '')),
    }))
    hasLoaded.value = true
  } catch (err) {
    loadError.value = err?.message || 'Failed to load visitors.'
  } finally {
    loading.value = false
  }
}

const createVisitor = async () => {
  saving.value = true
  try {
    const { error } = await client.from('church_visitors').insert({
      full_name: newVisitor.value.full_name.trim(),
      phone_number: newVisitor.value.phone_number.trim() || null,
      coming_from: newVisitor.value.coming_from.trim() || null,
      source: newVisitor.value.source,
      visit_date: newVisitor.value.visit_date,
      prayer_request: newVisitor.value.prayer_request.trim() || null,
      wants_visit: newVisitor.value.wants_visit,
      followup_status: 'new',
    })
    if (error) throw error
    addDialog.value = false
    newVisitor.value = {
      full_name: '',
      phone_number: '',
      coming_from: '',
      source: 'in_person',
      visit_date: new Date().toISOString().slice(0, 10),
      prayer_request: '',
      wants_visit: false,
    }
    feedbackType.value = 'success'
    feedbackMessage.value = 'Visitor recorded with Day 1 / Day 7 / Day 30 follow-up milestones.'
    await loadVisitors()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to save visitor: ${err?.message || 'Unknown error'}`
  } finally {
    saving.value = false
  }
}

const toggleMilestone = async (visitor, m) => {
  if (!canManageFollowup.value) return
  const completedAt = m.completed_at ? null : new Date().toISOString()
  try {
    const { error } = await client
      .from('visitor_followups')
      .update({ completed_at: completedAt, completed_by: completedAt ? user.value?.id : null })
      .eq('id', m.id)
    if (error) throw error

    if (completedAt && visitor.followup_status !== 'converted_member') {
      const nextStage =
        m.milestone === 'day_30_integration'
          ? 'day30_integrated'
          : m.milestone === 'day_7_checkin'
            ? 'day7_checked'
            : 'day1_welcomed'
      await client.from('church_visitors').update({ followup_status: nextStage }).eq('id', visitor.id)
    }

    await loadVisitors()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to update milestone: ${err?.message || 'Unknown error'}`
  }
}

const openPromote = (v) => {
  promotingVisitor.value = v
  promoteChurchNumber.value = ''
  promoteDialog.value = true
}

const confirmPromote = async () => {
  if (!promotingVisitor.value) return
  saving.value = true
  try {
    const { data, error } = await client.rpc('promote_visitor_to_member', {
      p_visitor_id: promotingVisitor.value.id,
      p_church_number: promoteChurchNumber.value.trim(),
    })
    if (error) throw error
    promoteDialog.value = false
    feedbackType.value = data?.ok ? 'success' : 'warning'
    feedbackMessage.value = data?.message || 'Visitor promoted.'
    await loadVisitors()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Promotion failed: ${err?.message || 'Unknown error'}`
  } finally {
    saving.value = false
  }
}

onMounted(() => {
  loadVisitors()
})
</script>
