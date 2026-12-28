// «¿Me vas a avisar de la reunión?»: toda actividad con hora avisa sola, y el asistente tiene que saber a qué horas.
import test from 'node:test'
import assert from 'node:assert/strict'
import { alertTimes, alertsNote, asksAlerts, sanitizeAlerts } from '../api/_lib/alertsAsk.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { NOW, ask, days, events } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const when = buildDateContext(NOW, 'America/Santiago') // martes 22, 10:09
const body = (extra = {}) => sanitizeNovaRequest({ message: 'hola', events, tasks: [], clientNow: NOW, clientTimezone: 'America/Santiago', alarms: true, ...extra }).body
const note = (message, extra) => alertsNote(message, body(extra), when)
const talk = text => wirePlan([], { mode: 'chat_only', userConfirmationText: text })

test('reconoce cuándo preguntan por un aviso, y cuándo piden uno que ya dice todo', () => {
  for (const text of ['¿me vas a avisar de la reunión de mañana?', '¿tengo algún aviso puesto?', '¿a qué hora me avisas lo del dentista?', 'avísame del dentista', '¿me avisas antes de la reunión?', '¿cuánto antes me avisas?',
    '¿la reunión de mañana tiene aviso?', '¿cómo sé si me vas a avisar?', '¿vas a recordarme lo del dentista?', '¿está puesto el aviso?', '¿qué avisos tengo?', '¿hay algún recordatorio para mañana?']) assert.ok(asksAlerts(text), text)
  for (const text of ['avísame media hora antes', 'avísame a las 5', 'cuando llegue a la casa avísame', 'avísale a Ana', 'me avisaron que cambió la hora', 'avísame si llueve', 'recuérdame llamar a Ana mañana', '¿me avisas a las 5 que llame a Ana?',
    'ponme una alarma a las 7', 'el aviso de cobranza llegó ayer', 'quita el aviso de la reunión', 'avísame un día antes del cumpleaños', '¿qué tengo mañana?']) assert.equal(asksAlerts(text), false, text)
})
test('las horas salen con las mismas reglas de la app', () => {
  const event = { id: 'a', title: 'Reunión', date: days.mañana, time: '11:00 AM' }, times = (extra, alerts) => alertTimes({ ...event, ...extra }, sanitizeAlerts({ events: [{ ...event, ...extra }], ...alerts }), when)
  assert.deepEqual(times(), ['10:50', '11:00'])
  assert.deepEqual(times({ reminderOffsets: [30] }), ['10:30'])
  assert.deepEqual(times({ reminderOffsets: [1440, 60] }), ['1 día antes', '10:00'])
  assert.deepEqual(times({ reminderOffsets: [] }), [])
  assert.deepEqual(times({ alarm: true, reminderOffsets: [] }), ['11:00'])
  assert.deepEqual(times({ reminder: true, reminderOffsets: [] }), ['11:00'])
  assert.deepEqual(times({}, { alerts: { on: true, standard: [0] } }), ['11:00'])
  assert.deepEqual(times({}, { alerts: { on: true, standard: [] } }), [])
  // Hoy a las 10:15, los diez minutos antes ya pasaron.
  assert.deepEqual(times({ date: days.hoy, time: '10:15 AM' }), ['10:15'])
  // Lo que viene del calendario del iPhone lo avisa el iPhone.
  assert.equal(times({ outside: true }), null)
})
test('sin saber si es un recordatorio, no promete el aviso de antes', () => {
  const event = { id: 'a', title: 'Llamar a Ana', date: days.mañana, time: '5:00 PM' }, times = (extra, alerts) => alertTimes({ ...event, ...extra }, sanitizeAlerts({ events: [{ ...event, ...extra }], ...alerts }), when)
  assert.deepEqual(times(), ['17:00'])
  assert.deepEqual(times({ endTime: '5:30 PM' }), ['16:50', '17:00'])
  assert.deepEqual(times({ title: 'Dentista' }), ['16:50', '17:00'])
  assert.deepEqual(times({}, { alerts: { on: true, standard: [10, 0] } }), ['16:50', '17:00'])
})
test('la nota trae primero lo que nombra, y dice si los avisos están apagados', () => {
  assert.match(note('¿me vas a avisar del partido?'), /uno por uno: «Partido» \(sábado 2026-12-26, 15:00\): 14:50 y 15:00;/)
  assert.match(note('¿tengo algún aviso puesto?'), /10 minutos antes y a la hora/)
  assert.match(note('¿tengo algún aviso puesto?', { alerts: { on: false, standard: [10, 0] } }), /apagados.*Avisarme de lo que tengo/)
  assert.match(note('¿tengo algún aviso puesto?', { alerts: { on: false, denied: true } }), /Notificaciones › Focus/)
  assert.match(note('¿tengo algún aviso puesto?', { alerts: { on: true, standard: [] } }), /sin aviso.*avisen solo si lo pide/)
  // En la web los avisos se configuran de otra forma.
  assert.equal(note('¿tengo algún aviso puesto?', { alarms: false }), '')
  const pay = { id: 't', label: 'Pagar la luz', done: false, date: days.hoy, time: '6:00 PM', priority: 'Media', category: 'hoy' }
  assert.match(note('¿me vas a avisar de pagar la luz?', { tasks: [pay, { ...pay, id: 'u', label: 'Leer', time: null }] }), /uno por uno: «Pagar la luz» \(tarea, hoy martes 2026-12-22, 18:00\): 17:30;(?!.*«Leer»)/)
  assert.match(note('¿me vas a avisar de pagar la luz?', { tasks: [{ ...pay, time: '10:20 AM' }] }), /«Pagar la luz» \([^)]*10:20\): 10:10;/)
  assert.match(note('¿me vas a avisar del partido?', { events: events.map(event => ({ ...event, outside: true })) }), /«Partido» \([^)]*\): está en su calendario del iPhone; Focus no la avisa/)
  assert.equal(note('¿qué tengo mañana?'), '')
})
test('si pide un aviso, el servidor sabe si ya lo tiene o hay que ponérselo', () => {
  assert.match(note('avísame del dentista'), /Te pide un aviso que ya tiene: actions=\[\], no le preguntes cuándo/)
  const quiet = { events: events.map(event => ({ ...event, reminderOffsets: [] })) }
  assert.match(note('avísame del dentista', quiet), /pide un aviso para «Dentista», que no tiene: pónselo ahora con edit_event, targetEventId=e-dentista, reminderOffsetMinutes=10,/)
  assert.match(note('avísame del dentista', { events: events.map(event => event.id === 'e-dentista' ? { ...event, time: '10:15 AM', reminderOffsets: [] } : event) }), /reminderOffsetMinutes=0,/)
  assert.match(note('quiero que me avises del partido', { alerts: { on: true, standard: [] } }), /que no tiene: pónselo ahora/)
  // Preguntar no es pedir, y con dos que se llaman igual no se elige una.
  assert.match(note('¿me vas a avisar del dentista?', quiet), /Si pregunta por un aviso/)
  const twins = [{ ...events[0], id: 'x', title: 'Reunión con Ana' }, { ...events[1], id: 'y', title: 'Reunión con Leo' }].map(event => ({ ...event, reminderOffsets: [] }))
  assert.doesNotMatch(note('avísame de la reunión', { events: twins }), /pónselo ahora/)
  // Apagados: ni pregunta cuándo ni cambia nada, y las alarmas suenan igual.
  assert.match(note('avísame del dentista', { alerts: { on: false } }), /apagados: Focus no le avisa de lo que tiene\. .*no le preguntes cuándo ni cambies nada/)
  assert.match(note('¿me va a sonar la alarma?', { alerts: { on: false }, events: [{ id: 'z', title: 'Despertar', date: days.mañana, time: '7:00 AM', alarm: true }] }), /salvo sus alarmas: «Despertar» \(mañana miércoles 2026-12-23, 07:00\): suena como alarma a las 07:00\./)
})
test('«¿y del partido?» sigue la misma pregunta', () => {
  const history = [{ role: 'user', content: '¿me vas a avisar del dentista?' }, { role: 'assistant', content: 'Sí, a las 17:50 y a las 18:00.' }]
  assert.match(note('¿y del partido?', { history }), /uno por uno: «Partido»/)
  assert.equal(note('¿y del partido?', { history: [{ role: 'user', content: '¿qué tengo el sábado?' }] }), '')
  assert.equal(note('y avísame una hora antes', { history }), '')
  assert.equal(note('gracias', { history }), '')
})
test('«te avisaré a las 17:50» pasa si es verdad, y sigue sin pasar si promete algo que no hizo', async () => {
  const said = 'Sí. Te avisaré hoy a las 17:50 y a las 18:00 por el dentista.'
  const out = await ask('¿me vas a avisar del dentista?', talk(said), { alarms: true })
  assert.equal(out.calls, 1); assert.equal(out.reply, said)
  const promised = await ask('¿me vas a avisar del dentista?', talk('Listo, agendé un aviso para el dentista.'), { alarms: true })
  assert.doesNotMatch(promised.reply, /agendé/)
  const off = await ask('¿me vas a avisar del dentista?', talk(said), { alarms: true, alerts: { on: false } })
  assert.doesNotMatch(off.reply, /avisaré/)
  for (const answer of ['No te avisaré: tienes los avisos apagados.', 'Ahora no. Si los activas en Ajustes › «Avisos», te avisaré a las 17:50.']) {
    const told = await ask('¿me vas a avisar del dentista?', talk(answer), { alarms: true, alerts: { on: false } })
    assert.equal(told.calls, 1); assert.equal(told.reply, answer)
  }
  const other = await ask('tengo que llamar a la Cata', talk('Te avisaré mañana.'), { alarms: true })
  assert.doesNotMatch(other.reply, /avisaré/)
  // Pedir uno con su anticipación sigue siendo un cambio.
  const change = await ask('avísame media hora antes del dentista', wirePlan([wireAction({ type: 'edit_event', targetEventId: 'e-dentista', reminderOffsetMinutes: 30, sourceText: 'avísame media hora antes del dentista' })]), { alarms: true })
  assert.deepEqual(change.actions.map(action => [action.type, action.updates.reminderOffsets]), [['edit_event', [30]]])
})
