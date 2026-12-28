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
export function permitsProposalDecision(message, decision) {
  const text = String(message).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
    .replace(/[¡!¿?.,;]/g, '').trim().replace(/\s+/g, ' ')
  return decision === 'confirm'
    ? text.length <= 60 && accepts.test(text)
    // Descartar no cambia nada guardado: basta con que diga que no, sin pedir otra cosa.
    : text.length <= 80 && /^(?:(?:no|nah|mejor|ya no|pucha|uy|perdon|espera) ?)*(?:no|nada|dej\w+|cancel\w+|descart\w+|olvid\w+|borr\w+ la propuesta)\b/.test(text)
      && !/\d|\b(?:pero|solo|excepto|menos|salvo|cambia\w*|pon\w*|mueve\w*|agrega\w*|agenda\w*|hoy|manana|tarde|noche|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/.test(text)
}

const fold = value => String(value || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9ñ ]+/g, ' ').replace(/\s+/g, ' ').trim()
const labelKey = label => {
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
  const wanted = labels.filter(label => !kept.some(task => label === `Añadir tarea: ${task}`)).map(labelKey), said = fold(message), left = actions.map(action => actionKey(action, events, tasks)).filter(Boolean)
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
/** En qué parte de Tareas va, según su fecha. Sin fecha no es «de hoy»: así quedaba en Hoy todos los días, como si la persona la hubiera elegido. */
export const taskShelf = (date, today) => !date ? 'algún día' : today && date > today ? 'semana' : 'hoy'
export const inReview = (action, labels, events, tasks) => {
  const key = actionKey(action, events, tasks)
  return !!key && labels.some(label => { const item = labelKey(label); return item?.kind === key.kind && item.name === key.name })
}
/** Las etiquetas vueltas a sus cambios, para sumarles lo nuevo. Null si alguna no se puede. */
export function draftsFromLabels(labels, { events = [], tasks = [], date = null } = {}) {
  const only = list => list.length === 1 ? list[0] : null
  const hour = event => { const [, h, m, half] = String(event.time || '').match(/^(\d{1,2}):(\d{2})\s*(AM|PM)?/i) || []; return h ? `${String(Number(h) % (half ? 12 : 24) + (/pm/i.test(half || '') ? 12 : 0)).padStart(2, '0')}:${m}` : '' }
  const drafts = labels.map(label => {
    const text = String(label), task = text.match(/^Añadir tarea: (.+)$/)?.[1]
    if (task) return { type: 'add_task', task: { label: task, priority: 'Media', category: taskShelf(date), linkedEventId: null, parentTaskId: null, date } }
    const [, title, day, time, endTime] = text.match(/^Crear: (.+) · (\d{4}-\d{2}-\d{2}) · (\d{1,2}:\d{2}(?: [AP]M)?)(?:–(\d{1,2}:\d{2}(?: [AP]M)?))?$/) || []
    if (title) return { type: 'add_event', event: { title, date: day, time, endTime: endTime || null } }
    const [, gone, number, clock] = text.match(/^Eliminar: (.+) · (\d{1,2}) [^·]+ · (\d{2}:\d{2})$/) || []
    if (gone) {
      const event = only(events.filter(item => fold(item.title) === fold(gone) && Number(String(item.date).slice(8)) === Number(number) && hour(item) === clock))
      return event ? { type: 'delete_event', id: event.id } : null
    }
    const [, placed, on] = text.match(/^Editar (.+): (\d{4}-\d{2}-\d{2})$/) || [], pendingTask = placed ? only(tasks.filter(item => fold(item.label) === fold(placed))) : null
    if (pendingTask) return { type: 'edit_task', id: pendingTask.id, updates: { date: on } }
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
