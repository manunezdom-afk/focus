// Pasada la medianoche y antes de dormir, «mañana» es el día que viene al despertar, que por calendario ya empezó. A las 00:40,
// «mañana despiértame a las 8» quedaba para el día subsiguiente: la alarma no sonaba cuando la persona la esperaba.
import { addCivilDays, buildDateContext } from './dateContext.js'
import { leftUndone, names } from './doneAsk.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const NAMES = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado']
const weekday = iso => NAMES[new Date(`${iso}T12:00:00Z`).getUTCDay()]
const days = 'domingo|lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado'
const isLate = context => /^0[0-4]:/.test(context?.currentTime24 || '')
// «En la mañana», «cada mañana», «a media mañana» y «hasta mañana» no son un día.
const TOMORROW = new RegExp(`(?<![\\wáéíóúñ])(?<!(?:\\bla|\\buna|\\bcada|\\bmedia|\\bbuena|\\bhasta|\\bvemos|\\btoda) )(pasado )?ma[nñ]ana(?![\\wáéíóúñ])( +(?:mismo +)?(?:(?:el +)?(${days})(?: +(\\d{1,2})\\b)?|(?:el +)?(\\d{1,2})(?! *(?::|\\.\\d|[ap]\\.? ?m|hrs?\\b|horas?\\b|y (?:media|cuarto)|de la |\\d))))?`, 'gi')
// «El martes a las 10», cuando el martes acaba de empezar. «Los martes», «el martes 5» o «el próximo martes» dicen otra cosa.
const THIS_DAY = new RegExp(`(?<![\\wáéíóúñ])(?<!(?:pr[oó]ximo|otro|siguiente|cada) )(?:(para|pa) )?(?:el|este) (${days})(?![\\wáéíóúñ])(?! *(?:\\d|,? *(?:y|o|e|al?) +(?:el +)?(?:${days})|que viene|pr[oó]xim|siguiente|subsiguiente|de la (?:otra|pr[oó]xima|semana)))`, 'gi')

// «Hoy no alcancé a ir al banco», «¿qué hice hoy?», a las 00:30: contado en pasado, «hoy» es el día que acaba de terminar. Con lo del
// calendario, «hoy fui al dentista» marcaba como hecho el de esa tarde.
const WENT = /^(?:fui|fuimos|hice|hicimos|tuve|tuvimos|estuve|estuvimos|estuvo|pude|pudimos|anduve|vine|puse|quise|dije|traje|fue|sali|comi|corri|alcance|logre|termine|complete|llegue|trabaje|estudie|entrene|avance)$/
const wentBy = word => WENT.test(norm(word)) || /[éíó]$/.test(word) && !/(?:[aeidr]r[éí]|^(?:así|aquí|allí|ahí|sí|mí|qué|porqué|café|bebé|josé|comité|esté))$/.test(word)
const BY_ITSELF = /^(?:hice|hicimos|fui|fuimos|fue|tuve|tuvimos|estuve|estuvo|pude|pudimos|alcance|logre|avance|termine|complete|falto|quedo|salio|paso)$/
const LITTLE = /^(?:ya|no|me|nos|te|se|le|les|lo|la|los|las|si|recien|tampoco|tambien|casi|solo|al|final|por|fin|igual|nunca|yo|el|mi|mis|un|una|unos|unas)$/
const spokenDays = days.split('|').map(day => norm(day.replace(/\[(.).\]/g, '$1')))
function justEnded(text, today) {
  // «¿Cómo estuvo mi día?» también es del que terminó.
  const source = String(text).normalize('NFC').replace(/(?<!\p{L})(?:(?:estuvo|fue|sali[oó]|result[oó]) (?:mi|el)|me fue en el) d[ií]a(?!\p{L}| (?:de|del|en|a|que)(?!\p{L}))/giu, '$& de ayer')
  return source.replace(/[^,.;:!?¿¡\n]+[?]?/g, clause => {
    const words = [...clause.matchAll(/[\p{L}\p{N}:]+/gu)], asks = /[?]$/.test(clause) || /^\W*(?:que|cuant[oa]s?|como|cual(?:es)?|donde|con quien|a que hora)\b/.test(norm(clause))
    const at = words.findIndex(({ 0: word }) => norm(word) === 'hoy')
    if (at < 0 || words.filter(({ 0: word }) => norm(word) === 'hoy').length > 1) return clause
    const plain = words.map(({ 0: word }) => norm(word)), before = plain[at - 1] || '', after = plain[at + 1] || ''
    // «Para hoy» y «que hoy termine» son lo que viene; «hoy martes» dice cuál es. «Todo lo de hoy» sí es lo de ese día.
    const whole = before === 'de' && /^(?:lo|tareas|cosas|pendientes)$/.test(plain[at - 2] || '')
    if (/^(?:para|pa|desde|hasta|que|ojala)$/.test(before) || before === 'de' && !whole || after === norm(weekday(today)) || /^\d+$/.test(after)) return clause
    let next = at + 1
    if (/^(?:a|en)$/.test(plain[next] || '') && /^las?$/.test(plain[next + 1] || '')) { next += 3; while (/^(?:y|media|cuarto|de|en|por|la|manana|tarde|noche|\d+|am|pm)$/.test(plain[next] || '')) next++ }
    const first = plain.slice(next).findIndex((word, index, rest) => !LITTLE.test(word) && !(index > 0 && /^(?:el|la|los|las|mi|mis|un|una)$/.test(rest[index - 1])) && !/^(?:con|de|del)$/.test(word) && !/^(?:con|de|del)$/.test(rest[index - 1] || ''))
    const told = first >= 0 && next + first - at <= 9 && wentBy(words[next + first][0])
      || words.slice(0, at).some(({ 0: word }) => asks ? wentBy(word) || /^(?:falto|quedo|salio|paso)$/.test(norm(word)) && plain.includes('me') : BY_ITSELF.test(norm(word)) && (wentBy(word)))
    if (!told) return clause
    const { index, 0: said } = words[at]
    return `${clause.slice(0, index)}${said[0] === 'H' ? 'Ayer' : 'ayer'}${clause.slice(index + said.length)}`
  })
}
/** Lo mismo que escribió, con el día de calendario del que habla. */
function byCalendar(text, today, { keeps = () => false } = {}) {
  const past = justEnded(text, today)
  let changed = past !== String(text).normalize('NFC'), tomorrow = false
  const swap = (word) => { changed = true; return word }
  const out = past.replace(TOMORROW, (whole, after, tail = '', name, dated, number, at, all) => {
    const far = after ? 2 : 1, real = addCivilDays(today, far - 1), said = addCivilDays(today, far), day = Number(dated || number)
    // «Mañana miércoles», «mañana 30»: dijo cuál es.
    if (name ? norm(name) !== norm(weekday(real)) : number && day === Number(said.slice(8))) return whole
    if (keeps(String(all).slice(0, at), said)) return whole
    tomorrow = true
    // «Pasado mañana» va con su nombre: «mañana» a esta hora es justo lo que se confunde.
    return swap(after ? name || number ? tail.trim() : `el ${weekday(real)}` : `hoy${tail}`)
  })
  return { text: out.replace(THIS_DAY, (whole, to, name) => norm(name) === norm(weekday(today)) ? swap(`${to ? `${to} ` : ''}hoy`) : whole), changed, tomorrow }
}
/** «Quedó mañana a las 8:00», «mañana miércoles 30»: Focus habla del día siguiente del calendario. «Hablamos mañana» no dice cuál. */
const meansNext = (text, { tomorrow }, isToday = () => false) => String(text || '').split(/(?<=[.!?])\s+|\n/).some(part => [...part.matchAll(TOMORROW)].some(([, after, , name, dated, number]) => {
  if (after) return false
  if (name || number) return name ? norm(name) === norm(weekday(tomorrow)) : Number(dated || number) === Number(tomorrow.slice(8))
  const hours = [...part.matchAll(/\b(\d{1,2}):(\d{2})\b/g)].map(([, hour, minute]) => `${hour.padStart(2, '0')}:${minute}`)
  return (hours.length > 0 || /«/.test(part)) && !(hours.length && hours.every(isToday))
}))

/** Lo que escribió otra noche, o hace un rato, leído igual que cuando lo escribió. */
export function asSaidAtNight(history = [], tz) {
  // Desde que esa noche Focus dice «mañana» por el día siguiente del calendario, los dos hablan de ese.
  let agreed = null
  return history.map((item, index) => {
    if (!Number.isFinite(item?.at) || typeof item.content !== 'string') return item
    const then = buildDateContext(item.at, tz)
    if (!isLate(then)) return item
    if (item.role !== 'user') { if (meansNext(item.content, then)) agreed = then.todayISO; return item }
    const end = history.findIndex((other, at) => at > index && other?.role === 'user'), answer = history.slice(index + 1, end < 0 ? undefined : end)
    if (agreed === then.todayISO || answer.some(other => other?.role === 'assistant' && meansNext(other.content, then))) return item
    const { text, changed } = byCalendar(item.content, then.todayISO)
    return changed ? { ...item, content: text } : item
  })
}

/** El mensaje de ahora, si es de madrugada y habla de «mañana». `null`: se lee como está. */
// Con el verbo entero: «pastilla» empieza como «pasar», y «¿qué me queda para mañana?» se leía como cambiarla de día.
const MOVES = '(?:pas(?:a|e|en|o|amos|emos|ar)|muev[a-z]*?|mov[a-z]*?|corr(?:e|er|amos|emos|o)|atras[a-z]*?|posterg[a-z]*?|aplaz[a-z]*?|cambi[a-z]*?)(?:me|te|nos)?'
export function beforeSleeping({ message, history = [], events = [], tasks = [] }, context) {
  if (!isLate(context)) return null
  const today = context.todayISO, now = context.currentTime24
  const at = item => { const [, hour, minute, half] = /^(\d{1,2}):(\d{2})\s*([AP]M)?/i.exec(String(item?.time || '').trim()) || []; return hour === undefined ? null : `${String(Number(hour) % 12 + (half ? /p/i.test(half) ? 12 : 0 : Number(hour) >= 12 ? 12 : 0)).padStart(2, '0')}:${minute}` }
  // Ya sonó su despertador: ya durmió.
  if (events.some(event => event?.date === today && at(event) !== null && at(event) <= now && (event.alarm || /^(?:despert|levant)/.test(norm(event.title))))) return null
  const tonight = history.filter(item => Number.isFinite(item?.at) && buildDateContext(item.at, context.tz).todayISO === today)
  // Esta misma noche Focus ya dijo «mañana» por el día siguiente: se habla de ese. «Mañana suena a las 8:00», y suena hoy, no.
  const only = hour => [...events, ...tasks].some(item => item?.date === today && at(item) === hour) && ![...events, ...tasks].some(item => item?.date === context.tomorrow && at(item) === hour)
  if (tonight.some(item => item.role === 'assistant' && meansNext(item.content, context, only))) return null
  // «El almuerzo de mañana», y el único almuerzo es el del día siguiente: es ese.
  const on = day => [...events, ...tasks].filter(item => item?.date === day && !item.done), said = norm(message), named = day => on(day).some(item => names(item.title || item.label, said))
  // «El dentista pásalo para mañana», y ya es hoy: «mañana» es el día siguiente. Igual «no, para mañana», cuando Focus acaba de decir «quedó hoy».
  const answered = tonight.slice(tonight.findLastIndex(item => item.role === 'user') + 1).map(item => norm(item.content)).join(' '), justToday = /\bhoy\b/.test(answered) && on(today).some(item => answered.includes(`«${norm(item.title || item.label)}»`))
  const elsewhere = before => new RegExp(`\\b${MOVES}(?:l[oa]s?)?\\b[^.;]*\\b(?:para|pa|a|al) *(?:el )?$`).test(norm(before)) && named(today)
    || justToday && new RegExp(`\\b(?:${MOVES}|dej[a-z]*?|pon(?:er|ga|me)?)l[oa]s?\\b[^.;]*$`).test(norm(before)) || justToday && /(?:\b(?:mejor|era|eran|sino|en vez|no)\b)[^.;]*$/.test(norm(before))
  const { text, changed, tomorrow } = byCalendar(message, today, { keeps: (before, day) => elsewhere(before) || /\bde +$/i.test(before) && (named(day) ? !named(today) : !named(today) && on(day).length > 0 && !on(today).length) })
  return changed ? { message: text, saidTomorrow: tomorrow } : null
}

const named = iso => `${weekday(iso)} ${Number(iso.slice(8))}`
export const nightNote = ({ todayISO, tomorrow, currentTime24 }, saidTomorrow = true) => ` Son las ${currentTime24} y ya empezó el ${named(todayISO)}${saidTomorrow ? ': la persona todavía no duerme y llamaba «mañana» al día que viene al despertar' : ''}. Su mensaje ya está corregido: «hoy» es ${named(todayISO)} (${todayISO}) y «el ${weekday(tomorrow)}», ${tomorrow}.${saidTomorrow ? ' «A las 9», «a las 11», sin más, son de la mañana, salvo algo de noche como una cena.' : ''} Al contestar nombra el día («hoy ${named(todayISO)}»), sin explicarle esto.`

const minutes = time => { const [, hour, minute, half] = /^(\d{1,2}):(\d{2})\s*([AP]M)?/i.exec(String(time || '').trim()) || []; return hour === undefined ? null : (Number(hour) % 12 + (half ? /p/i.test(half) ? 12 : 0 : Number(hour) >= 12 ? 12 : 0)) * 60 + Number(minute) }
const clock = total => `${String(Math.floor(total / 60)).padStart(2, '0')}:${String(total % 60).padStart(2, '0')}`
/** Lo de anoche que ya no sigue. La app lo manda de madrugada desde la build 122. */
export function lastNightEvents(events = [], context) {
  if (!isLate(context)) return []
  const day = addCivilDays(context.todayISO, -1), now = minutes(context.currentTime24)
  return events.filter(event => {
    if (event?.date !== day || event.done || event.completed || event.cancelled) return false
    const from = minutes(event.time), to = minutes(event.endTime)
    return from !== null && !(to !== null && to < from && now < to)
  })
}
/** Habla de anoche, o cuenta que no lo hizo. Si no, «el ensayo» es el que viene. */
export const speaksOfLastNight = (message, event, context) => new RegExp(`\\b(?:anoche|ayer|recien|hace (?:un )?rato|${norm(weekday(addCivilDays(context.todayISO, -1)))})\\b`).test(norm(message)) || leftUndone(event, message)
/**
 * «Cancela el ensayo» o «el ensayo pásalo a las 8», a las 00:30: el de anoche ya pasó, y habla del que viene. Si no hay otro, moverlo
 * a una hora es la próxima vez que den, y no anoche.
 */
export function asUpcoming(action, message, { events = [], context }) {
  const past = /^(?:edit|delete)_event$/.test(action?.type || '') ? lastNightEvents(events, context).find(event => event.id === action.targetEventId) : null
  if (!past || speaksOfLastNight(message, past, context)) return action
  const same = event => norm(event?.title).trim() === norm(past.title).trim(), dateISO = action.dateISO === past.date ? null : action.dateISO
  const [next] = events.filter(event => event?.id && event.date >= context.todayISO && !event.done && !event.completed && !event.cancelled && same(event)).sort((a, b) => a.date === b.date ? (minutes(a.time) ?? 0) - (minutes(b.time) ?? 0) : a.date < b.date ? -1 : 1)
  if (next) return { ...action, targetEventId: next.id, dateISO }
  return action.type === 'edit_event' && action.time && !dateISO ? { ...action, dateISO: (minutes(action.time) ?? 0) > minutes(context.currentTime24) ? context.todayISO : context.tomorrow } : action
}
/** Quién no se ha acostado todavía habla de eso como de «hoy»: la IA tiene que saber que es de ayer, y qué quedó sin marcar. */
export function lastNightNote({ message = '', events = [], tasks = [], alerts = null }, context) {
  const list = lastNightEvents(events, context), day = isLate(context) ? addCivilDays(context.todayISO, -1) : null
  const owed = list.length && /\b(?:ayer|anoche|pendient\w*|qued\w*|falt\w*)\b/.test(norm(message)) ? tasks.filter(task => task?.date === day && !task.done).slice(0, 6) : []
  return list.length ? ` De anoche (ayer ${named(addCivilDays(context.todayISO, -1))}, no son de hoy): ${list.slice(0, 8).map(event => `«${String(event.title).slice(0, 60)}» ${clock(minutes(event.time))}, ${alerts?.reminders?.includes(event.id) ? 'un aviso que quedó pendiente, sin marcar como hecho' : 'ya pasó'}`).join('; ')}.${owed.length ? ` También quedaron sin hacer las tareas de ayer: ${owed.map(task => `«${String(task.label).slice(0, 60)}»`).join(', ')}.` : ''} Si cuenta que lo hizo, o lo quiere para otra hora, es eso. Si pide cambiar o borrar algo que se repite, es lo que viene.` : ''
}

/** Una alarma guardada de madrugada para «mañana» dice siempre qué día suena: si no era ese, todavía está a tiempo. */
export function tellsAlarmDay(answer, context) {
  if (!isLate(context)) return answer
  const rings = [...(answer?.actions || []), ...(answer?.proposed_actions || [])].some(({ event, updates } = {}) => (event?.alarm || updates?.alarm) && (event?.date || updates?.date) === context.tomorrow)
  const said = `Suena el ${named(context.tomorrow)}.`
  return rings && !String(answer.follow_up_question || '').includes(named(context.tomorrow)) ? { ...answer, follow_up_question: [said, answer.follow_up_question].filter(Boolean).join(' ') } : answer
}
/** Al guardar algo así, le dice qué día quedó. Una vez basta. */
export function tellsWhichDay(answer, { history = [] }, { todayISO, tomorrow }) {
  const list = [...(answer?.actions || []), ...(answer?.proposed_actions || [])], lead = `Ya es ${named(todayISO)}`
  const falls = day => list.some(({ event, updates, task, recurrence } = {}) => [event?.date, updates?.date, updates?.dueDate, task?.date, task?.dueDate, recurrence?.startDate].includes(day))
  const now = falls(todayISO), next = falls(tomorrow)
  if (!now && !next || history.some(item => item?.role === 'assistant' && String(item.content || '').includes(lead))) return answer
  const said = !next ? `${lead}, así que ${answer.proposed_actions?.length ? 'va' : 'quedó'} para hoy. Si era para el ${weekday(tomorrow)}, dime.`
    : now ? `${lead}: «hoy» es el ${weekday(todayISO)} y «mañana», el ${named(tomorrow)}.` : `${lead}, así que «mañana» es el ${named(tomorrow)}.`
  return { ...answer, follow_up_question: [said, answer.follow_up_question].filter(Boolean).join(' ') }
}
