import test from 'node:test'
import assert from 'node:assert/strict'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { explicitClockEvidence, personalCaptureEvidence } from '../api/_lib/novaCaptureEvidence.js'
import { validateNovaPlan } from '../api/_lib/novaContract.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { assistantTaskContext } from '../src/utils/assistantTaskContext.js'

const context = buildDateContext(Date.parse('2026-09-10T18:00:00Z'), 'America/Santiago')
const original = 'Te tengo que ir a jugar al fútbol a las nueve P.M.'
const question = '¿Te refieres a que tienes que ir a jugar fútbol hoy a las 21:00?'
const action = (message, extra = {}) => wireAction({ type: 'create_event', title: 'Fútbol', dateISO: context.todayISO,
  time: '21:00', sourceText: message, ...extra })
const validate = (payload, userMessage = original, extra = {}) => validateNovaPlan({ payload, userMessage,
  dateContext: context, requestId: 'synthetic-capture', ...extra })

test('explicit spoken, punctuated and 24h clocks are equivalent without erasing uncertainty', () => {
  for (const time of ['nueve P.M.', '9 pm', '21:00']) {
    const message = `Te tengo que ir a jugar al fútbol a las ${time}`
    assert.equal(explicitClockEvidence(message), '21:00')
    const out = validate(wirePlan([action(message)]), message)
    assert.equal(out.validation.ok, true)
    assert.equal(out.mode, 'chat_with_action')
    assert.equal(out.shouldAskUser, false)
    assert.equal(out.actions[0].event.time, '9:00 PM')
    assert.equal(out.actions[0].event.date, context.todayISO)
    assert.equal(out.actions[0].event.endTime, null)
    assert.equal(out.actions[0].event.reminderOffsets, undefined)
  }
  assert.equal(explicitClockEvidence('fútbol a las nueve'), null)
  // «A las 9 y media de la noche» también dice de cuál de las dos habla.
  for (const [message, clock] of [['a las 9 y media de la noche', '21:30'], ['a las nueve y media de la mañana', '09:30'], ['como a las 7 y cuarto de la tarde', '19:15'], ['a las 9 y media', null], ['de 9 a 10 y media de la noche', null], ['de 4 y media a 5 y media pm', null], ['las 20 y media', null]]) assert.equal(explicitClockEvidence(message), clock, message)
})

test('a redundant provider paraphrase is rejected, never replaced with fake success', () => {
  const out = validate(wirePlan([], { mode: 'clarification', needsClarification: true,
    clarificationQuestion: question, userConfirmationText: question }))
  assert.deepEqual(out.validation.issues, ['redundant_capture_clarification'])
  assert.deepEqual(out.actions, [])
  assert.equal(out.execution_pending, false)
  const message = 'Hoy tengo fútbol a las nueve P.M.'
  const executed = validate(wirePlan([action(message)]), message)
  assert.equal(executed.actions[0].event.time, '9:00 PM')
  assert.deepEqual(validate(wirePlan([action(original)], { mode: 'proposal' })).validation.issues, ['redundant_capture_clarification'])
})

test('a conversational day overrides today and completing the date needs no redundant review', () => {
  const history = [{ role: 'user', content: 'Para mañana' }, { role: 'assistant', content: '¿Qué tienes que hacer?' }]
  const out = validate(wirePlan([action(original, { dateISO: context.tomorrow })]), original, { history })
  assert.equal(out.validation.ok, true, JSON.stringify(out.validation))
  assert.equal(out.actions[0].event.date, context.tomorrow)
  const clarification = validate(wirePlan([], { mode: 'clarification', needsClarification: true,
    clarificationQuestion: question, userConfirmationText: question }), original, { history })
  assert.ok(clarification.validation.issues.includes('redundant_capture_clarification'))
})

test('tentative and negated statements never become confirmed commitments', () => {
  for (const message of ['Quizás vaya a jugar fútbol a las nueve', 'Quizás vaya a jugar fútbol a las nueve P.M.',
    'No tengo que ir a jugar fútbol a las 21:00', 'Tal vez tengo fútbol a las 21:00']) {
    assert.equal(personalCaptureEvidence(message, context), null)
    assert.equal(validate(wirePlan([action(message)]), message).actions.length, 0)
  }
})

test('una hora sin día que hoy ya pasó queda para mañana, y se dice', () => {
  const dateContext = buildDateContext(Date.parse('2026-09-11T01:00:00Z'), 'America/Santiago')
  for (const payload of [wirePlan([action(original)]), wirePlan([action(original, { dateISO: dateContext.tomorrow })])]) {
    const out = validate(payload, original, { dateContext })
    assert.deepEqual(out.actions.map(item => [item.event.date, item.event.time]), [[dateContext.tomorrow, '9:00 PM']])
    assert.equal(out.follow_up_question, 'Quedó para mañana porque las 21:00 de hoy ya pasaron.')
  }
  assert.equal(personalCaptureEvidence('Tengo fútbol el viernes a las 21:00', context), null)
  // Si hoy esa hora todavía no llega y la IA la pone mañana, queda hoy.
  const early = validate(wirePlan([action(original, { dateISO: context.tomorrow })]))
  assert.equal(early.validation.ok, true)
  assert.deepEqual(early.actions.map(item => [item.event.date, item.event.time]), [[context.todayISO, '9:00 PM']])
})

test('sí continues an unsaved paraphrase once; a receipt cannot authorize another creation', () => {
  const history = [{ role: 'user', content: original }, { role: 'assistant', content: question }]
  const out = validate(wirePlan([action('sí')]), 'sí', { history })
  assert.equal(out.validation.ok, true, JSON.stringify(out.validation))
  assert.equal(out.actions.length, 1)
  assert.equal(out.actions[0].actionId, 'synthetic-capture:0')
  const afterReceipt = [...history, { role: 'user', content: 'sí' }, { role: 'assistant', content: 'Agendado: fútbol hoy a las 21:00.' }]
  assert.equal(validate(wirePlan([action('sí')]), 'sí', { history: afterReceipt }).actions.length, 0)
})

const task = { id: 'real-task', label: 'Comprar regalo Agustina', date: '2026-09-12', time: null, done: false }
const editMessage = 'El en la tarea comprar regalo Agustina pónmela a las cinco'
const edit = (sourceText = editMessage, extra = {}) => wireAction({ type: 'edit_task', targetTaskId: task.id,
  title: '', dateISO: null, time: '17:00', sourceText, ...extra })
test('named task context survives the client cap without mutating the task list', () => {
  const tasks = [...Array.from({ length: 70 }, (_, i) => ({ id: `other-${i}`, label: `Pendiente ${i}` })), task]
  assert.equal(assistantTaskContext(tasks, editMessage)[0].id, task.id)
  assert.equal(assistantTaskContext(tasks, editMessage).length, 50)
  assert.equal(tasks.at(-1), task)
})
test('dictated task edit preserves identity and date; a receipt grounds the next correction', () => {
  const out = validate(wirePlan([edit()]), editMessage, { tasks: [task] })
  assert.equal(out.validation.ok, true, JSON.stringify(out.validation))
  assert.deepEqual(out.actions[0], { type: 'edit_task', id: task.id, updates: { time: '17:00' }, actionId: 'synthetic-capture:0' })
  const message = 'mejor a las seis'
  const history = [{ role: 'user', content: editMessage }, { role: 'assistant', content: 'Actualicé «Comprar regalo Agustina».' }]
  const correction = validate(wirePlan([edit(message, { time: '18:00' })]), message, { tasks: [task], history })
  assert.equal(correction.validation.ok, true, JSON.stringify(correction.validation))
  assert.equal(correction.actions[0].id, task.id)
})

test('missing/ambiguous task and missing date ask a specific question without creating another item', () => {
  for (const [tasks, issue] of [[[], 'unknown_task'], [[task, { ...task, id: 'other' }], 'competing_tasks'],
    [[{ ...task, date: null }], 'missing_task_date']]) {
    const out = validate(wirePlan([edit()]), editMessage, { tasks })
    assert.ok(out.validation.issues.includes(issue), JSON.stringify(out.validation))
    assert.equal(out.actions.length + out.proposed_actions.length, 0)
    assert.match(out.reply, /\?$/)
  }
  assert.equal(validate(wirePlan([action(editMessage)]), editMessage, { tasks: [task] }).validation.ok, false)
})

test('explicit 10 AM overrides a contextual 22:00 interpretation; reminder instructions are never titles', () => {
  const message = 'mañana tengo que ir a un bar con la agustina a las 10 de la mañana acuérdame'
  const wrong = validate(wirePlan([action(message, { title: 'Ir a un bar con Agustina', dateISO: context.tomorrow, time: '22:00' })]), message)
  assert.equal(wrong.actions[0].event.time, '10:00 AM')
  const other = validate(wirePlan([action(message, { title: 'Ir a un bar con Agustina', dateISO: context.tomorrow, time: '11:30' })]), message)
  assert.ok(other.validation.issues.includes('explicit_time_conflict'))
  const correct = validate(wirePlan([action(message, { title: 'Ir a un bar con Agustina', dateISO: context.tomorrow, time: '10:00' })]), message)
  assert.equal(correct.validation.ok, true)
  const leaked = validate(wirePlan([action(message, { title: 'Ir a un bar con Agustina acuérdame', dateISO: context.tomorrow, time: '10:00' })]), message)
  assert.ok(leaked.validation.issues.includes('instruction_leaked_into_content'))
})
