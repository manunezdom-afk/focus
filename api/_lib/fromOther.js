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
const much = `(?:(?:(?:unos|unas|como) )?${amount} (min(?:uto)?s?|hrs?|horas?)(?: y (media|cuarto))? )?`, nearly = '(?:(?:justo|inmediatamente|apenas|recien|altiro|al tiro|enseguida|(?:un )?(?:poco|rato|ratito)) )?'
const SIGNS = [
  // «Para la semana del dentista», «la semana antes del viaje»: un día de esa semana, y se muestra cuál.
  { kind: 'week', pattern: `(?:(?:para|pa|en) )?(?:(?:la|esa|a la) )?(?:misma )?semana (?:(antes|despues|anterior|siguiente|previa|posterior) )?(?:${DE}|al? ${THE})` },
  // «El día después del dentista» va antes que «después del dentista».
  { kind: 'day', pattern: `(?:(?:para|pa|en) )?(?:(?:(?:el|al?|ese|este) )?(?:mismo )?dia (?:(antes|despues|anterior|siguiente|previo|posterior) )?|(?:(?:la|esa|esta) )?(?:misma )?(?:noche|tarde|manana) (?:(antes|anterior|previa|siguiente) )?|al (otro) dia |${amount} dias? (antes|despues) )(?:${QUE}|al? ${THE})` },
  { kind: 'after', pattern: `${much}${nearly}(?:(?:(?:despues|luego) de que|cuando|apenas|en cuanto|una vez que) (?:(?:me|nos|se) )?(?:termin|acab|salg|vuelv|desocup)[a-z]* (?:del? )?${THE}|(?:despues|luego) ${DE}${GOING}|(?:al (?:terminar|acabar|finalizar|salir|volver)|terminando|acabando|saliendo|volviendo|a la salida) (?:del? )?${THE}|tras ${THE})` },
  { kind: 'before', pattern: `${much}${nearly}(?:antes (?:de que (?:empiece|comience|parta|sea) ${THE}|${DE}${GOING})|previo al? ${THE})` },
  { kind: 'hour', pattern: `(?:(?:a|para|en|de) la (?:misma )?hora|(?:al?|en) (?:el )?mismo (?:tiempo|horario|momento)) ${QUE}` },
].map(({ kind, pattern }) => ({ kind, pattern: new RegExp(`(?<![a-z0-9])${pattern}`, 'g') }))
const HINT = /\b(?:antes|despues|luego|tras|previo|terminando|acabando|saliendo|volviendo|salida|hora|dia|dias|noche|tarde|manana|semana|tiempo|horario|momento)\b|\b(?:cuando|apenas|al|cuanto|vez que)\b.{1,12}\b(?:termin|acab|finaliz|sal|vol|vuelv|desocup)/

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
  // «Agenda pilates a la misma hora que el yoga», que es mañana: también ese día. Al mover algo, solo la hora.
  if (kind === 'hour') return { day: !own && time !== null && time === start && date === anchor.date, hour: time !== null && time === start }
  // Lo que no tiene hora, o dura varios días: el día de después o el de antes.
  if (start === null) { const days = !date ? 0 : kind === 'after' ? gap(lastsUntil(anchor) || anchor.date, date) : gap(date, anchor.date); return { day: days >= 1 && days <= 3, hour: false } }
  const lasts = action.durationMinutes || (own && spanOf(own).end !== null ? spanOf(own).end - spanOf(own).start : 0)
  const near = time === null ? false : off ? (kind === 'after' ? [base + off, start + off] : [start - off, start - off - lasts]).includes(time) : kind === 'after' ? time >= base && time > start && time - base <= (end === null ? 90 : 60) : time < start && time + lasts <= start && start - time - lasts <= (lasts ? 60 : 90)
  // «Para después del dentista», a una hora que es antes: el día está bien y la hora no. Se muestra, y no se guarda sola.
  const then = time ?? at, isRight = then === null || (kind === 'after' ? then >= base : then < start), on = date || own?.date || null, isGone = anchor.date === context.todayISO && time !== null && time < minutesOf(context.currentTime24)
  // «Pon el yoga después de la natación», y la IA trae la hora sin el día: es el de la natación.
  return { day: !!date && date === anchor.date && (off ? near : isRight || !!own), hour: near && !isGone && (on === anchor.date || !date), date: near && !isGone && !date && on !== anchor.date ? anchor.date : null, isOff: !isRight }
}

/** Cada «después de…», «antes de…» de un texto, con las cosas que puede nombrar. */
function signsIn(text, anchors) {
  const value = flat(text), found = []
  if (!HINT.test(value)) return found
  for (const { kind, pattern } of SIGNS) for (const match of value.matchAll(pattern)) {
    const from = match.index + match[0].length, rest = value.slice(from), list = anchors.map(item => ({ item, length: named(rest, titleOf(item)) })).filter(({ item, length }) => length > 0 && saidNumber(titleOf(item), rest.slice(0, 60)) >= 0), most = Math.max(0, ...list.map(({ length }) => length))
    if (!most || found.some(other => match.index < other.end && from > other.at)) continue
    const [, a, b, c] = match, many = NUMBERS[a] ?? (Number(a) || 0), back = word => /^(?:antes|anterior|previ[oa])$/.test(word) ? -1 : 1, isDay = kind === 'day' || kind === 'week'
    const off = isDay || !a ? 0 : /^h/.test(b) ? (a === 'media' ? 30 : many * 60 + (c === 'media' ? 30 : c ? 15 : 0)) : many
    const step = !isDay ? 0 : a || b ? back(a || b) : c ? 1 : match[4] ? (NUMBERS[match[4]] ?? Number(match[4])) * back(match[5]) : 0
    found.push({ kind, off, step, at: match.index, end: from + most, items: list.filter(({ length }) => length === most).map(({ item }) => item) })
  }
  return found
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
  const moved = item => { const other = actions.find(action => /^edit_/.test(action?.type || '') && idOf(action) === item.id && (action.dateISO || action.time)); return other ? { ...item, date: other.dateISO || item.date, ...(other.time ? { time: other.time, endTime: other.durationMinutes ? clock(minutesOf(other.time) + other.durationMinutes) : null } : {}) } : item }
  const made = actions.map((action, index) => /^create_/.test(action?.type || '') && isDate(action.dateISO) && action.title ? { id: `plan:${index}`, title: action.title, date: action.dateISO, time: action.time, endTime: action.time && action.durationMinutes ? clock(minutesOf(action.time) + action.durationMinutes) : null } : null).filter(Boolean)
  const anchors = [...items.filter(item => item?.id && titleOf(item) && isDate(item.date) && !item.cancelled).map(moved), ...made]
  const isSelf = (anchor, action, index) => anchor.id === idOf(action) || anchor.id === `plan:${index}` || /^create_/.test(action.type) && flat(titleOf(anchor)).trim() === flat(String(action.title || '')).trim()
  const written = new Map(), dates = new Map()
  let doubts = false
  for (const text of new Set(texts)) for (const sign of signsIn(text, anchors)) {
    const phrase = flat(text).slice(sign.at, sign.end), part = `${text.slice(0, sign.at)} ${text.slice(sign.end)}`
    if (written.has(phrase)) continue
    // Algo nuevo sin hora no necesita que se le compruebe el día.
    const isAsked = action => /^(?:create|edit)_(?:event|reminder|task)$/.test(action?.type || '') && (!!action.time || /^edit/.test(action.type))
    const all1 = actions.flatMap((action, index) => !isAsked(action) ? [] : sign.items.filter(item => !isSelf(item, action, index)).map(item => ({ action, index, ...fits(item, sign, action, ownOf(action), context) })).filter(({ day, hour }) => day || hour))
    // «Voy al súper a las 11, y avísame una hora antes de la cena»: ese «antes» es del aviso de la cena.
    if (actions.some((action, index) => (action?.reminderOffsetMinutes != null || action?.alert) && sign.items.some(item => isSelf(item, action, index)) && (flat(plain(action.sourceText)).includes(phrase) || !all1.some(({ action: other }) => flat(plain(other.sourceText)).includes(phrase))))) continue
    // De algo que se repite, el de ese mismo día; el día solo se completa si la hora no la dijo aparte.
    const options = all1.filter(option => option.date ? !all1.some(other => other.index === option.index && !other.date) && !clockMentions(part).length : true)
    const quoted = options.filter(({ action }) => flat(plain(action.sourceText)).includes(phrase)), list = quoted.length ? quoted : options
    const says = ({ action, day, hour, date }) => {
      const near = typeof action.sourceText === 'string' && flat(plain(action.sourceText)).includes(phrase) ? flat(plain(action.sourceText)).replace(phrase, ' ') : part, time = minutesOf(action.time), start = ownOf(action) ? spanOf(ownOf(action)).start : null
      const on = date || (day ? action.dateISO : null), hours = clockMentions(near).filter(value => start === null || value !== start % 720 || value === time % 720)
      return [on && !daysNamed(near, [], context.todayISO).includes(on) ? dayWords(on, context) : '', hour && !hours.length ? `a las ${Math.floor(time / 60)}:${String(time % 60).padStart(2, '0')}` : ''].filter(Boolean).join(' ')
    }
    // «La natación y el yoga para después del dentista», una detrás de la otra: el día es el mismo, y las horas las puso la IA.
    const all = new Set(list.map(says)), days = new Set(list.map(option => says({ ...option, hour: false }))), isShared = all.size > 1 && days.size === 1 && list.every(({ day, date }) => day || date)
    if (all.size !== 1 && !isShared) continue
    const [words] = isShared ? days : all
    // «Pasa el yoga al día del dentista»: para el martes 5.
    if (words) written.set(phrase, sign.kind === 'day' && !/^(?:el|ese|este|dia|mismo)\b/.test(phrase) ? `para ${words}` : words)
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
