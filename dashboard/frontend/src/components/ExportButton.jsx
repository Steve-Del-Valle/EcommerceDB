import { downloadCSV } from '../csv.js'

export default function ExportButton({ filename, rows, label = 'Export CSV' }) {
  if (!rows || rows.length === 0) return null

  return (
    <button className="export-button" onClick={() => downloadCSV(filename, rows)}>
      ⬇ {label}
    </button>
  )
}
