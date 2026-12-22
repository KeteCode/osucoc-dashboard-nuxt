<template>
  <v-container class="fill-height">
    <v-row align="center" justify="center">
      <v-col cols="12" sm="8" md="4">
        <v-card class="elevation-12 pa-4">
          <v-card-title class="text-center text-h5">
            Osu COC Admin Portal
          </v-card-title>
          <v-card-subtitle class="text-center mb-4">
            Set New Password
          </v-card-subtitle>

          <v-card-text>
            <form @submit.prevent="updatePassword">
              <ErrorAlert :error-msg="authError" class="mb-2" />
              <SuccessAlert :success-msg="authSuccess" class="mb-2" />

              <v-text-field
                v-model="password"
                type="password"
                label="New Password"
                prepend-inner-icon="mdi-lock-outline"
                variant="outlined"
                required
                class="mb-2"
              />

              <v-text-field
                v-model="passwordConfirm"
                type="password"
                label="Confirm New Password"
                prepend-inner-icon="mdi-lock-check-outline"
                variant="outlined"
                required
              />

              <v-btn
                type="submit"
                color="primary"
                block
                size="large"
                :loading="loading"
                :disabled="loading"
                class="mt-4"
              >
                Save New Password
              </v-btn>
            </form>
          </v-card-text>
        </v-card>
      </v-col>
    </v-row>
  </v-container>
</template>

<script setup>
import { ref, watch } from 'vue'

definePageMeta({
  layout: 'auth',
})

useHead({
  title: 'New Password | Osu COC Admin',
})

const password = ref('')
const passwordConfirm = ref('')
const client = useSupabaseClient()
const { clearProfile } = useUserRole()
const loading = ref(false)
const authSuccess = ref('')
const authError = ref('')

watch([password, passwordConfirm], () => {
  authError.value = ''
  authSuccess.value = ''
})

const updatePassword = async () => {
  if (password.value.length < 8) {
    authError.value = 'Password must be at least 8 characters.'
    return
  }
  if (password.value !== passwordConfirm.value) {
    authError.value = 'Passwords do not match.'
    return
  }

  loading.value = true
  authError.value = ''
  authSuccess.value = ''

  try {
    const { error } = await client.auth.updateUser({
      password: password.value,
    })

    if (error) {
      authError.value = error.message || 'Failed to update password.'
    } else {
      authSuccess.value = 'Password changed successfully! Redirecting to login...'
      clearProfile()
      await client.auth.signOut()
      setTimeout(() => navigateTo('/login', { replace: true }), 1800)
    }
  } catch (err) {
    authError.value = err?.message || 'Failed to update password.'
  } finally {
    loading.value = false
  }
}
</script>
