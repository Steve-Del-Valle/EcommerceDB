export function LoadingState({ message = 'Loading...' }) {
  return (
    <div className="status-message loading">
      <span className="spinner" />
      {message}
    </div>
  )
}

export function ErrorState({ message }) {
  return <div className="status-message error">Couldn't load data: {message}</div>
}

export function EmptyState({ message = 'No data for the selected filters.' }) {
  return (
    <div className="status-message empty">
      <div className="empty-icon">∅</div>
      {message}
    </div>
  )
}
