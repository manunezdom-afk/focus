// «Dale, pero solo lo del café», «todo menos la clase de yoga», «descarta eso y agéndame el dentista»: con una propuesta en
// pantalla, se queda con una parte o empieza de nuevo. La app aplica o descarta el lote entero, así que lo que eligió vuelve
// como una propuesta nueva que reemplaza a la abierta. Antes le preguntaba «¿quieres aplicar o descartar?» una y otra vez.
import { clockMentions, explicitClockEvidence } from './novaCaptureEvidence.js'
import { draftsFromLabels, labelKey, proposalFromReview } from './novaPendingReview.js'
import { sanitizePendingProposal } from './novaPendingProposal.js'
import { answeredTo } from './lastSaid.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()
const common = new Set(['para', 'con', 'por', 'del', 'las', 'los', 'una', 'uno', 'que', 'mis', 'tus', 'sus', 'este', 'esta', 'cada', 'como', 'desde', 'hasta'])
const wordsOf = name => name.split(' ').filter(word => word.length > 2 && !common.has(word))
const escaped = word => word.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
const spoken = word => new RegExp(word.length > 4 ? `\\b${escaped(word.slice(0, Math.max(4, word.length - 2)))}[a-z0-9ñ]*` : `\\b${escaped(word)}\\b`)
const only = /(?<!\bno )\b(?:solo|solamente|unicamente)\b|\b(?:nada mas|no mas|nomas)\b/
const others = /\b(?:lo demas|el resto|lo otro|l[oa]s demas|l[oa]s otr[oa]s)\b/
const refuses = /\b(?:no|sin|menos|excepto|salvo|tampoco|ni|despues|todavia|aun|pendientes?|fuera|afuera|dej\w+|olvid\w+|descart\w+|sac\w+|quit\w+|borr\w+|elimin\w+)\b/
const verb = '(?:muev|mov|aplic|agend|pon|hag|haz|cambi|agreg|anot|cre[ae]|guard|confirm|pas[ae]|borr|elimin|quit|sac[ao]|saqu|descart|olvid|dej)[a-z]*'
const article = '(?: (?:al?|el|la|los|las|lo|de|del|mi|mis|ese|esa|tarea|evento|actividad|todavia|aun|con|en|por))*'
const denied = new RegExp(`\\b(?:no|sin|menos|excepto|salvo|tampoco|ni)${article}\\s*$|\\bno (?:me |te |se |lo |la |los |las |quiero |quiera |hace falta |necesito |vayas a )*(?:borr|elimin|mov|muev|cambi|agreg|agend|anot|cre|pong|pon|pas|inclu|hag|toqu|apliqu|guard)[a-z]*${article}\\s*$|\\bno (?:quiero|necesito|hace falta)${article}\\s*$`)
const dropped = new RegExp(`\\b(?:sac|saqu|quit|olvid|descart)[a-z]*${article}\\s*$`), erased = new RegExp(`\\b(?:borr|elimin)[a-z]*${article}\\s*$`)
const later = '(?:despues|otr[oa] (?:dia|momento|vez|ocasion)|mas adelante|luego|cuando)'
const afterwards = new RegExp(`^\\W*(?:(?!al?\\b|el\\b|para\\b|hoy\\b|manana\\b)[a-z0-9ñ]+ ){0,3}?(?:(?:no|tampoco)(?:\\W*$| (?:l[oa]s?|me|quiero|va|hace|todavia|aun|por ahora)\\b)|todavia no\\b|aun no\\b|(?:(?:para|lo dejo para) )?${later}\\W*$|(?:sac|saqu|quit|olvid|descart)[a-z]*l[oa]s?\\b|dej[a-z]*l[oa]s?(?:\\W*$| (?:como|igual|asi|ahi|pendiente|para ${later}|fuera|afuera|tranquil)))`)
const day = /\b(?:hoy|pasado manana|(?<!\b(?:la|en la|de la|por la) )manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/

/** «Descarta eso y agéndame el dentista»: lo que pide después de descartar, o null. */
const restarts = message => {
  const text = String(message || ''), said = norm(text).replace(/^\W+/, '')
  const start = said.match(/^(?:(?:no|ya|mejor|ok|oye|sabes que)[, ]+)*(?:descart\w*|olvid\w+|cancel\w+|borr\w+|dej\w+)(?: (?:eso|todo|todo eso|lo anterior|(?:esa|la) propuesta))?(?:,? (?:y|mejor|despues|luego)|[.,;:])+ /)?.[0]
  if (!start || !/^(?:(?:no|ya|mejor|ok|oye|sabes que)[, ]+)*(?:descart|(?:olvid|cancel|borr|dej)\w+ (?:eso|todo|lo anterior|(?:esa|la) propuesta))/.test(start)) return null
  // Las mismas palabras, pero tal como las escribió.
  const words = start.split(' ').filter(Boolean).length, rest = text.trim().split(/\s+/).slice(words).join(' ').replace(/^(?:y|luego|después|despues|mejor)\s+/i, '')
  return norm(rest).length > 8 ? rest : null
}
/** También si Focus le preguntó por lo nuevo y ahora contesta: lo anterior ya lo había descartado. */
export function startsOver(message, history = []) {
  const rest = restarts(message)
  if (rest) return rest
  const index = /\?\s*$/.test(history.at(-1)?.content || '') ? answeredTo(history) : -1
  return index >= 0 && restarts(history[index].content) ? String(message) : null
}

const ordinals = [/\b(?:el|la|lo) primer[oa]?\b/, /\b(?:el|la|lo) segund[oa]\b/, /\b(?:el|la|lo) tercer[oa]?\b/, /\b(?:el|la|lo) cuart[oa]\b/]
/** Qué líneas nombra este trozo, y dónde. */
function namedIn(clause, items) {
  const many = clause.match(/\bl[oa]s (?:primer[oa]s )?(dos|tres|2|3)(?: primer[oa]s)?\b/), first = many && /primer/.test(many[0]) ? { dos: 2, tres: 3 }[many[1]] || Number(many[1]) : 0
  return items.flatMap((item, index) => {
    if (first ? index < first : ordinals[index]?.test(clause) || index === items.length - 1 && /\b(?:el|la|lo) ultim[oa]\b/.test(clause)) return [{ index, at: 0, end: 0, item, ordinal: true }]
    const hits = item.own.map(word => clause.match(spoken(word))).filter(Boolean)
    return hits.length ? [{ index, at: Math.min(...hits.map(hit => hit.index)), end: Math.max(...hits.map(hit => hit.index + hit[0].length)), item }] : []
  }).sort((a, b) => a.at - b.at)
}
/** Lo que rodea al nombre lo deja fuera: «sin el pan», «no borres la clase», «el pan no», «la clase déjala como está». */
function leaves(clause, { at, end, item }) {
  const before = clause.slice(0, at)
  return denied.test(before) || dropped.test(before) || item.kind === 'crear' && erased.test(before) || afterwards.test(clause.slice(end))
}
const clocks = text => clockMentions(text.replace(/\bl[oa]s (?:dos|tres|2|3) primer[oa]s\b|\bl[oa]s primer[oa]s (?:dos|tres|2|3)\b/g, ' ')).map(clock => clock % 720)
/** Trae una hora distinta de la que tenía: «solo cambia el café a las 7» ajusta esa línea y no saca las demás. */
const retimed = (clause, label) => { const had = [...String(label).matchAll(/(\d{1,2}):(\d{2})/g)].map(match => (Number(match[1]) % 12 * 60 + Number(match[2])) % 720); return clocks(clause).some(clock => !had.includes(clock)) }

/** Con qué líneas se queda y cuáles deja fuera, o null si no está eligiendo una parte: ahí la lee la IA, como siempre. */
export function partOfReview(message, labels = []) {
  const over = restarts(message), said = norm(over || message).replace(/\bno (?:te |se te )?olvid\w+(?: de)?\b/g, ' ')
  if (labels.length < 2 || said.length > 240 || /[?¿]/.test(said) || /\botr[oa] (?:hora|dia|fecha)\b(?!\W*$)|\bmas (?:tarde|temprano)\b/.test(said)) return null
  const keys = labels.map(label => labelKey(label) || { kind: 'otro', name: norm(String(label).replace(/^[^:]{1,24}: /, '').split(' · ')[0]).replace(/[^a-z0-9ñ ]+/g, ' ') })
  const items = keys.map((key, index) => {
    const words = wordsOf(key.name), rest = new Set(keys.flatMap((other, place) => other.name === key.name ? [] : wordsOf(other.name))), own = words.filter(word => !rest.has(word))
    return { ...key, own: own.length ? own : words }
  })
  const clauses = said.split(new RegExp(`[.,;:!()\\n]+|\\b(?:pero|aunque)\\b|\\b(?:y|ni) (?=(?:no|sin|lo demas|el resto|lo otro|l[oa]s demas|l[oa]s otr[oa]s|despues|luego|solo|tambien|${verb})\\b)`)).map(part => part.trim()).filter(Boolean)
  const kept = new Set(), left = new Set()
  let chooses = !!over, restOut = !!over, retimes = false, last = null
  for (const clause of clauses) {
    const named = namedIn(clause, items)
    let previous = null
    for (const hit of named) {
      // «Sin yoga ni pan», «el café y el pan no»: van juntos.
      const joined = previous && new RegExp(`^${article}? ?(?:y|e|o|ni)${article} ?$`).test(clause.slice(previous.end, hit.at)) && previous.out
      const out = leaves(clause, hit) || !!joined
      ;(out ? left : kept).add(hit.index); previous = last = { ...hit, out }
    }
    // «El café no me sirve a esa hora, pásalo a las 7», «yoga no, mejor pilates»: lo cambia, no lo saca.
    if (!named.length && last?.out && (clocks(clause).length || day.test(clause) && !others.test(clause) || /^(?:mejor|sino|prefiero|en vez|cambi\w*|que sea)\b/.test(clause))) return null
    // «La primera», «aplica las dos primeras»: también es elegir.
    if ((only.test(clause) || named.some(hit => hit.ordinal) && !/\b(?:muev|cambi|pas|corr|pon)\w*\b/.test(clause)) && named.some(hit => kept.has(hit.index))) { chooses = true; retimes ||= named.some(hit => retimed(clause, labels[hit.index])) }
    if (others.test(clause) && refuses.test(clause) && !/\b(?:igual|tal cual|esta(?:n)? bien)\b/.test(clause)) restOut = true
    // «No borres nada todavía»: los borrados quedan fuera.
    if (!named.length && !others.test(clause) && /\bno (?:borr|elimin)\w*\b/.test(clause)) items.forEach((item, index) => { if (item.kind === 'eliminar') left.add(index) })
  }
  if ([...kept].some(index => left.has(index))) return null
  const all = items.map((_, index) => index)
  const keep = (chooses && (!retimes || over || left.size) || restOut) && kept.size ? [...kept] : !over && left.size ? all.filter(index => !left.has(index)) : null
  if (!keep || !keep.length || keep.length === labels.length) return null
  return { keep: keep.sort((a, b) => a - b), left: all.filter(index => !keep.includes(index)) }
}
const nameOf = label => String(label).match(/^(?:Crear|Crear tarea|Añadir tarea|Eliminar|Eliminar tarea|Completar|Volver a pendiente|Reabrir): (.+?)(?: · |$)|^Editar (.+?): |^Actualizar(?: tarea)?: (.+?)(?: · |$)/)?.slice(1).find(Boolean) || String(label)
/** El pedido como si en pantalla estuviera solo lo que eligió. */
export function keepsPart(body, part) {
  const { pendingReview, pendingProposal, events } = body, pick = list => list.filter((_, index) => part.keep.includes(index)), names = indexes => indexes.map(index => pendingReview.actionLabels[index])
  const review = { ...pendingReview, actionLabels: pick(pendingReview.actionLabels) }
  const proposal = pendingProposal?.actions.length === pendingReview.actionLabels.length ? { ...pendingProposal, actions: pick(pendingProposal.actions) } : sanitizePendingProposal(proposalFromReview(review), events)
  return { pendingReview: review, pendingProposal: proposal, part: { kept: review.actionLabels.map(nameOf), left: names(part.left).map(nameOf), out: names(part.left) } }
}
const quoted = names => { const list = [...new Set(names)].map(name => `«${String(name).slice(0, 60)}»`); return list.length < 2 ? list.join('') : `${list.slice(0, -1).join(', ')} y ${list.at(-1)}` }
/** Lo que se lee encima de la propuesta nueva. */
export const partText = (part, added = []) => {
  const more = added.length ? `, y se suma ${quoted(added)}` : ''
  return new Set(part.kept).size <= new Set(part.left).size || new Set(part.kept).size === 1 ? `Va solo ${quoted(part.kept)}${more}. Lo demás queda como está.` : `Sin ${quoted(part.left)}${more}. Lo demás sigue igual.`
}
export const partNote = part => ` De la propuesta se queda solo con lo que está en pendingReview; dejó fuera ${quoted(part.left)}: no lo repitas ni preguntes por eso. Responde mode=proposal con esas acciones completas (targetEventId o targetTaskId, día y hora), más lo nuevo que pida.`
/** Las acciones de lo que eligió, sacadas de lo que se veía en pantalla. */
export const partActions = (body, today) => body.pendingProposal && !body.pendingProposal.tasks?.length && body.pendingProposal.actions.length === body.pendingReview.actionLabels.length
  ? body.pendingProposal.actions.map(action => action.event ? { ...action, event: { section: 'evening', icon: 'event', ...action.event } } : action)
  : draftsFromLabels(body.pendingReview.actionLabels, { events: body.events, tasks: body.tasks, today })
const asksDecision = text => /\b(?:aplic|descart|confirm|propuesta|guard)\w*/.test(norm(text))
/** La pregunta por un dato de lo nuevo sí se hace; «¿la aplico o la descarto?», no. */
const newQuestion = answer => [answer.follow_up_question, answer.shouldAskUser || answer.mode === 'clarification' ? answer.reply : null]
  .map(text => String(text || '').match(/[^.!?\n]*\?\s*$/)?.[0].trim()).find(text => text && !asksDecision(text)) || null
const proposes = (answer, id, actions, text) => {
  const request = answer.requestId || String(actions.find(action => action.actionId)?.actionId || '').split(':')[0], { proposalDecision, ...rest } = answer
  return { ...rest, mode: 'proposal', reply: 'Revisa estos cambios antes de aplicarlos.', actions: [], proposed_actions: actions.map((action, index) => request ? { ...action, actionId: `${request}:${index}` } : action),
    execution_pending: true, shouldAskUser: false, confidence: Math.max(0.9, Number(answer.confidence) || 0), replacesProposalId: id, follow_up_question: text, validation: { ok: true, issues: [] } }
}
const minutesOf = value => { const at = String(value || '').match(/^(\d{1,2}):(\d{2})\s*([ap])?/i); return at ? (at[3] ? Number(at[1]) % 12 + (/p/i.test(at[3]) ? 12 : 0) : Number(at[1])) * 60 + Number(at[2]) : null }
const clock12 = minutes => `${Math.floor(minutes / 60) % 12 || 12}:${String(minutes % 60).padStart(2, '0')} ${minutes < 720 ? 'AM' : 'PM'}`
/** «Solo el café pero a las 7», y la IA volvió a preguntarlo en vez de cambiarlo: la hora nueva es la más cercana a la que tenía. */
function retimeOnly(lines, message) {
  const said = clockMentions(message), line = lines.length === 1 ? lines[0] : null, part = line?.updates || line?.event, was = minutesOf(part?.time)
  if (said.length !== 1 || was === null || was % 720 === said[0] % 720) return null
  const exact = minutesOf(explicitClockEvidence(message)), at = exact ?? [said[0] % 720, said[0] % 720 + 720].sort((a, b) => Math.abs(a - was) - Math.abs(b - was))[0]
  // Conserva cuánto dura, también si termina al otro día.
  const ends = minutesOf(part.endTime), changed = { ...part, time: clock12(at), ...(ends !== null && ends !== was ? { endTime: clock12((at + (ends - was + 1440) % 1440) % 1440) } : {}) }
  return [{ ...line, ...(line.updates ? { updates: changed } : { event: changed }) }]
}
/** La respuesta final: siempre una propuesta con lo que eligió, aunque la IA lo haya leído como aplicar o descartar todo. */
export function onlyPart(answer, body, today) {
  const { part, pendingReview, events = [], tasks = [] } = body
  const out = draftsFromLabels(part.out, { events, tasks, today }) || [], same = (a, b) => a.type === b.type && (a.id ? a.id === b.id : a.event ? norm(a.event.title) === norm(b.event?.title) && a.event.date === b.event?.date : norm(a.task?.label) === norm(b.task?.label))
  const given = [...answer.actions || [], ...answer.proposed_actions || []].filter(action => !out.some(gone => same(action, gone)))
  // El día y la hora que ya tenía su línea, salvo lo que ahora cambia.
  const lines = partActions(body, today) || [], whole = given.map(action => { const line = action.updates && lines.find(item => item.updates && same(item, action)); return line ? { ...action, updates: { ...line.updates, ...action.updates } } : action })
  const moved = whole.length ? null : retimeOnly(lines, body.message)
  const actions = whole.length ? whole : moved || lines, question = moved ? null : newQuestion(answer)
  if (!actions.length) return { ...answer, proposalDecision: undefined, actions: [], proposed_actions: [], execution_pending: false, mode: 'clarification', shouldAskUser: true, follow_up_question: null, reply: `No alcanzo a separar ${quoted(part.kept)} de lo demás. Descarta la propuesta y pídeme solo eso.` }
  const added = whole.filter(action => !lines.some(line => same(line, action))).map(action => action.event?.title || action.task?.label).filter(name => name && !part.kept.some(kept => norm(kept) === norm(name)))
  return proposes(answer, pendingReview.id, actions, [partText(part, added), question].filter(Boolean).join(' '))
}
/** Descartó lo que había y pidió otra cosa: la app solo cambia una propuesta abierta por otra, así que lo nuevo va como propuesta. */
export function onlyNew(answer, id) {
  const actions = [...answer.actions || [], ...answer.proposed_actions || []]
  return actions.length && !answer.proposalDecision ? proposes(answer, id, actions, ['Lo anterior queda fuera.', newQuestion(answer)].filter(Boolean).join(' ')) : answer
}
