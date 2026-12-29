// «… avísame dos horas antes de los vuelos y mueve el control del auto fuera del viaje»: lo primero se hacía, y de lo otro no se
// decía nada. Se le recuerda a la IA lo que faltó y, si tampoco así, se pregunta por eso con su nombre.
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ')
const SMALL = new Set(['con', 'del', 'los', 'las', 'una', 'uno', 'por', 'para', 'que', 'mis', 'sus'])
const MOVES = '(?:muev|mov|reagend|posterg|atras|adelant|corr[ea]|pas[ae])[a-z]*', DROPS = '(?:borr|elimin|cancel|quit|sac[ao])[a-z]*', CHANGES = 'cambi[a-z]*'
const ORDER = new RegExp(`\\b(${MOVES}|${DROPS}|${CHANGES}) (?:(?:me|tambien|porfa|porfavor|por favor|mejor|entonces|el|la|los|las|mi|mis|al|lo del?|eso del?|tarea|evento|recordatorio|del?) ){0,4}([a-z0-9]{3,}(?: [a-z0-9]+){0,7})`, 'g')
/** «No lo muevas», «deja la reunión como está»: ahí no se pide ningún cambio. */
const STAYS = /\b(?:no|ni|nunca|sin|como esta|igual|tal cual)\b/
const wordsOf = title => (norm(title).match(/[a-z0-9]{3,}/g) || []).filter((word, index) => !SMALL.has(word) && !(index === 0 && /(?:ar|er|ir)$/.test(word)))
const same = (one, other) => one === other || one.length > 5 && other.length > 5 && one.slice(0, 5) === other.slice(0, 5)

/** Lo que pidió mover, cambiar o quitar por su nombre y ninguna acción toca: `{ title, does }` o `null`. */
export function askedToo(message, { events = [], tasks = [] } = {}, result = {}) {
  const made = [...(result?.actions || []), ...(result?.proposed_actions || [])]
  if (!made.length || String(message).length > 2000) return null
  const items = [...events, ...tasks].filter(item => item?.id && !item.done && !item.completed && !item.cancelled).map(item => ({ id: item.id, title: String(item.title || item.label || ''), words: wordsOf(item.title || item.label) })).filter(item => item.words.length)
  const touched = new Set(made.flatMap(action => [action.id, action.event?.linkedEventId]).filter(Boolean))
  const done = [...items.filter(item => touched.has(item.id)).map(item => item.words), ...made.map(action => wordsOf(action.event?.title || action.task?.label || action.updates?.title || action.updates?.label || ''))]
  const told = norm([result.reply, result.follow_up_question].filter(Boolean).join(' '))
  for (const part of norm(message).split(/[.;!?¿¡\n]+|,(?!\d)| y (?=(?:tambien )?(?:muev|mov|reagend|posterg|atras|adelant|corr|pas|borr|elimin|cancel|quit|sac|cambi|avis|agend|anot|agreg|pon|recuerd|dej))/)) {
    if (STAYS.test(part)) continue
    for (const [, verb, rest] of part.matchAll(ORDER)) {
      const said = rest.match(/[a-z0-9]{3,}/g) || [], first = said[0]
      const named = items.filter(item => same(item.words[0], first) && item.words.filter(word => said.some(other => same(word, other))).length >= Math.min(2, item.words.length))
      const titles = new Set(named.map(item => norm(item.title)))
      if (titles.size !== 1 || done.some(words => words.some(word => same(word, first))) || told.includes(first) || norm(named[0].title).startsWith(verb.slice(0, 4))) continue
      return { title: named[0].title, does: new RegExp(`^${DROPS}$`).test(verb) ? 'drop' : new RegExp(`^${CHANGES}$`).test(verb) ? 'change' : 'move' }
    }
  }
  return null
}
/** Con lo demás ya hecho, la pregunta por lo que faltó. */
export function asksForIt(out, message, body) {
  const item = askedToo(message, body, out)
  if (!item) return out
  const title = `«${item.title.slice(0, 60)}»`, asks = item.does === 'drop' ? `¿Quito también ${title}?` : item.does === 'change' ? `¿Qué cambio de ${title}?` : `¿Para cuándo muevo ${title}?`
  return { ...out, follow_up_question: [out.follow_up_question, asks].filter(Boolean).join(' ') }
}
