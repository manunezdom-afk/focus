// Pide algo y, en el mismo mensaje, pregunta o cuenta otra cosa: «pon el yoga a las 8. ¿Qué tengo mañana?», «el dentista es el 7 a las 10.
// El domingo voy a la playa». El día de lo otro se metía en el pedido: quedaba en otra fecha, o había que tocar «Aplicar» sin necesidad.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { askedApart } from '../api/_lib/askedApart.js'
import { otherDays } from '../api/_lib/repeats.js'
import { hasExplicitEditIntent } from '../api/_lib/calendarIntent.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), HOY = '2026-12-29', MIERCOLES = '2026-12-30', JUEVES = '2026-12-31', VIERNES = '2027-01-01', LUNES = '2027-01-04'
const events = [
  { id: 'den', title: 'Dentista', date: '2027-01-05', time: '11:00 AM', section: 'focus' }, { id: 'yog', title: 'Yoga', date: HOY, time: '7:00 PM', section: 'focus' },
  { id: 'cen', title: 'Cena con Pía', date: '2027-01-02', time: '9:00 PM', section: 'evening' }, { id: 'ana', title: 'Reunión con Ana', date: MIERCOLES, time: '3:00 PM', section: 'focus' }]
const tasks = [{ id: 'pan', label: 'Comprar pan', date: HOY, done: false, priority: 'Media' }]
async function say(message, plan, { history = [], tells = 'Listo.', ...extra } = {}) {
  const out = await ask(message, wirePlan(plan.map(action => wireAction({ sourceText: message, title: '', durationMinutes: 0, ...action })), { userConfirmationText: tells }), { clientNow, events, tasks, history: history.map(([role, content], i) => ({ role, content, at: clientNow - (history.length - i) * 40000 })), repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 122, ...extra })
  return { ...out, text: `«${message}»: ${JSON.stringify([out.calls, out.actions, out.proposed_actions, out.reply, out.follow_up_question])}` }
}
const plain = out => JSON.stringify([out.actions, out.proposed_actions].map(list => list.map(({ actionId, ...action }) => JSON.stringify(action)).sort()))
const create = (title, dateISO, time, rest = {}) => ({ type: 'create_event', title, dateISO, time, ...rest }), edit = (targetEventId, rest) => ({ type: 'edit_event', targetEventId, ...rest })
const pedidos = [['pon el yoga a las 8', [edit('yog', { time: '20:00' })]], ['el dentista ahora es el 7 a las 10', [edit('den', { dateISO: '2027-01-07', time: '10:00' })]], ['recuérdame a las 6 llamar a mi hermana', [create('Llamar a mi hermana', HOY, '18:00', { type: 'create_reminder' })]],
  ['comprar pan a las 6', [{ type: 'edit_task', targetTaskId: 'pan', dateISO: HOY, time: '18:00' }]], ['mañana médico a las 9 y almuerzo con Leo a la 1', [create('Médico', MIERCOLES, '09:00'), create('Almuerzo con Leo', MIERCOLES, '13:00')]], ['ya compré el pan', [{ type: 'complete_task', targetTaskId: 'pan', done: true }]], ['natación los lunes a las 7 de la tarde', [create('Natación', LUNES, '19:00')]]]
// Con tildes y signos, y sin ellos, que es como se escribe casi siempre.
const aparte = ['que tengo mañana', 'dime que tengo el viernes', 'a que hora era lo de mañana', 'mañana tengo ensayo a las 8 nomas, cierto', '¿qué tengo mañana?', '¿qué tengo el viernes?', '¿tengo algo el sábado en la tarde?', 'mañana tengo ensayo a las 8 nomás, cierto?', 'cuántas cosas tengo esta semana?', '¿qué me recomiendas hacer el domingo?', 'el domingo voy a la playa', 'mañana es el cumpleaños de mi mamá', 'el viernes no trabajo', 'ayer dormí pésimo', 'mi hermano llega el lunes']

test('pedir y además preguntar o contar algo deja lo mismo que pedirlo solo, a la primera', async () => {
  for (const [request, plan] of pedidos) {
    const alone = await say(request, plan); assert.equal(alone.calls, 1, alone.text)
    for (const other of aparte) for (const [message, whole] of [[`${request}. ${other}`, true], [`${request}, ${other}`, false], [`${request} y ${other}`, true], [`${other}${/[?]$/.test(other) ? ' ' : '. '}${request}`, false]]) {
      const out = await say(message, plan.map(action => ({ ...action, sourceText: whole ? message : request })))
      assert.deepEqual([out.calls, plain(out)], [1, plain(alone)], out.text)
    }
  }
})
test('contestarle a Focus, o corregir lo recién guardado, y además preguntar o contar algo', async () => {
  const receipt = 'Listo, «Oculista» quedó mañana a las 17:00. Te aviso 10 minutos antes y a la hora.', nuevo = { id: 'nue', title: 'Oculista', date: MIERCOLES, time: '5:00 PM', section: 'focus' }
  for (const [history, answer, plan] of [
    [[['user', 'agéndame peluquería el jueves'], ['assistant', '¿A qué hora?']], 'a las 4', [create('Peluquería', JUEVES, '16:00')]], [[['user', 'quiero ir a cerámica'], ['assistant', '¿Te lo agendo mañana a las 19:00?']], 'sí', [create('Cerámica', MIERCOLES, '19:00')]],
    [[['user', 'natación los lunes a las 7 de la tarde'], ['assistant', '¿Hasta cuándo lo repito?']], 'marzo', [create('Natación', LUNES, '19:00')]], [[['user', 'avísame antes del dentista'], ['assistant', '¿Cuánto antes te aviso?']], 'una hora', [edit('den', { reminderOffsetMinutes: 60 })]],
    [[['user', 'agéndame oculista mañana a las 5'], ['assistant', receipt]], 'mejor 6', [edit('nue', { time: '18:00' })]]]) {
    const extra = { history, events: [...events, nuevo], discussedEventIds: ['nue'] }, alone = await say(answer, plan, extra); assert.equal(alone.calls, 1, alone.text)
    for (const other of aparte) for (const message of [`${answer}. ${other}`, `${answer}, ${other}`, `${other}${/[?]$/.test(other) ? ' ' : '. '}${answer}`]) {
      const out = await say(message, plan.map(action => ({ ...action, sourceText: answer })), extra); assert.deepEqual([out.calls, plain(out)], [1, plain(alone)], out.text)
    }
  }
})
test('lo que contesta la IA a la pregunta se ve', async () => {
  for (const [request, plan] of pedidos) for (const [other, tells, key] of [['¿qué tengo mañana?', 'Mañana tienes la reunión con Ana a las 15:00.', 'Ana a las 15:00'], ['¿cuánto dura un vuelo a Punta Arenas?', 'Un vuelo directo dura unas tres horas y media.', 'tres horas'], ['mi hermano llega el lunes', '¿Quieres que te recuerde ir a buscarlo?', 'buscarlo']]) {
    const out = await say(`${request}. ${other}`, plan.map(action => ({ ...action, sourceText: request })), { tells }); assert.ok(out.follow_up_question?.includes(key), out.text)
  }
})
test('lo que se cuenta y sí es del pedido no se pierde', async () => {
  const rule = out => out.actions[0]?.recurrence
  let out = await say('natación todos los días a las 8, el viernes no puedo', [create('Natación', MIERCOLES, '08:00')]); assert.deepEqual(rule(out)?.weekdays, [0, 1, 2, 3, 4, 6], out.text)
  out = await say('natación todos los días a las 8 porque estoy de vacaciones hasta el domingo', [create('Natación', MIERCOLES, '08:00')]); assert.equal(rule(out)?.until, '2027-01-03', out.text)
  out = await say('la cena con Pía es a las 8 y va mi hermano', [edit('cen', { time: '20:00', subtitle: 'También va tu hermano' })]); assert.deepEqual(out.actions[0]?.updates, { time: '8:00 PM', subtitle: 'También va tu hermano' }, out.text)
  out = await say('agéndame médico el jueves a las 9 y me lleva mi papá', [create('Médico', JUEVES, '09:00', { subtitle: 'Te lleva tu papá' })]); assert.equal(out.actions[0]?.event.subtitle, 'Te lleva tu papá', out.text)
  // El día sale de lo que se contó.
  for (const [message, plan, date] of [['el viernes no trabajo, ponme médico a las 9', create('Médico', VIERNES, '09:00'), VIERNES], ['mañana voy a Valdivia, recuérdame a las 9 llevar el cargador', create('Llevar el cargador', MIERCOLES, '09:00', { type: 'create_reminder' }), MIERCOLES]]) {
    out = await say(message, [plan]); assert.equal(out.actions[0]?.event.date, date, out.text)
  }
  out = await say('el jueves tengo libre, pasa la reunión con Ana para ese día', [edit('ana', { dateISO: JUEVES })]); assert.deepEqual([out.calls, out.actions[0]?.updates], [1, { date: JUEVES }], out.text)
  // La prueba es mañana, y estudiar es hoy; y salir del trabajo a las 5 no es otra actividad.
  out = await say('mañana tengo prueba de química, ponme estudiar hoy a las 5', [create('Estudiar química', HOY, '17:00')]); assert.deepEqual([out.calls, out.actions[0]?.event.date], [1, HOY], out.text)
  out = await say('agéndame ensayo mañana a las 6, salgo del trabajo a las 5', [create('Ensayo', MIERCOLES, '18:00')]); assert.deepEqual([out.calls, out.actions.length, out.follow_up_question], [1, 1, null], out.text)
})
test('qué es aparte y qué no', () => {
  for (const [message, rest] of [['pon el yoga a las 8, ¿qué tengo mañana?', 'pon el yoga a las 8'], ['me siento mal, cancela el yoga de hoy', 'cancela el yoga de hoy'], ['oye qué tengo mañana? y agéndame dentista el jueves a las 5', 'agéndame dentista el jueves a las 5'], ['comprar pan, leche y huevos. ¿qué más me falta?', 'comprar pan, leche y huevos'],
    ['agendame dentista el jueves a las 5 y que tengo mañana', 'agendame dentista el jueves a las 5'], ['hola focus que tengo mañana y agendame dentista el jueves a las 5', 'agendame dentista el jueves a las 5'], ['la cena es hoy y mañana tengo ensayo a las 8, cierto', 'la cena es hoy']]) assert.equal(askedApart(message)?.rest, rest, message)
  for (const message of ['¿me agendas dentista el jueves a las 5?', '¿qué tal si lo pasamos al jueves?', '¿y si mejor lo dejamos a las 9?', 'dentista el jueves a las 5. Es con la doctora nueva', 'dentista el jueves a las 5. Mejor el viernes', 'recuérdame qué comprar mañana a las 9', 'yoga lunes, miércoles y viernes a las 7', 'el yoga es a las 8, cierto?', '¿qué tengo mañana?', 'tengo que llamar a Leo y tengo que ir al banco',
    'dentista el jueves a las 5, que es con la doctora nueva', 'recuerdame llamar a Leo y que tengo que pagar la luz', 'la reunion que tengo mañana pasala al jueves', 'avisame cuando termina la reunion']) assert.equal(askedApart(message), null, message)
  assert.equal(askedApart('sí. estoy cansado'), null); assert.equal(askedApart('sí. estoy cansado', undefined, true)?.rest, 'sí')
  for (const message of ['pasa la reunión con Ana para ese día', 'pasa la reunión con Ana a esa hora', 'deja la reunión para ese mismo día']) assert.ok(hasExplicitEditIntent(message), message)
  assert.ok(!hasExplicitEditIntent('pasa la llave por debajo'))
})
test('el día en que llega otra persona no se suma al pedido', () => {
  const days = (text, title, dateISO) => otherDays(text, { title, dateISO }, [], HOY)
  assert.deepEqual(days('yoga jueves y viernes a las 7', 'Yoga', JUEVES), [VIERNES]); assert.deepEqual(days('quiero agendar yoga para el jueves y viernes a las 7', 'Yoga', JUEVES), [VIERNES])
  assert.deepEqual(days('mi hermano llega el lunes y el jueves tengo que ir al banco a las 10', 'Ir al banco', JUEVES), [])
  assert.deepEqual(days('tengo clases el jueves y el viernes dentista a las 5', 'Dentista', VIERNES), [])
})
