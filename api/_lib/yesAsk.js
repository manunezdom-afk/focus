// «Mañana sales temprano. ¿Te pongo una alarma a las 6:30?», y la persona contesta «Sí, hazlo». Desde ahí es lo mismo que si lo
// hubiera pedido ella: «Pon mañana una alarma a las 6:30». Sin esto no se guardaba nada: «No me quedó claro qué quieres que anote».
import { acceptedAdvice, bareYes } from './novaAdvice.js'
import { clockMentions, clockRanges } from './novaCaptureEvidence.js'
import { lapsedOffer } from './nowAsk.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()

/** Cómo lo pediría la persona, cómo lo ofrece Focus («¿Te lo paso…?», «¿Quieres que lo pase…?») y con «¿Quieres pasarlo…?». */
const ASKS = [
  ['pon', 'pong[oa]|ponemos|pongamos', 'poner'], ['agrega', 'agreg(?:o|ue|amos|uemos)', 'agregar'], ['añade', 'anad(?:o|a|imos|amos)', 'anadir'],
  ['suma', 'sum(?:o|e|amos|emos)', 'sumar'], ['pasa', 'pas(?:o|e|amos|emos)(?= (?:«[^»]{1,80}» )?(?:a|al|para)\\b)', 'pasar'], ['aparta', 'apart(?:o|e|amos|emos)', 'apartar'],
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
// «Sí, y avísame una hora antes», «sí, con Leo», «dale, pero a las 8», «mejor el jueves»: acepta y completa. Solo con palabras que dicen
// cuándo, cuánto, con qué aviso, con quién o dónde: «sí, pero no sé a qué hora» o «ya, después lo veo» no aceptan nada.
const OPENS = /^(?:(?:si+|sip|sipo|ya|dale|ok|okay|vale|claro|obvio|bueno|perfecto|genial|buena|de una|hazlo|(?:agend[ae]|anot[ae]|pon|pas[ae]|muev[ae]|dej[ae]|cambi[ae]|guard[ae]|cre[ae]|corr[ae]|quit[ae]|borr[ae]|elimin[ae]|sac[ae]|cancel[ae]|marc[ae]|complet[ae])(?:me)?l[oa])(?=[\s,.;:!]|$)[\s,.;:!]*(?:(?:po|porfa|porfis|por favor|gracias|entonces)(?=[\s,.;:!]|$)[\s,.;:!]*)*)+/
const REPLACES = /^(?:no[\s,.;]+)?(?:(?:y|o|pero) )?mejor /
const TELLS = /^(?:y|o|pero|mejor|aunque|que|sea|sean|dure|duren|por|durante|para|pa|de|del|desde|hasta|a|al|las?|el|los|una?|unos|unas|medi[oa]|cuarto|horas?|hrs?|minutos?|mins?|dias?|semanas?|antes|tambien|otr[oa]|avis[ae](?:me|s)?|recuerd[ae]me|aviso|alarma|pon(?:l[eo]|me)?|hoy|manana|pasado|lunes|martes|miercoles|jueves|viernes|sabados?|domingos?|tod[oa]s|cada|tarde|noche|temprano|solo|nomas|porfa|favor|porfis|gracias|entonces|como|tipo|eso|ya|am|pm|mas|menos|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|quince|veinte|treinta|cuarenta|\d{1,2}(?::\d{2})?)$/
const WHO = /\b(?:con|en|donde) (?!un rato|otr[oa]|general|serio|realidad|verdad|caso|cuanto|todo caso|dos |tres |un[ao]? |la (?:manana|tarde|noche)|(?:mis?|las?|el) (?:tareas?|agenda|calendario|listas?|pendientes)\b)(?:(?!(?:y|o|a|pero|mejor|hoy|manana|avisame|recuerdame|por|para|que|no|si|ya|despues|luego|[a-z]{3,}(?<!^bar|mar|lugar|hogar|taller)(?:ar|er|ir))\b)[a-zñ]+ ?){1,5}(?:y (?!avis|recuerd|pon|el |la |las |a |en |con |hoy|manana|despues|luego|que|tambien|otr)[a-zñ]+ ?)?/g
const LEAD = /\b(?:unos |unas )?(?:\d{1,3}|un[ao]?|medi[ao]|dos|tres|cinco|diez|quince|veinte|treinta) (?:horas?|minutos?|mins?|dias?|rato|ratito)(?: y media)? antes\b/g
const LENGTH = /\b(?:(?:\d{1,3}|una?|dos|tres|cuatro|cinco|quince|veinte|treinta|cuarenta) (?:horas?|minutos?|mins?)(?: y media)?|media hora|(?:un )?rat(?:o|ito))\b/g
const DAYS = /\b(?:pasado manana|hoy|manana|(?:(?:al?|para|el|este) )*(?:proximo )?(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)(?: \d{1,2}(?: de [a-z]+)?)?|(?:el|al) \d{1,2} de [a-z]+|(?:el|al) \d{1,2}(?!:| ?(?:hrs?|horas?|minutos?|mins?|am|pm)\b))\b/g
const CLOCK = /\b(?:(?:a|para|de|desde|hasta|tipo|como a|entre|y|a eso de) )*(?:las? )?(?:\d{1,2}(?::\d{2})?|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce) (?:y|a|hasta) (?:las? )?(?:media|cuarto|\d{1,2}(?::\d{2})?)\b|\blas? (?:\d{1,2}(?::\d{2})?|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)\b|\b\d{1,2}(?::\d{2}| ?(?:hrs?|am|pm)\b)/g
/** «Sí», «dale, pásalo», «ya, quítalo»: nada más. */
export const agrees = message => { const said = norm(message).trim(); return bareYes(message) || said.length <= 60 && /l[oa][\s.!]*$/.test(said) && said.match(OPENS)?.[0].length === said.length }
/** «Bórralo» no acepta «¿lo muevo?», y «déjalo», a «¿lo quito?», es que no: cada verbo, con lo suyo. «Déjalo a las 8» sí es ponerlo. */
const REMOVES = /\b(?:quit|borr|elimin|sac|saqu|cancel|descart|suspend|olvid)[a-z]*\b/, MARKS = /\b(?:marc|marqu|complet)[a-z]*\b/, ALERTS = /\b(?:avis|recuerd|recordar|despiert)[a-z]*\b/
export const fitsOffer = (message, offer) => {
  const [, verb, more] = norm(message).match(/\b(agend|anot|pon|pas|muev|dej|cambi|guard|cre|corr|quit|borr|elimin|sac|cancel|program|marc|complet)[ae]?(?:me)?l[oa]s?\b( (?:para|al?|el|en|hasta|desde|con|sin|de)\b)?/) || [], text = norm(offer)
  if (!verb) return true
  if (verb === 'dej' && !more) return /\bdej[a-z]*\b/.test(text)
  if (/^(?:marc|complet)$/.test(verb)) return MARKS.test(text)
  if (/^(?:quit|borr|elimin|sac|cancel)$/.test(verb)) return REMOVES.test(text)
  return !REMOVES.test(text) && !MARKS.test(text) && !(/^(?:muev|pas|cambi|corr)$/.test(verb) && ALERTS.test(text))
}
/** Lo que agrega o cambia ese «sí», o null: `{ yes, detail, isMore, hour, day, length, lead }`, con lo que reemplaza de la oferta. */
export function yesWith(message) {
  const text = String(message || '').normalize('NFC').replace(/\s+/g, ' ').trim(), plain = norm(text)
  if (!plain || plain.length !== text.length || text.length > 90 || /[?¿]/.test(text)) return null
  const swaps = plain.match(REPLACES), opens = swaps ? null : plain.match(OPENS), start = (swaps || opens)?.[0].length
  if (!start || start >= plain.length) return null
  const lead = plain.slice(start).match(/^(?:(?:pero|mejor|aunque|o mejor|y mejor|y|e) )+/)?.[0] || '', from = start + (/\by /.test(lead) && !/mejor/.test(lead) ? 0 : lead.length), detail = text.slice(from).replace(/[\s.!]+$/, ''), said = norm(detail)
  const words = said.replace(WHO, ' ').match(/[a-z0-9ñ:]+/g) || []
  if (!detail || !words.every(word => TELLS.test(word))) return null
  const isMore = /\b(?:tambien|otr[oa])\b/.test(said), rest = said.replace(LEAD, ' ').replace(/\ba la hora\b/g, ' ').replace(/\b(?:de|en|por) la (?:manana|tarde|noche)\b/g, half => half.replace('manana', 'tarde')), hours = rest.replace(/\bhasta (?:las? )?\d{1,2}(?::\d{2})?(?: y (?:media|cuarto))?/g, ' ')
  // Un número suelto, «más tarde», «el otro jueves» o «mejor una hora antes» no dicen cómo queda: eso lo entiende la IA con la conversación.
  if (/\d|\b(?:dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|quince|veinte|treinta|cuarenta)\b/.test(rest.replace(DAYS, ' ').replace(CLOCK, ' ').replace(LENGTH, ' '))
    || /\b(?:mas|menos|temprano)\b|\b(?:en|por|de|a) la (?:tarde|noche)\b/.test(rest) && !clockMentions(rest).length || /\botr[oa] (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|dia|semana)\b/.test(said) || isMore && !/\d|\bantes\b|\ba la hora\b/.test(said) && !said.match(DAYS)) return null
  if (swaps && !LEAD.test(said) && !clockMentions(rest).length && !clockRanges(rest).length && !rest.match(DAYS) && !rest.match(LENGTH)) return null
  LEAD.lastIndex = 0
  return { yes: swaps ? '' : text.slice(0, start).replace(/[\s,.;:!]+$/, ''), detail, isMore, hour: !isMore && (clockMentions(hours).length > 0 || clockRanges(rest).length > 0), day: !isMore && !!rest.match(DAYS), length: isMore ? null : rest.match(LENGTH)?.[0] || null, lead: isMore ? null : said.match(LEAD)?.[0] || null }
}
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
  const plainYes = agrees(message), more = plainYes ? null : yesWith(message)
  if (last?.role !== 'assistant' || !asked || !text.endsWith(asked) || !plainYes && !more || !fitsOffer(message, text.match(/Me faltó esto: «([^»]+)»\. ¿Lo hago\?$/)?.[1] || asked)) return null
  // «Me faltó esto: «anota comprar leche». ¿Lo hago?»: sus propias palabras son el pedido (`leftOut.js`).
  const left = plainYes && text.match(/Me faltó esto: «([^»]+)»\. ¿Lo hago\?$/)
  const asks = left && `${left[1].charAt(0).toUpperCase()}${left[1].slice(1)}.`
  if (left) return { message: `${String(message).trim().replace(/[\s.!¡]+$/, '')}. ${asks}`, asks, said: String(message), id: null, creates: true, offer: text.slice(-300), evidence: text, vague: false }
  const plain = norm(asked)
  // «¿Hoy o mañana?» no se contesta con un sí, y lo que ya pasó se pregunta de nuevo. «¿Te lo agendo?», tras una recomendación,
  // tiene sus propias reglas (`acceptedAdvice`).
  if (plain.length !== asked.length || / o /.test(plain) || lapsedOffer(message, history, dateContext) || /(?<!\b(?:tu|la|mi|su) )\bagend/.test(plain) && acceptedAdvice(message, history)) return null
  // «¿Te lo agendo a las 19:00?», «mejor una hora antes»: a las 18:00, y no con un aviso.
  if (more?.lead && !/\b(?:avis|recuerd|alarma)/.test(norm(more.detail)) && !/\b(?:avis|recuerd|alarma)/.test(plain)) return null
  // «Sí, y avísame antes», a «¿lo quito?»: no se sabe qué quiere.
  if (more && /^(?:quita|marca|empieza)$/.test(ASKS.find(([, says, wants]) => says.test(plain) || wants.test(plain))?.[0] || '')) return null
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
    const parts = { day: day.toLowerCase(), rest, hour: about ? '' : hour }
    let detail = more?.detail || ''
    if (more) {
      // Lo que cambia ocupa el lugar de lo que ofrecía: «mañana a las 19:00», «sí, pero a las 8».
      const drop = pattern => { for (const key of ['day', 'rest', 'hour']) parts[key] = parts[key].replace(pattern, ' ').replace(/\s+/g, ' ').trim() }
      if (more.hour) { drop(HOUR); drop(/\b(?:para|a|como a|tipo) las? \d{1,2}(?::\d{2})?(?: de la (?:mañana|tarde|noche))?/gi) }
      if (more.day) { drop(new RegExp(`(?:\\b(?:al?|para) )?(?:${DAY.source})`, 'giu')); drop(/\b(?:al|para el|el) (?:pr[oó]ximo )?(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)(?: \d{1,2}(?: de \p{L}+)?)?(?!\p{L})/giu) }
      const old = more.lead && isAlert ? parts.rest.match(/(?:un[ao]?|media|\d{1,3}|dos|tres|cinco|diez|quince|veinte|treinta) (?:horas?|minutos?|d[ií]as?)(?: y media)? antes/i)?.[0] : more.length && !isAlert ? parts.rest.match(/(?:una?|media|\d{1,3}|dos|tres) (?:horas?|minutos?)(?: y media)?|un rato/i)?.[0] : null
      if (old) { const fresh = detail.slice(norm(detail).indexOf(more.lead || more.length), norm(detail).indexOf(more.lead || more.length) + (more.lead || more.length).length); parts.rest = parts.rest.replace(old, fresh); detail = detail.replace(fresh, ' ').replace(/\b(?:que dure|por|de|durante)\s*$/i, '').replace(/\s+/g, ' ').trim() }
    }
    const base = [ask, it ? about ? `«${about.title}»` : 'eso' : '', parts.day, parts.rest, parts.hour].filter(Boolean).join(' '), words = detail ? `${base}${/^(?:y|con|en|donde|hasta|que|por|a|el|para|de)\b/i.test(detail) ? ' ' : ', '}${detail}` : base
    const yes = more ? more.yes : String(message).trim().replace(/[\s.!¡]+$/, '')
    const asks = `${words.charAt(0).toUpperCase()}${words.slice(1)}.`
    return { message: `${yes ? `${yes}. ` : ''}${asks}`, asks, said: String(message), id: about?.id || null, creates: true, offer: text.slice(-300), evidence: own ? `${own}\n${text}` : text,
      // «¿Te bloqueo una hora mañana en la tarde?»: la hora la elige Focus y ella la ve antes de guardar.
      vague: !about && ['aparta', 'separa', 'bloquea', 'reserva'].includes(ask) && !words.match(HOUR) }
  }
  return null
}
