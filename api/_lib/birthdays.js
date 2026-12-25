// Los cumpleaños que la persona le cuenta a Focus. La app los guarda en su propia lista del iPhone
// (Birthdays.swift) y avisa sola, días antes y ese día. Aquí solo se entienden: viajan con la clave
// «cumple_…», y únicamente los de quien se está hablando.
import { clockMentions } from './novaCaptureEvidence.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const LENGTHS = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const monthOf = word => MONTHS.indexOf(word === 'setiembre' ? 'septiembre' : word) + 1

export const isBirthdayKey = key => /^cumple[_ ]/.test(norm(key))
export const mentionsBirthday = text => /\bcumple(?:s|n|anos|anera|anero)?\b|\bcumplio \d{1,3}\b|\bcumplir (?:\d{1,3}|anos)\b/.test(norm(text)) && !/\bcumple(?:n|s)? (?:con|la|las|lo|los|su|tu|mi)\b/.test(norm(text))

const shifted = (todayISO, days) => new Date(Date.parse(`${todayISO}T00:00:00Z`) + days * 86400e3)
/** Los días que nombra el mensaje: «12 de enero», «12/1», «el sábado», «mañana», «ayer». */
export function daysSaid(message, todayISO) {
  const text = norm(message), found = new Map()
  const add = (day, month, year) => { if (month >= 1 && month <= 12 && day >= 1 && day <= LENGTHS[month - 1]) found.set(`${month}-${day}`, { day, month, ...(year ? { year } : {}) }) }
  const near = days => { const at = shifted(todayISO, days); add(at.getUTCDate(), at.getUTCMonth() + 1) }
  for (const [, day, month, year] of text.matchAll(/\b(\d{1,2}|primero|uno) (?:de |del )?(enero|febrero|marzo|abril|mayo|junio|julio|agosto|sep?tiembre|octubre|noviembre|diciembre)(?: (?:de |del )?(\d{4}))?\b/g)) add(/\d/.test(day) ? +day : 1, monthOf(month), +year || null)
  for (const [, day, month, year] of text.matchAll(/(?<![\d/-])(\d{1,2})[/-](\d{1,2})(?:[/-](\d{4}))?(?![\d/-])/g)) add(+day, +month, +year || null)
  const today = shifted(todayISO, 0).getUTCDay()
  for (const [, name] of text.matchAll(/\b(domingo|lunes|martes|miercoles|jueves|viernes|sabado)\b/g)) near((WEEKDAYS.indexOf(name) - today + 7) % 7 || 7)
  if (/\bpasado manana\b/.test(text)) near(2)
  else if (/(?<!\b(?:la|esta) )\bmanana\b/.test(text)) near(1)
  if (/\bhoy\b/.test(text)) near(0)
  if (/\bayer\b/.test(text)) near(-1)
  return [...found.values()]
}

/** El año en que nació: lo dijo, o lo dice su edad. */
function bornIn(message, { month, day, year }, todayISO) {
  const text = norm(message), thisYear = +todayISO.slice(0, 4), passed = `${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}` < todayISO.slice(5)
  const next = passed ? thisYear + 1 : thisYear
  const [, turned] = /\bcumplio (?:los )?(\d{1,3})\b/.exec(text) || [], [, turns] = /\b(?:cumple|cumplir|cumplira) (?:los )?(\d{1,3})\b(?! de\b|[/-]\d)/.exec(text) || [], [, has] = /\btiene (\d{1,3})(?: anos\b| y (?:cumple|esta de)\b)/.exec(text) || []
  const born = year || (turned ? (passed ? thisYear : thisYear - 1) - turned : turns ? next - turns : has ? next - has - 1 : null)
  return born >= 1900 && born <= thisYear ? born : null
}

/**
 * Lo que la IA entendió, escrito siempre igual para que la app lo lea: «Ana, tu hermana, cumple años el 12 de
 * enero de 1998». Si el mensaje nombra un solo día, vale ese y no el que calculó la IA. `null` si no se entiende.
 */
export function birthdayMemory(action, { message, history = [], memories = [], todayISO, alone = true }) {
  if (!isBirthdayKey(action?.memoryKey) || ![message, ...history.slice(-2).map(item => item?.content)].some(mentionsBirthday)) return null
  // «Tomás cumple años el viernes» no sirve guardado: en una semana sería otro viernes. Va con su fecha.
  const [, before, after] = /^(\s*.{1,80}?,?\s+cumple(?: años)?)\s+(.{3,60})$/i.exec(action.memoryValue || '') || [], near = after && !/\d/.test(after) ? daysSaid(after, todayISO) : []
  const written = near.length === 1 ? `${before} el ${near[0].day} de ${MONTHS[near[0].month - 1]}` : action.memoryValue || ''
  const [, said, day, month, year] = /^\s*(.{1,80}?),?\s+cumple(?: años)?(?: el)?\s+(\d{1,2}) de ([a-záéíóú]+)(?: de (\d{4}))?/i.exec(written) || []
  if (!said) return null
  const told = norm([message, ...history.map(item => item?.content), ...memories].join(' ')), kin = /\b(?:tu|mi) ([\p{L}]+)/iu.exec(said)?.[1]
  // Un nombre que nadie dijo no se guarda: queda lo que es para ella.
  const name = said.replace(/,?\s*\b(?:tu|mi) [\p{L}]+.*$/iu, '').trim(), known = name && (norm(name).match(/[a-zñ]{2,}/g) || []).every(word => told.includes(word))
  // «Tu amigo» lo supuso la IA: si ella no lo dijo, basta el nombre.
  const who = known && kin && told.includes(norm(kin)) ? `${name}, tu ${kin.toLowerCase()},` : known ? name : kin ? `tu ${kin.toLowerCase()}` : ''
  if (!who) return null
  const days = daysSaid(message, todayISO), at = alone && days.length === 1 ? days[0] : { day: +day, month: monthOf(norm(month)), ...(year && norm(message).includes(year) ? { year: +year } : {}) }
  if (!at.month || !at.day || at.day > LENGTHS[at.month - 1]) return null
  const born = alone ? bornIn(message, at, todayISO) : at.year || null
  const value = `${who.charAt(0).toUpperCase()}${who.slice(1)} cumple años el ${at.day} de ${MONTHS[at.month - 1]}${born ? ` de ${born}` : ''}`
  return { key: `cumple_${norm(known ? name : kin).replace(/[^a-z0-9ñ]+/g, '_').replace(/^_|_$/g, '').slice(0, 40)}`, value, category: 'preference' }
}

/** Va justo antes del mensaje, solo si cuenta un cumpleaños con su día y la app sabe guardarlos. Con hora es la fiesta: un evento. */
export function birthdayNote(message, todayISO, history = [], memories = []) {
  const knows = memories.some(line => isBirthdayKey(line)), corrects = knows && /\b\d{1,2}\b/.test(message)
  if (knows && mentionsBirthday(message) && /\b(?:borra|quita|olvida|elimina|saca|no me avises)/.test(norm(message))) return ' Si pide borrar, quitar u olvidar un cumpleaños que sabes→mode=proposal con forget_memory y su memoryKey exacta de memories (cumple_…), sin preguntar antes.'
  const asked = history.at(-1)?.role === 'assistant' && mentionsBirthday(history.at(-1).content) && /\?/.test(history.at(-1).content)
  // «Mi mamá cumple el 5, agéndame el regalo a las 11»: esa hora es de otra cosa.
  const hasHour = String(message).split(/[,.;\n]|\sy\s/).some(part => mentionsBirthday(part) && clockMentions(part).length)
  // Ya lo sabe: «¿qué le regalo a Ana? Cumple el 12 de enero» no se vuelve a anotar.
  const said = daysSaid(message, todayISO), kept = memories.filter(isBirthdayKey)
  if (said.length && said.every(({ day, month }) => kept.some(line => line.includes(` ${day} de ${MONTHS[month - 1]}`)))) return ''
  if (!mentionsBirthday(message) && !asked || !(corrects || said.length) || hasHour) return ''
  return ' Si cuenta, o te pide anotar o recordarle, qué día está de cumpleaños alguien de su vida→mode=chat_with_action con un save_memory por persona: memoryKey=cumple_<nombre>, memoryValue=«<Nombre>, tu <relación>, cumple años el <día> de <mes>» («Tu mamá cumple años el…» si no dijo su nombre; «Diego cumple años el…» si no dijo qué es suyo). Focus le avisa solo, días antes y ese día: no crees evento ni recordatorio por eso, ni ofrezcas hacerlo, ni preguntes el año, la hora o el nombre. Si corrige uno que ya sabes, el save_memory va con su misma memoryKey. userConfirmationText="". Si además pregunta o pide algo, respóndelo también en reply.'
}
