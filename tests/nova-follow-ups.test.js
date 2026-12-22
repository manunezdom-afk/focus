// Lo que se dice después del primer mensaje: «y también una hora antes», «de la
// tarde», «cámbiale el nombre», «mejor a las 10». Visto en 25 conversaciones con
// la IA real (22-12): entendía bien y el servidor cambiaba otra cosa o preguntaba.
import test from 'node:test'
import assert from 'node:assert/strict'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { ask, days } from './helpers/novaPerfect.js'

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
test('sin ningún día conversado, una hora que ya pasó se pregunta', async () => {
  const out = await ask('salgo a las 8 de la mañana', wirePlan([create('Salir', days.hoy, '08:00', 'salgo a las 8 de la mañana')]))
  assert.match(out.reply, /ya pasaron hoy/)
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
