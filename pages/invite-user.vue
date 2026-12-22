<template>
  <v-container class="fill-height">
    <v-row align="center" justify="center">
      <v-col cols="12" sm="8" md="6">
        <v-card class="elevation-8 pa-4">
          <v-card-title class="text-center text-h5">
            Invite New User
          </v-card-title>
          <v-card-subtitle class="text-center mb-4">
            Pre-assign an operational role and send an invitation email.
          </v-card-subtitle>

          <v-card-text>
            <form @submit.prevent="sendInvitation">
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

              <v-text-field
                v-model="fullName"
                label="Full Name (optional)"
                prepend-inner-icon="mdi-account-outline"
                variant="outlined"
                :disabled="loading"
                class="mb-2"
              />

              <v-text-field
                v-model="email"
                label="Email Address"
                prepend-inner-icon="mdi-email-outline"
                variant="outlined"
                type="email"
                required
                :disabled="loading"
                class="mb-2"
              />

              <v-select
                v-model="selectedRole"
                :items="roleOptions"
                item-title="label"
                item-value="value"
                label="Operational Role"
                prepend-inner-icon="mdi-account-lock-outline"
                variant="outlined"
                required
                :disabled="loading"
                class="mb-2"
              />

              <div v-if="selectedRoleDescription" class="text-caption text-medium-emphasis mb-3 px-1">
                {{ selectedRoleDescription }}
              </div>

              <v-select
                v-if="selectedRole === 'visitation_lead'"
                v-model="selectedZone"
                :items="zoneOptions"
                item-title="label"
                item-value="value"
                label="Default Benevolence Zone (optional — can cover all 4 zones)"
                prepend-inner-icon="mdi-map-marker-radius-outline"
                variant="outlined"
                clearable
                :disabled="loading"
                class="mb-2"
              />

              <v-btn
                type="submit"
                color="primary"
                block
                size="large"
                :loading="loading"
                :disabled="!email || !selectedRole || loading"
                class="mt-4"
              >
                Send Invitation
              </v-btn>
            </form>
          </v-card-text>

          <v-card-actions class="justify-center">
            <v-btn variant="text" to="/users" prepend-icon="mdi-arrow-left">
              Back to Users &amp; Roles
            </v-btn>
          </v-card-actions>
        </v-card>
      </v-col>
    </v-row>
  </v-container>
</template>

<script setup>
import { ref, computed } from 'vue'
import { ROLE_META, VALID_ROLES } from '~/composables/useUserRole'

definePageMeta({
  middleware: ['auth', 'role'],
  allowedRoles: ['super_admin'],
})

useHead({
  title: 'Invite User | Osu COC Admin',
})

const email = ref('')
const fullName = ref('')
const selectedRole = ref('usher')
const selectedZone = ref(null)
const loading = ref(false)
const responseMessage = ref('')
const responseType = ref('success')

const roleOptions = VALID_ROLES.map((r) => ({
  value: r,
  label: ROLE_META[r].label,
}))

const selectedRoleDescription = computed(() => {
  return ROLE_META[selectedRole.value]?.description || ''
})

const zoneOptions = [
  { value: 1, label: 'Zone 1 — Osu, La, Cantonments, Labone, Burma Camp' },
  { value: 2, label: 'Zone 2 — Ofankor, Pokuase, Oyarifa, Amasaman, Medie' },
  { value: 3, label: 'Zone 3 — Lashibi, Teshie, Nungua, Spintex, Tema' },
  { value: 4, label: 'Zone 4 — Adabraka, Asylum Down, Kaneshie, Odorkor, Achimota, Dansoman' },
]

const sendInvitation = async () => {
  if (!email.value || !selectedRole.value) return

  loading.value = true
  responseMessage.value = ''

  try {
    const res = await $fetch('/api/invite', {
      method: 'POST',
      body: {
        email: email.value.trim(),
        fullName: fullName.value.trim() || undefined,
        role: selectedRole.value,
        zoneId: selectedRole.value === 'visitation_lead' ? selectedZone.value : undefined,
      },
    })

    responseType.value = 'success'
    responseMessage.value = res.message || `Invitation sent to ${email.value}.`
    email.value = ''
    fullName.value = ''
    selectedZone.value = null
  } catch (err) {
    responseType.value = 'error'
    responseMessage.value = err?.data?.statusMessage || err?.data?.message || err?.message || 'Failed to send invitation.'
    console.error('Error sending invitation:', err)
  } finally {
    loading.value = false
  }
}
</script>
