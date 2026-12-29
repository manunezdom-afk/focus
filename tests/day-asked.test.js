// «¿Qué tengo el 13?», «¿qué tengo la próxima semana?», «¿qué tareas tengo?»: lo que hay se cuenta en el servidor, con toda la
// agenda. Con una agenda llena la IA contestaba «no tienes nada» de un día con cuatro actividades, o le ponía a un miércoles
// las cosas de otro. Los nombres y las agendas son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { asksDay, dayNote, daysNamed, onDay, spanAsked } from '../api/_lib/dayAsked.js'
import { asksToldHour, forgottenOne, missedNote } from '../api/_lib/novaRouter.js'
import { freeSlots, roomAsked } from '../api/_lib/novaAdvice.js'
import { prepareNovaRoute } from '../api/_lib/novaRuntime.js'
import { selectNovaRoutes } from '../api/_lib/novaRouter.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { addCivilDays, buildDateContext } from '../api/_lib/dateContext.js'

const HOY = '2026-12-28', NOW = Date.parse('2026-12-28T17:05:00-03:00'), ZONE = 'America/Santiago' // lunes
const context = { todayISO: HOY, tomorrow: '2026-12-29', currentTime24: '17:05' }
const e = (id, title, date, time, rest = {}) => ({ id, title, date, time, ...rest }), t = (id, label, date, rest = {}) => ({ id, label, done: false, ...(date ? { date } : {}), ...rest })

test('qué fechas nombra', () => {
  const table = [['qué tengo el 13?', '2027-01-13'], ['¿y el jueves?', '2026-12-31'], ['mañana en la mañana', '2026-12-29'], ['pasado mañana', '2026-12-30'], ['el 6 de enero', '2027-01-06'], ['el primero de enero', '2027-01-01'], ['el 15/1', '2027-01-15'], ['el sábado 16', '2027-01-16'], ['hoy lunes', HOY], ['el lunes', '2027-01-04'], ['este lunes', HOY],
    ['el próximo martes', '2027-01-05'], ['el miércoles de la próxima semana', '2027-01-06'], ['el fin de semana', '2027-01-02,2027-01-03'], ['el 31', '2026-12-31'], ['qué tengo el jueves 31.', '2026-12-31'], ['dime lo del 13.', '2027-01-13'], ['el 2027-02-10', '2027-02-10'],
    // Una hora, una cantidad, lo de siempre o lo que cada uno entiende distinto no es una fecha.
    ['a las 6', ''], ['el 6 pm', ''], ['los jueves', ''], ['todos los martes', ''], ['los 3 días', ''], ['el próximo fin de semana', ''], ['la próxima semana', ''], ['en la mañana', '']]
  for (const [text, want] of table) assert.equal(daysNamed(text, [], HOY).join(), want, text)
  assert.equal(daysNamed('el martes', [{ role: 'user', content: 'agéndalo para la otra semana' }, { role: 'assistant', content: '¿Qué día?' }], HOY).join(), '2027-01-05')
})

test('cuándo pregunta por eso, y de cuánto tiempo habla', () => {
  const kind = (text, history) => { const span = spanAsked(text, history, HOY); return span && `${span.kind} ${span.dates[0] || ''}${span.dates.length > 1 ? `…${span.dates.at(-1)}` : ''}`.trim() }
  for (const [text, want] of [['¿qué tengo el jueves?', 'days 2026-12-31'], ['cómo viene mi viernes?', 'days 2027-01-01'], ['estoy libre el 12 en la tarde?', 'days 2027-01-12'], ['¿tengo dentista mañana?', 'days 2026-12-29'], ['muéstrame la agenda del viernes', 'days 2027-01-01'],
    ['qué tengo esta semana?', 'week 2026-12-28…2027-01-03'], ['cómo viene la otra semana?', 'week 2027-01-04…2027-01-10'], ['cuántas reuniones tengo la próxima semana?', 'week 2027-01-04…2027-01-10'], ['qué tengo en enero?', 'month 2027-01-01…2027-01-31'], ['qué tengo este mes?', 'month 2026-12-28…2026-12-31'], ['qué tengo el próximo mes?', 'month 2027-01-01…2027-01-31'],
    ['qué tareas tengo pendientes?', 'tasks'], ['cuáles son mis tareas?', 'tasks'], ['qué tareas tengo el jueves?', 'days 2026-12-31']]) assert.equal(kind(text), want, text)
  for (const text of ['recuérdame que tengo dentista el jueves a las 5', 'agéndame masaje el miércoles a las 6', 'el jueves tengo dentista', 'tengo que pagar la luz mañana', 'mueve lo del jueves al viernes', 'cuándo es lo del dentista?', 'qué me recomiendas hacer el sábado?', 'acuérdate que el viernes tengo algo a las 6 pm', 'anota mis tareas de mañana: lavar y planchar', 'hola']) assert.equal(kind(text), null, text)
  // «Y el jueves», sin preguntar, puede contestar «¿qué días?»; después de «¿qué tengo mañana?», pregunta.
  assert.equal(asksDay('y el jueves'), false); assert.equal(asksDay('y el jueves', [{ role: 'user', content: '¿qué tengo mañana?' }, { role: 'assistant', content: 'Nada.' }]), true)
})

test('lo que hay ese día sale completo y exacto', () => {
  const events = [e('a', 'Reunión de equipo', '2027-01-13', '9:00 AM', { endTime: '9:30 AM' }), e('b', 'Dentista', '2027-01-13', '12:30 PM'), e('c', 'Cena con Marta', '2027-01-06', '8:00 PM'), e('d', 'Taller', '2027-01-13', '7:00 AM', { done: true })]
  const tasks = [t('x', 'Leer el contrato', '2026-12-30'), t('y', 'Imprimir los pasajes', '2027-01-13', { time: '18:00' }), t('z', 'Ordenar el clóset')]
  const note = dayNote('qué tengo el 13?', { events, tasks }, context)
  assert.match(note, /miércoles 2027-01-13: 09:00–09:30 «Reunión de equipo»; 12:30 «Dentista»; tareas: «Imprimir los pasajes» a las 18:00\./)
  assert.doesNotMatch(note, /Cena|Taller|contrato|clóset/)
  assert.match(dayNote('qué tengo el 14?', { events, tasks }, context), /jueves 2027-01-14: ninguna actividad; ninguna tarea/)
  // Lo de todo el día viene de su calendario.
  assert.match(dayNote('qué tengo el 14?', { events, tasks, connected: { items: [{ source: 'calendar', title: 'Feria del libro', date: '2027-01-14' }] } }, context), /jueves 2027-01-14: «Feria del libro» \(todo el día\)/)
  assert.equal(dayNote('agéndame masaje el 14 a las 6', { events, tasks }, context), '')
})

test('hoy distingue lo que ya pasó, y suma lo atrasado', () => {
  const events = [e('a', 'Reunión de equipo', HOY, '9:00 AM', { endTime: '9:30 AM' }), e('b', 'Llamar a Diego', HOY, '5:00 PM'), e('c', 'Cena', HOY, '9:00 PM')]
  assert.match(dayNote('qué tengo hoy?', { events, tasks: [t('x', 'Pagar la luz', '2026-12-26'), t('y', 'Lavar el auto', HOY)] }, context), /hoy lunes 2026-12-28: 17:00 «Llamar a Diego»; 21:00 «Cena» \(ya pasó: 09:00–09:30 «Reunión de equipo»\); tareas: «Pagar la luz» \(atrasada\), ?«Lavar el auto»|hoy lunes 2026-12-28: 17:00 «Llamar a Diego»; 21:00 «Cena» \(ya pasó: 09:00–09:30 «Reunión de equipo»\); tareas: «Pagar la luz» \(atrasada\); «Lavar el auto»/)
  assert.match(dayNote('qué me queda hoy?', { events: events.slice(0, 1), tasks: [] }, context), /ya no queda ninguna actividad \(ya pasó: 09:00–09:30 «Reunión de equipo»\); ninguna tarea/)
})

test('de lo que se repite, la app manda catorce fechas: más adelante también cae', () => {
  const daily = Array.from({ length: 14 }, (_, index) => e(`d${index}`, 'Tomar la vitamina', addCivilDays(HOY, index), '8:00 AM', { repeats: 'todos los días' })), class1 = Array.from({ length: 14 }, (_, index) => e(`c${index}`, 'Clase de guitarra', addCivilDays('2026-12-29', index * 7), '7:00 PM', { repeats: 'todos los martes', until: '2027-06-30' }))
  const titles = date => onDay(date, [...daily, ...class1], [], HOY).events.map(event => event.title).join()
  assert.equal(titles('2027-01-05'), 'Tomar la vitamina,Clase de guitarra'); assert.equal(titles('2027-01-20'), 'Tomar la vitamina'); assert.equal(titles('2027-04-06'), 'Tomar la vitamina,Clase de guitarra')
  // Con un último día, no sigue; «semana por medio» no se adivina.
  assert.equal(onDay('2027-01-20', daily.map(event => ({ ...event, until: '2027-01-15' })), [], HOY).events.length, 0)
  assert.equal(onDay('2027-06-01', class1.map(event => ({ ...event, repeats: 'los martes, semana por medio' })), [], HOY).events.length, 0)
})

test('una semana día por día, un mes con lo de siempre dicho una vez, y cuántas', () => {
  const events = [...[4, 5, 6, 7, 8, 11, 12].map(day => e(`r${day}`, 'Reunión de equipo', `2027-01-${String(day).padStart(2, '0')}`, '9:00 AM')), e('ana', 'Reunión con Ana', '2027-01-07', '5:00 PM'), e('banda', 'Ensayo de la banda', '2027-01-16', '5:00 PM')], tasks = [t('x', 'Lavar el auto', '2027-01-02'), t('y', 'Preparar la charla', '2027-01-05')]
  const week = dayNote('cuántas reuniones tengo la próxima semana?', { events, tasks }, context)
  assert.match(week, /martes 2027-01-05: 09:00 «Reunión de equipo»; tareas: «Preparar la charla»/); assert.match(week, /Son 6 actividades y 1 tareas\. Con «reuniones»: 6 \(/); assert.doesNotMatch(week, /Lavar el auto|Ensayo/)
  const month = dayNote('qué tengo en enero?', { events, tasks }, context)
  assert.match(month, /se repiten: 09:00 «Reunión de equipo» de lunes a viernes \(7 veces\)/); assert.match(month, /sábado 2027-01-16: 17:00 «Ensayo de la banda»/); assert.match(month, /sábado 2027-01-02: tarea «Lavar el auto»/)
  // Lo que la app no alcanza a mandar no se da por vacío.
  assert.match(dayNote('qué tengo el 20 de junio?', { events, tasks }, context), /aquí no llega tu agenda/)
  const full = Array.from({ length: 80 }, (_, index) => e(`f${index}`, `Turno ${index}`, addCivilDays(HOY, Math.floor(index / 4)), '9:00 AM'))
  assert.match(dayNote('qué tengo el 25 de enero?', { events: full, tasks: [] }, context), /aquí no llega/)
})

test('las tareas salen todas, cada una en su día', () => {
  const note = dayNote('qué tareas tengo pendientes?', { events: [], tasks: [t('a', 'Pagar la luz', '2026-12-29'), t('b', 'Devolver el libro', '2026-12-26'), t('c', 'Ordenar el clóset'), t('d', 'Preparar la charla', '2027-01-05'), t('e', 'Comprar pan', HOY, { done: true })] }, context)
  assert.match(note, /Tiene 4, y son todas estas: atrasada desde el sábado 2026-12-26: «Devolver el libro»; mañana martes 2026-12-29: «Pagar la luz»; martes 2027-01-05: «Preparar la charla»; sin fecha: «Ordenar el clóset»\./)
  assert.match(dayNote('qué tareas tengo?', { events: [], tasks: [] }, context), /no tiene ninguna pendiente/)
})

test('con mucho anotado, la IA recibe lo de esas fechas y lo que nombra', () => {
  const events = Array.from({ length: 40 }, (_, index) => ({ id: `${String(index + 1).padStart(8, '0')}-3F2A-4B7C-9D1E-A0B1C2D3E4F5`, title: index % 4 ? `Turno ${index}` : 'Clase de guitarra', date: addCivilDays(HOY, Math.floor(index / 2)), time: `${index % 2 + 1}:00 PM` }))
  const read = message => { const { body } = sanitizeNovaRequest({ message, clientNow: NOW, clientTimezone: ZONE, events, tasks: [], history: [], repeats: true }), route = prepareNovaRoute(body, buildDateContext(NOW, ZONE), selectNovaRoutes(body)[0]); return { route, events: JSON.parse(route.systemPrompt.slice(route.systemPrompt.lastIndexOf('{"timezone"'))).events } }
  const day = read('qué tengo el 13?'); assert.deepEqual([...new Set(day.events.map(event => event.date))], ['2027-01-13']); assert.match(day.route.reminder, /miércoles 2027-01-13: 13:00/)
  assert.ok(read('qué tengo el 13? y mueve la clase de guitarra del miércoles a las 6').events.some(event => event.title === 'Clase de guitarra' && event.date === '2026-12-30'))
  // Pedir un cambio sigue llevando la agenda.
  assert.ok(read('mueve el turno 7 a las 6').events.length > 20)
})

test('«un rato libre de dos horas» deja fuera los más cortos', () => {
  for (const [text, want] of [['cuándo tengo un rato libre de dos horas?', 120], ['tengo una hora y media libre el jueves?', 90], ['hay un hueco de 45 minutos mañana?', 45], ['estoy libre en dos horas?', 30], ['reunión de dos horas mañana', 30], ['necesito un par de horas libres', 120]]) assert.equal(roomAsked(text), want, text)
  const events = [e('a', 'Reunión', '2026-12-29', '9:00 AM', { endTime: '10:00 AM' }), e('b', 'Almuerzo', '2026-12-29', '1:00 PM', { endTime: '2:00 PM' }), e('c', 'Taller', '2026-12-29', '3:30 PM', { endTime: '9:00 PM' })]
  assert.equal(freeSlots(events, context, 'cuándo tengo un rato libre de dos horas?')['mañana martes 2026-12-29'], '10:00-13:00 (3h libres)')
  assert.match(freeSlots(events, context, 'cuándo tengo libre?')['mañana martes 2026-12-29'], /08:00-09:00, 10:00-13:00, 14:00-15:30, 21:00-22:00/)
})

test('si hizo una parte y se saltó la otra, se lee otra vez diciéndole qué faltó', () => {
  const events = [e('repuesto', 'Buscar el repuesto', HOY, '5:30 PM'), e('cena', 'Cena con Marta', HOY, '8:00 PM')], body = { message: 'corre todo lo de hoy una hora y lo de las 8 déjalo para mañana', events, tasks: [], history: [] }
  const late = { type: 'save_memory', memory: { key: 'dia_atrasado', value: '+60' } }, move = { type: 'edit_event', id: 'cena', updates: { date: '2026-12-29' } }
  assert.equal(forgottenOne(body, { actions: [late] }, context)?.id, 'cena'); assert.equal(forgottenOne(body, { actions: [late, move] }, context), null)
  assert.match(missedNote(body, { actions: [late] }, context), /«Cena con Marta».*faltó/); assert.equal(missedNote(body, { actions: [late, move] }, context), '')
  assert.equal(forgottenOne({ ...body, message: 'lo de las 8 es con Marta' }, { actions: [] }, context), null)
  const text = 'La revisión técnica el martes en la mañana, el pago del arriendo el jueves y el almuerzo con mi hermana el sábado al mediodía'
  assert.ok(asksToldHour(text, '¿A qué hora quieres la revisión técnica del martes y el almuerzo con tu hermana del sábado?')); assert.ok(!asksToldHour(text, '¿A qué hora quieres la revisión técnica del martes?')); assert.ok(!asksToldHour('gimnasio mañana a las 7 y también fútbol', '¿A qué hora es el fútbol?'))
})
