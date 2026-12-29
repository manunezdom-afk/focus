// Lo que Focus cuenta de un plan se compara con la tarjeta que se va a leer. Decía «matemáticas el domingo 3 a las 16:00» y en la
// propuesta iban solo las pruebas; «terminas a las 16:40», con lo último moviéndose a las 11:20; «Nico 11:20», y la acción a las 13:20.
import { addCivilDays } from './dateContext.js'
import { clockMentions } from './novaCaptureEvidence.js'
import { daysMeant } from './novaPendingProposal.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const at = value => { const match = String(value || '').split(/\s+-\s+/)[0].trim().match(/^(\d{1,2}):(\d{2})\s*([AP])?/i); return match ? (match[3] ? Number(match[1]) % 12 + (/p/i.test(match[3]) ? 12 : 0) : Number(match[1])) * 60 + Number(match[2]) : null }
const clock = minutes => `${String(Math.floor(minutes / 60) % 24).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
const isLive = item => !!item && !item.done && !item.completed && !item.cancelled && !!item.date
const span = ({ id = null, title, date, time, endTime }) => { const from = at(time), end = at(endTime) ?? at(String(time || '').split(/\s+-\s+/)[1])
  return { id, title: String(title || ''), date, from, to: from === null || end === null || end === from ? null : end > from ? end : end + 1440 } }

/** Lo que habría en la agenda al aplicar esos cambios. */
export function afterChanges(events = [], actions = []) {
  const all = new Map(events.filter(event => event?.id && isLive(event)).map(event => [event.id, span(event)]))
  const added = []
  for (const action of actions) {
    if (action.type === 'delete_event') all.delete(action.id)
    else if (action.type === 'edit_event' && all.has(action.id)) {
      const had = all.get(action.id), { time, endTime, date } = action.updates || {}, from = time ? at(time) : had.from, end = endTime ? at(endTime) : null
      all.set(action.id, { ...had, date: date || had.date, from, to: end !== null ? end > from ? end : end + 1440 : had.to === null ? null : from + had.to - had.from })
    } else if (action.event?.date) added.push(span(action.event))
  }
  return [...all.values(), ...added].filter(item => item.from !== null)
}
const upcoming = context => Array.from({ length: 62 }, (_, days) => addCivilDays(context.todayISO, days))
const DAY = /\b(?:pasado manana|(?<!\b(?:la|esta|en) )manana|hoy|(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)(?: \d{1,2}\b(?!:))?)/g
/** Los días que nombra, cada uno con su fecha: «viernes 1, sábado 2 y domingo 3». «Hoy martes 29» es uno solo. */
const datesIn = (text, context) => [...new Set([...norm(text).matchAll(DAY)].map(([day]) => { const on = daysMeant(day, context); return on && upcoming(context).find(on) }).filter(Boolean))]
const ASIDE = /\b(?:libre|hueco|desocup|disponib|avis|record|recuerd|alarma|suena|notific|prefier|prefieres|podria|podrias|tambien puedes|si quieres|o bien|otra opcion|en vez|estaba|era|salvo|hasta|antes de|despues de|no puedo|no puedes|cerrad|abre)\w*/
const FILLER = /^(?:para|con|sin|una?s?|los|las|del|que|por|hoy|manana|estudiar|clase|reunion|bloque|sesion)$/
const wordsOf = title => (norm(title).match(/[a-z0-9]{3,}/g) || []).filter(word => !FILLER.test(word))

/** Cuenta algo, con su día y su hora, que no está en la tarjeta ni en la agenda. `said`: lo que dijo la persona, que no es invento. */
export function tellsElse(text, { events, actions, said = '', context }) {
  if (!context?.todayISO || !String(text || '').trim()) return null
  const all = afterChanges(events, actions), had = afterChanges(events), known = clockMentions(said).map(minute => minute % 720), value = norm(text)
  for (const sentence of value.split(/(?<!\d)[.!?]+(?!\d)|\n/)) for (const [, before, hour, minute] of sentence.matchAll(/(.*?)\ba las? (\d{1,2}):(\d{2})/g)) {
    const told = Number(hour) * 60 + Number(minute), dates = datesIn(before, context)
    if (!dates.length || ASIDE.test(before) || known.includes(told % 720)) continue
    const date = dates.find(day => ![...all, ...had].some(item => item.date === day && item.from % 720 === told % 720))
    if (date) return { date, time: clock(told) }
  }
  // «Nico 11:20–12:00», y en la tarjeta va a otra hora.
  const days = new Set(actions.flatMap(action => [action.event?.date, action.updates?.date, events.find(event => event?.id === action.id)?.date]).filter(Boolean)), near = all.filter(item => days.has(item.date))
  const own = item => { const others = new Set(near.filter(other => other !== item && norm(other.title) !== norm(item.title)).flatMap(other => wordsOf(other.title))); return wordsOf(item.title).filter(word => !others.has(word)) }
  const marks = near.flatMap(item => own(item).map(word => ({ item, word })))
  for (const { item, word } of marks) {
    if (near.some(other => other !== item && norm(other.title) === norm(item.title))) continue
    const start = value.search(new RegExp(`\\b${word}\\b`)), rest = start < 0 ? '' : value.slice(start + word.length).split(/[.;!?\n](?!\d)/)[0]
    const cut = Math.min(...marks.filter(mark => mark.item !== item).map(mark => rest.search(new RegExp(`\\b${mark.word}\\b`))).filter(index => index >= 0), rest.length), piece = rest.slice(0, cut)
    const told = [...piece.matchAll(/(?<![\d:])(\d{1,2}):(\d{2})/g)].map(match => (Number(match[1]) * 60 + Number(match[2])) % 720), before = had.find(other => other.id && other.id === item.id)
    if (told.length && !ASIDE.test(piece) && !told.some(minute => [item.from, item.to, before?.from].some(real => real != null && real % 720 === minute))) return { date: item.date, time: clock(item.from), title: item.title }
  }
  return null
}

/** «Terminas a las 16:40» y «queda libre de 12:00 a 16:00», contado sobre el horario de antes: vale el que queda. */
export function rightEnds(text, { events, actions, context }) {
  const value = String(text || ''), touched = [...new Set(actions.flatMap(action => [action.event?.date, action.updates?.date, events.find(event => event?.id === action.id)?.date]).filter(Boolean))]
  if (!context?.todayISO || !value || touched.length !== 1) return value
  const [date] = touched, all = afterChanges(events, actions).filter(item => item.date === date), had = afterChanges(events).filter(item => item.date === date), last = all.reduce((most, item) => !most || (item.to ?? item.from) > (most.to ?? most.from) ? item : most, null)
  if (!last) return value
  const plain = norm(value).length === value.length ? norm(value) : null
  if (!plain) return value
  let out = value
  const day = '(?: (?:hoy|manana|el dia|la jornada|todo|ese dia|con eso|el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)(?: \\d{1,2})?))*'
  const swap = (from, length, next) => { out = out.slice(0, from) + next + out.slice(from + length) }
  const changes = []
  for (const match of plain.matchAll(new RegExp(`\\b(?:terminas|terminaras|terminarias|termino|te desocupas|te desocuparias|te desocuparas)${day},? a las (\\d{1,2}:\\d{2})`, 'g')))
    if (last.to !== null && at(match[1]) % 720 !== last.to % 720) changes.push([match.index + match[0].length - match[1].length, match[1].length, clock(last.to)])
  for (const match of plain.matchAll(/\b(?:libre|hueco|disponible|espacio)\b[^.;!?\n]{0,30}?\b((?:de|entre|desde) (?:las )?(\d{1,2}:\d{2}) (?:a|y|hasta) (?:las )?(\d{1,2}:\d{2}))/g)) {
    const from = at(match[2]), to = at(match[3])
    if (!all.some(item => item.from === to) && had.some(item => item.from === to) && !all.some(item => item.from >= from)) changes.push([match.index + match[0].length - match[1].length, match[1].length, `desde las ${match[2]}`])
  }
  for (const [from, length, next] of changes.sort((a, b) => b[0] - a[0])) swap(from, length, next)
  return out
}
