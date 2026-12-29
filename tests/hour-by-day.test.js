// La hora dicha justo después del día y sin «a las», y los días dichos sin comas, como llega un dictado. «Yoga lunes, miércoles y viernes
// 7 de la tarde» perdía el viernes: «viernes 7» se leía como una fecha. La IA recibe el mensaje tal como se escribió.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { wholeHours } from '../api/_lib/wholeHours.js'
import { otherDays } from '../api/_lib/repeats.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), HOY = '2026-12-29', MIERCOLES = '2026-12-30', JUEVES = '2026-12-31', VIERNES = '2027-01-01'
const plus = (date, days) => new Date(Date.parse(`${date}T12:00:00Z`) + days * 864e5).toISOString().slice(0, 10)
const daily = Array.from({ length: 14 }, (_, i) => ({ id: `y${i}`, title: 'Yoga', date: plus(HOY, i), time: '7:00 PM', section: 'evening', repeats: 'todos los días, hasta que me digas que pare' }))
const saved = [['user', 'yoga todos los días a las 7'], ['assistant', 'Listo. Te dejé «Yoga» todos los días a las 19:00, hasta que me digas que pare.']]
async function say(message, plan, { events = [], history = [], ...extra } = {}) {
  const out = await ask(message, wirePlan(plan.map(action => wireAction({ sourceText: message, title: '', durationMinutes: 0, ...action })), { userConfirmationText: 'Listo.' }), { clientNow, events, tasks: [], history: history.map(([role, content], i) => ({ role, content, at: clientNow - (history.length - i) * 40000 })), repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 122, ...extra })
  return { ...out, text: `«${message}»: ${JSON.stringify([out.actions, out.proposed_actions, out.reply, out.follow_up_question])}` }
}
const create = (dateISO, time, rest = {}) => ({ type: 'create_event', title: 'Yoga', dateISO, time, ...rest }), edit = (rest = {}) => ({ type: 'edit_event', targetEventId: 'y0', ...rest })
const days = action => action?.recurrence?.pattern === 'weekdays' ? [1, 2, 3, 4, 5] : action?.recurrence?.weekdays

test('se lee la hora entera, y ni una fecha ni una duración pasan a ser una hora', () => {
  for (const [said, read] of [['yoga lunes, miércoles y viernes 7 de la tarde', 'yoga lunes, miércoles y viernes a las 7 de la tarde'], ['martes y jueves 19:00', 'martes y jueves a las 19:00'], ['dentista el 4 20 horas', 'dentista el 4 a las 20 horas'], ['hoy 1 pm', 'hoy a la 1 pm'],
    ['viernes 5 a 6 de la tarde', 'viernes de 5 a 6 de la tarde'], ['martes y jueves 17 a 18', 'martes y jueves de 17 a 18'], ['los martes y jueves 7', 'los martes y jueves a las 7'], ['el lunes 4 19:00', 'el lunes 4 a las 19:00'], ['domingo 8 p.m. cena', 'domingo a las 8 p.m. cena']]) assert.equal(wholeHours(said), read)
  for (const said of ['el viernes 7', 'el viernes 1 a las 5 pm', 'mañana 2 horas de estudio', 'el viernes 7 y media hora antes avísame', 'los martes 2 horas', 'los lunes 3 veces', 'lunes 4 a viernes 8', 'del lunes 4 al 8 de enero', 'el lunes 4 personas a las 5', 'los martes y jueves de 8 a 10', 'un vuelo de 20 horas', 'el martes 7 de enero'])
    assert.equal(wholeHours(said, ['20:00']), said)
  // «Yoga 19h» es una hora si el plan la trae.
  assert.equal(wholeHours('yoga 19h', ['19:00']), 'yoga a las 19h'); assert.equal(wholeHours('yoga 19h'), 'yoga 19h')
})
test('la hora pegada al último día no se lo lleva: lunes, miércoles y viernes son tres', async () => {
  for (const [list, own, first] of [['lunes, miércoles y viernes', [1, 3, 5], MIERCOLES], ['lunes miércoles y viernes', [1, 3, 5], MIERCOLES], ['martes y jueves', [2, 4], HOY], ['los viernes', [5], VIERNES], ['de lunes a viernes', [1, 2, 3, 4, 5], MIERCOLES]])
    for (const [hour, time] of [['7 de la tarde', '19:00'], ['7 pm', '19:00'], ['19:00', '19:00'], ['19 hrs', '19:00'], ['19h', '19:00'], ['7 y media de la tarde', '19:30'], ['20 horas', '20:00'], ['12 del día', '12:00'], ['5 a 6 de la tarde', '17:00']])
      for (const message of [`yoga ${list} ${hour}`, `${list} yoga ${hour}`]) {
        const out = await say(message, [create(first, time, hour.includes(' a ') ? { durationMinutes: 60 } : {})])
        assert.deepEqual([out.actions.length, out.actions[0]?.type, days(out.actions[0]), out.calls], [1, 'add_recurring_event', own, 1], out.text)
      }
})
test('una sola fecha con la hora al lado, al anotar y al mover; y la IA lee lo que se escribió', async () => {
  for (const hour of ['19h', '20 horas', '7 de la tarde', '19:00']) {
    const time = hour === '20 horas' ? '20:00' : '19:00', message = `dentista el 4 ${hour}`, out = await say(message, [create('2027-01-04', time, { title: 'Dentista' })])
    assert.deepEqual(out.actions.map(action => [action.event.date, action.event.time]), [['2027-01-04', time === '20:00' ? '8:00 PM' : '7:00 PM']], out.text)
    assert.equal(out.sent.message, message)
    const moved = await say(`pasa el dentista al 4 ${hour}`, [{ type: 'edit_event', targetEventId: 'den', dateISO: '2027-01-04', time }], { events: [{ id: 'den', title: 'Dentista', date: JUEVES, time: '3:15 PM', section: 'focus' }] })
    assert.equal(moved.actions[0]?.updates.date, '2027-01-04', moved.text)
  }
})
test('los días dichos sin comas valen todos, al crear, al cambiar y al corregir', async () => {
  for (const [list, own] of [['lunes miércoles y viernes', [1, 3, 5]], ['lunes martes y jueves', [1, 2, 4]], ['martes jueves y sábado', [2, 4, 6]]]) {
    for (const message of [`el yoga ahora es los ${list}`, `el yoga va a ser ${list}`]) { const out = await say(message, [edit()], { events: daily }); assert.deepEqual(days(out.actions[0]), own, out.text) }
    for (const message of [`solo ${list}`, `son ${list}`, `mejor los ${list}`]) { const out = await say(message, [edit()], { events: daily, history: saved, discussedEventIds: ['y0'] }); assert.deepEqual([days(out.actions[0]), out.calls], [own, 1], out.text) }
    const answer = await say(list, [edit()], { events: daily, discussedEventIds: ['y0'], history: [...saved, ['user', 'no todos los días'], ['assistant', '¿Qué días dejo «Yoga»?']] })
    assert.deepEqual([days(answer.actions[0]), answer.calls], [own, 1], answer.text)
  }
})
test('«¿Qué días dejo «Yoga»?» se contesta como sea', async () => {
  const history = [...saved, ['user', 'no todos los días'], ['assistant', '¿Qué días dejo «Yoga»?']]
  for (const [own, phrases] of [[[1, 3], ['lunes y miércoles', 'los lunes y miércoles', 'mmm lunes y miércoles', 'lunes, miércoles']], [[1], ['lunes', 'el lunes']], [[1, 2, 3, 4, 5], ['de lunes a viernes', 'entre semana', 'los fines de semana no', 'todos menos los fines de semana']], [[1, 2, 3, 4, 5, 6], ['todos los días menos los domingos', 'menos los domingos']]])
    for (const message of phrases) for (const plan of [[edit()], [edit({ dateISO: MIERCOLES })], [create(MIERCOLES, '19:00')]]) {
      const out = await say(message, plan, { events: daily, discussedEventIds: ['y0'], history })
      assert.deepEqual([out.actions.length, out.actions[0]?.scope, days(out.actions[0]), out.calls], [1, 'series', own, 1], out.text)
    }
  // Con otra hora, es la misma y no una segunda al lado.
  for (const plan of [[edit({ time: '20:00' })], [create(MIERCOLES, '20:00')]]) {
    const out = await say('lunes y miércoles a las 8', plan, { events: daily, discussedEventIds: ['y0'], history })
    assert.deepEqual(out.actions.map(action => [action.type, action.updates?.time, days(action)]), [['edit_event', '8:00 PM', [1, 3]]], out.text)
  }
})
test('días seguidos: son esas fechas, y no se pierde ninguna si la IA manda una sola', async () => {
  for (const plan of [[create(JUEVES, '19:00')], [create(JUEVES, '19:00'), create(VIERNES, '19:00')]]) {
    const out = await say('yoga jueves y viernes a las 7 de la tarde', plan)
    assert.deepEqual(out.actions.map(action => [action.type, action.event.date]), [['add_event', JUEVES], ['add_event', VIERNES]], out.text)
  }
  for (const message of ['pasa el yoga a jueves y viernes', 'el yoga ahora es jueves y viernes']) { const out = await say(message, [edit()], { events: daily }); assert.deepEqual([days(out.actions[0]), out.calls], [[4, 5], 1], out.text) }
  // Esos dos días eran de otra cosa.
  const yoga = { title: 'Yoga', dateISO: JUEVES }
  for (const text of ['el jueves y viernes no trabajo, así que yoga el jueves a las 10', 'reunión jueves o viernes a las 5', 'entre jueves y viernes a las 5 yoga', 'jueves y viernes libre, yoga el jueves a las 10']) assert.deepEqual(otherDays(text, yoga), [], text)
  assert.deepEqual(otherDays('dentista y yoga, jueves y viernes a las 5', yoga, [VIERNES]), []); assert.deepEqual(otherDays('yoga jueves y viernes a las 5', yoga), [VIERNES])
})
