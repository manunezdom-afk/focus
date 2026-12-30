// «Dale, pero solo lo del café», «todo menos la clase de yoga», «descarta eso y agéndame el dentista»: con una propuesta en
// pantalla, se queda con una parte o empieza de nuevo. La app aplica o descarta el lote entero, así que lo que eligió vuelve
// como una propuesta nueva que reemplaza a la abierta. Antes le preguntaba «¿quieres aplicar o descartar?» una y otra vez.
import { clockMentions, explicitClockEvidence } from './novaCaptureEvidence.js'
import { draftsFromLabels, labelKey, proposalFromReview } from './novaPendingReview.js'
import { daysMeant, sanitizePendingProposal } from './novaPendingProposal.js'
import { dayWords } from './pointedAt.js'
import { answeredTo } from './lastSaid.js'
import { stems } from './leftOut.js'
import { numberedIn, plain } from './numbered.js'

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

const choosing = /\b(?:deja(?:me|r)?|dejemos|(?:primer|segund|tercer|cuart|ultim)[oa]?s?|dos|tres|2|3|el|la|lo|las|los|un[oa]?|es[aeo]|est[aeo]|y|de|a|con|si|ya|ok|dale|bueno|mejor|quiero|prefiero|me quedo|qued\w*|aplic\w*|agend\w*|guard\w*|confirm\w*|anot\w*|agreg\w*|haz|nomas|no mas|nada mas|por ?favor|porfa|gracias|opcion|parte|line\w*|propuesta|cambios?)\b|\W+/g
const ordinals = [/\b(?:el|la|lo) primer[oa]?\b/, /\b(?:el|la|lo) segund[oa]\b/, /\b(?:el|la|lo) tercer[oa]?\b/, /\b(?:el|la|lo) cuart[oa]\b/]
const picks = new RegExp(`^(?:${verb}|qued[a-z]*|prefier[a-z]*|quier[a-z]*|sobr[a-z]*|van?|sirven?|gust[a-z]*|agend[a-z]*|total|perfecto|genial|ambos|ambas)$`)
const skips = /^(?:al?|el|la|l[oa]s?|de|del|con|en|para|pa|por|mis?|un|una)$/, isWhen = /^(?:hoy|manana|pasado|lunes|martes|miercoles|jueves|viernes|sabados?|domingos?|tarde|noche|mediodia|medianoche|finde|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre)$/
/** «Comprar leche», con «Comprar pilas» en pantalla: comparten el verbo y son cosas distintas. También «almuerzo con Pía» y «Cena con Pía». */
function isAnother(clause, { at, end, item }) {
  const words = wordsOf(item.name), said = words.length > 1 && /^[a-z]{2,}(?:ar|er|ir)$/.test(words[0]) ? words.slice(1) : words
  if (said.every(word => spoken(word).test(clause))) return false
  // «Sin la cena», «descarta la reunión»: lo que está al lado elige, y no nombra otra cosa.
  const beside = list => { const next = list.find(word => !skips.test(word) && !isWhen.test(word)) || ''; return !refuses.test(next) && !picks.test(next) && stems(next).some(stem => !words.some(word => word.slice(0, 4) === stem.slice(0, 4))) }
  const list = text => text.split(/[^a-z0-9ñ]+/).filter(Boolean)
  return beside(list(clause.slice(end))) || beside(list(clause.slice(0, at)).reverse())
}
/** Qué líneas nombra este trozo, y dónde. */
function namedIn(clause, items) {
  const counted = numberedIn(clause, items.map(item => item.title), items.map(item => Number(item.date?.slice(8))))
  const many = clause.match(/\bl[oa]s (?:primer[oa]s )?(dos|tres|2|3)(?: primer[oa]s)?\b/), first = many && /primer/.test(many[0]) ? { dos: 2, tres: 3 }[many[1]] || Number(many[1]) : 0
  return items.flatMap((item, index) => {
    if (first ? index < first : ordinals[index]?.test(clause) || index === items.length - 1 && /\b(?:el|la|lo) ultim[oa]\b/.test(clause)) return [{ index, at: 0, end: 0, item, ordinal: true }]
    // «La unidad 2 no», entre tres unidades: es esa.
    const number = counted?.hits.find(hit => hit.index === index)
    if (number) return [{ index, at: number.at, end: number.end, item, number: true }]
    if (counted?.others.includes(index)) return []
    const hits = item.own.map(word => clause.match(spoken(word))).filter(Boolean)
    return hits.length ? [{ index, at: Math.min(...hits.map(hit => hit.index)), end: Math.max(...hits.map(hit => hit.index + hit[0].length)), item }] : []
  }).filter(hit => hit.ordinal || hit.number || !isAnother(clause, hit)).sort((a, b) => a.at - b.at)
}
const single = /\b(?:el|la|ese|esa|un|una)(?: (?!los\b|las\b)[a-z]+)?(?: (?:de|del|con))?(?: (?:el|la))?\s*$/
/**
 * «Saca el de matemáticas del jueves», y hay tres de matemáticas: solo el del jueves. Salían los tres. Si no dice cuál, o ese
 * día no hay ninguno, devuelve null y lo lee la IA.
 */
function whichOnes(hits, clause, context) {
  const byName = hits.filter(hit => !hit.ordinal && !hit.number), gone = new Set()
  const groups = [...new Set(byName.map(hit => hit.item.name))].map(name => byName.filter(hit => hit.item.name === name)).sort((a, b) => a[0].at - b[0].at)
  for (const [index, group] of groups.entries()) {
    if (group.length < 2) continue
    const own = clause.slice(group[0].at, groups[index + 1]?.[0].at), on = daysMeant(own, context) || (groups.length < 2 ? daysMeant(clause, context) : null), hour = clocks(own)
    const chosen = on ? group.filter(hit => on(hit.item.date)) : group.filter(hit => hour.some(clock => hit.item.clocks.includes(clock)))
    if (!chosen.length && (on || single.test(clause.slice(0, group[0].at)))) return null
    if (chosen.length) for (const hit of group) if (!chosen.includes(hit)) gone.add(hit)
  }
  return hits.filter(hit => !gone.has(hit))
}
/** «El ensayo déjalo igual», de un bloque nuevo: sigue en la propuesta tal como está. De algo ya guardado, es no tocarlo. */
const asItIs = /^\W*(?:[a-z0-9ñ]+ ){0,2}?dej[a-z]*l[oa]s?(?: ahi)? (?:como|igual|asi|ahi|tranquil)/
/** Lo que rodea al nombre lo deja fuera: «sin el pan», «no borres la clase», «el pan no», «la clase déjala como está». */
function leaves(clause, { at, end, item }) {
  const before = clause.slice(0, at)
  if (item.kind === 'crear' && asItIs.test(clause.slice(end))) return false
  return denied.test(before) || dropped.test(before) || item.kind === 'crear' && erased.test(before) || afterwards.test(clause.slice(end))
}
const clocks = text => clockMentions(text.replace(/\bl[oa]s (?:dos|tres|2|3) primer[oa]s\b|\bl[oa]s primer[oa]s (?:dos|tres|2|3)\b/g, ' ')).map(clock => clock % 720)
const clocksOf = label => [...String(label).matchAll(/(\d{1,2}):(\d{2})/g)].map(match => (Number(match[1]) % 12 * 60 + Number(match[2])) % 720)
/** Trae una hora distinta de la que tenía: «solo cambia el café a las 7» ajusta esa línea y no saca las demás. */
const retimed = (clause, label) => { const had = clocksOf(label).slice(0, 1); return clocks(clause).some(clock => !had.includes(clock)) }

/** Con qué líneas se queda y cuáles deja fuera, o null si no está eligiendo una parte: ahí la lee la IA, como siempre. */
export function partOfReview(message, labels = [], context = {}) {
  const over = restarts(message), said = plain(over || message).replace(/\bno (?:te |se te )?olvid\w+(?: de)?\b/g, ' ')
  // «Descarta. Deja natación todos los lunes hasta el 30 de junio»: es otro pedido, y no una parte de la propuesta.
  const often = said.match(/\b(?:los|cada|todos los) (?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)\b|\btodos los dias\b|\bde lunes a\b|\bdia por medio\b/)?.[0]
  if (often && !labels.some(label => norm(label).includes(often.split(' ').at(-1).slice(0, 5)))) return null
  // «A todos esos cambios, aplica nomás»: es la propuesta entera.
  if (!over && /\btod[oa]s? (?:es[oa]s?|est[oa]s?|l[oa]s) (?:cambios?|lineas?)\b/.test(said) && !/\b(?:menos|excepto|salvo|pero|no quiero)\b/.test(said)) return null
  if (labels.length < 2 || said.length > 240 || /[?¿]/.test(said) || /\botr[oa] (?:hora|dia|fecha)\b(?!\W*$)|\bmas (?:tarde|temprano)\b/.test(said)
    // «Química primero y historia después»: pide otro orden, no dejar historia para otro día.
    || /\bprimero\b.*\b(?:despues|luego)\b|\b(?:despues|luego)\b.*\bprimero\b|\bantes (?:que|de)\b|\bdespues de\b/.test(said)) return null
  const keys = labels.map(label => labelKey(label) || { kind: 'otro', name: norm(String(label).replace(/^[^:]{1,24}: /, '').split(' · ')[0]).replace(/[^a-z0-9ñ ]+/g, ' ') })
  const items = keys.map((key, index) => {
    const words = wordsOf(key.name), rest = new Set(keys.flatMap((other, place) => other.name === key.name ? [] : wordsOf(other.name))), own = words.filter(word => !rest.has(word))
    return { ...key, title: nameOf(labels[index]), own: own.length ? own : words, date: String(labels[index]).match(/\b\d{4}-\d{2}-\d{2}\b/)?.[0] || null, clocks: clocksOf(labels[index]).slice(0, 1) }
  })
  const clauses = said.split(new RegExp(`[.,;:!()\\n]+|\\b(?:pero|aunque)\\b|(?<=\\bno )y\\b|\\b(?:y|ni) (?=(?:no|sin|lo demas|el resto|lo otro|l[oa]s demas|l[oa]s otr[oa]s|despues|luego|solo|tambien|${verb})\\b)`)).map(part => part.trim()).filter(Boolean)
  const kept = new Set(), left = new Set()
  let chooses = !!over, restOut = !!over, retimes = false, last = null
  for (const clause of clauses) {
    const named = whichOnes(namedIn(clause, items), clause, context)
    if (!named) return null
    // «La 1 a las 8»: la 1 es la unidad, y no la hora.
    const besides = named.reduce((text, hit) => hit.number ? text.slice(0, hit.at) + ' '.repeat(hit.end - hit.at) + text.slice(hit.end) : text, clause)
    let previous = null
    for (const hit of named) {
      // «Sin yoga ni pan», «el café y el pan no», «saca el de historia del sábado y el de química del jueves»: van juntos.
      const between = previous ? clause.slice(previous.end, hit.at).replace(/ (?:de |del |el )?(?:hoy|pasado manana|manana|(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)s?(?: \d{1,2})?|fin de semana|finde|\d{1,2})\b/g, '') : ''
      const joined = previous && new RegExp(`^${article}? ?(?:y|e|o|ni)${article} ?$`).test(between) && previous.out
      const out = leaves(clause, hit) || !!joined
      ;(out ? left : kept).add(hit.index); previous = last = { ...hit, out }
    }
    // «El café no me sirve a esa hora, pásalo a las 7», «yoga no, mejor pilates»: lo cambia, no lo saca.
    if (!named.length && last?.out && (clocks(clause).length || day.test(clause) && !others.test(clause) || /^(?:mejor|sino|prefiero|en vez|cambi\w*|que sea)\b/.test(clause))) return null
    // «La primera», «aplica las dos primeras»: también es elegir. «Que el primero sea a las 18» cambia ese, y no bota los demás.
    if ((only.test(clause) || named.some(hit => hit.ordinal || hit.number) && !besides.replace(choosing, ' ').trim()) && named.some(hit => kept.has(hit.index))) { chooses = true; retimes ||= named.some(hit => retimed(besides, labels[hit.index])) }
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
/** Cómo se dice que un bloque sigue ahí, y cómo sacarlo. */
export const stillThere = title => `Lo sumé, y «${title}» sigue en la propuesta. Si ya no va, dime «saca ${title}».`
/** «Sácalo», «ya no va», justo después: es ese. `null` si contesta otra cosa. */
export function dropsIt(message, history = []) {
  const last = history.findLast(item => item?.role === 'assistant')?.content || '', offer = last.match(/ sigue en la propuesta\. Si ya no va, dime «(saca [^»]+)»\./)?.[1]
  return offer && /^(?:(?:si|ya|no|dale|ok|okay|bueno|mejor|entonces|pucha|ese|eso|porfa|por favor) )*(?:(?:sac|quit|borr|elimin)[a-z]*l[oa]|(?:ya )?no (?:va|l[oa] quiero|quiero(?: eso)?|l[oa] necesito)|ya no)(?: (?:ya|porfa|por favor|gracias|nomas|no mas))*$/.test(norm(message).replace(/[^a-z0-9ñ]+/g, ' ').trim()) ? offer : null
}
export const nameOf = label => String(label).match(/^(?:Crear|Crear tarea|Añadir tarea|Eliminar|Eliminar tarea|Completar|Volver a pendiente|Reabrir): (.+?)(?: · |$)|^Editar (.+?): |^Actualizar(?: tarea)?: (.+?)(?: · |$)/)?.slice(1).find(Boolean) || String(label)
/** El pedido como si en pantalla estuviera solo lo que eligió. */
export function keepsPart(body, part, context = {}) {
  const { pendingReview, pendingProposal, events } = body, pick = list => list.filter((_, index) => part.keep.includes(index)), names = indexes => indexes.map(index => pendingReview.actionLabels[index])
  const review = { ...pendingReview, actionLabels: pick(pendingReview.actionLabels) }
  const proposal = pendingProposal?.actions.length === pendingReview.actionLabels.length ? { ...pendingProposal, actions: pick(pendingProposal.actions) } : sanitizePendingProposal(proposalFromReview(review), events)
  // Con dos del mismo nombre, uno dentro y otro fuera, se dice de qué día es cada uno.
  const kept = names(part.keep), left = names(part.left), day = label => { const date = String(label).match(/\b\d{4}-\d{2}-\d{2}\b/)?.[0]; return date ? dayWords(date, context).replace(/^el /, 'l ').replace(/^(?!l )/, ' ') : '' }
  const told = (list, others) => [...new Set(list.map(nameOf))].map(name => {
    const own = list.filter(label => nameOf(label) === name)
    return others.some(other => nameOf(other) === name) && own.every(day) ? `«${name.slice(0, 60)}» ${own.map(label => `de${day(label)}`).join(', ').replace(/, (?=[^,]*$)/, ' y ')}` : name
  })
  return { pendingReview: review, pendingProposal: proposal, part: { kept: kept.map(nameOf), left: left.map(nameOf), out: left, told: { kept: told(kept, left), left: told(left, kept) } } }
}
const quoted = names => { const list = [...new Set(names)].map(name => String(name).startsWith('«') ? String(name) : `«${String(name).slice(0, 60)}»`); return list.length < 2 ? list.join('') : `${list.slice(0, -1).join(', ')} y ${list.at(-1)}` }
/** Lo que se lee encima de la propuesta nueva. */
export const partText = (part, added = []) => {
  const more = added.length ? `, y se suma ${quoted(added)}` : '', kept = part.told?.kept || part.kept, left = part.told?.left || part.left
  return part.kept.length <= part.left.length || new Set(part.kept).size === 1 ? `Va solo ${quoted(kept)}${more}. Lo demás queda como está.` : `Sin ${quoted(left)}${more}. Lo demás sigue igual.`
}
export const partNote = part => ` De la propuesta se queda solo con lo que está en pendingReview; dejó fuera ${quoted(part.told?.left || part.left)}: no lo repitas ni preguntes por eso. Responde mode=proposal con esas acciones completas (targetEventId o targetTaskId, día y hora), más lo nuevo que pida.`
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
  // De lo que eligió, lo que la IA no repitió sigue ahí; si cambió uno de día, ese ya viene con su mismo nombre.
  const key = action => action.id || norm(action.event?.title || action.task?.label), free = whole.filter(action => !lines.some(line => same(line, action))).map(key)
  const lost = whole.length ? lines.filter(line => !whole.some(action => same(line, action))).filter(line => { const at = free.indexOf(key(line)); if (at >= 0) free.splice(at, 1); return at < 0 }) : []
  const place = action => { const at = lines.findIndex(line => same(line, action)); return at < 0 ? lines.length : at }
  const actions = whole.length ? lost.length ? [...whole, ...lost].sort((a, b) => place(a) - place(b)) : whole : moved || lines, question = moved || lost.length ? null : newQuestion(answer)
  if (!actions.length) return { ...answer, proposalDecision: undefined, actions: [], proposed_actions: [], execution_pending: false, mode: 'clarification', shouldAskUser: true, follow_up_question: null, reply: `No alcanzo a separar ${quoted(part.kept)} de lo demás. Descarta la propuesta y pídeme solo eso.` }
  const added = whole.filter(action => !lines.some(line => same(line, action))).map(action => action.event?.title || action.task?.label).filter(name => name && !part.kept.some(kept => norm(kept) === norm(name)))
  return proposes(answer, pendingReview.id, actions, [partText(part, added), question].filter(Boolean).join(' '))
}
