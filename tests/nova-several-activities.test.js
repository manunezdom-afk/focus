// Varias actividades en un mensaje, con horas dichas como habla la gente.
// El modelo se simula: contesta bien pero con los descuidos reales que antes
// hacían perder todo («10 pm» por «10 p.m.», una hora corrida unos minutos…).
import test from 'node:test'
import assert from 'node:assert/strict'
import { validateNovaPlan, timedActivities, relativeSchedules } from '../api/_lib/novaContract.js'
import { executeNovaRequest, selectNovaRoutes, prepareNovaRoute } from '../api/_lib/novaRuntime.js'
import { reserveAttemptCost, reserveWithinCap } from '../api/_lib/novaAdmission.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const TZ = 'America/Santiago'
const NOW = Date.parse('2026-12-22T00:22:00Z') // lunes 21, 21:22 en Chile
const NOON = Date.parse('2026-12-21T15:05:00Z') // lunes 21, 12:05
const at = now => buildDateContext(now, TZ)
const event = (title, dateISO, time, sourceText, extra = {}) => wireAction({ type: 'create_event', title, dateISO, time, sourceText, category: 'personal', ...extra })
const shown = out => [...out.actions, ...out.proposed_actions].map(a => [a.event?.title || a.task?.label, a.event?.date || a.task?.date, a.event?.time || null])
const to24 = value => { const [, h, m, p] = value.match(/(\d+):(\d+) (AM|PM)/); return `${String(h % 12 + (p === 'PM' ? 12 : 0)).padStart(2, '0')}:${m}` }
const D = { hoy: '2026-12-21', man: '2026-12-22', pas: '2026-12-23', jue: '2026-12-24', vie: '2026-12-25', sab: '2026-12-26' }

// [mensaje, ahora, [[título, día, hora, cláusula], …]]
const cases = [
  ['tengo que ir a buscar a mi hermano como en 1 hora más', NOW, [['Buscar a mi hermano', D.hoy, '22:22', 'tengo que ir a buscar a mi hermano como en 1 hora más']]],
  ['tengo que ir a buscar a mi hermano a las 10 p.m. y después a las 11 p.m. tengo fútbol', NOW, [['Buscar a mi hermano', D.hoy, '22:00', 'tengo que ir a buscar a mi hermano a las 10 p.m.'], ['Fútbol', D.hoy, '23:00', 'a las 11 p.m. tengo fútbol']]],
  ['en una hora y media tengo que salir al cine y a las 12 de la noche me junto con Ana', NOW, [['Salir al cine', D.hoy, '22:52', 'en una hora y media tengo que salir al cine'], ['Juntarme con Ana', D.man, '00:00', 'a las 12 de la noche me junto con Ana']]],
  ['en 20 minutos llamo a mi mamá y en 2 horas más me voy a dormir', NOW, [['Llamar a mi mamá', D.hoy, '21:42', 'en 20 minutos llamo a mi mamá'], ['Dormir', D.hoy, '23:22', 'en 2 horas más me voy a dormir']]],
  ['en 1 hora más busco a mi hermano y media hora después ceno con mis papás', NOW, [['Buscar a mi hermano', D.hoy, '22:22', 'en 1 hora más busco a mi hermano'], ['Cenar con mis papás', D.hoy, '22:52', 'media hora después ceno con mis papás']]],
  ['mañana dentista a las 9 y media, almuerzo con Pedro a la 1 y cuarto y fútbol tipo 8', NOW, [['Dentista', D.man, '09:30', 'mañana dentista a las 9 y media'], ['Almuerzo con Pedro', D.man, '13:15', 'almuerzo con Pedro a la 1 y cuarto'], ['Fútbol', D.man, '20:00', 'fútbol tipo 8']]],
  ['mañana a cuarto para las 8 gimnasio, a las 20 para las 10 reunión con Juan y a las 12:30 almuerzo', NOW, [['Gimnasio', D.man, '07:45', 'mañana a cuarto para las 8 gimnasio'], ['Reunión con Juan', D.man, '09:40', 'a las 20 para las 10 reunión con Juan'], ['Almuerzo', D.man, '12:30', 'a las 12:30 almuerzo']]],
  ['en 3 horas más tengo clase de inglés, a las 18 hrs gimnasio y a las 9 de la noche comida con la Cata', NOON, [['Clase de inglés', D.hoy, '15:05', 'en 3 horas más tengo clase de inglés'], ['Gimnasio', D.hoy, '18:00', 'a las 18 hrs gimnasio'], ['Comida con la Cata', D.hoy, '21:00', 'a las 9 de la noche comida con la Cata']]],
  ['hoy a las 11 p.m. serie con Ana, mañana a las 7 a.m. gimnasio y pasado mañana a las 3 de la tarde doctor', NOW, [['Serie con Ana', D.hoy, '23:00', 'hoy a las 11 p.m. serie con Ana'], ['Gimnasio', D.man, '07:00', 'mañana a las 7 a.m. gimnasio'], ['Doctor', D.pas, '15:00', 'pasado mañana a las 3 de la tarde doctor']]],
  ['mañana a las 8 y cuarto dejo a mi hermana en el colegio, a las 10 dentista, a las 13:30 almuerzo con mi papá, a las 5 fútbol y a las 9 y media de la noche cumpleaños de la Cata', NOW, [['Dejar a mi hermana en el colegio', D.man, '08:15', 'mañana a las 8 y cuarto dejo a mi hermana en el colegio'], ['Dentista', D.man, '10:00', 'a las 10 dentista'], ['Almuerzo con mi papá', D.man, '13:30', 'a las 13:30 almuerzo con mi papá'], ['Fútbol', D.man, '17:00', 'a las 5 fútbol'], ['Cumpleaños de la Cata', D.man, '21:30', 'a las 9 y media de la noche cumpleaños de la Cata']]],
  ['en media hora paso al súper, en 2 horas más busco a mi hermano, a las 7 gimnasio, mañana a las 11 dentista y el jueves a mediodía almuerzo con la abuela', NOON, [['Pasar al súper', D.hoy, '12:35', 'en media hora paso al súper'], ['Buscar a mi hermano', D.hoy, '14:05', 'en 2 horas más busco a mi hermano'], ['Gimnasio', D.hoy, '19:00', 'a las 7 gimnasio'], ['Dentista', D.man, '11:00', 'mañana a las 11 dentista'], ['Almuerzo con la abuela', D.jue, '12:00', 'el jueves a mediodía almuerzo con la abuela']]],
  ['el viernes a las 8.30 trámite en el banco, luego a las 10:15 reunión con Luis, después a las 13 hrs almuerzo, también a las 16:45 pediatra y a las 22 y media carrete', NOW, [['Trámite en el banco', D.vie, '08:30', 'el viernes a las 8.30 trámite en el banco'], ['Reunión con Luis', D.vie, '10:15', 'a las 10:15 reunión con Luis'], ['Almuerzo', D.vie, '13:00', 'a las 13 hrs almuerzo'], ['Pediatra', D.vie, '16:45', 'a las 16:45 pediatra'], ['Carrete', D.vie, '22:30', 'a las 22 y media carrete']]],
  // Dictado: sin comas ni puntos.
  ['tengo fútbol a las 6 después a las 8 cena con Ana después a las 10 y media película', NOON, [['Fútbol', D.hoy, '18:00', 'tengo fútbol a las 6'], ['Cena con Ana', D.hoy, '20:00', 'a las 8 cena con Ana'], ['Película', D.hoy, '22:30', 'a las 10 y media película']]],
  ['estudiar de 4 a 5 pm, gimnasio a eso de las 6 y a las siete y media ducha', NOON, [['Estudiar', D.hoy, '16:00', 'estudiar de 4 a 5 pm'], ['Gimnasio', D.hoy, '18:00', 'gimnasio a eso de las 6'], ['Ducha', D.hoy, '19:30', 'a las siete y media ducha']]],
  ['en 2 horas más tengo que estudiar para la prueba de mañana', NOW, [['Estudiar para la prueba', D.hoy, '23:22', 'en 2 horas más tengo que estudiar para la prueba de mañana']]],
  ['en cuarenta y cinco minutos paseo al perro, en 2 hrs más llamo a Pedro y a la 1 de la madrugada sale mi vuelo', NOW, [['Pasear al perro', D.hoy, '22:07', 'en cuarenta y cinco minutos paseo al perro'], ['Llamar a Pedro', D.hoy, '23:22', 'en 2 hrs más llamo a Pedro'], ['Vuelo', D.man, '01:00', 'a la 1 de la madrugada sale mi vuelo']]],
  ['hoy en 1 hora más tengo dentista y el sábado a las 4 de la tarde partido', NOON, [['Dentista', D.hoy, '13:05', 'hoy en 1 hora más tengo dentista'], ['Partido', D.sab, '16:00', 'el sábado a las 4 de la tarde partido']]],
]
const relativeWords = /\b(?:en|dentro de) .*(?:minuto|hora|hrs)/
const shift = (time, minutes) => { const [h, m] = time.split(':').map(Number), t = (h * 60 + m + minutes + 1440) % 1440; return `${String(Math.floor(t / 60)).padStart(2, '0')}:${String(t % 60).padStart(2, '0')}` }
const styles = {
  literal: (message, [title, date, time, clause]) => event(title, date, time, clause),
  'sin puntuación': (message, [title, date, time, clause]) => event(title, date, time, clause.replace(/([ap])\.m\./g, '$1m').replace(/[,.](?!\d)/g, '').toUpperCase()),
  'cita todo el mensaje': (message, [title, date, time]) => event(title, date, time, message),
  'cita desordenada': (message, [title, date, time, clause]) => event(title, date, time, clause.split(' ').reverse().join(' ')),
  'suma corrida unos minutos': (message, [title, date, time, clause]) => event(title, date, relativeWords.test(clause) ? shift(time, -3) : time, clause),
}
for (const [message, now, expected] of cases) for (const [style, make] of Object.entries(styles)) {
  test(`${expected.length} · ${style}: ${message}`, () => {
    const out = validateNovaPlan({ payload: wirePlan(expected.map(item => make(message, item))), userMessage: message, dateContext: at(now), requestId: 'r' })
    assert.equal(out.validation.ok, true, JSON.stringify(out.validation))
    assert.equal(out.mode, 'chat_with_action', 'no debe pedir confirmación')
    assert.equal(out.shouldAskUser, false)
    assert.deepEqual(shown(out).map(([title, date, time]) => [title, date, to24(time)]), expected.map(item => item.slice(0, 3)))
  })
}
test('cantidades compuestas: «1 hora y 20 minutos más» no se redondea a 1 hora', () => {
  for (const [message, time] of [['en 1 hora y 20 minutos más tengo dentista', '22:42'], ['en una hora y cuarto tengo dentista', '22:37'], ['en 1 hora 10 minutos tengo dentista', '22:32'],
    ['en una hora y veinte más tengo dentista', '22:42'], ['en 1 hora y 20 minutos más tengo dentista y a las 11 pm fútbol', '22:42']]) {
    const actions = [event('Dentista', D.hoy, time, message.split(' y a las')[0])]
    if (message.includes('fútbol')) actions.push(event('Fútbol', D.hoy, '23:00', 'a las 11 pm fútbol'))
    const out = validateNovaPlan({ payload: wirePlan(actions), userMessage: message, dateContext: at(NOW) })
    assert.equal(shown(out)[0]?.[2], `${Number(time.slice(0, 2)) - 12}:${time.slice(3)} PM`, message + JSON.stringify(out.validation))
  }
})
test('la conversación del dueño: responder «en 1 hora más» resuelve la hora pendiente', () => {
  const history = [{ role: 'user', content: 'tengo que ir a buscar a mi hermano como en 1 hora más' }, { role: 'assistant', content: 'No me quedó clara la hora. ¿Me escribes el día y la hora exactos?' }]
  for (const time of ['22:22', '22:20', '22:30', '13:00']) {
    const out = validateNovaPlan({ payload: wirePlan([event('Buscar a mi hermano', D.hoy, time, 'en 1 hora más')]), userMessage: 'en 1 hora más', history, dateContext: at(NOW) })
    assert.deepEqual(shown(out), [['Buscar a mi hermano', D.hoy, '10:22 PM']])
  }
})
test('una lista nueva justo después de una pregunta sin responder no se mezcla con ella', () => {
  const [message, now, expected] = cases[1]
  const history = [{ role: 'user', content: 'tengo que ir a buscar a mi hermano como en 1 hora más' }, { role: 'assistant', content: '¿Me escribes el día y la hora exactos?' }]
  const out = validateNovaPlan({ payload: wirePlan(expected.map(item => styles.literal(message, item))), userMessage: message, history, dateContext: at(now) })
  assert.deepEqual(shown(out).map(item => item[2]), ['10:00 PM', '11:00 PM'])
})
test('cada «en N horas más» llega al modelo ya calculado', () => {
  assert.deepEqual(relativeSchedules(cases[10][0], at(NOON)).map(({ dateISO, time }) => [dateISO, time]), [[D.hoy, '12:35'], [D.hoy, '14:05']])
  const { body } = sanitizeNovaRequest({ message: cases[10][0], clientNow: NOON, clientTimezone: TZ })
  const route = prepareNovaRoute(body, at(NOON), selectNovaRoutes(body)[0])
  assert.match(route.systemPrompt, /VARIAS ACTIVIDADES EN UN MENSAJE/); assert.match(route.systemPrompt, /"time":"14:05"/)
  const plain = sanitizeNovaRequest({ message: 'comprar pan', clientNow: NOON, clientTimezone: TZ }).body
  assert.doesNotMatch(prepareNovaRoute(plain, at(NOON), selectNovaRoutes(plain)[0]).systemPrompt, /VARIAS ACTIVIDADES/)
})
test('contar actividades con hora: no inventa pérdidas', () => {
  for (const [message, , expected] of cases) assert.ok(timedActivities(message) <= expected.length, message)
  assert.equal(timedActivities(cases[1][0]), 2); assert.equal(timedActivities(cases[9][0]), 5)
  for (const text of ['dentista a las 4, no, perdón, a las 5', 'dentista a las 5 y avísame a las 4', 'reunión de 4 a 5 y media', 'tengo dentista mañana a las 10, en la clínica', '¿tengo algo a las 5 y a las 6?', 'gimnasio a las 7, termina a las 8'])
    assert.ok(timedActivities(text) <= 1, text)
})
test('lo que sigue sin aceptarse: horas cruzadas, actividades inventadas y órdenes que no son suyas', () => {
  const [message, now, [brother, football]] = cases[1]
  const run = actions => validateNovaPlan({ payload: wirePlan(actions), userMessage: message, dateContext: at(now) })
  const crossed = run([event(brother[0], D.hoy, '23:00', brother[3]), event(football[0], D.hoy, '22:00', football[3])])
  assert.ok(crossed.validation.issues.includes('explicit_time_conflict')); assert.equal(crossed.actions.length, 0)
  const invented = run([styles.literal(message, brother), event('Reunión con Marcos', D.hoy, '23:00', 'reunión con Marcos a las 11 p.m.')])
  assert.equal(invented.validation.ok, false); assert.equal(invented.actions.length, 0)
  assert.deepEqual(run([styles.literal(message, brother)]).validation.issues, ['incomplete_batch'])
})

// —— Vistos con la IA real el 2026-12-22 ——
const create = (message, items, now = NOW) => validateNovaPlan({ payload: wirePlan(items.map(item => event(...item))), userMessage: message, dateContext: at(now) })
const times = out => shown(out).map(([, date, time]) => `${date.slice(8)} ${to24(time)}`)
test('abreviaturas: «a la u», «al doc», «el cumple» son actividades dichas', () => {
  const message = 'tengo q ir al doc mañana tipo 9 y dsps a las 11 a la u y en la noche a las 9 pizza con los cabros'
  for (const [doc, uni] of [['Ir al doc', 'Ir a la U'], ['Doctor', 'Universidad'], ['Ir al doctor', 'Ir a la universidad']]) {
    const out = create(message, [[doc, D.man, '09:00', 'ir al doc mañana tipo 9'], [uni, D.man, '11:00', 'dsps a las 11 a la u'], ['Pizza con los cabros', D.man, '21:00', 'en la noche a las 9 pizza con los cabros']])
    assert.equal(out.validation.ok, true, JSON.stringify(out.validation)); assert.deepEqual(times(out), ['22 09:00', '22 11:00', '22 21:00'])
  }
  assert.equal(create('mañana a las 9 cumple de la Cata', [['Cumpleaños', D.man, '21:00', 'mañana a las 9 cumple']]).validation.ok, true)
})
test('«Pasar a la U» también está dicho, y «1 horita» es 1 hora', () => {
  const message = 'mañana cumple de la cata a las 9, antes a las 6 paso a la u y tipo 4 voy al depa de juan'
  assert.deepEqual(times(create(message, [['Ir al depa de Juan', D.man, '16:00', 'tipo 4 voy al depa de juan'], ['Pasar a la U', D.man, '18:00', 'antes a las 6 paso a la u'], ['Cumple de la Cata', D.man, '21:00', 'mañana cumple de la cata a las 9']])), ['22 16:00', '22 18:00', '22 21:00'])
  assert.deepEqual(relativeSchedules('oye en 1 horita mas tengo q ir a buscar a mi hermano y dsp como a las 12 me junto con los cabros', at(NOW)).map(({ time }) => time), ['22:22'])
  assert.deepEqual(relativeSchedules('en una horita y media salgo', at(NOW)).map(({ time }) => time), ['22:52'])
})
test('guarda la actividad clara y pregunta solo por la que no tiene hora', () => {
  const message = 'tengo gimnasio mañana a las 7 y también fútbol'
  const ask = question => validateNovaPlan({ payload: { ...wirePlan([event('Gimnasio', D.man, '07:00', 'tengo gimnasio mañana a las 7')]), mode: 'clarification', needsClarification: true, clarificationQuestion: question, userConfirmationText: question }, userMessage: message, dateContext: at(NOW) })
  const out = ask('¿A qué hora es el fútbol mañana?')
  assert.deepEqual(times(out), ['22 07:00']); assert.equal(out.follow_up_question, '¿A qué hora es el fútbol mañana?')
  for (const doubt of ['¿El gimnasio es a las 7 de la mañana?', '¿A las 7 de la mañana o de la tarde?']) assert.equal(ask(doubt).actions.length, 0, doubt)
})
test('al contestar la hora que faltaba no se repite lo que ya se guardó', () => {
  const history = [{ role: 'user', content: 'tengo gimnasio mañana a las 7 y también fútbol' }, { role: 'assistant', content: 'Preparé estos cambios para guardarlos en Focus. ¿A qué hora es el fútbol mañana?' }]
  const plan = wirePlan([event('Gimnasio', D.man, '07:00', 'tengo gimnasio mañana a las 7'), event('Fútbol', D.man, '21:00', 'también fútbol')])
  const run = events => validateNovaPlan({ payload: plan, userMessage: 'a las 9', history, events, dateContext: at(NOW) })
  const saved = run([{ id: 'g', title: 'Gimnasio', date: D.man, time: '7:00 AM' }])
  assert.deepEqual(shown(saved).map(([title]) => title), ['Fútbol']); assert.equal(saved.mode, 'chat_with_action')
  assert.equal(run([]).actions.length, 2)
})
test('«el viernes a las 12 de la noche» es cuando termina el viernes, y se revisa', () => {
  for (const [message, given, date] of [['el viernes a las 12 de la noche parte mi vuelo a Lima', D.vie, D.sab], ['el viernes a las 12 de la noche parte mi vuelo a Lima', D.sab, D.sab], ['mañana a las 12 de la noche parte mi vuelo a Lima', D.man, D.pas], ['mañana a las 12 de la noche parte mi vuelo a Lima', D.pas, D.pas]]) {
    const out = create(message, [['Vuelo a Lima', given, '00:00', message]])
    assert.equal(out.mode, 'proposal', JSON.stringify(out.validation)); assert.equal(out.proposed_actions[0].event.date, date); assert.match(out.reply, /cuando termina el/)
  }
  const tonight = create('a las 12 de la noche parte mi vuelo a Lima', [['Vuelo a Lima', D.hoy, '00:00', 'a las 12 de la noche parte mi vuelo a Lima']])
  assert.deepEqual([tonight.mode, tonight.actions[0].event.date], ['chat_with_action', D.man])
})
test('correcciones y avisos sobre algo guardado, sin repetir su nombre', () => {
  const events = [{ id: 'papa', title: 'Almuerzo con mi papá', date: D.jue, time: '1:00 PM' }, { id: 'amigos', title: 'Fútbol con los amigos', date: D.sab, time: '11:00 AM' }, { id: 'dent', title: 'Dentista', date: D.man, time: '4:30 PM' }]
  const edit = (message, fields, extra = {}) => validateNovaPlan({ payload: wirePlan([wireAction({ type: 'edit_event', title: 'x', sourceText: message, ...fields })]), userMessage: message, events, dateContext: at(NOW), ...extra })
  const discussed = { discussedEventIds: ['papa'], history: [{ role: 'user', content: 'agenda almuerzo con mi papá el jueves a la 1' }, { role: 'assistant', content: 'Preparé estos cambios para guardarlos en Focus.' }] }
  const moved = edit('no, mejor el viernes a la misma hora', { targetEventId: 'papa', dateISO: D.vie, time: null }, discussed)
  assert.deepEqual(moved.actions[0]?.updates, { date: D.vie }, JSON.stringify(moved.validation))
  assert.equal(edit('no, mejor el viernes a la misma hora', { targetEventId: 'papa', dateISO: D.vie, time: '13:00' }, discussed).actions.length, 1)
  assert.equal(edit('no, mejor el viernes a la misma hora', { targetEventId: 'papa', dateISO: D.vie, time: '18:00' }, discussed).actions[0]?.updates.time, undefined, 'La misma hora es la que ya tenía')
  assert.equal(edit('no, mejor el viernes a la misma hora', { targetEventId: 'dent', dateISO: D.vie, time: null }, discussed).actions.length, 0)
  assert.equal(edit('mejor el dentista el viernes', { targetEventId: 'papa', dateISO: D.vie, time: null }, discussed).actions.length, 0)
  const partido = 'el sábado tengo el partido a las 11 avísame una hora antes'
  assert.deepEqual(edit(partido, { targetEventId: 'amigos', dateISO: null, time: null, reminderOffsetMinutes: 60 }).actions[0]?.updates, { reminderOffsets: [60] })
  assert.equal(edit(partido, { targetEventId: 'dent', dateISO: null, time: null, reminderOffsetMinutes: 60 }).actions.length, 0)
})
test('«acuérdate de que…» se puede guardar como algo que Focus recuerda', () => {
  const message = 'acuérdate de que los jueves no puedo antes de las 10 porque llevo a mi hermano al colegio'
  const out = validateNovaPlan({ payload: { ...wirePlan([wireAction({ type: 'save_memory', title: 'Jueves', sourceText: message, dateISO: null, time: null, memoryKey: 'jueves', memoryValue: 'Los jueves no puede antes de las 10.', memoryCategory: 'schedulingRule' })]), mode: 'proposal' }, userMessage: message, dateContext: at(NOW) })
  assert.equal(out.proposed_actions[0]?.type, 'save_memory', JSON.stringify(out.validation))
})
test('«antes a las 6» queda justo antes de lo anterior, no de madrugada', () => {
  const run = (first, firstTime, clause, title) => times(create(`mañana ${first} a las 9, ${clause}`, [[title, D.man, '06:00', clause], [first, D.man, firstTime, `mañana ${first} a las 9`]]))
  assert.deepEqual(run('cumple de la Cata', '21:00', 'antes a las 6 paso a la u', 'Pasar a la U'), ['22 18:00', '22 21:00'])
  assert.deepEqual(run('dentista', '09:00', 'antes a las 6 paso a la u', 'Pasar a la U'), ['22 06:00', '22 09:00'])
  assert.deepEqual(run('cumple de la Cata', '21:00', 'antes a las 6 de la mañana paso a la u', 'Pasar a la U'), ['22 06:00', '22 21:00'])
})
test('si el modelo cambia la hora dicha en una lista, se rechaza y se reintenta', () => {
  const message = 'en 1 hora más busco a mi hermano y dsp como a las 12 me junto con los cabros'
  const run = time => create(message, [['Buscar a mi hermano', D.hoy, '22:22', 'en 1 hora más busco a mi hermano'], ['Juntarme con los cabros', time < '06' ? D.man : D.hoy, time, 'dsp como a las 12 me junto con los cabros']])
  assert.ok(run('23:22').validation.issues.includes('explicit_time_conflict'))
  assert.equal(run('00:00').validation.ok, true)
  // Formas de decir la hora que la mueven: aquí no se opina.
  for (const [said, time] of [['a las 8 y diez', '08:10'], ['a las 8 menos cuarto', '07:45'], ['a las ocho treinta', '08:30'], ['a las 8 30', '08:30'], ['media hora antes de las 9', '08:30'], ['a las 8 y 20', '08:20'], ['a las veinte', '20:00']]) {
    const out = create(`mañana ${said} dentista y a las 11 reunión`, [['Dentista', D.man, time, `mañana ${said} dentista`], ['Reunión', D.man, '11:00', 'a las 11 reunión']])
    assert.ok(!out.validation.issues.includes('explicit_time_conflict'), said)
  }
})
test('una abreviatura no autoriza actividades que nadie nombró', () => {
  for (const title of ['Concierto', 'Paracaidismo', 'TV', 'Ir a la U', 'Ir a']) {
    const out = create('mañana a las 9 dentista con Ana para la muela', [[title, D.man, '09:00', 'mañana a las 9 dentista']])
    assert.ok(out.validation.issues.includes('unrequested_creation'), title)
  }
})
test('una hora sin AM/PM entre otras dos sigue el orden en que se dijo', () => {
  const message = 'mañana a cuarto para las 8 gimnasio, a las 20 para las 10 reunión con Juan y a las 12:30 almuerzo'
  assert.deepEqual(times(create(message, [['Gimnasio', D.man, '07:45', 'mañana a cuarto para las 8 gimnasio'], ['Reunión con Juan', D.man, '21:40', 'a las 20 para las 10 reunión con Juan'], ['Almuerzo', D.man, '12:30', 'a las 12:30 almuerzo']])), ['22 07:45', '22 09:40', '22 12:30'])
  // Lo dicho manda: con «de la noche», 24 horas o un plan nocturno no se toca.
  for (const [middle, title, time] of [['a las 9 de la noche reunión', 'Reunión', '21:00'], ['a las 21:40 reunión', 'Reunión', '21:40'], ['a las 9 cena con Ana', 'Cena con Ana', '21:00']]) {
    const out = create(`mañana a las 8 gimnasio, ${middle} y a las 12:30 almuerzo`, [['Gimnasio', D.man, '08:00', 'mañana a las 8 gimnasio'], [title, D.man, time, middle], ['Almuerzo', D.man, '12:30', 'a las 12:30 almuerzo']])
    assert.deepEqual(times(out), ['22 08:00', `22 ${time}`, '22 12:30'], middle)
  }
})

// —— Petición completa, con los dos intentos ——
const database = () => ({ async rpc(name) {
  return { data: { focus_ai_admit: { status: 'admitted', lease_id: 'l', budget_level: 'normal' }, focus_ai_begin_attempt: { status: 'started', budget_level: 'normal' },
    focus_ai_settle_attempt: { status: 'settled' }, focus_ai_consume: { status: 'ok' }, focus_ai_finish: { status: 'completed' } }[name] }
} })
async function invoke([message, now], answers) {
  const saved = process.env.OPENAI_API_KEY; process.env.OPENAI_API_KEY = 'offline-test'; const seen = []
  try {
    const { body } = sanitizeNovaRequest({ message, clientNow: now, clientTimezone: TZ })
    const out = await executeNovaRequest({ admin: database(), userId: 'u', requestId: 'r', body, plan: 'free', track: async () => ({ ok: true }),
      callProviders: { openai: async args => { seen.push(args); const plan = answers[seen.length - 1]
        if (plan instanceof Error) throw plan
        return { status: 'completed', output_text: JSON.stringify(plan), usage: { input_tokens: 3000, output_tokens: 700, input_tokens_details: { cached_tokens: 0, cache_write_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } } } } } })
    return { out, seen }
  } finally { if (saved === undefined) delete process.env.OPENAI_API_KEY; else process.env.OPENAI_API_KEY = saved }
}
const full = item => wirePlan(item[2].map(part => styles.literal(item[0], part)))
test('si el modelo olvida un evento, el segundo intento lo recupera razonando', async () => {
  const item = cases[1], { out, seen } = await invoke(item, [wirePlan([styles.literal(item[0], item[2][0])]), full(item)])
  assert.equal(seen.length, 2); assert.equal(seen[1].reasoningEffort, 'low'); assert.equal(out.body.actions.length, 2); assert.equal(out.body.follow_up_question, null)
})
test('si uno de cinco falla dos veces, se guardan cuatro y se pregunta solo por ese', async () => {
  const item = cases[9], plan = full(item); plan.actions[3] = { ...plan.actions[3], time: null }
  const { out, seen } = await invoke(item, [plan, plan])
  assert.equal(seen.length, 2); assert.equal(out.body.actions.length, 4)
  assert.equal(out.body.follow_up_question, 'Me faltó «Fútbol». ¿Qué día y a qué hora es?')
})
test('si faltan dos, pregunta por las dos con su nombre', async () => {
  const item = cases[9], plan = full(item)
  for (const index of [2, 3]) plan.actions[index] = { ...plan.actions[index], time: null }
  const { out } = await invoke(item, [plan, plan]), names = [2, 3].map(index => `«${plan.actions[index].title}»`)
  assert.equal(out.body.actions.length, 3)
  assert.equal(out.body.follow_up_question, `Me faltaron ${names.join(' y ')}. ¿Qué día y a qué hora son?`)
})
test('si el segundo intento se cae, no se pierde lo que ya estaba claro', async () => {
  const item = cases[1], { out } = await invoke(item, [wirePlan([styles.literal(item[0], item[2][0])]), Object.assign(new Error('x'), { status: 500 })])
  assert.equal(out.httpStatus, 200); assert.equal(out.body.actions.length, 1); assert.match(out.body.follow_up_question, /me faltó una/)
})
test('cinco eventos con la agenda llena conservan el segundo intento dentro del tope de costo', () => {
  const events = Array.from({ length: 40 }, (_, i) => ({ id: `e-${i}`, title: `Compromiso bastante largo ${i}`, time: '5:00 PM', date: D.man, section: 'evening', reminderOffsets: [10] }))
  const { body } = sanitizeNovaRequest({ message: cases[9][0], clientNow: NOW, clientTimezone: TZ, events })
  const routes = selectNovaRoutes(body).map((route, i) => prepareNovaRoute(body, at(NOW), { ...route, repairing: i > 0 }))
  // Lo que se aparta es el tope; el segundo parte si lo que costó de verdad el primero (aquí, el doble de lo normal) le deja lugar.
  assert.equal(routes.length, 2); assert.ok(reserveWithinCap(routes) <= 0.01); assert.ok(0.004 + reserveAttemptCost(routes[1]) <= 0.01)
})
test('con la agenda llena no se pierde la conversación abierta', async () => {
  const history = [{ role: 'user', content: 'tengo que ir al médico' }, { role: 'assistant', content: '¿Qué día y a qué hora tienes que ir al médico?' }, { role: 'user', content: 'el miércoles' }, { role: 'assistant', content: '¿A qué hora tienes que ir al médico el miércoles?' }]
  const message = 'a las 12 y avísame 30 minutos antes'
  const events = Array.from({ length: 40 }, (_, i) => ({ id: `e-${i}`, title: `Compromiso bastante largo ${i}`, time: '5:00 PM', date: D.man, section: 'evening', reminderOffsets: [10] }))
  const tasks = Array.from({ length: 30 }, (_, i) => ({ id: `t-${i}`, label: `Pendiente bastante largo ${i}`, priority: 'Media', category: 'hoy', done: false }))
  const { body } = sanitizeNovaRequest({ message, history, events, tasks, clientNow: NOW, clientTimezone: TZ })
  const route = prepareNovaRoute(body, at(NOW), selectNovaRoutes(body)[0])
  assert.equal(route.history.length, 4); assert.ok(route.inputTokens <= route.maxInputTokens)
  const saved = process.env.OPENAI_API_KEY; process.env.OPENAI_API_KEY = 'offline-test'
  try {
    const plan = wirePlan([event('Ir al médico', D.pas, '12:00', message, { reminderOffsetMinutes: 30 })])
    const out = await executeNovaRequest({ admin: database(), userId: 'u', requestId: 'r', body, plan: 'free', track: async () => ({ ok: true }),
      callProviders: { openai: async () => ({ status: 'completed', output_text: JSON.stringify(plan), usage: { input_tokens: 3000, output_tokens: 200, input_tokens_details: { cached_tokens: 0, cache_write_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } } }) } })
    assert.equal(out.body.actions[0]?.event.title, 'Ir al médico', JSON.stringify(out.body.validation))
  } finally { if (saved === undefined) delete process.env.OPENAI_API_KEY; else process.env.OPENAI_API_KEY = saved }
})
