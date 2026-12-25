import { createHash } from 'node:crypto'
import { ACTION_TYPES, getLimit } from './usageLimits.js'
import { NOVA_CHAT_MODEL, NOVA_DEEP_MODEL, NOVA_DEEP_TIER } from './novaRouter.js'
import { getModelPricing } from './aiPricing.js'
import { novaInputTokenLimit, paidAICallsEnabled } from './novaSafety.js'

const numeric = (key, fallback, ceiling) => {
  if (process.env[key] == null) return fallback
  const n = Number(process.env[key])
  // An explicit zero/invalid monetary cap is closed, never a higher fallback.
  return Number.isFinite(n) && n >= 0 ? Math.min(n, ceiling) : 0
}
export function budgetAlertPercentages() {
  if (process.env.AI_BUDGET_ALERT_PERCENTAGES == null) return [50, 75, 90]
  const parts = process.env.AI_BUDGET_ALERT_PERCENTAGES.split(',').map(part => part.trim())
  const values = parts.map(Number)
  if (!parts.length || parts.length > 5 || parts.some(part => !part) || values.some(value => !Number.isFinite(value) || value <= 0 || value > 100)) return []
  return [...new Set(values)].sort((a, b) => a - b)
}

// Chat reservations include both attempts. The separate photo endpoint keeps
// its own per-request limit but counts toward the same daily and 30-day totals.
const chatRequestCap = () => numeric('AI_MAX_COST_PER_REQUEST_USD', 0.01, 0.01)
// Un pedido complejo lo piensa un modelo más avanzado (pedido del dueño, 2026-12-25). Tope propio por pedido, dentro de
// los mismos totales por día y por mes, que no cambian. En la práctica cuesta unos dos centavos de dólar; el tope es
// para uno de muchas páginas.
const deepRequestCap = () => numeric('AI_MAX_COST_PER_DEEP_REQUEST_USD', 0.10, 0.10)
const requestCap = routes => routes.some(route => route?.deep) ? deepRequestCap() : chatRequestCap()
// Buscar en internet cuesta más que escribir: US$0,01 por búsqueda. Tope propio por pedido,
// dentro de los mismos totales por día y por mes.
const researchRequestCap = () => numeric('AI_MAX_COST_PER_RESEARCH_USD', 0.05, 0.05)
// Una investigación grande son varias búsquedas y una conclusión bien escrita (pedido del dueño, 2026-12-25). Cuesta
// menos de diez centavos de dólar, y por el tope de cada persona alcanza para una al día.
const reportRequestCap = () => numeric('AI_MAX_COST_PER_REPORT_USD', 0.12, 0.12)
export function admissionPolicy({ photo = false, research = false, deep = false, report = false } = {}) {
  return {
    // Conversar es responder corto y seguido («sí», «a las 5», «bórrala»): con 5 por
    // minuto se cortaba una charla normal. El gasto lo limitan los topes de abajo.
    // Nombre nuevo a propósito: Vercel conserva AI_USER_REQUESTS_PER_MINUTE en 5, y ese
    // valor pisaba este sin que se notara. El chequeo diario muestra el que rige.
    requests_per_minute: Math.floor(numeric('AI_USER_MESSAGES_PER_MINUTE', 15, 30)),
    // Lo que Focus averigua por su cuenta va de a uno y no frena la conversación.
    max_concurrent: research ? 1 : 2, lease_seconds: report ? 110 : deep ? 70 : 55,
    // Total de todos los usuarios juntos: US$1 al día y US$15 en 30 días (aprobado por el dueño, 2026-12-21).
    daily_budget_usd: numeric('AI_DAILY_BUDGET_USD', 1, 1), monthly_budget_usd: numeric('AI_MONTHLY_BUDGET_USD', 15, 15),
    // Red de seguridad por persona, invisible en uso normal: 30 mensajes cuestan unos
    // US$0,03. Un entorno no puede subirla; así nadie agota solo el total de todos.
    user_daily_budget_usd: numeric('AI_USER_DAILY_BUDGET_USD', 0.15, 0.15), user_monthly_budget_usd: numeric('AI_USER_MONTHLY_BUDGET_USD', 1.50, 1.50),
    request_budget_usd: photo ? numeric('AI_MAX_COST_PER_REQUEST_USD', 0.05, 0.05) : report ? reportRequestCap() : research ? researchRequestCap() : deep ? deepRequestCap() : chatRequestCap(),
    sol_daily_budget_usd: numeric('AI_SOL_DAILY_BUDGET_USD', 0.50, 100),
    sol_monthly_budget_usd: numeric('AI_SOL_MONTHLY_BUDGET_USD', 3, 1000),
    sol_user_daily_requests: Math.floor(numeric('AI_SOL_USER_DAILY_REQUESTS', 2, 100)),
    sol_user_monthly_requests: Math.floor(numeric('AI_SOL_USER_MONTHLY_REQUESTS', 10, 1000)),
    sol_enabled: false,
    economy_percent: numeric('AI_ECONOMY_BUDGET_PERCENT', 90, 100),
    alert_percentages: budgetAlertPercentages(),
    sol_share_alert_percent: numeric('AI_SOL_SHARE_ALERT_PERCENT', 5, 100),
    sol_share_min_requests: Math.floor(numeric('AI_SOL_SHARE_MIN_REQUESTS', 20, 10000)),
  }
}
/**
 * ¿Queda para algo más caro que conversar (el modelo avanzado, buscar en internet)? Lo ya gastado incluye lo que se
 * aparta para este pedido. Un cuarto del total de todos, y de lo de cada persona en el mes, es siempre para conversar.
 * La base avisa desde la mitad del presupuesto: con ese aviso, un tercer encargo en el día ya se rechazaba.
 */
export function roomForMore(admission = {}) {
  if (['economy', 'blocked'].includes(admission.budget_level)) return false
  const policy = admissionPolicy()
  return [['daily_spent_usd', 'daily_budget_usd', 0.75], ['monthly_spent_usd', 'monthly_budget_usd', 0.75], ['user_daily_spent_usd', 'user_daily_budget_usd', 0.9],
    ['user_monthly_spent_usd', 'user_monthly_budget_usd', 0.75]].every(([spent, cap, share]) => admission[spent] == null || Number(admission[spent]) <= policy[cap] * share)
}
/**
 * El mismo permiso, si de lo apartado se usa menos. La base calcula el nivel contando lo apartado entero: a quien ya había
 * usado tres centavos en el día se le rechazaba una investigación grande, aunque la versión corta cabía.
 */
export function withLessReserved(admission, lessUSD) {
  const policy = admissionPolicy(), spent = [['daily_spent_usd', 'daily_budget_usd'], ['monthly_spent_usd', 'monthly_budget_usd'], ['user_daily_spent_usd', 'user_daily_budget_usd'], ['user_monthly_spent_usd', 'user_monthly_budget_usd']]
  if (!(lessUSD > 0) || !spent.every(([key]) => admission[key] != null)) return admission
  const left = Object.fromEntries(spent.map(([key]) => [key, Number(admission[key]) - lessUSD])), percent = 100 * Math.max(...spent.map(([key, cap]) => left[key] / policy[cap]))
  return { ...admission, ...left, budget_level: percent >= 100 ? 'blocked' : percent >= policy.economy_percent ? 'economy' : percent >= Math.min(...policy.alert_percentages) ? 'alert' : 'normal' }
}
export function quotaLimits(plan, actionType) {
  const cfg = getLimit(plan, actionType)
  if (!cfg || cfg.enabled === false) return {}
  return Object.fromEntries(['daily', 'weekly', 'monthly'].filter(key => Number.isInteger(cfg[key])).map(key => [key, cfg[key]]))
}
export function reserveAttemptCost(route, inputTokens = route?.inputTokens ?? novaInputTokenLimit()) {
  if (!route || !Number.isInteger(inputTokens) || inputTokens < 1 || !Number.isInteger(route.maxOutputTokens) || route.maxOutputTokens < 1) {
    throw Object.assign(new Error('invalid_token_reservation'), { code: 'invalid_token_reservation' })
  }
  const pricing = getModelPricing(route.model, { conservative: true, requireCurrent: true, inputTokens })
  if (!pricing || pricing.provider !== route.provider) throw Object.assign(new Error('pricing_unavailable'), { code: 'pricing_unavailable' })
  // Reserve the largest documented cache-write price even when the static
  // prefix hits cache, so caching cannot make the reservation optimistic.
  // La cota de entrada cuenta bytes y sale al doble de lo que cobra el proveedor (medido: 5.700 a 6.500 de unos 12.000).
  // Con un modelo caro, apartar ese doble dejaba sin cupo pedidos que sí cabían.
  const counted = route.deep ? Math.ceil(inputTokens * 0.65) : inputTokens
  return Math.ceil((counted * Math.max(pricing.input, pricing.cacheWrite || 0,
    pricing.cacheWrite5m || 0, pricing.cacheWrite1h || 0) + route.maxOutputTokens * pricing.output) / 1000) / 1000
}
export function reserveRequestCost(routes) {
  if (!Array.isArray(routes) || routes.length < 1 || routes.length > 2) throw Object.assign(new Error('invalid_attempt_count'), { code: 'invalid_attempt_count' })
  const amount = Math.round(routes.reduce((sum, route) => sum + reserveAttemptCost(route), 0) * 1000) / 1000
  if (amount > requestCap(routes)) throw Object.assign(new Error('request_cost_limit'), { code: 'request_cost_limit' })
  return amount
}
/**
 * Un mensaje largo pide más espacio del que pagan dos intentos en el peor caso. La
 * respuesta se ajusta a lo que el tope permite y se aparta el tope completo: el
 * segundo intento solo parte si lo que costó de verdad el primero le deja lugar.
 */
export function affordableRoute(route) {
  // Al modelo avanzado se le deja además el lugar de un segundo intento con el rápido, por si falla.
  const cap = route.deep ? deepRequestCap() - chatRequestCap() : chatRequestCap()
  let maxOutputTokens = route.maxOutputTokens
  while (maxOutputTokens > 1024 && reserveAttemptCost({ ...route, maxOutputTokens }) > cap) maxOutputTokens = Math.max(1024, maxOutputTokens - 256)
  return maxOutputTokens === route.maxOutputTokens ? route : { ...route, maxOutputTokens }
}
/**
 * Con la primera respuesta ya se sabe cuánto espacio ocupa la segunda: pide lo que
 * cabe en lo que queda del tope, o nada (null) si no alcanza para escribirla entera.
 */
export function routeWithin(route, budgetUSD, neededTokens) {
  let maxOutputTokens = route.maxOutputTokens
  while (maxOutputTokens >= neededTokens && reserveAttemptCost({ ...route, maxOutputTokens }) > budgetUSD) maxOutputTokens -= 128
  return maxOutputTokens >= Math.max(1, neededTokens) ? { ...route, maxOutputTokens } : null
}
export function reserveWithinCap(routes) {
  reserveRequestCost(routes.slice(0, 1))
  return Math.min(requestCap(routes), Math.round(routes.reduce((sum, route) => sum + reserveAttemptCost(route), 0) * 1000) / 1000)
}
const admissionOperations = new Set(['focus_ai_admit', 'focus_ai_begin_attempt', 'focus_ai_settle_attempt',
  'focus_ai_consume', 'focus_ai_finish', 'focus_ai_model_metrics', 'focus_ai_get_control', 'focus_ai_set_control', 'durable_replay_read'])
function admissionDiagnostic(operation, outcome, started, signal, error) {
  // Operational categories only: never log RPC arguments, IDs, error messages,
  // SQL details, fingerprints or the private cached response.
  const failure = signal?.aborted || ['AbortError', 'TimeoutError'].includes(error?.name) ? 'timeout'
    : ['ECONNRESET', 'ETIMEDOUT', 'ECONNREFUSED', 'EAI_AGAIN'].includes(error?.code) ? 'transport_error' : outcome
  console.warn('[nova_admission]', JSON.stringify({ operation: admissionOperations.has(operation) ? operation : 'unknown',
    outcome: failure, duration_ms: Math.max(0, Date.now() - started) }))
}
export async function admissionRPC(admin, name, args) {
  // A recorded begin ACK timed out at 3002ms before any provider call. Give only
  // that authorization up to 5s, within the runtime's existing 43s clock and the
  // transport's 6s cap. Keep the post-provider settlement/finalization tail at
  // 3s per operation; never retry a mutating RPC after an uncertain ACK.
  const started = Date.now(), signal = AbortSignal.timeout(name === 'focus_ai_begin_attempt' ? 5000 : 3000)
  if (typeof admin?.rpc !== 'function') {
    admissionDiagnostic(name, 'missing_client', started)
    return { status: 'unavailable' }
  }
  try {
    let query = admin.rpc(name, args)
    if (typeof query?.abortSignal === 'function') query = query.abortSignal(signal)
    const { data, error } = await query
    if (error || !data || typeof data.status !== 'string') {
      admissionDiagnostic(name, error ? 'database_error' : 'malformed_response', started, signal, error)
      return { status: 'unavailable' }
    }
    if (data.status === 'unavailable') admissionDiagnostic(name, 'database_unavailable', started)
    for (const alert of Array.isArray(data.budget_alerts) ? data.budget_alerts : []) {
      if (typeof alert.scope === 'string' && Number.isFinite(Number(alert.threshold_percent))) {
        console.warn('[ai_budget_alert]', JSON.stringify({ id: alert.id, scope: alert.scope,
          period_start: alert.period_start, threshold_percent: Number(alert.threshold_percent), snapshot: alert.snapshot }))
      }
    }
    if (data.reservation_overrun === true) console.warn('[ai_budget_alert]', JSON.stringify({ scope: 'reservation_overrun' }))
    return data
  } catch (error) {
    admissionDiagnostic(name, 'database_error', started, signal, error)
    return { status: 'unavailable' }
  }
}

export async function recoverNovaReplay({ admin, userId, requestId, message, actionType }) {
  // One read after uncertain admission, never another mutating admission or a
  // provider authorization. A completed row is immutable until TTL/account
  // cleanup; ownership, exact intent and expiry must still match after the read.
  const started = Date.now(), signal = AbortSignal.timeout(1500)
  const unavailable = () => ({ status: 'unavailable' })
  if (typeof admin?.from !== 'function' || !userId || !requestId || typeof message !== 'string' || !actionType) return unavailable()
  const fingerprint = createHash('sha256').update(message.trim()).digest('hex')
  try {
    const query = admin.from('focus_ai_requests')
      .select('user_id,request_id,fingerprint,action_type,state,response_expires_at,response')
      .eq('user_id', userId).eq('request_id', requestId).eq('fingerprint', fingerprint).eq('action_type', actionType)
      .in('state', ['completed', 'failed']).gt('response_expires_at', new Date(started).toISOString()).limit(1).maybeSingle()
    if (typeof query?.abortSignal !== 'function') return unavailable()
    const { data, error } = await query.abortSignal(signal)
    if (error || signal.aborted) {
      admissionDiagnostic('durable_replay_read', 'database_error', started, signal, error)
      return unavailable()
    }
    const cached = data?.response
    if (!data || data.user_id !== userId || data.request_id !== requestId || data.fingerprint !== fingerprint
      || data.action_type !== actionType || !Number.isFinite(Date.parse(data.response_expires_at))
      || Date.parse(data.response_expires_at) <= Date.now()
      || !((data.state === 'completed' && cached?.httpStatus === 200) || (data.state === 'failed' && cached?.httpStatus === 503))
      || cached.body?.requestId !== requestId || !Array.isArray(cached.body.actions) || !Array.isArray(cached.body.proposed_actions)) {
      admissionDiagnostic('durable_replay_read', 'not_recoverable', started)
      return unavailable()
    }
    admissionDiagnostic('durable_replay_read', 'recovered', started)
    return { status: 'replay', response: cached }
  } catch (error) {
    admissionDiagnostic('durable_replay_read', 'database_error', started, signal, error)
    return unavailable()
  }
}
export async function admitNovaRequest({ admin, userId, requestId, message, actionType, plan, reserveUSD, modelAttemptsRequired = false, research = false, deep = false, report = false }) {
  if (!paidAICallsEnabled()) return { status: 'unavailable', reason: 'paid_ai_disabled' }
  const policy = { ...admissionPolicy({ photo: actionType === ACTION_TYPES.PHOTO_ANALYSIS, research, deep, report }), model_attempts_required: modelAttemptsRequired }
  if (reserveUSD > policy.request_budget_usd) return { status: 'budget', budget_level: 'blocked' }
  if (!policy.alert_percentages.length || policy.economy_percent <= 0 || policy.sol_share_alert_percent <= 0) return { status: 'unavailable', reason: 'invalid_alert_policy' }
  if (['daily_budget_usd','monthly_budget_usd','user_daily_budget_usd','user_monthly_budget_usd','request_budget_usd'].some(key => policy[key] <= 0)) return { status: 'budget', budget_level: 'blocked' }
  return admissionRPC(admin, 'focus_ai_admit', { p_user_id: userId, p_request_id: requestId,
    p_fingerprint: createHash('sha256').update(message.trim()).digest('hex'), p_action_type: actionType,
    p_limits: quotaLimits(plan, actionType), p_reserve_usd: reserveUSD, p_policy: policy })
}
export const consumeNovaQuota = ({ admin, userId, requestId, leaseId, actionType, plan }) => admissionRPC(admin, 'focus_ai_consume', {
  p_user_id: userId, p_request_id: requestId, p_lease_id: leaseId, p_action_type: actionType, p_limits: quotaLimits(plan, actionType) })
export const finishNovaRequest = ({ admin, userId, requestId, leaseId, response, actualUSD, outcome }) => admissionRPC(admin, 'focus_ai_finish', {
  p_user_id: userId, p_request_id: requestId, p_lease_id: leaseId, p_response: response,
  p_actual_usd: actualUSD, p_outcome: outcome })

export async function beginNovaAttempt({ admin, userId, requestId, leaseId, attemptIndex, route, reserveUSD }) {
  if (!paidAICallsEnabled()) return { status: 'unavailable', reason: 'paid_ai_disabled' }
  const known = route?.model === NOVA_CHAT_MODEL && route.tier === 'luna' || route?.model === NOVA_DEEP_MODEL && route.tier === NOVA_DEEP_TIER
  if (route?.provider !== 'openai' || !known) {
    return { status: 'unavailable', reason: 'invalid_model' }
  }
  const rawReason = route.reason || route.escalationReason || 'unspecified'
  const reason = typeof rawReason === 'string' && /^[a-zA-Z0-9_:-]{1,96}$/.test(rawReason) ? rawReason : 'unspecified'
  return admissionRPC(admin, 'focus_ai_begin_attempt', { p_user_id: userId, p_request_id: requestId,
    p_lease_id: leaseId, p_attempt_index: attemptIndex, p_model: route.model, p_tier: route.tier,
    p_reserve_usd: reserveUSD ?? reserveAttemptCost(route), p_policy: admissionPolicy({ deep: route.deep === true }), p_reason: reason })
}
export const settleNovaAttempt = ({ admin, userId, requestId, leaseId, attemptIndex, actualUSD, outcome }) => admissionRPC(admin, 'focus_ai_settle_attempt', {
  p_user_id: userId, p_request_id: requestId, p_lease_id: leaseId, p_attempt_index: attemptIndex,
  p_actual_usd: actualUSD ?? null, p_outcome: outcome })
export const novaModelMetrics = ({ admin }) => admissionRPC(admin, 'focus_ai_model_metrics', { p_policy: admissionPolicy() })
export const novaPaidControl = ({ admin }) => admissionRPC(admin, 'focus_ai_get_control', {})
export const setNovaPaidControl = ({ admin, enabled }) => admissionRPC(admin, 'focus_ai_set_control', { p_paid_enabled: enabled })
