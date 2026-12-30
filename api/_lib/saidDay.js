// «Lo del vestido para el 21 de enero», «déjalo el mismo día del dentista», «para la otra semana»: la IA entendía la fecha, y como la
// frase no traía el nombre de un día se dudaba, se pensaba otra vez y se terminaba pidiendo que lo aplicara. Aquí se comprueba que esa
// fecha la dijo la persona. Nunca elige ni cambia una: solo dice si está en la frase.
import { addCivilDays } from './dateContext.js'
import { daysNamed } from './dayAsked.js'
import { weekSaid } from './weekSaid.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()
const isDate = value => /^\d{4}-\d{2}-\d{2}$/.test(value || '')
const isLive = event => !!event?.title && isDate(event.date) && !event.done && !event.completed && !event.cancelled
const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']
const NUMBERS = { un: 1, una: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, ocho: 8, nueve: 9, diez: 10, quince: 15 }
const amount = `(\\d{1,3}|${Object.keys(NUMBERS).join('|')}) (dia|semana|mes)(?:e?s)?`
const howMany = (many, unit) => (NUMBERS[many] ?? Number(many)) * (unit === 'semana' ? 7 : unit === 'mes' ? 30 : 1)
const gap = (from, to) => Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 864e5)

/** Lo que sigue a «el día de…» nombra esa actividad. Los verbos («tomar», «llamar») no la nombran solos. */
const names = (rest, title) => {
  const said = (rest.match(/[a-z0-9]{3,}/g) || []).slice(0, 7), own = (norm(title).match(/[a-z0-9]{4,}/g) || []), things = own.filter(word => !/(?:ar|er|ir)$/.test(word))
  return (things.length ? things : own).some(word => said.some(other => other === word || Math.min(other.length, word.length) > 4 && (other.startsWith(word) || word.startsWith(other))))
}
/** Cuántos días antes o después de otra cosa: `[{ days, rest }]`. */
function beside(text) {
  const found = [], of = '(?: (?:de|del|a|al|que)\\b)(.{0,70})'
  const add = (pattern, sign) => { for (const match of text.matchAll(new RegExp(pattern, 'g'))) found.push({ days: sign * (match[1] ? howMany(match[1], match[2]) : 1), rest: match.at(-1) }) }
  add(`\\b(?:${amount}|(?:el|al|la|un) (?:dia|noche|tarde)) (?:antes|anterior(?:es)?|previ[oa]s?)${of}`, -1)
  add(`\\b(?:${amount}|(?:el|al|un) (?:otro )?dia|la noche) (?:despues|siguientes?|posterior(?:es)?)${of}`, 1)
  for (const [, rest] of text.matchAll(/\bvispera (?:de|del)\b(.{0,70})/g)) found.push({ days: -1, rest })
  for (const [, rest] of text.matchAll(/\bal otro dia (?:de|del)\b(.{0,70})/g)) found.push({ days: 1, rest })
  for (const [, rest] of text.matchAll(/\b(?:mismo )?dia (?:de|del|(?:en )?que (?:tengo|tenga|es|sea|hay|haya|toca|toque|voy))\b(.{0,70})/g)) found.push({ days: 0, rest })
  return found
}

/** «Cuando vuelva del trabajo», «al llegar a la casa»: una hora de ese mismo día, y no otro. */
const BACK_HOME = /\b(?:para |pa )?(?:cuando|al|a la|apenas|despues de|antes de) (?:(?:ya|me|nos) )?(?:vuelv\w*|volv\w*|regres\w*|vuelta|lleg\w*|salg\w*|salir) (?:del? (?:la |el |mi )?(?:trabajo|pega|oficina|u|universidad|colegio|escuela|gimnasio|gym|clases?|instituto|super|taller)|a (?:la |mi )?casa)\b/g
const OTHER_DAY = new RegExp([
  '\\b(?:para|pa) cuando(?: (?:ya |me |nos |se )*\\w+)?\\b', '\\bcuando (?:pueda|podamos|vuelva|volvamos|regres\\w+|(?:tenga|tengamos|este|estemos|haya) (?:mas |un |algun )?(?:libre|tranquil|desocupad|tiempo|hueco|espacio)\\w*)\\b',
  '\\b(?:a|para|pa|de) (?:la|mi|nuestra) (?:vuelta|regreso|venida)\\b', '\\bal (?:volver|regresar|regreso)\\b', '\\bvispera\\b', '\\bmas adelante\\b', '\\b(?:cuanto antes|lo (?:antes|mas pronto) posible)\\b', '\\bquincena\\b',
  '\\b(?:comienzos?|principios?|inicios?|mediados|fin(?:es|al(?:es)?)?) del? (?:proximo )?ano\\b', '\\b(?:para|pa) (?:el|la) (?:siguiente|proxim[oa]|que viene|otr[oa])\\b',
  '\\b(?:antes|despues) del? (?:que )?(?:(?:las|los|la|el|mi|mis|me|nos) )*(?:vacaciones|fiestas|viajes?|paseo|irme|irnos|viajar|partir|vaya|vayamos|ano nuevo|navidad|feriado|fin de (?:ano|semana)|finde)\\b',
  '\\b(?:primer|proximo|siguiente|algun|un) (?:hueco|espacio)\\b', '(?<!\\bel )\\botro dia\\b', '\\b(?:para|pa|a|en) (?:algun|cualquier) dia\\b', '\\b(?:el|este|proximo|al|del) feriado\\b',
  '\\bdia (?:mas )?(?:libre|tranquilo|liviano|relajado|suave|desocupado|vacio|habil|laboral|de semana|con menos|menos)\\b', '\\bdia (?:en )?que (?:no )?(?:(?:me|nos|te) )?(?:tenga|tengamos|quede|este|estemos|haya|pueda|podamos|acomode|sirva)\\b',
].join('|'))
/** Dice que otro día sin decir cuál: «para cuando vuelva», «a la vuelta del viaje», «más adelante», «otro día». Cuál, lo elige la IA. */
export const saysOtherDay = text => OTHER_DAY.test(norm(text).replace(BACK_HOME, ' '))
export const withoutOtherDay = text => norm(text).replace(BACK_HOME, ' ').replace(OTHER_DAY, ' ')

/**
 * ¿Esa fecha está dicha en la frase? `from`: la que tenía antes, para «córrelo una semana». Con un día exacto dicho («el 21»), solo vale
 * ese: «para la otra semana, el 6» no justifica el 7.
 */
export function saysDate(text, dateISO, { context = {}, events = [], history = [], from = null, except = null } = {}) {
  const value = norm(text), today = context?.todayISO
  if (!isDate(dateISO) || !isDate(today) || !value) return false
  const named = daysNamed(value, history, today)
  if (named.includes(dateISO)) return true
  const others = events.filter(event => isLive(event) && event.id !== except)
  if (beside(value).some(({ days, rest }) => others.some(event => addCivilDays(event.date, days) === dateISO && names(rest, event.title)))) return true
  // «En dos semanas», «córrelo una semana»: desde hoy o desde el día que tenía. Una semana dicha así no es exacta.
  for (const [whole, many, unit] of value.matchAll(new RegExp(`\\b${amount}\\b`, 'g'))) {
    const days = howMany(many, unit), before = value.slice(0, value.indexOf(whole)), bases = /\b(?:en|dentro de) $/.test(before) ? [today, from] : [from, today], loose = unit === 'mes' ? 3 : unit === 'semana' ? 1 : 0
    if (/\b(?:dura|por|cada|durante) (?:unos |unas )?$/.test(before)) continue
    if (bases.filter(isDate).some(base => [days, -days].some(step => Math.abs(gap(base, dateISO) - step) <= loose && (step > 0 || base === from)))) return true
  }
  // «Al otro día», de lo que se acaba de anotar.
  if (from && dateISO === addCivilDays(from, 1) && /\b(?:al otro dia|(?:al|el) dia siguiente|(?:al|el) siguiente dia|un dia (?:despues|mas tarde)|el dia despues)\b(?! (?:de|del|que)\b)/.test(value)) return true
  if (from && dateISO === addCivilDays(from, -1) && /\b(?:(?:al|el) dia (?:anterior|previo)|(?:un|el) dia antes|la vispera)\b(?! (?:de|del|al?|que)\b)/.test(value)) return true
  // «Pagar la luz antes del 5»: el 4, o un poco antes.
  const [, limit] = value.match(/\bantes del (?:dia )?(\d{1,2})\b(?! ?(?::|hrs?\b|horas?\b|am\b|pm\b))/) || []
  if (limit && gap(today, dateISO) >= 0 && [1, 2, 3].some(days => Number(addCivilDays(dateISO, days).slice(8)) === Number(limit))) return true
  // «Para año nuevo», «en navidad». «Por año nuevo» es el motivo, y no para cuándo.
  const feast = { '01-01': 'ano nuevo|(?:proximo )?feriado', '12-24': 'noche ?buena', '12-25': 'navidad|(?:proximo )?feriado', '12-31': 'noche ?vieja|fin de ano|(?:vispera|noche) de ano nuevo|ultimo dia del ano' }[dateISO.slice(5)]
  if (feast && new RegExp(`\\b(?:para|pa|en|a|al|el|la|dia de) (?:${feast})\\b`).test(value)) return true
  if (named.length) return false
  const day = Number(dateISO.slice(8)), month = Number(dateISO.slice(5, 7)), thisMonth = Number(today.slice(5, 7)), next = thisMonth % 12 + 1, soon = month === thisMonth || month === next
  if (/\b(?:(?:la|esta|para la) )?(?:otra|proxima|siguiente) semana\b|\bsemana (?:que viene|siguiente|proxima|entrante)\b/.test(value)) {
    const week = Object.values(weekSaid('la próxima semana', [], today)?.days || {})
    // De algo que ya está la próxima semana, «la otra» es la que sigue.
    return (week.includes(from) ? week.map(date => addCivilDays(date, 7)) : week).includes(dateISO)
  }
  if (/\b(?:fin|fines|final|finales) de(?:l)? mes\b/.test(value)) return day >= 25 && soon
  const [, part, which] = value.match(new RegExp(`\\b(?:a |para |en |pa )?(?:(principios|comienzos|inicios|mediados|fines|finales) de(?:l mes de)? )?(?:(?:el )?mes de )?(${MONTHS.join('|')})\\b`)) || []
  const inPart = !part || (/^(?:prin|com|ini)/.test(part) ? day <= 12 : part === 'mediados' ? day >= 9 && day <= 21 : day >= 19)
  if (which) return MONTHS.indexOf(which) + 1 === month && inPart
  return /\b(?:proximo|otro|siguiente) mes\b|\bmes (?:que viene|siguiente|proximo|entrante)\b/.test(value) && month === next
}
/** «Pásalo al primero», «el 1ro a las 10», cuando la IA leyó el día 1: escrito con número, como el resto de las fechas. */
export const withFirst = text => String(text || '').replace(/(?<![\p{L}\d])((?:d[ií]a|el|al|del|pal)(?:\s+d[ií]a)?)\s+(?:primero|uno|1\s?(?:ro|ero|er|°|º))(?![\p{L}\d])(?!\s+(?:que|la|el|los|las|lo|de\s+(?!enero|febrero|marzo|abril|mayo|junio|julio|agosto|sep?tiembre|octubre|noviembre|diciembre))(?!\p{L}))/giu, '$1 1')
/** «Pasa el taller al día del dentista»: el dentista dice cuándo, y no cuál. */
export const withoutDayOf = text => String(text || '').replace(new RegExp(`(?<!\\p{L})(?:(?:mismo )?d[ií]a(?: (?:antes|despu[eé]s|anterior|siguiente|previo))?|(?:noche|tarde) (?:antes|despu[eé]s|anterior|siguiente|previa)|v[ií]spera) (?:del?|al?|que)(?!\\p{L})(?! (?:hoy|ma[ñn]ana|lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo|\\d)(?!\\p{L}))[^.,;!?¿¡\\n]*`, 'giu'), ' ')
