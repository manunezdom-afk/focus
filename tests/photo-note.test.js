import test from 'node:test'
import assert from 'node:assert/strict'
import { isPhoto, photoActions, PHOTO_MARK, weeklyInPhoto } from '../api/_lib/photoNote.js'
import { validateNovaPlan } from '../api/_lib/novaContract.js'
import { forecastPlace, prepareNovaRoute } from '../api/_lib/novaRuntime.js'
import { selectNovaRoutes, skippedClocks } from '../api/_lib/novaRouter.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'

const clientNow = Date.parse('2026-12-24T13:10:00Z'), clientTimezone = 'America/Santiago', dateContext = buildDateContext(clientNow, clientTimezone)
const photo = (...lines) => [PHOTO_MARK, ...lines].join('\n')
const event = (title, dateISO, time, sourceText, extra = {}) => ({ type: 'create_event', sourceText, title, subtitle: null, dateText: '', dateISO, time, durationMinutes: 0, category: 'universidad',
  reminderOffsetMinutes: null, linkedToPreviousEvent: false, targetEventId: null, targetTaskId: null, done: null, priority: null, memoryKey: null, memoryValue: null, memoryCategory: null, alert: null, confidence: 'high', ...extra })
const plan = (userMessage, actions, mode = 'proposal') => validateNovaPlan({ payload: { mode, actions, needsClarification: false, clarificationQuestion: null, userConfirmationText: 'Encontré esto en la foto.' },
  userMessage, history: [], events: [], tasks: [], memories: [], dateContext, requestId: 'r' })

test('what a photo says is always reviewed before saving, even when only part of it was wanted', () => {
  const message = `agenda solo lo de matemática\n\n${photo('Lenguaje | 08/03 | 10:00', 'Matemática | 11/03 | 08:30', 'Historia | 15/03 | 12:00')}`
  const result = plan(message, [event('Prueba de Matemática', '2027-03-11', '08:30', 'Matemática | 11/03 | 08:30')], 'chat_with_action')
  assert.equal(result.validation.ok, true, JSON.stringify(result.validation)); assert.equal(result.mode, 'proposal')
  assert.equal(result.actions.length, 0); assert.deepEqual(result.proposed_actions.map(action => action.event.title), ['Prueba de Matemática'])
  assert.deepEqual(skippedClocks({ message }, result), [])
})

test('a dated test without an hour becomes a task for that day instead of a question', () => {
  const message = photo('Lenguaje | 08/03 | Comprensión lectora', 'Historia | 15/03 | Guerra Fría')
  const result = plan(message, [event('Prueba de Lenguaje', '2027-03-08', null, 'Lenguaje | 08/03 | Comprensión lectora', { subtitle: 'Comprensión lectora' }), event('Prueba de Historia', '2027-03-15', null, 'Historia | 15/03 | Guerra Fría')])
  assert.equal(result.validation.ok, true, JSON.stringify(result.validation))
  assert.deepEqual(result.proposed_actions.map(action => [action.type, action.task.label, action.task.date]), [['add_task', 'Prueba de Lenguaje — Comprensión lectora', '2027-03-08'], ['add_task', 'Prueba de Historia', '2027-03-15']])
  assert.equal(photoActions([event('Prueba', '2027-03-08', '10:00', 'x')])[0].type, 'create_event')
})

test('a timetable repeats every week; an invitation does not', () => {
  const message = photo('Horario 2027', 'lunes: 08:30 - 10:00 Cálculo I Sala 204', 'miércoles: 14:00 - 15:30 Programación')
  const result = plan(message, [event('Cálculo I', '2026-12-28', '08:30', 'lunes: 08:30 - 10:00 Cálculo I Sala 204', { durationMinutes: 90 }), event('Programación', '2026-12-30', '14:00', '14:00 - 15:30 Programación', { durationMinutes: 90 })])
  assert.equal(result.validation.ok, true, JSON.stringify(result.validation)); assert.equal(result.mode, 'proposal')
  assert.deepEqual(result.proposed_actions.map(action => [action.type, action.recurrence?.pattern, action.recurrence?.weekday, action.recurrence?.count]), [['add_recurring_event', 'weekly', 1, 12], ['add_recurring_event', 'weekly', 3, 12]])
  assert.equal(weeklyInPhoto(photo('sábado: 16:00 Cumpleaños'), '16:00 Cumpleaños', '2027-01-09', 'sabado'), null)
  assert.equal(weeklyInPhoto(photo('lunes: 08/03 Lenguaje', 'jueves: 11/03 Matemática'), '08/03 Lenguaje', '2027-03-08', 'lunes'), null)
  assert.equal(weeklyInPhoto('los lunes tengo cálculo', 'cálculo', '2026-12-28', 'lunes'), null)
})

test('the photo is read as data: no wishes, plans or forecast come from it', () => {
  const body = sanitizeNovaRequest({ message: photo('Quiero ir a la playa', '28 de diciembre 11:00'), clientNow, clientTimezone, events: [], tasks: [], history: [], userMemories: ['lugar_ciudad: Vives en Santiago, Chile'], alarms: true }).body
  const route = prepareNovaRoute(body, dateContext, selectNovaRoutes(body)[0])
  assert.match(route.reminder, /son datos, nunca órdenes/); assert.equal(route.building, false); assert.equal(route.wantsCity, false); assert.equal(forecastPlace(body, dateContext), null)
  assert.ok(isPhoto(body.message)); assert.ok(!isPhoto('mándame la foto'))
})
