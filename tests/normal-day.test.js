// Un día cualquiera: cambiar un bloque de una propuesta abierta, dejar algo por videollamada, pedir una hora para almorzar y
// preguntar si algo se borró. Los planes son los que devolvió la IA; las personas y las agendas son inventadas.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { laterNote, leftOut, replacedBy } from '../api/_lib/novaPendingProposal.js'
import { asksBlocks } from '../api/_lib/novaAdvice.js'
import { partOfReview } from '../api/_lib/partOfReview.js'
import { isOnTheMap, remoteSpot, spokenSpot } from '../api/_lib/place.js'
import { aboutThenNote, justOnce, onceNote, rightHalf, stillHere } from '../api/_lib/trueText.js'

const HOY = '2026-12-29', MIE = '2026-12-30', JUE = '2026-12-31', VIE = '2027-01-01', SAB = '2027-01-02', DOM = '2027-01-03' // martes a domingo
const at = hour => Date.parse(`${HOY}T${hour}:00-03:00`), context = { todayISO: HOY, tomorrow: MIE, currentTime24: '09:40' }
const e = (id, title, date, time, rest = {}) => ({ id, title, date, time, ...rest })
const act = (type, sourceText, rest = {}) => wireAction({ type, title: '', targetEventId: null, targetTaskId: null, sourceText, ...rest })
const talk = (message, actions, { hour = '09:40', text = '', mode, question, history = [], events = [], tasks = [], ...extra } = {}) => ask(message,
  wirePlan(actions, { userConfirmationText: text, ...(mode ? { mode } : {}), ...(question ? { needsClarification: true, clarificationQuestion: question } : {}) }),
  { clientNow: at(hour), events, tasks, history: history.map(([role, content], index) => ({ role, content, at: at(hour) - (history.length - index) * 40000 })), repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0], none: [] }, iosBuild: 122, ...extra })
const all = out => [...out.actions, ...out.proposed_actions]
const told = out => [out.reply, out.follow_up_question].filter(Boolean).join(' ')

// Seis bloques propuestos, todos de 17:00 a 18:00: tres de historia y tres de química.
const block = (title, date, time = '5:00 PM', endTime = '6:00 PM') => ({ type: 'add_event', event: { title, date, time, endTime } })
const blocks = [HOY, MIE, JUE].map(date => block('Estudiar historia', date)).concat([VIE, SAB, DOM].map(date => block('Estudiar química', date)))
const originalRequest = 'ayúdame a repartir el estudio de historia y química en la semana'
const open = { pendingProposal: { id: 'plan', originalRequest, actions: blocks }, pendingReview: { id: 'plan', originalRequest, actionLabels: blocks.map(({ event }) => `Crear: ${event.title} · ${event.date} · 5:00 PM–6:00 PM`) },
  history: [['user', originalRequest], ['assistant', 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.']] }
const drawn = out => out.proposed_actions.map(({ event }) => `${event.title} ${event.date} ${event.time}${event.endTime ? `–${event.endTime}` : ''}`)
const were = blocks.map(({ event }) => `${event.title} ${event.date} ${event.time}–${event.endTime}`), late = `Estudiar historia ${JUE} 6:00 PM–7:00 PM`
const moved = [...were.slice(0, 2), late, ...were.slice(3)]
const repeats = (list, sourceText) => list.map(({ event }) => act('create_event', sourceText, { title: event.title, dateISO: event.date, time: '17:00', durationMinutes: 60 }))

test('cambiar un bloque de una propuesta abierta deja los demás, aunque la IA devuelva solo ese', async () => {
  const text = 'cambia el bloque de historia del jueves a las 18', one = rest => act('create_event', text, { title: 'Estudiar historia', dateISO: JUE, time: '18:00', durationMinutes: 60, ...rest })
  for (const [name, plan] of [['solo ese', [one()]], ['sin duración', [one({ durationMinutes: 0 })]], ['todos', [...repeats(blocks.slice(0, 2), text), one(), ...repeats(blocks.slice(3), text)]]]) {
    const out = await talk(text, plan, open)
    assert.equal(out.mode, 'proposal', name); assert.equal(out.replacesProposalId, 'plan'); assert.deepEqual(drawn(out), moved, name); assert.equal(out.calls, 1)
  }
})

test('y si además pide algo nuevo, queda todo en la misma propuesta', async () => {
  const text = 'cambia el bloque de historia del jueves a las 18 y agrega un recordatorio el domingo a las 9 de la noche para llevar la guía'
  const plan = [act('create_event', 'cambia el bloque de historia del jueves a las 18', { title: 'Estudiar historia', dateISO: JUE, time: '18:00', durationMinutes: 60 }), act('create_reminder', 'agrega un recordatorio el domingo a las 9 de la noche para llevar la guía', { title: 'Llevar la guía', dateISO: DOM, time: '21:00' })]
  assert.deepEqual(drawn(await talk(text, plan, open)), [...moved, `Llevar la guía ${DOM} 9:00 PM`])
  // Sin la hora del recordatorio, pregunta solo por ella y el cambio no se pierde.
  const vague = 'cambia el bloque de historia del jueves a las 18 y agrega un recordatorio el domingo en la noche para llevar la guía', ask1 = '¿A qué hora del domingo quieres el recordatorio?'
  const out = await talk(vague, [act('create_event', 'cambia el bloque de historia del jueves a las 18', { title: 'Estudiar historia', dateISO: JUE, time: '18:00', durationMinutes: 60 }), act('create_reminder', 'agrega un recordatorio el domingo en la noche para llevar la guía', { title: 'Llevar la guía', dateISO: DOM })], { ...open, question: ask1 })
  assert.deepEqual(drawn(out), moved); assert.match(out.follow_up_question, /¿A qué hora/)
})

test('«agrega otro» suma, «pásalo al viernes» lo mueve y «saca» lo quita', async () => {
  const more = 'agrega otro bloque de historia el sábado a las 18'
  assert.deepEqual(drawn(await talk(more, [act('create_event', more, { title: 'Estudiar historia', dateISO: SAB, time: '18:00', durationMinutes: 60 })], open)).sort(), [...were, `Estudiar historia ${SAB} 6:00 PM–7:00 PM`].sort())
  const text = 'el bloque de historia del jueves pásalo al sábado a las 18'
  assert.deepEqual(drawn(await talk(text, [act('create_event', text, { title: 'Estudiar historia', dateISO: SAB, time: '18:00', durationMinutes: 60 })], open)).sort(), [...were.filter(line => line !== were[2]), `Estudiar historia ${SAB} 6:00 PM–7:00 PM`].sort())
  const out = 'saca el bloque de historia del jueves', rest = blocks.filter((_, index) => index !== 2)
  const less = await talk(out, repeats(rest, out), { ...open, mode: 'proposal' }); assert.equal(less.calls, 1); assert.deepEqual(drawn(less), were.filter((_, index) => index !== 2))
})

test('la IA devuelve la propuesta ajustada: no se pregunta la hora, que está en pantalla', async () => {
  const shorter = blocks.slice(0, 3).map(({ event }) => `Estudiar historia ${event.date} 5:00 PM–5:45 PM`), cut = 'haz los de historia de 45 minutos', only = 'deja solo los de historia'
  const plan = (list, text, durationMinutes) => repeats(list, text).map(action => ({ ...action, durationMinutes }))
  // Los de química ni los nombra: siguen en la propuesta.
  for (const list of [blocks.slice(0, 3), null]) {
    const out = await talk(cut, list ? plan(list, cut, 45) : [...plan(blocks.slice(0, 3), cut, 45), ...plan(blocks.slice(3), cut, 60)], { ...open, mode: 'proposal' })
    assert.equal(out.mode, 'proposal'); assert.equal(out.replacesProposalId, 'plan'); assert.equal(out.calls, 1); assert.deepEqual(drawn(out), [...shorter, ...were.slice(3)])
  }
  const kept = await talk(only, plan(blocks.slice(0, 3), only, 60), { ...open, mode: 'proposal' })
  assert.equal(kept.calls, 1); assert.equal(kept.replacesProposalId, 'plan'); assert.deepEqual(drawn(kept), were.slice(0, 3))
  const day = await talk('deja solo el del jueves', plan([blocks[2]], 'deja solo el del jueves', 60), { ...open, mode: 'proposal' })
  assert.equal(day.calls, 1); assert.deepEqual(drawn(day), [were[2]])
  // Dicho sin «saca», o junto con otro cambio: falta solo ese, y lo que la IA no repitió vuelve.
  const fourth = were.filter((_, index) => index !== 3), others = blocks.filter((_, index) => index !== 3)
  for (const text of ['el del viernes no va, es feriado', 'el viernes descanso']) { const out = await talk(text, plan(others, text, 60), { ...open, mode: 'proposal' }); assert.equal(out.calls, 1, text); assert.deepEqual(drawn(out), fourth, text) }
  const both = 'el de química del sábado pásalo a las 10 y saca el del domingo', ten = `Estudiar química ${SAB} 10:00 AM–11:00 AM`, tenth = act('create_event', both, { title: 'Estudiar química', dateISO: SAB, time: '10:00', durationMinutes: 60 })
  for (const rest of [blocks.slice(0, 4), blocks.slice(3, 4)]) { const out = await talk(both, [...plan(rest, both, 60), tenth], { ...open, mode: 'proposal' }); assert.equal(out.calls, 1); assert.deepEqual(drawn(out), [...were.slice(0, 4), ten]) }
  const first = 'que el primero sea a las 18', start = await talk(first, [act('create_event', first, { title: 'Estudiar historia', dateISO: HOY, time: '18:00', durationMinutes: 60 })], { ...open, mode: 'proposal' })
  assert.deepEqual(drawn(start), [`Estudiar historia ${HOY} 6:00 PM–7:00 PM`, ...were.slice(1)])
  // Uno más dura lo mismo que los otros; un recordatorio, no.
  const more = 'agrega uno de inglés el lunes a las 17', extra = await talk(more, [act('create_event', more, { title: 'Estudiar inglés', dateISO: '2027-01-04', time: '17:00' })], open)
  assert.deepEqual(drawn(extra), [...were, 'Estudiar inglés 2027-01-04 5:00 PM–6:00 PM'])
  // Pidió sacar uno, y volvió igual: se piensa otra vez. Lo mismo si no quedó justo lo que pidió.
  assert.equal((await talk('saca el del domingo', plan(blocks, 'saca el del domingo', 60), { ...open, mode: 'proposal' })).calls, 2)
  assert.equal((await talk(only, plan(blocks.slice(0, 2), only, 60), { ...open, mode: 'proposal' })).calls, 2)
})

test('con varios del mismo nombre, el día dice cuál se queda y cuál sale', async () => {
  const labels = open.pendingReview.actionLabels, dates = { todayISO: HOY, tomorrow: MIE, dayAfter: JUE }, table = [['saca el de historia del jueves', [2]], ['sin el de historia de mañana', [1]], ['aplica todo menos el de historia de hoy', [0]], ['el de química del sábado no', [4]],
    ['dale, pero sin el de química del 2', [4]], ['saca el de química del sábado y el de historia del jueves', [2, 4]], ['saca los de química', [3, 4, 5]], ['deja solo el de historia del jueves', [0, 1, 3, 4, 5]], ['saca los de química del fin de semana', [4, 5]]]
  for (const [message, left] of table) assert.deepEqual(partOfReview(message, labels, dates)?.left ?? null, left, message)
  // No dice cuál, o ese día no hay: lo lee la IA.
  for (const message of ['saca el de historia', 'saca el de historia del domingo', 'saca el del jueves', 'que el primero sea a las 18', 'el primero de hora y media', 'química primero y historia después', 'historia después de química']) assert.equal(partOfReview(message, labels, dates), null, message)
  const out = await talk('saca el de historia del jueves', repeats(blocks.filter((_, index) => index !== 2), 'saca el de historia del jueves'), { ...open, mode: 'proposal' })
  assert.deepEqual(drawn(out), were.filter((_, index) => index !== 2)); assert.equal(out.follow_up_question, 'Sin «Estudiar historia» del jueves 31. Lo demás sigue igual.')
  // La IA se comió el del viernes, que se quedaba: vuelve, y lo que preguntaba por él sobra.
  const weekend = 'saca los de química del finde', eaten = await talk(weekend, repeats(blocks.slice(0, 3), weekend), { ...open, mode: 'proposal', text: '¿Quieres que los deje el viernes y el lunes?' })
  assert.deepEqual(drawn(eaten), were.slice(0, 4)); assert.equal(eaten.follow_up_question, 'Sin «Estudiar química» del sábado 2 y del domingo 3. Lo demás sigue igual.')
})

test('«más tarde», sin hora, la elige Focus', () => {
  assert.match(laterNote('el del jueves más tarde'), /elige tú una hora libre ese mismo día, una o dos horas después/); assert.match(laterNote('el de mañana más temprano'), /una o dos horas antes/)
  for (const text of ['el del jueves más tarde, a las 20', '¿y si lo dejo para más tarde?', 'saca el del jueves']) assert.equal(laterNote(text), '', text)
})

// Hasta el 01-01-2027 se escribían y se perdían: la IA no sabía qué había quedado fuera, qué era «más tarde» ni cómo le gusta a la persona que le hablen.
test('con una propuesta en pantalla, las indicaciones para cambiarla le llegan a la IA', async () => {
  const day = `${MIE}`, pendingReview = { id: 'p1', originalRequest: 'mañana yoga a las 9 y café a las 11', actionLabels: [`Crear: Yoga · ${day} · 9:00 AM`, `Crear: Café · ${day} · 11:00 AM`] }
  const pendingProposal = { id: 'p1', originalRequest: pendingReview.originalRequest, actions: [['Yoga', '9:00 AM'], ['Café', '11:00 AM']].map(([title, time]) => ({ type: 'add_event', event: { title, date: day, time } })) }
  const noted = async (message, extra) => (await ask(message, wirePlan([], { userConfirmationText: 'Listo.' }), { clientNow: at('09:40'), pendingReview, iosBuild: 139, ...extra })).sent.reminder
  assert.match(await noted('quita el café y agrega comprar pan'), /dejó fuera «Café»: no lo repitas/)
  assert.match(await noted('el yoga más tarde', { pendingProposal }), /elige tú una hora libre ese mismo día, una o dos horas después/)
  assert.match(await noted('cambia el café a las 12', { replyLength: 'short', ownStyle: 'sin emojis' }), /elegido por la persona en Ajustes: breve.*«sin emojis»/)
})

test('qué bloque reemplaza cada cambio', () => {
  const open1 = blocks.map(({ event }) => ({ title: event.title, date: event.date, time: '17:00', durationMinutes: 60 })), change = (title, date, time) => ({ title, date, time, durationMinutes: 60 })
  assert.deepEqual(replacedBy(open1, [change('Estudiar historia', JUE, '18:00')], 'el del jueves a las 18', context), [null, null, 0, null, null, null])
  assert.deepEqual(leftOut(open1, [change('Estudiar historia', JUE, '18:00')], 'el del jueves a las 18', context), [0, 1, 3, 4, 5])
  assert.deepEqual(leftOut(open1, [change('Estudiar historia', JUE, '18:00')], 'deja solo el del jueves a las 18', context), [])
})

test('lo que se borra en el mismo mensaje deja libre su hora', async () => {
  const events = [e('ana', 'Corte Ana', HOY, '10:00 AM', { endTime: '10:40 AM' }), e('leo', 'Corte Leo', HOY, '12:00 PM', { endTime: '1:00 PM' }), e('fran', 'Corte Fran', HOY, '4:00 PM', { endTime: '4:40 PM' })]
  const text = 'ordéname la agenda de hoy: cancela el de Leo y corre el de Fran para antes si hay algún espacio'
  const out = await talk(text, [act('delete_event', 'cancela el de Leo', { targetEventId: 'leo' }), act('edit_event', 'corre el de Fran para antes si hay algún espacio', { targetEventId: 'fran', dateISO: HOY, time: '12:00', durationMinutes: 40 })], { events, mode: 'proposal', text: 'Propongo cancelar el de Leo y mover el de Fran a las 12:00.' })
  assert.equal(all(out).length, 2); assert.doesNotMatch(told(out), /cruza/)
})

test('por videollamada, por teléfono o en una sala sin mapa: se anota y no se pierde', async () => {
  for (const [place, said, spot] of [['Videollamada', 'déjala por videollamada', 'Por videollamada'], ['por video llamada', 'mejor por video llamada', 'Por videollamada'], ['Zoom', 'es por zoom', 'Por Zoom'], ['Google Meet', 'va por meet', 'Por Google Meet'], ['online', 'es online', 'En línea'], ['Teléfono', 'la hacemos por teléfono', 'Por teléfono'], ['Zoom', 'la reunión con Ana', null], ['Plaza de Armas', 'en la plaza de armas', null]]) assert.equal(remoteSpot(place, said), spot, said)
  for (const place of ['Sala grande 2', 'sala Principal', 'Aula 14', 'Oficina de reuniones', 'Salón de clases']) assert.equal(isOnTheMap(place), false, place)
  for (const place of ['Sala Nezahualcóyotl', 'Teatro Municipal']) assert.equal(isOnTheMap(place), true, place)
  assert.equal(spokenSpot('Sala grande 2', 'agrégale lugar: sala grande 2'), 'En sala grande 2')
  const events = [e('pres', 'Presentación a la clienta', HOY, '3:30 PM'), e('eq', 'Reunión de equipo', MIE, '9:30 AM', { subtitle: 'En sala 4' })]
  const text = 'la presentación con la clienta déjala por videollamada porfa y agrégale lugar a la reunión de equipo: sala grande 2'
  const out = await talk(text, [act('edit_event', 'la presentación con la clienta déjala por videollamada', { targetEventId: 'pres', place: 'Videollamada' }), act('edit_event', 'agrégale lugar a la reunión de equipo: sala grande 2', { targetEventId: 'eq', place: 'Sala Grande 2' })], { events })
  assert.deepEqual(out.actions.map(({ id, updates }) => [id, updates]), [['pres', { subtitle: 'Por videollamada' }], ['eq', { subtitle: 'En sala Grande 2' }]]); assert.equal(out.calls, 1)
})

test('«bloquéame una hora para almorzar»: la hora la propone Focus, y se ve antes de guardarla', async () => {
  for (const text of ['me bloqueas una hora libre pa almorzar?', 'resérvame media hora para leer', 'déjame un rato para el almuerzo', 'bloquéame dos horas para estudiar']) assert.ok(asksBlocks(text), text)
  for (const text of ['resérvame una hora con el dentista', 'bloquéame una hora para almorzar a las 13', 'déjame una hora para pedir el examen', 'la clase dura una hora']) assert.ok(!asksBlocks(text), text)
  const text = '¿me bloqueas una hora libre para almorzar?', out = await talk(text, [act('create_event', text, { title: 'Almorzar', dateISO: HOY, time: '13:00', durationMinutes: 60 })])
  assert.equal(out.mode, 'proposal'); assert.equal(out.calls, 1); assert.deepEqual(out.proposed_actions.map(({ event }) => [event.title, event.time, event.endTime]), [['Almorzar', '1:00 PM', '2:00 PM']])
})

test('«el sábado me avisas a las 2», y qué avisar lo dijo antes', async () => {
  const history = [['user', 'el sábado es el cumpleaños de Tomás y tengo que salir a comprar el regalo antes'], ['assistant', '¿A qué hora quieres que te avise?'], ['user', 'déjame ver'], ['assistant', 'Dale, me dices.']]
  const text = 'ya, entonces el sábado me avisas a las 2. ¿hoy me toca algo?', out = await talk(text, [act('create_reminder', 'ya, entonces el sábado me avisas a las 2', { title: 'Salir a comprar el regalo', dateISO: SAB, time: '14:00' })], { history, text: 'Hoy no tienes nada anotado.' })
  assert.equal(out.mode, 'chat_with_action'); assert.equal(out.calls, 1); assert.deepEqual(out.actions.map(({ event }) => [event.title, event.date, event.time]), [['Salir a comprar el regalo', SAB, '2:00 PM']])
  // Si nadie habló de eso, no se inventa.
  const none = await talk(text, [act('create_reminder', 'ya, entonces el sábado me avisas a las 2', { title: 'Pagar el arriendo', dateISO: SAB, time: '14:00' })], { history })
  assert.equal(none.actions.length, 0)
})

test('una tarea y su aviso son una sola cosa, y se dice cuándo avisa', async () => {
  const tasks = [{ id: 'carnet', label: 'Renovar el carnet', done: false }], text = 'déjala para hoy como a las diez y tanto pero recuérdame', history = [['user', 'tengo que renovar el carnet'], ['assistant', 'Tarea «Renovar el carnet» agregada.']]
  const both = [act('edit_task', 'déjala para hoy como a las diez y tanto', { targetTaskId: 'carnet', dateISO: HOY, time: '10:00' }), act('create_reminder', 'recuérdame', { title: 'Renovar el carnet', dateISO: HOY, time: '10:00' })]
  assert.deepEqual((await talk(text, both, { tasks, history, hour: '09:10' })).actions.map(action => action.type), ['add_event'])
  assert.deepEqual((await talk(text, both, { tasks, history, hour: '09:10', iosBuild: 120 })).actions.map(action => action.type), ['edit_task', 'add_event'])
  const only = await talk(text, both.slice(0, 1), { tasks, history, hour: '09:10', text: 'Quedó para hoy a las 10:00. ¿Quieres que lo convierta en un aviso?' })
  assert.deepEqual(only.actions.map(action => action.updates), [{ date: HOY, time: '10:00' }]); assert.equal(only.follow_up_question, 'Te aviso a las 09:30.')
  assert.match(aboutThenNote(text), /^ «las diez y tanto» es una hora aproximada/); assert.equal(aboutThenNote('a las diez y media'), '')
})

test('«sin repetición» no quita el aviso, y de algo que está una sola vez se dice', async () => {
  const wash = e('lavar', 'Lavar las cortinas', MIE, '10:00 AM'), yoga = e('yoga', 'Yoga', JUE, '7:00 PM', { repeats: 'los jueves' })
  const text = 'deja solo lavar las cortinas mañana a las 10 y sin repetición porfa'
  const out = await talk(text, [act('edit_event', text, { targetEventId: 'lavar', dateISO: MIE, time: '10:00', alert: 'none' }), act('delete_event', 'sin repetición', { confidence: 'low' })], { events: [wash] })
  assert.equal(all(out).length, 0); assert.equal(out.reply, '«Lavar las cortinas» está una sola vez: mañana a las 10:00.'); assert.equal(out.calls, 1)
  // Si habla de avisos, sí se quita.
  const quiet = await talk('no me avises de lavar las cortinas', [act('edit_event', 'no me avises de lavar las cortinas', { targetEventId: 'lavar', alert: 'none' })], { events: [wash] })
  assert.deepEqual(all(quiet).map(({ updates }) => updates.reminderOffsets), [[]])
  assert.equal(justOnce(text, [wash, yoga], context)?.id, 'lavar'); assert.equal(justOnce('saca la repetición de yoga', [wash, yoga], context), null); assert.equal(justOnce('lavar las cortinas mañana', [wash], context), null)
  assert.match(onceNote('sácale la repetición a lavar las cortinas', { events: [wash], tasks: [{ id: 't', label: 'Lavar las cortinas' }] }, context), /está una sola vez en la agenda, mañana a las 10:00, y aparte hay una tarea con ese mismo nombre/)
})

test('«¿me borraste la de mañana?», y sigue ahí', async () => {
  const events = [e('lavar', 'Lavar las cortinas', MIE, '10:00 AM'), e('yoga', 'Yoga', JUE, '7:00 PM')], tasks = [{ id: 'pan', label: 'Comprar pan' }], here = (message, history = []) => stillHere(message, { events, tasks, history, context })
  assert.equal(here('¿me borraste lavar las cortinas de mañana también?'), 'No: «Lavar las cortinas» sigue en tu agenda mañana a las 10:00.')
  // Recién borró una con ese nombre: pregunta por esa, y la que queda es otra. Si se deshizo, sigue ahí.
  const gone = [{ role: 'assistant', content: 'Eliminé «Lavar las cortinas».' }]
  assert.equal(here('¿la borraste?', gone), 'Sí. Queda otra: «Lavar las cortinas» mañana a las 10:00.')
  assert.equal(here('¿la borraste?', [...gone, { role: 'assistant', content: 'Listo, lo dejé como estaba.' }]), 'No: «Lavar las cortinas» sigue en tu agenda mañana a las 10:00.')
  assert.equal(here('¿borraste el yoga?', gone), 'No: «Yoga» sigue en tu agenda el jueves 31 a las 19:00.')
  assert.equal(here('¿me borraste lo de comprar pan?'), 'No: «Comprar pan» sigue entre tus tareas.')
  // Otro día, otra cosa, o cómo se hace: contesta la IA.
  for (const message of ['¿me borraste el yoga del martes?', '¿me borraste la reunión con Pía?', '¿me quitaste la alarma del yoga?', '¿y si algo se repite cómo lo borro?', 'borra el yoga', '¿sacaste la basura?']) assert.equal(here(message), null, message)
  const out = await talk('oye, ¿me borraste la de mañana también?', [], { events, history: [['user', 'borra lavar las cortinas del viernes'], ['assistant', 'Eliminé «Lavar las cortinas».']], text: 'Sí, también se había borrado la de mañana. La volví a dejar a las 10:00.' })
  assert.equal(out.reply, 'No: «Lavar las cortinas» sigue en tu agenda mañana a las 10:00.'); assert.equal(all(out).length, 0)
})

test('una hora en la otra mitad del día se corrige con la que tiene de verdad', () => {
  assert.equal(rightHalf('Para esta clase, dejé el aviso a las 6:00; la clase sigue a las 19:00.', [1080, 1140]), 'Para esta clase, dejé el aviso a las 18:00; la clase sigue a las 19:00.')
  for (const text of ['Te aviso a las 6:00.', 'Queda a las 6:00 de la mañana.', 'Es a las 6:00 p. m.']) assert.equal(rightHalf(text, [360, 1080]), text, text)
  assert.equal(rightHalf('Queda a las 7:15.', [1080]), 'Queda a las 7:15.')
})

test('«deja el corte de las 12:45 pegado después»: las 12:45 dice cuál es', async () => {
  const events = [e('nico', 'Corte Nico', HOY, '12:00 PM', { endTime: '12:40 PM' }), e('otro', 'Corte', HOY, '12:45 PM', { endTime: '1:25 PM' })]
  const text = 'corre a Nico para las 11:20 y deja el corte de las 12:45 pegado después si se puede'
  const out = await talk(text, [act('edit_event', 'corre a Nico para las 11:20', { targetEventId: 'nico', dateISO: HOY, time: '11:20', durationMinutes: 40 }), act('edit_event', 'deja el corte de las 12:45 pegado después si se puede', { targetEventId: 'otro', dateISO: HOY, time: '12:00', durationMinutes: 40 })], { events })
  assert.equal(out.mode, 'chat_with_action'); assert.equal(out.calls, 1); assert.deepEqual(out.actions.map(({ id, updates }) => [id, updates.time]), [['nico', '11:20 AM'], ['otro', '12:00 PM']])
})

test('lo que otra acción del mensaje ya cambia no entra en «¿a cuál te refieres?»', async () => {
  const events = [e('hoy', 'Reunión de equipo', HOY, '10:30 AM'), e('man', 'Reunión de equipo', MIE, '9:30 AM'), e('pres', 'Presentación a la clienta', HOY, '3:30 PM')]
  const out = await talk('la presentación con la clienta déjala por videollamada y agrégale lugar a la reunión de equipo: sala 2', [act('edit_event', 'la presentación con la clienta déjala por videollamada', { targetEventId: 'pres', place: 'Videollamada' }), act('edit_event', 'agrégale lugar a la reunión de equipo: sala 2', { targetEventId: 'man', place: 'sala 2' })], { events })
  assert.deepEqual(out.actions.map(({ id }) => id), ['pres']); assert.match(out.follow_up_question, /«Reunión de equipo» hoy.*«Reunión de equipo» mañana/); assert.doesNotMatch(out.follow_up_question, /Presentación/)
})
