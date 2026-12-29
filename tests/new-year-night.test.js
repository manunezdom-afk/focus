// Varias cosas en un mensaje, la noche del 31: el término de la cena, el turno que sale antes, el taxi «un rato antes» de una
// fiesta que parte a las 00:00 y la pastilla contada junto al almuerzo de mañana. Los planes son los que devolvió la IA; las
// personas y las agendas son inventadas.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { doneEvent, meantBefore } from '../api/_lib/doneAsk.js'
import { hasExplicitEditIntent } from '../api/_lib/calendarIntent.js'
import { clientSafeAnswer } from '../api/_lib/novaClientSafe.js'

const EVE = '2026-12-31', NEW = '2027-01-01', SAB = '2027-01-02', DOM = '2027-01-03' // jueves, viernes, sábado y domingo
const at = (date, hour) => Date.parse(`${date}T${hour}:00-03:00`)
const e = (id, title, date, time, rest = {}) => ({ id, title, date, time, ...rest }), daily = 'todos los días'
const talk = (when, message, actions, { text = '', mode, question, history = [], events = [], tasks = [], ...extra } = {}) => ask(message,
  wirePlan(actions, { userConfirmationText: text, ...(mode ? { mode } : {}), ...(question ? { needsClarification: true, clarificationQuestion: question } : {}) }),
  { clientNow: at(...when), events, tasks, history: history.map(([role, content], index) => ({ role, content, at: at(...when) - (history.length - index) * 40000 })), repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0], reminders: [] }, iosBuild: 122, ...extra })
const act = (type, sourceText, rest = {}) => wireAction({ type, title: '', targetEventId: null, targetTaskId: null, sourceText, ...rest })
const all = out => [...out.actions, ...out.proposed_actions]
const told = out => [out.reply, out.follow_up_question].filter(Boolean).join(' ')

test('«es de 9 a 3 am» cambia hasta cuándo va, y no se pierde', async () => {
  const text = 'La cena es de 9 a 3 am, corrígela porfa', dinner = e('cena', 'Cena con amigos', EVE, '9:00 PM')
  assert.ok(hasExplicitEditIntent(text))
  for (const how of [{ time: '21:00', durationMinutes: 360 }, { durationMinutes: 360 }, { time: '21:00', durationMinutes: 0 }, { durationMinutes: 0 }]) {
    const out = await talk([EVE, '18:01'], text, [act('edit_event', text, { targetEventId: 'cena', ...how })], { events: [dinner] })
    assert.deepEqual(out.actions.map(({ id, updates }) => [id, updates]), [['cena', { endTime: '3:00 AM' }]], JSON.stringify(how)); assert.equal(out.calls, 1)
  }
  // Con otro inicio cambian los dos.
  const later = await talk([EVE, '18:01'], 'La cena es de 10 a 3 am', [act('edit_event', 'La cena es de 10 a 3 am', { targetEventId: 'cena', time: '22:00', durationMinutes: 300 })], { events: [dinner] })
  assert.deepEqual(all(later).map(({ updates }) => updates), [{ time: '10:00 PM', endTime: '3:00 AM' }])
})

test('«me dejan salir a las 5» es cuándo termina el turno, y es de madrugada', async () => {
  const text = 'al final me dejan salir a las 5, ¿me cambias el término del turno?', shift = e('turno', 'Turno', EVE, '10:00 PM', { endTime: '6:00 AM' })
  for (const time of ['17:00', '05:00']) assert.deepEqual((await talk([EVE, '18:05'], text, [act('edit_event', text, { targetEventId: 'turno', time })], { events: [shift] })).actions.map(({ updates }) => updates), [{ endTime: '5:00 AM' }], time)
  // Sin decir «término» también, si es un trabajo de noche; y la pregunta sobra.
  const short = await talk([EVE, '18:05'], 'al final salgo a las 5', [act('edit_event', 'al final salgo a las 5', { targetEventId: 'turno', time: '17:00' })], { events: [shift], question: '¿A las 5 de la mañana o de la tarde?' })
  assert.deepEqual(all(short).map(({ updates }) => updates), [{ endTime: '5:00 AM' }]); assert.equal(short.follow_up_question, null)
  // De día sigue igual: la salida es después de entrar, y «salir al trabajo» sí es una hora de inicio.
  const day = await talk([EVE, '08:00'], 'hoy salgo a las 5', [act('edit_event', 'hoy salgo a las 5', { targetEventId: 'pega', time: '17:00' })], { events: [e('pega', 'Trabajo', EVE, '9:00 AM', { endTime: '6:00 PM' })] })
  assert.deepEqual(all(day).map(({ updates }) => updates), [{ endTime: '5:00 PM' }])
  const leave = await talk([EVE, '06:00'], 'mejor salgo a las 8', [act('edit_event', 'mejor salgo a las 8', { targetEventId: 'ir', time: '08:00' })], { events: [e('ir', 'Salir al trabajo', EVE, '7:30 AM')] })
  assert.deepEqual(all(leave).map(({ updates }) => updates), [{ time: '8:00 AM' }])
})

test('un rato antes de algo que parte a las 00:00 es la noche anterior, y lo que está en la agenda se nombra', async () => {
  const text = 'hoy tengo cena de 8 a 12 y después me voy a una fiesta donde Leo hasta las 5. Recuérdame pedir el taxi un rato antes, además quiero cambiar el almuerzo de mañana porque voy a estar durmiendo.'
  const plan = [act('create_event', 'cena de 8 a 12', { title: 'Cena', dateISO: EVE, time: '20:00', durationMinutes: 240 }), act('create_event', 'una fiesta donde Leo hasta las 5', { title: 'Fiesta', dateISO: NEW, time: '00:00', durationMinutes: 300 }),
    act('create_reminder', 'Recuérdame pedir el taxi un rato antes', { title: 'Pedir el taxi', dateISO: NEW, time: '23:45' }), act('edit_event', 'cambiar el almuerzo de mañana porque voy a estar durmiendo', { targetEventId: 'alm' })]
  const out = await talk([EVE, '18:00'], text, plan, { events: [e('alm', 'Almuerzo familiar', NEW, '1:00 PM', { endTime: '3:30 PM' })], mode: 'clarification', question: '¿A qué hora y día quieres moverlo?' })
  assert.deepEqual(out.actions.map(({ event }) => [event.title, event.date, event.time, event.endTime]), [['Cena', EVE, '8:00 PM', '12:00 AM'], ['Fiesta', NEW, '12:00 AM', '5:00 AM'], ['Pedir el taxi', EVE, '11:45 PM', null]])
  assert.ok(out.actions.slice(0, 2).every(({ event }) => event.endSaid)); assert.equal(out.follow_up_question, '¿Para cuándo cambio «Almuerzo familiar»?')
  // Si dice el día, manda lo que dijo; y sin nada cerca, tampoco se mueve.
  const said = await talk([EVE, '18:00'], 'mañana recuérdame pedir el taxi a las 23:45, antes de la fiesta', [act('create_reminder', 'mañana recuérdame pedir el taxi a las 23:45, antes de la fiesta', { title: 'Pedir el taxi', dateISO: NEW, time: '23:45' })], { events: [e('f', 'Fiesta', NEW, '12:00 AM')] })
  assert.equal(all(said)[0].event.date, NEW)
})

test('«déjalo pendiente», de algo que ya está en la agenda, lo deja donde está', async () => {
  const lunch = e('alm', 'Almuerzo familiar', NEW, '1:00 PM'), text = 'déjalo pendiente nomás, voy a estar durmiendo a esa hora', want = 'Queda como está: «Almuerzo familiar», mañana a las 13:00. Cuando sepas la nueva hora, dímela.'
  const history = [['user', 'quiero cambiar el almuerzo de mañana'], ['assistant', '¿A qué hora quieres dejar «Almuerzo familiar»?']]
  // La IA lo borraba, no lo cambiaba, o lo anotaba otra vez como tarea.
  for (const plan of [[act('delete_event', text, { targetEventId: 'alm' })], [act('edit_event', text, { targetEventId: 'alm' })], [act('create_task', text, { title: 'Almuerzo familiar', dateISO: NEW })], []]) {
    const out = await talk([EVE, '18:05'], text, plan, { events: [lunch], history, text: 'Dejé pendiente el almuerzo familiar.' })
    assert.deepEqual(all(out), [], JSON.stringify(plan)); assert.equal(out.reply, want)
  }
  // Lo demás del mensaje se hace, y se dicen las dos cosas.
  const both = await talk([EVE, '18:05'], `${text}. Y recuérdame comprar hielo a las 8`, [act('delete_event', text, { targetEventId: 'alm' }), act('create_reminder', 'recuérdame comprar hielo a las 8', { title: 'Comprar hielo', dateISO: EVE, time: '20:00' })], { events: [lunch], history })
  assert.deepEqual(all(both).map(({ type }) => type), ['add_event']); assert.ok(told(both).includes(want))
  // Borrarlo de verdad sigue pasando por su tarjeta.
  assert.equal(all(await talk([EVE, '18:05'], 'mejor bórralo', [act('delete_event', 'mejor bórralo', { targetEventId: 'alm' })], { events: [lunch], history }))[0].type, 'delete_event')
})

const party = e('fiesta', 'Fiesta de fin de año', EVE, '9:00 PM', { endTime: '4:00 AM' })
const pills = [e('p31', 'Tomar la pastilla', EVE, '10:00 PM', { repeats: daily }), e('p01', 'Tomar la pastilla', NEW, '10:00 PM', { repeats: daily }), e('p02', 'Tomar la pastilla', SAB, '10:00 PM', { repeats: daily })]

test('la pastilla que se cuenta junto al almuerzo de mañana es la de anoche', async () => {
  const text = '¿cuánto queda de la fiesta? avísame a las 3 pa irme, ya me tomé la pastilla y mañana almuerzo donde mi mamá a las 2 despiértame antes'
  for (const [id, hour] of [['p31', '03:00'], ['p01', '03:00'], ['p01', '15:00']]) {
    const out = await talk([NEW, '00:40'], text, [act('create_reminder', 'avísame a las 3 pa irme', { title: 'Irme de la fiesta', dateISO: NEW, time: hour }), act('complete_task', 'ya me tomé la pastilla', { targetEventId: id, done: true }),
      act('create_event', 'hoy almuerzo donde mi mamá a las 2', { title: 'Almuerzo donde mi mamá', dateISO: NEW, time: '14:00' })], { events: [party, ...pills], text: 'A la fiesta le quedan 3 horas y 20 minutos.', question: '¿A qué hora quieres que te despierte antes del almuerzo?' })
    assert.deepEqual(out.actions.map(({ type, id: mine, event }) => [type, mine || `${event.date} ${event.time}`]), [['add_event', `${NEW} 3:00 AM`], ['complete_event', 'p31'], ['add_event', `${NEW} 2:00 PM`]], `${id} ${hour}`)
    // La alarma que falta se pregunta, y avisar a las 3 no se «cruza» con la fiesta.
    assert.match(out.follow_up_question, /¿A qué hora quieres que te despierte antes del almuerzo\?$/); assert.doesNotMatch(told(out), /cruza/)
  }
  const context = { todayISO: NEW, tomorrow: SAB, currentTime24: '00:40' }, which = message => doneEvent({ confidence: 'high' }, { message, events: pills, context })?.event?.id
  for (const message of ['ya me tomé la pastilla y hoy almuerzo donde mi mamá a las 2', 'ya me tomé la pastilla hoy almuerzo donde mi mamá', 'ya me tomé la pastilla y el sábado tengo asado', 'ya me tomé la pastilla']) assert.equal(which(message), 'p31', message)
  // El día que sí es de la pastilla se respeta.
  assert.equal(which('ayer ya me tomé la pastilla y hoy tengo asado'), 'p31')
})

test('«la de ayer nomás, y…» la corrige y además hace lo otro', async () => {
  const message = 'la de ayer nomás, y despiértame a la 1 pa alcanzar a llegar al almuerzo'
  const history = [['user', 'ya me tomé la pastilla'], ['assistant', 'Completé «Tomar la pastilla».'], ['assistant', 'Es la de hoy a las 22:00, así que de esa ya no te aviso. Si hablabas de la de ayer, dime.']]
  assert.ok(meantBefore(message, history)); assert.ok(!meantBefore('despiértame a la 1', history))
  const out = await talk([NEW, '00:41'], message, [act('complete_task', 'la de ayer nomás', { targetEventId: 'p31', done: true }), act('create_reminder', 'despiértame a la 1', { title: 'Despertar', dateISO: NEW, time: '01:00', alert: 'alarm' })],
    { events: [party, pills[0], pills[2]], doneEvents: [{ id: 'p01', title: 'Tomar la pastilla', date: NEW, time: '10:00 PM' }], history })
  assert.deepEqual(out.actions.map(({ type, id, done, event }) => [type, id || event.time, done]), [['complete_event', 'p01', false], ['complete_event', 'p31', true], ['add_event', '1:00 PM', undefined]])
})

test('«despiértame a la 1», veinte minutos antes de la una, es en la tarde; a las 3, en la madrugada', async () => {
  const wake = async (time, message, hour = '00:40') => all(await talk([NEW, hour], message, [act('create_reminder', message, { title: 'Despertar', dateISO: NEW, time, alert: 'alarm' })]))[0].event.time
  assert.equal(await wake('01:00', 'despiértame a la 1'), '1:00 PM'); assert.equal(await wake('03:00', 'despiértame a las 3'), '3:00 AM')
  assert.equal(await wake('01:00', 'voy a dormir un rato, despiértame a la 1'), '1:00 AM'); assert.equal(await wake('01:00', 'despiértame a la 1 de la mañana'), '1:00 AM')
  const out = await talk([NEW, '00:40'], 'despiértame a la 1', [act('create_reminder', 'despiértame a la 1', { title: 'Despertar', dateISO: NEW, time: '01:00', alert: 'alarm' })])
  assert.match(told(out), /Si es a las 01:00, dímelo y lo cambio\./)
})

test('lo que ya está igual no se «actualiza»', async () => {
  const wake = e('des', 'Despertar', NEW, '1:00 PM', { alarm: true, reminderOffsets: [0] }), text = 'ya bacán, a la 1 me despiertas'
  const out = await talk([NEW, '00:45'], text, [act('create_reminder', 'a la 1 me despiertas', { title: 'Despertar', dateISO: NEW, time: '13:00', reminderOffsetMinutes: 0, alert: 'alarm' })], { events: [wake] })
  assert.deepEqual(all(out), []); assert.match(out.reply, /«Despertar» ya está en tu agenda hoy a las 13:00/)
  // Lo que falta sí se agrega: estaba sin alarma.
  const more = await talk([NEW, '00:45'], text, [act('create_reminder', 'a la 1 me despiertas', { title: 'Despertar', dateISO: NEW, time: '13:00', reminderOffsetMinutes: 0, alert: 'alarm' })], { events: [{ ...wake, alarm: false, reminderOffsets: [10] }] })
  assert.deepEqual(all(more).map(({ id, updates }) => [id, updates]), [['des', { reminderOffsets: [0], alarm: true }]])
})

test('confirmar el regreso no mueve la salida de hoy', async () => {
  const text = 'ya déjalo así no más, el domingo en la noche. hoy a las 10 y media hago la maleta, y a las 11 y media salgo'
  const events = [e('mal', 'Hacer la maleta', EVE, '10:30 PM'), e('sal', 'Salir a La Serena', EVE, '11:30 PM', { reminderOffsets: [60] })], tasks = [{ id: 'reg', label: 'Regreso de La Serena', done: false, date: DOM }]
  const history = [['user', 'y vuelvo el domingo 3 en la noche, todavía no sé la hora'], ['assistant', 'Tarea «Regreso de La Serena» agregada.']]
  const stays = act('edit_event', 'a las 11 y media salgo', { targetEventId: 'sal', title: 'Salir a La Serena', dateISO: EVE, time: '23:30' })
  // Con el nombre del regreso, sin él, y sin nombrar la salida en otra acción.
  for (const plan of [[act('edit_event', 'el domingo en la noche', { targetEventId: 'sal', title: 'Regreso de La Serena', dateISO: DOM }), stays], [act('edit_event', 'el domingo en la noche', { targetEventId: 'sal', dateISO: DOM }), stays], [act('edit_event', 'el domingo en la noche', { targetEventId: 'sal', dateISO: DOM })]])
    assert.deepEqual(all(await talk([EVE, '18:10'], text, plan, { events, tasks, history, text: 'El regreso sigue para el domingo 3.' })), [], JSON.stringify(plan))
  // Moverla de verdad sí la mueve.
  const moved = await talk([EVE, '18:10'], 'la salida a La Serena pásala para el domingo', [act('edit_event', 'la salida a La Serena pásala para el domingo', { targetEventId: 'sal', dateISO: DOM })], { events, tasks, history })
  assert.deepEqual(all(moved).map(({ id, updates }) => [id, updates]), [['sal', { date: DOM }]])
})

test('una rutina guardada no «falta», y la pregunta dice de qué es la hora', async () => {
  const text = 'Desde hoy quiero caminar todos los días a las 8, estudiar inglés los lunes y jueves en la tarde y leer antes de dormir.', walk = 'Desde hoy quiero caminar todos los días a las 8', study = 'estudiar inglés los lunes y jueves en la tarde'
  const plan = [NEW, SAB, DOM].map(dateISO => act('create_event', walk, { title: 'Caminar', dateISO, time: '08:00' })).concat(['2027-01-04', '2027-01-07'].map(dateISO => act('create_event', study, { title: 'Estudiar inglés', dateISO, category: 'estudio' })), act('create_task', 'leer antes de dormir', { title: 'Leer antes de dormir' }))
  // A las nueve esa hora ya pasó: parte mañana, y es una sola rutina (se proponía otra a las ocho de la noche).
  // También si la IA duda solo de la hora: volver a pensarlo perdía los días, y preguntaba «¿qué día y a qué hora?».
  const unsure = plan.map(action => action.title === 'Estudiar inglés' ? { ...action, confidence: 'low' } : action)
  for (const [hour, first, steps, extra] of [['07:00', NEW, plan, {}], ['09:00', SAB, plan, {}], ['07:00', NEW, unsure, { question: '¿A qué hora de la tarde quieres estudiar inglés los lunes y jueves?' }]]) {
    const out = await talk([NEW, hour], text, steps, extra); assert.equal(out.calls, 1)
    assert.deepEqual(all(out).map(({ type, recurrence, event }) => [type, recurrence?.pattern, recurrence?.startDate, event?.time]), [['add_recurring_event', 'daily', first, '8:00 AM'], ['add_task', undefined, undefined, undefined]], hour)
    assert.equal(out.follow_up_question, '¿A qué hora te recuerdo «Estudiar inglés» los lunes y jueves?')
  }
})

test('«acordarme del asado» se guarda como «Asado»', () => {
  const out = clientSafeAnswer({ reply: '', mode: 'chat_with_action', actions: [{ type: 'add_event', event: { title: 'Acordarme del asado', date: NEW, time: '12:00 PM', endTime: null, icon: 'alarm' } }], proposed_actions: [] }, { message: 'avísame para acordarme del asado', events: [], alerts: null, iosBuild: 122 })
  assert.equal(out.actions[0].event.title, 'Asado')
})

test('lo que se deja para otro día sigue pendiente y sin fecha: ni se borra ni se anota dos veces', async () => {
  const text = 'Hoy no alcancé a ir al banco ni a llamar a mi hermano, lo dejo para otro día. ¿Qué tengo mañana?', said = 'no alcancé a ir al banco ni a llamar a mi hermano, lo dejo para otro día'
  const bank = { id: 'banco', label: 'Ir al banco', done: false, date: EVE }, call = e('hno', 'Llamar a mi hermano', EVE, '7:00 PM')
  const undated = [['edit_task', 'banco', { date: null }], ['add_task', undefined, undefined]], run = (plan, tasks = [bank], when = [NEW, '00:40']) => talk(when, text, plan, { events: [call], tasks, text: 'Mañana no tienes nada agendado.' })
  const shape = out => all(out).map(({ type, id, updates }) => [type, id, updates]).sort((a, b) => a[0] < b[0] ? 1 : -1)
  // La IA los borraba, los anotaba otra vez, o los «cambiaba» sin decir en qué.
  for (const plan of [[act('delete_task', said, { targetTaskId: 'banco' }), act('delete_event', said, { targetEventId: 'hno' })], [act('create_task', said, { title: 'Ir al banco' }), act('create_task', said, { title: 'Llamar a mi hermano' })],
    [act('edit_task', said, { targetTaskId: 'banco', title: 'Ir al banco' }), act('delete_event', said, { targetEventId: 'hno' })]]) {
    const out = await run(plan)
    assert.deepEqual(shape(out), undated, JSON.stringify(plan)); assert.equal(all(out).find(({ task }) => task).task.label, 'Llamar a mi hermano'); assert.deepEqual(out.proposed_actions, [])
  }
  // Si no tenía fecha, ya está como debe.
  assert.deepEqual(all(await run([act('edit_task', said, { targetTaskId: 'banco' })], [{ ...bank, date: undefined }])), [])
  // Con el día dicho, va a ese día; y «bórralo» sí lo borra.
  const day = await talk([NEW, '09:00'], 'lo del banco lo dejo para el lunes', [act('edit_task', 'lo del banco lo dejo para el lunes', { targetTaskId: 'banco', dateISO: '2027-01-04' })], { tasks: [bank] })
  assert.deepEqual(all(day).map(({ updates }) => updates), [{ date: '2027-01-04' }])
  const gone = await talk([NEW, '09:00'], 'borra lo del banco, lo dejo para otro día', [act('delete_task', 'borra lo del banco, lo dejo para otro día', { targetTaskId: 'banco' })], { tasks: [bank] })
  assert.equal(all(gone)[0].type, 'delete_task')
})

test('el mismo pendiente, con el día escrito en el nombre, no se anota dos veces', async () => {
  const back = { id: 'reg', label: 'Regreso de La Serena', done: false, date: DOM }
  for (const title of ['Regreso de La Serena el domingo 3 en la noche', 'Regreso de La Serena domingo 3', 'Regreso de La Serena en la noche', 'Regreso de La Serena']) for (const type of ['create_task', 'edit_task']) {
    const text = 'el regreso es el domingo 3 en la noche, todavía sin hora', out = await talk([EVE, '18:10'], text, [act(type, text, { title, dateISO: DOM, ...(type === 'edit_task' ? { targetTaskId: 'reg' } : {}) })], { tasks: [back] })
    assert.deepEqual(all(out), [], `${type} ${title}`); assert.match(told(out), /«Regreso de La Serena» ya está entre tus tareas el domingo 3/)
  }
  // Sin nada igual, el nombre se guarda como lo escribió la IA.
  const text = 'tarea: cena del domingo', fresh = await talk([EVE, '18:10'], text, [act('create_task', text, { title: 'Cena del domingo', dateISO: DOM })], { tasks: [] })
  assert.equal(all(fresh)[0].task.label, 'Cena del domingo')
})

test('«a las 3 me pasan a buscar», en plena fiesta, es dentro de un rato', async () => {
  const at3 = async (message, time, events = [party]) => { const [action] = all(await talk([NEW, '00:40'], message, [act('create_event', message, { title: 'Que me pasen a buscar', dateISO: NEW, time })], { events })); return action.event.time }
  assert.equal(await at3('a las 3 me pasan a buscar', '15:00'), '3:00 AM'); assert.equal(await at3('a las 3 me pasan a buscar', '03:00'), '3:00 AM')
  // Con la mitad del día dicha, o si no está pasando nada, vale lo que entendió la IA.
  assert.equal(await at3('a las 3 de la tarde me pasan a buscar', '15:00'), '3:00 PM'); assert.equal(await at3('a las 3 me pasan a buscar', '15:00', []), '3:00 PM')
})

test('se pregunta por todo lo que falta, y no por la hora que ya dijo que no sabe', async () => {
  const text = 'Desde hoy quiero caminar todos los días a las 8, estudiar inglés los lunes y jueves en la tarde y leer antes de dormir.', walk = 'Desde hoy quiero caminar todos los días a las 8'
  const steps = [NEW, SAB, DOM].map(dateISO => act('create_event', walk, { title: 'Caminar', dateISO, time: '08:00' })).concat(act('create_event', 'leer antes de dormir', { title: 'Leer antes de dormir', dateISO: NEW }))
  // Lo de inglés solo venía en la pregunta de la IA: preguntar por lo otro lo perdía.
  const question = '¿A qué hora de la tarde quieres estudiar inglés los lunes y jueves, y a qué hora quieres leer antes de dormir?'
  const both = await talk([NEW, '07:00'], text, steps, { question })
  assert.deepEqual(all(both).map(({ type }) => type), ['add_recurring_event']); assert.equal(both.follow_up_question, question)
  // «Todavía sin hora», de algo que ya está ese día: ni «¿a qué hora es?» ni otra tarea igual.
  const back = { id: 'reg', label: 'Regreso de La Serena', done: false, date: DOM }, said = 'el regreso es el domingo 3 en la noche, todavía sin hora. Y recuérdame hacer la maleta a las 10 y media'
  const pack = act('create_reminder', 'recuérdame hacer la maleta a las 10 y media', { title: 'Hacer la maleta', dateISO: EVE, time: '22:30' })
  for (const [plan, extra] of [[[act('create_event', 'el regreso es el domingo 3 en la noche, todavía sin hora', { title: 'Regreso de La Serena', dateISO: DOM }), pack], {}], [[pack], { question: '¿A qué hora quieres que quede el regreso del domingo 3?' }]]) {
    const out = await talk([EVE, '18:10'], said, plan, { tasks: [back], ...extra })
    assert.deepEqual(all(out).map(({ event }) => event?.title), ['Hacer la maleta']); assert.doesNotMatch(told(out), /hora (?:es|quieres)/)
  }
})

test('si al pensarlo otra vez dice que «aún no están agendadas», vale el intento que sí las anotaba', async () => {
  const text = 'Desde hoy quiero caminar todos los días a las 8 y leer antes de dormir. ¿Qué tengo mañana?'
  const first = [NEW, SAB].map(dateISO => act('create_event', 'Desde hoy quiero caminar todos los días a las 8', { title: 'Caminar', dateISO, time: '08:00' })).concat(act('create_event', 'algo que nadie pidió', { title: 'Reunión de padres', dateISO: SAB, time: '10:00' }))
  const plans = [wirePlan(first), wirePlan([], { mode: 'chat_only', userConfirmationText: 'Mañana no tienes nada. Tienes como idea caminar a las 08:00, pero aún no está agendada.' })]
  const out = await ask(text, plans, { clientNow: at(NEW, '07:00'), events: [], tasks: [], history: [], repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0], reminders: [] }, iosBuild: 122 })
  assert.deepEqual(all(out).map(({ type, event }) => [type, event?.title]), [['add_recurring_event', 'Caminar']])
})

test('pedir un recordatorio y que conteste sin ponerlo se piensa otra vez', async () => {
  const text = 'acuérdame la maleta y la comida del gato una hora antes de salir', leave = e('sal', 'Salir a La Serena', EVE, '11:30 PM')
  const lost = wirePlan([], { mode: 'chat_only', userConfirmationText: 'La maleta y la comida del gato ya están entre tus tareas.' })
  const ring = wirePlan([act('create_reminder', text, { title: 'Hacer la maleta', dateISO: EVE, time: '22:30' })])
  const run = plans => ask(text, plans, { clientNow: at(EVE, '18:10'), events: [leave], tasks: [{ id: 'mal', label: 'Hacer la maleta', done: false }], history: [], repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0], reminders: [] }, iosBuild: 122 })
  const out = await run([lost, ring]); assert.equal(out.calls, 2); assert.equal(all(out).length, 1)
  // Si contesta por el aviso, ya está respondido.
  assert.equal((await run([wirePlan([], { mode: 'chat_only', userConfirmationText: 'Te aviso a las 23:20, diez minutos antes de salir.' })])).calls, 1)
})
