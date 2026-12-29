// «Cancela el corte de Ana, corre el de Diego a las 10 y déjame los demás uno tras otro. ¿A qué hora termino?»: la IA corría unos sí
// y otros no, o escribía una hora y contaba otra. La cadena, el hueco que queda y a qué hora termina se cuentan aquí.
import { addCivilDays } from './dateContext.js'
import { clockMentions } from './novaCaptureEvidence.js'
import { daysMeant } from './novaPendingProposal.js'
import { afterChanges } from './planText.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ')
const clock = minutes => `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
const minutesOf = value => { const match = String(value || '').match(/^(\d{1,2}):(\d{2})/); return match ? Number(match[1]) * 60 + Number(match[2]) : null }
const ROW = /\b(?:un[oa] (?:tras|detras de|despues de|al lado de|pegad[oa] al?) (?:el |la |del |de la )?otr[oa]|(?<!\b(?:dias?|semanas?|noches?|meses|horas?|veces|anos) )(?:seguid(?:it)?[oa]s|consecutiv[oa]s)|de corrido|pegad(?:it)?[oa]s|sin (?:dejar )?(?:huecos?|espacios?|pausas?|hoyos?|ventanas?)(?: (?:entre\w*|en medio))?|en fila)\b/
const ASKED = /\b(?:dej|pon|orden|acomod|junt|corr|muev|mov|pas|reorden|compact|haz|arm|organiz|quer|quier|necesit)\w*/
const PLURAL = /\b(?:los|las|mis|todos los|todas las|esos|esas) (?:(?:dos|tres|cuatro|cinco|\d{1,2}|otros|otras|demas) )?([a-z]{4,}s)\b/
const NOT_THINGS = /^(?:demas|otros|otras|cosas|actividades|eventos|horas|minutos|dias|lunes|martes|miercoles|jueves|viernes|primeros|ultimos|siguientes)$/
const lengthSaid = text => { const [, hours, half, minutes, only] = text.match(/\bde (?:(?:(una?|1) hora)( y media)?|(\d{1,3}) ?(?:min|minutos)|(media hora))\b/) || []
  return hours ? half ? 90 : 60 : minutes ? Number(minutes) : only ? 30 : null }
const quoted = title => `«${String(title).slice(0, 60)}»`
const joined = list => list.length < 2 ? list.join('') : `${list.slice(0, -1).join(', ')} y ${list.at(-1)}`

/**
 * La cadena que pide, con lo que la IA ya entendió que se borra y con las horas que él dijo. `null` si no pide eso, si no se
 * sabe cuáles son o cuánto duran. `{ date, items: [{ id, title, from, to, moved }], text }`.
 */
export function inARow(message, { events = [], actions = [], context }) {
  const said = norm(message), today = context?.todayISO
  if (!today || said.length > 500 || !ROW.test(said)) return null
  const clause = said.split(/[.;\n?!]+|, (?=(?:y |despues |luego )?(?:cancel|borr|dime|avis))/).find(part => ROW.test(part)) || said
  if (!ASKED.test(clause) || /\bno\b[^,]{0,20}\b(?:dejes|pongas|quiero|juntes|puedo|gusta\w*|qued\w*)\b|\btan (?:pegad|seguid|junt)/.test(clause)) return null
  const word = [clause, said].map(text => text.match(PLURAL)?.[1]).find(name => name && !NOT_THINGS.test(name)), all = !word && /\b(?:todo|lo que tengo|lo de (?:hoy|manana)|los demas|los otros|l[oa]s que quedan)\b/.test(clause)
  if (!word && !all) return null
  const root = word ? word.replace(/(?:es|s)$/, '').slice(0, 8) : null, fits = item => !root || norm(item.title).split(/[^a-z0-9]+/).some(part => part.startsWith(root))
  const on = daysMeant(clause, context) || daysMeant(said, context), now = minutesOf(context.currentTime24) ?? 0
  const given = actions.filter(action => action?.targetEventId), gone = new Set(given.filter(action => action.type === 'delete_event').map(action => action.targetEventId))
  const live = afterChanges(events).filter(item => item.id && !gone.has(item.id) && (item.date > today || item.date === today && item.from > now))
  const date = Array.from({ length: 14 }, (_, days) => addCivilDays(today, days)).filter(day => !on || on(day)).slice(0, on ? 14 : 1).find(day => live.filter(item => item.date === day && fits(item)).length > 1)
  if (!date) return null
  // Una hora que él dijo para una de ellas manda; las que puso la IA, no.
  const clocks = clockMentions(message).map(minute => minute % 720), toldFor = item => { const move = given.find(action => action.type === 'edit_event' && action.targetEventId === item.id && action.time && (!action.dateISO || action.dateISO === date)), minute = minutesOf(move?.time); return minute !== null && minute !== undefined && clocks.includes(minute % 720) ? minute : null }
  const length = lengthSaid(clause), group = live.filter(item => item.date === date && fits(item)).map(item => ({ ...item, start: toldFor(item) ?? item.from })).sort((a, b) => a.start - b.start)
  const lasts = group.map(item => length ?? (item.to === null ? null : item.to - item.from))
  if (lasts.slice(0, -1).some(value => !value) || group.length > 12) return null
  const others = live.filter(item => item.date === date && !group.some(one => one.id === item.id) && !given.some(action => action.targetEventId === item.id && action.dateISO && action.dateISO !== date))
  const from = clause.match(/\b(?:desde|a partir de|partiendo a|empezando a) las? (\d{1,2})(?::(\d{2}))?/), opens = from ? group[0].start >= 720 && Number(from[1]) < 8 ? Number(from[1]) * 60 + 720 + Number(from[2] || 0) : Number(from[1]) * 60 + Number(from[2] || 0) : group[0].start
  let next = opens
  const items = group.map((item, index) => {
    // Lo otro que tiene ese día no se mueve: la cadena sigue cuando termina.
    for (const other of others.filter(one => one.to !== null).sort((a, b) => a.from - b.from)) if (next < other.to && next + (lasts[index] || 15) > other.from) next = other.to
    const start = next, end = lasts[index] ? start + lasts[index] : null
    next = end ?? start
    return { id: item.id, title: item.title, from: start, to: end, moved: start !== item.from || end !== null && end !== item.to }
  })
  if (next > 23 * 60 + 59 || !items.some(item => item.moved)) return null
  const after = others.filter(one => one.from >= next).sort((a, b) => a.from - b.from)[0], ends = Math.max(next, ...others.map(one => one.to ?? one.from))
  const asksEnd = /\ba que hora (?:termin|acab|salgo|sal[gd]|me desocup|quedo libre|estoy libre)\w*/.test(said), asksGap = /\b(?:huecos?|espacios?|libre|cupos?|meter (?:un[oa]|otr[oa]))\b/.test(said.replace(ROW, ' '))
  const text = [`Así quedarían, uno tras otro: ${joined(items.map(item => `${quoted(item.title)} ${clock(item.from)}${item.to === null ? '' : `–${clock(item.to)}`}`))}.`,
    asksGap ? after ? `Después te queda libre de ${clock(next)} a ${clock(after.from)}.` : `Desde las ${clock(next)} te queda libre.` : null,
    asksEnd ? `${date === today ? 'Hoy terminas' : 'Ese día terminas'} a las ${clock(ends)}.` : null].filter(Boolean).join(' ')
  return { date, items, text, clause }
}
