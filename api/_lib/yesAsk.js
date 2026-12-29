// «Mañana sales temprano. ¿Te pongo una alarma a las 6:30?», y la persona contesta «Sí, hazlo». Desde ahí es lo mismo que si lo
// hubiera pedido ella: «Pon mañana una alarma a las 6:30». Sin esto no se guardaba nada: «No me quedó claro qué quieres que anote».
import { acceptedAdvice, bareYes } from './novaAdvice.js'
import { lapsedOffer } from './nowAsk.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()

/** Cómo lo pediría la persona, cómo lo ofrece Focus («¿Te lo paso…?», «¿Quieres que lo pase…?») y con «¿Quieres pasarlo…?». */
const ASKS = [
  ['pon', 'pong[oa]|ponemos|pongamos', 'poner'], ['agrega', 'agreg(?:o|ue|amos|uemos)', 'agregar'], ['añade', 'anad(?:o|a|imos|amos)', 'anadir'],
  ['suma', 'sum(?:o|e|amos|emos)', 'sumar'], ['pasa', 'pas(?:o|e|amos|emos)(?= (?:a|al|para)\\b)', 'pasar'], ['aparta', 'apart(?:o|e|amos|emos)', 'apartar'],
  ['separa', 'separ(?:o|e|amos|emos)', 'separar'], ['bloquea', 'bloque(?:o|e|amos|emos)', 'bloquear'], ['reserva', 'reserv(?:o|e|amos|emos)', 'reservar'],
  ['aparta', '(?:arm(?:o|e|amos|emos)|hag[oa]|hacemos|hagamos)(?= (?:un|una) (?:espacio|hueco|rato|bloque|hora)\\b)', '(?:armar|hacer)(?=(?:te)? (?:un|una) (?:espacio|hueco|rato|bloque|hora)\\b)'],
  ['despiértame', 'despiert[oe]', 'despertar'], ['recuérdame', 'recuerd[oe]', 'recordar'], ['avísame', 'avis[oe]', 'avisar'],
  ['corre', 'corr(?:o|a|emos|amos)', 'correr'], ['mueve', 'muev[oa]|mov(?:emos|amos)', 'mover'], ['deja', 'dej(?:o|e|amos|emos)(?! (?:aqui |ya )?(?:escrit|redactad|armad|preparad|hech|list[oa]s? un))', 'dejar'],
  ['cambia', 'cambi(?:o|e|amos|emos)', 'cambiar'], ['adelanta', 'adelant(?:o|e|amos|emos)', 'adelantar'], ['atrasa', 'atras(?:o|e|amos|emos)', 'atrasar'],
  ['posterga', 'posterg(?:o|ue|amos|uemos)', 'postergar'], ['alarga', 'alarg(?:o|ue|amos|uemos)', 'alargar'], ['acorta', 'acort(?:o|e|amos|emos)', 'acortar'],
  ['reagenda', 'reagend(?:o|e|amos|emos)', 'reagendar'], ['agenda', 'agend(?:o|e|amos|emos)', 'agendar'], ['programa', 'program(?:o|e|amos|emos)', 'programar'],
  ['anota', 'anot(?:o|e|amos|emos)', 'anotar'], ['apunta', 'apunt(?:o|e|amos|emos)', 'apuntar'], ['crea', 'cre(?:o|e|amos|emos)', 'crear'], ['guarda', 'guard(?:o|e|amos|emos)', 'guardar'],
  ['marca', 'mar(?:co|que|camos|quemos)', 'marcar'], ['quita', 'quit(?:o|e|amos|emos)', 'quitar'], ['repite', 'repit[oa]|repetimos|repitamos', 'repetir'],
  ['empieza', '(?:empiez[oe]|empiece|empezamos|empecemos|part(?:o|a|imos|amos)|inici(?:o|e|amos|emos))(?=.*\\bsesion\\b)', '(?:empezar|partir|iniciar)(?=.*\\bsesion\\b)'],
].map(([ask, says, inf]) => [ask, new RegExp(`^¿\\s*(?:(?:y|entonces|mejor) )?(?:(?:quieres|prefieres|te gustaria|te interesa|te sirve|te parece) (?:que|si) )?(?:te |nos )?(?:(l[oa]s?) )?(?:${says})\\b`),
  new RegExp(`^¿\\s*(?:quieres|prefieres|te gustaria) (?:${inf})(?:te|me)?(l[oa]s?)?\\b`)])

const HOUR = /\b(?:(?:de|desde|entre)(?: las?)? \d{1,2}(?::\d{2})? (?:a|y|hasta)(?: las?)? \d{1,2}(?::\d{2})?|a las? \d{1,2}(?::\d{2})?)(?: de la (?:mañana|tarde|noche))?/gi
const DAY = /\b(?:pasado mañana|hoy|esta (?:tarde|noche)|(?<!la |esta )mañana|el (?:pr[oó]ximo )?(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)(?: \d{1,2}(?: de \p{L}+)?)?|el \d{1,2} de \p{L}+)(?!\p{L})/giu
const SMALL = new Set(['con', 'del', 'los', 'las', 'una', 'por', 'para', 'que', 'mis', 'sus'])
const only = (text, words) => { const found = [...new Set((text.match(words) || []).map(norm))]; return found.length === 1 ? text.match(words)[0] : '' }

/** Lo que nombra ese texto, aunque lo conjugue: «entregas la maqueta» es «Entregar la maqueta». */
function named(text, { events = [], tasks = [] }, today) {
  const said = norm(text), items = [...tasks.filter(task => task && !task.done).map(task => ({ id: task.id, title: task.label })),
    ...events.filter(event => event && !event.cancelled && event.date >= today).sort((a, b) => a.date < b.date ? -1 : 1).map(event => ({ id: event.id, title: event.title }))]
  const saysIt = title => skipsVerb => {
    const words = (norm(title).match(/[a-z0-9]{3,}/g) || []).filter((word, index) => !SMALL.has(word) && !(skipsVerb && !index && /(?:ar|er|ir)$/.test(word)))
    return words.length > 0 && words.every(word => new RegExp(`\\b${word.length > 4 ? word.slice(0, Math.max(3, word.length - 2)) : word}`).test(said))
  }
  // «Ya casi vence el informe»: es «Terminar el informe», si no hay otra cosa con ese nombre.
  const strict = items.filter(({ title }) => saysIt(title)(false)), found = strict.length ? strict : items.filter(({ title }) => saysIt(title)(true))
  return new Set(found.map(item => norm(item.title))).size === 1 ? found[0] : null
}

/** «¿Te separo un rato mañana?»: aceptó sin que nadie dijera la hora. Preguntársela sería devolverle el trabajo. */
export const yesNote = accepts => accepts?.vague ? ` Está aceptando el rato que TÚ le ofreciste sin decir la hora («${accepts.offer}»). No se la preguntes: elige una hora libre de ese día mirando su agenda (de día, sin chocar con nada) y manda el bloque con mode=proposal; ella lo ve antes de guardarlo. Es para lo que decías ahí, no para otro pendiente. El título dice qué hace en ese rato: si la actividad es otro día, prepararla o avanzarla, no su nombre.` : ''

/** El pedido que acepta con un «sí», o null: `message` como lo habría escrito, `id` de lo que cambia y `evidence`, lo que decía la oferta.
 *  Lo revisa el contrato como lo que contesta a un aviso (`answeredAlert`). */
export function acceptedAsk(message, history = [], { events = [], tasks = [] } = {}, dateContext = {}) {
  const last = history.at?.(-1), text = String(last?.content || '').normalize('NFC').replace(/\s+/g, ' ').trim(), asked = (text.match(/¿[^¿?]*\?/g) || []).at(-1)
  if (last?.role !== 'assistant' || !asked || !text.endsWith(asked) || !bareYes(message)) return null
  const plain = norm(asked)
  // «¿Hoy o mañana?» no se contesta con un sí, y lo que ya pasó se pregunta de nuevo. «¿Te lo agendo?», tras una recomendación,
  // tiene sus propias reglas (`acceptedAdvice`).
  if (plain.length !== asked.length || / o /.test(plain) || lapsedOffer(message, history, dateContext) || /\bagend/.test(plain) && acceptedAdvice(message, history)) return null
  for (const [ask, says, wants] of ASKS) {
    const found = plain.match(says) || plain.match(wants)
    if (!found) continue
    const before = text.slice(0, -asked.length).trim(), it = found[1]
    // «Mañana tengo que salir a las 7» → «¿Te pongo una alarma a las 6:15?»: el día lo dijo ella.
    const own = history.at(-2)?.role === 'user' ? String(history.at(-2).content || '').normalize('NFC') : '', item = named(text, { events, tasks }, dateContext.todayISO || '') || named(own, { events, tasks }, dateContext.todayISO || '')
    let rest = asked.slice(found[0].length, -1).trim()
    // «Una sesión de 25 minutos» es de foco: empieza ahora.
    if (ask === 'empieza') rest = rest.replace(/\bsesi[oó]n\b(?! (?:de (?!\d)|para))/i, 'sesión de foco')
    const isAlert = ask === 'avísame' && /\bantes$/.test(norm(rest)), about = it || isAlert ? item : null
    if (isAlert && item) rest += ` de «${item.title}»`
    // «¿Quito solo la de hoy?»: cuál es, con su nombre.
    if (!it && item && /^(?:solo )?(?:la|el) del? /.test(norm(rest))) rest += `: «${item.title}»`
    // El día o la hora que dijo antes de preguntar: «Mañana sales temprano», «Hay un hueco hoy a las 16:30».
    const hour = rest.match(HOUR) ? '' : it && !rest.match(DAY) ? only(before, HOUR) : '', day = !about && (hour || rest.match(HOUR)) && !rest.match(DAY) ? only(before, DAY) || only(own, DAY) : ''
    const words = [ask, it ? about ? `«${about.title}»` : 'eso' : '', day.toLowerCase(), rest, about ? '' : hour].filter(Boolean).join(' ')
    return { message: `${String(message).trim().replace(/[\s.!¡]+$/, '')}. ${words.charAt(0).toUpperCase()}${words.slice(1)}.`, id: about?.id || null, creates: true, offer: text.slice(-300), evidence: own ? `${own}\n${text}` : text,
      // «¿Te bloqueo una hora mañana en la tarde?»: la hora la elige Focus y ella la ve antes de guardar.
      vague: !about && ['aparta', 'separa', 'bloquea', 'reserva'].includes(ask) && !words.match(HOUR) }
  }
  return null
}
