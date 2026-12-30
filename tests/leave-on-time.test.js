import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

// «Avísame cuando tenga que salir al dentista, me demoro media hora»: contestaba «ya está en tu agenda, te aviso a las 10:50», cuando ya es
// tarde para salir. Ahora queda un recordatorio a la hora de partir; si no se sabe cuánto se demora, se pregunta.
const clientNow = Date.parse('2026-12-29T15:00:00-03:00'), HOY = '2026-12-29', MANANA = '2026-12-30', JUEVES = '2026-12-31'
const at = (id, title, date, startTime, endTime) => ({ id, title, date, time: startTime, startTime, ...(endTime ? { endTime } : {}) })
const events = [at('den', 'Dentista', MANANA, '11:00 AM'), at('nat', 'Natación', JUEVES, '5:00 PM', '6:00 PM'), at('ens', 'Ensayo', HOY, '3:15 PM'), at('vue', 'Vuelo a Punta Arenas', JUEVES, '6:00 AM', '9:00 AM'), at('bus', 'Bus a La Serena', JUEVES, '10:00 PM'), at('bca', 'Buscar a Ana al aeropuerto', '2027-01-03', '4:00 PM')]
const nueva = (title, dateISO, time, more = {}) => ({ type: 'create_reminder', title, dateISO, time, ...more })
const cambia = (id, more) => ({ type: 'edit_event', targetEventId: id, title: events.find(event => event.id === id).title, dateISO: null, time: null, ...more })
const leche = { type: 'create_task', title: 'Comprar leche', dateISO: null, time: null }
const talk = (request, content) => [{ role: 'user', content: request, at: clientNow - 60000 }, { role: 'assistant', content, at: clientNow - 50000 }]
async function say(message, actions, extra = {}) {
  const list = [actions].flat(), out = await ask(message, wirePlan(list.map(action => wireAction({ sourceText: message, durationMinutes: 0, ...action })), list.length ? { mode: 'chat_with_action' } : { mode: 'chat_only', userConfirmationText: 'Claro.' }), { clientNow, events, tasks: [], history: [], iosBuild: 124, repeats: true, late: true, places: true, alarms: true, alerts: { on: true, standard: [10, 0] }, ...extra })
  return { calls: out.calls, proposed: out.proposed_actions.map(item => item.event?.title || item.task?.label || item.id), reply: out.reply, more: out.follow_up_question, does: out.actions.map(item => item.event ? [item.event.title, item.event.date, item.event.time, ...(item.event.alarm ? ['alarma'] : [])] : item.task ? [item.task.label] : [item.id, item.updates]) }
}
const does = async (message, actions, expected, more = null, extra = {}) => { const out = await say(message, actions, extra); assert.deepEqual([out.calls, out.proposed, out.does, out.more], [1, [], expected, more], `${message}: ${out.reply}`) }
const ASKS = title => `Para avisarte a tiempo de «${title}», ¿cuánto te demoras en llegar?`

test('avisa a la hora de salir, traiga la IA lo que traiga', async () => {
  for (const message of ['avísame cuando tenga que salir al dentista, me demoro media hora', 'el dentista queda a 30 minutos, avísame para salir', 'me demoro media hora en llegar al dentista, avísame cuándo salir', 'el dentista me queda a media hora, avísame', 'avísame para no llegar tarde al dentista, me demoro media hora', 'recuérdame salir a tiempo al dentista, son 30 minutos en auto']) for (const plan of [nueva('Salir al dentista', MANANA, '10:30'), nueva('Salir al dentista', MANANA, null), cambia('den', { reminderOffsetMinutes: 30 }), []]) {
    await does(message, plan, [['Salir al dentista', MANANA, '10:30 AM']])
  }
  await does('ponme una alarma para salir al dentista, me demoro una hora', nueva('Salir al dentista', MANANA, '10:00', { alert: 'alarm' }), [['Salir al dentista', MANANA, '10:00 AM', 'alarma']])
  // Con otra cosa en el mismo mensaje, y con lo que se acaba de anotar.
  await does('anota comprar leche y avísame cuando tenga que salir al dentista, me demoro media hora', [leche, nueva('Salir al dentista', MANANA, '10:30')], [['Comprar leche'], ['Salir al dentista', MANANA, '10:30 AM']])
  await does('mañana tengo reunión con Fran a las 4, me demoro media hora en llegar, avísame cuando tenga que salir', [{ type: 'create_event', title: 'Reunión con Fran', dateISO: MANANA, time: '16:00', reminderOffsetMinutes: 30 }], [['Reunión con Fran', MANANA, '4:00 PM'], ['Salir a la reunión con Fran', MANANA, '3:30 PM']])
})
test('si no dijo cuánto se demora, lo pregunta y con la respuesta queda', async () => {
  for (const plan of [nueva('Salir al dentista', MANANA, '10:30'), cambia('den', { reminderOffsetMinutes: 60 }), []]) assert.deepEqual(await say('avísame cuando tenga que salir al dentista', plan), { calls: 1, proposed: [], reply: ASKS('Dentista'), more: null, does: [] })
  for (const [message, time] of [['media hora', '10:30 AM'], ['como 40', '10:20 AM'], ['una hora y media', '9:30 AM'], ['20 minutos', '10:40 AM']]) for (const plan of [nueva('Salir al dentista', MANANA, '10:30'), cambia('den', { durationMinutes: 30 }), []]) {
    await does(message, plan, [['Salir al dentista', MANANA, time]], null, { history: talk('avísame cuando tenga que salir al dentista', ASKS('Dentista')) })
  }
  for (const message of ['avísame para llegar a tiempo al dentista', 'necesito que me avises cuándo salir al dentista', 'avisame cuando tenga q salir al dentista']) assert.equal((await say(message, nueva('Salir al dentista', MANANA, '10:30'))).reply, ASKS('Dentista'), message)
  // «¿Cuánto dura?» es otra pregunta.
  await does('media hora', cambia('den', { durationMinutes: 30 }), [['den', { endTime: '11:30 AM' }]], null, { history: talk('agenda dentista mañana a las 11', '¿Cuánto dura?') })
})
test('cuánto se demora: lo más largo, sin unidad, y corregido después', async () => {
  for (const [message, time] of [['avísame para salir al dentista, me demoro entre 20 y 30 minutos', '10:30 AM'], ['avísame para salir al dentista, me demoro media hora o 40 minutos', '10:20 AM'], ['avísame para salir al dentista, me demoro 45', '10:15 AM'], ['avísame para salir al dentista, me demoro una hora y 20 minutos', '9:40 AM']]) await does(message, [], [['Salir al dentista', MANANA, time]])
  const salir = { ...at('sal', 'Salir al dentista', MANANA, '10:30 AM'), reminder: true }, extra = { events: [...events, salir], history: talk('avísame para salir al dentista, me demoro media hora', 'Listo, «Salir al dentista» quedó mañana a las 10:30.') }
  for (const [message, time] of [['no, me demoro una hora', '10:00 AM'], ['me demoro 45 mejor', '10:15 AM'], ['mejor una hora', '10:00 AM'], ['en realidad son 40 minutos de viaje', '10:20 AM']]) await does(message, [], [['sal', { time }]], null, extra)
  // Lo que dura el dentista, y «10 minutos antes», no son el camino.
  for (const message of ['me demoro una hora en el dentista', 'no, mejor 10 minutos antes']) assert.deepEqual((await say(message, [], extra)).does, [], message)
  // Pedido otra vez: no van dos.
  assert.equal((await say('avísame cuando tenga que salir al dentista, me demoro media hora', nueva('Salir al dentista', MANANA, '10:30'), { events: extra.events })).reply, 'Sí, te aviso mañana a las 10:30: «Salir al dentista».')
  await does('avísame cuando tenga que salir al dentista, me demoro una hora', nueva('Salir al dentista', MANANA, '10:00'), [['sal', { time: '10:00 AM' }]], null, { events: extra.events })
})
test('todos los días: se repite con lo que se repite', async () => {
  const trabajo = { ...at('tra', 'Trabajo', MANANA, '9:00 AM', '6:00 PM'), repeats: 'de lunes a viernes' }, extra = { events: [...events, trabajo] }
  const rule = async (message, plan, more = {}) => { const list = [plan].flat(), out = await ask(message, wirePlan(list.map(action => wireAction({ sourceText: message, durationMinutes: 0, ...action })), list.length ? { mode: 'chat_with_action' } : { mode: 'chat_only', userConfirmationText: 'Claro.' }), { clientNow, tasks: [], history: [], iosBuild: 124, repeats: true, late: true, alarms: true, alerts: { on: true, standard: [10, 0] }, ...extra, ...more }), [action] = out.actions; return [out.calls, out.actions.length, action?.type, action?.event.title, action?.event.time, action?.recurrence?.pattern, action?.recurrence?.startDate] }
  const salir = [1, 1, 'add_recurring_event', 'Salir al trabajo', '8:20 AM', 'weekdays', MANANA]
  for (const message of ['avísame todos los días cuando tenga que salir al trabajo, me demoro 40 minutos', 'cada vez que tenga que salir al trabajo avísame, me demoro 40 minutos', 'me demoro 40 minutos al trabajo, avísame siempre para salir']) for (const plan of [nueva('Salir al trabajo', MANANA, '08:20'), []]) assert.deepEqual(await rule(message, plan), salir, message)
  assert.deepEqual(await rule('40 minutos', [], { history: talk('avísame todos los días cuando tenga que salir al trabajo', ASKS('Trabajo')) }), salir)
  // «Todos los días», de otra cosa del mensaje: la salida es una sola.
  await does('anota tomar agua todos los días y avísame cuando tenga que salir al dentista, me demoro 40 minutos', [{ type: 'create_task', title: 'Tomar agua', dateISO: null, time: null }, nueva('Salir al dentista', MANANA, '10:20')], [['Salir al dentista', MANANA, '10:20 AM']], '¿A qué hora te recuerdo «Tomar agua» todos los días?', extra)
  // Sin decirlo, solo el próximo; y de algo de una sola vez, «siempre» no repite nada.
  await does('avísame cuando tenga que salir al trabajo, me demoro 40 minutos', nueva('Salir al trabajo', MANANA, '08:20'), [['Salir al trabajo', MANANA, '8:20 AM']], null, extra)
  await does('avísame siempre cuando tenga que salir al dentista, me demoro 40 minutos', nueva('Salir al dentista', MANANA, '10:20'), [['Salir al dentista', MANANA, '10:20 AM']], null, extra)
})
test('lo que hay que recordar al salir, y cuánto antes de salir', async () => {
  for (const message of ['recuérdame llevar los exámenes cuando tenga que salir al dentista, me demoro media hora', 'cuando tenga que salir al dentista recuérdame llevar los exámenes, me demoro media hora']) for (const plan of [nueva('Llevar los exámenes', MANANA, '10:30'), { ...leche, title: 'Llevar los exámenes' }]) {
    await does(message, plan, [['Llevar los exámenes', MANANA, '10:30 AM']])
  }
  await does('avísame media hora antes de salir al dentista, me demoro media hora', nueva('Salir al dentista', MANANA, '10:30'), [['Prepararse para salir al dentista', MANANA, '10:00 AM']])
  await does('media hora', [], [['Prepararse para salir al dentista', MANANA, '10:00 AM']], null, { history: talk('avísame media hora antes de salir al dentista', ASKS('Dentista')) })
})
test('a un vuelo o a un bus no se llega a la hora en que salen, y lo dice', async () => {
  const note = (way, early) => `Conté ${way} de camino y llegar ${early}. Si prefieres otra hora, dímela.`
  for (const time of ['05:00', '03:00', null]) await does('avísame cuando tenga que salir al vuelo, me demoro una hora al aeropuerto', nueva('Salir al aeropuerto', JUEVES, time), [['Salir al aeropuerto', JUEVES, '3:00 AM']], note('1 hora', '2 horas antes del vuelo'))
  // Un margen razonable que eligió la IA vale.
  await does('avísame cuando tenga que salir al vuelo, me demoro una hora al aeropuerto', nueva('Salir al aeropuerto', JUEVES, '02:30'), [['Salir al aeropuerto', JUEVES, '2:30 AM']], note('1 hora', '2 horas y 30 minutos antes del vuelo'))
  await does('avísame cuando tenga que salir al bus, me demoro 20 minutos', nueva('Salir al bus', JUEVES, '21:40'), [['Salir al bus', JUEVES, '9:25 PM']], note('20 minutos', '15 minutos antes de que salga'))
  // Ir a buscar a alguien no es tomar un vuelo.
  await does('avísame cuando tenga que salir a buscar a Ana al aeropuerto, me demoro una hora', nueva('Salir a buscar a Ana', '2027-01-03', '15:00'), [['Salir a buscar a Ana', '2027-01-03', '3:00 PM']])
})
test('si ya es tarde lo dice, y «cuando salga Ana» no es irse', async () => {
  assert.deepEqual(await say('me demoro 20 minutos al ensayo, avísame cuando tenga que salir', nueva('Salir al ensayo', HOY, '14:55')), { calls: 1, proposed: [], reply: 'Para llegar a «Ensayo» a las 15:15 ya tendrías que salir.', more: null, does: [] })
  for (const message of ['avísame cuando salga Ana del dentista', 'avísame cuando salga la nota del dentista', 'recuérdame salir con Ana a las 8', 'el dentista queda a 20 minutos, avísame media hora antes', 'me demoro media hora en ducharme, avísame', '¿a qué hora salgo para el dentista si me demoro media hora?']) assert.doesNotMatch((await say(message, nueva('Aviso', MANANA, '12:00'))).reply, /te demoras en llegar/, message)
  await does('avísame a las 10:15 para salir al dentista', nueva('Salir al dentista', MANANA, '10:15'), [['Salir al dentista', MANANA, '10:15 AM']], 'Si es hoy a las 22:15, dímelo y lo cambio.')
})
test('con una propuesta en pantalla va con ella, o por su lado si ya la contestó', async () => {
  const history = [{ role: 'user', content: 'organiza mi tarde', at: clientNow - 90000 }, { role: 'assistant', content: 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.', at: clientNow - 80000 }]
  const open = { history, decidesAndMore: true, pendingReview: { id: 'prop-1', originalRequest: 'organiza mi tarde', actionLabels: ['Crear: Estudiar · 2026-12-29 · 4:00 PM–5:00 PM'] }, pendingProposal: { id: 'prop-1', originalRequest: 'organiza mi tarde', actions: [{ type: 'create_event', title: 'Estudiar', date: HOY, time: '16:00', durationMinutes: 60 }] } }
  assert.deepEqual((await say('avísame cuando tenga que salir al dentista, me demoro media hora', nueva('Salir al dentista', MANANA, '10:30'), open)).proposed, ['Estudiar', 'Salir al dentista'])
  assert.equal((await say('avísame cuando tenga que salir al dentista', nueva('Salir al dentista', MANANA, '10:30'), open)).reply, ASKS('Dentista'))
  assert.deepEqual((await say('aplícala y avísame cuando tenga que salir al dentista, me demoro media hora', nueva('Salir al dentista', MANANA, '10:30'), open)).does, [['Salir al dentista', MANANA, '10:30 AM']])
  assert.equal((await say('avísame cuando termine el dentista', cambia('den', { reminderOffsetMinutes: 0 }), open)).reply, '¿A qué hora termina «Dentista»?')
  assert.deepEqual((await say('a las 12', cambia('den', { durationMinutes: 60 }), { ...open, history: [...history, ...talk('avísame cuando termine el dentista', '¿A qué hora termina «Dentista»?')] })).proposed, ['Estudiar', 'den', 'Termina dentista'])
})
