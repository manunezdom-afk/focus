// A las 00:30, «ya me tomé la pastilla» marcaba la de las 21:00 del día que recién empezaba, y esa noche ya no avisaba. Lo que se
// cuenta de madrugada es lo de anoche. Desde la build 122 la app manda también eso. Los nombres y las agendas son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { alsoDone, doneEarly, doneEvent, isAhead, missedEvents, twinOf, undoneEvents } from '../api/_lib/doneAsk.js'
import { lastNightEvents, lastNightNote } from '../api/_lib/lateNight.js'
import { missedNote } from '../api/_lib/novaRouter.js'
import { onlyNamed } from '../api/_lib/weekSaid.js'

const LUN = '2026-12-28', MAR = '2026-12-29', MIE = '2026-12-30'
const at = (day, hour) => Date.parse(`${day}T${hour}:00-03:00`)
const night = { todayISO: MAR, tomorrow: MIE, currentTime24: '00:30' }, morning = { ...night, currentTime24: '08:00' }, evening = { ...night, currentTime24: '21:30' }
const daily = 'todos los días', e = (id, title, date, time, rest = {}) => ({ id, title, date, time, ...rest })
const pill = [e('p28', 'Tomar la pastilla', LUN, '9:00 PM', { repeats: daily }), e('p29', 'Tomar la pastilla', MAR, '9:00 PM', { repeats: daily }), e('p30', 'Tomar la pastilla', MIE, '9:00 PM', { repeats: daily })]
const call = e('mama', 'Llamar a mi mamá', LUN, '8:00 PM'), play = e('ens', 'Ensayo', LUN, '7:00 PM', { endTime: '8:30 PM' }), dentist = e('den', 'Dentista', MAR, '5:00 PM')
const known = [call, play, ...pill, dentist], ahead = [...pill.slice(1), dentist]
const talk = (hour, message, plan, { events = known, iosBuild = 122, reminders = ['p28', 'p29', 'p30', 'mama'], ...extra } = {}) => ask(message, plan, { clientNow: at(MAR, hour), events: events.map(event => reminders.includes(event.id) ? { ...event, reminder: true } : event), tasks: [], history: [], repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild, ...extra })
const did = (sourceText, id = null) => wireAction({ type: 'complete_task', title: '', sourceText, targetEventId: id, targetTaskId: null, done: true })
const marks = out => out.actions.map(({ type, id, done, updates }) => [type, id, updates ? `${updates.date} ${updates.time}` : done])
const all = out => [...out.actions, ...out.proposed_actions]

test('de madrugada, lo que cuenta como hecho es lo de anoche', async () => {
  const text = 'ya me tomé la pastilla'
  // Aunque la IA apunte a la que viene.
  for (const id of ['p28', 'p29', 'p30', null]) assert.deepEqual(marks(await talk('00:30', text, wirePlan([did(text, id)]))), [['complete_event', 'p28', true]], String(id))
  assert.deepEqual(marks(await talk('00:30', 'listo, llamé a mi mamá', wirePlan([did('llamé a mi mamá', 'mama')]))), [['complete_event', 'mama', true]])
  // Las builds que no mandan lo de anoche: la de esta noche no se toca, y se dice cuándo vuelve.
  for (const [iosBuild, id] of [[121, 'p29'], [121, 'p30'], [120, 'p29'], [null, 'p29']]) {
    const out = await talk('00:30', text, wirePlan([did(text, id)]), { events: ahead, iosBuild })
    assert.deepEqual(all(out), [], String(iosBuild)); assert.equal(out.reply, '¡Bien! «Tomar la pastilla» vuelve hoy a las 21:00.')
  }
})

test('lo que se hace antes de tiempo se marca igual', () => {
  const which = (message, events, context) => { const found = doneEvent({ confidence: 'high' }, { message, events, context }); return found?.event?.id || (found?.next ? `vuelve ${found.next.id}` : null) }
  // Un encargo suelto de ese día no se repite: si dice que ya lo hizo, es ese.
  assert.equal(which('ya mandé el informe', [e('inf', 'Mandar el informe', MAR, '4:00 PM')], night), 'inf')
  // De las cinco en adelante, y de día, sigue siendo la de hoy.
  for (const [hour, want] of [['00:30', 'p28'], ['04:59', 'p28'], ['05:00', 'p29'], ['08:00', 'p29'], ['21:30', 'p29']]) assert.equal(which('ya me tomé la pastilla', known, { ...night, currentTime24: hour }), want, hour)
  assert.equal(which('ya me tomé la pastilla', ahead, night), 'vuelve p29')
  // La que tocaba a las 00:15 es de recién, y no la de la noche anterior.
  const late = [e('a', 'Tomar la pastilla', LUN, '12:15 AM', { repeats: daily }), e('b', 'Tomar la pastilla', MAR, '12:15 AM', { repeats: daily })]
  assert.equal(which('ya me tomé la pastilla', late, night), 'b')
  assert.equal(which('ya me tomé la pastilla', late.map(event => ({ ...event, time: '2:00 AM' })), night), 'b')
})

test('varias a la vez, la tarea del mismo nombre y lo que quedó atrás', () => {
  assert.deepEqual(alsoDone('ya me tomé la pastilla y llamé a mi mamá', { items: known, context: night, taken: ['p28'] }), [call])
  // Si no conoce la de anoche, tampoco marca la que viene.
  assert.deepEqual(alsoDone('mandé el informe y me tomé la pastilla', { items: ahead, context: night }), [])
  assert.equal(twinOf('Tomar la pastilla', { message: 'ya me tomé la pastilla', events: known, context: night })?.id, 'p28')
  assert.equal(twinOf('Tomar la pastilla', { message: 'ya me tomé la pastilla', events: ahead, context: night }), null)
  assert.equal(twinOf('Tomar la pastilla', { message: 'ya me tomé la pastilla', events: ahead, context: evening })?.id, 'p29')
  assert.equal(isAhead(pill[0], night), false); assert.equal(isAhead(pill[1], night), true); assert.equal(isAhead(pill[1], evening), false)
  assert.deepEqual(missedEvents('no llamé a mi mamá, pásalo para hoy a las 11', { events: known, context: night }), [call])
  assert.deepEqual(missedEvents('no llamé a mi mamá, pásalo para hoy a las 11', { events: known, context: morning }), [])
})

test('«no llamé a mi mamá, pásalo para mañana a las 11» es en la mañana', async () => {
  const text = 'al final no llamé a mi mamá, pásalo para mañana a las 11'
  const move = (time, rest = {}) => wireAction({ type: 'edit_event', title: '', targetEventId: 'mama', dateISO: MAR, time, sourceText: 'no llamé a mi mamá, pásalo para hoy a las 11', ...rest })
  for (const time of ['23:00', '11:00']) assert.deepEqual(marks(await talk('00:30', text, wirePlan([move(time)]))), [['edit_event', 'mama', `${MAR} 11:00 AM`]], time)
  // La otra lectura se dice, por si era esa.
  assert.match((await talk('00:30', text, wirePlan([move('23:00')]))).follow_up_question, /Si es a las 23:00, dímelo y lo cambio\./)
  // Dicho con su mitad del día, o algo que es de noche, queda como lo dijo.
  const late = 'al final no llamé a mi mamá, pásalo para mañana a las 11 de la noche'
  assert.deepEqual(marks(await talk('00:30', late, wirePlan([move('23:00', { sourceText: 'pásalo para hoy a las 11 de la noche' })]))), [['edit_event', 'mama', `${MAR} 11:00 PM`]])
  const dinner = e('cena', 'Cena con Leo', LUN, '9:00 PM'), moved = wireAction({ type: 'edit_event', title: '', targetEventId: 'cena', dateISO: MAR, time: '21:30', sourceText: 'la cena con Leo la pasamos para hoy a las 9 y media' })
  assert.deepEqual(marks(await talk('00:30', 'la cena con Leo la pasamos para mañana a las 9 y media', wirePlan([moved]), { events: [dinner, dentist], reminders: [] })), [['edit_event', 'cena', `${MAR} 9:30 PM`]])
})

test('una sí y la otra no, en el mismo mensaje', async () => {
  const text = 'me tomé la pastilla pero no llamé a mi mamá, recuérdamelo mañana a las 10'
  const remind = wireAction({ type: 'create_reminder', title: 'Llamar a mi mamá', dateISO: MAR, time: '10:00', durationMinutes: 0, sourceText: 'recuérdamelo hoy a las 10' })
  const out = await talk('00:30', text, wirePlan([did('me tomé la pastilla', 'p29'), remind]))
  assert.deepEqual(marks(out), [['complete_event', 'p28', true], ['edit_event', 'mama', `${MAR} 10:00 AM`]])
})

test('«¿qué me queda para mañana?» no dice que la hecha sea la de mañana', async () => {
  const text = 'ya me tomé la pastilla, ¿qué me queda para mañana?', plan = wirePlan([did('ya me tomé la pastilla', 'p30')], { userConfirmationText: 'Para mañana te queda «Tomar la pastilla» a las 21:00.' })
  assert.deepEqual(marks(await talk('21:30', text, plan)), [['complete_event', 'p29', true]]); assert.deepEqual(marks(await talk('00:30', text, plan)), [['complete_event', 'p28', true]])
})

test('si la marca mucho antes de su hora, dice cuál es y cómo corregirla', async () => {
  const text = 'ya me tomé la pastilla', said = 'Es la de hoy a las 21:00, así que de esa ya no te aviso. Si hablabas de la de ayer, dime.'
  const out = await talk('08:00', text, wirePlan([did(text, 'p29')]), { events: ahead })
  assert.deepEqual(marks(out), [['complete_event', 'p29', true]]); assert.equal(out.follow_up_question, said)
  assert.equal((await talk('20:40', text, wirePlan([did(text, 'p29')]), { events: ahead })).follow_up_question, null)
  const done = [{ type: 'complete_event', id: 'p29', done: true }]
  assert.equal(doneEarly(done, known, morning, { on: false }), 'Es la de hoy a las 21:00. Si hablabas de la de ayer, dime.')
  assert.equal(doneEarly([{ ...done[0], done: false }], known, morning), null); assert.equal(doneEarly(done, known, evening), null)
  // Lo que no se repite no tiene una de ayer.
  assert.equal(doneEarly([{ type: 'complete_event', id: 'den', done: true }], known, morning), null)
  // «Era la de ayer»: la de hoy vuelve a quedar pendiente, y avisa.
  const receipt = [['user', text], ['assistant', 'Completé «Tomar la pastilla».'], ['assistant', said]].map(([role, content], index) => ({ role, content, at: at(MAR, '08:00') + index * 1000 }))
  const today = { id: 'p29', title: 'Tomar la pastilla', date: MAR, time: '9:00 PM' }
  for (const answer of ['era la de ayer', 'no, la de anoche', 'ah no, era la de ayer perdón']) {
    assert.deepEqual(undoneEvents(answer, { history: receipt, doneEvents: [today], events: [pill[2]], context: morning }), [today], answer)
    const back = await talk('08:01', answer, wirePlan([], { mode: 'chat_only', userConfirmationText: 'Entiendo.' }), { events: [pill[2], dentist], doneEvents: [today], history: receipt })
    assert.deepEqual(marks(back), [['complete_event', 'p29', false]], answer)
  }
  assert.deepEqual(undoneEvents('¿qué tenía ayer?', { history: receipt, doneEvents: [today], events: [pill[2]], context: morning }), [])
})

test('la IA sabe qué es de anoche y qué quedó sin marcar', () => {
  const alerts = { reminders: ['p28', 'mama'] }, tasks = [{ id: 't', label: 'Mandar el informe', date: LUN, done: false }]
  const note = lastNightNote({ message: 'ya me tomé la pastilla', events: known, tasks, alerts }, night)
  assert.match(note, /De anoche \(ayer lunes 28, no son de hoy\): «Llamar a mi mamá» 20:00, un aviso que quedó pendiente, sin marcar como hecho; «Ensayo» 19:00, ya pasó; «Tomar la pastilla» 21:00/)
  assert.doesNotMatch(note, /informe/); assert.match(lastNightNote({ message: '¿qué me quedó pendiente de ayer?', events: known, tasks, alerts }, night), /las tareas de ayer: «Mandar el informe»/)
  // De día, o si la app no lo mandó, no hay nada que contar.
  assert.equal(lastNightNote({ message: 'hola', events: known, tasks, alerts }, morning), ''); assert.equal(lastNightNote({ message: 'hola', events: ahead, tasks, alerts }, night), '')
  // La fiesta que empezó anoche y sigue es de ahora, no de anoche.
  const party = e('f', 'Fiesta', LUN, '10:00 PM', { endTime: '3:00 AM' })
  assert.deepEqual(lastNightEvents([party, play], night), [play]); assert.deepEqual(lastNightEvents([party, play], { ...night, currentTime24: '03:30' }), [party, play])
})

test('«bórrala, ya no la tomo más» no es descartar una propuesta que no existe', async () => {
  const text = 'borra la pastilla, ya no la tomo más', wrong = wirePlan([], { mode: 'proposal_discard' }), right = wirePlan([wireAction({ type: 'delete_event', title: '', targetEventId: 'p29', sourceText: text })])
  assert.match(missedNote({ message: text }, { validation: { ok: false, issues: ['invalid_proposal_decision'] } }, night), /No hay ninguna propuesta en pantalla/)
  assert.equal(missedNote({ message: 'no, descártala', pendingReview: { id: 'x' } }, { validation: { ok: false, issues: ['invalid_proposal_decision'] } }, night), '')
  const gone = out => out.proposed_actions.map(({ type, id, scope }) => [type, id, scope || 'una'])
  const out = await talk('10:00', text, [wrong, right], { events: ahead })
  assert.deepEqual(gone(out), [['delete_event', 'p29', 'series']]); assert.equal(out.calls, 1)
  // «Cancela la fiesta», y la IA pregunta si la quita: es lo que pidió, y borrar ya se confirma en la tarjeta. De madrugada, la que sigue.
  const party = e('f', 'Fiesta', LUN, '10:00 PM', { endTime: '3:00 AM' }), next = e('f2', 'Fiesta', '2027-01-08', '10:00 PM')
  const question = clarificationQuestion => wirePlan([], { mode: 'clarification', needsClarification: true, clarificationQuestion }), asks = question('¿Quieres que la quite de tu agenda o que la pase a otro día?')
  for (const plan of [asks, question('¿Quieres que quite «Fiesta» de tu agenda o que la pase a otro día?')]) assert.deepEqual(gone(await talk('00:40', 'cancela la fiesta', plan, { events: [party, dentist] })), [['delete_event', 'f', 'una']])
  // Con dos, o si lo pregunta la persona, no se elige por ella.
  for (const [message, events] of [['cancela la fiesta', [party, next]], ['¿cancelo la fiesta?', [party]], ['cancela la fiesta y el dentista', [party, dentist]]]) assert.deepEqual(all(await talk('00:40', message, asks, { events })), [], message)
  assert.equal(onlyNamed('borra la pastilla', { events: ahead })?.id, 'p29'); assert.equal(onlyNamed('borra la pastilla', { events: ahead, tasks: [{ id: 't', label: 'Comprar la pastilla', done: false }] }), null)
  assert.equal(onlyNamed('borra eso', { events: ahead }), null)
})

test('una cena sin decir la mitad del día es de noche', async () => {
  const cook = (title, time, text = 'mañana a las 9 cena con Paula', own = 'hoy a las 9 cena con Paula') => talk('00:40', text, wirePlan([wireAction({ type: 'create_event', title, dateISO: MAR, time, sourceText: own })]), { events: [dentist] })
  for (const time of ['09:00', '21:00']) assert.deepEqual((await cook('Cena con Paula', time)).actions.map(({ event }) => [event.date, event.time]), [[MAR, '9:00 PM']], time)
  // Lo que se hace para la cena, o si dijo «de la mañana», queda como está.
  assert.deepEqual((await cook('Comprar las cosas para la cena', '09:00', 'mañana a las 9 comprar las cosas para la cena', 'hoy a las 9 comprar las cosas para la cena')).actions.map(({ event }) => event.time), ['9:00 AM'])
  assert.deepEqual((await cook('Cena con Paula', '09:00', 'mañana a las 9 de la mañana cena con Paula', 'hoy a las 9 de la mañana cena con Paula')).actions.map(({ event }) => event.time), ['9:00 AM'])
})
