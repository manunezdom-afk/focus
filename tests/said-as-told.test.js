// Lo que la persona dijo entero queda como lo dijo: el aviso a su hora del reloj, cada día con su hora, la salida que se corre con el
// bus, y lo que dejó «para después» sin anotar. Salieron de repetir conversaciones con la IA: a veces acertaba y a veces no.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { departureOf, isTheTrip, leavesWith } from '../api/_lib/whichOne.js'
import { withoutFalseYes } from '../api/_lib/dayAsked.js'
import { asksWhatTheySaid } from '../api/_lib/novaRouter.js'
import { endSaid, startSaid, unsaidHours } from '../api/_lib/repeats.js'

const HOY = '2026-12-28', MAN = '2026-12-29', MIE = '2026-12-30', JUE = '2026-12-31', VIE = '2027-01-01'
const clientNow = Date.parse('2026-12-28T17:05:00-03:00') // lunes
const e = (id, title, date, time, rest = {}) => ({ id, title, date, time, ...rest })
const said = lines => lines.map(([role, content], index) => ({ role, content, at: clientNow - (lines.length - index) * 40000 }))
const talk = (message, plan, { events = [], tasks = [], history = [], ...extra } = {}) => ask(message, plan, { clientNow, events, tasks, history: said(history), repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 120, ...extra })
const act = (type, rest = {}) => wireAction({ type, title: '', targetEventId: null, targetTaskId: null, ...rest })
const all = out => [...out.actions, ...out.proposed_actions]
const bus = e('bus', 'Viaje a Valdivia', JUE, '8:00 AM'), leave = e('sal', 'Salir al terminal', JUE, '6:20 AM')
const trash = [e('b1', 'Sacar la basura', MAN, '9:00 PM', { repeats: 'los martes y viernes' }), e('b2', 'Sacar la basura', VIE, '9:00 PM', { repeats: 'los martes y viernes' })]

test('el aviso queda a la hora que dijo, aunque la actividad cambie de la tarde a la mañana', async () => {
  const text = 'tipo 7, pero recuérdame el miércoles a las 6 de la tarde'
  const history = [['user', '¿cuándo debería salir al terminal?'], ['assistant', '¿A qué hora quieres salir hacia el terminal?']]
  // El bus sale a las 8 de la mañana: «tipo 7» es de la mañana, y el aviso sigue siendo el miércoles a las 18:00 (13 horas antes).
  for (const time of ['19:00', '07:00']) {
    const out = await talk(text, wirePlan([act('create_event', { title: 'Salir al terminal', dateISO: JUE, time, sourceText: 'tipo 7' }), act('create_reminder', { title: 'Salir al terminal', dateISO: MIE, time: '18:00', alert: 'notification', sourceText: 'recuérdame el miércoles a las 6 de la tarde' })]), { events: [bus], history })
    assert.equal(all(out).length, 1); const { event } = all(out)[0]
    assert.deepEqual([event.date, event.time, event.reminderOffsets], [JUE, '7:00 AM', [780]], time)
  }
})

test('si el bus cambió de hora, la salida se corre lo mismo', async () => {
  const text = 'me cambiaron el bus para las 10:30, ¿puedes cambiar la hora de salir al terminal?', events = [bus, leave]
  assert.equal(isTheTrip(bus, text, events), true); assert.equal(isTheTrip(leave, text, events), false); assert.equal(isTheTrip(bus, 'cambia la salida a las 7', events), false)
  assert.equal(isTheTrip(bus, text, [...events, e('v', 'Vuelo a Lima', '2027-01-20', '9:00 AM')]), false)
  assert.equal(leavesWith(leave, text, events, [630]), '08:50')
  // Dijo a qué hora sale, o no habla de un cambio: decide la IA.
  assert.equal(leavesWith(leave, 'salgo a las 7 al bus', events, [420]), null); assert.equal(leavesWith(leave, text, [leave], [630]), null)
  // La IA calculó otra hora: queda con el mismo margen que tenía. Y el bus, si también lo movió, a la suya.
  const out = await talk(text, wirePlan([act('edit_event', { targetEventId: 'bus', time: '10:30', sourceText: 'me cambiaron el bus para las 10:30' }), act('edit_event', { targetEventId: 'sal', time: '09:55', sourceText: text })]), { events })
  assert.deepEqual(all(out).map(({ id, updates }) => [id, updates.time]), [['bus', '10:30 AM'], ['sal', '8:50 AM']]); assert.equal(out.calls, 1)
  // Movió solo el bus: la salida que también pidió va igual.
  const half = await talk(text, wirePlan([act('edit_event', { targetEventId: 'bus', time: '10:30', sourceText: text })]), { events })
  assert.deepEqual(all(half).map(({ id, updates }) => [id, updates.time]), [['bus', '10:30 AM'], ['sal', '8:50 AM']])
  // Y si no la pidió, se ofrece.
  const only = 'me cambiaron el bus para las 10:30', offered = await talk(only, wirePlan([act('edit_event', { targetEventId: 'bus', time: '10:30', sourceText: only })]), { events })
  assert.deepEqual(all(offered).map(({ id }) => id), ['bus']); assert.equal(offered.follow_up_question, '¿Muevo también «Salir al terminal» a las 08:50?')
  assert.equal(departureOf(act('edit_event', { targetEventId: 'sal', time: '07:00' }), text, events), null)
})

test('no pregunta de vuelta lo que le acaban de pedir', async () => {
  for (const [message, reply, expected] of [['no, el café mejor a las 7', '¿Quieres mover el café con Leo al miércoles 30 de diciembre a las 19:00?', true], ['la basura a las 9', '¿Quieres que quede a las 21:00?', true],
    // Un choque, dos opciones o una pregunta de verdad: sí hace falta.
    ['el café a las 7', 'A esa hora tienes la reunión. ¿Quieres moverlo a las 19:00 aunque choca?', false], ['el café a las 7', '¿Quieres que sea a las 7:00 o a las 19:00?', false], ['¿puedo el café a las 7?', '¿Quieres moverlo a las 19:00?', false], ['el café más tarde', '¿Quieres moverlo a las 19:00?', false], ['el café a las 7', '¿Para qué día?', false]]) assert.equal(asksWhatTheySaid(message, reply), expected, `${message} → ${reply}`)
  // Con una propuesta en pantalla, ofrecer prepararla es no haberla ajustado. Sin ella, esa pregunta puede ser otra cosa.
  const idle = 'Entendido: el café queda el miércoles a las 19:00. ¿Quieres que prepare la propuesta con ese cambio?'
  assert.equal(asksWhatTheySaid('no, el café mejor a las 7', idle, true), true); assert.equal(asksWhatTheySaid('no, el café mejor a las 7', '¿Quieres dejar la propuesta con el café a las 19:00, manteniendo también lo demás?', true), true); assert.equal(asksWhatTheySaid('me levanté a las 7', 'Uf, a las 7:00. ¿Quieres que te deje una siesta?'), false)
  const cafe = e('cafe', 'Café con Leo', MIE, '6:00 PM'), text = 'no, el café mejor a las 7'
  const out = await talk(text, [wirePlan([], { mode: 'clarification', needsClarification: true, clarificationQuestion: '¿Quieres mover el café con Leo a las 19:00?' }), wirePlan([act('edit_event', { targetEventId: 'cafe', time: '19:00', sourceText: text })])], { events: [cafe] })
  assert.equal(out.calls, 2); assert.deepEqual(all(out).map(({ id, updates }) => [id, updates.time]), [['cafe', '7:00 PM']])
})

test('un «sí» que lo que sigue desmiente, no va', () => {
  const day = '¿la compro el 30, cierto?'
  assert.equal(withoutFalseYes('Sí, la tarea está anotada para el jueves 31. ¿Quieres que la pase al miércoles 30?', day, HOY), 'La tarea está anotada para el jueves 31. ¿Quieres que la pase al miércoles 30?')
  assert.equal(withoutFalseYes('Sí, la reunión es a las 16:00.', 'la reunión es a las 3, ¿cierto?', HOY), 'La reunión es a las 16:00.')
  for (const [reply, message] of [['Sí, la tienes el miércoles 30.', day], ['Sí, la reunión es a las 15:00.', 'la reunión es a las 3, ¿cierto?'], ['Sí, y el jueves 31 cierran temprano.', day], ['La tienes el jueves 31.', day], ['Sí, el jueves 31.', 'la compro el 30 entonces'], ['Sí, puedes.', '¿puedo ir el 30?']]) assert.equal(withoutFalseYes(reply, message, HOY), reply)
})

test('cada día con su hora ya está dicho entero: no se pregunta de vuelta', async () => {
  const text = 'la basura déjala los martes a las 9 de la noche y los viernes a las 8 de la noche'
  assert.equal(unsaidHours(text, trash, HOY)?.id, 'b1')
  for (const other of ['¿la basura es los martes a las 9 y los viernes a las 8?', 'la basura déjala a las 8', 'las plantas los martes a las 9 y los viernes a las 8', 'la basura déjala los martes a las 9 y los sábados a las 8']) assert.equal(unsaidHours(other, trash, HOY), null, other)
  const out = await talk(text, wirePlan([], { mode: 'clarification', needsClarification: true, clarificationQuestion: '¿Quieres que quede los martes a las 21:00 y los viernes a las 20:00?' }), { events: trash })
  assert.equal(out.calls, 1); assert.deepEqual(all(out).map(({ type, scope, weekdays, updates }) => [type, scope, weekdays, updates.time]), [['edit_event', 'series', [5], '8:00 PM']])
})

test('«lo otro después te digo» no se anota todavía', async () => {
  const text = 'la basura a las 9 de la noche, lo otro después te digo'
  const history = [['user', 'quiero anotar regar las plantas todos los lunes y sacar la basura los martes y viernes'], ['assistant', '¿A qué hora te recuerdo «Regar las plantas» todos los lunes y «Sacar la basura» los martes y los viernes?']]
  const out = await talk(text, wirePlan([act('create_reminder', { title: 'Sacar la basura', dateISO: MAN, time: '21:00', sourceText: 'la basura a las 9 de la noche' }), act('create_task', { title: 'Regar las plantas', dateISO: MAN, sourceText: 'lo otro después te digo' })]), { history })
  assert.deepEqual(all(out).map(action => action.event?.title || action.task?.label), ['Sacar la basura'])
})

test('«déjala como está» no cambia nada, aunque la IA repita su hora y su duración', async () => {
  const text = 'ya, pero el miércoles la reunión termina a la 1 y a esa hora busco a los niños, déjala como está por ahora'
  const events = [e('reu', 'Reunión de equipo', MIE, '12:00 PM', { endTime: '1:00 PM' }), e('n1', 'Buscar a los niños', MIE, '1:00 PM'), e('n2', 'Buscar a los niños', '2027-01-04', '4:00 PM')]
  const out = await talk(text, wirePlan([act('edit_event', { targetEventId: 'reu', time: '12:00', durationMinutes: 60, sourceText: text })], { userConfirmationText: 'La reunión sigue de 12:00 a 13:00; quedan justo seguidas.' }), { events })
  assert.deepEqual(all(out), []); assert.doesNotMatch(out.reply, /¿A cuál te refieres/)
})

test('un día de una sola cifra al final del mensaje también es una fecha', () => {
  for (const text of ['hasta el 5', 'hasta el 5.', 'el trabajo es hasta el 5']) assert.deepEqual(endSaid(text, HOY), { until: '2027-01-05' }, text)
  for (const text of ['desde el 5', 'solo los lunes desde el 5', 'a partir del 5']) assert.equal(startSaid(text, HOY), '2027-01-05', text)
  assert.equal(endSaid('hasta las 5', HOY), null); assert.equal(startSaid('trabajo desde las 8', HOY), null)
})
