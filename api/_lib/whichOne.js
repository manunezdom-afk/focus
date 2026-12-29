// Dos iguales el mismo día («Caminar» a las 20:00 y a las 20:15): cuál nombró, y si lo que pide ya está o deja una encima de la
// otra. La IA a veces borraba la que la persona quería conservar.
import { clockMentions, explicitClockEvidence } from './novaCaptureEvidence.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()
const minutesOf = value => { const at = String(value || '').split(/\s+-\s+/)[0].match(/^(\d{1,2}):(\d{2})\s*([ap])?/i); return at ? (at[3] ? Number(at[1]) % 12 + (/p/i.test(at[3]) ? 12 : 0) : Number(at[1])) * 60 + Number(at[2]) : null }
const isLive = event => !!event?.id && !event.done && !event.completed && !event.cancelled
const clockOf = minutes => `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
const hour = '(?:\\d{1,2}(?::[0-5]\\d)?|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)(?: y (?:media|cuarto))?(?: ?(?:am|pm|hrs?|horas)\\b| de la (?:manana|tarde|noche|madrugada))?'

/** «Borra la de las 20:15», «déjala a las 20:00, no a las 20:15»: entre las iguales de ese día, la hora dice cuál. `null`: no lo dice. */
export function namedByHour(action, text, events) {
  const target = /^(?:edit|delete)_event$/.test(action?.type || '') ? events.find(event => event?.id === action.targetEventId) : null
  if (!target) return null
  const twins = events.filter(event => isLive(event) && event.date === target.date && minutesOf(event.time) !== null && norm(event.title) === norm(target.title))
  if (twins.length < 2) return null
  const said = [...norm(text).matchAll(new RegExp(`(?<![a-z])(?:la|el|lo|esa|ese)(?: [a-z]+){0,4}? de las? (${hour})(?![\\d:])|(?<![a-z])no a las? (${hour})(?![\\d:])`, 'g'))].map(match => match[1] || match[2])
  const found = new Set(said.flatMap(clock => {
    const [dial] = clockMentions(`a las ${clock}`), exact = explicitClockEvidence(`a las ${clock}`)
    return dial === undefined ? [] : twins.filter(event => exact ? minutesOf(event.time) === minutesOf(exact) : minutesOf(event.time) % 720 === dial % 720)
  }))
  return found.size === 1 ? [...found][0] : null
}

/** La igual que ya está justo donde quedaría esta: mover una encima de la otra deja dos veces lo mismo. */
export function landsOn(original, { date, time }, events, moving = new Set()) {
  const day = date || original.date, at = minutesOf(time || original.time)
  return at === null || original.repeats ? null : events.find(event => isLive(event) && event.id !== original.id && !event.repeats && !moving.has(event.id)
    && event.date === day && minutesOf(event.time) === at && norm(event.title) === norm(original.title)) || null
}

/** Al armar un plan, lo que ya está ese día a esa hora no va de nuevo: corrido 15 minutos quedaba dos veces. */
export function alreadyPlaced(action, events) {
  const at = minutesOf(action?.time), title = norm(action?.title)
  return action?.type !== 'create_event' || at === null || title.length < 3 ? null : events.find(event => isLive(event) && event.date === action.dateISO && minutesOf(event.time) === at
    && (norm(event.title) === title || norm(event.title).startsWith(`${title} `) || title.startsWith(`${norm(event.title)} `))) || null
}

const leaving = /^(?:salir|salida|llegar|llegada|ir|irme|irnos|partir|partida|estar|taxi|uber|traslado)\b/, trip = /\b(?:viaje|vuelo|bus|avion|tren|ferry|barco|pasajes?|crucero)\b/
/** «Tipo 7», y el bus sale a las 8 de la mañana: esa salida es a las 7 de la mañana, no de la tarde. `null`: queda como está. */
export function beforeTrip(action, title, events) {
  const at = minutesOf(action?.time)
  if (at === null || at < 720 || !leaving.test(norm(title))) return null
  const ahead = events.filter(event => isLive(event) && event.date === action.dateISO && minutesOf(event.time) !== null && trip.test(norm(event.title)) && !leaving.test(norm(event.title)))
  return ahead.length === 1 && minutesOf(ahead[0].time) <= at && minutesOf(ahead[0].time) > at - 720 && minutesOf(ahead[0].time) - (at - 720) <= 300 ? clockOf(at - 720) : null
}
