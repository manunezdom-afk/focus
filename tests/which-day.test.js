// Mover un solo día de algo que se repite, sin decir para cuándo; horas que salen de su agenda («después de la reunión»); y un
// aviso que es otra cosa por hacer. En seis conversaciones enteras la IA había entendido casi todo, y el servidor lo cambiaba o
// lo rechazaba. Los planes son los que devolvió la IA; las personas y las agendas son inventadas.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { afterSchedules } from '../api/_lib/novaContract.js'
import { endSaid, namesOneDay } from '../api/_lib/repeats.js'
import { asksWhatTheySaid, shouldEscalateNova } from '../api/_lib/novaRouter.js'
import { spanAsked, dayNote } from '../api/_lib/dayAsked.js'
import { leavesAlone, withoutLeft } from '../api/_lib/pointedAt.js'
import { asksToApply } from '../api/_lib/novaPendingReview.js'
import { appKeepsEnd } from '../api/_lib/saidEnd.js'

const HOY = '2026-12-28', MAN = '2026-12-29', MIE = '2026-12-30', JUE = '2026-12-31'
const clientNow = Date.parse('2026-12-28T17:05:00-03:00') // lunes
const plus = days => new Date(Date.parse(`${HOY}T12:00:00Z`) + days * 864e5).toISOString().slice(0, 10)
const said = lines => lines.map(([role, content], index) => ({ role, content, at: clientNow - (lines.length - index) * 40000 }))
const talk = (message, plan, { events = [], tasks = [], history = [], ...extra } = {}) => ask(message, plan, { clientNow, events, tasks, history: said(history), repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 121, ...extra })
const act = (type, sourceText, rest = {}) => wireAction({ type, title: '', targetEventId: null, targetTaskId: null, sourceText, ...rest })
const all = out => [...out.actions, ...out.proposed_actions], told = out => [out.reply, out.follow_up_question].filter(Boolean).join(' ')
const e = (id, title, date, time, rest = {}) => ({ id, title, date, time, ...rest })
const rehearsals = Array.from({ length: 50 }, (_, index) => plus(index)).filter(date => [1, 3].includes(new Date(`${date}T12:00:00Z`).getUTCDay())).slice(0, 14).map((date, index) => e(`en${index}`, 'Ensayo', date, '6:00 PM', { repeats: 'los lunes y los miércoles' }))
const monday = rehearsals.find(event => event.date === '2027-01-04').id
const before = [['user', 'necesito ajustar mis ensayos de lunes y miércoles, adelantar uno por Año Nuevo y sumar un ensayo extra'], ['assistant', '¿Qué ensayo quieres adelantar por Año Nuevo y para qué día y hora quieres el ensayo extra?']]

test('«adelanta el ensayo del lunes 4», sin decir para cuándo: se pregunta, y no se da por hecho', async () => {
  // La IA elegía el sábado, el viernes feriado o el jueves, y contestaba «queda adelantado» sin cambiar nada.
  for (const dateISO of ['2027-01-02', '2027-01-01', JUE]) for (const history of [[], before]) {
    const text = 'adelanta el ensayo del lunes 4 por Año Nuevo'
    const out = await talk(text, wirePlan([act('edit_event', text, { targetEventId: monday, dateISO, time: '18:00' })], { userConfirmationText: 'El ensayo del lunes 4 queda adelantado.' }), { events: rehearsals, history })
    assert.deepEqual(all(out), []); assert.equal(out.reply, '¿Para qué día adelanto «Ensayo» del lunes 4?')
  }
})

test('si dice para cuándo, se mueve solo ese día, aunque antes hablara de «mis ensayos de lunes y miércoles»', async () => {
  for (const [text, dateISO] of [['pasa el ensayo del lunes 4 para el martes', '2027-01-05'], ['adelanta el ensayo del lunes 4 al sábado 2', '2027-01-02'], ['adelanta dos días el ensayo del lunes 4', '2027-01-02']]) {
    const out = await talk(text, wirePlan([act('edit_event', text, { targetEventId: monday, dateISO })]), { events: rehearsals, history: before })
    assert.deepEqual(all(out).map(action => [action.id, action.updates.date, action.scope]), [[monday, dateISO, undefined]], text)
  }
  const later = await talk('mueve el del lunes 4 a las 7', wirePlan([act('edit_event', 'mueve el del lunes 4 a las 7', { targetEventId: monday, dateISO: '2027-01-04', time: '19:00' })]), { events: rehearsals, history: before })
  assert.deepEqual(all(later).map(action => [action.id, action.updates.time, action.scope]), [[monday, '7:00 PM', undefined]])
  // «A los martes y jueves» sí es la rutina entera.
  const whole = await talk('muévelos todos a los martes y jueves', wirePlan([act('edit_event', 'muévelos todos a los martes y jueves', { targetEventId: rehearsals[0].id })]), { events: rehearsals, history: before })
  assert.deepEqual(all(whole).map(action => [action.scope, action.recurrence.weekdays]), [['series', [2, 4]]])
})

test('con varias cosas en el mensaje se guarda lo claro y se pregunta solo por ese día', async () => {
  const text = 'Adelanta el del lunes 4 por Año Nuevo y el extra déjalo para el viernes 8 a las 18'
  const out = await talk(text, wirePlan([act('edit_event', 'Adelanta el del lunes 4 por Año Nuevo', { targetEventId: monday, dateISO: JUE, time: '18:00' }), act('create_event', 'el extra déjalo para el viernes 8 a las 18', { title: 'Ensayo', dateISO: '2027-01-08', time: '18:00' })]), { events: rehearsals, history: before })
  assert.deepEqual(out.actions.map(action => [action.type, action.event.title, action.event.date]), [['add_event', 'Ensayo', '2027-01-08']]); assert.equal(out.follow_up_question, '¿Para qué día adelanto «Ensayo» del lunes 4?')
})

test('«por Año Nuevo» no es «por un año», y qué frases hablan de un solo día', () => {
  assert.equal(endSaid('adelanta el ensayo por año nuevo', HOY), null); assert.deepEqual(endSaid('por un año', HOY), { until: '2027-12-27' })
  for (const text of ['mueve el del lunes 4 a las 7', 'cancela la clase del lunes', 'pásala al jueves']) assert.equal(namesOneDay(text), true, text)
  for (const text of ['los lunes mejor a las 7', 'cambia el ensayo de los lunes a las 7', 'muévelo a los martes', 'todos los lunes a las 8']) assert.equal(namesOneDay(text), false, text)
})

test('«después de la reunión» es a la hora en que termina', () => {
  const context = { todayISO: HOY, tomorrow: MAN, currentTime24: '15:00', tz: 'America/Santiago' }
  const events = [e('r', 'Reunión con Nico', HOY, '4:00 PM', { endTime: '5:00 PM' }), e('p', 'Hacer una pausa de 10 minutos', HOY, '5:17 PM'), e('d', 'Dentista', HOY, '6:30 PM'), e('i', 'Clase de inglés', MAN, '9:00 AM', { endTime: '10:30 AM' }), e('y', 'Clase de yoga', MAN, '12:00 PM', { endTime: '1:00 PM' }), e('n', 'Ensayo', MAN, '6:00 PM', { endTime: '8:00 PM' })]
  const at = text => afterSchedules(text, events, context)[0]?.time || null
  assert.equal(at('después de la reunión recuérdame llamar a Paula'), '17:00'); assert.equal(at('y después de la pausa avísame para seguir con la guía'), '17:27')
  assert.equal(at('mañana después del ensayo recuérdame lavar el uniforme'), '20:00'); assert.equal(at('cuando termine la clase de inglés mañana, me acuerdas de pagar la luz'), '10:30')
  // No se sabe cuándo termina, hay dos, es otra cosa, o no lo quiere.
  for (const text of ['después del dentista avísame de comprar pan', 'mañana después de la clase avísame', 'después de la reunión con Pedro avísame', 'después de almuerzo recuérdame llamar', 'después de eso avísame', 'no me avises después de la reunión']) assert.equal(at(text), null, text)
})

test('una hora contada desde ahora o desde algo que ya está no se vuelve a preguntar', async () => {
  const events = [e('g', 'Empezar con la guía', HOY, '5:15 PM'), e('p', 'Hacer una pausa de 10 minutos', HOY, '6:20 PM'), e('c', 'Clase online', HOY, '7:00 PM', { endTime: '8:30 PM' })]
  const times = async (text, title, time) => { const out = await talk(text, wirePlan([act('create_reminder', text, { title, dateISO: HOY, time })]), { events }); return out.actions[0]?.event.time || out.reply }
  assert.equal(await times('ya, después de 45 minutos avísame para tomar agua ?', 'Tomar agua', '17:50'), '5:50 PM') // desde ahora
  assert.equal(await times('ya, después de 45 minutos avísame para tomar agua ?', 'Tomar agua', '18:00'), '6:00 PM') // desde que empieza la guía
  assert.equal(await times('y después de la pausa avísame para seguir con la guía', 'Seguir con la guía', '18:30'), '6:30 PM'); assert.equal(await times('después de la clase avísame de comprar pan', 'Comprar pan', '20:30'), '8:30 PM')
  // Una hora que no sale de ninguna parte sí se pregunta.
  assert.match(await times('ya, después de 45 minutos avísame para tomar agua', 'Tomar agua', '19:40'), /\?$/); assert.match(await times('después de la clase avísame de comprar pan', 'Comprar pan', '19:30'), /\?$/)
})

test('«otro aviso para revisar lo del vuelo» es otra cosa por hacer: el vuelo queda como estaba', async () => {
  const flight = e('v', 'Vuelo', JUE, '12:30 AM')
  for (const text of ['déjame otro aviso el miércoles al mediodía para revisar lo del vuelo y el hotel antes de salir', 'quería un recordatorio el miércoles 30 al mediodía para revisar el vuelo y el hotel']) {
    const out = await talk(text, wirePlan([act('create_reminder', text, { title: 'Revisar el vuelo y el hotel', dateISO: MIE, time: '12:00' })]), { events: [flight] })
    assert.deepEqual(out.actions.map(action => [action.type, action.event?.title, action.event?.date, action.event?.time]), [['add_event', 'Revisar el vuelo y el hotel', MIE, '12:00 PM']], text)
  }
  // «Avísame del vuelo el miércoles al mediodía» sí es un aviso del vuelo.
  const own = await talk('avísame del vuelo el miércoles al mediodía', wirePlan([act('create_reminder', 'avísame del vuelo el miércoles al mediodía', { title: 'Vuelo', dateISO: MIE, time: '12:00' })]), { events: [flight] })
  assert.deepEqual(all(own).map(action => [action.id, action.updates?.reminderOffsets]), [['v', [750]]])
})

test('«antes del almuerzo tipo doce recuérdame lo de Marta» es un aviso de ese almuerzo, y no otro almuerzo a las 12', async () => {
  const events = [e('a', 'Almuerzo con Marta', MAN, '1:00 PM', { endTime: '2:30 PM' })], tasks = [{ id: 't', label: 'Llamar al gasfíter', date: MIE }]
  const text = 'ya entonces mañana antes del almuerzo tipo doce recuérdame lo de Marta y después de la clase del miércoles me dejas presente lo del gasfíter pero sin ponerle hora todavía'
  const out = await talk(text, wirePlan([act('create_reminder', 'mañana antes del almuerzo tipo doce recuérdame lo de Marta', { title: 'Almuerzo con Marta', dateISO: MAN, time: '12:00' }),
    act('edit_task', 'después de la clase del miércoles me dejas presente lo del gasfíter pero sin ponerle hora todavía', { targetTaskId: 't', title: 'Llamar al gasfíter después de la clase', dateISO: MIE })]), { events, tasks })
  assert.deepEqual(out.actions.map(action => [action.type, action.id, action.updates]), [['edit_event', 'a', { reminderOffsets: [60] }]]); assert.match(told(out), /«Llamar al gasfíter» ya está entre tus tareas/)
})

test('lo que contesta a la pregunta de Focus toma el nombre de ahí, y va una sola vez', async () => {
  const history = [['user', 'déjame un aviso para salir al aeropuerto'], ['assistant', '¿A qué hora quieres que te avise el miércoles para salir al aeropuerto?']], text = 'avísame a las 21:30 el miércoles'
  const ring = act('create_reminder', text, { title: 'Salir al aeropuerto', dateISO: MIE, time: '21:30' })
  // La IA lo escribía también como actividad: quedaban dos.
  for (const actions of [[ring], [act('create_event', text, { title: 'Salir al aeropuerto', dateISO: MIE, time: '21:30' }), ring]]) {
    const out = await talk(text, wirePlan(actions), { history })
    assert.deepEqual(out.actions.map(action => [action.event.title, action.event.date, action.event.time, action.event.icon]), [['Salir al aeropuerto', MIE, '9:30 PM', 'alarm']]); assert.equal(out.calls, 1)
  }
})

test('«déjalo nomás pendiente», y ya lo estaba: no «vuelve» a estar pendiente', async () => {
  const text = 'ah ya, déjalo nomás pendiente', plan = wirePlan([act('complete_task', 'déjalo nomás pendiente', { targetTaskId: 't', done: false })]), history = [['user', 'me anotas lavar el uniforme'], ['assistant', '«Lavar el uniforme» ya está entre tus tareas.']]
  const out = await talk(text, plan, { tasks: [{ id: 't', label: 'Lavar el uniforme' }], history }); assert.deepEqual(all(out), []); assert.equal(out.reply, '«Lavar el uniforme» ya está entre tus tareas.')
  assert.deepEqual(all(await talk(text, plan, { tasks: [{ id: 't', label: 'Lavar el uniforme', done: true }], history })).map(action => [action.type, action.done]), [['complete_task', false]])
})

test('«…, ¿cierto?» al final de un pedido no lo vuelve una pregunta', () => {
  const back = '¿Quieres que te avise mañana a las 16:00 sobre la junta?'
  assert.equal(asksWhatTheySaid('entonces me avisas mañana a las 4 de la tarde cierto?', back), true); assert.equal(asksWhatTheySaid('¿me avisas mañana a las 4 o a las 5?', back), false)
  // Contestó que no lo había, o lo ofreció: es lo que acaba de pedir. A una pregunta de verdad sí se le contesta.
  const says = (message, reply) => shouldEscalateNova({ result: { mode: 'chat_only', shouldAskUser: false, reply, actions: [], proposed_actions: [], validation: { ok: true, issues: [] } }, route: {}, nextRoute: {}, body: { message, history: [], events: [], tasks: [] } })
  for (const reply of ['No tengo un aviso agendado para las 16:00; si quieres, puedo añadirlo.', 'No. La junta quedó para mañana a las 17:00, así que no hay un aviso a las 16:00 configurado.', 'No: la junta es a las 17:00. ¿Quieres que te avise a las 16:00, una hora antes?']) assert.equal(says('ya, entonces me avisas mañana a las 4 de la tarde cierto?', reply), true, reply)
  assert.equal(says('¿tengo algún aviso mañana a las 4?', 'No, no hay ningún aviso a las 16:00.'), false); assert.equal(says('gracias', 'No hay avisos a las 16:00.'), false)
})

test('«avísame 30 minutos antes de la clase de hoy a las 7»: la hora es de la clase, y el aviso va media hora antes', async () => {
  const events = [e('clase', 'Clase online', HOY, '7:00 PM', { endTime: '8:30 PM' }), e('reu', 'Reunión de equipo', MAN, '3:00 PM', { endTime: '4:00 PM' }), e('den', 'Dentista', MIE, '11:00 AM')]
  for (const [text, id, minutes] of [['Avísame 30 minutos antes de la clase online de hoy a las 7 porfa', 'clase', 30], ['me avisas un rato antes de la clase de hoy a las 7', 'clase', 15], ['recuérdame la clase de hoy a las 7, 30 minutos antes', 'clase', 30],
    ['avísame con 30 minutos de anticipación de la clase de hoy a las 7', 'clase', 30], ['avísame una hora antes de la reunión de mañana a las 3', 'reu', 60], ['avísame dos horas antes del dentista del miércoles a las 11', 'den', 120], ['avísame un día antes del dentista del miércoles a las 11', 'den', 1440]]) {
    const out = await talk(text, wirePlan([act('edit_event', text, { targetEventId: id, reminderOffsetMinutes: minutes, alert: 'notification' })]), { events })
    // Contestaba «ya está en tu agenda, te aviso a las 18:50 y a las 19:00», y no cambiaba el aviso.
    assert.deepEqual(out.actions.map(action => [action.type, action.id, action.updates.reminderOffsets]), [['edit_event', id, [minutes]]], text)
  }
  // «Avísame a las 9» de algo de las 21:00 sigue siendo a su hora, y a una hora del día también.
  const pill = [e('p', 'Tomar la pastilla', HOY, '9:00 PM')], at = await talk('avísame a las 9 de la pastilla', wirePlan([act('edit_event', 'avísame a las 9 de la pastilla', { targetEventId: 'p', reminderOffsetMinutes: 0, alert: 'notification' })]), { events: pill })
  assert.deepEqual(all(at).flatMap(action => action.updates?.reminderOffsets || []).filter(offset => offset > 60), [])
  const day = await talk('avísame el miércoles a las 8 del dentista', wirePlan([act('edit_event', 'avísame el miércoles a las 8 del dentista', { targetEventId: 'den', reminderOffsetMinutes: 60, alert: 'notification' })]), { events })
  assert.deepEqual(all(day).map(action => action.updates.reminderOffsets), [[180]])
})

test('«avísame un ratito antes» es un aviso de la salida, y no otra salida quince minutos antes', async () => {
  const events = [e('s', 'Salir al aeropuerto', HOY, '9:30 PM'), e('v', 'Vuelo', MAN, '12:30 AM')], text = 'entonces salgo hoy a las 21:30 y el vuelo es mañana a las 00:30, ¿cierto? avísame un ratito antes para no olvidarme'
  for (const time of ['21:15', '21:00']) {
    const out = await talk(text, wirePlan([act('create_reminder', 'avísame un ratito antes', { title: 'Salir al aeropuerto', dateISO: HOY, time })]), { events })
    assert.deepEqual(all(out).map(action => [action.type, action.id, action.updates?.reminderOffsets]), [['edit_event', 's', [time === '21:15' ? 15 : 30]]])
  }
  // «Llegar media hora antes» es otra cosa por hacer.
  const arrive = 'al vuelo tengo que llegar media hora antes, avísame', own = await talk(arrive, wirePlan([act('create_event', arrive, { title: 'Llegar al vuelo', dateISO: MAN, time: '00:00' })]), { events: [e('v', 'Vuelo', MAN, '12:30 AM')] })
  assert.equal(all(own).some(action => action.type === 'edit_event'), false)
})

test('«a las 21:00 recuérdame confirmar el hotel, y a las 21:15 salir»: cada aviso con lo suyo', async () => {
  const events = [e('h', 'Confirmar el hotel', HOY, '9:00 PM'), e('c', 'Comprar adaptador', HOY, '9:00 PM'), e('s', 'Salir al aeropuerto', HOY, '9:15 PM')]
  const text = 'entonces a las 21:00 recuérdame confirmar el hotel y comprar el adaptador, y a las 21:15 salir al aeropuerto'
  const out = await talk(text, wirePlan([act('create_reminder', 'a las 21:00 recuérdame confirmar el hotel', { title: 'Confirmar el hotel', dateISO: HOY, time: '21:00' }), act('create_reminder', 'comprar el adaptador', { title: 'Comprar adaptador', dateISO: HOY, time: '21:00' }), act('create_reminder', 'a las 21:15 salir al aeropuerto', { title: 'Salir al aeropuerto', dateISO: HOY, time: '21:15' })]), { events })
  // Dejaba la salida con un aviso a las 21:00.
  assert.deepEqual(all(out), []); assert.match(out.reply, /^Ya está así: «Confirmar el hotel»/)
})

test('algo de hoy que ya empezó: ni se repite mañana ni cambia de mitad del día', async () => {
  const lesson = [e('c', 'Clase de cerámica', HOY, '5:00 PM', { endTime: '7:00 PM' })], text = 'ahora entro a cerámica, antes que se me pase de nuevo, alcanzo todavía cierto'
  const same = await talk(text, wirePlan([act('create_event', 'ahora entro a cerámica', { title: 'Clase de cerámica', dateISO: HOY, time: '17:00', durationMinutes: 120 })], { userConfirmationText: 'Sí, todavía alcanzas: la clase termina a las 19:00.' }), { events: lesson })
  assert.deepEqual(all(same), []); assert.equal(same.reply, 'Sí, todavía alcanzas: la clase termina a las 19:00.')
  // También si la IA le pone la hora de ahora.
  const now = await talk(text, wirePlan([act('create_event', 'ahora entro a cerámica', { title: 'Clase de cerámica', dateISO: HOY, time: '17:05', durationMinutes: 115 })], { userConfirmationText: 'Sí, todavía alcanzas.' }), { events: lesson })
  assert.deepEqual(all(now), []); assert.equal(now.reply, 'Sí, todavía alcanzas.')
  // «Turnos de 8 a 20», y a las cinco de la tarde el de hoy va por la mitad: quedaba de 20:00 a medianoche.
  const history = [['user', 'anótame mis turnos: dos días de mañana de 8 a 20'], ['assistant', '¿Qué día comienzan los turnos?']], shifts = 'parten hoy lunes 28'
  const out = await talk(shifts, wirePlan([act('create_event', shifts, { title: 'Turno de mañana', dateISO: HOY, time: '08:00', durationMinutes: 720 }), act('create_event', shifts, { title: 'Turno de mañana', dateISO: MAN, time: '08:00', durationMinutes: 720 })]), { history })
  assert.deepEqual(all(out).map(action => [action.event.date, action.event.time, action.event.endTime]), [[HOY, '8:00 AM', '8:00 PM'], [MAN, '8:00 AM', '8:00 PM']])
})

test('el término dicho en otro mensaje no se pierde: esas apps lo botan si no se revisa', async () => {
  const history = [['user', 'agéndame reunión con Paula de 3 a 4 de la tarde'], ['assistant', '¿Qué día es la reunión con Paula?']], text = 'el jueves', plan = wirePlan([act('create_event', text, { title: 'Reunión con Paula', dateISO: JUE, time: '15:00', durationMinutes: 60 })])
  const now = await talk(text, plan, { history, iosBuild: 121 }), next = await talk(text, plan, { history, iosBuild: 122 }), web = await talk(text, plan, { history, iosBuild: null })
  assert.deepEqual([now.mode, now.proposed_actions[0]?.event.endTime], ['proposal', '4:00 PM']); for (const out of [next, web]) assert.deepEqual([out.mode, out.actions[0]?.event.endTime], ['chat_with_action', '4:00 PM'])
  for (const said of ['el jueves de 3 a 4', 'hasta las 5', 'una clase de 2 horas', 'termina a las 6']) assert.equal(appKeepsEnd(said, '', 121), true, said)
  assert.equal(appKeepsEnd('el jueves', '¿Qué día es?', 121), false); assert.equal(appKeepsEnd('sí', 'Hay una charla de 17:00 a 18:30. ¿Te la agendo?', 121), true); assert.equal(appKeepsEnd('sí', 'Hay una charla de 17:00 a 18:30. ¿Te la agendo?', 119), false)
})

test('«ya, aplícalo nomás», y ya lo aplicó con el botón: no repite los cambios en otras fechas', async () => {
  const history = [['user', 'pásalo al martes 29'], ['assistant', 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.'], ['assistant', 'Actualicé «Ensayo»: mañana a las 18:00 (antes, el jueves 31 a las 18:00).']]
  const text = 'ya, aplícalo nomás y después me cuentas cómo quedaron las próximas dos semanas'
  const out = await talk(text, wirePlan([act('edit_event', 'ya, aplícalo nomás', { targetEventId: rehearsals[0].id, dateISO: MAN, time: '18:00' })], { userConfirmationText: 'Tienes ensayo hoy y mañana a las 18:00.' }), { events: rehearsals, history })
  assert.deepEqual(all(out), []); assert.equal(out.reply, 'Ya está aplicado. Tienes ensayo hoy y mañana a las 18:00.')
  const none = await talk(text, wirePlan([], { userConfirmationText: 'No hay una propuesta pendiente que aplicar. Tienes ensayo hoy y mañana a las 18:00.' }), { events: rehearsals, history })
  assert.equal(none.reply, 'Ya está aplicado. Tienes ensayo hoy y mañana a las 18:00.')
  for (const said of ['ya, aplícalo nomás', 'dale, confírmalo', 'aplica los cambios', 'confirmo']) assert.equal(asksToApply(said), true, said)
  for (const said of ['aplícame el descuento', 'me aplico en la tarde', 'ya, muévelo al jueves']) assert.equal(asksToApply(said), false, said)
})

test('«solo el del lunes 4, el de hoy déjalo igual»: el de hoy no se toca, y si no hay uno el lunes 4 se dice', async () => {
  const text = 'solo el del lunes 4, el de hoy déjalo igual', history = [['assistant', '«Ensayo» se repite. ¿Cambio solo el de hoy o todos los que vienen?']], events = rehearsals.filter(event => event.date !== '2027-01-04')
  for (const targetEventId of [events[0].id, events[2].id]) {
    const out = await talk(text, wirePlan([act('edit_event', 'solo el del lunes 4', { targetEventId, dateISO: '2027-01-04', time: '18:00' })]), { events, history })
    assert.deepEqual(all(out), []); assert.equal(out.reply, 'No veo «Ensayo» el lunes 4. ¿Cuál cambio?')
  }
  const there = await talk('solo el del lunes 4 a las 7, el de hoy déjalo igual', wirePlan([act('edit_event', 'solo el del lunes 4 a las 7', { targetEventId: rehearsals[0].id, time: '19:00' })]), { events: rehearsals, history })
  assert.deepEqual(all(there).map(action => [action.id, action.updates.time, action.scope]), [[monday, '7:00 PM', undefined]])
  assert.equal(leavesAlone('lo del jueves no lo toques', e('x', 'Dentista', JUE, '9:00 AM'), HOY), true); assert.equal(leavesAlone('lo del jueves déjalo a las 7', e('x', 'Dentista', JUE, '9:00 AM'), HOY), false)
  assert.equal(withoutLeft('mueve el de mañana, el de hoy déjalo igual').trim(), 'mueve el de manana,')
})

test('«con el de las 18:50 estoy bien»: se queda solo con ese aviso', async () => {
  const events = [e('c', 'Clase online', HOY, '7:00 PM', { endTime: '8:30 PM' })], history = [['user', 'avísame de la clase'], ['assistant', '«Clase online» ya está en tu agenda hoy a las 19:00. Te aviso a las 18:50 y a las 19:00.']]
  for (const [text, minutes] of [['No, con el de las 18:50 estoy bien', 10], ['solo el de las 7', 0]]) for (const reminderOffsetMinutes of [10, 30]) {
    const out = await talk(text, wirePlan([act('edit_event', text, { targetEventId: 'c', reminderOffsetMinutes })]), { events, history })
    assert.deepEqual(out.actions.map(action => [action.id, action.updates.reminderOffsets]), [['c', [minutes]]], text)
  }
})

test('«las próximas dos semanas» también las cuenta el servidor', () => {
  const days = text => spanAsked(text, [], HOY)?.dates.length || 0
  for (const [text, count] of [['cuéntame las próximas dos semanas', 14], ['después me cuentas cómo quedaron las próximas dos semanas', 14], ['¿cómo vienen los próximos 10 días?', 10], ['¿qué tengo estas tres semanas?', 21], ['qué tengo esta quincena?', 15]]) assert.equal(days(text), count, text)
  for (const text of ['en dos semanas más tengo dentista', 'agéndame yoga las próximas dos semanas', 'cada dos semanas voy al dentista']) assert.equal(days(text), 0, text)
  const note = dayNote('cuéntame las próximas dos semanas', { events: rehearsals, tasks: [] }, { todayISO: HOY, currentTime24: '09:00' })
  assert.match(note, /Son 4 actividades/); assert.match(note, /sin nada: mañana martes 2026-12-29, jueves 2026-12-31/)
})
