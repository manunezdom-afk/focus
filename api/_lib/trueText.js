// Lo que la IA cuenta se compara con lo que hay: una hora en la otra mitad del día, algo «borrado» que sigue en la agenda, o
// una repetición que no existe. Vale lo que hay.
import { alertTimes } from './alertsAsk.js'
import { lastReceipt, lastSaid } from './lastSaid.js'
import { dayWords } from './pointedAt.js'
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const at = value => {
  const match = String(value || '').split(/\s+-\s+/)[0].trim().match(/^(\d{1,2}):(\d{2})\s*(AM|PM)?$/i)
  return match ? (match[3] ? Number(match[1]) % 12 + (/pm/i.test(match[3]) ? 12 : 0) : Number(match[1])) * 60 + Number(match[2]) : null
}
const clock = minutes => `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
const alive = item => !!item?.id && !item.done && !item.completed && !item.cancelled
const isAhead = (event, { todayISO, currentTime24 }) => alive(event) && (event.date > todayISO || event.date === todayISO && (at(event.time) ?? 1440) >= (at(currentTime24) ?? 0))
const FILLER = /^(?:para|con|sin|una?s?|los|las|del|que|por|hoy|manana|mi|mis|tu|tus|ese|esa|este|esta|tarea|evento|actividad|reunion|clase|cosas?)$/
const wordsOf = text => (norm(text).match(/[a-z0-9]{3,}/g) || []).filter(word => !FILLER.test(word))
/** La nombra: todas las palabras propias de su nombre, o la primera si es larga («el dentista» por «Dentista con Pía»). */
const names = (message, title) => { const said = new Set(wordsOf(message)), own = wordsOf(title); return own.length > 0 && (own.every(word => said.has(word)) || own[0].length > 4 && said.has(own[0])) }
const place = (event, context) => `${dayWords(event.date, context)}${at(event.time) === null ? '' : ` a las ${clock(at(event.time))}`}`

/** Las horas de lo que está contando, en minutos: cuándo empieza y termina, y cuándo avisa. */
export function hoursTold({ items = [], actions = [], events = [], alerts = null, context }) {
  const around = (start, end, offsets = []) => start === null ? [] : [start, at(end), ...offsets.map(offset => start - offset)]
  const rings = item => item.label || !alerts ? [] : (alertTimes(item, alerts, context) || []).map(at)
  return [...items.flatMap(item => [...around(at(item.time), item.endTime, item.reminderOffsets || []), ...rings(item)]),
    ...actions.flatMap(({ event, updates, id }) => { const now = event || updates || {}; return around(at(now.time || events.find(item => item?.id === id)?.time), now.endTime, now.reminderOffsets || []) })].filter(Number.isInteger)
}

/**
 * «Para esta clase dejé el aviso a las 6:00», y suena a las 18:00: con el reloj de 12 horas la app mostraba «6:00 a. m.».
 * `known`, en minutos: las horas de lo que está contando.
 */
export function rightHalf(text, known, message = '') {
  const value = String(text || '')
  if (!value || !known.length || /\b(?:de la (?:manana|madrugada)|tempran\w+)\b|\d ?a\.? ?m\b/.test(norm(message))) return value
  return value.replace(/(?<![\d:])(\d{1,2}):([0-5]\d)(?![\d:])(?!\s*(?:[ap]\.? ?m|de la (?:mañana|madrugada)))/gi, (whole, hour, rest) => {
    const early = Number(hour) * 60 + Number(rest), late = early + 720
    return Number(hour) >= 1 && Number(hour) < 12 && !known.includes(early) && known.includes(late) && !new RegExp(`(?<!\\d)${clock(late)}`).test(value) ? clock(late) : whole
  })
}

const LOST = /\b(?:(?:(?:me|nos) )?(?:(?:la|lo|las|los) )?(?:borraste|eliminaste|perdiste)|(?:(?:me|nos) )(?:(?:la|lo|las|los) )?(?:quitaste|sacaste|botaste)|se (?:(?:me|nos) )?(?:borro|borraron|elimino|eliminaron|perdio|perdieron)|desaparecio|desaparecieron)\b/
/** «¿Me quitaste la alarma de la clase?», «¿cómo lo borro?»: no preguntan si la clase sigue ahí. */
const PART = /\b(?:avis|alarm|alert|recordator|notific|repetici|lugar|ubicaci|nota|link|enlace|duraci|minut)\w*|\b(?:la|el) (?:hora|termino)\b|\bcomo (?:lo|la|los|las|se|puedo|hago)\b/
/** «¿Cuál borraste?» no se contesta con sí o no. */
const WHICH = /^\W*(?:(?:y|pero|oye)[, ]+)?(?:cual(?:es)?|que|cuando|cuant[oa]s?)\b/
const NAMES_DAY = /\b(?:hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b|\b(?:del?|el) \d{1,2}\b/
/**
 * «¿Me borraste la de mañana también?», y sigue ahí: la IA veía «Eliminé «X»» en la conversación y contestaba que sí. Si no la
 * nombra, es la que Focus acaba de nombrar. Si el día que dice no la tiene, contesta la IA: puede que de verdad ya no esté.
 */
export function stillHere(message, { events = [], tasks = [], history = [], once = null, context }) {
  const asked = String(message || '').match(/[^.!?¿\n]*\?/g)?.find(part => LOST.test(norm(part)) && !PART.test(norm(part)) && !WHICH.test(norm(part)))
  if (!asked || !context?.todayISO) return null
  const ahead = events.filter(event => isAhead(event, context))
  // Justo después de «Eliminé «Natación»», «¿la borraste?» es esa: si queda una con ese nombre, es otra. Contestaba que no.
  const gone = NAMES_DAY.test(norm(asked)) || /lo dej[eé] como estaba/.test(lastSaid(history)) ? [] : [...lastReceipt(history).matchAll(/Eliminé (?:la tarea )?«([^«»]+)»/g)].map(match => match[1])
  if (gone.length && (gone.some(title => names(message, title)) || !ahead.some(event => names(message, event.title)))) {
    const others = ahead.filter(event => gone.some(title => norm(title).trim() === norm(event.title).trim()))
    return !others.length || others.length > 3 ? null : `Sí. ${others.length === 1 ? 'Queda otra' : 'Quedan otras'}: ${others.map(event => `«${String(event.title).slice(0, 60)}» ${place(event, context)}`).join(', ').replace(/, (?=[^,]*$)/, ' y ')}.`
  }
  const spoken = history.filter(item => item?.role === 'assistant').slice(-2).flatMap(item => [...String(item.content || '').matchAll(/«([^«»]{2,120})»/g)].map(match => norm(match[1]).trim()))
  const said = ahead.filter(event => names(message, event.title)), named = said.length ? said : ahead.filter(event => spoken.includes(norm(event.title).trim()))
  const day = named.filter(event => new RegExp(`\\b(?:${norm(dayWords(event.date, context)).replace(/^el /, '').replace(/ \d+.*$/, '')}|(?:del?|el) ${Number(event.date.slice(8))})\\b`).test(norm(asked)))
  if (!day.length && named.length && NAMES_DAY.test(norm(asked))) return null
  const found = day.length ? day : named, listed = found.length ? [] : tasks.filter(task => alive(task) && names(message, task.label))
  if (!found.length || found.length > 3) return listed.length === 1 ? `No: «${listed[0].label.slice(0, 60)}» sigue entre tus tareas.` : null
  return found.length === 1 ? `No: «${String(found[0].title).slice(0, 60)}» sigue en tu agenda ${place(found[0], context)}${once?.id === found[0].id ? ', una sola vez' : ''}.`
    : `No: siguen en tu agenda ${found.map(event => `«${String(event.title).slice(0, 60)}» ${place(event, context)}`).join(', ').replace(/, (?=[^,]*$)/, ' y ')}.`
}
/** De lo que contestó la IA, lo que no habla de haberla borrado ni de volver a dejarla. */
export const besidesLoss = text => (String(text || '').match(/[^.!?\n]+(?:[.!?]+(?!\d)|\n|$)\s*/g) || []).filter(part => !/\b(?:borr|elimin|quit|sac|bot|repetici|repit|volvi|nuevamente|de nuevo|sigue|qued|dej)\w*|^\s*(?:si|no)\b/.test(norm(part))).join('').trim()

const REPEATS = /\b(?:repeticion(?:es)?|(?:se|que) repit\w+|repetid[oa]s?|sin repetir(?:se)?)\b/
/** «Sácale la repetición a lavar las cortinas», que está una sola vez: esa actividad, o null si se repite o hay varias iguales. */
export function justOnce(message, events, context) {
  const text = norm(message)
  if (!context?.todayISO || !REPEATS.test(text) || /\btod[oa]s l[oa]s\b|\bcada\b/.test(text)) return null
  const named = events.filter(event => isAhead(event, context) && names(message, event.title))
  return named.length === 1 && !named[0].repeats ? named[0] : null
}
export const speaksOfRepeating = text => REPEATS.test(norm(text))
export function onceNote(message, { events = [], tasks = [] }, context) {
  const event = justOnce(message, events, context)
  if (!event) return ''
  const twin = tasks.some(task => alive(task) && norm(task.label).trim() === norm(event.title).trim())
  return ` «${String(event.title).slice(0, 60)}» no se repite: está una sola vez en la agenda, ${place(event, context)}${twin ? ', y aparte hay una tarea con ese mismo nombre' : ''}. Si habla de su repetición, díselo así; no borres nada por eso.`
}
/** «Como a las diez y tanto», «tipo once y algo»: una hora aproximada basta; la IA preguntaba la exacta. */
export function aboutThenNote(message) {
  const said = norm(message).match(/\b(?:las?|tipo) ([a-z]+|\d{1,2}) y (?:tant[oa]s?|algo|pico|fraccion)\b/)
  return said ? ` «${said[0]}» es una hora aproximada y alcanza: anótalo a esa hora en punto (sin minutos), sin preguntar la hora exacta.` : ''
}
