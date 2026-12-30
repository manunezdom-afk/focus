import test from 'node:test'
import assert from 'node:assert/strict'
import { countdowns, timerNote } from '../api/_lib/timerAsk.js'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

// «Pon un temporizador de 10 minutos», «el arroz se demora 20 minutos, avísame»: la hora está dicha, contada desde ahora. Preguntaba a qué hora.
const clientNow = Date.parse('2026-12-29T15:00:00-03:00'), HOY = '2026-12-29', MANANA = '2026-12-30'
const at = (id, title, date, startTime, endTime) => ({ id, title, date, time: startTime, startTime, ...(endTime ? { endTime } : {}) })
const events = [at('den', 'Dentista', MANANA, '11:00 AM'), at('yog', 'Yoga', HOY, '7:00 PM', '8:00 PM')]
const nueva = (title, dateISO, time, more = {}) => ({ type: 'create_reminder', title, dateISO, time, ...more })
const cambia = (id, more) => ({ type: 'edit_event', targetEventId: id, title: events.find(event => event.id === id).title, dateISO: null, time: null, ...more })
async function say(message, actions, extra = {}) {
  const list = [actions].flat(), out = await ask(message, wirePlan(list.map(action => wireAction({ sourceText: message, durationMinutes: 0, ...action })), list.length ? { mode: 'chat_with_action' } : { mode: 'chat_only', userConfirmationText: 'Claro.' }), { clientNow, events, tasks: [], history: [], iosBuild: 124, repeats: true, late: true, places: true, alarms: true, alerts: { on: true, standard: [10, 0] }, ...extra })
  return { calls: out.calls, proposed: out.proposed_actions.length, reply: out.reply, more: out.follow_up_question, does: out.actions.map(item => item.event ? [item.event.title, item.event.date, item.event.time, ...(item.event.alarm ? ['alarma'] : [])] : item.task ? [item.task.label] : [item.id, item.updates]) }
}
const does = async (message, actions, expected, extra) => { const out = await say(message, actions, extra); assert.deepEqual([out.calls, out.proposed, out.does], [1, 0, expected], `${message}: ${out.reply}`); return out }

test('un temporizador suena cuando se cumple, traiga la IA lo que traiga', async () => {
  for (const [message, time, title = 'Temporizador'] of [['pon un temporizador de 10 minutos', '3:10 PM'], ['ponme un timer de una hora y media', '4:30 PM'], ['temporizador de 10', '3:10 PM'], ['cronometra tres cuartos de hora', '3:45 PM'], ['¿puedes poner un temporizador de media hora?', '3:30 PM']]) {
    for (const plan of [[], nueva('Temporizador', HOY, '15:10', { alert: 'alarm' }), nueva('Temporizador', HOY, null), { type: 'create_event', title: 'Temporizador', dateISO: HOY, time: '15:00', durationMinutes: 10 }]) await does(message, plan, [[title, HOY, time, 'alarma']])
  }
  await does('pon un temporizador de 20 minutos para el arroz', nueva('Arroz', HOY, '15:20'), [['Arroz', HOY, '3:20 PM', 'alarma']])
  // A los 45 segundos se redondea, como «en 10 minutos».
  await does('pon un temporizador de 10 minutos', [], [['Temporizador', HOY, '3:11 PM', 'alarma']], { clientNow: clientNow + 45000 })
  // Van por minutos: 30 segundos es uno, y se dice. Y «otro de 20» también son minutos.
  assert.equal((await does('pon un temporizador de 30 segundos', [], [['Temporizador', HOY, '3:01 PM', 'alarma']])).more, 'Cuento por minutos: lo dejé en 1 minuto.')
  assert.equal((await does('temporizador de minuto y medio', nueva('Temporizador', HOY, '15:01'), [['Temporizador', HOY, '3:02 PM', 'alarma']])).more, 'Cuento por minutos: lo dejé en 2 minutos.')
  await does('pon un temporizador de 10 minutos y otro de 20', [nueva('Temporizador', HOY, '15:10', { alert: 'alarm' }), nueva('Temporizador', HOY, '15:20', { alert: 'alarm' })], [['Temporizador', HOY, '3:10 PM', 'alarma'], ['Temporizador', HOY, '3:20 PM', 'alarma']])
  // «¿De cuántos minutos?»
  for (const [message, time] of [['10', '3:10 PM'], ['media hora', '3:30 PM'], ['de 20 minutos', '3:20 PM']]) await does(message, [], [['Temporizador', HOY, time, 'alarma']], { history: [{ role: 'user', content: 'pon un temporizador', at: clientNow - 60000 }, { role: 'assistant', content: '¿De cuántos minutos?', at: clientNow - 50000 }] })
})
test('lo que ya corre se cuenta desde ahora', async () => {
  for (const [message, title, time] of [
    ['el arroz se demora 20 minutos, avísame', 'Arroz listo', '15:20'], ['puse la lavadora, son 45 minutos, avísame', 'Lavadora lista', '15:45'], ['avísame cuando pasen 25 minutos', 'Aviso', '15:25'], ['voy a dormir una siesta de media hora, despiértame', 'Despertar', '15:30'],
    ['estaciono por dos horas, avísame 10 minutos antes', 'Auto estacionado', '16:50'], ['empezó la película hace media hora y dura 2 horas, avísame cuando termine', 'Termina la película', '16:30'], ['tengo que esperar 15 minutos, avísame', 'Aviso', '15:15'],
  ]) { const out = await say(message, nueva(title, HOY, time)); assert.deepEqual([out.calls, out.proposed, out.does[0]?.slice(1, 3)], [1, 0, [HOY, `${Number(time.slice(0, 2)) - 12}${time.slice(2)} PM`]], `${message}: ${out.reply}`) }
  // Otra hora, no.
  assert.deepEqual((await say('el arroz se demora 20 minutos, avísame', nueva('Arroz listo', HOY, '16:00'))).does, [])
})
test('lo que dura una actividad no es cuándo empieza', async () => {
  for (const [message, plan] of [['agenda yoga por una hora y avísame', { type: 'create_event', title: 'Yoga', dateISO: HOY, time: '16:00', durationMinutes: 60 }], ['reunión de media hora con Ana, avísame', { type: 'create_event', title: 'Reunión con Ana', dateISO: HOY, time: '15:30', durationMinutes: 30 }], ['mañana estudio 2 horas, avísame', nueva('Estudiar', HOY, '17:00')], ['recuérdame llamar a Ana, la llamada dura 10 minutos', nueva('Llamar a Ana', HOY, '15:10')]]) {
    assert.deepEqual((await say(message, plan)).does, [], message)
  }
  assert.deepEqual([countdowns('avísame cada 20 minutos'), countdowns('avísame una hora después del yoga'), countdowns('avísame en 10 y en 20 minutos'), countdowns('faltan 40, avísame 10 minutos antes'), countdowns('no me avises en 20 minutos')], [[], [], [10, 20, 30], [40, 30], []])
})
test('el aviso de cuando termina no se pierde aunque la IA lo olvide', async () => {
  const both = [['den', { endTime: '12:00 PM' }], ['Termina dentista', MANANA, '12:00 PM']]
  for (const plan of [cambia('den', { durationMinutes: 60 }), nueva('Termina dentista', MANANA, '12:00'), nueva('Termina', HOY, '16:00'), []]) await does('el dentista dura una hora, avísame cuando termine', plan, both)
  // Cuánto dura, dicho de otra forma o aparte.
  for (const message of ['me demoro una hora en el dentista, avísame cuando termine', 'avísame cuando termine el dentista, me demoro una hora', 'avísame cuando salga del dentista, dura una hora']) for (const plan of [nueva('Termina dentista', MANANA, '12:00'), []]) await does(message, plan, both)
  for (const plan of [nueva('Termina', HOY, '16:00'), []]) await does('avísame cuando termine el yoga', plan, [['Termina yoga', HOY, '8:00 PM']])
  // «Muévelo a las 10», y recién ahí a qué hora termina: el aviso se había pedido antes.
  const history = [['user', 'avísame cuando termine el dentista'], ['assistant', '¿A qué hora termina «Dentista»?'], ['user', 'muévelo a las 10'], ['assistant', 'Actualicé «Dentista»: mañana a las 10:00 (antes, a las 11:00).'], ['assistant', '¿Y a qué hora termina «Dentista»?']].map(([role, content], i) => ({ role, content, at: clientNow - 60000 + i * 1000 }))
  await does('a las 11', cambia('den', { time: '11:00' }), [['den', { endTime: '11:00 AM' }], ['Termina dentista', MANANA, '11:00 AM']], { history, events: [at('den', 'Dentista', MANANA, '10:00 AM'), events[1]] })
})
test('a la IA se le dice la hora ya contada, y solo cuando corre desde ahora', () => {
  const context = { todayISO: HOY, currentTime24: '15:00' }
  assert.match(timerNote('el arroz se demora 20 minutos, avísame', context), /hoy a las 15:20/)
  assert.match(timerNote('pon un temporizador de 10 horas', context), /mañana a las 01:00/)
  for (const message of ['agenda yoga por una hora y avísame', 'mañana estudio 2 horas, avísame', 'me demoro 20 minutos al dentista, avísame', '¿cuánto dura el yoga?', 'avísame a las 5']) assert.equal(timerNote(message, context, events), '', message)
})
