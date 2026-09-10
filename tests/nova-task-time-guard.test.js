import test from 'node:test'
import assert from 'node:assert/strict'
import { validateNovaPlan } from '../api/_lib/novaContract.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const task = { id: 'qa-task', label: 'Comprar regalo Agustina', date: '2026-09-12' }
const message = 'Pon la tarea Comprar regalo Agustina a las 17:00'
const validate = (tasks, userMessage = message, type = 'edit_task') => validateNovaPlan({
  userMessage, tasks, dateContext: buildDateContext(Date.parse('2026-09-10T18:00:00Z'), 'America/Santiago'),
  payload: wirePlan([wireAction({ type, title: task.label, targetTaskId: task.id, sourceText: userMessage, time: '17:00' })]),
})
test('a model time edit with plain pon preserves the known task date', () => {
  const out = validate([task])
  assert.equal(out.validation.ok, true, JSON.stringify(out.validation))
  assert.equal(out.actions[0].id, task.id)
  assert.deepEqual(out.actions[0].updates, { time: '17:00' })
})
test('a task without a date asks only the missing day', () => {
  const out = validate([{ ...task, date: '' }])
  assert.deepEqual(out.validation.issues, ['missing_task_date'])
  assert.equal(out.actions.length, 0)
  assert.match(out.reply, /día/)
})
test('plain pon cannot bypass target ambiguity, negation, doubt, or deletion authority', () => {
  for (const out of [
    validate([]), validate([task, { ...task, id: 'other' }]),
    validate([task], 'No pongas la tarea Comprar regalo Agustina a las 17:00'),
    validate([task], 'Quizás pon la tarea Comprar regalo Agustina a las 17:00'),
    validate([task], message, 'delete_task'),
  ]) assert.equal(out.actions.length + out.proposed_actions.length, 0)
})
test('an event-only prohibition allows the separately requested task time edit', () => {
  const out = validate([task], 'No cambies los eventos. Solo cambia la tarea Comprar regalo Agustina a las 17:00.')
  assert.equal(out.validation.ok, true, JSON.stringify(out.validation))
  assert.deepEqual(out.actions[0].updates, { time: '17:00' })
})
test('global, task, mixed and plain-pon negations remain protected', () => {
  for (const message of [
    'No cambies nada. Solo cambia la tarea Comprar regalo Agustina a las 17:00.',
    'No cambies la tarea Comprar regalo Agustina a las 17:00.',
    'No cambies los eventos ni la tarea Comprar regalo Agustina a las 17:00.',
    'No pon la tarea Comprar regalo Agustina a las 17:00.',
    'No cambies los eventos. La tarea Comprar regalo Agustina tiene hora 17:00.',
  ]) {
    const out = validate([task], message)
    assert.equal(out.actions.length + out.proposed_actions.length, 0, message)
    assert.ok(out.validation.issues.includes('negated_mutation'), JSON.stringify(out.validation))
  }
})
