import { useEffect, useState } from 'react'
import FilterBar from './components/FilterBar.jsx'
import Overview from './components/Overview.jsx'
import SkuDeepDive from './components/SkuDeepDive.jsx'
import ChannelComparison from './components/ChannelComparison.jsx'
import ReturnsAnalysis from './components/ReturnsAnalysis.jsx'
import Inventory from './components/Inventory.jsx'

const TABS = [
  { id: 'overview', label: 'Overview', filtered: true },
  { id: 'sku', label: 'SKU deep-dive', filtered: false },
  { id: 'channels', label: 'Channel comparison', filtered: true },
  { id: 'returns', label: 'Returns analysis', filtered: true },
  { id: 'inventory', label: 'Inventory', filtered: false },
]

function useDarkMode() {
  const [dark, setDark] = useState(() => {
    const stored = localStorage.getItem('ecommercedb-theme')
    if (stored) return stored === 'dark'
    return window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches
  })

  useEffect(() => {
    document.documentElement.setAttribute('data-theme', dark ? 'dark' : 'light')
    localStorage.setItem('ecommercedb-theme', dark ? 'dark' : 'light')
  }, [dark])

  return [dark, setDark]
}

export default function App() {
  const [activeTab, setActiveTab] = useState('overview')
  const [filters, setFilters] = useState({ startDate: null, endDate: null, channel: null })
  const [dark, setDark] = useDarkMode()

  const activeTabInfo = TABS.find((t) => t.id === activeTab)

  return (
    <div className="app">
      <div className="app-header">
        <div>
          <h1>EcommerceDB Dashboard</h1>
          <p>Live profitability reporting, net of cancellations and returns</p>
        </div>
        <button className="theme-toggle" onClick={() => setDark(!dark)} title="Toggle dark mode">
          {dark ? '☀' : '☾'}
        </button>
      </div>

      <div className="tabs">
        {TABS.map((t) => (
          <button
            key={t.id}
            className={`tab-button ${activeTab === t.id ? 'active' : ''}`}
            onClick={() => setActiveTab(t.id)}
          >
            {t.label}
          </button>
        ))}
      </div>

      {activeTabInfo.filtered && <FilterBar filters={filters} onChange={setFilters} />}

      {activeTab === 'overview' && <Overview filters={filters} />}
      {activeTab === 'sku' && <SkuDeepDive />}
      {activeTab === 'channels' && <ChannelComparison filters={filters} />}
      {activeTab === 'returns' && <ReturnsAnalysis filters={filters} />}
      {activeTab === 'inventory' && <Inventory />}
    </div>
  )
}
