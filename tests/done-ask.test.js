// «Ya saqué la basura», «ya fui a yoga»: cuenta que hizo algo que está en la agenda, y no en las tareas. Focus contestaba «no
// encontré esa tarea», o completaba otra. Los planes son los que devolvió la IA; los nombres y las agendas son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { MARKS_EVENTS, clearlyDone, doneEvent, stillThere, tellsDone } from '../api/_lib/doneAsk.js'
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
  for (const text of ['ya no voy a yoga', 'ya voy saliendo', 'todavía no saco la basura', 'no alcancé a ir al banco', '¿ya saqué la basura?', 'ya casi termino', 'ya viene mi hermano', 'ya tengo hora con el dentista el jueves a las 5', 'recuérdame sacar la basura', 'avísame cuando ya haya pagado', 'ya, agéndalo', 'ya, el jueves a las 8', 'ya que estás, anota pan', 'la pastilla es hasta que termine la caja',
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

test('contestarle «listo» a su aviso también la marca, y una propuesta puede traerla', () => {
  const body = { events: [trash], tasks: [], alerts: { on: true, last: { id: 'basura', title: 'Sacar la basura', text: 'Es hora de sacar la basura.', minutesAgo: 2 } }, clientNow }
  const note = (text, title) => nowNote(text, title ? { ...body, events: [{ ...trash, title }], alerts: { on: true, last: { ...body.alerts.last, title } } } : body, { ...context, currentTime24: '20:02' }, [])
  for (const text of ['ya la saqué', 'listo', 'listo, ya la saqué', 'sí, ya la saqué recién']) assert.match(note(text), /márcala con complete_task, targetEventId=basura, targetTaskId=null, done=true/, text)
  for (const text of ['ya voy', 'ya la saco', 'todavía no la saco']) assert.doesNotMatch(note(text), /complete_task/, text)
  // «Ya llegué» a una reunión es que empieza; a «Llegar al aeropuerto», que lo cumplió.
  assert.doesNotMatch(note('ya llegué', 'Reunión con Ana'), /complete_task/); assert.match(note('ya llegué', 'Llegar al aeropuerto'), /complete_task/)
  assert.deepEqual(draftsFromLabels(['Completar: Sacar la basura', 'Completar: Pagar la luz'], { events: [trash], tasks: [light], today: HOY }), [{ type: 'complete_event', id: 'basura', done: true }, { type: 'complete_task', id: 'luz', done: true }])
})
