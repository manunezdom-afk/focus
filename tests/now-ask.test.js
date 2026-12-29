// «No contestan», «a las 6», «se alargó media hora»: en el momento de algo se escribe sin nombrarlo, y Focus tiene que saber de qué hablan.
import test from 'node:test'
import assert from 'node:assert/strict'
import { sanitizeAlerts } from '../api/_lib/alertsAsk.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { aroundNow, endsAt, nowNote } from '../api/_lib/nowAsk.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { NOW, ask, days, events } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const when = buildDateContext(NOW, 'America/Santiago') // martes 22, 10:09
const bank = { id: 'banco', title: 'Llamar al banco', date: days.hoy, time: '10:05 AM', reminder: true }
const meeting = { id: 'ventas', title: 'Reunión de ventas', date: days.hoy, time: '9:00 AM', endTime: '10:00 AM' }
const alert = (event, text, minutes = 4) => ({ alarms: true, alerts: { on: true, standard: [10, 0], last: { id: event.id, title: event.title, text, at: NOW - minutes * 60_000 } } })
const body = (extra = {}) => sanitizeNovaRequest({ message: 'hola', events, tasks: [], clientNow: NOW, clientTimezone: 'America/Santiago', alarms: true, ...extra }).body
const note = (message, extra, live) => nowNote(message, body(extra), when, live)

test('sabe qué está pasando: lo de hoy que empezó hace poco, sigue, acaba de terminar o empieza enseguida', () => {
  const near = (...list) => aroundNow({ events: list, tasks: [] }, when).map(item => item.title)
  assert.deepEqual(near(bank, meeting), ['Llamar al banco', 'Reunión de ventas'])
  assert.deepEqual(near({ ...bank, date: days.mañana }, { ...bank, time: '6:00 PM' }, { ...bank, time: '8:00 AM' }), [])
  // Lo que ocupa toda la mañana sigue, pero va después de lo que acaba de sonar; y no más de dos.
  assert.deepEqual(near({ id: 't', title: 'Trabajo', date: days.hoy, time: '7:00 AM', endTime: '3:00 PM' }, bank, meeting), ['Llamar al banco', 'Reunión de ventas'])
  assert.deepEqual(near({ id: 't', title: 'Trabajo', date: days.hoy, time: '7:00 AM', endTime: '3:00 PM' }), ['Trabajo'])
  assert.deepEqual(aroundNow({ events: [], tasks: [{ id: 'l', label: 'Pagar la luz', date: days.hoy, time: '10:30 AM' }, { id: 'x', label: 'Leer', date: days.hoy }, { id: 'y', label: 'Barrer', done: true, date: days.hoy, time: '10:00 AM' }] }, when)
    .map(item => [item.title, item.isTask, item.ago]), [['Pagar la luz', true, -21]])
})
test('lo dice solo con un mensaje corto que puede hablar de eso', () => {
  assert.match(note('no contestan', { events: [bank] }), /«Llamar al banco» \(id=banco; era a las 10:05, hace 4 min\).*habla de eso.*no le preguntes a qué se refiere\./)
  assert.match(note('se alargó media hora', { events: [meeting] }), /«Reunión de ventas» \(id=ventas; terminó a las 10:00, hace 9 min\)/)
  assert.match(note('no alcanzo', { events: [{ ...meeting, time: '10:30 AM', endTime: '11:30 AM' }] }), /empieza a las 10:30, en 21 min/)
  assert.match(note('me trabé', { events: [{ ...meeting, endTime: '11:00 AM' }] }), /empezó a las 09:00 y termina a las 11:00/)
  // Con dos cosas juntas, si no está claro, pregunta de cuál.
  assert.match(note('no alcanzo', { events: [bank, meeting] }), /pregunta de cuál nombrándolas/)
  for (const text of ['hola', 'gracias', 'ok', 'Buenos días', '¡Listo!']) assert.equal(note(text, { events: [bank] }), '', text)
  assert.equal(note('no contestan', { events }), '')
  assert.equal(note('tengo que ir a buscar a mi hermano a las cinco y después pasar al supermercado a comprar pan', { events: [bank] }), '')
})
test('si venían conversando, lo corto contesta a la charla', () => {
  const said = minutes => [{ role: 'assistant', content: '¿A qué hora te acomoda?', at: NOW - minutes * 60_000 }]
  assert.equal(note('no alcanzo', { events: [bank] }, said(2)), '')
  // El aviso sonó después de lo último que se dijeron, o la charla quedó atrás.
  assert.match(note('no contestan', { events: [bank] }, said(6)), /Llamar al banco/)
  assert.match(note('no contestan', { events: [bank] }, said(40)), /Llamar al banco/)
  assert.equal(note('no contestan', { events: [bank], ...alert(bank, 'Si no contestan, dime.', 4) }, said(1)), '')
  assert.match(note('no contestan', { events: [bank], ...alert(bank, 'Si no contestan, dime.', 4) }, said(8)), /Hace 4 min le sonó/)
})
test('con el aviso que sonó, cumple lo que ofrecía', () => {
  const nap = { id: 'siesta', title: 'Siesta', date: days.hoy, time: '10:05 AM' }, wash = { ...nap, id: 'ropa', title: 'Poner la lavadora' }
  assert.match(note('no contestan', { events: [bank, meeting], ...alert(bank, 'Recuerda que tienes que llamar al banco. Si no contestan, dime y te lo recuerdo más tarde.') }),
    /Hace 4 min le sonó este aviso tuyo de «Llamar al banco»: «Recuerda que tienes que llamar al banco\. Si no contestan, dime y te lo recuerdo más tarde\.»(?!.*Reunión de ventas).*cumple ahora lo que ofreciste ahí/)
  assert.match(note('a las 6', { events: [nap], ...alert(nap, 'Dime a qué hora y te despierto.') }), /crea una alarma nueva con create_reminder, y lo que ya tiene no se mueve/)
  assert.match(note('50 minutos', { events: [wash], ...alert(wash, 'Dime cuánto demora y te aviso cuando esté lista.') }), /Termina a las 10:59/)
  assert.match(note('voy a Valdivia tres días', { events: [nap], ...alert(nap, 'Dime a dónde vas y te armo la lista.') }), /La lista va completa en tu respuesta/)
  // «Pedir hora» no se mueve al día de la hora que consiguió.
  const booking = { ...bank, title: 'Pedir hora al oculista' }
  assert.match(note('es el martes a las 4', { events: [booking] }), /«Pedir hora al oculista» no se mueve/)
  assert.doesNotMatch(note('es el martes a las 4', { events: [bank] }), /no se mueve/)
})
test('el aviso que manda la app se revisa, y uno viejo no cuenta', () => {
  const last = (extra, minutes) => sanitizeAlerts({ clientNow: NOW, alerts: { on: true, standard: [], last: { ...alert(bank, 'Si no contestan, dime.', minutes).alerts.last, ...extra } } }).last
  assert.deepEqual(last(), { id: 'banco', title: 'Llamar al banco', text: 'Si no contestan, dime.', minutesAgo: 4 })
  assert.equal(last({ text: `Recuerda\n${'a'.repeat(900)}` }).text.length, 320)
  for (const bad of [last({}, 121), last({}, -5), last({ text: ' ' }), last({ title: null }), last({ at: 'ayer' }), sanitizeAlerts({ clientNow: NOW, alerts: { on: true } }).last, sanitizeAlerts({}).last]) assert.equal(bad, null)
})
test('la lista que ofreció va escrita, y avisar a la hora no cambia lo que ya estaba', async () => {
  const bag = { id: 'maleta', title: 'Hacer la maleta', date: days.hoy, time: '10:05 AM' }, list = 'Para tres días en Valdivia lleva ropa abrigada, un impermeable, zapatos cómodos, cargadores y documentos. ¿La guardo?'
  const told = await ask('voy a Valdivia tres días', wirePlan([wireAction({ type: 'create_task', title: list.slice(0, 110), sourceText: 'voy a Valdivia tres días' }),
    wireAction({ type: 'edit_event', targetEventId: 'maleta', title: '', sourceText: 'voy a Valdivia tres días' })], { userConfirmationText: list }),
    { events: [bag], ...alert(bag, 'Recuerda que tienes que hacer la maleta. Dime a dónde vas y te armo la lista.') })
  assert.deepEqual([told.actions.length + told.proposed_actions.length, told.reply], [0, list])
  const wash = { id: 'ropa', title: 'Poner la lavadora', date: days.hoy, time: '10:05 AM', reminder: true }
  const ready = await ask('50 minutos', wirePlan([wireAction({ type: 'edit_event', targetEventId: 'ropa', title: '', durationMinutes: 50, sourceText: '50 minutos' }),
    wireAction({ type: 'create_reminder', title: 'Sacar la ropa', dateISO: days.hoy, time: '10:59', sourceText: '50 minutos' })]), { events: [wash], ...alert(wash, 'Dime cuánto demora y te aviso cuando esté lista.') })
  assert.deepEqual([...ready.actions, ...ready.proposed_actions].map(action => action.event?.title), ['Sacar la ropa'])
  assert.doesNotMatch(ready.reply, /no lo encontré/)
})
test('«50 minutos» se guarda a la hora en que termina, y «no contestan» lo pasa a más tarde: se revisa antes', async () => {
  const wash = { id: 'ropa', title: 'Poner la lavadora', date: days.hoy, time: '10:05 AM', reminder: true }
  const offer = alert(wash, 'Recuerda que tienes que poner la lavadora. Dime cuánto demora y te aviso cuando esté lista.')
  assert.equal(endsAt('50 minutos', body({ events: [wash], ...offer }), when), '10:59')
  assert.equal(endsAt('50 minutos', body({ events: [wash] }), when), null)
  const ready = await ask('50 minutos', wirePlan([wireAction({ type: 'create_reminder', title: 'Sacar la ropa', dateISO: days.hoy, time: '10:59', sourceText: '50 minutos' })]), { events: [wash], ...offer })
  assert.deepEqual(ready.proposed_actions.map(action => [action.event.title, action.event.time]), [['Sacar la ropa', '10:59 AM']])
  // Otra hora que nadie dijo no pasa.
  const invented = await ask('50 minutos', wirePlan([wireAction({ type: 'create_reminder', title: 'Sacar la ropa', dateISO: days.hoy, time: '13:30', sourceText: '50 minutos' })]), { events: [wash], ...offer })
  assert.equal([...invented.actions, ...invented.proposed_actions].length, 0)
  const later = await ask('no contestan', wirePlan([wireAction({ type: 'edit_event', targetEventId: 'banco', time: '11:00', sourceText: 'no contestan' })]), { events: [bank], ...alert(bank, 'Si no contestan, dime y te lo recuerdo más tarde.') })
  assert.deepEqual(later.proposed_actions.map(action => [action.type, action.id, action.updates.time]), [['edit_event', 'banco', '11:00 AM']])
})
