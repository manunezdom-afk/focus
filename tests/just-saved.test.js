// Lo que se corrige apenas Focus dejó algo repitiéndose, y cambiar la hora de algunos días de una rutina. «Solo lunes y miércoles» son esos
// días; «solo este martes», una fecha; «son 10 días», cuánto dura. La IA lo escribe de varias formas: tiene que quedar igual con todas.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { withFirst } from '../api/_lib/saidDay.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), HOY = '2026-12-29', MANANA = '2026-12-30', JUEVES = '2026-12-31', VIERNES = '2027-01-01'
const plus = (date, days) => new Date(Date.parse(`${date}T12:00:00Z`) + days * 864e5).toISOString().slice(0, 10)
const series = (title, dates, time, repeats, rest = {}) => dates.map((date, i) => ({ id: `y${i}`, title, date, time, section: 'evening', repeats: `${repeats}, hasta que me digas que pare`, ...rest }))
const both = series('Yoga', [0, 2, 7, 9, 14, 16, 21, 23].map(n => plus(HOY, n)), '7:00 PM', 'los martes y jueves'), daily = series('Tomar la vitamina', Array.from({ length: 14 }, (_, i) => plus(MANANA, i)), '9:00 AM', 'todos los días', { reminder: true, reminderOffsets: [0] })
const savedBoth = [['user', 'yoga los martes y jueves a las 7'], ['assistant', 'Listo. Te dejé «Yoga» los martes y jueves a las 19:00, hasta que me digas que pare.']]
const savedDaily = [['user', 'recuérdame la vitamina todos los días a las 9'], ['assistant', 'Listo. Te dejé «Tomar la vitamina» todos los días a las 09:00, hasta que me digas que pare.']]
const edit = (id, rest = {}) => ({ type: 'edit_event', targetEventId: id, ...rest }), drop = id => ({ type: 'delete_event', targetEventId: id })
async function say(message, plan, events, history = [], extra = {}) {
  const out = await ask(message, wirePlan(plan.map(action => wireAction({ sourceText: message, title: '', durationMinutes: 0, ...action })), { userConfirmationText: 'Listo.' }), { clientNow, events, tasks: [], history: history.map(([role, content], i) => ({ role, content, at: clientNow - (history.length - i) * 40000 })), repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 122, ...extra })
  return { ...out, all: [...out.actions, ...out.proposed_actions], text: `«${message}»: ${JSON.stringify([out.actions, out.proposed_actions, out.reply, out.follow_up_question])}` }
}
const rule = out => { const last = out.all.at(-1); return [last?.type, last?.scope, last?.recurrence?.pattern === 'weekdays' ? [1, 2, 3, 4, 5] : last?.recurrence?.weekdays || (last?.recurrence ? `${last.recurrence.pattern} ${last.recurrence.interval}` : null), last?.until || null] }

test('corrige los días, cuánto dura o cuáles, de lo recién guardado', async () => {
  const cases = [
    [both, savedBoth, [['solo martes', 'martes nomás', 'solo los martes', 'los jueves no', 'menos los jueves', 'no los jueves'], [2], null]],
    [both, savedBoth, [['no es los jueves, es los viernes', 'no los jueves, los viernes', 'solo martes y viernes'], [2, 5], null]],
    [both, savedBoth, [['solo este martes', 'solo hoy', 'que no se repita'], null, HOY]],
    [both, savedBoth, [['solo esta semana', 'son solo dos clases', 'no se repite, es solo hoy y el jueves'], null, JUEVES]],
    [daily, savedDaily, [['no todos los días, solo lunes y miércoles', 'solo lunes y miércoles', 'son lunes y miércoles'], [1, 3], null]],
    [daily, savedDaily, [['menos los domingos', 'los domingos no', 'que no se repita los domingos'], [1, 2, 3, 4, 5, 6], null]],
    [daily, savedDaily, [['solo de lunes a viernes', 'solo los días de semana', 'los fines de semana no'], [1, 2, 3, 4, 5], null]],
    [daily, savedDaily, [['no todos los días, día por medio', 'mejor día por medio'], 'days 2', null]],
    [daily, savedDaily, [['solo 10 días', 'son 10 días', 'por 10 días'], null, '2027-01-08']],
    [daily, savedDaily, [['solo mañana', 'una sola vez', 'no todos los días, solo mañana'], null, MANANA]]]
  for (const [events, history, [phrases, days, until]] of cases) for (const phrase of phrases) for (const plan of [[edit('y0')], [edit('y1')], [drop('y1')], [drop('y1'), drop('y2'), drop('y3')], [edit('y0'), drop('y1')]]) {
    const out = await say(phrase, plan, events, history)
    assert.equal(out.actions.length, 1, out.text); assert.equal(out.calls, 1, out.text)
    assert.deepEqual(rule(out), ['edit_event', 'series', days, until], out.text)
  }
})
test('«solo este jueves» saca el martes de antes, y se revisa; «no todos los días» pregunta cuáles', async () => {
  const one = await say('solo este jueves', [edit('y1')], both, savedBoth)
  assert.deepEqual(one.proposed_actions.map(action => [action.type, action.id, action.until]), [['delete_event', 'y0', undefined], ['edit_event', 'y1', JUEVES]], one.text)
  assert.equal(one.follow_up_question, 'Así queda solo el del jueves 31.')
  const which = await say('no todos los días', [edit('y0')], daily, savedDaily)
  assert.deepEqual([which.all.length, which.reply], [0, '¿Qué días dejo «Tomar la vitamina»?'], which.text)
  const days = await say('lunes y miércoles', [edit('y0')], daily, [...savedDaily, ['user', 'no todos los días'], ['assistant', which.reply]])
  assert.deepEqual(rule(days), ['edit_event', 'series', [1, 3], null], days.text)
})
test('de una rutina que ya existía, «solo este martes» no termina las demás', async () => {
  // «Listo. «Yoga» queda…» es un cambio a lo de siempre, y no algo que se acaba de crear.
  const out = await say('solo este martes', [edit('y0')], both, [['user', 'cambia el yoga a las 8'], ['assistant', 'Listo. «Yoga» queda los martes y jueves a las 20:00, hasta que me digas que pare.']])
  assert.ok(!out.all.some(action => action.until || action.type === 'delete_event'), out.text)
})
test('cambiar la hora de algunos días: los demás siguen, y se dice', async () => {
  const cases = [['la vitamina de lunes a viernes a las 8', [1, 2, 3, 4, 5], 'Los sábados y domingos siguen a las 09:00.'], ['la vitamina los días de semana a las 8', [1, 2, 3, 4, 5], 'Los sábados y domingos siguen a las 09:00.'], ['de lunes a viernes la vitamina a las 8', [1, 2, 3, 4, 5], 'Los sábados y domingos siguen a las 09:00.'],
    ['la vitamina menos los domingos a las 8', [1, 2, 3, 4, 5, 6], 'Los domingos siguen a las 09:00.'], ['la vitamina a las 8, menos los domingos', [1, 2, 3, 4, 5, 6], 'Los domingos siguen a las 09:00.'], ['la vitamina martes y jueves a las 8', [2, 4], 'Los demás días siguen a las 09:00.']]
  for (const [message, days, rest] of cases) {
    const out = await say(message, [edit('y0', { time: '08:00' })], daily)
    assert.deepEqual(out.actions.map(action => [action.scope, action.weekdays, action.updates.time]), [['series', days, '8:00 AM']], out.text)
    assert.equal(out.follow_up_question, rest, out.text)
  }
  // «Todos los días menos los domingos» es la regla entera, y «el fin de semana», el que viene.
  const whole = await say('la vitamina todos los días a las 8 menos los domingos', [edit('y0', { time: '08:00' })], daily)
  assert.deepEqual(whole.actions.map(action => [action.recurrence?.weekdays, action.updates.time]), [[[1, 2, 3, 4, 5, 6], '8:00 AM']], whole.text)
  const weekend = await say('la vitamina el fin de semana a las 10', [edit('y0', { time: '10:00' })], daily)
  assert.deepEqual(weekend.actions.map(action => [action.id, action.updates.time]), [['y3', '10:00 AM'], ['y4', '10:00 AM']], weekend.text)
})
test('«al primero», «para año nuevo» y «en dos horas» también dicen cuándo', async () => {
  const events = [{ id: 'yog', title: 'Yoga', date: JUEVES, time: '6:00 PM', section: 'evening' }, { id: 'lla', title: 'Llamar a Leo', date: MANANA, time: '5:00 PM', section: 'focus', reminder: true, reminderOffsets: [0] }]
  for (const message of ['mueve el yoga al primero', 'el yoga es el primero', 'pásame el yoga al 1ro', 'mueve el yoga al uno', 'el yoga para año nuevo']) {
    const out = await say(message, [edit('yog', { dateISO: VIERNES })], events)
    assert.deepEqual(out.actions.map(action => [action.id, action.updates]), [['yog', { date: VIERNES }]], out.text)
  }
  const soon = await say('lo de Leo, mejor en dos horas', [edit('lla', { dateISO: HOY, time: '12:30' })], events)
  assert.deepEqual(soon.actions.map(action => action.updates), [{ date: HOY, time: '12:30 PM' }], soon.text)
  assert.equal(withFirst('avísame el primero que llegue'), 'avísame el primero que llegue'); assert.equal(withFirst('del primero de marzo'), 'del 1 de marzo')
})
test('corregir la rutina y pedir otra cosa: cada una con lo suyo', async () => {
  const weekly = series('Cerámica', [0, 7, 14, 21].map(n => plus(HOY, n)), '9:00 PM', 'todos los martes'), dentist = { id: 'den', title: 'Dentista', date: '2027-01-05', time: '10:00 AM', section: 'focus' }
  const history = [['user', 'cerámica los martes a las 9 de la noche'], ['assistant', 'Listo. Te dejé «Cerámica» todos los martes a las 21:00, hasta que me digas que pare.']]
  for (const whole of [false, true]) for (const [first, days, until] of [['son los martes y jueves', [2, 4], null], ['mejor los jueves', [4], null], ['solo este martes', null, HOY]]) {
    // «Llamar a mi hermana» quedaba todos los martes y jueves.
    const call = 'recuérdame a las 6 llamar a mi hermana', message = `${first}, y ${call}`, out = await say(message, [{ ...edit('y0'), sourceText: whole ? message : first }, { type: 'create_reminder', title: 'Llamar a mi hermana', dateISO: HOY, time: '18:00', sourceText: whole ? message : call }], [...weekly, dentist], history)
    assert.deepEqual(rule({ all: [out.actions[0]] }), ['edit_event', 'series', days, until], out.text)
    assert.deepEqual([out.actions[1]?.type, out.actions[1]?.event?.date, out.actions[1]?.event?.time], ['add_event', HOY, '6:00 PM'], out.text)
    const move = 'posterga el dentista una semana', text = `${first}, y ${move}`, moved = await say(text, [{ ...edit('y0'), sourceText: whole ? text : first }, { ...edit('den', { dateISO: '2027-01-12' }), sourceText: whole ? text : move }], [...weekly, dentist], history)
    assert.deepEqual(moved.actions[1]?.updates, { date: '2027-01-12' }, moved.text)
  }
})
