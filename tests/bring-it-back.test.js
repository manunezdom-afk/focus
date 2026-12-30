// «Devuélvela», después de borrar algo: vuelve con el día y la hora que dice el recibo. Terminaba en «No me quedó claro qué cambiar».
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const HOY = '2026-12-29', MAN = '2026-12-30', JUE = '2026-12-31', VIE = '2027-01-01', SAB = '2027-01-02', clientNow = Date.parse(`${HOY}T15:00:00-03:00`)
const at = (id, title, date, time, endTime) => ({ id, title, date, time, startTime: time, ...(endTime ? { endTime } : {}) })
const events = [at('yoga', 'Yoga', HOY, '7:00 PM', '8:00 PM'), at('dentista', 'Dentista', '2027-01-05', '11:00 AM'), at('otra', 'Natación', SAB, '10:00 AM')], tasks = [{ id: 'informe', label: 'Mandar el informe', date: JUE, done: false }]
const talk = (message, receipt, { plan = [], more = {}, build = 124 } = {}) => ask(message, wirePlan(plan.map(action => wireAction({ durationMinutes: 0, sourceText: message, ...action })), { mode: plan.length ? 'chat_with_action' : 'chat_only', userConfirmationText: 'Entendido.' }), {
  clientNow, events, tasks, iosBuild: build, repeats: true, late: true, alarms: true, alerts: { on: true, standard: [10, 0] },
  history: [{ role: 'user', content: 'cancela la natación', at: clientNow - 60_000 }, ...[receipt].flat().map((content, index) => ({ role: 'assistant', content, at: clientNow - 50_000 + index * 1_000 }))], ...more,
})
const show = ({ actions, proposed_actions }) => [...actions, ...proposed_actions].map(action => action.event ? [action.event.title, action.event.date, action.event.time, action.event.endTime ?? null, ...(action.event.alarm ? ['alarma'] : [])]
  : action.task ? [`tarea ${action.task.label}`, action.task.date ?? null, action.task.time ?? null] : [action.type, action.id])
const JUEVES = 'Eliminé «Natación» del jueves 31 a las 17:00.', NATACION = ['Natación', JUE, '5:00 PM', null]

test('lo que se acaba de borrar vuelve con su día y su hora, de una vez y se diga como se diga', async () => {
  for (const message of ['devuélvela', 'no, devuélvela', 'ponla de nuevo', 'vuelve a ponerla', 'no la borres', 'no, déjala', 'déjala como estaba', 'recupérala', 'deshaz eso', 'me arrepentí', 'no quería borrarla', 'me equivoqué, devuélvela', 'era broma, déjala',
    '¿la puedes devolver?', 'devuélveme la natación', 'no quería borrar la natación', '¿me devuelves la natación?', 'la quiero de vuelta']) {
    const out = await talk(message, JUEVES)
    assert.deepEqual([out.calls, out.proposed_actions.length, show(out)], [1, 0, [NATACION]], message)
  }
})

test('vuelve entero: hasta qué hora, su alarma, una tarea con hora y varias a la vez', async () => {
  for (const [receipt, want] of [
    ['Eliminé «Natación» de mañana de 17:00 a 18:30.', [['Natación', MAN, '5:00 PM', '6:30 PM']]], ['Eliminé «Despertar» de mañana a las 7:00, con su alarma.', [['Despertar', MAN, '7:00 AM', null, 'alarma']]],
    ['Eliminé «Ensayo» del jueves 31 de 20:00 a 22:00, con su alarma.', [['Ensayo', JUE, '8:00 PM', '10:00 PM', 'alarma']]], ['Eliminé la tarea «Comprar flores» del jueves 31.', [['tarea Comprar flores', JUE, null]]],
    ['Eliminé la tarea «Comprar flores» de mañana a las 18:00.', [['tarea Comprar flores', MAN, '6:00 PM']]], ['Eliminé la tarea «Comprar pan».', [['tarea Comprar pan', null, null]]],
    ['Listo. Hice 2 cambios.\n• Eliminé «Natación» del jueves 31 a las 17:00\n• Eliminé «Pilates» de hoy a las 20:00', [NATACION, ['Pilates', HOY, '8:00 PM', null]]],
    // Uno del calendario del iPhone: la app agrega de dónde no lo borró.
    [[JUEVES, 'Lo quité de Focus: en Google sigue.'], [NATACION]],
  ]) {
    const out = await talk(want.length > 1 ? 'devuélvelas' : 'devuélvela', receipt)
    assert.deepEqual([out.calls, out.proposed_actions.length, show(out)], [1, 0, want], [receipt].flat()[0])
  }
})

test('algo que se repetía vuelve con sus días, su hora, desde cuándo y hasta cuándo', async () => {
  for (const [text, rule, [date, time, endTime = null, alarm]] of [
    ['todos los lunes a las 19:00, desde el lunes 4', { pattern: 'weekly', weekday: 1, weekdays: [1] }, ['2027-01-04', '7:00 PM']], ['de lunes a viernes a las 7:00, desde mañana, con su alarma', { pattern: 'weekdays' }, [MAN, '7:00 AM', null, true]],
    ['los martes y jueves de 19:00 a 20:30, desde el jueves 31', { pattern: 'weekly', weekdays: [2, 4] }, [JUE, '7:00 PM', '8:30 PM']], ['cada 3 días a las 21:00, desde el viernes 1 hasta el 10 de febrero', { pattern: 'days', interval: 3, until: '2027-02-10' }, [VIE, '9:00 PM']],
    ['los lunes, semana por medio a las 19:00, desde el lunes 4', { pattern: 'weekly', interval: 2, weekday: 1, weekdays: [1] }, ['2027-01-04', '7:00 PM']], ['el 5 de cada mes a las 10:00, desde el martes 5 de enero', { pattern: 'monthly', monthDay: 5 }, ['2027-01-05', '10:00 AM']],
  ]) for (const message of ['devuélvelas', 'no, déjalas', 'devuélveme el pilates', 'me arrepentí']) {
    const { calls, actions: [action, ...more], proposed_actions } = await talk(message, `«Pilates» ya no se repite: borré las que venían (${text}).`)
    assert.deepEqual([calls, more, proposed_actions, action?.type], [1, [], [], 'add_recurring_event'], `${message} · ${text}`)
    assert.deepEqual([action.recurrence, action.event.title, action.event.date, action.event.time, action.event.endTime, action.event.alarm], [{ ...rule, startDate: date }, 'Pilates', date, time, endTime, alarm], text)
  }
  // Antes de la build 124 el recibo no decía cuáles eran.
  assert.equal((await talk('devuélvelas', '«Pilates» ya no se repite: borré las que venían.', { build: 123 })).reply, '«Pilates» ya no está guardado. Dime qué día y a qué hora era, y lo anoto de nuevo.')
})

test('borrado antes de la medianoche y devuelto después: el día que era', async () => {
  const sent = Date.parse(`${HOY}T23:58:00-03:00`)
  const out = await talk('devuélvela', '', { more: { clientNow: sent + 180_000, history: [{ role: 'user', content: 'cancela la natación', at: sent - 10_000 }, { role: 'assistant', content: 'Eliminé «Natación» de mañana a las 17:00.', at: sent }] } })
  assert.deepEqual(show(out), [['Natación', MAN, '5:00 PM', null]])
})

test('si era otra, se borra esa y vuelve la primera; y con un cambio, se muestra antes', async () => {
  const borra = targetEventId => ({ type: 'delete_event', targetEventId, title: 'Yoga' }), nueva = (dateISO, time) => ({ type: 'create_event', title: 'Natación', dateISO, time })
  for (const [message, plan, want] of [
    ['no, era el yoga', [borra('yoga')], [['delete_event', 'yoga'], NATACION]], ['me equivoqué, era el yoga', [borra('yoga')], [['delete_event', 'yoga'], NATACION]],
    ['ponla de nuevo pero a las 6', [nueva(JUE, '18:00')], [['Natación', JUE, '6:00 PM', null]]], ['devuélvela, pero para el viernes', [nueva(VIE, '17:00')], [['Natación', VIE, '5:00 PM', null]]],
  ]) {
    const out = await talk(message, JUEVES, { plan })
    assert.equal(out.actions.length, 0, message)
    assert.deepEqual(show(out).sort(), want.sort(), message)
  }
})

test('lo que no lo pide no la trae de vuelta', async () => {
  for (const message of ['gracias', 'ok', 'perfecto', 'no', 'no, gracias', 'déjala así', 'así está bien', '¿a qué hora era?', 'no me gusta la natación']) {
    const out = await talk(message, JUEVES)
    assert.deepEqual([out.calls, show(out)], [1, []], message)
  }
})

test('una app que todavía no dice cuándo era: se pregunta, y una tarea vuelve igual', async () => {
  const event = await talk('devuélvela', 'Eliminé «Natación».', { build: 123, more: { events: events.slice(0, 2) } })
  assert.deepEqual([show(event), event.reply], [[], '«Natación» ya no está guardado. Dime qué día y a qué hora era, y lo anoto de nuevo.'])
  const task = await talk('devuélvela', 'Eliminé la tarea «Comprar pan».', { build: 123 })
  assert.deepEqual([show(task), task.follow_up_question], [[['tarea Comprar pan', null, null]], 'Si tenía fecha, dímela y se la pongo.'])
})

test('«¿la borraste?» justo después es sí, y dice cuál queda con ese nombre', async () => {
  assert.equal((await talk('¿la borraste?', JUEVES)).reply, 'Sí. Queda otra: «Natación» el sábado 2 a las 10:00. Entendido.')
  assert.equal((await talk('¿la borraste?', [JUEVES, 'Listo, lo dejé como estaba.'])).reply, 'No: «Natación» sigue en tu agenda el sábado 2 a las 10:00. Entendido.')
})
