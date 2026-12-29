// Lo que la persona señala sin decir su nombre, en medio de una conversación. Los planes son los que devolvió la IA; los
// nombres y las agendas son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { atToldMoments, missingNote, movedAlready, movesWith, noticeNote, pointsByDay, pointsByMoment, settleNotices } from '../api/_lib/pointedAt.js'
import { claimsDone } from '../api/_lib/novaContract.js'
import { spokenSpot } from '../api/_lib/place.js'
import { asksBlocks, preparesFor } from '../api/_lib/novaAdvice.js'
import { clockMentions, explicitClockEvidence } from '../api/_lib/novaCaptureEvidence.js'

const HOY = '2026-12-28', MAN = '2026-12-29', MIE = '2026-12-30', JUE = '2026-12-31', VIE = '2027-01-01'
const clientNow = Date.parse('2026-12-28T17:05:00-03:00') // lunes
const context = { todayISO: HOY, tomorrow: MAN, currentTime24: '17:05' }
const e = (id, title, date, time, rest = {}) => ({ id, title, date, time, ...rest })
const said = lines => lines.map(([role, content], index) => ({ role, content, at: clientNow - (lines.length - index) * 40000 }))
const talk = (message, plan, { events = [], tasks = [], history = [], ...extra } = {}) => ask(message, plan, { clientNow, events, tasks, history: said(history), repeats: true, late: true, ...extra })
const event = (title, dateISO, time, sourceText, rest = {}) => wireAction({ type: 'create_event', title, dateISO, time, sourceText, ...rest })
const reminder = (title, dateISO, time, sourceText, rest = {}) => event(title, dateISO, time, sourceText, { type: 'create_reminder', ...rest })
const edit = (targetEventId, sourceText, rest = {}) => wireAction({ type: 'edit_event', title: '', targetEventId, sourceText, category: 'otro', ...rest })
const all = out => [...out.actions, ...out.proposed_actions]
const told = out => [out.reply, out.follow_up_question].filter(Boolean).join(' ')

test('«el de mañana a las 16» es el que está a esa hora', async () => {
  const events = [e('taller', 'Taller', MAN, '6:00 PM'), e('hoy', 'Estudiar', HOY, '6:00 PM'), e('cuatro', 'Estudiar', MAN, '4:00 PM'), e('ocho', 'Estudiar', MAN, '8:00 PM'), e('cena', 'Cena', HOY, '8:00 PM'), e('control', 'Control', JUE, '10:00 AM')]
  for (const [text, want] of [['el de mañana a las 16 me choca con algo, ¿lo puedes mover a las 14?', 'cuatro'], ['lo de las 8 déjalo para mañana', 'cena'], ['la del jueves a las 10 pásala al viernes', 'control'],
    ['lo que tengo mañana a las 6 cámbialo a las 7', 'taller'], ['el de las 4 de mañana', 'cuatro'], ['mueve el del 31 a las 10 para las 11', 'control'], ['borra lo de mañana', ''], ['reunión mañana a las 8', ''], ['lo de las 9', '']])
    assert.equal(events.filter(item => pointsByMoment(item, text, events, context)).map(item => item.id).join(), want, text)
  const out = await talk('el de mañana a las 16 me choca con algo, lo podis mover a las 14?', wirePlan([edit('cuatro', 'el de mañana a las 16 me choca con algo, lo podis mover a las 14', { time: '14:00', dateISO: MAN })]), { events })
  assert.equal(out.calls, 1); assert.deepEqual(out.actions.map(action => [action.id, action.updates.time]), [['cuatro', '2:00 PM']])
})

test('«corre todo una hora y lo de las 8 déjalo para mañana» hace las dos cosas', async () => {
  const events = [e('repuesto', 'Buscar el repuesto', HOY, '5:30 PM'), e('cena', 'Cena con Marta', HOY, '8:00 PM')]
  const out = await talk('voy atrasado, iba a salir ahora nomás. corre todo lo de hoy una hora y lo de las 8 déjalo para mañana', wirePlan([
    wireAction({ type: 'save_memory', title: '', memoryKey: 'dia_atrasado', memoryValue: '+60', memoryCategory: 'preference', sourceText: 'corre todo lo de hoy una hora' }),
    edit('cena', 'lo de las 8 déjalo para mañana', { dateISO: MAN })]), { events })
  assert.deepEqual(out.actions.map(action => action.memory?.value || [action.id, action.updates.date]), [['cena', MAN], '+60'])
})

test('«avísame el miércoles a las 6» es un aviso de lo del jueves, no otra actividad', async () => {
  const lines = 'el jueves a las 7 de la mañana salgo al terminal, avísame el miércoles a las 6 de la tarde'
  const one = await talk(lines, wirePlan([event('Salir al terminal', JUE, '07:00', 'el jueves a las 7 de la mañana salgo al terminal'), reminder('Salir al terminal', MIE, '18:00', 'avísame el miércoles a las 6 de la tarde')]))
  assert.equal(one.calls, 1); assert.deepEqual(one.actions.map(action => [action.event.date, action.event.time, action.event.reminderOffsets]), [[JUE, '7:00 AM', [780]]])
  // «Tipo 7» es la hora de salir, y «a las 6», la del aviso.
  const two = await talk('tipo 7, pero recuérdame el miércoles a las 6 de la tarde', wirePlan([event('Salir al terminal', JUE, '07:00', 'tipo 7'), reminder('Salir al terminal', MIE, '18:00', 'recuérdame el miércoles a las 6 de la tarde')]),
    { events: [e('viaje', 'Viaje a Valdivia', JUE, '8:00 AM')], history: [['user', 'ya, y me puedes avisar cuándo debería salir al terminal?'], ['assistant', '¿A qué hora quieres salir hacia el terminal?']] })
  assert.deepEqual(all(two).map(action => [action.event.date, action.event.time, action.event.reminderOffsets]), [[JUE, '7:00 AM', [780]]])
  // Ya estaba guardada: la IA crea otra, o le inventa «30 minutos antes».
  const events = [e('salir', 'Salir al terminal', JUE, '7:00 AM')], ask3 = 'lo de salir al terminal avísame el miércoles a las 6 de la tarde'
  for (const action of [reminder('Salir al terminal', MIE, '18:00', ask3), edit('salir', ask3, { reminderOffsetMinutes: 30 })]) {
    const out = await talk(ask3, wirePlan([action]), { events })
    assert.deepEqual(out.actions.map(({ type, id, updates }) => [type, id, updates]), [['edit_event', 'salir', { reminderOffsets: [780] }]])
  }
})

test('un recordatorio con su propia hora sigue siendo uno', () => {
  const same = (left, right) => left.toLowerCase() === right.toLowerCase(), settle = (text, actions, events = []) => settleNotices(actions, { text, events, context, same })
  const call = reminder('Llamar a Diego', '2027-01-04', '09:00', 'recuérdame el lunes a las 9 llamar a Diego')
  assert.deepEqual(settle('recuérdame el lunes a las 9 llamar a Diego', [call], [e('d', 'Llamar a Diego', '2027-01-05', '10:00 AM')]), [call])
  const twice = [reminder('Regar las plantas', MIE, '18:00', ''), reminder('Regar las plantas', JUE, '07:00', '')]
  assert.deepEqual(settle('recuérdame el miércoles a las 6 de la tarde y el jueves a las 7 regar las plantas', twice), twice)
  const half = [event('Reunión con Ana', MAN, '18:00', '', { reminderOffsetMinutes: 30 })]
  assert.deepEqual(settle('mañana a las 6 reunión con Ana, avísame media hora antes', half), half)
  // Dos avisos en la víspera.
  assert.deepEqual(settle('el jueves a las 7 salgo al terminal, avísame el día antes a las 6 de la tarde y a las 9 de la noche', [event('Salir al terminal', JUE, '07:00', '', { reminderOffsetMinutes: 1440 })])
    .map(action => [action.reminderOffsetMinutes, action.alsoNotices]), [[780, [600]]])
  assert.ok(noticeNote('el jueves a las 7 salgo al terminal, avísame el miércoles a las 6 de la tarde'))
  for (const text of ['recuérdame mañana a las 9 comprar pan', 'avísame media hora antes', 'avísame cuando sea la hora', 'recuérdame el jueves a las 9 pagar la luz y el viernes a las 10 ir al banco']) assert.equal(noticeNote(text), '', text)
})

test('«me cambiaron el bus para las 10:30»: la salida se corre lo mismo y ofrece mover el viaje', async () => {
  const events = [e('viaje', 'Viaje a Valdivia', JUE, '8:00 AM'), e('salir', 'Salir al terminal', JUE, '6:20 AM')], text = 'ya bacán, pero me cambiaron el bus pa las 10:30, puedes cambiar la hora de salir al terminal?'
  const history = [['user', 'calcula pa salir a las 6:20 noma'], ['assistant', 'Listo, «Salir al terminal» quedó el jueves 31 a las 06:20.']]
  const out = await talk(text, wirePlan([edit('salir', 'me cambiaron el bus pa las 10:30, puedes cambiar la hora de salir al terminal', { time: '08:50' })]), { events, history })
  assert.equal(out.calls, 1); assert.deepEqual(out.actions.map(action => [action.id, action.updates.time]), [['salir', '8:50 AM']])
  assert.equal(out.follow_up_question, '¿Muevo también «Viaje a Valdivia» a las 10:30?')
  // Si mueve las dos, no queda nada que ofrecer.
  const both = await talk(text, wirePlan([edit('salir', 'puedes cambiar la hora de salir al terminal', { time: '08:50' }), edit('viaje', 'me cambiaron el bus pa las 10:30', { time: '10:30' })]), { events, history })
  assert.deepEqual(all(both).map(action => [action.id, action.updates.time]).sort(), [['salir', '8:50 AM'], ['viaje', '10:30 AM']]); assert.doesNotMatch(told(both), /Muevo también/)
  assert.equal(movesWith(events[1], '09:55', text, events), null)
})

test('«mejor no, entonces» descarta la propuesta que está en pantalla', async () => {
  const pending = { id: '7d9f1c55-2222-4abc-9def-000000000001', originalRequest: 'revisión del auto', actions: [{ type: 'add_event', event: { title: 'Revisión del auto', date: MAN, time: '8:00 AM', section: 'focus' } }] }
  const history = [['user', 'revisión del auto po'], ['assistant', 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.']]
  const extra = { events: [e('auto', 'Revisión del auto', MAN, '9:00 AM')], history, pendingReview: { id: pending.id, originalRequest: pending.originalRequest, actionLabels: ['Crear «Revisión del auto» mañana a las 8:00 AM'] } }
  const out = await talk('mejor no otro entonces', wirePlan([], { userConfirmationText: 'Entendido, no agendo la revisión del auto. ¿Qué otro evento quieres anotar?' }), extra)
  assert.equal(out.proposalDecision?.decision, 'discard')
  // Una pregunta de otra cosa no la descarta.
  const other = await talk('¿y qué tengo mañana?', wirePlan([], { userConfirmationText: 'Mañana tienes la revisión del auto a las 9:00.' }), extra)
  assert.equal(other.proposalDecision, undefined)
})

test('«no borré ninguna reunión» no es decir que hizo algo; «corregí la hora», sí', () => {
  for (const text of ['No veo esa reunión. No borré ninguna reunión.', 'No borré nada: dejé la agenda tal como está.', '¿Quieres que cambie la hora?', 'No la moví.']) assert.equal(claimsDone(text), false, text)
  for (const text of ['Corregí «Sacar la basura» para que quede martes y viernes.', 'Cambié la hora a las 18:00.', 'Borré la reunión.', 'Moví la clase.', 'Ya lo anoté.']) assert.equal(claimsDone(text), true, text)
})

test('lo que nombró y no está en su agenda, se dice', async () => {
  const events = [e('apoderados', 'Reunión de apoderados', MAN, '7:00 PM')], text = 'la reunión con inspectoría de las 10 déjala nomás, no la borres'
  assert.ok(missingNote(text, events)); assert.ok(missingNote('mueve el taller a las 5', events))
  for (const other of ['cambia la hora de los apoderados', 'cambié la clave del correo', 'déjame un recordatorio para el jueves', 'deja la mañana libre', 'corre todo una hora', 'mueve la reunión de apoderados', 'me puedes dejar bloques para hoy']) assert.equal(missingNote(other, events), '', other)
  const reply = 'No veo una reunión con inspectoría a las 10:00 en tu agenda, así que no borré nada.'
  const out = await talk(text, wirePlan([], { userConfirmationText: reply }), { events })
  assert.equal(out.calls, 1); assert.equal(out.reply, reply)
})

test('si ya estaba así, lo dice y no pregunta', async () => {
  const events = [e('logo', 'Entrega del logo', MIE, '12:00 PM'), e('presenta', 'Presentación para el cliente', MAN, '10:00 AM')]
  const order = 'Queda para el martes 29 a las 10:00. El orden será: presentación, logo y afiche.'
  const same = await talk('ya bacán, entonces déjala para el martes a las 10. Haré primero esa, después el logo y al final el afiche', wirePlan([edit('presenta', 'déjala para el martes a las 10', { dateISO: MAN, time: '10:00' })], { userConfirmationText: order }), { events,
    history: [['user', 'la presentación era el martes o el miércoles?'], ['assistant', 'La presentación está agendada para el martes 29 a las 10:00.']] })
  assert.deepEqual(all(same), []); assert.equal(same.reply, order)
  const asIs = await talk('no, mejor déjala como evento nomás, todavía no la he entregado', wirePlan([edit('presenta', 'déjala como evento nomás')], { userConfirmationText: 'La mantengo como evento para mañana martes a las 10:00.' }), { events,
    history: [['user', 'marca la presentación como lista'], ['assistant', 'La presentación está en tu agenda como evento. ¿Quieres que la convierta en una tarea?']] })
  assert.deepEqual(all(asIs), []); assert.doesNotMatch(told(asIs), /¿/)
})

test('«en mi casa» queda como detalle, y lo que está en un mapa, como lugar', async () => {
  for (const [place, text, want] of [['mi casa', 'que la comida sea en mi casa', 'En mi casa'], ['sala 4', 'reunión en la sala 4 a las 10', 'En la sala 4'], ['la casa de Ana', 'estudiar en la casa de Ana', 'En la casa de Ana'], ['Costanera Center', 'en el Costanera Center', null], ['mi oficina', 'nos vemos a las 5', null]])
    assert.equal(spokenSpot(place, text), want, text)
  const events = [e('comida', 'Comida con seis amigos', VIE, '8:00 PM')], text = 'buena, y que la comida sea en mi casa entonces, con picoteo nomás aparte de la parrilla'
  const out = await talk(text, wirePlan([edit('comida', text, { subtitle: 'Picoteo aparte de la parrilla', place: 'mi casa' })]), { events, history: [['user', 'y la comida?'], ['assistant', 'La comida con seis amigos es el viernes 1 a las 20:00.']] })
  assert.deepEqual(out.actions.map(action => action.updates), [{ subtitle: 'En mi casa · Picoteo aparte de la parrilla' }])
})

test('«quedó a la misma hora», y sí se había movido: lo explica y no lo mueve otra vez', async () => {
  const history = [['user', 'Aplicar'], ['assistant', 'Listo. Hice 2 cambios.\n• Actualicé «Buscar el repuesto»: hoy a las 18:30 (antes, hoy a las 17:30)\n• Actualicé «Clase de guitarra»: hoy a las 19:30 (antes, hoy a las 18:30)']]
  const events = [e('repuesto', 'Buscar el repuesto', HOY, '6:30 PM'), e('guitarra', 'Clase de guitarra', HOY, '7:30 PM')], text = 'oye pero buscar el repuesto quedó a la misma hora, la idea era correrlo una hora también po'
  const why = '«Buscar el repuesto» sí se movió: pasó de las 17:30 a las 18:30. ¿Lo quieres a otra hora?'
  for (const plan of [wirePlan([edit('repuesto', 'la idea era correrlo una hora también', { time: '19:30' })]), wirePlan([], { userConfirmationText: 'Tienes razón: se me pasó mover «Buscar el repuesto». Ahora está a las 18:30.' }),
    ...['¿A qué hora quieres dejar «Buscar el repuesto»?', '¿Quieres mover «Buscar el repuesto» a las 19:30, una hora después de su hora actual?'].map(clarificationQuestion => wirePlan([], { mode: 'clarification', needsClarification: true, clarificationQuestion, userConfirmationText: '' }))]) {
    const out = await talk(text, plan, { events, history }); assert.deepEqual(all(out), []); assert.equal(out.reply, why)
  }
  // Con otra hora dicha es un cambio nuevo.
  assert.equal(movedAlready('el repuesto no se movió, ponlo a las 8', said(history), events), null)
})

test('«déjame bloques para hoy y mañana»: las horas las propone Focus', () => {
  for (const text of ['me puedes dejar bloques para hoy y mañana?', 'necesito estudiar para la prueba del jueves a las 10, me podis dejar bloques pa hoy y mañana?', 'ponme bloques de estudio para el finde', 'hazme unos ratos para leer esta semana', 'necesito dejar bloques pa estudiar historia antes de la prueba del jueves a las 10']) assert.equal(asksBlocks(text), true, text)
  for (const text of ['déjame bloques a las 5 y a las 7', 'borra los bloques de mañana', 'tengo bloques de estudio mañana?', 'no me dejes bloques en la noche', 'déjame un recordatorio para el jueves']) assert.equal(asksBlocks(text), false, text)
})

test('«tipo 7» es una hora, y no deja que otra pase por la suya', () => {
  assert.deepEqual(clockMentions('tipo 7 y media'), [450]); assert.equal(explicitClockEvidence('tipo 19'), '19:00')
  assert.equal(explicitClockEvidence('tipo 7, pero recuérdame el miércoles a las 6 de la tarde'), null); assert.equal(explicitClockEvidence('recuérdame el miércoles a las 6 de la tarde'), '18:00')
})

test('el terminal de buses no es «termina»', async () => {
  const events = [e('mie', 'Salir al terminal', MIE, '6:00 PM'), e('jue', 'Salir al terminal', JUE, '7:00 AM'), e('viaje', 'Viaje a Valdivia', JUE, '10:00 AM')], text = 'ya, entonces cambia también lo de salir al terminal, déjalo pa las 9 el jueves'
  const out = await talk(text, wirePlan([edit('jue', 'cambia también lo de salir al terminal, déjalo pa las 9 el jueves', { dateISO: JUE, time: '09:00' })]), { events, history: [['user', 'me cambiaron el bus, sale a las 10'], ['assistant', 'Actualicé «Viaje a Valdivia»: el jueves 31 a las 10:00 (antes, el jueves 31 a las 08:00).']] })
  assert.equal(out.calls, 1); assert.deepEqual(out.actions.map(action => [action.id, action.updates.time, action.updates.endTime]), [['jue', '9:00 AM', undefined]])
})

test('entre varios «Estudiar» iguales, el que se venía hablando', async () => {
  const title = 'Estudiar historia', events = [e('hoy', title, HOY, '6:00 PM'), e('man', title, MAN, '10:00 AM'), e('mie', title, MIE, '10:00 AM')]
  const list = ['assistant', `Listo. Te dejé 3 eventos.\n• ${title} — hoy 18:00\n• ${title} — mañana 10:00\n• ${title} — el miércoles 30 10:00`]
  // «El de hoy», dicho un mensaje antes; la IA cita solo la hora.
  const one = await talk('a las 4 estaría bien, pero ojo que ya tengo estudio el miércoles a las 10', wirePlan([edit('hoy', 'a las 4 estaría bien', { dateISO: MIE, time: '16:00' })]), { events,
    history: [list, ['user', 'el de hoy me choca con algo, muévelo al miércoles en la tarde si se puede'], ['assistant', '¿A qué hora del miércoles en la tarde quieres moverlo?']] })
  assert.equal(one.calls, 1); assert.deepEqual(one.actions.map(action => [action.id, action.updates]), [['hoy', { time: '4:00 PM', date: MIE }]])
  // El recibo dice cuál fue: el del miércoles a las 16:00.
  const moved = [e('hoy', title, MIE, '4:00 PM'), events[1], events[2]]
  const two = await talk('ya pero el miércoles a las 4 ya tengo estudio po, déjalo a las 6 mejor', wirePlan([edit('hoy', 'déjalo a las 6 mejor', { time: '18:00' })]), { events: moved, discussedEventIds: moved.map(item => item.id),
    history: [list, ['user', 'a las 4 estaría bien'], ['assistant', `Actualicé «${title}»: el miércoles 30 a las 16:00 (antes, hoy a las 18:00).`]] })
  assert.equal(two.calls, 1); assert.deepEqual(two.actions.map(action => [action.id, action.updates.time]), [['hoy', '6:00 PM']])
  // Focus lo nombró por su día y su hora, sin el título.
  const three = await talk('sí, ese mismo pásalo al miércoles a las 6 pm', wirePlan([edit('hoy', 'sí, ese mismo pásalo al miércoles a las 6 pm', { dateISO: MIE, time: '18:00' })]), { events: moved,
    history: [['user', 'mueve ese bloque al miércoles a las 18:00'], ['assistant', '¿Quieres cambiar el estudio del miércoles a las 16:00 al miércoles a las 18:00?']] })
  assert.equal(three.calls, 1); assert.deepEqual(all(three).map(action => [action.id, action.updates.time]), [['hoy', '6:00 PM']])
  assert.deepEqual(atToldMoments(moved, `Actualicé «${title}»: el miércoles 30 a las 16:00 (antes, hoy a las 18:00).`, HOY).map(item => item.id), ['hoy'])
  assert.deepEqual(atToldMoments(events, 'Mañana martes 29 a las 10:00 tienes estudio.', HOY).map(item => item.id), ['man'])
  assert.equal(pointsByDay(events[1], 'el de mañana me choca', events, context), true); assert.equal(pointsByDay(events[1], 'el de mañana a las 8 me choca', events, context), false)
})

test('repasar lo que ya está no lo duplica', async () => {
  const events = [e('apoderados', 'Reunión de apoderados', MAN, '7:00 PM', { endTime: '8:30 PM' }), e('pruebas', 'Corregir pruebas', MAN, '4:00 PM')], tasks = [{ id: 'cartulinas', label: 'Comprar cartulinas', done: false, date: MAN }]
  const text = 'ya bacán gracias mañana entonces corregir pruebas a las 4 reunión a las 7 y comprar cartulinas sin hora'
  const plan = wirePlan([event('Corregir pruebas', MAN, '16:00', 'mañana entonces corregir pruebas a las 4'), event('Reunión', MAN, '19:00', 'reunión a las 7'), wireAction({ type: 'edit_task', title: '', targetTaskId: 'cartulinas', sourceText: 'comprar cartulinas sin hora' })])
  const out = await talk(text, plan, { events, tasks })
  assert.deepEqual(all(out), []); assert.equal(out.reply, 'Ya está así: «Corregir pruebas» mañana a las 16:00, «Reunión de apoderados» mañana a las 19:00 y «Comprar cartulinas» mañana.')
  // «Otra reunión», o a otra hora, sí es nueva.
  assert.equal(all(await talk('tengo otra reunión mañana a las 7 de la tarde', wirePlan([event('Reunión', MAN, '19:00', 'tengo otra reunión mañana a las 7 de la tarde')]), { events })).length, 1)
  assert.equal(all(await talk('tengo reunión mañana a las 5 de la tarde', wirePlan([event('Reunión', MAN, '17:00', 'tengo reunión mañana a las 5 de la tarde')]), { events })).length, 1)
})

test('una tarea que queda como estaba se dice, sin preguntar ni negar que existe', async () => {
  const pack = { id: 'embalar', label: 'Embalar', done: false, date: VIE }, plumber = { id: 'gasfiter', label: 'Llamar al gásfiter', done: false }
  const change = (id, sourceText, rest) => wireAction({ type: 'edit_task', title: '', targetTaskId: id, sourceText, ...rest })
  const text = 'no importa, igual puedo embalar el viernes aunque sea feriado dejémoslo así'
  // La app no muestra «Dejé…»: la respuesta no puede quedar vacía.
  for (const [reply, want] of [['De acuerdo: «Embalar» queda para el viernes 1 de enero, aunque sea feriado.', null], ['Dejé «Embalar» para el viernes 1 de enero, aunque sea feriado.', '«Embalar» ya está entre tus tareas el viernes 1.'],
    ['Dejé «Embalar» para el viernes. Aunque es feriado, puedes hacerlo.', '«Embalar» ya está entre tus tareas el viernes 1. Aunque es feriado, puedes hacerlo.']]) {
    const out = await talk(text, wirePlan([change('embalar', text, { dateISO: VIE })], { userConfirmationText: reply }), { tasks: [pack] })
    assert.equal(out.calls, 1); assert.deepEqual(all(out), []); assert.equal(out.reply, want || reply)
  }
  for (const [said2, rest] of [['oye y lo del gásfiter déjamelo pa después', { priority: 'Media' }], ['oye y lo del gásfiter déjamelo pa después', { priority: 'después' }], ['llamar al gásfiter después pues', { title: 'Llamar al gásfiter después' }]]) {
    const out = await talk(said2, wirePlan([change('gasfiter', said2, rest)]), { tasks: [plumber, pack] })
    assert.equal(out.calls, 1, said2); assert.deepEqual(all(out), []); assert.equal(out.reply, '«Llamar al gásfiter» ya está entre tus tareas.')
  }
  // Con fecha, «para después» sí la cambia: la IA lo piensa otra vez y pregunta para cuándo.
  const dated = await talk('lo del gásfiter déjamelo pa después', [wirePlan([change('gasfiter', 'lo del gásfiter déjamelo pa después')]), wirePlan([], { mode: 'clarification', needsClarification: true, clarificationQuestion: '¿Para qué día dejo «Llamar al gásfiter»?' })], { tasks: [{ ...plumber, date: MAN }] })
  assert.equal(dated.calls, 2); assert.equal(dated.reply, '¿Para qué día dejo «Llamar al gásfiter»?')
})

test('la hora del aviso, puesta por la IA en el día de la actividad, sigue siendo un aviso', async () => {
  const bus = e('bus', 'Salir al terminal', JUE, '7:00 AM'), text = 'lo de salir al terminal avísame el miércoles a las 6 de la tarde'
  const saved = await talk(text, wirePlan([reminder('Salir al terminal', JUE, '18:00', 'avísame el miércoles a las 6 de la tarde')]), { events: [bus] })
  assert.deepEqual(all(saved).map(action => [action.type, action.id, action.updates]), [['edit_event', 'bus', { reminderOffsets: [780] }]])
  const both = 'el jueves a las 7 de la mañana salgo al terminal, avísame el miércoles a las 6 de la tarde'
  const fresh = await talk(both, wirePlan([event('Salir al terminal', JUE, '07:00', 'el jueves a las 7 de la mañana salgo al terminal'), reminder('Salir al terminal', JUE, '18:00', 'avísame el miércoles a las 6 de la tarde')]))
  assert.deepEqual(all(fresh).map(action => [action.type, action.event.time, action.event.reminderOffsets]), [['add_event', '7:00 AM', [780]]])
})

test('«quiero estar una hora antes ahí»: la hora sale de lo único que hay a esa distancia', async () => {
  const history = [['user', 'avísame cuándo salir al terminal'], ['assistant', '¿Desde dónde saldrás y con cuánta anticipación quieres llegar?']], text = 'salgo desde mi depa y quiero estar una hora antes ahi'
  const plan = wirePlan([event('Estar en el terminal', JUE, '07:00', text, { place: 'Terminal de buses' })])
  const one = await talk(text, plan, { events: [e('bus', 'Viaje a Valdivia', JUE, '8:00 AM')], history })
  assert.deepEqual([one.calls, all(one).map(action => action.event.time)], [1, ['7:00 AM']])
  // Si a esa distancia no hay nada, la hora la puso la IA: se pregunta.
  const none = await talk(text, plan, { events: [e('bus', 'Viaje a Valdivia', JUE, '9:30 AM')], history })
  assert.equal(all(none).length, 0)
})

test('lo que hay que hacer antes de un día grande no se deja para ese día', () => {
  for (const text of ['me cambio de depa este sábado y necesito ordenar todo: embalar, pedir el flete, avisarle al conserje y cambiar la cuenta de la luz', 'el viernes es el cumpleaños de Ana y tengo que comprar el regalo, reservar la torta y avisarle a todos',
    'viajo el jueves y me falta hacer la maleta, pagar el hotel y dejar las llaves donde mi vecina', 'el próximo sábado hacemos un asado, tengo que invitar a la gente, comprar la carne y limpiar la parrilla']) assert.equal(preparesFor(text), true, text)
  // Un solo encargo, algo con su hora, el día mismo o cosas de un día cualquiera.
  for (const text of ['el sábado es el matrimonio de Leo a las 6, recuérdame comprar el regalo', 'el jueves tengo que comprar pan y pagar la luz', 'quiero hacer una fiesta el sábado y dejar la casa limpia', '¿qué necesito para viajar el jueves?', 'necesito ordenar mi semana y planificar el viaje del jueves',
    'viajo el jueves, tengo que pagar el hotel a las 5 y hacer la maleta a las 9']) assert.equal(preparesFor(text), false, text)
})

test('«embalo el jueves» y «el embalaje» son la tarea «Embalar»', async () => {
  const tasks = [{ id: 'emb', label: 'Embalar', done: false, date: VIE }, { id: 'luz', label: 'Cambiar la cuenta de la luz', done: false, date: VIE }]
  const task = (targetTaskId, dateISO, sourceText) => wireAction({ type: 'edit_task', title: '', targetTaskId, dateISO, sourceText })
  const first = await talk('al final mejor embalo el jueves', wirePlan([task('emb', JUE, 'mejor embalo el jueves')]), { tasks })
  assert.deepEqual([first.calls, first.actions.map(action => [action.type, action.id, action.updates.date])], [1, [['edit_task', 'emb', JUE]]])
  const both = await talk('lo de la cuenta de la luz lo hago mañana y el embalaje el jueves', wirePlan([task('luz', MAN, 'lo de la cuenta de la luz lo hago mañana'), task('emb', JUE, 'el embalaje el jueves')]), { tasks })
  assert.deepEqual(both.actions.map(action => [action.id, action.updates.date]), [['luz', MAN], ['emb', JUE]])
  // «Llamé a Juan» no es «Llamar al banco»: el verbo solo basta cuando el nombre es ese verbo y nada más.
  const other = await talk('completa lo de llamar a Juan', wirePlan([wireAction({ type: 'complete_task', title: '', targetTaskId: 'banco', sourceText: 'completa lo de llamar a Juan' })]), { tasks: [{ id: 'banco', label: 'Contactar al banco', done: false }] })
  assert.equal(all(other).length, 0)
})

test('«parto con el boceto ahora» cuenta lo que va a hacer: no lo anota otra vez', async () => {
  const tasks = [{ id: 'boceto', label: 'Enviar boceto a Diego', done: false, date: MAN }], text = 'ya bacán, parto con el boceto ahora'
  const history = [['user', 'me lo dejas como prioridad?'], ['assistant', 'Actualicé «Enviar boceto a Diego».']]
  const out = await talk(text, wirePlan([event('Enviar boceto a Diego', HOY, '17:07', 'parto con el boceto ahora')]), { tasks, history })
  assert.deepEqual([all(out).length, told(out)], [0, 'Dale. Cuando termines, dime y marco «Enviar boceto a Diego».'])
  // Si pide que se lo anote, sí.
  const asked = await talk('anótame a las 6 enviar el boceto, parto ahora con otra cosa', wirePlan([event('Enviar el boceto', HOY, '18:00', 'anótame a las 6 enviar el boceto')]), { history: [] })
  assert.deepEqual(all(asked).map(action => action.event.time), ['6:00 PM'])
})

test('lo que la IA repite tal como está no se pregunta ni se cuenta como un cambio', async () => {
  const events = [e('tacos', 'Noche de tacos', VIE, '9:00 PM')]
  const history = [['user', 'oye mejor déjala a las 9 pm y recuérdame comprar las cosas el jueves 31'], ['assistant', 'Actualicé «Noche de tacos»: el viernes 1 a las 21:00 (antes, el viernes 1 a las 20:00).'], ['assistant', '¿A qué hora es «Comprar las cosas», el jueves 31?']]
  const answer = 'tipo 5 de la tarde estaría bien', buys = reminder('Comprar las cosas', JUE, '17:00', answer, { alert: 'notification' })
  for (const source of [answer, 'oye mejor déjala a las 9 pm']) {
    const out = await talk(answer, wirePlan([edit('tacos', source, { time: '21:00' }), buys]), { events, history })
    assert.equal(out.calls, 1); assert.deepEqual(all(out).map(action => [action.type, action.event?.time]), [['add_event', '5:00 PM']]); assert.doesNotMatch(told(out), /tacos/)
  }
  // Y si repite el pedido sin la hora que le acaba de decir, se la pone.
  const forgets = await talk(answer, wirePlan([wireAction({ type: 'create_task', title: 'Comprar las cosas', dateISO: JUE, time: null, sourceText: 'recuérdame comprar las cosas el jueves 31' })]), { events, history })
  assert.deepEqual(all(forgets).map(action => [action.event?.date, action.event?.time]), [[JUE, '5:00 PM']])
})

test('«me pongo con el logo del miércoles a las 12» es la entrega que ya está ahí', async () => {
  const events = [e('logo', 'Entrega logo café', MIE, '12:00 PM')], tasks = [{ id: 't-boceto', label: 'Enviar boceto a Rocío', date: MAN, done: false }]
  const text = 'ya bacán, parto con el boceto ahora y después me pongo con el logo del miércoles a las 12'
  const plan = wirePlan([wireAction({ type: 'edit_task', title: '', targetTaskId: 't-boceto', time: '17:05', priority: 'Alta', sourceText: 'parto con el boceto ahora' }), event('Trabajar en el logo', MIE, '12:00', 'después me pongo con el logo del miércoles a las 12')])
  const out = await talk(text, plan, { events, tasks })
  assert.equal(all(out).length, 0); assert.match(told(out), /Enviar boceto a Rocío/)
  // Si lo pide, se anota aparte.
  const asked = await talk('agéndame trabajar en el logo el miércoles a las 10', wirePlan([event('Trabajar en el logo', MIE, '10:00', 'agéndame trabajar en el logo el miércoles a las 10')]), { events })
  assert.equal(asked.actions[0]?.event.title, 'Trabajar en el logo')
})

test('«a las 8 igual» es la misma mitad del día que lo anterior', async () => {
  const history = [['user', 'la basura a las 8 de la mañana'], ['assistant', 'Listo. «Sacar la basura» queda los martes y los viernes a las 08:00, hasta que me digas que pare.']]
  const text = '¿y regar las plantas mañana? a las 8 igual', out = await talk(text, wirePlan([event('Regar las plantas', MAN, '20:00', text)]), { history })
  assert.equal(all(out)[0]?.event.time, '8:00 AM')
  const night = '¿y regar las plantas mañana? a las 8 de la noche igual', late = await talk(night, wirePlan([event('Regar las plantas', MAN, '20:00', night)]), { history })
  assert.equal(all(late)[0]?.event.time, '8:00 PM')
})

test('el recibo y la pregunta llegan en dos mensajes, y no se pierde lo que había pedido', async () => {
  const history = [['user', 'mueve el dentista a las 6 y recuérdame pasar al banco el jueves'], ['assistant', 'Actualicé «Dentista»: mañana a las 18:00 (antes, mañana a las 17:00).'], ['assistant', '¿A qué hora es «Pasar al banco», el jueves 31?'], ['user', 'en la mañana'], ['assistant', '¿A qué hora de la mañana?']]
  const out = await talk('a las 10', wirePlan([reminder('Pasar al banco', JUE, '10:00', 'a las 10')]), { events: [e('d', 'Dentista', MAN, '6:00 PM')], history })
  assert.deepEqual(out.actions.map(action => [action.event.title, action.event.date, action.event.time]), [['Pasar al banco', JUE, '10:00 AM']])
})
