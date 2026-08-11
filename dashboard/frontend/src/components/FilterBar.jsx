import { useEffect, useState } from 'react'
import { api } from '../api.js'

export default function FilterBar({ filters, onChange }) {
  const [meta, setMeta] = useState(null)
  const [error, setError] = useState(null)

  useEffect(() => {
    api.getMeta().then((m) => {
      setMeta(m)
      // Only set initial defaults once, if the parent hasn't already got values
      if (!filters.startDate && !filters.endDate) {
        onChange({ ...filters, startDate: m.minDate, endDate: m.maxDate })
      }
    }).catch((e) => setError(e.message))
  }, [])

  if (error) {
    return <div className="filter-bar status-message error">Couldn't load filter options: {error}</div>
  }

  if (!meta) {
    return <div className="filter-bar status-message">Loading filters...</div>
  }

  return (
    <div className="filter-bar">
      <div className="filter-field">
        <label>From</label>
        <input
          type="date"
          value={filters.startDate || ''}
          min={meta.minDate}
          max={meta.maxDate}
          onChange={(e) => onChange({ ...filters, startDate: e.target.value })}
        />
      </div>

      <div className="filter-field">
        <label>To</label>
        <input
          type="date"
          value={filters.endDate || ''}
          min={meta.minDate}
          max={meta.maxDate}
          onChange={(e) => onChange({ ...filters, endDate: e.target.value })}
        />
      </div>

      <div className="filter-field">
        <label>Channel</label>
        <select
          value={filters.channel || ''}
          onChange={(e) => onChange({ ...filters, channel: e.target.value || null })}
        >
          <option value="">All channels</option>
          {meta.channels.map((c) => (
            <option key={c} value={c}>{c}</option>
          ))}
        </select>
      </div>

      <button
        className="filter-reset"
        onClick={() => onChange({ startDate: meta.minDate, endDate: meta.maxDate, channel: null })}
      >
        Reset
      </button>
    </div>
  )
}
