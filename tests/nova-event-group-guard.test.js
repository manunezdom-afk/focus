import test from 'node:test'
import assert from 'node:assert/strict'
import { validateNovaPlan } from '../api/_lib/novaContract.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
const events = [
  { id: 'one', title: 'Reunión QA', date: '2026-09-11', time: '09:00' },
  { id: 'two', title: 'Almuerzo QA', date: '2026-09-11', time: '13:00' },
  { id: 'other-day', title: 'Otro QA', date: '2026-09-12', time: '13:00' },
]
const check = (ids, userMessage = 'Borra todos los eventos de mañana') => validateNovaPlan({
  userMessage, events, dateContext: buildDateContext(Date.parse('2026-09-10T18:00:00Z'), 'America/Santiago'),
  payload: wirePlan(ids.map(targetEventId => wireAction({ type: 'delete_event', title: '', targetEventId, sourceText: userMessage })), { mode: 'proposal' }),
})
test('a complete explicitly dated event group remains an unsaved deletion proposal', () => {
  const out = check(['one', 'two'])
  assert.equal(out.validation.ok, true, JSON.stringify(out.validation))
  assert.equal(out.mode, 'proposal'); assert.equal(out.actions.length, 0)
  assert.deepEqual(out.proposed_actions.map(a => a.id).sort(), ['one', 'two'])
})
test('group validation blocks omitted, invented and other-day IDs, exclusions and negations', () => {
  for (const out of [
    check(['one']), check(['one', 'two', 'other-day']), check(['one', 'fake']),
    check(['one', 'two'], 'No borres todos los eventos de mañana'),
    check(['one', 'two'], 'Borra todos los eventos de mañana excepto el almuerzo'),
  ]) assert.equal(out.actions.length + out.proposed_actions.length, 0, JSON.stringify(out))
})
test('without a single day, the list the assistant chose is shown and still needs confirmation', () => {
  const out = check(['one', 'two', 'other-day'], 'Borra todos los eventos')
  assert.equal(out.mode, 'proposal'); assert.equal(out.actions.length, 0)
  assert.deepEqual(out.proposed_actions.map(a => a.id), ['one', 'two', 'other-day'])
})
