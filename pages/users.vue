<template>
  <v-container fluid>
    <v-row align="center" class="mb-2">
      <v-col>
        <h1 class="text-h4">User Administration &amp; Roles</h1>
        <p class="text-subtitle-1 text-medium-emphasis">
          Approve pending sign-ins, assign operational roles, and map Benevolence zone leaders.
        </p>
      </v-col>
      <v-col cols="auto" class="d-flex ga-2">
        <v-btn
          variant="outlined"
          prepend-icon="mdi-refresh"
          :loading="loading"
          @click="loadUsers"
        >
          Refresh
        </v-btn>
        <v-btn
          v-if="isSuperAdmin"
          color="primary"
          prepend-icon="mdi-account-plus-outline"
          to="/invite-user"
        >
          Invite User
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

    <!-- Pending Approvals Banner -->
    <v-alert
      v-if="pendingCount > 0"
      type="warning"
      variant="tonal"
      border="start"
      class="mb-4"
    >
      <strong>{{ pendingCount }} account(s) awaiting approval.</strong>
      Assign an active role and toggle Active to grant dashboard access.
    </v-alert>

    <!-- Error State -->
    <v-alert
      v-if="loadError"
      type="error"
      variant="tonal"
      class="mb-4"
    >
      <div class="d-flex align-center justify-space-between flex-wrap ga-2">
        <span>{{ loadError }}</span>
        <v-btn size="small" color="error" variant="outlined" @click="loadUsers">
          Retry
        </v-btn>
      </div>
    </v-alert>

    <!-- Search & Filter -->
    <v-row class="mb-2">
      <v-col cols="12" sm="6" md="4">
        <v-text-field
          v-model="search"
          label="Search by name or email"
          prepend-inner-icon="mdi-magnify"
          variant="outlined"
          density="compact"
          clearable
          hide-details
        />
      </v-col>
      <v-col cols="12" sm="6" md="3">
        <v-select
          v-model="roleFilter"
          :items="roleFilterOptions"
          label="Filter by role"
          variant="outlined"
          density="compact"
          hide-details
        />
      </v-col>
    </v-row>

    <!-- Loading -->
    <v-card v-if="loading && users.length === 0" class="pa-8 text-center" variant="outlined">
      <v-progress-circular indeterminate color="primary" class="mb-3" />
      <div class="text-body-2 text-medium-emphasis">Loading users and roles...</div>
    </v-card>

    <!-- Empty -->
    <v-alert
      v-else-if="!loading && !loadError && filteredUsers.length === 0"
      type="info"
      variant="tonal"
    >
      No users match the current filter.
    </v-alert>

    <!-- Users Table -->
    <v-card v-else variant="outlined" class="mb-6">
      <v-table density="comfortable">
        <thead>
          <tr>
            <th>User</th>
            <th>Role</th>
            <th>Status</th>
            <th>Zone</th>
            <th v-if="isSuperAdmin" class="text-right">Actions</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="u in filteredUsers" :key="u.id">
            <td>
              <div class="font-weight-medium">{{ u.full_name || '(No name set)' }}</div>
              <div class="text-caption text-medium-emphasis">{{ u.email || u.id }}</div>
            </td>
            <td>
              <v-chip
                :color="getRoleMeta(u.role).color"
                size="small"
                variant="tonal"
              >
                {{ getRoleMeta(u.role).label }}
              </v-chip>
            </td>
            <td>
              <v-chip
                :color="u.is_active && u.role !== 'pending' ? 'success' : 'warning'"
                size="small"
                variant="flat"
              >
                {{ u.is_active && u.role !== 'pending' ? 'Active' : 'Pending / Inactive' }}
              </v-chip>
            </td>
            <td>
              <span v-if="u.zone_id">{{ zoneName(u.zone_id) }}</span>
              <span v-else class="text-medium-emphasis">—</span>
            </td>
            <td v-if="isSuperAdmin" class="text-right">
              <v-btn
                size="small"
                :color="!u.is_active || u.role === 'pending' ? 'primary' : 'default'"
                :variant="!u.is_active || u.role === 'pending' ? 'flat' : 'outlined'"
                @click="openEdit(u)"
              >
                {{ !u.is_active || u.role === 'pending' ? 'Approve / Assign' : 'Edit' }}
              </v-btn>
            </td>
          </tr>
        </tbody>
      </v-table>
    </v-card>

    <!-- Pending Email Invites -->
    <v-card v-if="pendingInvites.length > 0" variant="outlined">
      <v-card-title class="text-h6">
        Pending Email Invitations ({{ pendingInvites.length }})
      </v-card-title>
      <v-table density="compact">
        <thead>
          <tr>
            <th>Email</th>
            <th>Pre-Assigned Role</th>
            <th>Zone</th>
            <th>Invited</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="inv in pendingInvites" :key="inv.email">
            <td>{{ inv.email }}</td>
            <td>
              <v-chip :color="getRoleMeta(inv.role).color" size="small" variant="tonal">
                {{ getRoleMeta(inv.role).label }}
              </v-chip>
            </td>
            <td>{{ inv.zone_id ? zoneName(inv.zone_id) : '—' }}</td>
            <td>{{ formatDate(inv.invited_at) }}</td>
          </tr>
        </tbody>
      </v-table>
    </v-card>

    <!-- Edit Role & Zone Dialog -->
    <v-dialog v-model="editDialog" max-width="520">
      <v-card v-if="editingUser">
        <v-card-title class="text-h6">
          Manage Access — {{ editingUser.full_name || editingUser.email }}
        </v-card-title>
        <v-card-text>
          <v-text-field
            v-model="editForm.full_name"
            label="Full Name"
            variant="outlined"
            density="comfortable"
            class="mb-3"
          />

          <v-select
            v-model="editForm.role"
            :items="editableRoleItems"
            item-title="label"
            item-value="value"
            label="Operational Role"
            variant="outlined"
            density="comfortable"
            class="mb-3"
          />

          <v-select
            v-model="editForm.zone_id"
            :items="zoneOptions"
            item-title="label"
            item-value="value"
            label="Assigned Benevolence Zone (optional)"
            variant="outlined"
            density="comfortable"
            clearable
            class="mb-3"
          />

          <v-switch
            v-model="editForm.is_active"
            color="success"
            label="Account Active (allows dashboard access)"
            :disabled="editingUser.id === currentUserId"
            hide-details
          />
          <div v-if="editingUser.id === currentUserId" class="text-caption text-medium-emphasis mt-1">
            You cannot deactivate or demote your own Super Admin account.
          </div>
        </v-card-text>
        <v-card-actions>
          <v-spacer />
          <v-btn variant="text" :disabled="saving" @click="editDialog = false">Cancel</v-btn>
          <v-btn color="primary" :loading="saving" @click="saveUser">Save Changes</v-btn>
        </v-card-actions>
      </v-card>
    </v-dialog>
  </v-container>
</template>

<script setup>
import { ref, computed, onMounted } from 'vue'
import { ROLE_META, VALID_ROLES } from '~/composables/useUserRole'

definePageMeta({
  middleware: ['auth', 'role'],
  allowedRoles: ['super_admin', 'secretary'],
})

useHead({
  title: 'Users & Roles | Osu COC Admin',
})

const user = useSupabaseUser()
const { role: currentRole } = useUserRole()

const isSuperAdmin = computed(() => currentRole.value === 'super_admin')
const currentUserId = computed(() => user.value?.id || null)

const users = ref([])
const zones = ref([])
const pendingInvites = ref([])
const loading = ref(true)
const loadError = ref('')
const feedbackMessage = ref('')
const feedbackType = ref('success')

const search = ref('')
const roleFilter = ref('all')

const editDialog = ref(false)
const editingUser = ref(null)
const saving = ref(false)
const editForm = ref({
  full_name: '',
  role: 'usher',
  zone_id: null,
  is_active: true,
})

const roleFilterOptions = [
  { title: 'All Roles', value: 'all' },
  { title: 'Pending Approval', value: 'pending' },
  ...VALID_ROLES.map((r) => ({ title: ROLE_META[r].label, value: r })),
]

const editableRoleItems = VALID_ROLES.map((r) => ({
  value: r,
  label: `${ROLE_META[r].label} — ${ROLE_META[r].description}`,
}))

const zoneOptions = computed(() =>
  zones.value.map((z) => ({
    value: z.id,
    label: z.name,
  }))
)

const getRoleMeta = (r) => ROLE_META[r] || ROLE_META.pending

const zoneName = (id) => {
  const found = zones.value.find((z) => z.id === id)
  return found ? found.name : `Zone ${id}`
}

const pendingCount = computed(() =>
  users.value.filter((u) => !u.is_active || u.role === 'pending').length
)

const filteredUsers = computed(() => {
  const q = (search.value || '').trim().toLowerCase()
  return users.value.filter((u) => {
    if (roleFilter.value === 'pending') {
      if (u.is_active && u.role !== 'pending') return false
    } else if (roleFilter.value !== 'all' && u.role !== roleFilter.value) {
      return false
    }
    if (!q) return true
    return (
      (u.full_name || '').toLowerCase().includes(q) ||
      (u.email || '').toLowerCase().includes(q)
    )
  })
})

const formatDate = (iso) => {
  if (!iso) return '—'
  return iso.slice(0, 10)
}

const loadUsers = async () => {
  loading.value = true
  loadError.value = ''
  try {
    const res = await $fetch('/api/users')
    users.value = res.users || []
    zones.value = res.zones || []
    pendingInvites.value = res.pendingInvites || []
  } catch (err) {
    loadError.value = err?.data?.statusMessage || err?.message || 'Failed to load users.'
  } finally {
    loading.value = false
  }
}

const openEdit = (u) => {
  editingUser.value = u
  editForm.value = {
    full_name: u.full_name || '',
    role: u.role === 'pending' ? 'usher' : u.role,
    zone_id: u.zone_id || null,
    is_active: true,
  }
  editDialog.value = true
}

const saveUser = async () => {
  if (!editingUser.value) return
  saving.value = true
  feedbackMessage.value = ''
  try {
    const res = await $fetch(`/api/users/${editingUser.value.id}`, {
      method: 'PATCH',
      body: editForm.value,
    })
    feedbackType.value = 'success'
    feedbackMessage.value = res.message || 'User updated.'
    editDialog.value = false
    await loadUsers()
  } catch (err) {
    feedbackType.value = 'error'
    feedbackMessage.value = err?.data?.statusMessage || err?.message || 'Failed to save changes.'
  } finally {
    saving.value = false
  }
}

onMounted(() => {
  loadUsers()
})
</script>
