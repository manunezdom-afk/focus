// Rank before the wire cap, so a named task beyond the first 50 can be edited.
// This selects context only; the server resolves and validates the real ID.
export function assistantTaskContext(tasks = [], message = '', history = []) {
  const fold = value => String(value || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
  const query = fold(message + ' ' + history.slice(-2).map(item => item.content).join(' '))
  const score = task => (fold(task.label).match(/[a-z0-9]{3,}/g) || []).filter(word => query.includes(word)).length
  return tasks.filter(task => !task.done).map((task, index) => ({ task, index, score: score(task) }))
    .sort((a, b) => b.score - a.score || a.index - b.index).slice(0, 50).map(item => item.task)
}
