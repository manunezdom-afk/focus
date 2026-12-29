// «Si es mañana a las 09:30, dímelo y lo cambio»: contestarle «mañana» o «sí, cámbialo» tiene que bastar. La IA volvía a preguntar,
// corría el día sin la hora o anotaba otra igual (22 de 56 veces). Los nombres y las agendas son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { acceptedReading } from '../api/_lib/otherReading.js'
import { asksWhich, confirmsWhich, undoneEvents } from '../api/_lib/doneAsk.js'

const LUN = '2026-12-28', MAR = '2026-12-29', MIE = '2026-12-30'
const at = (day, hour) => Date.parse(`${day}T${hour}:00-03:00`), context = (todayISO, tomorrow, currentTime24) => ({ todayISO, tomorrow, currentTime24 })
const evening = context(LUN, MAR, '20:05'), night = context(MAR, MIE, '00:40')
const said = (when, ...lines) => lines.map((content, index) => ({ role: index ? 'assistant' : 'user', content, at: when - (lines.length - index) * 15000 }))
const clothes = { id: 'ropa', title: 'Sacar la ropa', date: LUN, time: '9:30 PM' }, rent = { id: 'arr', title: 'Pagar el arriendo', date: MAR, time: '10:00 AM' }, leave = { id: 'ir', title: 'Irme', date: MAR, time: '2:00 AM' }
const tomorrow = said(at(LUN, '20:05'), 'recuérdame sacar la ropa a las 9 y media', 'Listo, «Sacar la ropa» quedó hoy a las 21:30.', 'Si es mañana a las 09:30, dímelo y lo cambio.')
const wednesday = said(at(MAR, '00:40'), 'recuérdame mañana a las 10 pagar el arriendo', 'Listo, «Pagar el arriendo» quedó hoy a las 10:00.', 'Ya es martes 29, así que quedó para hoy. Si era para el miércoles, dime.')
const two = said(at(MAR, '00:40'), 'avísame a las 2 para irme', 'Listo, «Irme» quedó hoy a las 02:00.', 'Si es hoy a las 14:00, dímelo y lo cambio.')

test('la otra lectura, dicha en corto, es el pedido entero', () => {
  const read = (message, history, events, when, tasks = []) => acceptedReading(message, history, { events, tasks }, when)?.message ?? null
  for (const text of ['sí, mañana', 'mañana mejor', 'es mañana', 'sí, cámbialo', 'mañana a las 9 y media', 'no, mañana', 'sí', 'en la mañana', 'mañana en la mañana']) assert.equal(read(text, tomorrow, [clothes], evening), 'Cambia «Sacar la ropa» al martes 29 a las 09:30.', text)
  for (const text of ['ah sí, era para el miércoles', 'el miércoles', 'sí', 'era para mañana miércoles', 'no, para mañana']) assert.equal(read(text, wednesday, [rent], night), 'Cambia «Pagar el arriendo» al miércoles 30 a las 10:00.', text)
  for (const text of ['sí, a las 14', 'era a las 2 de la tarde', 'de la tarde', 'sí']) assert.equal(read(text, two, [leave], night), 'Cambia «Irme» al martes 29 a las 14:00.', text)
  // Sin día, cambia solo la hora. Una tarea no tiene hora que decir.
  const late = said(at(MAR, '00:40'), 'pásalo para mañana a las 11', 'Actualicé «Llamar a mi mamá»: hoy a las 11:00 (antes, el lunes 28 a las 20:00).', 'Si es a las 23:00, dímelo y lo cambio.')
  assert.equal(read('en la noche', late, [{ id: 'm', title: 'Llamar a mi mamá', date: MAR, time: '11:00 AM' }], night), 'Cambia «Llamar a mi mamá» al martes 29 a las 23:00.')
  const report = said(at(MAR, '00:40'), 'mañana mando el informe', 'Tarea «Mandar el informe» agregada para hoy.', 'Ya es martes 29, así que quedó para hoy. Si era para el miércoles, dime.')
  assert.equal(read('sí, el miércoles porfa', report, [], night, [{ id: 't', label: 'Mandar el informe', date: MAR, done: false }]), 'Cambia la tarea «Mandar el informe» al miércoles 30.')
})

test('lo que dice otra cosa lo entiende la IA', () => {
  const read = (message, history = tomorrow, events = [clothes], when = evening) => acceptedReading(message, history, { events }, when)
  for (const text of ['no, hoy está bien', 'no', 'gracias, así está bien', 'mañana a las 10', 'hoy', 'en la noche', 'mañana tengo que ir al banco', 'y el jueves también', '¿mañana a qué hora?', 'mañana Paula me lleva al doctor']) assert.equal(read(text), null, text)
  for (const text of ['el miércoles a las 11', 'el jueves', 'hoy está bien']) assert.equal(read(text, wednesday, [rent], night), null, text)
  // Sin la oferta, sin saber de qué es, o si ya la persona habló de otra cosa.
  assert.equal(read('mañana', tomorrow.slice(0, 2)), null); assert.equal(read('mañana', tomorrow, []), null)
  assert.equal(read('mañana', [...tomorrow, { role: 'user', content: 'gracias', at: at(LUN, '20:06') }]), null)
})

test('«es mañana» cambia el día y la hora, traiga lo que traiga la IA', async () => {
  const text = 'es mañana', edit = wireAction({ type: 'edit_event', title: '', targetEventId: 'ropa', dateISO: MAR, time: '09:30', sourceText: 'Cambia «Sacar la ropa» al martes 29 a las 09:30.' })
  const out = await ask(text, wirePlan([edit]), { clientNow: at(LUN, '20:05'), events: [clothes], tasks: [], history: tomorrow, repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 121 })
  assert.deepEqual(out.actions.map(({ type, id, updates }) => [type, id, updates.date, updates.time]), [['edit_event', 'ropa', MAR, '9:30 AM']]); assert.equal(out.proposed_actions.length, 0)
})

test('«sí, esa» marca la que Focus preguntó, y no la vuelve a preguntar', async () => {
  const check = { id: 'den', title: 'Dentista', date: '2027-01-18', time: '5:00 PM' }, question = asksWhich(check, evening), history = said(at(LUN, '17:05'), 'ya fui al dentista', question)
  assert.equal(question, '¡Bien! ¿Marco como hecha «Dentista», el lunes 18 de enero a las 17:00, o es otra?')
  for (const text of ['sí', 'sí, esa', 'esa', 'sí, márcala']) assert.equal(confirmsWhich(text, { history, events: [check], context: evening })?.id, 'den', text)
  for (const text of ['es otra', 'no', 'sí, pero la de ayer']) assert.equal(confirmsWhich(text, { history, events: [check], context: evening }), null, text)
  const out = await ask('sí, esa', wirePlan([], { mode: 'chat_only', userConfirmationText: question }), { clientNow: at(LUN, '17:05'), events: [check], tasks: [], history, repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 121 })
  assert.deepEqual(out.actions.map(({ type, id, done }) => [type, id, done]), [['complete_event', 'den', true]])
})

test('«sí» o «ayer», a «si hablabas de la de ayer, dime»', () => {
  const pill = { id: 'p', title: 'Tomar la pastilla', date: LUN, time: '9:00 PM' }, morning = context(LUN, MAR, '08:01')
  const history = said(at(LUN, '08:01'), 'ya me tomé la pastilla', 'Completé «Tomar la pastilla».', 'Es la de hoy a las 21:00, así que de esa ya no te aviso. Si hablabas de la de ayer, dime.')
  for (const text of ['sí', 'ayer', 'sí, la de ayer', 'era la de anoche']) assert.deepEqual(undoneEvents(text, { history, doneEvents: [pill], events: [], context: morning }), [pill], text)
  for (const text of ['no', 'no, la de hoy', 'gracias', 'ya']) assert.deepEqual(undoneEvents(text, { history, doneEvents: [pill], events: [], context: morning }).length, text === 'ya' ? 1 : 0, text)
})
