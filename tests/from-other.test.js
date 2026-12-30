// «Pasa la natación para después del dentista»: la IA entendía el martes a las 12, y Focus cambiaba la hora y la dejaba el jueves, porque
// la frase no nombra un día. Con «agenda pilates después del dentista» preguntaba la hora, y con «a la misma hora que el yoga», cuál de las dos.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { fromOther } from '../api/_lib/fromOther.js'
import { saysOtherDay } from '../api/_lib/saidDay.js'

// Martes 29 de diciembre a las 15:00.
const clientNow = Date.parse('2026-12-29T15:00:00-03:00'), HOY = '2026-12-29', MANANA = '2026-12-30', JUEVES = '2026-12-31', SABADO = '2027-01-02', LUNES = '2027-01-04', MARTES = '2027-01-05'
const event = (id, title, date, startTime, endTime = null) => ({ id, title, date, time: startTime, startTime, ...(endTime ? { endTime } : {}), section: 'focus' })
const agenda = [event('nat', 'Natación', JUEVES, '5:00 PM', '6:00 PM'), event('yoga', 'Yoga', MANANA, '7:00 PM', '8:00 PM'), event('den', 'Dentista', MARTES, '11:00 AM', '12:00 PM'), event('cena', 'Cena con Pía', SABADO, '9:00 PM', '11:00 PM')]
const cambia = (id, rest) => ({ type: 'edit_event', targetEventId: id, title: '', durationMinutes: 0, ...rest }), nueva = (title, rest) => ({ type: 'create_event', title, durationMinutes: 60, ...rest })
async function say(message, actions, { mode = 'chat_with_action', ...extra } = {}) {
  const out = await ask(message, wirePlan([actions].flat().map(action => wireAction({ sourceText: message, ...action })), { mode }), { clientNow, events: agenda, tasks: [], iosBuild: 123, repeats: true, late: true, alarms: true, alerts: true, ...extra })
  const clean = list => list.map(({ event: made, id, updates, task, recurrence }) => made ? [made.title, made.date, made.time, ...(recurrence ? ['se repite'] : [])] : task ? [task.label, task.date] : [id, ...['date', 'time', 'endTime'].filter(key => updates[key]).map(key => updates[key])])
  return { calls: out.calls, does: clean(out.actions), asks: clean(out.proposed_actions), says: [out.reply, out.follow_up_question].filter(Boolean).join(' '), out }
}
const recien = [{ role: 'user', content: 'agenda natación el jueves a las 5', at: clientNow - 60000 }, { role: 'assistant', content: 'Listo, «Natación» quedó el jueves 31 a las 17:00.', at: clientNow - 50000 }]

test('«para después del dentista»: cambian el día y la hora, a la primera', async () => {
  for (const [when, dateISO, time, at] of [
    ['para después del dentista', MARTES, '12:00', '12:00 PM'], ['para cuando termine el dentista', MARTES, '12:00', '12:00 PM'], ['para antes de la cena con Pía', SABADO, '20:00', '8:00 PM'], ['justo después de la cena', SABADO, '23:00', '11:00 PM'],
    ['para una hora antes del dentista', MARTES, '10:00', '10:00 AM'], ['para media hora después del yoga', MANANA, '20:30', '8:30 PM'], ['para después de ir al dentista', MARTES, '12:30', '12:30 PM'],
  ]) for (const [message, extra] of [[`pasa la natación ${when}`, {}], [`pásala ${when}`, { history: recien }]]) {
    const { calls, does } = await say(message, cambia('nat', { dateISO, time }), extra)
    assert.deepEqual([calls, does], [1, [['nat', dateISO, at]]], message)
  }
  // La IA a veces trae la hora y se come el día: es el del dentista.
  assert.deepEqual((await say('pasa la natación para después del dentista', cambia('nat', { time: '12:00' }))).does, [['nat', MARTES, '12:00 PM']])
  for (const [message, action, got] of [
    ['agenda pilates después del dentista', nueva('Pilates', { dateISO: MARTES, time: '12:00' }), ['Pilates', MARTES, '12:00 PM']], ['agenda pilates antes de la cena', nueva('Pilates', { dateISO: SABADO, time: '19:30' }), ['Pilates', SABADO, '7:30 PM']],
    ['agenda pilates a la misma hora que el yoga', nueva('Pilates', { dateISO: MANANA, time: '19:00' }), ['Pilates', MANANA, '7:00 PM']], ['agenda pilates el mismo día del dentista a las 6', nueva('Pilates', { dateISO: MARTES, time: '18:00' }), ['Pilates', MARTES, '6:00 PM']],
    ['pasa la natación a la misma hora que el yoga', cambia('nat', { time: '19:00' }), ['nat', '7:00 PM']], ['pasa la natación para el día del dentista', cambia('nat', { dateISO: MARTES }), ['nat', MARTES]],
    ['agenda pilates después del dentista todos los martes', nueva('Pilates', { dateISO: MARTES, time: '12:00' }), ['Pilates', MARTES, '12:00 PM', 'se repite']],
  ]) { const { calls, does } = await say(message, action); assert.deepEqual([calls, does], [1, [got]], message) }
})

test('dos cosas para el mismo momento, y la semana, la tarde o la noche de otra cosa', async () => {
  const two = await say('pasa la natación y el yoga para después del dentista', [cambia('nat', { dateISO: MARTES, time: '12:00' }), cambia('yoga', { dateISO: MARTES, time: '13:00' })])
  assert.deepEqual([two.calls, two.does], [1, [['nat', MARTES, '12:00 PM'], ['yoga', MARTES, '1:00 PM']]])
  const inARow = await say('mueve la natación al sábado a las 10 y el yoga antes de la natación', [{ ...cambia('nat', { dateISO: SABADO, time: '10:00' }), sourceText: 'mueve la natación al sábado a las 10' }, { ...cambia('yoga', { dateISO: SABADO, time: '09:00' }), sourceText: 'el yoga antes de la natación' }])
  assert.deepEqual(inARow.does, [['nat', SABADO, '10:00 AM'], ['yoga', SABADO, '9:00 AM']])
  assert.deepEqual((await say('pasa la natación para la tarde de la cena', cambia('nat', { dateISO: SABADO, time: '17:00' }))).does, [['nat', SABADO, '5:00 PM']])
  assert.deepEqual((await say('pasa la natación para la noche antes del dentista', cambia('nat', { dateISO: LUNES, time: '20:00' }))).does, [['nat', LUNES, '8:00 PM']])
  // De esa semana, qué día lo eligió la IA: se muestra. Si lo dijo, se hace.
  const week = await say('pasa la natación para la semana del dentista', cambia('nat', { dateISO: LUNES })); assert.deepEqual([week.calls, week.does, week.asks], [1, [], [['nat', LUNES]]])
  assert.deepEqual((await say('agenda pilates la semana del dentista el jueves a las 6', nueva('Pilates', { dateISO: '2027-01-07', time: '18:00' }))).does, [['Pilates', '2027-01-07', '6:00 PM']])
})

test('si lo que trae la IA no calza con esa otra cosa, no se guarda solo', async () => {
  const early = await say('pasa la natación para después del dentista', cambia('nat', { dateISO: MARTES, time: '10:00' })); assert.deepEqual([early.does, early.asks], [[], [['nat', MARTES, '10:00 AM']]])
  const other = await say('agenda pilates después del dentista', nueva('Pilates', { dateISO: MARTES, time: '09:00' })); assert.deepEqual([other.does, other.asks], [[], []]); assert.match(other.says, /hora/)
  assert.deepEqual((await say('pasa la natación para después de la prueba', cambia('nat', { dateISO: MARTES, time: '12:00' }), { events: [...agenda, event('p1', 'Prueba 1', MARTES, '11:00 AM', '12:00 PM'), event('p2', 'Prueba 2', MANANA, '11:00 AM', '12:00 PM')] })).does, [['nat', MARTES, '12:00 PM']])
})

test('«después de…» que no dice cuándo no cambia nada', async () => {
  for (const [message, action, got] of [
    ['después del yoga quedo cansado, mueve la cena a las 8 y media', cambia('cena', { time: '20:30' }), [['cena', '8:30 PM']]],
    ['avísame una hora antes de la cena', cambia('cena', { reminderOffsetMinutes: 60 }), [['cena']]],
    ['pasa la natación a las 7, después del dentista no alcanzo', cambia('nat', { time: '19:00' }), [['nat', '7:00 PM']]],
  ]) assert.deepEqual((await say(message, action)).does, got, message)
  // «Avísame una hora antes de la cena» habla del aviso, y el súper sigue a las 11.
  const both = await say('el sábado voy al súper a las 11, y avísame una hora antes de la cena', [{ ...nueva('Ir al súper', { dateISO: SABADO, time: '11:00' }), sourceText: 'el sábado voy al súper a las 11' }, { ...cambia('cena', { reminderOffsetMinutes: 60 }), sourceText: 'avísame una hora antes de la cena' }])
  assert.deepEqual([both.calls, both.does, both.out.actions[1].updates.reminderOffsets], [1, [['Ir al súper', SABADO, '11:00 AM'], ['cena']], [60]])
  assert.equal(fromOther({ message: 'agenda pilates mañana a las 6', actions: [nueva('Pilates', { dateISO: MANANA, time: '18:00' })], items: agenda, context: { todayISO: HOY, currentTime24: '15:00' } }), null)
})

test('un día dicho sin nombrarlo no se pierde: se muestra el que eligió la IA', async () => {
  for (const when of ['para cuando vuelva', 'para la vuelta de las vacaciones', 'para cuando pueda', 'para más adelante', 'para mi próximo día libre', 'para otro día', 'para el primer día hábil', 'para después de las fiestas']) {
    assert.ok(saysOtherDay(when), when)
    for (const [message, change, got] of [[`pasa la natación ${when}`, { dateISO: LUNES }, ['nat', LUNES]], [`pasa la natación ${when} a las 6`, { dateISO: LUNES, time: '18:00' }, ['nat', LUNES, '6:00 PM']]]) {
      const { calls, does, asks } = await say(message, cambia('nat', change)); assert.deepEqual([calls, does, asks], [1, [], [got]], message)
    }
  }
  // Si el día se entiende solo, se hace.
  for (const [message, dateISO] of [['pasa la natación para el día siguiente', '2027-01-01'], ['pasa la natación para el día anterior', MANANA], ['pasa la natación para antes del 5', LUNES]]) assert.deepEqual((await say(message, cambia('nat', { dateISO }))).does, [['nat', dateISO]], message)
})

test('si falta para qué día, se pregunta eso, y la respuesta corta se entiende', async () => {
  const informe = { id: 'inf', label: 'Mandar el informe', date: JUEVES, done: false, priority: 'Media' }, pan = { id: 'pan', label: 'Comprar pan', date: HOY, done: false, priority: 'Media' }
  for (const [message, action, question] of [['pasa la natación para otro día', cambia('nat', {}), '¿Para qué día muevo «Natación»?'], ['posterga la natación', cambia('nat', {}), '¿Para cuándo muevo «Natación»?'], ['pasa el informe para otro día', { type: 'edit_task', targetTaskId: 'inf', title: '' }, '¿Para qué día dejo «Mandar el informe»?'], ['posterga el informe', { type: 'edit_task', targetTaskId: 'inf', title: '' }, '¿Para qué día dejo «Mandar el informe»?']]) {
    const { does, asks, says } = await say(message, action, { tasks: [informe] }); assert.deepEqual([does, asks, says], [[], [], question], message)
    const history = [{ role: 'user', content: message, at: clientNow - 60000 }, { role: 'assistant', content: question, at: clientNow - 50000 }]
    assert.deepEqual((await say('el viernes', { ...action, dateISO: '2027-01-01' }, { tasks: [informe], history })).does, [[action.targetEventId || action.targetTaskId, '2027-01-01']], message)
  }
  // De una tarea de hoy, «para otro día» la deja sin fecha, y no atrasada.
  assert.deepEqual((await say('pasa el pan para otro día', { type: 'edit_task', targetTaskId: 'pan', title: '' }, { tasks: [pan] })).out.actions.map(({ id, updates }) => [id, updates]), [['pan', { date: null }]])
})

test('un día que la IA puso de más no mueve nada', async () => {
  for (const message of ['pasa la natación a las 7, cuando vuelva del trabajo', 'mueve la natación a las 7 y avísame cuando esté cerca', 'cambia la natación a las 7 para alcanzar a llegar', 'la natación es a las 7, cuando termine como algo']) assert.deepEqual((await say(message, cambia('nat', { dateISO: HOY, time: '19:00' }))).does, [['nat', '7:00 PM']], message)
  // Nombra un día, y no para moverla: se vuelve a pensar y, si insiste, se muestra.
  const late = await say('mueve la natación a las 7, el otro día llegué tarde', cambia('nat', { dateISO: HOY, time: '19:00' })); assert.deepEqual([late.calls, late.does, late.asks], [2, [], [['nat', HOY, '7:00 PM']]])
})

test('«el primer día hábil» es un día, y no de lunes a viernes', async () => {
  for (const when of ['el primer día hábil', 'el próximo día hábil', 'un día de semana', 'en cuatro días hábiles']) assert.deepEqual((await say(`agenda pilates ${when} a las 6`, nueva('Pilates', { dateISO: LUNES, time: '18:00' }))).does, [['Pilates', LUNES, '6:00 PM']], when)
  for (const when of ['los días hábiles', 'los días de semana', 'cada día de semana', 'de lunes a viernes']) assert.equal((await say(`agenda pilates ${when} a las 6`, nueva('Pilates', { dateISO: MANANA, time: '18:00' }))).does[0]?.at(-1), 'se repite', when)
})
