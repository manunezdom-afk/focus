// Dos iguales el mismo día, lo que ya está, lo que Focus propuso y la persona aceptó, y «siempre» con un día. Los planes son
// los que devolvió la IA; los nombres y las agendas son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { alreadyPlaced, beforeTrip, landsOn, namedByHour, leavesAsIs, onlyAsked } from '../api/_lib/whichOne.js'
import { alwaysDays, alwaysToo } from '../api/_lib/repeats.js'
import { hasExplicitEditIntent } from '../api/_lib/calendarIntent.js'
import { clientEventTitle, clientSafeAnswer } from '../api/_lib/novaClientSafe.js'

const HOY = '2026-12-28', MAN = '2026-12-29', MIE = '2026-12-30', JUE = '2026-12-31', VIE = '2027-01-01', SAB = '2027-01-02'
const clientNow = Date.parse('2026-12-28T17:05:00-03:00') // lunes
const e = (id, title, date, time, rest = {}) => ({ id, title, date, time, ...rest })
const said = lines => lines.map(([role, content], index) => ({ role, content, at: clientNow - (lines.length - index) * 40000 }))
const talk = (message, plan, { events = [], tasks = [], history = [], ...extra } = {}) => ask(message, plan, { clientNow, events, tasks, history: said(history), repeats: true, late: true, ...extra })
const event = (title, dateISO, time, sourceText, rest = {}) => wireAction({ type: 'create_event', title, dateISO, time, sourceText, ...rest })
const edit = (targetEventId, sourceText, rest = {}) => wireAction({ type: 'edit_event', title: '', targetEventId, sourceText, category: 'otro', ...rest })
const erase = (targetEventId, sourceText) => wireAction({ type: 'delete_event', title: '', targetEventId, sourceText })
const all = out => [...out.actions, ...out.proposed_actions]
const told = out => [out.reply, out.follow_up_question].filter(Boolean).join(' ')
const walks = [e('ocho', 'Caminar', VIE, '8:00 PM'), e('cuarto', 'Caminar', VIE, '8:15 PM'), e('sabado', 'Caminar', SAB, '9:30 AM'), e('leer', 'Leer', SAB, '8:30 AM')]

test('entre dos iguales del mismo día, la hora dice cuál', () => {
  const which = (id, text, type = 'edit_event') => namedByHour({ type, targetEventId: id }, text, walks)?.id || null
  assert.equal(which('ocho', 'borra la de las 20:15', 'delete_event'), 'cuarto')
  assert.equal(which('ocho', 'la caminata del viernes déjala a las 20:00 nomás, no a las 20:15'), 'cuarto')
  assert.equal(which('cuarto', 'mueve la caminata de las 20:00 a las 21:00'), 'ocho')
  assert.equal(which('cuarto', 'borra la de las 8 y cuarto de la noche', 'delete_event'), 'cuarto')
  // Sin decir cuál, o si no hay dos iguales, decide como siempre.
  for (const [id, text] of [['ocho', 'borra la caminata del viernes'], ['ocho', 'déjala a las 21:00'], ['sabado', 'borra la de las 20:15'], ['leer', 'borra la de las 8 y media']]) assert.equal(which(id, text), null, text)
})

test('«borra la de las 20:15» borra esa, aunque la IA haya puesto la otra', async () => {
  const out = await talk('sí, déjala a las 20:00 y borra la de las 20:15', wirePlan([erase('ocho', 'borra la de las 20:15'), event('Caminar', VIE, '20:00', 'sí, déjala a las 20:00')]), { events: walks, history: [['user', 'la caminata del viernes déjala a las 20:00'], ['assistant', 'Hay dos el viernes 1: a las 20:00 y a las 20:15. ¿Cuál dejo?']] })
  assert.deepEqual(all(out).map(action => [action.type, action.id]), [['delete_event', 'cuarto']]); assert.equal(out.actions.length, 0)
})

test('mover una encima de otra igual no deja dos: propone borrar la que sobra', async () => {
  for (const id of ['ocho', 'cuarto']) {
    const out = await talk('ya, pero la caminata del viernes déjala a las 20:00 nomás, no a las 20:15', wirePlan([edit(id, 'la caminata del viernes déjala a las 20:00 nomás, no a las 20:15', { time: '20:00', dateISO: VIE })]), { events: walks, history: [['user', 'sí dale'], ['assistant', 'Listo. Te dejé 2 eventos.\n• Caminar — el viernes 1 20:15\n• Caminar — el sábado 2 09:30']] })
    assert.deepEqual(out.proposed_actions.map(action => [action.type, action.id]), [['delete_event', 'cuarto']], id)
    assert.match(out.follow_up_question, /«Caminar» ya está el viernes 1 a las 20:00\. Te propongo dejar esa y borrar la de las 20:15\./)
  }
  assert.equal(landsOn(walks[1], { time: '8:00 PM' }, walks)?.id, 'ocho'); assert.equal(landsOn(walks[1], { time: '8:00 PM' }, walks, new Set(['ocho'])), null)
  assert.equal(landsOn(walks[1], { time: '9:00 PM' }, walks), null); assert.equal(landsOn({ ...walks[1], repeats: 'todos los viernes' }, { time: '8:00 PM' }, walks), null)
})

test('un plan no vuelve a poner lo que ya está ese día a esa hora', async () => {
  assert.equal(alreadyPlaced({ type: 'create_event', title: 'Caminar', dateISO: VIE, time: '20:00' }, walks)?.id, 'ocho')
  assert.equal(alreadyPlaced({ type: 'create_event', title: 'Caminar', dateISO: VIE, time: '21:00' }, walks), null)
  assert.equal(alreadyPlaced({ type: 'create_event', title: 'Reunión', dateISO: MIE, time: '15:00' }, [e('r', 'Reunión de curso', MIE, '3:00 PM')])?.id, 'r')
  const saved = walks.filter(item => item.id !== 'cuarto'), plan = 'Para completar la semana: caminaría el viernes 1 a las 20:00 y el domingo 3 a las 20:00. Leerías el sábado 2 a las 08:30 y el lunes 4 a las 20:30. ¿Te agendo este plan?'
  const out = await talk('sí, dale', wirePlan([event('Caminar', VIE, '20:00', 'sí, dale'), event('Caminar', '2027-01-03', '20:00', 'sí, dale'), event('Leer', SAB, '08:30', 'sí, dale'), event('Leer', '2027-01-04', '20:30', 'sí, dale')]), { events: saved, history: [['user', 'me propones las otras horas de lectura y caminata de la semana?'], ['assistant', plan]] })
  assert.deepEqual(all(out).map(action => [action.event.title, action.event.date, action.event.time]), [['Caminar', '2027-01-03', '8:00 PM'], ['Leer', '2027-01-04', '8:30 PM']])
})

test('«agéndalo así» al orden que propuso Focus: lo que ya estaba se mueve, sin pedir otro permiso', async () => {
  const events = [e('cv', 'Terminar el currículum', MAN, '8:00 AM'), e('turno', 'Turno en la cafetería', MAN, '3:00 PM', { endTime: '8:00 PM' })]
  const history = [['user', 'mejor deja primero lavar la ropa y después el currículum'], ['assistant', 'Mañana martes, te propongo este orden: lavar la ropa de 09:00 a 10:00 y terminar el currículum de 10:00 a 13:00. ¿Te lo agendo?']]
  const wash = event('Lavar la ropa', MAN, '09:00', 'sí dale, agéndalo así', { durationMinutes: 60 })
  for (const resume of [edit('cv', 'sí dale, agéndalo así', { time: '10:00', dateISO: MAN, durationMinutes: 180 }), event('Terminar el currículum', MAN, '10:00', 'sí dale, agéndalo así', { durationMinutes: 180 })]) {
    const out = await talk('sí dale, agéndalo así', wirePlan([wash, resume]), { events, history })
    assert.equal(out.calls, 1); assert.deepEqual(out.actions.map(action => action.event?.title || [action.id, action.updates.time]), ['Lavar la ropa', ['cv', '10:00 AM']])
  }
})

test('«el lunes siempre… y el miércoles a la 1» se repite todas las semanas, cada día a su hora', async () => {
  for (const [text, days] of [['el lunes siempre busco a los niños a las 4', '1'], ['siempre voy a inglés el martes a las 7', '2'], ['siempre tengo clase los martes y jueves', '2,4'], ['el lunes a las 4 siempre busco a los niños', '1'],
    ['el lunes tengo dentista como siempre', ''], ['el lunes nos vemos a la hora de siempre', ''], ['el lunes casi siempre tengo reunión', ''], ['el lunes siempre me cuesta levantarme, alarma a las 7', ''], ['siempre que pueda voy el lunes', ''], ['el viernes siempre hay taco, salgo a las 5', '']])
    assert.equal(alwaysDays(text).map(list => list.join()).join('|'), days, text)
  assert.equal(alwaysToo('el jueves a las 6', 'el martes siempre tengo inglés a las 6 y el jueves a las 6', 4), 'los jueves a las 6')
  // Otra cosa después del día no hereda el «siempre».
  assert.equal(alwaysToo('el miércoles a las 5 dentista', 'el lunes siempre tengo inglés a las 4 y el miércoles a las 5 dentista', 3), null)
  const text = 'Necesito ordenar la semana, el lunes siempre busco a los niños a las 5 y el miércoles a las 4, tengo reunión de curso el miércoles a las 3, alcanzo a llegar?'
  const out = await talk(text, wirePlan([event('Buscar a los niños', '2027-01-04', '17:00', 'el lunes siempre busco a los niños a las 5'), event('Buscar a los niños', MIE, '16:00', 'el miércoles a las 4'), event('Reunión de curso', MIE, '15:00', 'tengo reunión de curso el miércoles a las 3')],
    { userConfirmationText: 'La reunión termina a las 16:00, justo cuando los buscas: llegas con lo justo.' }), { events: [e('r', 'Reunión de curso', MIE, '3:00 PM', { endTime: '4:00 PM' })] })
  assert.deepEqual(all(out).map(action => [action.type, action.event.time, action.recurrence?.weekdays?.join()]), [['add_recurring_event', '5:00 PM', '1'], ['add_recurring_event', '4:00 PM', '3']])
})

test('«déjala como está» no cambia nada, y «después de…» dice cuándo y no cuál', async () => {
  const events = [e('r', 'Reunión de curso', MIE, '3:00 PM', { endTime: '4:00 PM' }), e('n', 'Buscar a los niños', MIE, '4:00 PM'), e('n2', 'Buscar a los niños', '2027-01-04', '5:00 PM')]
  const history = [['user', 'el miércoles tengo reunión a las 3 y busco a los niños a las 4, alcanzo?'], ['assistant', 'Quedan pegados: solo alcanzas si el traslado es inmediato.']]
  const text = 'ya, pero la reunión termina a las 4 y tengo que salir a buscar a los niños a esa misma hora, déjala como está por ahora'
  const same = await talk(text, wirePlan([edit('n', text, { time: '16:00' })], { userConfirmationText: 'Queda igual. Si el traslado se alarga, avísame y la muevo.' }), { events, history })
  assert.equal(all(same).length, 0); assert.doesNotMatch(told(same), /qué quieres cambiar/i)
  const moved = await talk('mueve la reunión del miércoles y déjala después de buscar a los niños, a las 6', wirePlan([edit('r', 'mueve la reunión del miércoles y déjala después de buscar a los niños, a las 6', { time: '18:00' })]), { events, history })
  assert.deepEqual(moved.actions.map(action => [action.id, action.updates.time]), [['r', '6:00 PM']])
})

test('«dejo el presupuesto para mañana» es una orden; «dejo a los niños en el colegio», no', async () => {
  for (const [text, asks] of [['ya, dejo el presupuesto para mañana después de la reunión con Ana', true], ['lo dejo para el viernes', true], ['paso el dentista al jueves', true], ['dejo a los niños en el colegio a las 8', false], ['paso a buscar a Diego el jueves', false], ['dejé las llaves en la casa', false], ['dejo la torta para el cumpleaños', false]])
    assert.equal(hasExplicitEditIntent(text), asks, text)
  const out = await talk('ya, dejo el presupuesto para mañana después de la reunión con Ana', wirePlan([wireAction({ type: 'edit_task', title: '', targetTaskId: 'p', time: '18:00', sourceText: 'ya, dejo el presupuesto para mañana después de la reunión con Ana' })]), { events: [e('a', 'Reunión con Ana', MAN, '5:00 PM', { endTime: '6:00 PM' })], tasks: [{ id: 'p', label: 'Mandar el presupuesto', done: false, date: MAN }] })
  assert.deepEqual(out.actions.map(action => [action.type, action.updates.time]), [['edit_task', '18:00']])
  // La IA a veces cambia la tarea sin escribir la hora: es cuando termina esa reunión. Sin una sola reunión así, queda como estaba.
  const bare = events => talk('ya, dejo el presupuesto para mañana después de la reunión con Ana', wirePlan([wireAction({ type: 'edit_task', title: '', targetTaskId: 'p', sourceText: 'después de la reunión con Ana' })]), { events, tasks: [{ id: 'p', label: 'Mandar el presupuesto', done: false, date: MAN }] })
  assert.deepEqual((await bare([e('a', 'Reunión con Ana', MAN, '5:00 PM', { endTime: '6:00 PM' })])).actions.map(action => action.updates), [{ time: '18:00' }])
  assert.deepEqual((await bare([e('a', 'Reunión con Ana', MIE, '5:00 PM', { endTime: '6:00 PM' })])).actions, [])
})

test('una tarea que ya tiene ese día y esa hora no se repite como actividad, y se dice cuándo avisa', async () => {
  const tasks = [{ id: 'p', label: 'Mandar el presupuesto', done: false, date: MAN, time: '18:00' }], history = [['user', 'mañana mando el presupuesto. me pones un aviso pa no olvidarlo?'], ['assistant', '¿A qué hora más o menos?']]
  const out = await talk('ponlo a las 6 de la tarde nomás, junto con el presupuesto', wirePlan([event('Mandar el presupuesto', MAN, '18:00', 'ponlo a las 6 de la tarde nomás, junto con el presupuesto', { type: 'create_reminder' })]), { tasks, history })
  assert.equal(all(out).length, 0); assert.match(told(out), /«Mandar el presupuesto» ya está entre tus tareas mañana a las 18:00\. Te aviso a las 17:30\./)
  const other = await talk('ponme otro mañana a las 6 de la tarde para mandar el presupuesto', wirePlan([event('Mandar el presupuesto', MAN, '18:00', 'ponme otro mañana a las 6 de la tarde para mandar el presupuesto', { type: 'create_reminder' })]), { tasks })
  assert.equal(all(other).length, 1)
})

test('«tipo 7» antes de un bus de las 8 de la mañana es a las 7 de la mañana', async () => {
  const events = [e('bus', 'Bus a Valdivia', JUE, '8:00 AM')], at = (time, title = 'Salir al terminal', list = events) => beforeTrip({ dateISO: JUE, time }, title, list)
  assert.equal(at('19:00'), '07:00'); assert.equal(at('07:00'), null); assert.equal(at('19:00', 'Cena con Marta'), null); assert.equal(at('14:00'), null)
  assert.equal(at('19:00', 'Salir al terminal', [e('bus', 'Bus a Valdivia', JUE, '9:00 PM')]), null)
  const out = await talk('tipo 7', wirePlan([event('Salir al terminal', JUE, '19:00', 'tipo 7')]), { events, history: [['user', 'el jueves avísame cuándo salir al terminal'], ['assistant', '¿A qué hora quieres salir hacia el terminal?']] })
  assert.deepEqual(all(out).map(action => action.event.time), ['7:00 AM'])
})

test('el nombre largo se guarda entero en las versiones que lo aceptan', () => {
  const title = 'Dejar lista la opción vegetariana, marinar la carne y cortar las papas'
  assert.equal(clientEventTitle(title, 100), title); assert.ok(clientEventTitle(title).length <= 60)
  const answer = { mode: 'chat_with_action', reply: '', actions: [{ type: 'add_event', event: { title, date: MIE, time: '7:00 PM' } }], proposed_actions: [] }
  assert.equal(clientSafeAnswer(answer, { iosBuild: 120 }).actions[0].event.title, title); assert.ok(clientSafeAnswer(answer, {}).actions[0].event.title.length <= 60)
})

test('«era para el miércoles» mueve lo que acaba de guardar, y no deja otra igual', async () => {
  const alarm = e('des', 'Despertar', MAN, '8:00 AM', { alarm: true, reminderOffsets: [0] }), text = 'ah sí, era para el miércoles', history = [['user', 'mañana despiértame a las 8'], ['assistant', 'Listo, «Despertar» quedó mañana a las 08:00.']]
  const again = event('Despertar', MIE, '08:00', text, { alert: 'alarm' })
  for (const plan of [wirePlan([again]), wirePlan([again, erase('des', text)])]) {
    const out = await talk(text, plan, { events: [alarm], history, alarms: true })
    assert.deepEqual(all(out).map(action => [action.type, action.id, action.updates.date]), [['edit_event', 'des', MIE]])
  }
  // Sin decir que era para otro día, es una nueva.
  const more = await talk('y despiértame el miércoles a las 8 también', wirePlan([event('Despertar', MIE, '08:00', 'y despiértame el miércoles a las 8 también', { alert: 'alarm' })]), { events: [alarm], history, alarms: true })
  assert.deepEqual(all(more).map(action => action.type), ['add_event'])
})

test('«déjalos», «ponlos», «córrelos»: también es cambiar', () => {
  for (const text of ['pagar la luz y leer el contrato déjalos mañana tipo 6', 'ponlos a las 5', 'córrelos para el jueves']) assert.equal(hasExplicitEditIntent(text), true, text)
})

test('la hora que contesta es de lo que Focus preguntó, y no de lo otro de la charla', async () => {
  const tacos = { id: 'tacos', title: 'Noche de tacos', date: '2027-01-01', time: '9:00 PM' }, asked = '¿A qué hora es «Comprar las cosas», el jueves 31?', message = 'tipo 5 de la tarde estaría bien'
  const history = [['user', 'déjala a las 9 pm y recuérdame comprar las cosas el jueves 31'], ['assistant', 'Actualicé «Noche de tacos»: el viernes 1 a las 21:00 (antes, el viernes 1 a las 20:00).'], ['assistant', asked]]
  const buy = wireAction({ type: 'create_reminder', title: 'Comprar las cosas', dateISO: '2026-12-31', time: '17:00', sourceText: message }), dinner = extra => wireAction({ type: 'edit_event', title: '', targetEventId: 'tacos', sourceText: message, ...extra })
  // Con su hora, o con un aviso de 28 horas antes: las dos veces era la hora de la compra.
  for (const extra of [{ time: '17:00' }, { reminderOffsetMinutes: 1680 }]) {
    const out = await talk(message, wirePlan([dinner(extra), buy]), { events: [tacos], history })
    assert.deepEqual(out.actions.map(({ type, event }) => [type, event?.title, event?.time]), [['add_event', 'Comprar las cosas', '5:00 PM']])
  }
  // Si la nombra, dice «las dos» o pide cambiarla, se respeta.
  const keeps = (text, edits = false) => onlyAsked([dinner({ time: '17:00' }), buy], { message: text, asked, events: [tacos], named: (title, said) => said.includes('tacos'), edits }).length
  assert.deepEqual([keeps('a las 5, y los tacos también'), keeps('las dos a las 5'), keeps('a las 5, y la noche de tacos a las 5'), keeps('a las 5 y muévela a las 5', true), keeps('a las 5')], [2, 2, 2, 2, 1])
})

test('«déjala como está por ahora»: la hora que contaba no mueve nada', async () => {
  const events = [e('r', 'Reunión de curso', MIE, '3:00 PM', { endTime: '4:00 PM' }), e('n', 'Buscar a los niños', MIE, '4:00 PM')], text = 'ya, pero la reunión termina a las 4 y tengo que salir a esa misma hora, déjala como está por ahora y veamos si alcanzo'
  const out = await talk(text, wirePlan([edit('r', text, { time: '16:00' })], { userConfirmationText: 'Dejé la reunión a las 16:00.' }), { events, history: [['user', 'el miércoles tengo reunión a las 3'], ['assistant', 'Quedan pegados.']] })
  assert.equal(all(out).length, 0); assert.match(out.reply, /^Queda como está: «Reunión de curso», .* a las 15:00\.$/)
  for (const yes of ['déjala como está', 'dejémosla así como está', 'la dejo como está por ahora', 'que quede como está nomás']) assert.equal(leavesAsIs(yes), true, yes)
  for (const no of ['déjala como está, pero a las 5', 'déjala como estaba', 'el de hoy déjalo como está, solo cambia el del lunes', 'déjala así a las 6', 'deja la reunión como está y mueve el dentista a las 5', 'déjala como está y recuérdame comprar pan', 'déjala a las 9', 'así está bien']) assert.equal(leavesAsIs(no), false, no)
})
