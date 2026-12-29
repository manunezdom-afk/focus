// Con una propuesta en pantalla, la persona acepta solo una parte, saca algo o empieza de nuevo. La app aplica o descarta el
// lote entero: lo que eligió tiene que volver como una propuesta más chica. Antes Focus preguntaba «¿aplicar o descartar?»
// una y otra vez. Los planes son los que devolvió la IA; los nombres son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { partOfReview, partText, startsOver } from '../api/_lib/partOfReview.js'
import { draftsFromLabels } from '../api/_lib/novaPendingReview.js'
import { clientSafeAnswer } from '../api/_lib/novaClientSafe.js'

const NOW = Date.parse('2026-12-28T17:05:00-03:00')
const events = [{ id: 'yoga', title: 'Clase de yoga', date: '2026-12-30', time: '8:00 AM' }, { id: 'cafe', title: 'Café con Leo', date: '2026-12-29', time: '5:00 PM' }]
const labels = ['Eliminar: Clase de yoga · 30 dic · 08:00', 'Editar Café con Leo: 2026-12-30 · inicio 6:00 PM', 'Añadir tarea: Comprar pan']
const request = 'Borra la clase de yoga, mueve el café con Leo para el miércoles a las 6 y anota comprar pan para hoy'
const history = [{ role: 'user', content: request, at: NOW - 80000 }, { role: 'assistant', content: 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.', at: NOW - 40000 }]
const open = (message, plan, extra = {}) => ask(message, plan, { clientNow: NOW, events, tasks: [], history, repeats: true, iosBuild: 120, pendingReview: { id: 'lote', originalRequest: request, actionLabels: labels }, ...extra })
const cafe = { type: 'edit_event', id: 'cafe', updates: { date: '2026-12-30', time: '6:00 PM' } }
const bare = ({ actionId, ...action }) => action

test('qué parte elige, dicho de muchas formas', () => {
  const [yoga, coffee, bread] = [0, 1, 2], table = [
    ['aplica, pero solo lo del café con Leo, no borres yoga todavía', [coffee]], ['solo mueve el café con Leo, lo demás déjalo pendiente', [coffee]], ['descártala, después mueve solo el café con Leo', [coffee]],
    ['dale pero sin la tarea del pan', [yoga, coffee]], ['ya, menos lo de yoga', [coffee, bread]], ['no, la clase de yoga no la borres', [coffee, bread]], ['el pan no', [yoga, coffee]], ['yoga déjala, lo demás dale', [coffee, bread]],
    ['no borres nada todavía', [coffee, bread]], ['solo la primera', [yoga]], ['aplica las dos primeras', [yoga, coffee]], ['ya pero el pan sácalo', [yoga, coffee]], ['la clase de yoga déjala como está', [coffee, bread]],
    ['solo borra la clase de yoga', [yoga]], ['no me borres yoga y mueve el café', [coffee, bread]], ['sin yoga ni pan', [coffee]], ['yoga no, y el pan tampoco', [coffee]], ['confirma lo del café y olvida el resto', [coffee]],
    ['el pan déjalo para después', [yoga, coffee]], ['descarta eso y mueve el café a las 7', [coffee]], ['solo el café pero a las 7', [coffee]],
    // No eligen una parte: los sigue leyendo la IA.
    ...['dale', 'no', 'descártalo', 'solo cambia el café a las 7', 'el café mejor a las 7', '¿el pan es para hoy?', 'agrega también llamar a Ana', 'solo eso', 'ya, nada más', 'el café a las 7, lo demás igual', 'mueve el café al jueves no al miércoles',
      'el café no me sirve a esa hora, pásalo a las 7', 'yoga no, mejor pilates', 'no olvides el café', 'el café no es con Leo, es con Ana', 'el café déjalo para el jueves', 'borra yoga', 'el café más tarde', 'aplica todo', 'a todos esos cambios, aplica nomás: el café y el pan',
      // Pide que se repita, y ninguna línea lo decía: es otro pedido.
      'descarta. Deja la clase de yoga todos los lunes a las 5 hasta el 30 de junio'].map(text => [text, null])
  ]
  for (const [message, keep] of table) assert.deepEqual(partOfReview(message, labels)?.keep ?? null, keep, message)
  assert.equal(partOfReview('solo la primera', labels.slice(0, 1)), null)
  assert.equal(partText({ kept: ['Café con Leo'], left: ['Clase de yoga', 'Comprar pan'] }, ['Llamar a Ana']), 'Va solo «Café con Leo», y se suma «Llamar a Ana». Lo demás queda como está.')
  assert.equal(partText({ kept: ['Café con Leo', 'Comprar pan'], left: ['Clase de yoga'] }), 'Sin «Clase de yoga». Lo demás sigue igual.')
})

test('aunque la IA lo lea como aplicar o descartar todo, vuelve una propuesta con lo que eligió', async () => {
  for (const [message, mode] of [['solo mueve el café con Leo, lo demás déjalo pendiente', 'confirmation'], ['descártala, después mueve solo el café con Leo', 'proposal_discard']]) {
    const out = await open(message, wirePlan([], { mode }))
    assert.equal(out.calls, 1); assert.equal(out.proposalDecision, undefined); assert.equal(out.mode, 'proposal'); assert.equal(out.replacesProposalId, 'lote')
    assert.deepEqual(out.proposed_actions.map(bare), [cafe], message); assert.equal(out.follow_up_question, 'Va solo «Café con Leo». Lo demás queda como está.')
  }
})

test('conserva el día que ya tenía, y la hora nueva si la dijo', async () => {
  const message = 'aplica, pero solo lo del café con Leo, no borres yoga todavía'
  const move = (time, sourceText) => wireAction({ type: 'edit_event', title: '', targetEventId: 'cafe', dateISO: '2026-12-30', time, sourceText })
  const out = await open(message, wirePlan([move('18:00', message)]))
  assert.deepEqual(out.proposed_actions.map(bare), [cafe])
  const later = 'solo el café pero a las 7', moved = await open(later, wirePlan([move('19:00', later)]))
  assert.deepEqual(moved.proposed_actions.map(bare), [{ ...cafe, updates: { date: '2026-12-30', time: '7:00 PM' } }])
  // Lo que dejó fuera no vuelve aunque la IA lo repita.
  const repeats = await open(message, wirePlan([wireAction({ type: 'delete_event', targetEventId: 'yoga', sourceText: message }), move('18:00', message)], { mode: 'proposal' }))
  assert.deepEqual(repeats.proposed_actions.map(action => action.id), ['cafe'])
})

test('sacar una cosa deja las demás, con lo nuevo que pida', async () => {
  const out = await open('ya, pero la clase de yoga no la borres', wirePlan([], { mode: 'confirmation' }))
  assert.deepEqual(out.proposed_actions.map(action => action.id || action.task.label), ['cafe', 'Comprar pan']); assert.match(out.follow_up_question, /^Sin «Clase de yoga»\./)
  const message = 'solo lo del café, y agrégame llamar a Ana mañana a las 10 de la mañana'
  const more = await open(message, wirePlan([wireAction({ type: 'create_event', title: 'Llamar a Ana', dateISO: '2026-12-29', time: '10:00', sourceText: 'agrégame llamar a Ana mañana a las 10 de la mañana' })]))
  assert.deepEqual(more.proposed_actions.map(action => action.event?.title || action.id), ['cafe', 'Llamar a Ana']); assert.match(more.follow_up_question, /se suma «Llamar a Ana»/)
})

test('«descarta eso y agéndame el dentista»: lo anterior no se cuela', async () => {
  const message = 'descarta eso y agéndame dentista el jueves a las 10 de la mañana', said = 'agéndame dentista el jueves a las 10 de la mañana'
  const plan = wirePlan([wireAction({ type: 'create_event', title: 'Dentista', dateISO: '2026-12-31', time: '10:00', sourceText: said })])
  const out = await open(message, plan)
  assert.equal(out.mode, 'proposal'); assert.equal(out.replacesProposalId, 'lote'); assert.deepEqual(out.proposed_actions.map(action => [action.event?.title, action.event?.date]), [['Dentista', '2026-12-31']])
  assert.match(out.follow_up_question, /Lo anterior queda fuera/)
  assert.equal(startsOver(message), said); assert.equal(startsOver('descártalo'), null); assert.equal(startsOver('borra la clase de yoga y agéndame dentista'), null)
  // Y si falta la hora, la respuesta sigue siendo de lo nuevo.
  const asked = [{ role: 'user', content: 'olvida eso y agéndame dentista el jueves', at: NOW - 60000 }, { role: 'assistant', content: '¿A qué hora es el dentista?', at: NOW - 30000 }]
  assert.equal(startsOver('a las 10', asked), 'a las 10'); assert.equal(startsOver('a las 10', [{ ...asked[0], content: 'agéndame dentista el jueves' }, asked[1]]), null)
})

test('cambiar una cosa de la propuesta no pone en duda el día de las demás', async () => {
  const message = 'el pan mejor para mañana', plan = wirePlan([wireAction({ type: 'delete_event', targetEventId: 'yoga', sourceText: message }), wireAction({ type: 'edit_event', title: '', targetEventId: 'cafe', dateISO: '2026-12-30', time: '18:00', sourceText: message }),
    wireAction({ type: 'create_task', title: 'Comprar pan', dateISO: '2026-12-29', time: null, sourceText: message })], { mode: 'proposal' })
  const out = await open(message, plan)
  assert.equal(out.proposed_actions.length, 3); assert.doesNotMatch(out.follow_up_question || '', /no calce/)
})

test('cada línea de la propuesta vuelve a ser el cambio que era', () => {
  const back = (label, extra = {}) => draftsFromLabels([label], { events: [...events, { id: 'gym', title: 'Gimnasia', date: '2026-12-29', time: '7:00 PM', repeats: 'los martes y jueves' }], tasks: [{ id: 'luz', label: 'Pagar la luz', done: false }], today: '2026-12-28', ...extra })?.[0] ?? null
  assert.deepEqual(back(labels[1]), cafe)
  assert.deepEqual(back('Editar Pagar la luz: 2026-12-29 · 18:00 · Alta'), { type: 'edit_task', id: 'luz', updates: { date: '2026-12-29', time: '18:00', priority: 'Alta' } })
  assert.deepEqual(back('Completar: Pagar la luz'), { type: 'complete_task', id: 'luz', done: true })
  assert.deepEqual([back('Añadir tarea: Comprar pan').task.date, back('Añadir tarea: Comprar pan · 2026-12-30').task.date], [null, '2026-12-30'])
  assert.deepEqual(back('Crear: Inglés · 2026-12-29 · 7:00 PM–8:00 PM · los martes y jueves, hasta el 30 de enero · desde 2026-12-29'), { type: 'add_recurring_event', event: { title: 'Inglés', date: '2026-12-29', time: '7:00 PM', endTime: '8:00 PM' }, recurrence: { pattern: 'weekly', weekdays: [2, 4], startDate: '2026-12-29', until: '2027-01-30' } })
  assert.deepEqual(back('Eliminar: Gimnasia · todas las que vienen · 19:00'), { type: 'delete_event', id: 'gym', scope: 'series' })
  // Lo que no se entiende entero no se adivina.
  for (const label of ['Editar Café con Leo: en la plaza', 'Guardar una preferencia', 'Editar Otra cosa: inicio 6:00 PM']) assert.equal(back(label), null, label)
})

test('al ajustar una cosa, la tarea de la propuesta conserva su día', async () => {
  const actionLabels = ['Crear: Café con Leo · 2026-12-30 · 6:00 PM', 'Añadir tarea: Comprar pan · 2026-12-31'], message = 'el café mejor a las 7'
  // La IA devuelve solo lo que cambió.
  const plan = wirePlan([wireAction({ type: 'create_event', title: 'Café con Leo', dateISO: '2026-12-30', time: '19:00', sourceText: message })], { mode: 'proposal' })
  const out = await open(message, plan, { events: [], pendingReview: { id: 'lote', originalRequest: 'Café con Leo el miércoles a las 6 y comprar pan el jueves', actionLabels } })
  assert.deepEqual(out.proposed_actions.map(action => action.event ? [action.event.date, action.event.time] : [action.task.label, action.task.date]), [['2026-12-30', '7:00 PM'], ['Comprar pan', '2026-12-31']])
  assert.equal(out.replacesProposalId, 'lote')
})

test('al sumar algo, lo que se repite en la propuesta sigue repitiéndose', () => {
  const body = { mode: 'chat_with_action', reply: 'Listo', actions: [{ type: 'add_event', event: { title: 'Dentista', date: '2026-12-31', time: '10:00 AM' } }], proposed_actions: [] }
  const out = clientSafeAnswer(body, { message: 'agrega dentista el jueves a las 10', events, pendingReview: { id: 'lote', originalRequest: 'x', actionLabels: ['Crear: Inglés · 2026-12-29 · 7:00 PM · los martes y jueves · desde 2026-12-29'] } })
  assert.deepEqual(out.proposed_actions.map(action => [action.type, action.event.title, action.recurrence?.weekdays]), [['add_recurring_event', 'Inglés', [2, 4]], ['add_event', 'Dentista', undefined]])
})

test('«solo el café pero a las 7», y la IA lo vuelve a preguntar: queda a las 7, la hora más cercana a la que tenía', async () => {
  const again = wirePlan([], { mode: 'clarification', needsClarification: true, clarificationQuestion: '¿Quieres mover el café con Leo al miércoles a las 19:00 y dejar sin cambios la clase de yoga?' })
  for (const [text, time] of [['solo el café pero a las 7', '7:00 PM'], ['solo el café pero a las 7 de la mañana', '7:00 AM'], ['solo lo del café con Leo', '6:00 PM']]) {
    const out = await open(text, again)
    assert.equal(out.mode, 'proposal'); assert.deepEqual(out.proposed_actions.map(action => [action.id, action.updates.date, action.updates.time]), [['cafe', '2026-12-30', time]], text)
  }
  assert.doesNotMatch((await open('solo el café pero a las 7', again)).follow_up_question, /\?/)
})

test('si dice que cambió la propuesta, la cambia: no basta con contarlo', async () => {
  const says = wirePlan([], { mode: 'clarification', needsClarification: false, clarificationQuestion: null, userConfirmationText: 'Entendido: el café con Leo queda para el miércoles a las 19:00. ¿Confirmas todos los cambios?' })
  const does = wirePlan([wireAction({ type: 'edit_event', title: '', sourceText: 'el café mejor a las 7', targetEventId: 'cafe', dateISO: '2026-12-30', time: '19:00' })], { mode: 'proposal' })
  const out = await open('no, el café mejor a las 7', [says, does])
  assert.equal(out.mode, 'proposal'); assert.ok(out.proposed_actions.some(action => action.id === 'cafe' && action.updates.time === '7:00 PM' && action.updates.date === '2026-12-30'))
  // Y si vuelve a contarlo sin hacerlo, no lo da por cambiado.
  const twice = await open('no, el café mejor a las 7', [says, says])
  assert.doesNotMatch(`${twice.reply || ''} ${twice.follow_up_question || ''}`, /queda para el miércoles a las 19:00/)
})
