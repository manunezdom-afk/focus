#!/usr/bin/env node
// Crea (o deja al día) la cuenta para la revisión de Apple (guía 2.1).
//
// El login normal de Focus es solo con código por correo, y el revisor no puede
// recibirlo. Esta cuenta, y solo esta, entra con contraseña desde la pantalla
// de login de iOS (al escribir el correo aparece el campo de contraseña).
//
// Uso (una vez antes de enviar a revisión, y de nuevo si cambias la contraseña):
//   SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... APP_REVIEW_PASSWORD='...' \
//     node scripts/create-review-account.mjs
//
// Qué hace:
//   1. Crea el usuario appreview@usefocus.me con correo confirmado, o le
//      actualiza la contraseña si ya existe.
//   2. Le asigna el plan early_access por 120 días, para que el revisor no
//      choque con el límite diario de Hilante.
//   3. Reemplaza sus pendientes y eventos con datos de ejemplo de esta semana
//      (siempre relativos a hoy, así que conviene correrlo el día del envío).
//
// No imprime la contraseña ni las claves. Pon la contraseña en las notas para
// el revisor de App Store Connect, no en el repositorio.

import { createClient } from '@supabase/supabase-js'
import { randomUUID } from 'node:crypto'

export const REVIEW_EMAIL = 'appreview@usefocus.me'
const TIMEZONE = 'America/Santiago'

function civilDate(offsetDays, now = new Date()) {
  const date = new Date(now.getTime() + offsetDays * 86_400_000)
  return new Intl.DateTimeFormat('en-CA', { timeZone: TIMEZONE, year: 'numeric', month: '2-digit', day: '2-digit' }).format(date)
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

async function findUser(admin, email) {
  for (let page = 1; page <= 50; page++) {
    const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 200 })
    if (error) throw new Error(`listUsers: ${error.code || error.status || 'error'}`)
    const found = data.users.find(user => user.email?.toLowerCase() === email)
    if (found) return found
    if (data.users.length < 200) return null
  }
  return null
}

async function main() {
  const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY
  const password = process.env.APP_REVIEW_PASSWORD
  if (!url || !key) throw new Error('Faltan SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY')
  if (!password || password.length < 12) throw new Error('APP_REVIEW_PASSWORD debe tener al menos 12 caracteres')

  const admin = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } })
  let user = await findUser(admin, REVIEW_EMAIL)
  if (user) {
    const { error } = await admin.auth.admin.updateUserById(user.id, { password, email_confirm: true })
    if (error) throw new Error(`updateUser: ${error.code || error.status || 'error'}`)
    console.log('Cuenta de revisión existente: contraseña actualizada.')
  } else {
    const { data, error } = await admin.auth.admin.createUser({ email: REVIEW_EMAIL, password, email_confirm: true,
      user_metadata: { full_name: 'App Review' } })
    if (error) throw new Error(`createUser: ${error.code || error.status || 'error'}`)
    user = data.user
    console.log('Cuenta de revisión creada.')
  }

  const expires = new Date(Date.now() + 120 * 86_400_000).toISOString()
  const { error: planError } = await admin.from('user_plans').upsert({ user_id: user.id, plan: 'early_access',
    granted_by: 'manual', expires_at: expires, notes: 'App Review (Apple)' }, { onConflict: 'user_id' })
  if (planError) console.warn('No se pudo asignar early_access:', planError.code || 'error')

  const { events, tasks } = sampleData(user.id)
  for (const table of ['focus_events', 'focus_tasks']) {
    const { error } = await admin.from(table).delete().eq('user_id', user.id)
    if (error) throw new Error(`${table} delete: ${error.code || 'error'}`)
  }
  const { error: eventsError } = await admin.from('focus_events').insert(events)
  if (eventsError) throw new Error(`focus_events insert: ${eventsError.code || 'error'}`)
  const { error: tasksError } = await admin.from('focus_tasks').insert(tasks)
  if (tasksError) throw new Error(`focus_tasks insert: ${tasksError.code || 'error'}`)
  console.log(`Datos de ejemplo cargados: ${events.length} eventos y ${tasks.length} pendientes.`)
  console.log(`Correo para las notas del revisor: ${REVIEW_EMAIL}`)
}

if (import.meta.url === `file://${process.argv[1]}`) {
  main().catch(error => { console.error(error.message); process.exit(1) })
}
