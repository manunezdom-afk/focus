// De qué semana habla: «el miércoles de la próxima semana», o «para la otra semana» y al mensaje siguiente «el martes en la
// mañana». La IA ponía esta misma semana, o se iba una más allá. Aquí se cuentan los días de verdad.
import { addCivilDays } from './dateContext.js'
import { answeredTo } from './lastSaid.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ')
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const weekdayOf = date => new Date(`${date}T12:00:00Z`).getUTCDay()
const NEXT = /\b(?:proxima|otra|siguiente) semana\b|(?<!\bfin de )\bsemana (?:que viene|siguiente|proxima|entrante|que entra)\b/
/** Otro día dicho con todas sus letras: ahí no hay nada que calcular. */
const EXACT = /\b(?:hoy|pasado|esta semana|subsiguiente|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre)\b|(?<!\b(?:la|en la|de la|por la) )\bmanana\b|\b(?:este|esta) (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b|\d{1,2}[/-]\d{1,2}/
const daysIn = text => [...new Set([...norm(text).matchAll(new RegExp(`\\b(${WEEKDAYS.join('|')})s?\\b(?! \\d)`, 'g'))].map(match => match[1]))]

/** Los siete días de la semana que viene, de lunes a domingo. */
export function nextWeek(today) {
  const monday = addCivilDays(today, (8 - weekdayOf(today)) % 7 || 7)
  return Object.fromEntries([1, 2, 3, 4, 5, 6, 0].map((day, index) => [WEEKDAYS[day], addCivilDays(monday, index)]))
}
/** Si habla de la próxima semana, ahora o en lo que Focus le acaba de preguntar, sus fechas. */
export function weekSaid(message, history = [], today = null) {
  if (!today) return null
  if (NEXT.test(norm(message))) return { days: nextWeek(today), now: true }
  if (EXACT.test(norm(message)) || !daysIn(message).length) return null
  // «Para la otra semana» → «¿qué día?» → «el martes»: hasta dos preguntas atrás.
  let end = history.length - 1
  for (let turn = 0; turn < 2; turn++) {
    const index = /\?\s*$/.test(history[end]?.content || '') ? answeredTo(history, end) : -1
    if (index < 0) return null
    if (NEXT.test(norm(history[index].content))) return { days: nextWeek(today), now: false }
    end = index - 1
  }
  return null
}
/** «El próximo martes», dicho un lunes, no es mañana. */
const skipsTomorrow = (text, date, today) => date === addCivilDays(today, 1) && new RegExp(`\\bproximo ${WEEKDAYS[weekdayOf(date)]}\\b`).test(norm(text))
/** El día de esa semana, si la IA lo puso en esta. `phrase` es lo que dijo de esa actividad. */
export function inWeekSaid(date, phrase, { message, history, today, type = 'create_event', others = [] }) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date || '') || !today || date <= today) return date
  const name = WEEKDAYS[weekdayOf(date)], own = norm(phrase), named = daysIn(own)
  if (named.length !== 1 || named[0] !== name || EXACT.test(own)) return date
  const week = weekSaid(message, history, today), at = week?.now ? norm(message).search(NEXT) : -1, where = norm(message).indexOf(own)
  // «El jueves dentista y la otra semana el lunes reunión»: el jueves es de esta.
  // «Reagenda el dentista para la próxima semana, el jueves a las 9, y tengo que pagar la luz el viernes»: esa semana es del dentista, y
  // del viernes vale lo que leyó la IA. «La próxima semana tengo dentista el jueves y reunión el viernes» sí es para las dos.
  const taken = others.some(other => NEXT.test(norm(other.sourceText)) && norm(message).includes(norm(other.sourceText)) && !norm(other.sourceText).includes(own) && !(/^create_/.test(other.type) && /^create_/.test(type)))
  const meant = !!week && (!week.now || NEXT.test(own) || where >= 0 && at < where && !taken)
  // También cuando se fue una semana más allá.
  if (meant && week.days[name] !== date && Math.abs(Date.parse(week.days[name]) - Date.parse(date)) === 7 * 864e5) return week.days[name]
  return !week && skipsTomorrow(own, date, today) ? addCivilDays(date, 7) : date
}
/** Lo que se le dice a la IA, junto al mensaje. */
export function weekNote(message, history, today) {
  const week = weekSaid(message, history, today)
  if (week) return ` ${week.now ? 'Nombra' : 'Ya dijo que es para'} la próxima semana, que es: ${Object.entries(week.days).map(([day, date]) => `${day} ${date}`).join(', ')}. Usa esas fechas para los días que nombre de esa semana.`
  const day = today ? daysIn(message).find(name => name === WEEKDAYS[weekdayOf(addCivilDays(today, 1))] && skipsTomorrow(message, addCivilDays(today, 1), today)) : null
  return day ? ` «El próximo ${day}» no es mañana: es ${addCivilDays(today, 8)}.` : ''
}
const DAY = `(hoy|manana|${WEEKDAYS.join('|')})`
/** «Borra el de hoy a las 5… no, espera, solo el de mañana»: vale lo último que dijo. «El de hoy, no el de mañana» no es arrepentirse. */
const RETRACTS = new RegExp(`(?<![a-z])(?:(?:no+|nah|uy)\\s*[,.…]+\\s*|(?:no+[\\s,.…]+)?(?:espera|perdon|mentira|digo|me equivoque|mejor)[\\s,.…]+)+(?=(?:(?:solo|solamente|mejor|era|borra|saca|quita|elimina|cancela) )*(?:el|la|los|las) (?:del? |de este )?${DAY}\\b)`, 'g')
const lastWord = said => { const cut = [...said.matchAll(RETRACTS)].at(-1); return cut ? said.slice(cut.index + cut[0].length) : said }
/** Las que nombra de ese día: «la clase de guitarra del jueves», «este jueves no voy a guitarra», «el dentista de mañana». */
function onThatDay(message, events, today) {
  const whole = norm(message).replace(/\b(?:en|por|de) la manana\b/g, ' '), said = lastWord(whole), day = said.match(new RegExp(`\\b(?:del |de este |este |el |de )?${DAY}\\b(?! \\d)`))?.[1]
  if (!today || !day || NEXT.test(said) || new RegExp(`\\b(?:los|cada|todos) (?:los )?${day}s?\\b`).test(said) || daysIn(said).length > 1) return []
  const isDay = date => day === 'hoy' ? date === today : day === 'manana' ? date === addCivilDays(today, 1) : date > today && WEEKDAYS[weekdayOf(date)] === day
  const spoken = new Set(whole.match(/[a-z0-9]{4,}/g) || []), hits = title => (norm(title).match(/[a-z0-9]{4,}/g) || []).filter(word => spoken.has(word)).length
  const there = events.filter(event => event?.id && event.date && !event.done && !event.completed && !event.cancelled && isDay(event.date)), best = Math.max(0, ...there.map(event => hits(event.title)))
  return best ? there.filter(event => hits(event.title) === best).sort((a, b) => a.date < b.date ? -1 : a.date > b.date ? 1 : 0) : []
}
/** La única que puede ser, o la primera que viene si es la misma cosa repetida. Con dos distintas ese día, ninguna. */
export function thisOne(message, events = [], today = null) {
  const [first, second, ...rest] = onThatDay(message, events, today)
  return first && (!second || second.date !== first.date && [second, ...rest].every(event => norm(event.title) === norm(first.title))) ? first : null
}
/**
 * «Cancela la fiesta», sin decir el día: lo único que se llama así, o la primera que viene si se repite. Con dos cosas distintas, o
 * una tarea que también calza, ninguna.
 */
export function onlyNamed(message, { events = [], tasks = [] }) {
  const spoken = new Set(norm(message).match(/[a-z0-9]{4,}/g) || []), hits = title => (norm(title).match(/[a-z0-9]{4,}/g) || []).filter(word => spoken.has(word)).length
  const live = events.filter(event => event?.id && event.date && !event.done && !event.completed && !event.cancelled), best = Math.max(0, ...live.map(event => hits(event.title)))
  const there = best ? live.filter(event => hits(event.title) === best).sort((a, b) => a.date < b.date ? -1 : a.date > b.date ? 1 : 0) : []
  if (!there.length || tasks.some(task => !task?.done && hits(task?.label))) return null
  return there.every(event => norm(event.title) === norm(there[0].title)) && (there.length === 1 || there.every(event => event.repeats)) ? there[0] : null
}
/** «La clase de guitarra del jueves», y hay una todos los jueves: es la de este jueves. La IA preguntaba cuál de las tres. */
export function thisOneNote(message, events = [], today = null) {
  const one = onThatDay(message, events, today).length > 1 ? thisOne(message, events, today) : null
  return one ? ` La que nombra es la primera que viene: ${one.id}, ${one.date}. No preguntes cuál.` : ''
}
