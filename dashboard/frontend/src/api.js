const API_BASE = 'http://localhost:8000/api'

async function get(path) {
  const res = await fetch(`${API_BASE}${path}`)
  if (!res.ok) {
    const body = await res.json().catch(() => ({}))
    throw new Error(body.detail || `Request failed: ${res.status}`)
  }
  return res.json()
}

function buildQuery(params) {
  const usable = Object.entries(params).filter(([, v]) => v !== null && v !== undefined && v !== '')
  if (usable.length === 0) return ''
  return '?' + usable.map(([k, v]) => `${k}=${encodeURIComponent(v)}`).join('&')
}

export const api = {
  getMeta: () => get('/meta'),
  getOverview: (filters = {}) => get(`/overview${buildQuery({
    start_date: filters.startDate, end_date: filters.endDate, channel: filters.channel,
  })}`),
  getSkuList: () => get('/skus'),
  getSkuTrend: (sku) => get(`/sku/${encodeURIComponent(sku)}/trend`),
  getChannelComparison: (filters = {}) => get(`/channels${buildQuery({
    start_date: filters.startDate, end_date: filters.endDate,
  })}`),
  getReturns: (filters = {}) => get(`/returns${buildQuery({
    start_date: filters.startDate, end_date: filters.endDate, channel: filters.channel,
  })}`),
  getInventory: () => get('/inventory'),
}
