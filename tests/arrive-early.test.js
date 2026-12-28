// «Reunión a las 4, tengo que llegar media hora antes»: quedaba guardada a las 3:30, y la pantalla de bloqueo decía
// que ya había empezado. La actividad va a su hora y la llegada, aparte.
import test from 'node:test'
import assert from 'node:assert/strict'
import { arrivalNote, arrivesEarly } from '../api/_lib/arrival.js'
import { validateNovaPlan } from '../api/_lib/novaContract.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { ask, days, events } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const at = (title, dateISO, time, more = {}) => wireAction({ type: 'create_event', title, dateISO, time, ...more })
const shown = out => out.actions.map(({ type, event, updates, id }) => [type.replace('add_', ''), event?.title || id, event?.date, event?.time || updates?.time, event?.endTime, event?.reminderOffsets?.join('+')].filter(Boolean).join(' '))
const say = async (message, actions, extra = {}) => { const out = await ask(message, wirePlan(actions.map(({ said, ...action }) => ({ ...action, sourceText: said || message }))), extra); assert.equal(out.calls, 1, message); return out }

test('la hora que dijo es la de la actividad, y el término no se corre', async () => {
  const message = 'tengo reunión de ventas a las 4, tengo que llegar media hora antes y termina a las 6'
  assert.deepEqual(shown(await say(message, [at('Reunión de ventas', days.hoy, '15:30', { durationMinutes: 150 })])),
    [`event Reunión de ventas ${days.hoy} 4:00 PM 6:00 PM`, `event Llegar a la reunión de ventas ${days.hoy} 3:30 PM`])
  assert.deepEqual(shown(await say('el viernes tengo examen de historia a las 9 pero debo estar media hora antes', [at('Examen de historia', days.viernes, '08:30', { durationMinutes: 30 })])),
    [`event Examen de historia ${days.viernes} 9:00 AM`, `event Llegar al examen de historia ${days.viernes} 8:30 AM`])
  assert.deepEqual(shown(await say('mañana tengo que ir al dentista a las 10, llegar 15 minutos antes', [at('Ir al dentista', days.mañana, '09:45')])),
    [`event Ir al dentista ${days.mañana} 10:00 AM`, `event Llegar al dentista ${days.mañana} 9:45 AM`])
})
test('si la IA olvidó la llegada, o la dejó como aviso, igual se anota', async () => {
  assert.deepEqual(shown(await say('mañana dentista a las 10, hay que llegar 15 minutos antes', [at('Dentista', days.mañana, '10:00')])),
    [`event Dentista ${days.mañana} 10:00 AM`, `event Llegar al dentista ${days.mañana} 9:45 AM`])
  assert.deepEqual(shown(await say('hoy tengo clase de inglés de 4 a 6 y quiero llegar 10 minutos antes', [at('Clase de inglés', days.hoy, '16:00', { durationMinutes: 120, reminderOffsetMinutes: 10 })])),
    [`event Clase de inglés ${days.hoy} 4:00 PM 6:00 PM`, `event Llegar a la clase de inglés ${days.hoy} 3:50 PM`])
  assert.deepEqual(shown(await say('ensayo hoy a las 7 de la tarde, llegar con 20 minutos de anticipación', [at('Ensayo', days.hoy, '19:00')])),
    [`event Ensayo ${days.hoy} 7:00 PM`, `event Llegar al ensayo ${days.hoy} 6:40 PM`])
})
test('lo que la IA hizo bien queda igual, con el nombre que ella le puso', async () => {
  const message = 'vuelo el jueves a las 7 de la tarde, tengo que estar 2 horas antes en el aeropuerto'
  assert.deepEqual(shown(await say(message, [at('Vuelo', days.jueves, '19:00'), at('Estar en el aeropuerto', days.jueves, '17:00')])),
    [`event Vuelo ${days.jueves} 7:00 PM`, `event Estar en el aeropuerto ${days.jueves} 5:00 PM`])
  assert.deepEqual(shown(await say(message, [at('Vuelo', days.jueves, '19:00')])).at(-1), `event Llegar al aeropuerto ${days.jueves} 5:00 PM`)
})
test('un vuelo de madrugada: hay que estar la noche anterior', async () => {
  assert.deepEqual(shown(await say('el viernes tengo vuelo a la 1 de la mañana, tengo que llegar 3 horas antes', [at('Vuelo', days.viernes, '01:00')])),
    [`event Vuelo ${days.viernes} 1:00 AM`, `event Llegar al vuelo ${days.jueves} 10:00 PM`])
})
test('de algo que ya está en la agenda se anota solo la llegada', async () => {
  const saved = await say('a la clase de teorías tengo que llegar 15 minutos antes', [at('Llegar a la clase de Teorías', days.mañana, '09:45')])
  assert.deepEqual(shown(saved), [`event Llegar a la clase de Teorías ${days.mañana} 9:45 AM`])
  assert.doesNotMatch(`${saved.reply} ${saved.follow_up_question}`, /Si es hoy/)
  // «Salir» a esa hora la haría llegar tarde.
  assert.deepEqual(shown(await say('me dijeron que llegara al partido con 20 minutos de anticipación', [at('Salir para el partido', days.sábado, '14:40')])), [`event Llegar al partido ${days.sábado} 2:40 PM`])
  const again = await say('mañana tengo clase de teorías a las 10, tengo que llegar 15 minutos antes', [at('Clase de Teorías', days.mañana, '10:00')])
  assert.deepEqual(shown(again), [`event Llegar a la clase de Teorías ${days.mañana} 9:45 AM`])
})
test('dicho después, en otro mensaje, la actividad no se mueve y la llegada se anota', async () => {
  const history = [{ role: 'user', content: 'el jueves tengo ensayo a las 7 de la tarde' }, { role: 'assistant', content: 'Guardé «Ensayo»: el jueves 24, a las 19:00.' }]
  const extra = { history, events: [{ id: 'e-ensayo', title: 'Ensayo', date: days.jueves, time: '7:00 PM' }], discussedEventIds: ['e-ensayo'] }
  const llegar = [`event Llegar al ensayo ${days.jueves} 6:45 PM`]
  for (const message of ['tengo que llegar 15 minutos antes', 'ah y hay que estar 15 minutos antes', 'pero quiero llegar 15 minutos antes al ensayo']) {
    const out = await say(message, [at('Llegar al ensayo', days.jueves, '18:45')], extra)
    assert.deepEqual([out.mode, ...shown(out)], ['chat_with_action', ...llegar], message)
    // La IA a veces cambiaba la hora del ensayo.
    assert.deepEqual(shown(await say(message, [wireAction({ type: 'edit_event', targetEventId: 'e-ensayo', time: '18:45' })], extra)), llegar, message)
  }
  assert.deepEqual(shown(await say('salgo 20 minutos antes', [at('Llegar al ensayo', days.jueves, '18:40')], extra)), [`event Salir al ensayo ${days.jueves} 6:40 PM`])
  // Que empiece antes sí la mueve.
  assert.deepEqual(shown(await say('el ensayo empieza 15 minutos antes', [wireAction({ type: 'edit_event', targetEventId: 'e-ensayo', time: '18:45' })], extra)), ['edit_event e-ensayo 6:45 PM'])
})
test('lo que no tiene que ver con la llegada no se toca', async () => {
  const message = 'recuérdame llamar a Leo mañana a las 9 y al partido tengo que llegar media hora antes', call = wireAction({ type: 'create_reminder', title: 'Llamar a Leo', dateISO: days.mañana, time: '09:00' })
  call.said = 'recuérdame llamar a Leo mañana a las 9'
  assert.deepEqual(shown(await say(message, [call, { ...at('Llegar al partido', days.sábado, '14:30'), said: 'al partido tengo que llegar media hora antes' }])), [`event Llamar a Leo ${days.mañana} 9:00 AM`, `event Llegar al partido ${days.sábado} 2:30 PM`])
  assert.deepEqual(shown(await say(message, [call])), [`event Llamar a Leo ${days.mañana} 9:00 AM`])
  assert.deepEqual(shown(await say('mañana almuerzo con Leo a la 1, y llegar al partido media hora antes', [at('Almuerzo con Leo', days.mañana, '13:00')])), [`event Almuerzo con Leo ${days.mañana} 1:00 PM`])
})
test('pedir un aviso sigue siendo un aviso, y otra cosa antes sigue siendo otra cosa', async () => {
  assert.deepEqual(shown(await say('mañana dentista a las 10, avísame media hora antes', [at('Dentista', days.mañana, '10:00', { reminderOffsetMinutes: 30 })])), [`event Dentista ${days.mañana} 10:00 AM 30`])
  assert.deepEqual(shown(await say('mañana dentista a las 10, tengo que salir media hora antes para comprar pan', [at('Dentista', days.mañana, '10:00'), at('Comprar pan', days.mañana, '09:30')])).slice(0, 2),
    [`event Dentista ${days.mañana} 10:00 AM`, `event Comprar pan ${days.mañana} 9:30 AM`])
})
test('una hora de llegada que ya pasó no se anota, ni se corre a otro día', () => {
  const message = 'hoy tengo reunión de ventas a las 4, tengo que llegar media hora antes', today = '2026-09-10'
  const out = validateNovaPlan({ userMessage: message, tasks: [], events: [], history: [], dateContext: buildDateContext(Date.parse('2026-09-10T18:45:00Z'), 'America/Santiago'),
    payload: wirePlan([at('Reunión de ventas', today, '16:00', { sourceText: message })]) })
  assert.deepEqual(shown(out), [`event Reunión de ventas ${today} 4:00 PM`])
})
test('adónde tiene que llegar, si lo dijo, y con un nombre que suene bien', async () => {
  const last = async (message, title, time) => shown(await say(message, [at(title, days.mañana, time)])).at(-1).replace(` ${days.mañana}`, '')
  assert.equal(await last('mañana tengo curso a las 9, tengo que llegar a Valdivia una hora antes', 'Curso', '09:00'), 'event Llegar a Valdivia 8:00 AM')
  assert.equal(await last('mañana examen de sangre a las 8, llegar en ayunas 15 minutos antes', 'Examen de sangre', '08:00'), 'event Llegar al examen de sangre 7:45 AM')
  assert.equal(await last('mañana a las 8 y media tengo hora al médico, llegar 20 minutos antes', 'Hora al médico', '08:30'), 'event Llegar al médico 8:10 AM')
  assert.equal(await last('mañana me junto con Diego a las 11 y quiero llegar 10 minutos antes', 'Juntarse con Diego', '11:00'), 'event Llegar a juntarse con Diego 10:50 AM')
  assert.equal(await last('mañana tengo reunión a las 11 y quiero estar lista 10 minutos antes', 'Reunión', '11:00'), 'event Estar lista 10:50 AM')
  // Ya dijo a qué hora tiene que estar: no se le resta nada más.
  assert.equal(await last('mañana tengo que estar en el hospital a las 8, una hora antes de la operación', 'Estar en el hospital', '08:00'), 'event Estar en el hospital 8:00 AM')
})
test('el lugar va con la llegada, para saber a qué hora salir; a la salida, no', async () => {
  const places = async message => (await say(message, [at('Control', days.mañana, '16:00', { place: 'Clínica del Parque' })])).actions.map(({ event }) => [event.title, event.time, event.location].filter(Boolean).join(' '))
  assert.deepEqual(await places('mañana tengo control a las 4 en la Clínica del Parque, tengo que llegar media hora antes'),
    ['Control 4:00 PM Clínica del Parque', 'Llegar al control 3:30 PM Clínica del Parque'])
  // A esa hora se sale: con el lugar, la app avisaría que hay que salir antes todavía.
  assert.deepEqual(await places('mañana tengo control a las 4 en la Clínica del Parque, tengo que salir media hora antes'),
    ['Control 4:00 PM Clínica del Parque', 'Salir al control 3:30 PM'])
})
test('si se repite, la llegada también', async () => {
  const out = await say('todos los lunes tengo clase de piano a las 5 de la tarde y tengo que llegar 10 minutos antes', [at('Clase de piano', days.lunes, '17:00')], { repeats: true })
  assert.deepEqual(out.actions.map(({ type, event, recurrence }) => [type, event.title, event.time, recurrence?.pattern]),
    [['add_recurring_event', 'Clase de piano', '5:00 PM', 'weekly'], ['add_recurring_event', 'Llegar a la clase de piano', '4:50 PM', 'weekly']])
})
test('reconoce cuándo lo dijo', () => {
  for (const [said, verb, minutes] of [['tengo que llegar media hora antes', 'Llegar', 30], ['hay que estar ahí 15 minutos antes', 'Llegar', 15], ['nos piden llegar una hora antes', 'Llegar', 60], ['media hora antes tengo que estar allá', 'Llegar', 30],
    ['me pidieron que llegara con 20 minutos de anticipación', 'Llegar', 20], ['el examen es a las 9 pero nos citaron media hora antes', 'Llegar', 30], ['llegaré un cuarto de hora antes', 'Llegar', 15], ['Ceremonia 19:00 hrs. Se ruega llegar 30 minutos antes.', 'Llegar', 30], ['partido a las 8, salgo una hora antes', 'Salir', 60], ['dentista a las 4, me tengo que ir 20 minutos antes', 'Salir', 20], ['quiero llegar una hora y media antes', 'Llegar', 90]]) {
    assert.deepEqual([arrivesEarly(said)?.verb, arrivesEarly(said)?.minutes], [verb, minutes], said); assert.match(arrivalNote(said), /DOS create_event/)
  }
  for (const said of ['avísame media hora antes', 'avísame para llegar 10 minutos antes', 'trabajo de 9 a 6 pero tengo que salir media hora antes', 'tengo que llegar media hora antes de las 9', 'quiero estar estudiando dos horas antes',
    // La hora que dijo ya es la de llegar.
    'tengo que estar en el hospital a las 8, una hora antes de la operación', 'llego a la casa a las 6 y media hora antes avísame', 'voy a estar ocupado una hora antes de la reunión', 'mueve la reunión media hora antes que tengo que llegar a la casa',
    'la reunión empieza media hora antes', '¿tengo que llegar media hora antes?', 'tengo que llegar a la casa a las 6', 'recuérdame media hora antes tomar agua']) assert.equal(arrivalNote(said), '', said)
})
test('«a las 16 a 18» también dice cuándo termina; «a dos cuadras», no', async () => {
  assert.deepEqual(shown(await say('hoy reunión de ventas a las 16 a 18', [at('Reunión de ventas', days.hoy, '16:00', { durationMinutes: 120 })])), [`event Reunión de ventas ${days.hoy} 4:00 PM 6:00 PM`])
  assert.deepEqual(shown(await say('hoy reunión de ventas a las cuatro a seis', [at('Reunión de ventas', days.hoy, '16:00', { durationMinutes: 120 })])), [`event Reunión de ventas ${days.hoy} 4:00 PM 6:00 PM`])
  assert.deepEqual(shown(await say('hoy me junto con Diego a las 4 a dos cuadras del metro', [at('Juntarse con Diego', days.hoy, '16:00', { durationMinutes: 60 })])), [`event Juntarse con Diego ${days.hoy} 4:00 PM`])
  assert.ok(events.length)
})
