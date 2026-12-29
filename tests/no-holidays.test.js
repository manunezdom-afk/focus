// «Los feriados no hay ensayo»: qué fechas de algo que se repite caen en feriado lo cuenta el servidor, y se dice que Focus no se
// los salta solo. La IA contestaba «quedan excluidos» sin cambiar nada, o apuntaba a la rutina entera. Todo es inventado.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { newOffHolidays, offHolidays, questionBesides, skipsHolidays, withoutFalseHoliday } from '../api/_lib/holidayAsk.js'

const HOY = '2026-12-28', clientNow = Date.parse('2026-12-28T17:05:00-03:00') // lunes
const context = { todayISO: HOY, tomorrow: '2026-12-29', tz: 'America/Santiago' }
const plus = days => new Date(Date.parse(`${HOY}T12:00:00Z`) + days * 864e5).toISOString().slice(0, 10)
const series = (id, title, days, repeats) => Array.from({ length: 98 }, (_, index) => plus(index)).filter(date => days.includes(new Date(`${date}T12:00:00Z`).getUTCDay())).slice(0, 14).map((date, index) => ({ id: `${id}${index}`, title, date, time: '6:00 PM', repeats }))
const yoga = series('y', 'Yoga', [5], 'todos los viernes'), rehearsals = series('e', 'Ensayo', [1, 3], 'los lunes y los miércoles')
const talk = (message, actions, events, text = '') => ask(message, wirePlan(actions, { userConfirmationText: text }), { clientNow, events, tasks: [], history: [], repeats: true, iosBuild: 121 })
const act = (type, sourceText, rest = {}) => wireAction({ type, title: '', targetEventId: null, targetTaskId: null, sourceText, ...rest })

test('cuándo pide que algo que se repite no sea en feriado', () => {
  for (const text of ['saca todos los feriados futuros de la repetición', 'que no se hagan en feriados', 'los feriados no hay ensayo', 'no tengo clases los feriados', 'inglés todos los lunes menos los feriados', 'cuando sea feriado no va la clase', '¿me puedes sacar los feriados de inglés?', 'yoga los viernes, excepto festivos']) assert.equal(skipsHolidays(text), true, text)
  for (const text of ['el lunes es feriado, saca la clase', '¿los feriados hay clases?', '¿qué feriados vienen?', 'trabajo los feriados también', '¿el viernes es feriado?', 'este viernes es feriado así que no hay reunión', '¿cuándo caen los feriados de abril?', 'ya, entonces no hay feriados que sacar por ahora']) assert.equal(skipsHolidays(text), false, text)
})

test('propone sacar justo las fechas que caen en feriado, y no la rutina entera', async () => {
  const text = 'los feriados no hay yoga'
  for (const [actions, said] of [[[act('delete_event', text, { targetEventId: 'y0' })], ''], [[act('edit_event', text, { targetEventId: 'y1' })], 'Los feriados quedan excluidos.'], [[], 'Listo, sin feriados.']]) {
    const out = await talk(text, actions, [...yoga, ...rehearsals], said)
    // El 1 de enero y el Viernes Santo.
    assert.deepEqual(out.proposed_actions.map(action => [action.type, yoga.find(event => event.id === action.id).date, action.scope]), [['delete_event', '2027-01-01', undefined], ['delete_event', '2027-03-26', undefined]])
    assert.match(out.follow_up_question, /^«Yoga» cae en feriado el viernes 1 \(Año Nuevo\) y el viernes 26 de marzo \(Viernes Santo\)\. Todavía no me salto los feriados por mi cuenta/)
  }
})

test('si ninguna cae en feriado lo dice, y hasta dónde miró', async () => {
  const out = await talk('saca todos los feriados del ensayo', [act('delete_event', 'saca todos los feriados del ensayo', { targetEventId: 'e0' })], rehearsals)
  assert.deepEqual([...out.actions, ...out.proposed_actions], []); assert.equal(out.mode, 'chat_only'); assert.match(out.reply, /^Ninguna de las próximas fechas de «Ensayo» cae en feriado: miré hasta el .+ Todavía no me salto los feriados por mi cuenta: cuando venga uno, dime «saca los feriados»\.$/)
})

test('con dos rutinas y sin decir cuál, decide la IA; una nueva «menos los feriados» se crea y se dice cuál cae', async () => {
  assert.equal(offHolidays('saca los feriados', { events: [...yoga, ...rehearsals], context }), null); assert.equal(offHolidays('saca los feriados', { talked: 'cambié el yoga de los viernes', events: [...yoga, ...rehearsals], context }).title, 'Yoga')
  assert.match(newOffHolidays('yoga todos los viernes menos los feriados', { pattern: 'weekly', weekdays: [5], startDate: '2027-01-01' }, { context }), /Quedó puesta también el viernes 1 \(Año Nuevo\)/)
  assert.match(newOffHolidays('yoga todos los martes menos los feriados', { pattern: 'weekly', weekdays: [2], startDate: '2026-12-29' }, { context }), /no hay ninguno que caiga ese día/); assert.equal(newOffHolidays('yoga todos los viernes', { pattern: 'weekly', weekdays: [5] }, { context }), null)
  const text = 'yoga todos los viernes a las 6 de la tarde menos los feriados', out = await talk(text, [act('create_event', text, { title: 'Yoga', dateISO: '2027-01-01', time: '18:00' })], [])
  assert.deepEqual(out.actions.map(action => [action.type, action.recurrence.weekdays]), [['add_recurring_event', [5]]]); assert.match(out.follow_up_question, /Quedó puesta también el viernes 1/)
})

test('lo demás que pide se sigue preguntando, y no se repite lo mismo dos veces', async () => {
  const text = 'necesito ajustar mis ensayos: que se salten los feriados, adelantar uno por Año Nuevo y agregar un ensayo extra', question = '¿Qué ensayo quieres adelantar por Año Nuevo, a qué día y hora, y cuándo quieres el ensayo extra? Además, ¿qué feriados debo excluir?'
  const out = await ask(text, wirePlan([], { mode: 'clarification', needsClarification: true, clarificationQuestion: question }), { clientNow, events: rehearsals, tasks: [], history: [], repeats: true, iosBuild: 121 })
  assert.match(out.reply, /^Ninguna de las próximas fechas de «Ensayo».+ ¿Qué ensayo quieres adelantar por Año Nuevo, a qué día y hora, y cuándo quieres el ensayo extra\?$/)
  assert.equal(questionBesides(text, '¿Qué feriados debo saltar, y para cuándo quieres el ensayo extra?'), '¿Para cuándo quieres el ensayo extra?'); assert.equal(questionBesides('los feriados no hay ensayo', '¿Quieres que elimine esas fechas?'), null)
  assert.equal(offHolidays('y sin feriados, ¿cómo quedan mis ensayos?', { told: out.reply, events: rehearsals, context }), null)
})

test('«el jueves 31 es feriado», y no lo es: no se dice, o se contesta con la fecha buena', () => {
  const said = (text, asked = false) => withoutFalseHoliday(text, { context, asked })
  assert.equal(said('El ensayo quedó. Ojo: el jueves 31 es feriado por Año Nuevo.'), 'El ensayo quedó.'); assert.equal(said('Sí, el jueves 31 es feriado por Año Nuevo.', true), 'No: el jueves 31 no es feriado; el feriado es el viernes 1 (Año Nuevo).')
  for (const text of ['Ojo: el viernes 1 es feriado por Año Nuevo.', 'El jueves 31 no es feriado, pero el viernes 1 sí.', 'El 31 de diciembre es feriado bancario.', '¿El jueves 31 es feriado para ti?']) assert.equal(said(text), text)
  // Sin la lista de su país no se corrige nada.
  assert.equal(withoutFalseHoliday('El jueves 31 es feriado.', { context: { ...context, tz: 'Asia/Tokyo' } }), 'El jueves 31 es feriado.')
})
