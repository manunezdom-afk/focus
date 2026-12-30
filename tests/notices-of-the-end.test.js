import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

// «Avísame cuando termine la natación» y «una hora antes de la natación». El primero contestaba con los avisos del comienzo, o ponía uno
// antes de que empezara; el segundo quedaba a su hora y la app avisaba, además, una hora antes de tiempo.
const clientNow = Date.parse('2026-12-29T15:00:00-03:00'), JUEVES = '2026-12-31', MANANA = '2026-12-30'
const at = (id, title, date, startTime, endTime) => ({ id, title, date, time: startTime, startTime, ...(endTime ? { endTime } : {}) })
const events = [at('nat', 'Natación', JUEVES, '5:00 PM', '6:00 PM'), at('trabajo', 'Trabajo', MANANA, '9:00 AM', '6:00 PM'), at('yoga', 'Yoga', '2026-12-29', '7:00 PM', '8:00 PM'), at('cena', 'Cena con Pía', JUEVES, '9:00 PM', '11:00 PM')]
const after = (request, receipt) => ['user', 'assistant'].map((role, i) => ({ role, content: [request, receipt][i], at: clientNow - (2 - i) * 20000 }))
const nueva = (title, dateISO, time, more = {}) => ({ type: 'create_reminder', title, dateISO, time, ...more })
const cambia = (id, more) => ({ type: 'edit_event', targetEventId: id, title: events.find(event => event.id === id).title, ...more })
async function say(message, actions, extra = {}) {
  const out = await ask(message, wirePlan([actions].flat().map(action => wireAction({ sourceText: message, durationMinutes: 0, ...action })), { mode: 'chat_with_action' }), { clientNow, events, tasks: [], history: [], iosBuild: 123, repeats: true, late: true, places: true, alarms: true, alerts: { on: true, standard: [10, 0] }, ...extra })
  return { calls: out.calls, proposed: out.proposed_actions.length, reply: out.reply, does: out.actions.map(item => item.event ? [item.event.title, item.event.date, item.event.time, item.event.endTime, item.event.reminderOffsets || null] : [item.id, item.updates]) }
}
const does = async (message, actions, expected, extra) => { const out = await say(message, actions, extra); assert.deepEqual([out.calls, out.proposed, out.does], [1, 0, expected], `${message}: ${out.reply}`) }

test('un aviso para cuando termina algo suena cuando termina', async () => {
  for (const message of ['avísame cuando termine la natación', 'avísame al terminar la natación', '¿me avisas cuando termine la natación?', 'ponme un aviso para cuando termine la natación']) await does(message, nueva('Termina la natación', JUEVES, '18:00'), [['Termina la natación', JUEVES, '6:00 PM', null, null]])
  for (const message of ['avísame 10 minutos antes de que termine la natación', 'avísame cuando falten 10 minutos para que termine la natación', 'avísame cuando queden 10 minutos de natación']) {
    const expected = [['Termina la natación', JUEVES, '5:50 PM', null, [0]]]
    // La IA lo contó desde el comienzo.
    for (const time of ['17:50', '16:50']) if (time === '17:50' || message.includes('antes')) await does(message, nueva('Termina la natación', JUEVES, time), message.includes('antes') ? expected : [[...expected[0].slice(0, 4), null]])
  }
  await does('avísame 15 minutos antes de salir del trabajo', nueva('Salir del trabajo', MANANA, '17:45'), [['Salir del trabajo', MANANA, '5:45 PM', null, [0]]])
})

test('si la IA se lo pone a la actividad, es un recordatorio aparte y ella no cambia', async () => {
  await does('avísame media hora antes de que termine el trabajo', cambia('trabajo', { reminderOffsetMinutes: 30 }), [['Termina trabajo', MANANA, '5:30 PM', null, [0]]])
  await does('avísame cuando termine la natación', cambia('nat', { reminderOffsetMinutes: 0 }), [['Termina natación', JUEVES, '6:00 PM', null, null]])
  // Lo demás que pidió queda.
  await does('la natación termina a las 7, avísame 10 minutos antes de que termine', cambia('nat', { durationMinutes: 120, reminderOffsetMinutes: 10 }), [['nat', { endTime: '7:00 PM' }], ['Termina natación', JUEVES, '6:50 PM', null, null]])
  await does('pasa la natación a las 6 y avísame cuando termine', cambia('nat', { time: '18:00', reminderOffsetMinutes: 0 }), [['nat', { time: '6:00 PM' }], ['Termina natación', JUEVES, '7:00 PM', null, null]])
  await does('agenda pilates mañana a las 7 de la tarde por una hora y avísame 10 minutos antes de que termine', { type: 'create_event', title: 'Pilates', dateISO: MANANA, time: '19:00', durationMinutes: 60, reminderOffsetMinutes: 10 }, [['Pilates', MANANA, '7:00 PM', '8:00 PM', null], ['Termina pilates', MANANA, '7:50 PM', null, null]])
  // Recién guardada, sin decir cuál.
  const saved = { history: after('agenda natación el jueves de 5 a 6', 'Listo, «Natación» quedó el jueves 31 a las 17:00.'), discussedEventIds: ['nat'] }
  await does('avísame cuando termine', cambia('nat', { reminderOffsetMinutes: 0 }), [['Termina natación', JUEVES, '6:00 PM', null, null]], saved)
  await does('avísame 5 minutos antes de que termine', nueva('Termina la natación', JUEVES, '17:55'), [['Termina la natación', JUEVES, '5:55 PM', null, [0]]], saved)
})

test('antes de que empiece sigue siendo de la actividad', async () => {
  for (const message of ['avísame media hora antes de la natación', 'avísame media hora antes de que empiece la natación', 'avísame cuando falte media hora para la natación']) await does(message, cambia('nat', { reminderOffsetMinutes: 30 }), [['nat', { reminderOffsets: [30] }]])
  await does('avísame 20 minutos antes de entrar a la natación', cambia('nat', { reminderOffsetMinutes: 20 }), [['nat', { reminderOffsets: [20] }]])
  const out = await say('avísame cuando empiece la natación', nueva('Empieza la natación', JUEVES, '17:00'))
  assert.deepEqual(out.does, []); assert.match(out.reply, /«Natación» ya está en tu agenda.*Te aviso a las 16:50 y a las 17:00\./)
})

test('«una hora antes de la natación» se cuenta una sola vez', async () => {
  for (const message of ['recuérdame llevar la toalla una hora antes de la natación', 'recuérdame llevar la toalla una hora antes de las 5 del jueves', 'el jueves tengo natación, recuérdame llevar la toalla una hora antes']) await does(message, nueva('Llevar la toalla', JUEVES, '16:00'), [['Llevar la toalla', JUEVES, '4:00 PM', null, [0]]])
  // Lo que no es un recordatorio avisa como siempre.
  await does('agenda estudiar una hora antes de la natación', { type: 'create_event', title: 'Estudiar', dateISO: JUEVES, time: '16:00' }, [['Estudiar', JUEVES, '4:00 PM', null, [10, 0]]])
  // Un aviso de verdad lo pone la app, como hasta ahora.
  await does('agenda pilates el jueves a las 4 y avísame una hora antes, que a las 5 tengo natación', { type: 'create_event', title: 'Pilates', dateISO: JUEVES, time: '16:00' }, [['Pilates', JUEVES, '4:00 PM', null, null]])
})

test('un aviso pedido para otra cosa no le toca a la nueva, y el suyo no se pierde', async () => {
  // «Una hora antes de la cena» es de la cena: la app se lo ponía también a la reunión.
  const reunion = { type: 'create_event', title: 'Reunión con Fran', dateISO: JUEVES, time: '15:00' }, junto = { events: [...events, at('ana', 'Reunión con Ana', JUEVES, '3:00 PM', '4:00 PM')] }
  await does('agenda reunión con Fran el jueves a las 3, y avísame una hora antes de la cena con Pía', [reunion, cambia('cena', { reminderOffsetMinutes: 60 })], [['Reunión con Fran', JUEVES, '3:00 PM', null, [10, 0]], ['cena', { reminderOffsets: [60] }]])
  // Hay otra reunión que termina justo una hora después: el aviso es de la nueva, y lo pone la app.
  await does('agenda reunión con Fran el jueves a las 3 y avísame una hora antes de la reunión', reunion, [['Reunión con Fran', JUEVES, '3:00 PM', null, null]], junto)
  await does('agenda reunión con Fran una hora antes de la reunión con Ana', { ...reunion, time: '14:00' }, [['Reunión con Fran', JUEVES, '2:00 PM', null, [10, 0]]], junto)
})

test('«avísame del yoga» dice a qué horas ya avisa, traiga lo que traiga la IA', async () => {
  for (const reminderOffsetMinutes of [0, 10, 30]) assert.equal((await say('avísame del yoga', cambia('yoga', { reminderOffsetMinutes }))).reply, '«Yoga» ya está en tu agenda hoy a las 19:00. Te aviso a las 18:50 y a las 19:00.')
  // Quien solo quiere los avisos que pide, lo está pidiendo.
  await does('avísame del yoga', cambia('yoga', { reminderOffsetMinutes: 10 }), [['yoga', { reminderOffsets: [0] }]], { alerts: { on: true, standard: [] } })
})

test('hasta la cena, y entre la natación y la cena', async () => {
  for (const message of ['alarga la natación hasta la cena', 'la natación termina cuando empieza la cena']) await does(message, cambia('nat', { durationMinutes: 240 }), [['nat', { endTime: '9:00 PM' }]])
  const estudiar = (time, durationMinutes) => ({ type: 'create_event', title: 'Estudiar', dateISO: JUEVES, time, durationMinutes })
  await does('el jueves voy a estudiar desde las 3 hasta la natación', estudiar('15:00', 120), [['Estudiar', JUEVES, '3:00 PM', '5:00 PM', null]])
  await does('agenda estudiar el jueves entre la natación y la cena', estudiar('18:00', 180), [['Estudiar', JUEVES, '6:00 PM', '9:00 PM', null]])
})
