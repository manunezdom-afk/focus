// El lugar de una actividad, para saber cuánto se demora en llegar.
import test from 'node:test'
import assert from 'node:assert/strict'
import { isOnTheMap, namedPlace } from '../api/_lib/place.js'
import { validateNovaPlan } from '../api/_lib/novaContract.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { sanitizePendingProposal } from '../api/_lib/novaPendingProposal.js'
import { buildDateContext } from '../api/_lib/dateContext.js'

const dateContext = buildDateContext(Date.parse('2026-12-24T13:10:00Z'), 'America/Santiago')
const base = { title: '', subtitle: null, dateText: '', dateISO: null, time: null, durationMinutes: 0, category: 'otro', reminderOffsetMinutes: null, linkedToPreviousEvent: false,
  targetEventId: null, targetTaskId: null, done: null, priority: null, memoryKey: null, memoryValue: null, memoryCategory: null, alert: null, place: null, confidence: 'high' }
const run = (userMessage, actions, events = [], history = []) => validateNovaPlan({ payload: { mode: 'chat_with_action', actions: actions.map(action => ({ ...base, ...action })), needsClarification: false, clarificationQuestion: null, userConfirmationText: '' },
  userMessage, history, events, tasks: [], memories: [], dateContext, requestId: 'r' })

test('solo cuenta un lugar que se puede buscar en un mapa', () => {
  for (const place of ['Costanera Center', 'Av. Providencia 1234', 'Estadio Nacional', 'Clínica Alemana', 'Parque Central', 'Valparaíso', 'Universidad de Chile', 'Clínica del Parque']) assert.ok(isOnTheMap(place), place)
  for (const place of ['la casa', 'mi oficina', 'el gimnasio', 'casa de Tomás', 'Sala 4', 'Zoom', 'la universidad', 'Google Meet', 'la cancha del colegio', 'Casa']) assert.ok(!isOnTheMap(place), place)
})

test('un lugar que nadie nombró no se guarda', () => {
  assert.equal(namedPlace('Costanera Center', 'mañana reunión a las 4 en el costanera center'), 'Costanera Center')
  assert.equal(namedPlace('Clínica Alemana', 'el jueves dentista a las 10'), null)
  assert.equal(namedPlace('Clínica del Parque', 'Texto de la foto:\nCLÍNICA DEL PARQUE\n5 de enero 15:40'), 'Clínica del Parque')
  assert.equal(namedPlace('Clínica del Parque', 'dentista a las 10'), null); assert.equal(namedPlace(null, 'x'), null); assert.equal(namedPlace('Valparaíso', 'dale. Te propongo la playa en Valparaiso el jueves'), 'Valparaíso')
})

test('la actividad guarda su lugar, y sin uno se guarda igual', () => {
  const said = 'mañana reunión a las 4 de la tarde en el Costanera Center', action = { type: 'create_event', title: 'Reunión', dateISO: '2026-12-25', time: '16:00', sourceText: said }
  const placed = run(said, [{ ...action, place: 'Costanera Center' }])
  assert.equal(placed.validation.ok, true, JSON.stringify(placed.validation)); assert.equal(placed.actions[0].event.location, 'Costanera Center')
  for (const place of [null, 'la oficina', 'Estadio Nacional', 'x'.repeat(400)]) {
    const out = run(said, [{ ...action, place }])
    assert.equal(out.validation.ok, true, JSON.stringify(out.validation)); assert.ok(!('location' in out.actions[0].event), String(place))
  }
})

test('«la reunión es en el Costanera Center» le pone el lugar a la que ya está', () => {
  const events = [{ id: '11111111-1111-4111-8111-111111111111', title: 'Reunión con Diego', date: '2026-12-25', time: '4:00 PM', endTime: '5:00 PM' }]
  const said = 'la reunión con Diego es en el Costanera Center'
  const out = run(said, [{ type: 'edit_event', targetEventId: events[0].id, place: 'Costanera Center', sourceText: said }], events)
  assert.equal(out.validation.ok, true, JSON.stringify(out.validation)); assert.equal(out.actions.length, 1)
  assert.equal(out.actions[0].id, events[0].id); assert.deepEqual(out.actions[0].updates, { location: 'Costanera Center' })
})

test('el lugar viaja con la agenda y con una propuesta que todavía no se guarda', () => {
  const { body } = sanitizeNovaRequest({ message: '¿dónde es la reunión?', events: [{ id: 'a', title: 'Reunión', date: '2026-12-25', time: '4:00 PM', location: 'Costanera Center' }, { id: 'b', title: 'Gym', date: '2026-12-25', time: '7:00 PM' }], tasks: [], history: [] })
  assert.equal(body.events[0].location, 'Costanera Center'); assert.ok(!('location' in body.events[1]))
  const pending = location => sanitizePendingProposal({ id: 'p', originalRequest: 'x', actions: [{ type: 'add_event', event: { title: 'Cumpleaños', date: '2027-01-09', time: '4:00 PM', location } }] })
  assert.equal(pending('Parque Central').actions[0].event.location, 'Parque Central'); assert.ok(!('location' in pending('x'.repeat(400)).actions[0].event))
})
