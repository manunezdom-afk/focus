// Regresión CRÍTICA (path DeepSeek = proveedor principal de Nova):
//
// focus-assistant.js llamaba a convertOpenAIToBackendResponse con
// `{ openaiPayload, dateContext, message, reqId, events }`, pero la función
// recibe `userMessage` y `history`. Con userMessage undefined, la guardia
// anti-contaminación descartaba TODOS los create_event/create_reminder/
// create_task y el reply igual decía "Listo, agendé…" — Nova confirmaba sin
// crear nada.
//
// Dos niveles:
//   1. Función: la forma de llamada vieja pierde las acciones; la correcta no.
//   2. Handler: el path DeepSeek real (fetch falso, sin red) devuelve la acción.
//
// Runner: node --test (mismo que el resto de tests/).

import assert from 'node:assert/strict'
import test from 'node:test'

import { convertOpenAIToBackendResponse } from '../api/_lib/openaiNova.js'
import { normalizeDeepSeekPayload } from '../api/_lib/deepseekNova.js'
import { installFakeBackend, json, mockRes, buildAuthedReq } from './helpers/fake-backend.js'

const USER_MESSAGE = 'mañana dentista a las 5'

// Lo que DeepSeek devuelve en JSON mode para ese mensaje.
const DEEPSEEK_MODEL_JSON = {
  actions: [{
    type: 'create_event',
    title: 'Dentista',
    subtitle: null,
    dateText: 'mañana',
    dateISO: '2026-07-14',
    time: '17:00',
    durationMinutes: 0,
    category: 'salud',
    reminderOffsetMinutes: null,
    linkedToPreviousEvent: false,
    confidence: 'high',
    sourceText: 'mañana dentista a las 5',
    targetEventId: null,
    memoryKey: null,
    memoryValue: null,
    memoryCategory: null,
  }],
  needsClarification: false,
  clarificationQuestion: null,
  userConfirmationText: 'Listo, agendé Dentista mañana a las 5 PM.',
}

// ─── Nivel función ──────────────────────────────────────────────────────────

test('bug: la forma de llamada vieja (message/dateContext) descarta el create_event', () => {
  const out = convertOpenAIToBackendResponse({
    openaiPayload: normalizeDeepSeekPayload(DEEPSEEK_MODEL_JSON),
    dateContext: { todayISO: '2026-07-13' },
    message: USER_MESSAGE, // ← nombre de parámetro equivocado
    reqId: 'r-old',
    events: [],
  })
  // Así se manifestaba el bug: 0 acciones pero el reply afirma que agendó.
  assert.equal(out.actions.length, 0)
  assert.match(out._dropped.join(' | '), /contaminación/)
  assert.match(out.reply, /agendé/)
})

test('fix: con userMessage + history el create_event de DeepSeek se conserva', () => {
  const out = convertOpenAIToBackendResponse({
    openaiPayload: normalizeDeepSeekPayload(DEEPSEEK_MODEL_JSON),
    userMessage: USER_MESSAGE,
    history: [],
    reqId: 'r-new',
    events: [],
  })
  assert.equal(out.actions.length, 1, JSON.stringify(out._dropped))
  assert.equal(out.actions[0].type, 'add_event')
  assert.equal(out.actions[0].event.title, 'Dentista')
  assert.equal(out.actions[0].event.time, '5:00 PM')
  assert.equal(out.actions[0].event.date, '2026-07-14')
  assert.equal(out.mode, 'chat_with_action')
})

test('fix: el título puede venir de un turno previo del usuario (history)', () => {
  // Flujo de clarificación: "agenda dentista mañana" → "¿A qué hora?" → "a las 5".
  const out = convertOpenAIToBackendResponse({
    openaiPayload: normalizeDeepSeekPayload({
      ...DEEPSEEK_MODEL_JSON,
      actions: [{ ...DEEPSEEK_MODEL_JSON.actions[0], sourceText: 'agenda dentista mañana' }],
    }),
    userMessage: 'a las 5',
    history: [
      { role: 'user', content: 'agenda dentista mañana' },
      { role: 'assistant', content: '¿A qué hora?' },
    ],
    reqId: 'r-hist',
    events: [],
  })
  assert.equal(out.actions.length, 1, JSON.stringify(out._dropped))
  assert.equal(out.actions[0].event.title, 'Dentista')
})

// ─── Nivel handler (path DeepSeek completo, sin red) ────────────────────────

const deepseekRequests = []
const backend = installFakeBackend({
  routes: [{
    match: /^https:\/\/api\.deepseek\.com\//,
    handle: (call) => {
      deepseekRequests.push(call)
      return json({
        model: 'deepseek-v4-flash',
        choices: [{ message: { content: JSON.stringify(DEEPSEEK_MODEL_JSON) } }],
        usage: { prompt_tokens: 100, completion_tokens: 50 },
      })
    },
  }],
})

process.env.NOVA_PROVIDER = 'deepseek'
process.env.DEEPSEEK_API_KEY = 'deepseek-test-key'
delete process.env.AI_DAILY_BUDGET_USD
delete process.env.AI_MONTHLY_BUDGET_USD
delete process.env.AI_ENABLE_PROVIDER_FALLBACK
delete process.env.DEEPSEEK_NOVA_MODEL

// Import dinámico DESPUÉS de instalar el fetch falso (supabase-js lo captura).
const { default: focusAssistant } = await import('../api/focus-assistant.js')

test('handler: el path DeepSeek devuelve el add_event (no solo el reply)', async () => {
  deepseekRequests.length = 0
  const res = mockRes()
  await focusAssistant(buildAuthedReq({
    body: {
      message: USER_MESSAGE,
      events: [],
      tasks: [],
      history: [],
      clientNow: Date.UTC(2026, 6, 13, 15, 0, 0),
      clientTimezone: 'America/Santiago',
    },
  }), res)

  assert.equal(res.statusCode, 200, JSON.stringify(res.body))
  assert.equal(deepseekRequests.length, 1, 'debe llamar a DeepSeek una sola vez')
  assert.equal(res.body.actions.length, 1, 'la acción NO debe descartarse como contaminación')
  assert.equal(res.body.actions[0].type, 'add_event')
  assert.equal(res.body.actions[0].event.title, 'Dentista')
  assert.equal(res.body.actions[0].event.time, '5:00 PM')
  assert.equal(res.body.mode, 'chat_with_action')
  assert.match(res.body.reply, /agendé Dentista/)
  assert.equal('_dropped' in res.body, false, '_dropped es telemetría interna')
})

test('handler: flujo de clarificación — el historial llega al conversor', async () => {
  deepseekRequests.length = 0
  const res = mockRes()
  await focusAssistant(buildAuthedReq({
    body: {
      message: 'a las 5',
      events: [],
      tasks: [],
      history: [
        { role: 'user', content: 'agenda dentista mañana' },
        { role: 'assistant', content: '¿A qué hora?' },
      ],
      clientNow: Date.UTC(2026, 6, 13, 15, 0, 0),
      clientTimezone: 'America/Santiago',
    },
  }), res)

  assert.equal(res.statusCode, 200, JSON.stringify(res.body))
  // El sourceText del modelo ("mañana dentista a las 5") no está en el mensaje
  // actual ("a las 5"): solo pasa si el título se valida contra el historial.
  assert.equal(res.body.actions.length, 1)
  assert.equal(res.body.actions[0].event.title, 'Dentista')
  // Y el historial también viaja al modelo.
  const sentMessages = deepseekRequests[0].body.messages
  assert.ok(sentMessages.some(m => m.role === 'user' && m.content === 'agenda dentista mañana'))
  assert.equal(sentMessages.at(-1).content, 'a las 5')
})

test('handler: message no-string → 400 no_message (antes 500 por .trim())', async () => {
  for (const bad of [123, { a: 1 }, ['hola'], true, null, '   ']) {
    const res = mockRes()
    await focusAssistant(buildAuthedReq({ body: { message: bad } }), res)
    assert.equal(res.statusCode, 400, `message=${JSON.stringify(bad)}`)
    assert.equal(res.body.error, 'no_message')
  }
})

test('handler: contexto con formas inválidas o gigantes no rompe ni infla el prompt', async () => {
  deepseekRequests.length = 0
  const huge = 'x'.repeat(50_000)
  const res = mockRes()
  await focusAssistant(buildAuthedReq({
    body: {
      message: USER_MESSAGE,
      contacts: 'no-soy-un-array',
      profile: 'tampoco',
      behavior: { avoid_kinds: 'string', top_categories: { a: 1 }, real_peak_window: 5 },
      location: { lat: 'abc', lon: {}, city: huge },
      events: [{ id: 'e1', title: huge, subtitle: huge, time: huge }],
      tasks: [{ id: 't1', label: huge }],
      memories: [{ content: huge, category: 'fact' }],
      userMemories: [huge],
      history: [{ role: 'user', content: huge }],
      discussedEventIds: [huge],
      clientNow: 1e20, // fuera de rango de Date → hora del servidor
      clientTimezone: huge,
    },
  }), res)

  assert.equal(res.statusCode, 200, JSON.stringify(res.body))
  const sent = deepseekRequests[0].body.messages
  const systemPrompt = sent[0].content
  // Sin recortes el prompt llevaría ≥ 150k caracteres solo de relleno.
  assert.ok(!systemPrompt.includes('x'.repeat(301)), 'ningún campo de contexto supera su tope')
  const historyTurn = sent.find(m => m.role === 'user' && m.content.startsWith('xxx'))
  if (historyTurn) assert.ok(historyTurn.content.length <= 4000)
})

test('handler: las requests a Supabase del test no salieron a la red real', () => {
  assert.ok(backend.calls.length > 0)
  assert.ok(backend.calls.every(c => c.url.startsWith('http://supabase.test') || c.url.startsWith('https://api.deepseek.com/')))
})
