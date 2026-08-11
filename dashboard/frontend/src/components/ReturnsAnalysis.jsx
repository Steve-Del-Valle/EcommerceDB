import { useEffect, useState } from 'react'
import { PieChart, Pie, Cell, Tooltip, Legend, ResponsiveContainer } from 'recharts'
import { api } from '../api.js'
import { LoadingState, ErrorState, EmptyState } from './StatusStates.jsx'
import ExportButton from './ExportButton.jsx'

const COLORS = ['#3A629F', '#1D9E75', '#D85A30', '#C9A227', '#7B5EA7', '#4C9F9F']

function formatPercent(value) {
  if (value === null || value === undefined) return '-'
  return `${(Number(value) * 100).toFixed(1)}%`
}

export default function ReturnsAnalysis({ filters }) {
  const [data, setData] = useState(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState(null)

  useEffect(() => {
    if (!filters.startDate || !filters.endDate) return
    setLoading(true)
    setError(null)
    api.getReturns(filters)
      .then(setData)
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false))
  }, [filters.startDate, filters.endDate, filters.channel])

  if (error) return <ErrorState message={error} />
  if (loading || !data) return <LoadingState message="Loading returns data..." />

  const { kpis, byReason, bySku } = data

  if (kpis.TotalReturns === 0) {
    return <EmptyState message="No returns recorded for the selected filters." />
  }

  const pieData = byReason.map((r) => ({ name: r.ReasonName, value: r.TotalQuantityReturned }))

  return (
    <div>
      <div className="kpi-grid">
        <div className="kpi-card">
          <div className="kpi-label">Total returns</div>
          <div className="kpi-value">{kpis.TotalReturns.toLocaleString()}</div>
        </div>
        <div className="kpi-card">
          <div className="kpi-label">Units returned</div>
          <div className="kpi-value">{kpis.TotalQuantityReturned.toLocaleString()}</div>
        </div>
        <div className="kpi-card">
          <div className="kpi-label">Restock rate</div>
          <div className="kpi-value">{formatPercent(kpis.OverallRestockRate)}</div>
        </div>
        <div className="kpi-card">
          <div className="kpi-label">Seller-fault rate</div>
          <div className="kpi-value">{formatPercent(kpis.SellerFaultRate)}</div>
        </div>
      </div>

      <div className="card">
        <h3 style={{ marginTop: 0 }}>Returns by reason</h3>
        <ResponsiveContainer width="100%" height={280}>
          <PieChart>
            <Pie data={pieData} dataKey="value" nameKey="name" cx="50%" cy="50%" outerRadius={100} label>
              {pieData.map((_, i) => (
                <Cell key={i} fill={COLORS[i % COLORS.length]} />
              ))}
            </Pie>
            <Tooltip />
            <Legend />
          </PieChart>
        </ResponsiveContainer>
      </div>

      <div className="card">
        <div className="card-toolbar">
          <h3 style={{ margin: 0 }}>Reason detail</h3>
          <ExportButton filename="returns-by-reason" rows={byReason} />
        </div>
        <table>
          <thead>
            <tr>
              <th>Reason</th>
              <th>Seller fault?</th>
              <th>Returns</th>
              <th>Units returned</th>
              <th>Restock rate</th>
            </tr>
          </thead>
          <tbody>
            {byReason.map((r) => (
              <tr key={r.ReturnReasonID}>
                <td>{r.ReasonName}</td>
                <td>{r.IsSellerFault ? 'Yes' : 'No'}</td>
                <td>{r.ReturnCount}</td>
                <td>{r.TotalQuantityReturned}</td>
                <td>{formatPercent(r.RestockRate)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <div className="card">
        <div className="card-toolbar">
          <h3 style={{ margin: 0 }}>Top 20 SKUs by return rate</h3>
          <ExportButton filename="returns-by-sku" rows={bySku} />
        </div>
        {bySku.length === 0 ? (
          <EmptyState message="No SKU-level returns in this range." />
        ) : (
          <table>
            <thead>
              <tr>
                <th>SKU</th>
                <th>Product</th>
                <th>Units sold</th>
                <th>Units returned</th>
                <th>Return rate</th>
              </tr>
            </thead>
            <tbody>
              {bySku.map((r) => (
                <tr key={r.SKU}>
                  <td>{r.SKU}</td>
                  <td>{r.ProductName}</td>
                  <td>{r.QuantitySold}</td>
                  <td>{r.QuantityReturned}</td>
                  <td>{formatPercent(r.ReturnRate)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  )
}
