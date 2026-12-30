// Lo que se repite: cada cuánto y hasta cuándo, tal como lo dijo la persona. Sin un último día sigue
// siempre: la app guarda la regla (RepeatRule.swift) y va poniendo las fechas. Las versiones anteriores
// a la 92 no la conocen y siguen recibiendo una cantidad de veces (`repeats` en novaContract.js).
import { hasExplicitEditIntent } from './calendarIntent.js'
import { addCivilDays } from './dateContext.js'
import { clockMentions, explicitClockEvidence } from './novaCaptureEvidence.js'
import { lastSaid } from './lastSaid.js'
import { withoutLeft } from './pointedAt.js'
import { rangeSaid } from './dateRange.js'
import { daysNamed } from './dayAsked.js'
import { justSaved } from './justSaved.js'
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']
const month = `(?:${MONTHS.join('|')}|setiembre)`, monthIndex = name => name === 'setiembre' ? 8 : MONTHS.indexOf(name)
const numbers = { un: 1, una: 1, uno: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, ocho: 8, nueve: 9, diez: 10, once: 11, doce: 12, quince: 15, veinte: 20, veintiun: 21, treinta: 30 }
const number = `(?:\\d{1,3}|${Object.keys(numbers).join('|')})`, valueOf = word => numbers[word] ?? Number(word)
const day = '(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)'
const list = `${day}(?:(?:\\s*,\\s*|\\s+(?:y|e)\\s+)?(?:\\s*(?:los|el)\\s+)?\\s*${day})*`
const daysIn = text => [...new Set([...text.matchAll(new RegExp(day, 'g'))].map(([name]) => WEEKDAYS.indexOf(name.replace(/^(sabado|domingo)s$/, '$1'))))].sort((a, b) => a - b)
/** «Los días de semana», «cada día hábil»: todos. «El primer día hábil», «un día de semana» o «en dos días hábiles» es uno, y no se repite. */
export const WORKDAYS = /\b(?<!\b(?:un|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|quince|veinte|\d{1,2}|primeros|ultimos) )dias (?:de semana|habiles|laborales)\b|\b(?:cada|todo|por) dia (?:de semana|habil|laboral)\b/
export const weekdayOf = dateISO => new Date(`${dateISO}T12:00:00Z`).getUTCDay()
const lastOf = (year, index) => new Date(Date.UTC(year, index + 1, 0)).toISOString().slice(0, 10)
const iso = (year, index, date) => `${year}-${String(index + 1).padStart(2, '0')}-${String(date).padStart(2, '0')}`

/** «¿Qué hago todos los días para dormir mejor?» no pide repetir nada; «¿me recuerdas todos los días…?», sí. */
const asked = text => String(text || '').split(/(?<=[.!?\n])\s+/).filter(part => !(/[?¿]/.test(part) && /^\W*(?:y |pero |oye )?(?:que|cual(?:es)?|cuando|como|cuant[oa]s?|por que|donde|a que hora|quien)\b/.test(norm(part)))).join(' ')

/** «Sacar la basura martes y viernes», sin «los»: así se cuenta lo de todas las semanas. «El martes y el viernes», «martes 5» o «esta semana» son fechas. */
const plainList = new RegExp(`(?<![a-z]|\\b(?:el|este|esta|proximo|del|al|de|desde|hasta|entre|ni|o) )(${day}(?:(?:\\s*,\\s*|\\s+(?:y|e)\\s+|\\s+)${day})+)\\b(?!\\s+(?:\\d|que viene|proximo))`, 'g')
const oneWeek = /\b(?:(?:esta|proxima|otra|misma) semana|semana (?:que viene|proxima|siguiente)|(?:este|proximo) (?:fin de semana|finde))\b/
export function plainDays(text) {
  const value = norm(text).replace(/\s+/g, ' ')
  return oneWeek.test(value) ? [] : [...value.matchAll(plainList)].map(match => daysIn(match[1])).filter(days => days.length > 1)
}
/** «Jueves y viernes tengo un curso»: días seguidos suelen ser los de esta semana. «Martes y jueves», un horario. */
export const isRoutine = days => days.length > 1 && days.filter(item => days.includes((item + 1) % 7)).length < days.length - 1

/**
 * «Yoga jueves y viernes a las 7», y la IA mandó solo el jueves: el viernes se perdía sin aviso. Las fechas de los otros días que
 * nombró para eso, desde la que puso. `taken`: las que ya tienen otra cosa del mismo mensaje («dentista y yoga, jueves y viernes»).
 */
export function otherDays(text, { title, dateISO }, taken = [], today = null) {
  const value = norm(text).replace(/\s+/g, ' '), cut = /[,.;\n]| (?:pero|porque|asi que|entonces|aunque|y) /
  const found = value.match(new RegExp(`(?<![a-z]|\\b(?:del?|desde|hasta|entre|ni|o|no|menos|salvo|excepto|sin|al?) )(?:(?:el|este) )?(${day}(?:(?:\\s*,\\s*|\\s+)(?:el )?${day})*\\s+(?:y|e)\\s+(?:el |este )?${day})\\b(?! \\d)`))
  if (!found) return []
  const before = value.slice(0, found.index), after = value.slice(found.index + found[0].length), own = `${before.split(cut).at(-1)} ${after.split(cut)[0]}`, days = daysIn(found[1]), from = weekdayOf(dateISO)
  const words = (norm(title).match(/[a-z0-9]{4,}/g) || []).map(word => word.slice(0, 6))
  // «El jueves y viernes no trabajo, así que yoga el jueves a las 10»: esos dos días eran de otra cosa.
  if (!days.includes(from) || daysIn(`${before} ${after}`).length || /\b(?:no|ni|nunca|tampoco|libres?|salvo|excepto|menos)\b/.test(own) || !(clockMentions(own).length || words.some(word => own.includes(word)))) return []
  // «Mi hermano llega el lunes y el jueves tengo que ir al banco»: el lunes es de lo que va antes, y no del banco.
  const lead = before.split(cut).at(-1)
  if (!words.some(word => lead.includes(word)) && lead.split(/[^a-z0-9]+/).some(word => word.length > 3 && !/^(?:agend|anot|apunt|pon|teng|tenem|quier|quisier|necesit|recuerd|acuerd|avis|agreg|crea|vamos|para|clase|hora|semana|tambien|ademas|entonces|porfa|favor|focus|hola|proxim|dale|bueno|mejor|estos?$|esta$)/.test(word))) return []
  // «Tengo clases el jueves y el viernes dentista»: si la IA se saltó el primero, que viene antes, ese día no era de esto.
  const first = daysIn(found[1].match(new RegExp(day))[0])[0]
  if (today && first !== from && addCivilDays(dateISO, -((from - first + 7) % 7)) >= today) return []
  const busy = taken.filter(Boolean).map(weekdayOf)
  return days.filter(item => item !== from && !busy.includes(item)).map(item => addCivilDays(dateISO, (item - from + 7) % 7)).sort()
}
/**
 * Lo que dijo de esa actividad y no de las otras: «regar las plantas todos los lunes y sacar la basura los martes y viernes».
 * Si los días van antes del nombre («los lunes gimnasio, los martes inglés»), lo que va antes. Sirve cuando la IA cita
 * solo la respuesta («a las 8») y los días quedaron en el mensaje anterior.
 */
export function ownStretches(title, titles, text) {
  const value = norm(text).replace(/\s+/g, ' '), words = name => [...new Set((norm(name).match(/[a-z0-9]{4,}/g) || []).map(word => word.slice(0, 6)))]
  const mine = words(title), others = titles.map(words).filter(list => list.join() !== mine.join())
  const spots = (list, own) => list.flatMap(word => [...value.matchAll(new RegExp(`(?<![a-z0-9])${word}[a-z0-9]*`, 'g'))].map(match => ({ own, at: match.index, end: match.index + match[0].length })))
  const groups = [...spots(mine.filter(word => !others.some(list => list.includes(word))), true), ...others.flatMap(list => spots(list.filter(word => !mine.includes(word)), false))]
    .sort((a, b) => a.at - b.at).reduce((list, item) => { const last = list.at(-1); if (last && last.own === item.own) last.end = Math.max(last.end, item.end); else list.push({ ...item }); return list }, [])
  if (!groups.some(group => group.own)) return []
  const first = new RegExp(`\\b(?:${day}|hoy|manana|(?:tod[oa]s l[oa]s|cada) [a-z]+)\\b`).test(value.slice(0, groups[0].at))
  return groups.flatMap((group, index) => !group.own ? [] : [...(first ? [value.slice(groups[index - 1]?.end ?? 0, group.end)] : []), ...(!first || index === groups.length - 1 ? [value.slice(group.at, groups[index + 1]?.at)] : [])])
}

/**
 * Las otras cosas de las que se habló, aunque la IA conteste solo por una: «regar las plantas» en «quiero regar las plantas
 * todos los lunes y sacar la basura los martes», y lo que Focus nombró entre «». Sin ellas, la basura se quedaba con los lunes.
 */
export function otherNames(title, text, history = []) {
  const roots = name => (norm(name).match(/[a-z0-9]{4,}/g) || []).map(word => word.slice(0, 6)), mine = roots(title)
  const said = norm(text).match(/\b[a-z]{3,}(?:ar|er|ir)\b(?: (?:a|al|la|el|las|los|mi|mis|un|una|unos|unas))* [a-z]{4,}/g) || []
  const quoted = history.filter(item => item?.role === 'assistant').slice(-4).flatMap(item => [...String(item.content || '').matchAll(/«([^»]{2,80})»/g)].map(match => match[1]))
  return [...new Set([...said, ...quoted])].filter(name => !roots(name).some(word => mine.includes(word)))
}

// «Como siempre» o «a la hora de siempre» dicen cómo, no cada cuánto; «siempre me cuesta» y «casi siempre» no son un horario.
const ALWAYS = '(?<!\\b(?:como|de|donde|para|que|cuando|desde|casi|no) )siempre(?! (?:que|y cuando|hay|se me|me (?:cuesta|olvid|pasa|atras|demor|falta|da)[a-z]*)\\b)'
/** «El lunes siempre busco a los niños»: los días que cuenta como fijos. */
export const alwaysDays = text => [...norm(text).replace(/\s+/g, ' ').matchAll(new RegExp(`(?<![a-z]|\\beste )(${list})\\b[^.;,!?\\n]{0,60}?${ALWAYS}|${ALWAYS}[^.;,!?\\n]{0,40}?\\b(?:el|los) (${list})\\b`, 'g'))].map(match => daysIn(match[1] || match[2]))
/**
 * «El lunes siempre busco a los niños a las 4 y el miércoles a la 1»: ese «siempre» vale para los dos días, cada uno a su hora.
 * Devuelve la frase del segundo dicha como de todas las semanas. Solo si después del día viene la hora y nada más.
 */
export function alwaysToo(text, scope, weekday) {
  const own = norm(text).replace(/\s+/g, ' ').trim(), clock = '(?: (?:a las?|tipo|como a las?|a eso de las?) [a-z0-9:]+(?: y (?:media|cuarto))?(?: ?(?:am|pm|hrs?)\\b| de la (?:manana|tarde|noche))?)?'
  if (own.length < 5) return null
  for (const [, rest] of norm(scope).replace(/\s+/g, ' ').matchAll(new RegExp(`(?<![a-z]|\\beste )(?:${list})\\b[^.;,!?\\n]{0,60}?${ALWAYS}([^.;,!?\\n]*)`, 'g')))
    for (const [, days, at] of rest.matchAll(new RegExp(` y (?:el |los )?(${list})(${clock})(?= y |\\s*$)`, 'g')))
      if (daysIn(days).includes(weekday) && new RegExp(`(?<![a-z])${days}${at.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}(?![a-z0-9:])`).test(own)) return `los ${days}${at}`
  return null
}

const becomes = /\b(?:es|son|era|eran|va|van|iba|iban|queda|quedan|quedaba|(?:tiene|tenia|debe|debia|deberia) (?:que )?ser|sea|sean|seria|repite|toca|tocaba)\b/
/**
 * «La basura era martes y viernes», de algo que anotó una sola vez: ahora se repite. La IA a veces borra la que está y crea
 * otra, o crea solo la del viernes. Queda como un solo cambio de la que ya tiene, así no se duplica ni se pregunta nada.
 * `repeats(texto, evento)`: esa frase dice que es de todas las semanas.
 */
export function startsRepeating(actions, { scope, events = [], today, same, repeats }) {
  const parts = norm(scope).replace(/[^\S\n]+/g, ' ').split(/[.;!?¿¡\n]| pero /).map(part => part.trim()).filter(part => becomes.test(part))
  if (!parts.length || !today) return actions
  let result = actions
  for (const event of events) {
    if (!event?.id || event.repeats || event.done || event.completed || event.cancelled || !(event.date >= today)) continue
    const words = (norm(event.title).match(/[a-z0-9]{4,}/g) || []).map(word => word.slice(0, 6))
    const part = parts.find(text => words.some(word => new RegExp(`(?<![a-z0-9])${word}`).test(text)) && repeats(text, event))
    if (!part) continue
    const mine = action => action?.targetEventId === event.id && /^(?:edit|delete)_event$/.test(action.type) || /^create_(?:event|reminder)$/.test(action?.type || '') && same(action.title || '', event.title)
    const own = result.filter(mine), first = own[0]
    if (!first) continue
    // La hora solo si la dijo junto a los días.
    const time = own.map(action => action.time).find(clock => clock && clockMentions(part).includes((Number(clock.split(':')[0]) % 12) * 60 + Number(clock.split(':')[1]))) || null
    const change = { ...first, type: 'edit_event', targetEventId: event.id, targetTaskId: null, title: '', subtitle: null, place: null, dateISO: null, time, durationMinutes: 0, category: null, alert: null, reminderOffsetMinutes: null, sourceText: part }
    result = result.flatMap(action => action === first ? [change] : mine(action) ? [] : [action])
  }
  return result
}

/** Las fechas de un rango que no da la vuelta: «de lunes a jueves», «de domingo a jueves». */
const between = (from, to) => Array.from({ length: (to - from + 7) % 7 + 1 }, (_, index) => (from + index) % 7).sort((a, b) => a - b)

// «Menos los domingos», «excepto lunes y jueves», «sin martes ni jueves», «pero no los miércoles», «los domingos no».
const some = `(?:${day}|fin(?:es)? de semana|findes?)`, joined = '(?:\\s*,\\s*|\\s+(?:y|e|o|ni)\\s+)', someList = `${some}(?:${joined}(?:(?:el|los|en|de|dias?|sin|ni)\\s+)*${some})*`
const lead = '(?:\\s*,)?\\s*(?:\\b(?:pero|y|aunque|solo que)\\s+)?', article = '(?:(?:el|los|las|en|de|dias?|para)\\s+)*'
const EXCEPT = new RegExp(`${lead}\\b(menos|excepto|salvo|quitando|sacando|saltando(?:me|nos)?|sin(?: contar)?|a excepcion de(?:l)?|(?:nunca|jamas)(?= (?:en )?(?:los|las|de noche)\\b)|(?<!\\bsi )no(?: solo| solamente| unicamente)?)\\s+${article}(${day} a ${day}|${someList})\\b`, 'g')
const NOT_THEN = new RegExp(`${lead}\\b(?:los|el)\\s+(${some}(?:(?:\\s*,\\s*|\\s+(?:y|e|ni)\\s+(?:los\\s+)?)${some})*)\\s+(?:ya )?(no|tampoco|nunca|descanso|libres?)\\b(?!\\s+(?:solo|solamente))`, 'g')
// «El jardín no lo riegues los domingos», «no tengo clases los viernes», «que nunca sea los lunes». «No olvides que los lunes…» no quita nada.
const NOT_DONE = new RegExp(`${lead}\\b(?:que )?(?:ya no mas|no|nunca|jamas)\\s+((?:(?:voy|vamos|va|van|vas|ir|iba|vuelv[oa]|volver|puedo ir|quiero ir) a\\s+|(?!(?:que|si|se que|porque|como|cuando|y|o|pero|mas|sin|solo|solamente|unicamente|olvid[a-z]*|dej(?:es|ar|e)|falt[a-z]*|pas[ae]|pierd[a-z]*|import[a-z]*|hasta|a|al)\\b)[a-z]+\\s+){1,5}?)(?:en\\s+)?(?:para\\s+)?los\\s+(?:dias\\s+)?(${someList})\\b`, 'g')
// «Que la guitarra no caiga martes ni jueves», sin «los».
const NOT_ON = new RegExp(`${lead}\\b(?:que )?(?:no|nunca)\\s+(?:me |se |le )?(?:cai|caig|qued|toqu|sea|vay|top)[a-z]*\\s+(?:(?:en|el|los)\\s+)*(${some}(?:${joined}(?:(?:el|los|en|ni)\\s+)*${some})+)\\b`, 'g')
// «Guitarra era día por medio, no todos los lunes»: corrige lo que decía, y no saca los lunes.
const NOT_EVERY = new RegExp(`${lead}\\bno (?:(?:quiero|quisiera|me gusta|queria) que )?(?:es |era |son |eran |sea |sean |seria |fuera |vaya )?(?:tod[oa]s (?:los|las) ${some}|de ${day} a ${day}\\b)`, 'g')
// «No quiero yoga de lunes a miércoles», «de lunes a miércoles no hay yoga»: salen esos días, y no son los únicos que quedan.
const NOT_SPAN = new RegExp(`${lead}\\b(?:(?:que )?(?:no|nunca|jamas)\\s+((?:(?!(?:que|si|se que|porque|como|cuando|y|o|pero|sin|solo|solamente|unicamente|olvid[a-z]*|dej(?:es|ar|e)|falt[a-z]*|pas[ae]|pierd[a-z]*|import[a-z]*|hasta|es|era|son|eran|sea|sean|seria)\\b)[a-z]+\\s+){1,7}?)de (${day}) a (${day})|de (${day}) a (${day})\\s+(?:ya )?(?:no|tampoco|nunca)(?!\\s+(?:solo|solamente|es|era|son|sea)\\b))\\b(?! \\d)`, 'g')
/** «No canceles el yoga de los lunes», «no lo muevas los lunes»: esos quedan como están. */
const NOT_TOUCH = /\b(?:cancel|borr|quit|saqu|sac|elimin|toqu|toc|muev|mov|cambi|suspend|anul|descart|salt)[a-z]*\b/
const inSome = text => { const span = text.match(new RegExp(`^(${day}) a (${day})$`)); return span ? between(daysIn(span[1])[0], daysIn(span[2])[0]) : [...new Set([...daysIn(text), ...(/\bfin(?:es)? de semana|\bfindes?/.test(text) ? [0, 6] : [])])] }
/** «De lunes a miércoles», sin fecha: los días de todas las semanas que nombra. */
export const spanDays = said => [...said.matchAll(new RegExp(`\\bde (${day}) a (${day})\\b(?! \\d)`, 'g'))].flatMap(match => between(daysIn(match[1])[0], daysIn(match[2])[0]))
/**
 * Lo que se repite sin sus excepciones, y los días que quedan fuera. `apart`: esos días van a otra hora («menos los lunes, a las 10»).
 * `always`: los que dijo de todas las semanas; «el jueves no tengo inglés» es de este jueves.
 */
export function exceptions(value) {
  const days = new Set(), apart = new Set(), always = new Set(), keep = (whole, item) => { days.add(item); if (!/\bel\b/.test(whole)) always.add(item) }
  let sure = false
  const said = value.replace(NOT_EVERY, ' ')
  const rest = said.replace(EXCEPT, (whole, word, named, at) => {
    const after = said.slice(at + whole.length)
    // «Menos el lunes 4» es una fecha, y no todos los lunes.
    if (/^\s+\d{1,2}\b(?!\s*(?::|am|pm|hrs))/.test(after)) return whole
    // «No los lunes nomás», «no solo los lunes»: también los demás.
    if (/^no\b/.test(word) && (/ /.test(word) || /^\s+(?:nomas|no mas|solamente|solo|unicamente|nada mas)\b/.test(after))) return ' '
    inSome(named).forEach(item => { keep(whole, item); if (/^\s*,?\s*(?:a las?|tipo|como a)\b/.test(after) && clockMentions(said.slice(0, at)).length) apart.add(item) })
    sure = true
    return ' '
  }).replace(NOT_ON, (whole, named) => { inSome(named).forEach(item => keep(whole, item)); sure = true; return ' ' }).replace(NOT_DONE, (whole, verb, named, at, text) => {
    // «No los corras los lunes nomás»: también los demás.
    if (NOT_TOUCH.test(verb) || /^\s+(?:nomas|no mas|solamente|solo|unicamente|nada mas)\b/.test(text.slice(at + whole.length))) return ' '
    inSome(named).forEach(item => keep(whole, item)); sure = true
    return ' '
  }).replace(NOT_SPAN, (whole, verb, from1, to1, from2, to2, at, text) => {
    if (NOT_TOUCH.test(verb || '') || /^\s+(?:nomas|no mas|solamente|solo|unicamente|nada mas)\b/.test(text.slice(at + whole.length))) return ' '
    inSome(`${from1 || from2} a ${to1 || to2}`).forEach(item => keep(whole, item)); sure = true
    return ' '
  }).replace(NOT_THEN, (whole, named, word) => { inSome(named).forEach(item => keep(whole, item)); sure ||= !/^(?:descanso|libre)/.test(word); return ' ' })
  return { rest: rest.replace(/\s+/g, ' ').trim(), days: [...days], always: [...always], apart: [...apart], sure }
}
/** La regla sin esos días. «Día por medio sin martes ni jueves» son los lunes, miércoles y viernes. `null` si no queda ninguno. */
export function withoutDays(rule, out) {
  if (!rule || !out.length || rule.pattern === 'monthly') return rule
  const all = [1, 2, 3, 4, 5, 6, 0], left = days => days.filter(item => !out.includes(item)), as = days => !days.length ? null : days.length === 7 ? { pattern: 'daily' } : days.length === 5 && !days.includes(0) && !days.includes(6) ? { pattern: 'weekdays' } : { pattern: 'weekly', weekdays: [...days].sort((a, b) => a - b) }
  if (rule.pattern === 'daily') return as(left(all))
  if (rule.pattern === 'weekdays') return as(left([1, 2, 3, 4, 5]))
  if (rule.pattern === 'weekly') { const days = left(rule.weekdays); return !days.length ? null : rule.interval > 1 ? { ...rule, weekdays: days } : as(days) }
  if (rule.pattern !== 'days' || rule.interval !== 2) return rule
  const spaced = [[1, 3, 5], [2, 4, 6]].find(days => left(days).length === days.length) || left(all).reduce((days, item) => days.length && (all.indexOf(item) - all.indexOf(days.at(-1))) < 2 ? days : [...days, item], [])
  return as(spaced)
}

/**
 * Cada cuánto: `{ pattern: 'daily' | 'weekdays' | 'weekly' | 'days' | 'monthly', weekdays, interval, monthDay, nth, weekday }`.
 * `strict`: la frase es de una sola cosa entre varias, y el día que le puso la IA tiene que calzar.
 * `plain`: también vale «martes y viernes» sin «los»; con 'any', aunque sean días seguidos.
 */
export function repeatSaid(text, dateISO, { strict = false, plain = false } = {}) {
  // «Todos los días menos los domingos» se leía como «los domingos».
  const said = norm(asked(text)).replace(/\s+/g, ' '), { rest, days: out, apart, sure } = exceptions(said), own = weekdayOf(dateISO)
  if (out.length) {
    const rule = withoutDays(repeatSaid(rest, dateISO, { plain }), out), days = rule?.pattern === 'weekdays' ? [1, 2, 3, 4, 5] : rule?.weekdays
    // «Todos los días a las 9, menos los lunes a las 10»: la de los lunes es otra.
    if (rule && apart.includes(own)) return { pattern: 'weekly', weekdays: apart.sort((a, b) => a - b) }
    if (rule) return strict && days && !days.includes(own) ? null : rule
    if (sure) return null
  }
  const value = rest !== said && !out.length ? rest : said
  const weekly = (weekdays, interval = 1) => {
    const days = weekdays.length ? weekdays : [own]
    if (strict && !days.includes(own)) return null
    if (days.length === 7 && interval === 1) return { pattern: 'daily' }
    return { pattern: 'weekly', weekdays: days, ...(interval > 1 ? { interval } : {}) }
  }
  const lists = [...value.matchAll(new RegExp(`\\b(?:todos los(?: dias)?|cada(?: dia)?|los(?: dias)?|todas las semanas (?:el|los)|cada semana (?:el|los))\\s+(${list})\\b`, 'g'))].map(match => daysIn(match[1]))
  if (!lists.length && plain) lists.push(...plainDays(value).filter(days => plain === 'any' || isRoutine(days)))
  if (!lists.length) lists.push(...alwaysDays(value))
  const named = lists.find(days => days.includes(own)) || lists[0] || null
  const range = value.match(new RegExp(`\\bde (${day}) a (${day})\\b`)) || [value.match(new RegExp(`(?<![a-z]|\\b(?:el|del|al|este) )(${day}) a (${day})\\b`))].find(match => match && between(daysIn(match[1])[0], daysIn(match[2])[0]).length > 2)
  const monthly = (rest, interval = 1) => ({ pattern: 'monthly', ...rest, ...(interval > 1 ? { interval } : {}) })
  const date = Number(dateISO.slice(8))

  // El mes y el año
  const nth = value.match(new RegExp(`\\b(primer|segundo|tercer|cuarto|ultimo) (${day}) (?:de (?:cada|todos los) mes(?:es)?|del mes)\\b`))
  const every = value.match(new RegExp(`\\bcada (${number}) (dia|semana|mes|ano)(?:e?s)?\\b`)), step = every ? valueOf(every[1]) : 0
  if (nth) return monthly({ weekday: daysIn(nth[2])[0], nth: nth[1] === 'ultimo' ? -1 : ['primer', 'segundo', 'tercer', 'cuarto'].indexOf(nth[1]) + 1 })
  const months = /\b(?:todos los anos|cada ano|anual(?:mente)?|una vez al ano)\b/.test(value) ? 12 : every?.[2] === 'ano' ? step * 12 : every?.[2] === 'mes' ? step
    : /\bmes por medio\b|\bbimestral\w*/.test(value) ? 2 : /\btrimestral\w*/.test(value) ? 3 : /\bsemestral\w*|\bcada medio ano\b/.test(value) ? 6
    : /\b(?:cada mes|todos los meses|mensual(?:mente)?|una vez al mes)\b|\b(?:de|a) fin(?:es)? de (?:cada )?mes\b(?=.*\b(?:cada|todos|siempre)\b)/.test(value) ? 1 : 0
  if (months > 0 && months <= 60) {
    const numbersSaid = [...value.matchAll(/\b(?:el|los|dia|y)(?: dia)? (\d{1,2})(?= (?:y (?:el )?\d{1,2} )?(?:de )?(?:cada|todos los) mes)/g)].map(match => Number(match[1])).filter(item => item >= 1 && item <= 31)
    const last = /\b(?:ultimo dia (?:de(?:l)?|de cada) mes|fin(?:es)? de (?:cada )?mes)\b/.test(value)
    return monthly({ monthDay: last ? 31 : numbersSaid.includes(date) || !numbersSaid.length ? date : numbersSaid[0] }, months)
  }
  // Cada tantos días o semanas. «Cada 15 días» es semana por medio, y «cada 8», cada semana.
  // «Día por medio, solo lunes, miércoles y viernes»: esos días, y no el que caiga.
  const spaced = [...lists, ...plainDays(value)].find(days => days.length > 1 && days.every(item => !days.includes((item + 1) % 7)))
  if (/\b(?:dia por medio|dia si,? (?:y )?(?:otro )?(?:dia )?no|un dia si (?:y )?(?:otro|uno|un dia) no|dejando un dia)\b/.test(value)) return spaced ? weekly(spaced) : { pattern: 'days', interval: 2 }
  const weeks = /\b(?:semanas? por medio|quincenal(?:mente)?)\b/.test(value) ? 2 : every?.[2] === 'semana' ? step : every?.[2] === 'dia' ? ({ 7: 1, 8: 1, 14: 2, 15: 2, 21: 3, 28: 4 })[step] || 0 : 0
  if (weeks) return weekly(named || [], Math.min(weeks, 26))
  if (every?.[2] === 'dia' && step >= 1 && step <= 90) return step === 1 ? { pattern: 'daily' } : { pattern: 'days', interval: step }
  // Los días de la semana
  if (/(?<!\b(?:el|del|al|este) )\blunes a viernes\b|\bentre semana\b/.test(value) || WORKDAYS.test(value)) return strict && [0, 6].includes(own) ? null : { pattern: 'weekdays' }
  if (range) return weekly(between(daysIn(range[1])[0], daysIn(range[2])[0]))
  if (/\b(?:los|todos los|cada) (?:fin(?:es)? de semana|findes?)\b/.test(value)) return weekly([0, 6])
  if (named) return weekly(named)
  if (/\b(?:todas las semanas|cada semana|semanal(?:mente)?|una vez (?:a la|por) semana)\b/.test(value)) {
    const said = daysIn(value)
    return weekly(said.includes(own) ? said : [])
  }
  if (/\b(?:todos los dias|cada dia|diari[oa]s?|diariamente|a diario|dia a dia)\b|\b(?:todas las|cada) (?:mananas?|tardes?|noches?|madrugadas?)\b|\bsiempre a las? \d/.test(value)) return { pattern: 'daily' }
  return null
}

/**
 * Hasta cuándo: `{ until }` con el último día, `{ count }` si dijo cuántas veces, `{ forever: true }` si dijo que
 * no termina, `{ unclear: true }` si dijo un final que no se entiende, o `null` si no dijo nada.
 */
export function endSaid(text, from, todayISO = from) {
  const value = norm(asked(text)).replace(/\s+/g, ' '), start = from > todayISO ? from : todayISO, [year, thisMonth] = start.split('-').map(Number)
  const next = (index, date) => { const own = iso(year, index, date); return own >= start ? own : iso(year + 1, index, date) }
  const ends = until => until && until >= start ? { until } : { unclear: true }
  const onWeekday = (name, after = start) => { const index = daysIn(name)[0]; return Array.from({ length: 7 }, (_, offset) => addCivilDays(after, offset)).find(date => weekdayOf(date) === index) }
  const sunday = date => addCivilDays(date, (7 - weekdayOf(date)) % 7)
  // «No indefinido», «no para siempre»: dice que sí termina.
  if (/(?<!\b(?:no|ni)(?: (?:es|sea|son|sean|seria|va|vaya|quiero|quede|queden|lo quiero|la quiero|los quiero|las quiero|que sea|que sean|de forma|de manera))* )\b(?:para siempre|por siempre|siempre siempre|indefinid\w*|sin (?:fin|termino|limite)|de por vida|hasta que (?:yo )?(?:te|me|lo|la|pare|diga|avise|aburra|muera)\b|hasta nuevo aviso)/.test(value)) return { forever: true }
  const times = value.match(new RegExp(`\\b(?:por|durante|solo|solamente|en total|son) (?:las |los )?(?:proxim[oa]s )?(${number}) (?:veces|sesiones|clases|repeticiones)\\b(?! (?:al|por|a la|cada|en el|diari))`))
    || value.match(new RegExp(`\\b(${number}) (?:veces|sesiones|clases) (?:en total|nomas|no mas|solamente|y (?:listo|ya))\\b`))
  if (times && valueOf(times[1]) > 1) return { count: Math.min(valueOf(times[1]), 400) }
  const span = value.match(new RegExp(`\\b(?:(?:por|durante|x)(?: el| la| los| las| lo que queda de(?:l| la)?)?|(?:los|las)(?= (?:proxim|siguient)))(?: (?:proxim[oa]s?|siguientes?))? (${number})? ?(dia|semana|mes|ano(?! nuevo))(?:e?s)?\\b(?! (?:si|por medio))`))
  if (span && (span[1] || /\b(?:proxim|siguient)/.test(span[0]))) {
    const size = span[1] ? valueOf(span[1]) : 1
    if (span[2] === 'dia') return ends(addCivilDays(from, size - 1))
    if (span[2] === 'semana') return ends(addCivilDays(from, size * 7 - 1))
    const [y, m, d] = from.split('-').map(Number), index = m - 1 + size * (span[2] === 'ano' ? 12 : 1), last = lastOf(y + Math.floor(index / 12), index % 12)
    return ends(addCivilDays(`${last.slice(0, 8)}${String(Math.min(d, Number(last.slice(8)))).padStart(2, '0')}`, -1))
  }
  // «Hasta las 6» es a qué hora termina, no el último día.
  const until = value.match(/\bhasta (?!(?:como )?(?:a )?las? \d|la una\b|el mediodia|la medianoche)(?:el |la |los |este |esta )?(.{1,60})/)?.[1]
  if (until) {
    const whole = until.match(new RegExp(`^(?:dia )?(?:${day},? )?(\\d{1,2}) de (${month})(?: (?:de|del) (\\d{4}))?\\b`)), slash = until.match(/^(\d{1,2})[/-](\d{1,2})(?:[/-](\d{4}))?\b/)
    const [date, index, own] = whole ? [Number(whole[1]), monthIndex(whole[2]), whole[3]] : slash ? [Number(slash[1]), Number(slash[2]) - 1, slash[3]] : []
    if (date) return index >= 0 && index < 12 && date <= Number(lastOf(Number(own) || year, index).slice(8)) ? ends(own ? iso(Number(own), index, date) : next(index, date)) : { unclear: true }
    const alone = until.match(new RegExp(`^(?:dia )?(?:${day},? )?(\\d{1,2})\\b(?! ?(?::|am\\b|pm\\b|hrs?\\b|horas?\\b|de la\\b|en punto))`))
    if (alone && Number(alone[1]) >= 1 && Number(alone[1]) <= 31) {
      for (let add = 0; add < 3; add++) {
        const y = year + Math.floor((thisMonth - 1 + add) / 12), m = (thisMonth - 1 + add) % 12
        if (Number(alone[1]) <= Number(lastOf(y, m).slice(8)) && iso(y, m, Number(alone[1])) >= start) return ends(iso(y, m, Number(alone[1])))
      }
    }
    if (/^pasado manana\b/.test(until)) return ends(addCivilDays(todayISO, 2))
    if (/^manana\b/.test(until)) return ends(addCivilDays(todayISO, 1))
    if (/^(?:fin(?:es)?|final(?:es)?|termino) de(?:l)? (?:este |el )?mes\b/.test(until)) return ends(lastOf(year, thisMonth - 1))
    if (/^(?:fin(?:es)?|final(?:es)?|termino) de(?:l)? (?:este |el )?ano\b/.test(until)) return ends(iso(year, 11, 31))
    if (/^(?:proximo )?(?:fin de semana|finde)\b|^(?:fin(?:es)?|final(?:es)?) de (?:la |esta )?semana\b/.test(until)) return ends(sunday(start))
    const byMonth = until.match(new RegExp(`^(?:fin(?:es)? de |finales de |mes de )?(${month})(?: (?:de|del) (\\d{4}))?\\b`))
    if (byMonth) { const at = monthIndex(byMonth[1]), y = Number(byMonth[2]) || (at + 1 < thisMonth ? year + 1 : year); return ends(lastOf(y, at)) }
    if (/^nochebuena\b/.test(until)) return ends(next(11, 24))
    if (/^navidad\b/.test(until)) return ends(next(11, 25))
    if (/^ano nuevo\b/.test(until)) return ends(next(11, 31))
    const byName = until.match(new RegExp(`^(?:proximo |otro |siguiente )?(${day})\\b( de la (?:(?:proxima|otra|siguiente) semana|semana (?:que viene|proxima|siguiente)))?`))
    if (byName?.[2]) return ends(onWeekday(byName[1], addCivilDays(sunday(todayISO), 1)))
    if (byName) return ends(onWeekday(byName[1], addCivilDays(start, start === todayISO ? 1 : 0)))
    return { unclear: true }
  }
  // «Todos los días de esta semana», «durante enero», «los martes de marzo».
  if (/\b(?:de |por |durante |toda )?esta semana\b/.test(value)) return ends(sunday(todayISO))
  if (/\b(?:la |toda la )?(?:proxima semana|otra semana|semana (?:que viene|proxima|siguiente))\b/.test(value) && !/\b(?:desde|a partir)\b/.test(value)) return ends(sunday(from))
  if (/\b(?:de|por|durante|todo) (?:todo )?este mes\b/.test(value)) return ends(lastOf(year, thisMonth - 1))
  if (/\b(?:de|por|durante|todo) (?:todo )?este ano\b/.test(value)) return ends(iso(year, 11, 31))
  // «Las primeras dos semanas de enero».
  const opening = value.match(new RegExp(`\\bprimer(?:a|as|os)? (${number} )?(dias?|semanas?|quincena) de (${month})\\b`))
  if (opening) { const at = monthIndex(opening[3]), size = (opening[1] ? valueOf(opening[1].trim()) : 1) * (opening[2].startsWith('dia') ? 1 : opening[2] === 'quincena' ? 15 : 7); return ends(addCivilDays(iso(at + 1 < thisMonth ? year + 1 : year, at, 1), size - 1)) }
  // «Que en febrero no», «en febrero ya no»: hasta fin de enero.
  const stops = value.match(new RegExp(`\\b(?:en|para) (${month})(?: ya)? no\\b(?! (?:se|me|te|es|hay|quiero|puedo) )|\\b(?:ya )?no (?:sig\\w+ |va\\w* |quiero )?en (${month})\\b`))
  if (stops) { const at = monthIndex(stops[1] || stops[2]), y = at + 1 <= thisMonth ? year + 1 : year; return ends(at ? lastOf(y, at - 1) : lastOf(y - 1, 11)) }
  // «Solo por enero», «una rutina para enero», «por el mes de enero».
  const inMonth = value.match(new RegExp(`\\b(?:(?:dias|noches|mananas|tardes|semanas|${day}) de|durante(?: todo)?(?: el mes de)?|todo(?: el mes de)?|(?:solo|solamente|unicamente|nada mas)(?: (?:por|en|para|pa|de))?(?: el mes de)?|por el mes de|(?:rutinas?|horario|habitos?|reto|desafio|propositos?)(?: nuev[oa]s?)? (?:de|para|pa|por|en)(?: el mes de)?) (${month})\\b`))
  if (inMonth) { const at = monthIndex(inMonth[1]); return ends(lastOf(at + 1 < thisMonth ? year + 1 : year, at)) }
  return null
}

const saysStart = /\b(?:desde|a partir|part(?:e|ir|iendo|imos|o)|empez\w*|empiez\w*|comenz\w*|comienz\w*|proxim[oa] (?:semana|mes|ano|lunes|martes|miercoles|jueves|viernes|sabado|domingo)|otra semana|que viene|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre)\b/

/** «Parto el lunes 4 de enero», «empezamos en febrero», «desde la próxima semana»: el primer día. */
export function startSaid(text, todayISO) {
  const value = norm(asked(text)).replace(/\s+/g, ' '), [year, thisMonth] = todayISO.split('-').map(Number)
  const starts = [...value.matchAll(/\b(?:desde|a partir del?|(?:part|empez|comenz|arranc)(?:ar|ir)?(?:e|a|en|an|ia|ian|iamos|emos|amos|imos|iendo|ando|o)?|arranqu(?:e|en|emos)|(?:empie|comien)(?:zo|za|zan|ce|cen)|(?:empe|comen)cemos)\s+(?:(?:ya|todo|recien|con todo) )?(?:desde |a partir del? )?(?=(.{1,60}))/g)].map(match => match[1])
  for (const rest of starts) {
    const named = rest.match(new RegExp(`^(?:en |el mes de |el 1(?:ero|ro)? de |principios de |a principios de )?(${month})\\b`))
    if (named) { const at = monthIndex(named[1]); return iso(at + 1 < thisMonth ? year + 1 : year, at, 1) }
    if (/^(?:el )?(?:proximo mes|mes (?:que viene|siguiente|proximo))\b/.test(rest)) return thisMonth === 12 ? iso(year + 1, 0, 1) : iso(year, thisMonth, 1)
    if (/^(?:la )?(?:proxima semana|otra semana|semana (?:que viene|proxima|siguiente))\b/.test(rest)) return addCivilDays(todayISO, 7 - (weekdayOf(todayISO) + 6) % 7)
    // «Empezar un hábito por 21 días» dice cuánto dura, y no cuándo parte.
    const day = /^(?:(?:el|la|este|esta|proxim[oa]|dia|en|del|de)\s+)*(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|\d{1,2}\b|primero|uno|manana|pasado|hoy|fin|principios|mediados|semana|quincena)/.test(rest) ? endSaid(`hasta ${rest}`, todayISO)?.until : null
    if (day && day > todayISO) return day
  }
  return null
}

/** ¿A esa regla le toca ese día? «Día por medio» o «cada 3 días» dependen de cuándo partió: ahí, siempre. */
export function fallsOn(rule, date) {
  const at = weekdayOf(date)
  if (rule.pattern === 'weekdays') return at > 0 && at < 6
  if (rule.pattern === 'weekly') return rule.weekdays.includes(at)
  if (rule.pattern !== 'monthly') return true
  const [year, index, day] = date.split('-').map(Number), last = Number(lastOf(year, index - 1).slice(8))
  if (rule.nth) return at === rule.weekday && (rule.nth < 0 ? day + 7 > last : Math.ceil(day / 7) === rule.nth)
  return day === Math.min(rule.monthDay, last)
}
/**
 * El primer día que le toca: el próximo que calza, hoy si la hora todavía no pasa. Si dijo desde cuándo, desde ahí.
 * `whole`: el mensaje entero. «Correr los martes, leer en la noche… Parto el lunes 4» lo dice una vez para todo.
 */
export function firstDay(rule, { date, time, text, context, whole = '' }) {
  const today = context?.todayISO
  if (!today) return date
  // «Desde ahora» y «desde hoy» no son otra fecha: la próxima que toca.
  const own = saysStart.test(norm(text).replace(/\b(?:desde|a partir de) (?:ahora|hoy|ya)\b|\bde (?:ahora|hoy|aqui) en adelante\b/g, ' '))
  const later = !own && whole && whole !== text ? startSaid(whole, today) : null, started = own || !!later && later <= date
  const from = own ? date : started ? later : String(time || '').padStart(5, '0') > context.currentTime24 ? today : addCivilDays(today, 1)
  const falls = item => fallsOn(rule, item)
  // «Cada 3 meses» o «semana por medio» parten el día que se dijo.
  if (rule.pattern === 'days' || rule.interval > 1) return Array.from({ length: 62 }, (_, offset) => addCivilDays(date, offset)).find(falls) || date
  return Array.from({ length: 62 }, (_, offset) => addCivilDays(from, offset)).find(falls) || date
}

/** «todos los días», «los martes y jueves»: lo que la app manda de cada una, vuelto a días de la semana. `null`: no va por semana. */
export function weekdaysOf(label) {
  const value = norm(label)
  if (/^todos los dias\b/.test(value)) return [0, 1, 2, 3, 4, 5, 6]
  if (/^de lunes a viernes\b/.test(value)) return [1, 2, 3, 4, 5]
  const days = daysIn(value)
  return days.length && !/\bmes(?:es)?\b/.test(value) ? days : null
}

/** «Ya no me lo recuerdes», «deja de avisarme», «que pare»: se termina entera, no solo la de hoy. */
export const stopsForGood = text => /\b(?:ya no (?:quiero|necesito|hace falta|voy a|mas)|ya no (?:me|nos|la|lo|se|tomo|hago|voy|vamos|entreno|tengo)\b|no (?:me |lo |la |se )?\w+ (?:mas|nunca)|nunca mas|dej[ae]\w* de|dejes de|par[ae]\w* de|que (?:pare|no siga|no se repita)|no (?:sigas|repitas)|termin[ae](?!l(?:es)?\b)\w* con|para siempre|de una vez|definitivamente)\b/.test(norm(text))
  && !/\b(?:hoy|manana|esta (?:semana|vez|noche|tarde)|solo|por ahora)\b/.test(norm(text))

const wordsOf = text => norm(text).match(/[a-z0-9ñ]{4,}/g) || []
const NOTE = ' En events, «repeats» dice cada cuánto se repite, sin término salvo «until». Si el mensaje cambia, detiene, alarga o pone fin a algo que ya se repite («ya no», «bórralo», «a las 10 mejor», «hasta el viernes», «ahora los martes y jueves», «solo este martes», «de los jueves a los viernes», «día por medio»)→UN solo edit_event o delete_event con el targetEventId de la próxima; no crees otra ni una acción por fecha. Solo un día («mañana no»)→la de ese día.'
/** Va justo antes del mensaje, solo si habla de algo que ya se repite. */
export function repeatNote(message, events = [], discussed = []) {
  const said = norm(message)
  return events.some(event => event?.repeats && (discussed.includes(event.id) || wordsOf(event.title).some(word => said.includes(word.slice(0, 5)))))
    || events.some(event => event?.repeats) && /\b(?:repit\w*|serie|todos los dias|hasta|ya no|cada)\b/.test(said) ? NOTE : ''
}

const startOf = event => String(event?.time || '').split(/\s+-\s+/)[0]
/** «8:00 PM» o «20:00», en minutos desde medianoche. */
export const startAt = event => { const at = startOf(event).match(/^(\d{1,2}):(\d{2})\s*([ap])?/i); return at ? (at[3] ? Number(at[1]) % 12 + (/p/i.test(at[3]) ? 12 : 0) : Number(at[1])) * 60 + Number(at[2]) : null }
const clockOf = minutes => `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
const ruleKey = event => `${norm(event.title).trim()}|${startOf(event)}`
/** De algo de todos los días basta con la semana que viene para saber cuál es. */
export function nearestOnly(events, most = 8) {
  const byRule = new Map()
  for (const event of events) if (event?.repeats) byRule.set(ruleKey(event), [...(byRule.get(ruleKey(event)) || []), event])
  const far = new Set([...byRule.values()].flatMap(list => list.sort((a, b) => a.date < b.date ? -1 : 1).slice(most)))
  return far.size ? events.filter(event => !far.has(event)) : events
}

/** «El inglés de los martes» dice cuál es, no cada cuánto. Va sobre el texto sin tildes. */
export const ofThose = new RegExp(`\\bde (?:todos )?(?:los|cada) (?:dias )?${list}`, 'g')
export const onDays = days => ({ weekdays: days, ...(days.length === 1 ? { weekday: days[0] } : {}) })
const plural = ['domingos', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábados'], ordinal = ['primer', 'segundo', 'tercer', 'cuarto']
/** Lo mismo que dice la app (`RepeatRule.label`), para una pregunta. */
export function saidRule(rule) {
  if (rule.pattern === 'daily') return 'todos los días'
  if (rule.pattern === 'weekdays') return 'de lunes a viernes'
  if (rule.pattern === 'days') return rule.interval === 2 ? 'día por medio' : `cada ${rule.interval} días`
  if (rule.pattern === 'monthly') {
    if (rule.nth) return `el ${rule.nth < 0 ? 'último' : ordinal[rule.nth - 1]} ${plural[rule.weekday].replace(/(sábado|domingo)s/, '$1')} de cada mes`
    return rule.interval === 12 ? 'todos los años' : rule.interval > 1 ? `cada ${rule.interval} meses` : rule.monthDay === 31 ? 'el último día de cada mes' : `el ${rule.monthDay} de cada mes`
  }
  const names = [...rule.weekdays].sort((a, b) => (a + 6) % 7 - (b + 6) % 7).map(day => plural[day]), all = names.length > 1 ? `${names.slice(0, -1).join(', ')} y ${names.at(-1)}` : names[0]
  return rule.interval > 1 ? `los ${all}, ${rule.interval === 2 ? 'semana por medio' : `cada ${rule.interval} semanas`}` : names.length > 1 ? `los ${all}` : `todos los ${all}`
}
/** «¿A qué hora te recuerdo «Regar las plantas» todos los lunes y «Sacar la basura» los martes y los viernes?»: todo lo que quedó sin hora, no solo lo primero. */
export function askHours(waiting, named = false) {
  const each = []
  for (const { title, rule } of waiting) {
    const same = each.find(item => norm(item.title).trim() === norm(title).trim())
    if (!same) each.push({ title: title.trim(), rule: { ...rule } })
    else if (same.rule.weekdays && rule.weekdays && same.rule.interval === rule.interval) same.rule.weekdays = [...new Set([...same.rule.weekdays, ...rule.weekdays])]
  }
  if (each.length === 1 && !named) return `¿A qué hora te lo recuerdo ${saidRule(each[0].rule)}?`
  const names = each.slice(0, 5).map(({ title, rule }) => `«${title.slice(0, 60)}» ${saidRule(rule)}`)
  if (names.length === 1) return `¿A qué hora te recuerdo ${names[0]}?`
  return `¿A qué hora te recuerdo ${names.slice(0, -1).join(', ')} y ${names.at(-1)}?`
}
const BECOMES = /\b(?:solo|solamente|unicamente|nomas|noma|no mas|nada mas|dej[aeo]\w*(?! de\b)|qued\w*|sean?|seria\w*|era|eran|es|son|va|van|vaya\w*|ahora|pon\w*|quier\w*|quer\w*|repit\w*|repet\w*|falt\w*|corri[jg]\w*|agend\w*|anot\w*|agreg\w*)\b/
const WHICH = new RegExp(`\\b(?:de (?:todos )?(?:los|cada) (?:dias )?(${list})|de (${day}) a (${day}))\\b(?! \\d{1,2}\\b(?! ?(?::|am|pm|hrs)))`)
/**
 * «El yoga de los lunes me cansa», «las clases de lunes a miércoles pásalas a las 8»: dice cuáles son, y no que pasen a ser solo esos días.
 * «Deja el yoga de lunes a miércoles» y «yoga de lunes a miércoles nomás», en cambio, son la regla nueva. `{ days, text }` o `null`.
 */
export function daysCited(said) {
  const found = said.match(WHICH)
  if (!found) return null
  const before = said.slice(0, found.index), after = said.slice(found.index + found[0].length)
  // «De lunes a viernes la vitamina a las 8»: el nombre va después.
  if (!before.trim() && /^\W*(?:el|la|los|las|mi|mis) (?!(?:una|dos|tres|\d))/.test(after) && !/\b(?:solo|solamente|unicamente|nomas|no mas|nada mas|mejor)\b/.test(after)) return { days: found[1] ? daysIn(found[1]) : spanDays(found[0]), text: found[0] }
  const becomes = BECOMES.test(found[1] ? before.replace(/\b(?:quier\w*|quer\w*|ahora)\b/g, ' ') : before) || /^\W*(?:mejor|nomas|noma|no mas|nada mas|solo|solamente|unicamente|y (?:listo|ya|nada mas))\b/.test(after)
  return becomes || !/\b(?:el|la|los|las|mi|mis|al|del|es[ea]|est[ea]|es[oa]s|est[oa]s)\b/.test(before) ? null : { days: found[1] ? daysIn(found[1]) : spanDays(found[0]), text: found[0] }
}
/** «Mueve el yoga de lunes a miércoles»: de un día a otro, y no tres días. Solo si estaba el primero y no el segundo. */
export function movedDay(said, current) {
  const found = said.match(new RegExp(`\\b(?:muev|mov|pas(?:a|e|o)(?:r|l|m|\\b)|cambi|corr(?:e|a|o)|traslad)[a-z]*\\b[^.;,]*?\\bde (${day}) a (${day})\\b(?! \\d)`)), from = found && daysIn(found[1])[0], into = found && daysIn(found[2])[0]
  return found && current?.includes(from) && !current.includes(into) ? [...current.filter(item => item !== from), into].sort((a, b) => a - b) : null
}
/** «De los jueves a los viernes», «los viernes en vez de los jueves»: unos días por otros, y los demás siguen. */
function swapped(said, current) {
  const oneByOne = movedDay(said, current)
  if (oneByOne) return { days: oneByOne, from: current.filter(item => !oneByOne.includes(item)), into: oneByOne.filter(item => !current.includes(item)) }
  // «El yoga de los lunes pásalo a los martes»: los demás días siguen.
  const to = said.match(new RegExp(`\\bde los (${list})(?: (?:a|para|por)|,?(?: y)?(?: (?:mejor|ahora|me|nos|se|l[oa]s?))* (?:pas|muev|mov|cambi|corr|dej|pon)[a-z]*(?: mejor)?(?: (?:a|para|por|en))?) los (${list})\\b`)), instead = '(?:en (?:vez|lugar) de|no)'
  const after = to ? null : said.match(new RegExp(`\\blos (${list}),? (?:y )?${instead} (?:los )?(${list})\\b`)), before = to || after ? null : said.match(new RegExp(`\\b${instead} (?:los )?(${list}),? (?:[a-zñ]+ ){0,5}los (${list})\\b`))
  const [from, into] = to ? [to[1], to[2]] : after ? [after[2], after[1]] : before ? [before[1], before[2]] : []
  if (!from || !current) return null
  const old = daysIn(from), fresh = daysIn(into)
  return old.every(item => current.includes(item)) && !old.some(item => fresh.includes(item)) ? { days: [...new Set([...current.filter(item => !old.includes(item)), ...fresh])].sort((a, b) => a - b), from: old, into: fresh } : null
}
/** «Los martes a las 9 y los viernes a las 8»: la hora que le puso a cada día. «El martes a las 9 y el viernes a las 8» son dos fechas. */
export function hoursPerDay(said) {
  const marks = [...said.matchAll(new RegExp(`(?<![a-z])${list}\\b`, 'g'))], hours = new Map()
  if (marks.length < 2 || !/\b(?:los|cada|tod[oa]s|siempre)\b/.test(said) && marks.some(mark => /\b(?:el|este|del|al|proximo) $/.test(said.slice(0, mark.index)))) return hours
  // «A las 9 los martes y a las 8 los viernes»: la hora va antes.
  const before = clockMentions(said.slice(0, marks[0].index)).length > 0 && !clockMentions(said.slice(marks.at(-1).index)).length
  for (const [index, mark] of marks.entries()) {
    const near = before ? said.slice(index ? marks[index - 1].index + marks[index - 1][0].length : 0, mark.index) : said.slice(mark.index + mark[0].length, marks[index + 1]?.index)
    const clocks = clockMentions(near), exact = explicitClockEvidence(near.trim())
    if (clocks.length === 1) for (const item of daysIn(mark[0])) hours.set(item, { clock: clocks[0], exact })
  }
  return hours
}
export const wire = ({ weekdays, ...rule }) => ({ ...rule, ...(weekdays ? onDays(weekdays) : {}) })
const someMonths = `${month}(?:(?:,| y| e| a| hasta) ${month})*`, fecha = `(?:${month}|(?:${day} )?\\d{1,2}(?: de ${month})?)`
const closes = '(?:no (?:siga|sigue|va|hay|voy|mas|se repit[a-z]*)|ya no|pare|pare?n|termin[ae]n?|se acab[a-z]*|nada)'
/** «Después de febrero que no siga», «era solo enero y febrero»: también dicen hasta cuándo. Con otra hora u otros días, no: «solo en febrero a las 8». */
function sayingUntil(said) {
  if (/\bhasta\b/.test(said)) return said
  const after = said.match(new RegExp(`\\bdespues del? (${fecha})\\b(?=[^.;]{0,30}\\b${closes}\\b)`)) || said.match(new RegExp(`\\b${closes}\\b[^.;]{0,25}\\bdespues del? (${fecha})\\b`))
  if (after) return `${said} hasta ${after[1]}`
  const only = clockMentions(said).length || /\b(?:cambi|muev|mov|pas[ae]|corr|adelant|atras)[a-z]*\b/.test(said) ? null
    : said.match(new RegExp(`\\b(?:solo|solamente|unicamente|nada mas)(?: (?:era|es|son|va|por|para|pa|en|durante|de))* (${someMonths})\\b(?= *(?:$|[,.;:!)]|(?:y|e|po|pues|porfa|por favor|nomas|no mas|nada mas|entonces|despues|solamente|ya|eso)\\b))|\\b(${someMonths}) (?:nomas|no mas|solamente|nada mas)\\b`))
  const last = only && [...(only[1] || only[2]).matchAll(new RegExp(month, 'g'))].at(-1)[0]
  return last ? `${said} hasta ${last}` : said
}
/**
 * «Era solo enero y febrero, después que no siga. ¿Cómo quedó?», y la IA contesta «quedó hasta febrero» sin cambiar nada: la
 * actividad de la que venían hablando, o la que nombra, termina el día que dijo. Con dos, o si lo pregunta, decide la IA.
 */
export function unsaidEnd(message, { events = [], history = [] } = {}, today = null) {
  const said = norm((String(message || '').match(/[^.;!?\n]+[.;!?\n]*/g) || []).filter(part => !/[?¿]/.test(part)).join(' ')).replace(/\s+/g, ' ').trim(), told = sayingUntil(said)
  if (!today || !said || said.length > 300 || /\bno (?:me |lo |la )?(?:recuerd|avis)/.test(said) || told === said && !/\b(?:solo|solamente) (?:es |son |va |era )?hasta\b|\bhasta [^.;,]{2,40} (?:nomas|no mas|solamente)\b/.test(said)) return null
  const until = endSaid(told, today, today)?.until
  const live = until ? events.filter(event => event?.repeats && event.date >= today).sort((a, b) => a.date < b.date ? -1 : 1) : []
  const named = live.filter(event => said.includes(norm(event.title).trim())), last = norm(lastSaid(history))
  const shown = named.length ? named : live.filter(event => last.includes(norm(event.title).trim()))
  return shown.length && new Set(shown.map(ruleKey)).size === 1 && shown[0].until !== until ? shown[0] : null
}
/** «La basura déjala los martes a las 9 y los viernes a las 8», y la IA pregunta justo eso: está todo dicho. La que nombra, si es una. */
export function unsaidHours(message, events = [], today = null) {
  const said = norm(message).replace(/\s+/g, ' ').trim(), hours = today && !/[?¿]/.test(said) ? hoursPerDay(said) : new Map()
  if (hours.size < 2) return null
  const words = event => { const list = wordsOf(event.title); return list.length > 1 && /(?:ar|er|ir)$/.test(list[0]) ? list.slice(1) : list }
  const named = events.filter(event => event?.repeats && event.date >= today && words(event).length && words(event).every(word => said.includes(word.slice(0, 6)))).sort((a, b) => a.date < b.date ? -1 : 1)
  const current = named.length && new Set(named.map(ruleKey)).size === 1 ? weekdaysOf(named[0].repeats) : null
  return current && [...hours.keys()].every(item => current.includes(item)) ? named[0] : null
}
/** «Solo los lunes desde el 5, borra las de martes y jueves»: no se termina, cambia de días. */
function newDays(said, current) {
  const named = current && said.match(new RegExp(`\\b(?:solo|solamente|qued(?:e|en|a|an|aria|arian)|pas(?:e|en|a|an|ar)|ahora|cambia(?:n|las?|los?)?|dej(?:a|al[oa]s?)|sean?|van?)(?: (?:solo|a|para|en))* los (${list})\\b`))?.[1]
  const days = named ? daysIn(named) : []
  return days.some(item => !current.includes(item)) ? days : null
}
const equal = (a, b) => a.length === b.length && a.every(item => b.includes(item))

const everyWord = /\b(?:tod[oa]s|siempre|de ahora en adelante|de aqui en adelante|desde|a partir|la serie)\b|\b(?:cambi|borr|elimin|cancel|muev|pon|pas|quit|corr|adelant|atras|saca)[a-z]*l[oa]s\b/
const oneDay = /\b(?:hoy|manana|pasado|lunes|martes|miercoles|jueves|viernes|sabado|domingo|fecha|feriado|navidad|ano nuevo)\b|\b(?:el|dia) \d{1,2}\b(?! ?:)/
/** «El del lunes 4», «la de mañana»: habla de un día, y no de todos. */
export const namesOneDay = text => { const said = norm(text).replace(ofThose, ' ').replace(/\b(?:la|esta|por la|en la|de la) manana\b/g, ' '); return oneDay.test(said) && !everyWord.test(said) && !new RegExp(`\\b(?:los|cada) (?:dias )?(?:${list})\\b`).test(said) }
/** «Hoy», «mañana», «el jueves», «el 24»: ¿nombra esa fecha? */
const namesDate = (said, date, today) => date === today && /\bhoy\b/.test(said) || date === addCivilDays(today, 2) && /\bpasado manana\b/.test(said)
  || date === addCivilDays(today, 1) && /(?<!\b(?:la|esta|pasado) )\bmanana\b/.test(said) || new RegExp(`\\b${WEEKDAYS[weekdayOf(date)]}\\b(?: ${Number(date.slice(8))}\\b|(?! \\d{1,2}\\b(?! ?(?::|am|pm|hrs|de la|y (?:media|cuarto)))))`).test(said) || new RegExp(`\\b(?:el|dia|del) ${Number(date.slice(8))}\\b(?! ?:)`).test(said)
/** «…excepto los lunes», «…menos el miércoles 6»: lo que se queda como está. */
const SPARES = new RegExp(`,?\\s*\\b(?:menos|excepto|salvo|sin contar|a excepcion de)\\s+(?:(?:el|la|los|las|del?|en|dias?)\\s+)*(${day} a ${day}|${someList}|hoy|(?:pasado )?manana|\\d{1,2})(?: \\d{1,2})?(?: de ${month})?\\b(?! ?(?::|am|pm|hrs|minut|hora))`)
/** «…, el de los miércoles déjalo», «…y los viernes sigue igual»: tampoco se toca. */
const STAYS = new RegExp(`,?\\s*(?:\\b(?:y|pero)\\s+)?\\b(?:(?:el|la|l[oa]s) (?:de )?)?(?:los|de) (?:${list}|${day} a ${day})\\s+(?:(?:me |se |que )?(?:dej[ae]l[oa]s?|qued[ae]n?|sig[au]en?|sigue|manten[a-z]*|conserv[a-z]*))\\b(?: (?:igual|como estan?|asi|ahi|nomas))*(?! (?:a las?|solo|para|en)\\b)`, 'g')
/** Los días de la semana que nombra en general: «los lunes», «de lunes a miércoles». */
export const daysPointed = text => [...new Set([...norm(text).matchAll(new RegExp(`\\b(?:los|cada|todos los)(?: dias)? (${list}|fines de semana|findes)\\b`, 'g'))].flatMap(match => inSome(match[1])).concat(spanDays(norm(text))))].sort((a, b) => a - b)
/** «Cancela el yoga del 4 al 8»: esas fechas, y no la rutina entera. `{ from, to }` o `null`. */
const spanIn = (said, today, near) => { const found = rangeSaid(said, today, { near }); return found && !found.habit ? found : null }
/** «Voy a estar de viaje del 4 al 8, cancela el yoga y el inglés»: las fechas las dijo para las dos. */
const AWAY = /\b(?:es[oa]s (?:dias|fechas|semanas?)|durante|mientras|entonces|viaj\w*|vacacion\w*|fuera|voy a estar|vamos a estar|estare|estaremos|estoy)\b/
/** «El jueves y el viernes no voy a yoga», «mañana y pasado»: los días de esa lista, y no solo el primero que escribió la IA. */
const dayRef = `(?:pasado manana|pasado|manana|hoy|(?:${day})(?: \\d{1,2})?|\\d{1,2})(?: de (?:${MONTHS.join('|')}))?`
const DAY_LIST = new RegExp(`(?<![a-z0-9])(?:el |del )?${dayRef}(?:(?:\\s*,\\s*(?:y |e |ni )?|\\s+(?:y|e|ni)\\s+)(?:tambien |tampoco )?(?:el |del |el del |la del |la de |el de )?${dayRef})+(?![a-z0-9:/])`)
function daysListed(said, today) {
  const text = said.replace(/\b(?:la|esta|por la|en la|de la) manana\b/g, ' ').match(DAY_LIST)?.[0]
  return text && !/^\d/.test(text) ? daysNamed(text.replace(/\bpasado\b(?! manana)/g, 'pasado manana'), [], today).filter(date => date >= today) : []
}
/** «Los días de semana», «entre semana»: de lunes a viernes. */
const asWeekdays = said => said.replace(/\b(?:(?:de |en |para |durante )?(?:(?:los )?(?<!\b(?:un|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|quince|veinte|\d{1,2}|primeros|ultimos) )dias (?:de semana|habiles|laborales|de trabajo)|cada dia (?:de semana|habil|laboral|de trabajo))|(?:de )?entre semana|(?:en|durante) la semana(?= (?:a|es|pon|mejor|dej|pas)\b|\W*$))\b/g, 'de lunes a viernes')
/** ¿Focus acaba de dejarlo repitiéndose? «Listo. Te dejé «Yoga» todos los martes…», y no «Listo. «Yoga» queda…», que cambia uno de antes. */
const justCreated = (last, title) => { const name = norm(title).trim(); return !!name && last.split('\n').some(line => line.includes(name) && /hasta que me digas que pare|, hasta el \d/.test(line) && (/\bte deje «/.test(line) || /^\s*•/.test(line) && !/«[^»]+» (?:queda|ya no)\b/.test(line))) }
const reading = { namesDate: (...said) => namesDate(...said), weekdayOf, daysIn: text => inSome(text), addDays: addCivilDays }
/** «No todos los días» → «¿Qué días dejo «X»?» → «lunes y miércoles»: contesta eso. */
const asksWhichDays = (last, title) => { const [, asked] = last.match(/¿que dias dejo «([^»]+)»\?\W*$/) || []; return !!asked && norm(title).startsWith(asked.trim()) }
/** Lo que corrige de eso recién guardado, si el mensaje no dice nada más. */
const correction = (text, target, mine, history, today) => {
  if (history?.at?.(-1)?.role === 'user') return null
  const last = norm(lastSaid(history || [])), asked = asksWhichDays(last, target.title)
  return asked || justCreated(last, target.title) ? justSaved(asked ? String(text).split('\n').at(-1) : text, { title: target.title, mine, current: weekdaysOf(target.repeats), today, asked, ...reading }) : null
}
const NOW_ON = new RegExp(`\\b(?:va(?:n|ya|yan)? a ser|va(?:n|ya|yan)?|ahora|qued[ae]n?|dej[ae](?:l[oa]s?|r|n)?|pas[ae](?:l[oa]s?|r|n)?|cambi[ae](?:l[oa]s?|r|n)?|muev[ae](?:l[oa]s?|n)?|mover|mejor|son|es|era|eran|sean?|seran?)(?: (?:el|la|los|las|mi|mis) (?!${day})[a-z]+)?(?: (?:a|para|en|solo|ahora|mejor|los|dias))* ${day}\\b`)
/** Qué cambia de algo que se repite: `change` con la regla entera, o vacío si es solo la de un día. */
function ruleChange(group, all, { scope, history, events, context, phraseOf, wordsOf }) {
  const [{ action, target }] = group, deleting = action.type === 'delete_event', today = context.todayISO
  const mine = events.filter(event => event?.repeats && event.date >= today && ruleKey(event) === ruleKey(target)).sort((a, b) => a.date < b.date ? -1 : 1)
  if (!mine.length) return null
  // Borra las de antes y crea la de los lunes: todo el mensaje habla de lo mismo.
  const alone = all.every(item => item?.targetEventId ? ruleKey(events.find(event => event?.id === item.targetEventId) || {}) === ruleKey(target) : /^create_(?:event|reminder)$/.test(item?.type || '') && norm(item.title).trim() === norm(target.title).trim())
  // «Adelanta el del lunes 4, y el extra déjalo para el viernes 8»: el primero habla de un solo día, aunque todo sea del ensayo.
  const cited = !deleting && alone && all.length > group.length && norm(scope).includes(norm(action.sourceText).trim()) && hasExplicitEditIntent(action.sourceText) && namesOneDay(action.sourceText)
  // «Los lunes a las 8 y los martes no hay»: cada una habla de sus días.
  const pointedOwn = daysPointed(action.sourceText), byDays = !cited && alone && all.length > group.length && pointedOwn.length > 0 && norm(scope).replace(/\s+/g, ' ').includes(norm(action.sourceText).replace(/\s+/g, ' ').trim())
    && all.some(item => { const other = daysPointed(item?.sourceText); return item !== action && other.length > 0 && !equal(other, pointedOwn) })
  const own = cited || byDays ? action.sourceText : all.length > group.length && !alone ? wordsOf?.(target.title) || phraseOf(action.sourceText, scope)?.phrase || scope : scope
  const recent = correction(own, target, mine, history, today)
  const whole1 = asWeekdays(recent?.said || withoutLeft(own).replace(deleting ? STAYS : /$^/, ' ')), spare = whole1.match(SPARES), said = spare ? whole1.replace(SPARES, ' ').replace(/\s+/g, ' ') : whole1, spareDays = spare && /\b(?:los|en|de|fines|findes)\b|^[a-z]+ a [a-z]+$|,| y | ni /.test(spare[0].replace(/\b(?:menos|excepto|salvo|sin contar|a excepcion de)\b/, '')) && !new RegExp(`\\b(?:el|del) (?:${day}|\\d)`).test(spare[0]) ? inSome(spare[1]) : []
  const spares = event => !!spare && (spareDays.length ? spareDays.includes(weekdayOf(event.date)) : namesDate(spare[0], event.date, today)), current = weekdaysOf(target.repeats), name = norm(target.title).trim()
  const last = norm(lastSaid(history)), asked = (last.match(/¿[^¿?]*\?/g) || []).at(-1) || ''
  // «¿Quito solo la de hoy?», «ya, quítala»: es esa, no la rutina entera.
  // «Sigue en tu agenda hoy a las 21:00. ¿Lo quito?», «sí»: también. Con «todos los días» en lo que dijo Focus, no.
  const thatOne = /\b(?:lo|la) (?:quit|borr|elimin|sac|cancel|muev|cambi|pas|corr)[a-z]*\b|\b(?:quitar|borrar|eliminar|sacar|cancelar|mover|cambiar|pasar|correr)l[oa]\b/.test(asked) && !new RegExp(`\\b(?:tod[oa]s|cada|siempre|serie|se repite|los ${list})\\b`).test(last)
    && new Set(mine.filter(event => namesDate(last, event.date, today)).map(event => event.date)).size === 1
  const offered = oneDay.test(said) || /\btod[oa]s\b/.test(asked) ? '' : new RegExp(`\\b(?:la|el) (?:de (?:hoy|manana)|del? ${list})\\b|\\bsolo es[ao]s?\\b`).test(asked) ? asked : thatOne ? last : ''
  const fresh = last.split('\n').some(line => line.includes(name) && /hasta que me digas que pare|, hasta el \d|\(\d+ proximas\)/.test(line))
  // «Desde el 5»: la fecha que dijo, y no la primera que calza con los días nuevos.
  const from = /\b(?:desde|a partir)\b/.test(said), told = from ? startSaid(said, today) : null, since = told || (from ? action.dateISO && action.dateISO >= today ? action.dateISO : target.date : null)
  const lead = (since && mine.find(event => event.date >= since)) || mine[0]
  const others = new Set(mine.filter(event => event !== lead).map(event => event.id))
  // «Desde febrero el yoga es a las 8», y solo se ven dos semanas: cambiarlo desde hoy no es lo que pidió.
  if (told && told > mine.at(-1).date && mine.length > 7) return { beyond: { from: told, to: null, seen: mine.at(-1).date }, action: { ...action, targetEventId: lead.id }, others }
  const found = (change, rest = {}) => ({ action: { ...action, type: 'edit_event', ...(deleting && !rest.reaches ? { type: 'delete_event' } : {}), targetEventId: lead.id, dateISO: null, ...(rest.reaches ? rest.fields : {}) }, change: { scope: 'series', ...change }, others, fresh, since: told && lead !== mine[0] ? lead.date : null, ...rest })
  const only = (all, removes) => { const list = all.filter(event => !spares(event)); return list.length ? { only: list, all: mine, removes, fresh } : { asks: true, action: { ...action, targetEventId: lead.id }, others } }

  if (recent?.asksDays) return { asksDays: true, action: { ...action, targetEventId: lead.id }, others }
  // «Menos los domingos»: los demás días siguen igual.
  if (recent?.out || recent?.days || recent?.every) {
    const left = recent.days || recent.out && current?.filter(item => !recent.out.includes(item)) || []
    const rule = recent.every ? repeatSaid(recent.every, target.date) : left.length && !equal(left, current || []) ? withoutDays({ pattern: 'daily' }, [0, 1, 2, 3, 4, 5, 6].filter(item => !left.includes(item))) : null
    if (rule) return found({ recurrence: wire(rule) }, { reaches: true, whole: true, fields: { time: recent.at ? action.time : null, durationMinutes: 0 } })
  }
  // «Solo este martes»: queda ese y no siguen los demás. Los de antes de ese, si los hay, tampoco.
  if (recent?.kept) {
    const last1 = recent.kept.at(-1), ids = event => new Set(mine.filter(other => other !== event).map(other => other.id)), first = recent.kept[0]
    const keeps = { action: { ...action, type: 'edit_event', targetEventId: first.id, dateISO: null, time: recent.at ? action.time : null, durationMinutes: 0 }, change: { scope: 'series', until: last1.date }, others: ids(first), fresh, reaches: true, once: recent.kept.length === 1 ? first.date : null }
    return { whole: true, each: [...mine.filter(event => event.date < last1.date && !recent.kept.includes(event)).map(event => ({ action: { ...action, type: 'delete_event', targetEventId: event.id, dateISO: null, time: null, durationMinutes: 0 }, change: {}, others: ids(event), fresh, stops: true })), keeps] }
  }
  // Hasta cuándo. «No me lo recuerdes hasta el lunes» es una pausa; «solo hasta el lunes», el final.
  const ending = sayingUntil(said), ends = /\bhasta\b|\b(?:por|durante|x) (?:los |las )?(?:proxim[oa]s )?(?:\d{1,3}|una?|dos|tres|cuatro|cinco|seis|siete|ocho|diez|quince)? ?(?:dia|semana|mes|ano(?! nuevo))|\bpara siempre\b|\bindefinid|\bsin (?:fin|termino)\b|\bveces\b|\b(?:termin(?!al(?:es)?\b)|acab)\w* (?:el|en) /.test(ending)
  // «Déjalo por 21 días» se cuenta desde que parte.
  const end = ends ? endSaid(ending.replace(/\b(?:que )?(?:termin(?!al(?:es)?\b)|acab)\w* (?=(?:el|en) )/g, 'hasta ').replace(/\bhasta en /g, 'hasta '), mine[0].date, today) : null
  const declines = /\b(?:no|sin) (?:me |lo |la |nos |te )?(?:record\w*|recuerd\w*|avis\w*|pong\w*|despiert\w*|voy|vamos|ire|tomo|hago|tengo|hay)\b/.test(said)
  // «Pausa la pastilla hasta el lunes»: esos días no, y después sigue igual.
  const holds = /\b(?:paus\w*|suspend\w*|congel\w*)\b/.test(said), takesOff = /(?<!\bno (?:me |te |se |l[oa]s? )*)\b(?:cancel|anul|quit|sac(?!o\b)|elimin|borr)[a-z]*\b/.test(said) && !action.time, pauses = deleting || declines || holds || takesOff
  const until = end?.until || (end?.count ? mine[Math.min(end.count, mine.length) - 1].date : null)
  // Los días que nombró para decir cuáles: los que se quitan, o los que cambian. Los demás siguen igual.
  const which = daysCited(said), pointed = [...said.matchAll(new RegExp(`\\b(?:los|cada|todos los)(?: dias)? (${list}|fines de semana|findes)\\b`, 'g'))].flatMap(match => inSome(match[1])).concat(deleting ? spanDays(said) : which?.days || [])
  // «Todos los días a las 8 menos los domingos»: es la regla entera, y los domingos ya no van.
  if (!deleting && spareDays.length && current && /\b(?:todos los dias|cada dia|a diario|diariamente)\b/.test(said)) return found({ recurrence: wire(withoutDays({ pattern: 'daily' }, spareDays)), ...(until ? { until } : {}) }, { reaches: true, fields: { time: action.time && clockMentions(said).length ? action.time : null, durationMinutes: 0 } })
  // «Cancela el yoga excepto los lunes»: salen los demás.
  if (!pointed.length && spareDays.length && current) pointed.push(...current.filter(item => !spareDays.includes(item)))
  const ofThem = list => pointed.length ? list.filter(event => pointed.includes(weekdayOf(event.date))) : list, onlyThose = /\b(?:solo|solamente|unicamente|nada mas)(?: [a-z]+){0,4}? de los /.test(said)
  // «Del 4 al 8 no puedo ir a yoga ni a inglés»: el rango no es de una sola de las dos.
  const everyones = text => { const range = all.length > 1 ? spanIn(norm(text), today, null) : null; return !!range && !all.some(item => norm(item?.sourceText).replace(/\s+/g, ' ').includes(range.text)) }
  // «Cancela el yoga del 4 al 8» proponía borrar todos los yogas, y «del 4 al 8 el yoga es a las 8» los cambiaba todos. Son esas fechas.
  const span = /\bdesde\b[^.;]*\b(?:tod[oa]s|cada|siempre)\b/.test(said) ? null : spanIn(said, today, action.dateISO || target.date) || (!oneDay.test(said) && (AWAY.test(norm(scope)) || everyones(scope)) ? spanIn(norm(scope), today, null) : null)
  if (span && (pauses || action.time || action.durationMinutes || action.alert || action.place)) {
    const those = ofThem(mine.filter(event => event.date >= span.from && event.date <= span.to)), seen = mine.at(-1).date
    // La app manda las próximas 14 fechas: de más allá no se puede quitar nada todavía, y se dice.
    if (those.length) return { ...only(those, pauses), ...(span.to > seen && mine.length > 7 ? { short: { seen, to: span.to } } : {}) }
    return { [span.from > seen ? 'beyond' : 'none']: { ...span, seen }, action: { ...action, targetEventId: lead.id }, others }
  }
  // «Los próximos dos lunes», «las próximas tres clases»: esas.
  const nextOnes = said.match(new RegExp(`\\b(?:(?:proxim[oa]s|siguientes) (${number})|(${number}) (?:proxim[oa]s|siguientes))(?: (${day}))?(?! (?:dias?|semanas?|mes(?:es)?|horas?|minutos?)\\b)`))
  if (nextOnes && (pauses || action.time)) return only((nextOnes[3] ? mine.filter(event => daysIn(nextOnes[3]).includes(weekdayOf(event.date))) : mine).slice(0, valueOf(nextOnes[1] || nextOnes[2])), pauses)
  // «Cancela el yoga de los lunes de enero»: los de ese mes, y los demás siguen.
  const inMonth = pauses && pointed.length && !until ? said.match(new RegExp(`\\b(?:de|en|durante|por|todo) (${month})\\b`)) : null
  if (inMonth && !/\b(?:el|del|dia) \d{1,2}\b/.test(said)) {
    const index = monthIndex(inMonth[1]), [year, now] = today.split('-').map(Number), last = lastOf(index + 1 < now ? year + 1 : year, index), first = `${last.slice(0, 7)}-01`, those = ofThem(mine.filter(event => event.date >= first && event.date <= last)), seen = mine.at(-1).date
    if (those.length) return { ...only(those, true), ...(last > seen && mine.length > 7 ? { short: { seen, to: last } } : {}) }
    if (first > seen) return { beyond: { from: first, to: last, seen }, action: { ...action, targetEventId: lead.id }, others }
  }
  // «Cancela el yoga por una semana», «pausa la pastilla por dos semanas»: descansa ese tiempo y sigue; no es que termine ahí.
  if (until && pauses && !/\bhasta\b/.test(said) && !/\b(?:solo|solamente|nomas|no mas|ultim[oa]|quedan?|que dure|dejal[oa]s?)\b/.test(said) && /\b(?:por|durante|x) /.test(said)) {
    const rest = ofThem(mine.filter(event => event.date <= until && !(since && event.date < since)))
    return { ...only(rest, true), ...(rest.length && until > mine.at(-1).date && mine.length > 7 ? { short: { seen: mine.at(-1).date, to: until } } : {}) }
  }
  const others2 = deleting ? newDays(said, current) : null
  if (others2) return found({ recurrence: wire({ pattern: 'weekly', weekdays: others2 }), ...(until ? { until } : {}) }, { reaches: true, fields: { time: null, durationMinutes: 0 } })
  // «Pasa el yoga a jueves y viernes», «ahora es martes y miércoles»: ya se repite, así que son sus días aunque vayan seguidos.
  const plain = NOW_ON.test(said) ? 'any' : true
  const pattern = deleting ? null : repeatSaid(onlyThose ? said : said.replace(ofThose, ' ').replace(which?.text || ' ', ' '), target.date, { plain }), next = pattern && (pattern.pattern === 'daily' ? [0, 1, 2, 3, 4, 5, 6] : pattern.pattern === 'weekdays' ? [1, 2, 3, 4, 5] : pattern.interval > 1 ? null : pattern.weekdays)
  const renewed = !!pattern && !(next && current ? equal(next, current) : norm(saidRule(pattern)) === norm(target.repeats))
  // «Pausa el yoga hasta febrero»: vuelve cuando parte febrero.
  const resumes = until && pauses && new RegExp(`\\bhasta (?:el mes de |que (?:llegue|sea|empiece) )?${month}\\b`).test(said) ? `${until.slice(0, 7)}-01` : until
  if (until && pauses && /\bhasta\b/.test(said) && !/\b(?:solo|solamente|nomas|no mas|ultim[oa])\b/.test(said)) {
    const rest = ofThem(mine.filter(event => event.date < resumes))
    // «Pausa el yoga de los lunes hasta febrero»: los que se alcanzan a ver, y se dice cuáles faltan.
    if (rest.length && resumes > addCivilDays(mine.at(-1).date, 1) && mine.length > 7) return { ...only(rest, true), short: { seen: mine.at(-1).date, to: addCivilDays(resumes, -1) } }
    return only(rest, true)
  }
  if (holds && !until) return { asksPause: true, action: { ...action, targetEventId: lead.id }, others }
  if (end?.unclear && !pauses) return { asksEnd: true, action: { ...action, targetEventId: lead.id }, others }
  const fields = { time: deleting ? null : action.time && startOf({ time: action.time }) !== '' && !/\bhasta las? \d/.test(said) ? action.time : null, durationMinutes: 0 }
  if (until || end?.forever) return found({ ...(until ? { until } : { forever: true }), ...(renewed ? { recurrence: wire(pattern) } : {}) }, { reaches: true, fields })
  // «Esta semana no», «la próxima semana a las 9»: solo esas.
  const sunday = addCivilDays(today, (7 - weekdayOf(today)) % 7)
  // «Esta semana no voy a yoga el jueves», «cancela el de esta semana de lunes a miércoles»: de esa semana, los que nombró.
  const named = list => { const own = list.filter(event => namesDate(said.replace(/\b(?:esta|la) semana\b/g, ' '), event.date, today)); return own.length ? own : ofThem(list) }
  // «El fin de semana a las 10»: el que viene. «Los fines de semana», todos.
  if (!deleting && action.time && /\b(?:el|este|ese|proximo) (?:fin de semana|finde)\b/.test(said)) { const those = mine.filter(event => [0, 6].includes(weekdayOf(event.date)) && event.date <= addCivilDays(sunday, /\bproximo\b/.test(said) && [0, 6].includes(weekdayOf(today)) ? 7 : 0)); if (those.length) return only(those, false) }
  if (/\besta semana\b/.test(said)) return only(named(mine.filter(event => event.date <= sunday)), deleting)
  if (!from && /\b(?:la )?(?:proxima semana|otra semana|semana (?:que viene|proxima|siguiente))\b/.test(said)) return only(named(mine.filter(event => event.date > sunday && event.date <= addCivilDays(sunday, 7))), deleting)

  // «Los martes a las 9 y los viernes a las 8»: cada día con su hora. El que ya estaba a esa hora no se toca.
  const sole = all.every(item => ruleKey(events.find(event => event?.id === item?.targetEventId) || {}) === ruleKey(target))
  const perDay = deleting || !current ? new Map() : [said, ...(sole ? [norm(scope).replace(/\s+/g, ' ')] : [])].map(hoursPerDay).find(hours => hours.size > 1) || new Map()
  if (perDay.size > 1 && [...perDay.keys()].every(item => current.includes(item)) && startAt(target) !== null) {
    const was = startAt(target), hour = ({ clock, exact }) => exact ? startAt({ time: exact }) : [clock, clock + 720].sort((a, b) => Math.abs(a - was) - Math.abs(b - was))[0]
    const byHour = new Map()
    for (const [item, told] of perDay) if (hour(told) !== was) byHour.set(hour(told), [...(byHour.get(hour(told)) || []), item].sort((a, b) => a - b))
    if (!byHour.size) return { action: { ...action, targetEventId: lead.id, dateISO: null, time: clockOf(was), durationMinutes: 0 }, change: {}, others, fresh }
    return { each: [...byHour].map(([at, own]) => {
      const first = mine.find(event => own.includes(weekdayOf(event.date))) || lead
      return { action: { ...action, targetEventId: first.id, dateISO: null, time: clockOf(at), durationMinutes: 0 }, change: { scope: 'series', ...(equal(own, current) ? {} : { weekdays: own }) }, others: new Set(mine.filter(event => event !== first).map(event => event.id)), fresh, stops: true }
    }) }
  }

  const swap = deleting ? null : swapped(said, current)
  // «Me cambiaron el inglés de los martes a los miércoles a las 7»: el de los jueves sigue a su hora.
  if (swap && fields.time && swap.from.length < current.length && !swap.into.some(item => current.includes(item))) {
    const first = mine.find(event => swap.from.includes(weekdayOf(event.date))) || lead
    return { action: { ...action, ...fields, targetEventId: first.id, dateISO: null, durationMinutes: action.durationMinutes }, change: { scope: 'series', weekdays: swap.from, recurrence: wire({ pattern: 'weekly', weekdays: swap.into }) }, others: new Set(mine.filter(event => event !== first).map(event => event.id)), fresh, stops: true, reaches: true }
  }
  if (swap) return found({ recurrence: wire({ pattern: 'weekly', weekdays: swap.days }) }, { reaches: true, fields: { time: fields.time, durationMinutes: action.durationMinutes } })

  const moved = !from && !deleting && action.dateISO && action.dateISO !== target.date && current?.length === 1 && Math.abs(Date.parse(action.dateISO) - Date.parse(target.date)) <= 6 * 864e5
  // «Déjala a las 9 mejor, martes y viernes»: sus mismos días, dichos sin «los».
  const days = [...new Set(pointed.length || !current ? pointed : plainDays(said).find(list => list.every(item => current.includes(item))) || [])].sort((a, b) => a - b)
  const renews = /\b(?:ahora|solo|solamente|nomas|mejor|en vez|en lugar|que sea|se repita|repetir\w*|repit\w*)\b/.test(said) && !said.match(ofThose)
  if (days.length && current && days.every(day => current.includes(day)) && days.length < current.length && (deleting || (action.time || action.title || action.alert || action.place || action.subtitle || action.reminderOffsetMinutes != null || action.durationMinutes > 0) && !(renews && !action.time))) {
    // «Los martes a las 8», de algo de lunes a viernes: los otros días quedan igual.
    const first = mine.find(event => days.includes(weekdayOf(event.date)) && (!since || event.date >= since)) || lead
    return { action: { ...action, targetEventId: first.id, dateISO: null }, change: { scope: 'series', weekdays: days }, others: new Set(mine.filter(event => event !== first).map(event => event.id)), fresh, stops: true, since: told && first.date > (mine.find(event => days.includes(weekdayOf(event.date))) || first).date ? first.date : null }
  }
  if (renewed)
    return found({ recurrence: wire(pattern) }, { reaches: true, fields: { time: fields.time, durationMinutes: action.durationMinutes } })

  if (deleting && spare && !spareDays.length && mine.some(spares)) return only(mine, true)
  const stops = deleting && stopsForGood(own), whole = everyWord.test(said) || stops || days.length > 0 && !!current && equal(days, current) || !!pattern
    || group.length > 1 && group.length >= Math.min(mine.length, 3)
  // «Todavía no me la tomo, avísame más ratito»: posterga la de hoy, y la rutina sigue igual.
  // Recién guardado, «una hora más tarde mejor» corrige la hora de todos.
  const putOff = !deleting && !everyWord.test(said) && mine[0].date === today && !(justCreated(last, target.title) && action.time && !/\bhoy\b/.test(said)) && (action.onlyToday || /\bmas (?:rat(?:o|ito)|tarde(?:cito)?)\b|\ben un rat(?:o|ito)\b|\b(?:todavia|aun) no\b|\bno alcanc[eo]\b|\b(?:posterg|pospon|aplaz)[a-z]*\b/.test(said)) ? mine[0] : null
  const single = !!putOff || !!offered || /\b(?:solo|solamente|unicamente|est[ea]|es[ea]|proxim[oa])\b/.test(said) || oneDay.test(said.replace(ofThose, ' ').replace(/\b(?:la|esta|por la|en la|de la) manana\b/g, ' '))
  if (whole || fresh && (!single || moved)) return { ...found({}, { stops }), ...(moved ? { action: { ...action, targetEventId: target.id }, others: new Set(mine.filter(event => event !== target).map(event => event.id)) } : {}) }
  if (single) {
    // «Solo el del lunes 4», y el lunes 4 no hay ninguno: se dice, en vez de cambiar otro.
    const absent = !offered && !putOff ? said.match(new RegExp(`\\b(?:el|la) del? (${list}) (\\d{1,2})\\b(?! ?(?::|am|pm|hrs|de la))`)) : null
    if (absent && !mine.some(event => namesDate(`${absent[1]} ${absent[2]}`, event.date, today))) return { absent: `${absent[1].replace('miercoles', 'miércoles').replace('sabado', 'sábado')} ${absent[2]}`, action: { ...action, targetEventId: lead.id }, others }
    // «El jueves no»: el próximo, aunque la IA haya apuntado a otro o haya varios jueves.
    const listed = offered || putOff || !deleting && action.dateISO && action.dateISO !== target.date ? [] : daysListed(said.replace(ofThose, ' '), today).map(date => mine.find(event => event.date === date)).filter(Boolean)
    if (listed.length > group.length) return only([...new Set([...listed, ...group.map(item => item.target).filter(event => listed.includes(event))])].sort((a, b) => a.date < b.date ? -1 : 1), deleting || declines)
    const day = offered || said, pick = item => putOff || namesDate(day, item.date, today) ? item : mine.find(event => namesDate(day, event.date, today)) || (/\bproxim[oa]\b/.test(said) ? mine[0] : item)
    return { singles: group.map(item => {
      const event = group.length > 1 ? item.target : pick(item.target)
      return { action: { ...item.action, targetEventId: event.id }, change: {}, others: new Set(mine.filter(other => other !== event).map(other => other.id)), fresh, stops: deleting && declines }
    }) }
  }
  // Sin nombrar un día, lo de todos los días es la rutina entera. Un aviso o el nombre, también.
  if (current && current.length > 3 || !deleting && !action.time && !action.dateISO) return found({}, { stops: deleting })
  return { asks: true, action: { ...action, targetEventId: lead.id }, others }
}
/**
 * «Repón la clase los lunes a las 7 hasta el 22 de febrero», y la clase sigue puesta: es la misma, con un final. Anotada
 * otra vez, la app la juntaba con la que no termina y el final se perdía.
 */
function sameSeries(action, { scope, history, events, context, phraseOf }, alone) {
  if (!/^create_(?:event|reminder)$/.test(action?.type || '') || !action.time || !context?.todayISO) return null
  const named = events.filter(event => event?.repeats && event.date >= context.todayISO && norm(event.title).trim() === norm(action.title).trim()).sort((a, b) => a.date < b.date ? -1 : 1)
  // «Lunes y miércoles a las 8», recién guardado todos los días a las 9: es la misma, con otra hora.
  const moved = alone && named.length && new Set(named.map(ruleKey)).size === 1 && startAt(named[0]) !== startAt({ time: action.time }) ? correction(scope, named[0], named, history, context.todayISO) : null
  if (moved?.at) return { ...action, type: 'edit_event', targetEventId: named[0].id, title: '', subtitle: null, place: null, dateISO: null, durationMinutes: 0, category: null, reminderOffsetMinutes: null, alert: null }
  const mine = named.filter(event => startAt(event) === startAt({ time: action.time }))
  if (!mine.length) return null
  const said = norm(alone ? scope : phraseOf(action.sourceText, scope)?.phrase || scope).replace(/\s+/g, ' '), end = endSaid(sayingUntil(said), context.todayISO, context.todayISO)
  // «Son los martes y jueves», recién guardado solo los martes: son sus días, y no otra al lado. «También los jueves» sí suma.
  const told = alone ? norm(history?.at(-1)?.role === 'user' ? '' : lastSaid(history || [])) : '', now = plainDays(said).at(-1) || [], was = weekdaysOf(mine[0].repeats) || []
  if (alone && correction(scope, mine[0], mine, history, context.todayISO)) return { ...action, type: 'edit_event', targetEventId: mine[0].id, title: '', subtitle: null, place: null, dateISO: null, time: null, durationMinutes: 0, category: null, reminderOffsetMinutes: null, alert: null }
  const corrects = told.includes(norm(mine[0].title).trim()) && /hasta que me digas que pare|, hasta el \d/.test(told) && now.length > 0 && was.length > 0 && !equal([...now].sort((a, b) => a - b), was) && !/\b(?:tambien|ademas|agreg\w*|sum\w*|otr[oa]s?|mas)\b/.test(said)
    && (/\b(?:son|eran|es|era|no|mejor|perdon|digo|quise|sean?|corri[gj]\w*)\b/.test(said) || was.every(item => now.includes(item)))
  return corrects || end?.until || end?.forever || end?.count ? { ...action, type: 'edit_event', targetEventId: mine[0].id, title: '', subtitle: null, place: null, dateISO: null, time: null, durationMinutes: 0, category: null, reminderOffsetMinutes: null, alert: null } : null
}
/**
 * Los cambios a algo que se repite con su regla: «bórralo», «a las 10 mejor», «hasta el viernes», «ahora los
 * martes y jueves». Va una sola acción por regla, con `scope: 'series'`; la app cambia las que vienen.
 */
export function ruleChanges(listed, info) {
  const wanted = listed.map(action => sameSeries(action, info, listed.length === 1) || action)
  const groups = new Map(), rules = new Map(), order = []
  for (const action of wanted) {
    const target = /^(?:edit|delete)_event$/.test(action?.type || '') ? info.events.find(event => event?.id === action.targetEventId) : null
    if (!target?.repeats) { order.push(action); continue }
    // «Los martes a las 5 y los jueves a las 7» son dos cambios, aunque sea la misma regla.
    const key = `${action.type}|${ruleKey(target)}|${JSON.stringify([action.title, action.subtitle, action.time, action.durationMinutes, action.reminderOffsetMinutes, action.alert, action.place])}`
    if (!groups.has(key)) { groups.set(key, []); order.push(key) }
    groups.get(key).push({ action, target })
  }
  if (!groups.size) return { wanted, rules, series: null }
  let series = null
  const settled = new Set()
  const kept = order.flatMap(item => {
    if (typeof item !== 'string') return [item]
    const group = groups.get(item), mine = `${group[0].action.type}|${ruleKey(group[0].target)}`
    // Cada día con su hora ya salió entero de la primera: la IA lo escribe una vez por día.
    if (settled.has(mine) || settled.has(ruleKey(group[0].target))) return []
    const change = ruleChange(group, wanted, info)
    if (!change) return group.map(({ action }) => action)
    // «Solo este martes»: vale para toda la regla, aunque la IA haya escrito el cambio y además borre los que siguen.
    if (change.whole) settled.add(ruleKey(group[0].target))
    if (change.each) { settled.add(mine); return change.each.map(one => { rules.set(one.action.targetEventId, one); return one.action }) }
    if (change.singles) return change.singles.map(one => { rules.set(one.action.targetEventId, one); return one.action })
    if (change.only) {
      // Unas pocas fechas: se cambian una por una y la regla sigue igual.
      const [first, ...others] = change.only, action = { ...group[0].action, ...(change.removes ? { type: 'delete_event' } : {}), targetEventId: first.id, dateISO: null }
      if (wanted.length === group.length) { series = { action, others, moved: 0, only: true, stops: change.removes, short: change.short }; return [] }
      return change.only.map(event => {
        rules.set(event.id, { change: {}, others: new Set(change.all.filter(other => other !== event).map(other => other.id)), fresh: change.fresh, stops: change.removes, short: change.short })
        // Las fechas ya dicen cuáles son: no hay a cuál preguntarle.
        return { ...action, targetEventId: event.id, inRange: true }
      })
    }
    rules.set(change.action.targetEventId, change)
    return [change.action]
  })
  // «Que queden los lunes»: la IA borra las de antes y además crea la de los lunes. Ya va en el cambio.
  const again = action => /^create_(?:event|reminder)$/.test(action?.type || '') && [...rules].some(([id, rule]) => { const event = info.events.find(item => item?.id === id)
    return rule.change?.recurrence && norm(event?.title).trim() === norm(action.title).trim() && (!action.time || [startAt(event), startAt({ time: rule.action.time })].includes(startAt({ time: action.time }))) })
  return { wanted: kept.filter(action => !again(action)), rules, series }
}
