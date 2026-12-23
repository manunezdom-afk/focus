import test from 'node:test'
import assert from 'node:assert/strict'
import { sanitizePast, pastContext, pastNote, pastRoom, ago, PAST_LIMITS } from '../api/_lib/novaPast.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { selectNovaRoutes } from '../api/_lib/novaRouter.js'
import { executeNovaRequest, prepareNovaRoute } from '../api/_lib/novaRuntime.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { NOW, ask, events, tasks } from './helpers/novaPerfect.js'
import { wirePlan } from './helpers/novaFixtures.js'

// Todo inventado. Hoy es el día de `NOW`.
const dates = buildDateContext(NOW, 'America/Santiago')
const back = days => new Date(Date.parse(`${dates.todayISO}T12:00:00Z`) - days * 86_400_000).toISOString().slice(0, 10)
const dentist = { title: 'Control dental', total: 3, times: [`${back(22)} 10:30`, `${back(200)} 09:00`, back(700)] }
const past = (groups = [dentist], extra) => ({ past: { since: back(1460), apps: ['focus', 'google'], unavailable: [], match: 'name', groups, ...extra } })
const prepared = (message, extra = {}) => {
  const { body } = sanitizeNovaRequest({ message, events, tasks, clientNow: NOW, clientTimezone: 'America/Santiago', ...extra })
  return prepareNovaRoute(body, dates, selectNovaRoutes(body)[0])
}

test('sin búsqueda hacia atrás, el prompt es el de siempre', () => {
  const base = prepared('¿cuándo fue mi último control dental?')
  for (const value of [undefined, null, 'x', [], {}, { groups: [dentist] }, { since: '2026-13-01', groups: [] }]) {
    const same = prepared('¿cuándo fue mi último control dental?', { past: value })
    assert.equal(same.systemPrompt, base.systemPrompt); assert.equal(same.reminder, base.reminder); assert.equal(same.maxInputTokens, base.maxInputTokens)
  }
})

test('lo que ya pasó llega con su día, hace cuánto fue y cuántas veces', () => {
  const route = prepared('¿cuándo fue mi último control dental?', past())
  assert.match(route.systemPrompt, /"past":\[\{"title":"Control dental","total":3,"times":\["\d{4}-\d{2}-\d{2} 10:30 \S+ \(hace 3 semanas\)"/)
  assert.match(route.reminder, /mode=chat_only/); assert.match(route.reminder, /Focus y Google Calendar/)
  assert.doesNotMatch(route.reminder, /Conexiones/)
})

test('entra solo lo esperado, con topes y sin botar el mensaje', () => {
  const many = Array.from({ length: 80 }, (_, index) => ({ title: `Actividad ${index} https://ejemplo.test/x`, total: 40, times: Array.from({ length: 40 }, (_, day) => `${back(day + 1)} 25:99`) }))
  const { body } = sanitizeNovaRequest({ message: 'hola', ...past([{ title: '' }, null, { title: 'Sin fecha', times: ['ayer'] }, { title: 'Tu código es 482913', times: [back(1)] }, ...many], { apps: ['focus', 'x'], match: 'raro' }) })
  assert.ok(body.past.groups.length <= PAST_LIMITS.groups)
  assert.ok(body.past.groups.reduce((sum, group) => sum + group.times.length, 0) <= PAST_LIMITS.allTimes)
  assert.deepEqual(body.past.apps, ['focus']); assert.equal(body.past.match, 'other')
  for (const group of body.past.groups) { assert.match(group.title, /^Actividad \d+$/); assert.equal(group.times[0].time, null) }
  assert.ok(pastRoom(body.past) > 0); assert.equal(pastRoom(null), 0)
})

test('dice con franqueza lo que no encontró, dónde miró y qué no pudo leer', () => {
  const note = (groups, extra) => pastNote(sanitizePast(past(groups, extra).past))
  assert.match(note([]), /No hay nada desde el \d{4}-/)
  assert.match(note([], { from: back(40), to: back(10) }), /No hay nada entre el .* y el /)
  assert.match(note([dentist], { match: 'elsewhere', from: back(9), to: back(3) }), /De eso no hay nada entre .*más cercana/)
  assert.match(note([dentist], { match: 'other' }), /dicho de otra forma/)
  assert.match(note([dentist], { match: 'other', from: back(9), to: back(3) }), /todas sus actividades entre .*respondan a su pregunta/)
  assert.match(note([], { apps: ['focus'] }), /Ajustes → Conexiones/)
  assert.doesNotMatch(note([dentist], { apps: ['focus'] }), /Conexiones/)
  assert.match(note([], { apps: ['focus'], unavailable: ['google'] }), /no se pudo leer Google Calendar/)
  assert.doesNotMatch(note([], { apps: ['focus'], unavailable: ['google'] }), /Conexiones/)
})

test('cuenta hacia atrás en palabras', () => {
  assert.deepEqual([0, 1, 5, 21, 90, 365, 800].map(days => ago(back(days), dates.todayISO)), ['hoy', 'ayer', 'hace 5 días', 'hace 3 semanas', 'hace 3 meses', 'hace 12 meses', 'hace 2 años'])
  assert.equal(ago(back(-3), dates.todayISO), '')
  assert.equal(pastContext(null, dates), null)
})

test('contesta por el pasado sin tocar la agenda', async () => {
  const reply = 'La última que tienes es la del martes 1 de diciembre a las 10:30, hace 3 semanas.'
  const out = await ask('¿cuándo fue mi último control dental?', wirePlan([], { mode: 'chat_only', userConfirmationText: reply }), past())
  assert.equal(out.reply, reply); assert.deepEqual([out.actions, out.proposed_actions], [[], []])
})

test('con una propuesta en pantalla el mensaje va de ella', () => {
  const { body } = sanitizeNovaRequest({ message: 'mejor a las 5', events, tasks, clientNow: NOW, clientTimezone: 'America/Santiago', ...past() })
  body.pendingProposal = { id: 'p', originalRequest: 'dentista mañana', actions: [] }
  const route = prepareNovaRoute(body, dates, selectNovaRoutes(body)[0])
  assert.doesNotMatch(route.systemPrompt, /"past":/); assert.doesNotMatch(route.reminder, /past trae/)
})
