// Endurecimiento del input de /api/focus-assistant: forma y tamaño de todo lo
// que el cliente manda y termina en el prompt del modelo. (Los casos a nivel
// handler — message no-string → 400, contexto gigante — viven en
// deepseek-contract.test.js, que ya monta el backend falso.)
//
// Runner: node --test (mismo que el resto de tests/).

import assert from 'node:assert/strict'
import test from 'node:test'

import {
  __sanitizeAssistantContext as sanitizeAssistantContext,
  __capField as capField,
} from '../api/focus-assistant.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { buildSystemPrompt } from '../api/_lib/systemPrompt.js'
import { buildWeatherContext } from '../api/_lib/weather.js'

test('capField: recorta strings, respeta escalares, anula objetos', () => {
  assert.equal(capField('abcdef', 3), 'abc')
  assert.equal(capField('abc', 3), 'abc')
  assert.equal(capField(42, 3), 42)
  assert.equal(capField(false, 3), false)
  assert.equal(capField(null, 3), null)
  assert.equal(capField(undefined, 3), undefined)
  assert.equal(capField({ a: 1 }, 3), null)
  assert.equal(capField(['a'], 3), null)
})

test('contacts: no-array → []; máximo 50; campos acotados', () => {
  assert.deepEqual(sanitizeAssistantContext({ contacts: 'hola' }).contacts, [])
  assert.deepEqual(sanitizeAssistantContext({ contacts: { length: 3 } }).contacts, [])
  assert.deepEqual(sanitizeAssistantContext({}).contacts, [])

  const many = Array.from({ length: 500 }, (_, i) => ({ name: `Persona ${i}`, tel: '123', email: 'a@b.c' }))
  const out = sanitizeAssistantContext({ contacts: [null, 'x', 7, ...many] }).contacts
  assert.equal(out.length, 50)
  assert.deepEqual(out[0], { name: 'Persona 0', tel: '123', email: 'a@b.c' })

  const long = sanitizeAssistantContext({ contacts: [{ name: 'n'.repeat(5000), tel: { x: 1 } }] }).contacts[0]
  assert.equal(long.name.length, 200)
  assert.equal(long.tel, null)
})

test('uso normal intacto: contexto típico del cliente web pasa sin cambios', () => {
  const body = {
    location: { lat: -33.45, lon: -70.66, city: 'Santiago', country: 'Chile' },
    contacts: [{ name: 'Marcia', tel: '+56 9 1234 5678', email: 'marcia@example.com' }],
    profile: { chronotype: 'morning', role: 'student' },
    behavior: {
      period_days: 30, sample_size: 12, real_peak_window: { start: 9, end: 11 },
      busy_weekday: 'martes', approval_rate: 0.8, approved_count: 8, rejected_count: 2,
      avoid_kinds: ['focus_block'], top_categories: [{ category: 'estudio', count: 5 }],
      engagement_trend: 'estable',
    },
  }
  const out = sanitizeAssistantContext(body)
  assert.deepEqual(out.location, body.location)
  assert.deepEqual(out.contacts, body.contacts)
  assert.deepEqual(out.profile, body.profile)
  assert.deepEqual(out.behavior, body.behavior)
})

test('profile / behavior / location con formas inválidas se normalizan sin lanzar', () => {
  const out = sanitizeAssistantContext({
    profile: 'texto',
    behavior: { avoid_kinds: 'no-array', top_categories: 'tampoco', real_peak_window: 9, busy_weekday: 'x'.repeat(9999) },
    location: { lat: '12', lon: 9999, city: 'c'.repeat(9999), country: 5 },
  })
  assert.equal(out.profile, null)
  assert.deepEqual(out.behavior.avoid_kinds, [])
  assert.deepEqual(out.behavior.top_categories, [])
  assert.equal(out.behavior.real_peak_window, null)
  assert.equal(out.behavior.busy_weekday.length, 200)
  assert.equal(out.location.lat, null)
  assert.equal(out.location.lon, null)
  assert.equal(out.location.city.length, 100)
  assert.equal(out.location.country, null)

  assert.deepEqual(sanitizeAssistantContext(null), { location: null, contacts: [], profile: null, behavior: null })
  assert.equal(sanitizeAssistantContext({ behavior: [1, 2] }).behavior, null)
  assert.equal(sanitizeAssistantContext({ location: 'Santiago' }).location, null)
})

test('buildSystemPrompt tolera contacts/behavior crudos con forma inválida', () => {
  const dateContext = buildDateContext(Date.UTC(2026, 6, 13, 15, 0, 0), 'America/Santiago')
  const base = {
    dateContext, weatherContext: 'Clima no disponible en este momento.', profile: null,
    memories: [], events: [], tasks: [],
  }
  assert.doesNotThrow(() => buildSystemPrompt({ ...base, contacts: 'no-array', behavior: null }))
  assert.doesNotThrow(() => buildSystemPrompt({
    ...base, contacts: { length: 2 }, behavior: { avoid_kinds: 'x', top_categories: 'y' },
  }))
  const many = Array.from({ length: 80 }, (_, i) => ({ name: `Contacto-${i}-fin` }))
  const prompt = buildSystemPrompt({ ...base, contacts: many, behavior: null })
  assert.ok(prompt.includes('Contacto-49-fin'))
  assert.ok(!prompt.includes('Contacto-50-fin'), 'máximo 50 contactos en el prompt')
})

test('buildDateContext: clientNow inválido o fuera de rango no lanza (cae a hora del servidor)', () => {
  const serverToday = buildDateContext(undefined, 'UTC').todayISO
  for (const bad of [1e20, -1e20, 8.64e15, 8.64e15 + 1, Number.NaN, Infinity, -Infinity, '123', {}, null]) {
    let ctx
    assert.doesNotThrow(() => { ctx = buildDateContext(bad, 'UTC') }, `clientNow=${String(bad)}`)
    assert.equal(ctx.todayISO, serverToday, `clientNow=${String(bad)}`)
    assert.equal(Object.keys(ctx.weekDates).length, 7)
  }
  // Un clientNow válido se respeta.
  const ok = buildDateContext(Date.UTC(2026, 6, 13, 15, 0, 0), 'America/Santiago')
  assert.equal(ok.todayISO, '2026-07-13')
  assert.equal(ok.tomorrow, '2026-07-14')
})

test('buildDateContext: timezone absurda (larga o no-string) → UTC', () => {
  assert.equal(buildDateContext(Date.now(), 'x'.repeat(5000)).tz, 'UTC')
  assert.equal(buildDateContext(Date.now(), { a: 1 }).tz, 'UTC')
  assert.equal(buildDateContext(Date.now(), 'America/Santiago').tz, 'America/Santiago')
})

test('weather: el fetch lleva timeout y una falla degrada a "Clima no disponible"', async (t) => {
  const originalFetch = globalThis.fetch
  t.after(() => { globalThis.fetch = originalFetch })

  let seenSignal = null
  let seenUrl = null
  globalThis.fetch = async (url, opts = {}) => {
    seenUrl = String(url)
    seenSignal = opts.signal
    // Simula el aborto por timeout sin esperar los 3 s reales.
    const err = new Error('The operation was aborted due to timeout')
    err.name = 'TimeoutError'
    throw err
  }

  const out = await buildWeatherContext({ lat: -33.45, lon: -70.66, city: 'Santiago', country: 'Chile' })
  assert.ok(seenSignal instanceof AbortSignal, 'fetchWeather debe pasar un AbortSignal (timeout)')
  assert.match(seenUrl, /latitude=-33\.45&longitude=-70\.66/)
  assert.equal(out, 'Ubicación: Santiago, Chile. Clima no disponible en este momento.')
})
