/**
 * Cuántos cambios caben en un mensaje. Un dictado de dos minutos trae unos 25; con
 * 12 se rechazaba el mensaje entero. iOS y la web usan el mismo número.
 */
export const NOVA_MAX_ACTIONS = 30
// Review context describes an immutable client proposal, never saved state.
export function sanitizePendingReview(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw) ||
      typeof raw.id !== 'string' || !/^[a-zA-Z0-9_-]{1,128}$/.test(raw.id) ||
      typeof raw.originalRequest !== 'string' || !raw.originalRequest.trim() || raw.originalRequest.length > 4000 ||
      !Array.isArray(raw.actionLabels) || !raw.actionLabels.length || raw.actionLabels.length > NOVA_MAX_ACTIONS ||
      raw.actionLabels.some(label => typeof label !== 'string' || !label.trim() || label.length > 400)) return null
  return { id: raw.id, originalRequest: raw.originalRequest, actionLabels: [...raw.actionLabels] }
}

// «Ya, agéndalo», «dale porfa», «ok, guárdalos todos». Cualquier otra palabra
// («solo la primera», «pero más tarde») deja de ser un sí a todo el lote.
const yes = '(?:si|sip|sipo|ya|dale|ok|okay|vale|claro|perfecto|genial|de acuerdo|esta bien|confirmo|confirmar|aplicar|aplica|hazlo|hagamoslo)'
const order = '(?:(?:aplica|agenda|anota|guarda|crea|programa|pon)(?:me)?(?:l[oa]s?| la propuesta)(?: (?:todo|todos|todas|ambos|ambas))?)'
const accepts = new RegExp(`^(?:(?:bueno|buena|excelente|me (?:gusta|tinca|sirve|parece(?: bien)?)) )*(?:${yes}|${order})(?: (?:${yes}|${order}|po|por ?fa|porfis|por favor|gracias|entonces|altiro|asi))*$`)
// Authorization check AFTER model interpretation; never a route around OpenAI.
export function permitsProposalDecision(message, decision) {
  const text = String(message).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
    .replace(/[¡!¿?.,;]/g, '').trim().replace(/\s+/g, ' ')
  return decision === 'confirm'
    ? text.length <= 60 && accepts.test(text)
    : /^(?:no|mejor no|cancelar|cancela(?: la propuesta)?|descartar|descarta(?: la propuesta)?)(?: por favor)?$/.test(text)
}
