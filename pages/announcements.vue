<template>
  <v-container fluid>
    <v-row align="center" class="mb-2">
      <v-col>
        <h1 class="text-h4">Secretary's Desk — Announcements</h1>
        <p class="text-subtitle-1 text-medium-emphasis">
          Publish weekly church announcements, Wednesday Bible Class &amp; Friday Prayer topics to osucoc.org, Sunday slides, WhatsApp, and Compass-Wiki.
        </p>
      </v-col>
      <v-col cols="auto" class="d-flex flex-wrap ga-2">
        <v-btn
          color="success"
          variant="tonal"
          prepend-icon="mdi-whatsapp"
          :disabled="publishedActive.length === 0"
          @click="copyWhatsAppBulletin"
        >
          Copy WhatsApp Bulletin
        </v-btn>
        <v-btn
          variant="outlined"
          prepend-icon="mdi-printer"
          :disabled="publishedActive.length === 0"
          @click="printBulletin"
        >
          Print Bulletin
        </v-btn>
        <v-btn
          v-if="canDraft"
          color="primary"
          prepend-icon="mdi-bullhorn-outline"
          @click="openComposer(null)"
        >
          New Announcement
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
        <v-btn size="small" color="error" variant="outlined" @click="loadAnnouncements">Retry</v-btn>
      </div>
    </v-alert>

    <!-- Filters -->
    <v-row dense class="mb-4 no-print">
      <v-col cols="12" sm="5" md="4">
        <v-text-field
          v-model="search"
          label="Search title, body, or speaker"
          prepend-inner-icon="mdi-magnify"
          variant="outlined"
          density="compact"
          clearable
          hide-details
        />
      </v-col>
      <v-col cols="6" sm="4" md="3">
        <v-select
          v-model="categoryFilter"
          :items="categoryFilterItems"
          label="Category"
          variant="outlined"
          density="compact"
          hide-details
        />
      </v-col>
      <v-col cols="6" sm="3" md="3">
        <v-select
          v-model="statusFilter"
          :items="statusFilterItems"
          label="Status"
          variant="outlined"
          density="compact"
          hide-details
        />
      </v-col>
    </v-row>

    <v-card v-if="loading && !hasLoaded" variant="outlined" class="pa-8 text-center">
      <v-progress-circular indeterminate color="primary" />
    </v-card>

    <v-alert
      v-else-if="hasLoaded && !loadError && filteredAnnouncements.length === 0"
      type="info"
      variant="tonal"
    >
      No announcements match the current filter.
    </v-alert>

    <!-- Announcements List -->
    <v-row v-else>
      <v-col v-for="ann in filteredAnnouncements" :key="ann.id" cols="12" md="6">
        <v-card variant="outlined" class="h-100 d-flex flex-column">
          <v-card-title class="d-flex align-center justify-space-between ga-2 pb-1">
            <span class="text-subtitle-1 font-weight-bold text-wrap">{{ ann.title }}</span>
            <v-chip :color="statusColor(ann.status)" size="x-small" variant="flat">
              {{ ann.status }}
            </v-chip>
          </v-card-title>

          <v-card-subtitle class="d-flex flex-wrap align-center ga-1 mb-2">
            <v-chip size="x-small" :color="categoryColor(ann.category)" variant="tonal">
              {{ categoryLabel(ann.category) }}
            </v-chip>
            <span class="text-caption ml-1">
              {{ ann.publish_from }}{{ ann.publish_until ? ` → ${ann.publish_until}` : '' }}
            </span>
            <span v-if="ann.resource_person" class="text-caption ml-2">
              · Resource: <strong>{{ ann.resource_person }}</strong>
            </span>
          </v-card-subtitle>

          <v-card-text class="flex-grow-1 text-body-2" style="white-space: pre-line">
            {{ ann.body }}
          </v-card-text>

          <v-divider />

          <v-card-actions class="d-flex flex-wrap justify-space-between ga-1 px-3 py-2 no-print">
            <div class="d-flex flex-wrap ga-1">
              <v-chip v-if="ann.show_on_website" size="x-small" variant="outlined" color="indigo">Website</v-chip>
              <v-chip v-if="ann.show_on_slides" size="x-small" variant="outlined" color="teal">Slides</v-chip>
              <v-chip v-if="ann.show_in_bulletin" size="x-small" variant="outlined">Bulletin</v-chip>
              <v-chip
                size="x-small"
                :color="wikiBadgeColor(ann.wiki_sync_status)"
                variant="tonal"
              >
                Wiki: {{ ann.wiki_sync_status }}{{ ann.wiki_doc_id ? ` (${ann.wiki_doc_id})` : '' }}
              </v-chip>
            </div>

            <div class="d-flex ga-1">
              <v-btn
                v-if="canPublish"
                size="x-small"
                variant="tonal"
                color="deep-purple"
                prepend-icon="mdi-book-sync-outline"
                :loading="pushingWikiId === ann.id"
                @click="pushToWiki(ann)"
              >
                Compass-Wiki
              </v-btn>
              <v-btn v-if="canDraft" size="x-small" variant="outlined" @click="openComposer(ann)">
                Edit
              </v-btn>
              <v-btn
                v-if="canPublish"
                size="x-small"
                icon="mdi-delete-outline"
                variant="text"
                color="error"
                @click="deleteAnnouncement(ann)"
              />
            </div>
          </v-card-actions>
        </v-card>
      </v-col>
    </v-row>

    <!-- Composer Dialog -->
    <v-dialog v-model="dialog" max-width="640">
      <v-card>
        <v-card-title class="text-h6">
          {{ editingId ? 'Edit Announcement' : 'New Announcement' }}
        </v-card-title>
        <v-card-text>
          <v-row dense>
            <v-col cols="12" sm="6">
              <v-select
                v-model="form.category"
                :items="categoryOptions"
                item-title="label"
                item-value="value"
                label="Category"
                variant="outlined"
                density="comfortable"
              />
            </v-col>
            <v-col cols="12" sm="6">
              <v-select
                v-model="form.status"
                :items="canPublish ? ['draft', 'approved', 'published', 'archived'] : ['draft']"
                label="Status"
                variant="outlined"
                density="comfortable"
              />
            </v-col>
            <v-col cols="12">
              <v-text-field
                v-model="form.title"
                label="Headline / Topic *"
                variant="outlined"
                density="comfortable"
              />
            </v-col>
            <v-col v-if="form.category === 'wed_bible_class' || form.category === 'fri_prayer' || form.category === 'ministry_event'" cols="12">
              <v-text-field
                v-model="form.resource_person"
                label="Resource Person / Speaker / Lead"
                variant="outlined"
                density="comfortable"
              />
            </v-col>
            <v-col cols="12">
              <v-textarea
                v-model="form.body"
                label="Announcement Details *"
                variant="outlined"
                rows="4"
              />
            </v-col>
            <v-col cols="6">
              <v-text-field v-model="form.publish_from" label="Publish From" type="date" variant="outlined" density="compact" />
            </v-col>
            <v-col cols="6">
              <v-text-field v-model="form.publish_until" label="Expires After (optional)" type="date" variant="outlined" density="compact" />
            </v-col>
            <v-col cols="4">
              <v-checkbox v-model="form.show_on_website" label="osucoc.org" density="compact" hide-details />
            </v-col>
            <v-col cols="4">
              <v-checkbox v-model="form.show_on_slides" label="Sunday Slides" density="compact" hide-details />
            </v-col>
            <v-col cols="4">
              <v-checkbox v-model="form.show_in_bulletin" label="Bulletin" density="compact" hide-details />
            </v-col>
          </v-row>
        </v-card-text>
        <v-card-actions>
          <v-spacer />
          <v-btn variant="text" :disabled="saving" @click="dialog = false">Cancel</v-btn>
          <v-btn color="primary" :loading="saving" :disabled="!form.title.trim() || !form.body.trim()" @click="saveAnnouncement">
            Save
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
  title: 'Announcements | Osu COC Admin',
})

const client = useSupabaseClient()
const user = useSupabaseUser()
const { hasRole } = useUserRole()

const canDraft = computed(() => hasRole(['super_admin', 'secretary', 'ministry_leader']))
const canPublish = computed(() => hasRole(['super_admin', 'secretary']))

const announcements = ref([])
const loading = ref(true)
const hasLoaded = ref(false)
const loadError = ref('')
const feedbackMessage = ref('')
const feedbackType = ref('success')
const pushingWikiId = ref(null)

const search = ref('')
const categoryFilter = ref('all')
const statusFilter = ref('active')

const dialog = ref(false)
const editingId = ref(null)
const saving = ref(false)
const form = ref({
  title: '',
  body: '',
  category: 'general',
  resource_person: '',
  publish_from: new Date().toISOString().slice(0, 10),
  publish_until: '',
  show_on_website: true,
  show_on_slides: true,
  show_in_bulletin: true,
  status: 'draft',
})

const categoryOptions = [
  { value: 'general', label: 'General Announcement' },
  { value: 'wed_bible_class', label: 'Wednesday Bible Class Topic' },
  { value: 'fri_prayer', label: 'Friday Prayer Fellowship Topics' },
  { value: 'ministry_event', label: 'Ministry Programme / Event' },
  { value: 'thanksgiving', label: 'Thanksgiving / Celebration' },
  { value: 'bereavement', label: 'Bereavement / Funeral Notice' },
  { value: 'urgent', label: 'Urgent Notice' },
]

const categoryFilterItems = [
  { title: 'All Categories', value: 'all' },
  ...categoryOptions.map((c) => ({ title: c.label, value: c.value })),
]

const statusFilterItems = [
  { title: 'Draft + Published', value: 'active' },
  { title: 'Published Only', value: 'published' },
  { title: 'Drafts Only', value: 'draft' },
  { title: 'Archived', value: 'archived' },
  { title: 'All', value: 'all' },
]

const categoryLabel = (c) => categoryOptions.find((o) => o.value === c)?.label || c
const categoryColor = (c) => {
  if (c === 'wed_bible_class') return 'teal'
  if (c === 'fri_prayer') return 'deep-purple'
  if (c === 'urgent' || c === 'bereavement') return 'error'
  return 'indigo'
}
const statusColor = (s) => (s === 'published' ? 'success' : s === 'archived' ? 'grey' : 'warning')
const wikiBadgeColor = (s) => (s === 'synced' ? 'success' : s === 'pending_sync' ? 'warning' : 'default')

const publishedActive = computed(() => {
  const today = new Date().toISOString().slice(0, 10)
  return announcements.value.filter(
    (a) => a.status === 'published' && a.publish_from <= today && (!a.publish_until || a.publish_until >= today)
  )
})

const filteredAnnouncements = computed(() => {
  const q = (search.value || '').trim().toLowerCase()
  return announcements.value.filter((a) => {
    if (statusFilter.value === 'active' && a.status === 'archived') return false
    if (statusFilter.value !== 'active' && statusFilter.value !== 'all' && a.status !== statusFilter.value) return false
    if (categoryFilter.value !== 'all' && a.category !== categoryFilter.value) return false
    if (!q) return true
    return (
      (a.title || '').toLowerCase().includes(q) ||
      (a.body || '').toLowerCase().includes(q) ||
      (a.resource_person || '').toLowerCase().includes(q)
    )
  })
})

const loadAnnouncements = async () => {
  loading.value = true
  loadError.value = ''
  try {
    const { data, error } = await client
      .from('announcements')
      .select('*')
      .order('publish_from', { ascending: false })
      .order('created_at', { ascending: false })
      .limit(100)
    if (error) throw error
    announcements.value = data || []
    hasLoaded.value = true
  } catch (err) {
    loadError.value = err?.message || 'Failed to load announcements.'
  } finally {
    loading.value = false
  }
}

const openComposer = (ann) => {
  if (ann) {
    editingId.value = ann.id
    form.value = {
      title: ann.title,
      body: ann.body,
      category: ann.category,
      resource_person: ann.resource_person || '',
      publish_from: ann.publish_from,
      publish_until: ann.publish_until || '',
      show_on_website: ann.show_on_website,
      show_on_slides: ann.show_on_slides,
      show_in_bulletin: ann.show_in_bulletin,
      status: ann.status,
    }
  } else {
    editingId.value = null
    form.value = {
      title: '',
      body: '',
      category: 'general',
      resource_person: '',
      publish_from: new Date().toISOString().slice(0, 10),
      publish_until: '',
      show_on_website: true,
      show_on_slides: true,
      show_in_bulletin: true,
      status: canPublish.value ? 'published' : 'draft',
    }
  }
  dialog.value = true
}

const saveAnnouncement = async () => {
  saving.value = true
  try {
    const payload = {
      title: form.value.title.trim(),
      body: form.value.body.trim(),
      category: form.value.category,
      resource_person: form.value.resource_person.trim() || null,
      publish_from: form.value.publish_from,
      publish_until: form.value.publish_until || null,
      show_on_website: form.value.show_on_website,
      show_on_slides: form.value.show_on_slides,
      show_in_bulletin: form.value.show_in_bulletin,
      status: canPublish.value ? form.value.status : 'draft',
      updated_at: new Date().toISOString(),
    }

    if (editingId.value) {
      const { error } = await client.from('announcements').update(payload).eq('id', editingId.value)
      if (error) throw error
    } else {
      const { error } = await client.from('announcements').insert({
        ...payload,
        created_by: user.value?.id || null,
        approved_by: payload.status === 'published' ? user.value?.id || null : null,
      })
      if (error) throw error
    }

    dialog.value = false
    feedbackType.value = 'success'
    feedbackMessage.value = editingId.value ? 'Announcement updated.' : 'Announcement saved.'
    await loadAnnouncements()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to save announcement: ${err?.message || 'Unknown error'}`
  } finally {
    saving.value = false
  }
}

const deleteAnnouncement = async (ann) => {
  if (!confirm(`Delete "${ann.title}"?`)) return
  try {
    const { error } = await client.from('announcements').delete().eq('id', ann.id)
    if (error) throw error
    feedbackType.value = 'success'
    feedbackMessage.value = 'Announcement deleted.'
    await loadAnnouncements()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to delete: ${err?.message || 'Unknown error'}`
  }
}

const pushToWiki = async (ann) => {
  pushingWikiId.value = ann.id
  feedbackMessage.value = ''
  try {
    const res = await $fetch('/api/wiki/push', {
      method: 'POST',
      body: { announcementId: ann.id },
    })
    feedbackType.value = res.synced ? 'success' : 'warning'
    feedbackMessage.value = res.message

    // If Compass-Wiki is offline/unconfigured, trigger clean Markdown download fallback
    if (!res.synced && res.markdown) {
      const blob = new Blob([res.markdown], { type: 'text/markdown;charset=utf-8' })
      const url = URL.createObjectURL(blob)
      const a = document.createElement('a')
      a.href = url
      a.download = res.filename || 'announcement.md'
      a.click()
      URL.revokeObjectURL(url)
    }

    await loadAnnouncements()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = err?.data?.statusMessage || err?.message || 'Compass-Wiki sync failed.'
  } finally {
    pushingWikiId.value = null
  }
}

const copyWhatsAppBulletin = async () => {
  const lines = [
    '*CHURCH OF CHRIST, OSU — WEEKLY ANNOUNCEMENTS*',
    '',
  ]
  for (const ann of publishedActive.value) {
    lines.push(`• *${ann.title}*${ann.resource_person ? ` (${ann.resource_person})` : ''}`)
    lines.push(`  ${ann.body}`)
    lines.push('')
  }
  lines.push('Full details & schedule: www.osucoc.org')
  try {
    await navigator.clipboard.writeText(lines.join('\n'))
    feedbackType.value = 'success'
    feedbackMessage.value = `Copied ${publishedActive.value.length} active announcement(s) for WhatsApp.`
  } catch {
    feedbackType.value = 'info'
    feedbackMessage.value = 'Clipboard unavailable.'
  }
}

const printBulletin = () => {
  if (typeof window !== 'undefined') window.print()
}

onMounted(() => {
  loadAnnouncements()
})
</script>

<style scoped>
@media print {
  .no-print {
    display: none !important;
  }
}
</style>
