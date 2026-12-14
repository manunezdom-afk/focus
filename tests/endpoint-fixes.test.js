// Regresiones de tres endpoints (handlers reales + fetch falso, sin red):
//   - analyze-photo: key del PROVEEDOR inválida → 503 (no 401: los clientes
//     leen 401 como "sesión expirada").
//   - push (action=test): no devuelve al cliente el body de error del push
//     service de terceros.
//   - kairos/inbox: `.catch()` encadenado a un query builder de Supabase (no
//     existe ese método) tiraba TypeError: la suscripción expirada no se
//     borraba y el resto de dispositivos no recibía el push.
//
// Runner: node --test (mismo que el resto de tests/).

import assert from 'node:assert/strict'
import test from 'node:test'
import webpush from 'web-push'

import {
  installFakeBackend, json, mockRes, buildAuthedReq, FAKE_USER_ID,
} from './helpers/fake-backend.js'

const backend = installFakeBackend()

const vapid = webpush.generateVAPIDKeys()
process.env.VAPID_PUBLIC_KEY = vapid.publicKey
process.env.VAPID_PRIVATE_KEY = vapid.privateKey
process.env.ANTHROPIC_API_KEY = 'anthropic-test-key'
// Estos tests ejercitan el camino Claude; el de OpenAI tiene los suyos abajo.
delete process.env.OPENAI_API_KEY
delete process.env.NOVA_PROVIDER_FORCE
delete process.env.AI_DAILY_BUDGET_USD
delete process.env.AI_MONTHLY_BUDGET_USD

const { default: analyzePhoto } = await import('../api/analyze-photo.js')
const { default: pushHandler } = await import('../api/push.js')
const { default: kairosInbox } = await import('../api/kairos/inbox.js')

function reset({ routes = [], tables = {} } = {}) {
  backend.calls.length = 0
  backend.state.routes = routes
  backend.state.tables = tables
}

// web-push envía por https (no fetch): se reemplaza el método del módulo, que
// los handlers invocan como `webpush.sendNotification(...)`.
function stubWebPush(t, impl) {
  const original = webpush.sendNotification
  webpush.sendNotification = impl
  t.after(() => { webpush.sendNotification = original })
}

const SUBS = [
  { endpoint: 'https://push.example.test/send/AAAA-expirada', p256dh: 'k1', auth: 'a1' },
  { endpoint: 'https://push.example.test/send/BBBB-vigente', p256dh: 'k2', auth: 'a2' },
]

// ─── analyze-photo ──────────────────────────────────────────────────────────

test('analyze-photo: 401 del proveedor → 503 invalid_api_key (no 401)', async () => {
  reset({
    routes: [{
      match: /^https:\/\/api\.anthropic\.com\//,
      handle: () => json({ type: 'error', error: { type: 'authentication_error', message: 'invalid x-api-key' } }, 401),
    }],
  })
  const res = mockRes()
  await analyzePhoto(buildAuthedReq({
    body: { images: [{ base64: 'aGVsbG8=', mediaType: 'image/jpeg' }] },
  }), res)

  assert.equal(res.statusCode, 503)
  assert.equal(res.body.error, 'invalid_api_key')
  // Copy visible: español neutro, sin detalles del proveedor.
  assert.equal(res.body.message, 'Servicio temporalmente no disponible.')
  assert.ok(!JSON.stringify(res.body).includes('x-api-key'))
})

function withOpenAIKey(t) {
  process.env.OPENAI_API_KEY = 'openai-test-key'
  t.after(() => { delete process.env.OPENAI_API_KEY })
}

const PHOTO_BODY = { images: [{ base64: 'aGVsbG8=', mediaType: 'image/jpg' }] }

test('analyze-photo: con key de OpenAI usa GPT-5.6 Terra con imagen + schema estricto', async (t) => {
  withOpenAIKey(t)
  reset({
    routes: [{
      match: /^https:\/\/api\.openai\.com\/v1\/responses$/,
      handle: () => json({
        model: 'gpt-5.6-terra',
        output_text: JSON.stringify({ events: [
          { title: 'Cálculo', date: '2026-12-14', time: '10:30', endTime: '12:00' },
          { title: '  ', date: null, time: null, endTime: null },
        ] }),
        usage: { input_tokens: 1200, output_tokens: 300 },
      }),
    }],
  })
  const res = mockRes()
  await analyzePhoto(buildAuthedReq({ body: PHOTO_BODY }), res)

  assert.equal(res.statusCode, 200)
  assert.deepEqual(res.body.events.map(e => e.title), ['Cálculo'])
  const call = backend.calls.find(c => c.url.startsWith('https://api.openai.com/'))
  assert.ok(call, 'debe llamar a OpenAI')
  assert.equal(call.body.model, 'gpt-5.6-terra')
  assert.equal(call.body.text.format.type, 'json_schema')
  assert.equal(call.body.text.format.strict, true)
  const image = call.body.input[0].content.find(c => c.type === 'input_image')
  assert.equal(image.image_url, 'data:image/jpeg;base64,aGVsbG8=')
  assert.ok(!backend.calls.some(c => c.url.startsWith('https://api.anthropic.com/')), 'no debe tocar Claude')
})

test('analyze-photo: si OpenAI falla y hay key de Anthropic, responde Claude', async (t) => {
  withOpenAIKey(t)
  reset({
    routes: [
      { match: /^https:\/\/api\.openai\.com\//, handle: () => json({ error: { message: 'overloaded' } }, 500) },
      {
        match: /^https:\/\/api\.anthropic\.com\//,
        handle: () => json({ model: 'claude-haiku-4-5', content: [{ type: 'text', text: '[{"title":"Gym","date":null,"time":"18:00","endTime":null}]' }], usage: { input_tokens: 10, output_tokens: 10 } }),
      },
    ],
  })
  const res = mockRes()
  await analyzePhoto(buildAuthedReq({ body: PHOTO_BODY }), res)
  assert.equal(res.statusCode, 200)
  assert.deepEqual(res.body.events.map(e => e.title), ['Gym'])
})

test('analyze-photo: key de OpenAI inválida sin Anthropic → 503 invalid_api_key', async (t) => {
  withOpenAIKey(t)
  const savedAnthropic = process.env.ANTHROPIC_API_KEY
  delete process.env.ANTHROPIC_API_KEY
  t.after(() => { process.env.ANTHROPIC_API_KEY = savedAnthropic })
  reset({
    routes: [{ match: /^https:\/\/api\.openai\.com\//, handle: () => json({ error: { message: 'bad key' } }, 401) }],
  })
  const res = mockRes()
  await analyzePhoto(buildAuthedReq({ body: PHOTO_BODY }), res)
  assert.equal(res.statusCode, 503)
  assert.equal(res.body.error, 'invalid_api_key')
  assert.ok(!JSON.stringify(res.body).includes('bad key'))
})

test('analyze-photo: sin sesión sigue siendo 401 auth_required', async () => {
  reset()
  const req = buildAuthedReq({ body: { images: [{ base64: 'aGVsbG8=', mediaType: 'image/jpeg' }] } })
  delete req.headers.authorization
  const res = mockRes()
  await analyzePhoto(req, res)
  assert.equal(res.statusCode, 401)
  assert.equal(res.body.error, 'auth_required')
})

// ─── push (action=test) ─────────────────────────────────────────────────────

test('push test: una falla del push service no devuelve su body al cliente', async (t) => {
  reset({ tables: { push_subscriptions: SUBS } })
  stubWebPush(t, async (sub) => {
    if (sub.endpoint.includes('expirada')) {
      const err = new Error('Received unexpected response code')
      err.statusCode = 403
      err.body = 'UPSTREAM-SECRET-BODY: the VAPID credentials in the authorization header do not match'
      throw err
    }
    return { statusCode: 201 }
  })

  const res = mockRes()
  await pushHandler(buildAuthedReq({ body: { action: 'test' } }), res)

  assert.equal(res.statusCode, 200, JSON.stringify(res.body))
  assert.equal(res.body.sent, 1)
  assert.equal(res.body.failed, 1)
  const failed = res.body.results.find(r => !r.ok)
  assert.equal(failed.statusCode, 403, 'el statusCode sí se conserva para diagnóstico')
  assert.equal('body' in failed, false)
  assert.ok(!JSON.stringify(res.body).includes('UPSTREAM-SECRET-BODY'))
})

// ─── kairos/inbox ───────────────────────────────────────────────────────────

test('kairos/inbox: suscripción 410 se borra y las demás igual reciben el push', async (t) => {
  reset({
    tables: {
      kairos_links: [{ user_id: FAKE_USER_ID }],
      push_subscriptions: SUBS,
      native_push_tokens: [],
    },
  })
  const attempted = []
  stubWebPush(t, async (sub) => {
    attempted.push(sub.endpoint)
    if (sub.endpoint.includes('expirada')) {
      const err = new Error('gone')
      err.statusCode = 410
      throw err
    }
    return { statusCode: 201 }
  })

  const res = mockRes()
  await kairosInbox(buildAuthedReq({
    body: {
      focusCode: 'ABCD1234',
      event: { title: 'Clase de cálculo', date: '2026-07-14', time: '10:00' },
    },
  }), res)
  assert.equal(res.statusCode, 200, JSON.stringify(res.body))
  assert.equal(res.body.ok, true)

  // La notificación es best-effort y corre después de responder.
  await new Promise((r) => setTimeout(r, 100))

  assert.deepEqual(attempted, SUBS.map(s => s.endpoint), 'el loop no debe cortarse en la suscripción expirada')
  const cleanup = backend.calls.filter(c => c.method === 'DELETE' && c.url.includes('/rest/v1/push_subscriptions'))
  assert.equal(cleanup.length, 1, 'la suscripción 410 debe borrarse')
  assert.equal(new URL(cleanup[0].url).searchParams.get('endpoint'), `eq.${SUBS[0].endpoint}`)
})
