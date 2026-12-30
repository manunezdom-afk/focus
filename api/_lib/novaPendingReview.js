import { endSaid, onDays, repeatSaid, weekdaysOf } from './repeats.js'
/**
 * Cuántos cambios caben en un mensaje. Un dictado de dos minutos trae unos 25; con
 * 12 se rechazaba el mensaje entero. iOS y la web usan el mismo número.
 */
export const NOVA_MAX_ACTIONS = 30
/** Lo más largo que puede ser un mensaje: unas dos mil palabras (pedido del dueño, 2026-12-25). La app y la web usan el mismo número. */
export const MESSAGE_LENGTH = 12000
/** Lo que pidió para una propuesta, junto con los ajustes que le fue haciendo. */
export const REQUEST_LENGTH = 16000
// Review context describes an immutable client proposal, never saved state.
export function sanitizePendingReview(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw) ||
      typeof raw.id !== 'string' || !/^[a-zA-Z0-9_-]{1,128}$/.test(raw.id) ||
      typeof raw.originalRequest !== 'string' || !raw.originalRequest.trim() || raw.originalRequest.length > REQUEST_LENGTH ||
      !Array.isArray(raw.actionLabels) || !raw.actionLabels.length || raw.actionLabels.length > NOVA_MAX_ACTIONS ||
      raw.actionLabels.some(label => typeof label !== 'string' || !label.trim() || label.length > 400)) return null
  return { id: raw.id, originalRequest: raw.originalRequest, actionLabels: [...raw.actionLabels] }
}

// «Ya, agéndalo», «dale porfa», «ok, guárdalos todos». Cualquier otra palabra
// («solo la primera», «pero más tarde») deja de ser un sí a todo el lote.
const yes = '(?:si|sip|sipo|ya|dale|ok|okay|vale|claro|listo|bueno|buenisimo|excelente|super|bacan|correcto|exacto|eso|obvio|por supuesto|perfecto|genial|de acuerdo|(?:asi )?esta (?:bien|perfecto|genial)|confirmo|confirmar|aplicar|aplica|hazlo|hagamoslo)'
const order = '(?:(?:aplica|agenda|anota|guarda|crea|programa|pon)(?:me)?(?:l[oa]s?| la propuesta)(?: (?:todo|todos|todas|ambos|ambas))?)'
const accepts = new RegExp(`^(?:(?:bueno|buena|excelente|me (?:gusta|tinca|sirve|parece(?: bien)?)) )*(?:${yes}|${order})(?: (?:${yes}|${order}|po|por ?fa|porfis|por favor|gracias|entonces|altiro|asi))*$`)
// Authorization check AFTER model interpretation; never a route around OpenAI.
/** «Ya, aplícalo nomás», «confírmalo»: cuando no queda nada por revisar, es que ya lo aplicó con el botón. */
export const asksToApply = text => /^\W*(?:(?:ya|ok|okay|dale|si|bueno|perfecto|listo|bacan|entonces|genial)[,. ]+)*(?:aplical[oa]s?|aplica(?:r|me)?(?= (?:eso|los? cambios?|la propuesta|todo))|confirmal[oa]s?|confirmo|confirmado)\b/.test(String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase())

export function permitsProposalDecision(message, decision) {
  const text = String(message).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
    .replace(/[¡!¿?.,;]/g, '').trim().replace(/\s+/g, ' ')
  return decision === 'confirm'
    ? text.length <= 60 && accepts.test(text)
    // Descartar no cambia nada guardado: basta con que diga que no, sin pedir otra cosa.
    : text.length <= 80 && /^(?:(?:no|nah|mejor|ya no|pucha|uy|perdon|espera) ?)*(?:ya no|no|nada|dej\w+|cancel\w+|descart\w+|olvid\w+|borr\w+ la propuesta)\b/.test(text)
      && !/\d|\b(?:pero|solo|excepto|menos|salvo|cambia\w*|pon\w*|mueve\w*|agrega\w*|agenda\w*|hoy|manana|tarde|noche|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/.test(text)
}

const fold = value => String(value || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9ñ ]+/g, ' ').replace(/\s+/g, ' ').trim()
export const labelKey = label => {
  const text = String(label), name = text.match(/^(?:Crear|Añadir tarea|Eliminar|Completar|Volver a pendiente): (.+?)(?: · |$)|^Editar (.+?): /)
  const kind = /^(?:Crear|Añadir tarea):/.test(text) ? 'crear' : /^Eliminar:/.test(text) ? 'eliminar' : 'cambiar'
  return name ? { kind, name: fold(name[1] || name[2]) } : null
}
const actionKey = (action, events, tasks) => {
  const target = events.find(event => event.id === action?.targetEventId)?.title || tasks.find(task => task.id === action?.targetTaskId)?.label
  return /^create_/.test(action?.type) ? { kind: 'crear', name: fold(action.title) } : target
    ? { kind: /^delete_/.test(action.type) ? 'eliminar' : 'cambiar', name: fold(target) } : null
}
/**
 * La IA devuelve la propuesta completa ya ajustada: ¿trae todo lo que había en pantalla?
 * De lo nuevo basta cada nombre (un plan puede quedar con un día menos); lo que se borra o
 * cambia tiene que venir entero. Lo que la persona pidió sacar no hace falta.
 */
export function coversReview(labels, actions, { events = [], tasks = [], message = '', kept = [] } = {}) {
  // `kept`: las tareas que Focus conserva solo, aunque la IA no las repita.
  const wanted = labels.filter(label => !kept.some(task => `${label} · `.startsWith(`Añadir tarea: ${task} · `))).map(labelKey), said = fold(message), left = actions.map(action => actionKey(action, events, tasks)).filter(Boolean)
  const removed = name => /\b(?:quita\w*|saca\w*|elimina\w*|borra\w*|sin|menos|excepto)\b/.test(said) && name.split(' ').some(word => word.length > 3 && said.includes(word))
  return wanted.length > 0 && wanted.every(item => {
    if (!item) return false
    // «Editar» una tarea es darle su día; si el ajuste ya le trae una hora, es la misma.
    const blocked = item.kind === 'cambiar' && tasks.some(task => fold(task.label) === item.name)
    const at = left.findIndex(other => other.name === item.name && (other.kind === item.kind || blocked && other.kind === 'crear'))
    if (at < 0) return item.kind === 'crear' && removed(item.name)
    if (item.kind !== 'crear') left.splice(at, 1)
    return true
  })
}
/** El día que ya tenía una tarea de la propuesta (la app lo dice desde la 121): al ajustar otra cosa, se conserva. */
export const reviewedTaskDay = (labels, name) => (labels || []).map(String).find(label => label.startsWith(`Añadir tarea: ${name} · `))?.slice(`Añadir tarea: ${name} · `.length).match(/^\d{4}-\d{2}-\d{2}/)?.[0] || null
/** En qué parte de Tareas va, según su fecha. Sin fecha no es «de hoy»: así quedaba en Hoy todos los días, como si la persona la hubiera elegido. */
export const taskShelf = (date, today) => !date ? 'algún día' : today && date > today ? 'semana' : 'hoy'
export const inReview = (action, labels, events, tasks) => {
  const key = actionKey(action, events, tasks)
  return !!key && labels.some(label => { const item = labelKey(label); return item?.kind === key.kind && item.name === key.name })
}
/** «Editar Café con Leo: 2026-12-30 · inicio 6:00 PM», vuelto a su cambio. Null si trae algo que no se lee, o si hay varias con ese nombre. */
function editFromLabel(text, events, tasks, today) {
  const called = title => String(title || '') && text.startsWith(`Editar ${title}: `), rest = title => text.slice(`Editar ${title}: `.length).split(' · ').filter(Boolean)
  const single = (list, title) => { const names = [...new Set(list.map(title))].sort((a, b) => b.length - a.length); return names.length ? list.filter(item => title(item) === names[0]) : [] }
  const [event, ...more] = single(events.filter(item => called(item?.title) && !item.done && (!today || !item.date || item.date >= today)), item => item.title)
  const [task, ...others] = single(tasks.filter(item => called(item?.label) && !item.done), item => item.label)
  if (event && !more.length && !(task && task.label.length >= event.title.length)) {
    const updates = {}
    for (const part of rest(event.title)) {
      const [, start] = part.match(/^inicio (\d{1,2}:\d{2}(?: ?[AP]M)?)$/i) || [], [, end] = part.match(/^término (\d{1,2}:\d{2}(?: ?[AP]M)?)$/i) || []
      if (start) updates.time = start; else if (end) updates.endTime = end; else if (/^\d{4}-\d{2}-\d{2}$/.test(part)) updates.date = part; else return null
    }
    return Object.keys(updates).length ? { type: 'edit_event', id: event.id, updates } : null
  }
  if (!task || others.length || event) return null
  const updates = {}
  for (const part of rest(task.label)) if (/^\d{4}-\d{2}-\d{2}$/.test(part)) updates.date = part; else if (/^\d{1,2}:\d{2}(?: ?[AP]M)?$/i.test(part)) updates.time = part; else if (/^(?:Alta|Media|Baja)$/.test(part)) updates.priority = part; else return null
  return Object.keys(updates).length ? { type: 'edit_task', id: task.id, updates } : null
}
/** Las etiquetas vueltas a sus cambios, para sumarles lo nuevo. Null si alguna no se puede. */
export function draftsFromLabels(labels, { events = [], tasks = [], date = null, today = null } = {}) {
  const only = list => list.length === 1 ? list[0] : null
  const hour = event => { const [, h, m, half] = String(event.time || '').match(/^(\d{1,2}):(\d{2})\s*(AM|PM)?/i) || []; return h ? `${String(Number(h) % (half ? 12 : 24) + (/pm/i.test(half || '') ? 12 : 0)).padStart(2, '0')}:${m}` : '' }
  const drafts = labels.map(label => {
    // Las builds nuevas agregan el día y la hora de la tarea; en las anteriores viene solo el nombre.
    const text = String(label), [, task, on, at] = text.match(/^Añadir tarea: (.+?)(?: · (\d{4}-\d{2}-\d{2}))?(?: · (\d{1,2}:\d{2}(?: [AP]M)?))?$/) || []
    if (task) return { type: 'add_task', task: { label: task, priority: 'Media', category: taskShelf(on || date, today), linkedEventId: null, parentTaskId: null, date: on || date, ...(at ? { time: at } : {}) } }
    // «Crear: Gimnasio · 2026-12-29 · 7:00 PM · los martes y jueves · desde 2026-12-29».
    const [, often, first, begins, finishes, rule, from] = text.match(/^Crear: (.+?) · (\d{4}-\d{2}-\d{2}) · (\d{1,2}:\d{2}(?: [AP]M)?)(?:–(\d{1,2}:\d{2}(?: [AP]M)?))? · (.+) · desde (\d{4}-\d{2}-\d{2})$/) || []
    if (often) {
      const every = repeatSaid(rule, from), end = endSaid(rule, from)
      if (!every || end?.unclear) return null
      const { weekdays, ...rest } = every
      return { type: 'add_recurring_event', event: { title: often, date: first, time: begins, endTime: finishes || null }, recurrence: { ...rest, ...(weekdays ? onDays(weekdays) : {}), startDate: from, ...(end?.until ? { until: end.until } : {}) } }
    }
    const [, title, day, time, endTime] = text.match(/^Crear: (.+) · (\d{4}-\d{2}-\d{2}) · (\d{1,2}:\d{2}(?: [AP]M)?)(?:–(\d{1,2}:\d{2}(?: [AP]M)?))?$/) || []
    if (title) return { type: 'add_event', event: { title, date: day, time, endTime: endTime || null } }
    const [, gone, number, clock] = text.match(/^Eliminar: (.+) · (\d{1,2}) [^·]+ · (\d{2}:\d{2})$/) || []
    // «Eliminar: Gimnasio · todas las que vienen · 19:00», «· las de martes y jueves · 19:00».
    const [, whole, which, always] = text.match(/^Eliminar: (.+) · (todas las que vienen|las de [^·]+) · (\d{2}:\d{2})$/) || []
    if (whole) {
      const event = events.filter(item => item.repeats && fold(item.title) === fold(whole) && hour(item) === always && (!today || item.date >= today)).sort((a, b) => a.date < b.date ? -1 : 1)[0], weekdays = which.startsWith('las de') ? weekdaysOf(which) : null
      return event ? { type: 'delete_event', id: event.id, scope: 'series', ...(weekdays ? { weekdays } : {}) } : null
    }
    if (gone) {
      const event = only(events.filter(item => fold(item.title) === fold(gone) && Number(String(item.date).slice(8)) === Number(number) && hour(item) === clock))
      return event ? { type: 'delete_event', id: event.id } : null
    }
    if (/^Editar /.test(text)) return editFromLabel(text, events, tasks, today)
    const done = text.match(/^(Completar|Volver a pendiente): (.+)$/), finished = done ? only(tasks.filter(item => fold(item.label) === fold(done[2]))) : null
    if (finished) return { type: 'complete_task', id: finished.id, done: done[1] === 'Completar' }
    // «Completar: Yoga»: la app 121 también marca lo que está en la agenda; la más próxima con ese nombre.
    const marked = done ? events.filter(item => fold(item.title) === fold(done[2]) && (!today || item.date >= today)).sort((a, b) => a.date < b.date ? -1 : 1)[0] : null
    if (marked) return { type: 'complete_event', id: marked.id, done: done[1] === 'Completar' }
    const listed = text.match(/^Eliminar: (.+)$/)?.[1], match = listed ? only(tasks.filter(item => fold(item.label) === fold(listed))) : null
    return match ? { type: 'delete_task', id: match.id } : null
  })
  return drafts.every(Boolean) ? drafts : null
}
/** Un plan con tareas llega solo como etiquetas: así se puede ajustar igual que uno de puros horarios. */
export function proposalFromReview(review) {
  const drafts = review ? draftsFromLabels(review.actionLabels) : null
  const actions = drafts?.filter(action => action.event) || []
  return actions.length && drafts.every(action => action.event || action.task) ? { id: review.id, originalRequest: review.originalRequest,
    actions, tasks: drafts.filter(action => action.task).map(action => action.task.label) } : null
}

/** Los cambios de la propuesta abierta, listos para mandarlos de nuevo. `null` si alguno no se puede leer. */
export function openDrafts({ pendingProposal, pendingReview, events = [], tasks = [] }, { today = null, date = null } = {}) {
  // Lo que se lee en pantalla no dice su aviso ni su lugar: si vino entera, vale la propuesta.
  const isWhole = !!pendingProposal && !pendingProposal.tasks?.length && (!pendingReview || pendingProposal.actions.length === pendingReview.actionLabels.length)
  const drafts = isWhole ? pendingProposal.actions : draftsFromLabels(pendingReview?.actionLabels || [], { events, tasks, date, today }) || pendingProposal?.actions || null
  return drafts?.length ? drafts.map(action => action.event ? { ...action, event: { section: 'evening', icon: 'event', ...action.event } } : action) : null
}
