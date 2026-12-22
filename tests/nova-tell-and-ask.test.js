// Contar una actividad y preguntar algo en el mismo mensaje: se anota y se contesta.
// Repetir algo que ya está guardado no lo guarda dos veces.
import test from 'node:test'
import assert from 'node:assert/strict'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { ask, days } from './helpers/novaPerfect.js'
import { toldButUnsaved } from '../api/_lib/novaContract.js'
import { buildDateContext } from '../api/_lib/dateContext.js'

const context = buildDateContext(Date.parse('2026-12-22T19:40:00Z'), 'America/Santiago')
const agenda = [{ id: 'e-dentista', title: 'Dentista', date: days.mañana, time: '4:30 PM' }, { id: 'e-reunion', title: 'Reunión con Pedro', date: days.jueves, time: '10:00 AM' }]
const event = (title, dateISO, time, sourceText, extra) => wireAction({ type: 'create_event', title, dateISO, time, sourceText, ...extra })
const talk = text => ({ mode: 'chat_only', actions: [], needsClarification: false, clarificationQuestion: null, userConfirmationText: text })

test('sabe cuándo contó algo que no está en la agenda', () => {
  for (const message of ['mañana tengo reunión con el profe a las 11, ¿qué debería llevar preparado?', 'mañana tengo reunión con el profe a las 11 qué debería llevar preparado',
    'el viernes a las 9 tengo prueba de cálculo, ¿cómo me organizo?', 'el sábado a las 9 de la noche es el cumpleaños de mi mamá, ¿qué le regalo?',
    'pasado mañana a las 6 de la mañana sale mi vuelo, ¿a qué hora me levanto?', 'en 2 horas tengo examen, ¿qué como?']) assert.equal(toldButUnsaved(message, agenda, context), true, message)
  for (const message of ['¿qué tengo mañana a las 11?', 'qué tengo mañana a las 11', '¿puedo ir al banco mañana a las 11 o tengo algo?', 'mañana tengo dentista a las 4 y media, ¿qué llevo?',
    'si mañana a las 5 llueve, ¿qué hago?', 'quizás el viernes a las 8 salga con unos amigos, ¿qué opinas?', '¿la reunión con Pedro del jueves a las 10 sigue en pie?',
    'ayer a las 9 tuve prueba, ¿cómo crees que me fue?', 'hola, ¿cómo estás?']) assert.equal(toldButUnsaved(message, agenda, context), false, message)
})
test('si contesta sin anotar lo que le contaron, lo piensa otra vez', async () => {
  const message = 'el sábado a las 9 de la noche es el cumpleaños de mi mamá, ¿qué le regalo?', idea = 'Regálale una cena juntos y una carta escrita por ti.'
  const saved = wirePlan([event('Cumpleaños de mi mamá', days.sábado, '21:00', 'el sábado a las 9 de la noche es el cumpleaños de mi mamá')], { userConfirmationText: idea })
  const out = await ask(message, [talk('Para el cumpleaños, una cena juntos.'), saved], { events: agenda })
  assert.equal(out.calls, 2)
  assert.deepEqual(out.actions.map(action => [action.event.title, action.event.date, action.event.time]), [['Cumpleaños de mi mamá', days.sábado, '9:00 PM']])
  assert.equal(out.follow_up_question, idea)
})
test('si insiste en solo contestar, la respuesta no se pierde', async () => {
  const out = await ask('hoy a las 8 tengo una cita, ¿qué me pongo?', talk('Ponte algo cómodo y arreglado.'), { events: agenda })
  assert.equal(out.mode, 'chat_only', JSON.stringify(out))
  assert.equal(out.reply, 'Ponte algo cómodo y arreglado.')
})
test('repetir algo guardado contesta y no lo guarda dos veces', async () => {
  const message = 'mañana tengo dentista a las 4 y media, ¿qué llevo?', plan = text => wirePlan([event('Dentista', days.mañana, '16:30', 'mañana tengo dentista a las 4 y media')], { userConfirmationText: text })
  const out = await ask(message, plan('Lleva tus exámenes recientes.'), { events: agenda })
  assert.equal(out.calls, 1)
  assert.deepEqual([out.mode, out.actions, out.proposed_actions, out.reply], ['chat_only', [], [], 'Lleva tus exámenes recientes.'])
  const plain = await ask('mañana tengo dentista a las 4 y media', plan(''), { events: agenda })
  assert.deepEqual([plain.actions, plain.reply], [[], '«Dentista» ya está en tu agenda mañana a las 16:30.'])
})
test('lo nuevo se agrega a la actividad que ya está', async () => {
  for (const [extra, tail, updates] of [[{ alert: 'alarm' }, 'ponme alarma', { reminderOffsets: [0], alarm: true }], [{ reminderOffsetMinutes: 60 }, 'avísame 1 hora antes', { reminderOffsets: [60] }],
    [{ durationMinutes: 60 }, 'por una hora', { endTime: '5:30 PM' }]]) {
    const message = `mañana tengo dentista a las 4 y media, ${tail}`
    const out = await ask(message, wirePlan([event('Dentista', days.mañana, '16:30', message, extra)]), { events: agenda })
    assert.deepEqual(out.actions.map(action => [action.type, action.id, action.updates]), [['edit_event', 'e-dentista', updates]], JSON.stringify(out))
  }
})
test('en una lista, lo que ya estaba se dice y el resto se guarda', async () => {
  const message = 'mañana tengo dentista a las 4 y media y a las 7 fútbol'
  const out = await ask(message, wirePlan([event('Dentista', days.mañana, '16:30', 'mañana tengo dentista a las 4 y media'), event('Fútbol', days.mañana, '19:00', 'a las 7 fútbol')]), { events: agenda })
  assert.equal(out.mode, 'chat_with_action', JSON.stringify(out))
  assert.deepEqual(out.actions.map(action => action.event.title), ['Fútbol'])
  assert.equal(out.follow_up_question, '«Dentista» ya está en tu agenda mañana a las 16:30.')
})
test('la misma actividad a otra hora del mismo día sí se consulta', async () => {
  const message = 'mañana tengo dentista a las 6 de la tarde'
  const out = await ask(message, wirePlan([event('Dentista', days.mañana, '18:00', message)]), { events: agenda })
  assert.equal(out.mode, 'proposal')
  assert.match(out.reply, /Ya tienes «Dentista» ese día/)
})
test('una pura pregunta no anota nada por su cuenta', async () => {
  const message = '¿puedo ir al banco mañana a las 11 o tengo algo?'
  const out = await ask(message, [wirePlan([event('Ir al banco', days.mañana, '11:00', message)]), talk('Sí, a esa hora no tienes nada.')], { events: agenda })
  assert.deepEqual([out.calls, out.actions, out.reply], [2, [], 'Sí, a esa hora no tienes nada.'])
})
