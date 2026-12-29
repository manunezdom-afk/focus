import { NOVA_MAX_ACTIONS, REQUEST_LENGTH } from './novaPendingReview.js'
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
  const allowed = ['title', 'date', 'time', 'endTime', 'subtitle', 'location', 'reminderOffsets', 'alarm']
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
      const original = events.find(event => event?.id === action.id)
      const updates = fields(action.updates, true)
      if (!original || !updates || !Object.keys(updates).length || !fields({ ...original, ...updates })) return null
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
    duration: /\b(?:\d{1,3}|un|una|dos|tres|cuatro|cinco|seis|media|quince|treinta|cuarenta|cincuenta)\s+(?:horas?|minutos?|min|hrs?)\b(?!\s+(?:mas\s+tarde|mas\s+temprano|antes|despues))/.test(current) }
}
export function activePendingProposal(message, raw, events = []) {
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

// A refinement replaces the entire pending calendar batch. Do not silently
// drop a block, add a new objective, convert an edit into a duplicate, or alter
// allocations while satisfying a new cutoff. Unsupported changes ask again.
export function pendingReplacementIssues(pending, actions, events = [], asked = { day: false, duration: false }, message = '') {
  if (actions.some(action => !['add_event', 'edit_event'].includes(action.type))) return ['pending_proposal_non_calendar_action']
  const expected = pendingProposalSchedules(pending, events)
  const actual = pendingProposalSchedules({ actions }, events)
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
  // «Saca el baño»: lo que pidió sacar no tiene que volver.
  if (/\b(?:quita|saca|elimina|borra|sin|menos|excepto)\w*\b/.test(said)) for (const key of [...before.keys()]) {
    if (!after.has(key) && after.size && key.split(/[:\s]+/).slice(1).some(word => word.length > 3 && said.includes(word))) before.delete(key)
  }
  if (before.size !== after.size || [...before.keys()].some(key => !after.has(key))) return ['pending_proposal_incomplete_replacement']
  if (!asked.duration && [...before].some(([key, value]) => value.duration !== after.get(key).duration ||
      (key.startsWith('edit:') || value.duration === 0) && value.count !== after.get(key).count)) return ['pending_proposal_duration_changed']
  if (!asked.day && [...before].some(([key, value]) => value.dates.size !== after.get(key).dates.size ||
      [...value.dates].some(date => !after.get(key).dates.has(date)))) return ['pending_proposal_date_changed']
  return []
}
