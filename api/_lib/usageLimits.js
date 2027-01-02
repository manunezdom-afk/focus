
// Configuración centralizada de planes y límites de uso.
//
// Por qué archivo y no tabla en DB:
//   * Cambios de límites requieren coordinación con copy/UX → preferimos
//     deploy con review en lugar de edición SQL en producción.
//   * Sin una tabla extra y sin RLS adicional → menos superficie de ataque.
//   * Si alguna vez necesitamos editarlos en caliente, migrar a tabla
//     `app_plan_limits (plan TEXT, action_type TEXT, period TEXT, limit INT)`
//     es directo: cambiar getLimit() por una lectura cacheada y listo.
//
// Cómo se usa:
//   import { getUserPlan, enforceLimit, ACTION_TYPES, MESSAGES } from './_lib/usageLimits.js'
//
//   const plan = await getUserPlan(admin, userId)
//   const check = await enforceLimit(admin, userId, plan, ACTION_TYPES.NOVA_MESSAGE)
//   if (!check.ok) return res.status(429).json({ error: 'quota_exceeded', ...check })
//
// IMPORTANTE: enforceLimit() incrementa el contador de forma optimista. Si el
// modelo de IA falla después, el usuario "perdió" un crédito. Es una
// decisión consciente: contar al inicio evita que un atacante haga
// reintentos rápidos para superar el límite mientras el handler está
// pensando. El costo real para el usuario es bajo (cuotas son diarias).

// ─────────────────────────────────────────────────────────────────────────────
// Constantes públicas
// ─────────────────────────────────────────────────────────────────────────────

export const PLANS = Object.freeze({
  FREE:         'free',
  EARLY_ACCESS: 'early_access',
  PLUS:         'plus',     // Focus Plus: se compra en la app (`plusPlan.js`)
  PRO:          'pro',      // reservado, sin pagos todavía
  ADMIN:        'admin',
})

export const VALID_PLANS = new Set(Object.values(PLANS))

/**
 * Focus Plus en venta. **Prenderlo es decisión del dueño**: desde ese momento el plan gratis queda con menos mensajes y
 * encargos (`FREE_ON_SALE`), y quien ya tenía su cuenta antes de `since` conserva Plus sin pagar. Apagado, nadie ve que
 * existe y los límites de todos siguen como siempre. Antes solo lo ven las cuentas del dueño (`admin`), para probarlo, y con
 * `inReview` la cuenta con que revisa Apple (`early_access`): solo mientras mira la versión que trae los productos. En una
 * que todavía no los envía, encontrarse una compra sería motivo de rechazo.
 */
export const SALE = Object.freeze({ isOn: false, since: null, inReview: false })
/** Si a una cuenta con este plan se le puede ofrecer Focus Plus. */
export const canBuyPlus = (plan, { isOn, inReview = false } = SALE) =>
  isOn ? [PLANS.FREE, PLANS.EARLY_ACCESS].includes(plan) : plan === PLANS.ADMIN || inReview && plan === PLANS.EARLY_ACCESS

// Action types canónicos. Los handlers DEBEN usar estos valores; no llaves
// libres tipo 'focus-assistant' o el nombre del archivo. Esto desacopla los
// contadores de la URL: si mañana mudamos focus-assistant a /api/v2/nova,
// el contador sigue siendo 'nova_message'.
export const ACTION_TYPES = Object.freeze({
  NOVA_MESSAGE:         'nova_message',          // 1 turno de chat con Nova (focus-assistant)
  NOVA_SMART_ACTION:    'nova_smart_action',     // turno donde Nova devuelve actions[] (crear/editar)
  NOVA_PREMIUM_MESSAGE: 'nova_premium_message',  // cuota de escalación presupuestada a un tier superior de OpenAI
  ORGANIZE_DAY:         'organize_day',          // futuro: reorganizar Mi Día con IA
  WEEKLY_PLANNING:      'weekly_planning',       // futuro: planificación semanal con IA
  VOICE_AI:             'voice_ai',              // futuro: transcripción/dictado con IA backend
  PHOTO_ANALYSIS:       'photo_analysis',        // analyze-photo (vision)
  ERRAND:               'errand',                // encargo: averiguar algo en internet y avisar (unos US$0,03)
  ERRAND_CHECK:         'errand_check',          // volver a mirar algo que se vigila (menos de US$0,01)
})

export const VALID_ACTION_TYPES = new Set(Object.values(ACTION_TYPES))

// ─────────────────────────────────────────────────────────────────────────────
// Tabla de límites
// ─────────────────────────────────────────────────────────────────────────────
//
// Estructura: LIMITS[plan][action_type] = { daily?, weekly?, monthly?, enabled }
//   * daily   — máximo de veces por día UTC
//   * weekly  — máximo en los últimos 7 días
//   * monthly — máximo en los últimos 30 días
//   * enabled — si false → bloquea siempre (no usado todavía, reservado)
//
// Reglas decididas con el usuario:
//   * Lo manual (crear tarea, evento, notificación local) NO consume cuota
//     porque no llama a IA. Solo se cuentan acciones que cuestan tokens o
//     procesamiento backend significativo.
//   * Free es conservador: priorizamos contener costos antes que volumen.
//   * Early Access es ~3x free, pensado para 60-90 días de cohort beta.
//   * Plus es lo que se vende en la app (`SALE`). Su gasto sigue dentro de los
//     topes por persona y de todos juntos (`novaAdmission.js`).
//   * Pro está como placeholder con números altos pero no opera todavía.
//   * Admin tiene techo muy alto pero no infinito → un bug en el cliente
//     no nos vacía el presupuesto.

const HUGE = 100_000  // techo alto para admin sin perder enforcement total

const LIMITS = Object.freeze({
  // 30 mensajes al día por persona (decisión del dueño, 2026-12-21): a unos
  // US$0,001 por mensaje son US$0,03 al día como mucho. Ver docs/focus-2/RELEASE.md.
  // Las acciones comparten el tope de los mensajes: un tope menor descartaba el
  // resultado DESPUÉS de pagar al modelo. El contador sigue solo como métrica.
  [PLANS.FREE]: {
    [ACTION_TYPES.NOVA_MESSAGE]:         { daily: 30  },
    [ACTION_TYPES.NOVA_SMART_ACTION]:    { daily: 30  },
    [ACTION_TYPES.NOVA_PREMIUM_MESSAGE]: { daily: 5   },
    [ACTION_TYPES.ORGANIZE_DAY]:         { daily: 3   },
    [ACTION_TYPES.WEEKLY_PLANNING]:      { weekly: 1  },
    [ACTION_TYPES.VOICE_AI]:             { daily: 10  },
    [ACTION_TYPES.PHOTO_ANALYSIS]:       { daily: 5   },
    // 20 encargos al mes son unos US$0,60 por persona como mucho.
    [ACTION_TYPES.ERRAND]:               { daily: 4, monthly: 20 },
    [ACTION_TYPES.ERRAND_CHECK]:         { daily: 2, monthly: 45 },
  },
  [PLANS.EARLY_ACCESS]: {
    [ACTION_TYPES.NOVA_MESSAGE]:         { daily: 60  },
    [ACTION_TYPES.NOVA_SMART_ACTION]:    { daily: 60  },
    [ACTION_TYPES.NOVA_PREMIUM_MESSAGE]: { daily: 20  },
    [ACTION_TYPES.ORGANIZE_DAY]:         { daily: 10  },
    [ACTION_TYPES.WEEKLY_PLANNING]:      { weekly: 3  },
    [ACTION_TYPES.VOICE_AI]:             { daily: 30  },
    [ACTION_TYPES.PHOTO_ANALYSIS]:       { daily: 15  },
    [ACTION_TYPES.ERRAND]:               { daily: 5, monthly: 30 },
    [ACTION_TYPES.ERRAND_CHECK]:         { daily: 3, monthly: 60 },
  },
  [PLANS.PLUS]: {
    [ACTION_TYPES.NOVA_MESSAGE]:         { daily: 50  },
    [ACTION_TYPES.NOVA_SMART_ACTION]:    { daily: 50  },
    [ACTION_TYPES.NOVA_PREMIUM_MESSAGE]: { daily: 20  },
    [ACTION_TYPES.ORGANIZE_DAY]:         { daily: 10  },
    [ACTION_TYPES.WEEKLY_PLANNING]:      { weekly: 3  },
    [ACTION_TYPES.VOICE_AI]:             { daily: 30  },
    [ACTION_TYPES.PHOTO_ANALYSIS]:       { daily: 15  },
    [ACTION_TYPES.ERRAND]:               { daily: 5, monthly: 30 },
    [ACTION_TYPES.ERRAND_CHECK]:         { daily: 3, monthly: 60 },
  },
  [PLANS.PRO]: {
    [ACTION_TYPES.NOVA_MESSAGE]:         { daily: 1000 },
    [ACTION_TYPES.NOVA_SMART_ACTION]:    { daily: 1000 },
    [ACTION_TYPES.NOVA_PREMIUM_MESSAGE]: { daily: 200  },
    [ACTION_TYPES.ORGANIZE_DAY]:         { daily: 100  },
    [ACTION_TYPES.WEEKLY_PLANNING]:      { weekly: 30  },
    [ACTION_TYPES.VOICE_AI]:             { daily: 500  },
    [ACTION_TYPES.PHOTO_ANALYSIS]:       { daily: 200  },
    [ACTION_TYPES.ERRAND]:               { daily: 20, monthly: 200 },
    [ACTION_TYPES.ERRAND_CHECK]:         { daily: 10, monthly: 300 },
  },
  [PLANS.ADMIN]: {
    [ACTION_TYPES.NOVA_MESSAGE]:         { daily: HUGE },
    [ACTION_TYPES.NOVA_SMART_ACTION]:    { daily: HUGE },
    [ACTION_TYPES.NOVA_PREMIUM_MESSAGE]: { daily: HUGE },
    [ACTION_TYPES.ORGANIZE_DAY]:         { daily: HUGE },
    [ACTION_TYPES.WEEKLY_PLANNING]:      { weekly: HUGE },
    [ACTION_TYPES.VOICE_AI]:             { daily: HUGE },
    [ACTION_TYPES.PHOTO_ANALYSIS]:       { daily: HUGE },
    [ACTION_TYPES.ERRAND]:               { daily: HUGE },
    [ACTION_TYPES.ERRAND_CHECK]:         { daily: HUGE },
  },
})

/** El plan gratis cuando Focus Plus está en venta. Todo lo que no cuesta IA sigue sin límite. */
const FREE_ON_SALE = Object.freeze({
  [ACTION_TYPES.NOVA_MESSAGE]:      { daily: 10 },
  [ACTION_TYPES.NOVA_SMART_ACTION]: { daily: 10 },
  [ACTION_TYPES.ERRAND]:            { daily: 3, monthly: 3 },
  [ACTION_TYPES.ERRAND_CHECK]:      { daily: 1, monthly: 15 },
})

// Mensajes humanos por (plan, action_type). Devolvemos uno fallback si la
// combinación no está cubierta.
export const MESSAGES = Object.freeze({
  [PLANS.FREE]: {
    [ACTION_TYPES.NOVA_MESSAGE]:
      `Usaste todos tus mensajes de hoy con el asistente. Puedes seguir creando tareas y eventos a mano.`,
    [ACTION_TYPES.NOVA_SMART_ACTION]:
      `Llegaste al límite diario de acciones inteligentes del asistente. Puedes seguir conversando, pero las acciones automáticas se reanudan mañana.`,
    [ACTION_TYPES.ORGANIZE_DAY]:
      'Ya organizaste tu día las veces que el plan gratis permite hoy. Puedes hacerlo de nuevo mañana.',
    [ACTION_TYPES.WEEKLY_PLANNING]:
      'Ya usaste tu planificación semanal disponible en el plan gratis. Puedes seguir organizando tu día o crear tareas manualmente.',
    [ACTION_TYPES.VOICE_AI]:
      'Llegaste al límite diario de dictado por voz en el plan gratis. Vuelve mañana o escribe directamente.',
    [ACTION_TYPES.PHOTO_ANALYSIS]:
      'Llegaste al límite diario de análisis de fotos en el plan gratis. Vuelve mañana o agrega los eventos manualmente.',
    [ACTION_TYPES.NOVA_PREMIUM_MESSAGE]:
      `Llegaste al límite diario de respuestas avanzadas del asistente en el plan gratis. Las respuestas normales siguen disponibles.`,
  },
  [PLANS.EARLY_ACCESS]: {
    [ACTION_TYPES.NOVA_MESSAGE]:
      'Llegaste al límite ampliado de Early Access por hoy. Tu acceso se reinicia mañana.',
    [ACTION_TYPES.NOVA_SMART_ACTION]:
      'Llegaste al límite ampliado de acciones inteligentes en Early Access. Vuelve mañana.',
    [ACTION_TYPES.ORGANIZE_DAY]:
      'Llegaste al límite de Mi Día en Early Access por hoy. Vuelve mañana.',
    [ACTION_TYPES.WEEKLY_PLANNING]:
      'Usaste tus planificaciones semanales de Early Access esta semana. Se reinician en 7 días.',
    [ACTION_TYPES.VOICE_AI]:
      'Llegaste al límite de dictado por voz en Early Access por hoy. Vuelve mañana.',
    [ACTION_TYPES.PHOTO_ANALYSIS]:
      'Llegaste al límite de análisis de fotos en Early Access por hoy. Vuelve mañana.',
    [ACTION_TYPES.NOVA_PREMIUM_MESSAGE]:
      `Llegaste al límite ampliado de respuestas avanzadas del asistente en Early Access. Las respuestas normales siguen disponibles.`,
  },
})

const FALLBACK_LIMIT_MESSAGE =
  'Llegaste al límite de uso por ahora. Vuelve más tarde o sigue usando las funciones manuales.'

export function messageForLimit(plan, actionType) {
  return (
    MESSAGES?.[plan]?.[actionType] ||
    MESSAGES?.[PLANS.FREE]?.[actionType] ||
    FALLBACK_LIMIT_MESSAGE
  )
}

/**
 * Respuesta completa al llegar al tope de mensajes: cuántos eran y a qué hora
 * local vuelven. El contador cierra a medianoche UTC, que en América cae en la
 * tarde o noche del mismo día: decir «mañana» haría esperar de más.
 */
export function messageLimitDetails({ plan, period, used, limit, timezone, now = new Date() }) {
  const base = { action_type: ACTION_TYPES.NOVA_MESSAGE, period, used, limit }
  if (period !== 'daily' || !Number.isInteger(limit)) return { ...base, message: messageForLimit(plan, ACTION_TYPES.NOVA_MESSAGE) }
  const reset = new Date(now)
  reset.setUTCHours(24, 0, 0, 0)
  let when = ''
  try {
    const day = date => date.toLocaleDateString('en-CA', { timeZone: timezone })
    const time = reset.toLocaleTimeString('es', { timeZone: timezone, hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })
    if (timezone) when = ` Vuelves a tener mensajes ${day(reset) === day(new Date(now)) ? 'hoy' : 'mañana'} a las ${time}.`
  } catch { /* Zona horaria desconocida: se omite la hora, no se inventa. */ }
  return { ...base, reset_at: reset.toISOString(),
    message: `Usaste tus ${limit} mensajes de hoy con el asistente.${when} Mientras tanto puedes crear tareas y eventos a mano.` }
}

// ─────────────────────────────────────────────────────────────────────────────
// Helpers
// ─────────────────────────────────────────────────────────────────────────────

function normalizePlan(value) {
  const v = String(value || '').toLowerCase().trim()
  return VALID_PLANS.has(v) ? v : PLANS.FREE
}

/**
 * Devuelve el plan efectivo del usuario.
 *   * Sin fila → 'free'
 *   * expires_at vencido → 'free'
 *   * Plan inválido (legacy) → 'free'
 *   * Falla de DB → 'free' (degradación segura: el peor caso es bloquear
 *     más rápido a un usuario premium, no dejar pasar a un free).
 *   * Con Plus en venta, quien ya tenía su cuenta lo conserva gratis.
 */
export async function getUserPlan(admin, userId, account = {}) {
  return (await getPlanDetails(admin, userId, account)).plan
}

/** El plan y de dónde viene: `app_store` lo pagó, `founder` ya estaba antes de la venta, `gift` se lo dieron. */
export async function getPlanDetails(admin, userId, { createdAt = null, sale = SALE, now = Date.now() } = {}) {
  const row = await planRow(admin, userId), bought = String(row?.granted_by || '').startsWith('app_store')
  // Apple renueva cerca de la hora en que vence, y su aviso puede demorar: un rato más, para no cortarle a quien ya pagó.
  const ends = row?.expires_at ? Date.parse(row.expires_at) + (bought && row.plan === PLANS.PLUS ? RENEWAL_SLACK_MS : 0) : null
  const plan = row && !(ends < now && ends !== null) ? normalizePlan(row.plan) : PLANS.FREE
  if (plan !== PLANS.FREE) return { plan, source: bought ? 'app_store' : 'gift', until: bought && row.expires_at ? new Date(row.expires_at).toISOString() : null }
  const isFounder = sale.isOn && Date.parse(createdAt) < Date.parse(sale.since)
  return isFounder ? { plan: PLANS.PLUS, source: 'founder', until: null } : { plan: PLANS.FREE, source: null, until: null }
}

const RENEWAL_SLACK_MS = 12 * 3600_000

async function planRow(admin, userId) {
  if (!admin || !userId) return null
  try {
    const { data, error } = await admin.from('user_plans').select('plan, granted_by, expires_at').eq('user_id', userId).maybeSingle()
    return error ? null : data || null
  } catch { return null }
}

export function getLimit(plan, actionType, { sale = SALE } = {}) {
  const p = normalizePlan(plan)
  return (p === PLANS.FREE && sale.isOn ? FREE_ON_SALE[actionType] : null) || LIMITS?.[p]?.[actionType] || null
}

/** Lo que trae cada plan, para contarlo en la app con los números que de verdad se aplican. */
export function plansOnSale({ sale = SALE } = {}) {
  const of = (plan, on) => ({ messages: getLimit(plan, ACTION_TYPES.NOVA_MESSAGE, { sale: on }).daily, errands: getLimit(plan, ACTION_TYPES.ERRAND, { sale: on }).monthly })
  const on = { ...sale, isOn: true }
  return { free: of(PLANS.FREE, on), plus: of(PLANS.PLUS, on) }
}

function todayUtcISO() {
  const d = new Date()
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}-${String(d.getUTCDate()).padStart(2, '0')}`
}

function nextDailyResetIso() {
  const d = new Date()
  d.setUTCHours(24, 0, 0, 0)
  return d.toISOString()
}

function rangeDailyDays(now = new Date()) {
  // Solo hoy.
  return [todayUtcFor(now)]
}

function rangeWeeklyDays(now = new Date()) {
  // Últimos 7 días incluyendo hoy.
  const days = []
  for (let i = 0; i < 7; i++) {
    const d = new Date(now)
    d.setUTCDate(d.getUTCDate() - i)
    days.push(todayUtcFor(d))
  }
  return days
}

function rangeMonthlyDays(now = new Date()) {
  const days = []
  for (let i = 0; i < 30; i++) {
    const d = new Date(now)
    d.setUTCDate(d.getUTCDate() - i)
    days.push(todayUtcFor(d))
  }
  return days
}

function todayUtcFor(d) {
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}-${String(d.getUTCDate()).padStart(2, '0')}`
}

function nextWeeklyResetIso(now = new Date()) {
  // No hay "lunes" — usamos rolling 7 días, así que el reset es 24h adelante
  // del día más viejo que aún cuenta. Aproximación: 1 día desde ahora.
  const d = new Date(now)
  d.setUTCHours(24, 0, 0, 0)
  return d.toISOString()
}

/**
 * Cuenta el uso actual sumando filas de ai_usage en el rango correspondiente.
 *
 * Devuelve { used, limit, period, resetAt }.
 *   period puede ser 'daily' | 'weekly' | 'monthly'
 *   Si la limit config tiene varios periodos, gana el MÁS RESTRICTIVO
 *   (ej. weekly:1 con uso=1 y daily:5 con uso=0 → bloquea por weekly).
 */
async function getUsage(admin, userId, actionType, limitCfg) {
  // Determinar todos los periodos a chequear
  const periods = []
  if (limitCfg?.daily   != null) periods.push({ name: 'daily',   days: rangeDailyDays(),   limit: limitCfg.daily,   resetAt: nextDailyResetIso() })
  if (limitCfg?.weekly  != null) periods.push({ name: 'weekly',  days: rangeWeeklyDays(),  limit: limitCfg.weekly,  resetAt: nextWeeklyResetIso() })
  if (limitCfg?.monthly != null) periods.push({ name: 'monthly', days: rangeMonthlyDays(), limit: limitCfg.monthly, resetAt: nextWeeklyResetIso() })

  if (periods.length === 0) return { ok: true, soft: true, periods: [] }

  // Lo más eficiente es hacer una sola query por la unión de días, ya que
  // los rangos están anidados (daily ⊂ weekly ⊂ monthly).
  const allDays = [...new Set(periods.flatMap(p => p.days))]
  const { data, error } = await admin
    .from('ai_usage')
    .select('day, count')
    .eq('user_id', userId)
    .eq('endpoint', actionType)
    .in('day', allDays)

  if (error) {
    if (/does not exist|relation .* does not exist/i.test(error.message || '')) {
      return { ok: true, soft: true, reason: 'table_missing', periods: [] }
    }
    return { ok: true, soft: true, reason: 'db_error', periods: [] }
  }

  const byDay = new Map()
  for (const row of data || []) byDay.set(row.day, Number(row.count || 0))

  const enriched = periods.map(p => ({
    ...p,
    used: p.days.reduce((sum, day) => sum + (byDay.get(day) || 0), 0),
  }))

  // Bloqueamos si CUALQUIER periodo está lleno
  for (const p of enriched) {
    if (p.used >= p.limit) {
      return {
        ok: false,
        period: p.name,
        used: p.used,
        limit: p.limit,
        resetAt: p.resetAt,
        periods: enriched,
      }
    }
  }

  return { ok: true, periods: enriched }
}

/**
 * Modo beta global. Cuando BETA_UNLIMITED=true en env vars del backend,
 * checkLimit devuelve siempre ok=true (soft) sin consultar DB ni
 * incrementar contadores de bloqueo. recordUsage SIGUE escribiendo en
 * ai_usage / ai_usage_events para medir costos — solo se desactiva el
 * enforcement de límites, no la observabilidad.
 *
 * Activar/desactivar:
 *   - Vercel → Project Settings → Environment Variables → BETA_UNLIMITED
 *   - Dejar vacío o "false" para reactivar límites por plan.
 *
 * UI: el cliente puede leer si beta unlimited está activo via
 * GET /api/me/plan (campo `betaUnlimited` agregado más abajo).
 */
function isBetaUnlimited() {
  const v = String(process.env.BETA_UNLIMITED || '').trim().toLowerCase()
  return v === 'true' || v === '1' || v === 'yes'
}

export { isBetaUnlimited }

/**
 * Verifica si el usuario tiene cuota disponible para action_type. NO escribe.
 *
 * Devuelve:
 *   { ok: true,  remaining, plan, period }    — dentro del límite
 *   { ok: true,  soft: true, plan, reason }   — DB no disponible (no bloqueamos)
 *   { ok: true,  soft: true, plan, beta: true } — BETA_UNLIMITED activo
 *   { ok: false, plan, action_type, period, used, limit, resetAt, message }
 *
 * Uso típico:
 *   const check = await checkLimit(admin, userId, plan, ACTION_TYPES.NOVA_MESSAGE)
 *   if (!check.ok) return res.status(429).json({ error: 'quota_exceeded', ...check })
 *   // ... ejecutar acción que cuesta tokens ...
 *   await recordUsage(admin, userId, ACTION_TYPES.NOVA_MESSAGE)
 */
export async function checkLimit(admin, userId, plan, actionType) {
  if (!admin || !userId) {
    return { ok: true, soft: true, plan: PLANS.FREE }
  }
  if (!VALID_ACTION_TYPES.has(actionType)) {
    console.warn('[usageLimits] action_type desconocido:', actionType)
    return { ok: true, soft: true, plan }
  }

  // BETA_UNLIMITED: bypass total de enforcement. Sigue corriendo
  // recordUsage abajo (en focus-assistant.js) así que ai_usage_events
  // refleja el costo real para tracking de presupuesto.
  if (isBetaUnlimited()) {
    return { ok: true, soft: true, plan: normalizePlan(plan), beta: true }
  }

  const effectivePlan = normalizePlan(plan)
  const cfg = getLimit(effectivePlan, actionType)
  if (!cfg) {
    return { ok: true, soft: true, plan: effectivePlan }
  }

  const usage = await getUsage(admin, userId, actionType, cfg)
  if (usage.soft) {
    return { ok: true, soft: true, plan: effectivePlan, reason: usage.reason }
  }
  if (!usage.ok) {
    return {
      ok: false,
      plan: effectivePlan,
      action_type: actionType,
      period: usage.period,
      used: usage.used,
      limit: usage.limit,
      resetAt: usage.resetAt,
      message: messageForLimit(effectivePlan, actionType),
    }
  }

  const periodInfo = usage.periods?.[0]
  return {
    ok: true,
    plan: effectivePlan,
    action_type: actionType,
    remaining: Math.max(0, (periodInfo?.limit ?? Infinity) - (periodInfo?.used ?? 0)),
    limit: periodInfo?.limit,
    period: periodInfo?.name || 'daily',
  }
}

/**
 * Incrementa +1 el contador del usuario para action_type en HOY (UTC).
 *
 * Devuelve:
 *   { ok: true,  remaining? }                 — incrementó OK (best effort)
 *   { ok: true,  soft: true, reason }         — falló silencioso (no bloqueamos)
 *
 * No verifica el límite — para eso usar checkLimit() antes. Esta función está
 * pensada para llamarse DESPUÉS de que la acción IA se ejecutó con éxito;
 * así un bug en el modelo o un timeout no consumen cuota del usuario.
 */
function missingUsageRPC(error) {
  return error?.code === 'PGRST202' || error?.code === '42883'
}

export async function recordUsage(admin, userId, actionType) {
  if (!admin || !userId || !VALID_ACTION_TYPES.has(actionType)) return { ok: false, reason: 'invalid_usage_request' }
  const day = todayUtcISO()
  try {
    if (typeof admin.rpc === 'function') {
      const { data, error } = await admin.rpc('focus_increment_ai_usage', {
        p_user_id: userId, p_day: day, p_endpoint: actionType,
      })
      if (!error) return { ok: true, count: Number(data) }
      // Only a definitely missing function may use the compatibility path.
      // A timeout may have committed the increment; never increment twice.
      if (!missingUsageRPC(error)) return { ok: false, reason: 'increment_error' }
    }
    // Old schema compatibility: conditional update is a compare-and-swap.
    // Concurrent writes cannot replace each other's increments. Missing rows
    // use INSERT ON CONFLICT DO NOTHING, followed by a bounded retry.
    for (let attempt = 0; attempt < 5; attempt++) {
      const { data: row, error: selectError } = await admin.from('ai_usage')
        .select('count').eq('user_id', userId).eq('day', day).eq('endpoint', actionType).maybeSingle()
      if (selectError) return { ok: false, reason: 'select_error' }
      const current = Number(row?.count || 0)
      const next = { count: current + 1, updated_at: new Date().toISOString() }
      const mutation = row
        ? admin.from('ai_usage').update(next).eq('user_id', userId).eq('day', day)
            .eq('endpoint', actionType).eq('count', current)
        : admin.from('ai_usage').upsert({ user_id: userId, day, endpoint: actionType, ...next },
            { onConflict: 'user_id,day,endpoint', ignoreDuplicates: true })
      const { data: changed, error } = await mutation.select('count')
      if (error) return { ok: false, reason: 'increment_error' }
      if (changed?.length) return { ok: true, count: Number(changed[0].count) }
    }
    return { ok: false, reason: 'concurrent_usage' }
  } catch {
    return { ok: false, reason: 'unexpected' }
  }
}

/**
 * Atajo: checkLimit + recordUsage en una sola llamada. Usar cuando contar
 * "antes" del trabajo es aceptable (ej. requests baratos sin tokens).
 *
 * Devuelve lo mismo que checkLimit; si OK también incrementa.
 */
export async function enforceLimit(admin, userId, plan, actionType) {
  const check = await checkLimit(admin, userId, plan, actionType)
  if (!check.ok) return check
  if (!check.soft) await recordUsage(admin, userId, actionType)
  return check
}

/**
 * Devuelve un snapshot del uso del día/semana del usuario para todas las
 * acciones que tienen límite en su plan. Útil para mostrar progreso en UI
 * (Ajustes) o para tests. NO incrementa nada.
 */
export async function getUsageSnapshot(admin, userId, plan) {
  if (!admin || !userId) return null
  const effectivePlan = normalizePlan(plan)
  const out = { plan: effectivePlan, actions: {} }
  for (const actionType of Object.keys(LIMITS[effectivePlan] || {})) {
    const cfg = getLimit(effectivePlan, actionType)
    const usage = await getUsage(admin, userId, actionType, cfg)
    if (usage.soft) continue
    out.actions[actionType] = {
      limit: cfg,
      periods: usage.periods,
    }
  }
  return out
}

// ─────────────────────────────────────────────────────────────────────────────
// Corta-circuito de presupuesto global (tope de gasto de IA)
// ─────────────────────────────────────────────────────────────────────────────
//
// Protege el bolsillo del dueño: si el gasto ACUMULADO de IA (sumando TODOS los
// usuarios) supera el presupuesto configurado, cortamos las llamadas pagas y
// Nova degrada al parser local. Es una malla BLANDA — la malla DURA es el
// límite de gasto que el dueño pone en los dashboards de OpenAI/Anthropic
// (auto-recharge OFF + usage hard limit). Esta capa corta ANTES, en el número
// que el dueño elija, con un aviso amable.
//
// Se activa solo si hay presupuesto por env:
//   AI_DAILY_BUDGET_USD   — tope de gasto por día UTC
//   AI_MONTHLY_BUDGET_USD — tope de gasto en los últimos 30 días
// Sin ninguno seteado → no hay corte.
//
// Cacheamos el resultado ~60s para no consultar `ai_usage_events` en cada
// request. Consecuencia: el tope se puede sobrepasar por hasta ~60s de tráfico
// — aceptable; el tope duro del proveedor es la garantía real. Depende de que
// los precios en aiPricing.js estén bien (si no, el costo estimado es erróneo).

const BUDGET_CACHE_TTL_MS = 60_000
let _budgetCache = { at: 0, result: null }

function round6(n) { return Number((Number(n) || 0).toFixed(6)) }

function budgetLimitsFromEnv() {
  const daily = Number(process.env.AI_DAILY_BUDGET_USD)
  const monthly = Number(process.env.AI_MONTHLY_BUDGET_USD)
  return {
    daily: Number.isFinite(daily) && daily > 0 ? daily : null,
    monthly: Number.isFinite(monthly) && monthly > 0 ? monthly : null,
  }
}

/**
 * ¿Queda presupuesto de IA para atender esta request? NO escribe.
 *
 * Devuelve:
 *   { ok: true, soft: true, reason }              — sin presupuesto configurado / DB caída
 *   { ok: true, dailySpent, monthlySpent }        — dentro del presupuesto
 *   { ok: false, period, spent, budget, message } — presupuesto agotado → degradar a local
 */
const unavailableBudget = () => ({
  ok: false, unavailable: true, reason: 'budget_unavailable', period: 'unavailable',
  message: 'El asistente no está disponible por un momento. Puedes crear tus tareas manualmente y volver a intentarlo.',
})

export async function checkGlobalBudget(admin) {
  const { daily, monthly } = budgetLimitsFromEnv()
  if (daily == null && monthly == null) return { ok: true, soft: true, reason: 'no_budget' }
  if (!admin) return unavailableBudget()
  const now = Date.now()
  const today = new Date(now)
  today.setUTCHours(0, 0, 0, 0)
  const windowStart = monthly != null ? new Date(now - 30 * 86400000) : today
  const cacheKey = `${daily}:${monthly}:${today.toISOString()}`
  // Successful reads are never cached: new charges must be visible to the
  // next request. A confirmed exhausted budget can be cached briefly.
  if (_budgetCache.result?.ok === false && !_budgetCache.result.unavailable
      && _budgetCache.key === cacheKey && now - _budgetCache.at < BUDGET_CACHE_TTL_MS) return _budgetCache.result
  try {
    let dailySpent = 0, monthlySpent = 0, aggregated = false
    if (typeof admin.rpc === 'function') {
      const { data, error } = await admin.rpc('focus_ai_budget_totals', {
        p_since: windowStart.toISOString(), p_today: today.toISOString(),
      })
      if (error && !missingUsageRPC(error)) return unavailableBudget()
      if (!error && data?.[0]) {
        dailySpent = Number(data[0].daily_spent)
        monthlySpent = Number(data[0].monthly_spent)
        aggregated = true
      }
    }
    if (!aggregated) {
      let completed = false
      // Stable ordering and an upper timestamp keep concurrent inserts from
      // shifting later pages. Never silently accept the PostgREST 1000-row cap.
      let offset = 0
      for (let page = 0; page < 100; page++) {
        const { data, error, count } = await admin.from('ai_usage_events')
          .select('estimated_cost_usd, created_at', { count: 'exact' }).gte('created_at', windowStart.toISOString())
          .lte('created_at', new Date(now).toISOString())
          .order('created_at', { ascending: true }).order('id', { ascending: true })
          .range(offset, offset + 999)
        if (error || !Array.isArray(data) || !Number.isInteger(count) || count < 0) return unavailableBudget()
        for (const row of data) {
          const cost = Number(row.estimated_cost_usd)
          if (!Number.isFinite(cost) || cost < 0) return unavailableBudget()
          monthlySpent += cost
          if (new Date(row.created_at).getTime() >= today.getTime()) dailySpent += cost
        }
        offset += data.length
        if (offset >= count) { completed = true; break }
        if (data.length === 0) return unavailableBudget()
      }
      if (!completed) return unavailableBudget()
    }
    if (![dailySpent, monthlySpent].every(n => Number.isFinite(n) && n >= 0)) return unavailableBudget()
    const result = daily != null && dailySpent >= daily
      ? { ok: false, period: 'daily', spent: round6(dailySpent), budget: daily,
          message: `Llegaste al límite del asistente por hoy. Puedes seguir creando tus tareas manualmente.` }
      : monthly != null && monthlySpent >= monthly
        ? { ok: false, period: 'monthly', spent: round6(monthlySpent), budget: monthly,
            message: `Llegaste al límite del asistente de este periodo. Puedes seguir creando tus tareas manualmente.` }
        : { ok: true, dailySpent: round6(dailySpent), monthlySpent: round6(monthlySpent) }
    _budgetCache = { at: now, key: cacheKey, result }
    return result
  } catch {
    return unavailableBudget()
  }
}

// Solo para tests: permite resetear el caché entre casos.
export function __resetBudgetCache() { _budgetCache = { at: 0, result: null } }

// Re-exports legacy: usados por tests/auth-required.test.js antes de la
// migración. Mantenemos hasta limpiar tests viejos.
export const __test__ = { LIMITS, normalizePlan }
