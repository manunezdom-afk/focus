// Lo que se dice después del primer mensaje: «y también una hora antes», «de la
// tarde», «cámbiale el nombre», «mejor a las 10». Visto en 25 conversaciones con
// la IA real (22-12): entendía bien y el servidor cambiaba otra cosa o preguntaba.
import test from 'node:test'
import assert from 'node:assert/strict'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { ask, days } from './helpers/novaPerfect.js'
import { asksPlan, buildingPlan } from '../api/_lib/novaAdvice.js'
import { prepareNovaRoute } from '../api/_lib/novaRuntime.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { novaTierRoute, selectNovaRoutes } from '../api/_lib/novaRouter.js'
import { buildDateContext } from '../api/_lib/dateContext.js'

const event = (id, title, date, time, extra = {}) => ({ id, title, date, time, ...extra })
const edit = (targetEventId, sourceText, fields, extra) => wirePlan([wireAction({ type: 'edit_event', targetEventId, sourceText, ...fields })], extra)
const create = (title, dateISO, time, sourceText, extra = {}) => wireAction({ type: 'create_event', title, dateISO, time, sourceText, ...extra })
const chat = (...turns) => turns.map((content, index) => ({ role: index % 2 ? 'assistant' : 'user', content }))
const all = out => [...out.actions, ...out.proposed_actions]

const prueba = event('e-prueba', 'Prueba de historia', days.viernes, '10:00 AM')
test('«y también una hora antes» agrega un aviso: no mueve la prueba', async () => {
  const history = chat('tengo prueba de historia el viernes a las 10', 'Listo, Prueba de historia el viernes 25 a las 10:00.', '¿me puedes avisar un día antes?', 'Actualicé «Prueba de historia».')
  const out = await ask('y también una hora antes', edit('e-prueba', 'una hora antes', { reminderOffsetMinutes: 60 }), {
    events: [{ ...prueba, reminderOffsets: [1440, 0] }], history, discussedEventIds: ['e-prueba'] })
  assert.deepEqual(out.actions.map(action => action.updates), [{ reminderOffsets: [1440, 60, 0] }])
  assert.equal(out.calls, 1)
})
test('sin «también», el aviso nuevo reemplaza al anterior', async () => {
  const out = await ask('avísame mejor 2 horas antes de la prueba de historia', edit('e-prueba', 'avísame mejor 2 horas antes de la prueba de historia', { reminderOffsetMinutes: 120 }), { events: [{ ...prueba, reminderOffsets: [1440] }] })
  assert.deepEqual(out.actions[0]?.updates, { reminderOffsets: [120] })
})
test('«un día antes y una hora antes» son dos avisos', async () => {
  const text = 'el viernes a las 10 tengo prueba de historia, avísame un día antes y una hora antes'
  const out = await ask(text, wirePlan([create('Prueba de historia', days.viernes, '10:00', text, { reminderOffsetMinutes: 1440 })]), { events: [] })
  assert.deepEqual(out.actions[0]?.event.reminderOffsets, [1440, 60])
})
test('correr la hora sigue corriendo la hora', async () => {
  for (const text of ['se atrasó una hora', 'córrelo una hora antes', 'una hora antes']) {
    const out = await ask(text, edit('e-prueba', text, { time: text === 'se atrasó una hora' ? '11:00' : '09:00' }), {
      events: [prueba], history: chat('tengo prueba de historia el viernes a las 10', 'Listo, Prueba de historia el viernes 25 a las 10:00.'), discussedEventIds: ['e-prueba'] })
    assert.equal(all(out)[0]?.updates.time, text === 'se atrasó una hora' ? '11:00 AM' : '9:00 AM', text)
  }
})

test('«salgo a las 8» contesta por el sábado del que se hablaba', async () => {
  const out = await ask('salgo a las 8 de la mañana', wirePlan([create('Ir a la playa', days.sábado, '08:00', 'salgo a las 8 de la mañana')]), {
    history: chat('el sábado voy a la playa', '¿A qué hora más o menos?') })
  assert.deepEqual(out.actions.map(({ event }) => [event.title, event.date, event.time]), [['Ir a la playa', days.sábado, '8:00 AM']])
  assert.equal(out.calls, 1)
})
test('sin ningún día conversado, una hora que ya pasó es la de mañana', async () => {
  const out = await ask('salgo a las 8 de la mañana', wirePlan([create('Salir', days.hoy, '08:00', 'salgo a las 8 de la mañana')]))
  assert.deepEqual(out.actions.map(({ event }) => [event.title, event.date, event.time]), [['Salir', days.mañana, '8:00 AM']])
})

test('«¿me puedes armar un plan para estudiar?» muestra el plan, no pregunta la hora', async () => {
  const text = '¿me puedes armar un plan para estudiar?'
  const blocks = [days.mañana, days.jueves, days.domingo].map(date => create('Estudiar para la prueba del lunes', date, '14:00', text, { durationMinutes: 120, category: 'estudio' }))
  const out = await ask(text, wirePlan(blocks, { mode: 'proposal', userConfirmationText: 'Te propongo tres bloques de dos horas. ¿Te los agendo?' }), {
    tasks: [{ id: 't-estudiar', label: 'Estudiar para la prueba del lunes', done: false, date: days.lunes }], events: [],
    history: chat('tengo que estudiar para la prueba del lunes', 'Tarea «Estudiar para la prueba del lunes» agregada.') })
  assert.equal(out.actions.length, 0)
  assert.deepEqual(out.proposed_actions.map(({ event }) => [event.date, event.time, event.endTime]), [days.mañana, days.jueves, days.domingo].map(date => [date, '2:00 PM', '4:00 PM']))
  assert.equal(out.calls, 1)
})

const equipo = event('e-equipo', 'Reunión de equipo', days.mañana, '3:00 PM', { endTime: '4:00 PM' })
const saved = chat('reunión de equipo mañana de 3 a 4', 'Listo, Reunión de equipo mañana a las 15:00.')
test('cambia el nombre de una actividad', async () => {
  for (const [text, title] of [['cámbiale el nombre a reunión de diseño', 'Reunión de diseño'], ['ponle reunión de diseño', 'Reunión de diseño'], ['es con Tomás', 'Reunión de equipo con Tomás']]) {
    const out = await ask(text, edit('e-equipo', text, { title }), { events: [equipo], history: saved, discussedEventIds: ['e-equipo'] })
    assert.deepEqual(out.actions.map(action => action.updates), [{ title }], text)
    assert.equal(out.calls, 1, text)
  }
})
test('un nombre que nadie pidió cambiar se queda como está', async () => {
  for (const title of ['Reunión de equipo', 'Junta de trabajo']) {
    const out = await ask('cambia la reunión de equipo a las 5', edit('e-equipo', 'cambia la reunión de equipo a las 5', { title, time: '17:00' }), { events: [equipo] })
    assert.deepEqual(out.actions[0]?.updates, { time: '5:00 PM' }, title)
  }
})

const gym = event('e-gym', 'Gimnasio', days.mañana, '7:00 AM')
const gymSaved = chat('mañana tengo gimnasio a las 7', 'Listo, Gimnasio mañana a las 07:00.')
test('«de la tarde» corrige la hora recién guardada, a la primera', async () => {
  for (const text of ['de la tarde', 'pero en la tarde', 'no, de la tarde', 'pm']) {
    const out = await ask(text, edit('e-gym', text, { time: '19:00' }), { events: [gym], history: gymSaved, discussedEventIds: ['e-gym'] })
    assert.deepEqual(out.actions[0]?.updates, { time: '7:00 PM' }, text)
    assert.equal(out.calls, 1, text)
  }
})
test('un detalle dicho después se agrega, a la primera', async () => {
  const partido = event('e-fut', 'Partido de fútbol', days.domingo, '12:00 PM')
  const history = chat('el domingo a las 12 tengo partido de fútbol', 'Listo, Partido de fútbol el domingo 27 a las 12:00.')
  const out = await ask('es en el estadio nacional', edit('e-fut', 'es en el estadio nacional', { subtitle: 'Estadio Nacional' }), { events: [partido], history, discussedEventIds: ['e-fut'] })
  assert.deepEqual(out.actions[0]?.updates, { subtitle: 'Estadio Nacional' })
  assert.equal(out.calls, 1)
})
test('«la de mañana es a las 5» elige entre dos con el mismo nombre', async () => {
  const pedro = [event('e-p1', 'Reunión con Pedro', days.mañana, '4:00 PM'), event('e-p2', 'Reunión con Pedro', days.viernes, '4:00 PM')]
  const history = chat('reunión con Pedro mañana a las 4 y el viernes a las 4', 'Listo. Te dejé 2 eventos.\n• Reunión con Pedro — mañana 16:00\n• Reunión con Pedro — viernes 25 16:00')
  const extra = { events: pedro, history, discussedEventIds: ['e-p1', 'e-p2'] }
  const out = await ask('la de mañana es a las 5', edit('e-p1', 'la de mañana es a las 5', { time: '17:00' }), extra)
  assert.deepEqual(out.actions.map(action => [action.id, action.updates]), [['e-p1', { time: '5:00 PM' }]])
  assert.equal(out.calls, 1)
  // «A las 9 de la mañana» dice la hora, no cuál de las dos.
  const vague = await ask('es a las 9 de la mañana', edit('e-p1', 'es a las 9 de la mañana', { time: '09:00' }), extra)
  assert.equal(vague.actions.length, 0)
})

test('un cambio que no cambia nada no se propone', async () => {
  const quimica = { id: 't-q', label: 'Hacer un trabajo de química', done: false, date: days.martes }
  const history = chat('¿cuándo puedo hacer el trabajo de química?', 'Te recomiendo mañana a las 10:00, durante 2 horas. ¿Te lo agendo?')
  const same = wirePlan([wireAction({ type: 'edit_task', targetTaskId: 't-q', title: quimica.label, dateISO: days.martes, sourceText: 'dale, la primera opción' })])
  const right = wirePlan([create('Hacer un trabajo de química', days.mañana, '10:00', 'dale, la primera opción', { durationMinutes: 120 })])
  const out = await ask('dale, la primera opción', [same, right], { tasks: [quimica], events: [], history })
  assert.deepEqual(all(out).map(action => [action.type, action.event?.date]), [['add_event', days.mañana]])
  const there = await ask('la reunión de equipo es a las 3', edit('e-equipo', 'la reunión de equipo es a las 3', { time: '15:00' }), { events: [equipo] })
  assert.equal(all(there).length, 0)
  assert.equal(there.reply, '«Reunión de equipo» ya está en tu agenda mañana a las 15:00.')
})

// Lo que se repite: el iPhone guarda cada fecha como un evento aparte.
const addDays = (date, count) => new Date(Date.parse(`${date}T12:00:00Z`) + count * 864e5).toISOString().slice(0, 10)
const daily = Array.from({ length: 14 }, (_, index) => event(`e-rem-${index}`, 'Tomar un remedio', addDays(days.hoy, index), '9:00 PM'))
const weekly = [days.lunes, addDays(days.lunes, 2)].flatMap((first, day) => Array.from({ length: 6 }, (_, week) => event(`e-gym-${day}-${week}`, 'Gimnasio', addDays(first, week * 7), '7:00 PM')))
const dailySaved = chat('todos los días a las 9 de la noche tengo que tomar un remedio', 'Listo. Te dejé «Tomar un remedio» todos los días a las 21:00 (14 próximas).')
const weeklySaved = chat('todos los lunes y miércoles tengo gimnasio a las 7 de la tarde', 'Listo. Te dejé 2 eventos.\n• Gimnasio — todos los lunes 19:00 (12 próximas)\n• Gimnasio — todos los miércoles 19:00 (12 próximas)')
test('«mejor a las 10», recién creada la serie, cambia todas sus fechas', async () => {
  // La IA a veces nombra solo la primera, y a veces todas.
  for (const listed of [daily.slice(0, 1), daily]) {
    const plan = wirePlan(listed.map(item => wireAction({ type: 'edit_event', targetEventId: item.id, time: '22:00', sourceText: 'mejor a las 10' })))
    const out = await ask('mejor a las 10', plan, { events: daily, history: dailySaved, discussedEventIds: ['e-rem-0'] })
    assert.deepEqual(out.actions.map(action => [action.id, action.updates]), daily.map(item => [item.id, { time: '10:00 PM' }]))
    assert.equal(new Set(out.actions.map(action => action.actionId)).size, 14)
    assert.equal(out.calls, 1)
  }
})
test('«bórralo», recién creada la serie, muestra todas antes de borrar', async () => {
  const out = await ask('bórralo', wirePlan([wireAction({ type: 'delete_event', targetEventId: 'e-rem-0', sourceText: 'bórralo' })], { mode: 'proposal' }), { events: daily, history: dailySaved, discussedEventIds: ['e-rem-0'] })
  assert.equal(out.actions.length, 0)
  assert.equal(out.proposed_actions.filter(action => action.type === 'delete_event').length, 14)
})
test('si habla de una sola fecha, cambia esa', async () => {
  for (const [text, id] of [['el de hoy a las 10', 'e-rem-0'], ['el de mañana a las 10', 'e-rem-1'], ['hoy mejor a las 10', 'e-rem-0']]) {
    const out = await ask(text, edit(id, text, { time: '22:00' }), { events: daily, history: dailySaved, discussedEventIds: ['e-rem-0'] })
    assert.deepEqual(all(out).map(action => action.id), [id], text)
  }
})
test('«cambia todos los gimnasios» y «los gimnasios de los lunes»', async () => {
  const every = await ask('cambia todos los gimnasios a las 8', edit('e-gym-0-0', 'cambia todos los gimnasios a las 8', { time: '20:00' }), { events: weekly })
  assert.equal(every.actions.length, 12)
  const mondays = await ask('cambia el gimnasio de los lunes a las 8', edit('e-gym-0-0', 'cambia el gimnasio de los lunes a las 8', { time: '20:00' }), { events: weekly })
  assert.deepEqual(mondays.actions.map(action => action.id), weekly.slice(0, 6).map(item => item.id))
  assert.ok([...every.actions, ...mondays.actions].every(action => action.updates.time === '8:00 PM'))
})
test('sin decir cuál, pregunta si es uno o todos, y entiende la respuesta', async () => {
  const text = 'cambia el gimnasio a las 8', plan = said => edit('e-gym-0-0', said, { time: '20:00' })
  const asked = await ask(text, plan(text), { events: weekly })
  assert.equal(asked.reply, '«Gimnasio» se repite. ¿Cambio solo el del lunes 28 o todos los que vienen?')
  const history = chat(text, asked.reply)
  const every = await ask('todos', plan('todos'), { events: weekly, history })
  assert.equal(every.actions.length, 12)
  for (const answer of ['solo el del lunes', 'solo ese']) {
    const one = await ask(answer, plan(answer), { events: weekly, history })
    assert.deepEqual(one.actions.map(action => action.id), ['e-gym-0-0'], answer)
  }
  const gone = await ask('borra el gimnasio', wirePlan([wireAction({ type: 'delete_event', targetEventId: 'e-gym-0-0', sourceText: 'borra el gimnasio' })], { mode: 'proposal' }), { events: weekly })
  assert.equal(gone.reply, '«Gimnasio» se repite. ¿Borro solo el del lunes 28 o todos los que vienen?')
})
test('«mejor los martes» corre cada semana al martes', async () => {
  const mondays = weekly.slice(0, 6), history = chat('todos los lunes a las 7 de la tarde tengo gimnasio', 'Listo. Te dejé «Gimnasio» todos los lunes a las 19:00 (12 próximas).')
  const out = await ask('mejor los martes', edit('e-gym-0-0', 'mejor los martes', { dateISO: days.martes }), { events: mondays, history, discussedEventIds: ['e-gym-0-0'] })
  assert.deepEqual(out.actions.map(action => action.updates.date), mondays.map(item => addDays(item.date, 1)))
})
test('dos reuniones con el mismo nombre no son una serie: se pregunta cuál', async () => {
  const two = [event('e-1', 'Reunión con Pedro', days.mañana, '4:00 PM'), event('e-2', 'Reunión con Pedro', days.viernes, '4:00 PM')]
  const out = await ask('cambia la reunión con Pedro a las 5', edit('e-1', 'cambia la reunión con Pedro a las 5', { time: '17:00' }), { events: two })
  assert.match(out.reply, /^Tienes más de uno: .*¿A cuál te refieres\?$/)
})

test('«vuelvo como a las 7» es cuándo termina: no mueve la salida', async () => {
  const playa = event('e-playa', 'Ir a la playa', days.sábado, '8:00 AM'), history = chat('el sábado a las 8 voy a la playa', 'Listo, Ir a la playa el sábado 26 a las 08:00.')
  for (const text of ['vuelvo como a las 7', 'termina a las 7 de la tarde', 'es hasta las 7']) {
    const out = await ask(text, edit('e-playa', text, { time: '19:00' }), { events: [playa], history, discussedEventIds: ['e-playa'] })
    assert.deepEqual(out.actions.map(action => action.updates), [{ endTime: '7:00 PM' }], text)
    assert.equal(out.calls, 1, text)
  }
  const work = event('e-pega', 'Trabajo', days.mañana, '9:00 AM')
  const shift = await ask('salgo a las 6', edit('e-pega', 'salgo a las 6', { time: '18:00' }), { events: [work], history: chat('mañana trabajo a las 9', 'Listo, Trabajo mañana a las 09:00.'), discussedEventIds: ['e-pega'] })
  assert.deepEqual(all(shift)[0]?.updates, { endTime: '6:00 PM' })
  // «Salgo a las 9» de un paseo es otra hora de salida.
  const later = await ask('mejor salgo a las 9', edit('e-playa', 'mejor salgo a las 9', { time: '09:00' }), { events: [playa], history, discussedEventIds: ['e-playa'] })
  assert.deepEqual(all(later)[0]?.updates, { time: '9:00 AM' })
})
test('«el banco a las 11» le pone la hora a la tarea, a la primera', async () => {
  const banco = { id: 't-ir', label: 'Ir al banco', done: false, date: days.mañana }
  const history = chat('mañana tengo que ir al banco, al supermercado y a la farmacia', 'Listo. Anoté 3 tareas para mañana.\n• Ir al banco\n• Ir al supermercado\n• Ir a la farmacia')
  const out = await ask('el banco a las 11', wirePlan([wireAction({ type: 'edit_task', targetTaskId: 't-ir', title: 'Ir al banco', time: '11:00', sourceText: 'el banco a las 11' })]), { tasks: [banco], events: [], history })
  assert.deepEqual(out.actions.map(action => [action.id, action.updates]), [['t-ir', { time: '11:00' }]])
  assert.equal(out.calls, 1)
})
test('dos avisos de lo mismo no son otra actividad', async () => {
  const text = 'mañana a las 3 tengo reunión, avísame un día antes y una hora antes'
  const out = await ask(text, wirePlan([create('Reunión', days.mañana, '15:00', 'mañana a las 3 tengo reunión, avísame un día antes', { reminderOffsetMinutes: 1440 }),
    create('Aviso: Reunión', days.mañana, '14:00', 'una hora antes', { type: 'create_reminder' })]), { events: [] })
  assert.deepEqual(all(out).map(({ event }) => [event.title, event.reminderOffsets]), [['Reunión', [1440, 60]]])
  // Un encargo propio antes de la actividad sí es otra cosa.
  const errand = 'mañana a las 8 de la tarde tengo fútbol, acuérdame echar las zapatillas 15 minutos antes'
  const two = await ask(errand, wirePlan([create('Fútbol', days.mañana, '20:00', 'mañana a las 8 de la tarde tengo fútbol'),
    create('Echar las zapatillas', days.mañana, '19:45', 'acuérdame echar las zapatillas 15 minutos antes', { type: 'create_reminder' })]), { events: [] })
  assert.equal(all(two).length, 2)
})
test('«cada mes» y «cada 15 días» quedan anotados en sus próximas fechas', async () => {
  const text = 'el 10 de cada mes tengo que pagar la tarjeta'
  const out = await ask(text, wirePlan([wireAction({ type: 'create_task', title: 'Pagar la tarjeta el día 10 de cada mes', dateISO: '2027-01-10', sourceText: text })], { userConfirmationText: 'Focus no repite cada mes.' }), { tasks: [] })
  assert.deepEqual(out.actions.map(({ task }) => [task.label, task.date]), ['2027-01-10', '2027-02-10', '2027-03-10', '2027-04-10', '2027-05-10', '2027-06-10'].map(date => ['Pagar la tarjeta', date]))
  assert.equal(new Set(out.actions.map(action => action.actionId)).size, 6)
  assert.equal(out.follow_up_question, 'Queda en sus próximas 6 fechas.')
  const cut = await ask('todos los meses, el 31, cobrar el arriendo', wirePlan([wireAction({ type: 'create_task', title: 'Cobrar el arriendo', dateISO: '2026-12-31', sourceText: 'todos los meses, el 31, cobrar el arriendo' })]), { tasks: [] })
  assert.deepEqual(cut.actions.map(({ task }) => task.date), ['2026-12-31', '2027-01-31', '2027-02-28', '2027-03-31', '2027-04-30', '2027-05-31'])
  const biweekly = await ask('cada 15 días tengo terapia, desde mañana a las 5', wirePlan([create('Terapia', days.mañana, '17:00', 'cada 15 días tengo terapia, desde mañana a las 5')]), { events: [] })
  assert.deepEqual(all(biweekly).map(({ event }) => event.date).slice(0, 3), [days.mañana, addDays(days.mañana, 15), addDays(days.mañana, 30)])
})
test('«todos los meses», después de anotarla, agrega los que siguen', async () => {
  const rent = { id: 't-renta', label: 'Pagar el arriendo', done: false, date: '2027-01-05' }, history = chat('necesito acordarme de pagar el arriendo el 5', 'Tarea «Pagar el arriendo» agregada.')
  for (const action of [{ type: 'edit_task', targetTaskId: 't-renta', title: 'Pagar el arriendo', dateISO: '2027-01-05' }, { type: 'create_task', title: 'Pagar el arriendo', dateISO: '2027-02-05' }]) {
    const out = await ask('todos los meses', wirePlan([wireAction({ sourceText: 'todos los meses', ...action })]), { tasks: [rent], history })
    assert.deepEqual(all(out).map(({ task }) => task.date).slice(0, 5), ['2027-02-05', '2027-03-05', '2027-04-05', '2027-05-05', '2027-06-05'], action.type)
    assert.ok(all(out).every(({ type, task }) => type === 'add_task' && task.label === 'Pagar el arriendo'))
  }
})

test('«cada 8 horas por 3 días» deja todos los avisos, y dice cuál es el último', async () => {
  const text = 'tengo que tomar un antibiótico cada 8 horas por 3 días, empiezo mañana a las 8 de la mañana'
  const out = await ask(text, wirePlan([create('Tomar antibiótico', days.mañana, '08:00', text, { type: 'create_reminder', category: 'salud' })], { userConfirmationText: 'Te lo recordaré cada 8 horas durante 3 días.' }), { events: [] })
  assert.deepEqual(out.actions.map(({ type, event, recurrence }) => [type, event.date, event.time, recurrence.pattern, recurrence.count]), [
    ['add_recurring_event', days.mañana, '8:00 AM', 'daily', 3], ['add_recurring_event', days.mañana, '4:00 PM', 'daily', 3], ['add_recurring_event', addDays(days.mañana, 1), '12:00 AM', 'daily', 3]])
  assert.equal(new Set(out.actions.map(action => action.actionId)).size, 3)
  assert.match(out.follow_up_question, /^Son 9 avisos: el último es el \S+ \d+ a las 00:00\.$/)
  // Cada 2 horas no se repite de noche: llega hasta las 22:00.
  const water = 'recuérdame tomar agua cada 2 horas desde las 4 de la tarde'
  const today = await ask(water, wirePlan([create('Tomar agua cada 2 horas', days.mañana, '16:00', water, { type: 'create_reminder' })]), { events: [] })
  assert.deepEqual(all(today).map(({ type, event }) => [type, event.title, event.time]), ['4:00 PM', '6:00 PM', '8:00 PM', '10:00 PM'].map(time => ['add_event', 'Tomar agua', time]))
})
test('un plan para toda la semana trae cada día que nombra', async () => {
  const text = 'hazme un plan de estudio para toda la semana, 1 hora al día', first = days.mañana, dates = Array.from({ length: 5 }, (_, index) => addDays(first, index))
  const name = date => `${new Date(`${date}T12:00:00Z`).toLocaleDateString('es', { weekday: 'long', timeZone: 'UTC' })} ${Number(date.slice(8))}`
  const block = create('Estudiar', first, '08:00', text, { durationMinutes: 60, category: 'estudio' })
  const range = await ask(text, wirePlan([block], { mode: 'proposal', userConfirmationText: `Propongo estudiar 1 hora al día de ${name(dates[0])} a ${name(dates[4])}, a las 08:00. ¿Confirmas el plan?` }), { events: [] })
  assert.deepEqual(range.proposed_actions.map(({ event }) => [event.date, event.time, event.endTime]), dates.map(date => [date, '8:00 AM', '9:00 AM']))
  const list = await ask(text, wirePlan([block], { mode: 'proposal', userConfirmationText: `Entonces: ${name(dates[0])}, ${name(dates[2])} y ${name(dates[4])}, a las 08:00. ¿Confirmas?` }), { events: [] })
  assert.deepEqual(list.proposed_actions.map(({ event }) => event.date), [dates[0], dates[2], dates[4]])
})
test('un pago con día y sin hora es un pendiente: no pregunta la hora', async () => {
  const text = 'el 5 de cada mes pago el arriendo y el 10 la tarjeta'
  const out = await ask(text, wirePlan([create('Pagar el arriendo', '2027-01-05', null, 'el 5 de cada mes pago el arriendo'), create('Pagar la tarjeta', '2027-01-10', null, 'el 10 la tarjeta')]), { tasks: [], events: [] })
  assert.equal(all(out).length, 12)
  assert.deepEqual(all(out).filter(({ task }) => task.label === 'Pagar la tarjeta').map(({ task }) => task.date).sort(), ['2027-01-10', '2027-02-10', '2027-03-10', '2027-04-10', '2027-05-10', '2027-06-10'])
  // Lo que ya estaba anotado no va dos veces.
  const rent = { id: 't-renta', label: 'Pagar el arriendo', done: false, date: '2027-01-05' }, history = chat('necesito acordarme de pagar el arriendo el 5', 'Tarea «Pagar el arriendo» agregada.')
  for (const action of [{ type: 'edit_task', targetTaskId: 't-renta', dateISO: '2027-01-05' }, { type: 'create_task', title: 'Pagar el arriendo', dateISO: '2027-01-05' }]) {
    const more = await ask('todos los meses', wirePlan([wireAction({ sourceText: 'todos los meses', ...action })]), { tasks: [rent], history })
    assert.deepEqual(more.actions.map(({ task }) => task.date), ['2027-02-05', '2027-03-05', '2027-04-05', '2027-05-05', '2027-06-05'], action.type)
    assert.equal(more.calls, 1, action.type)
  }
})
test('el segundo aviso sin decir de qué es de lo que se acaba de anotar', async () => {
  const text = 'mañana a las 3 tengo reunión, avísame un día antes y una hora antes'
  const out = await ask(text, wirePlan([create('Reunión', days.mañana, '15:00', 'mañana a las 3 tengo reunión, avísame un día antes', { reminderOffsetMinutes: 1440 }),
    wireAction({ type: 'edit_event', reminderOffsetMinutes: 60, confidence: 'low', sourceText: 'una hora antes' })], { needsClarification: true, clarificationQuestion: '¿Quieres que también te avise una hora antes de la reunión?' }), { events: [] })
  assert.deepEqual(out.actions.map(({ event }) => [event.title, event.reminderOffsets]), [['Reunión', [1440, 60]]])
  assert.equal(out.calls, 1)
  assert.equal(out.follow_up_question, null)
})

const onScreen = 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.'
const review = (originalRequest, ...actionLabels) => ({ id: 'propuesta-1', originalRequest, actionLabels })
const names = list => list.map(({ type, event, task, id }) => [type, event?.title || task?.label || id, event?.time || task?.date || null])
test('una propuesta con tareas se ajusta igual que una de puros horarios', async () => {
  const text = 'organízame la tarde de mañana: estudiar 2 horas, gimnasio 1 hora y comprar comida', said = 'mejor el gimnasio primero'
  const pendingReview = review(text, `Crear: Estudiar · ${days.mañana} · 1:00 PM–3:00 PM`, `Crear: Gimnasio · ${days.mañana} · 3:00 PM–4:00 PM`, 'Añadir tarea: Comprar comida')
  const batch = [create('Gimnasio', days.mañana, '13:00', said, { durationMinutes: 60 }), create('Estudiar', days.mañana, '14:00', said, { durationMinutes: 120 }),
    wireAction({ type: 'create_task', title: 'Comprar comida', dateISO: days.mañana, sourceText: said })]
  for (const actions of [batch, batch.slice(0, 2)]) {
    const out = await ask(said, wirePlan(actions, { mode: 'proposal', userConfirmationText: 'Primero gimnasio y después estudiar. ¿Confirmas?' }), { events: [], tasks: [], pendingReview, history: chat(text, onScreen) })
    assert.deepEqual(names(out.proposed_actions), [['add_event', 'Gimnasio', '1:00 PM'], ['add_event', 'Estudiar', '2:00 PM'], ['add_task', 'Comprar comida', days.mañana]])
    assert.equal(out.replacesProposalId, 'propuesta-1')
    assert.equal(out.calls, 1)
  }
})
test('«el estudio en la mañana», «el jueves no puedo» y «saca el baño» ajustan la propuesta', async () => {
  const blocks = (...list) => list.map(([title, date, time, endTime]) => ({ type: 'add_event', event: { title, date, time, endTime } }))
  const turn = (text, request, before, after, fields = {}) => ask(text, wirePlan(after.map(([title, date, time, durationMinutes]) => create(title, date, time, text, { durationMinutes })), { mode: 'proposal' }), {
    events: [], history: chat(request, onScreen), pendingReview: review(request, ...before.map(([title, date, time, end]) => `Crear: ${title} · ${date} · ${time}–${end}`)),
    pendingProposal: { id: 'propuesta-1', originalRequest: request, actions: blocks(...before) }, ...fields })
  const morning = await turn('el estudio en la mañana', 'ordéname el sábado: lavar el auto y estudiar 2 horas',
    [['Lavar el auto', days.sábado, '7:00 PM', '8:00 PM'], ['Estudiar', days.sábado, '8:00 PM', '10:00 PM']], [['Lavar el auto', days.sábado, '19:00', 60], ['Estudiar', days.sábado, '09:00', 120]])
  assert.deepEqual(names(morning.proposed_actions), [['add_event', 'Estudiar', '9:00 AM'], ['add_event', 'Lavar el auto', '7:00 PM']])
  assert.equal(morning.calls, 1)
  const week = [days.mañana, days.jueves, days.viernes].map(date => ['Estudiar', date, '9:00 AM', '10:00 AM'])
  const off = await turn('el jueves no puedo', 'hazme un plan de estudio para toda la semana, 1 hora al día', week, [['Estudiar', days.mañana, '09:00', 60], ['Estudiar', days.viernes, '09:00', 60]])
  assert.deepEqual(off.proposed_actions.map(({ event }) => event.date), [days.mañana, days.viernes])
  assert.equal(off.calls, 1)
  const house = [['Ordenar la cocina', days.sábado, '9:00 AM', '10:00 AM'], ['Ordenar el baño', days.sábado, '10:00 AM', '11:00 AM']]
  const less = await turn('saca el baño', 'hazme un plan para ordenar mi casa el sábado', house, [['Ordenar la cocina', days.sábado, '09:00', 60]])
  assert.deepEqual(names(less.proposed_actions), [['add_event', 'Ordenar la cocina', '9:00 AM']])
  assert.equal(less.replacesProposalId, 'propuesta-1')
})
test('con algo por borrar en pantalla, un encargo nuevo se suma: no se queda esperando', async () => {
  const doctor = event('e-medico', 'Médico', days.mañana, '10:00 AM'), day = Number(days.mañana.slice(8))
  const context = { events: [doctor], tasks: [], history: chat('mañana a las 10 tengo médico', 'Listo, Médico mañana a las 10:00.', 'cancélalo', onScreen), pendingReview: review('cancélalo', `Eliminar: Médico · ${day} dic · 10:00`) }
  const said = 'y agrega dentista el viernes a las 5', dentist = create('Dentista', days.viernes, '17:00', said, { category: 'salud' })
  for (const [mode, actions] of [['chat_with_action', [dentist]], ['proposal', [wireAction({ type: 'delete_event', targetEventId: 'e-medico', sourceText: said }), dentist]]]) {
    const out = await ask(said, wirePlan(actions, { mode }), context)
    assert.deepEqual(names(out.proposed_actions), [['delete_event', 'e-medico', null], ['add_event', 'Dentista', '5:00 PM']], mode)
    assert.equal(out.replacesProposalId, 'propuesta-1', mode)
  }
})
test('descartar y aplicar se entienden como los dice la gente', async () => {
  const context = { events: [event('e-medico', 'Médico', days.mañana, '10:00 AM')], history: chat('cancela el médico', onScreen), pendingReview: review('cancela el médico', 'Eliminar: Médico · 23 dic · 10:00') }
  for (const text of ['no, mejor déjalo', 'no, déjalo así', 'mejor no', 'no gracias', 'olvídalo', 'no lo borres']) {
    const out = await ask(text, wirePlan([], { mode: 'proposal_discard' }), context)
    assert.equal(out.proposalDecision?.decision, 'discard', text)
  }
  for (const text of ['listo, agéndalo', 'sí', 'ya, dale', 'está perfecto, aplícalo']) {
    const out = await ask(text, wirePlan([], { mode: 'confirmation' }), context)
    assert.equal(out.proposalDecision?.decision, 'confirm', text)
  }
  // «No, a las 6» o «pero el jueves no» no botan ni aplican nada por su cuenta.
  for (const [text, mode] of [['no, mejor a las 6', 'proposal_discard'], ['sí, pero el jueves no', 'confirmation']]) {
    const out = await ask(text, [wirePlan([], { mode }), wirePlan([], { mode })], context)
    assert.equal(out.proposalDecision, undefined, text)
  }
  // Si lo último fue una pregunta del ajuste, «agéndalo» no aplica lo que no pidió.
  const asked = await ask('ya, agéndalo', wirePlan([], { mode: 'chat_only', userConfirmationText: '¿Con qué día reemplazo el jueves?' }), { ...context, history: [...context.history, ...chat('el jueves no puedo', '¿Qué otro día quieres usar?')] })
  assert.equal(asked.proposalDecision, undefined)
})
test('«cámbialos a las 9» habla de toda la serie', async () => {
  const yoga = Array.from({ length: 4 }, (_, index) => event(`e-yoga-${index}`, 'Yoga', addDays(days.lunes, index * 7), '8:00 AM'))
  const out = await ask('cámbialos a las 9', edit('e-yoga-0', 'cámbialos a las 9', { time: '09:00' }), { events: yoga, history: chat('todos los lunes a las 8 yoga', 'Listo. Te dejé «Yoga» todos los lunes a las 08:00 (4 próximas).', 'bórralos', onScreen, 'no, déjalos', 'De acuerdo. No apliqué la propuesta.') })
  assert.equal(all(out).length, 4)
})
test('«recuérdame tomar agua cada 2 horas» parte en dos horas, sin preguntar desde cuándo', async () => {
  const text = 'recuérdame tomar agua cada 2 horas'
  const out = await ask(text, wirePlan([create('Tomar agua', days.hoy, '14:00', text, { type: 'create_reminder' })]), { events: [] })
  assert.ok(all(out).length > 1)
  assert.ok(all(out).every(({ event }) => event.title === 'Tomar agua' && event.date === days.hoy))
  assert.equal(out.calls, 1)
})
test('un plan que nombra dos días («mañana» y «hoy») usa los dos sin dudar', async () => {
  const text = 'Ayúdame a preparar mañana: qué tengo, qué dejo listo hoy y cuándo hago mis pendientes.'
  const out = await ask(text, wirePlan([create('Comprar pan', days.hoy, '20:00', 'preparar mañana', { durationMinutes: 30 }),
    create('Hacer el informe', days.mañana, '13:00', 'preparar mañana', { durationMinutes: 120 })], { mode: 'proposal', userConfirmationText: 'Hoy el pan y mañana el informe. ¿Te lo agendo?' }), { events: [], tasks: ['Comprar pan', 'Hacer el informe'].map((label, index) => ({ id: `t-${index}`, label, done: false, date: null })) })
  assert.deepEqual(out.proposed_actions.map(({ event }) => event.date), [days.hoy, days.mañana])
  assert.equal(out.calls, 1)
})
test('«antes de mañana» es un plazo y «mejor solo mañana» recorta el plan', async () => {
  const report = { id: 't-informe', label: 'Hacer el informe', done: false, date: days.mañana }
  const text = '¿Cuándo me conviene hacer «Hacer el informe»? Propónme un horario libre antes de mañana.'
  const out = await ask(text, wirePlan([create('Hacer el informe', days.hoy, '17:00', text, { durationMinutes: 120 })], { mode: 'proposal' }), { events: [], tasks: [report] })
  assert.equal(out.calls, 1)
  assert.equal(all(out)[0].event.date, days.hoy)
  const request = 'Ayúdame a preparar «Entrevista» del jueves', said = 'mejor solo mañana en la tarde'
  const blocks = [[days.mañana, '10:00 AM', '11:00 AM'], [days.jueves, '8:00 AM', '10:00 AM']]
  const cut = await ask(said, wirePlan([create('Preparar entrevista', days.mañana, '13:00', said, { durationMinutes: 60 })], { mode: 'proposal' }), {
    events: [], history: chat(request, onScreen), pendingReview: review(request, ...blocks.map(([date, from, to]) => `Crear: Preparar entrevista · ${date} · ${from}–${to}`)),
    pendingProposal: { id: 'propuesta-1', originalRequest: request, actions: blocks.map(([date, time, endTime]) => ({ type: 'add_event', event: { title: 'Preparar entrevista', date, time, endTime } })) } })
  assert.equal(cut.calls, 1)
  assert.deepEqual(names(cut.proposed_actions), [['add_event', 'Preparar entrevista', '1:00 PM']])
})
test('si el texto de la IA cruza las horas de su propio plan, se muestra el plan y no ese texto', async () => {
  const text = 'Ayúdame a planear mi día: qué hago primero y a qué hora hago mis pendientes.'
  const tasks = ['Comprar pan', 'Mandar el correo'].map((label, index) => ({ id: `t-${index}`, label, done: false, date: null }))
  const plan = [create('Comprar pan', days.hoy, '18:00', text, { durationMinutes: 30 }), create('Mandar el correo', days.hoy, '21:00', text, { durationMinutes: 30 })]
  const crossed = await ask(text, wirePlan(plan, { mode: 'proposal', userConfirmationText: 'Primero manda el correo en el hueco de 18:00 a 19:00; después compra el pan entre 21:00 y 21:30. ¿Te agendo ambos bloques?' }), { events: [], tasks })
  assert.equal(all(crossed).length, 2)
  assert.equal(crossed.follow_up_question, null)
  for (const good of ['Primero compra el pan de 18:00 a 18:30 y manda el correo a las 21:00. ¿Te agendo ambos bloques?', 'A las 18:00 compra pan; a las 21:00 manda el correo. ¿Lo agendo?',
    'Te propongo comprar pan y mandar el correo entre las 18:00 y las 21:30. ¿Te parece?']) {
    const out = await ask(text, wirePlan(plan, { mode: 'proposal', userConfirmationText: good }), { events: [], tasks })
    assert.equal(out.follow_up_question, good)
  }
})
test('en un plan, la hora que la IA le pone a un pendiente es su bloque, como los demás', async () => {
  const text = 'Ayúdame a planear mi semana: reparte mis pendientes entre los días, según lo que ya tengo agendado.'
  const tasks = [{ id: 't-regalo', label: 'Comprar un regalo', done: false, date: null }, { id: 't-informe', label: 'Mandar el informe', done: false, date: days.lunes }]
  // Con el día escrito, o sin él porque la tarea ya lo tenía.
  for (const dateISO of [days.lunes, null]) {
    const out = await ask(text, wirePlan([create('Comprar un regalo', days.mañana, '10:00', text, { durationMinutes: 60 }),
      wireAction({ type: 'edit_task', targetTaskId: 't-informe', dateISO, time: '11:00', sourceText: text })],
    { mode: 'proposal', userConfirmationText: 'Te propongo comprar el regalo mañana a las 10:00 y mandar el informe el lunes a las 11:00. ¿Te parece?' }), { events: [], tasks })
    assert.equal(out.calls, 1)
    assert.deepEqual(out.proposed_actions.map(({ event }) => [event.title, event.date, event.time, event.endTime]), [['Comprar un regalo', days.mañana, '10:00 AM', '11:00 AM'], ['Mandar el informe', days.lunes, '11:00 AM', '11:30 AM']])
  }
})
test('«dale» a «hazlo hoy de 16:00 a 18:00» agenda ese bloque, con su duración', async () => {
  const tasks = [{ id: 't-informe', label: 'Hacer el informe', done: false, date: days.mañana }]
  const history = chat('¿Cuándo me conviene hacer «Hacer el informe»? Propónme un horario libre antes de mañana.', 'Te conviene hacerlo hoy martes de 16:00 a 18:00: es un bloque libre y llegas con el informe listo.')
  const out = await ask('dale', wirePlan([wireAction({ type: 'edit_task', targetTaskId: 't-informe', dateISO: days.hoy, time: '16:00', sourceText: 'dale' })]), { events: [], tasks, history })
  assert.equal(out.calls, 1)
  assert.deepEqual(out.actions.map(({ type, event }) => [type, event.title, event.date, event.time, event.endTime]), [['add_event', 'Hacer el informe', days.hoy, '4:00 PM', '6:00 PM']])
})
test('si la persona dice la hora de la tarea, se cambia la tarea', async () => {
  const text = 'pon la tarea del informe para mañana a las 5'
  const tasks = [{ id: 't-informe', label: 'Hacer el informe', done: false, date: days.jueves }]
  const out = await ask(text, wirePlan([wireAction({ type: 'edit_task', targetTaskId: 't-informe', dateISO: days.mañana, time: '17:00', sourceText: text })]), { events: [], tasks })
  assert.deepEqual(all(out).map(({ type, updates }) => [type, updates.time]), [['edit_task', '17:00']])
})
const plan3 = [['Comprar un regalo', days.hoy], ['Lavar el auto', days.mañana], ['Ordenar la pieza', days.jueves]]
const blocks3 = (dates, sourceText) => plan3.map(([title], index) => create(title, dates[index], '18:00', sourceText, { durationMinutes: 60 }))
const open3 = request => ({ events: [], tasks: plan3.map(([label], index) => ({ id: `t-${index}`, label, done: false, date: null })), history: chat(request.split('\n')[0], onScreen),
  pendingReview: review(request, ...plan3.map(([title, date]) => `Crear: ${title} · ${date} · 6:00 PM–7:00 PM`)),
  pendingProposal: { id: 'propuesta-1', originalRequest: request, actions: plan3.map(([title, date]) => ({ type: 'add_event', event: { title, date, time: '6:00 PM', endTime: '7:00 PM' } })) } })
test('«mañana no puedo», «y el jueves tampoco»: el plan se corre sin dudar y no pierde nada', async () => {
  for (const [said, dates] of [['mañana no puedo', [days.hoy, days.jueves, days.viernes]], ['no puedo mañana', [days.hoy, days.viernes, days.jueves]],
    ['mañana y el jueves no puedo', [days.hoy, days.viernes, days.sábado]]]) {
    const out = await ask(said, wirePlan(blocks3(dates, said), { mode: 'proposal' }), open3('Ayúdame a planear mi semana'))
    assert.equal(out.calls, 1, said)
    assert.deepEqual(out.proposed_actions.map(({ event }) => event.date), [...dates].sort(), said)
    assert.equal(out.replacesProposalId, 'propuesta-1')
  }
  // El ajuste anterior sigue valiendo, y nada queda en un día que dejó fuera.
  const again = open3('Ayúdame a planear mi semana\nmañana no puedo'), said = 'y el jueves tampoco'
  const wrong = await ask(said, [wirePlan(blocks3([days.hoy, days.mañana, days.viernes], said), { mode: 'proposal' }), wirePlan(blocks3([days.hoy, days.viernes, days.sábado], said), { mode: 'proposal' })], again)
  assert.equal(wrong.calls, 2)
  assert.deepEqual(wrong.proposed_actions.map(({ event }) => event.date), [days.hoy, days.viernes, days.sábado])
})
test('repartir pendientes por día los cambia de fecha: no los anota otra vez', async () => {
  const text = 'Ayúdame a planear mi semana: reparte mis pendientes entre los días, según lo que ya tengo agendado.'
  const tasks = plan3.map(([label], index) => ({ id: `t-${index}`, label, done: false, date: null }))
  for (const type of ['create_task', 'create_event', 'edit_task']) {
    const out = await ask(text, wirePlan(plan3.map(([title], index) => wireAction({ type, title: type === 'edit_task' ? '' : title, targetTaskId: type === 'edit_task' ? `t-${index}` : null,
      dateISO: [days.mañana, days.jueves, days.sábado][index], time: null, sourceText: text })), { mode: 'proposal', userConfirmationText: 'Te propongo repartirlos así. ¿Te parece?' }), { events: [], tasks })
    assert.equal(out.calls, 1, type)
    assert.deepEqual(out.proposed_actions.map(({ type, id, updates }) => [type, id, updates.date]), [['edit_task', 't-0', days.mañana], ['edit_task', 't-1', days.jueves], ['edit_task', 't-2', days.sábado]], type)
  }
  // Y ese plan también se ajusta: con el ajuste, una tarea puede ganar su hora.
  const said = 'mañana no puedo', labels = [days.mañana, days.jueves, days.sábado].map((date, index) => `Editar ${plan3[index][0]}: ${date}`)
  const moved = await ask(said, wirePlan([create('Comprar un regalo', days.viernes, '10:00', said, { durationMinutes: 30 }), ...[1, 2].map(index =>
    wireAction({ type: 'edit_task', targetTaskId: `t-${index}`, dateISO: [days.jueves, days.sábado][index - 1], sourceText: said }))], { mode: 'proposal' }), { events: [], tasks, history: chat(text, onScreen), pendingReview: review(text, ...labels) })
  assert.equal(moved.calls, 1)
  assert.equal(moved.replacesProposalId, 'propuesta-1')
  assert.deepEqual(moved.proposed_actions.map(({ type }) => type), ['add_event', 'edit_task', 'edit_task'])
})
test('«ok» a la propuesta en pantalla la aplica aunque la IA vuelva a preguntar', async () => {
  for (const userConfirmationText of ['¿Quieres confirmar el plan propuesto para comprar un regalo hoy?', 'La propuesta sigue pendiente de confirmación. Di «confirmo» para guardarla.']) {
    const out = await ask('ok', wirePlan([], { mode: 'chat_only', userConfirmationText }), open3('Ayúdame a planear mi semana'))
    assert.deepEqual(out.proposalDecision, { id: 'propuesta-1', decision: 'confirm' })
  }
  const other = await ask('ok, pero más tarde', wirePlan([], { mode: 'chat_only', userConfirmationText: '¿Quieres confirmar el plan?' }), open3('Ayúdame a planear mi semana'))
  assert.equal(other.proposalDecision, undefined)
})
test('pedir otra cosa con un plan por días en pantalla la suma al plan', async () => {
  const text = 'Ayúdame a planear mi semana', said = 'y mañana a las 6 tengo dentista'
  const tasks = plan3.map(([label], index) => ({ id: `t-${index}`, label, done: false, date: null }))
  const out = await ask(said, wirePlan([create('Dentista', days.mañana, '18:00', said)]), { events: [], tasks, history: chat(text, onScreen),
    pendingReview: review(text, `Editar Comprar un regalo: ${days.jueves}`, `Editar Lavar el auto: ${days.viernes}`) })
  assert.equal(out.replacesProposalId, 'propuesta-1')
  assert.deepEqual(out.proposed_actions.map(({ type, id, event }) => id || `${type} ${event.title}`), ['t-0', 't-1', 'add_event Dentista'])
})

const guided = 'Ayúdame a planear mi semana: pregúntame qué tengo que hacer y repártelo entre los días.'
const noon = Date.parse('2026-12-22T15:00:00Z')
const route = (message, extra = {}) => prepareNovaRoute(sanitizeNovaRequest({ message, clientNow: noon, clientTimezone: 'America/Santiago', ...extra }).body, buildDateContext(noon, 'America/Santiago'), novaTierRoute('luna'))
const whatToDo = 'Esta semana estás libre. Dime todo lo que tienes que hacer, aunque no sepas las horas, y lo reparto.'
test('lo que cuenta al planear llega como plan con horas, no como pendientes sueltos', async () => {
  const said = 'tengo que comprar los regalos, terminar un trabajo y ver a mi abuela'
  const out = await ask(said, wirePlan([['Comprar los regalos', days.mañana, '10:00'], ['Terminar un trabajo', days.viernes, '10:00'], ['Ver a mi abuela', days.sábado, '11:00']]
    .map(([title, date, time]) => create(title, date, time, said, { durationMinutes: 60 })), { mode: 'proposal', userConfirmationText: '¿Lo agendo así?' }), { events: [], tasks: [], history: chat(guided, whatToDo) })
  assert.equal(out.calls, 1); assert.deepEqual(out.actions, [])
  assert.deepEqual(out.proposed_actions.map(({ event }) => [event.title, event.date]), [['Comprar los regalos', days.mañana], ['Terminar un trabajo', days.viernes], ['Ver a mi abuela', days.sábado]])
})
test('se sabe cuándo está armando un plan y cuándo ya es otra cosa', () => {
  for (const text of [guided, 'Ayúdame a preparar mañana', 'organízame el día', 'ordena mis pendientes', 'planifiquemos la semana', 'me ayudas a organizar bien mi tarde?']) assert.ok(asksPlan(text), text)
  for (const text of ['tengo que ordenar la pieza mañana', 'tengo que preparar el lunes la presentación', 'mañana preparar la cena', 'recuérdame organizar las tareas', 'no quiero planear mi semana', 'Ayúdame a preparar «Entrevista de trabajo» del jueves: ármame un plan']) assert.ok(!asksPlan(text), text)
  const thread = chat(guided, whatToDo)
  for (const text of ['estudiar', 'comprar pan y lavar el auto', 'el jueves trabajo todo el día']) assert.ok(buildingPlan(text, thread), text)
  for (const text of ['nada todavía, gracias', '¿qué tengo el jueves?', 'dale', 'olvídalo']) assert.ok(!buildingPlan(text, thread), text)
  assert.ok(!buildingPlan('comprar pan', chat(guided, onScreen)), 'el plan ya está en pantalla')
  assert.ok(!buildingPlan('comprar pan', chat('¿qué tengo mañana?', 'Mañana estás libre.')))
  // Anotó algo con su hora y Focus preguntó qué más: sigue siendo el mismo plan.
  assert.ok(buildingPlan('comprar pan', [...thread, ...chat('mañana gimnasio a las 7 am', 'Listo, Ir al gimnasio mañana a las 07:00.'), { role: 'assistant', content: '¿Qué más tienes que hacer?' }]))
})
test('sin pendientes, el pedido de un plan pregunta en vez de hablar de ellos', () => {
  assert.match(route(guided).reminder, /no tiene tareas anotadas/)
  assert.match(route(guided, { tasks: [{ id: 't-1', label: 'Comprar pan', done: false }] }).reminder, /mode=proposal con la acción de cada uno/)
  assert.doesNotMatch(route('tengo que comprar pan').reminder, /no tiene tareas/)
  const building = route('comprar pan y estudiar a las 5', { history: chat(guided, whatToDo) })
  assert.match(building.reminder, /un create_event por cosa/); assert.match(building.systemPrompt, /"freeSlots"/)
  // Son las 12:00: lo que ya terminó no se cuenta como parte de la semana.
  const day = [['Desayuno con Ana', '2026-12-22', '9:00 AM', '10:00 AM'], ['Trámite largo', '2026-12-22', '11:30 AM', '1:00 PM'], ['Cena de equipo', '2026-12-21', '8:00 PM', '10:00 PM'], ['Dentista', '2026-12-23', '9:00 AM', '10:00 AM']]
    .map(([title, date, time, endTime], index) => ({ ...event(`e-${index}`, title, date, time), endTime }))
  const seen = (message, extra) => day.map(({ title }) => title).filter(title => route(message, { events: day, ...extra }).systemPrompt.includes(title))
  assert.deepEqual(seen(guided), ['Trámite largo', 'Dentista']); assert.deepEqual(seen('comprar pan', { history: chat(guided, whatToDo) }), ['Trámite largo', 'Dentista'])
  assert.deepEqual(seen('¿Qué me conviene hacer ahora?'), ['Trámite largo', 'Dentista'])
  assert.match(route('¿Qué me conviene hacer ahora?', { history: chat('voy a buscar a mi hermano a las 3', 'Listo, agendado.') }).reminder, /Decide solo con lo que hay ahora/)
  assert.match(route('estudiar para la prueba del viernes', { history: chat(guided, whatToDo) }).reminder, /va a más tardar el 2026-12-24/)
  assert.doesNotMatch(route('estudiar', { history: chat(guided, whatToDo) }).reminder, /a más tardar/)
  for (const message of ['¿qué hice hoy?', '¿qué me recomiendas para no repetir lo que pasó ayer?']) assert.equal(seen(message).length, 4, message)
})
test('«listo» a la propuesta la aplica aunque la IA cambie de tema', async () => {
  const out = await ask('listo', wirePlan([], { mode: 'chat_only', userConfirmationText: '¿Quieres que haga algo más?' }), open3('Ayúdame a planear mi semana'))
  assert.deepEqual(out.proposalDecision, { id: 'propuesta-1', decision: 'confirm' })
})
test('«el informe, que es como dos horas» habla del informe y no de lo que sigue', async () => {
  const said = 'mañana tengo que terminar el informe de la u que es como dos horas y en la tarde quiero salir a correr'
  const out = await ask(said, wirePlan([create('Terminar el informe de la u', days.mañana, '10:00', said, { durationMinutes: 120 }), create('Salir a correr', days.mañana, '17:00', said, { durationMinutes: 45 })],
    { mode: 'proposal' }), { events: [], tasks: [], history: chat('Ayúdame a preparar mañana', whatToDo) })
  assert.equal(out.calls, 1); assert.equal(out.proposed_actions.length, 2)
})
test('«alárgala media hora» suma a lo que ya dura', async () => {
  const team = event('e-equipo', 'Reunión de equipo', days.mañana, '3:00 PM', { endTime: '4:00 PM' })
  const history = chat('reunión de equipo mañana de 3 a 4', 'Listo, Reunión de equipo mañana de 15:00 a 16:00.')
  // La IA manda a veces el total y a veces solo lo que se suma: queda igual.
  for (const [text, durationMinutes, endTime] of [['alárgala media hora', 30, '4:30 PM'], ['alárgala media hora', 90, '4:30 PM'], ['que dure 15 minutos más', 15, '4:15 PM'], ['hazla media hora más larga', 30, '4:30 PM'],
    ['acórtala 20 minutos', 20, '3:40 PM'], ['alárgala a 2 horas', 120, '5:00 PM'], ['hazla de 2 horas', 120, '5:00 PM'], ['que dure una hora y media', 90, '4:30 PM']]) {
    const out = await ask(text, edit('e-equipo', text, { durationMinutes }), { events: [team], history, discussedEventIds: ['e-equipo'] })
    assert.deepEqual(out.actions[0]?.updates, { endTime }, text)
  }
})
test('lo que prepara una prueba o una entrega queda antes de ese día', async () => {
  const said = 'quiero ir al gimnasio 3 veces y estudiar para la prueba del viernes'
  const plan = (...study) => wirePlan([...study.map(date => create('Estudiar para la prueba', date, '10:00', said, { durationMinutes: 120 })),
    ...[days.mañana, days.viernes, days.domingo].map(date => create('Gimnasio', date, '18:00', said, { durationMinutes: 60 }))], { mode: 'proposal' })
  const options = { events: [], tasks: [], history: chat(guided, whatToDo) }
  const late = await ask(said, [plan(days.mañana, days.sábado), plan(days.mañana, days.jueves)], options)
  assert.equal(late.calls, 2)
  assert.deepEqual(late.proposed_actions.filter(({ event }) => /Estudiar/.test(event.title)).map(({ event }) => event.date), [days.mañana, days.jueves])
  // El mismo día de la prueba también es tarde; un informe sí se termina ese día.
  const sameDay = await ask(said, [plan(days.mañana, days.viernes), plan(days.mañana, days.jueves)], options)
  assert.equal(sameDay.calls, 2)
  const report = 'terminar el informe para el viernes y comprar pan'
  const due = await ask(report, wirePlan([create('Terminar el informe', days.viernes, '10:00', report, { durationMinutes: 120 }), create('Comprar pan', days.jueves, '12:00', report, { durationMinutes: 30 })], { mode: 'proposal' }), options)
  assert.equal(due.calls, 1)
  const early = await ask(said, plan(days.mañana, days.jueves), options)
  assert.equal(early.calls, 1)
})
test('en el plan de un día, un pendiente con hora y sin fecha es para ese día', async () => {
  const tasks = plan3.map(([label], index) => ({ id: `t-${index}`, label, done: false, date: null }))
  const timed = tasks.map(({ id }, index) => wireAction({ type: 'edit_task', targetTaskId: id, dateISO: '', time: ['11:00', '15:00', '17:00'][index], sourceText: plan3[index][0] }))
  for (const [text, date] of [['Ayúdame a planear mi día: qué hago primero y a qué hora hago mis pendientes.', days.hoy], ['Ayúdame a preparar mañana: qué tengo, qué dejo listo hoy y cuándo hago mis pendientes.', days.mañana]]) {
    const out = await ask(text, wirePlan(timed, { mode: 'proposal', userConfirmationText: '¿Lo agendo así?' }), { events: [], tasks })
    assert.equal(out.calls, 1, text)
    assert.deepEqual(out.proposed_actions.map(({ type, event }) => [type, event?.date]), plan3.map(() => ['add_event', date]), text)
  }
  // En la semana no se sabe qué día es: se piensa otra vez en vez de preguntar por una fecha.
  const whole = plan3.map(([, ], index) => wireAction({ type: 'edit_task', targetTaskId: `t-${index}`, dateISO: [days.mañana, days.jueves, days.sábado][index], sourceText: plan3[index][0] }))
  const week = await ask('Ayúdame a planear mi semana', [wirePlan(timed, { mode: 'proposal' }), wirePlan(whole, { mode: 'proposal', userConfirmationText: '¿Lo agendo así?' })], { events: [], tasks })
  assert.equal(week.calls, 2); assert.equal(week.proposed_actions.length, 3)
})
test('lo que cuenta para el plan no queda como pendientes sueltos', async () => {
  const said = 'ir al gimnasio a las 7 de la mañana, comprar un regalo y estudiar'
  const loose = wirePlan([create('Ir al gimnasio', days.mañana, '07:00', said), ...['Comprar un regalo', 'Estudiar'].map(title => wireAction({ type: 'create_task', title, sourceText: said }))])
  const whole = wirePlan([['Ir al gimnasio', '07:00'], ['Comprar un regalo', '10:00'], ['Estudiar', '16:00']].map(([title, time]) => create(title, days.mañana, time, said, { durationMinutes: 60 })), { mode: 'proposal', userConfirmationText: '¿Lo agendo así?' })
  const options = { events: [], tasks: [], history: chat('Ayúdame a preparar mañana: pregúntame qué tengo que hacer', whatToDo) }
  const out = await ask(said, [loose, whole], options)
  assert.equal(out.calls, 2); assert.deepEqual(out.proposed_actions.map(({ event }) => event.title), ['Ir al gimnasio', 'Comprar un regalo', 'Estudiar'])
  // Al preguntar, Focus a veces dice «y te propongo el mejor horario»: todavía no propuso nada.
  const asking = { ...options, history: chat('Ayúdame a preparar mañana: pregúntame qué tengo que hacer', 'Mañana estás libre. Dime todo lo que tienes que hacer, aunque no sepas la hora, y te propongo el mejor horario para cada cosa.') }
  assert.equal((await ask(said, [loose, whole], asking)).calls, 2)
  // Si insiste, no se pierde nada.
  const kept = await ask(said, loose, options)
  assert.equal(all(kept).length, 3)
})
test('«lunes y miércoles» en el plan de la semana empieza por el que viene primero', async () => {
  // Hoy es martes 22: el miércoles es mañana, no el de la semana siguiente.
  const said = 'voy a la universidad lunes y miércoles a las 10 y quiero ordenar la pieza', next = day => day.replace(/\d\d$/, value => String(+value + 7).padStart(2, '0'))
  const plan = wirePlan([create('Universidad', '2026-12-28', '10:00', said), create('Universidad', next(days.mañana), '10:00', said), create('Ordenar la pieza', days.jueves, '11:00', said, { durationMinutes: 60 })], { mode: 'proposal' })
  const dates = out => out.proposed_actions.filter(({ event }) => event.title === 'Universidad').map(({ event }) => event.date)
  assert.deepEqual(dates(await ask(said, plan, { events: [], tasks: [], history: chat(guided, whatToDo) })), [days.mañana, '2026-12-28'])
  // Si pidió la próxima semana, se respeta.
  assert.deepEqual(dates(await ask(said, plan, { events: [], tasks: [], history: chat('Ayúdame a planear la próxima semana: pregúntame qué tengo que hacer', whatToDo) })), ['2026-12-28', next(days.mañana)])
})
test('pedir el plan diciendo qué va en él lo arma de una vez, sin repetir cada cosa', async () => {
  const said = 'Organízame la semana: tengo que estudiar para historia, comprar un regalo y visitar a mi abuela'
  assert.match(route(said, { tasks: [] }).reminder, /te está contando qué tiene que hacer/)
  // Un relato con sus horas se anota como siempre, no se vuelve a repartir.
  assert.doesNotMatch(route('ayúdame a organizar la semana, mañana tengo que ir al dentista a las 10 y después tengo que ir al banco a las 12', { tasks: [] }).reminder, /te está contando qué tiene que hacer/)
  assert.doesNotMatch(route(guided, { tasks: [] }).reminder, /te está contando qué tiene que hacer/)
  const study = dates => dates.map(date => create('Estudiar para historia', date, '10:00', said, { durationMinutes: 120 }))
  const rest = [create('Comprar un regalo', days.jueves, '15:00', said, { durationMinutes: 60 }), create('Visitar a mi abuela', days.sábado, '16:00', said, { durationMinutes: 120 })]
  const week = [days.mañana, days.jueves, days.viernes, days.sábado, days.domingo]
  const out = await ask(said, [wirePlan([...study(week), ...rest], { mode: 'proposal' }), wirePlan([...study([days.mañana]), ...rest], { mode: 'proposal' })], { events: [], tasks: [] })
  assert.equal(out.calls, 2); assert.equal(out.proposed_actions.length, 3)
  // Si pide todos los días, son todos los días.
  const daily = said.replace('estudiar para historia', 'estudiar para historia todos los días')
  assert.equal((await ask(daily, wirePlan([...study(week), ...rest], { mode: 'proposal' }), { events: [], tasks: [] })).calls, 1)
})
test('con la propuesta en pantalla, «nada más» pregunta si se guarda', () => {
  const review = { id: 'p-1', originalRequest: 'estudiar para la prueba del lunes', actionLabels: ['Crear · Estudiar'] }
  for (const text of ['nada más', 'eso es todo', 'no, nada más por ahora', 'solo eso']) assert.match(route(text, { pendingReview: review }).reminder, /pregúntale si la guardas/, text)
  for (const text of ['nada más el jueves', 'dale', 'agrega ordenar la pieza']) assert.equal(route(text, { pendingReview: review }).reminder, '', text)
})
test('una hora sin AM/PM va como la persona prefiere', () => {
  const memories = ['Prefiere ir al gimnasio por la mañana', 'Estudias periodismo']
  assert.match(route('ir al gimnasio a las 7 mañana', { userMemories: memories }).reminder, /como prefiere: «Prefiere ir al gimnasio por la mañana»\./)
  assert.doesNotMatch(route('comprar pan', { userMemories: memories }).reminder, /como prefiere/)
})
test('decir la hora y dejarlo sin hora se piensa otra vez, y nunca se cuenta', async () => {
  const tasks = plan3.map(([label], index) => ({ id: `t-${index}`, label, done: false, date: null }))
  const text = 'Mañana compra un regalo a las 10:00, lava el auto a las 12:00 y llama al banco a las 15:00. ¿Lo agendo así?'
  const bare = wirePlan(tasks.map(({ id, label }) => wireAction({ type: 'edit_task', targetTaskId: id, dateISO: days.mañana, sourceText: label })), { mode: 'proposal', userConfirmationText: text })
  const timed = wirePlan(tasks.map(({ id, label }, index) => wireAction({ type: 'edit_task', targetTaskId: id, dateISO: days.mañana, time: ['10:00', '12:00', '15:00'][index], sourceText: label })), { mode: 'proposal', userConfirmationText: text })
  const said = 'Ayúdame a preparar mañana: qué tengo, qué dejo listo hoy y cuándo hago mis pendientes.'
  const out = await ask(said, [bare, timed], { events: [], tasks })
  assert.equal(out.calls, 2); assert.ok(out.proposed_actions.every(({ event }) => event?.time))
  const kept = await ask(said, bare, { events: [], tasks })
  assert.equal(kept.proposed_actions.length, 3); assert.doesNotMatch(`${kept.reply} ${kept.follow_up_question || ''}`, /10:00/)
})
test('un dictado de cuatro minutos cabe, también dentro de un plan y con la conversación', () => {
  const part = 'mañana tengo que ir al dentista a las 10 después pasar al banco a dejar unos papeles y a las dos almuerzo con mi mamá y tengo que comprar pan leche y huevos '
  const talk = Array.from({ length: 8 }, (_, index) => ({ role: index % 2 ? 'assistant' : 'user', content: index % 2 ? 'Listo, Reunión de equipo mañana de 15:00 a 16:00.' : 'agrega la reunión de equipo mañana a las 3', at: noon - (20 - index) * 20000 }))
  const planning = [...talk, { role: 'user', content: guided, at: noon - 9000 }, { role: 'assistant', content: whatToDo, at: noon - 8000 }]
  for (const history of [talk, planning]) for (const length of [300, 1600, 4000]) {
    const { body } = sanitizeNovaRequest({ message: part.repeat(40).slice(0, length), history, clientNow: noon, clientTimezone: 'America/Santiago' })
    const [first, second] = selectNovaRoutes(body).map((item, index) => prepareNovaRoute(body, buildDateContext(noon, 'America/Santiago'), index ? { ...item, repairing: true } : item))
    assert.ok(first.history.length >= 8, `${length}: ${first.history.length}`); assert.ok(second.history.length >= 6)
  }
})
test('«también tengo que…» se suma al plan que está en pantalla, con su hora', async () => {
  const pendingReview = { id: 'p-1', originalRequest: 'comprar un regalo', actionLabels: [`Crear: Comprar un regalo · ${days.mañana} · 10:00 AM–11:00 AM`] }
  const history = chat('Ayúdame a preparar mañana: pregúntame qué tengo que hacer', whatToDo, 'comprar un regalo', 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.')
  const said = 'también tengo que lavar el auto y llamar al banco'
  const plan = wirePlan([['Comprar un regalo', '10:00', 60], ['Lavar el auto', '11:15', 60], ['Llamar al banco', '12:30', 30]].map(([title, time, durationMinutes]) => create(title, days.mañana, time, said, { durationMinutes })), { mode: 'proposal' })
  const out = await ask(said, plan, { events: [], tasks: [], history, pendingReview })
  assert.equal(out.calls, 1); assert.equal(out.replacesProposalId, 'p-1')
  assert.deepEqual(out.proposed_actions.map(({ event }) => event.title), ['Comprar un regalo', 'Lavar el auto', 'Llamar al banco'])
  for (const text of [said, 'el gimnasio también', 'ah y se me olvidaba juntarme con un amigo']) assert.match(route(text, { pendingReview, history }).reminder, /le suma algo a la propuesta/, text)
  // Sacar, cambiar o preguntar no es sumar.
  for (const text of ['saca el regalo', 'mejor a las 5', '¿también puedo ir al gimnasio?', 'no, tampoco eso']) assert.doesNotMatch(route(text, { pendingReview, history }).reminder, /le suma algo a la propuesta/, text)
})
test('lo que prepara algo de la agenda queda antes de que empiece', async () => {
  const exam = event('e-prueba', 'Prueba de historia', days.viernes, '10:00 AM')
  const said = 'Ayúdame a preparar «Prueba de historia» del viernes: ármame un plan con mis horas libres.'
  const plan = (...blocks) => wirePlan(blocks.map(([date, time]) => create('Preparar Prueba de historia', date, time, said, { durationMinutes: 120 })), { mode: 'proposal' })
  const out = await ask(said, [plan([days.jueves, '08:00'], [days.viernes, '11:00']), plan([days.jueves, '08:00'], [days.jueves, '16:00'])], { events: [exam], tasks: [] })
  assert.equal(out.calls, 2); assert.ok(out.proposed_actions.every(({ event }) => event.date < days.viernes))
  // Si insiste, lo que ya no sirve se saca.
  const kept = await ask(said, plan([days.jueves, '08:00'], [days.viernes, '11:00']), { events: [exam], tasks: [] })
  assert.deepEqual(kept.proposed_actions.map(({ event }) => event.date), [days.jueves])
})
test('en un dictado con muchas horas, la que no quedó en nada se vuelve a mirar', async () => {
  const said = 'mañana tengo dentista a las 10, almuerzo con mi mamá a las 2 y reunión a las 4:30, y el domingo a las 5 tengo que estudiar para la prueba de cálculo del lunes que es a las 8:30 de la mañana'
  const most = [['Dentista', days.mañana, '10:00'], ['Almuerzo con mi mamá', days.mañana, '14:00'], ['Reunión', days.mañana, '16:30'], ['Estudiar para la prueba de cálculo', days.domingo, '17:00']].map(args => create(...args, said))
  const whole = [...most, create('Prueba de cálculo', days.lunes, '08:30', said)]
  const titles = out => all(out).map(({ event }) => event.title)
  const fixed = await ask(said, [wirePlan(most), wirePlan(whole)], { events: [] })
  assert.equal(fixed.calls, 2); assert.deepEqual(titles(fixed), whole.map(action => action.title))
  assert.equal(fixed.mode, 'chat_with_action')
  // Si a la segunda sigue igual, o trae menos, vale lo que ya había entendido: se guarda y no se pregunta nada.
  for (const second of [wirePlan(most), wirePlan(most.slice(0, 2))]) {
    const kept = await ask(said, [wirePlan(most), second], { events: [] })
    assert.deepEqual(titles(kept), most.map(action => action.title)); assert.equal(kept.mode, 'chat_with_action'); assert.equal(kept.shouldAskUser, false)
  }
  // Otra cosa a esa misma hora en la agenda no la resuelve.
  assert.equal((await ask(said, [wirePlan(most), wirePlan(whole)], { events: [event('e-otra', 'Kinesiología', days.jueves, '8:30 AM')] })).calls, 2)
  // Completo a la primera, o con la hora ya en la agenda: una sola vez.
  assert.equal((await ask(said, wirePlan(whole), { events: [] })).calls, 1)
  assert.equal((await ask(said, wirePlan(most), { events: [event('e-calculo', 'Prueba de cálculo', days.lunes, '8:30 AM')] })).calls, 1)
})
test('«mis tareas» y «mis pendientes» piden el mismo plan', () => {
  for (const text of ['Ayúdame a planear mi semana: reparte mis pendientes entre los días, según lo que ya tengo agendado.', 'Ayúdame a planear mi día: qué hago primero y a qué hora hago mis pendientes.',
    'Ayúdame a preparar mañana: qué tengo, qué dejo listo hoy y cuándo hago mis pendientes.', 'Ordena mis pendientes: dime cuál va primero y propón un día para cada uno.']) {
    const now = text.replace('mis pendientes', 'mis tareas').replace('cada uno', 'cada una')
    assert.equal(route(now).reminder, route(text).reminder, now)
    assert.ok(route(now).reminder, now)
  }
})
