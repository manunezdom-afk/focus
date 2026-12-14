// Tests unitarios de api/_lib/usageLimits.js
//
// No tocamos Supabase real: armamos un "fake admin" que imita la cadena
// fluent del cliente supabase-js (admin.from(...).select(...).eq(...).maybeSingle())
// y guarda las filas en memoria para que upsert se vea reflejado en lecturas
// posteriores. Es suficiente para verificar la lógica de plan + cuotas.
//
// Cubrimos los casos del prompt:
//   1. Usuario free dentro del límite → ok
//   2. Usuario free al límite → bloqueo controlado (no llama a IA)
//   3. Usuario early_access tiene techo más alto
//   4. Usuario admin no se bloquea en pruebas normales
//   5. Sin fila en user_plans → tratado como free
//   6. Plan vencido → tratado como free
//   7. Tests de auth-required (auth-required.test.js) ya verifican que sin
//      sesión no se llega al check.

import assert from 'node:assert/strict'
import test from 'node:test'

import {
  ACTION_TYPES,
  PLANS,
  checkLimit,
  enforceLimit,
  getUserPlan,
  getLimit,
  recordUsage,
  getNovaStreak,
  tryStreakReset,
  streakHint,
  streakResetMessage,
  STREAK_RESET_NOTE_RE,
} from '../api/_lib/usageLimits.js'

// ─── Fake admin ────────────────────────────────────────────────────────────
function makeFakeAdmin({ planRow = null, usage = [] } = {}) {
  // usage: [{ user_id, day, endpoint, count }]
  const usageRows = usage.map(r => ({ ...r }))
  const planRowRef = planRow ? { ...planRow } : null

  function userPlansChain() {
    const state = { selectFields: '*', filters: [] }
    const chain = {
      select(fields) { state.selectFields = fields; return chain },
      eq(_col, _val) { state.filters.push([_col, _val]); return chain },
      async maybeSingle() {
        if (!planRowRef) return { data: null, error: null }
        return { data: { ...planRowRef }, error: null }
      },
    }
    return chain
  }

  function aiUsageChain() {
    const state = { filters: [], selectFields: null, inDays: null }
    const chain = {
      select(fields) { state.selectFields = fields; return chain },
      eq(col, val) { state.filters.push([col, val]); return chain },
      in(col, vals) { state.inDays = { col, vals }; return chain },
      async maybeSingle() {
        const f = Object.fromEntries(state.filters)
        const row = usageRows.find(r =>
          r.user_id === f.user_id && r.day === f.day && r.endpoint === f.endpoint,
        )
        return { data: row ? { count: row.count } : null, error: null }
      },
      // Para .in(...).select(): devuelve el array filtrado
      then(resolve) {
        const f = Object.fromEntries(state.filters)
        const filtered = usageRows.filter(r => {
          if (state.filters.find(([c]) => c === 'user_id') && r.user_id !== f.user_id) return false
          if (state.filters.find(([c]) => c === 'endpoint') && r.endpoint !== f.endpoint) return false
          if (state.inDays && !state.inDays.vals.includes(r.day)) return false
          return true
        }).map(r => ({ day: r.day, count: r.count }))
        resolve({ data: filtered, error: null })
      },
      upsert(payload, _opts) {
        const arr = Array.isArray(payload) ? payload : [payload]
        for (const p of arr) {
          const idx = usageRows.findIndex(r =>
            r.user_id === p.user_id && r.day === p.day && r.endpoint === p.endpoint,
          )
          if (idx >= 0) usageRows[idx] = { ...usageRows[idx], ...p }
          else usageRows.push({ ...p })
        }
        return Promise.resolve({ data: null, error: null })
      },
    }
    return chain
  }

  return {
    from(table) {
      if (table === 'user_plans') return userPlansChain()
      if (table === 'ai_usage')   return aiUsageChain()
      throw new Error(`fake admin: tabla no esperada "${table}"`)
    },
    _state() { return { usageRows, planRowRef } },
  }
}

const USER = '00000000-0000-0000-0000-000000000aaa'
function todayUtcISO() {
  const d = new Date()
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}-${String(d.getUTCDate()).padStart(2, '0')}`
}

// ─── getUserPlan ────────────────────────────────────────────────────────────

test('getUserPlan devuelve free cuando no hay fila', async () => {
  const admin = makeFakeAdmin()
  const plan = await getUserPlan(admin, USER)
  assert.equal(plan, PLANS.FREE)
})

test('getUserPlan devuelve early_access cuando la fila lo dice', async () => {
  const admin = makeFakeAdmin({ planRow: { plan: 'early_access', expires_at: null } })
  const plan = await getUserPlan(admin, USER)
  assert.equal(plan, PLANS.EARLY_ACCESS)
})

test('getUserPlan trata como free cuando expires_at ya venció', async () => {
  const past = new Date(Date.now() - 86_400_000).toISOString()
  const admin = makeFakeAdmin({ planRow: { plan: 'early_access', expires_at: past } })
  const plan = await getUserPlan(admin, USER)
  assert.equal(plan, PLANS.FREE)
})

test('getUserPlan respeta admin sin vencimiento', async () => {
  const admin = makeFakeAdmin({ planRow: { plan: 'admin', expires_at: null } })
  const plan = await getUserPlan(admin, USER)
  assert.equal(plan, PLANS.ADMIN)
})

test('getUserPlan normaliza valores inválidos a free', async () => {
  const admin = makeFakeAdmin({ planRow: { plan: 'enterprise_xxx', expires_at: null } })
  const plan = await getUserPlan(admin, USER)
  assert.equal(plan, PLANS.FREE)
})

// ─── getLimit ───────────────────────────────────────────────────────────────

test('getLimit devuelve la config correcta por plan', () => {
  const free = getLimit('free', ACTION_TYPES.NOVA_MESSAGE)
  const ea   = getLimit('early_access', ACTION_TYPES.NOVA_MESSAGE)
  const adm  = getLimit('admin', ACTION_TYPES.NOVA_MESSAGE)
  assert.ok(free && ea && adm, 'config debe existir')
  assert.ok(ea.daily > free.daily, 'early_access > free')
  assert.ok(adm.daily > ea.daily,  'admin > early_access')
})

test('getLimit weekly_planning devuelve weekly y no daily', () => {
  const cfg = getLimit('free', ACTION_TYPES.WEEKLY_PLANNING)
  assert.equal(cfg.daily, undefined)
  assert.equal(cfg.weekly, 1)
})

// ─── checkLimit / enforceLimit ──────────────────────────────────────────────

test('usuario free dentro del límite recibe ok=true', async () => {
  const admin = makeFakeAdmin({
    usage: [{ user_id: USER, day: todayUtcISO(), endpoint: ACTION_TYPES.NOVA_MESSAGE, count: 5 }],
  })
  const r = await checkLimit(admin, USER, PLANS.FREE, ACTION_TYPES.NOVA_MESSAGE)
  assert.equal(r.ok, true)
  assert.equal(r.plan, PLANS.FREE)
  assert.ok(r.remaining > 0)
})

test('usuario free al límite recibe ok=false con mensaje', async () => {
  const admin = makeFakeAdmin({
    usage: [{ user_id: USER, day: todayUtcISO(), endpoint: ACTION_TYPES.NOVA_MESSAGE, count: 20 }],
  })
  const r = await checkLimit(admin, USER, PLANS.FREE, ACTION_TYPES.NOVA_MESSAGE)
  assert.equal(r.ok, false)
  assert.equal(r.plan, PLANS.FREE)
  assert.equal(r.action_type, ACTION_TYPES.NOVA_MESSAGE)
  assert.match(r.message, /plan gratis/i)
  assert.ok(r.resetAt, 'debe traer resetAt')
})

test('usuario early_access tiene techo más alto que free', async () => {
  const admin = makeFakeAdmin({
    usage: [{ user_id: USER, day: todayUtcISO(), endpoint: ACTION_TYPES.NOVA_MESSAGE, count: 25 }],
  })
  // Free se bloquea a las 20; early_access sigue ok hasta 60
  const free = await checkLimit(admin, USER, PLANS.FREE, ACTION_TYPES.NOVA_MESSAGE)
  const ea   = await checkLimit(admin, USER, PLANS.EARLY_ACCESS, ACTION_TYPES.NOVA_MESSAGE)
  assert.equal(free.ok, false)
  assert.equal(ea.ok, true)
})

test('admin no se bloquea con uso normal', async () => {
  const admin = makeFakeAdmin({
    usage: [{ user_id: USER, day: todayUtcISO(), endpoint: ACTION_TYPES.NOVA_MESSAGE, count: 500 }],
  })
  const r = await checkLimit(admin, USER, PLANS.ADMIN, ACTION_TYPES.NOVA_MESSAGE)
  assert.equal(r.ok, true)
})

test('weekly_planning bloquea por semana, no por día', async () => {
  // 1 uso ayer (UTC) → semanal debería estar al límite (1) en plan free
  const yesterday = (() => {
    const d = new Date()
    d.setUTCDate(d.getUTCDate() - 1)
    return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}-${String(d.getUTCDate()).padStart(2, '0')}`
  })()
  const admin = makeFakeAdmin({
    usage: [{ user_id: USER, day: yesterday, endpoint: ACTION_TYPES.WEEKLY_PLANNING, count: 1 }],
  })
  const r = await checkLimit(admin, USER, PLANS.FREE, ACTION_TYPES.WEEKLY_PLANNING)
  assert.equal(r.ok, false)
  assert.equal(r.period, 'weekly')
})

test('recordUsage incrementa el contador del día actual', async () => {
  const admin = makeFakeAdmin()
  await recordUsage(admin, USER, ACTION_TYPES.NOVA_MESSAGE)
  await recordUsage(admin, USER, ACTION_TYPES.NOVA_MESSAGE)
  const r = await checkLimit(admin, USER, PLANS.FREE, ACTION_TYPES.NOVA_MESSAGE)
  // El uso registrado ahora debería ser 2, dentro del límite de 20
  assert.equal(r.ok, true)
  assert.equal(r.remaining, 18)
})

test('enforceLimit verifica e incrementa atómicamente', async () => {
  const admin = makeFakeAdmin()
  // Llamar 5 veces con free + nova_smart_action (límite 10) debe quedar ok
  for (let i = 0; i < 5; i++) {
    const r = await enforceLimit(admin, USER, PLANS.FREE, ACTION_TYPES.NOVA_SMART_ACTION)
    assert.equal(r.ok, true, `intento ${i}: ${r.message}`)
  }
  // Verificar que se contaron
  const check = await checkLimit(admin, USER, PLANS.FREE, ACTION_TYPES.NOVA_SMART_ACTION)
  assert.equal(check.remaining, 5)
})

test('enforceLimit en plan free al alcanzar el límite bloquea futuras llamadas', async () => {
  const admin = makeFakeAdmin()
  // Plan free, photo_analysis = 5 al día. Hacemos 5, luego una sexta.
  for (let i = 0; i < 5; i++) {
    const r = await enforceLimit(admin, USER, PLANS.FREE, ACTION_TYPES.PHOTO_ANALYSIS)
    assert.equal(r.ok, true, `intento ${i}`)
  }
  const r6 = await enforceLimit(admin, USER, PLANS.FREE, ACTION_TYPES.PHOTO_ANALYSIS)
  assert.equal(r6.ok, false)
  assert.equal(r6.action_type, ACTION_TYPES.PHOTO_ANALYSIS)
  assert.match(r6.message, /análisis de fotos/i)
})

test('checkLimit con admin nulo devuelve soft (no bloquea)', async () => {
  const r = await checkLimit(null, USER, PLANS.FREE, ACTION_TYPES.NOVA_MESSAGE)
  assert.equal(r.ok, true)
  assert.equal(r.soft, true)
})

test('checkLimit con action_type desconocido no bloquea (soft)', async () => {
  const admin = makeFakeAdmin()
  const r = await checkLimit(admin, USER, PLANS.FREE, 'inexistente_xxx')
  assert.equal(r.ok, true)
  assert.equal(r.soft, true)
})


// ─── Racha de Nova ──────────────────────────────────────────────────────────

function utcDay(offsetDays) {
  const d = new Date()
  d.setUTCDate(d.getUTCDate() - offsetDays)
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}-${String(d.getUTCDate()).padStart(2, '0')}`
}
const msgRow = (offset, count) => ({ user_id: USER, day: utcDay(offset), endpoint: ACTION_TYPES.NOVA_MESSAGE, count })

test('racha: 3 días seguidos y sin mensajes → se reinician (mensajes y acciones)', async () => {
  delete process.env.BETA_UNLIMITED
  const admin = makeFakeAdmin({
    usage: [
      msgRow(2, 4), msgRow(1, 7), msgRow(0, 20),
      { user_id: USER, day: utcDay(0), endpoint: ACTION_TYPES.NOVA_SMART_ACTION, count: 10 },
    ],
  })
  const before = await checkLimit(admin, USER, PLANS.FREE, ACTION_TYPES.NOVA_MESSAGE)
  assert.equal(before.ok, false)

  const streak = await getNovaStreak(admin, USER)
  assert.equal(streak.days, 3)
  assert.equal(streak.resetAvailable, true)

  const reset = await tryStreakReset(admin, USER)
  assert.equal(reset.applied, true)

  const after = await checkLimit(admin, USER, PLANS.FREE, ACTION_TYPES.NOVA_MESSAGE)
  assert.equal(after.ok, true)
  assert.equal(after.remaining, 20)
  const smart = await checkLimit(admin, USER, PLANS.FREE, ACTION_TYPES.NOVA_SMART_ACTION)
  assert.equal(smart.ok, true)
  assert.equal(smart.remaining, 10)

  // Un solo reinicio cada 3 días.
  const again = await tryStreakReset(admin, USER)
  assert.equal(again.applied, false)
  assert.equal(again.streak.resetUsedRecently, true)
  assert.equal(again.streak.nextResetInDays, 3)
})

test('racha: después del reinicio el uso se vuelve a contar desde ahí', async () => {
  const admin = makeFakeAdmin({ usage: [msgRow(2, 1), msgRow(1, 1), msgRow(0, 20)] })
  assert.equal((await tryStreakReset(admin, USER)).applied, true)
  for (let i = 0; i < 20; i++) await recordUsage(admin, USER, ACTION_TYPES.NOVA_MESSAGE)
  const check = await checkLimit(admin, USER, PLANS.FREE, ACTION_TYPES.NOVA_MESSAGE)
  assert.equal(check.ok, false)
})

test('racha: con solo 2 días no hay reinicio y la pista dice cuánto falta', async () => {
  const admin = makeFakeAdmin({ usage: [msgRow(1, 3), msgRow(0, 20)] })
  const r = await tryStreakReset(admin, USER)
  assert.equal(r.applied, false)
  assert.equal(r.streak.days, 2)
  assert.equal(r.streak.nextResetInDays, 1)
  assert.match(streakHint(r.streak), /1 día seguido más/)
})

test('racha: un día sin usar Nova corta la racha', async () => {
  const admin = makeFakeAdmin({ usage: [msgRow(4, 2), msgRow(3, 2), msgRow(1, 2), msgRow(0, 20)] })
  const streak = await getNovaStreak(admin, USER)
  assert.equal(streak.days, 2)
  assert.equal(streak.resetAvailable, false)
})

test('racha: reinicio de hace 1 día → el próximo llega en 2 días', async () => {
  const admin = makeFakeAdmin({
    usage: [
      msgRow(3, 1), msgRow(2, 1), msgRow(1, 20), msgRow(0, 20),
      { user_id: USER, day: utcDay(1), endpoint: 'streak_reset:nova_message', count: 20 },
    ],
  })
  const streak = await getNovaStreak(admin, USER)
  assert.equal(streak.resetAvailable, false)
  assert.equal(streak.nextResetInDays, 2)
  assert.match(streakHint(streak), /próximo reinicio por racha llega en 2 días/)
})

test('racha: con BETA_UNLIMITED no se registra ningún reinicio', async () => {
  process.env.BETA_UNLIMITED = 'true'
  try {
    const admin = makeFakeAdmin({ usage: [msgRow(2, 1), msgRow(1, 1), msgRow(0, 20)] })
    assert.equal((await tryStreakReset(admin, USER)).applied, false)
  } finally {
    delete process.env.BETA_UNLIMITED
  }
})

test('racha: la nota se puede quitar del historial', () => {
  const note = streakResetMessage({ days: 4 })
  assert.equal(note, 'Tu racha de 4 días con Nova reinició tus mensajes de hoy. ¡Sigue así!')
  assert.equal(`Listo, agendé el gym.\n\n${note}`.replace(STREAK_RESET_NOTE_RE, '').trim(), 'Listo, agendé el gym.')
  assert.doesNotMatch(note, /\b(vos|tenés|podés|querés)\b/)
})
