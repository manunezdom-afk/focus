// Focus ya guardó algo («Listo, …») y la persona lo corrige, pide otra igual o agrega un pedido más, sin nombrarlo de nuevo.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), HOY = '2026-12-29', MANANA = '2026-12-30', JUEVES = '2026-12-31', VIERNES = '2027-01-01'
const cena = { id: 'cena', title: 'Cena con Pía', date: '2027-01-02', time: '8:30 PM', section: 'evening' }, ensayo = { id: 'ensayo', title: 'Ensayo', date: MANANA, time: '7:00 PM', section: 'evening' }
const dentist = { id: 'nue', title: 'Dentista', date: MANANA, time: '5:00 PM', section: 'focus' }, saved = 'Listo, «Dentista» quedó mañana a las 17:00. Te aviso 10 minutos antes y a la hora.'
async function after([request, receipt], message, actions, { events = [cena, ensayo, dentist], tasks = [], ids = ['nue'] } = {}) {
  const history = [['user', request], ['assistant', receipt]].map(([role, content], i) => ({ role, content, at: clientNow - (2 - i) * 40000 }))
  const out = await ask(message, wirePlan(actions.map(action => wireAction({ sourceText: message, title: '', durationMinutes: 0, ...action })), { userConfirmationText: 'Listo.' }), { clientNow, events, tasks, history, discussedEventIds: ids, repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 122 })
  const text = `«${message}»: ${JSON.stringify([out.actions, out.proposed_actions, out.reply, out.follow_up_question])}`
  assert.equal(out.calls, 1, `pensado dos veces ${text}`)
  return { ...out, text }
}
const edit = (id, rest) => ({ type: 'edit_event', targetEventId: id, ...rest })

test('corregir lo recién guardado, sin nombrarlo: a la primera y sin pedir que lo aplique', async () => {
  const cases = [
    [['no, a las 6', 'mejor a las 6', 'mejor 6', '6 mejor', 'no, 6', 'era a las 6', 'perdón, es a las 6', 'una hora más tarde mejor', 'no a las 5, a las 6'], { time: '18:00' }, { time: '6:00 PM' }],
    [['no, el jueves', 'mejor el jueves', 'es el jueves', 'no mañana, el jueves', 'mejor el 31', 'es pasado mañana, no mañana'], { dateISO: JUEVES }, { date: JUEVES }],
    [['es hoy, no mañana', 'no, hoy', 'era hoy'], { dateISO: HOY }, { date: HOY }],
    [['son dos horas', 'que sean dos horas', 'dura dos horas', 'hasta las 7'], { durationMinutes: 120 }, { endTime: '7:00 PM' }],
    [['avísame una hora antes', 'ponle aviso una hora antes'], { reminderOffsetMinutes: 60 }, { reminderOffsets: [60] }]]
  for (const [phrases, change, updates] of cases) for (const phrase of phrases) {
    const out = await after(['agéndame dentista mañana a las 5', saved], phrase, [edit('nue', change)])
    assert.equal(out.actions.length, 1, out.text)
    assert.equal(out.actions[0].id, 'nue', out.text)
    assert.deepEqual(out.actions[0].updates, updates, out.text)
  }
})
test('«otra a las 8», «lo mismo el viernes», «repítelo»: otra igual, y la primera queda', async () => {
  const again = ['otra a las 8', 'y otra a las 8', 'ponme otra a las 8', 'una más a las 8', 'y también a las 8'], other = ['otra el viernes', 'y otra el viernes', 'lo mismo el viernes', 'repítelo el viernes', 'duplícalo para el viernes', 'agéndame otra el viernes']
  for (const phrase of [...again, ...other]) {
    const later = again.includes(phrase), out = await after(['agéndame dentista mañana a las 5', saved], phrase, [{ type: 'create_event', title: 'Dentista', dateISO: later ? MANANA : VIERNES, time: later ? '20:00' : '17:00' }])
    assert.deepEqual(out.actions.map(action => [action.type, action.event?.title, action.event?.date, action.event?.time]), [['add_event', 'Dentista', later ? MANANA : VIERNES, later ? '8:00 PM' : '5:00 PM']], out.text)
  }
  const alarm = { id: 'nue', title: 'Despertar', date: MANANA, time: '7:00 AM', section: 'morning', alarm: true, reminder: true, reminderOffsets: [0] }
  const out = await after(['despiértame mañana a las 7', 'Listo, «Despertar» quedó mañana a las 07:00. Suena como alarma, aunque el iPhone esté en silencio.'], 'ponme otra a las 7 y 10', [{ type: 'create_reminder', title: 'Despertar', dateISO: MANANA, time: '07:10', alert: 'alarm' }], { events: [alarm, cena] })
  assert.deepEqual([out.actions.length, out.actions[0]?.event?.time, out.actions[0]?.event?.alarm], [1, '7:10 AM', true], out.text)
  // Sin decir «otra», dos iguales el mismo día se muestran antes, como siempre.
  const twin = await after(['hola', '¡Hola!'], 'mañana tengo dentista a las 8 de la noche', [{ type: 'create_event', title: 'Dentista', dateISO: MANANA, time: '20:00' }], { ids: [] })
  assert.equal(twin.proposed_actions.length, 1, twin.text)
})
test('de varias recién guardadas: «el segundo», «ambos», «ninguno»', async () => {
  const events = [{ id: 'd1', title: 'Dentista', date: MANANA, time: '10:00 AM', section: 'focus' }, { id: 'd2', title: 'Almuerzo con Leo', date: MANANA, time: '1:00 PM', section: 'focus' }, cena, ensayo], receipt = ['mañana dentista a las 10 y almuerzo con Leo a la 1', 'Listo. Te dejé 2 eventos para mañana.\n• Dentista — 10:00\n• Almuerzo con Leo — 13:00']
  const same = async (message, actions, want) => { const out = await after(receipt, message, actions, { events, ids: ['d1', 'd2'] }); assert.deepEqual(out.actions.map(action => [action.id, action.updates]), want, out.text) }
  await same('el segundo es a las 2', [edit('d2', { time: '14:00' })], [['d2', { time: '2:00 PM' }]])
  await same('el primero a las 11', [edit('d1', { time: '11:00' })], [['d1', { time: '11:00 AM' }]])
  await same('avísame una hora antes del segundo', [edit('d2', { reminderOffsetMinutes: 60 })], [['d2', { reminderOffsets: [60] }]])
  for (const message of ['ambos una hora más tarde', 'todo una hora más tarde', 'córrelos una hora']) await same(message, [edit('d1', { time: '11:00' }), edit('d2', { time: '14:00' })], [['d1', { time: '11:00 AM' }], ['d2', { time: '2:00 PM' }]])
  await same('el almuerzo es con Fran, no con Leo', [edit('d2', { title: 'Almuerzo con Fran' })], [['d2', { title: 'Almuerzo con Fran' }]])
  const none = await after(receipt, 'ninguno va', [{ type: 'delete_event', targetEventId: 'd1' }, { type: 'delete_event', targetEventId: 'd2' }], { events, ids: ['d1', 'd2'] })
  assert.deepEqual(none.proposed_actions.map(action => [action.type, action.id]), [['delete_event', 'd1'], ['delete_event', 'd2']], none.text)
})
test('recién guardado como algo que se repite: «solo este martes», «son los martes y jueves», «parte la próxima semana»', async () => {
  const events = [HOY, '2027-01-05', '2027-01-12', '2027-01-19', '2027-01-26'].map((date, i) => ({ id: `y${i}`, title: 'Yoga', date, time: '7:00 PM', section: 'evening', repeats: 'todos los martes, hasta que me digas que pare' })).concat(cena)
  const receipt = ['yoga los martes a las 7', 'Listo. Te dejé «Yoga» todos los martes a las 19:00, hasta que me digas que pare.'], ids = ['y0']
  for (const message of ['solo este martes', 'que no se repita', 'no se repite', 'solo una vez', 'era solo el de hoy', 'no es todos los martes, solo este']) {
    const out = await after(receipt, message, [edit('y0', {})], { events, ids })
    assert.deepEqual(out.actions.map(action => [action.id, action.scope, action.until]), [['y0', 'series', HOY]], out.text)
    assert.equal(out.follow_up_question, 'Así queda solo el de hoy.')
  }
  const later = await after(receipt, 'solo el martes 12', [edit('y2', {})], { events, ids })
  assert.deepEqual([...later.actions, ...later.proposed_actions].map(action => [action.type, action.id, action.until]), [['delete_event', 'y0', undefined], ['delete_event', 'y1', undefined], ['edit_event', 'y2', '2027-01-12']], later.text)
  // La IA a veces anota el jueves aparte: es la misma, con sus dos días.
  for (const message of ['son los martes y jueves', 'martes y jueves']) {
    const out = await after(receipt, message, [{ type: 'create_event', title: 'Yoga', dateISO: JUEVES, time: '19:00' }], { events, ids })
    assert.deepEqual(out.actions.map(action => [action.type, action.id, action.scope, action.recurrence?.weekdays]), [['edit_event', 'y0', 'series', [2, 4]]], out.text)
  }
  const more = await after(receipt, 'también los jueves', [{ type: 'create_event', title: 'Yoga', dateISO: JUEVES, time: '19:00' }], { events, ids })
  assert.deepEqual(more.actions.map(action => [action.type, action.recurrence?.weekdays]), [['add_recurring_event', [4]]], more.text)
  const starts = await after(receipt, 'parte la próxima semana', [edit('y0', { dateISO: '2027-01-05' })], { events, ids })
  assert.match(starts.follow_up_question, /parte el martes 5/, starts.text)
})
test('la corrección y otro pedido en el mismo mensaje: las dos cosas, aunque la IA cite la frase entera', async () => {
  const pan = { id: 'pan', label: 'Comprar pan', date: HOY, done: false, priority: 'Media' }
  for (const [first, change, updates] of [['no, a las 6', { time: '18:00' }, { time: '6:00 PM' }], ['mejor 6', { time: '18:00' }, { time: '6:00 PM' }], ['es el jueves', { dateISO: JUEVES }, { date: JUEVES }], ['avísame una hora antes', { reminderOffsetMinutes: 60 }, { reminderOffsets: [60] }], ['son dos horas', { durationMinutes: 120 }, { endTime: '7:00 PM' }]])
    for (const [more, action, check] of [['recuérdame a las 6 llamar a mi hermana', { type: 'create_reminder', title: 'Llamar a mi hermana', dateISO: HOY, time: '18:00' }, made => [made.event?.date, made.event?.time]], ['ya compré el pan', { type: 'complete_task', targetTaskId: 'pan', done: true }, made => [made.type, made.id]], ['el ensayo es a las 8', edit('ensayo', { time: '20:00' }), made => [made.id, made.updates.time]]])
      for (const whole of [false, true]) for (const link of [', y ', '. ']) {
        const message = `${first}${link}${more}`, out = await after(['agéndame dentista mañana a las 5', saved], message, [{ ...edit('nue', change), sourceText: whole ? message : first }, { ...action, sourceText: whole ? message : more }], { tasks: [pan] })
        assert.equal(out.actions.length, 2, out.text)
        assert.deepEqual([out.actions[0].id, out.actions[0].updates], ['nue', updates], out.text)
        assert.deepEqual(check(out.actions[1]), check({ event: { date: HOY, time: '6:00 PM' }, type: 'complete_task', id: action.targetTaskId || action.targetEventId, updates: { time: '8:00 PM' } }), out.text)
      }
})
