// La app instalada revisa cada respuesta con reglas propias y, si una sola cosa no
// le cuadra, rechaza el mensaje entero («algo no me cuadró del todo»). Aquí se
// deja la respuesta en la forma que esa revisión acepta (NovaActionValidator y
// NovaService de iOS), para que lo que la IA entendió siempre llegue a la agenda.
import { draftsFromLabels } from './novaPendingReview.js'
import { NOVA_MAX_ACTIONS } from './novaPendingReview.js'
import { isTopicKey } from './topics.js'
import { isErrandKey } from './errandAsk.js'
import { buildDateContext } from './dateContext.js'
import { keepsExtras, replacedBy, trims, wantedOut } from './novaPendingProposal.js'
import { dayWords } from './pointedAt.js'
import { aboutPlan } from './aboutPlan.js'
import { stillThere } from './partOfReview.js'
import { countedLead } from './noticesAsked.js'
const fold = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const orphan = new Set(['jugar', 'comer', 'cenar', 'almorzar', 'dormir', 'salir', 'volver', 'estudiar', 'trabajar', 'leer', 'escribir',
  'llamar', 'comprar', 'pagar', 'responder', 'preparar', 'revisar', 'limpiar'])
const links = new Set(['a', 'para', 'de', 'del', 'con', 'sin', 'y', 'o', 'u', 'que', 'luego', 'despues'])
const bare = text => fold(text).replace(/^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$/gu, '')
function shorten(text, max) {
  if (text.length <= max) return text
  const cut = text.slice(0, max + 1).replace(/\s+\S*$/, '').replace(/(?:\s+(?:a|de|del|con|y|o|el|la|los|las|en|para|por|que))+$/i, '')
  return (cut || text.slice(0, max)).trim()
}
/** «No olvidar pagar la luz» → «Pagar la luz»; «Cena a las 9» → «Cena». */
export function clientEventTitle(raw, most = 60) {
  const original = String(raw || '').replace(/\s+/g, ' ').trim()
  let title = original
    .replace(/\s*(?:[,(–-]\s*)?(?:\ba\s+las?\s+)?\b\d{1,2}:\d{2}(?:\s*(?:hrs?|[ap]\.?\s?m\.?))?\)?/gi, ' ')
    .replace(/\s*\ba\s+las?\s+\d{1,2}\b(?:\s*(?:hrs?|[ap]\.?\s?m\.?))?/gi, ' ')
    .replace(/\s*\ben\s+\d{1,3}\s*(?:min|hora)\w*(?:\s+más)?/gi, ' ')
    .replace(/^(?:no\s+(?:me\s+)?olvidar(?:me)?|recordar(?:me)?|acordar(?:me|se)?|tengo\s+que|hay\s+que)\s+(?:(?:del|de(?:\s+(?:la|el|los|las|lo))?)\s+)?(?=\S{3})/i, '')
    .replace(/\s+/g, ' ').replace(/[\s,;:–-]+$/, '').trim() || original
  const words = title.split(' ')
  for (let i = 1; i < words.length; i++) {
    const word = bare(words[i]), before = bare(words[i - 1])
    // «Termina estudiar», el aviso de que se acabó: «Terminar de estudiar».
    if (/[aei]r(?:me|se)?$/.test(word) && /^termin(?:a|ar|o)$/.test(before)) { words.splice(i, 0, 'de'); words[i - 1] = words[i - 1].replace(/termin(?:a|ar|o|ó)$/i, found => `${found.slice(0, 6)}ar`); continue }
    // «Ordenar comer», «hermano jugar»: la app los lee como dos cosas pegadas.
    if (orphan.has(word) && !links.has(before) && !/[:;,.–-]$/.test(words[i - 1]) || ['que', 'luego', 'despues'].includes(before) && /^(?:llevar|volver|comer|cenar|almorzar|salir|ir|hacer|tomar|traer|estudiar|trabajar|jugar|leer)$/.test(word)) {
      if (['que', 'luego', 'despues'].includes(before)) words[i - 1] = 'y'
      else words.splice(i, 0, 'y')
      i++
    }
  }
  title = shorten(words.join(' '), most)
  return title ? title[0].toUpperCase() + title.slice(1) : original
}
const minutes = value => {
  const match = String(value || '').trim().match(/^(\d{1,2}):(\d{2})\s*(AM|PM)?$/i)
  return match ? (match[3] ? Number(match[1]) % 12 + (/pm/i.test(match[3]) ? 12 : 0) : Number(match[1])) * 60 + Number(match[2]) : null
}
const twelve = total => { const at = (total + 1440) % 1440, hour = Math.floor(at / 60); return `${hour % 12 || 12}:${String(at % 60).padStart(2, '0')} ${hour < 12 ? 'AM' : 'PM'}` }
/** El número de build de la app de iPhone que llama, o null si es otra cosa. */
export const iosBuild = userAgent => Number(/^Focus\/(\d+)(?:\.\d+)* CFNetwork\//.exec(String(userAgent || ''))?.[1]) || null
/**
 * Las versiones de iPhone hasta la 54 callan si una actividad llega sin avisos. Se
 * le ponen los de la app nueva: diez minutos antes y a la hora, o justo a la hora si
 * era «recuérdame…». Un «una hora antes» que la IA no trajo lo lee esa app sola.
 */
function missingAlerts(event, message, alone) {
  const text = fold(message)
  if (alone && /\b(?:min\w*|h|hs|hrs?|horas?)\s+antes\b/.test(text)) return null
  return event.icon === 'alarm' || alone && /\b(?:recuerd|recorda|acuerd|acorda|avis|alarma|despiert|despert|olvid)/.test(text) ? [0] : [10, 0]
}
// Hasta la build 121, y en la web, un término al día siguiente no se guarda: llega hasta las 23:59.
const pastMidnight = (from, to) => from !== null && to !== null && to <= from
const sameDayEnd = (from, endTime) => !pastMidnight(from, minutes(endTime)) ? endTime : from < 1439 ? '11:59 PM' : null
function clientEvent(event, alertsFor, most, crosses) {
  const from = minutes(event.time)
  const alerts = alertsFor && from !== null && event.reminderOffsets == null ? alertsFor(event) : null
  return { ...event, title: clientEventTitle(event.title, most), ...('endTime' in event ? { endTime: crosses ? event.endTime : sameDayEnd(from, event.endTime) } : {}),
    ...(alerts ? { reminderOffsets: alerts } : {}) }
}
/** Un cambio con un término de la madrugada: la app lo rechazaba entero. */
function clientUpdates(updates, from) {
  if (!updates?.endTime) return updates
  const { endTime, ...rest } = updates, end = sameDayEnd(from, endTime)
  return end ? { ...rest, endTime: end } : rest
}
// Lo mismo que NovaMemoryPrivacy en la app: si aquí pasara algo que ella no guarda, diría que falló.
const secret = /\b(?:contrasenas?|password|pin|cvv|token|tarjeta de credito)\b|\bclaves? (?:privada|secreta)\b|\bclaves?\b[^.\n]{0,30}\d{3,}|(?:\d[ -]?){13,19}/
// Un correo con esto no llega a la IA. «Tu tarjeta de crédito vence el 5» sirve; el número o el código, no.
const code = String.raw`(?:[a-z]-?)?(?:\d{4,8}|\d{3}[ -]\d{3})\b`, otherCode = String.raw`(?!s? (?:postal|de (?:reserva|descuento|pedido|compra|seguimiento|promocion|barras|producto|cliente|area|pais|vuelo|vestimenta|curso|sala)))`
const mailSecret = new RegExp([String.raw`\b(?:contrasenas?|password|passcode|cvv|cvc|token|otp|2fa)\b`, String.raw`\bclaves? (?:privada|secreta|temporal|dinamica|unica|de (?:acceso|internet|un solo uso))\b`, String.raw`\b(?:claves?|pin)\b[^.\n]{0,30}\d{3,}`,
  String.raw`\b(?:codigo|code)s? (?:de )?(?:verificacion|seguridad|autenticacion|autorizacion|acceso|activacion|un solo uso|inicio de sesion)\b`, String.raw`\b(?:verification|security|login|sign-?in|access|one[- ]time) (?:code|pass\w*)\b`,
  String.raw`\b(?:codigo|code)${otherCode}[^.\n\d]{0,30}\b${code}`, String.raw`\b${code}[^.\n]{0,12}\b(?:es|is) (?:tu|su|el|your|the)\b[^.\n]{0,24}\b(?:codigo|code|clave|pin)\b`].join('|'))
// Un número de tarjeta cumple la suma de control; el de seguimiento de un envío, casi nunca.
const isCard = digits => /^[2-6]/.test(digits) && [...digits].reverse().reduce((sum, digit, index) => sum + (index % 2 ? (digit * 2 > 9 ? digit * 2 - 9 : digit * 2) : Number(digit)), 0) % 10 === 0
export const carriesSecret = text => mailSecret.test(fold(text)) || (String(text || '').match(/\b\d{4}([ -]?)\d{4}\1\d{4}\1\d{1,7}\b|\b3\d{3}([ -]?)\d{6}\2\d{5}\b/g) || []).some(number => isCard(number.replace(/\D/g, '')))
// Una alergia no está: lo que se puede comer sirve para proponer, y la persona lo cuenta para eso.
const money = String.raw`\b(?:gan[oa]s?|deb[oe]s?|me pagan|te pagan)\b[^.\n]{0,20}`
const sensitive = new RegExp(String.raw`\b(?:salud|diagnostic\w*|enfermedad\w*|cancer|diabet\w*|asma|asmatic\w*|epilep\w*|hipertens\w*|tdah|autis\w*|vih|embaraz\w*|medicaci\w*|medicament\w*|pastillas?|remedios?|insulina|antidepresiv\w*|psicolog\w*|psiquiatr\w*|terapeutas?|terapia|depresi\w*|ansiedad|sexual\w*|orientacion|religio\w*|catolic\w*|musulman\w*|judi[ao]s?|politic\w*|sueldo|salario|deudas?|credito|prestamo|hipoteca|cuenta bancaria|rut|pasaporte|documento de identidad)\b|${money}\d[\d.]{2,}|${money}\bmil(?:lon(?:es)?)?\b`)
// Lo que estudia o en qué trabaja no es delicado: Focus lo pregunta, y no podía recordar «Estudias psicología».
const trade = /\b(?:salud|psicolog\w*|psiquiatr\w*|terapeutas?|terapia|politic\w*|religio\w*|medicament\w*|credito)\b/g
// «Universidad Católica (equipo)» es fútbol: pidió seguirlo, no cuenta nada delicado de ella.
const isPublicTopic = memory => isTopicKey(memory?.key) && /\((?:equipo|artista|serie|juego|torneo)\)\s*$/.test(fold(memory?.value))
// «Busca una farmacia de turno»: es algo que pidió hacer, no un dato que se guarde de ella.
const isSensitive = memory => isPublicTopic(memory) || isErrandKey(memory?.key) ? false : /^ocupacion/.test(fold(memory?.key)) && /^(?:estudias|trabajas|eres)\b/.test(fold(memory?.value))
  ? sensitive.test(fold(memory.value).replace(trade, '')) : sensitive.test(fold(`${memory?.key} ${memory?.value}`))
const asksToRemember = /^\s*(?:quiero que (?:recuerdes|guardes)|recuerda que|guarda (?:en tu memoria|que)|memoriza)\b/
const canRemember = (memory, message) => {
  return !secret.test(fold(`${memory?.key} ${memory?.value}`)) && (!isSensitive(memory) || asksToRemember.test(fold(message)))
}
// Las dos expresiones de NovaService: anunciar un cambio y preguntar por uno hecho.
const announces = /^(?:(?:listo[,.!]?|ya|hecho[,.!]?|te|lo|la)\s*)*(?:he\s+)?(?:cre[eé]|guard[eé]|agend[eé]|program[eé]|borr[eé]|elimin[eé]|actualic[eé]|complet[eé]|marqu[eé]|mov[ií]|a[nñ]ad[ií]|anot[eé]|dej[eé]|creado|guardado|agendado|eliminado|actualizado)(?![\p{L}\p{N}_])/iu
const asksWhatWasDone = text => /\b(?:guard|agend|anot|cre|borr|elimin|cambi|mov|hic|pus|dej|registr|program|agreg|complet|record)(?:aste|iste)\b|\bqued(?:o|aron)\b|\besta(?:n)? (?:guardad|agendad|anotad|list)/.test(fold(text))
// «Complete the sentence» es un ejercicio de inglés, pero la app lo leía como «completé» y botaba la frase.
const drill = /(^|[.!?\n]\s*)complete(?=\s*:|\s+(?:the|each|these|this|with|using|in)\b)/gi
export function clientText(raw, message, recap = false) {
  const text = typeof raw === 'string' ? raw.replace(drill, '$1Fill in') : raw
  if (!text || recap && asksWhatWasDone(message)) return text
  const parts = String(text).match(/[^.!?\n]+(?:[.!?]+|\n|$)\s*/g) || []
  const kept = parts.filter(part => !announces.test(part.trim()))
  return kept.length === parts.length ? text : kept.join('').trim()
}

/**
 * Última parada antes de contestar. `pending` es la propuesta que la persona tiene
 * abierta: la app solo acepta cambios nuevos si vienen junto con ella.
 */
export function clientSafeAnswer(body, { message = '', pendingProposal = null, pendingReview = null, events = [], tasks = [], quietApp = false, iosBuild = null, clientNow = null, clientTimezone = null, movedBlocks = null, history = [], alerts = null } = {}) {
  if (body.proposalDecision) return body
  const recap = body.mode === 'chat_only'
  const received = [...body.actions || [], ...body.proposed_actions || []]
  const alone = received.filter(action => action.event).length === 1, crosses = iosBuild >= 122
  // «Dejar lista la opción vegetariana, marinar la carne y cortar las papas» perdía las papas: desde la 55 cabe entero.
  const most = iosBuild >= 55 ? 100 : 60
  // Una sola cosa nueva sin avisos: la app lee «una hora antes» del mensaje, también cuando ya se usó para calcular su hora.
  const counted = event => alone ? countedLead(event, { message, history, items: [...events, ...tasks], alerts, others: received }) : null
  const alertsFor = event => counted(event) || (quietApp ? missingAlerts(event, message, alone) : null)
  const startOf = action => minutes(action.event?.time ?? action.updates?.time ?? String(events.find(event => event?.id === action.id)?.time || '').split(/\s+-\s+/)[0])
  const actions = received.filter(action => action.type !== 'save_memory' || canRemember(action.memory, message)).map(action =>
    ['add_event', 'add_recurring_event'].includes(action.type) ? { ...action, event: clientEvent(action.event, alertsFor, most, crosses) }
      : action.type === 'edit_event' && !crosses ? { ...action, updates: clientUpdates(action.updates, startOf(action)) }
      : action.type === 'add_task' ? { ...action, task: { ...action.task, label: shorten(action.task.label, 80) } }
      // La app no lee un olvido sin su texto: contestaba «No pude guardarlo: todavía no puedo hacerlo».
      : action.type === 'forget_memory' ? { ...action, memory: { ...action.memory, value: action.memory?.value || action.memory?.key } } : action)
  if (!received.length) {
    const reply = clientText(body.reply, message, recap)
    return reply === body.reply ? body : { ...body, reply: reply || 'Esto todavía no está en tu agenda. ¿Qué quieres que agende o anote?' }
  }
  // Verla cortada a las 23:59 sin explicación parece un error.
  const cut = !crosses && received.some(action => { const to = minutes(action.event?.endTime ?? action.updates?.endTime); return to > 30 && pastMidnight(startOf(action), to) })
  const told = clientText(body.follow_up_question, message), short = cut && !/23:59/.test(told || '') ? 'Por ahora una actividad llega hasta las 23:59 de su día.' : null
  // Con una pregunta al final, el aviso va antes: lo último que se lee es lo que hay que contestar.
  const followUp = (/\?\s*$/.test(told || '') ? [short, told] : [told, short]).filter(Boolean).join(' ') || null
  if (!actions.length) return { ...body, actions: [], proposed_actions: [], execution_pending: false, mode: 'chat_only', shouldAskUser: false,
    reply: followUp || 'Es un dato delicado, así que solo lo recuerdo si me lo pides. Escribe «recuerda que…» y lo tendré presente.', follow_up_question: null }
  const proposed = body.mode === 'proposal'
  const open = pendingReview?.id || pendingProposal?.id
  if (!open || body.replacesProposalId) return { ...body, follow_up_question: followUp, actions: proposed ? [] : actions, proposed_actions: proposed ? actions : [] }
  // Hay una propuesta en pantalla y la persona pidió otra cosa: se suma a ella.
  const days = new Set(actions.map(action => action.event?.date || action.task?.date).filter(Boolean)), date = days.size === 1 ? [...days][0] : null
  // Lo que se lee en pantalla no dice su aviso ni su lugar: si vino entera, vale la propuesta.
  const isWhole = !!pendingProposal && !pendingProposal.tasks?.length && (!pendingReview || pendingProposal.actions.length === pendingReview.actionLabels.length)
  const before1 = isWhole ? pendingProposal.actions : draftsFromLabels(pendingReview?.actionLabels, { events, tasks, date }) || pendingProposal?.actions
  // El bloque que la IA corrió porque a esa hora hay otra cosa: queda en su lugar nuevo, con su misma duración.
  const slots = before1 && movedBlocks?.length ? before1.filter(action => action.type === 'add_event') : [], to = slots.length ? replacedBy(slots.map(action => action.event), movedBlocks, message, clientNow ? buildDateContext(clientNow, clientTimezone) : {}) : []
  const placed = slots.map((action, index) => { const now = movedBlocks?.[to[index]], from = minutes(action.event.time), end = minutes(action.event.endTime), start = now ? minutes(now.time) : null
    return now && start !== null ? { was: action, now: { ...action, event: { ...action.event, date: now.date, time: twelve(start), ...(from !== null && end !== null ? { endTime: twelve((start + (end - from + 1440) % 1440) % 1440) } : {}) } } } : null }).filter(Boolean)
  const drafts = before1 && before1.map(action => placed.find(({ was }) => was === action)?.now || action)
  if (!drafts) return { ...body, actions: [], proposed_actions: [], execution_pending: false, mode: 'clarification', shouldAskUser: true, follow_up_question: null,
    reply: 'Tienes una propuesta sin responder. Pulsa Aplicar o descártala, y seguimos con esto.' }
  const nameOf = action => action.event ? fold(action.event.title) : action.task ? `tarea ${fold(action.task.label)}` : action.id
  const named = new Set(actions.filter(action => action.event || action.task || action.id).map(nameOf))
  // Los bloques sueltos se comparan uno por uno: «el de mate del jueves a las 18» corre ese, y los otros dos de mate se
  // iban con él. Lo que se repite, las tareas y los cambios, por su nombre.
  const single = action => action.type === 'add_event', fresh = actions.filter(single), blocks = drafts.filter(single), context = clientNow ? buildDateContext(clientNow, clientTimezone) : {}
  const saved = [...events, ...tasks].map(item => ({ id: item?.id, title: item?.title || item?.label, done: item?.done || item?.completed || item?.cancelled })), titleOf = action => action.event?.title || action.task?.label || saved.find(item => item.id === action.id)?.title, others = saved.map(item => item.title).concat(actions.map(action => action.event?.title || action.task?.label || action.updates?.title))
  // «Estudiar mejor a las 8 y quita el yoga de hoy»: ese «quita» no es de la propuesta.
  const about = aboutPlan(message, drafts.map(titleOf), saved).own
  const out = wantedOut(blocks.map(action => action.event), about, context, others), byName = !out.size && trims.test(fold(about))
  const by = byName ? [] : replacedBy(blocks.map(action => action.event), fresh.map(action => action.event), about, context)
  const loose = new Set(actions.filter(action => !single(action) && (action.event || action.task || action.id)).map(nameOf))
  const newer = draft => { const at = single(draft) ? by[blocks.indexOf(draft)] : null; return Number.isInteger(at) ? fresh[at] : null }
  const waiting = drafts.filter(action => !newer(action) && !out.has(action.event) && !(single(action) && !byName ? loose : named).has(nameOf(action)))
    .map(action => action.event ? { ...action, event: { section: 'evening', icon: 'event', ...action.event } } : action)
  // «No, el jueves tengo médico a las 6»: lo que contó ocupa la hora del bloque que no quería. No quedan los dos.
  const spanOf = event => { const from = minutes(event.time), to = minutes(event.endTime); return from === null ? null : [from, to === null || to === from ? from + 1 : to > from ? to : to + 1440] }
  const meets = (a, b) => { const mine = spanOf(a), other = spanOf(b); return a.date === b.date && !!mine && !!other && mine[0] < other[1] && other[0] < mine[1] }
  const crossed = /^\W*(?:no|nop|nah)(?:\s*[,.;!]|\s+(?=(?:el|la|hoy|ma[ñn]ana|pasado|tengo|tenemos|hay|es|ese|esa|a|porque|lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)(?![\p{L}])))/iu.test(message)
    ? waiting.filter(action => single(action) && fresh.some(({ event }) => event.icon !== 'alarm' && meets(event, action.event))) : []
  for (const action of crossed) waiting.splice(waiting.indexOf(action), 1)
  const clock = value => { const at = minutes(value); return `${String(Math.floor(at / 60)).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}` }
  const shifted = placed.map(({ was, now }) => { const by1 = fresh.find(({ event }) => meets(event, was.event)); return `«${was.event.title}» queda ${dayWords(now.event.date, context)} a las ${clock(now.event.time)}${by1 ? `, porque ${now.event.date === was.event.date ? '' : `${dayWords(was.event.date, context)} `}a las ${clock(was.event.time)} tienes «${by1.event.title}»` : ''}.` }).slice(0, 3).join(' ') || null
  const leaves = shifted || crossed.length ? [shifted, crossed.length ? `«${crossed[0].event.title}» queda fuera: a esa hora tienes «${fresh.find(({ event }) => meets(event, crossed[0].event)).event.title}».` : null].filter(Boolean).join(' ') : null
  // El bloque que se corre conserva su aviso, su lugar y su detalle, y dura lo mismo que antes.
  for (const draft of drafts) { const now = newer(draft); if (now) now.event = { ...now.event, ...keepsExtras(draft.event, now.event, about) } }
  const lasting = drafts.map(draft => [newer(draft), draft.event]).filter(([action, before]) => action && !action.event.endTime && before?.endTime && minutes(before.time) !== null && minutes(before.endTime) !== null)
  const until = action => { const before = lasting.find(([other]) => other === action)?.[1]; return before ? twelve(minutes(action.event.time) + (minutes(before.endTime) - minutes(before.time) + 1440) % 1440) : null }
  // «Agrega uno de inglés el lunes a las 17»: dura lo mismo que los demás, si todos duran igual.
  const lengths = blocks.map(({ event }) => event.endTime && minutes(event.time) !== null && minutes(event.endTime) !== null ? (minutes(event.endTime) - minutes(event.time) + 1440) % 1440 : 0)
  const another = blocks.length > 1 && lengths[0] > 0 && new Set(lengths).size === 1 && /\b(?:un[oa]?|otr[oa])(?: (?:bloque|sesion|clase|rato|repaso|turno))? (?:mas )?(?:de|para)\b|\b(?:un[oa]? mas|otr[oa] (?:bloque|sesion|clase|repaso|turno))\b/.test(fold(message))
  const alike = action => another && !action.event.endTime && action.event.icon !== 'alarm' && minutes(action.event.time) !== null ? twelve((minutes(action.event.time) + lengths[0]) % 1440) : null
  // «El café mejor a las 7», y en pantalla iba al miércoles: cambia la hora y sigue siendo el miércoles.
  const had = new Map(drafts.filter(action => action.updates).map(action => [`${action.type} ${action.id}`, action.updates]))
  const adjusted = actions.map(action => { const before = action.updates && had.get(`${action.type} ${action.id}`), end = single(action) ? until(action) || alike(action) : null
    return before ? { ...action, updates: { ...before, ...action.updates } } : end ? { ...action, event: { ...action.event, endTime: end } } : action })
  // Cada uno en su lugar, por día y hora.
  const when = action => action.event && !action.recurrence ? `${action.event.date} ${String(minutes(action.event.time) ?? 0).padStart(4, '0')}` : null
  const together = [...waiting, ...adjusted].slice(0, NOVA_MAX_ACTIONS), moved = drafts.some(newer)
  if (moved && together.every(when)) together.sort((a, b) => when(a) < when(b) ? -1 : when(a) > when(b) ? 1 : 0)
  const outside = waiting.length + actions.length - together.length
  // «No. Tengo médico mañana a las 9»: ese «no» puede ser un rechazo o solo el motivo. Lo anterior sigue, y se dice cómo sacarlo.
  const kept = !moved && !leaves && /^\W*(?:no|nop|nah)\s*[,.;!]/i.test(message) && waiting.length === 1 && waiting[0].event ? stillThere(titleOf(waiting[0])) : null
  const id = String(received.find(action => action.actionId)?.actionId || '').split(':')[0]
  return { ...body, reply: 'Revisa estos cambios antes de aplicarlos.', mode: 'proposal', actions: [], execution_pending: true, replacesProposalId: open,
    proposed_actions: together.map((action, index) => id ? { ...action, actionId: `${id}:${index}` } : action),
    follow_up_question: outside ? `Lo sumé a la propuesta que tenías abierta, pero ${outside === 1 ? 'quedó 1 cambio' : `quedaron ${outside} cambios`} fuera. Aplícala y repíteme lo que falta.`
      : leaves || kept ? [leaves || kept, followUp].filter(Boolean).join(' ') : followUp || (moved && waiting.length ? `Ajusté eso${actions.length > drafts.filter(newer).length ? ' y sumé lo nuevo' : ''} en la propuesta; lo demás sigue igual.` : waiting.length ? 'Lo sumé a la propuesta que tenías abierta.' : null) }
}
