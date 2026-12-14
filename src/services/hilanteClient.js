import { apiFetch } from '../lib/apiClient'
import { readPreferenceSync } from '../hooks/useAppPreferences'
import { assistantTaskContext } from '../utils/assistantTaskContext.js'
import { completedRetryableFailure } from '../utils/assistantContract.js'

// Home, chat and their dictation send actions share this transport. No parser
// or generated success message is permitted on an unavailable transport.
export async function callFocusAssistant({ message, events, tasks, memories, history, requestId,
  pendingProposal, pendingReview, discussedEventIds }) {
  let response
  try {
    response = await apiFetch('/api/focus-assistant', {
      method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Request-Id': requestId },
      body: JSON.stringify({ message, events, tasks: assistantTaskContext(tasks, message, history),
        history, memories, discussedEventIds, pendingProposal: pendingProposal || undefined,
        pendingReview: pendingReview ? { id: pendingReview.id, originalRequest: pendingReview.originalRequest,
          actionLabels: pendingReview.actionLabels } : undefined,
        clientNow: Date.now(), clientTimezone: Intl.DateTimeFormat().resolvedOptions().timeZone || 'UTC',
        novaPersonality: readPreferenceSync('novaPersonality') }),
    })
  } catch (error) {
    if (error?.code === 'assistant_updating') throw error
    const code = ['AbortError', 'TimeoutError'].includes(error?.name) ? 'timeout' : 'network_error'
    throw Object.assign(new Error(code), { code })
  }
  let data
  try { data = await response.json() } catch {
    if (response.ok) throw Object.assign(new Error('No pude verificar la respuesta de Hilante. Tu mensaje sigue aquí.'), { code: 'invalid_response' })
    data = {}
  }
  if (!data || typeof data !== 'object' || Array.isArray(data)) {
    throw Object.assign(new Error('No pude verificar la respuesta de Hilante. Tu mensaje sigue aquí.'), { code: 'invalid_response' })
  }
  if (!response.ok) {
    const message = data.message || ({ auth_required: 'Inicia sesión para hablar con Hilante.',
      quota_exceeded: 'Llegaste al límite de uso de Hilante.', ai_budget_reached: 'Se alcanzó el presupuesto de IA.',
      rate_limit: 'Espera unos segundos antes de volver a enviar.' }[data.error]) || 'Hilante no está disponible. Tu mensaje sigue aquí.'
    throw Object.assign(new Error(message), { code: data.error, status: response.status,
      completedRetryable: completedRetryableFailure(response.status, data, requestId) })
  }
  return data
}
