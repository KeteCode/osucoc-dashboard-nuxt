<template>
  <div id="vue3-easy-data-table">
    <!-- Audit 7.3: Visible CRUD success/error feedback -->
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

    <!-- Audit 7.4: Visible fetch error with retry (never eternal "Loading data...") -->
    <v-alert v-if="fetchError" type="error" variant="tonal" class="mb-4">
      <div class="d-flex align-center justify-space-between flex-wrap ga-2">
        <span>Failed to load {{ supabaseTableName }}: {{ fetchError }}</span>
        <v-btn size="small" color="error" variant="outlined" @click="loadData">
          Retry
        </v-btn>
      </div>
    </v-alert>

    <div class="controlPanel mb-3">
      <v-row align="center" dense>
        <!-- Add Record Dialog -->
        <v-col v-if="!disableCrud" cols="auto">
          <v-dialog v-model="showAddDialog" width="auto">
            <template #activator="{ props: dialogProps }">
              <v-btn color="primary" size="small" v-bind="dialogProps">Add</v-btn>
            </template>
            <AddRecordForm
              :form-template="tableObjectTemplate"
              @create-record="createItem"
              @close="showAddDialog = false"
            />
          </v-dialog>
        </v-col>

        <!-- Edit Record Dialog -->
        <v-col v-if="!disableCrud" cols="auto">
          <v-dialog v-model="showEditDialog" width="auto">
            <template #activator="{ props: dialogProps }">
              <v-btn color="primary" size="small" variant="outlined" v-bind="dialogProps" :disabled="selectedItems.length !== 1">
                Edit
              </v-btn>
            </template>
            <EditRecordForm
              v-if="selectedItems.length === 1"
              :record="selectedItems[0]"
              :is-processing="isProcessing"
              @update-record="editItem"
              @close="showEditDialog = false"
            />
          </v-dialog>
        </v-col>

        <!-- Delete Confirmation Dialog -->
        <v-col v-if="!disableCrud" cols="auto">
          <v-dialog v-model="showDeleteDialog" transition="dialog-top-transition" width="auto">
            <template #activator="{ props: dialogProps }">
              <v-btn color="warning" size="small" variant="outlined" v-bind="dialogProps" :disabled="selectedItems.length === 0">
                Delete
              </v-btn>
            </template>
            <DeleteConfirmation
              :selected-count="selectedItems.length"
              :is-processing="isProcessing"
              @confirm-delete="deleteItems"
              @close="showDeleteDialog = false"
            />
          </v-dialog>
        </v-col>

        <!-- Download Buttons -->
        <v-col cols="auto">
          <v-btn size="small" variant="outlined" :disabled="selectedItems.length === 0" @click="downloadCSV">
            Download CSV
          </v-btn>
        </v-col>
        <v-col cols="auto">
          <v-btn size="small" variant="outlined" :disabled="selectedItems.length === 0" @click="downloadPDF">
            Download PDF
          </v-btn>
        </v-col>

        <!-- Select All Button -->
        <v-col cols="auto">
          <v-btn size="small" variant="tonal" :disabled="items.length === 0" @click="toggleSelectAll">
            {{ allItemsSelected ? 'Deselect All' : 'Select All' }}
          </v-btn>
        </v-col>

        <!-- Selection Count -->
        <v-col v-if="selectedItems.length > 0" cols="auto">
          <v-chip color="primary" label size="small">
            {{ selectedItems.length }} selected
          </v-chip>
        </v-col>

        <!-- Search Field -->
        <v-col>
          <v-text-field
            v-model="searchValue"
            label="Filter current page..."
            density="compact"
            variant="outlined"
            clearable
            hide-details
          />
        </v-col>
      </v-row>
    </div>

    <!-- Audit 8.1: Server-side Range Pagination Bar for standard tables -->
    <v-row v-if="isPaginatedTable && totalCount !== null" align="center" class="mb-2" dense>
      <v-col cols="auto">
        <v-chip size="small" variant="tonal" color="primary">
          Showing {{ pageStart }}–{{ pageEnd }} of {{ totalCount.toLocaleString() }} rows
        </v-chip>
      </v-col>
      <v-col cols="auto">
        <v-btn
          size="small"
          variant="outlined"
          prepend-icon="mdi-chevron-left"
          :disabled="currentPage <= 1 || pending"
          @click="goToPage(currentPage - 1)"
        >
          Prev
        </v-btn>
        <v-btn
          size="small"
          variant="outlined"
          append-icon="mdi-chevron-right"
          class="ml-2"
          :disabled="pageEnd >= totalCount || pending"
          @click="goToPage(currentPage + 1)"
        >
          Next
        </v-btn>
      </v-col>
    </v-row>

    <!-- Loading -->
    <div v-if="pending && !hasLoaded" class="py-8 text-center">
      <v-progress-circular indeterminate color="primary" class="mb-2" />
      <div class="text-body-2 text-medium-emphasis">Loading data...</div>
    </div>

    <!-- Empty State -->
    <v-alert
      v-else-if="hasLoaded && !fetchError && items.length === 0"
      type="info"
      variant="tonal"
    >
      No records found in {{ supabaseTableName }}.
    </v-alert>

    <!-- Data Table -->
    <EasyDataTable
      v-else-if="items.length > 0"
      v-model:items-selected="selectedItems"
      :headers="headers"
      :items="items"
      :loading="pending"
      :search-value="searchValue"
      :rows-per-page="100"
      buttons-pagination
      alternating
      table-class-name="customize-table"
    />
  </div>
</template>

<script setup>
import { ref, watch, computed, onMounted } from 'vue'
import EasyDataTable from 'vue3-easy-data-table'
import 'vue3-easy-data-table/dist/style.css'
import jsPDF from 'jspdf'
import autoTable from 'jspdf-autotable'

import AddRecordForm from './AddRecordForm.vue'
import EditRecordForm from './EditRecordForm.vue'
import DeleteConfirmation from './DeleteConfirmation.vue'

const props = defineProps({
  supabaseTableName: { type: String, required: true },
  supabaseTableId: { type: String, default: 'id' },
  filterYear: { type: Number, default: null },
  disableCrud: { type: Boolean, default: false },
})

const client = useSupabaseClient()

const PAGE_SIZE = 100
const NUMERIC_COLUMN_RE = /^(#|id|church.?number|old.?church.?number|total|year|jan|feb|march|april|may|june|july|aug|sept|oct|nov|dec)$/i

const headers = ref([])
const items = ref([])
const selectedItems = ref([])
const tableObjectTemplate = ref({})
const searchValue = ref('')

const pending = ref(true)
const hasLoaded = ref(false)
const fetchError = ref('')
const feedbackMessage = ref('')
const feedbackType = ref('success')

const currentPage = ref(1)
const totalCount = ref(null)

const showAddDialog = ref(false)
const showEditDialog = ref(false)
const showDeleteDialog = ref(false)
const isProcessing = ref(false)

const isPaginatedTable = computed(() => props.supabaseTableName !== 'member_attendance_count')
const pageStart = computed(() => (totalCount.value ? (currentPage.value - 1) * PAGE_SIZE + 1 : 0))
const pageEnd = computed(() =>
  totalCount.value ? Math.min(currentPage.value * PAGE_SIZE, totalCount.value) : 0
)

// Audit 7.12: Normalize numeric columns so Church Number sorts 9 before 100
const normalizeRows = (rows) => {
  return (rows || []).map((row) => {
    const out = { ...row }
    for (const key of Object.keys(out)) {
      if (NUMERIC_COLUMN_RE.test(key)) {
        const val = out[key]
        if (typeof val === 'string' && /^\d+$/.test(val.trim())) {
          out[key] = Number(val.trim())
        }
      }
    }
    return out
  })
}

const loadData = async () => {
  pending.value = true
  fetchError.value = ''
  selectedItems.value = []

  try {
    let rows = []
    let count = null

    if (props.supabaseTableName === 'member_attendance_count' && props.filterYear) {
      // Audit 7.8: Fresh RPC fetch on every year switch (no stale static useAsyncData key!)
      const { data, error } = await client.rpc('get_member_attendance_by_year', {
        target_year: props.filterYear,
      })
      if (error) throw error
      rows = data || []
      totalCount.value = null
    } else {
      // Audit 8.1: Bounded range pagination so 21K+ row tables never pull everything at once
      const from = (currentPage.value - 1) * PAGE_SIZE
      const to = from + PAGE_SIZE - 1
      const { data, error, count: exactCount } = await client
        .from(props.supabaseTableName)
        .select('*', { count: 'exact' })
        .order(props.supabaseTableId, { ascending: false })
        .range(from, to)
      if (error) throw error
      rows = data || []
      count = exactCount
      totalCount.value = typeof count === 'number' ? count : rows.length
    }

    const normalized = normalizeRows(rows)
    if (normalized.length > 0) {
      const firstRow = normalized[0]
      headers.value = Object.keys(firstRow).map((key) => ({
        text: key.replace(/_/g, ' ').replace(/\b\w/g, (l) => l.toUpperCase()),
        value: key,
        sortable: true,
      }))
      tableObjectTemplate.value = Object.keys(firstRow).reduce((acc, key) => ({ ...acc, [key]: '' }), {})
      items.value = normalized
    } else {
      // Audit 7.4: Clear stale headers and items when empty
      headers.value = []
      items.value = []
    }
    hasLoaded.value = true
  } catch (err) {
    console.error('Error fetching table data:', err)
    fetchError.value = err?.message || 'Unknown error occurred.'
    headers.value = []
    items.value = []
    hasLoaded.value = true
  } finally {
    pending.value = false
  }
}

const goToPage = (page) => {
  if (page < 1) return
  currentPage.value = page
  loadData()
}

// Watch both table name and filterYear reactively (Audit 7.8)
watch(
  () => [props.supabaseTableName, props.filterYear],
  () => {
    currentPage.value = 1
    hasLoaded.value = false
    loadData()
  }
)

onMounted(() => {
  loadData()
})

const allItemsSelected = computed(() => {
  return selectedItems.value.length === items.value.length && items.value.length > 0
})

const toggleSelectAll = () => {
  if (allItemsSelected.value) {
    selectedItems.value = []
  } else {
    selectedItems.value = [...items.value]
  }
}

const escapeCsvCell = (val) => {
  if (val === null || val === undefined) return ''
  const str = String(val)
  if (/[",\r\n]/.test(str)) {
    return `"${str.replace(/"/g, '""')}"`
  }
  return str
}

const downloadCSV = () => {
  const headerKeys = headers.value.map((h) => h.value)
  const headerTitles = headers.value.map((h) => escapeCsvCell(h.text))
  const csvContent = [
    headerTitles.join(','),
    ...selectedItems.value.map((item) =>
      headerKeys.map((key) => escapeCsvCell(item[key])).join(',')
    ),
  ].join('\n')

  const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8;' })
  const link = document.createElement('a')
  if (link.download !== undefined) {
    const url = URL.createObjectURL(blob)
    link.setAttribute('href', url)
    link.setAttribute('download', `${props.supabaseTableName}_selection.csv`)
    link.style.visibility = 'hidden'
    document.body.appendChild(link)
    link.click()
    document.body.removeChild(link)
    URL.revokeObjectURL(url)
  }
}

const downloadPDF = () => {
  const doc = new jsPDF()
  const head = [headers.value.map((h) => h.text)]
  const body = selectedItems.value.map((item) =>
    headers.value.map((h) => (item[h.value] === null || item[h.value] === undefined ? '' : String(item[h.value])))
  )

  autoTable(doc, {
    head,
    body,
    startY: 20,
    styles: { fontSize: 8 },
    headStyles: { fillColor: [24, 42, 77] },
  })

  doc.save(`${props.supabaseTableName}_selection.pdf`)
}

// Convert numeric Church Number back to string for Postgres TEXT column compatibility
const sanitizeForWrite = (obj) => {
  const payload = { ...obj }
  if (payload['Church Number'] !== undefined && payload['Church Number'] !== null) {
    payload['Church Number'] = String(payload['Church Number'])
  }
  if (payload.church_member_church_number !== undefined && payload.church_member_church_number !== null) {
    payload.church_member_church_number = String(payload.church_member_church_number)
  }
  return payload
}

async function createItem(newItem) {
  isProcessing.value = true
  feedbackMessage.value = ''
  const payload = sanitizeForWrite(newItem)
  delete payload[props.supabaseTableId]
  Object.keys(payload).forEach((key) => {
    if (payload[key] === '' || payload[key] === null) delete payload[key]
  })

  try {
    const { error } = await client.from(props.supabaseTableName).insert(payload)
    if (error) throw error
    showAddDialog.value = false
    feedbackType.value = 'success'
    feedbackMessage.value = 'Record created successfully.'
    await loadData()
  } catch (err) {
    console.error('Error creating item:', err)
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to create record: ${err?.message || 'Unknown error'}`
  } finally {
    isProcessing.value = false
  }
}

async function editItem(editedItem) {
  isProcessing.value = true
  feedbackMessage.value = ''
  const payload = sanitizeForWrite(editedItem)

  try {
    const { error } = await client.from(props.supabaseTableName).upsert(payload)
    if (error) throw error
    showEditDialog.value = false
    feedbackType.value = 'success'
    feedbackMessage.value = 'Record updated successfully.'
    await loadData()
  } catch (err) {
    console.error('Error updating item:', err)
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to update record: ${err?.message || 'Unknown error'}`
  } finally {
    isProcessing.value = false
  }
}

async function deleteItems() {
  isProcessing.value = true
  feedbackMessage.value = ''
  const idsToDelete = selectedItems.value.map((item) => item[props.supabaseTableId])

  try {
    const { error } = await client
      .from(props.supabaseTableName)
      .delete()
      .in(props.supabaseTableId, idsToDelete)
    if (error) throw error
    showDeleteDialog.value = false
    selectedItems.value = []
    feedbackType.value = 'success'
    feedbackMessage.value = `Deleted ${idsToDelete.length} record(s) successfully.`
    await loadData()
  } catch (err) {
    console.error('Error deleting items:', err)
    feedbackType.value = 'error'
    feedbackMessage.value = `Failed to delete record(s): ${err?.message || 'Unknown error'}`
  } finally {
    isProcessing.value = false
  }
}
</script>

<style>
.customize-table {
  --easy-table-border: 1px solid #e0e0e0;
  --easy-table-row-border: 1px solid #e0e0e0;
  --easy-table-header-font-size: 14px;
  --easy-table-header-height: 50px;
  --easy-table-header-background-color: #f9fafb;
  --easy-table-header-font-color: #373737;
  --easy-table-body-row-font-size: 14px;
  --easy-table-body-row-height: 50px;
  --easy-table-body-row-font-color: #373737;
  --easy-table-body-row-background-color: #ffffff;
  --easy-table-body-row-hover-font-color: #2d3a4f;
  --easy-table-body-row-hover-background-color: #e8f0ff;
  --easy-table-body-even-row-font-color: #373737;
  --easy-table-body-even-row-background-color: #f8f8f8;
  --easy-table-body-row-selected-background-color: #dbe9ff;
  --easy-table-body-row-selected-font-color: #2d3a4f;
  --easy-table-body-item-padding: 10px 15px;
  --easy-table-footer-background-color: #f9fafb;
  --easy-table-footer-font-color: #373737;
  --easy-table-footer-font-size: 14px;
  --easy-table-footer-padding: 0px 10px;
  --easy-table-footer-height: 50px;
  --easy-table-scrollbar-track-color: #f0f0f0;
  --easy-table-scrollbar-color: #f0f0f0;
  --easy-table-scrollbar-thumb-color: #cccccc;
  --easy-table-scrollbar-corner-color: #f0f0f0;
  --easy-table-loading-mask-background-color: #ffffff;
}
</style>
