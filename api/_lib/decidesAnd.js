// «Aplícala y anota comprar leche», «no, gracias. ¿Qué tengo mañana?»: con una propuesta en pantalla, la contesta y además pide o pregunta
// otra cosa. Focus volvía a preguntar «¿aplicar o descartar?», perdía lo nuevo sin decirlo, o lo sumaba justo a lo que había rechazado.
// Aquí se separa lo que decide de lo demás: la IA lee lo demás como un mensaje cualquiera, y al contestar se junta con la propuesta.
import { isAsking, isTelling } from './askedApart.js'
import { daysNamed } from './dayAsked.js'
import { names } from './doneAsk.js'
import { clockMentions, clockRanges } from './novaCaptureEvidence.js'
import { answeredTo } from './lastSaid.js'
import { leftOut, partsOf, stems } from './leftOut.js'
import { clashNote } from './novaContract.js'
import { NOVA_MAX_ACTIONS, labelKey, openDrafts, permitsProposalDecision } from './novaPendingReview.js'
import { startsOver } from './partOfReview.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()
const bare = text => norm(text).replace(/[¡!¿?.,;:"«»()]+/g, ' ').replace(/\s+/g, ' ').trim()
/** «No», «no, gracias», «mejor no», «descártala», «no me sirve»: rechaza la propuesta. «Déjalo así» solo, no se sabe. */
const NO = /^(?:(?:ya|ok|okay|bueno|oye|pucha|uy|ah|perdon|entonces|mejor|ahora|por ahora|todavia|focus) )*(?:no|nop|nah|paso|descart[a-z]*|olvid[a-z]*l[oa]s?|olvida (?:eso|todo|lo anterior|(?:la|esa) propuesta))(?: (?:no|gracias|muchas gracias|por ahora|ahora|todavia|mejor|nomas|no mas|asi|entonces|porfa|por favor|eso|todo|todo eso|lo anterior|(?:la|esa) propuesta|l[oa]s? (?:quiero|necesito|apliques?|guardes?|agendes?|hagas?|pongas?)|quiero(?: eso)?|me (?:sirve|gusta|tinca|acomoda|convence)|hace falta|es necesario|dej[a-z]*l[oa]s?|olvid[a-z]*l[oa]s?|descart[a-z]*l[oa]s?))*$/
/** Habla de la propuesta con sus palabras: vale aunque lo último que se dijo fuera otra cosa. Un «sí» o un «ya» sueltos pueden ser una muletilla. */
const FIRM = { confirm: /\b(?:apli(?:c|qu)|confirm)|\bpropuesta\b/, discard: /\bdescart|\bpropuesta\b/ }
/** «No, el lunes tengo médico a las 10» puede ser la razón para correrla; «no, gracias» la deja fuera. */
const CLEAR_NO = /\b(?:descart|olvid|gracias|paso|propuesta)|\bmejor no\b|\bno (?:l[oa]s? |me |quiero|hace|es )/
/** «Dale anota comprar leche», sin coma: después de un sí viene una orden. */
const ORDER = /^(?:anota|agenda|apunta|agrega|crea|avisa|recuerda|acuerda|despierta|programa|pon|mueve|cambia|cancela|borra|elimina|quita|pasa|corre|marca)(?:me|le)?$/
const yes = text => permitsProposalDecision(text, 'confirm'), no = text => NO.test(bare(text))
/** «Anota comprar leche y aplica la propuesta», «… APLICAR»: la decisión va al final. Un «ya» o un «sí» al final no decide nada. */
const DECIDES = '(?:apl[ií](?:ca(?:r|me|l[oa]s?)?|que)|conf[ií]rm(?:a(?:r|l[oa]s?)?|o)|desc[aá]rt(?:a(?:r|l[oa]s?)?|o|e))(?!\\p{L})'
const TAIL = new RegExp(`(?:[.,;:!?\\n]\\s*|\\s(?:y|e)\\s+)((?:(?:ya|ok|dale|s[ií]|porfa|por favor|ahora|despu[eé]s|luego|tambi[eé]n|entonces)[\\s,]+)*(?:${DECIDES}|guarda(?= la propuesta| lo anterior| lo de antes))(?:\\s+(?:(?:la|esa) propuesta|tod[oa]s?|eso|esos cambios|los cambios|lo anterior|lo de antes|nom[aá]s|no m[aá]s|porfa|por favor|${DECIDES}))*)[.!\\s]*$`, 'iu')
const LEAD = /^(?:[\s,.;:!]+|(?:y|e|además|ademas|también|tambien|de paso|aparte|otra cosa|entonces|ahora|luego|porfa|por favor|nom[aá]s|no m[aá]s|altiro|al tiro|focus|oye)(?=[\s,.:]))+/i
/** «Pero a las 6», «menos el jueves», «otro igual el sábado»: habla de la propuesta. «Mejor el viernes» también; «mejor compro el pan mañana», no. */
const ABOUT_IT = /^(?:pero|aunque|menos|sin|excepto|salvo|que (?:sea|sean|quede|queden|dure|duren|empiece|empiecen|parta|termine|terminen|vaya|vayan))\b|\b(?:otr[oa]s?|mism[oa]s?|es[aeo]s?|igual|propuesta|bloques?|lo demas|el resto|l[oa]s demas|solo|solamente|unicamente|mas (?:cort[oa]s?|larg[oa]s?|tarde|tardecito|temprano|tempranito|rato|tiempo))\b/
/** «¿Y si la dejamos para el viernes?», «¿puedes pasarla a la tarde?»: le cambiaría algo a la propuesta. */
const CHANGES = /\by si\b|\b(?:lo|la|los|las) (?:pas|dej|mov|muev|cambi|pong|pon|pus|corr|junt|adelant|atras|acort|alarg|part|quit|borr)[a-z]*|\b(?:pas|dej|cambi|junt|adelant|atras|acort|alarg|quit|borr|mov|pon|corr|hac|part)(?:ar|er|ir)l[oa]s?\b/
/** «¿Qué tengo mañana?»: de la agenda. «¿Cuándo podría ser?», sola, sigue hablando de la propuesta. */
const AGENDA = /\b(?:que|cuant[oa]s?|cual(?:es)?|como|cuando|donde|a que hora) (?:(?:cosas?|mas|otra cosa|eventos?|actividades|reuniones|pendientes|tareas|me|se|nos|ya) )*(?:tengo|tenemos|hay|quedan?|tocan?|faltan?|viene|sigue|estoy|estamos|ando)\b|\btengo algo\b|\bestoy libre\b/
const LIGHT = /^(?:podri|puede|puedo|seria|recom|acons|sugie|convi|opina|crees|piens|parec|cual|cuant|sabes)/
/** «No, agéndame oculista el jueves a las 10», «no, mueve el yoga a las 8»: deja la propuesta y pide otra cosa. */
const ORDERED = /^(?:(?:por favor|porfa|mejor) )*(?:anota|agenda|apunta|agrega|crea|recuerda|acuerda|despierta|programa|avisa|mueve|pasa|cambia|corre|adelanta|atrasa|posterga|reagenda|cancela|borra|elimina|quita|saca|marca|pon)(?:me|nos|le)?\b/
/** «Ya», «bueno», «listo», al empezar, puede ser solo una muletilla. */
const PLAIN_YES = /\b(?:sip?o?|dale|aplic[a-z]*|confirm[a-z]*|hazlo|hagamoslo|de acuerdo|perfecto|genial|obvio|claro|por supuesto|me (?:gusta|tinca|sirve))\b|\b(?:agend|anot|guard|cre|program)[a-z]*l[oa]s?\b/
/** «Así me organizo mejor», «me sirve», «nos vemos»: no pide nada más. */
const COMMENT = /^(?:asi (?:me|nos|queda|esta|es|todo)\b|me (?:sirve|gusta|encanta|parece|tinca|acomoda|queda (?:bien|perfecto|super))\b|(?:esta|queda|quedo|se ve) (?:super |muy |todo )?(?:bien|perfect[oa]|genial|buen[oa]|bacan)\b|(?:muy |super )?(?:bien|buena|buen[oa] idea|perfecto|genial|excelente|bacan)\b|que (?:bien|buen[oa]|rico|genial)\b|(?:muchas |mil )?gracias\b|te pasaste\b|eres (?:un|una|el|la|lo)\b|ja(?:ja)+|nos vemos\b|chao\b|buenas noches\b|hasta (?:manana|luego)\b|que descanses\b|despues (?:veo|vemos|te (?:digo|cuento))\b)/
/** «Hazme un plan para el domingo», «busca pasajes a Valdivia»: pide algo entero, que no es de la propuesta. */
const ELSE = /^(?:haz(?:me|nos)?|ayudame|organizame|ordename|planificame|armame|preparame|busca(?:me)?|investiga(?:me)?|averigua(?:me)?|dime|cuentame|muestrame|explicame|recomiendame|sugiereme|recuerda que|acuerdate (?:de )?que|quiero|quisiera|necesito|me gustaria|me falta|tengo que|(?:me |nos )?(?:puedes|podrias|ayudas))\b/
/** «El jueves salgo a las 6»: puede ser la razón para correr la propuesta. */
const TELLS = /(?:^| )(?:salgo|salimos|entro|entramos|llego|llegamos|vuelvo|volvemos|trabajo hasta|termino|terminamos|estoy|estamos|ando|andamos|puedo|podemos|alcanzo|quedo|quede)\b/
const HAS_DATE = /\d|\b(?:hoy|manana|pasado|lunes|martes|miercoles|jueves|viernes|sabado|domingo|tarde|noche|mediodia|semana|mes|antes|despues)\b/

/** La decisión al principio, y desde dónde sigue el mensaje. */
function opening(text) {
  const words = [...text.matchAll(/\S+/g)].slice(0, 14)
  let found = null
  for (const [index, word] of words.entries()) {
    // «Aplícala, así me organizo mejor»: ese «así» ya es de lo que sigue.
    const end = word.index + word[0].length, head = text.slice(0, end), next = words[index + 1]?.[0], decision = yes(head) ? 'confirm' : no(head) ? 'discard' : null, more = bare(text.slice(found?.head.length || 0, end))
    if (!decision || !next) continue
    // «Ya compré el pan», «listo el pan», «sí o sí»: sin una coma, un punto o un «y», ese «ya» es de la frase.
    if (/[.,;:!\n]["»)]*$/.test(word[0]) || /^(?:y|e|además|ademas|también|tambien)[,:]?$/i.test(next) || ORDER.test(bare(next)) && !/^(?:ya|no)$/.test(bare(head))
      // «No quiero estudiar después de las 8», «mejor no estudiar el jueves»: sin nada en medio, ese «no» es de la frase.
      || (decision === 'confirm' ? FIRM.confirm : /(?:\bgracias|\bdescart[a-z]*|\bolvid[a-z]*l[oa]s?|\bpropuesta)$/).test(more) && !/^(?:que|el|la|los|las|con|para|pa|en|a|al|de|del|si|cuando|por|porque|todo|todos|todas|solo)$/i.test(next)) found = { decision, head, rest: text.slice(end) }
  }
  return found
}
function closing(text) {
  const match = text.match(TAIL)
  return match?.index ? { decision: /desc[aá]rt/i.test(match[1]) ? 'discard' : 'confirm', head: `${match[1]} propuesta`, rest: text.slice(0, match.index) } : null
}
const nameOf = label => labelKey(label)?.name || bare(String(label).replace(/^[^:]{1,24}: /, '').split(' · ')[0])
/**
 * `{ decision, rest, asks, isPlain }`: qué decide de la propuesta abierta, y lo demás tal como lo escribió. `asks`: 'request', 'question', 'comment' (no pide
 * nada más) o 'aside' (parece que no: vale si la IA tampoco trae ningún cambio). `null` si solo contesta, si lo demás habla de la propuesta, o si no se ve claro: ahí la
 * IA lee todo, con la propuesta a la vista.
 */
export function decidesAnd({ message, history = [], pendingReview = null, pendingProposal = null, events = [], tasks = [] } = {}, today = null) {
  const text = String(message || '').trim(), labels = pendingReview?.actionLabels || []
  if (!(pendingReview || pendingProposal) || !text || text.length > 1500 || yes(text) || no(text)) return null
  const items = [...events, ...tasks].map(item => ({ title: item?.title || item?.label, done: item?.done || item?.completed || item?.cancelled })), last = history.findLast(item => item?.role === 'assistant')?.content || ''
  const over = startsOver(text, history)
  if (over) return { decision: 'discard', rest: over, asks: 'request', isPlain: true }
  // «¿A qué hora es el médico?» → «a las 5»: sigue con lo nuevo; la propuesta ya la había aceptado.
  const index = /\?\s*$/.test(history.at(-1)?.content || '') ? answeredTo(history) : -1, earlier = index >= 0 ? decidesAnd({ message: history[index].content, history: history.slice(0, index), pendingReview, pendingProposal, events, tasks }, today) : null
  if (earlier?.asks === 'request' && !yes(text) && !no(text)) return { ...earlier, rest: text }
  const found = opening(text) || closing(text)
  if (!found) return null
  const { decision, head } = found, firm = FIRM[decision].test(bare(head)), rest = found.rest.replace(LEAD, '').trim(), said = norm(rest), isPlain = decision === 'discard' || PLAIN_YES.test(bare(head))
  // Un «sí» suelto contesta lo último que se dijo: solo cuenta si fue la propuesta.
  if (!said || !firm && !/\bpropuesta\b|\bantes de (?:aplicar|guardar)/.test(norm(last))) return null
  if (COMMENT.test(said) && !HAS_DATE.test(said) && !/[?¿]/.test(rest) && said.length <= 80) return { decision, rest, asks: 'comment', isPlain }
  const ours = labels.map(nameOf), isNamed = items.some(item => item.title && !item.done && !ours.some(name => name === bare(item.title)) && names(item.title, said))
  if (ABOUT_IT.test(said) || /^mejor\b/.test(said) && !isNamed || ours.some(name => name && names(name, said))) return null
  // «Despiértame mañana a las 7», «yoga los lunes a las 7 hasta marzo»: dice qué y a qué hora. «Con Leo a las 6» le agrega algo a la propuesta.
  const timed = !/^(?:con|en|al?|del?|para|pa|desde|hasta|por|durante|junto|como|tipo)\b/.test(said) && (stems(said).length > 0 || /\b(?:despiert|alarma)/.test(said)) && clockMentions(rest).length + clockRanges(rest).length > 0 && (decision === 'discard' || !TELLS.test(said)) && !/[?¿]/.test(rest)
  // «Aplícala y avísame cuando tenga que salir al dentista»: el dentista ya estaba en la agenda, no en la propuesta.
  const wanted = leftOut(rest, { items, least: 1 }) || timed || isNamed && ORDERED.test(bare(rest)), sentences = rest.match(/¿[^?]*\??|[^.!?\n]+[.!?\n]*/g) || []
  if (decision === 'discard' && HAS_DATE.test(said) && !CLEAR_NO.test(bare(head)) && !(ORDERED.test(bare(rest)) && (stems(said).length > 0 || /\bdespiert/.test(said)))
    && !orders(rest, items) && sameDay(rest, { pendingReview, pendingProposal, events, tasks }, today)) return null
  const changes = !isNamed && CHANGES.test(said)
  if (!changes && (wanted || ELSE.test(bare(rest)) && stems(said).length > 0 && said.split(' ').length > 2)) return { decision, rest, asks: 'request', isPlain }
  const all = sentences.filter(part => /\p{L}/u.test(part)), about = changes || !isNamed && (!AGENDA.test(bare(rest)) && !stems(said).some(stem => !LIGHT.test(stem)))
  if (all.some(isAsking)) return all.every(part => isAsking(part) || isTelling(part)) && !about ? { decision, rest, asks: 'question', isPlain } : null
  return all.length && all.every(isTelling) && !HAS_DATE.test(said) && !/\b(?:no|mas|menos)\b/.test(said) && said.length <= 120 ? { decision, rest, asks: 'aside', isPlain } : null
}
/** «No. Tarea: llamar al banco mañana», «no. Ya compré el pan, y recuérdame mañana pagar la luz», «no. Lo del pan pásalo a mañana»: pide algo, no da la razón. */
function orders(rest, items) {
  const asks = (part, index) => { const said = bare(part.text); return (ORDERED.test(said) || /^(?:tarea|recordatorio|nota|evento|pendiente)\b/.test(said)) && (!index || !!leftOut(part.text, { items, least: 1 })) }
  return partsOf(rest).some((part, index) => stems(part.text).length > 0 && (asks(part, index) || (CHANGES.test(norm(part.text)) || /\b(?:pas|muev|cambi|corr|dej|adelant|atras|posterg|pon|borr|quit|elimin|cancel)[a-z]*l[oa]s?\b/.test(norm(part.text))) && items.some(item => item.title && !item.done && names(item.title, norm(part.text)))))
}
/** ¿Hay algo más que contestar? Con un comentario, la decisión es todo. */
const hasMore = also => ['request', 'question'].includes(also?.asks)

/** Para la IA: la propuesta ya está contestada, y el mensaje trae solo lo demás. */
export const decidedNote = also => hasMore(also) ? ` La propuesta anterior ya la ${also.decision === 'confirm' ? 'aceptó' : 'descartó'}: no la repitas ni preguntes por ella. Contesta solo lo que dice ahora.` : ''

const minutes = value => { const at = String(value || '').match(/^(\d{1,2}):(\d{2})\s*([AP])?/i); return at ? (Number(at[1]) % 12 + (at[3] ? /p/i.test(at[3]) ? 12 : 0 : Number(at[1]) >= 12 ? 12 : 0)) * 60 + Number(at[2]) : null }
/** «Aplícala. ¿Qué tengo el jueves?»: contesta con lo que acaba de aceptar ya puesto. */
export function withAccepted(body, { today = null } = {}) {
  const drafts = openDrafts(body, { today }) || [], gone = new Set(drafts.filter(action => /^delete_/.test(action.type)).map(action => action.id)), changed = new Map(drafts.filter(action => action.updates).map(action => [action.id, action.updates]))
  const moved = item => changed.has(item.id) ? { ...item, ...changed.get(item.id) } : item
  return { events: [...(body.events || []).filter(event => !gone.has(event.id)).map(moved), ...drafts.filter(action => action.event && minutes(action.event.time) !== null).map((action, index) => ({ id: `aceptado-${index}`, ...action.event }))],
    tasks: [...(body.tasks || []).filter(task => !gone.has(task.id) && !drafts.some(action => action.type === 'complete_task' && action.id === task.id)).map(moved), ...drafts.filter(action => action.task).map((action, index) => ({ id: `aceptada-${index}`, label: action.task.label, date: action.task.date || null, done: false, priority: 'Media' }))] }
}

/** «No, el jueves tengo médico a las 6», a algo del jueves: puede ser la razón para correrlo. De otro día, es otra cosa. Sin saberlo, sí. */
function sameDay(text, body, today) {
  const drafts = today ? openDrafts(body, { today }) : null, saved = [...body.events, ...body.tasks], said = norm(text), itsDays = action => [action.event?.date, action.updates?.date, action.task?.date, saved.find(item => item?.id === action.id)?.date].filter(Boolean)
  if (!drafts || drafts.some(action => action.recurrence || !itsDays(action).length)) return true
  const spoken = daysNamed(text, [], today), named = saved.filter(item => item?.date && !item.done && names(item.title || item.label || '', said)).map(item => item.date)
  return (spoken.length ? spoken : named.length ? named : [today]).some(day => drafts.some(action => itsDays(action).includes(day)))
}
const HOW = { confirm: 'Para guardar la propuesta, toca Aplicar.', discard: 'Si ya no quieres la propuesta, toca Descartar.' }
/** De qué habla un cambio, para no mandarlo dos veces. */
const called = action => action.id || bare(action.event?.title || action.task?.label)
/** Lo que ya está en la propuesta: sus nombres y lo que cambia. La IA lo ve en la conversación y a veces lo repite junto con lo nuevo. */
const inOpen = (sent, open) => new Set([...(open || []).map(called), ...(sent.pendingReview?.actionLabels || []).map(nameOf)].filter(Boolean))
export function withoutRepeats(payload, sent, also, today) {
  if (!hasMore(also) || !Array.isArray(payload?.actions)) return payload
  const known = inOpen(sent, openDrafts(sent, { today })), left = payload.actions.filter(action => !known.has(action?.targetEventId || action?.targetTaskId || bare(action?.title)))
  return left.length && left.length < payload.actions.length ? { ...payload, actions: left } : payload
}
const joined = parts => parts.filter(Boolean).join(' ')
/** La app aplica o descarta, y en la misma respuesta recibe lo demás. */
export const decidesNow = (body, also) => body?.decidesAndMore === true && hasMore(also) && also.isPlain
/** Lo que lee la IA cuando el mensaje trae algo más: solo eso. */
export const withoutDecision = (body, also, today) => hasMore(also) ? { ...body, ...(also.decision === 'confirm' && also.asks === 'question' ? withAccepted(body, { today }) : {}), message: also.rest, pendingReview: null, pendingProposal: null, also } : { ...body, also }
/** Lo que contestó Focus a lo demás, junto con la propuesta. `sent`: el mensaje como llegó, con la propuesta abierta. */
export function joinsDecision(answer, sent, also, context = {}) {
  const id = sent.pendingReview?.id || sent.pendingProposal?.id
  if (!id || !hasMore(also) || answer.proposalDecision) return answer
  // Lo repetido quedaba dos veces, o volvía lo que acababa de rechazar.
  const open = openDrafts(sent, { today: context.todayISO }), known = inOpen(sent, open), isNew = action => !known.has(called(action))
  const given = [...(answer.actions || []), ...(answer.proposed_actions || [])], fresh = given.filter(isNew)
  const unread = given.length ? !fresh.length : answer.validation?.ok === false && !/\?\s*$/.test(answer.reply || ''), missed = also.rest.replace(/[«»]/g, '').slice(0, 200)
  // «Aplícala y agéndame médico el jueves a las 6», con la propuesta a esa misma hora.
  const clash = also.decision === 'confirm' && context.todayISO ? clashNote(fresh, (open || []).filter(action => action.event).map(action => action.event), context) : null
  const asked = answer.follow_up_question, telling = parts => joined(/\?\s*$/.test(asked || '') ? [...parts, asked] : [asked, ...parts]) || null
  if (decidesNow(sent, also)) return unread ? { ...answer, actions: [], proposed_actions: [], execution_pending: false, mode: 'chat_only', shouldAskUser: false, confidence: 0.9, follow_up_question: null, reply: `Me faltó esto: «${missed}». Dímelo de nuevo y lo hago.`, validation: { ok: true, issues: [] }, proposalDecision: { id, decision: also.decision } } : { ...answer, follow_up_question: telling([clash]), actions: (answer.actions || []).filter(isNew), proposed_actions: (answer.proposed_actions || []).filter(isNew), proposalDecision: { id, decision: also.decision } }
  const drafts = also.decision === 'discard' ? [] : open
  // No se pudo leer lo nuevo, o no cabe con lo que ya había: se dice qué hacer, y qué faltó.
  if (unread || fresh.length && (!drafts || drafts.length + fresh.length > NOVA_MAX_ACTIONS)) return { ...answer, actions: [], proposed_actions: [], execution_pending: false, mode: 'clarification', shouldAskUser: true, confidence: Math.max(0.9, Number(answer.confidence) || 0), follow_up_question: null, replacesProposalId: undefined,
    reply: `${HOW[also.decision]} Después dime de nuevo esto y lo hago: «${missed}».` }
  if (!fresh.length) {
    // La pregunta que falta contestar queda al final.
    const reply = String(answer.reply || ''), how = HOW[also.decision]
    return !reply || reply.includes(how) ? answer : { ...answer, reply: /\?\s*$/.test(reply) ? joined([how, reply]) : joined([reply, how]) }
  }
  const request = String(fresh.find(action => action.actionId)?.actionId || '').split(':')[0], told = also.decision === 'discard' ? 'Lo anterior queda fuera.' : 'Sumé lo nuevo a la propuesta: con Aplicar queda todo.'
  return { ...answer, reply: 'Revisa estos cambios antes de aplicarlos.', mode: 'proposal', actions: [], execution_pending: true, shouldAskUser: false, confidence: Math.max(0.9, Number(answer.confidence) || 0), replacesProposalId: id,
    proposed_actions: [...drafts, ...fresh].map((action, index) => request ? { ...action, actionId: `${request}:${index}` } : action), follow_up_question: joined([told, telling([clash])]), validation: { ok: true, issues: [] } }
}
