// «Pásalo para después del dentista», «agenda pilates antes de la cena», «a la misma hora que el yoga», «el mismo día del dentista»: el día y la
// hora están en otra cosa de la agenda, y en la frase no aparecen. La IA los sacaba bien y, al comprobar, se perdía el día («después del
// dentista» dejaba la hora nueva en el día de antes), se preguntaba la hora o se dudaba de cuál de las dos se hablaba. Aquí se escriben los que
// trajo la IA, si calzan con esa otra cosa. Solo para comprobar: la IA lee el mensaje tal como llegó.
import { addCivilDays } from './dateContext.js'
import { daysNamed } from './dayAsked.js'
import { clockMentions } from './novaCaptureEvidence.js'
import { spelledTimes } from './novaTemporalEvidence.js'
import { saidNumber } from './numbered.js'
import { dayWords } from './pointedAt.js'
import { lastsUntil } from './wholeDay.js'

/** Sin tildes y en minúsculas, igual de largo que el original: se corta en el mismo lugar. */
const flat = text => text.replace(/[^\x00-\x7f]|[A-Z\n\t]/g, letter => letter.normalize('NFD')[0].toLowerCase()[0].replace(/\s/, ' '))
const NUMBERS = { un: 1, una: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, diez: 10, quince: 15, veinte: 20, treinta: 30, cuarenta: 40 }
const amount = `(\\d{1,3}|${Object.keys(NUMBERS).join('|')}|media)`
const DE = 'de(?:l| (?:la|los|las|el|mis?|es[ea]|nuestr[oa]))? ', THE = '(?:(?:el|la|los|las|mis?|es[ea]|nuestr[oa]) )?'
// «Después de ir al dentista», «antes de hacer yoga».
const GOING = '(?:(?:ir|irme|volver|venir|llegar|estar|hacer|tener|terminar|acabar|salir|pasar|jugar) (?:(?:al?|del?|en) )?(?:(?:el|la|los|las|mis?) )?)?'
const QUE = `(?:${DE}|(?:en )?que (?:(?:es|son|sea|tengo|tenga|tenemos|empieza|parte|comienza|toca|hay|voy|vamos) )?(?:al? )?${THE})`
const some = `${amount} (min(?:uto)?s?|hrs?|horas?)(?: y (media|cuarto))? `, many1 = `(?:(?:unos|unas|como) )?${some}`, much = `(?:${many1})?`, CLOSE = '(?:termin|acab|finaliz)[a-z]*', nearly = '(?:(?:justo|inmediatamente|apenas|recien|altiro|al tiro|enseguida|(?:un )?(?:poco|rato|ratito)) )?'
const SIGNS = [
  // «Para la semana del dentista», «la semana antes del viaje»: un día de esa semana, y se muestra cuál.
  { kind: 'week', pattern: `(?:(?:para|pa|en) )?(?:(?:la|esa|a la) )?(?:misma )?semana (?:(antes|despues|anterior|siguiente|previa|posterior) )?(?:${DE}|al? ${THE})` },
  // «El día después del dentista» va antes que «después del dentista».
  { kind: 'day', pattern: `(?:(?:para|pa|en) )?(?:(?:(?:el|al?|ese|este) )?(?:mismo )?dia (?:(antes|despues|anterior|siguiente|previo|posterior) )?|(?:(?:la|esa|esta) )?(?:misma )?(?:noche|tarde|manana) (?:(antes|anterior|previa|siguiente) )?|al (otro) dia |${amount} dias? (antes|despues) )(?:${QUE}|al? ${THE})` },
  // «10 minutos antes de que termine la natación», «cuando queden 10 minutos de natación», «a la hora que termina»: la hora sale del término.
  { kind: 'ending', pattern: `${many1}antes (?:(?:de )?que (?:(?:me|nos|se) )?${CLOSE} (?:del? )?${THE}|del? (?:(?:el|la) )?(?:fin|final|termino|cierre) ${DE}|de ${CLOSE} (?:del? )?${THE}|(?:de )?(?:salir|que (?:(?:me|nos) )?salg[a-z]*) ${DE})` },
  { kind: 'ending', pattern: `cuando (?:(?:me|nos|le|ya) )*(?:falten?|queden?) ${many1}(?:(?:para|pa) (?:(?:que )?(?:(?:me|nos|se) )?${CLOSE} (?:del? )?${THE}|el (?:fin|final|termino) ${DE})|${DE})` },
  { kind: 'ending', pattern: `(?:a|en) la hora (?:(?:en )?que (?:(?:me|nos|se) )?${CLOSE} (?:del? )?${THE}|del? (?:fin|final|termino) ${DE})` },
  // «Avísame antes de que termine la natación», sin decir cuánto: mientras dura.
  { kind: 'within', pattern: `antes (?:(?:de )?que (?:(?:me|nos|se) )?${CLOSE} (?:del? )?${THE}|del? (?:(?:el|la) )?(?:fin|final|termino) ${DE}|de (?:terminar|acabar|finalizar) (?:del? )?${THE}|(?:de )?(?:salir|que (?:(?:me|nos) )?salg[a-z]*) ${DE})` },
  // «Alarga el yoga hasta la cena», «estudiar desde las 3 hasta la natación»: termina cuando la otra empieza.
  { kind: 'until', pattern: `hasta (?:(?:que (?:empiec|empiez|comienc|comienz|part|sea)[a-z]*|el (?:inicio|comienzo) del?|la hora del?) )?(?:al? )?${THE}` },
  // «Agenda estudiar entre la natación y la cena»: en ese rato.
  { kind: 'between', pattern: `entre ${THE}` },
  { kind: 'before', pattern: `cuando (?:(?:me|nos|le|ya) )*(?:falten?|queden?) ${many1}(?:para|pa) (?:(?:que )?(?:empiece|comience|parta|sea) )?(?:al? )?${THE}` },
  { kind: 'after', pattern: `${much}${nearly}(?:(?:(?:despues|luego) de que|cuando|apenas|en cuanto|una vez que) (?:(?:me|nos|se) )?(?:(?:termin|acab|finaliz|salg|vuelv|desocup)[a-z]* (?:del? )?${THE}|(?:lleg|regres)[a-z]* ${DE})|(?:despues|luego) ${DE}${GOING}|(?:al (?:terminar|acabar|finalizar|salir|volver)|terminando|acabando|saliendo|volviendo|a la salida) (?:del? )?${THE}|(?:al (?:llegar|regresar)|llegando|regresando|a la vuelta|de vuelta|de regreso) ${DE}|tras ${THE})` },
  { kind: 'before', pattern: `${much}${nearly}(?:antes (?:de que (?:empiece|comience|parta|sea) ${THE}|${DE}${GOING})|previo al? ${THE})` },
  { kind: 'hour', pattern: `(?:(?:a|para|en|de) la (?:misma )?hora|(?:al?|en) (?:el )?mismo (?:tiempo|horario|momento)) ${QUE}` },
  // «Cuando salga a la natación», «al irme al dentista»: un rato antes.
  { kind: 'before', pattern: `(?:(?:cuando|apenas|en cuanto) (?:(?:ya|me|nos) )*(?:salg|vay|part)[a-z]*|al (?:salir|irme|irnos|partir)|saliendo) (?:para |pa |hacia |rumbo |camino )?(?:al? )?(?<=(?:para |pa |hacia |al? ))${THE}` },
  { kind: 'begin', pattern: `(?:cuando|apenas|en cuanto) (?:(?:me|nos|se) )?(?:empiec|empiez|comienc|comienz|part)[a-z]* (?:(?:a|en|con) )?${THE}|(?:cuando|apenas|en cuanto) (?:(?:ya|me|nos|se) )*(?:lleg|entr|este|estemos)[a-z]* (?:al? |en )${THE}|(?:al (?:llegar|entrar)|llegando|entrando) (?:al? |en )${THE}|(?:al (?:empezar|comenzar|partir)|empezando|al (?:inicio|comienzo)) (?:(?:del?|con) )?${THE}` },
].map(({ kind, pattern }) => ({ kind, pattern: new RegExp(`(?<![a-z0-9])${pattern}`, 'g') }))
const HINT = /\b(?:antes|despues|luego|tras|previo|terminando|acabando|saliendo|volviendo|salida|hora|dia|dias|noche|tarde|manana|semana|tiempo|horario|momento)\b|\b(?:cuando|apenas|al|cuanto|vez que|hasta)\b.{1,12}\b(?:termin|acab|finaliz|sal|vol|vuelv|desocup|empez|empiec|empiez|comenz|comienc|comienz|part|inicio|falt|qued|lleg|regres)|\b(?:llegando|regresando|empezando|vuelta|regreso|hasta|entre)\b/

const isDate = value => /^\d{4}-\d{2}-\d{2}$/.test(value || '')
const minutesOf = time => { const at = String(time || '').match(/^(\d{1,2}):(\d{2})\s*([ap])?/i); return at ? (at[3] ? Number(at[1]) % 12 + (/p/i.test(at[3]) ? 12 : 0) : Number(at[1])) * 60 + Number(at[2]) : null }
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const monday = date => addCivilDays(date, -((new Date(`${date}T12:00:00Z`).getUTCDay() + 6) % 7))
const gap = (from, to) => Math.round((Date.parse(`${to}T12:00:00Z`) - Date.parse(`${from}T12:00:00Z`)) / 864e5)
const titleOf = item => item?.title || item?.label || ''
/** Cuándo empieza y cuándo termina. De madrugada, al día siguiente. */
function spanOf(item) {
  const [from, until] = String(item.time || '').split(/\s+-\s+/), start = minutesOf(from), end = minutesOf(item.endTime || until)
  return { start, end: start === null || end === null || end === start ? null : end < start ? end + 1440 : end }
}

const SMALL = new Set(['de', 'del', 'la', 'el', 'los', 'las', 'con', 'al', 'a', 'en', 'mi', 'mis', 'por', 'para', 'su'])
// «Almorzar» y «almuerzo», «cenar» y «cena», «clases» y «clase».
const root = word => word.replace(/ue/g, 'o').replace(/ie/g, 'e')
const isLike = (a, b) => a === b || Math.min(a.length, b.length) >= 4 && [[a, b], [root(a), root(b)]].some(([one, two]) => one.startsWith(two.slice(0, Math.max(4, two.length - 2))) || two.startsWith(one.slice(0, Math.max(4, one.length - 2))))
/** Cuántas letras de lo que sigue nombran a esa cosa: en «cena con pia y me avisas», las de «cena con pia». 0, si no la nombra. */
function named(rest, title) {
  const own = flat(title.normalize('NFC')).match(/[a-z0-9]+/g) || []
  let end = 0, last = 0, tells = false
  for (const match of [...rest.matchAll(/[a-z0-9]+/g)].slice(0, 9)) {
    if (!/^[ «»"“”]*$/.test(rest.slice(last, match.index))) break
    const [word] = match, isOwn = own.some(other => isLike(other, word))
    if (!isOwn && !SMALL.has(word)) break
    last = match.index + word.length
    if (!isOwn) continue
    end = last; tells ||= word.length > 2 && !SMALL.has(word) && !/^\d+$/.test(word)
  }
  return tells ? end : 0
}

/** Lo que trae la IA, ¿calza con esa otra cosa? `day` y `hour`: qué queda dicho por ella; `date`: el día, si la IA no lo escribió. */
function fits(anchor, { kind, off, step }, action, own, context) {
  const { start, end } = spanOf(anchor), date = action.dateISO || null, time = minutesOf(action.time), at = own ? spanOf(own).start : null, base = end ?? start
  if (kind === 'day') return { day: !!date && date === addCivilDays(anchor.date, step), hour: false }
  if (kind === 'week') return { day: !!date && monday(date) === monday(addCivilDays(anchor.date, step * 7)), hour: false, isOff: true }
  // «La natación termina cuando empieza la cena», «alárgala hasta la cena»: lo que calza es su término.
  const begins = time ?? at, until = begins !== null && action.durationMinutes > 0 && start !== null && (date || own?.date) === anchor.date && begins + action.durationMinutes === start ? start : null
  if (kind === 'between') { const from = end ?? start, to = spanOf(anchor.next).start, lasts = action.durationMinutes || 0; return { day: !!date && date === anchor.date, hour: time !== null && time >= from && time + Math.max(lasts, 1) <= to && (date || own?.date) === anchor.date, lasts: lasts > 0 && time !== null && time + lasts === to ? to : null } }
  if (kind === 'until' || (kind === 'hour' || kind === 'begin') && until !== null && time === null) return { day: false, hour: until !== null, clock: until }
  // «Agenda pilates a la misma hora que el yoga», que es mañana: también ese día. Al mover algo, solo la hora.
  if (kind === 'hour') return { day: !own && time !== null && time === start && date === anchor.date, hour: time !== null && time === start }
  if (kind === 'begin') return { day: !!date && date === anchor.date, hour: time !== null && time === start && (!date || date === anchor.date), date: time !== null && time === start && !date && own?.date !== anchor.date ? anchor.date : null }
  if (kind === 'ending' || kind === 'within') {
    if (end === null || time === null) return { day: false, hour: false }
    const on = date || anchor.date, from = time + (on === addCivilDays(anchor.date, 1) ? 1440 : 0), isIt = (on === anchor.date || on === addCivilDays(anchor.date, 1)) && (kind === 'ending' ? from === end - off : from > start && from < end)
    return { day: isIt && !!date, hour: isIt, date: isIt && !date && !own ? anchor.date : null }
  }
  // Lo que no tiene hora, o dura varios días: el día de después o el de antes.
  if (start === null) { const days = !date ? 0 : kind === 'after' ? gap(lastsUntil(anchor) || anchor.date, date) : gap(date, anchor.date); return { day: days >= 1 && days <= 3, hour: false } }
  const lasts = action.durationMinutes || (own && spanOf(own).end !== null ? spanOf(own).end - spanOf(own).start : 0)
  const near = time === null ? false : off ? (kind === 'after' ? [base + off, start + off] : [start - off, start - off - lasts]).includes(time) : kind === 'after' ? time >= base && time > start && time - base <= (end === null ? 90 : 60) : time < start && time + lasts <= start && start - time - lasts <= (lasts ? 60 : 90)
  // «Para después del dentista», a una hora que es antes: el día está bien y la hora no. Se muestra, y no se guarda sola.
  const then = time ?? at, isRight = then === null || (kind === 'after' ? then >= base : then < start), on = date || own?.date || null, isGone = anchor.date === context.todayISO && time !== null && time < minutesOf(context.currentTime24)
  // «Pon el yoga después de la natación», y la IA trae la hora sin el día: es el de la natación.
  return { day: !!date && date === anchor.date && (off ? near : isRight || !!own), hour: near && !isGone && (on === anchor.date || !date), date: near && !isGone && !date && on !== anchor.date ? anchor.date : null, isOff: !isRight }
}

/** «Media hora», «una hora y cuarto», «10 minutos»: en minutos. */
const leadOf = (a, b, c) => { const many = NUMBERS[a] ?? (Number(a) || 0); return !a ? 0 : /^h/.test(b) ? (a === 'media' ? 30 : many * 60 + (c === 'media' ? 30 : c ? 15 : 0)) : many }
/** Cada «después de…», «antes de…» de un texto, con las cosas que puede nombrar. */
function signsIn(text, anchors) {
  const value = flat(text), found = []
  if (!HINT.test(value)) return found
  for (const { kind, pattern } of SIGNS) for (const match of value.matchAll(pattern)) {
    const from = match.index + match[0].length, rest = value.slice(from), list = anchors.map(item => ({ item, length: named(rest, titleOf(item)) })).filter(({ item, length }) => length > 0 && saidNumber(titleOf(item), rest.slice(0, 60)) >= 0), most = Math.max(0, ...list.map(({ length }) => length))
    if (!most || found.some(other => match.index < other.end && from > other.at)) continue
    if (kind === 'between') {
      const joint = value.slice(from + most).match(new RegExp(`^ y (?:(?:a|en) )?${THE}`)), begins = from + most + (joint?.[0].length || 0), others = joint ? anchors.map(item => ({ item, length: named(value.slice(begins), titleOf(item)) })).filter(({ length }) => length > 0) : [], longest = Math.max(0, ...others.map(({ length }) => length))
      const pairs = list.filter(({ length }) => length === most).flatMap(({ item }) => others.filter(({ item: other, length }) => length === longest && other.date === item.date && other.id !== item.id).map(({ item: other }) => [item, other]).filter(([one, two]) => spanOf(one).start !== null && spanOf(two).start !== null).map(([one, two]) => spanOf(one).start <= spanOf(two).start ? { ...one, next: two } : { ...two, next: one }))
      if (pairs.length) found.push({ kind, off: 0, step: 0, at: match.index, end: begins + longest, items: pairs })
      continue
    }
    const [, a, b, c] = match, many = NUMBERS[a] ?? (Number(a) || 0), back = word => /^(?:antes|anterior|previ[oa])$/.test(word) ? -1 : 1, isDay = kind === 'day' || kind === 'week'
    const off = isDay ? 0 : leadOf(a, b, c)
    const step = !isDay ? 0 : a || b ? back(a || b) : c ? 1 : match[4] ? (NUMBERS[match[4]] ?? Number(match[4])) * back(match[5]) : 0
    found.push({ kind, off, step, at: match.index, end: from + most, items: list.filter(({ length }) => length === most).map(({ item }) => item) })
  }
  return found
}

/** «Termina la natación», «Fin de natación», «Natación»: así se llama un aviso de que esa cosa termina. */
const namesEnd = (title, anchor) => { const words = flat(String(title || '').normalize('NFC')).match(/[a-z0-9]+/g) || [], own = (flat(titleOf(anchor).normalize('NFC')).match(/[a-z0-9]+/g) || []).filter(word => !SMALL.has(word)), isOwn = word => own.some(other => isLike(other, word))
  return words.some(isOwn) && words.every(word => SMALL.has(word) || isOwn(word) || /^(?:termin|acab|finaliz|fin(?:al)?$|cierr|sal(?:ir|ida|go)$|avis|alarma|record|hora$)/.test(word)) }
/** «Empieza la natación»: de eso ya avisa ella misma. */
const namesStart = (title, anchor) => { const said = flat(String(title || '').normalize('NFC')), left = said.replace(/\b(?:empi[a-z]*|comien[a-z]*|part(?:e|ida)|inicio|comienzo)\b/, ' '); return left !== said && namesEnd(left, anchor) }
/** «… y avísame cuando termine», «avísame 10 minutos antes de que termine», sin decir qué: lo que se acaba de nombrar. */
const BARE = new RegExp(`(?<![a-z0-9])(?:${much}${nearly}(antes) (?:de )?que (?:(?:me|nos|se) )?${CLOSE}|${much}${nearly}(?:(?:despues|luego) de que|cuando|apenas|en cuanto|una vez que|a la hora (?:en )?que) (?:(?:me|nos|se|ya) )*${CLOSE}|al (?:terminar|acabar|finalizar))(?=\\s*(?:$|[,.;!?)]|(?:y|e|pero|por favor|porfa|tambien)\\b))`, 'g')
const SAYS_NOTICE = /\b(?:avis|recuerd|acuerd|recordator|notific|alarma|alerta|despiert|suen|sonar)/
/**
 * «Avísame 10 minutos antes de que termine la natación». La IA se lo pone a la natación, y ese aviso suena antes de que empiece, o cuenta los
 * 10 minutos desde el inicio. Es un recordatorio aparte, 10 minutos antes del término. Si en la misma acción venía algo más («dura hasta las 7,
 * y avísame cuando termine»), eso queda: `rest`. `null`: no es eso.
 */
function endNotice(action, index, { signsOf, texts, plain, idOf, isSelf, clock, context }) {
  const isNew = /^create_(?:event|reminder|task)$/.test(action?.type || ''), hasNotice = action?.reminderOffsetMinutes != null || !!action?.alert && action.alert !== 'none', isMark = action?.type === 'edit_event' && hasNotice
  if (!isNew && !isMark || !SAYS_NOTICE.test(flat(texts[0]))) return null
  const quote = plain(action.sourceText), text = signsOf(quote).length ? quote : texts[0]
  for (const sign of signsOf(text)) {
    const phrase = flat(text).slice(sign.at, sign.end), isEnd = sign.kind === 'ending' || sign.kind === 'within' || sign.kind === 'after' && new RegExp(`\\b(?:${CLOSE}|sal(?:g[a-z]*|ir))\\b`).test(phrase)
    if (!isEnd) continue
    // «Agenda pilates por una hora y avísame 10 minutos antes de que termine»: el aviso venía en la misma actividad nueva.
    const isOwn = item => isMark ? item.id === idOf(action) : item.id === `plan:${index}` && hasNotice && action.durationMinutes > 0
    const found = sign.items.filter(item => spanOf(item).end !== null && item.date >= context.todayISO && (isOwn(item) || isNew && item.id !== `plan:${index}` && (!action.dateISO || action.dateISO === item.date || action.dateISO === addCivilDays(item.date, 1))))
    const item = (found.some(isOwn) ? found.filter(isOwn) : isMark ? [] : found).sort((left, right) => left.date.localeCompare(right.date))[0]
    if (!item) continue
    const { start, end } = spanOf(item), time = minutesOf(action.time), own = isOwn(item), isIts = own || namesEnd(action.title, item), late = time !== null && end > 1440 && time < start ? 1440 : 0
    if (action.durationMinutes > 0 && !isIts) continue
    // Lo que no es el aviso del término solo se corrige si la IA contó desde el inicio.
    if (!isIts && !(sign.kind === 'ending' && (time === null || sign.off > 0 && time === start - sign.off))) continue
    // Sin decir cuánto antes, vale la hora que eligió la IA; si no eligió, diez minutos.
    const at = sign.kind === 'within' ? !own && time !== null && time + late > start && time + late < end ? time + late : end - 10 : sign.kind === 'ending' ? end - sign.off : end + sign.off
    const name = titleOf(item), title = isIts && (own || isSelf(item, action, index)) ? `Termina ${name[0].toLowerCase()}${name.slice(1)}`.slice(0, 120) : action.title
    const read = { ...action, type: isIts ? 'create_reminder' : action.type, targetEventId: null, title, dateISO: addCivilDays(item.date, Math.floor(at / 1440)), time: clock(at % 1440), durationMinutes: 0, reminderOffsetMinutes: null }
    // La IA repite el nombre, el día y la hora de lo que ya estaba: no son cambios.
    const before = own && isMark ? sign.before(item.id) : null, isHeld = before && (!action.dateISO || action.dateISO === before.date) && (time === null || time === spanOf(before).start) && (!(action.durationMinutes > 0) || action.durationMinutes === spanOf(before).end - spanOf(before).start) && (!action.title || flat(action.title).trim() === flat(titleOf(before)).trim() || namesEnd(action.title, before))
    return own && !isHeld ? { isIts, rest: { ...action, reminderOffsetMinutes: null, alert: null }, action: { ...read, subtitle: null, place: null } } : { isIts, action: read }
  }
  return null
}

/**
 * Escribe el día y la hora que salen de otra cosa. `change`: para cada texto; `actions`: con el día que faltaba; `doubts`: algo no calza y se
 * muestra antes de guardarlo. `null`: no hay nada de eso, o lo que trajo la IA es otra cosa.
 */
export function fromOther({ message, actions = [], history = [], items = [], context }) {
  if (typeof message !== 'string' || !actions.length || !context?.todayISO) return null
  const plain = text => spelledTimes(String(text || '').normalize('NFC'))
  const texts = [message, ...history.filter(item => item?.role === 'user').slice(-3).map(item => item.content), ...actions.map(action => action?.sourceText)].filter(text => typeof text === 'string').map(plain)
  if (!texts.some(text => HINT.test(flat(text)))) return null
  const idOf = action => action?.targetEventId || action?.targetTaskId, ownOf = action => items.find(item => item?.id && item.id === idOf(action)) || null
  const clock = minutes => `${String(Math.floor(minutes / 60) % 24).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
  // Lo que se mueve o se crea en el mismo mensaje también sirve de referencia, donde queda.
  const moved = item => { const other = actions.find(action => /^edit_/.test(action?.type || '') && idOf(action) === item.id && (action.dateISO || action.time || action.durationMinutes > 0)), was = spanOf(item), from = minutesOf(other?.time) ?? was.start, lasts = other?.durationMinutes > 0 ? other.durationMinutes : was.end === null ? 0 : was.end - was.start
    return !other ? item : { ...item, date: other.dateISO || item.date, ...(from === null ? {} : { time: clock(from), endTime: lasts > 0 ? clock(from + lasts) : null }) } }
  const made = actions.map((action, index) => /^create_/.test(action?.type || '') && isDate(action.dateISO) && action.title ? { id: `plan:${index}`, title: action.title, date: action.dateISO, time: action.time, endTime: action.time && action.durationMinutes ? clock(minutesOf(action.time) + action.durationMinutes) : null } : null).filter(Boolean)
  const anchors = [...items.filter(item => item?.id && titleOf(item) && isDate(item.date) && !item.cancelled).map(moved), ...made]
  const isSelf = (anchor, action, index) => namesStart(action.title, anchor) || anchor.id === idOf(action) || anchor.id === `plan:${index}` || /^create_/.test(action.type) && flat(titleOf(anchor)).trim() === flat(String(action.title || '')).trim()
  const written = new Map(), dates = new Map()
  // «Agenda pilates por una hora y avísame cuando termine»: lo nuevo del mensaje, lo que cambia en él, o lo último que Focus dijo que guardó.
  const last = history.at(-1)?.role === 'assistant' ? flat(String(history.at(-1).content || '').normalize('NFC')) : '', timed = list => list.filter(item => spanOf(item).end !== null), changed = anchors.filter(item => actions.some(action => /^edit_event$/.test(action?.type || '') && idOf(action) === item.id))
  const told = anchors.filter(item => item.date >= context.todayISO && last.includes(`«${flat(titleOf(item).normalize('NFC'))}»`)).sort((left, right) => left.date.localeCompare(right.date))
  const [bare] = [timed(made), timed(changed), new Set(told.map(item => flat(titleOf(item)))).size === 1 ? timed(told).slice(0, 1) : []].find(list => list.length) || []
  const signsOf = text => {
    const signs = signsIn(text, anchors), value = flat(text)
    if (bare && SAYS_NOTICE.test(flat(texts[0]))) for (const match of value.matchAll(BARE)) {
      const [a, b, c] = match[1] ? match.slice(1, 4) : match.slice(5, 8), end = match.index + match[0].length
      if (!signs.some(other => match.index < other.end && end > other.at)) signs.push({ kind: match[4] ? a ? 'ending' : 'within' : 'after', off: leadOf(a, b, c), step: 0, at: match.index, end, items: [bare] })
    }
    return signs.map(sign => ({ ...sign, before: id => items.find(item => item?.id === id) }))
  }
  const ends = new Set(), extra = []
  actions = actions.map((action, index) => {
    const read = endNotice(action, index, { signsOf, texts, plain, idOf, isSelf, clock, context })
    if (read?.rest) { extra.push(read.action); return read.rest }
    if (read?.isIts) ends.add(index)
    return read?.action || action
  })
  extra.forEach(action => { ends.add(actions.length); actions.push(action) })
  let doubts = false
  for (const text of new Set(texts)) for (const sign of signsOf(text)) {
    const phrase = flat(text).slice(sign.at, sign.end), part = `${text.slice(0, sign.at)} ${text.slice(sign.end)}`
    if (written.has(phrase)) continue
    // Algo nuevo sin hora no necesita que se le compruebe el día.
    const isAsked = action => /^(?:create|edit)_(?:event|reminder|task)$/.test(action?.type || '') && (!!action.time || /^edit/.test(action.type))
    const all1 = actions.flatMap((action, index) => !isAsked(action) ? [] : sign.items.filter(item => ends.has(index) ? item.id !== `plan:${index}` : !isSelf(item, action, index)).map(item => ({ action, index, ...fits(item, sign, action, ownOf(action), context) })).filter(({ day, hour }) => day || hour))
    // «Voy al súper a las 11, y avísame una hora antes de la cena»: ese «antes» es del aviso de la cena.
    if (actions.some((action, index) => (action?.reminderOffsetMinutes != null || action?.alert) && sign.items.some(item => isSelf(item, action, index)) && (flat(plain(action.sourceText)).includes(phrase) || !all1.some(({ action: other }) => flat(plain(other.sourceText)).includes(phrase))))) continue
    // De algo que se repite, el de ese mismo día; el día solo se completa si la hora no la dijo aparte.
    const options = all1.filter(option => option.date ? !all1.some(other => other.index === option.index && !other.date) && !clockMentions(part).length : true)
    const quoted = options.filter(({ action }) => flat(plain(action.sourceText)).includes(phrase)), list = quoted.length ? quoted : options
    const says = ({ action, index, day, hour, date, clock: until = null, lasts = null }) => {
      const near = typeof action.sourceText === 'string' && flat(plain(action.sourceText)).includes(phrase) ? flat(plain(action.sourceText)).replace(phrase, ' ') : part, time = until ?? minutesOf(action.time), start = ownOf(action) ? spanOf(ownOf(action)).start : null
      const on = date || (day ? action.dateISO : null), hours = clockMentions(near).filter(value => start === null || value !== start % 720 || value === time % 720)
      return [on && !daysNamed(near, [], context.todayISO).includes(on) ? dayWords(on, context) : '', hour && (until !== null || ends.has(index) || !hours.length) ? `${until !== null && /^hasta\b/.test(phrase) ? 'hasta' : 'a'} las ${Math.floor(time / 60)}:${String(time % 60).padStart(2, '0')}` : '', lasts === null ? '' : `hasta las ${clock(lasts)}`].filter(Boolean).join(' ')
    }
    // «La natación y el yoga para después del dentista», una detrás de la otra: el día es el mismo, y las horas las puso la IA.
    const all = new Set(list.map(says)), days = new Set(list.map(option => says({ ...option, hour: false }))), isShared = all.size > 1 && days.size === 1 && list.every(({ day, date }) => day || date)
    if (all.size !== 1 && !isShared) continue
    const [words] = isShared ? days : all
    // «Avísame cuando termine la natación»: que termina la natación, el jueves a las 18:00. Sin decirlo, el nombre del aviso no salía en ninguna parte.
    const isIts = list.every(({ index }) => ends.has(index))
    // «Pasa el yoga al día del dentista»: para el martes 5.
    if (words) written.set(phrase, isIts ? `que ${list[0].action.title.replace(/^./, letter => letter.toLowerCase())} ${words}` : sign.kind === 'day' && !/^(?:el|ese|este|dia|mismo)\b/.test(phrase) ? `para ${words}` : words)
    // «La semana del dentista, el jueves»: qué día de esa semana ya lo dijo.
    const isTold = action => sign.kind === 'week' && new RegExp(`\\b${WEEKDAYS[new Date(`${action.dateISO}T12:00:00Z`).getUTCDay()]}\\b`).test(flat(part))
    for (const { index, date, isOff, action } of list) { if (date) dates.set(index, date); doubts ||= !!isOff && !isTold(action) }
  }
  if (!written.size && !dates.size) return null
  const change = text => {
    if (typeof text !== 'string') return text
    let value = plain(text)
    for (const [phrase, words] of written) { const at = flat(value).indexOf(phrase); if (at >= 0) value = `${value.slice(0, at)}${words}${value.slice(at + phrase.length)}` }
    return value
  }
  return { change, doubts, actions: actions.map((action, index) => ({ ...action, ...(dates.has(index) ? { dateISO: dates.get(index) } : {}), ...(typeof action?.sourceText === 'string' ? { sourceText: change(action.sourceText) } : {}) })) }
}
