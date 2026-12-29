// «Que no haya ensayo en los feriados», «inglés los lunes menos los feriados»: qué fechas de algo que se repite caen en
// feriado lo cuenta el servidor, con la lista del país. La app no se salta los feriados sola, y se le dice: antes contestaba
// «los feriados quedan excluidos» sin cambiar nada, o «saca todos los feriados» apuntaba a la rutina entera.
import { countryOf, specialDates } from './specialDates.js'
import { addCivilDays } from './dateContext.js'
import { dayWords } from './pointedAt.js'
import { daysNamed } from './dayAsked.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim()
const general = /\b(?:feriados|festivos)\b|\b(?:cuando|si|en)(?: (?:sea|caiga|cae|es|haya|hay|un|dia|en|toque|toca))* (?:feriado|festivo)\b/
const none = /\bno (?:hay|cae|caen|tengo|quedan?|vienen?|habia|existen?) (?:ningun |ningunos |mas |otros )?(?:feriados?|festivos?)\b/
const leavesOut = /\b(?:salt|sac|quit|exclu|borr|cancel|elimin|omit|suspend)[a-z]*\b|\b(?:no|sin|ni|menos|excepto|salvo|except(?:uando)?)\b/
/** Pide que algo que se repite no sea en feriado. «El lunes es feriado, saca la clase» habla de un solo día: eso ya se entiende. */
export function skipsHolidays(message) {
  const said = String(message || '').split(/[.;\n]+/).map(norm).filter(part => general.test(part))
  return said.some(part => leavesOut.test(part) && !none.test(part) && !/^[¿\s]*(?:(?:oye|y|pero|hola) )*(?:hay|habra|tengo|trabajo|que|cuales|cuantos|cuando|caen?)\b[^?]*\?/.test(part))
}
const wordsOf = title => norm(title).match(/[a-z0-9]{4,}/g) || []
const listOf = parts => parts.join(', ').replace(/, (?=[^,]*$)/, ' y ')
/**
 * De lo que se repite y nombra (o lo único que se repite), las fechas que caen en feriado. `null`: no pide eso, o no se sabe
 * de cuál habla. `hits` son actividades guardadas; `text`, lo que se le cuenta.
 */
export function offHolidays(message, { talked = '', told = '', events = [], known = [], context }) {
  const today = context?.todayISO
  if (!today || !skipsHolidays(message)) return null
  const series = events.filter(event => event?.id && event.repeats && event.date >= today && !event.done && !event.completed && !event.cancelled)
  const titles = [...new Set(series.map(event => norm(event.title)))], named = text => titles.filter(title => wordsOf(title).some(word => norm(text).includes(word.slice(0, 6))))
  const mine = [named(message), named(talked), titles].find(list => list.length === 1)?.[0]
  if (!mine) return null
  const dates = series.filter(event => norm(event.title) === mine).sort((a, b) => a.date < b.date ? -1 : 1), last = dates.at(-1).date, title = String(dates[0].title).slice(0, 60)
  const days = Math.round((Date.parse(last) - Date.parse(today)) / 864e5), off = new Map(specialDates(today, countryOf(context.tz, known), { days, limit: 60 }).filter(item => item.holiday).map(item => [item.date, item.name]))
  // Ya se lo contó en el mensaje anterior: ahora habla de otra cosa.
  if (/Todavía no me salto los feriados/.test(told) && !/\b(?:salt|sac|quit|exclu|borr|cancel|elimin|omit|suspend)[a-z]*\b[^,;]*\b(?:feriad|festiv)/.test(norm(message))) return null
  const hits = dates.filter(event => off.has(event.date)), alone = 'Todavía no me salto los feriados por mi cuenta'
  if (!hits.length) return { title, hits, text: `Ninguna de las próximas fechas de «${title}» cae en feriado: miré hasta ${dayWords(last, context).replace(/^(?=\d)/, 'el ')}. ${alone}: cuando venga uno, dime «saca los feriados».` }
  return { title, hits, text: `«${title}» cae en feriado ${listOf([...new Set(hits.map(event => event.date))].slice(0, 6).map(date => `${dayWords(date, context)} (${off.get(date)})`))}. ${alone}: para los de más adelante, dímelo de nuevo.` }
}
/** «Que se salten los feriados, adelantar uno por Año Nuevo y agregar uno extra»: lo que la IA pregunta por lo demás sigue en pie. */
export function questionBesides(message, question) {
  const others = norm(message).split(/[.,;:\n]| y (?=[a-z]+(?:ar|er|ir|a|e)\b)/).filter(part => !general.test(part)).flatMap(part => part.match(/[a-z]{5,}/g) || []).map(word => word.slice(0, 6))
  const parts = (String(question || '').match(/[^.?!]*[.?!]+/g) || []).map(part => part.trim())
    // «¿Qué ensayo adelantas, y qué feriados debo excluir?»: sin el trozo de los feriados.
    .map(part => /\b(?:feriad|festiv)/.test(norm(part)) ? part.replace(/(?:,? (?:y|e|además|también)|,) [^,?]*(?:feriad|festiv)[^,?]*(?=[,?])/gi, '').replace(/^¿[^,?]*(?:feriad|festiv)[^,?]*,? (?:y )?/i, '¿') : part).filter(part => part && !/\b(?:feriad|festiv)/.test(norm(part)) && others.some(word => norm(part).includes(word)))
  return parts.length && parts.some(part => /\?/.test(part)) ? parts.join(' ').replace(/^(?:Además|También|Y),?\s*/i, '').replace(/^(¿?)([a-zà-ÿ])/, (_, mark, letter) => mark + letter.toUpperCase()) : null
}
/**
 * «Ojo: el jueves 31 es feriado por Año Nuevo», y el feriado es el viernes 1. Con la lista del país a mano, una frase así no se
 * dice; si era la respuesta a su pregunta, se contesta con la fecha buena. `asked`: la persona preguntó por eso.
 */
export function withoutFalseHoliday(reply, { known = [], context, asked = false } = {}) {
  const text = String(reply || ''), today = context?.todayISO, code = today ? countryOf(context.tz, known) : ''
  if (!code || !/\bferiado\b/i.test(text)) return text
  const list = new Map(specialDates(today, code, { days: 370, limit: 80 }).filter(item => item.holiday).map(item => [item.date, item.name]))
  return text.replace(/[^.!?\n]*(?:\.(?=\d)[^.!?\n]*)*[.!?]*/g, sentence => {
    const plain = norm(sentence), claim = plain.match(/^(.*?)\b(?:es|sera|cae|tambien es|son)(?: (?:un|en|dia))* feriado\b(?! (?:bancari|region|local|escolar|religios))/)
    if (!claim || /\?/.test(sentence) || /\bno (?:es|sera|cae|son)\b[^,;]{0,12}feriado/.test(plain)) return sentence
    const dates = daysNamed(claim[1], [], today)
    if (dates.length !== 1 || list.has(dates[0])) return sentence
    if (!asked) return ''
    const near = [1, 2, -1].map(step => addCivilDays(dates[0], step)).find(date => list.has(date))
    return `${sentence.match(/^\s*/)[0]}No: ${dayWords(dates[0], context)} no es feriado${near ? `; el feriado es ${dayWords(near, context)} (${list.get(near)})` : ''}.`
  }).replace(/ {2,}/g, ' ').trim()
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
