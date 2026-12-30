// Lo último que dijo Focus, completo. La app guarda en dos mensajes el recibo («Actualicé «X»…») y lo que agrega («Ojo, se
// cruza…», «¿A qué hora es…?»): mirando solo el último, «mejor a las 6» no encontraba de qué se venía hablando.
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim()
const TOGETHER = 2 * 60_000
/** Los mensajes seguidos con que terminó de contestar. Uno que escribió por su cuenta horas después es otra cosa. */
export function lastTurn(history = []) {
  const last = history.findLastIndex(item => item?.role === 'assistant')
  if (last < 0) return []
  let from = last
  while (history[from - 1]?.role === 'assistant' && !(history[last].at - history[from - 1].at > TOGETHER)) from--
  return history.slice(from, last + 1).map(item => String(item.content || ''))
}
export const lastSaid = history => lastTurn(history).join('\n')
/** Dónde está el mensaje de la persona al que contestó ese turno; -1 si Focus escribió por su cuenta. */
export function answeredTo(history = [], end = history.length - 1) {
  if (history[end]?.role !== 'assistant') return -1
  let from = end
  while (history[from - 1]?.role === 'assistant' && !(history[end].at - history[from - 1].at > TOGETHER)) from--
  return history[from - 1]?.role === 'user' ? from - 1 : -1
}
/** El recibo de lo que acaba de guardar, si lo último que hizo fue guardar algo. */
export const lastReceipt = history => lastTurn(history).find(text => /^(?:listo[,.]|(?:actualice|tarea|complete|elimine|elimine la tarea) «)/.test(norm(text))) || ''
