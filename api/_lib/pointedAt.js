// Lo que la persona señala sin decir su nombre: «el de mañana a las 16», «lo de las 8», «me cambiaron el bus para las
// 10:30», «avísame el miércoles a las 6», «quedó a la misma hora». La IA casi siempre lo entiende; aquí se comprueba con
// lo que dijo y se hacen las cuentas, para no botar una respuesta buena ni guardar una cosa por otra.
import { addCivilDays } from './dateContext.js'
import { clockMentions, explicitClockEvidence } from './novaCaptureEvidence.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ')
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const weekdayOf = date => WEEKDAYS[new Date(`${date}T12:00:00Z`).getUTCDay()]
const isDate = value => /^\d{4}-\d{2}-\d{2}$/.test(value || '')
const isLive = event => !!event?.id && !event.done && !event.completed && !event.cancelled
/** «8:00 PM», «20:00» o «8:00 PM - 9:00 PM», en minutos desde medianoche. */
const minutesOf = value => { const at = String(value || '').split(/\s+-\s+/)[0].match(/^(\d{1,2}):(\d{2})\s*([ap])?/i); return at ? (at[3] ? Number(at[1]) % 12 + (/p/i.test(at[3]) ? 12 : 0) : Number(at[1])) * 60 + Number(at[2]) : null }
const clockOf = minutes => `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
const daysBetween = (from, to) => Math.round((Date.parse(`${to}T12:00:00Z`) - Date.parse(`${from}T12:00:00Z`)) / 864e5)

const weekday = `(?:${WEEKDAYS.join('|')})`
const dayName = `(?:hoy|pasado manana|manana|(?:el |este |proximo )?${weekday}(?: que viene| \\d{1,2})?|(?:el |dia )?\\d{1,2}(?! ?:))`
const hour = '(?:\\d{1,2}(?::[0-5]\\d)?|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)(?: y (?:media|cuarto))?(?: ?(?:am|pm|hrs?|horas)\\b| de la (?:manana|tarde|noche|madrugada))?'
/** ¿«Mañana», «el jueves» o «el 31» es esa fecha? De hoy a una semana. */
function isThatDay(said, date, today) {
  if (!said || !isDate(date) || !isDate(today) || date < today) return false
  if (/\bhoy\b/.test(said)) return date === today
  if (/\bpasado manana\b/.test(said)) return date === addCivilDays(today, 2)
  if (/\bmanana\b/.test(said)) return date === addCivilDays(today, 1)
  const number = said.match(/\b(\d{1,2})\b/)?.[1]
  if (number) return Number(number) === Number(date.slice(8)) && daysBetween(today, date) <= 31
  const name = said.match(new RegExp(`\\b${weekday}\\b`))?.[0]
  return !!name && weekdayOf(date) === name && daysBetween(today, date) <= 7
}

/**
 * «El de mañana a las 16», «lo de las 8», «la del jueves a las 10»: ese día, a esa hora, hay una sola cosa y es esa.
 * Sin decir el día es la más próxima a esa hora.
 */
export function pointsByMoment(target, text, events, context) {
  const at = minutesOf(target?.time), today = context?.todayISO
  if (at === null || !isDate(target.date) || !today || target.date < today) return false
  const own = '(?<![a-z])(?:lo|el|la|eso|ese|esa)', value = norm(text)
  const spots = [...value.matchAll(new RegExp(`${own} (?:de |del |que (?:tengo|tenia|hay|habia|esta|estaba|puse|pusiste|dejaste|quedo) (?:para )?)(${dayName})(?:,? (?:a|de) las?)? (${hour})(?![\\d:])`, 'g'))].map(match => ({ day: match[1], clock: match[2] }))
    .concat([...value.matchAll(new RegExp(`${own} (?:de |que (?:tengo|tenia|hay|habia|esta|estaba|puse|pusiste|dejaste|quedo) a )las? (${hour})(?![\\d:])(?: (?:de |del )?(${dayName}))?`, 'g'))].map(match => ({ day: match[2] || null, clock: match[1] })))
  return spots.some(({ day, clock }) => {
    const [dial] = clockMentions(`a las ${clock}`), exact = explicitClockEvidence(`a las ${clock}`)
    if (dial === undefined) return false
    const same = event => { const start = minutesOf(event.time); return start !== null && (exact ? start === minutesOf(exact) : start % 720 === dial % 720) }
    const there = events.filter(event => isLive(event) && isDate(event.date) && event.date >= today && same(event) && (!day || isThatDay(day, event.date, today)))
    const first = there.map(event => event.date).sort()[0], nearest = there.filter(event => event.date === first)
    return nearest.length === 1 && nearest[0].id === target.id
  })
}

/** «El de hoy me choca, muévelo»: ese día queda una sola cosa, o una sola de las que venían hablando (`among`). */
export function pointsByDay(target, text, events, context, among = []) {
  const today = context?.todayISO, now = minutesOf(context?.currentTime24)
  if (!isLive(target) || !isDate(target.date) || !today || target.date < today) return false
  const ahead = event => isLive(event) && isDate(event.date) && !(event.date === today && now !== null && minutesOf(event.time) !== null && minutesOf(event.time) + 90 < now)
  return [...norm(text).matchAll(new RegExp(`(?<![a-z])(?:lo|el|la|eso|ese|esa) (?:de |del |que (?:tengo|tenia|hay|puse|pusiste|dejaste|quedo) (?:para )?)(${dayName})(?!,? (?:a|de|tipo) (?:las? )?\\d|(?: de| en| por)? la (?:manana|tarde|noche)\\b)`, 'g'))].some(([, day]) => {
    const there = events.filter(event => ahead(event) && isThatDay(day, event.date, today)), near = there.filter(event => among.includes(event.id))
    return (there.length === 1 ? there : near.length === 1 ? near : []).some(event => event.id === target.id)
  })
}

const toldDay = `(?:hoy|pasado manana|manana|(?:el |este )?${weekday}(?: \\d{1,2})?|(?:el |dia )\\d{1,2})(?: de (?!las?\\b)[a-z]+)?`
/** Lo que está justo a un día y una hora que nombró Focus: «el miércoles 30 a las 16:00», «— mañana 10:00». Lo de «(antes, …)» ya no es. */
export function atToldMoments(items, text, today) {
  const told = [...norm(text).replace(/\(antes[^)]*\)/g, ' ').matchAll(new RegExp(`(?<![a-z])(${toldDay})(?:,? (?:el )?${toldDay})?,? ?(?:(?:a|de|desde) las? |de |[—–:-] ?)?(\\d{1,2}):(\\d{2})`, 'g'))]
  return items.filter(item => isDate(item?.date) && told.some(([, day, hours, rest]) => minutesOf(item.time) === Number(hours) * 60 + Number(rest) && isThatDay(day, item.date, today)))
}

/**
 * «Me cambiaron el bus para las 10:30, cambia la hora de salir»: lo que iba antes se corre lo mismo. Devuelve lo otro que
 * se mueve, ese día, con la misma diferencia, y a qué hora queda. `null`: la hora nueva no sale de ahí.
 */
export function movesWith(target, time, text, events) {
  const from = minutesOf(target?.time), to = minutesOf(time), clocks = clockMentions(text)
  if (from === null || to === null || from === to || !clocks.length) return null
  const other = events.find(event => isLive(event) && event.id !== target.id && event.date === target.date && minutesOf(event.time) !== null
    && minutesOf(event.time) + to - from >= 0 && clocks.some(clock => clock % 720 === (minutesOf(event.time) + to - from) % 720))
  return other ? { event: other, time: clockOf(minutesOf(other.time) + to - from) } : null
}

// Avisar a un día y una hora: «avísame el miércoles a las 6 de la tarde», «recuérdamelo el día antes a las 8».
const notice = '(?:(?:me |nos )?(?:avis|recuerd|recorda|acuerd|acorda|notifi)[a-z]*|(?:un |el |ponme un |ponle un )?(?:aviso|recordatorio))'
const before = '(?:(?:el|un) dia (?:antes|anterior|previo)|la vispera|la (?:noche|tarde|manana) (?:antes|anterior)|(?:dos|tres|\\d) dias antes)'
/** Cada aviso con su día (`null`: el de la actividad) y su hora, y la frase en que lo pide. */
function noticesSaid(text) {
  const value = norm(text)
  for (const match of value.matchAll(new RegExp(`(?<![a-z])${notice}(?![a-z])`, 'g'))) {
    // Lo que viene después de «que» o de otra orden es otra cosa: «avísame el miércoles a las 6 que el jueves salgo a las 7».
    const rest = value.slice(match.index + match[0].length).split(/[.;!?\n]| que | para (?!las? \d)|, (?!y |el |a las )| y (?!el |la |a las |media\b|cuarto\b|\d|un |otra? )/)[0].slice(0, 110)
    const parts = rest.split(/,? y (?!media\b|cuarto\b)|, /).map(part => ({ clocks: clockMentions(part), part })).filter(({ clocks }) => clocks.length)
    if (!parts.length || parts.some(({ clocks }) => clocks.length > 1)) continue
    let day = null
    const said = parts.map(({ part, clocks }) => {
      const bare = part.replace(/\b(?:de|en|por) la manana\b/g, ' ')
      day = bare.match(new RegExp(`\\b(?:${before}|hoy|pasado manana|manana|(?:el |este )?${weekday}(?: \\d{1,2})?|el \\d{1,2}(?! ?:))\\b`))?.[0] || day
      return { day, clock: clocks[0], exact: explicitClockEvidence(part.trim()) }
    })
    return { said, phrase: value.slice(match.index, match.index + match[0].length) + rest, verb: match[0], rest: `${value.slice(0, match.index)} ${value.slice(match.index + match[0].length + rest.length)}` }
  }
  return null
}
/** El día de ese aviso, para algo que es el `date`. */
function noticeDay(day, date, today) {
  if (!day) return date
  if (new RegExp(`^${before}$`).test(day)) return addCivilDays(date, -(({ dos: 2, tres: 3 })[day.split(' ')[0]] || Number(day.match(/^\d/)?.[0]) || 1))
  // El que nombró, antes de la actividad o ese mismo día.
  return Array.from({ length: 8 }, (_, index) => addCivilDays(date, -index)).find(item => isThatDay(day, item, today)) || null
}
/** Minutos antes de la actividad, de mayor a menor. `null`: no pidió un aviso a una hora, o no cae antes. */
function noticeOffsetsFor({ said }, date, start, today, own = null) {
  const offsets = said.map(({ day, clock, exact }) => {
    const on = noticeDay(day, date, today)
    if (!on || on < today) return null
    const halves = exact ? [minutesOf(exact)] : [clock % 720, clock % 720 + 720], room = daysBetween(on, date) * 1440 + start
    const evening = /noche|tarde/.test(day || ''), usual = clock % 720 < 420 || evening ? 1 : 0
    const at = halves.length === 1 ? halves[0] : own !== null && halves.includes(own) ? own : halves[usual] < room ? halves[usual] : halves[0]
    return room - at > 0 && room - at <= 10080 ? room - at : null
  })
  return offsets.length && offsets.every(Boolean) ? [...new Set(offsets)].sort((a, b) => b - a) : null
}

/**
 * «El jueves a las 7 salgo al terminal, avísame el miércoles a las 6»: es un aviso de esa salida. La IA lo anota como otra
 * actividad con el mismo nombre, y si ya estaba guardada le inventa «30 minutos antes». `same` dice si dos títulos son lo mismo.
 */
export function settleNotices(actions, { text, events = [], context, same }) {
  const asked = noticesSaid(text), today = context?.todayISO
  if (!asked || !today) return actions
  const timed = action => /^create_(?:event|reminder)$/.test(action?.type || '') && isDate(action.dateISO) && minutesOf(action.time) !== null
  const instant = item => daysBetween(today, item.dateISO || item.date) * 1440 + minutesOf(item.time)
  // La hora de esta es la del aviso, y no la de la actividad.
  const isNotice = action => timed(action) && asked.said.some(({ day, clock }) => minutesOf(action.time) % 720 === clock % 720 && (!day || new RegExp(before).test(day) || isThatDay(day, action.dateISO, today)))
  const later = (action, item) => { const gap = instant(item) - instant(action); return gap > 0 && gap <= 10080 }
  const extra = new Set(), warned = new Map()
  const warn = (item, offset) => warned.set(item, [...(warned.get(item) || []), offset])
  let settled = actions.map(action => {
    if (!isNotice(action)) return action
    const main = actions.find(other => other !== action && timed(other) && !isNotice(other) && same(other.title, action.title) && later(action, other))
    if (main) { extra.add(action); warn(main, instant(main) - instant(action)); return action }
    // «Recuérdame el lunes a las 9 llamar a Juan» es otra vez; «lo de llamar a Juan, avísame el lunes a las 9», un aviso de la que está.
    const saved = /^(?:me |nos )?(?:avis|notifi)/.test(asked.verb) || /\b(?:lo|la|el|eso) del? /.test(asked.rest) || !asked.phrase.includes(norm(action.title).split(' ').at(-1))
      ? events.find(event => isLive(event) && isDate(event.date) && minutesOf(event.time) !== null && same(event.title, action.title) && later(action, event)) : null
    if (!saved || actions.some(other => other?.targetEventId === saved.id)) return action
    return { ...action, type: 'edit_event', targetEventId: saved.id, title: '', subtitle: null, place: null, dateISO: null, time: null, durationMinutes: 0, category: null, alert: null, reminderOffsetMinutes: instant(saved) - instant(action) }
  }).filter(action => !extra.has(action))
  settled = settled.map(action => {
    const offsets = warned.get(action)
    // Un recordatorio suena además a su hora.
    if (offsets) return { ...action, reminderOffsetMinutes: offsets[0], alsoNotices: [...offsets.slice(1), ...(action.type === 'create_reminder' ? [0] : [])] }
    if (action?.reminderOffsetMinutes == null || action.reminderOffsetMinutes === 0) return action
    const saved = action.type === 'edit_event' ? events.find(event => event?.id === action.targetEventId) : null
    const on = action.dateISO || saved?.date, at = minutesOf(action.time || saved?.time)
    if (!saved && !timed(action) || !isDate(on) || at === null || isNotice(action)) return action
    const said = noticeOffsetsFor(asked, on, at, today)
    return said ? { ...action, reminderOffsetMinutes: said[0], alsoNotices: said.slice(1) } : action
  })
  return settled
}
const NOTICE = ' «Avísame el miércoles a las 6» es un aviso de algo que pasa otro día, no otra actividad: anota la actividad a SU día y hora y, además, un create_reminder con el MISMO título al día y la hora del aviso; el servidor los junta. Si ya está en events, basta ese create_reminder.'
/** Va justo antes del mensaje, si pide un aviso a un día y una hora y hay otra hora de la que hablar. */
export function noticeNote(message, events = []) {
  const asked = noticesSaid(message)
  return asked && asked.said.some(({ day }) => day) && (clockMentions(asked.rest).length > 0 || /\b(?:tipo|como a|a eso de|cerca de|a las?) \d/.test(asked.rest) || /^(?:me |nos )?avis/.test(asked.verb) && events.length > 0) ? NOTICE : ''
}

const unmoved = /\b(?:quedo|quedaron|sigue|siguio|esta|aparece|salio|dejaste)\b[^.;!?]{0,30}\b(?:misma hora|donde mismo|como (?:estaba|antes)|sin (?:cambiar|mover|correr))\b|\bno (?:se|lo|la|me lo|me la) (?:movi|corri|cambi|actualiz|atras|adelant)[a-z]*\b|\b(?:quedo|sigue) igual\b/
/**
 * «Buscar el repuesto quedó a la misma hora», y el recibo dice que se corrió de las 17:30 a las 18:30: ya está hecho.
 * Moverlo otra vez lo dejaba una hora más allá de lo que quería.
 */
export function movedAlready(message, history = [], events = []) {
  const said = norm(message)
  if (!unmoved.test(said)) return null
  const lines = history.slice(-8).filter(item => item?.role === 'assistant').flatMap(item => String(item.content || '').split('\n')).reverse()
  for (const line of lines) {
    const match = line.match(/Actualicé «([^»]{1,120})»:\s*(.+?) a las (\d{1,2}:\d{2}(?:\s*[ap]\.?\s*m\.?)?)\s*\(antes,? (.+?) a las (\d{1,2}:\d{2}(?:\s*[ap]\.?\s*m\.?)?)\)/i)
    if (!match) continue
    const words = norm(match[1]).match(/[a-z0-9ñ]{4,}/g) || [], now = minutesOf(match[3]), old = minutesOf(match[5])
    const event = events.find(item => isLive(item) && norm(item.title) === norm(match[1]) && minutesOf(item.time) === now)
    if (!event || now === old && norm(match[2]) === norm(match[4]) || !words.some(word => said.includes(word.slice(0, 6)))) continue
    // Si dice otra hora, es un cambio nuevo.
    if (clockMentions(message).some(clock => clock % 720 !== now % 720 && clock % 720 !== old % 720)) return null
    const day = (text, hour) => `${text} a las ${clockOf(hour)}`, sameDay = norm(match[2]) === norm(match[4])
    return { event, text: `«${event.title}» sí se movió: pasó de ${sameDay ? `las ${clockOf(old)}` : day(match[4], old)} a ${sameDay ? `las ${clockOf(now)}` : day(match[2], now)}. ¿Lo quieres a otra hora?` }
  }
  return null
}
export const movedNote = moved => moved ? ` Ojo: eso ya se hizo. ${moved.text} Díselo; no lo muevas otra vez.` : ''

const thing = '(?:la|el|los|las|mi|mis|esa|ese|lo de(?:l| la)?) (?!(?:hora|horario|dia|fecha|tema|cosa|nombre|titulo|duracion|lugar|aviso|alarma|recordatorio|agenda|semana|tarde|noche|manana|proxim|ultim|otr|primer|segund|lunes|martes|miercoles|jueves|viernes|sabado|domingo)[a-z]*\\b)([a-z]{4,}[^.,;!?]{0,40})'
const changes = [new RegExp(`\\b(?:borr|elimin|cancel|anul|quit|cambi|muev|mov|atras|adelant|posterg|aplaz)(?:a|e|ar|es|as|ame|eme|en|emos|amos|er)? (?:me )?${thing}`), new RegExp(`(?<![a-z])${thing}.{0,30}\\b(?:dej[ae]l[oa]s?|manten(?:l[oa]s?)?|no l[oa]s? (?:borr|elimin|cancel|muev|cambi)[a-z]*|(?:borr|elimin|cancel|muev|cambi)[a-z]?l[oa]s?)\\b`)]
/** Nombra algo para cambiarlo o dejarlo igual y nada suyo se llama así. */
export function missingNote(message, events = [], tasks = []) {
  // «Cambié la clave del correo» cuenta algo que hizo; no pide nada.
  const said = norm(String(message || '').normalize('NFC').replace(/(?<!\p{L})\p{L}+[éí](?!\p{L})/gu, '·'))
  if (!changes.some(pattern => pattern.test(said))) return ''
  const words = title => norm(title).match(/[a-z0-9ñ]{4,}/g) || []
  const named = [...events.map(event => event?.title), ...tasks.map(task => task?.label)].some(title => { const own = words(title); return own.length > 0 && own.every(word => said.includes(word.slice(0, 5))) })
  return named ? '' : ' Si nombra algo que no está en events ni en tasks (ni con otro nombre parecido), dile que no lo ves en su agenda; no lo des por hecho ni digas que lo dejaste igual.'
}
