// Legacy bare keys contained data from both signed-in and anonymous sessions.
// There is no reliable owner on those rows. Never infer one from their IDs.
export const guestCollectionKeys = Object.freeze({
  events: 'focus_events_guest',
  tasks: 'focus_tasks_guest',
})

export function collectionCacheKey(kind, userId) {
  return userId ? `focus_${kind}_${userId}` : guestCollectionKeys[kind]
}

// A valid JSON payload can still have the wrong shape. Keep usable rows and
// normalize optional fields used as lookup keys by the task list.
export function cachedRows(kind, raw, fallback = []) {
  if (!Array.isArray(raw)) return fallback
  const rows = []
  const ids = new Set()
  const text = kind === 'tasks' ? 'label' : 'title'
  for (const row of raw) {
    if (typeof row?.id !== 'string' || !row.id.trim() || ids.has(row.id)) continue
    if (typeof row[text] !== 'string' || !row[text].trim()) continue
    if (row.date != null && typeof row.date !== 'string') continue
    if (row.time != null && typeof row.time !== 'string') continue
    if (kind === 'tasks') {
      rows.push({
        ...row,
        done: row.done === true,
        priority: ['Alta', 'Media', 'Baja'].includes(row.priority) ? row.priority : 'Media',
        category: ['hoy', 'semana', 'algún día'].includes(row.category) ? row.category : 'hoy',
      })
    } else {
      if (['description', 'icon', 'section', 'dotColor', 'timezone'].some(
        field => row[field] != null && typeof row[field] !== 'string')) continue
      rows.push(row)
    }
    ids.add(row.id)
  }
  return rows
}
