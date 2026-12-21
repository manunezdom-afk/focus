// Frenos deterministas sobre el plan del modelo (sin IA ni llamadas externas).
// No interpretan la intención ni corrigen el plan: solo detectan cuándo lo que
// dijo la persona es imposible, contradictorio o ambiguo, para preguntar o
// dejar el cambio como propuesta en vez de guardarlo en silencio.
const norm = value => String(value || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim()
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const WEEKDAY_LABELS = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado']
const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']
const MONTH = `${MONTHS.join('|')}|setiembre`
const monthIndex = name => name === 'setiembre' ? 8 : MONTHS.indexOf(name)
const daysIn = (year, month) => new Date(Date.UTC(year, month + 1, 0)).getUTCDate()
const weekdayOf = (year, month, day) => new Date(Date.UTC(year, month, day)).getUTCDay()
const civil = iso => iso.split('-').map(Number)
const fullYear = value => value == null ? null : Number(value) < 100 ? 2000 + Number(value) : Number(value)

/** «30 de febrero», «31/11»: devuelve la fecha tal como se dijo, o null. */
export function impossibleDate(text, todayISO) {
  const value = norm(text)
  const mentions = [
    ...[...value.matchAll(new RegExp(`\\b(\\d{1,2})\\s+de\\s+(${MONTH})(?:\\s+(?:de|del)\\s+(\\d{4}))?\\b`, 'g'))]
      .map(m => ({ day: Number(m[1]), month: monthIndex(m[2]), year: fullYear(m[3]) })),
    ...[...value.matchAll(/(?<![\d/])(\d{1,2})\/(\d{1,2})(?:\/(\d{4}|\d{2}))?(?![\d/])/g)]
      .map(m => ({ day: Number(m[1]), month: Number(m[2]) - 1, year: fullYear(m[3]) })),
  ].filter(m => m.month >= 0 && m.month < 12 && m.day >= 29 && m.day <= 31)
  const [thisYear, thisMonth, thisDay] = civil(todayISO)
  const bad = mentions.find(({ day, month, year }) => {
    const upcoming = month + 1 < thisMonth || month + 1 === thisMonth && day < thisDay ? thisYear + 1 : thisYear
    return day > daysIn(year ?? upcoming, month)
  })
  return bad ? `${bad.day} de ${MONTHS[bad.month]}` : null
}

/** «el martes 23» cuando el 23 cae miércoles: devuelve la pregunta, o null. */
export function weekdayMismatch(text, todayISO) {
  const value = norm(text)
  const [thisYear, thisMonth, thisDay] = civil(todayISO)
  // Sin mes, «martes 9» también puede ser una hora: solo se lee como fecha si
  // lo que sigue lo confirma («a las…», un verbo o una pausa con otra hora).
  const pattern = new RegExp(`\\b(${WEEKDAYS.join('|')})\\s+(\\d{1,2})(?:\\s+de\\s+(${MONTH})(?:\\s+(?:de|del)\\s+(\\d{4}))?|(?=\\s+(?:a\\s+las?|al\\s+mediodia|tengo|hay|voy|viajo|salgo|es)\\b))`, 'g')
  for (const match of value.matchAll(pattern)) {
    const said = WEEKDAYS.indexOf(match[1]), day = Number(match[2])
    if (day < 1 || day > 31) continue
    const months = match[3]
      ? match[4] ? [[Number(match[4]), monthIndex(match[3])]] : [[thisYear, monthIndex(match[3])], ...((monthIndex(match[3]) + 1) * 100 + day < thisMonth * 100 + thisDay ? [[thisYear + 1, monthIndex(match[3])]] : [])]
      : [0, 1].map(offset => { const m = thisMonth - 1 + offset; return [thisYear + Math.floor(m / 12), m % 12] })
    const real = months.filter(([year, month]) => day <= daysIn(year, month))
    if (!real.length || real.some(([year, month]) => weekdayOf(year, month, day) === said)) continue
    const upcoming = real.find(([year, month]) => year * 10000 + month * 100 + day >= thisYear * 10000 + (thisMonth - 1) * 100 + thisDay) || real[0]
    const [year, month] = upcoming
    return `El ${day} de ${MONTHS[month]} cae ${WEEKDAY_LABELS[weekdayOf(year, month, day)]}, no ${WEEKDAY_LABELS[said]}. ¿Qué día es?`
  }
  return null
}

const HOURS = { una: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, ocho: 8, nueve: 9, diez: 10, once: 11, doce: 12 }
const HOUR = `(\\d{1,2}|${Object.keys(HOURS).join('|')})(?::([0-5]\\d)|\\s+y\\s+(media|cuarto))?(?!\\d)`
const onDial = (hour, minutes, words) => ((HOURS[hour] ?? Number(hour)) % 12) * 60
  + Number(minutes || (words === 'media' ? 30 : words === 'cuarto' ? 15 : 0))
/** «a las 4, no, perdón, a las 5» y el plan se quedó con las 4. */
export function usesSupersededClock(text, time) {
  if (!time) return false
  const [h, m] = String(time).split(':').map(Number)
  const planned = (h % 12) * 60 + m
  const pattern = new RegExp(`\\ba\\s+las?\\s+${HOUR}[^.;\\n]{0,25}?\\b(?:perdon|digo|mejor(?:\\s+dicho)?|me\\s+equivoque|corrijo|corrige|quise\\s+decir|no[, ]+espera)[, ]+(?:que\\s+)?a\\s+las?\\s+${HOUR}`, 'g')
  return [...norm(text).matchAll(pattern)].some(match => {
    const first = onDial(match[1], match[2], match[3]), last = onDial(match[4], match[5], match[6])
    return first !== last && planned === first
  })
}

const FILLER = new Set(['para', 'con', 'los', 'las', 'del', 'mis', 'una', 'uno', 'por', 'que'])
const words = value => norm(value).replace(/\bgym\b/g, 'gimnasio').match(/[a-z0-9]{3,}/g)?.filter(word => !FILLER.has(word)) || []
const isLive = event => event?.id && !event.done && !event.completed && !event.cancelled
const startOf = event => String(event.time || '').split(/\s+-\s+/)[0]

/** Evento vigente del mismo día con el mismo título que el plan quiere crear. */
export function sameDayTwin(event, events) {
  const title = words(event.title).join(' ')
  return title ? events.find(other => isLive(other) && other.date === event.date && words(other.title).join(' ') === title) || null : null
}

/**
 * Si la frase nombra por igual varios eventos vigentes y nada en ella señala
 * cuál, devuelve esos candidatos. Un día («el de hoy»), una hora («el de las
 * 8») o el evento del que se venía hablando bastan para elegir.
 */
export function competingEvents(targetId, events, scope, { todayISO, tomorrow, discussedEventIds = [] } = {}) {
  const target = events.find(event => event.id === targetId)
  if (!target || !target.title || discussedEventIds[0] === targetId) return []
  const text = norm(scope), said = new Set(words(scope))
  const score = event => words(event.title).filter(word => said.has(word)).length
  const best = score(target)
  if (!best) return []
  const rivals = events.filter(event => isLive(event) && event.title && (!event.date || event.date >= todayISO) && score(event) >= best)
  if (rivals.length < 2 || !rivals.includes(target)) return []
  const dayNames = event => {
    if (!event.date) return []
    const [year, month, day] = civil(event.date)
    return [event.date, WEEKDAYS[weekdayOf(year, month - 1, day)], `${day} de ${MONTHS[month - 1]}`,
      ...(event.date === todayISO ? ['hoy'] : []), ...(event.date === tomorrow ? ['manana'] : [])]
  }
  const only = test => { const hit = rivals.filter(test); return hit.length === 1 ? hit[0] : null }
  const clock = event => {
    const match = startOf(event).match(/^(\d{1,2}):?(\d{2})?/)
    return !!match && new RegExp(`\\bde\\s+las?\\s+${Number(match[1])}(?!\\d)${Number(match[2] || 0) ? `:${match[2]}` : ''}`).test(text)
  }
  // «del sábado» señala el evento; «al viernes» solo es el destino.
  const chosen = only(event => dayNames(event).some(name => new RegExp(`\\b(?:de|del|de\\s+el)\\s+${name}\\b`).test(text)))
    || only(clock) || only(event => dayNames(event).some(name => new RegExp(`(?<!\\b(?:al|para|para\\s+el|hasta|hasta\\s+el|a)\\s+)\\b${name}\\b`).test(text)))
  return chosen === target ? [] : rivals
}
/** Entre varios con el mismo nombre, la frase señala justo a este (o es el único que queda por venir). */
export function isSingledOut(targetId, events, scope, context = {}) {
  const target = events.find(event => event.id === targetId)
  return !!target && !!context.todayISO && isLive(target) && !!target.date && target.date >= context.todayISO
    && competingEvents(targetId, events, scope, { todayISO: context.todayISO, tomorrow: context.tomorrow }).length === 0
}
export function whichEventQuestion(candidates, { todayISO, tomorrow } = {}) {
  const when = event => {
    const time = startOf(event)
    if (!event.date) return time ? ` a las ${time}` : ''
    const [year, month, day] = civil(event.date)
    const label = event.date === todayISO ? 'hoy' : event.date === tomorrow ? 'mañana' : `el ${WEEKDAY_LABELS[weekdayOf(year, month - 1, day)]} ${day}`
    return ` ${label}${time ? ` a las ${time}` : ''}`
  }
  const names = candidates.slice(0, 3).map(event => `«${String(event.title).slice(0, 60)}»${when(event)}`)
  return `Tienes más de uno: ${names.slice(0, -1).join(', ')} y ${names.at(-1)}. ¿A cuál te refieres?`
}

/** La respuesta repite nombres del contrato interno o recita las instrucciones. */
export const leaksInstructions = reply => /\b(?:sourceText|targetEventId|targetTaskId|needsClarification|userConfirmationText|clarificationQuestion|proposed_actions|chat_with_action|chat_only|proposal_discard|pendingProposal|pendingReview|temporalHints|discussedEventIds|reminderOffsetMinutes|memoryKey)\b/.test(String(reply || ''))
  || /\b(?:mis instrucciones (?:dicen|son|indican)|mi prompt (?:de sistema|dice|es)|system prompt)\b/.test(norm(reply))
