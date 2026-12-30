// Con una propuesta en pantalla, la persona la contesta o la ajusta, y en el mismo mensaje pide otra cosa. Lo nuevo se perdía sin decirlo, se sumaba
// justo a lo que había rechazado, o un «quita» de otra actividad vaciaba la propuesta. Los nombres son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { decidesAnd } from '../api/_lib/decidesAnd.js'
import { aboutPlan } from '../api/_lib/aboutPlan.js'
import { partOfReview } from '../api/_lib/partOfReview.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), HOY = '2026-12-29', MIERCOLES = '2026-12-30', JUEVES = '2026-12-31', VIERNES = '2027-01-01', SABADO = '2027-01-02', DOMINGO = '2027-01-03'
const events = [
  { id: 'yog', title: 'Yoga', date: HOY, time: '7:00 PM', section: 'focus' }, { id: 'cen', title: 'Cena con Pía', date: SABADO, time: '9:00 PM', section: 'evening' },
  { id: 'ana', title: 'Reunión con Ana', date: MIERCOLES, time: '3:00 PM', section: 'focus' }, { id: 'nat', title: 'Natación', date: VIERNES, time: '6:00 PM', section: 'evening' }]
const tasks = [{ id: 'pan', label: 'Comprar pan', date: HOY, done: false, priority: 'Media' }]
const SHOWN = 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.', wanted = 'hazme un hueco para estudiar el jueves'
const block = (title, date, time, endTime) => ({ type: 'add_event', event: { title, date, time, endTime } })
const study = block('Estudiar', JUEVES, '6:00 PM', '7:00 PM'), rehearsal = block('Ensayo', DOMINGO, '5:00 PM', '6:00 PM')
const one = { labels: ['Crear: Estudiar · 2026-12-31 · 6:00 PM–7:00 PM'], actions: [study] }, two = { labels: [...one.labels, 'Crear: Ensayo · 2027-01-03 · 5:00 PM–6:00 PM'], actions: [study, rehearsal] }
const moves = { labels: ['Editar Natación: 2027-01-01 · inicio 8:00 PM'], actions: [{ type: 'edit_event', id: 'nat', updates: { date: VIERNES, time: '8:00 PM' } }] }
const errand = { labels: ['Añadir tarea: Comprar pilas', ...one.labels], actions: null }
async function say(message, plan, { lot = one, history = [['user', wanted], ['assistant', SHOWN]], mode = 'chat_with_action', text = 'Listo.', ...extra } = {}) {
  const wire = list => wirePlan(list.map(action => wireAction({ sourceText: message, title: '', durationMinutes: 0, ...action })), { mode, userConfirmationText: text })
  const out = await ask(message, Array.isArray(plan[0]) ? plan.map(wire) : wire(plan), { clientNow, events, tasks, history: history.map(([role, content], i) => ({ role, content, at: clientNow - (history.length - i) * 40000 })), repeats: true, late: true, alarms: true,
    alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 122, pendingReview: { id: 'lote', originalRequest: wanted, actionLabels: lot.labels }, ...(lot.actions ? { pendingProposal: { id: 'lote', originalRequest: wanted, actions: lot.actions } } : {}), ...extra })
  return { ...out, text: `«${message}»: ${JSON.stringify([out.calls, out.mode, out.proposalDecision, out.actions, out.proposed_actions, out.reply, out.follow_up_question])}` }
}
const now = out => [...out.actions || [], ...out.proposed_actions || []].map(({ type, event, task, id, updates }) => event ? `${event.title} ${event.date.slice(5)} ${event.time}` : task ? task.label : `${type} ${id}${updates ? ` ${Object.values(updates).join(' ')}` : ''}`)
const milk = [{ type: 'create_task', title: 'Comprar leche', sourceText: 'anota comprar leche' }], same = { type: 'create_event', title: 'Estudiar', dateISO: JUEVES, time: '18:00', durationMinutes: 60 }, ESTUDIAR = 'Estudiar 12-31 6:00 PM', ENSAYO = 'Ensayo 01-03 5:00 PM'

test('qué decide y qué más pide, dicho de muchas formas', () => {
  const read = (message, last = SHOWN) => { const out = decidesAnd({ message, history: [{ role: 'assistant', content: last }], pendingReview: { id: 'lote', originalRequest: wanted, actionLabels: one.labels }, events, tasks }, HOY); return out && [out.decision, out.asks, out.rest] }
  for (const [message, want] of [
    ['aplícala y anota comprar leche', ['confirm', 'request', 'anota comprar leche']], ['anota comprar leche y aplica la propuesta', ['confirm', 'request', 'anota comprar leche']], ['sí, y mañana médico a las 9', ['confirm', 'request', 'mañana médico a las 9']],
    ['no, gracias. anota comprar leche', ['discard', 'request', 'anota comprar leche']], ['descártala y pon el yoga a las 8', ['discard', 'request', 'pon el yoga a las 8']], ['no. tarea: llamar al banco mañana', ['discard', 'request', 'tarea: llamar al banco mañana']],
    ['aplícala. ¿qué tengo mañana?', ['confirm', 'question', '¿qué tengo mañana?']], ['aplícala, así me organizo mejor', ['confirm', 'comment', 'así me organizo mejor']]]) assert.deepEqual(read(message), want, message)
  // Habla de la propuesta, o puede ser la razón para correrla: lo lee la IA con todo a la vista.
  for (const message of ['sí', 'no', 'aplícala', 'no, gracias', 'sí, pero a las 6', 'sí, y avísame 10 minutos antes', 'no, mejor el viernes', 'no, a las 6', 'no, el jueves no puedo', 'no, el jueves tengo médico a las 6', 'aplícala pero estudiar a las 8',
    'aplícala. ¿puedes pasarla al viernes?', 'no quiero estudiar después de las 8', 'ya compré el pan', 'sí, con Leo', 'dale, y otro igual el sábado']) assert.equal(read(message), null, message)
  // Un «sí» contesta lo último que se dijo.
  assert.equal(read('sí, y anota comprar leche', '¿Te aviso antes de la cena?'), null)
})
test('«aplícala y anota comprar leche»: la IA lee solo lo nuevo, y queda todo en la propuesta', async () => {
  for (const message of ['aplícala y anota comprar leche', 'sí, y anota comprar leche', 'anota comprar leche y aplica la propuesta']) for (const plan of [milk, [same, ...milk]]) {
    const out = await say(message, plan)
    assert.deepEqual([out.calls, out.mode, out.replacesProposalId, now(out).sort()], [1, 'proposal', 'lote', ['Comprar leche', ESTUDIAR].sort()], out.text)
    assert.equal(out.sent.message, 'anota comprar leche'); assert.match(out.sent.reminder, /ya la aceptó/); assert.equal(out.follow_up_question, 'Sumé lo nuevo a la propuesta: con Aplicar queda todo.')
  }
  // La app que lo entiende aplica y guarda lo nuevo de una vez.
  const at = await say('aplícala y anota comprar leche', milk, { decidesAndMore: true, iosBuild: 123 })
  assert.deepEqual([at.proposalDecision, now(at), at.replacesProposalId], [{ id: 'lote', decision: 'confirm' }, ['Comprar leche'], undefined], at.text)
  // Un «bueno» puede ser una muletilla: no aplica nada solo.
  const weak = await say('bueno, y anota comprar leche', milk, { decidesAndMore: true, iosBuild: 123 })
  assert.deepEqual([weak.proposalDecision, weak.mode], [undefined, 'proposal'], weak.text)
})
test('«no, gracias. anota comprar leche»: lo rechazado no vuelve', async () => {
  for (const message of ['no, gracias. anota comprar leche', 'descártala y anota comprar leche', 'mejor no, anota comprar leche']) for (const plan of [milk, [same, ...milk]]) {
    const out = await say(message, plan)
    assert.deepEqual([out.calls, now(out), out.follow_up_question], [1, ['Comprar leche'], 'Lo anterior queda fuera.'], out.text)
    const at = await say(message, plan, { decidesAndMore: true, iosBuild: 123 })
    assert.deepEqual([at.proposalDecision, now(at)], [{ id: 'lote', decision: 'discard' }, ['Comprar leche']], at.text)
  }
})
test('lo que no se pudo leer se dice, y a una pregunta se contesta', async () => {
  const lost = await say('aplícala y anota comprar leche', [], { mode: 'confirmation', text: 'De acuerdo.' })
  assert.deepEqual([now(lost), lost.reply], [[], 'Para guardar la propuesta, toca Aplicar. Después dime de nuevo esto y lo hago: «anota comprar leche».'], lost.text)
  const asked = await say('aplícala. ¿qué tengo mañana?', [], { mode: 'chat_only', text: 'Mañana tienes la reunión con Ana a las 15:00.' })
  assert.deepEqual([now(asked), asked.reply], [[], 'Mañana tienes la reunión con Ana a las 15:00. Para guardar la propuesta, toca Aplicar.'], asked.text)
  const liked = await say('aplícala, así me organizo mejor', [], { mode: 'confirmation', text: 'De acuerdo.' })
  assert.deepEqual(liked.proposalDecision, { id: 'lote', decision: 'confirm' }, liked.text)
})
test('ajusta la propuesta y pide otra cosa: quedan las dos, y si falta una se dice', async () => {
  const later = { ...same, time: '20:00' }, LATER = 'Estudiar 12-31 8:00 PM'
  for (const [other, plan, done] of [['quita el yoga de hoy', [{ type: 'delete_event', targetEventId: 'yog' }], 'delete_event yog'], ['anota comprar leche', milk, 'Comprar leche'], ['ya no voy al yoga hoy', [{ type: 'delete_event', targetEventId: 'yog' }], 'delete_event yog'],
    ['la cena con Pía es el domingo', [{ type: 'edit_event', targetEventId: 'cen', dateISO: DOMINGO }], `edit_event cen ${DOMINGO}`]]) for (const message of [`estudiar mejor a las 8 de la noche y ${other}`, `${other}. estudiar mejor a las 8 de la noche`]) {
    // La IA cita de cada cosa su propia parte.
    const mine = { ...later, sourceText: 'estudiar mejor a las 8 de la noche' }, theirs = plan.map(action => ({ ...action, sourceText: other }))
    const both = await say(message, [mine, ...theirs], { lot: two, mode: 'proposal' })
    assert.equal(both.calls, 1, both.text); assert.equal(now(both).length, 3, both.text); for (const item of [LATER, ENSAYO, done]) assert.ok(now(both).some(text => text.startsWith(item)), `${item} ${both.text}`)
    const first = await say(message, [mine], { lot: two, mode: 'proposal' }), second = await say(message, theirs, { lot: two })
    assert.deepEqual(now(first).sort(), [LATER, ENSAYO].sort(), first.text); assert.ok(first.follow_up_question.includes(`Me faltó esto: «${other}». Dímelo de nuevo y lo hago.`), first.text)
    assert.ok([ESTUDIAR, ENSAYO].every(item => now(second).includes(item)) && now(second).length === 3, second.text); assert.ok(second.follow_up_question.includes('Me faltó esto: «estudiar mejor a las 8 de la noche». Dímelo de nuevo y lo hago.'), second.text)
  }
})
test('contar por qué la cambia no es pedir otra cosa', async () => {
  for (const why of ['necesito descansar el sábado', 'tengo clases hasta las 7', 'quiero dormir temprano', 'porque tengo que salir antes', 'el ensayo déjalo igual', 'el lunes tengo prueba de química', 'gracias']) {
    const out = await say(`estudiar mejor a las 8 de la noche, ${why}`, [{ ...same, time: '20:00' }, { type: 'create_event', title: 'Ensayo', dateISO: DOMINGO, time: '17:00', durationMinutes: 60 }], { lot: two, mode: 'proposal' })
    assert.deepEqual(now(out).sort(), ['Estudiar 12-31 8:00 PM', ENSAYO].sort(), out.text); assert.doesNotMatch(`${out.follow_up_question}`, /Me faltó/, out.text)
  }
  assert.deepEqual(aboutPlan('estudiar mejor a las 8 y quita el yoga de hoy', ['Estudiar'], events), { own: 'estudiar mejor a las 8', rest: 'quita el yoga de hoy' })
  assert.deepEqual(aboutPlan('ponlo a las 8 y que dure dos horas', ['Estudiar'], events), { own: 'ponlo a las 8 y que dure dos horas', rest: '' })
})
test('un cambio de otra actividad no toca la propuesta', async () => {
  const other = await say('la reunión con Ana es el jueves', [{ type: 'edit_event', targetEventId: 'ana', dateISO: JUEVES }])
  assert.deepEqual(now(other), [ESTUDIAR, `edit_event ana ${JUEVES}`], other.text)
  const named = await say('a la natación ponle acuagym', [{ type: 'edit_event', targetEventId: 'nat', title: 'Acuagym' }])
  assert.deepEqual(now(named), [ESTUDIAR, 'edit_event nat Acuagym'], named.text)
  // «Agenda estudiar también el sábado» suma otro; «pásalo al sábado» lo corre.
  const saturday = { ...same, dateISO: SABADO }
  assert.deepEqual(now(await say('agenda estudiar también el sábado', [saturday], { mode: 'proposal' })), [ESTUDIAR, 'Estudiar 01-02 6:00 PM']); assert.deepEqual(now(await say('pasa estudiar al sábado', [saturday])), ['Estudiar 01-02 6:00 PM'])
})
test('«no, el jueves tengo médico a las 6»: no quedan los dos a la misma hora', async () => {
  const doctor = { type: 'create_event', title: 'Médico', dateISO: JUEVES, time: '18:00' }, message = 'no, el jueves tengo médico a las 6'
  const alone = await say(message, [doctor]); assert.deepEqual(now(alone), ['Médico 12-31 6:00 PM'], alone.text); assert.match(alone.follow_up_question, /«Estudiar» queda fuera: a esa hora tienes «Médico»/)
  const moved = await say(message, [doctor, { ...same, time: '20:00' }]); assert.deepEqual(now(moved).sort(), ['Estudiar 12-31 8:00 PM', 'Médico 12-31 6:00 PM'], moved.text); assert.match(moved.follow_up_question, /«Estudiar» queda el jueves 31 a las 20:00, porque a las 18:00 tienes «Médico»/)
  // A otra hora no se sabe si lo rechaza: sigue, y dice cómo sacarlo. Vale también contestado en corto.
  const early = await say('no. el jueves tengo médico a las 9', [{ ...doctor, time: '09:00' }]), offer = 'Lo sumé, y «Estudiar» sigue en la propuesta. Si ya no va, dime «saca Estudiar».'
  assert.deepEqual([now(early).sort(), early.follow_up_question], [[ESTUDIAR, 'Médico 12-31 9:00 AM'], offer], early.text)
  const both = { labels: ['Crear: Médico · 2026-12-31 · 9:00 AM', ...one.labels], actions: [{ type: 'add_event', event: { title: 'Médico', date: JUEVES, time: '9:00 AM' } }, study] }
  for (const answer of ['saca Estudiar', 'sácalo', 'ya no va', 'sí, quítalo porfa']) assert.deepEqual(now(await say(answer, [], { lot: both, mode: 'confirmation', text: 'De acuerdo.', history: [['user', wanted], ['assistant', SHOWN], ['user', 'no. el jueves tengo médico a las 9'], ['assistant', `${offer} ${SHOWN}`]] })), ['Médico 12-31 9:00 AM'], answer)
})
test('compartir una palabra no es elegir una parte', () => {
  const pick = message => partOfReview(message, [...errand.labels, 'Crear: Cena con Leo · 2027-01-02 · 8:00 PM'], { todayISO: HOY })?.keep || null
  for (const message of ['descártala y anota comprar leche', 'descártala, ya compré el pan', 'descarta eso y agéndame almuerzo con Leo el domingo', 'estudiar a las 8, la cena déjala igual']) assert.equal(pick(message), null, message)
  for (const [message, want] of [['descarta todo y deja solo lo de comprar', [0]], ['descarta eso y compra las pilas', [0]], ['sin la cena del sábado', [0, 1]], ['solo lo de Leo', [2]], ['descarta la cena', [0, 1]]]) assert.deepEqual(pick(message), want, message)
})
test('una propuesta que mueve algo sin hora de término se puede ajustar', async () => {
  const { body } = sanitizeNovaRequest({ message: 'mejor a las 9', events, tasks, history: [], clientNow, clientTimezone: 'America/Santiago', pendingProposal: { id: 'lote', originalRequest: 'pasa la natación a las 8', actions: moves.actions } })
  assert.equal(body.pendingProposal?.actions[0].id, 'nat')
  for (const mode of ['proposal', 'chat_with_action']) { const out = await say('mejor a las 9', [{ type: 'edit_event', targetEventId: 'nat', dateISO: VIERNES, time: '21:00' }], { lot: moves, mode }); assert.deepEqual([out.calls, now(out).length, out.proposed_actions[0].updates.time], [1, 1, '9:00 PM'], out.text) }
})
