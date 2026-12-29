// «Del 9 al 16», «desde el sábado 9 hasta el sábado 16 de enero», «de hoy al viernes»: dos fechas que son también todos los días
// de en medio. A «¿qué tengo del 9 al 16?» se contaban solo el 9 y el 16, y lo que había entre medio no se decía.
import { addCivilDays } from './dateContext.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ')
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']
const monthNames = MONTHS.join('|').replace('septiembre', 'sept?iembre'), dayNames = WEEKDAYS.join('|')
const isDate = value => /^\d{4}-\d{2}-\d{2}$/.test(value || '')
const weekdayOf = date => new Date(`${date}T12:00:00Z`).getUTCDay()
const monthOf = name => MONTHS.findIndex(item => item.replace('p', '') === String(name || '').replace('p', '')) + 1
const firstDate = (from, days, test) => { for (let offset = 0; offset <= days; offset++) { const date = addCivilDays(from, offset); if (test(date)) return date } return null }

const near = '(hoy|pasado manana|manana)'
const dated = `(?:dia )?(?:(${dayNames})(?: (\\d{1,2})(?!\\d))?|(\\d{1,2})(?:/(\\d{1,2}))?(?!\\d)|(primero))(?:(?: de)? (${monthNames}))?(?: (?:de|del) (\\d{4}))?`
const RANGE = new RegExp(`(?:\\b(?:desde |de |entre |a partir de )?${near}|(?:\\b(del|desde el|desde este|entre el|a partir del|de|desde|entre|el|este) |(?<![\\w:/.-]))${dated}),? (al|a el|hasta el|y el|a|hasta|y) (?:${near}|${dated})(?![\\w:/])(?!\\s*(?:hrs?\\b|horas?\\b|min|am\\b|pm\\b|[ap]\\.? ?m\\b|por ciento|%|personas|veces|anos|kilos?|km))`)
/** Un número solo es un día si lo dice el artículo: «del 9 al 16» sí; «de 9 a 16» son horas. */
const POINTS = /^(?:al|a el|hasta el|y el)$/, OPENS = /^(?:del|desde el|desde este|entre el|a partir del|el|este)$/

const read = ([around, weekday, number, day, month, first, name, year]) => around ? { around }
  : { weekday: weekday ? WEEKDAYS.indexOf(weekday) : -1, day: Number(number || day || (first ? 1 : 0)), month: month ? Number(month) : monthOf(name), year: Number(year || 0) }
const around = (word, today) => addCivilDays(today, { hoy: 0, manana: 1, 'pasado manana': 2 }[word])
const fits = (point, date) => (!point.day || Number(date.slice(8)) === point.day) && (!point.month || Number(date.slice(5, 7)) === point.month) && (!point.year || Number(date.slice(0, 4)) === point.year)
/** El próximo día que calza. Con el día de la semana y el número, manda el número si no coinciden. */
const next = (point, from, days = point.year ? 1200 : 400) => !point.day && !point.month ? firstDate(from, 7, date => weekdayOf(date) === point.weekday)
  : (point.weekday >= 0 && firstDate(from, point.month ? 400 : 120, date => fits(point, date) && weekdayOf(date) === point.weekday)) || firstDate(from, days, date => fits(point, date))

/** «La semana del 4»: de ese lunes a su domingo. `week`: nombra la semana, y no que algo pase todos esos días. */
const WEEK_OF = new RegExp(`\\bsemana (?:del|que (?:parte|empieza|comienza) el) (?:dia |lunes )?(\\d{1,2})(?!\\d)(?:(?: de)? (${monthNames}))?(?! ?(?:al|hasta|a) (?:el )?(?:\\d|${dayNames}))`)
function weekOf(text, today) {
  const match = text.match(WEEK_OF), date = match && Number(match[1]) <= 31 ? next({ weekday: -1, day: Number(match[1]), month: monthOf(match[2]), year: 0 }, addCivilDays(today, -6)) : null
  if (!date) return null
  const from = addCivilDays(date, -((weekdayOf(date) + 6) % 7)), to = addCivilDays(from, 6)
  return to < today ? null : { from: from < today ? today : from, to, begun: from < today, habit: false, week: true, text: match[0], index: match.index }
}

/** «En la noche del miércoles al jueves» es una sola noche, y «mueve el dentista del jueves al viernes», dos fechas sueltas. «Cambia el hotel: es del 9 al 17» y «voy a pasar del 9 al 16 en la playa» sí dicen cuánto dura. */
const moves = before => /\b(?:noche|madrugada|trasnoche)\s*$/.test(before) || /\b(?:muev|mov|cambi|corr[aeo]|adelant|atras|posterg|traslad|pas[aeo])[a-z]*\b[^.,;:]*$/.test(before) && !/\b(?:es|son|sea|sean|seria|serian|va|van|quede|queden|(?:voy|vamos|van|vas|va) a pasar\b[^.,;:]*)\s*$/.test(before)

/**
 * De qué fecha a qué fecha, o `null`. `near` es la fecha que entendió la IA, que en la conversación ya sabe de qué mes se habla;
 * `week`, los días de la semana de la que se viene hablando. `habit`: «de lunes a viernes», que casi siempre es todas las semanas.
 */
export function rangeSaid(message, today, { near: known = null, week = null } = {}) {
  if (!isDate(today)) return null
  const text = norm(message).replace(/\b(\d{1,2}) ?[º°]/g, '$1'), match = text.match(RANGE)
  if (!match) return weekOf(text, today)
  const opens = match[2] || '', first = read([match[1], ...match.slice(3, 10)]), joint = match[10], last = read([match[11], ...match.slice(12, 19)])
  const bare = point => !point.around && point.weekday < 0
  if (first.day > 31 || last.day > 31 || first.month > 12 || last.month > 12) return null
  // «De 9 a 16» son horas, «entre el 9 y 3 más» no es nada, y «el 9 y el 16» son dos días sueltos.
  if (bare(last) && !POINTS.test(joint) && !last.month || bare(first) && !OPENS.test(opens) && !POINTS.test(joint)) return null
  if (/^y/.test(joint) && !/^entre/.test(opens) && !/\bentre (?:hoy|manana|pasado manana)$/.test(text.slice(0, match.index + match[0].indexOf(` ${joint} `)))) return null
  // «Pásala del jueves a las 5 al viernes a las 6»: ese 5 es una hora. Y «mueve el ensayo del 9 al 16» son dos fechas, no una semana.
  const before = text.slice(0, match.index + match[0].search(/\S/))
  if (bare(first) && !OPENS.test(opens) && (!last.day || /\b(?:las?|a|de)\s*$/.test(before)) || moves(before)) return null
  // «¿Cómo viene febrero, del 1 al 28?»: el mes lo dijo antes.
  const only = !first.month && !last.month && last.day ? [...new Set([...text.matchAll(new RegExp(`\\b(?:de |en |para |este |viene )?(${monthNames})\\b`, 'g'))].map(item => monthOf(item[1])))] : []
  if (only.length === 1) last.month = only[0]
  if (first.day && last.month && !first.month) first.month = last.day && first.day > last.day ? (last.month + 10) % 12 + 1 : last.month
  if (last.year && !first.year && first.month) first.year = first.month > last.month ? last.year - 1 : last.year
  const words = { text: match[0].trim(), index: match.index }
  let from = first.around ? around(first.around, today) : week && first.weekday >= 0 && !first.day ? week[WEEKDAYS[first.weekday]] : null
  if (!from && isDate(known) && (first.day ? fits(first, known) : first.weekday >= 0 && known > today && weekdayOf(known) === first.weekday)) from = known
  // «Estoy fuera del 26 al 3», dicho el 29: ya empezó.
  if (!from && first.day && !last.around && (last.day || last.month)) {
    const end = next(last, today), start = end && firstDate(addCivilDays(end, -62), 62, date => fits(first, date) && date > addCivilDays(end, -31))
    if (start && start < today && start >= addCivilDays(today, -14)) return { from: today, to: end, begun: true, habit: false, ...words }
  }
  from ||= first.around ? null : next(first, first.day || first.month ? today : addCivilDays(today, 1))
  if (!from) return null
  const to = last.around ? around(last.around, today) : next(last, addCivilDays(from, 1))
  if (!to || to <= from) return null
  return { from, to, begun: false, habit: (/^(?:de|)$/.test(opens) || joint === 'a') && !first.around && !first.day && !last.around && !last.day, ...words }
}
/** «Del 4 al 8 y del 11 al 15»: todos los rangos seguidos que nombra. */
export function rangesSaid(message, today, options = {}) {
  const all = [], text = norm(message)
  for (let at = 0, from = today; all.length < 4;) {
    const found = rangeSaid(text.slice(at), from, all.length ? {} : options)
    if (!found || all.length && (found.habit || !/^(?:[\s,]|\b(?:y|e|tambien|luego|despues)\b)*$/.test(text.slice(at, at + found.index)))) break
    all.push({ ...found, index: at + found.index }); at += found.index + found.text.length; from = found.to
  }
  return all
}
/** Todos los días de en medio, con los dos de las puntas. */
export const daysBetween = ({ from, to }, most = 400) => { const all = []; for (let date = from; date <= to && all.length < most; date = addCivilDays(date, 1)) all.push(date); return all }
