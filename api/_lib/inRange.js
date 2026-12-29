// «Borra el curso del 4 al 8» son los cinco días, y la IA a veces escribe solo el primero. Al revés, de los cinco que sí escribía se
// tomaba uno y se preguntaba por «lo otro». Lo que se repite con su regla lo lee `ruleChange`.
import { rangeSaid } from './dateRange.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()
const EVERYTHING = /\b(?:todo|todos|todas?)\b(?! (?:el|la) (?:dia|manana|tarde|noche|semana|mes)\b)|\blo que (?:tengo|tenga|haya|hay)\b/
const isOpen = event => event?.id && !event.done && !event.completed && !event.cancelled

/** El rango de fechas de esa frase, si de verdad lo dice: `{ from, to }`. */
export const spanSaid = (text, today, near = null) => { const found = today ? rangeSaid(text, today, { near }) : null; return found && !found.habit ? found : null }
/**
 * Las acciones con todo lo que cae en el rango: cada una marcada con `inRange`, porque las fechas ya dicen cuáles son.
 * `null` si no pide borrar ni cambiar un rango.
 */
export function allInRange(actions, { message, events = [], today, phraseOf = () => null }) {
  const out = [], added = new Set(), listed = new Set(actions.map(action => action?.targetEventId).filter(Boolean))
  let touched = false
  for (const action of actions) {
    const target = /^(?:edit|delete)_event$/.test(action?.type || '') ? events.find(event => event?.id === action.targetEventId) : null
    if (!target) { out.push(action); continue }
    const own = phraseOf(action.sourceText, message)?.phrase || action.sourceText || message, everything = EVERYTHING.test(norm(own).replace(norm(target.title), ' '))
    // «Voy a estar de viaje del 4 al 8, cancela todo»: todo lo de esos días.
    const span = spanSaid(own, today, target.date) || (everything || /\bes[oa]s (?:dias|fechas)\b/.test(norm(own)) ? spanSaid(message, today) : null)
    const deletes = action.type === 'delete_event', changes = deletes || !!(action.time || action.durationMinutes || action.alert || action.place) && !(action.dateISO && action.dateISO !== target.date)
    if (!span || !changes || target.date < span.from || target.date > span.to) { out.push(action); continue }
    touched = true
    out.push(target.repeats ? action : { ...action, inRange: true })
    const all = deletes && everything
    for (const event of events) {
      if (!isOpen(event) || event.outside || listed.has(event.id) || added.has(event.id) || event.date < span.from || event.date > span.to || !(all || !event.repeats && norm(event.title) === norm(target.title))) continue
      added.add(event.id); out.push({ ...action, targetEventId: event.id, ...(event.repeats ? {} : { inRange: true }) })
    }
  }
  return touched ? out : null
}
