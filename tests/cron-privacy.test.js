// Privacidad del cron de notificaciones.
//
// El repo es público ⇒ los logs de GitHub Actions son públicos. Antes:
//   - api/cron-notifications.js devolvía `actions: [{ user_id, event_id,
//     title, … }]`, y
//   - el workflow hacía `cat response.json`.
// Resultado: ids de usuarios y títulos de eventos en logs públicos cada 5 min.
//
// Runner: node --test (mismo que el resto de tests/).

import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import test from 'node:test'
import webpush from 'web-push'

import { installFakeBackend, json, mockRes, FAKE_USER_ID } from './helpers/fake-backend.js'

const SECRET_TITLE = 'Cita con oncología'
const EVENT_ID = 'evt-privado-123'

// Evento que arranca en ~9 min → el offset de 10 min cae en ventana de envío.
const startsAt = new Date(Date.now() + 9 * 60_000)
const hh = String(startsAt.getUTCHours()).padStart(2, '0')
const mm = String(startsAt.getUTCMinutes()).padStart(2, '0')

const backend = installFakeBackend({
  tables: {
    events: [{
      id: EVENT_ID, user_id: FAKE_USER_ID, title: SECRET_TITLE,
      time: `${hh}:${mm}`, date: startsAt.toISOString().slice(0, 10),
      section: 'focus', icon: 'event', description: null,
      reminder_offsets: [10], timezone: 'UTC',
    }],
    // sin suscripciones → 0 envíos (web-push/APNs no usan fetch; no se llaman)
  },
})

const vapid = webpush.generateVAPIDKeys()
process.env.VAPID_PUBLIC_KEY = vapid.publicKey
process.env.VAPID_PRIVATE_KEY = vapid.privateKey
process.env.CRON_SECRET = 'cron-test-secret'

const { default: cronHandler } = await import('../api/cron-notifications.js')

function cronReq(secret = 'cron-test-secret') {
  return { method: 'GET', headers: { authorization: `Bearer ${secret}` }, query: {} }
}

test('cron: la respuesta trae solo agregados — sin ids de usuario/evento ni títulos', async () => {
  const res = mockRes()
  await cronHandler(cronReq(), res)

  assert.equal(res.statusCode, 200, JSON.stringify(res.body))
  assert.equal(res.body.ok, true)
  assert.equal(res.body.checked, 1, 'el evento debe haberse evaluado (si no, el test no prueba nada)')

  // Contrato: únicamente contadores.
  assert.deepEqual(Object.keys(res.body).sort(), [
    'by_kind', 'checked', 'failures', 'native_sent', 'notifications',
    'now', 'ok', 'pushes', 'quiet_skipped', 'web_sent',
  ])
  assert.equal('actions' in res.body, false)
  for (const key of ['checked', 'pushes', 'failures', 'quiet_skipped', 'notifications', 'web_sent', 'native_sent']) {
    assert.equal(typeof res.body[key], 'number', key)
  }
  for (const [kind, count] of Object.entries(res.body.by_kind)) {
    assert.match(kind, /^[a-z_]+$/)
    assert.equal(typeof count, 'number')
  }

  const serialized = JSON.stringify(res.body)
  assert.ok(!serialized.includes(FAKE_USER_ID), 'no debe filtrar user_id')
  assert.ok(!serialized.includes(EVENT_ID), 'no debe filtrar event_id')
  assert.ok(!serialized.includes(SECRET_TITLE), 'no debe filtrar títulos de eventos')
})

test('cron: sin el secreto correcto → 401 y no se consulta la base', async () => {
  backend.calls.length = 0
  const res = mockRes()
  await cronHandler(cronReq('otro-secreto'), res)
  assert.equal(res.statusCode, 401)
  assert.equal(backend.calls.length, 0)
})

test('cron: el código no loguea el endpoint de push completo ni el token APNs entero', async () => {
  const src = await readFile(new URL('../api/cron-notifications.js', import.meta.url), 'utf8')
  const logLines = src.split('\n').filter(l => /console\.(log|warn|error|info)\(/.test(l))
  assert.ok(logLines.length > 0)
  for (const line of logLines) {
    assert.doesNotMatch(line, /(?<!pushEndpointHost\()row\.endpoint\s*[,)]/, `endpoint crudo en log: ${line.trim()}`)
    assert.doesNotMatch(line, /row\.token\s*[,)]/, `token crudo en log: ${line.trim()}`)
  }
  const kairos = await readFile(new URL('../api/kairos/inbox.js', import.meta.url), 'utf8')
  for (const line of kairos.split('\n').filter(l => /console\.(log|warn|error|info)\(/.test(l))) {
    assert.doesNotMatch(line, /row\.token\s*[,)]/, `token crudo en log: ${line.trim()}`)
    assert.doesNotMatch(line, /sub\.endpoint\s*[,)]/, `endpoint crudo en log: ${line.trim()}`)
  }
})

test('workflow: no imprime el body crudo de la respuesta (logs públicos)', async () => {
  const workflow = await readFile(
    new URL('../.github/workflows/notifications-cron.yml', import.meta.url),
    'utf8',
  )
  assert.doesNotMatch(workflow, /^\s*cat\s+response\.json/m)
  assert.match(workflow, /-o response\.json/)
  assert.match(workflow, /HTTP status: \$HTTP_CODE/)
  // El resumen sale de campos numéricos, no del body entero.
  assert.match(workflow, /jq -r/)
  assert.doesNotMatch(workflow, /jq\s+(-r\s+)?['"]?\.['"]?\s+response\.json/)
})
