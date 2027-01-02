// El plan de la cuenta y cuánto lleva usado de IA hoy, en la semana y en el mes. Tres entradas en una sola función, para
// no pasar del máximo de funciones del hosting:
//
//   GET  /api/me/plan       → cómo está. Solo lee.
//   POST /api/me/plan       → la app manda una compra de Focus Plus firmada por el App Store: { transaction, move? }.
//   POST /api/app-store     → Apple avisa que se renovó, venció o se devolvió: { signedPayload }. Ver `vercel.json`.
//
// Las dos primeras piden la sesión; la tercera no trae sesión y vale por la firma de Apple (`appStore.js`).
//
// Respuesta: { plan, planLabel, usage, betaUnlimited, plus: { onSale, isActive, source, until, free, paid }, purchase? }
//   usage[acción] = { limit: { daily?, weekly?, monthly? }, periods: [{ name, limit, used, resetAt }] }
//   plus.onSale: si a esta cuenta se le puede ofrecer. plus.source: 'app_store', 'founder' (ya estaba antes de la venta) o 'gift'.
//   purchase: qué pasó con la compra que mandó (`savePlus`).

import { rateLimited, clientIp } from '../_lib/rateLimit.js'
import { rejectCrossSiteUnsafe, setCorsHeaders } from '../_lib/security.js'
import { getSupabaseAdmin, getUserFromAuth } from '../_supabaseAdmin.js'
import { canBuyPlus, getPlanDetails, getUsageSnapshot, isBetaUnlimited, plansOnSale, PLANS, SALE } from '../_lib/usageLimits.js'
import { plusFrom, readNotice, readSigned } from '../_lib/appStore.js'
import { savePlus } from '../_lib/plusPlan.js'

export const maxDuration = 10

const PLAN_LABELS = {
  [PLANS.FREE]:         'Free',
  [PLANS.EARLY_ACCESS]: 'Early Access',
  [PLANS.PLUS]:         'Plus',
  [PLANS.PRO]:          'Pro',
  [PLANS.ADMIN]:        'Admin',
}

/** Cómo está la cuenta, tal como lo muestra la app. */
async function summary(admin, user, sale) {
  const { plan, source, until } = admin ? await getPlanDetails(admin, user.id, { createdAt: user.createdAt, sale }) : { plan: PLANS.FREE, source: null, until: null }
  const usage = admin ? (await getUsageSnapshot(admin, user.id, plan))?.actions ?? {} : {}
  const isActive = [PLANS.PLUS, PLANS.PRO, PLANS.ADMIN].includes(plan), { free, plus } = plansOnSale()
  return { plan, planLabel: PLAN_LABELS[plan] || PLAN_LABELS[PLANS.FREE], usage, betaUnlimited: isBetaUnlimited(),
    plus: { onSale: canBuyPlus(plan, sale), isActive, source: isActive ? source : null, until: isActive ? until : null, free, paid: plus } }
}

/** Lo que Apple avisa. Con 200 no lo manda de nuevo; con un error insiste durante tres días. */
async function notice(req, res, { getAdmin, root }) {
  const said = readNotice(req.body?.signedPayload, { root })
  if (!said) return res.status(400).json({ error: 'invalid_notice' })
  const { status } = said.bought ? await savePlus(getAdmin(), said.bought) : { status: 'ignored' }
  console.info('[focus_plus]', JSON.stringify({ from: 'apple', type: said.type, detail: said.detail, sandbox: said.bought?.isSandbox ?? null, status }))
  return res.status(status === 'unavailable' ? 503 : 200).json({ ok: status !== 'unavailable' })
}

export function createPlanHandler({ authenticate = getUserFromAuth, getAdmin = getSupabaseAdmin, limited = rateLimited, sale = SALE, root } = {}) {
  return async function handler(req, res) {
    setCorsHeaders(req, res, { methods: 'GET, POST, OPTIONS' })
    if (req.method === 'OPTIONS') return res.status(200).end()
    if (!['GET', 'POST'].includes(req.method)) return res.status(405).json({ error: 'method_not_allowed' })
    if (rejectCrossSiteUnsafe(req, res)) return
    res.setHeader('Cache-Control', 'no-store')
    const isApple = req.query?.store === '1' && req.method === 'POST'
    // Solo lee, o guarda una compra firmada: 60 por minuto alcanzan para cualquier pantalla. Apple avisa por muchas personas a la vez.
    if (limited(`me-plan:${isApple ? 'store:' : ''}${clientIp(req)}`, { max: isApple ? 600 : 60, windowMs: 60_000 })) return res.status(429).json({ error: 'rate_limited' })
    if (isApple) return notice(req, res, { getAdmin, root })

    const user = await authenticate(req)
    if (!user) return res.status(401).json({ error: 'auth_required' })
    const admin = getAdmin()
    let purchase
    if (req.method === 'POST') {
      const bought = plusFrom(readSigned(req.body?.transaction, { root }))
      if (!bought) return res.status(400).json({ error: 'invalid_purchase' })
      const { status } = await savePlus(admin, bought, { userId: user.id, move: req.body?.move === true })
      console.info('[focus_plus]', JSON.stringify({ from: 'app', product: bought.product, sandbox: bought.isSandbox, status }))
      if (status === 'unavailable') return res.status(503).json({ error: 'plan_unavailable' })
      purchase = status
    }
    try {
      return res.status(200).json({ ...await summary(admin, user, sale), ...(purchase ? { purchase } : {}) })
    } catch (err) {
      console.error('[me/plan] unexpected', err?.name || 'Error')
      // Sin poder leer, la app sigue mostrando algo coherente: el plan gratis, sin usos.
      return res.status(200).json({ ...await summary(null, user, sale), ...(purchase ? { purchase } : {}) })
    }
  }
}

export default createPlanHandler()
