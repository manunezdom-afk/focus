// Fechas que van de un día a otro: «hotel del 9 al 16, todo el día», «curso del 4 al 8 a las 9», «cancela el yoga del 4 al 8». Y los días de
// la semana que se nombran para quitar algo, para decir cuál es o para otra cosa del mismo mensaje. Los nombres y las agendas son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { rangeSaid } from '../api/_lib/dateRange.js'
import { saysWhole } from '../api/_lib/wholeDay.js'
import { dayNote } from '../api/_lib/dayAsked.js'
import { exceptions } from '../api/_lib/repeats.js'

const HOY = '2026-12-29', clientNow = Date.parse('2026-12-29T10:30:00-03:00') // martes
const context = { todayISO: HOY, tomorrow: '2026-12-30', currentTime24: '10:30', tz: 'America/Santiago' }
const plus = n => new Date(Date.UTC(2026, 11, 29 + n)).toISOString().slice(0, 10), weekday = date => new Date(`${date}T12:00:00Z`).getUTCDay()
const jan = n => `2027-01-${String(n).padStart(2, '0')}`, days = (from, to) => Array.from({ length: to - from + 1 }, (_, index) => jan(from + index))
/** Las próximas catorce fechas de algo que se repite, como las manda la app. */
const series = (id, title, time, repeats, on) => { const list = []; for (let n = 0; list.length < 14; n++) if (on.includes(weekday(plus(n)))) list.push({ id: `${id}${plus(n)}`, title, time, date: plus(n), section: 'focus', repeats }); return list }
const yoga = series('y', 'Yoga', '7:00 PM', 'todos los días', [0, 1, 2, 3, 4, 5, 6]), classes = series('k', 'Clases', '9:00 AM', 'de lunes a viernes', [1, 2, 3, 4, 5])
const course = days(4, 8).map(date => ({ id: `c${date}`, title: 'Curso', time: '9:00 AM', date, section: 'focus' }))
const act = (type, title, dateISO, time, sourceText, rest = {}) => wireAction({ type, title, dateISO, time, durationMinutes: 0, category: 'otro', sourceText, ...rest })
const drop = (event, sourceText) => wireAction({ type: 'delete_event', targetEventId: event.id, sourceText, title: '' }), edit = (event, sourceText, rest = {}) => wireAction({ type: 'edit_event', targetEventId: event.id, sourceText, title: '', ...rest })
const said = lines => lines.map(([role, content], index) => ({ role, content, at: clientNow - (lines.length - index) * 40000 }))
const talk = (message, actions, { events = [], tasks = [], history = [], text = 'Listo.', ...extra } = {}) => ask(message, wirePlan(actions, { userConfirmationText: text, ...(actions.length ? {} : { mode: 'chat_only' }) }),
  { clientNow, events, tasks, history: said(history), repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 122, ...extra })
const all = out => [...out.actions, ...out.proposed_actions], told = out => [out.actions.length || out.proposed_actions.length ? null : out.reply, out.follow_up_question].filter(Boolean).join(' ')
/** Lo que quedó, en corto: «Yoga daily 2027-01-04→2027-01-08», «Dentista 2027-01-06 17:00». */
const made = out => all(out).map(item => item.type === 'add_recurring_event' ? `${item.event.title} ${item.recurrence.pattern}${item.recurrence.weekdays ? ` ${item.recurrence.weekdays}` : ''} ${item.recurrence.startDate}→${item.recurrence.until || (item.recurrence.count ? `${item.recurrence.count} veces` : 'siempre')}`
  : item.type === 'add_event' ? `${item.event.title} ${item.event.date}` : item.type === 'add_task' ? `tarea ${item.task.label} ${item.task.date}` : item.type)
const touched = (out, list) => all(out).map(item => `${item.type.replace('_event', '')} ${list.find(event => event.id === item.id)?.date}${item.scope ? ` ${item.scope}${item.weekdays ? ` ${item.weekdays}` : ''}${item.recurrence ? ` queda ${item.recurrence.weekdays || item.recurrence.pattern}` : ''}` : ''}${item.updates?.time ? ` ${item.updates.time}` : ''}`)

test('lee las fechas de un tramo, y no confunde horas ni días sueltos', () => {
  for (const [text, from, to] of [['el hotel del 9 al 16', jan(9), jan(16)], ['del 28 de enero al 3 de febrero', '2027-01-28', '2027-02-03'], ['desde el sábado 9 hasta el sábado 16', jan(9), jan(16)], ['del lunes al miércoles', jan(4), jan(6)], ['de hoy al 5 de enero', HOY, jan(5)], ['entre el 9 y el 16', jan(9), jan(16)]])
    assert.deepEqual([rangeSaid(text, HOY)?.from, rangeSaid(text, HOY)?.to], [from, to], text)
  for (const text of ['de 9 a 16', 'el 9 a las 4', 'mueve la reunión del jueves al viernes', 'yoga lunes y miércoles', 'en la noche del miércoles al jueves']) assert.equal(rangeSaid(text, HOY), null, text)
  assert.equal(rangeSaid('de lunes a viernes', HOY)?.habit, true)
})

test('«hotel del 9 al 16, todo el día» queda desde su primer día y hasta cuándo, sin preguntar la hora', async () => {
  const history = [['user', 'quiero organizar un viaje a La Serena del sábado 9 al sábado 16 de enero'], ['assistant', 'Listo. Te dejé 2 eventos.'], ['user', 'también agrégame el hotel del 9 al 16 porfa'], ['assistant', '¿A qué hora más o menos?']]
  for (const [message, actions] of [['el hotel déjalo para todo el día del 9 al 16 nomás', [act('create_event', 'Hotel en La Serena', jan(9), '00:00', 'el hotel déjalo para todo el día del 9 al 16', { durationMinutes: 10080 })]],
    ['todo el día nomás, sin hora específica', [act('create_event', 'Hotel en La Serena', jan(9), null, 'todo el día nomás, sin hora específica')]],
    // Una tarea por cada día es la misma.
    ['todo el día nomás, del sábado 9 al sábado 16, sin hora específica', days(9, 16).map(date => act('create_task', 'Hotel en La Serena', date, null, 'todo el día nomás, del sábado 9 al sábado 16'))]]) {
    const out = await talk(message, actions, { history })
    assert.deepEqual(made(out), [`tarea Hotel en La Serena, hasta el sábado 16 ${jan(9)}`], message); assert.doesNotMatch(told(out), /¿A qué hora/, message)
  }
  // Ya estaba, y ahora es hasta el 17: cambia esa.
  const again = await talk('el hotel es del 9 al 17', [act('create_event', 'Hotel en La Serena', jan(9), null, 'el hotel es del 9 al 17')], { tasks: [{ id: 'h', label: 'Hotel en La Serena, hasta el sábado 16', date: jan(9), done: false, priority: 'Media' }] })
  assert.deepEqual(all(again).map(item => [item.type, item.id, item.updates?.label]), [['edit_task', 'h', 'Hotel en La Serena, hasta el domingo 17']])
  assert.equal(saysWhole('me duele la cabeza todo el día', [], HOY), false)
})

test('«una excursión todo el día, avísame un día antes»: la excursión y su aviso de la noche anterior', async () => {
  const out = await talk('el 12 tengo una excursión todo el día, avísame un día antes', [act('create_event', 'Excursión', jan(12), null, 'el 12 tengo una excursión todo el día, avísame un día antes', { reminderOffsetMinutes: 1440 })])
  assert.deepEqual(made(out), [`tarea Excursión, todo el día ${jan(12)}`, `Excursión mañana ${jan(11)}`]); assert.equal(all(out)[1].event.time, '8:00 PM')
  // Con su hora, o con algo que tiene horario, sigue siendo una actividad.
  assert.deepEqual(made(await talk('mañana trabajo todo el día de 9 a 18', [act('create_event', 'Trabajo', plus(1), '09:00', 'mañana trabajo todo el día de 9 a 18', { durationMinutes: 540 })])), [`Trabajo ${plus(1)}`])
  assert.match(told(await talk('el 12 tengo dentista', [act('create_event', 'Dentista', jan(12), null, 'el 12 tengo dentista')])), /¿/)
})

test('«Excursión, todo el día» y «Hotel, hasta el sábado 16» se nombran sin eso, y se cambian por su nombre', async () => {
  const tasks = [{ id: 'exc', label: 'Excursión, todo el día', date: HOY, done: false, priority: 'Media' }, { id: 'hot', label: 'Hotel en La Serena, hasta el sábado 16', date: jan(9), done: false, priority: 'Media' }]
  const task = (type, id, sourceText, rest = {}) => wireAction({ type, targetTaskId: id, sourceText, title: '', ...rest })
  const did = async (message, actions, extra = {}) => all(await talk(message, actions, { tasks, ...extra })).map(item => [item.type, item.id, item.updates ? Object.values(item.updates).join(' ') : item.event?.title || item.task?.label].filter(Boolean).join(' '))
  assert.deepEqual(await did('ya fui a la excursión', [task('complete_task', 'exc', 'ya fui a la excursión', { done: true })]), ['complete_task exc'])
  assert.deepEqual(await did('hoy trabajé todo el día, estoy muerto', []), [])
  // Solo dice hasta cuándo; y si se mueve más allá, dura lo mismo.
  for (const [message, dateISO, result] of [['el hotel es hasta el viernes 15', null, `hasta el viernes 15 ${jan(9)}`], ['el hotel lo alargamos hasta el lunes 18', null, `hasta el lunes 18 ${jan(9)}`], ['pasa el hotel para el 20', jan(20), `hasta el miércoles 27 ${jan(20)}`]])
    assert.deepEqual(await did(message, [task('edit_task', 'hot', message, { dateISO })]), [`edit_task hot Hotel en La Serena, ${result}`], message)
  assert.deepEqual(await did('el hotel parte el 10', [task('edit_task', 'hot', 'el hotel parte el 10', { dateISO: jan(10) })]), [`edit_task hot ${jan(10)}`])
  // Ahora tiene su hora: es la misma. La app las une por el nombre, y desde la 123 lo ve sola.
  const hours = [act('create_event', 'Excursión', HOY, '14:00', 'la excursión es de 14 a 18', { durationMinutes: 240 })]
  assert.deepEqual(await did('la excursión es de 14 a 18', hours), ['edit_task exc Excursión', 'add_event Excursión'])
  assert.deepEqual(await did('la excursión es de 14 a 18', hours, { iosBuild: 123 }), ['add_event Excursión'])
  // «Sin hora» no es todo el día.
  assert.deepEqual(await did('el sábado tengo un paseo, sin hora todavía', [act('create_event', 'Paseo', jan(2), null, 'el sábado tengo un paseo, sin hora todavía')]), ['add_task Paseo'])
})

test('«curso del 4 al 8 a las 9» son todos esos días, y no solo el primero', async () => {
  for (const [message, title, date, time, result] of [['tengo curso del 9 al 16 a las 10', 'Curso', jan(9), '10:00', `Curso daily ${jan(9)}→${jan(16)}`], ['recuérdame tomar la pastilla todos los días del 9 al 16 a las 8 de la mañana', 'Tomar la pastilla', jan(9), '08:00', `Tomar la pastilla daily ${jan(9)}→${jan(16)}`],
    ['anota clases de natación del 4 al 15 de enero de 9 a 11', 'Clases de natación', jan(4), '09:00', `Clases de natación weekdays ${jan(4)}→${jan(15)}`], ['yoga del 4 al 15 a las 7 de la tarde menos el fin de semana', 'Yoga', jan(4), '19:00', `Yoga weekdays ${jan(4)}→${jan(15)}`],
    // Esas fechas son del viaje, del plazo o de la feria, y no de todos los días.
    ['viaje a La Serena del 9 al 16, salgo a las 7 de la mañana', 'Viaje a La Serena', jan(9), '07:00', `Viaje a La Serena ${jan(9)}`], ['la inscripción es del 4 al 8, hasta las 18:00', 'Inscripción', jan(8), '18:00', `Inscripción ${jan(8)}`], ['la feria es del 9 al 16, quiero ir el sábado a las 11', 'Feria', jan(9), '11:00', `Feria ${jan(9)}`]])
    assert.deepEqual(made(await talk(message, [act('create_event', title, date, time, message)])), [result], message)
  // La hora contestada aparte, día por día, y en la web, que cuenta veces.
  const history = [['user', 'tengo curso del 9 al 16'], ['assistant', '¿A qué hora?']]
  assert.deepEqual(made(await talk('a las 10', [act('create_event', 'Curso', jan(9), '10:00', 'a las 10')], { history })), [`Curso daily ${jan(9)}→${jan(16)}`])
  assert.deepEqual(made(await talk('tengo curso del 4 al 8 a las 9', days(4, 8).map(date => act('create_event', 'Curso', date, '09:00', 'tengo curso del 4 al 8 a las 9')))), [`Curso daily ${jan(4)}→${jan(8)}`])
  assert.deepEqual(made(await talk('tengo curso del 4 al 8 a las 9', [act('create_event', 'Curso', jan(4), '09:00', 'tengo curso del 4 al 8 a las 9')], { repeats: false, alarms: false, alerts: undefined, iosBuild: null })), [`Curso daily ${jan(4)}→5 veces`])
})

test('lo que se repite no se le pega a lo que viene después', async () => {
  const daily = act('create_event', 'Yoga', HOY, '19:00', 'yoga todos los días a las 7 de la tarde')
  for (const [message, second, result] of [['yoga todos los días a las 7 de la tarde y el 6 dentista a las 5 de la tarde', act('create_event', 'Dentista', jan(6), '17:00', 'el 6 dentista a las 5 de la tarde'), `Dentista ${jan(6)}`],
    ['yoga todos los días a las 7 de la tarde y dentista a las 5 de la tarde el 6', act('create_event', 'Dentista', jan(6), '17:00', 'dentista a las 5 de la tarde'), `Dentista ${jan(6)}`],
    ['yoga todos los días a las 7 de la tarde y el 11 cena con Ana a las 9 de la noche', act('create_event', 'Cena con Ana', jan(11), '21:00', 'el 11 cena con Ana a las 9 de la noche'), `Cena con Ana ${jan(11)}`]])
    assert.deepEqual(made(await talk(message, [daily, second])), [`Yoga daily ${HOY}→siempre`, result], message)
  // «Todos los martes a las 9 clases y a las 11 ayudantía»: ahí sí es de los dos.
  assert.deepEqual(made(await talk('todos los martes a las 9 clases y a las 11 ayudantía', [act('create_event', 'Clases', jan(5), '09:00', 'todos los martes a las 9 clases'), act('create_event', 'Ayudantía', jan(5), '11:00', 'a las 11 ayudantía')])).map(item => item.split(' ').at(-1).split('→')[1]), ['siempre', 'siempre'])
})

test('«cancela el yoga del 4 al 8» quita esos cinco, y «es a las 8» cambia esos cinco', async () => {
  const events = [...yoga, ...course], five = days(4, 8).map(date => `delete ${date}`)
  for (const message of ['cancela el yoga del 4 al 8', 'del lunes 4 al viernes 8 no voy a yoga', 'voy a estar de viaje del 4 al 8, cancela el yoga esos días']) for (const list of [yoga.filter(event => event.date === jan(4)), yoga.filter(event => days(4, 8).includes(event.date))]) {
    const out = await talk(message, list.map(event => drop(event, message)), { events })
    assert.deepEqual(touched(out, events), five, message); assert.equal(out.actions.length, 0); assert.match(told(out), /Son 5 fechas; después sigue igual/)
  }
  assert.deepEqual(touched(await talk('del 4 al 8 el yoga es a las 8', [edit(yoga[6], 'del 4 al 8 el yoga es a las 8', { time: '20:00' })], { events }), events), days(4, 8).map(date => `edit ${date} 8:00 PM`))
  // Lo que está suelto, y «todo» lo de esos días.
  assert.deepEqual(touched(await talk('borra el curso del 4 al 8', [drop(course[0], 'borra el curso del 4 al 8')], { events }), events), five)
  assert.equal(all(await talk('borra todo lo que tengo del 4 al 8', [drop(course[0], 'borra todo lo que tengo del 4 al 8')], { events })).length, 10)
  // Una semana sin yoga no es que termine en una semana.
  assert.deepEqual(touched(await talk('pausa el yoga por una semana', [drop(yoga[0], 'pausa el yoga por una semana')], { events }), events), yoga.slice(0, 7).map(event => `delete ${event.date}`))
  // La app manda catorce fechas: lo que no se alcanza a ver se dice.
  assert.match(told(await talk('cancela el yoga del 18 al 22 de enero', [drop(yoga[13], 'cancela el yoga del 18 al 22 de enero')], { events })), /alcanzo a ver las fechas hasta el lunes 11 de enero/)
  assert.match(told(await talk('cancela el yoga del 4 al 20', [drop(yoga[6], 'cancela el yoga del 4 al 20')], { events })), /las que siguen, hasta el miércoles 20 de enero, pídemelas/)
})

test('«esta semana» con un día es ese día, y dos días nombrados son los dos', async () => {
  for (const [message, dates] of [['esta semana no voy a yoga el jueves', [plus(2)]], ['el jueves y el viernes no voy a yoga', [plus(2), plus(3)]], ['mañana y pasado mañana no voy a yoga', [plus(1), plus(2)]], ['esta semana no voy a yoga', yoga.slice(0, 6).map(event => event.date)]])
    assert.deepEqual(touched(await talk(message, [drop(yoga.find(event => event.date === dates[0]), message)], { events: yoga }), yoga), dates.map(date => `delete ${date}`), message)
  // Desde una fecha cambia de ahí en adelante, y las de antes siguen a su hora.
  const since = await talk('desde el lunes el yoga es a las 8', [edit(yoga[6], 'desde el lunes el yoga es a las 8', { time: '20:00' })], { events: yoga })
  assert.deepEqual(touched(since, yoga), [`edit ${jan(4)} series 8:00 PM`]); assert.match(told(since), /Desde el lunes 4, «Yoga» queda todos los días a las 20:00; las de antes siguen igual/)
})

test('quitar unos días de la semana saca esos días, y no los demás', async () => {
  const left = (out, base) => all(out).reduce((list, item) => item.scope !== 'series' ? list : item.type === 'delete_event' ? item.weekdays ? list.filter(day => !item.weekdays.includes(day)) : [] : item.recurrence ? item.recurrence.weekdays || list : list, base)
  for (const [message, events, base, out] of [...['cancela el yoga de los lunes', 'cancélame yoga los lunes', 'anula el yoga de los lunes', 'olvida el yoga de los lunes', 'deja de ponerme yoga los lunes', 'elimíname el yoga los días lunes', 'no voy a ir a yoga los lunes', 'ya no más yoga los lunes', 'quiero cancelar el yoga de los lunes', 'el yoga de los lunes me cansa, mejor quítalo'].map(text => [text, yoga, [0, 1, 2, 3, 4, 5, 6], [1]]),
    ...['cancela el yoga de lunes a miércoles', 'no quiero yoga de lunes a miércoles', 'de lunes a miércoles no hay yoga', 'cancela el yoga los lunes, martes y miércoles'].map(text => [text, yoga, [0, 1, 2, 3, 4, 5, 6], [1, 2, 3]]),
    ['borra las clases de lunes a miércoles', classes, [1, 2, 3, 4, 5], [1, 2, 3]], ['cancela las clases de lunes a viernes', classes, [1, 2, 3, 4, 5], [1, 2, 3, 4, 5]]]) {
    const targets = events.filter(event => out.includes(weekday(event.date)))
    for (const list of [targets.slice(0, 1), targets]) assert.deepEqual(left(await talk(message, list.map(event => drop(event, message)), { events }), base), base.filter(day => !out.includes(day)), message)
  }
  assert.deepEqual(exceptions('no canceles el yoga de los lunes').days, []); assert.deepEqual(exceptions('no es de lunes a viernes, es de lunes a jueves').days, [])
})

test('lo que se salva, lo que descansa y lo que cambia de día, sin llevarse el resto', async () => {
  const english = series('i', 'Inglés', '6:00 PM', 'los martes y jueves', [2, 4]), events = [...yoga, ...english], first = (list, day) => list.find(event => weekday(event.date) === day), mondays = ['delete 2027-01-04', 'delete 2027-01-11']
  const go = async (message, actions, extra = {}) => touched(await talk(message, actions, { events, ...extra }), events)
  for (const [message, result] of [['cancela el yoga excepto los lunes', [`delete ${HOY} series 0,2,3,4,5,6`]], ['cancela todo el yoga menos el de los lunes', [`delete ${HOY} series 0,2,3,4,5,6`]], ['borra el yoga de los lunes, el de los miércoles déjalo', [`delete ${jan(4)} series 1`]],
    // De los lunes, hasta que parta febrero, los de enero o los dos que vienen: los demás siguen, y la rutina no termina ahí.
    ['cancela el yoga de los lunes hasta febrero', mondays], ['cancela el yoga de los lunes de enero', mondays], ['cancela el yoga de los próximos dos lunes', mondays]])
    assert.deepEqual(await go(message, [drop(first(yoga, message.includes('excepto') || message.includes('menos') ? 2 : 1), message)]), result, message)
  assert.deepEqual(await go('cancela el yoga de los lunes y el inglés de los jueves', [drop(first(yoga, 1), 'cancela el yoga de los lunes'), drop(first(english, 4), 'el inglés de los jueves')]), [`delete ${jan(4)} series 1`, `delete ${plus(2)} series 4`])
  // Cada orden habla de sus días.
  assert.deepEqual(await go('los lunes el yoga es a las 8 y los martes no hay', [edit(first(yoga, 1), 'los lunes el yoga es a las 8', { time: '20:00' }), drop(first(yoga, 2), 'los martes no hay')]), [`edit ${jan(4)} series 1 8:00 PM`, `delete ${HOY} series 2`])
  assert.deepEqual(await go('borra el yoga de los lunes y ponlo los martes a las 9 de la noche', [drop(first(yoga, 1), 'borra el yoga de los lunes'), edit(first(yoga, 2), 'ponlo los martes a las 9 de la noche', { time: '21:00' })]), [`delete ${jan(4)} series 1`, `edit ${HOY} series 2 9:00 PM`])
  // El de los jueves sigue a su hora.
  const swap = 'me cambiaron el inglés de los martes a los miércoles a las 7 de la tarde'
  assert.deepEqual(await go(swap, [edit(first(english, 2), swap, { dateISO: plus(1), time: '19:00' })]), [`edit ${HOY} series 2 queda 3 7:00 PM`])
  assert.deepEqual(await go('por dos semanas', [drop(yoga[0], 'por dos semanas')], { history: [['user', 'pausa el yoga'], ['assistant', '¿Hasta cuándo dejo en pausa «Yoga»?']] }), yoga.map(event => `delete ${event.date}`))
})

test('de viaje unos días: todo lo de esos días, y nada de lo que viene después', async () => {
  const english = series('i', 'Inglés', '6:00 PM', 'los martes y jueves', [2, 4]), lone = { id: 'ana', title: 'Reunión con Ana', date: jan(5), time: '11:00 AM' }, later = { id: 'leo', title: 'Cena con Leo', date: jan(12), time: '9:00 PM' }, events = [...yoga, ...english, lone, later]
  const inside = events.filter(event => event.date >= jan(4) && event.date <= jan(8)).map(event => event.id).sort(), ids = out => all(out).map(item => item.id).sort()
  for (const message of ['voy a estar de viaje del 4 al 8, cancela todo', 'voy a estar de viaje del 4 al 8, cancela todo lo que tengo esos días']) { const out = await talk(message, [drop(yoga[6], message.split(', ')[1])], { events }); assert.deepEqual(ids(out), inside, message); assert.equal(out.actions.length, 0) }
  const both = await talk('del 4 al 8 no puedo ir a yoga ni a inglés', [drop(yoga[6], 'no puedo ir a yoga'), drop(english[2], 'ni a inglés')], { events }); assert.deepEqual(ids(both), inside.filter(id => id !== 'ana'))
  assert.deepEqual(touched(await talk('la semana del 4 no voy a yoga', [drop(yoga[6], 'la semana del 4 no voy a yoga')], { events }), events), days(4, 10).map(date => `delete ${date}`))
  // «Desde febrero», y las fechas que manda la app llegan hasta el 11 de enero: no se cambia desde hoy.
  const far = await talk('desde febrero el yoga es a las 8 de la noche', [edit(yoga[0], 'desde febrero el yoga es a las 8 de la noche', { time: '20:00' })], { events })
  assert.deepEqual(all(far), []); assert.match(told(far), /alcanzo a ver las fechas hasta el lunes 11 de enero/)
})

test('«el yoga de los lunes» dice cuál es: lo demás de la rutina sigue igual', async () => {
  const monday = yoga.find(event => event.date === jan(4))
  for (const [message, rest, result] of [['el yoga de los lunes pásalo a las 8', { time: '20:00' }, `edit ${jan(4)} series 1 8:00 PM`], ['el yoga de lunes a miércoles pásalo a las 8', { time: '20:00' }, `edit ${HOY} series 1,2,3 8:00 PM`], ['avísame una hora antes del yoga de los lunes', { reminderOffsetMinutes: 60 }, `edit ${jan(4)} series 1`],
    ['el yoga de los lunes dura dos horas', { durationMinutes: 120 }, `edit ${jan(4)} series 1`], ['el yoga de los lunes pásalo a los martes', { dateISO: jan(5) }, `edit ${HOY} series queda 0,2,3,4,5,6`],
    // Y así, en cambio, es la regla nueva.
    ['deja solo el yoga de los lunes', {}, `edit ${HOY} series queda 1`], ['el yoga que quede de lunes a miércoles', {}, `edit ${HOY} series queda 1,2,3`], ['yoga solo de lunes a miércoles', {}, `edit ${HOY} series queda 1,2,3`]])
    assert.deepEqual(touched(await talk(message, [edit(monday, message, rest)], { events: yoga }), yoga), [result], message)
  // De un día a otro, y no tres días.
  const weekly = series('w', 'Yoga', '7:00 PM', 'todos los lunes', [1])
  assert.deepEqual(touched(await talk('mueve el yoga de lunes a miércoles', [edit(weekly[0], 'mueve el yoga de lunes a miércoles', { dateISO: jan(6) })], { events: weekly }), weekly), [`edit ${jan(4)} series queda 3`])
})

test('lo que pidió por su nombre y nadie hizo se pregunta, en vez de perderse', async () => {
  const events = [{ id: 'auto', title: 'Control del auto', date: jan(11), time: '9:00 AM' }], message = 'agrégame el hotel del 9 al 16 y mueve el control del auto fuera del viaje'
  const out = await talk(message, [act('create_event', 'Hotel', jan(9), null, 'agrégame el hotel del 9 al 16')], { events })
  assert.deepEqual(made(out), [`tarea Hotel, hasta el sábado 16 ${jan(9)}`]); assert.match(told(out), /¿Para cuándo muevo «Control del auto»\?/); assert.equal(out.calls, 2)
})

test('«¿qué tengo del 9 al 16?» cuenta todos esos días', () => {
  const events = [{ id: 'a', title: 'Control del auto', date: jan(11), time: '9:00 AM' }, { id: 'b', title: 'Reunión de apoderados', date: jan(13), time: '7:00 PM' }], tasks = [{ id: 'h', label: 'Hotel en La Serena, hasta el sábado 16', date: jan(9), done: false }]
  const note = dayNote('¿qué tengo del 9 al 16 de enero?', { events, tasks }, context)
  for (const name of ['Control del auto', 'Reunión de apoderados', 'Hotel en La Serena']) assert.match(note, new RegExp(name))
})
