import { isPhoto } from './photoNote.js'
import { NOVA_DOUBTS, activeIntentText, relativeMotionMinutes } from './novaContract.js'
import { competingEvents } from './novaPlanGuards.js'
import { hasExplicitEditIntent } from './calendarIntent.js'
import { beforeOffsets, relativeOffsets } from './novaTemporalEvidence.js'
import { bareRanges, clockMentions, saysAround, saysBetween } from './novaCaptureEvidence.js'
import { looseTokens, novaInputTokenLimit, novaOutputTokenLimit } from './novaSafety.js'
import { activePendingProposal } from './novaPendingProposal.js'
import { connectedRoom } from './novaConnected.js'
import { pastRoom } from './novaPast.js'
import { asksAdvice, asksBlocks, buildingPlan, wantsPlan } from './novaAdvice.js'
import { asksErrand } from './errandAsk.js'
import { pointsByMoment } from './pointedAt.js'
import { askedToo } from './askedToo.js'
import { saysWhat } from './onlySaid.js'
import { talkedPhoto } from './shiftAsk.js'

// The complexity labels (luna, terra, sol) are for analytics and context room. The
// advanced model is chosen apart, in `needsDeepModel`.
export const NOVA_CHAT_MODEL = 'gpt-5.6-luna'
/** El de los pedidos complejos (pedido del dueño, 2026-12-25). Cuesta unas diez veces más: por eso no es el de todos los días. */
export const NOVA_DEEP_MODEL = 'gpt-5.6-terra'
export const NOVA_DEEP_TIER = 'terra'
/** Lo que se espera una respuesta: la app corta a los 55 segundos. */
export const NOVA_WAIT = Object.freeze({ everyday: 43000, deep: 49000 })
const profiles = Object.freeze({
  luna: { input: 12150, output: 1024, reasoningEffort: 'none', timeoutMs: 12000, events: 40, tasks: 25, memories: 30 },
  terra: { input: 18000, output: 1600, reasoningEffort: 'none', timeoutMs: 18000, events: 40, tasks: 30, memories: 30 },
  sol: { input: 24000, output: 3000, reasoningEffort: 'low', timeoutMs: 26000, events: 40, tasks: 30, memories: 30 },
})
export const NOVA_CHAT_LIMITS = Object.freeze({ ...profiles.sol, output: 4000, timeoutMs: 30000 })
/**
 * Un minuto de dictado son 15 o 20 cosas, y escribir cada una ocupa unos 75 tokens.
 * Con el espacio de un mensaje corto la respuesta se cortaba y se perdía la lista
 * entera. El largo solo da más espacio y más tiempo: el modelo y su precio son los
 * mismos, y el tope de costo por mensaje también.
 */
const listRoom = body => Math.min(NOVA_CHAT_LIMITS.output, Math.max(String(body.message || '').length * 4,
  // Una foto corta puede traer un mes entero («lunes», para cuatro fechas), y también cuando se habla de ella después.
  isPhoto(body.message) || talkedPhoto(body.history, body.clientNow) ? NOVA_CHAT_LIMITS.output : 0,
  // Ajustar una propuesta obliga a escribirla completa otra vez.
  (body.pendingProposal?.actions?.length || 0) * 110))
/**
 * El mensaje cuenta entero contra la entrada, así que trae entero su propio espacio. Antes lo traía recién desde los
 * 1200 bytes: uno de 900, con la nota de alguna función al lado, no cabía y se rechazaba.
 */
const messageRoom = body => looseTokens(String(body.message || '')) + talkRoom(body.history || [], body.clientNow)
/** Si contesta algo sobre un mensaje largo o una foto, eso también trae su espacio: sin él, «a las 5» no se sabe de qué es. */
const talkRoom = (history, now) => [...new Set([history.findLast(item => item?.role === 'user')?.content, talkedPhoto(history, now)])].reduce((room, said) => room + Math.max(0, looseTokens(String(said || '')) - 500), 0)
const normalize = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const matches = (text, pattern) => [...text.matchAll(pattern)].length
const setting = (name, fallback, ceiling) => {
  if (process.env[name] == null) return fallback
  const value = Number(process.env[name])
  if (!Number.isFinite(value) || value <= 0) throw Object.assign(new Error('invalid_tier_configuration'), { code: 'invalid_tier_configuration' })
  return Math.min(Math.floor(value), ceiling)
}

/** Pure, inspectable routing. Length and total stored context never change the tier. */
export function analyzeNovaRequest(body = {}) {
  const current = normalize(body.message)
  const text = normalize(activeIntentText(body.message, body.history || []))
  const pending = activePendingProposal(body.message, body.pendingProposal, body.events, body.tasks)
  // Original planning complexity is a routing signal only. Message, history
  // and execution authority remain unchanged in the runtime and validator.
  const originalDecision = pending ? analyzeNovaRequest({ ...body, message: pending.originalRequest, history: [], pendingProposal: null }) : null
  const planning = !!pending || /\b(?:organiz\w*|orden\w*|planific\w*|reorganiz\w*|distribu\w*|prioriz\w*|armame (?:el|un) (?:dia|plan))\b/.test(text) || asksBlocks(body.message)
  const week = originalDecision?.signals.week || /\b(?:toda la semana|esta semana|proxima semana|semanal|cada dia|lunes a viernes)\b/.test(text)
  const constraints = Math.max(originalDecision?.signals.constraints || 0,
    matches(text, /\b(?:no (?:quiero|puedo|antes|despues)|sin (?:quitar|mover|sacrificar)|al menos|como maximo|minimo|maximo|antes de|despues de|excepto|deja\w*[^,;.]{0,30}libre|prioriza\w*|considerando)\b/g))
  const conflicts = /\b(?:solap\w*|coincid\w*|choc\w*|conflict\w*|contradict\w*|no alcanza|no cabe|no me da el tiempo)\b/.test(text)
  const bulkDestructive = /\b(?:borra\w*|elimina\w*|olvida\w*)[^.!?]{0,60}\b(?:todo|todos|toda|todas|complet[oa])\b/.test(text)
  const actions = matches(text, /\b(?:comprar|pagar|llamar|mandar|enviar|estudiar|gym|gimnasio|futbol|universidad|clase|prueba|reunion|dormir|sueno|trabajar|focus)\b/g)
  const explicitTimes = matches(text, /\b(?:a las?\s*\w+|\d{1,2}:\d{2})\b/g)
  const timeMentions = clockMentions(body.message).length + relativeOffsets(body.message).length
  const independentClauses = text.split(/[,;\n]|\s+y\s+/).filter(part => /\b(?:crear?|anota|agrega|mueve|borra|completa|comprar|pagar|llamar|mandar|enviar|estudiar|gym|futbol|reunion|dentista|clase)\b/.test(part)).length
  const references = matches(current, /\b(?:ese|esa|eso|anterior|segundo|primero|ultimo|ambos|los dos|cambialo|muevelo)\b/g)
  const continuation = text !== current
  const relevantItems = [...(body.events || []), ...(body.tasks || [])].filter(item => {
    const words = normalize(item.title || item.label).match(/[a-z]{4,}/g) || []
    return words.some(word => text.includes(word))
  }).length
  const signals = { planning, week, constraints, conflicts, bulkDestructive, independentClauses, explicitTimes, timeMentions, references, continuation, relevantItems,
    ...(pending ? { pendingRefinement: true, pendingBlocks: pending.actions.length } : {}) }
  // «Ayúdame a organizar la semana: mañana a las 10… a las 12…»: con todas las horas ya
  // dichas hay que anotar, no planificar, y pensar de más solo la hace esperar.
  const dictated = !pending && timeMentions >= 6 && constraints < 2 && !conflicts
  const deep = originalDecision?.tier === 'sol' || pending && week && constraints >= 1 && pending.actions.length >= 4
    || planning && !dictated && ((week && (constraints >= 2 || actions >= 4 || relevantItems >= 12))
    || (conflicts && constraints >= 2) || (constraints >= 4 && actions >= 4))
  const moderate = planning || conflicts || bulkDestructive || independentClauses >= 3 || timeMentions >= 3
    || (references >= 2 && (body.history || []).length >= 4)
    || (relevantItems >= 12 && /\b(?:compara|elige|prioriza)\b/.test(text))
  const tier = deep ? 'sol' : moderate ? 'terra' : 'luna'
  const reason = deep ? (week ? 'weekly_constraints' : 'conflicting_constraints')
    : planning ? 'planning' : conflicts ? 'schedule_conflict' : bulkDestructive ? 'bulk_destructive_request' : independentClauses >= 3 || timeMentions >= 3 ? 'multiple_actions'
      : moderate ? 'contextual_references' : continuation ? 'simple_continuation' : 'everyday_request'
  return { tier, reason, signals }
}

export function novaTierRoute(complexity, repairing = false, room = 0) {
  if (!Object.hasOwn(profiles, complexity)) throw Object.assign(new Error('unsupported_model_tier'), { code: 'unsupported_model_tier' })
  const profile = profiles[complexity]
  // An ordinary capture gets a little more space only if it actually needs repair.
  const everyday = Math.max(profile.output, repairing ? profiles.terra.output : 0)
  const inputCap = setting('AI_NOVA_LUNA_MAX_INPUT_TOKENS', profile.input, profile.input)
  const outputCap = setting('AI_NOVA_LUNA_MAX_OUTPUT_TOKENS', everyday, everyday)
  // Esos topes son de una respuesta de todos los días. Una lista trae su propio espacio: con 1600 se cortaba en la
  // actividad 16. Lo que puede costar lo siguen cuidando el tope por pedido y los presupuestos del día y del mes.
  const output = Math.max(novaOutputTokenLimit(process.env.AI_MAX_OUTPUT_TOKENS, outputCap, outputCap), room)
  return { ...profile, provider: 'openai', tier: 'luna', model: NOVA_CHAT_MODEL,
    timeoutMs: room > profile.output ? Math.min(NOVA_CHAT_LIMITS.timeoutMs, Math.max(profile.timeoutMs, 8000 + output * 6)) : profile.timeoutMs,
    maxInputTokens: Math.min(inputCap, novaInputTokenLimit(profile.input)),
    maxOutputTokens: output }
}

export function selectNovaRoutes(body = {}) {
  const decision = analyzeNovaRequest(body)
  const captures = !decision.signals.planning && decision.tier !== 'sol'
  const room = listRoom(body), extra = messageRoom(body) + connectedRoom(body.connected) + pastRoom(body.past)
  // Una lista de actividades usa menos agenda de contexto, para que el segundo
  // intento siempre quepa en el tope de costo por petición.
  const fit = route => ({ ...route, maxInputTokens: Math.min(NOVA_CHAT_LIMITS.input,
    (captures && decision.tier === 'terra' ? Math.min(route.maxInputTokens, 12300) : route.maxInputTokens) + extra) })
  const first = fit(novaTierRoute(decision.tier, false, room)), second = fit(novaTierRoute(decision.tier, true, room))
  return [
    { ...first, routeReason: decision.reason, decision },
    // El segundo intento razona un poco: repetir igual solo repetiría el error.
    { ...second, ...(captures ? { reasoningEffort: 'low', timeoutMs: Math.max(18000, second.timeoutMs) } : {}),
      routeReason: 'reserved_recovery', decision },
  ]
}

/**
 * ¿Lo piensa el modelo más avanzado? Un plan con varias condiciones, un consejo largo o un mensaje de más de una
 * página, sí. Anotar, mover, preguntar, un dictado con sus horas y un encargo para averiguar siguen con el rápido: ahí
 * acierta igual y contesta mucho antes. Ajustar un plan que ya está en pantalla, también.
 */
export function needsDeepModel(body = {}, decision = analyzeNovaRequest(body)) {
  const message = String(body.message || ''), { constraints, timeMentions } = decision.signals
  if (process.env.AI_NOVA_DEEP_ENABLED === 'false' || isPhoto(message) || body.pendingProposal || body.pendingReview) return false
  const plan = wantsPlan(message)
  if (!plan && body.errands && asksErrand(message, body.history || [])) return false
  // Muchas horas dichas una tras otra son una lista para anotar, por larga que sea: el rápido la escribe en la mitad del tiempo.
  if (message.length >= 1200) return plan || timeMentions < 4 || timeMentions * 400 < message.length
  if (plan || decision.tier === 'sol') return decision.tier === 'sol' || message.length >= 220 || constraints >= 2
  if (message.length >= 220 && buildingPlan(message, body.history || [])) return true
  return message.length >= 350 && timeMentions < 4 && asksAdvice(message)
}
/**
 * Los caminos de un pedido complejo. `deep`: el modelo avanzado y, si falla, el rápido. `careful`: el rápido pensando
 * un poco, para cuando el presupuesto del día no alcanza. Nunca se rechaza por ser complejo.
 */
export function deepNovaRoutes(body = {}) {
  const decision = analyzeNovaRequest(body)
  if (!needsDeepModel(body, decision)) return null
  const [first, second] = selectNovaRoutes(body), extra = messageRoom(body) + connectedRoom(body.connected) + pastRoom(body.past)
  const wide = { events: profiles.sol.events, tasks: profiles.sol.tasks, memories: profiles.sol.memories, complex: true,
    maxInputTokens: Math.min(NOVA_CHAT_LIMITS.input, novaInputTokenLimit(profiles.terra.input) + extra), decision }
  const output = String(body.message).length > 2500 ? 4000 : 3000
  return {
    // Sin pausa para razonar: medido con pedidos inventados, da el mismo plan en 8 a 20 segundos en vez de 16 a 34, y con
    // un mensaje muy largo la pausa se comía la respuesta entera (un minuto pensando y ni una palabra).
    deep: [{ ...first, ...wide, deep: true, model: NOVA_DEEP_MODEL, tier: NOVA_DEEP_TIER, reasoningEffort: 'none', maxOutputTokens: output, timeoutMs: 34000, routeReason: 'complex_request' },
      { ...second, ...wide, reasoningEffort: 'low', maxOutputTokens: output, timeoutMs: 30000, routeReason: 'deep_recovery' }],
    careful: [{ ...first, ...wide, reasoningEffort: 'low', maxOutputTokens: output, timeoutMs: 34000, routeReason: 'complex_economical' },
      { ...second, ...wide, reasoningEffort: 'none', timeoutMs: 30000, routeReason: 'reserved_recovery' }],
  }
}

const structural = new Set(['invalid_json', 'invalid_schema', 'incomplete_output', 'empty_output', 'output_too_large'])
// Una duda del servidor se vuelve a pensar; no es motivo para no contestar.
const repairable = new Set([...NOVA_DOUBTS, 'invalid_schema', 'low_confidence', 'missing_intent_evidence', 'task_with_invented_time', 'timed_departure_as_task', 'relative_time_conflict', 'capture_without_action', 'invalid_reminder', 'instruction_leaked_into_content', 'redundant_capture_clarification', 'explicit_time_conflict', 'superseded_time', 'incomplete_batch', 'unbacked_claim', 'unknown_event', 'unknown_task'])
// En una lista con varias horas dichas, estas fallas son de lectura del modelo.
const listRepairable = new Set([...repairable, 'missing_exact_time', 'missing_event_schedule', 'date_changed_intent', 'unrequested_creation',
  'duplicate_action', 'invalid_title', 'invalid_time', 'reminder_type_conflict', 'reminder_needs_time', 'mode_action_conflict', 'ambiguous_partial_execution'])
/** «Tengo que comprar pan», «hay que pagar la luz»: algo por hacer, completo sin fecha. */
const errand = /\b(?:(?:tengo|hay) que|debo|necesito) \w+(?:r|rle|rles|rlo|rla|rlos|rlas|rme|rte|rse|rnos)\b|\b(?:anota|anotame|apunta|apuntame|agrega|agregame)\b/
/** Con muchas horas dichas, las que no quedaron en ninguna acción ni estaban ya en la agenda. */
export function skippedClocks(body, result) {
  // En una foto hay horas que no son suyas: se revisa en pantalla antes de guardar.
  if (isPhoto(body?.message)) return []
  const said = [...new Set(clockMentions(body?.message))]
  // Con pocas horas, solo si contó hartas cosas: «el jueves ya tengo almuerzo a la una y media», en medio de un dictado.
  if (!said.length || said.length < 4 && !(String(body?.message).length > 240 && (result?.actions?.length || 0) + (result?.proposed_actions?.length || 0) >= 3)) return []
  const minutes = value => { const [, hour, minute] = String(value || '').match(/(\d{1,2}):(\d{2})/) || []; return hour ? (Number(hour) % 12) * 60 + Number(minute) : null }
  const made = [...(result?.actions || []), ...(result?.proposed_actions || [])].map(action => action.event || action.updates || action.task || {})
  // De la agenda cuenta solo lo que nombra: otra cosa a esa misma hora no la resuelve.
  const told = normalize(body.message), known = (body.events || []).filter(event => (normalize(event.title).match(/[a-z]{4,}/g) || []).some(word => told.includes(word)))
  const used = new Set([...made, ...known].flatMap(item => {
    const start = minutes(item.time)
    return [start, minutes(item.endTime), ...(start === null ? [] : (item.reminderOffsets || []).map(offset => ((start - offset) % 720 + 720) % 720))]
  }))
  return said.filter(clock => !used.has(clock))
}
const changes = /\b(?:dej[ae]|pas[ae]|muev|mov|cambi|corr[ea]|borr|cancel|saca|quit|elimin|posterg|atras|adelant)[a-z]*\b/
/** «Corre todo una hora y lo de las 8 déjalo para mañana»: a lo de las 8 lo señaló por su hora, y ninguna acción lo toca. */
export function forgottenOne(body, result, dateContext) {
  if (!dateContext?.todayISO || !changes.test(normalize(body?.message))) return null
  const touched = new Set([...(result?.actions || []), ...(result?.proposed_actions || [])].map(action => action.id).filter(Boolean)), events = body.events || []
  return String(body.message).split(/[.;\n]+|,(?!\d)| y (?=(?:lo|el|la|eso|ese|esa) (?:de|que)\b)/).filter(part => changes.test(normalize(part)))
    .flatMap(part => events.filter(event => pointsByMoment(event, part, events, dateContext))).find(event => !touched.has(event.id)) || null
}
const plain = /^(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|manana|tarde|noche|mediodia|medianoche|proxim[oa]|semana|para|hasta|desde|quiero|tengo|agenda\w*|anota\w*|recuerda\w*)$/
/** Pregunta la hora de algo que ya venía con la suya: «el almuerzo con mi hermana el sábado al mediodía». */
export function asksToldHour(message, question) {
  if (!/\bque hora\b/.test(normalize(question))) return false
  const words = text => (normalize(text).match(/[a-zñ]{4,}/g) || []).filter(word => !plain.test(word)), asked = new Set(words(question))
  return String(message || '').split(/[.;\n]+|,(?!\d)| y (?=(?:el|la|los|las|mi|un|una|al|a la)\b)/).some(part => {
    const own = [...new Set(words(part))]
    return own.length > 0 && (clockMentions(part).length > 0 || bareRanges(part).length > 0) && own.filter(word => asked.has(word)).length >= Math.min(2, own.length)
  })
}
/** «No, el café mejor a las 7», y pregunta «¿Quieres mover el café a las 19:00?»: es justo lo que pidió. Con un choque o dos opciones, sí hace falta. */
export function asksWhatTheySaid(text, reply, open = false) {
  // «Entonces me avisas mañana a las 4, ¿cierto?» lo pide; no pregunta nada.
  const message = String(text || '').replace(/[,\s]*¿?\s*(?:cierto|verdad|no|ya|ok|okay|s[ií]|dale|bien|correcto|entendido|porfa)\s*\?+\s*$/i, '')
  const question = (String(reply || '').match(/¿[^¿?]*\?/g) || []).at(-1) || '', plain1 = normalize(question)
  if (/[?¿]/.test(message) || !open && !/\b(?:quieres|prefieres|confirmas)\b/.test(plain1) || / o |\b(?:choca|encima|aunque|ya tienes|todos|todas|solo)\b/.test(plain1) || !open && /\btambien\b/.test(plain1)) return false
  const said = clockMentions(message).map(clock => clock % 720)
  // Con una propuesta en pantalla: «Entendido, el café queda a las 19:00. ¿Confirmas?», y no la ajustó.
  return said.length > 0 && clockMentions(open ? reply : question).some(clock => said.includes(clock % 720))
}
// «No tengo un aviso a las 16:00; si quieres, puedo añadirlo», o solo «no hay un aviso a esa hora», a quien acaba de pedirlo.
const offersIt = reply => /\bno (?:hay|tengo|tienes|veo|existe|te(?:ngo)? avis)\b[^.?]*\b(?:avisos?|recordatorios?|alarmas?)\b/.test(normalize(reply)) || /\bsi quieres,? (?:puedo|l[oa]|te)\b[^.?]*\b(?:anad|agreg|pon|anot|agend|cre|guard|mov|muev|cambi|program|dej)/.test(normalize(reply))
const asksBack = (body, result) => {
  const open = !!(body?.pendingReview || body?.pendingProposal) || result?.mode === 'chat_only' && offersIt(result.reply), idle = !((result?.actions?.length || 0) + (result?.proposed_actions?.length || 0)) && !result?.proposalDecision
  return idle && (result?.shouldAskUser || result?.mode === 'chat_only') && asksWhatTheySaid(body?.message, result.reply, open)
}
/** Al leerlo otra vez se le dice qué faltó: sin eso volvía a saltarse lo mismo. */
export function missedNote(body, result, dateContext) {
  if (asksBack(body, result)) return ' Lo que ibas a preguntar («¿quieres que…?») es justo lo que está pidiendo: devuélvelo hecho, sin volver a preguntarlo.'
  if (!body?.pendingReview && result?.validation?.issues?.includes('invalid_proposal_decision')) return ' No hay ninguna propuesta en pantalla que aplicar ni descartar: lo que pide («borra…», «cancela…», «ya no…») es un cambio de su agenda o de sus tareas. Devuélvelo como acción.'
  if (!body?.pendingReview && result?.validation?.issues?.includes('unbacked_claim')) return ' Contestaste como si ya estuviera hecho y no devolviste ningún cambio: en su agenda no cambió nada. Devuélvelo como acción; si no se puede, di por qué, sin decir «listo».'
  // «Borra el yoga», y volvió «edita el yoga» sin nada que editar.
  if (!body?.pendingReview && result?.validation?.issues?.includes('empty_update') && saysWhat(body?.message)) return ' Señalaste lo que hay que cambiar, pero sin ningún dato nuevo, así que no cambia nada. Lo que pide ya viene en el mensaje: si es borrarlo o marcarlo hecho, usa esa acción; si es otro dato, escríbelo en la acción.'
  if (!((result?.actions?.length || 0) + (result?.proposed_actions?.length || 0))) return result?.shouldAskUser && (bareRanges(body?.message).length && asksToldHour(body.message, result.reply) || (saysBetween(body?.message) || saysAround(body?.message)) && /\bhora\b/.test(normalize(result.reply)))
    ? ' La hora que ibas a preguntar ya viene en el mensaje («5 a 7» y «entre 5 y 7» es desde las 5 hasta las 7; «como a las 5 o 6», a las 5): devuélvelo hecho, con su hora y su término.' : ''
  const missed = forgottenOne(body, result, dateContext), named = missed ? null : askedToo(body.message, body, result)
  if (named) return ` También pide ${named.does === 'drop' ? 'quitar' : 'cambiar'} «${named.title.slice(0, 60)}», y faltó: devuélvelo junto con todo lo demás. Si no dijo para cuándo, pregúntalo en clarificationQuestion y haz lo demás igual.`
  return missed ? ` También pide cambiar «${String(missed.title).slice(0, 60)}», que está guardado a esa hora, y faltó: devuélvelo junto con todo lo demás.`
    : asksToldHour(body?.message, result.follow_up_question) ? ' La hora de una de esas cosas ya viene en el mensaje («al mediodía» es a las 12:00): devuélvela con su hora, junto con todo lo demás, y pregunta solo por la que de verdad falta.' : ''
}
/** Missing data, negation and civil-date errors stay clarifications. Un identificador que no existe es un error de copia de la IA. */
export function shouldEscalateNova({ error, result, route, nextRoute, body, dateContext = null }) {
  if (!nextRoute) return false
  if ((error?.status >= 400 && error.status < 500) || error?.code === 'provider_refusal') return false
  const saidTimes = clockMentions(body?.message).length + relativeOffsets(body?.message).length + (bareRanges(body?.message).length || (saysBetween(body?.message) && !clockMentions(body?.message).length ? 1 : 0))
  // «Cancela la reunión de hoy» leído como «descarta la propuesta», sin ninguna propuesta: se lee otra vez.
  const misread = issue => issue === 'invalid_proposal_decision' && !body?.pendingReview || issue === 'empty_update' && !body?.pendingReview && saysWhat(body?.message)
  if (result?.validation?.ok === false) return result.validation.issues.length > 0
    && result.validation.issues.every(issue => (saidTimes >= 2 ? listRepairable : repairable).has(issue) || misread(issue))
  if (result?.shouldAskUser) {
    // «¿La de hoy con Nicolás o la del martes con Nico?»: con dos que calzan, esa pregunta hace falta.
    if (/\bcual(?:es)?\b/.test(normalize(result.reply)) && dateContext?.todayISO
      && (body?.events || []).some(event => competingEvents(event.id, body.events, body.message, dateContext).length > 1)) return false
    // Dictó una lista con sus horas y volvió solo una pregunta: se lee otra vez.
    if (saidTimes >= 3 && !body?.pendingProposal && !body?.pendingReview && !/[?¿]/.test(body?.message || '')) return true
    if (/\bhora\b/.test(normalize(result.reply)) && relativeOffsets(body.message).length) return true
    if (asksBack(body, result)) return true
    // A model may over-ask a clearly supplied hour. Retry only when the exact
    // missing field it asks for is explicit in this request/active continuation.
    const scope = normalize(activeIntentText(body.message, body.history || []))
    if (relativeMotionMinutes(scope) !== null && /\b(?:minutos?|hora|\d{1,2}:00)\b/.test(normalize(result.reply))) return true
    // Con la hora dicha, o con algo por hacer («tengo que comprar el regalo»), que no
    // necesita fecha, ya estaba completo. «¿Cuánto debería durar?», «¿para hoy o para
    // otro día?»: pregunte lo que pregunte y como lo pregunte, se piensa otra vez.
    if (!body?.pendingProposal && !body?.pendingReview && !/[?¿]/.test(body?.message || '')
      && (saidTimes || beforeOffsets(body?.message).length || errand.test(normalize(body?.message)))) return true
    // «Fútbol a las 5» sin día es hoy: preguntar el día es pedir algo que ya se sabe.
    if (/\bque dia\b/.test(normalize(result.reply)) && clockMentions(body?.message).length
      && !/\b(?:hoy|manana|ayer|lunes|martes|miercoles|jueves|viernes|sabado|domingo|semana|mes|dia)\b/.test(normalize(body.message))) return true
    return /\ba que hora\b/.test(normalize(result.reply)) && /\b(?:[012]?\d:[0-5]\d|a las?\s*\d{1,2}\s*(?:am\b|pm\b|a\.\s*m|p\.\s*m))/.test(scope)
  }
  if (result && asksBack(body, result)) return true
  if (result && !body?.pendingProposal && !body?.pendingReview && !/[?¿]/.test(body?.message || '')) {
    const made = (result.actions?.length || 0) + (result.proposed_actions?.length || 0)
    // Contó muchas cosas con hora y una de esas horas no quedó en nada: puede habérsela saltado.
    if (made >= 3 && skippedClocks(body, result).length) return true
    // Hizo una parte y de lo otro no dijo nada, o preguntó por una hora que ya estaba dicha.
    if (made && (forgottenOne(body, result, dateContext) || askedToo(body?.message, body, result) || asksToldHour(body?.message, result.follow_up_question))) return true
    // «Déjala a las 9», y contesta cómo cambiarla a mano.
    if (!made && saidTimes && hasExplicitEditIntent(body?.message) && /\b(?:abr[ei]\w*|toca\w*|entra|anda a|ve a)\b/.test(normalize(result.reply))) return true
    // «Entendí: el partido es a las 14:00 y sigues a las 12:00», y no lo anotó.
    if (!made && saidTimes >= 2) return true
    // «¿Quieres que anote comprar pan, leche y huevos?» a quien acaba de pedirlo.
    const content = text => normalize(text).match(/[a-z]{4,}/g) || [], told = content(body?.message), offered = new Set(content(result.reply))
    if (!made && /\bquieres que (?:te |lo |la |los |las )*(?:anote|agregue|agende|guarde|cree|registre|programe|ponga)\b/.test(normalize(result.reply))
      && told.length && told.filter(word => offered.has(word)).length * 2 > told.length) return true
    // Anotó casi todo y preguntó por una hora que ya le habían dicho.
    const doubt = /\?/.test(result.follow_up_question || '') ? clockMentions(result.follow_up_question) : [], said = clockMentions(body?.message)
    if (made && saidTimes >= 2 && doubt.length && doubt.every(time => said.includes(time)) && !/\b(?:te lo|te los|te la|te las|te|lo|los) agend/.test(normalize(result.follow_up_question))) return true
  }
  if (result) return false
  return !!error && (structural.has(error.code) || error.status >= 500 || !error.status)
}
