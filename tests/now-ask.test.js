// «No contestan», «a las 6», «se alargó media hora»: en el momento de algo se escribe sin nombrarlo, y Focus tiene que saber de qué hablan.
import test from 'node:test'
import assert from 'node:assert/strict'
import { sanitizeAlerts } from '../api/_lib/alertsAsk.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { acceptedAlert, aroundNow, endsAt, lapsedNote, lapsedOffer, nowNote } from '../api/_lib/nowAsk.js'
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
test('la hora a la que lo mueve la busca el servidor: libre, y nunca una que ya pasó', () => {
  const gym = { id: 'gym', title: 'Gimnasio', date: days.hoy, time: '10:30 AM', endTime: '11:30 AM' }, at = (extra = []) => note('no alcanzo', { events: [gym, ...extra] }).match(/muévelo con edit_event (.*?), que tiene libre/)?.[1]
  assert.equal(at(), 'a las 11:30 de hoy')
  assert.equal(at([{ id: 'a', title: 'Almuerzo', date: days.hoy, time: '12:00 PM', endTime: '1:30 PM' }]), 'a las 13:30 de hoy')
  assert.equal(at([{ id: 'a', title: 'Trabajo', date: days.hoy, time: '11:00 AM', endTime: '9:30 PM' }]), `a mañana ${days.mañana} a las 10:30`)
  // Empezó a las 9:00 y son las 10:09: una hora después de empezar ya pasó.
  assert.match(note('no alcancé', { events: [{ ...gym, time: '9:00 AM', endTime: '10:00 AM' }] }), /a las 11:00 de hoy, que tiene libre/)
})
test('mueve, alarga o crea según lo que ofrecía, sin pedirle que lo nombre', async () => {
  const work = { id: 'informe', title: 'Trabajar en el informe', date: days.hoy, time: '9:00 AM', endTime: '10:05 AM' }, longer = alert(work, 'Si te queda corto, dime cuánto más y lo alargo.')
  const edit = (message, extra) => wirePlan([wireAction({ type: 'edit_event', targetEventId: 'informe', title: '', sourceText: message, ...extra })])
  // Lo que se suma lo cuenta el servidor, aunque la IA mande otra duración.
  for (const [message, end] of [['media hora', '10:35 AM'], ['una hora más', '11:05 AM']]) assert.equal((await ask(message, edit(message, { durationMinutes: 30 }), { events: [work], ...longer })).actions[0].updates.endTime, end, message)
  // «En una hora más» es cuándo, no cuánto dura.
  const moved = await ask('en una hora más', edit('en una hora más', { time: '11:00' }), { events: [work], ...alert(work, 'Si hoy no se puede, dime y lo muevo.') })
  assert.deepEqual([moved.actions[0].updates.time, moved.actions[0].updates.endTime], ['11:00 AM', undefined])
  const dentist = { id: 'muela', title: 'Dentista', date: days.hoy, time: '9:00 AM', endTime: '10:00 AM' }
  const back = await ask('hay que volver el 15 a las 10', wirePlan([wireAction({ type: 'create_event', title: 'Dentista', dateISO: '2027-01-15', time: '10:00', sourceText: 'hay que volver el 15 a las 10' })]), { events: [dentist], ...alert(dentist, 'Si hay que volver, dime cuándo y lo agendo.') })
  assert.deepEqual(back.actions.map(action => [action.type, action.event.date]), [['add_event', '2027-01-15']])
  // A la siesta no se la cambia de hora: a las 6 suena.
  const nap = { id: 'siesta', title: 'Siesta', date: days.hoy, time: '10:05 AM' }
  const up = await ask('a las 6', edit('a las 6', { targetEventId: 'siesta', dateISO: days.hoy, time: '18:00' }), { events: [nap], ...alert(nap, 'Dime a qué hora y te despierto.') })
  assert.equal(up.actions.length, 0)
})
test('lo que faltó se pone a una hora libre, sin mover lo que ya hizo', async () => {
  const study = { id: 'x', title: 'Estudiar química', date: days.hoy, time: '10:05 AM', endTime: '12:30 PM' }, all = { events: [study], ...alert(study, 'Al terminar, dime qué faltó y te busco hora.') }
  assert.match(note('faltó el capítulo 2', all), /créalo con create_event a las 12:30 de hoy, que tiene libre/)
  const saved = await ask('faltó el capítulo 2', wirePlan([wireAction({ type: 'create_event', title: 'Capítulo 2 de química', dateISO: days.hoy, time: '12:30', sourceText: 'faltó el capítulo 2' })]), all)
  assert.deepEqual(saved.actions.map(action => [action.type, action.event.time]), [['add_event', '12:30 PM']])
})
test('«40 minutos» corre lo que se atrasó y alarga lo que se alargó', async () => {
  const flight = { id: 'x', title: 'Vuelo a La Serena', date: days.hoy, time: '10:40 AM' }, talk = { id: 'x', title: 'Reunión de ventas', date: days.hoy, time: '9:00 AM', endTime: '10:05 AM' }
  const said = (event, text) => ask('40 minutos', wirePlan([wireAction({ type: 'edit_event', targetEventId: 'x', title: '', durationMinutes: 40, sourceText: '40 minutos' })]), { events: [event], ...alert(event, text) })
  assert.equal((await said(flight, 'Si se atrasa, dime cuánto y lo ajusto.')).actions[0].updates.time, '11:20 AM')
  assert.equal((await said(talk, 'Si se alarga, dime cuánto y lo ajusto.')).actions[0].updates.endTime, '10:45 AM')
})
test('al aviso de una tarea también: «listo» la termina y «mejor el jueves» la cambia de día', async () => {
  const send = { id: 't-envio', label: 'Enviar el resumen', done: false, date: days.hoy, time: '10:05 AM', priority: 'Media', category: 'hoy' }, all = { tasks: [{ id: 't-banco', label: 'Llamar al banco', done: false }, send], ...alert({ id: 't-envio', title: 'Enviar el resumen' }, 'Si necesitas más plazo, dime y lo muevo.') }
  assert.match(note('listo', all), /márcala con complete_task, targetTaskId=t-envio, done=true/)
  assert.match(note('no alcanzo', all), /muévelo con edit_task a las 11:30 de hoy/)
  const over = await ask('listo', wirePlan([wireAction({ type: 'complete_task', targetTaskId: 't-envio', title: '', done: true, sourceText: 'listo' })]), all)
  assert.deepEqual(over.actions.map(action => [action.type, action.id]), [['complete_task', 't-envio']])
  const later = await ask('mejor el jueves', wirePlan([wireAction({ type: 'edit_task', targetTaskId: 't-envio', title: '', dateISO: days.jueves, sourceText: 'mejor el jueves' })]), all)
  assert.deepEqual(later.actions.map(action => [action.type, action.updates.date]), [['edit_task', days.jueves]])
  // Sin ese aviso, un «listo» suelto no termina nada.
  assert.equal(note('listo', { tasks: [send] }), '')
})
test('un «sí» acepta lo que ofreció el aviso, como si lo hubiera ofrecido en la conversación', () => {
  const pass = { id: 'p', title: 'Renovar el pasaporte', date: days.hoy, time: '10:05 AM' }, said = (message, text, history = []) => acceptedAlert({ ...body({ message, events: [pass], ...alert(pass, text) }), history })
  assert.deepEqual(said('sí', 'Recuerda que tienes que renovar el pasaporte. Si quieres, averiguo qué papeles piden.'),
    [{ role: 'assistant', content: 'Renovar el pasaporte. ¿Quieres que averigüe qué papeles piden?', at: NOW - 240_000 }])
  assert.equal(said('dale', 'Es hora. Si quieres, te ayudo a prepararla.')[0].content, 'Renovar el pasaporte. ¿Quieres que te ayude a prepararla?')
  // Si no dice que sí, no ofrecía nada o ya siguieron conversando, no.
  assert.deepEqual([said('no', 'Si quieres, averiguo qué papeles piden.'), said('sí', 'Lleva tu documento.'), said('sí', 'Si quieres, averiguo qué papeles piden.', [{ role: 'assistant', content: '¿A las 5?', at: NOW - 60_000 }])], [[], [], []])
  // «Sí» a «dime y lo muevo» lo mueve; a un aviso que no ofrecía nada, sigue sin decir nada.
  assert.match(note('sí', { events: [bank], ...alert(bank, 'Si hoy no se puede, dime y lo muevo.') }), /cumple ahora lo que ofreciste/)
  assert.equal(note('sí', { events: [bank], ...alert(bank, 'Unos minutos y queda conversado.') }), '')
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
test('«50 minutos» se guarda a la hora en que termina, y «no contestan» lo pasa a más tarde', async () => {
  const wash = { id: 'ropa', title: 'Poner la lavadora', date: days.hoy, time: '10:05 AM', reminder: true }
  const offer = alert(wash, 'Recuerda que tienes que poner la lavadora. Dime cuánto demora y te aviso cuando esté lista.')
  assert.equal(endsAt('50 minutos', body({ events: [wash], ...offer }), when), '10:59')
  assert.equal(endsAt('50 minutos', body({ events: [wash] }), when), null)
  const ready = await ask('50 minutos', wirePlan([wireAction({ type: 'create_reminder', title: 'Sacar la ropa', dateISO: days.hoy, time: '10:59', sourceText: '50 minutos' })]), { events: [wash], ...offer })
  assert.deepEqual(ready.actions.map(action => [action.event.title, action.event.time]), [['Sacar la ropa', '10:59 AM']])
  // Otra hora que nadie dijo no pasa.
  const invented = await ask('50 minutos', wirePlan([wireAction({ type: 'create_reminder', title: 'Sacar la ropa', dateISO: days.hoy, time: '13:30', sourceText: '50 minutos' })]), { events: [wash], ...offer })
  assert.equal([...invented.actions, ...invented.proposed_actions].length, 0)
  const later = await ask('no contestan', wirePlan([wireAction({ type: 'edit_event', targetEventId: 'banco', time: '11:00', sourceText: 'no contestan' })]), { events: [bank], ...alert(bank, 'Si no contestan, dime y te lo recuerdo más tarde.') })
  assert.deepEqual(later.actions.map(action => [action.type, action.id, action.updates.time]), [['edit_event', 'banco', '11:00 AM']])
})
test('dice que sí cuando la hora ofrecida ya pasó: se le pregunta por otra, y no queda a las 9:30 de la noche', async () => {
  const wrote = (content, minutes = 60) => [{ role: 'assistant', content, at: NOW - minutes * 60_000 }], start = (message, text, minutes) => lapsedOffer(message, wrote(text, minutes), when)?.start ?? null
  const PLANTS = 'Tienes pendiente regar las plantas. ¿Te lo agendo hoy a las 9:30?'
  for (const text of [PLANTS, 'El jueves entregas la maqueta. Hay un hueco hoy a las 09:30 para avanzarla, ¿te lo agendo?', 'Hoy a las 9:30 puedo dejarte un rato para leer. ¿Te lo agendo?', 'Hay un hueco de 9:30 a 11:00. ¿Te lo reservo?']) assert.equal(start('Sí, hazlo', text), 570, text)
  // La de ayer también pasó, aunque a esa hora hoy falte.
  assert.equal(start('sí', 'Hay un hueco a las 19:30. ¿Te lo agendo?', 16 * 60), 1170)
  for (const [message, text] of [['sí', PLANTS.replace('9:30', '19:30')], ['sí', 'Tienes libre el jueves a las 9:30 para nadar. ¿Te lo agendo?'], ['sí', 'El sábado hay feria del libro, de 9:00 a 20:00. ¿Te la agendo?'],
    ['sí, a las 6', PLANTS], ['no', PLANTS], ['mejor mañana', PLANTS], ['sí', 'Hoy jugaste a las 9:30. ¿Te agendo el próximo?'], ['sí', 'Tu clase es hoy a las 9:30. ¿Te agendo otra el jueves?'], ['sí', '¿Te armo una lista de lo que faltaba para las 9:30?']]) assert.equal(start(message, text), null, `${message} ← ${text}`)
  assert.match(lapsedNote('sí', body(), when, wrote(PLANTS)), /esa hora ya pasó.*propónselo a las 11:00 de hoy, que tiene libre, con mode=proposal/)
  assert.equal(lapsedNote('sí', body(), when, wrote(PLANTS.replace('9:30', '19:30'))), '')
  // Aunque la IA diga que ya quedó, es una pregunta: nada se guarda sin que la conteste.
  const water = (dateISO, time) => wirePlan([wireAction({ type: 'create_event', title: 'Regar las plantas', dateISO, time, sourceText: 'Sí, hazlo' })], { userConfirmationText: 'Quedó agendado.' })
  const later = await ask('Sí, hazlo', water(days.hoy, '11:00'), { history: wrote(PLANTS) })
  assert.deepEqual([later.mode, later.actions.length, later.proposed_actions[0].event.time, later.follow_up_question], ['proposal', 0, '11:00 AM', 'Esa hora ya pasó. ¿Te lo dejo hoy a las 11:00?'])
  const next = await ask('Sí, hazlo', water(days.mañana, '09:30'), { history: wrote(PLANTS) })
  assert.deepEqual([next.mode, next.actions.length, next.follow_up_question], ['proposal', 0, 'Esa hora ya pasó. ¿Te lo dejo mañana a las 09:30?'])
  // A tiempo, se agenda tal como lo ofreció.
  const soon = await ask('Sí, hazlo', water(days.hoy, '19:30'), { history: wrote(PLANTS.replace('9:30', '19:30')) })
  assert.deepEqual([soon.mode, soon.actions[0]?.event.time], ['chat_with_action', '7:30 PM'])
})
