<template>
  <v-layout>
    <v-app-bar color="primary" elevation="2">
      <v-app-bar-nav-icon variant="text" @click.stop="drawer = !drawer" />

      <v-toolbar-title class="cursor-pointer" @click="navigateTo('/')">
        Osu Church Of Christ
      </v-toolbar-title>

      <v-spacer />

      <v-chip
        v-if="isActive"
        size="small"
        color="white"
        variant="outlined"
        class="mr-3 d-none d-sm-inline-flex"
      >
        {{ roleMeta.label }}
      </v-chip>

      <v-btn
        variant="text"
        icon="mdi-logout"
        title="Logout"
        to="/logout"
      />
    </v-app-bar>

    <v-navigation-drawer v-model="drawer" location="left" temporary>
      <div class="pa-4 pb-2" v-if="profile">
        <div class="text-subtitle-2 font-weight-bold text-truncate">
          {{ profile.full_name || profile.email }}
        </div>
        <v-chip :color="roleMeta.color" size="x-small" variant="tonal" class="mt-1">
          {{ roleMeta.label }}
        </v-chip>
      </div>
      <v-divider v-if="profile" class="mb-1" />
      <NavigationList />
    </v-navigation-drawer>

    <v-main>
      <v-container fluid>
        <slot />
      </v-container>
    </v-main>
  </v-layout>
</template>

<script setup>
import { ref, watch } from 'vue'
import { useRoute } from 'vue-router'

const drawer = ref(false)
const route = useRoute()
const { profile, roleMeta, isActive } = useUserRole()

watch(() => route.path, () => {
  drawer.value = false
})
</script>

<style scoped>
.cursor-pointer {
  cursor: pointer;
}
</style>
