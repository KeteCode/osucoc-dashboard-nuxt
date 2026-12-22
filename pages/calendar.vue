<template>
  <v-container fluid>
    <v-row align="center" class="mb-2">
      <v-col>
        <h1 class="text-h4">2027 Master Church Calendar</h1>
        <p class="text-subtitle-1 text-medium-emphasis">
          Church-wide schedule synced across all 11 ministries and published live to osucoc.org.
        </p>
      </v-col>
      <v-col cols="auto" class="d-flex ga-2">
        <v-btn variant="outlined" prepend-icon="mdi-refresh" :loading="loading" @click="loadEvents">
          Refresh
        </v-btn>
        <v-btn v-if="canEdit" color="primary" prepend-icon="mdi-calendar-plus" @click="openDialog(null)">
          Add Event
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
        <v-btn size="small" color="error" variant="outlined" @click="loadEvents">Retry</v-btn>
      </div>
    </v-alert>

    <v-row dense class="mb-4">
      <v-col cols="12" sm="5" md="4">
        <v-text-field
          v-model="search"
          label="Search event title or location"
          prepend-inner-icon="mdi-magnify"
          variant="outlined"
          density="compact"
          clearable
          hide-details
        />
      </v-col>
      <v-col cols="6" sm="4" md="3">
        <v-select
          v-model="ministryFilter"
          :items="ministryFilterItems"
          label="Ministry"
          variant="outlined"
          density="compact"
          hide-details
        />
      </v-col>
      <v-col cols="6" sm="3" md="3">
        <v-select
          v-model="visibilityFilter"
          :items="[{ title: 'All Events', value: 'all' }, { title: 'Public (osucoc.org)', value: 'public' }, { title: 'Internal Only', value: 'internal' }]"
          label="Visibility"
          variant="outlined"
          density="compact"
          hide-details
        />
      </v-col>
    </v-row>

    <v-card v-if="loading && !hasLoaded" variant="outlined" class="pa-8 text-center">
      <v-progress-circular indeterminate color="primary" />
    </v-card>

    <v-alert v-else-if="hasLoaded && !loadError && filteredEvents.length === 0" type="info" variant="tonal">
      No events match the current filter.
    </v-alert>

    <v-card v-else variant="outlined">
      <v-table density="comfortable">
        <thead>
          <tr>
            <th>Date</th>
            <th>Event</th>
            <th>Ministry</th>
            <th>Status</th>
            <th>Website</th>
            <th v-if="canEdit" class="text-right">Actions</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="ev in filteredEvents" :key="ev.id">
            <td class="font-weight-medium text-no-wrap">
              {{ ev.start_date }}
              <span v-if="ev.end_date && ev.end_date !== ev.start_date" class="text-caption text-medium-emphasis">
                → {{ ev.end_date }}
              </span>
            </td>
            <td>
              <div class="font-weight-medium">{{ ev.title }}</div>
              <div class="text-caption text-medium-emphasis">
                {{ ev.location || 'Church Auditorium, Osu' }}
                <span v-if="ev.description"> · {{ ev.description }}</span>
              </div>
            </td>
            <td>
              <v-chip size="x-small" variant="tonal" color="indigo">{{ ev.ministry_slug }}</v-chip>
            </td>
            <td>
              <v-chip size="x-small" :color="ev.status === 'confirmed' ? 'success' : ev.status === 'cancelled' ? 'error' : 'warning'" variant="flat">
                {{ ev.status }}
              </v-chip>
            </td>
            <td>
              <v-chip size="x-small" :color="ev.is_public ? 'teal' : 'grey'" variant="outlined">
                {{ ev.is_public ? 'Public' : 'Internal' }}
              </v-chip>
            </td>
            <td v-if="canEdit" class="text-right">
              <v-btn size="x-small" variant="outlined" class="mr-1" @click="openDialog(ev)">Edit</v-btn>
              <v-btn v-if="canDelete" size="x-small" icon="mdi-delete-outline" variant="text" color="error" @click="deleteEvent(ev)" />
            </td>
          </tr>
        </tbody>
      </v-table>
    </v-card>

    <!-- Event Dialog -->
    <v-dialog v-model="dialog" max-width="580">
      <v-card>
        <v-card-title class="text-h6">{{ editingId ? 'Edit Event' : 'Add Calendar Event' }}</v-card-title>
        <v-card-text>
          <v-row dense>
            <v-col cols="12">
              <v-text-field v-model="form.title" label="Event Title *" variant="outlined" density="comfortable" />
            </v-col>
            <v-col cols="6">
              <v-text-field v-model="form.start_date" label="Start Date *" type="date" variant="outlined" density="compact" />
            </v-col>
            <v-col cols="6">
              <v-text-field v-model="form.end_date" label="End Date" type="date" variant="outlined" density="compact" />
            </v-col>
            <v-col cols="6">
              <v-select v-model="form.ministry_slug" :items="ministries" label="Ministry" variant="outlined" density="compact" />
            </v-col>
            <v-col cols="6">
              <v-select v-model="form.status" :items="['tentative', 'confirmed', 'completed', 'cancelled']" label="Status" variant="outlined" density="compact" />
            </v-col>
            <v-col cols="12">
              <v-text-field v-model="form.location" label="Location" variant="outlined" density="compact" />
            </v-col>
            <v-col cols="12">
              <v-textarea v-model="form.description" label="Description" variant="outlined" rows="2" />
            </v-col>
            <v-col cols="12">
              <v-checkbox v-model="form.is_public" label="Publish on www.osucoc.org public calendar" density="compact" hide-details />
            </v-col>
          </v-row>
        </v-card-text>
        <v-card-actions>
          <v-spacer />
          <v-btn variant="text" :disabled="saving" @click="dialog = false">Cancel</v-btn>
          <v-btn color="primary" :loading="saving" :disabled="!form.title.trim() || !form.start_date" @click="saveEvent">
            Save Event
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
  allowedRoles: ['super_admin', 'secretary', 'usher', 'visitation_lead', 'media_lead', 'ministry_leader'],
})

useHead({
  title: '2027 Master Calendar | Osu COC Admin',
})

const client = useSupabaseClient()
const user = useSupabaseUser()
const { hasRole } = useUserRole()

const canEdit = computed(() => hasRole(['super_admin', 'secretary', 'ministry_leader']))
const canDelete = computed(() => hasRole(['super_admin', 'secretary']))

const ministries = [
  'general', 'edification', 'evangelism', 'benevolence', 'media',
  'youth', 'men', 'women', 'children', 'marriage', 'building', 'finance', 'songs',
]
const ministryFilterItems = [{ title: 'All Ministries', value: 'all' }, ...ministries.map((m) => ({ title: m, value: m }))]

const events = ref([])
const loading = ref(true)
const hasLoaded = ref(false)
const loadError = ref('')
const feedbackMessage = ref('')
const feedbackType = ref('success')

const search = ref('')
const ministryFilter = ref('all')
const visibilityFilter = ref('all')

const dialog = ref(false)
const editingId = ref(null)
const saving = ref(false)
const form = ref({
  title: '',
  ministry_slug: 'edification',
  start_date: '2027-01-03',
  end_date: '',
  location: 'Church Auditorium, Osu',
  description: '',
  is_public: true,
  status: 'confirmed',
})

const filteredEvents = computed(() => {
  const q = (search.value || '').trim().toLowerCase()
  return events.value.filter((ev) => {
    if (ministryFilter.value !== 'all' && ev.ministry_slug !== ministryFilter.value) return false
    if (visibilityFilter.value === 'public' && !ev.is_public) return false
    if (visibilityFilter.value === 'internal' && ev.is_public) return false
    if (!q) return true
    return (
      (ev.title || '').toLowerCase().includes(q) ||
      (ev.location || '').toLowerCase().includes(q) ||
      (ev.description || '').toLowerCase().includes(q)
    )
  })
})

const loadEvents = async () => {
  loading.value = true
  loadError.value = ''
  try {
    const { data, error } = await client
      .from('church_events')
      .select('*')
      .order('start_date', { ascending: true })
      .limit(200)
    if (error) throw error
    events.value = data || []
    hasLoaded.value = true
  } catch (err) {
    loadError.value = err?.message || 'Failed to load calendar events.'
  } finally {
    loading.value = false
  }
}

const openDialog = (ev) => {
  if (ev) {
    editingId.value = ev.id
    form.value = {
      title: ev.title,
      ministry_slug: ev.ministry_slug,
      start_date: ev.start_date,
      end_date: ev.end_date || '',
      location: ev.location || '',
      description: ev.description || '',
      is_public: ev.is_public,
      status: ev.status,
    }
  } else {
    editingId.value = null
    form.value = {
      title: '',
      ministry_slug: 'edification',
      start_date: new Date().toISOString().slice(0, 10),
      end_date: '',
      location: 'Church Auditorium, Osu',
      description: '',
      is_public: true,
      status: 'confirmed',
    }
  }
  dialog.value = true
}

const saveEvent = async () => {
  saving.value = true
  try {
    const payload = {
      title: form.value.title.trim(),
      ministry_slug: form.value.ministry_slug,
      start_date: form.value.start_date,
      end_date: form.value.end_date || form.value.start_date,
      location: form.value.location.trim() || null,
      description: form.value.description.trim() || null,
      is_public: form.value.is_public,
      status: form.value.status,
      updated_at: new Date().toISOString(),
    }
    if (editingId.value) {
      const { error } = await client.from('church_events').update(payload).eq('id', editingId.value)
      if (error) throw error
    } else {
      const { error } = await client.from('church_events').insert({ ...payload, created_by: user.value?.id || null })
      if (error) throw error
    }
    dialog.value = false
    feedbackType.value = 'success'
    feedbackMessage.value = editingId.value ? 'Event updated.' : 'Event added to 2027 calendar.'
    await loadEvents()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to save event: ${err?.message || 'Unknown error'}`
  } finally {
    saving.value = false
  }
}

const deleteEvent = async (ev) => {
  if (!confirm(`Delete "${ev.title}"?`)) return
  try {
    const { error } = await client.from('church_events').delete().eq('id', ev.id)
    if (error) throw error
    feedbackType.value = 'success'
    feedbackMessage.value = 'Event deleted.'
    await loadEvents()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to delete event: ${err?.message || 'Unknown error'}`
  }
}

onMounted(() => {
  loadEvents()
})
</script>
