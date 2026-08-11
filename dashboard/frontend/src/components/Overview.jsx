import { useEffect, useState } from 'react'
import { BarChart, Bar, XAxis, YAxis, CartesianGrid, Tooltip, ResponsiveContainer } from 'recharts'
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

function SkuTable({ title, rows, exportName }) {
  return (
    <div className="card">
      <div className="card-toolbar">
        <h3 style={{ margin: 0 }}>{title}</h3>
        <ExportButton filename={exportName} rows={rows} />
      </div>
      {rows.length === 0 ? (
        <EmptyState />
      ) : (
        <table>
          <thead>
            <tr>
              <th>SKU</th>
              <th>Product</th>
              <th>Units</th>
              <th>Revenue</th>
              <th>Net profit</th>
              <th>Margin</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.SKU}>
                <td>{r.SKU}</td>
                <td>{r.ProductName}</td>
                <td>{r.UnitsSold}</td>
                <td>{formatCurrency(r.GrossRevenue)}</td>
                <td className={r.NetProfit >= 0 ? 'positive' : 'negative'}>{formatCurrency(r.NetProfit)}</td>
                <td>{formatPercent(r.MarginPercent)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </div>
  )
}

export default function Overview({ filters }) {
  const [data, setData] = useState(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState(null)

  useEffect(() => {
    if (!filters.startDate || !filters.endDate) return
    setLoading(true)
    setError(null)
    api.getOverview(filters)
      .then(setData)
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false))
  }, [filters.startDate, filters.endDate, filters.channel])

  if (error) return <ErrorState message={error} />
  if (loading || !data) return <LoadingState message="Loading overview..." />

  const { kpis, topSkus, bottomSkus } = data

  if (kpis.TotalSKUCount === 0) {
    return <EmptyState message="No sales data for the selected filters. Try widening the date range or changing the channel." />
  }

  const chartData = topSkus.slice(0, 10).map((r) => ({ name: r.SKU, NetProfit: Number(r.NetProfit) }))

  return (
    <div>
      <div className="kpi-grid">
        <div className="kpi-card">
          <div className="kpi-label">Total units sold</div>
          <div className="kpi-value">{kpis.TotalUnitsSold?.toLocaleString()}</div>
        </div>
        <div className="kpi-card">
          <div className="kpi-label">Total revenue</div>
          <div className="kpi-value">{formatCurrency(kpis.TotalRevenue)}</div>
        </div>
        <div className="kpi-card">
          <div className="kpi-label">Total net profit</div>
          <div className="kpi-value">{formatCurrency(kpis.TotalNetProfit)}</div>
        </div>
        <div className="kpi-card">
          <div className="kpi-label">Overall margin</div>
          <div className="kpi-value">{formatPercent(kpis.OverallMarginPercent)}</div>
        </div>
      </div>

      <div className="card">
        <h3 style={{ marginTop: 0 }}>Top 10 SKUs by net profit</h3>
        <ResponsiveContainer width="100%" height={280}>
          <BarChart data={chartData}>
            <CartesianGrid strokeDasharray="3 3" stroke="#e2e0d8" />
            <XAxis dataKey="name" tick={{ fontSize: 11 }} interval={0} angle={-30} textAnchor="end" height={70} />
            <YAxis tick={{ fontSize: 11 }} />
            <Tooltip formatter={(value) => formatCurrency(value)} />
            <Bar dataKey="NetProfit" fill="#3A629F" radius={[4, 4, 0, 0]} />
          </BarChart>
        </ResponsiveContainer>
      </div>

      <SkuTable title="Top 10 SKUs by net profit" rows={topSkus} exportName="top-skus-by-profit" />
      <SkuTable title="Bottom 10 SKUs by net profit" rows={bottomSkus} exportName="bottom-skus-by-profit" />
    </div>
  )
}
