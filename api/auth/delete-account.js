// POST /api/auth/delete-account
//
// Borra la cuenta del usuario autenticado y todos sus datos. Requerido para
// App Store Review (Guideline 5.1.1(v)) y para alinearse con GDPR/CCPA en el
// lanzamiento beta. La operación es irreversible — el cliente debe pedir
// confirmación explícita antes de invocarla.
//
// Algoritmo:
//   1. Validar JWT del usuario y obtener su id.
//   2. Limpiar a mano las tablas que NO tienen ON DELETE CASCADE hacia
//      auth.users. Hoy es una sola: `device_pairings`, cuyo FK es
//      ON DELETE SET NULL (migración 002) — sin este paso sus filas
//      sobrevivían al borrado con `email` y `token_hash` del usuario.
//      Best-effort: si falla (tabla ausente, etc.) NO bloquea el borrado.
//   3. Borrar el usuario desde auth.users via admin.auth.admin.deleteUser
//      (HARD delete) → eso cascadea events, tasks, suggestions,
//      user_memories, user_signals, user_behavior, push_subscriptions,
//      native_push_tokens, notif_log, calendar_feeds, kairos_links,
//      sent_notifications, notification_deliveries, ai_usage,
//      ai_usage_events, user_plans (todas REFERENCES auth.users con
//      ON DELETE CASCADE).
//
// IMPORTANTE: si en el futuro se agrega una tabla con datos del usuario,
// asegurarse de que tenga `REFERENCES auth.users(id) ON DELETE CASCADE`
// — si no, los datos quedan huérfanos y rompemos el contrato de borrado
// total que mostramos al usuario.
//
// Si cualquier paso falla, devolvemos 500 con un código identificable y el
// cliente puede reintentar — los pasos previos son idempotentes.
//
// Body opcional: { confirm: 'DELETE' } — el cliente envía este string como
// segundo cinturón contra clicks accidentales (la UI muestra un confirm con
// la palabra requerida).

import { rateLimited, clientIp } from '../_lib/rateLimit.js'
import { rejectCrossSiteUnsafe, setCorsHeaders } from '../_lib/security.js'
import { getSupabaseAdmin, getUserIdFromAuth } from '../_supabaseAdmin.js'

export const maxDuration = 30

// Tablas que sabemos que cascadean al borrar el auth user (CASCADE FK).
// Listadas aquí solo para documentación/visibilidad — NO las borramos
// manualmente, dejamos que Postgres haga el cascade vía deleteUser.
// const CASCADE_TABLES = [
//   'user_profiles', 'events', 'tasks', 'blocks',
//   'suggestions', 'user_memories', 'notif_log',
//   'user_signals', 'user_behavior',
//   'push_subscriptions', 'native_push_tokens',
//   'sent_notifications', 'calendar_feeds',
//   'notification_deliveries', 'ai_usage', 'ai_usage_events',
//   'user_plans', 'kairos_links',
// ]

// Tablas con datos del usuario cuyo FK NO cascadea (ON DELETE SET NULL): se
// borran explícitamente ANTES de deleteUser, mientras user_id aún apunta al
// usuario (después queda NULL y ya no se pueden ubicar sus filas).
const MANUAL_CLEANUP_TABLES = ['device_pairings']

export default async function handler(req, res) {
  setCorsHeaders(req, res, { methods: 'POST, OPTIONS' })
  if (req.method === 'OPTIONS') return res.status(200).end()
  if (req.method !== 'POST') return res.status(405).json({ error: 'method_not_allowed' })
  if (rejectCrossSiteUnsafe(req, res)) return

  // Rate limit por IP — borrar cuenta no es algo que se haga rápido.
  if (rateLimited(`delete-account:${clientIp(req)}`, { max: 5, windowMs: 60_000 })) {
    return res.status(429).json({ error: 'rate_limited' })
  }

  const userId = await getUserIdFromAuth(req)
  if (!userId) return res.status(401).json({ error: 'auth_required' })

  // Cinturón anti click-accidental: el cliente debe enviar la palabra "DELETE".
  // No es seguridad real (cualquier atacante con el JWT puede mandarla); es
  // un guard contra UX accidental — la UI pide al usuario tipear "DELETE".
  const confirm = String(req.body?.confirm || '').trim()
  if (confirm !== 'DELETE') {
    return res.status(400).json({ error: 'missing_confirmation' })
  }

  const admin = getSupabaseAdmin()
  if (!admin) return res.status(503).json({ error: 'no_backend_supabase' })

  try {
    // Paso 2 — cleanup manual de tablas sin CASCADE. Best-effort: ni un
    // error de Supabase (viene en `error`, no lanza) ni una excepción deben
    // impedir el borrado de la cuenta.
    for (const table of MANUAL_CLEANUP_TABLES) {
      try {
        const { error: cleanupErr } = await admin.from(table).delete().eq('user_id', userId)
        if (cleanupErr) console.warn(`[delete-account] cleanup ${table} failed:`, cleanupErr.message)
      } catch (cleanupEx) {
        console.warn(`[delete-account] cleanup ${table} threw:`, cleanupEx?.name || 'Error')
      }
    }

    // El cascade de la FK cubre lo que tiene REFERENCES auth.users(id)
    // ON DELETE CASCADE — las demás tablas privadas del usuario.
    // deleteUser invalida el access_token actual además de borrar la fila
    // de auth.users; el cliente hará logout local al recibir 200.
    //
    // HARD delete (2º parámetro `shouldSoftDelete = false`). Antes se pasaba
    // `true`, que en supabase-js es SOFT delete: la fila de auth.users queda
    // (con deleted_at y el email ofuscado), los FK con ON DELETE CASCADE no
    // se disparan y TODOS los datos del usuario seguían en la base — la
    // cuenta "desaparecía" para el login pero nada se borraba, contra lo que
    // promete la UI, la política de privacidad y la Guideline 5.1.1(v).
    const { error } = await admin.auth.admin.deleteUser(userId, false)
    if (error) {
      console.error('[delete-account] admin.deleteUser failed:', error.message)
      return res.status(500).json({ error: 'delete_failed' })
    }

    return res.status(200).json({ ok: true })
  } catch (err) {
    console.error('[delete-account] unexpected', err?.name || 'Error')
    return res.status(500).json({ error: 'internal_error' })
  }
}
