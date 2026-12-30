// «El hotel del 9 al 16», «el 12 tengo una excursión todo el día»: dura varios días, o el día entero, y no tiene hora. Una
// actividad de Focus necesita una, así que la hora se preguntaba una y otra vez, también a quien ya había contestado «todo el día
// nomás, sin hora específica». Queda como tarea de su primer día, con hasta cuándo en el nombre, y se dice dónde está.
import { addCivilDays } from './dateContext.js'
import { rangeSaid } from './dateRange.js'
import { baseName } from './lastingName.js'
import { clockMentions, clockRanges, explicitClockEvidence, saysClock } from './novaCaptureEvidence.js'
import { dayWords } from './pointedAt.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ')
const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado']
const weekdayOf = date => new Date(`${date}T12:00:00Z`).getUTCDay()
const isDate = value => /^\d{4}-\d{2}-\d{2}$/.test(value || '')
const quoted = title => `«${String(title).slice(0, 80)}»`

const ALL_DAY = /\b(?:todo el (?:santo )?dia|dia (?:entero|completo)|toda la jornada)\b/
const NO_HOUR = /\bsin (?:una |ninguna )?(?:hora|horario)s?\b/
/** Todos los días, un rato libre, bloques para algo o lo que ya pasó: ahí «todo el día» no es cuánto dura una actividad. */
const OTHER = /\b(?:todos los (?:dias|lunes|martes|miercoles|jueves|viernes|sabados|domingos)|cada|diari[oa]\w*|siempre|libres?|bloque\w*|despej\w*|estuv\w+|anduv\w+|fue|fui|fuimos|dormi|hice|hicimos|trabaje|ayer|anoche|anteayer)\b/
const ALERTS = /\b(?:avis|recuerd|recorda|acuerd|acorda|notific|alert|alarma)\w*\b/
const counts = { un: 1, una: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6 }

/** Lo que dice de avisar: «avísame un día antes a las 9 de la noche». Esa hora es del aviso y no de la actividad. */
const alertPart = text => (norm(text).match(/[^.;!?]*[.;!?]?/g) || []).flatMap(part => { const at = part.search(ALERTS); return at < 0 ? [] : [part.slice(Math.max(0, part.slice(0, at).lastIndexOf(',') + 1))] }).join(' ')
const withoutAlert = text => { const alert = alertPart(text); return alert ? norm(text).split(alert).join(' ') : norm(text) }
/** Cuántos días antes pide que le avise, y a qué hora: `null` si no lo pidió por días. */
function leadSaid(text) {
  const said = alertPart(text)
  if (!said) return null
  const amount = said.match(/\b(\d{1,2}|un|una|dos|tres|cuatro|cinco|seis) (dias?|noches?|semanas?) antes\b/)
  const before = amount ? (counts[amount[1]] || Number(amount[1])) * (/^sem/.test(amount[2]) ? 7 : 1)
    : /\b(?:el dia|la (?:noche|tarde|manana)) (?:antes|anterior|previ[oa])\b|\bla vispera\b/.test(said) ? 1 : 0
  if (!before || before > 60) return null
  return { days: before, time: explicitClockEvidence(said) || (/\bla tarde (?:antes|anterior)/.test(said) ? '18:00' : /\bla manana (?:antes|anterior)/.test(said) ? '09:00' : '20:00') }
}

export { baseName }
/** «hasta el sábado 16»; con el mes, si termina en otro. */
const untilWords = (from, to) => `hasta el ${WEEKDAYS[weekdayOf(to)]} ${Number(to.slice(8))}${from.slice(0, 7) === to.slice(0, 7) ? '' : ` de ${MONTHS[Number(to.slice(5, 7)) - 1]}`}`
/** «Excursión, todo el día»: sin eso, el día de la excursión Focus ofrecía agendarla de 10:00 a 11:00 y pasarla a mañana. */
export const withUntil = (title, from, to, whole = false) => to ? `${baseName(title)}, ${untilWords(from, to)}`.slice(0, 120) : whole ? `${baseName(title)}, todo el día`.slice(0, 120) : title
/** Hasta qué fecha dura una tarea que lo lleva en su nombre, o `null`. */
export function lastsUntil(task) {
  const [, day, name] = norm(task?.label).match(/, hasta el [a-z]+ (\d{1,2})(?: de ([a-z]+))?$/) || []
  if (!day || !isDate(task.date)) return null
  for (let offset = 1; offset <= 366; offset++) {
    const date = addCivilDays(task.date, offset)
    if (Number(date.slice(8)) === Number(day) && (!name || MONTHS[Number(date.slice(5, 7)) - 1] === name)) return date
  }
  return null
}

/** «El hotel es hasta el viernes 15», «me quedo hasta el 18»: solo dice hasta cuándo. Su nueva última fecha, o `null` si no calza con el día que nombra. */
function newEnd(text, task) {
  const [, weekday, day, name] = norm(text).match(new RegExp(`\\bhasta el (?:(domingo|lunes|martes|miercoles|jueves|viernes|sabado) )?(\\d{1,2})\\b(?!:)(?: de (${MONTHS.join('|')}))?`)) || []
  if (!day || !isDate(task.date)) return null
  for (let offset = 1; offset <= 366; offset++) {
    const date = addCivilDays(task.date, offset)
    if (Number(date.slice(8)) !== Number(day) || name && MONTHS[Number(date.slice(5, 7)) - 1] !== name) continue
    return !weekday || norm(WEEKDAYS[weekdayOf(date)]) === weekday ? date : null
  }
  return null
}

/** Las fechas son de lo que hay que conseguir, y no de cuándo hacerlo: «reservar un hotel del 9 al 16», «pedir vacaciones del 5 al 20». */
const forThen = /^(?:reserv|cotiz|arrend|alquil|busc|compr|ped|solicit|averigu|consegu|planific|organiz|prepar)[a-z]*\b/

/** Dura días, pero cada día tiene sus horas: un turno del lunes al viernes. Ahí la hora sí hace falta, salvo que diga que es todo el día. */
const hasHours = /\b(?:turnos?|trabaj\w*|pega|oficina|clases?|curs\w*|taller(?:es)?|entren\w*|gimnasio|ensayos?|reunion(?:es)?|colegio|universidad|practicas?|terapia|tratamiento)\b/

/**
 * Cuánto dura lo que dice esa frase: `{ from, to }`, `{ allDay: true }` o `null`. Con una hora dicha no hay nada que hacer aquí:
 * es una actividad como cualquiera.
 */
function lasting(text, today, known) {
  const said = withoutAlert(text)
  if (OTHER.test(said.replace(ALL_DAY, ' ')) || clockMentions(said).length || clockRanges(said).length) return null
  const range = rangeSaid(said, today, { near: known })
  if (range && !range.habit && (ALL_DAY.test(said) || NO_HOUR.test(said) || !hasHours.test(said))) return range
  return ALL_DAY.test(said) ? { allDay: true, whole: true } : NO_HOUR.test(said) ? { allDay: true } : null
}
const SAVES = /\b(?:agend|anot|agreg|apunt|pon|crea|guard|dej|anad|registr|marc)[a-z]*\b/
/** Ordenar, repartir, mover o borrar: ahí esas fechas dicen otra cosa. */
const NOT_NEW = /\b(?:repart|organi[cz]|planific|plane|muev|mov|cambi|borr|elimin|cancel|quit|sac[ao]|atras|adelant|posterg)[a-z]*\b/
const A_DAY = new RegExp(`\\b(?:hoy|manana|finde|fin de semana|domingo|lunes|martes|miercoles|jueves|viernes|sabado|(?:el|dia) \\d{1,2}|\\d{1,2} de (?:${MONTHS.join('|')}))\\b`)
/** ¿Lo que pide dura varios días o el día entero? Para decírselo a la IA antes de que pregunte la hora. */
export function saysWhole(message, history, today) {
  const text = norm(message), last = history.at(-1), asked = last?.role === 'assistant' && /\b(?:hora|dia)\b[^?]*\?/.test(norm(last.content))
  if (!today || text.length > 700 || /[?¿]/.test(message) && !SAVES.test(text)) return false
  // «Me duele la cabeza todo el día» no nombra ningún día ni pide nada.
  return text.split(/[.;!\n]+/).some(part => {
    const lasts = NOT_NEW.test(part) ? null : lasting(part, today)
    return !!lasts && (!!lasts.from || asked || ALL_DAY.test(part) && (SAVES.test(part) || A_DAY.test(part)))
  })
}
const NOTE = ' Eso dura varios días o el día entero y no tiene hora: va como create_task en su primer día, sin hora y sin preguntarla, y si dura varios días, con hasta cuándo en el nombre («Hotel, hasta el sábado 16»). Lo demás del mensaje va como siempre.'
/** Va justo antes del mensaje. */
export const wholeDayNote = (message, history, context) => saysWhole(message, history, context?.todayISO) ? NOTE : ''

/**
 * Lo que la IA devolvió sin hora, o con una inventada, y dura varios días o el día entero: pasa a ser una tarea de su primer día.
 * Si pidió que le avisara días antes, va también ese recordatorio. `phraseOf` busca la frase de cada cita.
 */
export function wholeDays(actions, { message, history = [], context, tasks = [], phraseOf = () => null }) {
  const today = context?.todayISO, creates = action => /^create_(?:event|reminder|task)$/.test(action?.type || '')
  if (!today || !actions.some(action => creates(action) || action?.type === 'edit_task')) return null
  const things = actions.filter(creates), names = new Set(things.map(action => norm(baseName(action.title))))
  const told = history.filter(item => item?.role === 'user').slice(-4).map(item => item.content), made = [], out = []
  for (const action of actions) {
    const target = action?.type === 'edit_task' ? tasks.find(task => task?.id === action.targetTaskId) : null
    if (!creates(action) && !target) { out.push(action); continue }
    const title = String(action.title || target?.label || ''), name = baseName(title), own = phraseOf(action.sourceText, message)?.phrase || action.sourceText || ''
    const sentence = String(message).split(/[.;!?\n]+/).find(part => own && norm(part).includes(norm(action.sourceText))) || own
    // «El hotel, sin hora nomás», y del 9 al 16 lo dijo dos mensajes antes.
    const words = norm(name).match(/[a-zñ]{4,}/g) || [], earlier = () => told.findLast(text => words.some(word => norm(text).includes(word)) && rangeSaid(text, today, { near: action.dateISO }))
    let lasts = lasting(own, today, action.dateISO) || (names.size <= 1 ? lasting(message, today, action.dateISO) : null)
    if (lasts?.allDay && !target) lasts = (range => range && !range.habit ? range : lasts)(rangeSaid(earlier() || '', today, { near: action.dateISO }))
    const ends = target && !lasts?.from && lastsUntil(target)
    if (ends) {
      const to = newEnd(own, target) || (actions.length === 1 ? newEnd(message, target) : null)
      // «Pasa el hotel para el 20», y terminaba el 16: dura lo mismo, desde ese día.
      const length = Math.round((Date.parse(ends) - Date.parse(target.date)) / 86_400_000)
      lasts = to ? { from: target.date, to } : isDate(action.dateISO) && action.dateISO > ends && !action.time ? { from: action.dateISO, to: addCivilDays(action.dateISO, length) } : lasts
    }
    if (!lasts || action.recurrence && action.recurrence !== 'none') { out.push(action); continue }
    // Cambia hasta cuándo dura algo que ya quedó así: «el hotel es hasta el 17, del 9 al 17».
    if (target) {
      if (!lasts.from || !lastsUntil(target) && !ALL_DAY.test(norm(message))) { out.push(action); continue }
      out.push({ ...action, title: withUntil(name, lasts.from, lasts.to), dateISO: lasts.from, time: null, lasts: true }); continue
    }
    // Una hora que nadie dijo es de la IA: «00:00» con 1.440 minutos, o «09:00».
    if (action.time && saysClock(message, action.time)) { out.push(action); continue }
    const from = lasts.from || (isDate(action.dateISO) ? action.dateISO : null), to = lasts.to || null
    if (!from || from < today) { out.push(action); continue }
    // La IA a veces lo escribe una vez por día: es una sola cosa.
    if (made.some(item => norm(item.title) === norm(name) && (item.from === from || item.to && action.dateISO > item.from && action.dateISO <= item.to))) continue
    if (action.type === 'create_task' && (!isDate(action.dateISO) || action.dateISO !== from)) { out.push(action); continue }
    // Ya estaba, y cambia hasta cuándo: se corrige esa, no se anota otra.
    const before = tasks.find(task => task?.id && !task.done && isDate(task.date) && norm(baseName(task.label)) === norm(name) && (task.date === from || lastsUntil(task)))
    const label = before && (to || lasts.whole ? withUntil(baseName(before.label), from, to, lasts.whole) : before.label)
    if (before && (before.date !== from || norm(before.label) !== norm(label))) { out.push({ ...action, type: 'edit_task', targetTaskId: before.id, title: label, dateISO: from, time: null, durationMinutes: 0, alert: null, reminderOffsetMinutes: null, recurrence: 'none', lasts: true }); continue }
    const plain = { ...action, type: 'create_task', time: null, durationMinutes: 0, alert: null, reminderOffsetMinutes: null, recurrence: 'none', noHourYet: true, lasts: true }
    if (to && forThen.test(norm(name)) && !/\bentre (?:el|hoy|manana)\b/.test(norm(own))) {
      const month = date => ` de ${MONTHS[Number(date.slice(5, 7)) - 1]}`
      out.push({ ...plain, title: `${name} del ${Number(from.slice(8))}${from.slice(0, 7) === to.slice(0, 7) ? '' : month(from)} al ${Number(to.slice(8))}${month(to)}`.slice(0, 120), dateISO: null }); continue
    }
    const lead = leadSaid(sentence) || (names.size <= 1 ? leadSaid(message) : null) || (action.reminderOffsetMinutes >= 1440 ? { days: Math.round(action.reminderOffsetMinutes / 1440), time: '20:00' } : null)
    const date = lead ? addCivilDays(from, -lead.days) : null, late = lead && (date < today || date === today && lead.time <= String(context.currentTime24 || '00:00').padStart(5, '0'))
    const hasOne = things.some(other => other !== action && other.time && isDate(other.dateISO) && other.dateISO < from && norm(other.title).includes(norm(name)))
    const titled = `${name} ${lead?.days === 1 ? 'mañana' : `el ${WEEKDAYS[weekdayOf(from)]} ${Number(from.slice(8))}`}`.slice(0, 120)
    out.push({ ...plain, title: withUntil(name, from, to, lasts.whole), dateISO: from })
    made.push({ title: name, from, to, whole: lasts.whole, late: !!late && !hasOne, hasOne })
    if (lead && !late && !hasOne) {
      out.push({ ...plain, type: 'create_reminder', title: titled, dateISO: date, time: lead.time, noHourYet: undefined, lasts: true, early: true })
      made.at(-1).alert = { date, time: lead.time }
    }
  }
  // El aviso que la IA puso el día antes se llamaba igual que la excursión: a las 21:00 decía «tienes excursión», y era mañana.
  for (const item of made) if (item.hasOne) out.forEach((other, index) => {
    if (/^create_(?:event|reminder)$/.test(other?.type || '') && other.time && other.dateISO === addCivilDays(item.from, -1) && norm(baseName(other.title)) === norm(item.title)) out[index] = { ...other, title: `${item.title} mañana`.slice(0, 120), lasts: true }
  })
  return made.length || out.some((action, index) => action !== actions[index]) ? { actions: out, made } : null
}

/** Dónde quedó y por qué. No empieza con «Dejé…»: el iPhone descarta lo que parece un recibo que él no escribió. */
export function wholeDayText(made, { proposed = false, message = '', history = [], context }) {
  if (!made.length) return null
  const names = made.slice(0, 4).map(item => quoted(withUntil(item.title, item.from, item.to, item.whole))), list = names.length > 1 ? `${names.slice(0, -1).join(', ')} y ${names.at(-1)}` : names[0]
  const where = `${proposed ? made.length > 1 ? 'van' : 'va' : made.length > 1 ? 'están' : 'está'} en Tareas${made.length > 1 ? '' : ` para ${dayWords(made[0].from, context)}`}`
  const alerts = made.filter(item => item.alert), late = made.some(item => item.late)
  // Si ya se lo dijo, o si pidió una tarea, no hace falta explicar otra vez por qué.
  const known = /\btareas?\b/.test(norm(message)) || history.slice(-8).some(item => item?.role === 'assistant' && /necesita (?:una )?hora/.test(norm(item.content)))
  const tells = known ? `${list} ${where}.` : `Una actividad de Focus necesita hora, así que ${list} ${where}.`
  const next = alerts.length ? ` ${proposed ? 'Te lo recordaría' : 'Te lo recuerdo'} ${alerts.map(item => `${dayWords(item.alert.date, context)} a las ${item.alert.time}`).join(' y ')}.`
    : late ? ' Para avisarte con esa anticipación ya es tarde.' : known || made.some(item => item.hasOne) ? '' : ' Si quieres que te avise, dime a qué hora.'
  return `${tells}${next}`
}
