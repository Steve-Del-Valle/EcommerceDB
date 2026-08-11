import { useEffect, useState } from 'react'
import { LineChart, Line, XAxis, YAxis, CartesianGrid, Tooltip, Legend, ResponsiveContainer } from 'recharts'
import { api } from '../api.js'
import { LoadingState, ErrorState, EmptyState } from './StatusStates.jsx'
import ExportButton from './ExportButton.jsx'

function formatCurrency(value) {
  if (value === null || value === undefined) return '-'
  return `$${Number(value).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`
}

export default function SkuDeepDive() {
  const [skuList, setSkuList] = useState([])
  const [selectedSku, setSelectedSku] = useState('')
  const [trend, setTrend] = useState(null)
  const [loadingList, setLoadingList] = useState(true)
  const [loadingTrend, setLoadingTrend] = useState(false)
  const [error, setError] = useState(null)

  useEffect(() => {
    api.getSkuList()
      .then((list) => {
        setSkuList(list)
        if (list.length > 0) setSelectedSku(list[0].SKU)
      })
      .catch((e) => setError(e.message))
      .finally(() => setLoadingList(false))
  }, [])

  useEffect(() => {
    if (!selectedSku) return
    setTrend(null)
    setLoadingTrend(true)
    api.getSkuTrend(selectedSku)
      .then(setTrend)
      .catch((e) => setError(e.message))
      .finally(() => setLoadingTrend(false))
  }, [selectedSku])

  if (error) return <ErrorState message={error} />
  if (loadingList) return <LoadingState message="Loading SKU list..." />
  if (skuList.length === 0) return <EmptyState message="No sellable SKUs found." />

  return (
    <div>
      <select value={selectedSku} onChange={(e) => setSelectedSku(e.target.value)}>
        {skuList.map((s) => (
          <option key={s.SKU} value={s.SKU}>
            {s.SKU} — {s.ProductName}
          </option>
        ))}
      </select>

      {loadingTrend || !trend ? (
        <LoadingState message="Loading trend data..." />
      ) : trend.length === 0 ? (
        <EmptyState message="No order history for this SKU." />
      ) : (
        <>
          <div className="card">
            <h3 style={{ marginTop: 0 }}>Monthly revenue vs. net profit — {selectedSku}</h3>
            <ResponsiveContainer width="100%" height={300}>
              <LineChart data={trend}>
                <CartesianGrid strokeDasharray="3 3" stroke="#e2e0d8" />
                <XAxis dataKey="MonthStartDate" tick={{ fontSize: 11 }} />
                <YAxis tick={{ fontSize: 11 }} />
                <Tooltip formatter={(value) => formatCurrency(value)} />
                <Legend />
                <Line type="monotone" dataKey="GrossRevenue" stroke="#3A629F" strokeWidth={2} dot={false} name="Revenue" />
                <Line type="monotone" dataKey="NetProfit" stroke="#1D9E75" strokeWidth={2} dot={false} name="Net profit" />
              </LineChart>
            </ResponsiveContainer>
          </div>

          <div className="card">
            <div className="card-toolbar">
              <h3 style={{ margin: 0 }}>Monthly detail</h3>
              <ExportButton filename={`${selectedSku}-monthly-detail`} rows={trend} />
            </div>
            <table>
              <thead>
                <tr>
                  <th>Month</th>
                  <th>Units</th>
                  <th>Revenue</th>
                  <th>COGS</th>
                  <th>Fees</th>
                  <th>Net profit</th>
                  <th>Margin</th>
                </tr>
              </thead>
              <tbody>
                {trend.map((r) => (
                  <tr key={r.MonthStartDate}>
                    <td>{r.MonthStartDate}</td>
                    <td>{r.UnitsSold}</td>
                    <td>{formatCurrency(r.GrossRevenue)}</td>
                    <td>{formatCurrency(r.TotalCOGS)}</td>
                    <td>{formatCurrency(r.TotalFees)}</td>
                    <td className={r.NetProfit >= 0 ? 'positive' : 'negative'}>{formatCurrency(r.NetProfit)}</td>
                    <td>{r.MarginPercent !== null ? `${(r.MarginPercent * 100).toFixed(2)}%` : '-'}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </>
      )}
    </div>
  )
}
