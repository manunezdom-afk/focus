// Lo que la IA entiende llega a la persona. El servidor puede dudar, volver a
// preguntarle a la IA o pedir confirmación, pero ya no bota una respuesta porque
// faltó una palabra. Se conservan los límites de seguridad: borrar, IDs y fechas.
import test from 'node:test'
import assert from 'node:assert/strict'
import { executeNovaRequest } from '../api/_lib/novaRuntime.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { relativeSchedules } from '../api/_lib/novaContract.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { clientEventTitle, clientSafeAnswer, clientText } from '../api/_lib/novaClientSafe.js'
import { wirePlan, wireAction } from './helpers/novaFixtures.js'

const NOW = Date.parse('2026-12-22T13:09:10Z') // martes, 10:09 en Santiago
const TODAY = '2026-12-22'
const events = [{ id: 'e-focus', title: 'Trabajar para Focus', date: TODAY, time: '8:23 AM' }, { id: 'e-dentista', title: 'Dentista', date: TODAY, time: '6:00 PM' },
  { id: 'e-gym', title: 'Gimnasio', date: '2026-12-23', time: '7:00 PM' }]
const tasks = [{ id: 't-banco', label: 'Llamar al banco', done: false }]
const admin = { rpc: async name => ({ data: { focus_ai_admit: { status: 'admitted', lease_id: 'l', budget_level: 'normal' }, focus_ai_begin_attempt: { status: 'started', budget_level: 'normal' },
  focus_ai_settle_attempt: { status: 'settled' }, focus_ai_consume: { status: 'ok' }, focus_ai_finish: { status: 'completed' } }[name] }) }
/** Cada plan es lo que contesta la IA en un intento; el último se repite. */
async function ask(message, plans, extra = {}) {
  const saved = process.env.OPENAI_API_KEY; process.env.OPENAI_API_KEY = 'offline-test'
  let calls = 0
  try {
    const { body } = sanitizeNovaRequest({ message, events, tasks, clientNow: NOW, clientTimezone: 'America/Santiago', ...extra })
    const out = await executeNovaRequest({ admin, userId: 'synthetic-user', requestId: 'req-1', body, plan: 'free', track: async () => ({ ok: true }),
      callProviders: { openai: async () => ({ status: 'completed', output_text: JSON.stringify(plans[Math.min(calls++, plans.length - 1)]),
        usage: { input_tokens: 900, output_tokens: 90, input_tokens_details: { cached_tokens: 0, cache_write_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } } }) } })
    return { ...out.body, calls }
  } finally { saved === undefined ? delete process.env.OPENAI_API_KEY : process.env.OPENAI_API_KEY = saved }
}
const create = (title, sourceText, time, dateISO = TODAY, more = {}) => wireAction({ type: 'create_event', title, sourceText, time, dateISO, ...more })
const useless = /No alcancé|Inténtalo de nuevo|no se guardó|No pude preparar/i

const real = 'No te dije que tengo un partido de fútbol a las dos de la tarde y a las 12 o sea como en dos horas más tengo que seguir trabajando Focus'
const football = create('Partido de fútbol', 'tengo un partido de fútbol a las dos de la tarde', '14:00')
const work = 'a las 12 o sea como en dos horas más tengo que seguir trabajando Focus'

test('the 22-12 message: moving the block that already started is thought over, then created', async () => {
  const moved = wirePlan([football, wireAction({ type: 'edit_event', targetEventId: 'e-focus', sourceText: work, dateISO: null, time: '12:09' })])
  const out = await ask(real, [moved, wirePlan([football, create('Seguir trabajando en Focus', work, '12:00')])])
  assert.equal(out.calls, 2)
  assert.deepEqual(out.actions.map(action => [action.event.title, action.event.time]), [['Partido de fútbol', '2:00 PM'], ['Seguir trabajando en Focus', '12:00 PM']])
})
test('if the model insists, the person sees every change to accept instead of an error', async () => {
  const out = await ask(real, [wirePlan([football, wireAction({ type: 'edit_event', targetEventId: 'e-focus', sourceText: work, dateISO: null, time: '12:00' })])])
  assert.equal(out.mode, 'proposal')
  assert.equal(out.actions.length, 0)
  assert.deepEqual(out.proposed_actions.map(action => action.type), ['add_event', 'edit_event'])
  assert.equal(out.validation.ok, true)
  assert.doesNotMatch(out.reply, useless)
})
test('a clock hour outranks the approximate wait said next to it', () => {
  const context = buildDateContext(NOW, 'America/Santiago'), at = text => relativeSchedules(text, context).map(item => item.time)
  assert.deepEqual(at(real), ['12:00'])
  assert.deepEqual(at('tengo que salir a las 12, o sea, en dos horas más'), ['12:00'])
  assert.deepEqual(at('en 1 hora más busco a mi hermano'), ['11:09'])
  assert.deepEqual(at('en dos horas más tengo que ir al banco a las 5'), ['12:09'])
})
test('naming the event and its new hour is enough to change it', async () => {
  const edit = (targetEventId, sourceText, time, dateISO = null) => wirePlan([wireAction({ type: 'edit_event', targetEventId, sourceText, time, dateISO })])
  for (const [message, id, time] of [['el dentista al final es a las 7', 'e-dentista', '19:00'], ['el gimnasio de mañana lo voy a hacer a las 8', 'e-gym', '20:00']]) {
    const out = await ask(message, [edit(id, message, time)])
    assert.equal(out.calls, 1, message); assert.equal(out.actions[0]?.id, id, message)
  }
})
test('wording never turns a clear request into an error', async () => {
  const cases = [
    ['no me agendaste el fútbol a las 5', [create('Fútbol', 'el fútbol a las 5', '17:00')]],
    ['no salgo hasta las 6 así que a las 7 y media nos juntamos con los cabros', [create('Juntarse con los cabros', 'a las 7 y media nos juntamos con los cabros', '19:30')]],
    ['no quiero ir al dentista pero igual tengo que comprar pasta de dientes a las 5', [create('Comprar pasta de dientes', 'tengo que comprar pasta de dientes a las 5', '17:00')]],
    ['pan leche y huevos', [wireAction({ title: 'Comprar pan, leche y huevos', sourceText: 'pan leche y huevos' })]],
    ['oye y lo del banco ya está', [wireAction({ type: 'complete_task', targetTaskId: 't-banco', done: true, sourceText: 'lo del banco ya está' })]],
    ['ya no voy a ir al dentista', [wireAction({ type: 'delete_event', targetEventId: 'e-dentista', sourceText: 'ya no voy a ir al dentista' })]],
    ['quizás pase donde mi abuelo a las 6', [create('Visitar a mi abuelo', 'pase donde mi abuelo a las 6', '18:00')]],
    ['tipo 4 lo del informe', [create('Informe', 'algo que no dijo', '16:00')]],
  ]
  for (const [message, actions] of cases) {
    const out = await ask(message, [wirePlan(actions)])
    assert.equal(out.actions.length + out.proposed_actions.length, 1, message)
    assert.equal(out.validation.ok, true, message)
    assert.doesNotMatch(out.reply, useless, message)
  }
})
test('asking back what was already said is thought over once', async () => {
  const question = text => wirePlan([], { mode: 'clarification', needsClarification: true, clarificationQuestion: text, userConfirmationText: '' })
  for (const [message, text, plan] of [
    ['turno en la clínica mañana a las 11 de la noche', '¿El turno comienza mañana miércoles 23 a las 23:00?', create('Turno en la clínica', 'turno en la clínica mañana a las 11 de la noche', '23:00', '2026-12-23')],
    ['estudiar a las 4 de la tarde', '¿Cuánto tiempo quieres estudiar a las 16:00?', create('Estudiar', 'estudiar a las 4 de la tarde', '16:00')],
    ['agrega el fútbol a las 5', '¿Para qué día quieres agendar el fútbol?', create('Fútbol', 'agrega el fútbol a las 5', '17:00')]]) {
    const out = await ask(message, [question(text), wirePlan([plan])])
    assert.equal(out.calls, 2, message); assert.equal(out.actions.length, 1, message)
  }
  assert.equal((await ask('dentista mañana', [question('¿A qué hora es el dentista mañana?')])).calls, 1)
})
test('mixed messages: what cannot be done is asked, the rest is saved', async () => {
  const out = await ask('fútbol a las 5 y mueve lo del seba a las 8', [wirePlan([create('Fútbol', 'fútbol a las 5', '17:00'),
    wireAction({ type: 'edit_event', targetEventId: 'no-existe', sourceText: 'mueve lo del seba a las 8', time: '20:00', dateISO: null })])])
  assert.deepEqual(out.actions.map(action => action.event.title), ['Fútbol'])
  assert.match(out.follow_up_question, /no lo encontré en tu agenda/)
})
test('the safety limits stay: deletion, unknown events, prohibitions and impossible dates', async () => {
  const remove = wireAction({ type: 'delete_event', targetEventId: 'e-dentista', sourceText: 'mejor no' })
  const never = [
    ['mejor no', [remove]], ['hola', [{ ...remove, sourceText: 'hola' }]], ['no borres el dentista', [{ ...remove, sourceText: 'no borres el dentista' }]],
    ['mueve la cena a las 8', [wireAction({ type: 'edit_event', targetEventId: 'inventado', sourceText: 'mueve la cena a las 8', time: '20:00', dateISO: null })]],
    ['no agendes fútbol a las 5', [create('Fútbol', 'fútbol a las 5', '17:00')]],
    ['fútbol el 30 de febrero a las 5', [create('Fútbol', 'fútbol el 30 de febrero a las 5', '17:00', '2027-02-30')]],
  ]
  for (const [message, actions] of never) {
    const out = await ask(message, [wirePlan(actions)])
    assert.equal(out.actions.length + (out.proposed_actions?.length || 0), 0, message)
    assert.doesNotMatch(out.reply, useless, message)
  }
  // Un borrado siempre se confirma, aunque lo haya pedido con todas sus letras.
  const asked = await ask('borra el dentista', [wirePlan([{ ...remove, sourceText: 'borra el dentista' }], { mode: 'proposal' })])
  assert.equal(asked.actions.length, 0); assert.equal(asked.proposed_actions.length, 1)
})
test('something new while a proposal is open joins it, as the installed app requires', async () => {
  const pendingProposal = { id: 'draft-1', originalRequest: 'organízame la tarde', actions: [{ type: 'add_event', event: { title: 'Estudiar', date: TODAY, time: '3:00 PM', endTime: '4:00 PM' } }] }
  const pendingReview = { id: 'draft-1', originalRequest: 'organízame la tarde', actionLabels: ['Crear: Estudiar'] }
  const message = 'también ponme fútbol a las 9 de la noche', added = create('Fútbol', 'ponme fútbol a las 9 de la noche', '21:00')
  for (const actions of [[added], [create('Estudiar', 'también', '15:00'), added]]) {
    const out = await ask(message, [wirePlan(actions)], { pendingProposal, pendingReview })
    assert.equal(out.mode, 'proposal'); assert.equal(out.replacesProposalId, 'draft-1'); assert.equal(out.calls, 1)
    assert.deepEqual(out.proposed_actions.map(action => [action.event.title, action.event.endTime]), [['Estudiar', '4:00 PM'], ['Fútbol', null]])
  }
  const onlyReview = await ask(message, [wirePlan([added])], { pendingReview: { ...pendingReview, actionLabels: ['Eliminar: Dentista'] } })
  assert.equal(onlyReview.mode, 'clarification'); assert.match(onlyReview.reply, /propuesta sin responder/)
})
test('changing an event so it ends after midnight never moves it nor gets refused by the app', async () => {
  const party = [{ id: 'e-fiesta', title: 'Fiesta de Ana', date: '2026-12-26', time: '10:00 PM', endTime: '11:00 PM' }]
  const change = async (message, more) => {
    const out = await ask(message, [wirePlan([wireAction({ type: 'edit_event', targetEventId: 'e-fiesta', sourceText: message, dateISO: null, time: null, ...more })])], { events: party })
    assert.equal(out.actions.length, 1, message)
    return [out.actions[0].updates, out.follow_up_question]
  }
  const note = 'Por ahora una actividad llega hasta las 23:59 de su día.'
  assert.deepEqual(await change('la fiesta de Ana es a las 9 de la noche y dura 4 horas', { time: '21:00', durationMinutes: 240 }), [{ time: '9:00 PM', endTime: '11:59 PM' }, note])
  assert.deepEqual(await change('haz que la fiesta de Ana dure 3 horas', { durationMinutes: 180 }), [{ endTime: '11:59 PM' }, note])
  assert.deepEqual(await change('alarga la fiesta de Ana 2 horas', { durationMinutes: 120 }), [{ endTime: '11:59 PM' }, note])
  // Decía a qué hora termina: antes la fiesta entera pasaba a las 2 de la mañana.
  assert.deepEqual(await change('la fiesta de Ana termina a las 2 de la mañana', { time: '02:00' }), [{ endTime: '11:59 PM' }, note])
  assert.deepEqual(await change('la fiesta de Ana termina a las 12', { time: '00:00' }), [{ endTime: '11:59 PM' }, null])
  // Lo que cabe en su día no cambia ni lleva explicación.
  assert.deepEqual(await change('la fiesta de Ana es a las 8 de la noche y dura 2 horas', { time: '20:00', durationMinutes: 120 }), [{ time: '8:00 PM', endTime: '10:00 PM' }, null])
  assert.deepEqual(await change('la fiesta de Ana es a las 2 de la mañana', { time: '02:00' }), [{ time: '2:00 AM' }, null])
})
test('titles, endings and texts leave in the shape build 54 accepts', () => {
  assert.equal(clientEventTitle('No olvidar pagar la luz'), 'Pagar la luz')
  assert.equal(clientEventTitle('Cena con Ana a las 9'), 'Cena con Ana')
  assert.equal(clientEventTitle('Reunión 15:30'), 'Reunión')
  assert.equal(clientEventTitle('Ir a buscar a mi hermano   jugar counter'), 'Ir a buscar a mi hermano y jugar counter')
  assert.equal(clientEventTitle('Salir a jugar fútbol'), 'Salir a jugar fútbol')
  assert.ok(clientEventTitle('Preparar la presentación final de Teorías de la Comunicación con todo el grupo del martes').length <= 60)
  const night = clientSafeAnswer({ mode: 'chat_with_action', reply: '', actions: [{ type: 'add_event', event: { title: 'Turno', date: TODAY, time: '11:00 PM', endTime: '7:00 AM' } }], proposed_actions: [] })
  assert.equal(night.actions[0].event.endTime, '11:59 PM')
  assert.equal(night.follow_up_question, 'Por ahora una actividad llega hasta las 23:59 de su día.')
  assert.equal(clientText('Te dejé el jueves libre. ¿Seguimos?', 'gracias'), '¿Seguimos?')
  assert.equal(clientText('Te dejé el jueves libre.', '¿qué me agendaste?', true), 'Te dejé el jueves libre.')
  const health = clientSafeAnswer({ mode: 'chat_with_action', reply: '', follow_up_question: null, proposed_actions: [], actions: [{ type: 'save_memory', memory: { key: 'salud', value: 'Tienes diabetes' } }] }, { message: 'tengo diabetes' })
  assert.equal(health.actions.length, 0); assert.equal(health.mode, 'chat_only'); assert.match(health.reply, /recuerda que/)
})
