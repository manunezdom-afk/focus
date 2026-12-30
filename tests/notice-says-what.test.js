// «Yoga a las 7, avísame a las 6 y media que lleve la toalla»: el aviso dice también qué hay que recordar.
import assert from 'node:assert/strict'
import test from 'node:test'
import { errandIn } from '../api/_lib/noticeErrand.js'
import { sanitizePendingProposal } from '../api/_lib/novaPendingProposal.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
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
    ['recuérdame llevar la toalla media hora antes del yoga', 'Llevar la toalla'], ['recuérdame media hora antes del yoga llevar la toalla', 'Llevar la toalla'], ['recuérdame una hora antes de mi clase particular imprimir la guía', 'Imprimir la guía'], ['ponle un aviso al yoga media hora antes para llevar la toalla', 'Llevar la toalla'], ['avísame a las 6 para alcanzar a ducharme', 'Ducharme'], ['avísame un día antes que compre las velas', 'Comprar las velas']]) assert.equal(errandIn(part), want, part)
  // «Para salir» o «por si acaso» es del aviso; «que llegue Leo» y «que cierre» dicen cuándo.
  for (const part of ['avísame a las 6 para salir', 'avísame a las 6 que salga', 'avísame a las 6 para no llegar tarde', 'avísame a las 6 para ir al yoga', 'avísame a las 6', 'avísame media hora antes por si acaso', 'avísame a las 5 porque tengo que cruzar toda la ciudad', 'avísame 10 minutos antes de que empiece', 'avísame a las 6 que es tarde',
    'avísame media hora antes que llegue Leo', 'avísame media hora antes de la cena familiar', 'avísame media hora antes de la hora de comer', 'avísame media hora antes que cierre la farmacia', 'avísame una hora antes para que me pase a buscar Leo', 'avísame a las 6 que llame Leo', 'avísame media hora antes del yoga', 'avísame a las 6 para la reunión', 'yoga a las 7']) assert.equal(errandIn(part), null, part)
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

// Lo que ya está guardado: el aviso queda igual, y cambia lo que dice.
const JUEVES = '2026-12-31', app = { alerts: { on: true, denied: false, standard: [10, 0] }, late: true, iosBuild: 125 }
const held = (note, more = {}) => [{ id: 'yog', title: 'Yoga', date: MAN, time: '7:00 PM', endTime: '8:00 PM', reminderOffsets: [30, 0], ...(note ? { reminderNotes: [note, ''] } : {}), ...more }]
const just = [{ role: 'user', content: 'yoga mañana a las 7, avísame media hora antes que lleve la toalla' }, { role: 'assistant', content: 'Listo, «Yoga» quedó mañana a las 19:00. Te aviso 30 minutos antes y a la hora.' }, { role: 'assistant', content: 'En el aviso de las 18:30 te recuerdo «Llevar la toalla».' }]
const change = (more = {}) => wireAction({ type: 'edit_event', title: 'Yoga', targetEventId: 'yog', dateISO: null, time: null, durationMinutes: 0, sourceText: '', ...more }), task = title => wireAction({ type: 'create_task', title, dateISO: null, time: null, durationMinutes: 0, sourceText: '' })
const chat = (message, text, extra = {}) => ask(message, wirePlan([], { mode: 'chat_only', userConfirmationText: text }), { clientNow, tasks: [], history: [], repeats: true, alarms: true, ...app, ...extra })
const says = out => [out.calls, out.actions.length + out.proposed_actions.length, out.actions[0]?.id, out.actions[0]?.updates, out.follow_up_question], gives = (note, told, offsets = [30, 0]) => [1, 1, 'yog', { reminderOffsets: offsets, reminderNotes: offsets.map((_, index) => index ? '' : note) }, told]
const told = note => `En el aviso de las 18:30 te recuerdo «${note}».`

test('a un aviso que ya está se le suma, se le quita o se le cambia lo que dice', async () => {
  for (const [message, note] of [['en el aviso del yoga recuérdame llevar agua', 'Llevar la toalla y agua'], ['ponle al aviso del yoga que lleve agua', 'Llevar la toalla y agua'], ['que el aviso del yoga diga que lleve el agua', 'Llevar la toalla y el agua'], ['avísame también media hora antes del yoga que lleve agua', 'Llevar la toalla y agua'],
    ['y que lleve agua', 'Llevar la toalla y agua'], ['y que no se me olvide el agua', 'Llevar la toalla y el agua'], ['y el agua', 'Llevar la toalla y el agua'], ['y que lleve agua, el mat y el gorro', 'Llevar la toalla, agua, el mat y el gorro'], ['cambia la toalla por el mat', 'Llevar el mat'], ['ya no hace falta la toalla, mejor el mat', 'Llevar el mat']]) {
    const extra = { events: held('Llevar la toalla'), history: just, ...app }
    assert.deepEqual(says(await send(message, [change({ sourceText: '' })], extra)), gives(note, told(note)), message)
    assert.deepEqual(says(await chat(message, 'Claro, te lo recuerdo.', extra)), gives(note, told(note)), `${message}, y la IA no trajo nada`)
    // Hasta la build 124 la app no manda qué dice cada aviso: se sabe por lo que Focus contó.
    assert.deepEqual(says(await send(message, [change({ sourceText: '' })], { ...extra, events: held(''), iosBuild: 124 })), gives(note, told(note)), `${message} (124)`)
  }
  for (const [message, note] of [['ya no hace falta la toalla', 'Llevar la toalla'], ['quita lo de la toalla del yoga', 'Llevar la toalla'], ['ya no me recuerdes llevar la toalla', 'Llevar la toalla']]) for (const action of [change({ alert: 'none' }), wireAction({ type: 'delete_event', title: 'Yoga', targetEventId: 'yog', dateISO: null, time: null, durationMinutes: 0, sourceText: '' })])
    assert.deepEqual(says(await send(message, [action], { events: held(note), ...app })), gives('', `En el aviso de las 18:30 ya no te recuerdo «${note}». Te aviso igual.`), message)
  assert.deepEqual(says(await send('ya no hace falta la toalla', [change()], { events: held('Llevar la toalla y agua'), ...app })), gives('Llevar agua', told('Llevar agua')))
  assert.deepEqual(says(await send('quita el aviso de la toalla', [change({ alert: 'none' })], { events: held('Llevar la toalla'), ...app })), [1, 1, 'yog', { reminderOffsets: [0], reminderNotes: [''] }, 'Ya no te aviso a las 18:30.'])
})

test('el texto va al aviso de la actividad que se nombra, y a todas las veces si se repite', async () => {
  const both = [...held('Llevar la toalla'), { id: 'ing', title: 'Clase de inglés', date: JUEVES, time: '5:00 PM', endTime: '6:00 PM', reminderOffsets: [60, 0], reminderNotes: ['Llevar el libro', ''] }]
  // Se venía hablando del yoga, y «el aviso de la clase» es el de la clase.
  for (const actions of [[change({ targetEventId: 'ing', title: 'Clase de inglés' })], [make('Llevar el cuaderno', '16:00', { type: 'create_reminder', dateISO: JUEVES, sourceText: '' })]]) {
    const out = await send('en el aviso de la clase recuérdame llevar el cuaderno', actions, { events: both, history: just, ...app })
    assert.deepEqual([out.calls, out.actions.map(({ id, updates }) => [id, updates]), out.follow_up_question], [1, [['ing', { reminderOffsets: [60, 0], reminderNotes: ['Llevar el libro y el cuaderno', ''] }]], 'En el aviso de las 16:00 te recuerdo «Llevar el libro y el cuaderno».'])
  }
  const weekly = held('Llevar la toalla', { repeats: 'todos los miércoles' })
  assert.deepEqual((await send('en el aviso del yoga recuérdame llevar agua', [change()], { events: weekly, ...app })).actions.map(({ id, scope }) => [id, scope]), [['yog', 'series']])
  assert.deepEqual((await send('en el aviso del yoga de mañana recuérdame llevar agua', [change()], { events: weekly, ...app })).actions.map(({ id, scope }) => [id, scope]), [['yog', undefined]])
  // Uno que ya sonó no lo va a decir: lo dice el que falta.
  const late = await send('en el aviso del yoga recuérdame llevar agua', [change()], { events: held('', { date: '2026-12-29' }), ...app, clientNow: Date.parse('2026-12-29T18:40:00-03:00') })
  assert.deepEqual([late.actions[0].updates, late.follow_up_question], [{ reminderOffsets: [30, 0], reminderNotes: ['', 'Llevar agua'] }, 'En el aviso de las 19:00 te recuerdo «Llevar agua».'])
})

test('con otro pedido en el mismo mensaje se hacen los dos', async () => {
  const extra = { events: held('Llevar la toalla'), ...app }, message = 'mueve el yoga a las 8 y en el aviso recuérdame llevar agua'
  const moved = await send(message, [change({ time: '20:00' })], extra)
  assert.deepEqual([moved.calls, moved.actions.map(({ id, updates }) => [id, updates]), moved.follow_up_question], [1, [['yog', { time: '8:00 PM', reminderOffsets: [30, 0], reminderNotes: ['Llevar la toalla y agua', ''] }]], 'En el aviso de las 19:30 te recuerdo «Llevar la toalla y agua».'])
  for (const actions of [[task('Comprar pilas')], [change(), task('Comprar pilas')], [task('Llevar agua'), task('Comprar pilas')]]) {
    const out = await send('en el aviso del yoga recuérdame llevar agua y anota comprar pilas', actions, extra)
    assert.deepEqual([out.calls, out.actions.map(({ task: made, updates }) => made?.label || updates.reminderNotes[0]), out.follow_up_question], [1, ['Comprar pilas', 'Llevar la toalla y agua'], told('Llevar la toalla y agua')])
  }
  // Si la IA olvida lo otro, se dice.
  assert.match((await send('en el aviso del yoga recuérdame llevar agua y anota comprar pilas', [change()], extra)).follow_up_question, /te recuerdo «Llevar la toalla y agua»\. Me faltó esto: «anota comprar pilas»\. ¿Lo hago\?$/)
})

test('lo que no es para el aviso no se vuelve su texto', async () => {
  const extra = { events: held('Llevar la toalla'), history: just, ...app }
  for (const [message, ...actions] of [['y agenda pilates', change()], ['y muévelo a las 8', change({ time: '20:00' })], ['y la natación también', make('Natación', null, { dateISO: null })], ['y mi hermana también', change({ title: 'Yoga con mi hermana' })], ['y gracias', change()], ['que dure una hora y media', change({ durationMinutes: 90 })], ['y que venga Leo', change({ title: 'Yoga con Leo' })],
    ['recuérdame comprar agua', task('Comprar agua')], ['recuérdame mañana a las 9 llevar los papeles', make('Llevar los papeles', '09:00', { type: 'create_reminder' })], ['quita el aviso del yoga', change({ alert: 'none' })], ['cambia el yoga por pilates', change({ title: 'Pilates' })], ['ya compré la toalla', change()], ['no encuentro la toalla', change()], ['y que no me avise', change({ alert: 'none' })]]) {
    const out = await send(message, actions, extra)
    assert.ok(!JSON.stringify([out.actions, out.proposed_actions]).includes('reminderNotes'), `${message}: ${JSON.stringify(out.actions)}`)
  }
  // Una pregunta de la IA por algo que no se sabe no se contesta sola.
  assert.equal((await ask('y la natación también', wirePlan([], { mode: 'clarification', needsClarification: true, clarificationQuestion: '¿A qué hora es la natación?', userConfirmationText: '' }), { clientNow, tasks: [], repeats: true, alarms: true, ...extra })).reply, '¿A qué hora es la natación?')
})

test('«que no se me olvide…», otra hora y «deja de recordarme» tampoco son para ese aviso', async () => {
  const fresh = [just[0], { role: 'assistant', content: 'Listo, «Yoga» quedó mañana a las 19:00. Te aviso 10 minutos antes y a la hora.' }], plain = { events: [{ id: 'yog', title: 'Yoga', date: MAN, time: '7:00 PM' }], history: fresh, ...app }
  // La IA lo anotó como una tarea: es otra cosa.
  for (const [message, title] of [['que no se me olvide pagar la luz', 'Pagar la luz'], ['y que no se me olvide el regalo de Tomás', 'Regalo de Tomás'], ['que no se me olvide el informe', 'Informe']]) {
    const out = await send(message, [task(title)], plain)
    assert.deepEqual([out.calls, out.actions.map(({ type, task: made }) => [type, made?.label])], [1, [['add_task', title]]], message)
  }
  // Si lo anotó como algo que llevar, sí va en el aviso.
  for (const [message, title] of [['que no se me olvide llevar la toalla', 'Llevar la toalla'], ['y que no se me olvide el agua', 'Llevar agua']]) assert.deepEqual((await send(message, [task(title)], plain)).actions.map(({ id, updates }) => [id, updates?.reminderNotes]), [['yog', [title, '']]], message)
  for (const message of ['en una hora avísame que saque la carne', 'en la noche recuérdame sacar la basura', 'más rato recuérdame comprar pan', 'recuérdame la próxima semana llevar el auto', 'deja de recordarme la vitamina', 'para de avisarme del agua', 'recuérdame la dirección del dentista', 'cuando llegue a la casa recuérdame sacar la ropa']) for (const events of [plain.events, held('Llevar la toalla')]) for (const answer of [() => send(message, [change()], { ...plain, events }), () => chat(message, 'Claro, te lo recuerdo.', { ...plain, events })]) {
    const out = await answer()
    assert.ok(!JSON.stringify([out.actions, out.proposed_actions]).includes('reminderNotes'), `${message}: ${JSON.stringify(out.actions)}`)
  }
  // Ir al yoga es el yoga.
  assert.deepEqual((await send('cuando vaya al yoga recuérdame llevar agua', [change()], plain)).actions.map(({ updates }) => updates?.reminderNotes), [['Llevar agua', '']])
})

test('una propuesta abierta conserva el texto de su aviso', () => {
  const open = notes => sanitizePendingProposal({ id: 'p1', originalRequest: 'yoga mañana a las 7', actions: [{ type: 'add_event', event: { title: 'Yoga', date: MAN, time: '7:00 PM', reminderOffsets: [30], reminderNotes: notes } }] })?.actions[0].event.reminderNotes
  assert.deepEqual(open(['Llevar la toalla']), ['Llevar la toalla'])
  for (const wrong of [[3], 'x', ['a'.repeat(200)]]) assert.equal(open(wrong), undefined)
})

test('la app manda lo que dice cada aviso, y llega en su orden', () => {
  const [one, other] = sanitizeNovaRequest({ message: '¿qué tenía que llevar al yoga?', events: held('Llevar la toalla').concat(held('', { id: 'otro', reminderNotes: ['', 7, 'a'.repeat(300)] })) }).body.events
  assert.deepEqual([one.reminderOffsets, one.reminderNotes], [[30, 0], ['Llevar la toalla', '']])
  assert.ok(!other.reminderNotes || other.reminderNotes.every(note => typeof note === 'string' && note.length <= 120))
})
