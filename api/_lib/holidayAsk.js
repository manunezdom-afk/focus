// «Que no haya ensayo en los feriados», «inglés los lunes menos los feriados»: qué fechas de algo que se repite caen en
// feriado lo cuenta el servidor, con la lista del país. La app no se salta los feriados sola, y se le dice: antes contestaba
// «los feriados quedan excluidos» sin cambiar nada, o «saca todos los feriados» apuntaba a la rutina entera.
import { countryOf, specialDates } from './specialDates.js'
import { addCivilDays } from './dateContext.js'
import { dayWords } from './pointedAt.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim()
const general = /\b(?:feriados|festivos)\b|\b(?:cuando|si|en)(?: (?:sea|caiga|cae|es|haya|hay|un|dia|en|toque|toca))* (?:feriado|festivo)\b/
const leavesOut = /\b(?:salt|sac|quit|exclu|borr|cancel|elimin|omit|suspend)[a-z]*\b|\b(?:no|sin|ni|menos|excepto|salvo|except(?:uando)?)\b/
/** Pide que algo que se repite no sea en feriado. «El lunes es feriado, saca la clase» habla de un solo día: eso ya se entiende. */
export function skipsHolidays(message) {
  const said = String(message || '').split(/[.;\n]+/).map(norm).filter(part => general.test(part))
  return said.some(part => leavesOut.test(part) && !/^[¿\s]*(?:(?:oye|y|pero|hola) )*(?:hay|habra|tengo|trabajo|que|cuales|cuantos|cuando|caen?)\b[^?]*\?/.test(part))
}
const wordsOf = title => norm(title).match(/[a-z0-9]{4,}/g) || []
const listOf = parts => parts.join(', ').replace(/, (?=[^,]*$)/, ' y ')
/**
 * De lo que se repite y nombra (o lo único que se repite), las fechas que caen en feriado. `null`: no pide eso, o no se sabe
 * de cuál habla. `hits` son actividades guardadas; `text`, lo que se le cuenta.
 */
export function offHolidays(message, { talked = '', events = [], known = [], context }) {
  const today = context?.todayISO
  if (!today || !skipsHolidays(message)) return null
  const series = events.filter(event => event?.id && event.repeats && event.date >= today && !event.done && !event.completed && !event.cancelled)
  const titles = [...new Set(series.map(event => norm(event.title)))], named = text => titles.filter(title => wordsOf(title).some(word => norm(text).includes(word.slice(0, 6))))
  const mine = [named(message), named(talked), titles].find(list => list.length === 1)?.[0]
  if (!mine) return null
  const dates = series.filter(event => norm(event.title) === mine).sort((a, b) => a.date < b.date ? -1 : 1), last = dates.at(-1).date, title = String(dates[0].title).slice(0, 60)
  const days = Math.round((Date.parse(last) - Date.parse(today)) / 864e5), off = new Map(specialDates(today, countryOf(context.tz, known), { days, limit: 60 }).filter(item => item.holiday).map(item => [item.date, item.name]))
  const hits = dates.filter(event => off.has(event.date)), alone = 'Todavía no me salto los feriados por mi cuenta'
  if (!hits.length) return { title, hits, text: `Ninguna de las próximas fechas de «${title}» cae en feriado: miré hasta ${dayWords(last, context).replace(/^(?=\d)/, 'el ')}. ${alone}: cuando venga uno, dime «saca los feriados».` }
  return { title, hits, text: `«${title}» cae en feriado ${listOf([...new Set(hits.map(event => event.date))].slice(0, 6).map(date => `${dayWords(date, context)} (${off.get(date)})`))}. ${alone}: para los de más adelante, dímelo de nuevo.` }
}
/** Algo nuevo que se repite «menos los feriados»: los que caen en las próximas ocho semanas, para que sepa que siguen puestos. */
export function newOffHolidays(message, recurrence, { known = [], context }) {
  const today = context?.todayISO, from = recurrence?.startDate || today
  if (!today || !recurrence || !skipsHolidays(message)) return null
  const until = recurrence.until || addCivilDays(from, 56), weekday = date => new Date(`${date}T12:00:00Z`).getUTCDay()
  const fits = date => date >= from && date <= until && (recurrence.pattern === 'daily' || recurrence.pattern === 'weekdays' && weekday(date) % 6 !== 0 || (recurrence.weekdays || (recurrence.weekday === undefined ? [] : [recurrence.weekday])).includes(weekday(date)))
  const hits = specialDates(today, countryOf(context.tz, known), { days: 120, limit: 60 }).filter(item => item.holiday && fits(item.date)).slice(0, 4)
  return `Todavía no me salto los feriados por mi cuenta. ${hits.length ? `Quedó puesta también ${listOf(hits.map(item => `${dayWords(item.date, context)} (${item.name})`))}: si no va, dime «saca los feriados».` : 'En las próximas semanas no hay ninguno que caiga ese día.'}`
}
