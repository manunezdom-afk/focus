// «Ya saqué la basura», «ya fui a yoga»: cuenta que hizo algo que está en la agenda, y no en las tareas. Focus contestaba «no
// encontré esa tarea», o completaba otra. Los planes son los que devolvió la IA; los nombres y las agendas son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { MARKS_EVENTS, alsoDone, clearlyDone, doneEvent, doneNote, goingToDo, missedEvents, plainly, recalledEvents, recalledFor, stillThere, tellsDone, undoneEvents, withoutFalseDone } from '../api/_lib/doneAsk.js'
import { draftsFromLabels } from '../api/_lib/novaPendingReview.js'
import { nowNote } from '../api/_lib/nowAsk.js'
import { acceptedAsk } from '../api/_lib/yesAsk.js'

const HOY = '2026-12-28', MAN = '2026-12-29', MIE = '2026-12-30', VIE = '2027-01-01'
const clientNow = Date.parse('2026-12-28T17:05:00-03:00') // lunes
const context = { todayISO: HOY, tomorrow: MAN, currentTime24: '17:05' }
const e = (id, title, date, time, rest = {}) => ({ id, title, date, time, ...rest }), t = (id, label, date) => ({ id, label, done: false, ...(date ? { date } : {}) })
const said = lines => lines.map(([role, content], index) => ({ role, content, at: clientNow - (lines.length - index) * 40000 }))
const talk = (message, plan, { events = [], tasks = [], history = [], ...extra } = {}) => ask(message, plan, { clientNow, events, tasks, history: said(history), repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: MARKS_EVENTS, ...extra })
const did = (sourceText, ids = {}, rest = {}) => wireAction({ type: 'complete_task', title: '', sourceText, targetEventId: null, targetTaskId: null, done: true, ...ids, ...rest })
const all = out => [...out.actions, ...out.proposed_actions]
const told = out => [out.reply, out.follow_up_question].filter(Boolean).join(' ')
const trash = e('basura', 'Sacar la basura', HOY, '8:00 PM'), bank = e('banco', 'Llamar al banco', HOY, '5:30 PM'), light = t('luz', 'Pagar la luz', HOY)
const gym = [e('gym1', 'Yoga', MIE, '7:30 PM', { repeats: 'los miércoles y viernes' }), e('gym2', 'Yoga', VIE, '7:30 PM', { repeats: 'los miércoles y viernes' })]
const pill = [e('pas1', 'Tomar la pastilla', HOY, '9:00 PM', { repeats: 'todos los días' }), e('pas2', 'Tomar la pastilla', MAN, '9:00 PM', { repeats: 'todos los días' })]

test('cuándo cuenta que ya lo hizo', () => {
  for (const text of ['ya saqué la basura', 'ya saque la basura', 'ya me tomé la pastilla', 'listo ya llamé al banco', 'fui a yoga', 'terminé el informe', 'acabo de pagar el arriendo', 'ya está pagado el arriendo', 'hoy ya entrené', 'márcalo como hecho', 'listo, ya lo hice', 'hice los bloques del martes y el miércoles', 'llegué del dentista recién', 'ya salí de la reunión']) assert.equal(tellsDone(text), true, text)
  for (const text of ['ya no voy a yoga', 'ya voy saliendo', 'todavía no saco la basura', 'no alcancé a ir al banco', '¿ya saqué la basura?', 'ya casi termino', 'ya viene mi hermano', 'ya tengo hora con el dentista el jueves a las 5', 'recuérdame sacar la basura', 'avísame cuando ya haya pagado', 'ya, agéndalo', 'ya, el jueves a las 8', 'ya que estás, anota pan', 'la pastilla es hasta que termine la caja', 'el yoga de los sábados a las 9 y que pilates termine en marzo', 'que el taller acabe el 30 de junio',
    // Recién empieza: no la termina.
    'ya llegué a yoga', 'ya entré a la reunión', 'ya empecé a estudiar', 'ya partí al dentista']) assert.equal(tellsDone(text), false, text)
})

test('qué actividad es: la de hoy, el encargo que hizo antes, o ninguna', () => {
  const events = [trash, bank, ...gym, ...pill, e('den', 'Dentista', '2027-01-18', '5:00 PM'), e('arr', 'Pagar el arriendo', '2027-01-05', '9:00 AM', { repeats: 'el 5 de cada mes' }), e('paula', 'Reunión con Paula', HOY, '6:30 PM'), e('b1', 'Trabajar en el informe', MAN, '8:00 AM'), e('b2', 'Trabajar en el informe', MIE, '8:00 AM')]
  const which = (message, action = {}) => { const found = doneEvent(action, { message, events, context }); return found ? found.event ? found.event.id : found.next ? `sigue ${found.next.id}` : `pregunta ${found.asks.id}` : null }
  for (const [text, want, action] of [['ya saqué la basura', 'basura'], ['ya me tomé la pastilla', 'pas1'], ['listo ya llamé al banco', 'banco'], ['ya pagué el arriendo', 'arr'], ['ya tuve la reunión con Paula', 'paula'],
    // Hoy no tocaba, o puede ser otra cita: no se marca ninguna.
    ['ya fui a yoga', 'sigue gym1'], ['ya fui al dentista', 'pregunta den'], ['ya tuve la reunión con Diego', null], ['ya compré el pan', null], ['oye ya fui a yoga, así que hoy me queda la reunión con Paula nomás', 'sigue gym1'],
    ['hice los bloques del martes 29 y miércoles 30', 'b1', { targetEventId: 'b1', confidence: 'high' }], ['hice los bloques del martes 29 y miércoles 30', 'b2', { targetEventId: 'b2', confidence: 'high' }]]) assert.equal(which(text, action), want, text)
  assert.equal(clearlyDone('ya hablé con Paula de la reunión', events.find(event => event.id === 'paula')), false)
  assert.equal(clearlyDone('ya tuve la reunión con Paula', events.find(event => event.id === 'paula')), true)
})

test('«ya saqué la basura» la marca como hecha, aunque la IA buscara una tarea', async () => {
  const text = 'ya saqué la basura'
  // Con su identidad, en el campo equivocado, sin ninguna, sin cambios o queriendo borrarla.
  for (const action of [did(text, { targetEventId: 'basura' }), did(text, { targetTaskId: 'basura' }), did(text, {}, { confidence: 'low' }), wireAction({ type: 'edit_event', title: '', targetEventId: 'basura', sourceText: text }), wireAction({ type: 'delete_event', title: '', targetEventId: 'basura', sourceText: text })]) {
    const out = await talk(text, wirePlan([action]), { events: [trash], tasks: [light] })
    assert.deepEqual(out.actions.map(({ type, id, done }) => [type, id, done]), [['complete_event', 'basura', true]]); assert.equal(out.proposed_actions.length, 0); assert.equal(out.calls, 1)
  }
  // No completa otra tarea en su lugar.
  const call = await talk('listo ya llamé al banco', wirePlan([did('listo ya llamé al banco', { targetTaskId: 'luz' })]), { events: [bank], tasks: [light] })
  assert.deepEqual(call.actions.map(action => [action.type, action.id]), [['complete_event', 'banco']])
  // La tarea sigue siendo la tarea.
  const paid = await talk('ya pagué la luz', wirePlan([did('ya pagué la luz', { targetTaskId: 'luz' })]), { events: [trash], tasks: [light] })
  assert.deepEqual(paid.actions.map(action => [action.type, action.id]), [['complete_task', 'luz']])
})

test('de lo que se repite, la de hoy; y con otra cosa en el mismo mensaje, las dos', async () => {
  const text = 'ya me tomé la pastilla', out = await talk(text, wirePlan([did(text, { targetEventId: 'pas2' })]), { events: pill })
  assert.deepEqual(out.actions.map(action => [action.type, action.id]), [['complete_event', 'pas1']])
  const both = 'ya saqué la basura, y mueve la cena a las 9 y media', dinner = e('cena', 'Cena con Leo', HOY, '9:00 PM')
  const two = await talk(both, wirePlan([did('ya saqué la basura', { targetEventId: 'basura' }), wireAction({ type: 'edit_event', title: '', targetEventId: 'cena', time: '21:30', sourceText: 'mueve la cena a las 9 y media' })]), { events: [trash, dinner] })
  assert.deepEqual(two.actions.map(action => [action.type, action.id]), [['complete_event', 'basura'], ['edit_event', 'cena']])
  // Hoy no tocaba: no se marca la del miércoles.
  const went = await talk('ya fui a yoga', wirePlan([did('ya fui a yoga', { targetEventId: 'gym1' })]), { events: gym })
  assert.deepEqual(all(went), []); assert.equal(told(went), '¡Bien! «Yoga» vuelve el miércoles 30 a las 19:30.')
})

test('una app anterior no sabe marcarla: se le dice que sigue ahí y se ofrece quitarla', async () => {
  const text = 'ya saqué la basura'
  for (const iosBuild of [MARKS_EVENTS - 1, null]) {
    const out = await talk(text, wirePlan([did(text, { targetEventId: 'basura' })], { userConfirmationText: 'Listo, marqué la basura como hecha.' }), { events: [trash], tasks: [light], iosBuild })
    assert.deepEqual(all(out), []); assert.equal(out.reply, '¡Bien! «Sacar la basura» sigue en tu agenda hoy a las 20:00. ¿Lo quito para que no te avise?')
  }
  assert.equal(stillThere([e('x', 'Almuerzo', HOY, '1:00 PM')], context), '¡Bien! Eso ya quedó atrás en tu agenda, así que no hay nada que cambiar.')
  assert.doesNotMatch(stillThere([trash], context, { on: false }), /avise/)
})

test('de lo que se repite, un «sí» quita solo la de ese día', async () => {
  assert.equal(stillThere([pill[0]], context), '¡Bien! «Tomar la pastilla» sigue en tu agenda hoy a las 21:00. ¿Quito solo la de hoy para que no te avise?')
  assert.match(stillThere([pill[1]], context), /¿Quito solo la de mañana para que no te avise\?$/); assert.match(stillThere([gym[0]], context), /¿Quito solo la del miércoles 30 para que no te avise\?$/)
  assert.match(stillThere([trash, pill[0]], context), /¿Quito solo esas para que no te avisen\?$/)
  const offer = question => [['user', 'ya me tomé la pastilla'], ['assistant', `¡Bien! «Tomar la pastilla» sigue en tu agenda hoy a las 21:00. ${question}`]]
  const erase = (sourceText, id = 'pas1') => wireAction({ type: 'delete_event', title: '', targetEventId: id, sourceText })
  const gone = async (text, question, id) => (await talk(text, wirePlan([erase(text, id)]), { events: pill, history: offer(question), iosBuild: MARKS_EVENTS - 1, discussedEventIds: ['pas1'] })).proposed_actions.map(({ type, id, scope }) => [type, id, scope || 'una'])
  const today = '¿Quito solo la de hoy para que no te avise?'
  for (const text of ['sí', 'ya, quítala', 'dale']) assert.deepEqual(await gone(text, today), [['delete_event', 'pas1', 'una']], text)
  // Aunque la IA apunte a la de mañana, es la de hoy. Si pide todas, todas.
  assert.deepEqual(await gone('ya, quítala', today, 'pas2'), [['delete_event', 'pas1', 'una']])
  assert.deepEqual(await gone('quítalas todas', today), [['delete_event', 'pas1', 'series']])
  // «¿Lo quito?», de algo que Focus nombró con un solo día, también es esa. Si habló de la rutina, entera.
  assert.deepEqual(await gone('sí', '¿Lo quito para que no te avise?'), [['delete_event', 'pas1', 'una']])
  const routine = await talk('sí', wirePlan([erase('sí')]), { events: pill, history: [['user', 'ya no necesito la pastilla'], ['assistant', '«Tomar la pastilla» está todos los días a las 21:00. ¿La borro?']], iosBuild: MARKS_EVENTS - 1, discussedEventIds: ['pas1'] })
  assert.deepEqual(routine.proposed_actions.map(({ id, scope }) => [id, scope]), [['pas1', 'series']])
  assert.equal(acceptedAsk('sí', said(offer(today)), { events: pill }, context).message, 'sí. Quita solo la de hoy para que no te avise: «Tomar la pastilla».')
})

const marks = out => out.actions.map(({ type, id, done }) => [type, id, done])
const wasTrash = { id: 'basura', title: 'Sacar la basura', date: HOY, time: '8:00 PM' }, receipt = [['user', 'ya saqué la basura'], ['assistant', 'Completé «Sacar la basura».']]

test('«al final no la saqué» la deja otra vez pendiente, diga lo que diga la IA', async () => {
  for (const text of ['no, al final no la saqué', 'me equivoqué, todavía no', 'desmárcala', 'déjala pendiente', 'al final no saqué la basura', 'no la he sacado']) {
    const again = wireAction({ type: 'create_task', title: 'Sacar la basura', sourceText: text })
    for (const plan of [wirePlan([], { mode: 'chat_only', userConfirmationText: 'Entendido, la dejo pendiente.' }), wirePlan([again])]) {
      assert.deepEqual(marks(await talk(text, plan, { doneEvents: [wasTrash], history: receipt })), [['complete_event', 'basura', false]], text)
    }
  }
  // La tarea del mismo nombre también vuelve, y lo demás del mensaje se hace igual.
  const task = { ...t('tb', 'Sacar la basura'), done: true }, bread = wireAction({ type: 'create_task', title: 'Comprar pan', sourceText: 'anota comprar pan' })
  assert.deepEqual(marks(await talk('no, al final no la saqué', wirePlan([did('no la saqué', { targetTaskId: 'tb' }, { done: false })]), { doneEvents: [wasTrash], tasks: [task], history: receipt })), [['complete_task', 'tb', false], ['complete_event', 'basura', false]])
  const more = await talk('al final no saqué la basura, y anota comprar pan', wirePlan([bread]), { doneEvents: [wasTrash], history: receipt })
  assert.deepEqual(more.actions.map(action => [action.type, action.id || action.task.label]), [['complete_event', 'basura'], ['add_task', 'Comprar pan']])
  // Una app anterior no manda lo hecho.
  assert.deepEqual(all(await talk('no, al final no la saqué', wirePlan([], { mode: 'chat_only', userConfirmationText: 'Entendido.' }), { history: receipt, iosBuild: MARKS_EVENTS - 1 })), [])
})

test('qué vuelve a quedar pendiente, y qué no', () => {
  const back = (message, { doneEvents = [wasTrash], events = [], history = receipt } = {}) => undoneEvents(message, { history: said(history), doneEvents, events, context }).map(event => event.id)
  for (const text of ['no me sirve el lunes', 'no', 'gracias', '¿no la saqué?', 'al final no la saqué, avísame a las 10', 'no puede venir Ana', 'no fui al banco pero compré el pan ayer con mi hermana y después pasamos a ver una película']) assert.deepEqual(back(text), [], text)
  const pills = [{ id: 'ayer', title: 'Tomar la pastilla', date: '2026-12-27', time: '9:00 PM' }], today = { ...pills[0], id: 'hoy', date: HOY }
  // La de hoy sigue ahí: «todavía no» no reabre la de ayer.
  assert.deepEqual(back('todavía no me tomo la pastilla', { doneEvents: pills, events: pill, history: [] }), [])
  assert.deepEqual(back('ayer no me tomé la pastilla', { doneEvents: pills, events: pill, history: [] }), ['ayer'])
  assert.deepEqual(back('al final no me la tomé', { doneEvents: [...pills, today], events: [pill[1]], history: [['assistant', 'Completé «Tomar la pastilla».']] }), ['hoy'])
  // Completó dos: con «ninguna» vuelven las dos; con «no la hice» no se sabe cuál.
  const two = { doneEvents: [wasTrash, today], history: [['assistant', 'Listo. Hice 2 cambios.\n\n• Completé «Sacar la basura».\n• Completé «Tomar la pastilla».']] }
  assert.deepEqual(back('al final no hice ninguna', two).sort(), ['basura', 'hoy']); assert.deepEqual(back('al final no la hice', two), []); assert.deepEqual(back('al final no la saqué', two), ['basura'])
})

test('«no alcancé, déjalo para mañana»: lo ya marcado se mueve, no se crea otro', async () => {
  const wasBank = { id: 'banco', title: 'Llamar al banco', date: HOY, time: '5:30 PM' }, called = [['user', 'listo, llamé al banco'], ['assistant', 'Completé «Llamar al banco».']]
  const move = async (text, action, extra = {}) => { const out = await talk(text, wirePlan([wireAction({ sourceText: text, ...action })]), { doneEvents: [wasTrash, wasBank], history: called, ...extra }); return all(out).map(({ type, id, updates }) => [type, id, updates]) }
  // La IA lo busca en las tareas, lo crea otra vez o ya lo reconoce.
  for (const action of [{ type: 'edit_task', title: 'Llamar al banco', dateISO: MAN }, { type: 'create_reminder', title: 'Llamar al banco', dateISO: MAN }, { type: 'edit_event', title: '', targetEventId: 'banco', dateISO: MAN }]) {
    assert.deepEqual(await move('no, al final no alcancé a llamar, déjalo para mañana', action), [['edit_event', 'banco', { date: MAN }]], action.type)
  }
  assert.deepEqual(await move('mentira, no pude llamar al banco. pásalo para mañana a las 11', { type: 'create_task', title: 'Llamar al banco', dateISO: MAN, time: '11:00' }), [['edit_event', 'banco', { time: '11:00 AM', date: MAN }]])
  // A las 17:05, «a las 10» es a las 10 de la noche, aunque la IA lea mañana en la mañana. Y suena a esa hora, no antes.
  assert.deepEqual(await move('al final no saqué la basura, avísame a las 10', { type: 'create_reminder', title: 'Sacar la basura', dateISO: MAN, time: '10:00' }), [['edit_event', 'basura', { time: '10:00 PM' }]])
})

test('para cuándo lo quiere, y qué de lo hecho vuelve a la vista', () => {
  const to = (message, extra = {}) => { const { dateISO, time } = recalledFor(wasTrash, message, { context: { ...context, ...extra.at }, ...extra }); return [dateISO, time] }
  assert.deepEqual(to('avísame a las 10', { time: '10:00', dateISO: MAN }), [HOY, '22:00']); assert.deepEqual(to('avísame a las 6'), [HOY, '18:00'])
  assert.deepEqual(to('déjalo para mañana'), [MAN, null]); assert.deepEqual(to('mañana a las 11', { time: '11:00' }), [MAN, '11:00']); assert.deepEqual(to('mañana a las 9'), [MAN, '21:00']); assert.deepEqual(to('mañana a las 9 de la mañana'), [MAN, '09:00'])
  // Ya no queda esa hora hoy.
  assert.deepEqual(to('avísame a las 10', { at: { currentTime24: '23:10' }, time: '10:00' }), [MAN, '10:00'])
  const back = (message, { doneEvents = [wasTrash], events = [], history = [] } = {}) => recalledEvents(message, { history: said(history), doneEvents, events, context }).map(event => event.id)
  for (const text of ['al final no saqué la basura, avísame a las 10', 'no alcancé a sacar la basura, lo hago mañana', 'borra la basura de hoy', 'cambia la basura para mañana']) assert.deepEqual(back(text), ['basura'], text)
  for (const text of ['recuérdame sacar la basura mañana a las 8', '¿ya saqué la basura?', 'ya saqué la basura', 'al final no saqué la basura', 'borra la reunión', 'mueve el dentista al jueves']) assert.deepEqual(back(text), [], text)
  assert.deepEqual(back('bórrala', { history: receipt }), ['basura']); assert.deepEqual(back('no, bórrala', { history: [['assistant', 'Listo, «Cena» quedó hoy a las 21:00.']] }), [])
  // Si le queda otra con ese nombre, se habla de esa, salvo que diga que no la hizo o nombre la de hoy.
  const yoga = { id: 'y', title: 'Yoga', date: HOY, time: '7:00 AM' }
  assert.deepEqual(back('mueve yoga al jueves', { doneEvents: [yoga], events: gym }), []); assert.deepEqual(back('al final no fui a yoga, pásalo para mañana', { doneEvents: [yoga], events: gym }), ['y']); assert.deepEqual(back('borra la yoga de hoy', { doneEvents: [yoga], events: gym }), ['y'])
})

test('contarlo dos veces no marca la de mañana', async () => {
  const text = 'ya me tomé la pastilla', done = [{ id: 'pas1', title: 'Tomar la pastilla', date: HOY, time: '9:00 PM' }]
  for (const plan of [wirePlan([did(text, { targetEventId: 'pas2' })]), wirePlan([], { mode: 'chat_only', userConfirmationText: '¡Bien hecho!' })]) {
    const out = await talk(text, plan, { events: [pill[1]], doneEvents: done })
    assert.deepEqual(all(out), []); assert.equal(told(out), '¡Bien! Ya habías completado «Tomar la pastilla».')
  }
  assert.deepEqual(marks(await talk('ya me tomé la pastilla de mañana', wirePlan([did('ya me tomé la pastilla de mañana', { targetEventId: 'pas2' })]), { events: [pill[1]], doneEvents: done })), [['complete_event', 'pas2', true]])
})

test('la tarea y su aviso son la misma cosa', async () => {
  const text = 'listo ya llamé al banco', call = t('tarea', 'Llamar al banco'), plan = wirePlan([did(text, { targetTaskId: 'tarea' })])
  assert.deepEqual(marks(await talk(text, plan, { events: [bank], tasks: [call] })), [['complete_task', 'tarea', true], ['complete_event', 'banco', true]])
  // Una app anterior la deja sonando: se dice, y se ofrece quitarla.
  const old = await talk(text, plan, { events: [bank], tasks: [call], iosBuild: MARKS_EVENTS - 1 })
  assert.deepEqual(marks(old), [['complete_task', 'tarea', true]]); assert.equal(old.follow_up_question, '¡Bien! «Llamar al banco» sigue en tu agenda hoy a las 17:30. ¿Lo quito para que no te avise?')
  const past = await talk(text, plan, { events: [{ ...bank, time: '4:00 PM' }], tasks: [call], iosBuild: MARKS_EVENTS - 1 })
  assert.deepEqual(marks(past), [['complete_task', 'tarea', true]]); assert.doesNotMatch(past.follow_up_question || '', /sigue en tu agenda/)
  // Sin nada con ese nombre en la agenda, solo la tarea.
  assert.deepEqual(marks(await talk(text, plan, { events: [trash], tasks: [call] })), [['complete_task', 'tarea', true]])
})

test('lo ya hecho se le cuenta a la IA solo si el mensaje va de eso', () => {
  const done = [wasTrash, { id: 'y', title: 'Yoga', date: HOY, time: '7:00 AM' }]
  for (const text of ['¿ya saqué la basura?', 'borra la basura', 'ya saqué la basura']) assert.match(doneNote(text, done, context), /YA LO HIZO.*«Sacar la basura» \(hoy a las 20:00\)\. ¿Lo hizo\? Sí/, text)
  for (const text of ['¿qué hice hoy?', '¿qué me falta para hoy?', '¿cómo voy hoy?', '¿cuántas cosas completé?']) assert.match(doneNote(text, done, context), /«Sacar la basura».*«Yoga» \(hoy a las 07:00\)/, text)
  for (const text of ['agéndame yoga mañana a las 7', 'dentista el jueves a las 5', 'gracias', '¿qué tiempo hace?']) assert.equal(doneNote(text, done, context), '', text)
  assert.equal(doneNote('¿qué hice hoy?', [], context), '')
})

test('«déjala como estaba» vuelve al día de antes, también si era de otro mes', async () => {
  const dentist = e('den', 'Dentista', '2027-01-18', '10:00 AM'), text = 'no, déjala como estaba'
  const out = await talk(text, wirePlan([wireAction({ type: 'edit_event', title: '', targetEventId: 'den', sourceText: text })]), { events: [dentist], discussedEventIds: ['den'],
    history: [['user', 'mueve el dentista al 18'], ['assistant', 'Actualicé «Dentista»: el lunes 18 de enero a las 10:00 (antes, el lunes 11 de enero a las 10:00).']] })
  assert.deepEqual(all(out).map(action => action.updates.date), ['2027-01-11'])
})

test('contestarle «listo» a su aviso también la marca, y una propuesta puede traerla', () => {
  const body = { events: [trash], tasks: [], alerts: { on: true, last: { id: 'basura', title: 'Sacar la basura', text: 'Es hora de sacar la basura.', minutesAgo: 2 } }, clientNow }
  const note = (text, title) => nowNote(text, title ? { ...body, events: [{ ...trash, title }], alerts: { on: true, last: { ...body.alerts.last, title } } } : body, { ...context, currentTime24: '20:02' }, [])
  for (const text of ['ya la saqué', 'listo', 'listo, ya la saqué', 'sí, ya la saqué recién']) assert.match(note(text), /márcala con complete_task, targetEventId=basura, targetTaskId=null, done=true/, text)
  for (const text of ['ya voy', 'ya la saco', 'todavía no la saco']) assert.doesNotMatch(note(text), /complete_task/, text)
  // «Ya llegué» a una reunión es que empieza; a «Llegar al aeropuerto», que lo cumplió.
  assert.doesNotMatch(note('ya llegué', 'Reunión con Ana'), /complete_task/); assert.match(note('ya llegué', 'Llegar al aeropuerto'), /complete_task/)
  assert.deepEqual(draftsFromLabels(['Completar: Sacar la basura', 'Completar: Pagar la luz'], { events: [trash], tasks: [light], today: HOY }), [{ type: 'complete_event', id: 'basura', done: true }, { type: 'complete_task', id: 'luz', done: true }])
})

test('lo que cuenta se separa de lo que pregunta', () => {
  for (const [text, want] of [['ya regué las plantas y lo del banco listo, ¿qué me falta hacer hoy?', true], ['¿qué hice hoy? ya fui a yoga', true], ['¿ya saqué la basura?', false], ['ya saqué la basura, ¿cierto?', false], ['ya la saqué, no?', false]]) assert.equal(tellsDone(plainly(text)), want, text)
})

test('si dio varias por hechas se marcan todas, y solo esas', () => {
  const items = [e('plantas', 'Regar las plantas', HOY, '7:00 PM'), bank, e('cena', 'Cena con Leo', HOY, '9:30 PM'), t('tarea', 'Llamar al banco'), light, t('informe', 'Terminar el informe')]
  const which = text => alsoDone(text, { items, context }).map(item => item.id)
  for (const [text, want] of [['ya regué las plantas y lo del banco listo', ['plantas', 'banco', 'tarea']], ['listo, pagué la luz y regué las plantas', ['plantas', 'luz']], ['ya llamé al banco, la luz pagada', ['banco', 'tarea', 'luz']], ['ya terminé el informe', ['informe']],
    ['ya fui a yoga, necesito el informe listo', []], ['ya regué las plantas, me falta el banco', ['plantas']], ['ya vi lo del banco', []], ['ya hablé con Leo de la cena', []], ['ya llamé al banco, recuérdame que pague la luz', ['banco', 'tarea']]]) assert.deepEqual(which(text), want, text)
})

test('la IA contesta sin marcar nada, o marca una de dos: se marcan igual, y contesta lo que le preguntaron', async () => {
  const text = 'ya regué las plantas y lo del banco listo, ¿qué me falta hacer hoy?', events = [e('plantas', 'Regar las plantas', HOY, '7:00 PM'), bank], tasks = [t('tarea', 'Llamar al banco'), light], falta = 'Hoy te falta pagar la luz.'
  for (const plan of [wirePlan([], { mode: 'chat_only', userConfirmationText: falta }), wirePlan([did('lo del banco listo', { targetTaskId: 'tarea' })], { userConfirmationText: falta })]) {
    const out = await talk(text, plan, { events, tasks })
    assert.deepEqual(marks(out).map(([, id]) => id).sort(), ['banco', 'plantas', 'tarea']); assert.equal(out.proposed_actions.length, 0); assert.match(told(out), /pagar la luz/)
  }
})

test('«me la tomo a las 9» no la da por tomada, y lo que ya avisa a esa hora no obliga a confirmar lo demás', async () => {
  const text = 'ya, la pastilla me la tomo a las 9', trashDone = { doneEvents: [wasTrash], history: [['user', 'La basura ya la saqué, la pastilla todavía no'], ['assistant', 'Completé «Sacar la basura».']] }
  const later = await talk(text, wirePlan([wireAction({ type: 'edit_event', title: '', targetEventId: 'pas1', sourceText: text, time: '21:00', alert: 'notification' })]), { events: pill, ...trashDone })
  assert.deepEqual(all(later), []); assert.match(told(later), /21:00/)
  const both = 'La basura ya la saqué, la pastilla todavía no. Avísame a las 9 porfa'
  for (const rest of [{ time: '21:00' }, { reminderOffsetMinutes: 0 }, { alert: 'notification' }, { time: '21:00', alert: 'notification' }]) {
    const out = await talk(both, wirePlan([did('La basura ya la saqué', { targetEventId: 'basura' }), wireAction({ type: 'edit_event', title: '', targetEventId: 'pas1', sourceText: 'Avísame a las 9 porfa', ...rest })]), { events: [trash, ...pill] })
    assert.deepEqual(out.actions.map(action => [action.type, action.id]), [['complete_event', 'basura']], JSON.stringify(rest)); assert.equal(out.proposed_actions.length, 0); assert.match(out.follow_up_question, /Te aviso .*a las 21:00/)
  }
})

test('«todavía no me la tomo, avísame a las 9», y estaba marcada: vuelve a estar pendiente', async () => {
  const done = [{ id: 'pas1', title: 'Tomar la pastilla', date: HOY, time: '9:00 PM' }], history = [['user', 'ya me tomé la pastilla'], ['assistant', 'Completé «Tomar la pastilla».']]
  for (const text of ['pero todavía no me la tomo po, era a las 9 avísame nomás', 'ya bueno avísame a las 9 entonces, todavía no me la tomo']) {
    const out = await talk(text, wirePlan([wireAction({ type: 'create_reminder', title: 'Tomar la pastilla', sourceText: text, dateISO: HOY, time: '21:00', alert: 'notification' })]), { events: [pill[1]], doneEvents: done, history })
    assert.deepEqual(marks(out), [['complete_event', 'pas1', false]], text)
  }
})

test('«quedó hecho el de hoy, y mañana mando el otro»: habla de lo que ya está así', async () => {
  const mail = { events: [e('manana', 'Mandar el correo a Diego', MAN, '10:00 AM')], tasks: [t('tarea', 'Mandar el correo a Diego')], doneEvents: [{ id: 'hoy', title: 'Mandar el correo a Diego', date: HOY, time: '4:00 PM' }] }
  const text = 'ah ya entonces quedó hecho el de hoy a las 4, y mañana mando el otro a las 10 po'
  const again = wireAction({ type: 'create_event', title: 'Mandar el correo a Diego', sourceText: 'mañana mando el otro a las 10', dateISO: MAN, time: '10:00' })
  for (const plan of [wirePlan([did('quedó hecho el de hoy a las 4', { targetTaskId: 'tarea' })]), wirePlan([again]), wirePlan([did('quedó hecho el de hoy a las 4', { targetTaskId: 'tarea' }), again])]) assert.deepEqual(all(await talk(text, plan, mail)), [])
  // «Otra a las 9» sí suma una.
  const more = await talk('agéndame otra pastilla mañana a las 9 de la noche', wirePlan([wireAction({ type: 'create_event', title: 'Tomar la pastilla', sourceText: 'agéndame otra pastilla mañana a las 9 de la noche', dateISO: MAN, time: '21:00' })]), { events: [pill[1]] })
  assert.deepEqual(all(more).map(action => action.type), ['add_event'])
})

test('lo de esta mañana que no hizo, para mañana: es el mismo, con su hora', async () => {
  const yoga = e('yoga', 'Yoga', HOY, '7:00 AM', { endTime: '8:00 AM' }), text = 'ah verdad, el yoga de la mañana no lo hice, déjalo pa mañana también?'
  assert.deepEqual(missedEvents(text, { events: [yoga, trash], context }).map(event => event.id), ['yoga'])
  for (const other of ['el yoga de la mañana estuvo bueno', 'agéndame yoga mañana a las 7', 'todavía no saco la basura']) assert.deepEqual(missedEvents(other, { events: [yoga, trash], context }), [], other)
  const out = await talk(text, wirePlan([wireAction({ type: 'create_event', title: 'Yoga', sourceText: text, dateISO: MAN, time: null })]), { events: [yoga, trash] })
  assert.deepEqual(all(out).map(action => [action.type, action.id, action.updates]), [['edit_event', 'yoga', { date: MAN }]])
})

test('lo que va a hacer, y ya está anotado, no se da por hecho ni se anota otra vez', async () => {
  const yoga = e('yoga', 'Yoga', HOY, '9:00 PM'), plants = e('plantas', 'Regar las plantas', HOY, '7:00 PM'), dinner = e('cena', 'Hacer la cena', HOY, '9:00 PM')
  for (const [text, item, want] of [['ya, saco la basura altiro y después me tomo la pastilla a las 9', trash, true], ['ya, saco la basura altiro y después me tomo la pastilla a las 9', pill[0], true], ['voy a yoga', yoga, true], ['voy a sacar la basura', trash, true], ['ahora pago la luz', light, true], ['riego las plantas y listo', plants, true], ['ahora hago la cena', dinner, true], ['sacaré la basura en un rato', trash, true],
    // Otra hora, otro día, un pedido o algo que ya pasó: no es de aquí.
    ['saco la basura a las 10', trash, false], ['mañana saco la basura', trash, false], ['ya saqué la basura', trash, false], ['no saco la basura hoy', trash, false], ['recuérdame que saco la basura', trash, false], ['me tomo la pastilla a las 8', pill[0], false], ['el yoga estuvo bueno', yoga, false]]) assert.equal(goingToDo(text, item, { context }), want, text)
  const text = 'ya, saco la basura altiro y después me tomo la pastilla a las 9', act = (type, sourceText, rest) => wireAction({ type, title: '', sourceText, targetEventId: null, targetTaskId: null, ...rest })
  for (const plan of [[did('saco la basura altiro', { targetEventId: 'basura' }), act('edit_event', 'me tomo la pastilla a las 9', { targetEventId: 'pas1', time: '21:00' })], [act('edit_event', 'saco la basura altiro', { targetEventId: 'basura', time: '20:12' })], [act('create_event', 'saco la basura altiro', { title: 'Sacar la basura', dateISO: HOY, time: '20:12' })], [act('create_task', 'saco la basura altiro', { title: 'Sacar la basura', dateISO: HOY })]]) {
    const out = await talk(text, wirePlan(plan), { events: [trash, ...pill], clientNow: Date.parse('2026-12-28T20:12:00-03:00') })
    assert.deepEqual(all(out), [], JSON.stringify(plan[0].type)); assert.equal(out.mode, 'chat_only'); assert.doesNotMatch(told(out), /No encontré|quedó hech/)
  }
  // La IA completó otra cosa: tampoco vale.
  const two = await talk('voy a sacar la basura y pago la luz altiro', wirePlan([did('pago la luz altiro', { targetTaskId: 'luz' })]), { events: [trash], tasks: [light] })
  assert.deepEqual(all(two), [])
})

test('no dice «hecha» si no lo está', () => {
  const items = [trash, light], ready = [{ id: 'y', title: 'Yoga', date: HOY }]
  assert.equal(withoutFalseDone('Basura marcada como hecha. Te aviso a las 21:00.', { items, ready }), 'Te aviso a las 21:00.')
  for (const text of ['Yoga quedó hecho hoy.', 'Cuando la basura esté lista, dime.', '¿Marco la basura como hecha?', 'Te falta pagar la luz.', '']) assert.equal(withoutFalseDone(text, { items, ready }), text, text)
})

test('lo que ya está hoy en la agenda, o entre sus tareas, no se anota dos veces', async () => {
  const again = source => wirePlan([wireAction({ type: 'create_task', title: 'Sacar la basura', sourceText: source, dateISO: HOY })])
  assert.deepEqual(all(await talk('tengo que sacar la basura hoy', again('tengo que sacar la basura hoy'), { events: [trash] })), [])
  assert.deepEqual(all(await talk('ya, aplícala no más', again('ya, aplícala no más'), { tasks: [t('basura', 'Sacar la basura', HOY)], history: [['user', 'saco la basura igual'], ['assistant', 'Tarea «Sacar la basura» agregada.']] })), [])
  // Si la pide como tarea, va.
  assert.deepEqual(all(await talk('anota sacar la basura como tarea hoy', again('anota sacar la basura como tarea hoy'), { events: [trash] })).map(action => action.type), ['add_task'])
  // Sin nombre y apuntando a una que ya está: cambia esa.
  const moved = await talk('deja pagar la luz para mañana', wirePlan([wireAction({ type: 'create_task', title: '', sourceText: 'deja pagar la luz para mañana', targetTaskId: 'luz', dateISO: MAN })]), { tasks: [light] })
  assert.deepEqual(all(moved).map(action => [action.type, action.id, action.updates.date]), [['edit_task', 'luz', MAN]])
})

test('«avísame más ratito… a las 9 y media» corre la de hoy, y la de todos los días sigue igual', async () => {
  const at = clock => ({ clientNow: Date.parse(`2026-12-28T${clock}:00-03:00`) }), text = 'a las 9 y media porfa'
  const history = [['user', 'todavía no me tomo la pastilla, avísame más ratito porfa'], ['assistant', '¿A qué hora quieres que te avise para tomar la pastilla?']]
  const again = wirePlan([wireAction({ type: 'create_reminder', title: 'Tomar la pastilla', sourceText: text, dateISO: MAN, time: '09:30' })])
  const out = await talk(text, again, { events: pill, history, ...at('20:10') })
  assert.deepEqual(all(out).map(action => [action.type, action.id, action.updates.time, action.scope]), [['edit_event', 'pas1', '9:30 PM', undefined]])
  // Lo mismo si la IA lo escribe como un cambio de aviso.
  for (const extra of [{ reminderOffsetMinutes: 30 }, { alert: 'notification' }]) {
    const said = 'avísame a las 9 y media de la pastilla', edit = wirePlan([wireAction({ type: 'edit_event', title: '', sourceText: said, targetEventId: 'pas1', dateISO: null, time: null, ...extra })])
    assert.deepEqual(all(await talk(said, edit, { events: pill, ...at('20:10') })).map(action => [action.updates.time, action.updates.reminderOffsets, action.scope]), [['9:30 PM', [0], undefined]])
  }
  // «Todos los días» sí es de todos los días.
  const ever = 'la pastilla pásala a las 10 todos los días', daily = await talk(ever, wirePlan([wireAction({ type: 'edit_event', title: '', sourceText: ever, targetEventId: 'pas1', dateISO: null, time: '22:00' })]), { events: pill, ...at('20:10') })
  assert.deepEqual(all(daily).map(action => [action.updates.time, action.scope]), [['10:00 PM', 'series']])
  // Antes de la hora es un aviso, y una cita no se corre por pedir que le avisen.
  const early = 'avísame a las 8 y media de la pastilla', soon = await talk(early, wirePlan([wireAction({ type: 'create_reminder', title: 'Tomar la pastilla', sourceText: early, dateISO: HOY, time: '20:30' })]), { events: pill, ...at('20:10') })
  assert.deepEqual(all(soon).map(action => [action.type, action.updates.time, action.updates.reminderOffsets]), [['edit_event', undefined, [30]]])
})

test('la tarea y su actividad se completan una sola vez, aunque la IA lo escriba dos', async () => {
  const text = 'ya regué las plantas y lo del banco listo, qué me falta hacer hoy?', bank = e('banco', 'Llamar al banco', HOY, '5:30 PM'), plants = e('plantas', 'Regar las plantas', HOY, '7:00 PM')
  const twice = [did('lo del banco listo', { targetTaskId: 't-banco' }), did('lo del banco listo', { targetTaskId: 't-banco' })]
  const out = await talk(text, wirePlan(twice, { userConfirmationText: 'Hoy te falta pagar la luz.' }), { events: [bank, plants], tasks: [light, t('t-banco', 'Llamar al banco', HOY)], clientNow: Date.parse('2026-12-28T20:05:00-03:00') })
  assert.deepEqual(all(out).map(action => `${action.type} ${action.id}`).sort(), ['complete_event banco', 'complete_event plantas', 'complete_task t-banco'])
  assert.match(out.follow_up_question, /pagar la luz/)
})
