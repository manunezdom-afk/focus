import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import handler from '../api/focus-assistant.js'
import { staticHealthChecks, databaseHealthChecks, providerHealthCheck, overallStatus } from '../api/_lib/aiHealth.js'
import { PRICING_REVIEW_UNTIL, PRICING_GRACE_DAYS } from '../api/_lib/aiPricing.js'

const ENV_KEYS = ['OPENAI_API_KEY', 'SUPABASE_URL', 'SUPABASE_SERVICE_ROLE_KEY', 'ANTHROPIC_API_KEY',
  'CRON_SECRET', 'AI_PAID_CALLS_ENABLED', 'APNS_TEAM_ID', 'APNS_KEY_ID', 'APNS_PRIVATE_KEY', 'VITE_SUPABASE_URL',
  'AI_ECONOMY_BUDGET_PERCENT', 'AI_SOL_SHARE_ALERT_PERCENT', 'AI_USER_MESSAGES_PER_MINUTE']

function withEnv(values, fn) {
  const saved = Object.fromEntries(ENV_KEYS.map(key => [key, process.env[key]]))
  for (const key of ENV_KEYS) delete process.env[key]
  Object.assign(process.env, values)
  const restore = () => { for (const key of ENV_KEYS) { if (saved[key] == null) delete process.env[key]; else process.env[key] = saved[key] } }
  try {
    const result = fn()
    if (result?.then) return result.finally(restore)
    restore()
    return result
  } catch (error) { restore(); throw error }
}

async function invoke({ method = 'GET', headers = {} } = {}) {
  const result = { headers: {} }
  const response = { setHeader(key, value) { result.headers[key] = value }, status(value) { result.status = value; return this },
    json(value) { result.body = value; return this }, end() { return this } }
  await handler({ method, headers, query: { health: '1' } }, response)
  return result
}

const configured = { OPENAI_API_KEY: 'sk-test', SUPABASE_URL: 'https://x.supabase.co', SUPABASE_SERVICE_ROLE_KEY: 'service',
  ANTHROPIC_API_KEY: 'ant', CRON_SECRET: 'cron-secret' }

test('health: rewrite /api/health reutiliza focus-assistant (sin función nueva)', () => {
  const config = JSON.parse(readFileSync(new URL('../vercel.json', import.meta.url), 'utf8'))
  assert.ok(config.rewrites.some(rule => rule.source === '/api/health' && rule.destination === '/api/focus-assistant?health=1'))
})

test('health: sin claves de OpenAI o Supabase falla con 503 y no expone valores', async () => {
  await withEnv({}, async () => {
    const result = await invoke()
    assert.equal(result.status, 503)
    assert.equal(result.body.status, 'fail')
    assert.equal(result.body.checks, undefined)
    assert.match(result.headers['Cache-Control'], /no-store/)
  })
})

test('health: público responde solo estados y no consulta la base', async () => {
  await withEnv(configured, async () => {
    const result = await invoke()
    assert.equal(result.status, 200)
    assert.equal(result.body.checks, undefined)
    assert.deepEqual(Object.keys(result.body).sort(), ['checked_at', 'revision', 'status'])
    assert.ok(!JSON.stringify(result.body).includes('sk-test'))
  })
})

test('health: una credencial errónea nunca equivale al control de base exitoso', async () => {
  await withEnv(configured, async () => {
    const result = await invoke({ headers: { authorization: 'Bearer incorrecto' } })
    assert.equal(result.status, 401)
    assert.deepEqual(result.body, { error: 'unauthorized' })
  })
})

test('health: es de solo lectura', async () => {
  assert.equal((await invoke({ method: 'POST' })).status, 405)
  assert.equal((await invoke({ method: 'OPTIONS' })).status, 200)
})

test('health: precios en gracia avisan y precios vencidos fallan', () => {
  withEnv(configured, () => {
    const review = Date.parse(PRICING_REVIEW_UNTIL)
    assert.equal(staticHealthChecks({ now: new Date(review - 60 * 86_400_000) }).pricing.status, 'ok')
    assert.equal(staticHealthChecks({ now: new Date(review - 10 * 86_400_000) }).pricing.status, 'warn')
    const originalError = console.error
    console.error = () => {}
    try {
      assert.equal(staticHealthChecks({ now: new Date(review + 86_400_000) }).pricing.status, 'warn')
      const expired = staticHealthChecks({ now: new Date(review + PRICING_GRACE_DAYS * 86_400_000) })
      assert.equal(expired.pricing.status, 'fail')
      assert.equal(overallStatus(expired), 'fail')
    } finally { console.error = originalError }
  })
})

test('health: las políticas que invalidan la admisión impiden un resultado positivo', () => {
  for (const key of ['AI_ECONOMY_BUDGET_PERCENT', 'AI_SOL_SHARE_ALERT_PERCENT', 'AI_USER_MESSAGES_PER_MINUTE']) {
    withEnv({ ...configured, [key]: '0' }, () => {
      assert.equal(staticHealthChecks().budget_policy.status, 'fail', key)
    })
  }
})

test('health: AI_PAID_CALLS_ENABLED=false falla', () => {
  withEnv({ ...configured, AI_PAID_CALLS_ENABLED: 'false' }, () => {
    assert.equal(staticHealthChecks().paid_ai.status, 'fail')
  })
})

test('health: presupuesto agotado o control apagado en la base fallan; economía avisa', async () => {
  const admin = (control, metrics) => ({ rpc: name => Promise.resolve({ data: name === 'focus_ai_get_control' ? control : metrics, error: null }) })
  const ok = await databaseHealthChecks({ admin: admin({ status: 'ok', paid_enabled: true }, { status: 'ok', budget_level: 'normal', daily_spent_usd: 0.12 }) })
  assert.equal(ok.paid_control.status, 'ok')
  assert.equal(ok.budget.status, 'ok')
  assert.equal(ok.budget.daily_spent_usd, 0.12)
  const economy = await databaseHealthChecks({ admin: admin({ status: 'ok', paid_enabled: true }, { status: 'ok', budget_level: 'economy' }) })
  assert.equal(economy.budget.status, 'warn')
  const blocked = await databaseHealthChecks({ admin: admin({ status: 'ok', paid_enabled: false }, { status: 'ok', budget_level: 'blocked' }) })
  assert.equal(blocked.paid_control.status, 'fail')
  assert.equal(blocked.budget.status, 'fail')
  const missing = await databaseHealthChecks({ admin: null })
  assert.equal(overallStatus(missing), 'fail')
})

test('health: con CRON_SECRET incluye chequeos de base y detalles', async () => {
  const { SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, ...withoutDatabase } = configured
  await withEnv(withoutDatabase, async () => {
    const realFetch = globalThis.fetch
    globalThis.fetch = async () => ({ ok: false, status: 401 })
    let result
    try { result = await invoke({ headers: { authorization: 'Bearer cron-secret' } }) } finally { globalThis.fetch = realFetch }
    assert.deepEqual(result.body.checks.openai_live, { status: 'fail', http_status: 401 })
    // Sin base en las pruebas (no hay red): el detalle existe y la base figura como no disponible.
    assert.equal(typeof result.body.checks.pricing, 'object')
    assert.equal(result.body.checks.paid_control.status, 'fail')
    assert.equal(result.status, 503)
  })
})

test('health: la clave se comprueba de verdad, sin generar tokens ni exponerla', async () => {
  await withEnv(configured, async () => {
    const calls = []
    const reply = status => async (url, options) => { calls.push({ url, method: options.method }); return { ok: status === 200, status } }
    assert.equal((await providerHealthCheck({ fetchImpl: reply(200) })).status, 'ok')
    for (const status of [401, 403, 404]) assert.equal((await providerHealthCheck({ fetchImpl: reply(status) })).status, 'fail')
    for (const status of [429, 500]) assert.equal((await providerHealthCheck({ fetchImpl: reply(status) })).status, 'warn')
    const down = await providerHealthCheck({ fetchImpl: async () => { throw new Error('sk-test') } })
    assert.deepEqual(down, { status: 'warn', reason: 'unreachable' })
    assert.ok(calls.every(call => call.url === 'https://api.openai.com/v1/models/gpt-5.6-luna' && !call.method))
  })
  await withEnv({}, async () => assert.equal((await providerHealthCheck()).status, 'fail'))
})
