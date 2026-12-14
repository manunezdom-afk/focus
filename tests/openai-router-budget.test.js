// Tests del router de modelos OpenAI por complejidad, el corta-circuito de
// presupuesto global, y el pricing de los modelos gpt-5.x (Fase 0 del plan de
// lanzamiento). Todo determinista — no llama a ninguna API.
//
// Runner: node --test (mismo que el resto de tests/).

import assert from 'node:assert/strict'
import test from 'node:test'

import {
  __selectOpenAIModel as selectOpenAIModel,
  __detectVeryComplexInput as detectVeryComplex,
  __escalateOpenAITier as escalateOpenAITier,
  __selectNovaProvider as selectNovaProvider,
} from '../api/focus-assistant.js'
import {
  calculateAICost,
  normalizeModelName,
} from '../api/_lib/aiPricing.js'
import {
  checkGlobalBudget,
  __resetBudgetCache,
} from '../api/_lib/usageLimits.js'

// ─── Router: selección de nivel (GPT-5.6 Luna / Terra / Sol) ────────────────

test('router: mensaje simple → luna (barato, effort low, tope 800)', () => {
  const r = selectOpenAIModel('gym a las 5', [])
  assert.equal(r.tier, 'luna')
  assert.equal(r.model, 'gpt-5.6-luna')
  assert.equal(r.effort, 'low')
  assert.equal(r.maxOutputTokens, 800)
})

test('router: conversacional/emocional → terra', () => {
  const r = selectOpenAIModel('estoy colapsado, ayúdame a ordenar el día', [])
  assert.equal(r.tier, 'terra')
  assert.equal(r.model, 'gpt-5.6-terra')
})

test('router: respuesta a clarificación → terra', () => {
  const history = [{ role: 'assistant', content: '¿A qué hora?' }]
  const r = selectOpenAIModel('a las 6', history)
  assert.equal(r.tier, 'terra')
})

test('router: ≥3 marcas de hora → sol (habilitado por defecto)', () => {
  delete process.env.AI_ENABLE_SOL
  const r = selectOpenAIModel('mañana clase a las 10, trabajo a las 3 y cena a las 9', [])
  assert.equal(r.tier, 'sol')
  assert.equal(r.model, 'gpt-5.6-sol')
  assert.equal(r.maxOutputTokens, 1280)
})

test('router: AI_ENABLE_SOL=false → lo muy complejo va a terra, nunca sol', () => {
  process.env.AI_ENABLE_SOL = 'false'
  try {
    const r = selectOpenAIModel('mañana clase a las 10, trabajo a las 3 y cena a las 9', [])
    assert.equal(r.tier, 'terra')
    assert.equal(r.model, 'gpt-5.6-terra')
  } finally {
    delete process.env.AI_ENABLE_SOL
  }
})

test('escalada: luna→terra siempre; terra→sol salvo que Sol esté apagado', () => {
  delete process.env.AI_ENABLE_SOL
  assert.equal(escalateOpenAITier({ tier: 'luna' }).tier, 'terra')
  assert.equal(escalateOpenAITier({ tier: 'terra' }).tier, 'sol')
  assert.equal(escalateOpenAITier({ tier: 'sol' }), null)
  process.env.AI_ENABLE_SOL = 'false'
  try {
    assert.equal(escalateOpenAITier({ tier: 'terra' }), null) // apagado → cae a Claude
  } finally {
    delete process.env.AI_ENABLE_SOL
  }
})

test('router: 2 eventos (no muy complejo) → terra, no sol', () => {
  const r = selectOpenAIModel('reunión con Juan a las 9 y gym a las 7', [])
  assert.equal(r.tier, 'terra')
})

test('router: OPENAI_NOVA_MODEL fuerza modelo único (tier forced)', () => {
  process.env.OPENAI_NOVA_MODEL = 'gpt-5.6-sol'
  try {
    const r = selectOpenAIModel('gym a las 5', [])
    assert.equal(r.tier, 'forced')
    assert.equal(r.model, 'gpt-5.6-sol')
  } finally {
    delete process.env.OPENAI_NOVA_MODEL
  }
})

// ─── Proveedor: OpenAI manda cuando hay key ─────────────────────────────────

test('proveedor: con OPENAI_API_KEY gana OpenAI aunque NOVA_PROVIDER diga deepseek', () => {
  assert.equal(selectNovaProvider({ OPENAI_API_KEY: 'sk-x', NOVA_PROVIDER: 'deepseek', DEEPSEEK_API_KEY: 'ds' }), 'openai')
  assert.equal(selectNovaProvider({ OPENAI_API_KEY: 'sk-x', AI_PROVIDER_PRIMARY: 'anthropic' }), 'openai')
})

test('proveedor: NOVA_PROVIDER_FORCE es la única forma de desplazar a OpenAI', () => {
  assert.equal(selectNovaProvider({ OPENAI_API_KEY: 'sk-x', NOVA_PROVIDER_FORCE: 'DeepSeek' }), 'deepseek')
})

test('proveedor: sin key de OpenAI se mantiene el orden anterior', () => {
  assert.equal(selectNovaProvider({ NOVA_PROVIDER: 'deepseek' }), 'deepseek')
  assert.equal(selectNovaProvider({ DEEPSEEK_API_KEY: 'ds' }), 'deepseek')
  assert.equal(selectNovaProvider({ API_DE_DEEPSEEK: 'ds' }), 'deepseek')
  assert.equal(selectNovaProvider({}), 'anthropic')
  // NOVA_PROVIDER=openai sin key no tiene sentido → autodetección.
  assert.equal(selectNovaProvider({ NOVA_PROVIDER: 'openai', DEEPSEEK_API_KEY: 'ds' }), 'deepseek')
  assert.equal(selectNovaProvider({ OPENAI_API_KEY: '   ' }), 'anthropic')
})

test('detectVeryComplexInput: texto muy largo dispara sol', () => {
  assert.equal(detectVeryComplex('x'.repeat(210)), true)
  assert.equal(detectVeryComplex('gym a las 5'), false)
})

// ─── Pricing OpenAI (antes caía a tarifa Sonnet, sobreestimando) ─────────────

test('normalizeModelName reconoce la familia gpt-5.x', () => {
  assert.equal(normalizeModelName('gpt-5.4-nano'), 'gpt-5.4-nano')
  assert.equal(normalizeModelName('gpt-5.4-mini-2026-03-17'), 'gpt-5.4-mini')
  assert.equal(normalizeModelName('gpt-5.5'), 'gpt-5.5')
  assert.equal(normalizeModelName('gpt-5.4'), 'gpt-5.4')
})

test('calculateAICost usa precios configurados para gpt-5.x (no fallback)', () => {
  const nano = calculateAICost({ model: 'gpt-5.4-nano', input_tokens: 1_000_000, output_tokens: 0 })
  assert.equal(nano.cost_usd, 0.20)
  assert.equal(nano.pricing_source, 'configured')
  assert.equal(nano.pricing_model, 'gpt-5.4-nano')

  const mini = calculateAICost({ model: 'gpt-5.4-mini', input_tokens: 1_000_000, output_tokens: 1_000_000 })
  assert.equal(mini.cost_usd, 5.25) // 0.75 + 4.50
  assert.equal(mini.pricing_source, 'configured')

  const hard = calculateAICost({ model: 'gpt-5.5', input_tokens: 0, output_tokens: 1_000_000 })
  assert.equal(hard.cost_usd, 30.00)
  assert.equal(hard.pricing_source, 'configured')
})

test('pricing: GPT-5.6 Luna/Terra/Sol y GPT-6 con precio configurado (no fallback)', () => {
  assert.equal(normalizeModelName('gpt-5.6-luna'), 'gpt-5.6-luna')
  assert.equal(normalizeModelName('gpt-5.6-terra-2026-07-09'), 'gpt-5.6-terra')
  assert.equal(normalizeModelName('gpt-5.6-sol'), 'gpt-5.6-sol')
  assert.equal(normalizeModelName('gpt-6-sol'), 'gpt-6-sol')

  const luna = calculateAICost({ model: 'gpt-5.6-luna', input_tokens: 1_000_000, output_tokens: 1_000_000 })
  assert.equal(luna.cost_usd, 7.00) // 1 + 6
  assert.equal(luna.pricing_source, 'configured')
  const terra = calculateAICost({ model: 'gpt-5.6-terra', input_tokens: 1_000_000, output_tokens: 0 })
  assert.equal(terra.cost_usd, 2.50)
  assert.equal(terra.pricing_source, 'configured')
  const sol = calculateAICost({ model: 'gpt-5.6-sol', input_tokens: 0, output_tokens: 1_000_000 })
  assert.equal(sol.cost_usd, 30.00)
  assert.equal(sol.pricing_source, 'configured')
})

// ─── Corta-circuito de presupuesto ──────────────────────────────────────────

// La suma de costos se lee PAGINADA (.order('id').range(from, to)): Supabase
// corta cada select en 1000 filas. El fake respeta el rango pedido y, como
// PostgREST, nunca devuelve más de `maxRows` por request.
function fakeAdmin(rows, { maxRows = 1000, calls = [] } = {}) {
  const q = {
    select() { return this },
    gte() { return this },
    order() { return this },
    range(from, to) {
      calls.push([from, to])
      const page = rows.slice(from, Math.min(to + 1, from + maxRows))
      return Promise.resolve({ data: page, error: null })
    },
  }
  return { from() { return q } }
}

test('presupuesto: sin env configurado → no corta (soft)', async () => {
  delete process.env.AI_DAILY_BUDGET_USD
  delete process.env.AI_MONTHLY_BUDGET_USD
  __resetBudgetCache()
  const r = await checkGlobalBudget(fakeAdmin([]))
  assert.equal(r.ok, true)
  assert.equal(r.soft, true)
  assert.equal(r.reason, 'no_budget')
})

test('presupuesto: gasto bajo el tope diario → ok', async () => {
  process.env.AI_DAILY_BUDGET_USD = '1.00'
  __resetBudgetCache()
  const now = new Date().toISOString()
  const r = await checkGlobalBudget(fakeAdmin([
    { estimated_cost_usd: 0.3, created_at: now },
    { estimated_cost_usd: 0.2, created_at: now },
  ]))
  assert.equal(r.ok, true)
  assert.equal(r.dailySpent, 0.5)
  delete process.env.AI_DAILY_BUDGET_USD
})

test('presupuesto: gasto sobre el tope diario → corta (ok:false)', async () => {
  process.env.AI_DAILY_BUDGET_USD = '1.00'
  __resetBudgetCache()
  const now = new Date().toISOString()
  const r = await checkGlobalBudget(fakeAdmin([
    { estimated_cost_usd: 0.8, created_at: now },
    { estimated_cost_usd: 0.7, created_at: now },
  ]))
  assert.equal(r.ok, false)
  assert.equal(r.period, 'daily')
  assert.equal(r.budget, 1.00)
  assert.ok(r.spent >= 1.0)
  assert.ok(typeof r.message === 'string' && r.message.length > 0)
  delete process.env.AI_DAILY_BUDGET_USD
})

test('presupuesto: error de DB → no corta (soft, malla dura del proveedor protege)', async () => {
  process.env.AI_DAILY_BUDGET_USD = '1.00'
  __resetBudgetCache()
  const admin = { from() { return {
    select() { return this }, gte() { return this }, order() { return this },
    range() { return Promise.resolve({ data: null, error: { message: 'boom' } }) },
  } } }
  const r = await checkGlobalBudget(admin)
  assert.equal(r.ok, true)
  assert.equal(r.soft, true)
  delete process.env.AI_DAILY_BUDGET_USD
})

test('presupuesto: suma TODAS las páginas (antes se sub-contaba pasado el evento nº 1000)', async () => {
  // 2500 eventos de $0.001 = $2.50 hoy. Con el select sin paginar Supabase
  // devolvía solo 1000 filas ($1.00) y un tope de $2 nunca saltaba.
  process.env.AI_DAILY_BUDGET_USD = '2.00'
  __resetBudgetCache()
  const now = new Date().toISOString()
  const rows = Array.from({ length: 2500 }, () => ({ estimated_cost_usd: 0.001, created_at: now }))
  const calls = []
  const r = await checkGlobalBudget(fakeAdmin(rows, { calls }))
  assert.equal(r.ok, false)
  assert.equal(r.period, 'daily')
  assert.equal(r.spent, 2.5)
  assert.deepEqual(calls, [[0, 999], [1000, 1999], [2000, 2999]])
  delete process.env.AI_DAILY_BUDGET_USD
  __resetBudgetCache()
})

test('presupuesto: una sola query cuando hay menos de una página', async () => {
  process.env.AI_DAILY_BUDGET_USD = '1.00'
  __resetBudgetCache()
  const now = new Date().toISOString()
  const calls = []
  const r = await checkGlobalBudget(fakeAdmin([{ estimated_cost_usd: 0.1, created_at: now }], { calls }))
  assert.equal(r.ok, true)
  assert.equal(calls.length, 1)
  delete process.env.AI_DAILY_BUDGET_USD
  __resetBudgetCache()
})

test('presupuesto: el loop de páginas está acotado (no gira para siempre)', async () => {
  process.env.AI_DAILY_BUDGET_USD = '1000000'
  __resetBudgetCache()
  const now = new Date().toISOString()
  const fullPage = Array.from({ length: 1000 }, () => ({ estimated_cost_usd: 0, created_at: now }))
  let queries = 0
  const admin = { from() { return {
    select() { return this }, gte() { return this }, order() { return this },
    range() { queries += 1; return Promise.resolve({ data: fullPage, error: null }) }, // siempre "hay más"
  } } }
  const originalWarn = console.warn
  console.warn = () => {}
  try {
    const r = await checkGlobalBudget(admin)
    assert.equal(r.ok, true)
    assert.ok(queries > 1 && queries <= 50, `queries=${queries}`)
  } finally {
    console.warn = originalWarn
    delete process.env.AI_DAILY_BUDGET_USD
    __resetBudgetCache()
  }
})

test('presupuesto: la ventana mensual separa el gasto de hoy del de días previos', async () => {
  process.env.AI_MONTHLY_BUDGET_USD = '10.00'
  __resetBudgetCache()
  const today = new Date().toISOString()
  const tenDaysAgo = new Date(Date.now() - 10 * 86400000).toISOString()
  const rows = [
    ...Array.from({ length: 1200 }, () => ({ estimated_cost_usd: 0.002, created_at: tenDaysAgo })),
    ...Array.from({ length: 300 }, () => ({ estimated_cost_usd: 0.002, created_at: today })),
  ]
  const r = await checkGlobalBudget(fakeAdmin(rows))
  assert.equal(r.ok, true)
  assert.equal(r.monthlySpent, 3)
  assert.equal(r.dailySpent, 0.6)
  delete process.env.AI_MONTHLY_BUDGET_USD
  __resetBudgetCache()
})
