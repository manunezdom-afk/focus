import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

// Quién va y qué dice el nombre. «Saca a Leo de la reunión» y «al final voy solo» terminaban en «No me quedó claro».
const clientNow = Date.parse('2026-12-29T15:00:00-03:00'), JUEVES = '2026-12-31', MANANA = '2026-12-30'
const at = (id, title, date, startTime, endTime) => ({ id, title, date, time: startTime, startTime, endTime })
const events = [at('nat', 'Natación con Pía', JUEVES, '5:00 PM', '6:00 PM'), at('yoga', 'Yoga', MANANA, '7:00 PM', '8:00 PM'), at('reu', 'Reunión con Ana y Leo', MANANA, '10:00 AM', '11:00 AM')]
const tasks = [{ id: 'pan', label: 'Comprar pan', date: null, done: false }, { id: 'regalo', label: 'Comprar un regalo para Pía', date: JUEVES, done: false }]
const after = (request, receipt) => ['user', 'assistant'].map((role, i) => ({ role, content: [request, receipt][i], at: clientNow - (2 - i) * 20000 }))
async function say(message, action, extra = {}) {
  const out = await ask(message, wirePlan([wireAction({ sourceText: message, durationMinutes: 0, ...action })], { mode: 'chat_with_action' }), { clientNow, events, tasks, history: [], iosBuild: 123, repeats: true, late: true, alarms: true, alerts: true, ...extra })
  return { calls: out.calls, does: out.actions.map(item => item.updates), asks: out.proposed_actions.length }
}
const renames = async (message, id, title, extra) => assert.deepEqual(await say(message, { type: 'edit_event', targetEventId: id, title }, extra), { calls: 1, does: [{ title }], asks: 0 }, message)

test('alguien más va', async () => {
  for (const message of ['al yoga va también Pía', 'Pía viene al yoga', 'invité a Pía al yoga', 'Pía se suma al yoga', 'el yoga es con Pía']) await renames(message, 'yoga', 'Yoga con Pía')
  await renames('suma a Tomás a la reunión', 'reu', 'Reunión con Ana, Leo y Tomás')
})

test('alguien ya no va', async () => {
  for (const message of ['Pía ya no va a la natación', 'saca a Pía de la natación', 'la natación es sin Pía', 'al final voy solo a la natación', 'Pía no puede ir a la natación']) await renames(message, 'nat', 'Natación')
  const saved = { history: after('agenda natación con Pía el jueves a las 5', 'Listo, «Natación con Pía» quedó el jueves 31 a las 17:00.'), discussedEventIds: ['nat'] }
  for (const message of ['ya no es con Pía', 'Pía no va', 'voy solo']) await renames(message, 'nat', 'Natación', saved)
  for (const message of ['saca a Leo de la reunión', 'la reunión es solo con Ana', 'a la reunión con Ana ya no viene Leo']) await renames(message, 'reu', 'Reunión con Ana')
  await renames('cambia a Leo por Tomás en la reunión', 'reu', 'Reunión con Ana y Tomás')
  // Preguntar no cambia nada.
  assert.deepEqual((await say('¿Pía va al yoga?', { type: 'edit_event', targetEventId: 'yoga', title: 'Yoga con Pía' })).does, [])
})

test('una tarea con otra palabra en el nombre, sin pedir un toque de más', async () => {
  const label = async (message, id, title, extra) => assert.deepEqual(await say(message, { type: 'edit_task', targetTaskId: id, title }, extra), { calls: 1, does: [{ label: title }], asks: 0 }, message)
  for (const message of ['en vez de pan compra leche', 'no es pan, es leche', 'cambia el pan por leche']) await label(message, 'pan', 'Comprar leche')
  for (const message of ['el regalo ya no es para Pía, es para Leo', 'el regalo es para Leo']) await label(message, 'regalo', 'Comprar un regalo para Leo')
  const saved = { history: after('anota comprar pan', 'Tarea «Comprar pan» agregada.') }
  for (const message of ['no, leche', 'era leche', 'mejor leche']) await label(message, 'pan', 'Comprar leche', saved)
  await label('integral', 'pan', 'Comprar pan integral', saved)
  // Otra cosa que comprar no cambia la que ya estaba.
  assert.deepEqual((await say('comprar leche', { type: 'edit_task', targetTaskId: 'pan', title: 'Comprar leche' }, saved)).does, [])
  // Ni se le agrega el día al nombre, ni se le quita algo que no dijo.
  assert.deepEqual((await say('el regalo es caro', { type: 'edit_task', targetTaskId: 'regalo', title: 'Comprar un regalo caro' })).does, [])
})
