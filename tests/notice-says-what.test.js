// «Yoga a las 7, avísame a las 6 y media que lleve la toalla»: el aviso dice también qué hay que recordar.
import assert from 'node:assert/strict'
import test from 'node:test'
import { errandIn } from '../api/_lib/noticeErrand.js'
import { sanitizePendingProposal } from '../api/_lib/novaPendingProposal.js'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const MAN = '2026-12-30', clientNow = Date.parse('2026-12-29T12:00:00-03:00'), saved = [{ id: 'yog', title: 'Yoga', date: MAN, time: '7:00 PM' }]
const make = (title, time, more = {}) => wireAction({ type: 'create_event', title, dateISO: MAN, time, durationMinutes: 0, ...more })
const send = (message, actions, extra = {}) => ask(message, wirePlan(actions.map(action => ({ ...action, sourceText: action.sourceText === '' ? message : action.sourceText })), { mode: 'chat_with_action' }),
  { clientNow, events: [], tasks: [], history: [], repeats: true, alarms: true, iosBuild: 124, ...extra })
const yoga = (more = {}) => make('Yoga', '19:00', { sourceText: 'yoga mañana a las 7', ...more })
const noted = out => out.actions.map(({ event, updates }) => [event?.title || 'yog', (event || updates).reminderOffsets ?? null, (event || updates).reminderNotes ?? null])

test('se lee qué hay que recordar, con las palabras de la persona', () => {
  for (const [part, want] of [['avísame a las 6 y media que lleve la toalla', 'Llevar la toalla'], ['recuérdame poner la mesa a las 7', 'Poner la mesa'], ['recuérdame a las 7 el pasaporte', 'Pasaporte'], ['acuérdame 15 minutos antes de echar la toalla', 'Echar la toalla'],
    ['avísame a las 10 que tengo que tomar agua', 'Tomar agua'], ['avísame a las 10 para que no se me olvide la toalla', 'Toalla'], ['recuérdame a las 6 que le diga a Leo que traiga hielo', 'Decirle a Leo que traiga hielo'], ['avísame a las 5 que pase a buscar a Fran', 'Pasar a buscar a Fran'],
    ['recuérdame llevar la toalla media hora antes del yoga', 'Llevar la toalla'], ['ponle un aviso al yoga media hora antes para llevar la toalla', 'Llevar la toalla'], ['avísame a las 6 para alcanzar a ducharme', 'Ducharme'], ['avísame un día antes que compre las velas', 'Comprar las velas']]) assert.equal(errandIn(part), want, part)
  // «Para salir» o «por si acaso» es del aviso; «que llegue Leo» y «que cierre» dicen cuándo.
  for (const part of ['avísame a las 6 para salir', 'avísame a las 6 que salga', 'avísame a las 6 para no llegar tarde', 'avísame a las 6 para ir al yoga', 'avísame a las 6', 'avísame media hora antes por si acaso', 'avísame a las 5 porque tengo que cruzar toda la ciudad', 'avísame 10 minutos antes de que empiece', 'avísame a las 6 que es tarde',
    'avísame media hora antes que llegue Leo', 'avísame media hora antes que cierre la farmacia', 'avísame una hora antes para que me pase a buscar Leo', 'avísame a las 6 que llame Leo', 'avísame media hora antes del yoga', 'avísame a las 6 para la reunión', 'yoga a las 7']) assert.equal(errandIn(part), null, part)
})

test('el aviso de la actividad lleva lo que hay que recordar, y se dice', async () => {
  const towel = clock => `En el aviso de las ${clock} te recuerdo «Llevar la toalla».`
  for (const [ask1, lead] of [['avísame a las 6 y media que lleve la toalla', 30], ['avísame media hora antes para llevar la toalla', 30], ['recuérdame llevar la toalla una hora antes', 60], ['recuérdame a las 6 llevar la toalla', 60]]) for (const sourceText of ['yoga mañana a las 7', '']) {
    const out = await send(`yoga mañana a las 7, ${ask1}`, [yoga({ reminderOffsetMinutes: lead, sourceText })])
    assert.deepEqual([out.calls, noted(out), out.follow_up_question], [1, [['Yoga', [lead], ['Llevar la toalla']]], towel(lead === 30 ? '18:30' : '18:00')], ask1)
  }
  // De algo guardado, de algo que se repite, y con otra cosa que sigue.
  assert.deepEqual(noted(await send('avísame media hora antes del yoga que lleve la toalla', [wireAction({ type: 'edit_event', title: '', targetEventId: 'yog', dateISO: null, time: null, durationMinutes: 0, reminderOffsetMinutes: 30, sourceText: '' })], { events: saved })), [['yog', [30], ['Llevar la toalla']]])
  const weekly = await send('yoga todos los miércoles a las 7, avísame media hora antes que lleve la toalla y el agua', [yoga({ reminderOffsetMinutes: 30, sourceText: '' })])
  assert.deepEqual([weekly.actions[0].type, noted(weekly)], ['add_recurring_event', [['Yoga', [30], ['Llevar la toalla y el agua']]]])
  // La IA olvidó el «media hora antes»: la app lo pone sola en lo único nuevo, y ahora va con su texto.
  const forgot = await send('yoga mañana a las 7, avísame media hora antes que lleve la toalla', [yoga()])
  assert.deepEqual([forgot.calls, noted(forgot), forgot.follow_up_question], [1, [['Yoga', [30, 0], ['Llevar la toalla', '']]], towel('18:30')])
  // «Un día antes» no es a una hora de ese día.
  assert.equal((await send('yoga mañana a las 7, avísame un día antes que lleve la toalla', [yoga({ reminderOffsetMinutes: 1440, sourceText: '' })], { clientNow: Date.parse('2026-12-29T08:00:00-03:00') })).follow_up_question, 'En ese aviso te recuerdo «Llevar la toalla».')
})

test('sin nada que recordar, con dos avisos, en la web o si ya quedó aparte, el aviso no lleva texto', async () => {
  for (const [message, ...actions] of [['yoga mañana a las 7, avísame a las 6 para salir', yoga({ reminderOffsetMinutes: 60 })], ['yoga mañana a las 7, avísame media hora antes', yoga({ reminderOffsetMinutes: 30 })],
    ['yoga mañana a las 7, avísame una hora antes y 10 minutos antes que lleve la toalla', yoga({ reminderOffsetMinutes: 60, sourceText: '' })],
    ['yoga mañana a las 7, avísame a las 6 y media que lleve la toalla', yoga(), make('Llevar la toalla', '18:30', { type: 'create_reminder', sourceText: 'avísame a las 6 y media que lleve la toalla' })]]) {
    const out = await send(message, actions)
    assert.ok(out.actions.length === actions.length && !JSON.stringify(out.actions).includes('reminderNotes') && !/te recuerdo/.test(out.follow_up_question || ''), message)
  }
  assert.ok(!JSON.stringify(await send('yoga mañana a las 7, avísame a las 6 y media que lleve la toalla', [yoga({ reminderOffsetMinutes: 30, sourceText: '' })], { iosBuild: null })).includes('reminderNotes'))
})

test('una alarma suena con su nombre: la que pide para otra cosa va aparte', async () => {
  const out = await send('dentista mañana a las 11, ponme alarma a las 10 para tomar agua', [make('Dentista', '11:00', { reminderOffsetMinutes: 60, sourceText: '' })])
  assert.deepEqual(out.actions.map(({ event }) => [event.title, event.time, event.alarm ?? null, event.reminderOffsets ?? null]), [['Dentista', '11:00 AM', null, null], ['Tomar agua', '10:00 AM', true, [0]]])
  // Con el yoga ya guardado, solo se agrega la alarma.
  const edit = wireAction({ type: 'edit_event', title: '', targetEventId: 'yog', dateISO: null, time: null, durationMinutes: 0, reminderOffsetMinutes: 60, sourceText: '' }), late = 'ponme una alarma una hora antes del yoga para sacar la carne'
  assert.deepEqual((await send(late, [edit], { events: saved })).actions.map(({ type, event }) => [type, event?.title, event?.date, event?.time, event?.alarm]), [['add_event', 'Sacar la carne', MAN, '6:00 PM', true]])
  assert.deepEqual((await send('yoga mañana a las 7 con alarma media hora antes', [yoga({ reminderOffsetMinutes: 30, alert: 'alarm', sourceText: '' })])).actions.map(({ event }) => [event.title, event.alarm, event.reminderOffsets]), [['Yoga', true, [30]]])
})

test('lo que es otra cosa queda como un recordatorio aparte, y el yoga con sus avisos', async () => {
  for (const [ask1, title] of [['recuérdame a las 6 comprar pan', 'Comprar pan'], ['avísame a las 6 para llamar a Leo', 'Llamar a Leo'], ['recuérdame a las 6 que le escriba a Ana', 'Escribirle a Ana'], ['avísame a las 6 que pase a buscar a Fran', 'Pasar a buscar a Fran'], ['acuérdame de regar las plantas a las 6', 'Regar las plantas'], ['avísame a las 6 que tengo que sacar la basura', 'Sacar la basura']]) for (const sourceText of ['yoga mañana a las 7', '']) {
    const out = await send(`yoga mañana a las 7, ${ask1}`, [yoga({ reminderOffsetMinutes: 60, sourceText })])
    assert.deepEqual([out.calls, out.actions.map(({ event }) => [event.title, event.time, event.reminderOffsets ?? null]), out.follow_up_question || ''], [1, [['Yoga', '7:00 PM', null], [title, '6:00 PM', [0]]], ''], ask1)
  }
  // «Una hora antes» sí es del yoga.
  assert.deepEqual(noted(await send('yoga mañana a las 7, recuérdame comprar agua una hora antes', [yoga({ reminderOffsetMinutes: 60, sourceText: '' })])), [['Yoga', [60], ['Comprar agua']]])
})

test('«avísame a las 7» de una cena a las 9 de la noche es a las 7 de la tarde', async () => {
  for (const lead of [120, 840, 30]) for (const [message, want] of [['cena mañana a las 9 de la noche, avísame a las 7', 120], ['cena mañana a las 9 de la noche, avísame a las 7 de la mañana', 840], ['cena mañana a las 9 de la noche, avísame a las 10', 660], ['cena mañana a las 9 de la noche, avísame a las 7 para empezar a cocinar', 120]])
    assert.deepEqual((await send(message, [make('Cena', '21:00', { reminderOffsetMinutes: lead, sourceText: '' })])).actions[0].event.reminderOffsets, [want], `${message} ${lead}`)
})

test('una propuesta abierta conserva el texto de su aviso', () => {
  const open = notes => sanitizePendingProposal({ id: 'p1', originalRequest: 'yoga mañana a las 7', actions: [{ type: 'add_event', event: { title: 'Yoga', date: MAN, time: '7:00 PM', reminderOffsets: [30], reminderNotes: notes } }] })?.actions[0].event.reminderNotes
  assert.deepEqual(open(['Llevar la toalla']), ['Llevar la toalla'])
  for (const wrong of [[3], 'x', ['a'.repeat(200)]]) assert.equal(open(wrong), undefined)
})
