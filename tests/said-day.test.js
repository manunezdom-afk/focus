import test from 'node:test'
import assert from 'node:assert/strict'
import { saysDate, withoutDayOf } from '../api/_lib/saidDay.js'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), HOY = '2026-12-29', MAN = '2026-12-30'
const events = [{ id: 'den', title: 'Dentista', date: '2027-01-05', time: '11:00 AM', section: 'focus' }, { id: 'ana', title: 'Reunión con Ana', date: '2027-01-07', time: '3:00 PM', section: 'focus' }, { id: 'cena', title: 'Cena de cumpleaños', date: '2027-01-14', time: '8:00 PM', section: 'evening' }, { id: 'tal', title: 'Taller de cerámica', date: '2027-01-08', time: '6:00 PM', section: 'evening' }]
const talk = (message, action, tasks, history = []) => ask(message, wirePlan([wireAction({ title: '', sourceText: message, ...action })], { userConfirmationText: 'Listo.' }), { clientNow, events, tasks, history, repeats: true, late: true, iosBuild: 122 })

test('una tarea pasa a la fecha que se dijo, dicha como sea, sin pensarlo dos veces ni pedir que se aplique', async () => {
  for (const date of [null, HOY]) for (const [message, day, time] of [['el vestido déjalo para el 21 de enero', '2027-01-21'], ['necesito comprar un vestido el 21 de enero, ¿me lo agendái?', '2027-01-21'], ['lo del vestido para el 21', '2027-01-21'], ['comprar el vestido el 21/1', '2027-01-21'],
    ['comprar el vestido mejor déjalo el mismo día del dentista, tipo 4 si se puede', '2027-01-05', '16:00'], ['lo del vestido para el día de la reunión con Ana', '2027-01-07'], ['lo del vestido déjalo un día antes de la cena de cumpleaños', '2027-01-13'], ['lo del vestido para el día siguiente del dentista', '2027-01-06'],
    ['lo del vestido déjamelo para la otra semana', '2027-01-04'], ['lo del vestido en dos semanas más', '2027-01-12'], ['lo del vestido para fin de mes', '2027-01-31'], ['lo del vestido antes del 21', '2027-01-20'], ['¿me pasái lo del vestido pal martes?', '2027-01-05']]) {
    const out = await talk(message, { type: 'edit_task', targetTaskId: 'ves', dateISO: day, ...(time ? { time } : {}) }, [{ id: 'ves', label: 'Comprar un vestido', date, done: false }])
    assert.deepEqual([out.calls, out.actions[0]?.updates], [1, { date: day, ...(time ? { time } : {}) }], message)
  }
})

test('una actividad, igual; y «el día del dentista» dice cuándo, no cuál', async () => {
  for (const [message, day, time] of [['el taller pásalo al 21 de enero', '2027-01-21'], ['el taller de cerámica quedó para el 21', '2027-01-21'], ['mueve el taller al día 21', '2027-01-21'], ['pasa el taller al día del dentista', '2027-01-05'], ['el taller de cerámica es el mismo día de la reunión con Ana', '2027-01-07'],
    ['el taller al día siguiente del dentista', '2027-01-06'], ['pasa el taller para la otra semana', '2027-01-15'], ['el taller corre una semana', '2027-01-15'], ['el taller de cerámica déjalo el mismo día del dentista pero más tarde, tipo 4', '2027-01-05', '16:00']]) {
    const out = await talk(message, { type: 'edit_event', targetEventId: 'tal', dateISO: day, ...(time ? { time } : {}) }, [])
    assert.deepEqual([out.calls, out.actions[0]?.id, out.actions[0]?.updates.date], [1, 'tal', day], message)
  }
  assert.equal(withoutDayOf('cambié el turno de noche del jueves 31, déjamelo'), 'cambié el turno de noche del jueves 31, déjamelo')
  assert.equal(withoutDayOf('pasa el taller al día del dentista').trim(), 'pasa el taller al')
})

test('una fecha que nadie dijo sigue en duda', async () => {
  for (const [message, day] of [['lo del vestido déjalo para otro día', '2027-01-20'], ['comprar el vestido', '2027-01-20'], ['lo del vestido para el día del dentista', '2027-01-20'], ['lo del vestido para la otra semana, el 6', '2027-01-07']])
    assert.equal(saysDate(message, day, { context: { todayISO: HOY }, events, history: [], from: null }), false, message)
  const out = await talk('pasa el taller al día del dentista', { type: 'edit_event', targetEventId: 'tal', dateISO: '2027-01-20' }, [])
  assert.equal(out.calls, 2); assert.deepEqual(out.actions, [])
})

test('«Déjalo para después», de algo con día: pregunta para cuándo, con su nombre', async () => {
  const out = await talk('lo del vestido déjamelo pa después', { type: 'edit_task', targetTaskId: 'ves' }, [{ id: 'ves', label: 'Comprar un vestido', date: MAN, done: false }])
  assert.equal(out.reply, '¿Para qué día dejo «Comprar un vestido»?')
})

test('lo que era para hoy y se agenda para mañana no se queda en hoy', async () => {
  const text = 'anótame comprar arroz mañana miércoles a las 11', rice = { id: 'arroz', label: 'Comprar arroz', date: HOY, done: false }
  const out = await ask(text, wirePlan([wireAction({ type: 'create_event', title: 'Comprar arroz', dateISO: MAN, time: '11:00', sourceText: text })]), { clientNow, events, tasks: [rice], history: [], repeats: true, late: true, iosBuild: 122 })
  assert.deepEqual(out.actions.map(action => [action.type, action.id || action.event.title, action.updates?.date || action.event?.date]), [['add_event', 'Comprar arroz', MAN], ['edit_task', 'arroz', MAN]])
  const again = await ask(`${text}, otra vez`, wirePlan([wireAction({ type: 'create_event', title: 'Comprar arroz', dateISO: MAN, time: '11:00', sourceText: text })]), { clientNow, events, tasks: [rice], history: [], repeats: true, late: true, iosBuild: 122 })
  assert.deepEqual(again.actions.map(action => action.type), ['add_event'])
})

test('«Quedó sin lugar, déjalo pendiente»: lo que falta saber es dónde', async () => {
  for (const [message, want] of [['la reunión con Ana quedó sin lugar, déjalo pendiente por ahora', 'Cuando sepas dónde es, dímelo.'], ['el taller de cerámica déjalo pendiente nomás', 'Cuando sepas la nueva hora, dímela.']]) {
    const out = await talk(message, { type: 'edit_event', targetEventId: /Ana/.test(message) ? 'ana' : 'tal' }, [])
    assert.deepEqual(out.actions, []); assert.ok(out.reply.startsWith('Queda como está: «') && out.reply.endsWith(want), out.reply)
  }
})
