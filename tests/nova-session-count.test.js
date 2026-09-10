import test from 'node:test'
import assert from 'node:assert/strict'
import { validateNovaPlan } from '../api/_lib/novaContract.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
const message = 'Organiza mi próxima semana de lunes a viernes con cuatro bloques de estudio de 45 minutos, dos entrenamientos de una hora y tres bloques de trabajo profundo de 90 minutos. Solo después de las 18:00, no el miércoles, sin solapamientos y con 15 minutos de descanso entre bloques. Quiero revisar la propuesta antes de aplicarla.'
const blocks = [
  ['Estudio', '14', '18:00', 45], ['Entrenamiento', '14', '19:00', 60], ['Trabajo profundo', '14', '20:15', 90],
  ['Estudio', '15', '18:00', 45], ['Trabajo profundo', '15', '19:00', 90],
  ['Estudio', '17', '18:00', 45], ['Entrenamiento', '17', '19:00', 60],
  ['Estudio', '18', '18:00', 45], ['Trabajo profundo', '18', '19:00', 90],
].map(([title, day, time, durationMinutes]) => wireAction({ type: 'create_event', title, dateISO: `2026-09-${day}`, time, durationMinutes, sourceText: message }))
const check = actions => validateNovaPlan({ userMessage: message,
  dateContext: buildDateContext(Date.parse('2026-09-10T18:00:00Z'), 'America/Santiago'), payload: wirePlan(actions, { mode: 'proposal' }) })
test('two one-hour training blocks means one hour each, not one hour total', () => {
  const out = check(blocks)
  assert.equal(out.validation.ok, true, JSON.stringify(out.validation))
  assert.equal(out.actions.length, 0); assert.equal(out.proposed_actions.length, 9)
})
test('training counts and per-block duration are both enforced', () => {
  assert.ok(check(blocks.filter((_, i) => i !== 6)).validation.issues.includes('planned_session_count'))
  assert.ok(check(blocks.map((b, i) => i === 6 ? { ...b, durationMinutes: 30 } : b)).validation.issues.includes('planned_duration_constraint'))
})
