import { pendingReviewContext } from './pendingProposal.js'
import { targetsUnchanged } from './assistantContract.js'
import { applySuggestion } from './actionToSuggestion.js'

export function resolveProposalDecision(decision, expected, { suggestions, handlers, approve, reject }) {
  const current = pendingReviewContext(suggestions)
  const failure = message => ({ ok: false, message, receipts: [] })
  if (!expected || decision.id !== expected.id || !['confirm', 'discard'].includes(decision.decision) ||
      JSON.stringify(current) !== JSON.stringify(expected)) return failure('La propuesta cambió. Revisa la versión actual.')
  if (decision.decision === 'discard') {
    const saved = expected.items.map(item => reject(item.id))
    return saved.every(Boolean) ? { ok: true, message: 'Descarté la propuesta.', receipts: [] }
      : failure('No pude cerrar toda la propuesta. Revisa su estado.')
  }
  // Check the entire reviewed snapshot before the first mutation. Apply the
  // original action IDs, never a fresh interpretation of the affected items.
  if (expected.items.some(item => !targetsUnchanged(item.payload, handlers))) return failure('Los elementos cambiaron desde la propuesta. Pide una nueva revisión.')
  const receipts = []
  for (const item of expected.items) {
    const result = applySuggestion(item, handlers)
    if (!result.ok) return { ...result, receipts }
    receipts.push(result)
    if (!approve(item.id)) return { ok: false, message: 'El cambio quedó guardado, pero no pude cerrar la propuesta. Revisa su estado antes de repetirla.', receipts }
  }
  return { ok: true, message: receipts.map(item => item.message).join(' '), receipts }
}
