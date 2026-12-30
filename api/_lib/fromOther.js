// «Pásalo para después del dentista», «agenda pilates antes de la cena», «a la misma hora que el yoga», «el mismo día del dentista»: el día y la
// hora están en otra cosa de la agenda, y en la frase no aparecen. La IA los sacaba bien y, al comprobar, se perdía el día («después del
// dentista» dejaba la hora nueva en el día de antes), se preguntaba la hora o se dudaba de cuál de las dos se hablaba. Aquí se escriben los que
// trajo la IA, si calzan con esa otra cosa. Solo para comprobar: la IA lee el mensaje tal como llegó.
import { addCivilDays } from './dateContext.js'
import { daysNamed } from './dayAsked.js'
import { clockMentions, clockRanges } from './novaCaptureEvidence.js'
import { spelledTimes } from './novaTemporalEvidence.js'
import { lengthsSaid } from './sessionAsk.js'
import { asEnd } from './shortAnswer.js'
import { saidNumber } from './numbered.js'
import { dayWords } from './pointedAt.js'
import { lastsUntil } from './wholeDay.js'

/** Sin tildes y en minúsculas, igual de largo que el original: se corta en el mismo lugar. */
export const flat = text => text.replace(/[^\x00-\x7f]|[A-Z\n\t]/g, letter => letter.normalize('NFD')[0].toLowerCase()[0].replace(/\s/, ' '))
const NUMBERS = { un: 1, una: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, diez: 10, quince: 15, veinte: 20, treinta: 30, cuarenta: 40 }
const amount = `(\\d{1,3}|${Object.keys(NUMBERS).join('|')}|media)`
const DE = 'de(?:l| (?:la|los|las|el|mis?|es[ea]|nuestr[oa]))? ', THE = '(?:(?:el|la|los|las|mis?|es[ea]|nuestr[oa]) )?'
// «Después de ir al dentista», «antes de hacer yoga».
const GOING = '(?:(?:ir|irme|volver|venir|llegar|estar|hacer|tener|terminar|acabar|salir|pasar|jugar) (?:(?:al?|del?|en) )?(?:(?:el|la|los|las|mis?) )?)?'
const QUE = `(?:${DE}|(?:en )?que (?:(?:es|son|sea|tengo|tenga|tenemos|empieza|parte|comienza|toca|hay|voy|vamos) )?(?:al? )?${THE})`
const some = `${amount} (min(?:uto)?s?|hrs?|horas?)(?: y (media|cuarto))? `, many1 = `(?:(?:unos|unas|como) )?${some}`, much = `(?:${many1})?`, CLOSE = '(?:termin|acab|finaliz)[a-z]*', nearly = '(?:(?:justo|inmediatamente|apenas|recien|altiro|al tiro|enseguida|(?:un )?(?:poco|rato|ratito)) )?'
// «Cuando salga del dentista» es cuando termina; «cuando salga al dentista», un rato antes de que empiece.
const NOT_TO = '(?!(?:al?|para|pa|hacia|rumbo|camino) )'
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
  { kind: 'after', pattern: `${much}${nearly}(?:(?:(?:despues|luego) de que|cuando|apenas|en cuanto|una vez que) (?:(?:me|nos|se) )?(?:(?:termin|acab|finaliz|salg|vuelv|desocup)[a-z]* (?:del? )?${NOT_TO}${THE}|(?:lleg|regres)[a-z]* ${DE})|(?:despues|luego) ${DE}${GOING}|(?:al (?:terminar|acabar|finalizar|salir|volver)|terminando|acabando|saliendo|volviendo|a la salida) (?:del? )?${NOT_TO}${THE}|(?:al (?:llegar|regresar)|llegando|regresando|a la vuelta|de vuelta|de regreso) ${DE}|tras ${THE})` },
  { kind: 'before', pattern: `${much}${nearly}(?:antes (?:de que (?:empiece|comience|parta|sea) ${THE}|${DE}${GOING})|previo al? ${THE})` },
  { kind: 'hour', pattern: `(?:(?:a|para|en|de) la (?:misma )?hora|(?:al?|en) (?:el )?mismo (?:tiempo|horario|momento)) ${QUE}` },
  // «Cuando salga a la natación», «al irme al dentista»: un rato antes.
  { kind: 'before', pattern: `(?:(?:cuando|apenas|en cuanto) (?:(?:ya|me|nos) )*(?:salg|vay|part)[a-z]*|al (?:salir|irme|irnos|partir)|saliendo) (?:para |pa |hacia |rumbo |camino )?(?:al? )?(?<=(?:para |pa |hacia |al? ))${THE}` },
  { kind: 'begin', pattern: `(?:cuando|apenas|en cuanto) (?:(?:me|nos|se) )?(?:empiec|empiez|comienc|comienz|part)[a-z]* (?:(?:a|en|con) )?${THE}|(?:cuando|apenas|en cuanto) (?:(?:ya|me|nos|se) )*(?:lleg|entr|vuelv|este|estemos)[a-z]* (?:al? |en )${THE}|(?:al (?:llegar|entrar|volver)|llegando|entrando|volviendo) (?:al? |en )${THE}|(?:al (?:empezar|comenzar|partir)|empezando|al (?:inicio|comienzo)) (?:(?:del?|con) )?${THE}` },
].map(({ kind, pattern }) => ({ kind, pattern: new RegExp(`(?<![a-z0-9])${pattern}`, 'g') }))
const HINT = /\b(?:antes|despues|luego|tras|previo|terminando|acabando|saliendo|volviendo|salida|hora|dia|dias|noche|tarde|manana|semana|tiempo|horario|momento)\b|\b(?:cuando|apenas|al|cuanto|vez que|hasta)\b.{1,12}\b(?:termin|acab|finaliz|sal|vol|vuelv|desocup|vay|ir(?:me|nos)|empez|empiec|empiez|comenz|comienc|comienz|part|inicio|falt|qued|lleg|regres)|\b(?:llegando|regresando|empezando|vuelta|regreso|hasta|entre)\b/

const isDate = value => /^\d{4}-\d{2}-\d{2}$/.test(value || '')
export const minutesOf = time => { const at = String(time || '').match(/^(\d{1,2}):(\d{2})\s*([ap])?/i); return at ? (at[3] ? Number(at[1]) % 12 + (/p/i.test(at[3]) ? 12 : 0) : Number(at[1])) * 60 + Number(at[2]) : null }
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const monday = date => addCivilDays(date, -((new Date(`${date}T12:00:00Z`).getUTCDay() + 6) % 7))
const gap = (from, to) => Math.round((Date.parse(`${to}T12:00:00Z`) - Date.parse(`${from}T12:00:00Z`)) / 864e5)
export const titleOf = item => item?.title || item?.label || ''
/** Cuándo empieza y cuándo termina. De madrugada, al día siguiente. */
export function spanOf(item) {
  const [from, until] = String(item.time || '').split(/\s+-\s+/), start = minutesOf(from), end = minutesOf(item.endTime || until)
  return { start, end: start === null || end === null || end === start ? null : end < start ? end + 1440 : end }
}

export const SMALL = new Set(['de', 'del', 'la', 'el', 'los', 'las', 'con', 'al', 'a', 'en', 'mi', 'mis', 'por', 'para', 'su'])
// «Almorzar» y «almuerzo», «cenar» y «cena», «clases» y «clase».
const root = word => word.replace(/ue/g, 'o').replace(/ie/g, 'e')
const isLike = (a, b) => a === b || Math.min(a.length, b.length) >= 4 && [[a, b], [root(a), root(b)]].some(([one, two]) => one.startsWith(two.slice(0, Math.max(4, two.length - 2))) || two.startsWith(one.slice(0, Math.max(4, one.length - 2))))
/** Cuántas letras de lo que sigue nombran a esa cosa: en «cena con pia y me avisas», las de «cena con pia». 0, si no la nombra. */
export function named(rest, title) {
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

/** Cuándo termina lo que empieza a `start`, por lo que se dijo: «a las 12», «una hora», «a las 4 de la mañana». `null`: no se dijo, o dijo dos cosas. */
function endAfter(start, clocks, lengths, heard) {
  if (lengths.length === 1 && !clocks.length) return start + lengths[0]
  if (clocks.length !== 1 || lengths.length) return null
  const [clock] = clocks, isLate = /\b(?:noche|tarde)\b|\d ?p\.? ?m\b/.test(heard), isEarly = /\b(?:de|en) la (?:manana|madrugada)\b|\d ?a\.? ?m\b/.test(heard)
  if (!isLate && !isEarly) return start + ((clock - start % 720 + 720) % 720 || 720)
  return start + ((clock + (isLate && !(clock === 0 && /\bnoche\b/.test(heard)) ? 720 : 0) - start + 1440) % 1440)
}
/** «Me demoro una hora», «son como 40 minutos ahí»: cuánto, y nada más. */
const ITS_LENGTH = /^(?:(?:que|porque|yo|creo que|supongo que|me|nos|se|va a|voy a|vamos a|deberia|puede) )*(?:dur[a-z]*|demor[a-z]*|tard[a-z]*|toma|son|es|sera|seran|estar|estare|estoy)(?: (?:de|como|unos|unas|un|una|uno|dos|tres|cuatro|media|casi|mas o menos|par|por|\d{1,3}|min(?:uto)?s?|horas?|hrs?|y|cuartos?|ahi|alla|adentro|creo|total|en total|mas|menos|aprox[a-z]*|quince|veinte|treinta|cuarenta|cincuenta|cinco|diez))+$/
/** «El dentista dura una hora», «mañana salgo del trabajo a las 6», «la reunión es hasta las 5»: el término que dijo de algo que no lo tenía. */
function endSaidOf(text, item, context) {
  const { start, end } = spanOf(item)
  if (start === null || end !== null) return null
  const parts = text.split(/[,;.]\s|\s(?:y|e|pero)\s(?!(?:media|cuarto)\b)/i)
  for (const [index, part] of parts.entries()) {
    const heard = flat(part), days = daysNamed(part, [], context.todayISO)
    // «Salgo de la casa a las 10 al dentista», «me demoro una hora al dentista»: eso es el camino.
    const heads = [...heard.matchAll(/[a-z0-9]+/g)].filter(match => !SMALL.has(match[0]) && named(heard.slice(match.index), titleOf(item)) > 0).map(match => heard.slice(0, match.index)).filter(head => !/\b(?:al?|para|pa|hacia) (?:(?:el|la|los|las|mis?) )?$/.test(head))
    // «Avísame cuando termine el dentista, me demoro una hora»: de lo que se acaba de nombrar.
    const beside = !heads.length && ITS_LENGTH.test(heard.trim().replace(/[.!]+$/, '')) && [parts[index - 1], parts[index + 1]].some(other => { const near = flat(other || ''); return new RegExp(`\\b(?:${CLOSE}|sal(?:g[a-z]*|ir))\\b`).test(near) && [...near.matchAll(/[a-z0-9]+/g)].some(match => !SMALL.has(match[0]) && named(near.slice(match.index), titleOf(item)) > 0) })
    if (days.length && !days.includes(item.date) || !heads.length && !beside) continue
    // «Me demoro una hora en el dentista», «el dentista me toma una hora»: eso dura.
    const there = beside ? heard.match(/\b(?:(?:me|nos|uno|yo) )*(?:demor|tard)[a-z]*\b|\b(?:voy a )?(?:estar|estare|estoy)\b|\b(?:son|es|sera|seran|toma)\b/)?.[0] : heads.some(head => /\ben (?:(?:el|la|los|las|mis?) )?$/.test(head)) && heard.match(/\b(?:(?:me|nos|uno|yo) )*(?:(?:demor|tard)[a-z]*|(?:(?:voy|vamos|tengo que|hay que) (?:a )?)?(?:estar|estare|estaremos|estoy|estamos|pasar|paso))\b/)?.[0] || heard.match(/\b(?:me|nos) (?:toma|lleva|ocupa|quita)\b/)?.[0]
    const isAway = /\b(?:antes|despues|luego|cada|casa)\b|\b(?:en|dentro de|faltan?|quedan?) (?:un|una|\d)/.test(heard), lengths = !isAway && (beside || there || /\b(?:dur[a-z]*|demora|tarda|son|es|sera|por)\b/.test(heard)) ? lengthsSaid(part) : [], clocks = isAway ? [] : new RegExp(`\\bhasta\\b|\\b(?:${CLOSE}|sal(?:go|e|imos|dre)|desocup[a-z]*)\\b`).test(heard) || clockRanges(part).length ? [...new Set([...clockRanges(part).map(range => range.to % 720), ...clockMentions(part)])].filter(clock => clock !== start % 720 && !clockRanges(part).some(range => range.from === clock)) : []
    const until = endAfter(start, clocks, lengths, heard)
    if (until !== null && until - start <= 960) return { until, said: part.trim(), there: lengths.length ? there : null }
  }
  return null
}

/** Lo que trae la IA, ¿calza con esa otra cosa? `day` y `hour`: qué queda dicho por ella; `date`: el día, si la IA no lo escribió. */
function fits(anchor, { kind, off, step }, action, own, context) {
  const { start, end } = spanOf(anchor), date = action.dateISO || null, clock = minutesOf(action.time), at = own ? spanOf(own).start : null, base = end ?? start
  // «Cuando salga de la fiesta», que termina a las 4 de la mañana: ya es el día siguiente.
  const isNext = kind === 'after' && clock !== null && start !== null && base + off >= 1440 && date === addCivilDays(anchor.date, 1), time = isNext ? clock + 1440 : clock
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
  const then = time ?? at, isRight = then === null || (kind === 'after' ? then >= base : then < start), on = date || own?.date || null, isGone = !isNext && anchor.date === context.todayISO && time !== null && time < minutesOf(context.currentTime24)
  // «Pon el yoga después de la natación», y la IA trae la hora sin el día: es el de la natación.
  return { day: !!date && (isNext || date === anchor.date) && (off ? near : isRight || !!own), hour: near && !isGone && (isNext || on === anchor.date || !date), date: near && !isGone && !date && on !== anchor.date ? anchor.date : null, isOff: !isRight }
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
/** «Termina la natación», y no «Natación» a secas. */
export const asksNotice = text => SAYS_NOTICE.test(flat(String(text || '').normalize('NFC')))
export const tellsItEnds = (title, anchor) => namesEnd(title, anchor) && /\b(?:termin|acab|finaliz|fin(?:al)?\b|cierr|sal(?:ir|ida|go)\b)/.test(flat(String(title).normalize('NFC')))
/** «Empieza la natación»: de eso ya avisa ella misma. */
const namesStart = (title, anchor) => { const said = flat(String(title || '').normalize('NFC')), left = said.replace(/\b(?:empi[a-z]*|comien[a-z]*|part(?:e|ida)|inicio|comienzo)\b/, ' '); return left !== said && namesEnd(left, anchor) }
/** «… y avísame cuando termine», «avísame 10 minutos antes de que termine», sin decir qué: lo que se acaba de nombrar. */
const LEAVE = '(?:salg|desocup)[a-z]*'
const BARE = new RegExp(`(?<![a-z0-9])(?:${much}${nearly}(antes) (?:de )?que (?:(?:me|nos|se) )?(?:${CLOSE}|${LEAVE})|${much}${nearly}(?:(?:despues|luego) de que|cuando|apenas|en cuanto|una vez que|a la hora (?:en )?que) (?:(?:me|nos|se|ya) )*(?:${CLOSE}|${LEAVE})|(?:al (?:terminar|acabar|finalizar|salir|desocuparme)|a la salida))(?=\\s*(?:$|[,.;!?)]|(?:y|e|pero|por favor|porfa|tambien|(?:me )?(?:recuerd|acuerd|avis|pon|anot|agend|tengo|voy)[a-z]*)\\b))`, 'g')
/** «El dentista termina a las 12, recuérdame llamar a Leo después», «media hora después». */
const LATER = new RegExp(`(?<![a-z0-9])${much}(?:despues|luego)(?=\\s*(?:$|[,.;!?)]))`, 'g')
export const SAYS_NOTICE = /\b(?:avis|recuerd|acuerd|recordator|notific|alarma|alerta|despiert|suen|sonar)/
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
    const found = sign.items.filter(item => spanOf(item).end !== null && item.date >= context.todayISO && (isOwn(item) || isNew && item.id !== `plan:${index}` && (!action.dateISO || action.dateISO === item.date || action.dateISO === addCivilDays(item.date, 1) || tellsItEnds(action.title, item) && !daysNamed(texts[0], [], context.todayISO).includes(action.dateISO))))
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

/** Los pedidos de un mensaje: «anota comprar leche» · «avísame cuando termine el dentista». */
const partsOf = text => text.split(/(?:\s*[,;.]\s*(?:y |e )?|\s+(?:y|e)\s+)(?:tambi[eé]n\s+)?(?=(?:an[oó]ta|ag[eé]nda|agr[eé]ga|gu[aá]rda|cr[eé]a|pon|m[uú]eve|p[aá]sa|c[aá]mbia|b[oó]rra|elim[ií]na|qu[ií]ta|canc[eé]la|m[aá]rca|av[ií]s|recu[eé]rd|acu[eé]rd)[a-z]*\b)/iu)
/** «Avísame cuando termine el dentista», y de eso nada más: lo que se pide es ese aviso. */
const isBare = (text, sign) => {
  const phrase = flat(text).slice(sign.at, sign.end), parts = partsOf(text), at = parts.findIndex(part => flat(part).includes(phrase))
  if (at < 0) return false
  const own = flat(SAYS_NOTICE.test(flat(parts[at])) ? parts[at] : parts.slice(at, at + 2).join(' ')).replace(phrase, ' ').split(/[,.;]+/).map(piece => piece.trim())
  return ONLY_NOTICE.test(own.filter(piece => !ITS_LENGTH.test(piece)).join(' ').replace(/\s+/g, ' ').trim())
}
// «No me avises cuando termine», «avísame todos los días cuando salga del trabajo»: no se arregla con preguntar una hora.
export const NOT_THIS = /\b(?:no|ya no|deja de|sin) (?:(?:me|nos|quiero que|hace falta que|necesito que) )*(?:avis|recuerd|acuerd|notific|alert)|\b(?:todos los|todas las|cada|siempre|diari[oa]|los (?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?))\b/
const tellsEnd = phrase => new RegExp(`\\b(?:${CLOSE}|sal(?:g[a-z]*|ir|iendo|ida))\\b`).test(phrase)
export const hasNotice = action => action?.reminderOffsetMinutes != null || !!action?.alert && action.alert !== 'none'
/** ¿Trae algo distinto de lo que ya estaba? La IA repite el día, la hora y el nombre. */
export const changes = (action, item) => !!action.dateISO && action.dateISO !== item.date || !!action.time && minutesOf(action.time) !== spanOf(item).start || !!action.title && flat(action.title).trim() !== flat(titleOf(item)).trim() && !namesEnd(action.title, item) || !!action.place
/**
 * «Avísame cuando termine el dentista», «cuando salga del trabajo recuérdame comprar pan», y de eso solo se sabe a qué hora empieza. La IA ponía el
 * aviso a la hora en que empieza, o se la inventaba. Devuelve de qué falta saber el término y cuáles acciones esperan esa hora; `null`, si ya se
 * sabe, si lo dijo, o si la IA eligió una hora posible para otra cosa.
 */
export function unknownEnd({ message, actions = [], history = [], items = [], context }) {
  if (typeof message !== 'string' || !context?.todayISO || !SAYS_NOTICE.test(flat(message)) || NOT_THIS.test(flat(message))) return null
  const plain = text => spelledTimes(String(text || '').normalize('NFC')), text = plain(message), idOf = action => action?.targetEventId || action?.targetTaskId
  const made = actions.flatMap((action, index) => /^create_event$/.test(action?.type || '') && isDate(action.dateISO) && action.time && action.title ? [{ id: `plan:${index}`, title: action.title, date: action.dateISO, time: action.time, endTime: null, isLong: action.durationMinutes > 0 }] : [])
  const live = items.filter(item => item?.id && titleOf(item) && isDate(item.date) && item.date >= context.todayISO && !item.cancelled && !item.done && !item.completed)
  const signs = signsIn(text, [...live, ...made]).filter(sign => sign.kind === 'ending' || sign.kind === 'within' || sign.kind === 'after' && tellsEnd(flat(text).slice(sign.at, sign.end)))
  // Sin decir de qué, lo único que se anota o se cambia en ese mensaje.
  const moved = live.filter(item => actions.some(action => /^edit_event$/.test(action?.type || '') && idOf(action) === item.id && (action.time || action.dateISO) && !(action.durationMinutes > 0)))
  // «Mañana a las 11 tengo dentista, avísame cuando termine», que ya estaba guardado.
  const value = flat(text), told = made.length || moved.length ? [] : live.filter(item => [...value.matchAll(/[a-z0-9]+/g)].some(match => named(value.slice(match.index), titleOf(item)) > 0) && actions.some(action => action?.dateISO === item.date)), only = [...made, ...moved, ...told]
  const bare = signs.length || only.length !== 1 ? [] : [...value.matchAll(BARE)].map(match => ({ at: match.index, end: match.index + match[0].length, items: only }))
  for (const sign of [...signs, ...bare]) {
    // Lo dijo en el mismo mensaje: «dura una hora», «a las 12».
    const phrase = value.slice(sign.at, sign.end), rest = `${text.slice(0, sign.at)} ${text.slice(sign.end)}`
    const near = sign.items.filter(item => !actions.some(action => action?.dateISO === item.date) || actions.some(action => action?.dateISO === item.date)).sort((one, two) => one.date.localeCompare(two.date) || (spanOf(one).start ?? 0) - (spanOf(two).start ?? 0))
    const dated = near.filter(item => actions.some(action => action?.dateISO === item.date)), item = (dated.length ? dated : near)[0]
    if (!item || spanOf(item).start === null || spanOf(item).end !== null || item.isLong) continue
    // La hora en que empieza, o a la que se mueve, no es la de su término.
    const isNew = String(item.id).startsWith('plan:'), begins = [spanOf(item).start, ...actions.filter(action => idOf(action) === item.id).map(action => minutesOf(action.time))], clocks = clockMentions(rest).filter(clock => !begins.some(minute => minute !== null && minute % 720 === clock))
    if (clocks.length || lengthsSaid(rest).length) continue
    if (history.filter(turn => turn?.role === 'user').slice(-3).some(turn => { const said = plain(turn.content), other = flat(said); return named(other.slice(Math.max(0, other.search(new RegExp(`\\b${(flat(titleOf(item)).match(/[a-z0-9]{4,}/) || ['\\n'])[0]}`)))), titleOf(item)) > 0 && (lengthsSaid(said).length > 0 || clockMentions(said).length > 1 || new RegExp(`\\bhasta\\b|\\b${CLOSE}`).test(other)) })) continue
    // «Anota comprar leche y avísame cuando termine el dentista»: la leche no espera nada.
    const parts = partsOf(text), at = parts.findIndex(part => flat(part).includes(phrase)), own1 = at < 0 ? text : SAYS_NOTICE.test(flat(parts[at])) ? parts[at] : parts.slice(at, at + 2).join(' '), heard = flat(own1).match(/[a-z0-9]{3,}/g) || [], isIn = title => { const words = (flat(String(title || '').normalize('NFC')).match(/[a-z0-9]{3,}/g) || []).filter(word => !SMALL.has(word)); return !words.length || words.some(word => heard.some(other => isLike(other, word))) }
    const { start } = spanOf(item), waits = action => {
      const time = minutesOf(action?.time)
      // «Muévelo a las 10 y avísame cuando termine»: lo que cambia queda.
      if (idOf(action) === item.id) return /^edit_/.test(action.type) && hasNotice(action) && !changes(action, item)
      if (!/^create_(?:event|reminder|task)$/.test(action?.type || '')) return false
      // El aviso del término sin hora sabida; lo demás, solo si la IA contó desde que empieza.
      return namesEnd(action.title, item) && !namesStart(action.title, item) || (flat(plain(action.sourceText)).includes(phrase) || actions.length === 1) && isIn(action.title) && (time === null || action.dateISO === item.date && time <= start)
    }
    const waiting = actions.flatMap((action, index) => `plan:${index}` !== item.id && waits(action) ? [index] : [])
    // «Agenda pilates mañana a las 5 y avísame cuando termine»: el aviso venía en la misma actividad, nueva o cambiada.
    const own = actions.findIndex((action, index) => hasNotice(action) && (isNew ? `plan:${index}` === item.id : idOf(action) === item.id && /^edit_/.test(action.type) && changes(action, item)))
    if (waiting.length || own >= 0 || !actions.length && isBare(text, sign)) return { title: titleOf(item), waiting, own, phrase: text.slice(sign.at, sign.end) }
  }
  return null
}

export const BLANK = { subtitle: null, dateText: '', dateISO: null, time: null, durationMinutes: 0, category: 'otro', reminderOffsetMinutes: null, linkedToPreviousEvent: false, confidence: 'high', targetEventId: null, targetTaskId: null, done: null, priority: null, memoryKey: null, memoryValue: null, memoryCategory: null }
export const clockText = minutes => `${String(Math.floor(minutes / 60) % 24).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
/** «Ponme un aviso», «avísame», «quiero que me avises»: pide el aviso, y no dice de qué más. */
const NOTICE_VERB = /\b(?:(?:pon(?:me|er|ga|le)?|deja(?:me|le)?|crea(?:me)?|quiero|necesito) )?(?:(?:un|una|el|la) )?(?:avis|recuerd|recuerd|acuerd|recordator|notif|alarma|alerta|despiert)/
const ONLY_NOTICE = /^(?:(?:y|e|ok|oye|hola|porfa|por favor|quiero|necesito|puedes|me|que|tambien|para|pa|un|una|el|la|con)[ ,]+)*(?:(?:pon|deja|crea|agenda|agrega|manda)[a-z]* (?:un |una |el |la )?)?(?:avis|recuerd|acuerd|recordator|notific|alarma|alerta|despiert|suen|sonar)[a-z]*(?:[ ,]+(?:para|pa|por favor|porfa|gracias))*[ .,!?]*$/
/** «Como a las 12, creo», «dura una hora», «de 11 a 12», «en media hora»: la hora y nada más. «Muévelo a las 10» es otra cosa. */
export const ONLY_END = /^(?:(?:\d{1,4}(?:[:.]\d{2})?|a|al|de|del|desde|hasta|en|dentro|el|la|las|lo|los|y|por|para|como|tipo|creo|supongo|quizas?|que|es|son|seria|sera|mas|menos|o|cerca|casi|ahi|aprox[a-z]*|unos|unas|un|una|uno|par|media|medio|cuartos?|tres|dos|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|quince|veinte|treinta|cuarenta|cincuenta|horas?|hrs?|hs|h|min|mins|minutos?|punto|am|pm|m|p|manana|tarde|noche|madrugada|mediodia|medianoche|dia|hoy|dur[a-z]*|demor[a-z]*|qued[a-z]*|falt[a-z]*|termin[a-z]*|acab[a-z]*|finaliz[a-z]*|cierr[a-z]*|sal(?:go|e|es|en|imos|dria)|m+h*|eh+|ah+|ok|ya|dale|bueno|si|se|me|va|ser|gracias|porfa|favor)[^a-z0-9]*)+$/
const EARLY = new RegExp(`^(.*?)[ ,.;]+(?:(?:y|pero|e) )?(?:(?:me )?(?:avis|recuerd|acuerd)[a-z]* )?(?:como )?${some}antes[ .!]*$`)
/** Donde empieza otro pedido, en lo que dijo. */
const OTHER_ASK = /(?:\s*[,;.]\s*(?:y |e )?|\s+(?:y|e)\s+)(?:tambien\s+)?(?=(?:an[oó]ta|ag[eé]nda|agr[eé]ga|gu[aá]rda|cr[eé]a|pon|m[uú]eve|p[aá]sa|c[aá]mbia|b[oó]rra|elim[ií]na|qu[ií]ta|canc[eé]la|m[aá]rca|desc[aá]rta)[a-z]*\b)/iu
/**
 * «A las 12», a «¿A qué hora termina «Dentista»?»: cuándo termina, y el aviso que esperaba esa hora. La IA traía solo uno de los dos, o movía la
 * actividad para las 12. Devuelve de qué se preguntaba (`item`) y, si contestó eso, el mensaje dicho entero y lo que hay que guardar. `null`: no
 * se preguntaba eso, o no era para un aviso.
 */
export function endAnswered({ message, asked, request, actions = [], items = [], context }) {
  if ([message, asked, request].some(text => typeof text !== 'string') || !context?.todayISO) return null
  const plain = text => spelledTimes(String(text || '').normalize('NFC')), question = flat(plain(asked.slice(Math.max(asked.lastIndexOf('¿'), 0)))), wanted = plain(request), value = flat(wanted)
  if (!new RegExp(`\\ba que hora\\b[^?]{0,30}\\b(?:${CLOSE}|sal[a-z]*|desocup[a-z]*)|\\bhasta que hora\\b|\\bcuant[oa]s? (?:tiempo |horas )?(?:se |te |va a |vas a )?(?:dur|demor)`).test(question) || !SAYS_NOTICE.test(value)) return null
  const live = items.filter(item => item?.id && item.title && isDate(item.date) && item.date >= context.todayISO && !item.cancelled && !item.done && !item.completed && spanOf(item).start !== null)
  const inQuestion = live.filter(item => [...question.matchAll(/[a-z0-9]+/g)].some(match => named(question.slice(match.index), titleOf(item)) > 0))
  const sign = signsIn(wanted, live).find(sign => sign.kind === 'ending' || sign.kind === 'within' || sign.kind === 'after' && tellsEnd(value.slice(sign.at, sign.end))), bare = sign ? null : [...value.matchAll(BARE)][0]
  if (!sign && !bare) return null
  // «A las 12, avísame 10 minutos antes»: cuánto antes lo dice ahora.
  const early = flat(plain(message)).match(EARLY), isEarlier = !!early && leadOf(...early.slice(2, 5)) > 0
  if (isEarlier) message = plain(message).slice(0, early[1].length)
  const [a, b, c] = bare ? bare[1] ? bare.slice(1, 4) : bare.slice(5, 8) : [], { kind, off, at: from, end: to } = isEarlier && (sign || bare) ? { kind: 'ending', off: leadOf(...early.slice(2, 5)), at: sign ? sign.at : bare.index, end: sign ? sign.end : bare.index + bare[0].length } : sign || { kind: bare[4] ? a ? 'ending' : 'within' : 'after', off: leadOf(a, b, c), at: bare.index, end: bare.index + bare[0].length }
  const candidates = sign ? sign.items.filter(item => !inQuestion.length || inQuestion.includes(item)) : inQuestion, days = daysNamed(wanted, [], context.todayISO), onDays = candidates.filter(item => days.includes(item.date))
  const [item] = (onDays.length ? onDays : candidates).sort((one, two) => one.date.localeCompare(two.date) || spanOf(one).start - spanOf(two).start)
  if (!item || spanOf(item).end !== null) return null
  const other = { item, message: null, actions: [] }
  if (message.length > 60) return other
  // La respuesta: una hora o cuánto dura, y nada más.
  const said = plain(message), names = new Set(flat(titleOf(item)).match(/[a-z0-9]+/g) || []), heard = flat(said).replace(/[a-z0-9]+/g, word => word.length > 3 && names.has(word) ? 'eh' : word), { start } = spanOf(item), lengths = lengthsSaid(said), clocks = [...new Set([...clockRanges(said).filter(range => range.from === start % 720).map(range => range.to % 720), ...clockMentions(asEnd(said))])].filter((clock, _, all) => all.length < 2 || clock !== start % 720)
  if (!ONLY_END.test(heard.trim()) || /\d.*\bo\b.*\d/.test(heard)) return other
  const isLeft = /(?:^|\s)(?:en|dentro de|quedan?|faltan?|mas)\b/.test(heard), now = minutesOf(context.currentTime24)
  const until = lengths.length === 1 && !clocks.length && isLeft ? item.date === context.todayISO && now !== null && now >= start ? now + lengths[0] : null : endAfter(start, clocks, lengths, heard)
  if (until === null || until <= start || until - start > 960) return other
  const at = kind === 'after' ? until + off : kind === 'within' ? until - 10 : until - off, on = { dateISO: addCivilDays(item.date, Math.floor(at / 1440)), time: clockText(at % 1440), durationMinutes: 0, reminderOffsetMinutes: null }
  // Qué recordarle: lo que trajo la IA, lo que dijo, o solo que termina.
  // Lo demás que pidió esa vez ya quedó.
  const name = titleOf(item), left = `${wanted.slice(0, from)} ${wanted.slice(to)}`.replace(/\s+/g, ' '), noticed = flat(left).search(NOTICE_VERB), rest = (noticed < 0 ? left : left.slice(noticed)).split(OTHER_ASK)[0].replace(/^[ ,.;]+|[ ,.;]+$/g, '')
  const heardIn = flat(rest).match(/[a-z0-9]{4,}/g) || [], others = actions.filter(action => /^create_(?:event|reminder|task)$/.test(action?.type || '') && action.title && !namesEnd(action.title, item) && (flat(action.title).match(/[a-z0-9]{4,}/g) || []).some(word => heardIn.some(other => other.slice(0, 4) === word.slice(0, 4))))
  const own = rest.match(/(?:recu[eé]rdame|acu[eé]rdame|av[ií]same)(?: de| que(?: tengo que)?| para)? ([\p{L}][^,.;!?]{2,60})$/iu)
  const isOnly = ONLY_NOTICE.test(flat(rest)), titles = isOnly ? [`Termina ${name[0].toLowerCase()}${name.slice(1)}`] : others.length ? others.map(action => action.title) : own ? [`${own[1][0].toUpperCase()}${own[1].slice(1)}`] : null
  if (!titles) return other
  const when = isEarlier ? `${off} minutos antes de que termine ${name}` : sign ? wanted.slice(from, to) : `cuando termine ${name}`, words = `${name} ${dayWords(item.date, context)} termina a las ${clockText(until % 1440)}`, asks = titles.map(title => isOnly ? `avísame ${when}` : `recuérdame ${title} ${when}`)
  return { item, message: `${words}, y ${asks.join(' y ')}`, actions: [{ ...BLANK, type: 'edit_event', title: name, targetEventId: item.id, durationMinutes: until - start, sourceText: words },
    ...titles.map((title, index) => ({ ...BLANK, ...(isOnly ? {} : { subtitle: others[index]?.subtitle ?? null, category: others[index]?.category || 'otro' }), type: 'create_reminder', title: title.slice(0, 120), ...on, sourceText: asks[index] }))] }
}

/**
 * Escribe el día y la hora que salen de otra cosa. `change`: para cada texto; `actions`: con el día que faltaba; `doubts`: algo no calza y se
 * muestra antes de guardarlo. `null`: no hay nada de eso, o lo que trajo la IA es otra cosa.
 */
export function fromOther({ message, actions = [], history = [], items = [], context }) {
  if (typeof message !== 'string' || !actions.length && !SAYS_NOTICE.test(flat(message)) || !context?.todayISO) return null
  const plain = text => spelledTimes(String(text || '').normalize('NFC'))
  const texts = [message, ...history.filter(item => item?.role === 'user').slice(-3).map(item => item.content), ...actions.map(action => action?.sourceText)].filter(text => typeof text === 'string').map(plain)
  if (!texts.some(text => HINT.test(flat(text)))) return null
  const idOf = action => action?.targetEventId || action?.targetTaskId, ownOf = action => items.find(item => item?.id && item.id === idOf(action)) || null
  const clock = minutes => `${String(Math.floor(minutes / 60) % 24).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
  // Lo que se mueve o se crea en el mismo mensaje también sirve de referencia, donde queda.
  const moved = item => { const other = actions.find(action => /^edit_/.test(action?.type || '') && idOf(action) === item.id && (action.dateISO || action.time || action.durationMinutes > 0)), was = spanOf(item), from = minutesOf(other?.time) ?? was.start, lasts = other?.durationMinutes > 0 ? other.durationMinutes : was.end === null ? 0 : was.end - was.start
    const told = !other && item.date >= context.todayISO ? endSaidOf(texts[0], item, context) : null
    return told ? { ...item, endTime: clock(told.until % 1440), isSaid: told.said, there: told.there } : !other ? item : { ...item, date: other.dateISO || item.date, ...(from === null ? {} : { time: clock(from), endTime: lasts > 0 ? clock(from + lasts) : null }) } }
  const made = actions.map((action, index) => /^create_/.test(action?.type || '') && isDate(action.dateISO) && action.title ? { id: `plan:${index}`, title: action.title, date: action.dateISO, time: action.time, endTime: action.time && action.durationMinutes ? clock(minutesOf(action.time) + action.durationMinutes) : null } : null).filter(Boolean)
  const anchors = [...items.filter(item => item?.id && titleOf(item) && isDate(item.date) && !item.cancelled).map(moved), ...made]
  const isSelf = (anchor, action, index) => namesStart(action.title, anchor) || anchor.id === idOf(action) || anchor.id === `plan:${index}` || /^create_/.test(action.type) && flat(titleOf(anchor)).trim() === flat(String(action.title || '')).trim()
  const written = new Map(), dates = new Map(), saidEnds = new Map()
  // «Agenda pilates por una hora y avísame cuando termine»: lo nuevo del mensaje, lo que cambia en él, o lo último que Focus dijo que guardó.
  const last = history.at(-1)?.role === 'assistant' ? flat(String(history.at(-1).content || '').normalize('NFC')) : '', timed = list => list.filter(item => spanOf(item).end !== null), changed = anchors.filter(item => actions.some(action => /^edit_event$/.test(action?.type || '') && idOf(action) === item.id))
  const told = anchors.filter(item => item.date >= context.todayISO && last.includes(`«${flat(titleOf(item).normalize('NFC'))}»`)).sort((left, right) => left.date.localeCompare(right.date))
  const [bare] = [timed(made), timed(changed), anchors.filter(item => item.isSaid), new Set(told.map(item => flat(titleOf(item)))).size === 1 ? timed(told).slice(0, 1) : []].find(list => list.length) || []
  const inMessage = bare && (made.includes(bare) || changed.includes(bare) || bare.isSaid), dated1 = bare?.isSaid ? anchors.filter(item => item.isSaid && flat(titleOf(item)) === flat(titleOf(bare))) : bare ? [bare] : []
  const signsOf = text => {
    const signs = signsIn(text, anchors), value = flat(text)
    if (bare && SAYS_NOTICE.test(flat(texts[0]))) for (const match of value.matchAll(BARE)) {
      // «Recuérdame las llaves cuando salga», después de un «Listo»: puede ser al salir de la casa.
      if (!inMessage && !new RegExp(CLOSE).test(match[0]) && !/^al (?:term|acab|final)/.test(match[0])) continue
      const [a, b, c] = match[1] ? match.slice(1, 4) : match.slice(5, 8), end = match.index + match[0].length
      if (!signs.some(other => match.index < other.end && end > other.at)) signs.push({ kind: match[4] ? a ? 'ending' : 'within' : 'after', off: leadOf(a, b, c), step: 0, at: match.index, end, items: dated1 })
    }
    if (inMessage) for (const match of value.matchAll(LATER)) {
      const end = match.index + match[0].length
      if (!signs.some(other => match.index < other.end && end > other.at)) signs.push({ kind: 'after', off: leadOf(...match.slice(1, 4)), step: 0, at: match.index, end, items: dated1 })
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
  // «El dentista dura una hora, avísame cuando termine», y la IA trae solo cuánto dura: el aviso se perdía sin decirlo.
  for (const sign of NOT_THIS.test(flat(texts[0])) || !SAYS_NOTICE.test(flat(texts[0])) ? [] : signsOf(texts[0])) {
    if (!(sign.kind === 'ending' || sign.kind === 'within' || sign.kind === 'after' && tellsEnd(flat(texts[0]).slice(sign.at, sign.end))) || !isBare(texts[0], sign)) continue
    const days = daysNamed(texts[0], [], context.todayISO), live = sign.items.filter(item => spanOf(item).end !== null && item.date >= context.todayISO).map(item => { const { end } = spanOf(item), at = sign.kind === 'after' ? end + sign.off : sign.kind === 'within' ? end - 10 : end - sign.off; return { item, dateISO: addCivilDays(item.date, Math.floor(at / 1440)), time: clock(at % 1440) } }).filter(({ dateISO, time }) => dateISO > context.todayISO || dateISO === context.todayISO && minutesOf(time) > (minutesOf(context.currentTime24) ?? 0))
    const [due] = [live.filter(({ item }) => days.includes(item.date)), live].find(list => list.length)?.sort((left, right) => left.dateISO.localeCompare(right.dateISO) || left.time.localeCompare(right.time)) || []
    if (!due || actions.some(action => /^create_/.test(action?.type || '') && action.dateISO === due.dateISO && action.time === due.time)) continue
    // Un «Aviso» a secas, a otra hora, es ese mismo.
    const name = titleOf(due.item), vague = actions.findIndex((action, index) => action?.type === 'create_reminder' && !ends.has(index) && (flat(String(action.title || '').normalize('NFC')).match(/[a-z0-9]{3,}/g) || []).every(word => SMALL.has(word) || /^(?:termin|acab|finaliz|fin$|avis|alarma|record|hora$)/.test(word))), at = vague < 0 ? actions.length : vague
    ends.add(at); actions[at] = { ...BLANK, ...(vague < 0 ? {} : { alert: actions[at].alert ?? null }), type: 'create_reminder', title: `Termina ${name[0].toLowerCase()}${name.slice(1)}`.slice(0, 120), dateISO: due.dateISO, time: due.time, sourceText: message.slice(0, 200) }
  }
  let doubts = false
  for (const text of new Set(texts)) for (const sign of signsOf(text)) {
    const phrase = flat(text).slice(sign.at, sign.end), part = `${text.slice(0, sign.at)} ${text.slice(sign.end)}`
    if (written.has(phrase)) continue
    // Algo nuevo sin hora no necesita que se le compruebe el día.
    const isAsked = action => /^(?:create|edit)_(?:event|reminder|task)$/.test(action?.type || '') && (!!action.time || /^edit/.test(action.type))
    const all1 = actions.flatMap((action, index) => !isAsked(action) ? [] : sign.items.filter(item => ends.has(index) ? item.id !== `plan:${index}` : !isSelf(item, action, index)).map(item => ({ action, index, item, ...fits(item, sign, action, ownOf(action), context) })).filter(({ day, hour }) => day || hour))
    // «Voy al súper a las 11, y avísame una hora antes de la cena»: ese «antes» es del aviso de la cena.
    if (actions.some((action, index) => (action?.reminderOffsetMinutes != null || action?.alert) && sign.items.some(item => isSelf(item, action, index)) && (flat(plain(action.sourceText)).includes(phrase) || !all1.some(({ action: other }) => flat(plain(other.sourceText)).includes(phrase))))) continue
    // De algo que se repite, el de ese mismo día; el día solo se completa si la hora no la dijo aparte.
    const options = all1.filter(option => option.date ? !all1.some(other => other.index === option.index && !other.date) && !clockMentions(part).length : true)
    const quoted = options.filter(({ action }) => flat(plain(action.sourceText)).includes(phrase)), list = quoted.length ? quoted : options
    const says = ({ action, index, day, hour, date, clock: until = null, lasts = null }) => {
      const near = typeof action.sourceText === 'string' && flat(plain(action.sourceText)).includes(phrase) ? flat(plain(action.sourceText)).replace(phrase, ' ') : part, time = until ?? minutesOf(action.time), start = ownOf(action) ? spanOf(ownOf(action)).start : null
      const on = date || (day ? action.dateISO : null), hours = clockMentions(near).filter(value => start === null || value !== start % 720 || value === time % 720)
      return [on && !daysNamed(near, [], context.todayISO).includes(on) ? dayWords(on, context) : '', hour && (until !== null || ends.has(index) || !hours.length) ? `${until !== null && /^hasta\b/.test(phrase) ? 'hasta' : 'a'} las ${Math.floor(time / 60)}:${String(time % 60).padStart(2, '0')}${time < 360 ? ' de la madrugada' : ''}` : '', lasts === null ? '' : `hasta las ${clock(lasts)}`].filter(Boolean).join(' ')
    }
    // «La natación y el yoga para después del dentista», una detrás de la otra: el día es el mismo, y las horas las puso la IA.
    const all = new Set(list.map(says)), days = new Set(list.map(option => says({ ...option, hour: false }))), isShared = all.size > 1 && days.size === 1 && list.every(({ day, date }) => day || date)
    if (all.size !== 1 && !isShared) continue
    const [words] = isShared ? days : all
    // «Avísame cuando termine la natación»: que termina la natación, el jueves a las 18:00. Sin decirlo, el nombre del aviso no salía en ninguna parte.
    const isIts = list.every(({ index }) => ends.has(index))
    // «Pasa el yoga al día del dentista»: para el martes 5.
    // «Salgo del trabajo a las 6, recuérdame comprar pan cuando salga»: a esa hora termina, y también queda.
    for (const { item, hour } of list) if (hour && item.isSaid) saidEnds.set(item.id, item)
    if (words) written.set(phrase, isIts ? `que ${list[0].action.title.replace(/^./, letter => letter.toLowerCase())} ${words}` : sign.kind === 'day' && !/^(?:el|ese|este|dia|mismo)\b/.test(phrase) ? `para ${words}` : words)
    // «La semana del dentista, el jueves»: qué día de esa semana ya lo dijo.
    const isTold = action => sign.kind === 'week' && new RegExp(`\\b${WEEKDAYS[new Date(`${action.dateISO}T12:00:00Z`).getUTCDay()]}\\b`).test(flat(part))
    for (const { index, date, isOff, action } of list) { if (date) dates.set(index, date); doubts ||= !!isOff && !isTold(action) }
  }
  for (const { there } of saidEnds.values()) if (there) written.set(there, 'dura')
  if (!written.size && !dates.size) return null
  const change = text => {
    if (typeof text !== 'string') return text
    let value = plain(text)
    for (const [phrase, words] of written) { const at = flat(value).indexOf(phrase); if (at >= 0) value = `${value.slice(0, at)}${words}${value.slice(at + phrase.length)}` }
    return value
  }
  const known = [...saidEnds.values()].map(item => ({ ...BLANK, type: 'edit_event', title: titleOf(item), targetEventId: item.id, durationMinutes: spanOf(item).end - spanOf(item).start, sourceText: item.there ? change(item.isSaid) : item.isSaid }))
  return { change, doubts, actions: [...known, ...actions].map((action, place) => ({ action, index: place - known.length })).map(({ action, index }) => ({ ...action, ...(dates.has(index) ? { dateISO: dates.get(index) } : {}), ...(typeof action?.sourceText === 'string' ? { sourceText: change(action.sourceText) } : {}) })) }
}
