// Cómo se deja un encargo conversando. La app lo guarda en su lista (Errands.swift), lo trabaja aparte
// (errand.js) y avisa cuando está: aquí solo se entiende que lo pidió. Viaja con la clave «encargo_…».
import { acceptedOffer, offerErrand, saysYes } from './offerAsk.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
export const isErrandKey = key => /^encargo[_ ]/.test(norm(key))

const asks = new RegExp([
  String.raw`\b(?:busc(?:a|ar|ame|arme|alo|as|ues)|encuentr(?:a|ame|es)|encontrar(?:me)?|averigu(?:a|ame|ar|arme|es)|investig(?:a|ame|ar|ues)|compar(?:a|ame|ar|arme|es)|cotiz(?:a|ame|ar|arme)|consig(?:ue|ueme|as))\b`,
  // «Hazme una investigación de terrenos», «una comparación de precios».
  String.raw`\b(?:investigacion(?:es)?|averiguacion(?:es)?|cotizacion(?:es)?|comparacion(?:es)? de)\b`,
  String.raw`\b(?:te encargo|encargate|un encargo|(?:en|por) (?:internet|google)|en la web|online)\b`,
  String.raw`\b(?:cuanto (?:cuestan?|valen?|salen?|estan?)|donde (?:puedo |podria |conviene )?(?:compr(?:o|ar)|hay|venden|arriend[ao]n?|encuentro)|(?:los|las|el|la) mas barat[oa]s?|precios?|a que hora (?:abren?|cierran?)|(?:esta|estan) abiert[oa]s?)\b`,
  String.raw`\b(?:avis(?:a|ame|ar|arme|es)|dime|cuentame) (?:cuando|si|apenas|en cuanto)(?: \S+){0,6} (?:cambi|baj|sub|abr|sal|public|liber|suspend|cancel|agot|haya|vuelv|lleg)\w*\b`,
].join('|'))
/** «Tengo que ir a buscar a mi hermano», «lo paso a buscar a las 6»: es ir por alguien, no averiguar algo. */
const withoutPickups = text => norm(text).replace(/\b(?:voy|vas|va|vamos|van|ir|iba|ire|fui|fue|pas(?:o|as|a|ar|amos|an|e|are)|salgo|salir|vengo|viene|vienen|venir|vengan|vaya|vayan)(?:me|lo|la|los|las)? (?:\w+ )?a (?:buscar|recoger)\w*/g, ' ')
/** Focus le ofreció buscarlo y dijo que sí. */
const accepted = (message, history) => {
  const last = history?.at?.(-1)
  return saysYes(message) && last?.role === 'assistant' && (!!acceptedOffer(message, history)?.searches
    || /\b(?:busque|averigue|compare|cotice|te (?:lo |los |las )?busco|buscarte|averiguarte)\b[^?]*\?/.test(norm(last.content)))
}
/** Lo último que escribió Focus es el dato que le falta para un encargo (`Errands.message`). */
const awaitsAnswer = history => { const last = history?.at?.(-1); return last?.role === 'assistant' && /^\s*para seguir con tu encargo .{0,160}me falta un dato:/s.test(norm(last.content)) }
/** Lo pidió, Focus le preguntó algo antes de empezar y ahora lo contesta: «del 10 al 14, hasta 60 mil». */
const completes = (message, history) => {
  const [before, last] = (history || []).slice(-2)
  return last?.role === 'assistant' && before?.role === 'user' && /\?\s*$/.test(last.content) && asks.test(withoutPickups(before.content))
    && !/^\s*(?:si|no|dale|ya|ok(?:ay)?|bueno|gracias|no,? gracias)\W*$/.test(norm(message))
}
export const asksErrand = (message, history = []) => asks.test(withoutPickups(message)) || accepted(message, history) || awaitsAnswer(history) || completes(message, history)
/** Focus acaba de decir que se encarga. */
const promises = /\b(?:me encargo|(?:ya )?(?:l[oa]s? |te l[oa]s? )?(?:busco|averiguo|investigo)|voy a (?:buscar|averiguar|investigar|comparar|cotizar)\w*|(?:estoy|empiezo a|empece a) (?:busca|averigua|investiga)\w+|te aviso (?:cuando|apenas|en cuanto|con lo que))\b/
/**
 * «Me encargo de buscarlas y te aviso», sin el encargo, deja a la persona esperando algo que nadie está haciendo. Pasaba al
 * contestar «sí» a lo que Focus ofreció. Se deja en camino con lo que aceptó, o con lo que pidió tal como lo dijo.
 */
export function owedErrand({ message, history = [], reply = '', memories = [] }) {
  const value = offerErrand(message, history)
    || (promises.test(norm(reply)) && !memories.some(line => isErrandKey(line)) && asks.test(withoutPickups(message)) ? String(message).replace(/\s+/g, ' ').trim() : null)
  if (!value) return null
  const topic = norm(value).match(/[a-z0-9ñ]{4,}/g)?.filter(word => !/^(?:busca\w*|averigu\w*|investig\w*|para|quiero|primera?|tienes|pendiente)$/.test(word)).slice(0, 3).join('_') || 'nuevo'
  return { type: 'save_memory', title: '', subtitle: null, dateText: '', dateISO: null, time: null, durationMinutes: 0, category: 'otro', reminderOffsetMinutes: null, linkedToPreviousEvent: false,
    confidence: 'high', sourceText: String(message), targetEventId: null, targetTaskId: null, done: null, priority: null, memoryKey: `encargo_${topic}`, memoryValue: value, memoryCategory: 'preference' }
}
/** «Cancela el encargo», «ya no busques el regalo», «deja de vigilar el partido». */
export const dropsErrand = message => /\b(?:cancela|quita|borra|elimina|olvida|saca|deja de (?:buscar|vigilar|revisar|mirar|averiguar|avisarme)|ya no (?:busques|vigiles|revises|averigues|me avises|hace falta|quiero)|no (?:busques|sigas buscando|me avises))\b/.test(norm(message))

/** «Avísame si cambia la hora del partido»: sin eso solo se buscaría la hora, y no se vigilaría. */
function withAlert(value, message) {
  const wish = /\bav[ií]s(?:a|ame|ar|arme|es)\s+(?:si|cuando|apenas|en cuanto)\b[^.;!?¿\n]{3,120}/i.exec(String(message))?.[0].trim()
  if (!wish || /\bavis/.test(norm(value))) return value
  const words = text => new Set(norm(text).split(/[^a-z0-9]+/).filter(word => word.length > 4)), said = words(wish)
  if (![...words(value)].some(word => said.has(word))) return value
  return `${value.replace(/[.\s]+$/, '')}. ${wish.charAt(0).toUpperCase()}${wish.slice(1)}.`
}

/** Lo que acepta la app en un encargo (`Errands.longest`, 500), con un poco de margen. */
export const ERRAND_LENGTH = 480
/**
 * Uno más largo queda hasta donde termina una idea. Antes se botaba entero: la persona contaba todo lo que
 * necesitaba averiguar y Focus le contestaba «Eso ya lo tengo presente».
 */
const upTo = (value, limit) => {
  if (value.length <= limit) return value
  const cut = value.slice(0, limit), end = Math.max(...['. ', '; ', ', '].map(mark => cut.lastIndexOf(mark)))
  return `${cut.slice(0, end > limit / 2 ? end : Math.max(1, cut.lastIndexOf(' '))).replace(/[\s,.;:(]+$/, '')}.`
}

/** El estado con que la app lo nombra (`Errands.lines`) no es parte de lo que pidió. */
const withoutState = value => value.replace(/\s*\b(?:lo estoy buscando\.|falta hacerlo\.|me falta un dato:|ya est[aá], con sus p[aá]ginas|no encontr[eé] algo que sirva\.|no se resuelve buscando en internet\.|lo vigilo\.).*$/i, '')

/** «Buscas un gimnasio» → «Un gimnasio»; «la hermana de la persona» → «tu hermana». */
const spoken = value => value.replace(/^\s*(?:buscas|quieres|necesitas)\s+(?:(?:saber|averiguar|encontrar|buscar|comprar)\s+)?(?=\S)/i, '')
  .replace(/\b(?:el|la|los|las) (\p{L}+) de la persona\b/giu, (_, who) => `${/s$/i.test(who) ? 'tus' : 'tu'} ${who}`)
  .replace(/^\p{Ll}/u, letter => letter.toUpperCase())

/** El encargo tal como lo pidió, listo para trabajarlo. `null` si no pidió ninguno. `before` es el que ya tenía con esa clave. */
export function errandMemory(action, { message, history = [], before = null }) {
  if (!isErrandKey(action?.memoryKey) || (!before && !asksErrand(message, history))) return null
  let value = String(action.memoryValue || '').replace(/^\s*(?:encargo|busca)\s*:\s*/i, '').replace(/[*_`#[\]]+/g, '').replace(/\s+/g, ' ').trim()
  value = spoken(withoutState(value))
  if (value.length < 6) return null
  // Nombrar uno que ya va en camino no lo cambia; agregarle un dato, sí.
  if (before && !asksErrand(message, history) && norm(before.value).startsWith(norm(value).replace(/[.\s]+$/, ''))) return null
  value = withAlert(upTo(value, ERRAND_LENGTH), message)
  if (value.length > ERRAND_LENGTH) value = withAlert(upTo(value, ERRAND_LENGTH - 150), message)
  return { key: before?.key || `encargo_${norm(action.memoryKey).replace(/^encargo[_ ]/, '').replace(/[^a-z0-9ñ]+/g, '_').replace(/^_|_$/g, '').slice(0, 40) || 'nuevo'}`, value, category: 'preference' }
}

const ASK = ' Si pide (o acepta) que busques, averigües, compares o cotices algo que está en internet: productos, precios, lugares, horarios, trámites; si lo pregunta y no lo sabes al día («¿dónde compro…?», «¿cuánto cuesta…?», «¿está abierto…?»); o si quiere que le avises cuando algo público cambie→mode=chat_with_action con save_memory, uno por cada cosa distinta que haya que averiguar (dos cosas=dos): memoryKey=encargo_<tema>, memoryValue=el encargo completo como se lo dejarías a alguien, empezando por la cosa misma («Un regalo para…», «Cuánto cuesta…»): para qué o para quién, presupuesto, ciudad, fechas y gustos que dijo, sin inventar ni escribir «la persona», en hasta 450 letras. userConfirmationText="": Focus ya dice que se encarga y le avisa cuando lo tenga; no des tú opciones, precios, enlaces ni datos de memoria. Si además pregunta o pide otra cosa, hazla también. No preguntes lo que se puede buscar sin saber. Lo de su propia agenda («búscame un rato libre») y lo que sabes de sobra se contesta como siempre: no es un encargo.'
const ANSWER = ' Acabas de preguntarle un dato para un encargo que ya tienes (memories encargo_…). Si su mensaje lo contesta→mode=chat_with_action con un save_memory: la MISMA memoryKey y memoryValue=el encargo completo con ese dato; userConfirmationText="": Focus ya dice que sigue. Si habla de otra cosa, contéstala como siempre.'
const DROP = ' Si pide cancelar un encargo que tienes (memories encargo_…) o que dejes de vigilarlo→mode=chat_with_action con forget_memory y su memoryKey exacta, sin pedir que confirme; userConfirmationText="".'
const STATUS = ' Las memories encargo_… son búsquedas que haces TÚ (Focus) en internet por la persona, con su estado. No son tareas suyas ni algo que tenga que comprar o hacer ella: si pregunta cómo van, dile ese estado en una frase (que sigues en eso, qué dato falta o que ya está en la pestaña Focus), sin prometer avisos. Si agrega o cambia un dato de una (fechas, presupuesto, gustos, lugar)→mode=chat_with_action con save_memory: la MISMA memoryKey y memoryValue=el encargo completo con ese cambio; userConfirmationText="".'

/** Va justo antes del mensaje, solo si viene al caso y la app sabe hacer encargos. */
export function errandNote(message, memories = [], history = []) {
  const has = memories.some(line => isErrandKey(line)), status = has ? STATUS : ''
  if (has && dropsErrand(message)) return DROP + status
  if (awaitsAnswer(history)) return ANSWER + status
  return (asksErrand(message, history) ? ASK : '') + status
}
