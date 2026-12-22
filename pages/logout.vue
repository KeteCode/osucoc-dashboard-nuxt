<template>
  <v-container class="fill-height">
    <v-row align="center" justify="center">
      <v-col cols="auto" class="text-center">
        <v-progress-circular indeterminate color="primary" class="mb-3" />
        <div class="text-body-2 text-medium-emphasis">Signing out...</div>
      </v-col>
    </v-row>
  </v-container>
</template>

<script setup>
import { onMounted } from 'vue'

definePageMeta({
  layout: 'auth',
})

const client = useSupabaseClient()
const { clearProfile } = useUserRole()

onMounted(async () => {
  clearProfile()
  try {
    await client.auth.signOut()
  } catch (err) {
    console.error('Error signing out:', err)
  }
  await navigateTo('/login', { replace: true })
})
</script>
