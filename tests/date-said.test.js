// Al cambiar de año la IA escribe fechas de otro: «el lunes» como 2029-01-04, o el 4 de enero del año que termina. El recibo
// decía «el lunes 4» y nadie lo notaba.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { dayWords, isGone, nearestYear, settleDates } from '../api/_lib/pointedAt.js'
import { lastReceipt, lastSaid } from '../api/_lib/lastSaid.js'
import { tellsPast } from '../api/_lib/novaContract.js'

const DECEMBER = Date.parse('2026-12-28T20:05:00Z'), JANUARY = Date.parse('2027-01-02T15:00:00Z')
const all = out => [...out.actions || [], ...out.proposed_actions || []]
const dated = (sourceText, dateISO, rest = {}) => wireAction({ type: 'create_event', title: 'Dentista', dateISO, time: '08:00', sourceText, ...rest })
const say = (text, dateISO, now, extra = {}) => ask(text, wirePlan([dated(text, dateISO)]), { clientNow: now, events: [], tasks: [], history: [], ...extra })

test('sin un año dicho, la fecha es la próxima vez que llega ese día', async () => {
  for (const [now, text, wrote, want] of [
    [DECEMBER, 'el lunes a las 8 dentista', '2029-01-04', '2027-01-04'], [DECEMBER, 'dentista a las 8', '2029-01-04', '2027-01-04'],
    [DECEMBER, 'el 4 de enero a las 8 dentista', '2026-01-04', '2027-01-04'], [DECEMBER, 'el 4 de enero a las 8 dentista', '2028-01-04', '2027-01-04'],
    [DECEMBER, 'el 15 de marzo a las 8 dentista', '2026-03-15', '2027-03-15'], [DECEMBER, 'el 15 a las 8 dentista', '2026-01-15', '2027-01-15'],
    [DECEMBER, 'mañana a las 8 dentista', '2027-12-29', '2026-12-29'], [JANUARY, 'el martes a las 8 dentista', '2026-01-05', '2027-01-05'],
    [JANUARY, 'el 20 a las 8 dentista', '2026-01-20', '2027-01-20'], [JANUARY, 'el 20 a las 8 dentista', '2026-12-20', '2027-01-20'],
    [JANUARY, 'el 20 de diciembre a las 8 dentista', '2026-12-20', '2027-12-20'],
    // Lo que sí dijo se respeta.
    [DECEMBER, 'dentista el 15 de marzo de 2028 a las 8', '2028-03-15', '2028-03-15'], [DECEMBER, 'en dos años más, el 15 de marzo a las 8, dentista', '2028-03-15', '2028-03-15'],
    [DECEMBER, 'dentista el 15 de marzo del próximo año a las 8', '2027-03-15', '2027-03-15'], [DECEMBER, 'el 20 de diciembre a las 8 dentista', '2027-12-20', '2027-12-20'],
    [DECEMBER, 'ayer fui al dentista a las 8, anótalo', '2026-12-27', '2026-12-27'],
  ]) {
    const out = await say(text, wrote, now)
    assert.deepEqual([out.calls, all(out).map(action => action.event.date)], [1, [want]], `${text} · ${wrote}`)
  }
})

test('también al mover algo, en una tarea y en lo que se repite', async () => {
  const event = { id: 'e-dentista', title: 'Dentista', date: '2026-12-30', time: '10:00 AM' }, task = { id: 't-banco', label: 'Llamar al banco', done: false }
  const moved = await ask('mueve el dentista al 4 de enero', wirePlan([wireAction({ type: 'edit_event', title: '', targetEventId: 'e-dentista', dateISO: '2026-01-04', sourceText: 'mueve el dentista al 4 de enero' })]), { clientNow: DECEMBER, events: [event], tasks: [], history: [] })
  assert.deepEqual(all(moved).map(action => action.updates.date), ['2027-01-04'])
  const later = await ask('deja llamar al banco para el 4 de enero', wirePlan([wireAction({ type: 'edit_task', title: '', targetTaskId: 't-banco', dateISO: '2028-01-04', sourceText: 'deja llamar al banco para el 4 de enero' })]), { clientNow: DECEMBER, events: [], tasks: [task], history: [] })
  assert.deepEqual(all(later).map(action => action.updates.date), ['2027-01-04'])
  const text = 'regar las plantas todos los lunes a las 8', weekly = await ask(text, wirePlan([dated(text, '2029-01-04', { title: 'Regar las plantas' })]), { clientNow: DECEMBER, events: [], tasks: [], history: [], repeats: true })
  assert.deepEqual(all(weekly).map(action => [action.type, action.recurrence.startDate]), [['add_recurring_event', '2027-01-04']])
  // Lo que ya está guardado para más de un año no se toca por nombrarlo.
  const far = [{ id: 'e-far', date: '2028-01-04' }]
  assert.deepEqual(settleDates([{ targetEventId: 'e-far', dateISO: '2028-01-04' }], { text: 'agrégale que lleve el carnet', events: far, context: { todayISO: '2026-12-28' }, past: tellsPast }), [{ targetEventId: 'e-far', dateISO: '2028-01-04' }])
})

test('un día que ya pasó, sin contar algo que ya hizo, se vuelve a pensar y al final se pregunta', async () => {
  const text = 'dentista a las 8', lost = wirePlan([dated(text, '2026-12-20')])
  const right = await ask(text, [lost, wirePlan([dated(text, '2026-12-29')])], { clientNow: DECEMBER, events: [], tasks: [], history: [] })
  assert.deepEqual([right.calls, all(right).map(action => action.event.date)], [2, ['2026-12-29']])
  const asks = await ask(text, [lost, lost], { clientNow: DECEMBER, events: [], tasks: [], history: [] })
  assert.deepEqual([all(asks).length, asks.reply], [0, '¿Para qué día es «Dentista»?'])
  assert.equal(isGone({ dateISO: '2026-12-20', sourceText: 'el domingo pasado corrí 5 km' }, '', { todayISO: '2026-12-28' }, tellsPast), false)
})

test('un día lejano se dice con su mes, y con su año si no es el que viene', () => {
  const words = date => dayWords(date, { todayISO: '2026-12-28' })
  assert.deepEqual(['2026-12-28', '2026-12-29', '2027-01-01', '2027-01-04', '2027-03-15', '2028-03-15', '2026-12-27'].map(words),
    ['hoy', 'mañana', 'el viernes 1', 'el lunes 4 de enero', 'el lunes 15 de marzo', 'el miércoles 15 de marzo de 2028', 'el domingo 27'])
  assert.equal(nearestYear('2028-02-29', '2026-12-28'), '2028-02-29')
})

test('el recibo y lo que Focus agrega son una sola respuesta', async () => {
  const at = DECEMBER - 60_000, receipt = { role: 'assistant', content: 'Actualicé «Estudiar»: el miércoles 30 a las 16:00 (antes, hoy a las 18:00).', at }, aside = { role: 'assistant', content: 'No se cruza con el de las 10:00.', at }
  const history = [{ role: 'user', content: 'pasa el de hoy al miércoles a las 4', at }, receipt, aside]
  assert.equal(lastSaid(history), `${receipt.content}\n${aside.content}`); assert.equal(lastReceipt(history), receipt.content)
  // Lo que escribió por su cuenta horas después es otra cosa.
  assert.equal(lastSaid([...history, { role: 'assistant', content: '¿Cómo te fue con el informe?', at: at + 3 * 3600_000 }]), '¿Cómo te fue con el informe?')
  const events = [['a', '2026-12-30', '4:00 PM'], ['b', '2026-12-29', '10:00 AM'], ['c', '2026-12-30', '10:00 AM']].map(([id, date, time]) => ({ id, title: 'Estudiar', date, time }))
  const out = await ask('mejor déjalo a las 6', wirePlan([wireAction({ type: 'edit_event', title: '', targetEventId: 'a', time: '18:00', sourceText: 'mejor déjalo a las 6' })]), { clientNow: DECEMBER, events, tasks: [], history, discussedEventIds: ['a', 'b', 'c'] })
  assert.deepEqual([out.calls, all(out).map(action => [action.id, action.updates.time])], [1, [['a', '6:00 PM']]])
})
