// «Mueve el yoga a las 8 y cancela la cena con Pía»: a veces la IA cita la frase entera para las dos cosas, y la hora, el día o el aviso
// de una se leía en la otra. A cada una le queda su trozo: el que la nombra y no nombra la otra. Si no se ve claro dónde se parte, o si al
// trozo le falta algo que esa cosa sí trae, la cita queda como vino. No cambia lo que decidió la IA: solo de qué frase salió.
import { hasExplicitDeleteIntent, hasExplicitEditIntent } from './calendarIntent.js'
import { tellsDone } from './doneAsk.js'
import { userMentionedExplicitDuration } from './durations.js'
import { clockRanges, saysClock, saysStart } from './novaCaptureEvidence.js'
import { COUNTED, nameWords } from './novaPlanGuards.js'
import { beforeOffsets } from './novaTemporalEvidence.js'

/** Sin tildes ni mayúsculas, y del mismo largo: lo que se encuentra aquí está en el mismo lugar del mensaje. */
const flat = chars => chars.map(char => char.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().slice(0, 1) || ' ').join('')
const joint = '(?:[,;\\n](?!\\d)|\\.(?=\\s|$)|(?<![a-z])(?:y|e|pero|ademas|tambien|luego|despues(?!\\s+del?(?![a-z])))(?![a-z])(?!\\s+(?:media|cuarto|pico|\\d{1,2})(?![a-z\\d:])(?!\\s*(?:horas?|minutos?|mins?|dias?)(?![a-z]))))'
const separator = new RegExp(`(?:\\s*${joint}\\s*)+`, 'g')
const saysTime = (text, time) => saysClock(text, time) || saysStart(text, time)
const saysLength = text => userMentionedExplicitDuration(text) || clockRanges(text).length > 0
const isDate = value => /^\d{4}-\d{2}-\d{2}$/.test(value || ''), isClock = value => /^\d{1,2}:\d{2}$/.test(value || '')
/** ¿Esta palabra del mensaje es esa del nombre? «Compré» y «Comprar», «quími» y «Química», «Nico» y «Nicolás». */
const isWord = (said, word) => said === word || said === `${word}s` || word.length >= 5 && said.length >= 4 && (said.slice(0, 5) === word.slice(0, 5) || word.startsWith(said))

/** Dónde se nombra: el tramo más corto con todas sus palabras, y mejor si van en su orden. `last`: el último así, si se nombra más de una vez. */
function spotOf(own, tokens) {
  const hits = tokens.map(token => ({ ...token, name: own.find(word => isWord(token.word, word)) })).filter(token => token.name)
  if (!hits.length) return null
  const kinds = own.filter(word => hits.some(hit => hit.name === word)), count = new Map(), found = []
  for (let start = 0, end = 0; end < hits.length; end++) {
    count.set(hits[end].name, (count.get(hits[end].name) || 0) + 1)
    for (; count.size === kinds.length; start++) {
      const { name, from } = hits[start]
      found.push({ start: from, end: hits[end].to, points: (name === kinds[0] ? 1e6 : 0) - (hits[end].to - from) })
      if (count.get(name) === 1) count.delete(name); else count.set(name, count.get(name) - 1)
    }
  }
  const best = Math.max(...found.map(spot => spot.points)), same = found.filter(spot => spot.points === best)
  return { ...same[0], last: same.at(-1), isWhole: kinds.length === own.length }
}

/**
 * «A las 5, y tengo que pagar la luz el viernes»: contesta lo que Focus preguntó y pide otra cosa. Dónde se parte, `{ answer, more, isFirst }`,
 * o `null` si no se ve claro. `isOther(action)`: de eso no se venía hablando, y lo nombra aquí. Lo que contesta casi nunca se nombra.
 * `before`: lo que se dijo antes; lo que ya estaba ahí no tiene que decirse de nuevo. `saysDay`: también vale «el 31» solo; `saysHour`, «mejor 6»; `moves`, «córrelo una hora».
 */
export function answerApart(actions, message, { isOther, nameOf, namesDay, saysDay = namesDay, saysHour = () => false, moves = () => false, before = '', today = null }) {
  if (!Array.isArray(actions) || actions.length < 2 || actions.length > 30) return null
  const more = actions.filter(isOther), answer = actions.filter(action => !more.includes(action))
  if (!more.length || !answer.length) return null
  const chars = Array.from(String(message || '')), value = flat(chars), tokens = [...value.matchAll(/[a-z0-9]{3,}/g)].map(match => ({ word: match[0], from: match.index, to: match.index + match[0].length }))
  const spots = more.map(action => spotOf(nameWords(nameOf(action)), tokens))
  if (spots.some(spot => !spot)) return null
  const start = Math.min(...spots.map(spot => spot.start)), end = Math.max(...spots.map(spot => Math.max(spot.end, spot.last.end))), text = (from, to) => chars.slice(from, to).join('').trim(), whole = text(0, chars.length)
  /** Lo que trae cada una y el mensaje dice tiene que quedar de su lado. */
  const keeps = (list, part) => list.every(action => (!isClock(action.time) || !saysTime(whole, action.time) || saysTime(part, action.time) || moves(part) || list === answer && (saysTime(before, action.time) || saysHour(part, action.time)))
    && (!(action.reminderOffsetMinutes > 0) || !beforeOffsets(whole).includes(action.reminderOffsetMinutes) || beforeOffsets(part).includes(action.reminderOffsetMinutes) || list === answer && beforeOffsets(before).includes(action.reminderOffsetMinutes))
    && (!isDate(action.dateISO) || !namesDay(whole, action.dateISO) || namesDay(part, action.dateISO) || saysDay(part, action.dateISO, action) || action.dateISO === today || list === answer && namesDay(before, action.dateISO)))
  /** Y ayuda a elegir de dónde salió su cita, y dónde se dice cuánto dura. */
  const points = (list, part) => list.reduce((sum, action) => {
    const quote = flat(Array.from(String(action.sourceText || '').trim())), at = quote.length > 2 && quote.length < value.trim().length && value.includes(quote)
    return sum + (at ? flat(Array.from(part)).includes(quote) ? 2 : -2 : 0) + (action.durationMinutes > 0 && saysLength(whole) ? saysLength(part) ? 1 : -1 : 0)
  }, 0)
  const cuts = [...value.matchAll(separator)].slice(0, 40).map(match => [match.index, match.index + match[0].length]).filter(([from, to]) => from > 0 && to < chars.length)
    .flatMap(([from, to]) => to <= start ? [{ isFirst: true, answer: text(0, from), more: text(to, chars.length), near: start - to }] : from >= end ? [{ isFirst: false, answer: text(to, chars.length), more: text(0, from), near: from - end }] : [])
    .filter(cut => cut.answer && cut.more && keeps(answer, cut.answer) && keeps(more, cut.more))
    .map(cut => ({ ...cut, points: points(answer, cut.answer) + points(more, cut.more) })).sort((a, b) => b.points - a.points || b.isFirst - a.isFirst || a.near - b.near)
  return cuts.length ? { isFirst: cuts[0].isFirst, answer: { message: cuts[0].answer, actions: answer }, more: { message: cuts[0].more, actions: more } } : null
}

/** `nameOf(action)`: cómo se llama lo que toca; `dateOf(action)`, el día que ya tenía; `namesDay(text, date)`: si el texto dice ese día; `moves(text)`: si corre algo («una hora más»); `today`, el día que vale sin decirlo; `others`: nombres de lo que está en la agenda y el plan no toca. */
export function ownParts(actions, message, { nameOf, dateOf = () => null, namesDay, moves = () => false, today = null, others = [] }) {
  if (!Array.isArray(actions) || !actions.length || actions.length > 30) return actions
  const chars = Array.from(String(message || '')), value = flat(chars), masked = value.replace(COUNTED, span => ' '.repeat(span.length))
  const tokens = [...masked.matchAll(/[a-z0-9]{3,}/g)].map(match => ({ word: match[0], from: match.index, to: match.index + match[0].length }))
  const items = new Map(), keyOf = action => action?.targetEventId || action?.targetTaskId || flat(Array.from(String(nameOf(action) || ''))).trim()
  for (const action of actions) {
    const key = keyOf(action)
    if (key && !items.has(key)) items.set(key, { key, words: nameWords(nameOf(action)) })
  }
  // «La reunión con Ana queda igual y mueve el yoga a las 8»: la reunión no cambia, y también separa.
  const touched = new Set([...items.values()].map(item => item.words.join(' ')))
  for (const [index, title] of others.entries()) {
    const words = nameWords(title), key = words.join(' ')
    if (words.length && !touched.has(key) && words.every(word => tokens.some(token => isWord(token.word, word)))) { touched.add(key); items.set(`otra:${index}`, { key: `otra:${index}`, words, isOther: true }) }
  }
  if (items.size < 2 || items.size > 40) return actions
  // «Estudiar» está en «Estudiar química» y en «Estudiar biología»: no dice cuál.
  const all = [...items.values()]
  for (const item of all) item.own = item.words.filter(word => !all.some(other => other !== item && other.words.some(theirs => isWord(word, theirs) || isWord(theirs, word))))
  const named = all.map(item => ({ item, ...spotOf(item.own, tokens) })).filter(spot => spot.last && (!spot.item.isOther || spot.isWhole))
  // «Yoga a las 8, la cena a las 9, y el yoga del jueves…»: nombrada a los dos lados de otra, no se sabe cuál trozo es el suyo.
  const spots = named.filter(spot => spot.last.start === spot.start || !named.some(other => other !== spot && other.start >= Math.min(spot.end, spot.last.end) && other.end <= Math.max(spot.start, spot.last.start)))
  const text = (from, to) => chars.slice(from, to).join('')
  const parts = new Map()
  /** Lo que dice ese trozo de lo que trae la acción: a favor lo que está, en contra lo que quedó en el otro. */
  const score = (action, from, to, whole) => {
    const own = text(from, to)
    return (isClock(action.time) && saysTime(whole, action.time) ? saysTime(own, action.time) ? 2 : -2 : 0)
      + (action.reminderOffsetMinutes > 0 && beforeOffsets(whole).includes(action.reminderOffsetMinutes) ? beforeOffsets(own).includes(action.reminderOffsetMinutes) ? 2 : -2 : 0)
      + (isDate(action.dateISO) && namesDay(own, action.dateISO) ? 1 : 0)
  }
  /** «…y el ensayo del coro, pero la tarea de mandar el correo déjala pendiente»: vuelve a hablar de otra, aunque no la diga entera. */
  const until = (spot, to) => {
    const again = all.filter(other => other !== spot.item && other.own.length > 1).flatMap(other => {
      const hits = tokens.filter(token => token.from >= spot.end && token.to <= to).map(token => ({ token, word: other.own.find(word => isWord(token.word, word)) })).filter(({ word }) => word)
      return new Set(hits.map(({ word }) => word)).size > 1 ? [hits[0].token.from] : []
    })
    if (!again.length) return to
    const cut = [...value.slice(spot.end, Math.min(...again)).matchAll(separator)].at(-1)
    return cut ? spot.end + cut.index : to
  }
  /** Los trozos de ese tramo del mensaje, uno por cosa, o `null` si no se ve dónde se parte. */
  const split = (from, to) => {
    const id = `${from}:${to}`
    if (parts.has(id)) return parts.get(id)
    const inside = spots.filter(spot => spot.start >= from && spot.end <= to).sort((a, b) => a.start - b.start)
    let found = inside.length > 1 && inside.every((spot, i) => !i || spot.start >= inside[i - 1].end) ? new Map() : null
    const whole = text(from, to)
    for (let i = 0, left = from; found && i < inside.length; i++) {
      const spot = inside[i], next = inside[i + 1]
      if (!next) { found.set(spot.item.key, [left, until(spot, to)]); break }
      const cuts = [...value.slice(spot.end, next.start).matchAll(separator)].map(match => [spot.end + match.index, spot.end + match.index + match[0].length])
      if (!cuts.length) { found = null; break }
      const theirs = key => actions.filter(action => keyOf(action) === key), limit = inside[i + 2]?.start ?? to
      const best = cuts.map(cut => ({ cut, points: theirs(spot.item.key).reduce((sum, action) => sum + score(action, left, cut[0], whole), 0) + theirs(next.item.key).reduce((sum, action) => sum + score(action, cut[1], limit, whole), 0) }))
        .reduce((top, one) => one.points >= top.points ? one : top)
      found.set(spot.item.key, [left, best.cut[0]]); left = best.cut[1]
    }
    parts.set(id, found)
    return found
  }
  return actions.map(action => {
    const quote = flat(Array.from(String(action?.sourceText || '').trim())), from = quote ? value.indexOf(quote) : -1
    if (from < 0) return action
    const own = split(from, from + quote.length)?.get(keyOf(action))
    if (!own) return action
    const whole = text(from, from + quote.length), part = text(...own).trim(), offset = action.reminderOffsetMinutes
    // Lo que trae tiene que estar en su trozo, si el mensaje lo dice. El día puede venir de antes: «mañana médico a las 9 y almuerzo a la 1».
    // «Corre el yoga una hora» lo deja a las 20:00, y las 8 las dijo de otra cosa.
    if (isClock(action.time) && !moves(part) && saysTime(whole, action.time) && !saysTime(part, action.time)) return action
    if (offset > 0 && beforeOffsets(whole).includes(offset) && !beforeOffsets(part).includes(offset)) return action
    if (isDate(action.dateISO) && ![today, dateOf(action)].includes(action.dateISO) && namesDay(whole, action.dateISO) && !namesDay(part, action.dateISO) && !namesDay(text(from, own[0]), action.dateISO)) return action
    if (/^delete_/.test(action.type) && hasExplicitDeleteIntent(whole) && !hasExplicitDeleteIntent(part)) return action
    if (/^complete_/.test(action.type) && tellsDone(whole) && !tellsDone(part)) return action
    if (/^edit_/.test(action.type) && hasExplicitEditIntent(whole) && !hasExplicitEditIntent(part) && !action.time && !action.dateISO && offset == null) return action
    return { ...action, sourceText: part }
  })
}
