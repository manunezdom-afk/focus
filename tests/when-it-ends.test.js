import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

// «Avísame cuando termine el dentista», y nadie dijo a qué hora termina. Contestaba con los avisos del comienzo, o dejaba el recordatorio a la
// hora en que empieza. Ahora lo pregunta, y con «a las 12» quedan las dos cosas: hasta qué hora es, y el aviso.
const clientNow = Date.parse('2026-12-29T15:00:00-03:00'), HOY = '2026-12-29', MANANA = '2026-12-30', JUEVES = '2026-12-31'
const at = (id, title, date, startTime, endTime) => ({ id, title, date, time: startTime, startTime, ...(endTime ? { endTime } : {}) })
const events = [at('den', 'Dentista', MANANA, '11:00 AM'), at('nat', 'Natación', JUEVES, '5:00 PM', '6:00 PM'), at('tra', 'Trabajo', HOY, '9:00 AM'), at('tra2', 'Trabajo', MANANA, '9:00 AM'), at('fie', 'Fiesta de Ana', '2027-01-01', '10:00 PM')]
const nueva = (title, dateISO, time, more = {}) => ({ type: 'create_reminder', title, dateISO, time, ...more })
const cambia = (id, more) => ({ type: 'edit_event', targetEventId: id, title: events.find(event => event.id === id).title, dateISO: null, time: null, ...more })
const leche = { type: 'create_task', title: 'Comprar leche', dateISO: null, time: null }
const talk = (request, ...said) => [{ role: 'user', content: request, at: clientNow - 60000 }, ...said.map((content, i) => ({ role: 'assistant', content, at: clientNow - 50000 + i * 1000 }))]
async function say(message, actions, extra = {}) {
  const out = await ask(message, wirePlan([actions].flat().map(action => wireAction({ sourceText: message, durationMinutes: 0, ...action })), { mode: 'chat_with_action' }), { clientNow, events, tasks: [], history: [], iosBuild: 124, repeats: true, late: true, places: true, alarms: true, alerts: { on: true, standard: [10, 0] }, ...extra })
  return { calls: out.calls, proposed: out.proposed_actions.length, reply: out.reply, more: out.follow_up_question, does: out.actions.map(item => item.event ? [item.event.title, item.event.date, item.event.time] : item.task ? [item.task.label] : [item.id, item.updates]) }
}
const does = async (message, actions, expected, extra) => { const out = await say(message, actions, extra); assert.deepEqual([out.calls, out.proposed, out.does], [1, 0, expected], `${message}: ${out.reply}`); return out }
const ASKS = '¿A qué hora termina «Dentista»?'

test('si no se sabe a qué hora termina, lo pregunta de una vez', async () => {
  for (const message of ['avísame cuando termine el dentista', 'avísame 10 minutos antes de que termine el dentista', 'avísame al salir del dentista']) for (const plan of [nueva('Termina el dentista', MANANA, '12:00'), nueva('Termina el dentista', MANANA, null), cambia('den', { reminderOffsetMinutes: 0 })]) {
    const out = await say(message, plan)
    assert.deepEqual([out.calls, out.does, out.reply], [1, [], ASKS], message)
  }
  // La IA lo ponía a la hora en que empieza.
  assert.equal((await say('cuando termine el dentista recuérdame pasar a la farmacia', nueva('Pasar a la farmacia', MANANA, '11:00'))).reply, ASKS)
  // Lo demás se guarda, y eso se pregunta.
  assert.equal((await does('anota comprar leche y avísame cuando termine el dentista', [leche, cambia('den', { reminderOffsetMinutes: 0 })], [['Comprar leche']])).more, ASKS)
  assert.equal((await does('mueve el dentista a las 10 y avísame cuando termine', cambia('den', { time: '10:00', reminderOffsetMinutes: 0 }), [['den', { time: '10:00 AM' }]])).more, ASKS)
  assert.equal((await does('agenda pilates mañana a las 5 y avísame cuando termine', { type: 'create_event', title: 'Pilates', dateISO: MANANA, time: '17:00', reminderOffsetMinutes: 0 }, [['Pilates', MANANA, '5:00 PM']])).more, '¿A qué hora termina «Pilates»?')
})

test('«a las 12» es el término y el aviso, traiga lo que traiga la IA', async () => {
  const plans = [nueva('Termina el dentista', MANANA, '12:00'), cambia('den', { durationMinutes: 60 }), [cambia('den', { durationMinutes: 60 }), nueva('Termina el dentista', MANANA, '12:00')], cambia('den', { time: '12:00' })]
  for (const answer of ['a las 12', '12', 'como a las 12, creo', 'dura una hora', 'una hora', 'de 11 a 12', 'termina a las 12']) for (const plan of plans) await does(answer, plan, [['den', { endTime: '12:00 PM' }], ['Termina dentista', MANANA, '12:00 PM']], { history: talk('avísame cuando termine el dentista', ASKS) })
  await does('a las 12 y media', plans[1], [['den', { endTime: '12:30 PM' }], ['Termina dentista', MANANA, '12:20 PM']], { history: talk('avísame 10 minutos antes de que termine el dentista', ASKS) })
  await does('a las 12, avísame 10 minutos antes', plans[1], [['den', { endTime: '12:00 PM' }], ['Termina dentista', MANANA, '11:50 AM']], { history: talk('avísame cuando termine el dentista', ASKS) })
  await does('a las 12', plans[1], [['den', { endTime: '12:00 PM' }], ['Pasar a la farmacia', MANANA, '12:00 PM']], { history: talk('cuando salga del dentista recuérdame pasar a la farmacia', '¿A qué hora sales del dentista?') })
  // Hay otro con ese nombre: el día que dijo, y si no, el primero que viene.
  for (const [request, id, date] of [['cuando salga del trabajo recuérdame comprar pan', 'tra', HOY], ['mañana cuando salga del trabajo recuérdame comprar pan', 'tra2', MANANA]]) await does('a las 6', nueva('Comprar pan', date, '18:00'), [[id, { endTime: '6:00 PM' }], ['Comprar pan', date, '6:00 PM']], { history: talk(request, '¿A qué hora termina «Trabajo»?') })
  // De madrugada ya es el día siguiente.
  for (const answer of ['a las 4', 'a las 4 de la mañana', 'dura 6 horas']) await does(answer, cambia('fie', { durationMinutes: 360 }), [['fie', { endTime: '4:00 AM' }], ['Termina fiesta de Ana', '2027-01-02', '4:00 AM']], { history: talk('avísame cuando salga de la fiesta de Ana', '¿A qué hora termina «Fiesta de Ana»?') })
})

test('una respuesta con otro pedido, y lo que no es la respuesta', async () => {
  const history = talk('avísame cuando termine el dentista', ASKS), both = [['den', { endTime: '12:00 PM' }], ['Termina dentista', MANANA, '12:00 PM'], ['Comprar leche']]
  // Quedaba un aviso once horas antes.
  for (const message of ['a las 12, y anota comprar leche', 'a las 12 y anota comprar leche', 'dura una hora. anota comprar leche', 'anota comprar leche, y termina a las 12']) await does(message, [cambia('den', { durationMinutes: 60 }), leche], both, { history })
  // Quedaba hasta las diez de la noche.
  assert.equal((await does('muévelo a las 10', cambia('den', { time: '10:00' }), [['den', { time: '10:00 AM' }]], { history })).more, '¿Y a qué hora termina «Dentista»?')
  await does('anota comprar leche', leche, [['Comprar leche']], { history })
})

test('si ya dijo a qué hora termina, no se lo pregunta', async () => {
  for (const message of ['mañana salgo del trabajo a las 6, recuérdame comprar pan cuando salga', 'mañana salgo del trabajo a las 6 y cuando salga recuérdame comprar pan', 'mañana salgo del trabajo a las 6, recuérdame comprar pan después']) {
    const [first, second] = message.split(/, | y (?=cuando)/), pan = nueva('Comprar pan', MANANA, '18:00', { sourceText: second }), sale = cambia('tra2', { durationMinutes: 540, sourceText: first })
    // Lo que dijo del trabajo también queda, aunque la IA no lo traiga.
    for (const plan of [[sale, pan], pan]) await does(message, plan, [['tra2', { endTime: '6:00 PM' }], ['Comprar pan', MANANA, '6:00 PM']])
  }
  await does('el dentista dura una hora, avísame cuando termine', nueva('Termina el dentista', MANANA, '12:00'), [['den', { endTime: '12:00 PM' }], ['Termina el dentista', MANANA, '12:00 PM']])
  await does('avísame cuando termine la natación', nueva('Termina la natación', JUEVES, '18:00'), [['Termina la natación', JUEVES, '6:00 PM']])
  // Termina en diez minutos: no es que la natación ya esté anotada.
  await does('avísame cuando termine la natación', nueva('Termina la natación', JUEVES, '18:00'), [['Termina la natación', JUEVES, '6:00 PM']], { clientNow: Date.parse('2026-12-31T17:50:00-03:00') })
})

test('salir a un lugar no es salir de él', async () => {
  // «Cuando salga a la natación» quedaba para cuando termina.
  for (const message of ['recuérdame la toalla cuando salga a la natación', 'recuérdame la toalla al salir a la natación', 'recuérdame la toalla cuando vaya a la natación', 'cuando me vaya a la natación recuérdame la toalla']) await does(message, nueva('Toalla', JUEVES, '16:30'), [['Toalla', JUEVES, '4:30 PM']])
  await does('recuérdame la toalla cuando salga de la natación', nueva('Toalla', JUEVES, '18:00'), [['Toalla', JUEVES, '6:00 PM']])
  const out = await say('avísame cuando salga a la natación', nueva('Salir a la natación', JUEVES, '16:30'))
  assert.ok(!out.does.some(([, , time]) => time === '6:00 PM'), JSON.stringify(out.does))
})

test('lo que no se arregla sabiendo a qué hora termina no pregunta eso', async () => {
  for (const [message, plan] of [['no me avises cuando termine el dentista', cambia('den', { alert: 'none' })], ['avísame 10 minutos antes del dentista', cambia('den', { reminderOffsetMinutes: 10 })], ['recuérdame llamar a Leo después del dentista', nueva('Llamar a Leo', MANANA, '12:00')], ['el dentista termina a las 12', cambia('den', { durationMinutes: 60 })]]) {
    const out = await say(message, plan)
    assert.ok(out.does.length === 1 && !/termina/.test(`${out.reply} ${out.more || ''}`), `${message}: ${JSON.stringify(out)}`)
  }
})
