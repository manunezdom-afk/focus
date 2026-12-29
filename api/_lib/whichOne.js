// Dos iguales el mismo día («Caminar» a las 20:00 y a las 20:15): cuál nombró, y si lo que pide ya está o deja una encima de la
// otra. La IA a veces borraba la que la persona quería conservar.
import { clockMentions, explicitClockEvidence } from './novaCaptureEvidence.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()
const minutesOf = value => { const at = String(value || '').split(/\s+-\s+/)[0].match(/^(\d{1,2}):(\d{2})\s*([ap])?/i); return at ? (at[3] ? Number(at[1]) % 12 + (/p/i.test(at[3]) ? 12 : 0) : Number(at[1])) * 60 + Number(at[2]) : null }
const isLive = event => !!event?.id && !event.done && !event.completed && !event.cancelled
const clockOf = minutes => `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
const hour = '(?:\\d{1,2}(?::[0-5]\\d)?|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)(?: y (?:media|cuarto))?(?: ?(?:am|pm|hrs?|horas)\\b| de la (?:manana|tarde|noche|madrugada))?'

/** «La reunión termina a la 1 y salgo a esa hora, déjala como está por ahora»: nada se mueve, esa hora era de lo que contaba. «Como estaba» es volver atrás, y eso sí cambia. */
export function leavesAsIs(message) {
  const said = norm(message), part = said.match(/\b(?:dej(?:a|e|ame|emos)l[oa]s?|l[oa]s? dej(?:o|amos)|que (?:quede|siga)) (?:por ahora )?(?:tal |asi )?(?:como|donde) estan?\b([^.;]*)/)
  return !!part && !clockMentions(part[1]).length && !/\bpero\b/.test(part[1]) && !/\b(?:solo|el resto|l[oa]s? (?:demas|otr[oa]s?))\b/.test(said)
    && !/\b(?:muev|mover|pas[ae]l|pas[ae] (?:el|la|lo)\b|cambi|corr[ae]l|atras|adelant|posterg|borr|elimin|quit|agreg|agend|anot|recuerd|acuerd|avis|pon(?:me|l|e|g)|crea|suma)/.test(said.replace(part[0].slice(0, part[0].length - part[1].length), ' '))
}
/**
 * «¿A qué hora es «Comprar las cosas», el jueves 31?» → «tipo 5 de la tarde estaría bien»: es la hora de eso. A veces la IA movía
 * también, con las mismas palabras, la otra actividad de la que venían hablando.
 */
export function onlyAsked(actions, { message, asked = '', events = [], named = () => false, edits = false }) {
  const titles = [...norm(asked).matchAll(/a que hora[^?«]*«([^«»]+)»[^?]*\?/g)].map(([, title]) => title)
  if (!titles.length || actions.length < 2 || edits || /\b(?:tambien|ambas|ambos|las dos|los dos|todo|todas|igual)\b/.test(norm(message))) return actions
  const titleOf = action => action?.targetEventId ? events.find(event => event?.id === action.targetEventId)?.title : action?.title, isIt = action => titles.includes(norm(titleOf(action)))
  return actions.some(isIt) ? actions.filter(action => isIt(action) || !(action?.type === 'edit_event' && titleOf(action) && !named(titleOf(action), norm(message)))) : actions
}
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
const isTrip = event => trip.test(norm(event?.title)) && !leaving.test(norm(event?.title))
/** «Me cambiaron el bus»: hay un solo viaje en su agenda, y es ese. */
export const isTheTrip = (event, text, events) => isTrip(event) && /\b(?:viaje|vuelo|bus|micro|avion|tren|ferry|barco|pasajes?)\b/.test(norm(text)) && events.filter(other => isLive(other) && isTrip(other)).length === 1
/** «Me cambiaron el bus pa las 10:30, ¿puedes cambiar la hora de salir?»: la salida se corre lo mismo que el viaje de ese día. */
export function leavesWith(target, text, events, clocks) {
  const from = minutesOf(target?.time), said = norm(text)
  if (from === null || clocks.length !== 1 || !leaving.test(norm(target.title)) || !/\b(?:cambi|atras|adelant|retras|corr|pas|reprogram|movi)[a-z]*\b/.test(said)) return null
  const trips = events.filter(event => isLive(event) && event.id !== target.id && event.date === target.date && minutesOf(event.time) > from && isTheTrip(event, text, events))
  if (trips.length !== 1) return null
  const was = minutesOf(trips[0].time), now = [clocks[0] % 720, clocks[0] % 720 + 720].sort((a, b) => Math.abs(a - was) - Math.abs(b - was))[0], to = from + now - was
  return now !== was && to >= 0 && to < 1440 ? clockOf(to) : null
}
/** Movió el bus: la salida de ese día, corrida lo mismo. `asked` si el mensaje también pide moverla. */
export function departureOf(action, text, events) {
  const bus = action?.type === 'edit_event' ? events.find(event => event?.id === action.targetEventId) : null, was = minutesOf(bus?.time), now = minutesOf(action?.time)
  if (!bus || !isTrip(bus) || was === null || now === null || was === now || action.dateISO && action.dateISO !== bus.date) return null
  const before = events.filter(event => isLive(event) && event.date === bus.date && leaving.test(norm(event.title)) && minutesOf(event.time) !== null && minutesOf(event.time) < was)
  const to = before.length === 1 ? minutesOf(before[0].time) + now - was : -1, said = norm(text)
  return to < 0 || to >= 1440 ? null : { event: before[0], time: clockOf(to), asked: /\b(?:sal(?:ir|ida|go|imos)|partida)\b/.test(said) && /\b(?:cambi|muev|mov|corr|ajust|atras|adelant|pas)[a-z]*\b[^.;]{0,30}\b(?:sal(?:ir|ida|go|imos)|partida)\b/.test(said) }
}
/** «Tipo 7», y el bus sale a las 8 de la mañana: esa salida es a las 7 de la mañana, no de la tarde. `null`: queda como está. */
export function beforeTrip(action, title, events) {
  const at = minutesOf(action?.time)
  if (at === null || at < 720 || !leaving.test(norm(title))) return null
  const ahead = events.filter(event => isLive(event) && event.date === action.dateISO && minutesOf(event.time) !== null && trip.test(norm(event.title)) && !leaving.test(norm(event.title)))
  return ahead.length === 1 && minutesOf(ahead[0].time) <= at && minutesOf(ahead[0].time) > at - 720 && minutesOf(ahead[0].time) - (at - 720) <= 300 ? clockOf(at - 720) : null
}

/**
 * «Ah, era para el miércoles»: la IA a veces anota otra igual y borra la que estaba, o solo anota la otra y quedan dos, con dos
 * alarmas. Eso es moverla. `receipt` es lo que Focus acaba de guardar.
 */
export function asMoved(actions, { message, events = [], same, receipt = '' }) {
  const creates = action => /^create_(?:event|reminder)$/.test(action?.type || '') && action.title
  const corrects = /^\W*(?:(?:ah|no|si|sip|perdon|uy|ay|pucha|oye|chuta|ya|pero|mejor|me equivoque)\W+)*(?:era|es|seria|la queria|lo queria) (?:para|pa|el|la|a las?)\b/.test(norm(message))
  let list = actions
  for (const event of events) {
    // Con dos iguales, borrar una y dejar la otra es justo eso.
    if (!event?.id || event.repeats || events.filter(other => same(other?.title || '', event.title)).length > 1) continue
    const made = list.filter(action => creates(action) && same(action.title, event.title)), goes = list.find(action => action?.type === 'delete_event' && action.targetEventId === event.id)
    if (made.length !== 1 || !goes && !(corrects && list.length === 1 && norm(receipt).includes(`«${norm(event.title)}»`))) continue
    const [one] = made
    list = list.filter(action => action !== goes).map(action => action !== one ? action : { ...one, type: 'edit_event', targetEventId: event.id, title: '', subtitle: null, place: null, dateISO: one.dateISO === event.date ? null : one.dateISO, durationMinutes: 0, category: null, alert: null, reminderOffsetMinutes: null })
  }
  return list
}
