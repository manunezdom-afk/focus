// «Dos días de 8 a 20, dos noches de 20 a 8, cuatro libres, y se repite»: las apps hasta la 121 no saben repetir un ciclo así, y la
// IA contestaba «el ciclo se repite desde hoy» sin que fuera cierto. Quedan anotadas varias vueltas y se dice hasta cuándo.
import { addCivilDays } from './dateContext.js'
import { dayWords } from './pointedAt.js'
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const COUNT = { un: 1, una: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, ocho: 8, nueve: 9, diez: 10, doce: 12, catorce: 14, quince: 15 }
const free = /\b(?:libres?|francos?|descans\w*|libro)\b/
const repeats = /\bciclos?\b|\bse (?:va )?repit\w*|\bvuelv\w* a (?:empezar|partir|comenzar)|\by asi (?:sucesivamente|siempre|todo)|\brotativ\w*|\bturnos? (?:de )?\d{1,2} ?(?:x|por) ?\d{1,2}\b/
/** Los días de una vuelta en orden, si los contó: «dos días, dos noches y cuatro libres»; «turno 7x7». */
export function cycleOf(text) {
  const said = norm(text), across = /\bturnos?\b/.test(said) ? said.match(/\b(\d{1,2}) ?(?:x|por) ?(\d{1,2})\b/) : null
  const parts = across ? [{ days: Number(across[1]), off: false }, { days: Number(across[2]), off: true }] : []
  if (!across) for (const match of said.matchAll(new RegExp(`\\b(\\d{1,2}|${Object.keys(COUNT).join('|')})(?: (dias?|noches?|mananas?|tardes?|turnos?|libres?|francos?|descansos?)( (?:de )?(?:libres?|francos?|descansos?))?)?(?![a-z:])`, 'g'))) {
    const off = free.test(match[2] || '') || !!match[3] || /\b(?:descans\w*|libro) (?:(?:los )?otr[oa]s )?$/.test(said.slice(0, match.index))
    if (match[2] || off) parts.push({ days: COUNT[match[1]] || Number(match[1]), off })
  }
  const days = parts.reduce((sum, part) => sum + part.days, 0)
  return parts.some(part => part.off && part.days) && parts.some(part => !part.off && part.days) && days <= 60 ? { days, parts } : null
}
/** La primera vuelta con un turno por cada día que trabaja: el que la IA se saltó es como los demás de su tramo. `null` si no calza. */
function wholeRound(shifts, { parts }, from) {
  const round = []; let day = 0
  for (const part of parts) {
    const dates = Array.from({ length: part.days }, (_, index) => addCivilDays(from, day + index)), own = shifts.filter(action => dates.includes(action.event.date)); day += part.days
    if (part.off ? own.length : !own.length || own.length > part.days) return null
    if (!part.off) round.push(...dates.map(date => own.find(action => action.event.date === date) || { ...own[0], event: { ...own[0].event, date } }))
  }
  return round
}
const ROUNDS = 4
/**
 * Los turnos que la persona quería repetidos: `actions`, con cada vuelta igual a la primera (la IA contaba mal los días libres), y
 * `note`, lo que falta decir. `null` si no hablaba de eso.
 */
export function turnsOf(texts, actions, context, most) {
  const said = texts.map(norm).join('. '), name = action => action.type === 'add_event' && action.event?.date ? norm(action.event.title).trim() : null
  const mine = action => name(action) !== null && (/\bturnos?\b/.test(name(action)) || actions.filter(other => name(other) === name(action)).length > 1), shifts = actions.filter(mine)
  if (shifts.length < 2 || actions.some(action => action.recurrence) || !repeats.test(said) || !(/\bturnos?\b/.test(said) || free.test(said))) return null
  const cycle = texts.map(cycleOf).filter(Boolean).at(-1), days = cycle?.days || 0, start = shifts.map(action => action.event.date).sort()[0]
  const others = actions.filter(action => !mine(action)), first = cycle ? wholeRound(shifts, cycle, start) : null
  // No calza con lo que contó: repetirla repetiría el error.
  if (!first) return { actions, note: 'Por ahora son solo esas fechas: todavía no sé repetir un ciclo de turnos.' }
  const rounds = Math.max(1, Math.min(ROUNDS, Math.floor((most - others.length) / first.length)))
  const all = Array.from({ length: rounds }, (_, round) => first.map(action => ({ ...action, event: { ...action.event, date: addCivilDays(action.event.date, days * round) } }))).flat()
  return { actions: [...others, ...all], note: `${rounds > 1 ? `Son ${rounds} vueltas` : 'Es una vuelta'}, hasta ${dayWords(all.map(action => action.event.date).sort().at(-1), context)}: todavía no sé repetir un ciclo de turnos sin fin.` }
}
/** «Cuatro días libres»: no es una actividad, y preguntar a qué hora es sobra. */
export const isDayOff = title => /^(?:(?:los |mis )?(?:un |\d{1,2} )?dias? )?(?:libres?|francos?|de descanso|descansos?)(?: (?:de )?(?:turnos?|trabajo))?$/.test(norm(title).trim())
