<template>
  <div>
    <div class="controlPanel mb-4">
      <v-row align="center" dense>
        <!-- Download Buttons -->
        <v-col cols="auto">
          <v-btn :disabled="selectedItems.length === 0" size="small" variant="outlined" @click="downloadCSV">
            Download CSV
          </v-btn>
        </v-col>
        <v-col cols="auto">
          <v-btn :disabled="selectedItems.length === 0" size="small" variant="outlined" @click="downloadPDF">
            Download PDF
          </v-btn>
        </v-col>

        <!-- Select All Button -->
        <v-col cols="auto">
          <v-btn
            :disabled="normalizedItems.length === 0"
            size="small"
            variant="tonal"
            @click="toggleSelectAll"
          >
            {{ allItemsSelected ? 'Deselect All' : 'Select All' }}
          </v-btn>
        </v-col>

        <!-- Selection Count -->
        <v-col v-if="selectedItems.length > 0" cols="auto">
          <v-chip color="primary" label size="small">
            {{ selectedItems.length }} item(s) selected
          </v-chip>
        </v-col>

        <!-- Search Field -->
        <v-col>
          <v-text-field
            v-model="searchValue"
            label="Search..."
            density="compact"
            variant="outlined"
            clearable
            hide-details
          />
        </v-col>
      </v-row>
    </div>

    <EasyDataTable
      v-model:items-selected="selectedItems"
      :headers="headers"
      :items="normalizedItems"
      :loading="loading"
      :search-value="searchValue"
      :rows-per-page="100"
      buttons-pagination
      alternating
      table-class-name="customize-table"
    >
      <template #item-actions="item">
        <v-btn
          icon="mdi-delete"
          variant="text"
          color="error"
          size="small"
          title="Remove attendance record"
          @click="$emit('delete-item', item)"
        />
      </template>
    </EasyDataTable>
  </div>
</template>

<script setup>
import { ref, watch, computed } from 'vue'
import EasyDataTable from 'vue3-easy-data-table'
import 'vue3-easy-data-table/dist/style.css'
import jsPDF from 'jspdf'
import autoTable from 'jspdf-autotable'

const props = defineProps({
  items: { type: Array, required: true },
  loading: { type: Boolean, default: false },
  tableName: { type: String, default: 'report' },
  showDelete: { type: Boolean, default: false },
})

defineEmits(['delete-item'])

const headers = ref([])
const selectedItems = ref([])
const searchValue = ref('')

// Audit 7.12: Convert integer-like numeric columns ("#", "Church Number", etc.) to Number
// so vue3-easy-data-table sorts 9 before 100 instead of lexicographically ("100" < "9").
const NUMERIC_COLUMN_RE = /^(#|id|church.?number|old.?church.?number|total|year|jan|feb|march|april|may|june|july|aug|sept|oct|nov|dec)$/i

const normalizedItems = computed(() => {
  return (props.items || []).map((row) => {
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
})

watch(
  () => [props.items, props.showDelete],
  ([newItems, showDelete]) => {
    if (newItems && newItems.length > 0) {
      headers.value = Object.keys(newItems[0]).map((key) => ({
        text: key.replace(/_/g, ' ').replace(/\b\w/g, (l) => l.toUpperCase()),
        value: key,
        sortable: true,
      }))

      if (showDelete) {
        headers.value.push({ text: 'Actions', value: 'actions', sortable: false })
      }
    } else {
      headers.value = []
    }
    selectedItems.value = []
  },
  { deep: true, immediate: true }
)

// Audit 7.2: Exclude synthetic "actions" column from CSV & PDF exports
const exportHeaders = computed(() =>
  headers.value.filter((h) => h.value !== 'actions')
)

const allItemsSelected = computed(() => {
  return selectedItems.value.length === normalizedItems.value.length && normalizedItems.value.length > 0
})

const toggleSelectAll = () => {
  if (allItemsSelected.value) {
    selectedItems.value = []
  } else {
    selectedItems.value = [...normalizedItems.value]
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
  const cols = exportHeaders.value
  const headerKeys = cols.map((h) => h.value)
  const headerTitles = cols.map((h) => escapeCsvCell(h.text))
  const csvContent = [
    headerTitles.join(','),
    ...selectedItems.value.map((item) =>
      headerKeys.map((key) => escapeCsvCell(item[key])).join(',')
    ),
  ].join('\n') // Audit 7.1: Real newline, not literal '\\n'

  const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8;' })
  const link = document.createElement('a')
  const url = URL.createObjectURL(blob)
  link.setAttribute('href', url)
  link.setAttribute('download', `${props.tableName}_selection.csv`)
  link.style.visibility = 'hidden'
  document.body.appendChild(link)
  link.click()
  document.body.removeChild(link)
  URL.revokeObjectURL(url)
}

const downloadPDF = () => {
  const cols = exportHeaders.value
  const doc = new jsPDF()
  const head = [cols.map((h) => h.text)]
  const body = selectedItems.value.map((item) =>
    cols.map((h) => (item[h.value] === null || item[h.value] === undefined ? '' : String(item[h.value])))
  )

  autoTable(doc, {
    head,
    body,
    startY: 20,
    styles: { fontSize: 8 },
    headStyles: { fillColor: [24, 42, 77] },
  })

  doc.save(`${props.tableName}_selection.pdf`)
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
