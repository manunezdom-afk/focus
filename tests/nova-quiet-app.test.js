// «Tengo que buscar a mi hermano en 5 minutos» tiene que avisar también en las
// versiones de iPhone que solo avisaban si se les decía «recuérdame».
import test from 'node:test'
import assert from 'node:assert/strict'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { ask, days } from './helpers/novaPerfect.js'
import { clientSafeAnswer, iosBuild } from '../api/_lib/novaClientSafe.js'

const answer = event => ({ mode: 'chat_with_action', reply: '', actions: [{ type: 'add_event', event }], proposed_actions: [] })
const offsets = (event, quietApp, message = 'mañana tengo dentista a las 4 y media') =>
  clientSafeAnswer(answer(event), { message, quietApp }).actions[0].event.reminderOffsets

test('reconoce la app de iPhone y su versión; la web no es la app', () => {
  assert.equal(iosBuild('Focus/54 CFNetwork/3860.300.31 Darwin/25.2.0'), 54)
  assert.equal(iosBuild('Focus/55 CFNetwork/3860.300.31 Darwin/25.2.0'), 55)
  assert.equal(iosBuild('Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15'), null)
  assert.equal(iosBuild(undefined), null)
})
test('una actividad con hora lleva sus avisos, y lo que la persona pidió manda', () => {
  assert.deepEqual(offsets({ title: 'Dentista', time: '4:30 PM' }, true), [10, 0])
  assert.deepEqual(offsets({ title: 'Dentista', time: '4:30 PM', reminderOffsets: [60] }, true), [60])
  assert.deepEqual(offsets({ title: 'Dentista', time: '4:30 PM', reminderOffsets: [] }, true), [])
  assert.equal(offsets({ title: 'Dentista', time: null }, true), undefined)
  assert.equal(offsets({ title: 'Dentista', time: '4:30 PM' }, false), undefined)
})
test('«recuérdame» avisa justo a la hora, y «una hora antes» lo lee esa app por su cuenta', () => {
  const event = { title: 'Sacar la basura', time: '10:00 PM' }
  for (const message of ['recuérdame sacar la basura a las 10', 'avísame a las 10 que saque la basura', 'que no se me olvide sacar la basura a las 10'])
    assert.deepEqual(offsets(event, true, message), [0], message)
  assert.equal(offsets({ title: 'Dentista', time: '4:00 PM' }, true, 'dentista a las 4, avísame una hora antes'), undefined)
  // Con varias actividades esa app no lo lee: mejor el aviso normal que ninguno.
  const both = clientSafeAnswer({ ...answer(event), actions: ['Dentista', 'Fútbol'].map(title => ({ type: 'add_event', event: { title, time: '4:00 PM' } })) },
    { message: 'dentista a las 4 y fútbol a las 8, 20 minutos antes', quietApp: true })
  assert.deepEqual(both.actions.map(action => action.event.reminderOffsets), [[10, 0], [10, 0]])
  // En una lista, cada cosa según lo que entendió la IA.
  const mixed = clientSafeAnswer({ ...answer(event), actions: [{ type: 'add_event', event: { title: 'Dentista', time: '4:00 PM', icon: 'local_hospital' } },
    { type: 'add_event', event: { ...event, icon: 'alarm' } }] }, { message: 'dentista a las 4 y recuérdame sacar la basura a las 10', quietApp: true })
  assert.deepEqual(mixed.actions.map(action => action.event.reminderOffsets), [[10, 0], [0]])
})
test('también en rutinas y propuestas', () => {
  const event = { title: 'Gimnasio', time: '7:00 PM', recurrence: { pattern: 'weekly' } }
  const series = clientSafeAnswer({ mode: 'proposal', actions: [], proposed_actions: [{ type: 'add_recurring_event', event }] }, { quietApp: true })
  assert.deepEqual(series.proposed_actions[0].event.reminderOffsets, [10, 0])
})
test('de punta a punta: la 54 recibe los avisos y la app nueva decide los suyos', async () => {
  const message = 'mañana tengo dentista a las 4 y media'
  const plan = wirePlan([wireAction({ type: 'create_event', title: 'Dentista', dateISO: days.mañana, time: '16:30', sourceText: message })])
  // `quietApp` lo pone el servidor según la app que llama; nunca llega en el mensaje.
  const out = await ask(message, plan, { events: [], quietApp: true })
  assert.equal(out.actions[0].event.reminderOffsets, undefined)
  assert.deepEqual(clientSafeAnswer(out, { quietApp: true }).actions[0].event.reminderOffsets, [10, 0])
})
