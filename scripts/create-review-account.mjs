#!/usr/bin/env node
// Cuenta de App Review para el acceso con contraseña que ofrece iOS.
// Sin argumentos solo simula la carga. No consulta Supabase.
// Para crearla, configura SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY y
// APP_REVIEW_PASSWORD en el entorno privado y ejecuta
//   node scripts/create-review-account.mjs --apply
// Si la creación se interrumpió, busca su UUID en Supabase Auth, configura
// APP_REVIEW_USER_ID y ejecuta --resume. Solo completa lotes faltantes de
// una cuenta creada por este script. Nunca borra datos ni cambia contraseñas.
// Mantén las credenciales fuera de Git y de los registros.
import { pathToFileURL } from 'node:url'
import { randomUUID } from 'node:crypto'

export const REVIEW_EMAIL = 'appreview@usefocus.me'
const TIMEZONE = 'America/Santiago'

function civilDate(offsetDays, now = new Date()) {
  // Sumar días civiles evita saltar o repetir una fecha al cambiar el horario de verano.
  const parts = new Intl.DateTimeFormat('en-CA', { timeZone: TIMEZONE,
    year: 'numeric', month: '2-digit', day: '2-digit' }).formatToParts(now)
  const { year, month, day } = Object.fromEntries(parts.map(({ type, value }) => [type, Number(value)]))
  return new Date(Date.UTC(year, month - 1, day + offsetDays)).toISOString().slice(0, 10)
}

// Instante UTC de una hora civil en Santiago (sin depender de la zona del equipo).
function zonedInstant(dateISO, time) {
  const [y, m, d] = dateISO.split('-').map(Number)
  const [hh, mm] = time.split(':').map(Number)
  const guess = Date.UTC(y, m - 1, d, hh, mm)
  const parts = Object.fromEntries(new Intl.DateTimeFormat('en-US', { timeZone: TIMEZONE, hourCycle: 'h23',
    year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit' })
    .formatToParts(new Date(guess)).filter(p => p.type !== 'literal').map(p => [p.type, Number(p.value)]))
  const asZoned = Date.UTC(parts.year, parts.month - 1, parts.day, parts.hour, parts.minute)
  return new Date(guess - (asZoned - guess)).toISOString()
}

export function sampleData(userId, now = new Date()) {
  const today = civilDate(0, now), tomorrow = civilDate(1, now), later = civilDate(3, now)
  const event = (title, date, start, end, extra = {}) => ({ id: randomUUID(), user_id: userId, title,
    start_time: zonedInstant(date, start), end_time: end ? zonedInstant(date, end) : null,
    is_reminder: false, inferred_duration: false, source: 'local', ...extra })
  const task = (title, extra = {}) => ({ id: randomUUID(), user_id: userId, title, is_completed: false, ...extra })
  return {
    events: [
      event('Clase de Estadística', today, '09:00', '10:30', { location: 'Sala B-204', section: 'estudio' }),
      event('Almuerzo con Sofía', today, '13:30', '14:30', { section: 'personal' }),
      event('Gimnasio', today, '19:00', '20:00', { section: 'entrenamiento' }),
      event('Reunión de proyecto', tomorrow, '11:00', '12:00', { section: 'reunion', notes: 'Llevar avance del informe' }),
      event('Llamar al dentista', tomorrow, '16:00', null, { is_reminder: true, section: 'reminder' }),
      event('Entrega del informe final', later, '23:00', null, { is_reminder: true, section: 'reminder' }),
    ],
    tasks: [
      task('Terminar el informe de Marketing', { priority: 'alta', due_date: later, category: 'semana' }),
      task('Comprar regalo para mamá', { priority: 'media', due_date: tomorrow, category: 'semana' }),
      task('Revisar apuntes de Estadística', { priority: 'media', due_date: today, due_time: '18:00:00', category: 'hoy' }),
      task('Pagar la cuenta de la luz', { priority: 'baja', category: 'algun_dia' }),
      task('Responder correo del profesor', { priority: 'media', category: 'hoy', is_completed: true, done_at: new Date(now.getTime() - 3_600_000).toISOString() }),
    ],
  }
}

const MARKER = 'focus-app-review-v1'
const UUID = /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i

// No mostrar mensajes de Supabase, cabeceras ni objetos que puedan incluir secretos.
class SetupError extends Error {}
async function checked(request, message) {
  const result = await request
  if (!result || result.error) throw new SetupError(message)
  return result.data
}

function batches(userId, now) {
  const { events, tasks } = sampleData(userId, now)
  return {
    user_plans: [{ user_id: userId, plan: 'early_access', granted_by: 'manual',
      expires_at: new Date(now.getTime() + 120 * 86_400_000).toISOString(), notes: 'App Review (Apple)' }],
    focus_events: events,
    focus_tasks: tasks,
  }
}

export async function provisionReviewAccount(admin, { password, resumeId, now = new Date() }) {
  const resume = resumeId !== undefined
  if (resume && !UUID.test(resumeId)) throw new SetupError('Indica el UUID de revisión en APP_REVIEW_USER_ID.')
  if (!resume && (typeof password !== 'string' || password.trim().length < 12 || password.length > 128)) {
    throw new SetupError('APP_REVIEW_PASSWORD debe tener entre 12 y 128 caracteres.')
  }

  // Verificar las columnas de las migraciones 015 y 018 antes de crear la cuenta.
  for (const [table, rows] of Object.entries(batches(null, now))) {
    const columns = [...new Set(rows.flatMap(Object.keys))].join(',')
    await checked(admin.from(table).select(columns).limit(0), 'Revisa el esquema y los permisos de ' + table + '.')
  }

  // app_metadata solo puede establecerse con permisos administrativos.
  // Un correo coincidente o user_metadata no acreditan que sea nuestra cuenta.
  const auth = admin.auth.admin
  const created = resume
    ? await checked(auth.getUserById(resumeId), 'No se pudo consultar la cuenta de revisión.')
    : await checked(auth.createUser({ email: REVIEW_EMAIL, password, email_confirm: true,
        app_metadata: { focus_purpose: MARKER }, user_metadata: { full_name: 'App Review' } }),
      'No se pudo crear la cuenta. Si ya existe, verifica su origen antes de continuar.')
  const user = created?.user
  if (!UUID.test(user?.id) || (resume && user.id !== resumeId) ||
      user.email?.toLowerCase() !== REVIEW_EMAIL || user.app_metadata?.focus_purpose !== MARKER) {
    throw new SetupError('La cuenta no coincide con la de revisión. No se cargarán datos.')
  }

  const added = {}
  for (const [table, rows] of Object.entries(batches(user.id, now))) {
    const isPlan = table === 'user_plans'
    const existing = await checked(admin.from(table).select(isPlan ? 'plan,expires_at' : 'id')
      .eq('user_id', user.id).limit(1), 'No se pudo consultar ' + table + '.')
    if (!Array.isArray(existing)) throw new SetupError('Respuesta inesperada al consultar ' + table + '.')
    if (existing.length) {
      if (isPlan && (existing[0].plan !== 'early_access' || !(Date.parse(existing[0].expires_at) > now.getTime()))) {
        throw new SetupError('El plan existente no es early_access temporal vigente. Revísalo en Supabase.')
      }
      added[table] = 0
      continue
    }
    await checked(admin.from(table).insert(rows), 'No se pudo completar ' + table + '. Revisa Supabase y usa --resume.')
    added[table] = rows.length
  }
  return added
}

export async function runReviewSetup(args, log = console.log) {
  if (!args.length || (args.length === 1 && args[0] === '--dry-run')) {
    const { events, tasks } = sampleData(null)
    log(`Simulación local sin cambios. Plan early_access por 120 días, ${events.length} eventos y ${tasks.length} pendientes. Usa --apply para crear la cuenta.`)
    return
  }
  if (args.length !== 1 || !['--apply', '--resume'].includes(args[0])) {
    throw new SetupError('Usa --dry-run, --apply o --resume.')
  }
  const { SUPABASE_URL: url, SUPABASE_SERVICE_ROLE_KEY: key, APP_REVIEW_PASSWORD: password,
    APP_REVIEW_USER_ID: resumeId } = process.env
  if (!url || !key) throw new SetupError('Faltan SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY.')
  if (new URL(url).protocol !== 'https:') throw new SetupError('Usa una URL segura de Supabase.')
  const { createClient } = await import('@supabase/supabase-js')
  const admin = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } })
  const result = await provisionReviewAccount(admin, args[0] === '--resume' ? { resumeId: resumeId || '' } : { password })
  log(`Cuenta de revisión preparada. Se añadieron ${result.focus_events} eventos y ${result.focus_tasks} pendientes.`)
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  runReviewSetup(process.argv.slice(2)).catch(error => {
    console.error(error instanceof SetupError ? error.message : 'No se pudo completar la configuración. Verifica el estado en Supabase antes de reintentar.')
    process.exitCode = 1
  })
}
