// Lo que se repite (build 92 en adelante): cada cuánto, desde cuándo y hasta cuándo. Sin un último
// día sigue siempre. La IA no se llama: aquí se mira qué entiende el servidor de lo que dijo la persona.
import test from 'node:test'
import assert from 'node:assert/strict'
import { repeatSaid, endSaid, firstDay, weekdaysOf, stopsForGood, saidRule } from '../api/_lib/repeats.js'
import { ask, days as D, events } from './helpers/novaPerfect.js'
import { wirePlan, wireAction } from './helpers/novaFixtures.js'

const said = (text, date = D.mañana) => { const rule = repeatSaid(text, date); return rule && [rule.pattern, rule.weekdays?.join('') ?? rule.monthDay ?? (rule.nth ? `${rule.nth}º${rule.weekday}` : ''), rule.interval || 1].join(' ').replace(/\s+/g, ' ') }

test('cada cuánto', () => {
  for (const [text, expected, date] of [
    ['todos los días a las 9 tomar la pastilla', 'daily 1'], ['recuérdame cada día a las 9 la pastilla', 'daily 1'], ['a diario a las 7 meditar', 'daily 1'],
    ['todas las noches a las 10 la pastilla', 'daily 1'], ['cada mañana a las 8 tender la cama', 'daily 1'], ['siempre a las 10 de la noche apagar el teléfono', 'daily 1'],
    ['¿me puedes recordar todos los días a las 9 tomar la pastilla?', 'daily 1'], ['todos los días de la semana a las 7', 'daily 1'],
    ['de lunes a viernes a las 7 entrenar', 'weekdays 1'], ['los días de semana a las 7', 'weekdays 1'], ['entre semana a las 7', 'weekdays 1'],
    ['de lunes a jueves a las 7 entrenar', 'weekly 1234 1'], ['de martes a sábado turno a las 8', 'weekly 23456 1'], ['de domingo a jueves', 'weekly 01234 1'],
    ['los martes y jueves inglés a las 6', 'weekly 24 1'], ['entreno los lunes, miércoles y viernes a las 7', 'weekly 135 1'], ['todos los lunes miércoles y viernes', 'weekly 135 1'],
    ['cada domingo almuerzo a la 1', 'weekly 0 1'], ['todos los sábados y domingos a las 10', 'weekly 06 1'], ['los fines de semana a las 10 correr', 'weekly 06 1'],
    ['reunión el lunes a las 10 todas las semanas', 'weekly 1 1', D.lunes], ['clase de piano semanal a las 5', 'weekly 3 1'], ['los días martes a las 9', 'weekly 2 1'],
    ['día por medio a las 8 regar', 'days 2'], ['cada 2 días regar a las 8', 'days 2'], ['un día sí y otro no a las 8', 'days 2'], ['cada tres días a las 9', 'days 3'],
    ['cada 15 días reunión a las 4', 'weekly 3 2'], ['semana por medio a las 4', 'weekly 3 2'], ['los martes cada dos semanas a las 4', 'weekly 2 2', D.martes], ['cada 3 semanas a las 4', 'weekly 3 3'],
    ['el 5 de cada mes a las 9 pagar el arriendo', 'monthly 5 1', '2027-01-05'], ['todos los meses a las 9', 'monthly 23 1'], ['el último día de cada mes a las 9', 'monthly 31 1', '2026-12-31'],
    ['el 31 de cada mes a las 9', 'monthly 31 1', '2026-12-30'], ['el primer lunes de cada mes a las 9', 'monthly 1º1 1', '2027-01-04'], ['el último viernes del mes a las 9', 'monthly -1º5 1'],
    ['cada 6 meses dentista a las 9', 'monthly 23 6'], ['todos los años a las 9', 'monthly 23 12'], ['cada 3 meses cambiar el filtro', 'monthly 23 3'],
    ['mañana a las 9 dentista', null], ['cada 8 horas el antibiótico', null], ['el lunes y el miércoles a las 7 gimnasio', null],
    ['¿qué puedo hacer todos los días para dormir mejor?', null],
  ]) assert.equal(said(text, date), expected, text)
})

test('hasta cuándo', () => {
  const end = (text, from = D.mañana) => { const e = endSaid(text, from, D.hoy); return e && (e.until || (e.count ? `x${e.count}` : Object.keys(e)[0])) }
  for (const [text, expected, from] of [
    ['todos los días a las 9 la pastilla', null], ['todos los días a las 9 para siempre', 'forever'], ['todos los días hasta que te diga', 'forever'], ['hasta nuevo aviso', 'forever'],
    ['todos los días por 10 días', '2027-01-01'], ['por diez días', '2027-01-01'], ['durante una semana', '2026-12-29'], ['durante 2 semanas', '2027-01-05'], ['por un mes', '2027-01-22'], ['los próximos 5 días', '2026-12-27'],
    ['por la próxima semana', '2026-12-29'], ['por 3 meses', '2027-03-22'],
    ['todos los días hasta el viernes', '2026-12-25'], ['hasta el 15 de enero', '2027-01-15'], ['hasta el viernes 15 de enero', '2027-01-15'], ['hasta el 15', '2027-01-15'], ['hasta el 31', '2026-12-31'],
    ['hasta el 15/1', '2027-01-15'], ['hasta el 3 de marzo de 2028', '2028-03-03'], ['hasta fin de mes', '2026-12-31'], ['hasta fin de año', '2026-12-31'], ['hasta marzo', '2027-03-31'], ['hasta fines de enero', '2027-01-31'],
    ['hasta navidad', '2026-12-25'], ['hasta año nuevo', '2026-12-31'], ['hasta el domingo', '2026-12-27'], ['hasta el viernes de la próxima semana', '2027-01-01'], ['hasta el domingo de la semana que viene', '2027-01-03'], ['hasta pasado mañana', '2026-12-24'], ['hasta el fin de semana', '2026-12-27'],
    ['trabajo de 9 hasta las 6 todos los días', null], ['de 9 hasta la una', null], ['hasta que termine el semestre', 'unclear'], ['hasta el 31 de febrero', 'unclear'],
    ['todos los días de esta semana', '2026-12-27'], ['todos los días de la semana', null], ['todos los días de enero', '2027-01-31', '2027-01-01'], ['durante enero', '2027-01-31', '2027-01-01'],
    ['los martes por 8 clases', 'x8'], ['solo 5 veces', 'x5'], ['pastilla 3 veces al día', null], ['todos los días, son 3 veces al día', null], ['por 30 minutos', null], ['todos los días tengo 3 clases', null],
    ['desde el 5 de enero todos los días', null],
  ]) assert.equal(end(text, from), expected, text)
})

test('desde cuándo: la próxima que toca, hoy si la hora no ha pasado', () => {
  const context = { todayISO: D.hoy, currentTime24: '10:09' }, first = (text, time, date) => firstDay(repeatSaid(text, date), { date, time, text, context })
  assert.equal(first('todos los días a las 9', '09:00', D.mañana), D.mañana)
  assert.equal(first('todos los días a las 22', '22:00', D.mañana), D.hoy)
  // La IA puso el martes que viene, pero antes hay un jueves.
  assert.equal(first('los martes y jueves a las 6', '18:00', D.martes), D.hoy)
  assert.equal(first('los martes y jueves a las 9', '09:00', D.martes), D.jueves)
  assert.equal(first('de lunes a viernes a las 7', '07:00', D.sábado), D.mañana)
  assert.equal(first('todos los días a las 9 desde el lunes', '09:00', D.lunes), D.lunes)
  assert.equal(first('desde ahora los martes y jueves a las 6', '18:00', D.jueves), D.hoy)
  assert.equal(first('de ahora en adelante todos los días a las 9', '09:00', D.lunes), D.mañana)
  assert.equal(first('el 5 de cada mes a las 9', '09:00', '2027-01-05'), '2027-01-05')
  assert.equal(first('el 31 de cada mes a las 9', '09:00', '2026-12-31'), '2026-12-31')
  assert.equal(first('el primer lunes de cada mes a las 9', '09:00', '2027-01-04'), '2027-01-04')
  assert.equal(first('semana por medio a las 4', '16:00', D.jueves), D.jueves)
})

test('los días que dice la app de algo que ya se repite', () => {
  assert.deepEqual(weekdaysOf('todos los días'), [0, 1, 2, 3, 4, 5, 6])
  assert.deepEqual(weekdaysOf('de lunes a viernes'), [1, 2, 3, 4, 5])
  assert.deepEqual(weekdaysOf('los martes y jueves'), [2, 4])
  assert.deepEqual(weekdaysOf('todos los sábados'), [6])
  assert.equal(weekdaysOf('el 5 de cada mes'), null)
  assert.equal(weekdaysOf('día por medio'), null)
})

test('terminarla del todo, o solo la de un día', () => {
  for (const text of ['ya no quiero que me recuerdes la pastilla', 'deja de avisarme de la pastilla', 'para de recordarme la pastilla', 'que pare la pastilla', 'no me recuerdes más la pastilla', 'nunca más me recuerdes la pastilla']) assert.equal(stopsForGood(text), true, text)
  for (const text of ['mañana no me recuerdes la pastilla', 'hoy ya no voy al gimnasio', 'borra la pastilla de mañana', 'esta semana ya no entreno']) assert.equal(stopsForGood(text), false, text)
})

// ——— El camino completo: la IA ya entendió y contestó; aquí se mira qué manda el servidor a la app.
const plus = (from, days) => new Date(Date.parse(`${from}T12:00:00Z`) + days * 864e5).toISOString().slice(0, 10)
const slug = title => title.normalize('NFD').replace(/[^a-z]/gi, '').toLowerCase()
/** Lo que manda la app de algo que se repite: las próximas fechas, cada una con «repeats». */
const series = (title, time, dates, repeats, extra = {}) => dates.map((date, index) => ({ id: `e-${slug(title)}-${index}`, title, date, time, repeats, ...extra }))
const next = (count, from = 1) => Array.from({ length: count }, (_, index) => plus(D.hoy, from + index))
const pill = series('Tomar la pastilla', '9:00 AM', next(12), 'todos los días')
const english = series('Inglés', '6:00 PM', [D.hoy, D.jueves, D.martes, plus(D.jueves, 7), plus(D.martes, 7)], 'los martes y jueves')
const work = series('Trabajo', '9:00 AM', [D.mañana, D.jueves, D.viernes, D.lunes, D.martes, plus(D.martes, 1), plus(D.martes, 2), plus(D.martes, 3)], 'de lunes a viernes')
const mine = [...events, ...pill, ...english, ...work]
const act = (type, fields = {}) => wireAction({ type, title: '', ...fields })
const see = action => {
  const inner = action.event || action.task || action.updates || {}, rule = action.recurrence
  return [action.type, action.id || inner.title || inner.label, action.scope, action.weekdays && `solo ${action.weekdays.join('')}`, inner.date, inner.time, rule && [rule.pattern, rule.weekdays?.join('') ?? rule.monthDay ?? (rule.nth ? `${rule.nth}º${rule.weekday}` : ''), rule.interval > 1 ? `/${rule.interval}` : ''].join(''),
    rule?.count && `x${rule.count}`, (action.until || rule?.until) && `hasta ${action.until || rule.until}`, action.forever && 'siempre'].filter(Boolean).join(' ')
}
async function plan(message, actions, { say = '', ...extra } = {}) {
  const out = await ask(message, wirePlan([actions].flat().map(({ s, ...action }) => ({ ...action, sourceText: s || message })), { userConfirmationText: say }), { repeats: true, events: mine, ...extra })
  return { ...out, all: [...(out.actions || []), ...(out.proposed_actions || [])], seen: [...(out.actions || []), ...(out.proposed_actions || [])].map(see) }
}
const E = (title, dateISO, time, more = {}) => act('create_event', { title, dateISO, time, ...more })
const R = (title, dateISO, time, more = {}) => act('create_reminder', { title, dateISO, time, ...more })

const creates = [
  ['todos los días a las 8 de la mañana hacer la cama', R('Hacer la cama', D.mañana, '08:00'), ['add_recurring_event Hacer la cama 2026-12-23 8:00 AM daily']],
  ['recuérdame todos los días a las 10 de la noche apagar el teléfono', R('Apagar el teléfono', D.hoy, '22:00'), ['add_recurring_event Apagar el teléfono 2026-12-22 10:00 PM daily']],
  ['de lunes a viernes tengo turno de 9 a 6', E('Turno', D.mañana, '09:00', { durationMinutes: 540 }), ['add_recurring_event Turno 2026-12-23 9:00 AM weekdays']],
  // Una sola serie, aunque la IA la escriba día por día; hoy es martes y las 6 no han pasado.
  ['los martes y jueves tengo francés a las 6', [E('Francés', D.martes, '18:00'), E('Francés', D.jueves, '18:00')], ['add_recurring_event Francés 2026-12-22 6:00 PM weekly24']],
  // La IA a veces cae un día corrida: sigue siendo la misma serie, no una actividad suelta el viernes.
  ['quiero estudiar francés 30 minutos los martes y jueves a las 7', [E('Estudiar francés', D.martes, '19:00', { s: 'estudiar francés 30 minutos los martes y jueves a las 7', durationMinutes: 30 }), E('Estudiar francés', D.viernes, '19:00', { s: 'estudiar francés 30 minutos los martes y jueves a las 7', durationMinutes: 30 })], ['add_recurring_event Estudiar francés 2026-12-22 7:00 PM weekly24']],
  ['entreno los lunes miércoles y viernes a las 7 de la mañana', [E('Entrenar', D.lunes, '07:00'), E('Entrenar', D.mañana, '07:00'), E('Entrenar', D.viernes, '07:00')], ['add_recurring_event Entrenar 2026-12-23 7:00 AM weekly135']],
  ['los martes francés a las 6 y los jueves francés a las 7', [E('Francés', D.martes, '18:00', { s: 'los martes francés a las 6' }), E('Francés', D.jueves, '19:00', { s: 'los jueves francés a las 7' })], ['add_recurring_event Francés 2026-12-22 6:00 PM weekly2', 'add_recurring_event Francés 2026-12-24 7:00 PM weekly4']],
  ['cada domingo a la una almuerzo con mi familia', E('Almuerzo con mi familia', D.domingo, '13:00'), ['add_recurring_event Almuerzo con mi familia 2026-12-27 1:00 PM weekly0']],
  ['día por medio a las 8 de la noche regar las plantas', R('Regar las plantas', D.hoy, '20:00'), ['add_recurring_event Regar las plantas 2026-12-22 8:00 PM days/2']],
  ['semana por medio los jueves a las 4 reunión de equipo', E('Reunión de equipo', D.jueves, '16:00'), ['add_recurring_event Reunión de equipo 2026-12-24 4:00 PM weekly4/2']],
  ['el 5 de cada mes a las 9 pagar el arriendo', R('Pagar el arriendo', '2027-01-05', '09:00'), ['add_recurring_event Pagar el arriendo 2027-01-05 9:00 AM monthly5']],
  ['todos los días a las 9 vitaminas hasta el 10 de enero', R('Vitaminas', D.mañana, '09:00'), ['add_recurring_event Vitaminas 2026-12-23 9:00 AM daily hasta 2027-01-10']],
  ['todos los días por 10 días a las 9 vitaminas', R('Vitaminas', D.mañana, '09:00'), ['add_recurring_event Vitaminas 2026-12-23 9:00 AM daily hasta 2027-01-01']],
  ['los jueves a las 5 clases de guitarra, son 8 clases en total', E('Clases de guitarra', D.jueves, '17:00'), ['add_recurring_event Clases de guitarra 2026-12-24 5:00 PM weekly4 x8']],
  ['cada 8 horas por 3 días tomar el jarabe desde las 11', R('Tomar el jarabe', D.hoy, '11:00'), ['add_recurring_event Tomar el jarabe 2026-12-22 11:00 AM daily x3', 'add_recurring_event Tomar el jarabe 2026-12-22 7:00 PM daily x3', 'add_recurring_event Tomar el jarabe 2026-12-23 3:00 AM daily x3']],
  ['cada 8 horas tomar el jarabe desde las 11', R('Tomar el jarabe', D.hoy, '11:00'), ['add_recurring_event Tomar el jarabe 2026-12-22 11:00 AM daily', 'add_recurring_event Tomar el jarabe 2026-12-22 7:00 PM daily', 'add_recurring_event Tomar el jarabe 2026-12-23 3:00 AM daily']],
  // Una sola vez sigue siendo una sola vez.
  ['mañana a las 8 hacer la cama', R('Hacer la cama', D.mañana, '08:00'), ['add_event Hacer la cama 2026-12-23 8:00 AM']],
]
for (const [message, actions, expected] of creates) test(`se crea: ${message}`, async () => {
  const out = await plan(message, actions)
  assert.deepEqual(out.seen, expected, JSON.stringify([out.mode, out.reply, out.follow_up_question, out.validation, out._dropped]))
  assert.equal(out.calls, 1, 'se pensó dos veces')
})

test('sin la opción, las versiones anteriores siguen recibiendo una cantidad de veces', async () => {
  const out = await plan('todos los días a las 8 de la mañana hacer la cama', creates[0][1], { repeats: undefined })
  assert.deepEqual(out.seen, ['add_recurring_event Hacer la cama 2026-12-23 8:00 AM daily x14'])
})

test('un final que no se entiende: sigue sin término y lo dice', async () => {
  const out = await plan('todos los días a las 9 repasar vocabulario hasta que terminen las clases', R('Repasar vocabulario', D.mañana, '09:00'))
  assert.deepEqual(out.seen, ['add_recurring_event Repasar vocabulario 2026-12-23 9:00 AM daily'])
  assert.match(out.follow_up_question, /No me quedó claro hasta cuándo/)
})

test('todos los días y sin hora: pregunta la hora', async () => {
  const out = await plan('todos los días regar las plantas', act('create_task', { title: 'Regar las plantas' }))
  assert.deepEqual(out.seen, [])
  assert.equal(out.reply, '¿A qué hora te lo recuerdo todos los días?')
  const rent = await plan('el 5 de cada mes pagar el arriendo', act('create_task', { title: 'Pagar el arriendo', dateISO: '2027-01-05' }))
  assert.deepEqual([rent.seen, rent.reply], [[], '¿A qué hora te lo recuerdo el 5 de cada mes?'])
  // La hora que contesta es para lo que pidió recién.
  const history = [{ role: 'user', content: 'todos los días regar las plantas' }, { role: 'assistant', content: out.reply }]
  assert.deepEqual((await plan('a las 8 de la noche', R('Regar las plantas', D.hoy, '20:00'), { history })).seen, ['add_recurring_event Regar las plantas 2026-12-22 8:00 PM daily'])
})

test('se dice igual que en la app', () => {
  for (const [text, label, date] of [['a diario a las 7', 'todos los días'], ['de lunes a viernes a las 7', 'de lunes a viernes'], ['los martes y jueves a las 7', 'los martes y jueves', D.martes], ['cada sábado a las 7', 'todos los sábados'],
    ['día por medio a las 7', 'día por medio'], ['cada 3 días a las 7', 'cada 3 días'], ['los martes cada dos semanas a las 4', 'los martes, semana por medio', D.martes],
    ['el 5 de cada mes a las 9', 'el 5 de cada mes', '2027-01-05'], ['el último día de cada mes a las 9', 'el último día de cada mes'], ['el primer lunes de cada mes a las 9', 'el primer lunes de cada mes'],
    ['el último sábado de cada mes a las 9', 'el último sábado de cada mes'], ['cada 3 meses a las 9', 'cada 3 meses'], ['todos los años a las 9', 'todos los años']]) assert.equal(saidRule(repeatSaid(text, date || D.mañana)), label, text)
})

const receipt = text => [{ role: 'user', content: 'todos los días a las 9 la pastilla' }, { role: 'assistant', content: text }]
const saved = receipt('Listo. Te dejé «Tomar la pastilla» todos los días a las 09:00, hasta que me digas que pare.')
const del = (id, more) => act('delete_event', { targetEventId: id, ...more }), edit = (id, more) => act('edit_event', { targetEventId: id, ...more })
const changes = [
  // Se termina
  ['ya no quiero que me recuerdes la pastilla', del('e-tomarlapastilla-0'), ['delete_event e-tomarlapastilla-0 series']],
  ['deja de recordarme la pastilla', del('e-tomarlapastilla-0'), ['delete_event e-tomarlapastilla-0 series']],
  ['borra la pastilla', del('e-tomarlapastilla-0'), ['delete_event e-tomarlapastilla-0 series']],
  ['borra todas las pastillas', pill.slice(0, 8).map(event => del(event.id)), ['delete_event e-tomarlapastilla-0 series']],
  ['ya no hagas más lo de la pastilla pero deja el inglés', del('e-tomarlapastilla-0'), ['delete_event e-tomarlapastilla-0 series']],
  ['bórrala', del('e-tomarlapastilla-0'), ['delete_event e-tomarlapastilla-0 series'], { history: saved, discussedEventIds: pill.slice(0, 8).map(event => event.id) }],
  ['ya no voy a tener inglés, borra todas las clases', del('e-ingles-0'), ['delete_event e-ingles-0 series']],
  ['borra la pastilla desde el lunes', del('e-tomarlapastilla-5', { dateISO: D.lunes }), ['delete_event e-tomarlapastilla-5 series']],
  // Solo un día
  ['borra la pastilla de mañana', del('e-tomarlapastilla-0'), ['delete_event e-tomarlapastilla-0']],
  ['el jueves no tengo inglés', del('e-ingles-1'), ['delete_event e-ingles-1']],
  ['mañana no me recuerdes la pastilla', del('e-tomarlapastilla-0'), ['delete_event e-tomarlapastilla-0']],
  ['mañana la pastilla a las 10', edit('e-tomarlapastilla-0', { dateISO: D.mañana, time: '10:00' }), ['edit_event e-tomarlapastilla-0 2026-12-23 10:00 AM']],
  // La IA apuntó a la de hoy, pero dijo el jueves
  ['cancela el inglés del jueves', del('e-ingles-0'), ['delete_event e-ingles-1']],
  ['mañana no', del('e-tomarlapastilla-0'), ['delete_event e-tomarlapastilla-0'], { history: saved, discussedEventIds: pill.slice(0, 8).map(event => event.id) }],
  ['borra la pastilla de mañana y la del jueves', [del('e-tomarlapastilla-0', { s: 'borra la pastilla de mañana' }), del('e-tomarlapastilla-1', { s: 'la del jueves' })], ['delete_event e-tomarlapastilla-0', 'delete_event e-tomarlapastilla-1']],
  // Cambia entera
  ['cambia la pastilla a las 10', edit('e-tomarlapastilla-0', { time: '10:00' }), ['edit_event e-tomarlapastilla-0 series 10:00 AM']],
  ['mejor a las 10', edit('e-tomarlapastilla-0', { time: '10:00' }), ['edit_event e-tomarlapastilla-0 series 10:00 AM'], { history: saved, discussedEventIds: pill.slice(0, 8).map(event => event.id) }],
  ['cambia todas las clases de inglés a las 7', edit('e-ingles-0', { time: '19:00' }), ['edit_event e-ingles-0 series 7:00 PM']],
  ['mueve el inglés de los jueves a las 7', edit('e-ingles-1', { time: '19:00' }), ['edit_event e-ingles-1 series solo 4 7:00 PM']],
  ['los martes el inglés es a las 5 y los jueves a las 7', [edit('e-ingles-0', { time: '17:00', s: 'los martes el inglés es a las 5' }), edit('e-ingles-1', { time: '19:00', s: 'los jueves a las 7' })], ['edit_event e-ingles-0 series solo 2 5:00 PM', 'edit_event e-ingles-1 series solo 4 7:00 PM']],
  ['los viernes el trabajo es a las 10', edit('e-trabajo-2', { time: '10:00' }), ['edit_event e-trabajo-2 series solo 5 10:00 AM']],
  // Hasta cuándo
  ['la pastilla solo hasta el viernes', edit('e-tomarlapastilla-0', { dateISO: D.viernes }), ['edit_event e-tomarlapastilla-0 series hasta 2026-12-25']],
  ['la pastilla tómala en cuenta hasta el 10 de enero', edit('e-tomarlapastilla-0', { dateISO: '2027-01-10' }), ['edit_event e-tomarlapastilla-0 series hasta 2027-01-10']],
  ['el trabajo termina el 31 de enero', edit('e-trabajo-0', { dateISO: '2027-01-31' }), ['edit_event e-trabajo-0 series hasta 2027-01-31']],
  ['la pastilla es para siempre', edit('e-tomarlapastilla-0'), ['edit_event e-tomarlapastilla-0 series siempre'], { events: [...events, ...pill.map(event => ({ ...event, until: '2027-01-10' }))] }],
  // Cada cuánto
  ['ahora el inglés es los lunes y miércoles', edit('e-ingles-0'), ['edit_event e-ingles-0 series weekly13']],
  ['la pastilla mejor día por medio', edit('e-tomarlapastilla-0'), ['edit_event e-tomarlapastilla-0 series days/2']],
  ['que el dentista sea todos los días', edit('e-dentista'), ['edit_event e-dentista series daily']],
  // Unos días por otros
  ['mueve el inglés de los jueves a los viernes', edit('e-ingles-1', { dateISO: D.viernes }), ['edit_event e-ingles-0 series weekly25']],
  ['el inglés ahora es los viernes en vez de los jueves', edit('e-ingles-1', { dateISO: D.viernes }), ['edit_event e-ingles-0 series weekly25']],
  ['en vez de los martes, el inglés que sea los lunes', edit('e-ingles-0', { dateISO: D.lunes }), ['edit_event e-ingles-0 series weekly14']],
  ['mueve el inglés del jueves al viernes', edit('e-ingles-1', { dateISO: D.viernes }), ['edit_event e-ingles-1 2026-12-25']],
]
for (const [message, actions, expected, extra] of changes) test(`cambia: ${message}`, async () => {
  const out = await plan(message, actions, extra)
  assert.deepEqual(out.seen, expected, JSON.stringify([out.mode, out.reply, out.follow_up_question, out.validation, out._dropped]))
  if (/^delete/.test(expected[0])) assert.equal(out.mode, 'proposal', 'borrar siempre se revisa')
})

test('unas pocas fechas se cambian una por una, y la regla sigue', async () => {
  const pause = await plan('no me recuerdes la pastilla hasta el lunes', del('e-tomarlapastilla-0', { dateISO: D.lunes }))
  assert.deepEqual(pause.seen, [0, 1, 2, 3, 4].map(index => `delete_event e-tomarlapastilla-${index}`))
  assert.match(pause.follow_up_question, /Son 5 fechas; después sigue igual\./)
  // «Pausa» no es ponerle un final, aunque la IA lo lea como un cambio.
  const held = await plan('pausa la pastilla hasta el lunes', edit('e-tomarlapastilla-0', { dateISO: D.lunes }))
  assert.deepEqual(held.seen, pause.seen)
  const open = await plan('pausa la pastilla', edit('e-tomarlapastilla-0'))
  assert.deepEqual([open.seen, open.reply], [[], '¿Hasta cuándo dejo en pausa «Tomar la pastilla»?'])
  const both = await plan('esta semana no tengo trabajo y mañana a las 5 reunión con Ana', [del('e-trabajo-0', { s: 'esta semana no tengo trabajo' }), E('Reunión con Ana', D.mañana, '17:00', { s: 'mañana a las 5 reunión con Ana' })])
  assert.deepEqual(both.seen, [0, 1, 2].map(index => `delete_event e-trabajo-${index}`).concat('add_event Reunión con Ana 2026-12-23 5:00 PM'))
  const week = await plan('esta semana no voy al trabajo', del('e-trabajo-0'))
  assert.deepEqual(week.seen, [0, 1, 2].map(index => `delete_event e-trabajo-${index}`))
})

test('sin decir cuál, pregunta si es solo una o todas', async () => {
  const out = await plan('borra el inglés', del('e-ingles-0'))
  assert.deepEqual(out.seen, [])
  assert.equal(out.reply, '«Inglés» se repite. ¿Borro solo el de hoy o todos los que vienen?')
  const history = [{ role: 'user', content: 'borra el inglés' }, { role: 'assistant', content: out.reply }]
  const all = await plan('todos', del('e-ingles-0'), { history, say: 'Voy a borrar todas tus clases de Inglés: hoy jueves a las 18:00, martes 29 y jueves 31.' })
  assert.deepEqual(all.seen, ['delete_event e-ingles-0 series'])
  assert.equal(all.follow_up_question, null, 'no son solo esas')
  assert.deepEqual((await plan('solo el de hoy', del('e-ingles-0'), { history })).seen, ['delete_event e-ingles-0'])
})

test('un final que no se entiende en algo que ya se repite: pregunta el último día', async () => {
  const out = await plan('la pastilla hasta que termine el tratamiento', edit('e-tomarlapastilla-0'))
  assert.deepEqual(out.seen, [])
  assert.equal(out.reply, '¿Cuál sería el último día de «Tomar la pastilla»?')
})

test('otra cosa del mismo mensaje no se pierde', async () => {
  const out = await plan('ya no me recuerdes la pastilla y mañana a las 5 reunión con Ana', [del('e-tomarlapastilla-0', { s: 'ya no me recuerdes la pastilla' }), E('Reunión con Ana', D.mañana, '17:00', { s: 'mañana a las 5 reunión con Ana' })])
  assert.deepEqual(out.seen, ['delete_event e-tomarlapastilla-0 series', 'add_event Reunión con Ana 2026-12-23 5:00 PM'])
})
