<template>
  <v-container class="fill-height">
    <v-row align="center" justify="center">
      <v-col cols="12" sm="8" md="4">
        <v-card class="elevation-12 pa-4">
          <v-card-title class="text-center text-h5">
            Osu COC Admin Portal
          </v-card-title>
          <v-card-subtitle class="text-center mb-4">
            Sign in to continue
          </v-card-subtitle>

          <v-card-text>
            <form @submit.prevent="login">
              <ErrorAlert :error-msg="authError" class="mb-3" />

              <v-text-field
                v-model="email"
                label="Email address"
                prepend-inner-icon="mdi-email-outline"
                variant="outlined"
                type="email"
                autocomplete="email"
                required
                class="mb-2"
              />

              <v-text-field
                v-model="password"
                label="Password"
                prepend-inner-icon="mdi-lock-outline"
                variant="outlined"
                type="password"
                autocomplete="current-password"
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
                Sign In
              </v-btn>
            </form>

            <v-row align="center" class="my-4">
              <v-divider />
              <span class="px-3 text-overline">OR</span>
              <v-divider />
            </v-row>

            <v-btn
              variant="outlined"
              block
              size="large"
              :loading="googleLoading"
              :disabled="loading || googleLoading"
              @click="signInWithGoogle"
            >
              <v-icon start icon="mdi-google" />
              Sign in with Google
            </v-btn>
            <div class="text-caption text-medium-emphasis text-center mt-2">
              New Google sign-ins require Super Admin role approval before viewing congregation records.
            </div>
          </v-card-text>

          <v-card-actions class="justify-center">
            <NuxtLink to="/forgot-password">
              <v-btn variant="text" size="small">Forgot your password?</v-btn>
            </NuxtLink>
          </v-card-actions>
        </v-card>
      </v-col>
    </v-row>
  </v-container>
</template>

<script setup>
import { ref, watch, watchEffect } from 'vue'

definePageMeta({
  layout: 'auth',
})

useHead({
  title: 'Login | Osu COC Admin',
})

const user = useSupabaseUser()
const client = useSupabaseClient()
const router = useRouter()

const loading = ref(false)
const googleLoading = ref(false)
const authError = ref('')
const email = ref('')
const password = ref('')

watchEffect(() => {
  if (user.value) {
    router.push('/')
  }
})

watch([email, password], () => {
  authError.value = ''
})

const login = async () => {
  loading.value = true
  authError.value = ''
  try {
    const { error } = await client.auth.signInWithPassword({
      email: email.value.trim(),
      password: password.value,
    })
    if (error) {
      authError.value = error.message || 'Invalid login credentials.'
    }
  } catch (err) {
    authError.value = err?.message || 'Unable to sign in. Please try again.'
  } finally {
    loading.value = false
  }
}

const signInWithGoogle = async () => {
  googleLoading.value = true
  authError.value = ''
  try {
    const { error } = await client.auth.signInWithOAuth({
      provider: 'google',
      options: {
        redirectTo: typeof window !== 'undefined' ? `${window.location.origin}/` : undefined,
      },
    })
    if (error) {
      authError.value = error.message || 'Failed to sign in with Google.'
      console.error('Google sign in error:', error)
    }
  } catch (err) {
    authError.value = err?.message || 'Failed to start Google sign-in.'
  } finally {
    googleLoading.value = false
  }
}
</script>
