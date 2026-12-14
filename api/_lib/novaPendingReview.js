// Review context describes an immutable client proposal, never saved state.
export function sanitizePendingReview(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw) ||
      typeof raw.id !== 'string' || !/^[a-zA-Z0-9_-]{1,128}$/.test(raw.id) ||
      typeof raw.originalRequest !== 'string' || !raw.originalRequest.trim() || raw.originalRequest.length > 4000 ||
      !Array.isArray(raw.actionLabels) || !raw.actionLabels.length || raw.actionLabels.length > 12 ||
      raw.actionLabels.some(label => typeof label !== 'string' || !label.trim() || label.length > 400)) return null
  return { id: raw.id, originalRequest: raw.originalRequest, actionLabels: [...raw.actionLabels] }
}

// Authorization check AFTER model interpretation; never a route around OpenAI.
export function permitsProposalDecision(message, decision) {
  const text = String(message).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
    .replace(/[¡!¿?.,;]/g, '').trim().replace(/\s+/g, ' ')
  return decision === 'confirm'
    ? /^(?:si(?: aplica(?:lo| la propuesta)?| confirmo)?|dale|confirmo|confirmar|aplicar|aplica(?:lo| la propuesta)?|hazlo|de acuerdo)(?: por favor)?$/.test(text)
    : /^(?:no|mejor no|cancelar|cancela(?: la propuesta)?|descartar|descarta(?: la propuesta)?)(?: por favor)?$/.test(text)
}
