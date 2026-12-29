// De qué semana habla y cuál de varias con el mismo nombre. Con la agenda llena, Focus se iba una semana más allá, o ponía en
// esta lo que era para la otra; y «borra el ensayo del sábado 16» preguntaba cuál. Los nombres son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { inWeekSaid, nextWeek, thisOneNote, weekNote } from '../api/_lib/weekSaid.js'

const HOY = '2026-12-28', NOW = Date.parse(`${HOY}T17:05:00-03:00`)
const chat = (...texts) => texts.map((content, index) => ({ role: index % 2 ? 'assistant' : 'user', content, at: NOW - (texts.length - index) * 40000 }))
const other = chat('quiero agendar la revisión técnica y el arriendo para la otra semana', '¿Qué día y a qué hora?')
const talk = (message, plan, extra = {}) => ask(message, plan, { clientNow: NOW, events: [], tasks: [], history: [], repeats: true, ...extra })
const event = (id, title, date, time = '5:00 PM') => ({ id, title, date, time })

test('la próxima semana empieza el lunes que viene, también si hoy es domingo o lunes', () => {
  assert.equal(nextWeek('2026-12-28').lunes, '2027-01-04'); assert.equal(nextWeek('2027-01-03').lunes, '2027-01-04'); assert.equal(nextWeek('2027-01-03').domingo, '2027-01-10')
})

test('el día que nombró cae en la semana que dijo', () => {
  const table = [
    ['2026-12-29', 'la revisión técnica el próximo martes en la mañana', 'la revisión técnica el próximo martes en la mañana, el arriendo el jueves', other, '2027-01-05'],
    ['2026-12-31', 'el arriendo el jueves', 'la revisión técnica el próximo martes en la mañana, el arriendo el jueves', other, '2027-01-07'],
    ['2027-01-13', 'el miércoles de la próxima semana', 'dentista el miércoles de la próxima semana', [], '2027-01-06'],
    ['2026-12-30', 'el miércoles de la próxima semana', 'dentista el miércoles de la próxima semana', [], '2027-01-06'],
    ['2026-12-29', 'reunión el próximo martes a las 5', 'reunión el próximo martes a las 5', [], '2027-01-05'],
    // Lo que es de esta semana, o ya trae su fecha, se queda.
    ['2026-12-31', 'el arriendo el jueves', 'el arriendo el jueves', [], '2026-12-31'],
    ['2026-12-31', 'el arriendo este jueves', 'el arriendo este jueves', other, '2026-12-31'],
    ['2026-12-31', 'el jueves dentista', 'el jueves dentista y la otra semana el lunes reunión', [], '2026-12-31'],
    ['2026-12-31', 'fiesta el jueves 31', 'fiesta el jueves 31', other, '2026-12-31'],
    ['2026-12-30', 'reunión el próximo miércoles a las 5', 'reunión el próximo miércoles a las 5', [], '2026-12-30'],
    ['2027-01-02', 'el sábado', 'el sábado', chat('el fin de semana que viene quiero salir', '¿Qué día?'), '2027-01-02'],
  ]
  for (const [date, phrase, message, history, expected] of table) assert.equal(inWeekSaid(date, phrase, { message, history, today: HOY }), expected, phrase)
})

test('lo guarda en esa semana aunque la IA se equivoque, y a la IA se le dicen las fechas', async () => {
  const text = 'dentista el miércoles de la próxima semana a las 4 de la tarde'
  const saved = await talk(text, wirePlan([wireAction({ type: 'create_event', title: 'Dentista', dateISO: '2027-01-13', time: '16:00', sourceText: text })]))
  assert.equal(saved.actions[0].event.date, '2027-01-06')
  const then = 'el arriendo el jueves', task = await talk(then, wirePlan([wireAction({ type: 'create_task', title: 'Pagar el arriendo', dateISO: '2026-12-31', time: null, sourceText: then })]), { history: other })
  assert.equal(task.actions[0]?.task.date, '2027-01-07')
  assert.match(weekNote('¿qué tengo el miércoles de la próxima semana?', [], HOY), /miercoles 2027-01-06/)
  assert.match(weekNote('reunión el próximo martes', [], HOY), /no es mañana: es 2027-01-05/)
  for (const plain of ['¿qué tengo el martes?', 'el fin de semana que viene voy a la playa', 'mañana tengo reunión', 'hola']) assert.equal(weekNote(plain, [], HOY), '', plain)
})

test('«la clase del jueves» es la de este jueves, y «el ensayo del sábado 16» es ese', async () => {
  const guitar = ['2026-12-29', '2026-12-31', '2027-01-05', '2027-01-07', '2027-01-14'].map((date, index) => event(`g-${index}`, 'Clase de guitarra', date, '7:00 PM'))
  const text = 'mueve la clase de guitarra del jueves a las 8 y media de la noche'
  const out = await talk(text, wirePlan([wireAction({ type: 'edit_event', title: '', targetEventId: 'g-1', time: '20:30', sourceText: text })]), { events: guitar })
  assert.deepEqual(out.actions.map(action => [action.id, action.updates.time]), [['g-1', '8:30 PM']])
  assert.match(thisOneNote(text, guitar, HOY), /g-1, 2026-12-31/)
  // «Los jueves» son todos, y con dos distintas el mismo día sí se pregunta.
  assert.equal(thisOneNote('la clase de guitarra de los jueves', guitar, HOY), '')
  assert.equal(thisOneNote('borra la reunión del jueves', [event('r-1', 'Reunión con Ana', '2026-12-31'), event('r-2', 'Reunión con Diego', '2026-12-31', '6:00 PM')], HOY), '')
  const band = [event('b-1', 'Ensayo de la banda', '2027-01-09'), event('b-2', 'Ensayo de la banda', '2027-01-16')]
  const gone = await talk('borra el ensayo de la banda del sábado 16', wirePlan([wireAction({ type: 'delete_event', targetEventId: 'b-2', sourceText: 'borra el ensayo de la banda del sábado 16' })], { mode: 'proposal' }), { events: band })
  assert.deepEqual(gone.proposed_actions.map(action => action.id), ['b-2'])
  // Sin decir cuál, se pregunta igual que siempre.
  const which = await talk('borra el ensayo de la banda', wirePlan([wireAction({ type: 'delete_event', targetEventId: 'b-1', sourceText: 'borra el ensayo de la banda' })], { mode: 'proposal' }), { events: band })
  assert.equal(which.proposed_actions.length, 0); assert.match(which.reply, /\?$/)
})

test('«este jueves no voy a guitarra, bórrala» se confirma aunque la IA lo lea como descartar una propuesta', async () => {
  const guitar = ['2026-12-29', '2026-12-31', '2027-01-07'].map((date, index) => event(`g-${index}`, 'Clase de guitarra', date, '7:00 PM')), discards = wirePlan([], { mode: 'proposal_discard' })
  const out = await talk('este jueves no voy a guitarra, bórrala', discards, { events: guitar })
  assert.equal(out.mode, 'proposal'); assert.deepEqual(out.proposed_actions.map(action => [action.type, action.id]), [['delete_event', 'g-1']])
  // Sin nada que calce, o con dos distintas, no se inventa cuál.
  for (const events of [[], [event('r-1', 'Reunión con Ana', '2026-12-31'), event('r-2', 'Reunión con Diego', '2026-12-31', '6:00 PM')]]) assert.equal((await talk('la reunión del jueves bórrala', discards, { events })).proposed_actions.length, 0)
})
