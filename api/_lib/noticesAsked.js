// «Avísame media hora antes y a la hora»: la IA escribe un solo aviso, y se guardaba ese. A la hora no sonaba nada; con «despiértame
// a las 7 y avísame 10 minutos antes», la alarma sonaba a las 6:50 y a las 7 no. Aquí se leen todos los que pidió de una misma cosa.
import { addCivilDays } from './dateContext.js'
import { clockMentions, saysClock } from './novaCaptureEvidence.js'
import { beforeOffsets, noticeOffsets } from './novaTemporalEvidence.js'
import { dayWords } from './pointedAt.js'
import { offsetsNow } from './alertsAsk.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\+/g, ' y ').replace(/\b(?:tb|tbn|tmb|tmbn)\b/g, 'tambien').replace(/\ba la hrs?\b/g, 'a la hora').replace(/\s+/g, ' ')
const minutesOf = time => { const [, hour, minute, half] = String(time || '').match(/^(\d{1,2}):(\d{2})(?:\s*(AM|PM))?/i) || []; return hour === undefined ? null : (half ? Number(hour) % 12 + (/pm/i.test(half) ? 12 : 0) : Number(hour)) * 60 + Number(minute) }
const hhmm = total => `${String(Math.floor(total / 60)).padStart(2, '0')}:${String(total % 60).padStart(2, '0')}`
const isDate = value => /^\d{4}-\d{2}-\d{2}$/.test(value || '')
const weekdayOf = date => new Date(`${date}T12:00:00Z`).getUTCDay()
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']

const NOTICE = '(?:(?:me |nos )?(?:avis|recuerd|recorda|acuerd|acorda|notifi|despiert|despert)[a-z]*|avisos?|recordatorios?|alarmas?|alertas?|suen[ae]n?|sonar)'
/** «Y otro», «y también un aviso»: lo que une un aviso con el siguiente. */
const JOIN = `(?:\\s*(?:,|\\by\\b|\\be\\b|\\bmas\\b|\\bademas\\b|\\btambien\\b|\\bdespues\\b|\\bluego\\b|\\botr[oa](?: vez)?\\b|\\bun[oa]?\\b|\\bel\\b|\\bla\\b|\\bcon\\b|\\bque\\b|\\bde nuevo\\b|\\bpon(?:me|le)?\\b|\\bjusto\\b|${NOTICE}))+\\s*`
const LEAD = '(?:\\d{1,4}|un|una|dos|tres|cuatro|cinco|diez|quince|veinte|treinta|cuarenta|media|un cuarto de) ?(?:minutos?|minutitos?|mins?|horas?|horitas?|hrs?|h|dias?|semanas?)(?: y (?:media|cuarto))?'
/** Cuando empieza: «a la hora», «justo a la hora misma», «cuando sea la hora», «al empezar». */
const STARTS = "(?:a la hora(?: (?:misma|justa|exacta|precisa|en punto)| (?:en )?que (?:empiez|comienz|part|toc|es\\b)[a-z]*)?(?: de(?:l| la| los| las)? ([a-z]{3,}))?|a la misma hora|a su hora|en (?:el|ese)(?: mismo)? momento|cuando (?:ya )?(?:(?:empiec|empiez|comienc|comienz|part|toqu|toc)[a-z]*|sea la hora|llegue la hora|sea(?! \\w))(?: (?:el|la|los|las|mi) ([a-z]{3,}))?|al (?:empezar|comenzar|partir|inicio)|en punto)"

const wordsOf = title => norm(title).match(/[a-z]{4,}/g) || []
/** «A la hora del almuerzo» es la hora de lo que se llama así; si no, es una hora del día. */
const isIts = (word, title) => !word || /^(?:reunion|clase|evento|actividad|inicio|comienzo|partida|cita|toma|verdad)$/.test(word) || wordsOf(title).some(own => own.slice(0, 5) === word.slice(0, 5))
/** «No a la hora», «sin avisarme a la hora»: esa no. */
const refused = before => /\b(?:no|sin|ni|nunca)\b[^.,;]{0,22}$/.test(before) && !/\b(?:no|sin|ni|nunca)\b[^.,;]*\b(?:sino|pero)\b[^.,;]*$/.test(before)

/** ¿Pidió que también suene cuando empieza? `start`: a qué hora es, en minutos. */
export function atItsStart(text, { title = '', start = null } = {}) {
  const value = norm(text), after = new RegExp(`\\bantes\\b(?: (?:de|del) (?:que )?(?:la |el |las |los )?[a-z]+(?: con [a-z]+)?)?${JOIN}${STARTS}`, 'g'), before = new RegExp(`\\b${STARTS}${JOIN}${LEAD}(?: antes\\b|\\b)`, 'g')
  for (const match of value.matchAll(after)) if (isIts(match[1] || match[2], title) && !refused(value.slice(0, match.index + match[0].search(/a la|a su|en el|en ese|cuando|al |en punto/)))) return true
  // «Muévela al jueves a la misma hora y avísame media hora antes»: esa hora es de la actividad.
  const asksIt = lead => new RegExp(`\\b${NOTICE}\\b[^.;]{0,60}$`).test(lead) || !lead.replace(/\b(?:si|ya|ok|dale|mejor|bueno|pero|entonces|no)\b|[^a-z]/g, '')
  for (const match of value.matchAll(before)) if (isIts(match[1] || match[2], title) && asksIt(value.slice(0, match.index)) && !refused(value.slice(0, match.index)) && /\bantes\b/.test(value.slice(match.index))) return true
  // «… y que suene como alarma la de la hora»: esa también está.
  if (/\b(?:la|el|aviso|alarma) (?:de|a) la hora\b(?! de)/.test(value) && beforeOffsets(value).length && !/\b(?:no|sin) (?:el |la |un |una )?(?:aviso|alarma)? ?(?:de|a) la hora\b/.test(value) && !/\bno (?:me )?avis[a-z]* a la hora\b/.test(value) && !/, no a la hora\b|\by no a la hora\b/.test(value)) return true
  if (start === null) return false
  const clock = start % 720
  // «Media hora antes y a las 11», y es a las 11.
  const listed = [...value.matchAll(new RegExp(`\\bantes\\b${JOIN}(a las? [^,.;]{1,30})`, 'g'))].map(match => match[1])
  if (listed.some(part => clockMentions(part)[0] === clock)) return true
  // «Recuérdame mañana a las 6 llamar a Leo y avísame también 10 minutos antes»: a las 6 suena igual.
  const ordered = value.match(new RegExp(`\\b${NOTICE}\\b((?:(?! que (?:tengo|hay|es|viene|va|vamos)\\b)[^.;,])*?)\\b(a las? [^,.;]{1,40})`))
  if (!ordered || clockMentions(ordered[2])[0] !== clock || /\b(?:antes|despues)\b/.test(ordered[1])) return false
  const rest = value.slice(ordered.index + ordered[0].length - ordered[2].length)
  // «Recuérdame la clase de hoy a las 7, 30 minutos antes» es solo antes: hace falta un «y», un «también», un «otro» o que lo pida otra vez.
  return new RegExp(`\\b(?:y|e|mas|tambien|ademas|otr[oa]|${NOTICE})\\b(?:[ ,]+(?:tambien|ademas|otr[oa]|un[oa]?|aviso|alarma|recordatorio|con|${NOTICE}))*[ ,]+${LEAD} antes\\b`).test(rest) && !/\b(?:solo|solamente|nomas|no mas)\b/.test(rest)
}

/** «Con aviso mañana, media hora antes…» de algo del jueves: un día antes, a esa misma hora. */
function dayAhead(value, { date, start, today, now }) {
  if (!isDate(date) || !today || start === null) return null
  const match = value.match(new RegExp(`\\b${NOTICE}\\b(?: (?:para|el|este|desde|ya|tambien))* (hoy|pasado manana|manana|${WEEKDAYS.join('|')})\\b(?=\\s*(?:,|\\by\\b|\\be\\b)\\s*(?:(?:tambien|otr[oa]|un[oa]?|aviso|luego|despues) )*(?:${LEAD}|a la hora))(?!,? (?:a las?|tipo|como a) )`))
  if (!match) return null
  const on = Array.from({ length: 7 }, (_, index) => addCivilDays(date, -1 - index)).find(day => day >= today && (match[1] === 'hoy' ? day === today : match[1] === 'manana' ? day === addCivilDays(today, 1) : match[1] === 'pasado manana' ? day === addCivilDays(today, 2) : weekdayOf(day) === WEEKDAYS.indexOf(match[1])))
  if (!on || on === today && now !== null && start <= now) return null
  const days = Math.round((Date.parse(date) - Date.parse(on)) / 86_400_000)
  return { offset: days * 1440, text: `${value.slice(0, match.index + match[0].length - match[1].length)}${days} dia${days === 1 ? '' : 's'} antes${value.slice(match.index + match[0].length)}` }
}

/**
 * Los minutos antes en que quiere que le avise, de mayor a menor: el que escribió la IA y los demás de la misma frase.
 * `item`: de qué es (`title`, `date`, `time`); `context`, el día y la hora de ahora.
 */
export function noticesFor(action, own, item = {}, context = {}) {
  const base = action.reminderOffsetMinutes, start = minutesOf(item.time), title = item.title || ''
  const ahead = dayAhead(norm(own), { date: item.date, start, today: context?.todayISO, now: minutesOf(context?.currentTime24) })
  // Lo que suena a la hora se cuenta aparte: así «un día antes, a la hora y una hora antes» sigue siendo una sola lista.
  const text = ahead ? ahead.text : norm(own), starts = atItsStart(text, { title, start }), list = text.replace(new RegExp(`(?:,|\\by\\b)?(?: (?:justo|tambien|otr[oa]|un[oa]?|aviso))* ${STARTS}`, 'g'), ' ').replace(/\s+/g, ' ')
  const near = base ? noticeOffsets(list, base) : []
  // La IA anotó el de la hora, o el del día anterior, y los demás quedaban fuera.
  const groups = near.length || base && !ahead ? [near] : [...new Set(beforeOffsets(list))].map(offset => noticeOffsets(list, offset)).filter(found => found.length)
  const group = groups.length && groups.every(found => String(found) === String(groups[0])) && (base || starts) ? groups[0] : []
  const said = [...group, ...(ahead && (group.length || starts) ? [ahead.offset] : []), ...(starts ? [0] : [])]
  // «Un día antes» dicho como «mañana», y la IA lo contó a su manera (24 horas o hasta la noche): vale la lista.
  return [...new Set([...(said.length && (said.includes(base) || !base || ahead && base % 1440 === 0) ? [] : [base]), ...said])].filter(offset => Number.isSafeInteger(offset)).sort((left, right) => right - left)
}

/**
 * «Mañana a las 6 mandar el currículum, avísame media hora antes y a la hora», y la IA lo anota dos veces, a las 17:30 y a las
 * 18:00: es una sola cosa con sus dos avisos. `same` dice si dos títulos son lo mismo.
 */
export function joinNotices(actions, { text, same }) {
  const timed = action => /^create_(?:event|reminder)$/.test(action?.type || '') && isDate(action.dateISO) && minutesOf(action.time) !== null, instant = action => Date.parse(`${action.dateISO}T00:00:00Z`) / 60_000 + minutesOf(action.time)
  const gone = new Set(), kept = new Map()
  for (const extra of actions.filter(timed)) {
    const main = actions.find(other => {
      if (other === extra || gone.has(other) || !timed(other) || !same(other.title, extra.title)) return false
      const gap = instant(other) - instant(extra)
      if (gap > 0) return gap <= 10_080 && noticeOffsets(norm(text), gap).length > 0 && !saysClock(text, extra.time)
      // La misma hora dos veces: una trae el aviso de antes, y la otra es el de la hora.
      return gap === 0 && (kept.get(other)?.reminderOffsetMinutes ?? other.reminderOffsetMinutes) > 0 && !(extra.reminderOffsetMinutes > 0) && extra.alert !== 'alarm'
    })
    if (!main) continue
    const now = kept.get(main) || main, gap = instant(main) - instant(extra)
    gone.add(extra)
    kept.set(main, { ...now, alert: extra.alert === 'alarm' || now.alert === 'alarm' ? 'alarm' : now.alert, reminderOffsetMinutes: now.reminderOffsetMinutes > 0 || !gap ? now.reminderOffsetMinutes : gap, alsoNotices: [...(now.alsoNotices || []), ...(gap && now.reminderOffsetMinutes > 0 ? [gap] : [])] })
  }
  return gone.size ? actions.filter(action => !gone.has(action)).map(action => kept.get(action) || action) : actions
}
/** «Avísame también una hora antes», «y también a la hora», «ponle otro aviso» se suman a los que ya tiene; «avísame también de la reunión», no. */
export const addsNotice = text => [`\\b${NOTICE}(?: (?!(?:del?|para|por)\\b)[a-z]+){0,2} (?:tambien|ademas)\\b(?! (?:del?|para|por|que|a(?! las? )) )`,
  // «Para el paquete también me avisas 10 minutos antes»: también para eso, no uno más.
  `(?<!\\b(?:para|del?|con) (?!(?:la )?(?:tarde|noche|manana|madrugada)\\b)(?:(?:el|la|los|las|mi) )?[a-z]+(?: (?!y\\b)[a-z]+){0,3} )\\b(?:tambien|ademas)(?: (?:me|nos|un|una|otr[oa]|con|el|la|pon(?:me|le)?))* (?:${LEAD} antes|a la hora|cuando|${NOTICE}(?! (?:del?|para|por) ))\\b`, '(?:\\bantes|\\ba la hora(?: misma)?) (?:tambien|ademas)\\b', '\\botr[oa] (?:avis[oa]|alarma|alerta|recordatorio)\\b']
  .some(pattern => new RegExp(pattern).test(norm(text)))

/** «Con los avisos que te dije», «los mismos avisos»: los que pidió antes, con sus palabras. */
export function noticesBack(own, history = []) {
  if (!/\b(?:avisos?|alarmas?|recordatorios?)\b[^.;,]{0,24}\b(?:que|como) (?:te |ya |lo |los |las )*(?:dij|ped|mencion|cont)[a-z]*|\blos mismos (?:avisos|recordatorios)\b|\blas mismas alarmas\b/.test(norm(own))) return own
  const asked = history.findLast(item => item?.role === 'user' && new RegExp(`\\b${NOTICE}\\b`).test(norm(item.content)) && (beforeOffsets(item.content).length || /\bantes\b/.test(norm(item.content))))
  return asked ? asked.content : own
}

const TELLS_LEAD = /\b(?:antes|anticipacion|antelacion|previ[oa]s?|vispera|anterior|tempran[a-z]*|adelantad[oa]|min|mins|minutos?|minutitos?|media hora|cuarto de hora|con (?:tiempo|calma|margen))\b|\b(?:avis|recuerd|recordator|alarma|alerta)[a-z]*\b[^.;,]{0,24}\b(?:\d{1,3}|una?|dos|tres|cuatro|cinco|seis|ocho|doce|veinticuatro) ?(?:h|hrs?|horas?|horitas?|dias?|semanas?)\b/
/**
 * «Despiértame mañana a las 7», y la IA le pone «10 minutos antes» sin que nadie lo pidiera: sonaba a las 6:50, y a las 7 no. Un
 * aviso de antes vale si alguien habló de avisar antes, en este mensaje, en los últimos o en lo que Focus sabe de la persona.
 */
export function withoutUnsaidNotice(actions, { message, history = [], memories = [], events = [] }) {
  if (TELLS_LEAD.test(norm([message, ...history.slice(-6).map(item => item?.content || ''), JSON.stringify(memories || [])].join('\n')))) return actions
  return actions.map(action => {
    if (!/^(?:create_event|create_reminder|edit_event)$/.test(action?.type || '') || !(action.reminderOffsetMinutes > 0) || action.byClock || action.alsoNotices?.length) return action
    const saved = events.find(event => event?.id === action.targetEventId), start = minutesOf(action.time || saved?.time)
    // Otra hora dicha puede ser la del aviso: «a las 4 me avisas de la junta de las 5».
    if (saved?.reminderOffsets?.includes(action.reminderOffsetMinutes) || start === null || clockMentions(message).some(clock => clock !== start % 720)) return action
    // «Avísame del yoga» no pide nada más: que le avise. Si ya lo hace, se le dice a qué horas; terminaba en «No me quedó claro».
    const isAll = !!saved && !action.time && !action.dateISO && !(action.durationMinutes > 0) && !action.subtitle && !action.place && action.alert !== 'alarm' && (!action.title || norm(action.title).trim() === norm(saved.title).trim()) && new RegExp(`\\b${NOTICE}`).test(norm(message))
    return { ...action, reminderOffsetMinutes: isAll ? saved.reminderOffsets?.[0] ?? 0 : null }
  })
}

const NUMBERS = { un: 1, una: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, ocho: 8, nueve: 9, diez: 10, once: 11, doce: 12, quince: 15, veinte: 20, treinta: 30 }
/** «Una hora antes», como lo lee la app en el mensaje cuando una sola cosa nueva llega sin avisos (`NovaActionNormalizer.extractReminderOffset`). */
const APP_LEAD = [/(\d{1,3}) (min|minutos?|h|hs|hrs?|horas?) antes\b/, new RegExp(`\\b(${Object.keys(NUMBERS).join('|')}|media|medio) (min|minutos?|h|hs|hrs?|horas?) antes\\b`)]
/**
 * «Recuérdame llevar la toalla una hora antes de la natación» queda a las 16:00: esa hora antes ya está contada. La app la leía otra vez,
 * como aviso, y sonaba también a las 15:00. Con qué avisos mandarla entonces; `null` si esa antelación sí es de un aviso, o no hay ninguna.
 */
export function countedLead(event, { message, history = [], items = [], alerts = null, others = [] }) {
  const said = norm(message), match = said.match(APP_LEAD[0]) || said.match(APP_LEAD[1]), start = minutesOf(event?.time)
  if (!match || start === null || !isDate(event.date) || event.reminderOffsets != null) return null
  const lead = /^medi/.test(match[1]) ? 30 : (NUMBERS[match[1]] ?? Number(match[1])) * (match[2][0] === 'h' ? 60 : 1), then = start + lead
  const date = addCivilDays(event.date, Math.floor(then / 1440)), clock = then % 1440, rest = said.slice(match.index + match[0].length)
  const isThen = item => item?.date === date && [String(item.time || '').split(/\s+-\s+/)[0], item.endTime].some(time => minutesOf(time) === clock), named = (item, text) => (norm(item.title || item.label).match(/[a-z0-9]{3,}/g) || []).filter(word => !/^(?:con|del|los|las|una|uno|por|para|que|sin)$/.test(word) && new RegExp(`(?<![a-z0-9])${word.slice(0, 5)}`).test(text)).length, names = (item, text) => named(item, text) > 0
  // «Antes de la natación», «antes de las 5»; o solo «una hora antes», y de lo que se habla es de la natación.
  // «Avísame una hora antes de la reunión», y la reunión es la nueva: es un aviso, aunque haya otra a esa hora. «Una hora antes de la reunión con Ana» sí
  // habla de la otra, y «Termina natación» también.
  const near = rest.slice(0, 80).split(/[,.;:?!]|\b(?:recuerd|acuerd|avis|agend|anot|pon)/)[0], isEnd = /^(?:termina|acaba|finaliza|fin|final|salida|salir)\b/.test(norm(event.title))
  // «A las 3 con Fran, y avísame una hora antes de la cena»: ese aviso ya va en la cena.
  const isCounted = others.some(action => action?.updates?.reminderOffsets?.includes(lead)) || (/^ (?:del?|que)\b/.test(rest) ? clockMentions(rest.slice(0, 24)).includes(clock % 720) || items.some(item => isThen(item) && (isEnd ? names(item, `${near} ${norm(event.title)}`) : named(item, near) > named(event, near)))
    : !clockMentions(message).includes(start % 720) && items.some(item => isThen(item) && names(item, [said, ...history.slice(-4).map(item => norm(item?.content))].join(' '))))
  return !isCounted ? null : event.icon === 'alarm' ? [0] : alerts?.standard || null
}

/**
 * «Avísame media hora antes y a la hora, que suene como alarma la de la hora»: en la app una actividad suena entera de una manera, y
 * la IA contaba que la de antes era «un aviso normal». Se dice a qué horas suena, y que suena igual. `null`: una sola vez, o sin alarma.
 */
export function alarmsNote(actions, { message, events = [], context = {} }) {
  const [action] = actions, saved = events.find(event => event?.id === action?.id), item = action && { ...(saved || {}), ...(action.event || action.updates || {}) }
  if (actions.length !== 1 || !item?.alarm || !(item.reminderOffsets?.length > 1) || !isDate(item.date) || minutesOf(item.time) === null) return null
  const now = minutesOf(context.currentTime24) ?? -1, repeats = !!(action.recurrence || action.scope || saved?.repeats)
  const times = [...new Set(item.reminderOffsets)].sort((left, right) => right - left).map(offset => { const at = minutesOf(item.time) - offset, days = Math.floor(at / 1440); return { date: addCivilDays(item.date, days), at: at - days * 1440 } })
    .filter(({ date, at }) => repeats || date > context.todayISO || date === context.todayISO && at > now)
  if (times.length < 2) return null
  const list = times.map(({ date, at }, index) => `${repeats || date === (times[index - 1]?.date || item.date) ? '' : `${dayWords(date, context)} `}a las ${String(Math.floor(at / 60)).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}`)
  const said = `${list.slice(0, -1).join(', ')} y ${list.at(-1)}`, value = norm(message)
  return /\balarmas?\b|\bdespiert|\bdespert/.test(value) && /\b(?:avis[a-z]*|recuerd[a-z]*|recordatorio|notific[a-z]*|normal)\b/.test(value)
    ? `Suena igual ${times.length === 2 ? 'las dos' : 'todas las'} veces, ${said}: Focus todavía no puede dejar una como alarma y otra como aviso.` : `Suena ${said}.`
}

const TELLS = /\b(?:te (?:l[oa]s? )?(?:avis(?:o|are|a|ara)|recuerdo|recordare|recordara)|(?:voy|va) a (?:avisar|recordar)te(?:l[oa])?|suenan?|sonaran?|(?:el|los|con|su|sus) avisos?)\b/
const CLOCK = '(\\d{1,2}:\\d{2})', TIMES = new RegExp(`${CLOCK}(?:(?:,? y|,)(?: (?:tambien|nuevamente|luego|despues|otra vez|de nuevo))?(?: a la hora(?: de inicio| misma| exacta)?,?)? a las? ${CLOCK})*`)
const stands = event => !event?.done && !event?.completed && !event?.cancelled
/** La agenda con los cambios puestos. Lo que se cambió entero cambia en todas sus fechas. */
const withChanges = (events, actions) => [...events.filter(event => !actions.some(action => action.type === 'delete_event' && action.id === event.id)).map(event => {
  const action = actions.find(({ id, updates, scope }) => updates && (id === event.id || scope && events.some(other => other.id === id && other.title === event.title && other.time === event.time)))
  return action ? { ...event, ...action.updates } : event
}), ...actions.filter(action => action.event).map(({ event }) => ({ ...event, ...(event.reminderOffsets || event.icon !== 'alarm' ? {} : { reminderOffsets: [0] }) }))]
/**
 * Lo que Focus dice que sonará se compara con lo que suena de verdad: «sí, te avisará a las 17:30 y a las 18:00», y avisaba solo a las
 * 17:30. Devuelve `{ text, edit }`: el texto con la verdad, o, si esas horas las dijo la
 * persona y nadie las había puesto, el cambio que hace verdad lo que se le contestó.
 */
export function trueNotices(text, { message = '', events = [], actions = [], alerts, context = {} }) {
  const value = String(text || ''), kept = { text: value, edit: null }
  if (!alerts || alerts.on === false || !value) return kept
  const one = actions.length === 1 ? actions[0] : null, after = withChanges(events, actions), only = one?.event ? after.at(-1) : one?.updates ? after.find(event => event.id === one.id) : null
  const live = after.filter(event => stands(event) && minutesOf(event.time) !== null && !alerts.outside?.includes(event.id)), next = [...live].sort((left, right) => String(left.date).localeCompare(String(right.date)))
  const about = part => { const said = norm(part), quoted = next.filter(event => said.includes(`«${norm(event.title)}»`)), found = quoted.length ? quoted : next.filter(event => wordsOf(event.title).length && wordsOf(event.title).every(word => said.includes(word.slice(0, 5))))
    return new Set(found.map(event => `${norm(event.title)}|${event.time}`)).size > 1 ? null : found.find(event => said.includes(dayWords(event.date, context))) || found[0] }
  let edit = null
  const told = (value.match(/[^.!?\n]+(?:[.!?]+|\n|$)\s*/g) || []).map(part => {
    const said = norm(part), tells = said.match(TELLS), times = tells ? said.slice(tells.index).match(TIMES)?.[0].match(/\d{1,2}:\d{2}/g)?.map(minutesOf) : null
    if (!times?.length || /\bno (?:te )?(?:l[oa]s? )?(?:avis|suen|son|recuerd|recordar)|\b(?:ya (?:paso|sono)|paso|sono|cada (?:uno|una|event\w*|actividad))\b|[¿?]/.test(said)) return part
    const item = about(part) || (about(value) === undefined ? only || about(message) : about(value))
    if (!item) return part
    const start = minutesOf(item.time), offsets = offsetsNow(item, alerts), rings = offsets.map(offset => ((start - offset) % 1440 + 1440) % 1440), untrue = times.filter(time => !rings.includes(time))
    if (!untrue.length) return part
    // Esas horas las dijo la persona: se dejan puestas, y lo que se le contestó queda siendo verdad.
    if (item.id && untrue.every(time => saysClock(message, hhmm(time))) && times.every(time => time <= start)) { edit ||= { id: item.id, offsets: [...new Set(times.map(time => start - time))].sort((left, right) => right - left) }; return part }
    const now = minutesOf(context.currentTime24) ?? -1, still = [...new Set(offsets)].sort((left, right) => right - left).filter(offset => item.date > context.todayISO || start - offset > now)
    const name = `«${String(item.title).slice(0, 60)}»`, clock = offset => hhmm(((start - offset) % 1440 + 1440) % 1440)
    return `${still.length ? `${name} te avisa ${dayWords(item.date, context)} ${still.length > 1 ? `${still.slice(0, -1).map(offset => `a las ${clock(offset)}`).join(', ')} y a las ${clock(still.at(-1))}` : `a las ${clock(still[0])}`}` : `${name} no tiene un aviso por sonar`}.${/\s*$/.exec(part)[0]}`
  })
  return { text: told.join('').trim() || value, edit }
}
