// Chequeo de salud del asistente sin llamar a ningún modelo (costo cero).
// Se sirve como /api/health (rewrite a focus-assistant?health=1) para no sumar
// otra función serverless: el plan Hobby de Vercel permite 12 y ya hay 12.
//
// El correo de acceso (Resend) se revisa solo por configuración: sin él nadie
// puede iniciar sesión, pero el chat de quien ya entró sigue funcionando.
//
// Sin credencial responde solo el estado general, sin consultar la base.
// Con 'Authorization: Bearer <CRON_SECRET>' (el chequeo diario de GitHub
// Actions) también revisa la base (control de pago y presupuesto) y si OpenAI
// acepta la clave.
// Nunca devuelve claves, IDs de usuario ni montos por usuario.

import { getModelPricing, getPricingReviewStatus } from './aiPricing.js'
import { admissionPolicy, novaModelMetrics, novaPaidControl } from './novaAdmission.js'
import { paidAICallsEnabled } from './novaSafety.js'
import { getApnsConfig } from './apns.js'
import { setCorsHeaders } from './security.js'

const CHAT_MODELS = ['gpt-5.6-luna', 'gpt-5.6-terra']
const RANK = { ok: 0, warn: 1, fail: 2 }

const has = name => typeof process.env[name] === 'string' && process.env[name].trim().length > 0
const check = (status, detail = {}) => ({ status, ...detail })

export function deployedRevision(env = process.env) {
  return /^[a-f0-9]{40}$/.test(env.VERCEL_GIT_COMMIT_SHA || '') ? env.VERCEL_GIT_COMMIT_SHA : null
}

/** Chequeos que solo leen variables de entorno y código. */
export function staticHealthChecks({ now = new Date() } = {}) {
  const review = getPricingReviewStatus(now)
  const chatModels = Object.fromEntries(CHAT_MODELS.map(model =>
    [model, !!getModelPricing(model, { at: now, requireCurrent: true })]))
  const pricingStatus = review.state === 'expired' || !Object.values(chatModels).every(Boolean) ? 'fail'
    : review.state === 'current' ? 'ok' : 'warn'
  const policy = admissionPolicy()
  const budgetConfigured = ['daily_budget_usd', 'monthly_budget_usd', 'user_daily_budget_usd',
    'user_monthly_budget_usd', 'request_budget_usd', 'requests_per_minute',
    'economy_percent', 'sol_share_alert_percent'].every(key => policy[key] > 0)
    && policy.alert_percentages.length > 0
  const apns = getApnsConfig()
  return {
    paid_ai: check(paidAICallsEnabled() ? 'ok' : 'fail', { enabled: paidAICallsEnabled() }),
    pricing: check(pricingStatus, { ...review, chat_models: chatModels }),
    openai_key: check(has('OPENAI_API_KEY') ? 'ok' : 'fail'),
    supabase: check(has('SUPABASE_SERVICE_ROLE_KEY') && (has('SUPABASE_URL') || has('VITE_SUPABASE_URL')) ? 'ok' : 'fail'),
    // Fotos (web) y push: su falta no detiene el chat, pero hay que verla.
    login_email: check(has('RESEND_API_KEY') && has('EMAIL_FROM') ? 'ok' : 'warn'),
    anthropic_key: check(has('ANTHROPIC_API_KEY') ? 'ok' : 'warn'),
    apns: check(apns.configured ? (apns.environment === 'production' ? 'ok' : 'warn') : 'warn',
      { configured: apns.configured, environment: apns.environment }),
    budget_policy: check(budgetConfigured ? 'ok' : 'fail', {
      daily_budget_usd: policy.daily_budget_usd, monthly_budget_usd: policy.monthly_budget_usd,
      requests_per_minute: policy.requests_per_minute, user_daily_budget_usd: policy.user_daily_budget_usd,
      user_monthly_budget_usd: policy.user_monthly_budget_usd, request_budget_usd: policy.request_budget_usd }),
  }
}

/**
 * Pregunta a OpenAI si acepta la clave y si la cuenta tiene acceso al modelo del
 * chat. Consultar un modelo no genera tokens ni costo. No comprueba el saldo.
 */
export async function providerHealthCheck({ fetchImpl = fetch, timeoutMs = 8000 } = {}) {
  const key = process.env.OPENAI_API_KEY?.trim()
  if (!key) return check('fail', { reason: 'no_key' })
  try {
    const response = await fetchImpl(`https://api.openai.com/v1/models/${CHAT_MODELS[0]}`, {
      headers: { Authorization: `Bearer ${key}` }, signal: AbortSignal.timeout(timeoutMs) })
    if (response.ok) return check('ok', { model: CHAT_MODELS[0] })
    // Una clave rechazada o sin acceso al modelo apaga el chat; un 429/5xx es pasajero.
    return check([401, 403, 404].includes(response.status) ? 'fail' : 'warn', { http_status: response.status })
  } catch { return check('warn', { reason: 'unreachable' }) }
}

/** Chequeos que leen la base con service_role. Sin llamadas a modelos. */
export async function databaseHealthChecks({ admin }) {
  if (!admin) return { paid_control: check('fail', { reason: 'no_admin' }), budget: check('fail', { reason: 'no_admin' }) }
  const [control, metrics] = await Promise.all([novaPaidControl({ admin }), novaModelMetrics({ admin })])
  const paidControl = control?.status === 'ok'
    ? check(control.paid_enabled === true ? 'ok' : 'fail', { paid_enabled: control.paid_enabled === true })
    : check('fail', { reason: 'unavailable' })
  const level = typeof metrics?.budget_level === 'string' ? metrics.budget_level : null
  const number = value => Number.isFinite(Number(value)) ? Number(Number(value).toFixed(4)) : null
  const budget = metrics?.status !== 'ok' || !level ? check('fail', { reason: 'unavailable' })
    : check(level === 'blocked' ? 'fail' : level === 'normal' ? 'ok' : 'warn', {
      level, daily_spent_usd: number(metrics.daily_spent_usd), monthly_spent_usd: number(metrics.monthly_spent_usd) })
  return { paid_control: paidControl, budget }
}

export function overallStatus(checks) {
  return Object.values(checks).reduce((worst, item) =>
    RANK[item.status] > RANK[worst] ? item.status : worst, 'ok')
}

function authorized(req) {
  const expected = process.env.CRON_SECRET?.trim()
  const header = req.headers?.authorization
  return !!expected && typeof header === 'string' && header.trim() === `Bearer ${expected}`
}

export default async function handleHealth(req, res, { getAdmin, fetchImpl } = {}) {
  setCorsHeaders(req, res, { methods: 'GET, OPTIONS' })
  res.setHeader('Cache-Control', 'no-store, max-age=0')
  if (req.method === 'OPTIONS') return res.status(200).end()
  if (req.method !== 'GET') return res.status(405).json({ error: 'method_not_allowed' })
  const detailed = authorized(req)
  if (!detailed && req.headers?.authorization) return res.status(401).json({ error: 'unauthorized' })
  const checks = staticHealthChecks()
  if (detailed) {
    checks.openai_live = await providerHealthCheck({ fetchImpl })
    try {
      Object.assign(checks, await databaseHealthChecks({ admin: getAdmin?.() }))
    } catch {
      checks.paid_control = checks.budget = check('fail', { reason: 'unavailable' })
    }
  }
  const status = overallStatus(checks)
  const body = { status, revision: deployedRevision(), checked_at: new Date().toISOString() }
  if (detailed) body.checks = checks
  if (detailed && status === 'fail') console.error(JSON.stringify({ level: 'error', event: 'focus_health_failed',
    failing: Object.entries(checks).filter(([, value]) => value.status === 'fail').map(([key]) => key) }))
  return res.status(status === 'fail' ? 503 : 200).json(body)
}
