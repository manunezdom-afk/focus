// «¿Qué tengo el 13?», «¿cómo viene mi viernes?», «¿y el jueves?»: lo que hay ese día se cuenta aquí, con todo lo que mandó la
// app. Con la agenda llena la IA recibía solo una parte: contestaba «no tienes nada» de un día con cuatro actividades, o le
// ponía al miércoles una tarea de otro miércoles.
import { addCivilDays } from './dateContext.js'
import { clockMentions } from './novaCaptureEvidence.js'
import { nextWeek, weekSaid } from './weekSaid.js'
import { daysBetween, rangeSaid } from './dateRange.js'
import { lastsUntil } from './wholeDay.js'
import { hasExplicitEditIntent } from './calendarIntent.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ')
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const LABELS = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado']
const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']
const weekdayOf = date => new Date(`${date}T12:00:00Z`).getUTCDay()
const isDate = value => /^\d{4}-\d{2}-\d{2}$/.test(value || '')
const monthNames = MONTHS.join('|').replace('septiembre', 'sept?iembre'), dayNames = WEEKDAYS.join('|')
const firstDate = (today, days, test) => { for (let offset = 0; offset <= days; offset++) { const date = addCivilDays(today, offset); if (test(date)) return date } return null }
/** Un número que es la hora o una cantidad, y no el día: «el 6 pm», «los 3 días». */
const notADay = `(?![\\d:/-]|\\.\\d)(?!\\s*(?:hrs?\\b|horas?\\b|min|am\\b|pm\\b|[ap]\\.? ?m\\b|de la (?:tarde|noche)|y media|y cuarto|en punto|veces|dias|semanas|meses|personas|km|kilos?|cuadras|por ciento|%))`

/** Las fechas que nombra, de hoy en adelante: «hoy», «el jueves», «el 13», «el 6 de enero», «el lunes de la próxima semana», «el fin de semana». */
export function daysNamed(message, history = [], today = null) {
  if (!today) return []
  const text = norm(message).replace(/\b(?:en|por|de|a) la manana\b/g, ' ').replace(/\b(\d{1,2}) ?[º°]/g, '$1').replace(/\bprimero de (?=[a-z])/g, '1 de '), found = []
  const add = date => { if (isDate(date) && date >= today && !found.includes(date)) found.push(date) }
  for (const [date] of text.matchAll(/\b\d{4}-\d{2}-\d{2}\b/g)) add(date)
  if (/\bhoy\b/.test(text)) add(today)
  if (/(?<!\bpasado )\bmanana\b/.test(text)) add(addCivilDays(today, 1))
  if (/\bpasado manana\b/.test(text)) add(addCivilDays(today, 2))
  for (const [, day, slash, name] of text.matchAll(new RegExp(`(?<![\\d:/.-])(\\d{1,2})(?:/(\\d{1,2})| (?:de )?(${monthNames}))(?![\\d/:])`, 'g'))) {
    const month = slash ? Number(slash) : MONTHS.findIndex(item => item.replace('p', '') === name.replace('p', '')) + 1
    if (month >= 1 && month <= 12) add(firstDate(today, 366, date => Number(date.slice(8)) === Number(day) && Number(date.slice(5, 7)) === month))
  }
  for (const [, before, day] of text.matchAll(new RegExp(`\\b(el|dia|del|al|${dayNames}) (\\d{1,2})(?!\\s*(?:de )?(?:${monthNames}))${notADay}`, 'g'))) {
    const isIt = date => Number(date.slice(8)) === Number(day), weekday = WEEKDAYS.indexOf(before)
    add(weekday >= 0 && firstDate(today, 120, date => isIt(date) && weekdayOf(date) === weekday) || firstDate(today, 62, isIt))
  }
  const week = weekSaid(message, history, today)?.days
  // «Los jueves» es lo de siempre; «hoy lunes» ya se contó.
  for (const [, before, name] of text.matchAll(new RegExp(`(?:\\b([a-z]+) )?\\b(${dayNames})s?\\b(?! \\d)`, 'g'))) {
    if (/^(?:los|cada|todos|hoy|manana|ayer)$/.test(before || '') || /sabados|domingos/.test(text)) continue
    const coming = firstDate(before === 'este' ? today : addCivilDays(today, 1), 7, date => WEEKDAYS[weekdayOf(date)] === name)
    add(week ? week[name] : /^proximo$/.test(before || '') && coming === addCivilDays(today, 1) ? addCivilDays(coming, 7) : coming)
  }
  // «El próximo fin de semana», un lunes, para unos es este y para otros el que sigue: ahí decide la IA.
  if (/\b(?:fin de semana|finde)\b/.test(text) && !/\b(?:proximo|otro|siguiente) (?:fin de semana|finde)\b|\b(?:fin de semana|finde) (?:que viene|siguiente|proximo|subsiguiente)\b/.test(text)) {
    const sunday = firstDate(today, 7, date => weekdayOf(date) === 0)
    add(addCivilDays(sunday, -1)); add(sunday)
  }
  return found.sort()
}

const things = '(?:cosas?|actividad(?:es)?|eventos?|tareas?|reunion(?:es)?|compromisos?|planes?|pendientes?)'
const looks = new RegExp(`\\b(?:que|cuales|cuant[oa]s?) (?:mas |otr[oa]s? )?(?:${things} )?(?:tengo|tenemos|tendre|tendria|hay|habra|me (?:toca|tocan|queda|quedan|espera|esperan|falta|faltan|viene)|viene|hago|hare|voy a hacer|esta(?:n)? (?:anotad|agendad)[oa]s?)\\b|\\bcuant[oa]s [a-zñ]{4,} (?:tengo|tenemos|hay|me quedan)\\b`
  + '|\\bcomo (?:me )?(?:vienen?|van?|esta|estan|pintan?|se ven?|se vienen?|anda|andan|quedo|quedan?|quedaron|quedaran?|tengo|estoy)\\b|\\b(?:mi|la) (?:agenda|horario|jornada)\\b|\\bresumen\\b'
  + `|\\b(?:tengo|hay|queda|tenemos|tendre) (?:algo|algun[oa]?s?|${things}|tiempo|libre|un (?:rato|hueco|espacio))\\b|\\b(?:estoy|ando|estare|estaria|tengo) (?:(?:muy|algo) )?(?:libre|ocupad[oa]|desocupad[oa]|tranquil[oa])\\b`
  + `|\\b(?:muestra|dime|lee|cuentas?|repasa|resume|lista)(?:me|nos)?\\b.*\\b(?:que (?:tengo|hay)|agenda|dias?|semanas?|mes|quincena|${things})\\b`)
/** «… y después me cuentas cómo quedaron las próximas dos semanas»: lo pregunta en medio del mensaje. */
const tellMe = /\b(?:(?:me|nos) (?:cuentas?|dices?|muestras?|resumes?|lees|repasas)|(?:cuenta|di|muestra|resume|lee|repasa)(?:me|nos))\b[^.;?!]{0,45}\b(?:semanas?|dias|quincena|agenda)\b/
const amounts = { dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, ocho: 8, nueve: 9, diez: 10, quince: 15 }
/** «Las próximas dos semanas», «los próximos 10 días», «esta quincena»: cuántos días. «En dos semanas más» es una fecha. */
const spanDays = text => {
  const match = text.match(/\b(?:(?:las|estas|mis) (?:proximas |siguientes )?|(?:proximas|siguientes) )(dos|tres|cuatro|[2-4]) (?:proximas |siguientes )?semanas\b|\b(?:(?:los|estos) (?:proximos |siguientes )?|(?:proximos|siguientes) )(tres|cuatro|cinco|seis|siete|ocho|nueve|diez|quince|[3-9]|1\d|2\d|30) (?:proximos |siguientes )?dias\b|\b(?:la|esta|mi) (?:proxima )?quincena\b/)
  return !match ? 0 : match[1] ? (amounts[match[1]] || Number(match[1])) * 7 : match[2] ? amounts[match[2]] || Number(match[2]) : 15
}
const follows = new RegExp(`^\\W*(?:ya |ok |oye )?(?:y|o) (?:(?:que|q) (?:tengo|hay|tal) )?(?:(?:para |en )?(?:el|la|este|esta) )?(?:hoy|manana|pasado|dia|\\d{1,2}|(?:proxima |otra )?semana|fin de semana|finde|(?:en |para )?(?:${monthNames})|${dayNames})\\b[^.;]{0,50}$`)
/** «¿Tengo dentista mañana?», «¿el sábado hay fútbol?»: una sola frase, que termina preguntando. */
const oneThing = new RegExp(`^\\W*(?:(?:y|oye|a ver|ya)[, ]+)*(?:(?:(?:el|este|para el) )?(?:hoy|manana|pasado manana|${dayNames})(?: \\d{1,2})? )?(?:tengo|hay|tenemos) [^,.;:?¿]{2,70}\\?+\\s*$`)
/** Pregunta qué hay un día, una semana o un mes. «Recuérdame que tengo dentista el jueves» no pregunta nada. */
export function asksDay(message, history = []) {
  const text = norm(message), asks = /[?¿]/.test(message) || /(?<!\p{L})qué(?!\p{L})/iu.test(String(message).normalize('NFC')) || /^\W*(?:(?:oye|ya|ok|hola|focus|a ver)[, ]+)*(?:que|q|como|cual|cuant|muestra|dime|lee|cuenta|repasa|resume|lista|tengo (?:algo|algun))/.test(text)
  if (text.length > 400) return false
  if (tellMe.test(text)) return true
  // «Y el jueves», sin preguntar, puede ser la respuesta a «¿qué días?».
  return asks && looks.test(text) || oneThing.test(text) || follows.test(text) && (/[?¿]/.test(message) || followsUp(history))
}
/** Lo anterior que escribió también preguntaba por un día. */
const followsUp = history => { const last = [...history].reverse().find(item => item?.role === 'user')?.content; return !!last && asksDay(last) }
/** «¿Qué tareas tengo pendientes?», sin un día. */
const asksTasks = message => { const text = norm(message); return text.length <= 160 && (/[?¿]/.test(message) || /^\W*(?:(?:oye|ya|ok|focus|a ver)[, ]+)*(?:que|cual|cuant|muestra|dime|lee|repasa|lista)/.test(text))
  && /\b(?:que|cuales|cuant[oa]s|mis|las|todas las) (?:otras |mas )?(?:son (?:mis|las) )?(?:tareas|pendientes|cosas pendientes)\b|\bque (?:tengo|me queda|hay) (?:de )?pendientes?\b|\btareas (?:sin fecha|atrasadas|pendientes)\b/.test(text) }

const NEXT_WEEK = /\b(?:proxima|otra|siguiente) semana\b|(?<!\bfin de )\bsemana (?:que viene|siguiente|proxima|entrante|que entra)\b/, THIS_WEEK = /\b(?:esta|la|mi|toda la|de la) semana\b|\b(?:estos|los proximos) dias\b/
const range = (from, to) => { const all = []; for (let date = from; date <= to && all.length < 40; date = addCivilDays(date, 1)) all.push(date); return all }
/** «Del 9 al 16», «de hoy al viernes»: todos los días de en medio. Se contaban solo las dos puntas, y lo demás no se decía. */
export const betweenDays = (message, history = [], today = null, asks = false) => { const said = today && rangeSaid(message, today, { week: weekSaid(message, history, today)?.days }); return said && (asks || !said.habit) ? daysBetween(said, 124) : [] }
/** De qué fechas habla: unos días, una semana, un mes, o sus tareas en general. */
export function spanAsked(message, history = [], today = null) {
  if (!today || !asksDay(message, history)) return today && asksTasks(message) ? { kind: 'tasks', dates: [] } : null
  const text = norm(message).replace(/\bfin de semana\b/g, 'finde'), hasWeekday = new RegExp(`\\b(?:${dayNames})s?\\b`).test(text), days = daysNamed(message, history, today), length = spanDays(text)
  if (length) return { kind: length > 15 ? 'month' : 'week', dates: range(today, addCivilDays(today, length - 1)) }
  const between = betweenDays(message, history, today, true)
  if (between.length) return { kind: between.length <= 3 ? 'days' : between.length <= 15 ? 'week' : 'month', dates: between }
  if (!hasWeekday && !/\bfinde\b/.test(text) && NEXT_WEEK.test(text)) { const week = Object.values(nextWeek(today)); return { kind: 'week', dates: week.sort() } }
  if (!hasWeekday && !/\bfinde\b/.test(text) && THIS_WEEK.test(text)) return { kind: 'week', dates: range(today, addCivilDays(today, /\bdias\b/.test(text) ? 6 : weekdayOf(today) % 6 ? 7 - weekdayOf(today) : weekdayOf(today) ? 8 : 7)) }
  if (days.length) return days.length <= 3 ? { kind: 'days', dates: days } : null
  const named = text.match(new RegExp(`\\b(${monthNames})\\b`))?.[1], next = /\b(?:proximo|otro|siguiente) mes\b|\bmes (?:que viene|siguiente|proximo|entrante)\b/.test(text)
  if (named || next || /\b(?:este|el|mi|todo el) mes\b/.test(text)) {
    const now = Number(today.slice(5, 7)), month = named ? MONTHS.findIndex(item => item.replace('p', '') === named.replace('p', '')) + 1 : next ? now % 12 + 1 : now
    const start = `${Number(today.slice(0, 4)) + (month < now ? 1 : 0)}-${String(month).padStart(2, '0')}-01`, end = addCivilDays(`${month === 12 ? Number(start.slice(0, 4)) + 1 : start.slice(0, 4)}-${String(month % 12 + 1).padStart(2, '0')}-01`, -1)
    return { kind: 'month', dates: range(start < today ? today : start, end) }
  }
  return asksTasks(message) ? { kind: 'tasks', dates: [] } : null
}

const minutes = value => { const match = String(value || '').match(/^(\d{1,2}):(\d{2})\s*([AP])?/i); return match ? (match[3] ? Number(match[1]) % 12 + (/p/i.test(match[3]) ? 12 : 0) : Number(match[1])) * 60 + Number(match[2]) : null }
const clock = total => `${String(Math.floor(total / 60)).padStart(2, '0')}:${String(total % 60).padStart(2, '0')}`
const isOpen = item => item && !item.done && !item.completed && !item.cancelled
/** ¿Lo que se repite cae ese día? De cada cosa la app manda solo las próximas catorce fechas. */
const falls = (label, date) => { const text = norm(label), day = WEEKDAYS[weekdayOf(date)]
  if (/\b(?:por medio|cada \d+)\b/.test(text)) return false
  return /\btodos los dias\b/.test(text) || /\bde lunes a viernes\b/.test(text) && weekdayOf(date) % 6 > 0 || new RegExp(`\\b${day}s?\\b`).test(text) && !/\bcada mes\b/.test(text) || new RegExp(`\\bel ${Number(date.slice(8))} de cada mes\\b`).test(text) }
/** Lo que hay ese día, con la agenda entera. */
export function onDay(date, events = [], tasks = [], today = null) {
  const there = events.filter(event => isOpen(event) && event.date === date), series = new Map()
  for (const event of events) if (isOpen(event) && event.repeats) { const key = `${norm(event.title)}|${event.time}|${event.repeats}`; if (!series.has(key) || series.get(key).date < event.date) series.set(key, event) }
  const later = [...series.values()].filter(last => last.date < date && (!last.until || last.until >= date) && falls(last.repeats, date))
  return { events: [...there, ...later].sort((a, b) => (minutes(a.time) ?? 0) - (minutes(b.time) ?? 0)), tasks: tasks.filter(task => isOpen(task) && isDate(task.date) && (task.date === date || date === today && task.date < today || goesOn(task, date))) }
}
/** «Hotel, hasta el sábado 16»: el 12 sigue, y no está atrasada. */
const goesOn = (task, date) => task.date < date && lastsUntil(task) >= date
const quoted = title => `«${String(title).slice(0, 60)}»`
/** Cuándo termina, contado desde su día: de 22:00 a 4:00, a los 1.680 minutos. `null` si no se sabe. */
const endOf = event => { const from = minutes(event.time), end = minutes(event.endTime); return from === null || end === null || end === from ? null : end > from ? end : end + 1440 }
const at = event => `${minutes(event.time) === null ? '' : clock(minutes(event.time))}${minutes(event.endTime) === null ? '' : `–${clock(minutes(event.endTime))}${endOf(event) > 1440 ? ' del día siguiente' : ''}`}`
const shown = event => `${at(event)} ${quoted(event.title)}`.trim()
const lasts = total => total < 60 ? `${total} min` : `${Math.floor(total / 60)} h${total % 60 ? ` ${total % 60} min` : ''}`
/** Cuánto hay entre una y otra: la IA restaba mal («terminan cuatro horas y media antes», y eran tres y media). */
const gaps = list => list.filter(event => minutes(event.time) !== null).slice(0, 10).flatMap((event, index, all) => {
  const next = all[index + 1], start = next && minutes(next.time), end = endOf(event)
  if (!next) return []
  return end !== null && start < end ? [`${quoted(event.title)} y ${quoted(next.title)} se cruzan`] : [`de ${quoted(event.title)} (${end === null ? 'empieza' : 'termina'} ${clock(end ?? minutes(event.time))}) a ${quoted(next.title)} (${clock(start)}) hay ${lasts(start - (end ?? minutes(event.time)))}`]
})
const cut = (items, most) => items.length > most ? `${items.slice(0, most).join('; ')} y ${items.length - most} más` : items.join('; ')
const spokenDays = dates => { const days = [...new Set(dates.map(weekdayOf))].sort((a, b) => (a || 7) - (b || 7)); return days.length === 7 ? 'todos los días' : days.join() === '1,2,3,4,5' ? 'de lunes a viernes' : `los ${days.map(day => `${LABELS[day]}${day % 6 ? '' : 's'}`).join(' y ')}` }

/** Va justo antes del mensaje, cuando pregunta qué hay unos días, una semana, un mes o qué tareas tiene. */
export function dayNote(message, { events = [], tasks = [], connected = null, history = [] } = {}, context = null, span = spanAsked(message, history, context?.todayISO)) {
  const today = context?.todayISO
  if (!today || !span) return ''
  const named = date => `${date === today ? 'hoy ' : date === addCivilDays(today, 1) ? 'mañana ' : ''}${LABELS[weekdayOf(date)]} ${date}`
  const due = (task, date = null) => `${quoted(task.label)}${minutes(task.time) === null ? '' : ` a las ${clock(minutes(task.time))}`}${!date || task.date >= date ? '' : goesOn(task, date) ? ' (sigue ese día)' : ' (atrasada)'}`
  if (span.kind === 'tasks') {
    const open = tasks.filter(isOpen), dated = open.filter(task => isDate(task.date)).sort((a, b) => a.date < b.date ? -1 : a.date > b.date ? 1 : 0), byDay = new Map()
    for (const task of dated) byDay.set(task.date, [...(byDay.get(task.date) || []), task])
    const undated = open.filter(task => !isDate(task.date))
    if (!open.length) return ' Pregunta por sus tareas, y no tiene ninguna pendiente.'
    return ` Pregunta por sus tareas. Tiene ${open.length}${open.length >= 45 ? ' o más' : ''}, y son todas estas: ${[...byDay].map(([date, list]) => `${date < today ? `${list.every(task => goesOn(task, today)) ? 'en curso' : 'atrasada'} desde el ${LABELS[weekdayOf(date)]} ${date}` : named(date)}: ${list.map(task => due(task)).join(', ')}`).concat(undated.length ? [`sin fecha: ${undated.map(task => due(task)).join(', ')}`] : []).join('; ')}. No te saltes ninguna de las que pide ni les cambies el día.`
  }
  // La app manda 120 días de lo suyo; con más de 80 actividades, las más próximas.
  const lone = events.filter(event => isDate(event.date) && !event.repeats).map(event => event.date).sort(), horizon = events.length >= 80 && lone.length ? lone.at(-1) : addCivilDays(today, 120)
  const seen = span.dates.filter(date => date <= horizon), beyond = span.dates.length - seen.length, now = minutes(context.currentTime24) ?? 0
  const allDay = date => (connected?.items || []).filter(item => item?.date === date && /^(?:calendar|google)$/.test(item.source || '') && item.title).map(item => `${quoted(item.title)} (todo el día)`)
  // Lo que dura varios días se dice una vez, en el primero.
  const found = seen.map(date => ({ date, ...onDay(date, events, tasks, today) })).map((day, index, all) => ({ ...day, tasks: day.tasks.filter(task => !index || !goesOn(task, day.date) || !all.slice(0, index).some(before => before.tasks.includes(task))) })), total = found.reduce((sum, day) => sum + day.events.length, 0), owed = found.reduce((sum, day) => sum + day.tasks.length, 0)
  const isOver = (event, date) => date === today && minutes(event.time) !== null && (endOf(event) ?? minutes(event.time) + 15) <= now
  // Lo que empezó anoche y sigue: es de ayer, y está pasando ahora.
  const still = events.filter(event => isOpen(event) && event.date === addCivilDays(today, -1) && endOf(event) > 1440 + now).map(event => `${quoted(event.title)}, desde anoche a las ${clock(minutes(event.time))} y hasta las ${clock(minutes(event.endTime))}`)
  const empty1 = [], parts = [], asksGaps = span.kind === 'days' && /\b(?:junt|choc|choq|cruz|topa|encima|entre|alcanz|rato|cuanto (?:tiempo|falta))/.test(norm(message))
  if (span.kind === 'month') {
    // En un mes, lo de siempre se dice una vez.
    const groups = new Map()
    for (const { date, events: list } of found) for (const event of list) { const key = `${norm(event.title)}|${at(event)}`; groups.set(key, [...(groups.get(key) || []), { ...event, date }]) }
    const often = [...groups.values()].filter(list => list.length > 2), rare = new Set([...groups.values()].filter(list => list.length < 3).flat().map(event => `${event.date}|${event.id}`))
    if (often.length) parts.push(`se repiten: ${often.map(list => `${shown(list[0])} ${spokenDays(list.map(event => event.date))} (${list.length} veces)`).join('; ')}`)
    const alone = found.map(({ date, events: list, tasks: owedThen }) => ({ date, list: [...allDay(date), ...list.filter(event => rare.has(`${date}|${event.id}`)).map(shown), ...owedThen.map(task => `tarea ${due(task, date)}`)] })).filter(day => day.list.length)
    if (alone.length) parts.push(`una sola vez: ${cut(alone.map(day => `${named(day.date)}: ${day.list.join(', ')}`), 25)}`)
    if (!parts.length) parts.push('nada en esas fechas')
  } else for (const { date, events: list, tasks: owedThen } of found) {
    // En dos semanas, los días sin nada se dicen juntos, al final.
    if (seen.length > 8 && !list.length && !owedThen.length && !allDay(date).length) { empty1.push(named(date)); continue }
    const over = list.filter(event => isOver(event, date)), left = [...allDay(date), ...(date === today ? still.map(text => `ahora mismo ${text}`) : []), ...list.filter(event => !over.includes(event)).map(shown)]
    parts.push(`${named(date)}: ${left.length ? cut(left, 14) : over.length ? 'ya no queda ninguna actividad' : 'ninguna actividad'}${over.length ? ` (ya pasó: ${cut(over.map(shown), 8)})` : ''}; ${owedThen.length ? `tareas: ${cut(owedThen.map(task => due(task, date)), 14)}` : 'ninguna tarea'}${asksGaps && gaps(list).length ? `; ${gaps(list).join(', ')}` : ''}`)
  }
  if (empty1.length) parts.push(`sin nada: ${empty1.join(', ')}`)
  if (beyond) parts.push(seen.length ? `después del ${horizon} puede haber más, que aquí no llega` : 'aquí no llega tu agenda hasta esa fecha: no sabes qué hay; dile que lo mire en Agenda')
  const noun = norm(message).match(/\bcuant[oa]s (?:mas )?([a-zñ]{4,})/)?.[1], root = noun && !new RegExp(`^${things}$`).test(noun) || /^reunion/.test(noun || '') ? noun.slice(0, Math.max(4, noun.length - 3)) : null
  const counted = root ? found.flatMap(({ date, events: list }) => list.filter(event => norm(event.title).includes(root)).map(event => `${LABELS[weekdayOf(date)]} ${Number(date.slice(8))} ${shown(event)}`)) : []
  const which = { days: span.dates.length > 1 ? 'esos días' : 'ese día', week: span.dates.length > 8 ? 'esas fechas' : 'esa semana', month: 'esas fechas' }[span.kind]
  const all = `contado de su agenda completa: ${parts.join('. ')}.${span.kind === 'days' && !noun ? '' : ` Son ${total} actividades y ${owed} tareas.`}${counted.length ? ` Con «${noun}»: ${counted.length} (${cut(counted, 20)}).` : ''}`
  // «¿Y el jueves?», después de ofrecerle una hora, pregunta si cabe ahí y no qué tiene.
  const offered = /\?\s*$/.test(history.findLast(item => item?.role === 'assistant')?.content || '')
  const changes = hasExplicitEditIntent(message) ? ' Si en este mismo mensaje pide cambiar algo, cuéntalo ya cambiado.' : ''
  return looks.test(norm(message)) || followsUp(history) || !offered ? ` Pregunta por ${which}. Esto es todo lo que tiene, ${all} Contesta con eso, sin saltarte nada y sin ponerle cosas de otra fecha.${changes}${span.kind === 'month' ? ' Lo que se repite dilo junto, una sola vez.' : ''}`
    : ` Nombra ${which}. Lo que tiene ahí, ${all} Lo demás de events y tasks es de otras fechas.`
}
/** Con las fechas contadas aparte, a la IA le basta con lo de esas fechas y con lo que nombra: con lo demás a la vista mezclaba los días. */
export const belongsTo = (span, item) => span.kind === 'tasks' || span.dates.includes(item.date)

/** «La compro el 30 entonces, ¿cierto?», y contesta «Sí, está anotada para el jueves 31»: ese «sí» dice lo contrario de lo que sigue. */
export function withoutFalseYes(reply, message, today) {
  const text = String(reply || ''), rest = text.replace(/^\s*s[ií](?:,\s*|\.\s+)/i, '')
  if (rest === text || !/[?¿]/.test(String(message || '')) || /^(?:y|pero|aunque|porque|ya que|salvo|solo que)\b/i.test(rest)) return text
  // «Está para el jueves 31, pero conviene el 30»: vale lo que dice que hay, no lo que ofrece.
  const first = rest.match(/^[^!?\n]*?(?:[.!?](?!\d)|\n|,? (?:pero|aunque) |$)/)?.[0] || rest, differs = (asked, told) => asked.length === 1 && told.length > 0 && !told.includes(asked[0])
  const half = list => [...new Set(list.map(clock => clock % 720))]
  return differs(daysNamed(message, [], today), daysNamed(first, [], today)) || differs(half(clockMentions(message)), half(clockMentions(first))) ? rest.charAt(0).toUpperCase() + rest.slice(1) : text
}
