// «Ya saqué la basura», «ya fui a yoga», «listo, llamé al banco»: cuenta que hizo algo que está en la agenda, y no en las
// tareas. La IA solo sabía completar tareas: decía «no encontré esa tarea», preguntaba la hora, o completaba otra.
import { addCivilDays } from './dateContext.js'
import { daysNamed } from './dayAsked.js'
import { dayWords } from './pointedAt.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
/** Desde esta build la app sabe marcar una actividad como hecha. */
export const MARKS_EVENTS = 121
const pronouns = '(?:(?:me|te|se|nos|le|les|la|lo|las|los) )*'
/** Verbos que sirven para cualquier cosa: «fui a yoga», «tuve la reunión», «hice la cama». */
const generic = '(?:fui|fuimos|hice|hicimos|tuve|tuvimos|termine|terminamos|complete|completamos|acabe|acabamos|volvi de|volvimos de|sali de|salimos de)'
const isPast = new RegExp(`\\b(?:ya|listo|lista|recien)[ ,]+${pronouns}(?:${generic}|[a-z]{2,}(?:e|i|imos|amos)|puse|traje|di|vi|estuve)\\b|\\b(?:acabo|acabamos) de [a-z]+r|\\b(?:llegue|llegamos|sali|salimos) (?:recien )?del?\\b|\\b${generic}\\b|\\b(?:ya )?(?:esta|estan|quedo|quedaron) (?:list|hech|pagad|terminad|completad)[oa]s?\\b|\\b(?:marc|dej)[a-z]* .{0,40}\\b(?:hech|completad|list|terminad)[oa]s?\\b`)
const notYet = /[?¿]|\b(?:hasta que|cuando|apenas|para que|antes de que|una vez que|ojala|espero que)\b|\b(?:todavia|aun) no\b|\bno (?:he|pude|pudimos|alcance|alcanzamos|fui|fuimos|hice|tuve|lo|la|voy|ire)\b|\bya (?:no|voy|vamos|casi|mismo|que|estoy|estamos|viene|vienen|sale|salen|empieza|tengo|quiero|puedo)\b|\bcasi\b/
/** «Ya llegué a yoga», «ya empecé a estudiar»: recién comienza. «Llegué del dentista» sí terminó. */
const starting = /\b(?:llegue|llegamos|entre|entramos|empece|empezamos|comence|comenzamos|parti|partimos|sali|salimos|me sente|nos sentamos)\b(?! (?:recien |hace \w+ )?(?:del?|bien|mal)\b)/
/** Cuenta que algo ya está hecho. «Ya no voy», «ya voy», «todavía no» o una pregunta, no. `title` es lo que acaba de sonarle:
 *  «ya salí» a «Salir al aeropuerto» sí lo cumple. */
export const tellsDone = (message, title = '') => {
  const said = norm(message).replace(/\s+/g, ' '), verb = (norm(title).match(/^[a-z]{3,}(?:ar|er|ir)\b/) || [''])[0].slice(0, 4), began = said.match(starting)?.[0]
  return said.length <= 240 && !notYet.test(said) && isPast.test(said) && !(began && !(verb && began.startsWith(verb.slice(0, 3))))
}

const SMALL = new Set(['con', 'del', 'los', 'las', 'una', 'uno', 'por', 'para', 'que', 'mis', 'sus'])
/** «Sacar» en cualquier tiempo: sac-, saqu-. */
const root = verb => { const base = verb.slice(0, -2), last = base.at(-1); return last === 'c' ? `${base.slice(0, -1)}(?:c|qu)` : last === 'z' ? `${base.slice(0, -1)}[zc]` : base }
const isVerb = word => /^[a-z]{3,}(?:ar|er|ir)$/.test(word)
/** 2: dice todo su nombre, aunque conjugue el verbo. 1: todo menos el verbo («hice la cama» por «Tender la cama»). */
function names(title, said) {
  const words = (norm(title).match(/[a-z0-9]{3,}/g) || []).filter(word => !SMALL.has(word))
  const has = word => new RegExp(`\\b${isVerb(word) && word.length > 4 ? root(word) : word.length > 5 ? word.slice(0, -2) : word}`).test(said)
  return !words.length ? 0 : words.every(has) ? 2 : words.length > 1 && isVerb(words[0]) && words.slice(1).every(has) ? 1 : 0
}
/** Lo que da por hecho, sin lo que le queda: «ya fui a yoga, así que hoy me queda la cena nomás». */
const donePart = said => said.split(/[.,;:]+|\b(?:asi que|pero|entonces|ahora|y (?:hoy |ahora )?(?:solo )?me (?:queda|falta)n?|solo me (?:queda|falta)n?)\b/).filter(part => isPast.test(part)).join(' , ')
const start = event => { const [, hour, minute, half] = /(\d{1,2}):(\d{2})\s*([AP]M)?/i.exec(event?.time || '') || []; return hour === undefined ? null : (Number(hour) % 12 + (half ? /p/i.test(half) ? 12 : 0 : Number(hour) >= 12 ? 12 : 0)) * 60 + Number(minute) }
const clock = minutes => `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
const plain = title => norm(title).replace(/\s+/g, ' ').trim()

/**
 * Lo que dio por hecho: `{ event }`; `{ next }` si se repite y hoy no tocaba; `{ asks }` si es una cita de otro día, que puede
 * no ser la misma («ya fui al dentista», y queda un control en enero). `null`: no es nada de la agenda.
 * `refers` dice si habla de esa sin nombrarla.
 */
export function doneEvent(action, { message, history = [], events = [], context, heard = null, refers = () => false }) {
  const today = context?.todayISO
  if (!today) return null
  const said = norm(message).replace(/\s+/g, ' '), now = start({ time: context.currentTime24 }) ?? 0
  const live = events.filter(event => event?.id && event.title && event.date >= today && !event.done && !event.completed && !event.cancelled)
  const inIt = text => new Map(live.map(event => [event, names(event.title, text)]).filter(([, level]) => level)), told1 = inIt(donePart(said))
  const how = told1.size ? told1 : inIt(said), best = Math.max(0, ...how.values())
  const named = [...how].filter(([, level]) => level === best).map(([event]) => event)
  const told = live.find(event => event.id === action?.targetEventId || event.id === action?.targetTaskId) || null
  const own = told && (how.get(told) === best && best > 0 || !named.length && action.confidence !== 'low' && (refers(told) || told.id === heard || tellsDone(message))) ? told : null
  const one = own || (new Set(named.map(event => plain(event.title))).size === 1 ? named[0] : null)
  if (!one) return null
  const same = live.filter(event => plain(event.title) === plain(one.title)).sort((a, b) => a.date === b.date ? (start(a) ?? 0) - (start(b) ?? 0) : a.date < b.date ? -1 : 1)
  const days = daysNamed(message, history, today), there = same.filter(event => days.includes(event.date))
  if (there.length) return own && there.includes(own) ? { event: own } : there.length === 1 ? { event: there[0] } : { event: there[0] }
  const rang = same.find(event => event.id === heard)
  if (rang) return { event: rang }
  const todays = same.filter(event => event.date === today)
  if (todays.length) return { event: [...todays].sort((a, b) => Math.abs((start(a) ?? now) - now) - Math.abs((start(b) ?? now) - now))[0] }
  // Un encargo se puede hacer antes: «ya pagué el arriendo», que tocaba el 5.
  const [first] = same, chore = isVerb((norm(first.title).match(/[a-z]+/) || [''])[0])
  if (chore && (!first.repeats || first.date === addCivilDays(today, 1) || /\bmes\b/.test(norm(first.repeats)) && first.date <= addCivilDays(today, 10))) return { event: first }
  return first.repeats ? { next: first } : { asks: first }
}
/** Lo hizo, y la IA no trajo nada: solo vale con el verbo de esa actividad o uno que sirve para todo. «Hablé con Paula de la reunión» no la termina. */
export function clearlyDone(message, event) {
  const said = norm(message).replace(/\s+/g, ' '), verb = (norm(event?.title).match(/[a-z]+/) || [''])[0]
  return tellsDone(message) && (new RegExp(`\\b${generic}\\b`).test(said) || isVerb(verb) && new RegExp(`\\b${root(verb)}(?:e|i|imos|amos)\\b`).test(said))
}
const moment = (event, context) => `${dayWords(event.date, context)}${start(event) === null ? '' : ` a las ${clock(start(event))}`}`
const title = event => `«${String(event.title).slice(0, 60)}»`
export const nextOne = (event, context) => `¡Bien! ${title(event)} vuelve ${moment(event, context)}.`
export const asksWhich = (event, context) => `¡Bien! ¿Marco como hecha ${title(event)}, ${moment(event, context)}, o es otra?`
const whichDay = (event, context) => dayWords(event.date, context).replace(/^(?=hoy|mañana)/, 'de ').replace(/^el /, 'del ')
/** Para una app que todavía no sabe marcarla: la verdad, y lo que sí se puede hacer. De algo que se repite, solo esa vez. */
export function stillThere(events, context, alerts = null) {
  const now = start({ time: context?.currentTime24 }) ?? 0, ahead = events.filter(event => event.date > context.todayISO || (start(event) ?? 1440) > now)
  if (!ahead.length) return '¡Bien! Eso ya quedó atrás en tu agenda, así que no hay nada que cambiar.'
  const quiet = alerts?.on === false ? '' : ahead.length > 1 ? ' para que no te avisen' : ' para que no te avise'
  return ahead.length > 1 ? `¡Bien! Siguen en tu agenda ${ahead.slice(0, 4).map(event => `${title(event)}, ${moment(event, context)}`).join('; ')}. ¿${ahead.some(event => event.repeats) ? 'Quito solo esas' : 'Las quito'}${quiet}?`
    : `¡Bien! ${title(ahead[0])} sigue en tu agenda ${moment(ahead[0], context)}. ¿${ahead[0].repeats ? `Quito solo la ${whichDay(ahead[0], context)}` : 'Lo quito'}${quiet}?`
}
