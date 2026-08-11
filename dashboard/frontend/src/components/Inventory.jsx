import { useEffect, useState } from 'react'
import { LineChart, Line, XAxis, YAxis, CartesianGrid, Tooltip, ResponsiveContainer } from 'recharts'
import { api } from '../api.js'
import { LoadingState, ErrorState, EmptyState } from './StatusStates.jsx'
import ExportButton from './ExportButton.jsx'

export default function Inventory() {
  const [data, setData] = useState(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState(null)
  const [showLowStockOnly, setShowLowStockOnly] = useState(false)

  useEffect(() => {
    api.getInventory()
      .then(setData)
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false))
  }, [])

  if (error) return <ErrorState message={error} />
  if (loading || !data) return <LoadingState message="Loading inventory..." />

  const { kpis, items, trend } = data

  if (items.length === 0) {
    return <EmptyState message="No inventory snapshots found." />
  }

  const visibleItems = showLowStockOnly ? items.filter((i) => i.IsLowStock) : items

  return (
    <div>
      <div className="kpi-grid">
        <div className="kpi-card">
          <div className="kpi-label">SKUs tracked</div>
          <div className="kpi-value">{kpis.TotalSKUCount.toLocaleString()}</div>
        </div>
        <div className="kpi-card">
          <div className="kpi-label">Total units on hand</div>
          <div className="kpi-value">{kpis.TotalUnitsOnHand.toLocaleString()}</div>
        </div>
        <div className="kpi-card">
          <div className="kpi-label">Low-stock SKUs</div>
          <div className={`kpi-value ${kpis.LowStockCount > 0 ? 'negative' : ''}`}>{kpis.LowStockCount}</div>
        </div>
        <div className="kpi-card">
          <div className="kpi-label">Low-stock threshold</div>
          <div className="kpi-value">≤ {kpis.LowStockThreshold} units</div>
        </div>
      </div>

      <div className="card">
        <h3 style={{ marginTop: 0 }}>Total stock on hand over time</h3>
        {trend.length === 0 ? (
          <EmptyState message="No snapshot history to chart." />
        ) : (
          <ResponsiveContainer width="100%" height={260}>
            <LineChart data={trend}>
              <CartesianGrid strokeDasharray="3 3" stroke="var(--border)" />
              <XAxis dataKey="SnapshotDate" tick={{ fontSize: 11 }} />
              <YAxis tick={{ fontSize: 11 }} />
              <Tooltip />
              <Line type="monotone" dataKey="TotalQuantityOnHand" stroke="#3A629F" strokeWidth={2} dot={false} name="Units on hand" />
            </LineChart>
          </ResponsiveContainer>
        )}
      </div>

      <div className="card">
        <div className="card-toolbar">
          <h3 style={{ margin: 0 }}>Current stock by SKU</h3>
          <div className="card-toolbar-actions">
            <label className="checkbox-label">
              <input
                type="checkbox"
                checked={showLowStockOnly}
                onChange={(e) => setShowLowStockOnly(e.target.checked)}
              />
              Low stock only
            </label>
            <ExportButton filename="inventory" rows={visibleItems} />
          </div>
        </div>
        {visibleItems.length === 0 ? (
          <EmptyState message="No SKUs match this filter." />
        ) : (
          <table>
            <thead>
              <tr>
                <th>SKU</th>
                <th>Product</th>
                <th>Status</th>
                <th>As of</th>
                <th>Qty on hand</th>
              </tr>
            </thead>
            <tbody>
              {visibleItems.map((i) => (
                <tr key={i.SKU}>
                  <td>{i.SKU}</td>
                  <td>{i.ProductName}</td>
                  <td>{i.ProductStatus}</td>
                  <td>{i.SnapshotDate}</td>
                  <td className={i.IsLowStock ? 'negative' : ''}>{i.QuantityOnHand}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  )
}
