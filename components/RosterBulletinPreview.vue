<template>
  <div>
    <!-- Export Toolbar -->
    <div class="d-flex flex-wrap ga-2 mb-4 no-print">
      <v-btn
        color="primary"
        prepend-icon="mdi-image-outline"
        :loading="exportingPng"
        @click="downloadPng"
      >
        Download PNG (WhatsApp)
      </v-btn>
      <v-btn
        color="indigo"
        variant="outlined"
        prepend-icon="mdi-file-pdf-box"
        :loading="exportingPdf"
        @click="downloadPdf"
      >
        Download PDF
      </v-btn>
      <v-btn
        variant="outlined"
        prepend-icon="mdi-printer"
        @click="printBulletin"
      >
        Print
      </v-btn>
    </div>

    <!-- Pixel-Faithful Osu COC Order of Sunday Program Service Sheet -->
    <div class="bulletin-sheet mx-auto">
      <div class="bulletin-logo-wrap">
        <img
          src="/osucoc-logo.png"
          alt="Church of Christ Osu"
          class="bulletin-logo"
        />
      </div>

      <h2 class="bulletin-title">
        {{ bulletinTitle }}
      </h2>

      <p v-if="roster.theme" class="bulletin-theme">
        {{ roster.theme }}
      </p>

      <table class="bulletin-table">
        <thead>
          <tr>
            <th class="col-programme">PROGRAMME</th>
            <th class="col-personnel">PERSONNEL</th>
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="row in bulletinRows"
            :key="row.key"
            :class="{ 'row-highlight': row.highlight }"
          >
            <td class="cell-programme">
              {{ row.programme }}
            </td>
            <td class="cell-personnel">
              <template v-if="row.lines && row.lines.length">
                <div v-for="(line, idx) in row.lines" :key="idx">
                  {{ line }}
                </div>
              </template>
              <template v-else>
                {{ row.personnel || '—' }}
              </template>
            </td>
          </tr>
        </tbody>
      </table>

      <div v-if="roster.sermon_title || roster.scripture_reading" class="bulletin-meta-footer">
        <div v-if="roster.sermon_title">
          <strong>Sermon Topic:</strong> {{ roster.sermon_title }}
        </div>
        <div v-if="roster.scripture_reading">
          <strong>Scripture Text:</strong> {{ roster.scripture_reading }}
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, computed } from 'vue'
import jsPDF from 'jspdf'
import autoTable from 'jspdf-autotable'
import { defaultRosterTitle } from '~/composables/useRosterFormatters'

const props = defineProps({
  roster: { type: Object, required: true },
  assignments: { type: Array, required: true },
})

const exportingPng = ref(false)
const exportingPdf = ref(false)

const bulletinTitle = computed(() => {
  return props.roster?.title || defaultRosterTitle(props.roster?.service_date, props.roster?.service_type)
})

const bySlot = computed(() => {
  const map = {}
  for (const a of props.assignments || []) {
    map[a.role_slot] = (a.assignee_name || '').trim()
  }
  return map
})

const bulletinRows = computed(() => {
  const m = bySlot.value
  const type = props.roster?.service_type || 'sunday_worship'

  if (type === 'sunday_worship' || type === 'special_event') {
    const bibleLines = []
    if (m.bible_reading_ga) bibleLines.push(`Ga- ${m.bible_reading_ga}`)
    if (m.bible_reading_twi) bibleLines.push(`Twi- ${m.bible_reading_twi}`)
    if (m.bible_reading_eng) bibleLines.push(`Eng- ${m.bible_reading_eng}`)
    if (bibleLines.length === 0) bibleLines.push('Ga- —', 'Twi- —', 'Eng- —')

    return [
      { key: 'songs_leader', programme: 'Songs Leader', personnel: m.songs_leader },
      { key: 'opening_prayer', programme: 'Opening Prayer', personnel: m.opening_prayer },
      { key: 'bible_reading', programme: 'Bible Reading', lines: bibleLines },
      { key: 'sermon', programme: 'Sermon', personnel: m.sermon, highlight: true },
      { key: 'sermon_interpreter', programme: 'Interpreter', personnel: m.sermon_interpreter },
      { key: 'intercessory_prayer', programme: 'Intercessory Prayer', personnel: m.intercessory_prayer },
      { key: 'lords_supper_giving', programme: "Lord's Supper/Giving", personnel: m.lords_supper_giving },
      { key: 'lords_supper_interpreter', programme: 'Interpreter', personnel: m.lords_supper_interpreter },
      { key: 'closing_prayer', programme: 'Closing Prayer', personnel: m.closing_prayer },
    ]
  }

  // Midweek template (Wednesday Bible Class / Friday Prayer Fellowship)
  const rows = [
    { key: 'songs_leader', programme: 'Songs Leader', personnel: m.songs_leader },
    { key: 'opening_prayer', programme: 'Opening Prayer', personnel: m.opening_prayer },
    { key: 'moderator', programme: 'Moderator', personnel: m.moderator },
  ]
  if (type === 'wed_bible_class') {
    rows.push({
      key: 'bible_class_teacher',
      programme: 'Resource Person',
      personnel: m.bible_class_teacher,
      highlight: true,
    })
  } else {
    rows.push({
      key: 'prayer_leader',
      programme: 'Prayer Leader',
      personnel: m.prayer_leader,
      highlight: true,
    })
  }
  rows.push({ key: 'closing_prayer', programme: 'Closing Prayer', personnel: m.closing_prayer })
  return rows
})

const loadLogoImage = () =>
  new Promise((resolve) => {
    const img = new Image()
    img.crossOrigin = 'anonymous'
    img.onload = () => resolve(img)
    img.onerror = () => resolve(null)
    img.src = '/osucoc-logo.png'
  })

const wrapCanvasText = (ctx, text, maxWidth) => {
  const words = String(text || '').split(/\s+/)
  const lines = []
  let current = ''
  for (const w of words) {
    const test = current ? `${current} ${w}` : w
    if (ctx.measureText(test).width > maxWidth && current) {
      lines.push(current)
      current = w
    } else {
      current = test
    }
  }
  if (current) lines.push(current)
  return lines
}

// High-DPI PNG renderer matching Osu COC's official bulletin graphic for WhatsApp
const downloadPng = async () => {
  exportingPng.value = true
  try {
    const width = 1200
    const margin = 96
    const tableW = width - margin * 2
    const col1W = Math.round(tableW * 0.43)
    const col2W = tableW - col1W

    // Compute dynamic height so long rows never clip
    const rowHeights = bulletinRows.value.map((r) => {
      const lineCount = r.lines ? r.lines.length : 1
      return Math.max(88, 38 + lineCount * 42)
    })
    const tableBodyH = rowHeights.reduce((a, b) => a + b, 0)
    const extraFooter = props.roster?.sermon_title || props.roster?.scripture_reading ? 110 : 40
    const height = 430 + 78 + tableBodyH + extraFooter + 80

    const canvas = document.createElement('canvas')
    canvas.width = width
    canvas.height = height
    const ctx = canvas.getContext('2d')

    // White background
    ctx.fillStyle = '#ffffff'
    ctx.fillRect(0, 0, width, height)

    // Centered Church of Christ Osu Logo
    let y = 64
    const logo = await loadLogoImage()
    if (logo) {
      const maxLogoH = 148
      const scale = maxLogoH / logo.height
      const drawW = logo.width * scale
      ctx.drawImage(logo, (width - drawW) / 2, y, drawW, maxLogoH)
      y += maxLogoH + 34
    } else {
      y += 40
    }

    // Centered Bold Italic Serif Title
    ctx.fillStyle = '#14243e'
    ctx.font = 'italic bold 40px Georgia, "Times New Roman", serif'
    ctx.textAlign = 'center'
    const titleLines = wrapCanvasText(ctx, bulletinTitle.value, tableW)
    for (const line of titleLines) {
      ctx.fillText(line, width / 2, y)
      y += 50
    }
    y += 28

    // Solid Dark Navy Table Header
    const headerH = 74
    ctx.fillStyle = '#162d54'
    ctx.fillRect(margin, y, tableW, headerH)
    ctx.fillStyle = '#ffffff'
    ctx.font = 'bold 28px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif'
    ctx.textAlign = 'left'
    ctx.fillText('PROGRAMME', margin + 28, y + 47)
    ctx.fillText('PERSONNEL', margin + col1W + 24, y + 47)
    y += headerH

    // Table Rows
    bulletinRows.value.forEach((row, idx) => {
      const rowH = rowHeights[idx]
      if (row.highlight) {
        ctx.fillStyle = '#e8f1fb'
        ctx.fillRect(margin, y, tableW, rowH)
        ctx.fillStyle = '#162d54'
        ctx.fillRect(margin, y, 8, rowH)
      }

      // Programme Label
      ctx.fillStyle = '#162d54'
      ctx.font = row.highlight
        ? 'bold 28px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif'
        : '600 26px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif'
      const progLines = wrapCanvasText(ctx, row.programme, col1W - 44)
      let py = y + (rowH - progLines.length * 34) / 2 + 26
      for (const pl of progLines) {
        ctx.fillText(pl, margin + 28, py)
        py += 34
      }

      // Personnel Value(s)
      ctx.fillStyle = row.highlight ? '#162d54' : '#24344d'
      ctx.font = row.highlight
        ? 'bold 28px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif'
        : '400 26px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif'
      const lines = row.lines && row.lines.length ? row.lines : [row.personnel || '—']
      let vy = y + (rowH - lines.length * 40) / 2 + 30
      for (const line of lines) {
        ctx.fillText(line, margin + col1W + 24, vy)
        vy += 40
      }

      // Subtle Divider Line
      ctx.strokeStyle = '#d8e0ea'
      ctx.lineWidth = 2
      ctx.beginPath()
      ctx.moveTo(margin, y + rowH)
      ctx.lineTo(margin + tableW, y + rowH)
      ctx.stroke()

      y += rowH
    })

    // Optional Sermon Topic / Scripture Footer
    if (props.roster?.sermon_title || props.roster?.scripture_reading) {
      y += 42
      ctx.fillStyle = '#475569'
      ctx.font = '400 22px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif'
      ctx.textAlign = 'center'
      if (props.roster.sermon_title) {
        ctx.fillText(`Sermon Topic: ${props.roster.sermon_title}`, width / 2, y)
        y += 34
      }
      if (props.roster.scripture_reading) {
        ctx.fillText(`Scripture: ${props.roster.scripture_reading}`, width / 2, y)
      }
    }

    const link = document.createElement('a')
    link.download = `order-of-service-${props.roster?.service_date || 'sunday'}.png`
    link.href = canvas.toDataURL('image/png')
    link.click()
  } finally {
    exportingPng.value = false
  }
}

const downloadPdf = async () => {
  exportingPdf.value = true
  try {
    const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' })
    const pageW = doc.internal.pageSize.getWidth()
    let cursorY = 16

    const logo = await loadLogoImage()
    if (logo) {
      const logoH = 26
      const logoW = (logo.width / logo.height) * logoH
      doc.addImage(logo, 'PNG', (pageW - logoW) / 2, cursorY, logoW, logoH)
      cursorY += logoH + 10
    }

    doc.setFont('times', 'bolditalic')
    doc.setFontSize(17)
    doc.setTextColor(20, 36, 62)
    const splitTitle = doc.splitTextToSize(bulletinTitle.value, pageW - 36)
    doc.text(splitTitle, pageW / 2, cursorY, { align: 'center' })
    cursorY += splitTitle.length * 7 + 8

    const highlightRowIndex = bulletinRows.value.findIndex((r) => r.highlight)
    const body = bulletinRows.value.map((r) => [
      r.programme,
      r.lines && r.lines.length ? r.lines.join('\n') : r.personnel || '—',
    ])

    autoTable(doc, {
      startY: cursorY,
      head: [['PROGRAMME', 'PERSONNEL']],
      body,
      theme: 'plain',
      margin: { left: 18, right: 18 },
      headStyles: {
        fillColor: [22, 45, 84],
        textColor: [255, 255, 255],
        fontStyle: 'bold',
        fontSize: 11,
        cellPadding: 5,
      },
      bodyStyles: {
        fontSize: 11,
        textColor: [36, 52, 77],
        cellPadding: 5,
        lineColor: [216, 224, 234],
        lineWidth: { bottom: 0.3 },
      },
      columnStyles: {
        0: { cellWidth: 68, fontStyle: 'bold', textColor: [22, 45, 84] },
      },
      didParseCell: (data) => {
        if (data.section === 'body' && data.row.index === highlightRowIndex) {
          data.cell.styles.fillColor = [232, 241, 251]
          data.cell.styles.fontStyle = 'bold'
          data.cell.styles.textColor = [22, 45, 84]
        }
      },
      didDrawCell: (data) => {
        if (data.section === 'body' && data.row.index === highlightRowIndex && data.column.index === 0) {
          doc.setFillColor(22, 45, 84)
          doc.rect(data.cell.x, data.cell.y, 1.8, data.cell.height, 'F')
        }
      },
    })

    doc.save(`order-of-service-${props.roster?.service_date || 'sunday'}.pdf`)
  } finally {
    exportingPdf.value = false
  }
}

const printBulletin = () => {
  if (typeof window !== 'undefined') {
    window.print()
  }
}
</script>

<style scoped>
.bulletin-sheet {
  background: #ffffff;
  color: #14243e;
  max-width: 700px;
  padding: 40px 44px 44px;
  border: 1px solid #e2e8f0;
  border-radius: 6px;
  box-shadow: 0 4px 20px rgba(15, 28, 52, 0.08);
}

.bulletin-logo-wrap {
  text-align: center;
  margin-bottom: 18px;
}

.bulletin-logo {
  max-height: 92px;
  width: auto;
  display: inline-block;
}

.bulletin-title {
  text-align: center;
  font-family: Georgia, 'Times New Roman', serif;
  font-style: italic;
  font-weight: 700;
  font-size: 1.55rem;
  line-height: 1.3;
  color: #14243e;
  margin-bottom: 10px;
}

.bulletin-theme {
  text-align: center;
  font-size: 0.92rem;
  color: #475569;
  margin-bottom: 20px;
}

.bulletin-table {
  width: 100%;
  border-collapse: collapse;
  margin-top: 18px;
}

.bulletin-table thead th {
  background-color: #162d54;
  color: #ffffff;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  text-align: left;
  padding: 13px 16px;
  font-size: 0.95rem;
}

.bulletin-table .col-programme {
  width: 42%;
}

.bulletin-table tbody td {
  padding: 13px 16px;
  border-bottom: 1px solid #d8e0ea;
  vertical-align: middle;
  font-size: 0.98rem;
  line-height: 1.55;
}

.cell-programme {
  font-weight: 600;
  color: #162d54;
}

.cell-personnel {
  color: #24344d;
}

.row-highlight {
  background-color: #e8f1fb;
}

.row-highlight td:first-child {
  border-left: 5px solid #162d54;
  padding-left: 11px;
}

.row-highlight .cell-programme,
.row-highlight .cell-personnel {
  font-weight: 700;
  color: #162d54;
}

.bulletin-meta-footer {
  margin-top: 22px;
  padding-top: 14px;
  border-top: 1px dashed #cbd5e1;
  text-align: center;
  font-size: 0.9rem;
  color: #475569;
}

@media print {
  .no-print {
    display: none !important;
  }
  .bulletin-sheet {
    border: none;
    box-shadow: none;
    max-width: 100%;
    padding: 0;
  }
}
</style>
