// Lo que se pide como alarma suena como alarma, marque lo que marque la IA; y solo eso. La que ya está se corre, no se duplica.
import test from 'node:test'
import assert from 'node:assert/strict'
import { changesAlarm, dropsAlarm, wantsAlarm } from '../api/_lib/alarmAsk.js'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const MAR = '2026-12-29', MIE = '2026-12-30', JUE = '2026-12-31', night = Date.parse('2026-12-29T22:00:00-03:00')
const wake = (id, time, date = MIE) => ({ id, title: 'Despertar', date, time, reminder: true, alarm: true, reminderOffsets: [0] }), dentist = { id: 'den', title: 'Dentista', date: MIE, time: '11:00 AM' }
const make = (type, title, time, dateISO = MIE, more = {}) => ({ type, title, dateISO, time, ...more }), move = (id, time, more = {}) => ({ type: 'edit_event', targetEventId: id, title: '', time, ...more }), drop = id => ({ type: 'delete_event', targetEventId: id, title: '' })
const send = (message, plan, events = [], more = {}) => ask(message, wirePlan([].concat(plan).map(action => wireAction({ durationMinutes: 0, alert: null, sourceText: message, ...action })), { mode: 'chat_with_action' }), { clientNow: night, events, tasks: [], history: [], repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 124, ...more })
const saved = out => out.actions.map(({ event, updates, id }) => event ? [event.title, event.date, event.time, event.alarm === true] : [id, updates])

test('«despiértame» y «ponme una alarma» suenan aunque la IA no lo marque', async () => {
  for (const type of ['create_reminder', 'create_event', 'create_task']) for (const [message, title] of [['despiértame mañana a las 7', 'Despertar'], ['ponme una alarma mañana a las 7', 'Alarma'], ['mañana quiero despertarme a las 7', 'Despertar'], ['alarma mañana a las 7', 'Alarma'], ['me despiertas mañana a las 7 porfa', 'Despertar']])
    assert.deepEqual(saved(await send(message, make(type, title, '07:00'))), [[title, MIE, '7:00 AM', true]], `${message} · ${type}`)
  // Contesta a qué hora, y la alarma se había pedido antes.
  const history = [['user', 'despiértame mañana'], ['assistant', '¿A qué hora?']].map(([role, content], i) => ({ role, content, at: night - (2 - i) * 60_000 }))
  assert.deepEqual(saved(await send('a las 7', make('create_reminder', 'Despertar', '07:00'), [], { history })), [['Despertar', MIE, '7:00 AM', true]])
})

test('la alarma va solo en lo que se pidió', async () => {
  const both = (message, one, other) => send(message, [one, other]).then(out => saved(out).map(([title, , , alarm]) => [title, alarm]))
  assert.deepEqual(await both('yoga mañana a las 9 y despiértame a las 7', make('create_event', 'Yoga', '09:00'), make('create_reminder', 'Despertar', '07:00')), [['Yoga', false], ['Despertar', true]])
  assert.deepEqual(await both('despiértame mañana a las 7 y recuérdame la pastilla a las 9', make('create_reminder', 'Despertar', '07:00'), make('create_reminder', 'Tomar la pastilla', '09:00')), [['Despertar', true], ['Tomar la pastilla', false]])
  assert.deepEqual(await both('ponme alarmas mañana a las 7 y a las 7 y cuarto', make('create_reminder', 'Alarma', '07:00'), make('create_reminder', 'Alarma', '07:15')), [['Alarma', true], ['Alarma', true]])
  for (const [message, title] of [['recuérdame mañana a las 7 comprar una alarma', 'Comprar una alarma'], ['avísame mañana a las 7 sin alarma del dentista', 'Dentista'], ['acuérdame de poner la alarma mañana a las 7', 'Poner la alarma']])
    assert.equal((await send(message, make('create_reminder', title, '07:00'))).actions.some(({ event }) => event?.alarm), false, message)
  // «Siesta de 4 a 5, despiértame»: la siesta y el despertar.
  assert.deepEqual(saved(await send('siesta mañana de 4 a 5, despiértame', make('create_event', 'Siesta', '16:00'))), [['Siesta', MIE, '4:00 PM', false], ['Despertar', MIE, '5:00 PM', true]])
})

test('«mejor a las 6 y media» corre la alarma que ya estaba, con cualquiera de las formas en que la IA lo escriba', async () => {
  const events = [wake('des', '7:00 AM'), dentist]
  for (const message of ['mejor despiértame a las 6 y media', 'cambia la alarma a las 6 y media', 'despiértame a las 6 y media, no a las 7', 'la alarma ponla a las 6 y media', 'despiértame media hora antes'])
    for (const plan of [move('des', '06:30'), make('create_reminder', 'Despertar', '06:30'), make('create_reminder', 'Alarma', '06:30', MIE, { alert: 'alarm' }), [drop('des'), make('create_reminder', 'Despertar', '06:30')]]) {
      const out = await send(message, plan, events)
      assert.deepEqual([saved(out), out.proposed_actions.length], [[['des', { time: '6:30 AM' }]], 0], message)
    }
  assert.deepEqual(saved(await send('mañana quiero dormir hasta las 9', move('des', '09:00'), events)), [['des', { time: '9:00 AM' }]])
  // Otra más: se suma, y se cuenta la que ya sonaba.
  const more = await send('despiértame también a las 7 y 10', make('create_reminder', 'Despertar', '07:10'), events)
  assert.deepEqual([saved(more), more.follow_up_question], [[['Despertar', MIE, '7:10 AM', true]], 'También suena «Despertar» a las 07:00.'])
  for (const message of ['ya no me despiertes mañana', 'quita la alarma', 'mañana sin alarma']) assert.deepEqual((await send(message, drop('des'), events)).proposed_actions.map(({ type, id }) => [type, id]), [['delete_event', 'des']], message)
})

test('con dos alarmas, se quitan o se corren las dos, o se pregunta cuál', async () => {
  const events = [wake('uno', '7:00 AM'), wake('dos', '7:15 AM')], asks = 'Mañana tienes alarmas a las 07:00 y a las 07:15. ¿Cuál quito?'
  for (const message of ['quita las alarmas de mañana', 'ya no me despiertes mañana']) assert.deepEqual((await send(message, drop('uno'), events)).proposed_actions.map(({ id }) => id), ['uno', 'dos'], message)
  assert.deepEqual(saved(await send('despiértame media hora más tarde', move('uno', '07:30'), events)), [['uno', { time: '7:30 AM' }], ['dos', { time: '7:45 AM' }]])
  const out = await send('quita la alarma', drop('uno'), events)
  assert.deepEqual([out.calls, out.actions.length + out.proposed_actions.length, out.reply], [1, 0, asks])
  const history = [['user', 'quita la alarma'], ['assistant', asks]].map(([role, content], i) => ({ role, content, at: night - (2 - i) * 60_000 }))
  for (const [answer, id] of [['la de las 7 y cuarto', 'dos'], ['la segunda', 'dos'], ['7 y cuarto', 'dos'], ['la de las 7', 'uno'], ['la más temprano', 'uno']]) assert.deepEqual((await send(answer, drop(id), events, { history })).proposed_actions.map(({ id }) => id), [id], answer)
  // «Cambia la alarma a las 8» → «la de las 7», y la IA pone otra: es esa, a las 8.
  const change = [['user', 'cambia la alarma a las 8'], ['assistant', 'Mañana tienes alarmas a las 07:00 y a las 07:15. ¿Cuál cambio?']].map(([role, content], i) => ({ role, content, at: night - (2 - i) * 60_000 }))
  assert.deepEqual(saved(await send('la de las 7', make('create_reminder', 'Despertar', '08:00'), events, { history: change })), [['uno', { time: '8:00 AM' }]])
})

test('pasada la medianoche, «mañana a las 7» es la de unas horas más, y queda puesta', async () => {
  const clientNow = Date.parse('2026-12-30T00:30:00-03:00')
  for (const dateISO of [MIE, JUE]) {
    const out = await send('despiértame mañana a las 7', make('create_reminder', 'Despertar', '07:00', dateISO, { sourceText: 'despiértame hoy a las 7' }), [], { clientNow })
    assert.deepEqual([saved(out), out.proposed_actions.length, out.follow_up_question], [[['Despertar', MIE, '7:00 AM', true]], 0, 'Ya es miércoles 30, así que quedó para hoy. Si era para el jueves, dime.'])
  }
})

test('qué pide una alarma, qué la quita y qué la cambia', () => {
  for (const said of ['despiértame a las 7', 'ponme alarma', 'alarma el jueves a las 9', 'necesito despertarme temprano', 'no me quiero quedar dormido', 'ponle alarma al dentista', 'me puedes despertar a las 6', 'tengo que levantarme a las 6']) assert.equal(wantsAlarm(said), true, said)
  for (const said of ['sin alarma', 'quita la alarma', 'no me despiertes', 'la alarma sonó tarde', 'tengo que poner la alarma', 'avísame a las 7', 'el despertador no sirve', 'no quiero levantarme antes de las 9', 'simulacro con la alarma de incendios a las 10']) assert.equal(wantsAlarm(said), false, said)
  assert.equal(dropsAlarm('quita la alarma del dentista'), true)
  for (const said of ['mejor a las 8', 'cambia la alarma a las 8', 'no a las 7, a las 8']) assert.equal(changesAlarm(said, 420, 480), true, said)
  for (const said of ['otra a las 8', 'ponme una alarma a las 8', 'despiértame a las 8 también', 'despiértame dos horas antes del vuelo']) assert.equal(changesAlarm(said, 420, 480), false, said)
})
