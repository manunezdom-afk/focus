// Lo que la persona señala sin decir su nombre: «el de mañana a las 16», «lo de las 8», «me cambiaron el bus para las
// 10:30», «avísame el miércoles a las 6», «quedó a la misma hora». La IA casi siempre lo entiende; aquí se comprueba con
// lo que dijo y se hacen las cuentas, para no botar una respuesta buena ni guardar una cosa por otra.
import { addCivilDays } from './dateContext.js'
import { clockMentions, explicitClockEvidence } from './novaCaptureEvidence.js'
import { beforeOffsets } from './novaTemporalEvidence.js'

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
/**
 * «Después me pongo con el logo del miércoles a las 12»: esa es la entrega del logo que ya está ahí, y no otra cosa a la
 * misma hora. Devuelve la que nombró.
 */
export function namesSaved(action, text, events, context) {
  const at = minutesOf(action?.time), said = norm(text), wordsOf = title => norm(title).match(/[a-z0-9]{4,}/g) || []
  if (at === null || !isDate(action?.dateISO)) return null
  return events.find(event => isLive(event) && event.date === action.dateISO && minutesOf(event.time) === at
    && wordsOf(event.title).some(word => wordsOf(action.title).includes(word) && [...said.matchAll(new RegExp(`\\b(?:el|la|los|las|lo) (?:de(?:l| la)? )?(?:[a-z0-9]+ ){0,2}?${word}[a-z]* (?:[a-z0-9]+ ){0,2}?del? (${dayName})`, 'g'))]
      .some(match => isThatDay(match[1], event.date, context?.todayISO)))) || null
}
/** «A las 8 igual», y lo que se acaba de anotar era a las 8 de la mañana: es la misma mitad del día. */
export function sameHalf(time, text, history = []) {
  const said = norm(text), at = minutesOf(time)
  if (at === null || !/\b(?:igual|tambien|mism[oa]s?|lo mismo)\b/.test(said) || /\b(?:de|en|por) la (?:manana|tarde|noche|madrugada)\b|\b(?:mediodia|medianoche)\b|\d ?[ap]\.? ?m\b/.test(said)) return null
  for (const item of history.slice(-4).reverse()) {
    const clock = explicitClockEvidence(item?.content, { clock24: item?.role === 'assistant' }), other = minutesOf(clock)
    if (other !== null && other % 720 === at % 720) return other === at ? null : clock
  }
  return null
}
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

const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']
const saysFar = /\b(?:(?:proximo|otro) ano|ano (?:que viene|siguiente|proximo|entrante|subsiguiente)|(?:en|dentro de|por|cada|son|faltan?) (?:un|una|dos|tres|cuatro|cinco|seis|diez|\d{1,2}) (?:anos?|meses)|anos? (?:mas|despues))\b/
/** La próxima vez que llega ese día del año. */
const nextTime = (date, today) => Array.from({ length: 9 }, (_, index) => `${Number(today.slice(0, 4)) + index}${date.slice(4)}`)
  .find(day => day >= today && new Date(`${day}T12:00:00Z`).toISOString().slice(0, 10) === day) || date
/**
 * «El lunes» es el que viene, y la IA a veces lo escribe con otro año: «2029-01-04», o enero del año que termina. El recibo
 * dice «el lunes 4» y nadie lo nota. Sin un año dicho, es la próxima vez que llega ese día.
 */
export function nearestYear(date, today, said = '') {
  const text = norm(said), away = daysBetween(today, date)
  if (away >= -180 && away <= 330 || (text.match(/\b(?:19|20)\d{2}\b/g) || []).includes(date.slice(0, 4)) || away > 0 && saysFar.test(text)) return date
  return nextTime(date, today)
}
/** El 2 de enero, «el 20» es el de enero: la IA a veces escribe el de diciembre, que ya pasó. */
function comingDay(date, text, today) {
  const said = norm(text), number = Number(date.slice(8))
  if (new RegExp(`\\b${MONTHS[Number(date.slice(5, 7)) - 1]}\\b`).test(said)) return nextTime(date, today)
  if (!new RegExp(`(?<![a-z])(?:el|dia|del|al) (?:dia )?${number}(?![\\d:]| ?(?:am|pm|hrs?|horas?|minutos?)\\b)`).test(said)) return date
  const year = Number(today.slice(0, 4)), month = Number(today.slice(5, 7)) - 1
  return Array.from({ length: 13 }, (_, index) => new Date(Date.UTC(year, month + index, number, 12))).filter(day => day.getUTCDate() === number)
    .map(day => day.toISOString().slice(0, 10)).find(day => day >= today) || date
}
/** Contó algo de un día que ya pasó: esa fecha está bien donde está. */
const saysGone = text => /\b(?:ayer|anteayer|antier|antes de ayer|anoche|pasad[oa]s?(?! manana))\b/.test(norm(text))
/** Las fechas que escribió la IA, en el año y el mes que corresponden. `past`: esa frase habla de algo que ya hizo. */
export function settleDates(actions, { text, history = [], events = [], tasks = [], context, past }) {
  const today = context?.todayISO, said = [text, ...history.slice(-6).map(item => item?.content || '')].join('\n')
  if (!isDate(today)) return actions
  return actions.map(action => {
    if (!isDate(action?.dateISO) || Number.isNaN(Date.parse(action.dateISO))) return action
    const id = action.targetEventId || action.targetTaskId, own = `${action.sourceText || ''}\n${text}`
    if (id && [...events, ...tasks].some(item => item?.id === id && item.date === action.dateISO)) return action
    const near = nearestYear(action.dateISO, today, said)
    let dateISO = near < today && !past(own) && !saysGone(own) ? comingDay(near, own, today) : near
    if (dateISO === action.dateISO) return action
    // Con la fecha perdida manda el día que dijo: «el jueves» es el que viene, aunque ese número caiga otro día.
    const named = WEEKDAYS.filter(day => new RegExp(`\\b${day}s?\\b`).test(norm(own)))
    if (named.length && !named.includes(weekdayOf(dateISO))) {
      const day = named.includes(weekdayOf(action.dateISO)) ? weekdayOf(action.dateISO) : named[0]
      dateISO = [1, 2, 3, 4, 5, 6, 7].map(days => addCivilDays(today, days)).find(date => weekdayOf(date) === day)
    }
    return { ...action, dateISO }
  })
}
/** Quedó en un día que ya pasó, y nadie habló de algo que ya hizo. */
export const isGone = (action, text, context, past) => isDate(action?.dateISO) && action.dateISO < context?.todayISO && ![action.sourceText || '', text].some(part => past(part) || saysGone(part))

/** «Hoy», «mañana», «el viernes 1»; más lejos, también el mes, y el año si no es el que viene: «el lunes 15 de marzo». */
export function dayWords(date, context) {
  const today = context?.todayISO, name = { miercoles: 'miércoles', sabado: 'sábado' }[weekdayOf(date)] || weekdayOf(date)
  if (date === today) return 'hoy'
  if (today && date === addCivilDays(today, 1)) return 'mañana'
  const away = today ? daysBetween(today, date) : 0, plain = `el ${name} ${Number(date.slice(8))}`
  if (away >= -6 && away <= 6) return plain
  return `${plain} de ${MONTHS[Number(date.slice(5, 7)) - 1]}${away > 330 || away < -180 ? ` de ${date.slice(0, 4)}` : ''}`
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
// Otra cosa que dice después de pedir el aviso: «a las 3 me avisas y la junta queda a las 4».
const elsewhere = new RegExp(`[.;!?\\n]| que | pero (?!a (?:las?|eso)\\b|tipo |como |mejor |el (?:dia|mismo|${weekday}|\\d)|(?:a )?la (?:noche|tarde|manana|vispera)|(?:(?:pasado )?manana|hoy)(?: (?:a|tipo|como a) (?:las? )?[a-z0-9:]+(?: y (?:media|cuarto))?(?: de la [a-z]+)?)? ?(?:$|[.,;!?]))| para (?!las? \\d)|, (?!y |el (?:dia|mismo|${weekday}|\\d)|a las )| y (?!el (?:dia|mismo|${weekday}|\\d)|(?:a )?la (?:noche|tarde|manana|vispera|una\\b)|a las |media\\b|cuarto\\b|\\d|un |una |otra? )`)
const filler = new RegExp(`\\b(?:ya|bacan|entonces|ok|okay|vale|dale|oye|si|mejor|solo|solamente|pero|bueno|listo|hola|perfect[oa]|genial|ahi|tu|igual|eso|asi|y|po|porfa|por favor|en punto|${weekday}|hoy|pasado|manana|el|este|dia|de la (?:manana|tarde|noche|madrugada))\\b|\\b(?:a|tipo|como a|cerca de|a eso de)? ?(?:las? )?(?:\\d{1,2}(?::\\d{2})?|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)(?: y (?:media|cuarto))?(?: ?(?:am|pm|hrs?))?\\b`, 'g')
/** «Mañana a las 3 me avisas»: la hora va antes y es solo eso. «Tengo dentista a las 5 me avisas» habla de la hora del dentista. */
// «Déjalo el jueves a las 9 y avísame una hora antes»: esas 9 son de la actividad.
const hourFirst = lead => { if (/\b(?:y|e) $/.test(lead)) return null; const part = lead.split(/[.;,!?¿¡\n]| que | pero /).at(-1); return clockMentions(part).length === 1 && !/[a-z]{3}/.test(part.replace(/\b(?:un rato |un poco )?antes (?:del? |que )(?:el |la |los |las |mi |ir al? |salir )?[a-z]+(?: con [a-z]+)?\b/g, ' ').replace(filler, ' ')) ? part : null }
/**
 * «Avísame 30 minutos antes de la clase de hoy a las 7», «recuérdame la clase de las 7, media hora antes»: la hora es de la
 * clase, y el aviso va media hora antes. «Avísame el miércoles a las 6 y también 30 minutos antes» sí es a esa hora.
 */
const leadTime = /\b(?:un |una )?(?:rato|ratito|poco|poquito) antes\b|\bde (?:anticipacion|antelacion)\b/
const isRelative = text => leadTime.test(text) || beforeOffsets(text).length > 0
const itsOwnHour = (part, sentence, events) => isRelative(part) || isRelative(sentence) && /[a-z]{3}/.test(part.replace(filler, ' ').replace(/\b(?:del?|la|las|los|con|una?|tambien)\b/g, ' ')) && !notItsHour(part, sentence, events)
/** «Avísame de la reunión con Ana el miércoles a las 6, y también 30 minutos antes», y la reunión es el jueves a las 11: esas 6 son del aviso. */
function notItsHour(part, sentence, events = []) {
  const at = sentence.indexOf(part), named = events.filter(event => isLive(event) && minutesOf(event.time) !== null && (norm(event.title).match(/[a-z]{4,}/g) || ['-']).every(word => part.includes(word.slice(0, 5))))
  return named.length > 0 && at >= 0 && /^,? (?:y|e|mas)\b[^,.;]{0,30}\bantes\b/.test(sentence.slice(at + part.length)) && named.every(event => minutesOf(event.time) % 720 !== clockMentions(part)[0] % 720)
}
const noticeDays = `\\b(?:${before}|hoy|pasado manana|manana|(?:el |este )?${weekday}(?: \\d{1,2})?|el \\d{1,2}(?! ?:))\\b`
/** «Mañana me avisas a las 3»: ese día es del aviso. En «tengo dentista mañana, avísame a las 8» es del dentista. */
const dayFirst = lead => { const part = lead.split(/[.;,!?¿¡\n]| que | pero | y /).at(-1); return clockMentions(part).length || /[a-z]{3}/.test(part.replace(new RegExp(before, 'g'), ' ').replace(filler, ' ')) ? null : part.match(new RegExp(noticeDays))?.[0] || null }
/** Cada aviso con su día (`null`: el de la actividad) y su hora, y la frase en que lo pide. `events`: lo guardado, para no confundir su hora con la del aviso. */
function allNoticesSaid(text, events = []) {
  const value = norm(text), found = []
  for (const match of value.matchAll(new RegExp(`(?<![a-z])${notice}(?![a-z])`, 'g'))) {
    // «No me avises a las 8» no pide ninguno.
    if (/\b(?:no|sin|ni) $/.test(value.slice(0, match.index))) continue
    // Lo que viene después de «que» o de otra orden es otra cosa: «avísame el miércoles a las 6 que el jueves salgo a las 7».
    const rest = value.slice(match.index + match[0].length).split(elsewhere)[0].slice(0, 110)
    // «Avísame tempranito»: a las 8, y se le dice, para que lo cambie si quiere otra.
    const parts = rest.split(/,? y (?!media\b|cuarto\b)|, /).map(part => clockMentions(part).length || !/(?<!\b(?:llegar|salir|partir|irme|irnos|volver|acostarme|levantarme|dormir|entrar) (?:(?:muy|bien|mas) )?)\b(?:tempranito|temprano|a primera hora)\b/.test(part) ? { clocks: clockMentions(part), part } : { clocks: [480], part: `${part} a las 8 de la manana`, isSoft: true })
      .filter(({ clocks }) => clocks.length)
    const lead = parts.length || isRelative(rest) || !/^(?:me |nos )?(?:avis|recuerd|acuerd|notifi)/.test(match[0]) ? null : hourFirst(value.slice(0, match.index))
    if (lead) parts.push({ clocks: clockMentions(lead), part: lead })
    if (!parts.length || parts.some(({ clocks }) => clocks.length > 1)) continue
    if (parts.some(({ part }) => itsOwnHour(part, value.slice(match.index).split(/[.;!?\n]/)[0], events))) continue
    let day = dayFirst(value.slice(0, match.index))
    const said = parts.map(({ part, clocks, isSoft }) => {
      const bare = part.replace(/\b(?:de|en|por) la manana\b/g, ' ')
      day = bare.match(new RegExp(noticeDays))?.[0] || day
      // «A las 9 en la mañana» también dice cuál de las dos.
      const morning = /\b(?:en|por) la manana\b/.test(part) && clocks[0] % 720 >= 240 ? `${String(Math.floor(clocks[0] % 720 / 60)).padStart(2, '0')}:${String(clocks[0] % 60).padStart(2, '0')}` : null
      return { day, part, clock: clocks[0], exact: explicitClockEvidence(part.trim()) || morning, ...(isSoft ? { isSoft } : {}) }
    })
    const tail = value.slice(match.index + match[0].length).split(/[.;!?\n]|, (?!a las? )| y (?!(?:media|cuarto|a las?|\d)\b)/)[0].slice(0, 110)
    found.push({ said, tail, isSoft: said.some(item => item.isSoft), phrase: value.slice(match.index, match.index + match[0].length) + rest, verb: match[0], rest: `${value.slice(0, match.index)} ${value.slice(match.index + match[0].length + rest.length)}` })
  }
  return found
}
const noticesSaid = (text, events) => allNoticesSaid(text, events)[0] || null
/** Lo que nombra una frase de aviso, sin el verbo, la hora ni el día: «recuérdame a las 6 llamar a mi hermana» → llamar, hermana. */
const thingsIn = part => (part.replace(filler, ' ').match(/[a-z]{3,}/g) || []).filter(word => !/^(?:para|cuando|antes|sobre|tengo|como|luego|despues|rato|ratito|tarde|noche|que|los|las|del|una|uno|con|por|mis|tambien|otra|otro|vez|lo|me|mi)$/.test(word))
/** «Avísame una hora antes de la cena y recuérdame a las 6 llamar a mi hermana»: ese aviso no es de la cena. */
const namesIt = (part, title) => { const own = norm(title).match(/[a-z]{3,}/g) || []; return thingsIn(part).some(word => own.some(theirs => theirs === word || theirs.length > 4 && word.length > 4 && theirs.slice(0, 5) === word.slice(0, 5))) }
const ANYWAY = /^(?:rat[io]|nomas|porfa|entonces|mejor|claro|luego|siempre|salir|irme|irnos|partir|llegar|alcanz|prepar|alist|arregl|vest|levant|despert|estar$|empez|entrar|conect|acord|olvid|atras|tiempo|list[oa]$|calma|salg|vaya|tenga|pueda|favor|gracias|acaso|mism|tod[oa]s?$|amb[oa]s|ell[oa]s?$|cada$|activ|event|avis|alarm|notif|recor|cosa|anticip|tempran|junt|hora|minut|segur|falt|pasa|celular|telefono)/
/** «Yoga a las 7 y recuérdame mandar el informe a las 9»: si la IA olvidó el informe, ese aviso no pasa al yoga. */
const ofAnother = (asked, about) => { const own = asked.tail.split(/ para (?!las? \d)/)[0]; return thingsIn(own).some(word => word.length > 3 && !ANYWAY.test(word)) && !namesIt(asked.tail, about) && !/\b(?:es[aeo]|esto|lo mismo)\b/.test(own) }
/** El día de ese aviso, para algo que es el `date`. */
function noticeDay(day, date, today) {
  if (!day) return date
  if (new RegExp(`^${before}$`).test(day)) return addCivilDays(date, -(({ dos: 2, tres: 3 })[day.split(' ')[0]] || Number(day.match(/^\d/)?.[0]) || 1))
  // El que nombró, antes de la actividad o ese mismo día.
  return Array.from({ length: 8 }, (_, index) => addCivilDays(date, -index)).find(item => isThatDay(day, item, today)) || null
}
/** Minutos antes de la actividad, de mayor a menor. `null`: no pidió un aviso a una hora, o no cae antes. */
function noticeOffsetsFor({ said }, date, start, { todayISO: today, currentTime24 }) {
  const now = minutesOf(currentTime24)
  const offsets = said.map(({ day, clock, exact, isSoft }) => {
    const on = noticeDay(day, date, today)
    if (!on || on < today) return null
    // «Avísame a las 9» de algo que es a las 21:00 es a su hora: quedaba para las 9 de la mañana, doce horas antes.
    if (!exact && !isSoft && on === date && clock % 720 === start % 720) return 0
    const both = [clock % 720, clock % 720 + 720], ahead = both.filter(half => on > today || now === null || half > now)
    const halves = exact ? [minutesOf(exact)] : ahead.length === 1 ? ahead : both, room = daysBetween(on, date) * 1440 + start
    const evening = /noche|tarde/.test(day || ''), usual = clock % 720 < 420 || evening ? 1 : 0
    // «Cena mañana a las 9, avísame a las 7»: la que queda más cerca de la cena, y no las 7 de la mañana. La IA a veces cuenta trece horas.
    const isNear = halves.length > 1 && on === date && !isSoft && halves[1] < room
    const at = halves.length === 1 ? halves[0] : isNear ? halves[1] : halves[usual] < room ? halves[usual] : halves[0]
    // Algo a las 8 o antes: «temprano» es una hora antes.
    return room - at > 0 && room - at <= 10080 ? room - at : isSoft && on === date && room > 60 ? 60 : null
  })
  return offsets.length && offsets.every(offset => offset !== null) ? [...new Set(offsets)].sort((a, b) => b - a) : null
}

/** «Otro aviso para revisar lo del vuelo», «llegar al partido media hora antes»: es otra cosa por hacer, y lo que está queda como estaba. */
const ownTask = (action, event) => { const verb = norm(action.title).match(/^[a-z]{3,}(?:ar|er|ir)(?=(?:l[aeo]s?|me|te|se)?\b)/)?.[0]; return !!verb && !norm(event.title).includes(verb.slice(0, -2)) }
/** Un aviso de algo que ya está, en vez de otra actividad con el mismo nombre. */
const asWarning = (action, saved, offsets) => ({ ...action, type: 'edit_event', targetEventId: saved.id, title: '', subtitle: null, place: null, dateISO: null, time: null, durationMinutes: 0, category: null, alert: null, reminderOffsetMinutes: offsets[0], ...(offsets.length > 1 ? { alsoNotices: offsets.slice(1) } : {}) })
/**
 * «Avísame 20 minutos antes de la clase», «un ratito antes»: es un aviso de la que ya está. La IA a veces lo escribe como otra
 * actividad con el mismo nombre, a la hora de la clase o a la del aviso: quedaban dos, o el aviso se perdía.
 */
export function noticesBefore(actions, { text, events = [], context, same }) {
  const message = norm(text), today = context?.todayISO
  if (!today || !isRelative(message) || !new RegExp(`(?<![a-z])${notice}(?![a-z])`).test(message)) return actions
  const asked = beforeOffsets(message), instant = (date, time) => daysBetween(today, date) * 1440 + minutesOf(time)
  return actions.map(action => {
    if (!/^create_(?:event|reminder)$/.test(action?.type || '') || action.alert === 'alarm' || !isDate(action.dateISO) || minutesOf(action.time) === null) return action
    const own = action.reminderOffsetMinutes > 0 ? action.reminderOffsetMinutes : null, at = instant(action.dateISO, action.time)
    const near = events.filter(event => isLive(event) && isDate(event.date) && minutesOf(event.time) !== null && same(event.title, action.title) && !ownTask(action, event))
      .map(event => ({ event, gap: instant(event.date, event.time) - at })).filter(({ gap }) => gap === 0 ? own !== null : gap > 0 && (asked.includes(gap) || gap <= 60 && leadTime.test(message)))
    return near.length === 1 && !actions.some(other => other?.targetEventId === near[0].event.id) ? asWarning(action, near[0].event, [near[0].gap || own]) : action
  })
}
/**
 * «El jueves a las 7 salgo al terminal, avísame el miércoles a las 6»: es un aviso de esa salida. La IA lo anota como otra
 * actividad con el mismo nombre, y si ya estaba guardada le inventa «30 minutos antes». `same` dice si dos títulos son lo mismo.
 */
export function settleNotices(actions, options) {
  return options.context?.todayISO ? allNoticesSaid(options.text, options.events || []).slice(0, 12).reduce((list, asked) => settleNotice(list, asked, options), actions) : actions
}
function settleNotice(actions, asked, { text, events = [], context, same }) {
  const today = context.todayISO, called = action => action?.title?.trim() || events.find(item => item?.id === action?.targetEventId)?.title || ''
  // Si nombra otra cosa del plan, y no esta, no es de esta.
  const theirs = (part, action) => !namesIt(part, called(action)) && actions.some(other => other !== action && called(other) !== called(action) && namesIt(part, called(other)))
  const mine = action => { if (ofAnother(asked, `${called(action)} ${action?.subtitle || ''}`)) return null; const said = asked.said.filter(item => !theirs(item.part, action)); return said.length && !theirs(asked.phrase.slice(asked.verb.length), action) ? { ...asked, said } : null }
  // «… y también 30 minutos antes», dicho con todas sus letras: ese no se cambia por el de la hora, se suman.
  const besides = action => action.reminderOffsetMinutes > 0 && beforeOffsets(norm(text)).includes(action.reminderOffsetMinutes) ? [action.reminderOffsetMinutes] : []
  const timed = action => /^create_(?:event|reminder)$/.test(action?.type || '') && isDate(action.dateISO) && minutesOf(action.time) !== null
  const instant = item => daysBetween(today, item.dateISO || item.date) * 1440 + minutesOf(item.time)
  // La hora de esta es la del aviso, y no la de la actividad.
  const isNotice = action => timed(action) && (mine(action)?.said || []).some(({ day, clock }) => minutesOf(action.time) % 720 === clock % 720 && (!day || new RegExp(before).test(day) || isThatDay(day, action.dateISO, today)))
  const later = (action, item) => { const gap = instant(item) - instant(action); return gap > 0 && gap <= 10080 }
  const extra = new Set(), warned = new Map()
  const warn = (item, offset) => warned.set(item, [...(warned.get(item) || []), offset])
  // «Recuérdame el lunes a las 9 llamar a Juan» es otra vez; «lo de llamar a Juan, avísame el lunes a las 9», un aviso de la que está.
  const ofSaved = (action, fits) => /^(?:me |nos )?(?:avis|notifi)/.test(asked.verb) || /^(?:me |nos )?(?:recuerd|acuerd)[a-z]* (?:de )?(?:lo|eso) (?:del?|con) /.test(asked.phrase) || /\b(?:lo|la|el|eso) del? /.test(asked.rest) || !asked.phrase.includes(norm(action.title).split(' ').at(-1))
    ? events.find(event => isLive(event) && isDate(event.date) && minutesOf(event.time) !== null && same(event.title, action.title) && !ownTask(action, event) && fits(event) && !actions.some(other => other?.targetEventId === event.id)) : null
  /**
   * «Avísame más ratito» → «a las 9 y media», a las ocho de la noche y de la pastilla de las 21:00: la de hoy suena a las 21:30. Se
   * leía como las 9 de la mañana, y quedaba un aviso once horas antes, todos los días. Una cita no se corre por pedir un aviso.
   */
  const now = minutesOf(context.currentTime24), [hint] = asked.said
  const tonight = action => {
    if (asked.said.length !== 1 || asked.isSoft || hint.day && hint.day !== 'hoy' || now === null || !/^(?:create_(?:event|reminder)|edit_event)$/.test(action?.type || '')) return null
    const aimed = action.type === 'edit_event' ? events.find(item => item?.id === action.targetEventId) : null, title = aimed?.title || action.title
    // «A las 21:00 recuérdame confirmar el hotel, y a las 21:15 salir»: ese aviso es del hotel, y no de la salida.
    const about = asked.phrase.slice(asked.verb.length).replace(filler, ' ').match(/[a-z]{4,}/g)?.filter(word => !/^(?:para|cuando|antes|sobre|tengo|como|luego|despues|rato|ratito|tarde|noche)$/.test(word)) || []
    if (about.length && !about.some(word => norm(title).includes(word.slice(0, 5))) && actions.some(other => other !== action && about.some(word => norm(other?.title || events.find(item => item?.id === other?.targetEventId)?.title).includes(word.slice(0, 5))))) return null
    // La IA también lo escribe como «30 minutos antes».
    if (!title || action.type === 'edit_event' && !(action.time ? minutesOf(action.time) % 720 === hint.clock % 720 : (action.reminderOffsetMinutes != null || action.alert === 'notification') && !action.dateISO)) return null
    // «Recuérdame salir al yoga a las 18:30»: el yoga queda con sus avisos, y la salida es otra cosa.
    const leaves = value => /^(?:salir|partir|irse)\b/.test(norm(value)), event = events.find(item => isLive(item) && item.date === today && minutesOf(item.time) !== null && same(item.title, title) && (leaves(item.title) || !leaves(title))), next = (hint.exact ? [minutesOf(hint.exact)] : [hint.clock % 720, hint.clock % 720 + 720]).find(half => half > now)
    if (!event || next === undefined) return null
    const at = minutesOf(event.time)
    if (next < at) return action.type === 'edit_event' && action.time ? null : asWarning(action, event, [at - next])
    return next > at && !event.endTime && (event.reminder || /^[a-z]{3,}(?:ar|er|ir)\b/.test(norm(event.title)))
      ? { ...action, type: 'edit_event', targetEventId: event.id, title: '', subtitle: null, place: null, dateISO: null, time: `${String(Math.floor(next / 60)).padStart(2, '0')}:${String(next % 60).padStart(2, '0')}`, durationMinutes: 0, category: null, alert: null, reminderOffsetMinutes: null, onlyToday: true } : null
  }
  let settled = actions.map(action => {
    const own = mine(action)
    if (!own) return action
    const later1 = tonight(action)
    if (later1) return later1
    if (!isNotice(action)) {
      // La IA puso la hora del aviso en el día de la actividad: «el miércoles a las 6» quedaba el jueves a las 6.
      if (!timed(action) || !own.said.some(({ day, clock }) => day && minutesOf(action.time) % 720 === clock % 720)) return action
      const beside = item => (item.dateISO || item.date) === action.dateISO && minutesOf(item.time) % 720 !== minutesOf(action.time) % 720
      const main = actions.find(other => other !== action && timed(other) && same(other.title, action.title) && beside(other)), item = main || ofSaved(action, beside)
      const offsets = item && noticeOffsetsFor(own, action.dateISO, minutesOf(item.time), context)
      if (!offsets) return action
      if (main) { extra.add(action); offsets.forEach(offset => warn(main, offset)); return action }
      return asWarning(action, item, offsets)
    }
    const main = actions.find(other => other !== action && timed(other) && !isNotice(other) && same(other.title, action.title) && later(action, other))
    if (main) { extra.add(action); warn(main, instant(main) - instant(action)); return action }
    // «Déjala a las 10 y avísame tempranito»: la hora la cambió, y el aviso vino como otra cosa con el mismo nombre.
    const moved = actions.map(other => ({ other, event: other?.type === 'edit_event' ? events.find(item => item?.id === other.targetEventId) : null }))
      .find(({ other, event }) => event && same(event.title, action.title) && isDate(other.dateISO || event.date) && minutesOf(other.time || event.time) !== null
        && later(action, { date: other.dateISO || event.date, time: other.time || event.time }))
    if (moved) { extra.add(action); warn(moved.other, instant({ date: moved.other.dateISO || moved.event.date, time: moved.other.time || moved.event.time }) - instant(action)); return action }
    const saved = ofSaved(action, event => later(action, event))
    return saved ? asWarning(action, saved, [instant(saved) - instant(action)]) : action
  }).filter(action => !extra.has(action))
  settled = settled.map(action => {
    const offsets = warned.get(action)
    // Un recordatorio suena además a su hora.
    if (offsets) return { ...action, reminderOffsetMinutes: offsets[0], alsoNotices: [...offsets.slice(1), ...besides(action), ...(action.type === 'create_reminder' ? [0] : [])], byClock: action.time || events.find(event => event?.id === action.targetEventId)?.time, ...(asked.isSoft && action.type === 'edit_event' ? { tellsNotice: true } : {}) }
    const own = mine(action)
    if (!own || action?.reminderOffsetMinutes == null || action.reminderOffsetMinutes === 0) return action
    const saved = action.type === 'edit_event' ? events.find(event => event?.id === action.targetEventId) : null
    const on = action.dateISO || saved?.date, at = minutesOf(action.time || saved?.time)
    if (!saved && !timed(action) || !isDate(on) || at === null || isNotice(action)) return action
    const said = noticeOffsetsFor(own, on, at, context)
    return said ? { ...action, reminderOffsetMinutes: said[0], alsoNotices: [...said.slice(1), ...besides(action)], byClock: action.time || saved?.time, ...(asked.isSoft ? { tellsNotice: true } : {}) } : action
  })
  // «Déjala a las 10 y avísame tempranito»: la IA cambió la hora, y del aviso solo habló o lo dejó a la hora misma.
  // Ese aviso sin hora a veces viene aparte, con el mismo nombre.
  const loose = action => /^create_(?:event|reminder)$/.test(action?.type || '') && !action.time && settled.some(other => other !== action && other?.type === 'edit_event' && same(events.find(event => event?.id === other.targetEventId)?.title || '', action.title || ''))
  if (settled.some(loose)) settled = settled.filter(action => !loose(action))
  const touched = settled.filter(action => /^(?:edit|create)_event$/.test(action?.type || '')), one = touched.find(action => action.time) || touched[0]
  if (one && mine(one) && settled.length === touched.length && touched.every(action => action === one || one.targetEventId && action.targetEventId === one.targetEventId && !action.time && !action.dateISO)
    && !touched.some(action => isNotice(action) || action.reminderOffsetMinutes > 0 || !['notification', null, undefined].includes(action.alert))) {
    const saved = events.find(event => event?.id === one.targetEventId), on = one.dateISO || saved?.date, at = minutesOf(one.time || saved?.time)
    const said = isDate(on) && at !== null ? noticeOffsetsFor(mine(one), on, at, context) : null
    if (said) settled = [{ ...one, alert: null, reminderOffsetMinutes: said[0], alsoNotices: said.slice(1), byClock: one.time || saved?.time, ...(asked.isSoft ? { tellsNotice: true } : {}) }]
  }
  return settled
}
const NOTICE = ' «Avísame el miércoles a las 6» es un aviso de algo que pasa otro día, no otra actividad: anota la actividad a SU día y hora y, además, un create_reminder con el MISMO título al día y la hora del aviso; el servidor los junta. Si ya está en events, basta ese create_reminder.'
/** Va justo antes del mensaje, si pide un aviso a un día y una hora y hay otra hora de la que hablar. */
export function noticeNote(message, events = []) {
  const asked = noticesSaid(message)
  return asked && asked.said.some(({ day }) => day) && (clockMentions(asked.rest).length > 0 || /\b(?:tipo|como a|a eso de|cerca de|a las?) \d/.test(asked.rest) || /^(?:me |nos )?avis/.test(asked.verb) && events.length > 0) ? NOTICE : ''
}

const leftDay = `(hoy|pasado manana|manana|(?:proximo )?${weekday}(?: \\d{1,2})?|\\d{1,2}(?! ?:))`
const left = () => new RegExp(`\\b(?:el|la|lo|los|las) (?:de |del )(?:el |este )?${leftDay}\\b[^.;,!?]{0,16}?\\b(?:(?:dejal[oa]s?|dejame(?:l[oa]s?)?|mantenl[oa]s?|que (?:quede|siga)|queda)\\b[^.;,!?]{0,14}?\\b(?:igual|como esta(?:ba)?|asi|tal cual|tranquil[oa]|donde esta(?:ba)?)\\b|no (?:me )?l[oa]s? (?:toques|cambies|muevas|borres|saques)\\b)`, 'g')
/** «Solo el del lunes 4, el de hoy déjalo igual»: ese día no se toca, aunque la IA apunte ahí. */
export const leavesAlone = (message, event, today) => !!event?.date && !!today && [...norm(message).matchAll(left())].some(([, named]) => isThatDay(named, event.date, today))
/** Lo que pide cambiar, sin lo que deja como está. */
export const withoutLeft = text => norm(text).replace(left(), ' ').replace(/\s+/g, ' ')
/** «Avísame un ratito antes»: son 15 minutos. La IA lo ponía o preguntaba «¿con cuántos minutos?», según el día. */
export const littleBeforeNote = message => new RegExp(`(?<![a-z])${notice}(?![a-z])`).test(norm(message)) && /\b(?:un )?(?:rato|ratito|poco|poquito) antes\b/.test(norm(message)) && !beforeOffsets(message).length
  ? ' «Un rato antes» son 15 minutos: ponlo así (reminderOffsetMinutes 15 en lo que ya está guardado), sin preguntar cuántos, y dile a qué hora le avisas.' : ''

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
  // «Necesito embalar, avisar al conserje y cambiar la cuenta de la luz»: es algo por hacer, no un cambio en su agenda.
  if (/\b(?:tengo que|necesito|hay que|debo|falta|recuerd[ae]me|acuerd[ae]me|anota\w*)\b[^.;?!]{0,200}\b(?:borrar|eliminar|cancelar|anular|quitar|cambiar|mover)\b/.test(said)) return ''
  const words = title => norm(title).match(/[a-z0-9ñ]{4,}/g) || []
  const named = [...events.map(event => event?.title), ...tasks.map(task => task?.label)].some(title => { const own = words(title); return own.length > 0 && own.every(word => said.includes(word.slice(0, 5))) })
  return named ? '' : ' Si nombra algo que no está en events ni en tasks (ni con otro nombre parecido), dile que no lo ves en su agenda; no lo des por hecho ni digas que lo dejaste igual.'
}
