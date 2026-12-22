<template>
  <v-container class="fill-height">
    <v-row align="center" justify="center">
      <v-col cols="12" sm="8" md="5">
        <v-card class="elevation-8 pa-6 text-center">
          <v-icon
            icon="mdi-shield-account-outline"
            color="warning"
            size="64"
            class="mb-3"
          />

          <v-card-title class="text-h5 font-weight-bold justify-center">
            Account Pending Approval
          </v-card-title>

          <v-card-subtitle class="mb-4 text-wrap">
            Church of Christ, Osu — Admin Portal
          </v-card-subtitle>

          <v-card-text>
            <p class="text-body-1 mb-3">
              You are signed in as
              <strong>{{ userEmail }}</strong>,
              but your account has not yet been assigned an active role.
            </p>
            <p class="text-body-2 text-medium-emphasis mb-4">
              For congregation privacy, access to member records and ministry tools requires approval from a Church Super Admin.
            </p>

            <v-alert
              v-if="statusMessage"
              :type="statusType"
              variant="tonal"
              class="mb-4 text-left"
              closable
              @click:close="statusMessage = ''"
            >
              {{ statusMessage }}
            </v-alert>

            <v-btn
              color="primary"
              block
              size="large"
              :loading="checking"
              class="mb-3"
              @click="checkApproval"
            >
              <v-icon start icon="mdi-refresh" />
              Check Approval Status
            </v-btn>

            <v-btn
              variant="outlined"
              color="error"
              block
              @click="signOut"
            >
              <v-icon start icon="mdi-logout" />
              Sign Out
            </v-btn>
          </v-card-text>
        </v-card>
      </v-col>
    </v-row>
  </v-container>
</template>

<script setup>
import { ref, computed } from 'vue'

definePageMeta({
  layout: 'auth',
})

useHead({
  title: 'Pending Approval | Osu COC Admin',
})

const user = useSupabaseUser()
const client = useSupabaseClient()
const { fetchProfile, isActive, role, clearProfile } = useUserRole()

const checking = ref(false)
const statusMessage = ref('')
const statusType = ref('info')

const userEmail = computed(() => user.value?.email || 'your account')

const checkApproval = async () => {
  checking.value = true
  statusMessage.value = ''
  try {
    await fetchProfile(true)
    if (isActive.value) {
      statusType.value = 'success'
      statusMessage.value = 'Your account is active! Redirecting...'
      const dest = role.value === 'usher' ? '/mark-attendance' : '/'
      await navigateTo(dest, { replace: true })
    } else {
      statusType.value = 'info'
      statusMessage.value = 'Still awaiting Super Admin approval. Please contact the Church Secretary or IT Lead.'
    }
  } catch (err) {
    statusType.value = 'error'
    statusMessage.value = err?.message || 'Unable to check status. Please try again.'
  } finally {
    checking.value = false
  }
}

const signOut = async () => {
  clearProfile()
  await client.auth.signOut()
  await navigateTo('/login', { replace: true })
}
</script>
