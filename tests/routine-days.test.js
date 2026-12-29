// Los días de lo que se repite, como los dice la gente: «martes y viernes» sin «los», los días en un mensaje y la hora en
// el siguiente, «era martes y viernes», cada día con su hora. Los planes son los que devolvió la IA; los nombres, inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { hoursPerDay, isRoutine, ownStretches, plainDays, repeatSaid } from '../api/_lib/repeats.js'

const HOY = '2026-12-28', MAN = '2026-12-29', JUE = '2026-12-31', VIE = '2027-01-01', LUN = '2027-01-04'
const clientNow = Date.parse('2026-12-28T17:05:00-03:00') // lunes
const said = lines => lines.map(([role, content], index) => ({ role, content, at: clientNow - (lines.length - index) * 40000 }))
const talk = (message, plan, { events = [], history = [], ...extra } = {}) => ask(message, plan, { clientNow, events, tasks: [], history: said(history), repeats: true, ...extra })
const reminder = (title, dateISO, time, sourceText, rest = {}) => wireAction({ type: 'create_reminder', title, dateISO, time, sourceText, ...rest })
const edit = (targetEventId, sourceText, rest = {}) => wireAction({ type: 'edit_event', title: '', targetEventId, sourceText, ...rest })
const all = out => [...out.actions, ...out.proposed_actions]
const made = out => all(out).map(({ type, event, recurrence }) => [type, event?.title, event?.date, event?.time, recurrence?.weekdays?.join() ?? null])
const changed = out => out.actions.map(({ type, id, updates, scope, weekdays, recurrence }) => ({ type, id, updates, scope, ...(weekdays ? { weekdays } : {}), ...(recurrence ? { days: recurrence.weekdays.join() } : {}) }))
const weekly = (title, time, weekdays, label, dates) => dates.map(date => ({ id: `${title}-${date}`, title, date, time, repeats: label }))
const trash = (time = '8:00 PM') => weekly('Sacar la basura', time, [2, 5], 'martes y viernes', [MAN, VIE, '2027-01-05', '2027-01-08'])

test('«martes y viernes» sin «los» es de todas las semanas; dos fechas o días seguidos, no', () => {
  for (const [text, days] of [['sacar la basura martes y viernes a las 8', '2,5'], ['gimnasio lunes, miércoles y viernes', '1,3,5'], ['inglés martes jueves a las 6', '2,4'], ['de lunes a viernes entro a las 9', 'weekdays'],
    ['el martes y el viernes', null], ['martes 5 y jueves 7', null], ['este martes y jueves', null], ['martes y jueves de esta semana', null], ['entre martes y jueves', null], ['martes o jueves', null], ['curso jueves y viernes', null], ['sábado y domingo en la playa', null]]) {
    const rule = repeatSaid(text, MAN, { plain: true }); assert.equal(rule?.weekdays?.join() || rule?.pattern || null, days, text)
  }
  assert.equal(repeatSaid('sacar la basura martes y viernes', MAN), null)
  assert.deepEqual(plainDays('martes y viernes'), [[2, 5]]); assert.equal(isRoutine([4, 5]), false); assert.equal(isRoutine([2, 4]), true)
})

test('cada cosa se repite sus días, aunque una no diga «los»', async () => {
  const text = 'recuérdame regar las plantas todos los lunes a las 6 de la tarde y sacar la basura martes y viernes a las 8 de la noche'
  const out = await talk(text, wirePlan([reminder('Regar las plantas', HOY, '18:00', 'regar las plantas todos los lunes a las 6 de la tarde'), reminder('Sacar la basura', MAN, '20:00', 'sacar la basura martes y viernes a las 8 de la noche')]))
  assert.equal(out.calls, 1)
  assert.deepEqual(made(out), [['add_recurring_event', 'Regar las plantas', HOY, '6:00 PM', '1'], ['add_recurring_event', 'Sacar la basura', MAN, '8:00 PM', '2,5']])
})

test('los días en un mensaje y las horas en el siguiente: cada una con los suyos', async () => {
  const history = [['user', 'hola quiero que me recuerdes regar las plantas todos los lunes y sacar la basura los martes y viernes'], ['assistant', '¿A qué hora te lo recuerdo los martes y viernes?']]
  // La IA citó solo la hora, repitió la basura dos veces y puso las plantas en otro año.
  const out = await talk('a las 8 de la noche y lo de regar las plantas a las 7 pm', wirePlan([reminder('Sacar la basura', MAN, '20:00', 'a las 8 de la noche'), reminder('Sacar la basura', VIE, '20:00', 'a las 8 de la noche'),
    reminder('Regar las plantas', '2029-01-04', '19:00', 'lo de regar las plantas a las 7 pm')]), { history })
  assert.deepEqual(made(out).sort(), [['add_recurring_event', 'Regar las plantas', HOY, '7:00 PM', '1'], ['add_recurring_event', 'Sacar la basura', MAN, '8:00 PM', '2,5']])
  const loose = await talk('a las 6 de la tarde más o menos', wirePlan([reminder('Regar las plantas', '2028-01-03', '18:00', 'a las 6 de la tarde más o menos'), reminder('Sacar la basura', '2028-01-04', '18:00', 'a las 6 de la tarde más o menos')]),
    { history: [['user', 'hola me puedes recordar regar las plantas todos los lunes sacar la basura martes y viernes'], ['assistant', '¿A qué hora te lo recuerdo todos los lunes?']] })
  assert.deepEqual(made(loose).sort(), [['add_recurring_event', 'Regar las plantas', HOY, '6:00 PM', '1'], ['add_recurring_event', 'Sacar la basura', MAN, '6:00 PM', '2,5']])
})

test('lo que se dijo de una cosa no se le pega a otra', () => {
  const rule = (text, titles, title) => ownStretches(title, titles, text).map(part => repeatSaid(part, '2027-01-07', { plain: true })).find(Boolean)?.weekdays?.join() || null
  const list = 'los lunes gimnasio, los martes y jueves inglés y el sábado partido'
  assert.deepEqual(['Gimnasio', 'Inglés', 'Partido'].map(title => rule(list, ['Gimnasio', 'Inglés', 'Partido'], title)), ['1', '2,4', null])
  const two = 'clase de inglés los martes a las 6 y clase de piano los jueves a las 5'
  assert.deepEqual(['Clase de inglés', 'Clase de piano'].map(title => rule(two, ['Clase de inglés', 'Clase de piano'], title)), ['2', '4'])
  const mixed = 'mañana dentista a las 10 y los jueves inglés a las 6'
  assert.deepEqual(['Dentista', 'Inglés'].map(title => rule(mixed, ['Dentista', 'Inglés'], title)), [null, '4'])
})

test('una prueba «martes y jueves» o un curso de dos días no quedan todas las semanas', async () => {
  const exam = await talk('tengo prueba de historia martes y jueves a las 10 de la mañana', wirePlan([wireAction({ type: 'create_event', title: 'Prueba de historia', dateISO: MAN, time: '10:00', sourceText: 'tengo prueba de historia martes y jueves a las 10 de la mañana' }),
    wireAction({ type: 'create_event', title: 'Prueba de historia', dateISO: JUE, time: '10:00', sourceText: 'tengo prueba de historia martes y jueves a las 10 de la mañana' })]))
  assert.deepEqual(made(exam).map(item => [item[2], item[4]]), [[MAN, null], [JUE, null]])
  const course = await talk('anota un curso jueves y viernes a las 9 de la mañana', wirePlan([wireAction({ type: 'create_event', title: 'Curso', dateISO: JUE, time: '09:00', sourceText: 'un curso jueves y viernes a las 9 de la mañana' }),
    wireAction({ type: 'create_event', title: 'Curso', dateISO: VIE, time: '09:00', sourceText: 'un curso jueves y viernes a las 9 de la mañana' })]))
  assert.deepEqual(made(course).map(item => [item[2], item[4]]), [[JUE, null], [VIE, null]])
})

test('«la basura era martes y viernes»: cambia la que está, sin duplicarla ni preguntar', async () => {
  const text = 'ya pero dónde veo lo que anoté? y la basura era martes y viernes po', events = [{ id: 'basura', title: 'Sacar la basura', date: MAN, time: '6:00 PM' }]
  const history = [['user', 'a las 6 de la tarde más o menos'], ['assistant', 'Listo. Te dejé 2 eventos.\n• Regar las plantas — todos los lunes 18:00, hasta que me digas que pare\n• Sacar la basura — mañana 18:00']]
  const create = (dateISO, sourceText) => wireAction({ type: 'create_event', title: 'Sacar la basura', dateISO, time: '18:00', sourceText })
  for (const actions of [
    [edit('basura', 'la basura era martes y viernes po', { dateISO: MAN, time: '18:00' }), create(VIE, 'la basura era martes y viernes po')],
    [create(VIE, 'la basura era martes y viernes po')],
    [wireAction({ type: 'delete_event', title: '', targetEventId: 'basura', sourceText: 'la basura era martes' }), create(MAN, 'martes y viernes')]]) {
    const out = await talk(text, wirePlan(actions, { userConfirmationText: 'Lo ves en tu agenda. Corregí «Sacar la basura» para que quede los martes y viernes a las 18:00.' }), { events, history })
    assert.equal(out.calls, 1); assert.deepEqual(changed(out), [{ type: 'edit_event', id: 'basura', updates: {}, scope: 'series', days: '2,5' }]); assert.equal(out.follow_up_question, 'Lo ves en tu agenda.')
  }
})

test('cambiar la hora diciendo otra vez sus mismos días es de toda la rutina', async () => {
  const events = trash(), [next] = events
  for (const [text, source] of [['ya perfecto. Pero la basura déjamela a las 9 de la noche mejor, martes y viernes si se puede', 'la basura déjamela a las 9 de la noche mejor, martes y viernes'],
    ['ya y pa cambiar la hora de sacar la basura déjala a las 9 mejor martes y viernes', 'cambiar la hora de sacar la basura déjala a las 9 mejor martes y viernes']]) {
    const out = await talk(text, wirePlan([edit(next.id, source, { time: '21:00' })]), { events })
    assert.deepEqual(all(out).map(({ id, updates, scope, recurrence }) => [id, updates, scope, recurrence]), [[next.id, { time: '9:00 PM' }, 'series', undefined]], text)
  }
})

test('«martes a las 9 y viernes a las 8»: solo cambia el día que cambia', async () => {
  assert.deepEqual([...hoursPerDay('martes a las 9 y viernes a las 8')].map(([day, { clock }]) => [day, clock]), [[2, 540], [5, 480]])
  const events = trash('9:00 PM'), [tuesday, friday] = events
  for (const [text, actions] of [['la basura déjala los martes a las 9 de la noche y los viernes a las 8 de la noche', [edit(tuesday.id, 'la basura déjala los martes a las 9 de la noche', { time: '21:00' }), edit(friday.id, 'los viernes a las 8 de la noche', { time: '20:00' })]],
    ['la basura déjala martes a las 9 y viernes a las 8, así siempre', [edit(tuesday.id, 'la basura déjala martes a las 9 y viernes a las 8', { time: '20:00' })]]]) {
    const out = await talk(text, wirePlan(actions), { events })
    assert.deepEqual(changed(out), [{ type: 'edit_event', id: friday.id, updates: { time: '8:00 PM' }, scope: 'series', weekdays: [5] }], text)
  }
})

test('la pregunta de la hora nombra todo lo que quedó sin ella, y la respuesta vale para cada una con sus días', async () => {
  const text = 'hola, quiero dejar anotado regar las plantas todos los lunes y sacar la basura los martes y viernes', chore = (title, dateISO, sourceText) => wireAction({ type: 'create_task', title, dateISO, sourceText })
  const first = await talk(text, wirePlan([chore('Regar las plantas', LUN, 'regar las plantas todos los lunes'), chore('Sacar la basura', MAN, 'sacar la basura los martes'), chore('Sacar la basura', VIE, 'sacar la basura los viernes')]))
  const question = '¿A qué hora te recuerdo «Regar las plantas» todos los lunes y «Sacar la basura» los martes y viernes?'
  assert.deepEqual([all(first).length, first.reply], [0, question])
  const history = [['user', text], ['assistant', question]], at8 = (title, dateISO) => wireAction({ type: 'create_reminder', title, dateISO, time: '08:00', sourceText: 'a las 8 de la mañana po' })
  const both = await talk('a las 8 de la mañana po', wirePlan([at8('Regar las plantas', LUN), at8('Sacar la basura', MAN), at8('Sacar la basura', VIE)]), { history })
  assert.deepEqual(all(both).map(action => [action.type, action.event.title, action.recurrence?.weekdays, action.recurrence?.startDate]),
    [['add_recurring_event', 'Regar las plantas', [1], LUN], ['add_recurring_event', 'Sacar la basura', [2, 5], MAN]])
  // Aunque la IA conteste solo por una, partida en dos días.
  const one = await talk('a las 8 de la mañana po', wirePlan([at8('Sacar la basura', MAN), at8('Sacar la basura', VIE)]), { history })
  assert.deepEqual(all(one).map(action => [action.type, action.recurrence?.weekdays]), [['add_recurring_event', [2, 5]]])
})

test('los días que dijo varios mensajes antes siguen valiendo cuando llega la hora', async () => {
  const history = [['user', 'quiero dejar anotado regar las plantas todos los lunes y sacar la basura los martes y viernes'], ['assistant', '¿A qué hora te recuerdo «Regar las plantas» todos los lunes y «Sacar la basura» los martes y viernes?'],
    ['user', 'la basura a las 8 de la mañana po'], ['assistant', 'Listo. «Sacar la basura» queda los martes y los viernes a las 08:00, hasta que me digas que pare.']]
  const events = [MAN, VIE].map((date, index) => ({ id: `b${index}`, title: 'Sacar la basura', date, time: '8:00 AM', repeats: 'los martes y los viernes' })), text = '¿y las plantas a qué hora las dejo entonces? a las 8 igual po'
  const water = dateISO => wireAction({ type: 'create_event', title: 'Regar las plantas', dateISO, time: '08:00', sourceText: 'a las 8 igual po' })
  // La IA mandó cuatro lunes sueltos, o un martes y un lunes.
  for (const dates of [[LUN, '2027-01-11', '2027-01-18', '2027-01-25'], [MAN, LUN]]) {
    const out = await talk(text, wirePlan(dates.map(water)), { events, history })
    assert.deepEqual(all(out).map(action => [action.type, action.recurrence?.weekdays, action.recurrence?.startDate]), [['add_recurring_event', [1], LUN]], dates.join())
  }
  // Si ahora dice un día, es ese; y contar que lo hace siempre no lo pide.
  const once = await talk('las plantas mañana a las 8 de la mañana', wirePlan([wireAction({ type: 'create_event', title: 'Regar las plantas', dateISO: MAN, time: '08:00', sourceText: 'las plantas mañana a las 8 de la mañana' })]), { events, history })
  assert.deepEqual(all(once).map(action => [action.type, action.event.date]), [['add_event', MAN]])
})
