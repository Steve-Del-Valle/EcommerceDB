import { useEffect, useState } from 'react'
import { BarChart, Bar, XAxis, YAxis, CartesianGrid, Tooltip, Legend, ResponsiveContainer } from 'recharts'
import { api } from '../api.js'
import { LoadingState, ErrorState, EmptyState } from './StatusStates.jsx'
import ExportButton from './ExportButton.jsx'

function formatCurrency(value) {
  if (value === null || value === undefined) return '-'
  return `$${Number(value).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`
}

function formatPercent(value) {
  if (value === null || value === undefined) return '-'
  return `${(Number(value) * 100).toFixed(2)}%`
}

export default function ChannelComparison({ filters }) {
  const [channels, setChannels] = useState(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState(null)

  useEffect(() => {
    if (!filters.startDate || !filters.endDate) return
    setLoading(true)
    setError(null)
    api.getChannelComparison(filters)
      .then(setChannels)
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false))
  }, [filters.startDate, filters.endDate])

  if (error) return <ErrorState message={error} />
  if (loading || !channels) return <LoadingState message="Loading channel data..." />
  if (channels.length === 0) return <EmptyState message="No channel activity for the selected date range." />

  const chartData = channels.map((c) => ({
    name: c.ChannelName,
    Revenue: Number(c.GrossRevenue),
    NetProfit: Number(c.NetProfit),
  }))

  return (
    <div>
      <div className="card">
        <h3 style={{ marginTop: 0 }}>Revenue vs. net profit by channel</h3>
        <ResponsiveContainer width="100%" height={300}>
          <BarChart data={chartData}>
            <CartesianGrid strokeDasharray="3 3" stroke="#e2e0d8" />
            <XAxis dataKey="name" tick={{ fontSize: 12 }} />
            <YAxis tick={{ fontSize: 11 }} />
            <Tooltip formatter={(value) => formatCurrency(value)} />
            <Legend />
            <Bar dataKey="Revenue" fill="#3A629F" radius={[4, 4, 0, 0]} />
            <Bar dataKey="NetProfit" fill="#1D9E75" radius={[4, 4, 0, 0]} />
          </BarChart>
        </ResponsiveContainer>
      </div>

      <div className="card">
        <div className="card-toolbar">
          <h3 style={{ margin: 0 }}>Channel detail</h3>
          <ExportButton filename="channel-comparison" rows={channels} />
        </div>
        <table>
          <thead>
            <tr>
              <th>Channel</th>
              <th>Type</th>
              <th>Units</th>
              <th>Revenue</th>
              <th>COGS</th>
              <th>Fees</th>
              <th>Net profit</th>
              <th>Margin</th>
            </tr>
          </thead>
          <tbody>
            {channels.map((c) => (
              <tr key={c.ChannelName}>
                <td>{c.ChannelName}</td>
                <td>{c.ChannelType}</td>
                <td>{c.UnitsSold}</td>
                <td>{formatCurrency(c.GrossRevenue)}</td>
                <td>{formatCurrency(c.TotalCOGS)}</td>
                <td>{formatCurrency(c.TotalFees)}</td>
                <td className={c.NetProfit >= 0 ? 'positive' : 'negative'}>{formatCurrency(c.NetProfit)}</td>
                <td>{formatPercent(c.MarginPercent)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </div>
  )
}
