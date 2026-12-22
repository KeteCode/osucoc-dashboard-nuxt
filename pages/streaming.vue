<template>
  <v-container fluid>
    <v-row align="center" class="mb-2">
      <v-col>
        <h1 class="text-h4">Stream Management &amp; YouTube Automation</h1>
        <p class="text-subtitle-1 text-medium-emphasis">
          Control the Restreamer VM, configure automatic YouTube Live titles &amp; freeze-prevention resets, and monitor ingest logs.
        </p>
      </v-col>
      <v-col cols="auto">
        <v-btn variant="outlined" prepend-icon="mdi-refresh" :loading="loading" @click="loadAutomation">
          Refresh Automation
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

    <v-tabs v-model="activeTab" color="primary" class="mb-4">
      <v-tab value="vm">VM &amp; Ingest Control</v-tab>
      <v-tab value="automation">YouTube Automation &amp; OAuth</v-tab>
      <v-tab value="logs">Stream Event Logs ({{ logs.length }})</v-tab>
    </v-tabs>

    <v-window v-model="activeTab">
      <!-- TAB 1: Existing GCP Restreamer VM Control -->
      <v-window-item value="vm">
        <v-row>
          <v-col cols="12" md="6">
            <RestreamerControl />
          </v-col>
          <v-col cols="12" md="6">
            <v-card variant="outlined">
              <v-card-title>Streaming Information</v-card-title>
              <v-card-text>
                <p class="mb-2">
                  The Restreamer VM is configured to auto-shutdown after 6 hours of continuous operation to optimize GCP costs.
                </p>
                <p class="mb-2">
                  <strong>Status:</strong> Use the refresh button to get the latest status from GCP.
                </p>
                <p class="mb-2">
                  <strong>Active Ingest Source:</strong>
                  <v-chip size="x-small" color="indigo" variant="tonal" class="ml-1">
                    {{ settings.primary_ingest_source === 'local_server' ? 'Local Mini PC Booth Server' : 'GCP Restreamer VM' }}
                  </v-chip>
                </p>
                <p>
                  <strong>Note:</strong> Starting the VM can take up to 2 minutes before the RTMP link is active.
                </p>
              </v-card-text>
            </v-card>
          </v-col>
        </v-row>
      </v-window-item>

      <!-- TAB 2: YouTube Auto-Title & Freeze-Fix Automation -->
      <v-window-item value="automation">
        <v-row>
          <v-col cols="12" md="7">
            <v-card variant="outlined">
              <v-card-title class="text-subtitle-1 font-weight-bold">
                Broadcast Orchestration Settings
              </v-card-title>
              <v-card-text>
                <v-switch
                  v-model="settings.auto_title_enabled"
                  label="Automatically set YouTube Live broadcast title on stream start (Africa/Accra date)"
                  color="primary"
                  density="compact"
                />

                <v-text-field
                  v-model="settings.title_template"
                  label="YouTube Title Template ({date} and {day} tokens)"
                  variant="outlined"
                  density="comfortable"
                  class="mb-2"
                />

                <v-alert type="info" variant="tonal" density="compact" class="mb-4">
                  <strong>Live Preview:</strong> {{ previewTitle }}
                </v-alert>

                <v-switch
                  v-model="settings.auto_reset_youtube_enabled"
                  label="Auto-reset Restreamer YouTube output on ingest start (eliminates 'stuck video' freeze)"
                  color="primary"
                  density="compact"
                />

                <v-select
                  v-model="settings.primary_ingest_source"
                  :items="[
                    { title: 'GCP Restreamer VM (Current)', value: 'gcp_vm' },
                    { title: 'Local Mini PC Booth Server (2027 Zero-Cost Migration)', value: 'local_server' },
                  ]"
                  item-title="title"
                  item-value="value"
                  label="Primary Ingest Source"
                  variant="outlined"
                  density="comfortable"
                  class="mt-2"
                />

                <div class="d-flex justify-end mt-2">
                  <v-btn color="primary" prepend-icon="mdi-content-save" :loading="saving" @click="saveSettings">
                    Save Automation Settings
                  </v-btn>
                </div>
              </v-card-text>
            </v-card>
          </v-col>

          <v-col cols="12" md="5">
            <v-card variant="outlined">
              <v-card-title class="text-subtitle-1 font-weight-bold">
                YouTube Channel &amp; Webhook Health
              </v-card-title>
              <v-card-text>
                <div class="d-flex align-center justify-space-between mb-3">
                  <span>YouTube OAuth Account</span>
                  <v-chip :color="settings.youtube_connected ? 'success' : 'warning'" size="small" variant="flat">
                    {{ settings.youtube_connected ? 'Connected' : 'Not Linked' }}
                  </v-chip>
                </div>

                <div class="d-flex align-center justify-space-between mb-3">
                  <span>Google OAuth Env Vars</span>
                  <v-chip :color="oauthConfigured ? 'success' : 'warning'" size="small" variant="tonal">
                    {{ oauthConfigured ? 'Configured' : 'Pending Vercel Env' }}
                  </v-chip>
                </div>

                <div class="d-flex align-center justify-space-between mb-4">
                  <span>Webhook Shared Secret</span>
                  <v-chip :color="webhookConfigured ? 'success' : 'warning'" size="small" variant="tonal">
                    {{ webhookConfigured ? 'Configured' : 'Pending STREAM_WEBHOOK_SECRET' }}
                  </v-chip>
                </div>

                <v-btn
                  block
                  color="red-darken-2"
                  prepend-icon="mdi-youtube"
                  :disabled="!oauthConfigured"
                  href="/api/streaming/auth/login"
                >
                  {{ settings.youtube_connected ? 'Reconnect YouTube Channel' : 'Link Google YouTube Account' }}
                </v-btn>

                <p class="text-caption text-medium-emphasis mt-3">
                  Channel ID: <code>{{ settings.youtube_channel_id || 'UCa_yO-vx9AN86NJqpvyWQHw' }}</code>
                  <br />
                  Webhook Endpoint: <code>POST /api/streaming/webhook</code>
                </p>
              </v-card-text>
            </v-card>
          </v-col>
        </v-row>
      </v-window-item>

      <!-- TAB 3: Event Logs -->
      <v-window-item value="logs">
        <v-alert v-if="logs.length === 0" type="info" variant="tonal">
          No stream webhook events logged yet. Events appear automatically when the Restreamer daemon detects an active RTMP ingest.
        </v-alert>
        <v-card v-else variant="outlined">
          <v-table density="comfortable">
            <thead>
              <tr>
                <th>Timestamp</th>
                <th>Source</th>
                <th>Event</th>
                <th>Broadcast Title</th>
                <th>YT Reset</th>
                <th>Status</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="l in logs" :key="l.id">
                <td class="text-caption">{{ (l.created_at || '').replace('T', ' ').slice(0, 19) }}</td>
                <td><v-chip size="x-small" variant="tonal">{{ l.source }}</v-chip></td>
                <td>{{ l.event_type }} ({{ l.stream_name || 'live' }})</td>
                <td class="text-body-2">{{ l.broadcast_title || '—' }}</td>
                <td>
                  <v-chip size="x-small" :color="l.youtube_reset_triggered ? 'success' : 'default'" variant="tonal">
                    {{ l.youtube_reset_triggered ? 'Yes' : 'No' }}
                  </v-chip>
                </td>
                <td>
                  <v-chip size="x-small" color="indigo" variant="flat">{{ l.status }}</v-chip>
                </td>
              </tr>
            </tbody>
          </v-table>
        </v-card>
      </v-window-item>
    </v-window>
  </v-container>
</template>

<script setup>
import { ref, computed, onMounted } from 'vue'

definePageMeta({
  middleware: ['auth', 'role'],
  allowedRoles: ['super_admin', 'media_lead'],
})

useHead({
  title: 'Stream Management | Osu COC Admin',
})

const route = useRoute()
const activeTab = ref('vm')
const loading = ref(false)
const saving = ref(false)
const feedbackMessage = ref('')
const feedbackType = ref('success')

const settings = ref({
  auto_title_enabled: true,
  title_template: 'Sunday Worship Service — {date} | Church of Christ, Osu',
  auto_reset_youtube_enabled: true,
  primary_ingest_source: 'gcp_vm',
  youtube_channel_id: 'UCa_yO-vx9AN86NJqpvyWQHw',
  youtube_connected: false,
})
const logs = ref([])
const oauthConfigured = ref(false)
const webhookConfigured = ref(false)

const previewTitle = computed(() => {
  const now = new Date()
  const dateStr = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Africa/Accra',
    day: 'numeric',
    month: 'long',
    year: 'numeric',
  }).format(now)
  const dayStr = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Africa/Accra',
    weekday: 'long',
  }).format(now)
  return (settings.value.title_template || '')
    .replace(/\{date\}/g, dateStr)
    .replace(/\{day\}/g, dayStr)
})

const loadAutomation = async () => {
  loading.value = true
  try {
    const res = await $fetch('/api/streaming/settings')
    if (res?.settings) settings.value = res.settings
    logs.value = res?.logs || []
    oauthConfigured.value = Boolean(res?.oauthConfigured)
    webhookConfigured.value = Boolean(res?.webhookConfigured)
  } catch (err) {
    feedbackType.value = 'warning'
    feedbackMessage.value =
      err?.data?.statusMessage || 'Automation settings unavailable (apply Wave 5 migration first).'
  } finally {
    loading.value = false
  }
}

const saveSettings = async () => {
  saving.value = true
  feedbackMessage.value = ''
  try {
    const res = await $fetch('/api/streaming/settings', {
      method: 'PATCH',
      body: {
        auto_title_enabled: settings.value.auto_title_enabled,
        title_template: settings.value.title_template,
        auto_reset_youtube_enabled: settings.value.auto_reset_youtube_enabled,
        primary_ingest_source: settings.value.primary_ingest_source,
      },
    })
    if (res?.settings) settings.value = res.settings
    feedbackType.value = 'success'
    feedbackMessage.value = res?.message || 'Automation settings saved.'
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = err?.data?.statusMessage || err?.message || 'Failed to save settings.'
  } finally {
    saving.value = false
  }
}

onMounted(() => {
  if (route.query.yt_connected === '1') {
    activeTab.value = 'automation'
    feedbackType.value = 'success'
    feedbackMessage.value = 'YouTube channel linked successfully! Automatic broadcast titles are ready.'
  } else if (route.query.yt_error) {
    activeTab.value = 'automation'
    feedbackType.value = 'error'
    feedbackMessage.value = `YouTube OAuth failed: ${route.query.yt_error}`
  }
  loadAutomation()
})
</script>
