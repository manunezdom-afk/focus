import { namedIn } from './novaPlanGuards.js'
import { NOVA_MAX_ACTIONS, REQUEST_LENGTH } from './novaPendingReview.js'
import { clockMentions, clockRanges } from './novaCaptureEvidence.js'
import { numberedIn } from './numbered.js'
// Draft calendar blocks are data awaiting review. They are never merged into
// saved events and cannot supply authority for execution or destructive work.
const object = value => value !== null && typeof value === 'object' && !Array.isArray(value)
const norm = value => String(value || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim()
const bounded = (value, max) => typeof value === 'string' && value.trim().length > 0 && value.length <= max
const civilDate = value => {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false
  const date = new Date(value + 'T12:00:00Z')
  return Number.isFinite(date.getTime()) && date.toISOString().slice(0, 10) === value
}
export function pendingClockMinutes(value) {
  const match = String(value || '').trim().match(/^(\d{1,2})(?::([0-5]\d))?\s*(AM|PM)?$/i)
  if (!match) return null
  let hour = Number(match[1])
  if (match[3]) {
    if (hour < 1 || hour > 12) return null
    hour = hour % 12 + (match[3].toUpperCase() === 'PM' ? 12 : 0)
  } else if (hour > 23 || !match[2]) return null
  return hour * 60 + Number(match[2] || 0)
}
function fields(raw, partial = false) {
  if (!object(raw)) return null
  const allowed = ['title', 'date', 'time', 'endTime', 'subtitle', 'location', 'reminderOffsets', 'reminderNotes', 'alarm']
  const result = Object.fromEntries(allowed.filter(key => Object.hasOwn(raw, key)).map(key => [key, raw[key]]))
  if (!partial && !['title', 'date', 'time'].every(key => Object.hasOwn(result, key))) return null
  if ('title' in result && !bounded(result.title, 120)) return null
  if ('date' in result && !civilDate(result.date)) return null
  if ('time' in result && pendingClockMinutes(result.time) === null) return null
  if (result.endTime != null && pendingClockMinutes(result.endTime) === null) return null
  if (result.subtitle != null && (typeof result.subtitle !== 'string' || result.subtitle.length > 300)) return null
  if (result.location != null && !bounded(result.location, 300)) delete result.location
  if (result.reminderOffsets != null && (!Array.isArray(result.reminderOffsets) || result.reminderOffsets.length > 5 ||
      !result.reminderOffsets.every(value => Number.isInteger(value) && value >= 0 && value <= 10080))) return null
  if (result.reminderNotes != null && (!Array.isArray(result.reminderNotes) || result.reminderNotes.length > 5 || !result.reminderNotes.every(note => typeof note === 'string' && note.length <= 120))) delete result.reminderNotes
  if (result.alarm != null && typeof result.alarm !== 'boolean') return null
  return result
}
export function sanitizePendingProposal(raw, events = []) {
  if (!object(raw) || typeof raw.id !== 'string' || !/^[a-zA-Z0-9_-]{1,128}$/.test(raw.id) || !bounded(raw.originalRequest, REQUEST_LENGTH) ||
      !Array.isArray(raw.actions) || raw.actions.length < 1 || raw.actions.length > NOVA_MAX_ACTIONS ||
      Buffer.byteLength(JSON.stringify(raw), 'utf8') > 80000) return null
  const actions = []
  for (const action of raw.actions) {
    if (!object(action)) return null
    if (action.type === 'add_event') {
      const event = fields(action.event)
      if (!event) return null
      actions.push({ type: 'add_event', event })
    } else if (action.type === 'edit_event') {
      // Lo guardado llega con «» en lo que no tiene: sin hora de término, el cambio en pantalla se daba por ilegible.
      const original = events.find(event => event?.id === action.id), known = original && Object.fromEntries(Object.entries(original).filter(([, value]) => value !== '' && value != null))
      const updates = fields(action.updates, true)
      if (!original || !updates || !Object.keys(updates).length || !fields({ ...known, ...updates })) return null
      actions.push({ type: 'edit_event', id: original.id, updates })
    } else return null
  }
  const tasks = Array.isArray(raw.tasks) ? raw.tasks.filter(label => bounded(label, 120)).slice(0, NOVA_MAX_ACTIONS) : []
  return { id: raw.id, status: 'not_saved', originalRequest: raw.originalRequest.trim(), actions, ...(tasks.length ? { tasks } : {}) }
}
const dayName = '(?:hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)'
const anyDay = '(?:hoy|pasado manana|manana|lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)'
const dayList = `(?:(?:el|los|este) )?${anyDay}(?:(?:,? y|,| ni) (?:(?:el|los) )?${anyDay})*`
const filler = '^(?:(?:no|ya|ok|si|pero|y|uy|pucha|perdon|ah|es que|oye)[, ]+)*'
const wholeDays = [
  new RegExp(`${filler}(${dayList}),? (?:no|tampoco)(?: (?:puedo|podre|voy a poder|alcanzo|estoy|tengo tiempo|me (?:sirve|acomoda|tinca)))?$`),
  new RegExp(`${filler}(?:no|tampoco) (?:puedo|podre|voy a poder|alcanzo|estoy|tengo tiempo)(?: ni)? (${dayList})(?: tampoco)?$`),
  new RegExp(`${filler}(${dayList}) (?:estoy ocupad[oa]|lo tengo (?:ocupado|lleno))(?: todo el dia)?$`)
]
/** Los días enteros que la persona deja fuera: «el sábado no puedo», «y mañana tampoco». */
export function daysOff(message) {
  const said = norm(message).replace(/[.!¡]/g, ' ').replace(/\s+/g, ' ').trim()
  const days = wholeDays.map(pattern => said.match(pattern)?.[1]).find(Boolean)
  return days ? days.match(new RegExp(anyDay, 'g')).map(day => day.replace(/^(sabado|domingo)s$/, '$1')) : []
}
/** Lo que el ajuste pide cambiar de forma explícita: otro día u otra duración. */
export function pendingChanges(message) {
  const current = norm(message)
  return { day: new RegExp(`(?<!\\b(?:la|esta)\\s)\\b${dayName}\\b`).test(current),
    duration: /\b(?:\d{1,3}|un|una|dos|tres|cuatro|cinco|seis|media|quince|treinta|cuarenta|cincuenta)\s+(?:horas?|minutos?|min|hrs?)\b(?!\s+(?:mas\s+tarde|mas\s+temprano|antes|despues))/.test(current)
      // «El primero de hora y media», «más cortos», «que sean de 6 a 7 y media».
      || /\bhoras? y (?:media|cuarto)\b(?! (?:mas (?:tarde|temprano)|antes|despues))|\bmas (?:cort|larg)[oa]s?\b|\b(?:el doble|la mitad)\b/.test(current) || clockRanges(current).length > 0 }
}
export function activePendingProposal(message, raw, events = [], tasks = []) {
  const pending = sanitizePendingProposal(raw, events)
  if (!pending) return null
  const original = norm(pending.originalRequest), current = norm(message)
  // Los bloques nuevos salidos de una conversación («mejor en dos partes») se
  // ajustan igual que los de un plan: nada está guardado y vuelve a proponerse.
  const planned = /\b(?:organiz\w*|orden\w*|planific\w*|reorganiz\w*|distribu\w*|armame)\b/.test(original)
    && /\b(?:dia|hoy|manana|tarde|noche|semana|horario|agenda|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/.test(original)
  if (!planned && pending.actions.some(action => action.type !== 'add_event') ||
      /\bno (?:quiero que |me )?(?:organiz\w*|orden\w*|planifi\w*)\b/.test(original)) return null
  // A new objective, consent, deletion, or memory statement never inherits
  // an old planning request. Only an explicit scheduling refinement does.
  if (/\b(?:otra cosa|nuevo tema|olvida|borra|elimina|cancela|guarda|aplica|confirmo|recuerda que|aprende que)\b/.test(current)) return null
  // «La reunión con Ana mejor a las 4», y lo propuesto es estudiar: habla de algo que ya está guardado. Se suma, no ajusta la propuesta.
  const open = pending.actions.map(action => action.event?.title || events.find(event => event?.id === action.id)?.title || '')
  if (!open.some(title => namedIn(title, message)) && [...events, ...tasks].some(item => item?.id && !item.done && namedIn(item.title || item.label || '', message) && !open.some(title => norm(title) === norm(item.title || item.label)))) return null
  const refinement = daysOff(message).length > 0 || /\b(?:ajusta\w*|refina\w*|reorganiza\w*|redistribuye\w*)\b/.test(current) ||
    /\b(?:mejor|mueve|muevelo|cambia|cambialo|adelanta\w*|atrasa\w*)\b/.test(current) && /\b(?:las?|am|pm|antes|despues|manana|hoy|tarde|horario|plan|propuesta|bloque)\b|\d{1,2}:\d{2}/.test(current) ||
    /\b(?:no|nunca)\b[^.!?]{0,80}\b(?:antes|despues)\s+(?:de\s+)?(?:las?\s+)?\d{1,2}\b/.test(current) ||
    /\b(?:deja\w*|mant[eé]n|respeta)\b[^.!?]{0,60}\b(?:libre|fij[oa]|horario|limite)\b/.test(current) ||
    // «Ponlo más tarde», «que sean 2 horas», «mejor el jueves»: ajustes cortos que
    // hablan de la propuesta en pantalla. Una actividad nueva no entra por aquí.
    current.length <= 80 && !/[?¿]/.test(current) && (/^(?:(?:no|ya|ok|si|pero|mejor|y)[, ]+)*(?:(?:pon|deja|pasa|muev|muevan|corr|cambi|haz)[a-z]*l[oa]s?\b|(?:pon|agrega|anade|suma)les?\s+(?!otr[oa]\b)|(?:mejor\s+)?a\s+las?\s+\w+(?::\d{2})?[.! ]*$|mas\s+(?:tarde|temprano|cort[oa]s?|larg[oa]s?)\b|que\s+(?:sean?|dure[n]?|empiece[n]?|parta[n]?|termine[n]?|quede[n]?)\b)/.test(current) ||
      new RegExp(`^(?:no[, ]+)?mejor\\s+(?:para\\s+)?(?:el\\s+|pasado\\s+)?${dayName}(?:\\s+(?:a\\s+la\\s+misma\\s+hora|en\\s+la\\s+(?:manana|tarde|noche)))?[.! ]*$`).test(current))
  return refinement ? pending : null
}
export function pendingProposalSchedules(pending, events = []) {
  return (pending?.actions || []).map(action => {
    const event = action.type === 'add_event' ? action.event : { ...events.find(item => item.id === action.id), ...action.updates }
    const start = pendingClockMinutes(event.time), end = pendingClockMinutes(event.endTime)
    return { ...event, id: action.type === 'edit_event' ? action.id : undefined,
      duration: start === null || end === null || end === start ? 0 : end > start ? end - start : end + 1440 - start }
  })
}

const weekdayOf = date => ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado'][new Date(`${date}T12:00:00Z`).getUTCDay()]
const another = /\b(?:otr[oa]s?|tambien|adicional(?:es)?|un[oa]s? mas|mas (?:bloques?|sesion(?:es)?|clases?|veces))\b/
/**
 * Llega el cambio de una parte de la propuesta: «el de mate del jueves a las 18» corre ese bloque, y los otros dos de mate
 * no se tocan. Dice, bloque por bloque, cuál de los cambios lo reemplaza; null si sigue como estaba.
 */
export function replacedBy(blocks, changes, message = '', context = {}) {
  const near = { [context?.todayISO]: 'hoy', [context?.tomorrow]: 'manana' }, saysDay = date => new RegExp(`\\b(?:${weekdayOf(date)}s?${near[date] ? `|${near[date]}` : ''})\\b`).test(said.replace(/\b(?:la|esta) manana\b/g, ' '))
  const by = blocks.map(() => null), said = norm(message), name = item => item.id ? `#${item.id}` : norm(item.title)
  const waiting = change => blocks.map((block, index) => ({ block, index })).filter(({ block, index }) => by[index] === null && name(block) === name(change))
  const clock = item => pendingClockMinutes(item.time) ?? 0
  // Primero los que quedan iguales y los del mismo día; después, los que se corrieron a otro.
  const passes = [
    (change, open) => open.find(({ block }) => block.date === change.date && clock(block) === clock(change)),
    (change, open) => open.filter(({ block }) => block.id || block.date === change.date).sort((a, b) => Math.abs(clock(a.block) - clock(change)) - Math.abs(clock(b.block) - clock(change)))[0],
    (change, open) => {
      const named = open.filter(({ block }) => saysDay(block.date))
      // «Agrega otro el viernes» suma uno: no corre los que ya estaban.
      if (!named.length && another.test(said)) return null
      return named[0] || open.sort((a, b) => Math.abs(Date.parse(a.block.date) - Date.parse(change.date)) - Math.abs(Date.parse(b.block.date) - Date.parse(change.date)))[0]
    }]
  const done = new Set()
  for (const pass of passes) changes.forEach((change, at) => {
    if (done.has(at)) return
    const open = waiting(change), found = open.length ? pass(change, open) : null
    if (found) { by[found.index] = at; done.add(at) }
  })
  return by
}
/** «El del jueves más tarde», sin decir a qué hora: la elige Focus, como las demás del plan. A veces la IA lo sacaba, o preguntaba. */
export const laterNote = message => { const said = norm(message), way = said.match(/\bmas (tarde|temprano)\b/)?.[1]
  return way && said.length <= 90 && !/[?¿]/.test(message) && !clockMentions(message).length ? ` «Más ${way}», sin decir la hora: elige tú una hora libre ese mismo día, ${way === 'tarde' ? 'una o dos horas después' : 'una o dos horas antes'} de la que tenía, y devuelve la propuesta entera con ese cambio. No preguntes la hora ni saques ese bloque.` : '' }
/** «El del jueves», «los de mañana», «el del 2», «los del fin de semana»: si una fecha es de las que nombra. Null si no nombra ninguna. */
export function daysMeant(text, context = {}) {
  const tests = []
  let said = norm(text).replace(/\b(?:(?:en|de|por) )?(?:la|esta) manana\b/g, ' ')
  const take = (pattern, test) => { said = said.replace(pattern, (...found) => { tests.push(test(...found)); return ' ' }) }
  take(/\bpasado manana\b/g, () => date => date === context?.dayAfter)
  take(/\bmanana\b/g, () => date => date === context?.tomorrow)
  take(/\bhoy\b/g, () => date => date === context?.todayISO)
  take(/\b(?:fin(?:es)? de semana|findes?)\b/g, () => date => ['sabado', 'domingo'].includes(weekdayOf(date)))
  take(/\b(lunes|martes|miercoles|jueves|viernes|sabado|domingo)s?(?: (\d{1,2})\b(?!:))?/g, (_, name, number) => date => weekdayOf(date) === name && (!number || Number(date.slice(8)) === Number(number)))
  take(/\b(?:el|del) (?:dia )?(\d{1,2})\b(?!\s*(?::|am\b|pm\b|hrs?\b|horas?\b|min|de la ))/g, (_, number) => date => Number(date.slice(8)) === Number(number))
  return tests.length ? date => !!date && tests.some(test => test(date)) : null
}
const wordsOf = title => norm(title).match(/[a-z0-9ñ]{4,}/g) || []
/** Los bloques que nombra: por su nombre, aunque lo abrevie («los de mate»), por su día («el del jueves») o por los dos. */
function pointedBlocks(blocks, message, context) {
  const said = wordsOf(message), titles = [...new Set(blocks.map(block => norm(block.title)))]
  const own = title => { const rest = new Set(titles.filter(other => other !== title).flatMap(wordsOf)), words = wordsOf(title).filter(word => !rest.has(word)); return words.length ? words : wordsOf(title) }
  // «Saca la unidad 2», entre tres unidades: es esa.
  const counted = numberedIn(message, blocks.map(block => block.title), blocks.map(block => Number(block.date?.slice(8))))
  if (counted?.hits.length) return counted.hits.map(hit => blocks[hit.index])
  if (counted?.others.length) blocks = blocks.filter((_, index) => !counted.others.includes(index))
  const called = titles.length < 2 ? [] : titles.filter(title => own(title).some(word => said.some(other => word.startsWith(other) || other.startsWith(word.slice(0, Math.max(4, word.length - 2)))))), on = daysMeant(message, context)
  if (!called.length && !on) return []
  return blocks.filter(block => (!called.length || called.includes(norm(block.title))) && (!on || on(block.date)))
}
const LOSES = /\b(?:sin|quit\w*|saqu\w*|sac\w*|borr\w*|elimin\w*|ya no)\b[^.;,]{0,20}\b(?:avis\w*|recordatorio\w*|alarma\w*|lugar|direccion|nota\w*|detalle\w*)\b/
/** Un bloque que se corre, o que la IA repite, conserva su aviso, su lugar y su detalle: al volver sin ellos se perdían. */
export const keepsExtras = (before, now, message) => LOSES.test(norm(message)) ? {} : Object.fromEntries(['reminderOffsets', 'reminderNotes', 'location', 'subtitle', 'alarm']
  .filter(key => before?.[key] != null && now?.[key] == null).map(key => [key, before[key]]))
const adds = /\b(?:agreg\w*|anad\w*|sum\w*|pon(?:er|le|les|me|lo|la)?|anot\w*|inclu\w*|met\w*|tambien|ademas|avis\w*|recuerd\w*|recordator\w*|acuerd\w*|despiert\w*|alarma|agend\w*)\b/
const ONLY = /\b(?:solo|solamente|unicamente|nomas|no mas|nada mas)\b/, DROPS = /\b(?:quit\w*|sac(?:a|as|o|ar|ame|alo|ala|alos|alas)|elimin\w*|borr\w*|sin|menos|excepto|salvo|ya no|tampoco|a?fuera|sobran?|no (?:va|van|puedo|podre|quiero|voy|necesito|alcanzo|tengo|corre|corresponde|cuenta|hay|habra|hace falta|se puede|me (?:sirve|acomoda|tinca|da|queda|conviene)|l[oa]s? (?:quiero|necesito|hagas?|pongas?|dejes?|voy)))\b/
// «La unidad 2 no»: esa se va. «El ensayo sí y estudiar no» no dice de cuál con tanta claridad, y lo lee la IA.
const REFUSED = /^(?!.*\b(?:y|e|o|si)\b).*\bno$/
const CLAUSES = /[.,;:()\n]+|\b(?:pero|aunque)\b|(?<=\bno )y\b|\by (?=(?:no|sin|lo demas|el resto|l[oa]s demas|(?:quit|sac|saqu|elimin|borr|dej|pas|muev|mov|cambi|pon|agreg|sum|haz|corr|adelant|atras)[a-z]*)\b)/
const MOVES = /\b(?:pas[ae]|muev|mov|cambi|corr|adelant|atras|dej|pon|reparte)\w*|\bmas (?:tarde|temprano|cort|larg)|\b(?:antes|despues|mejor|hora|igual)\b|[?¿]/
/**
 * Los bloques que la persona pidió sacar, leídos frase por frase. «El viernes descanso» tampoco los pide de otra forma: habla de
 * ese día y no dice ninguna hora ni adónde pasarlo. Vacío si no pide sacar ninguno, o no dice cuál. `others`: lo que no es de la propuesta.
 * «La reunión con Ana es el jueves», «cancela el yoga del jueves»: hablan de eso, y el bloque del jueves se iba sin decirlo.
 */
export function wantedOut(blocks, message, context, others = []) {
  const wanted = new Set(), titles = blocks.map(block => block.title || ''), apart = others.filter(title => title && !titles.some(own => norm(own) === norm(title)))
  const isElse = text => !titles.some(title => namedIn(title, text)) && apart.some(title => namedIn(title, text))
  for (const clause of norm(message).split(CLAUSES).map(part => part.trim()).filter(Boolean)) {
    const drops = DROPS.test(clause) || REFUSED.test(clause) && !daysMeant(clause, context), named = (drops || ONLY.test(clause)) && !isElse(clause) ? pointedBlocks(blocks, clause, context) : []
    if (named.length) for (const block of blocks) if (named.includes(block) === drops) wanted.add(block)
  }
  const said = norm(message)
  if (!wanted.size && !isElse(said) && !MOVES.test(said) && !adds.test(said) && !clockMentions(said).length && !pendingChanges(said).duration) for (const block of pointedBlocks(blocks, message, context)) wanted.add(block)
  return wanted.size < blocks.length ? wanted : new Set()
}
/** «Saca el de mate del jueves», «deja solo los de mate», «pasa el del sábado a las 10 y saca el del domingo»: falta exactamente lo que pidió sacar. */
function trimsRight(before, after, message, context) {
  const by = replacedBy(before, after, message, context), gone = before.filter((_, index) => by[index] === null), asked = pendingChanges(message)
  if (!gone.length || gone.length === before.length || new Set(by.filter(at => at !== null)).size !== after.length) return false
  if (before.some((block, index) => by[index] !== null && (block.duration !== after[by[index]].duration && !asked.duration || block.date !== after[by[index]].date && !asked.day))) return false
  const wanted = wantedOut(before, message, context)
  return wanted.size === gone.length && gone.every(block => wanted.has(block))
}
export const trims = /\b(?:quit\w*|sac(?:a|as|o|ar|ame|alo|ala|alos|alas|aria)|elimin\w*|borr\w*|sin|menos|excepto|salvo|solo|solamente|unicamente|nomas|nada mas|cancel\w*|descart\w*|olvid\w*|ya no|tampoco|a?fuera|sobran?|no (?:va|van|puedo|podre|quiero|voy|necesito|alcanzo|tengo|corre|corresponde|cuenta|hay|habra|hace falta|se puede|me (?:sirve|acomoda|tinca|da|queda|conviene)|l[oa]s? (?:quiero|necesito|hagas?|pongas?|dejes?|voy))|en (?:vez|lugar) de|reemplaz\w*|junt\w*)\b/
const removes = /\b(?:quit|saqu|sac|elimin|retir|descart)\w*|\bdej\w+ fuera\b|\bqueda\w* fuera\b/
/**
 * Los bloques que la IA no repitió al ajustar otro: siguen en la propuesta. Si pidió sacar uno, falta solo ese. Si pidió menos
 * sin decir cuáles, o la IA cuenta que sacó algo (`told`), decide la IA.
 */
export function leftOut(blocks, changes, message = '', context = {}, told = '') {
  if (daysOff(message).length) return []
  const by = replacedBy(blocks, changes, message, context), name = item => item.id ? `#${item.id}` : norm(item.title), out = wantedOut(blocks, message, context)
  if (out.size) return blocks.map((block, index) => index).filter(index => by[index] === null && !out.has(blocks[index]))
  if (trims.test(norm(message)) || removes.test(norm(told))) return []
  // «Haz los de mate de 45 minutos»: los de biología ni los nombra, y siguen igual. Los de mate los reparte la IA.
  if (pendingChanges(message).duration) return blocks.map((block, index) => index).filter(index => !changes.some(change => name(change) === name(blocks[index])))
  const total = (list, key) => list.filter(item => name(item) === key).reduce((sum, item) => sum + (item.duration || 0), 0)
  // Dos bloques juntados en uno más largo suman lo mismo: no falta ninguno. «Estudiar también el sábado» no junta nada.
  return blocks.map((block, index) => index).filter(index => by[index] === null && !(!another.test(norm(message)) && blocks[index].duration > 0 && total(changes, name(blocks[index])) >= total(blocks, name(blocks[index]))))
}

/**
 * La IA leyó la propuesta abierta y la devolvió con cambios («haz los de mate de 45 minutos», «deja solo los del finde»): es un
 * ajuste aunque no lo diga con las palabras de `activePendingProposal`. Antes se leía como algo nuevo y se preguntaba la hora,
 * que estaba en pantalla. Si dice una hora, ya se sabe cuál cambió.
 */
export function readjusts(message, raw, plan, events = []) {
  const said = norm(message), pending = raw && plan?.mode === 'proposal' && !plan.needsClarification ? sanitizePendingProposal(raw, events) : null
  if (!pending || /\b(?:otra cosa|nuevo tema|olvida|guarda|aplica|confirmo|recuerda que|aprende que)\b/.test(said)) return null
  const open = new Set(pending.actions.map(action => norm(action.event?.title)).filter(Boolean)), made = (plan.actions || []).filter(action => /^create_/.test(action?.type || ''))
  const again = made.filter(action => open.has(norm(action.title)) && action.dateISO && action.time)
  if (!again.length || again.length < (plan.actions || []).length && !adds.test(said)) return null
  return trims.test(said) || pendingChanges(message).duration || !clockMentions(message).length ? pending : null
}

// A refinement replaces the entire pending calendar batch. Do not silently
// drop a block, add a new objective, convert an edit into a duplicate, or alter
// allocations while satisfying a new cutoff. Unsupported changes ask again.
export function pendingReplacementIssues(pending, actions, events = [], asked = { day: false, duration: false }, message = '', context = {}) {
  if (actions.some(action => !['add_event', 'edit_event'].includes(action.type))) return ['pending_proposal_non_calendar_action']
  const expected = pendingProposalSchedules(pending, events)
  const actual = pendingProposalSchedules({ actions }, events)
  if (trimsRight(expected, actual, message, context)) return []
  // Pidió sacar ese, y volvió igual: no lo sacó.
  const out = wantedOut(expected, message, context)
  if (out.size && actual.some(other => [...out].some(block => !block.id && norm(block.title) === norm(other.title) && block.date === other.date && pendingClockMinutes(block.time) === pendingClockMinutes(other.time)))) return ['pending_proposal_incomplete_replacement']
  const totals = schedules => {
    const groups = new Map()
    for (const block of schedules) {
      const key = block.id ? `edit:${block.id}` : `add:${norm(block.title)}`
      const group = groups.get(key) || { duration: 0, count: 0, dates: new Set() }
      group.duration += block.duration; group.count++
      group.dates.add(block.date)
      groups.set(key, group)
    }
    return groups
  }
  const before = totals(expected), after = totals(actual), said = norm(message)
  // «Mañana más temprano», y el de hoy aparece mañana: nadie pidió correr ese. Con «pásalo» o «al jueves», sí.
  if (asked.day && !/\b(?:pas[ae]\w*|muev\w*|mov\w*|cambi\w*|corr\w*|llev\w*|dej\w*|pon\w*|reparte\w*|junt\w*|mejor|al|para|pa|en vez|no)\b/.test(said)) {
    const by = replacedBy(expected, actual, message, context)
    if (expected.some((block, index) => by[index] !== null && block.date !== actual[by[index]].date && expected.some(other => other.date === actual[by[index]].date))) return ['pending_proposal_date_changed']
  }
  // «Saca el baño»: lo que pidió sacar no tiene que volver.
  if (/\b(?:quita|saca|elimina|borra|sin|menos|excepto)\w*\b/.test(said)) for (const key of [...before.keys()]) {
    if (!after.has(key) && after.size && key.split(/[:\s]+/).slice(1).some(word => word.length > 3 && said.includes(word))) before.delete(key)
  }
  // «…y agrega un recordatorio el domingo»: lo nuevo va junto con lo que ya estaba.
  const extra = [...after.keys()].some(key => !before.has(key)) && !adds.test(said)
  if (extra || [...before.keys()].some(key => !after.has(key))) return ['pending_proposal_incomplete_replacement']
  // «Agenda estudiar también el sábado»: uno más del mismo, así que suma más horas.
  const sums = value => another.test(said) && value.now.count > value.count
  if (!asked.duration && [...before].map(([key, value]) => [key, { ...value, now: after.get(key) }]).filter(([, value]) => !sums(value)).some(([key, value]) => value.duration !== after.get(key).duration ||
      (key.startsWith('edit:') || value.duration === 0) && value.count !== after.get(key).count)) return ['pending_proposal_duration_changed']
  if (!asked.day && [...before].some(([key, value]) => value.dates.size !== after.get(key).dates.size ||
      [...value.dates].some(date => !after.get(key).dates.has(date)))) return ['pending_proposal_date_changed']
  return []
}
