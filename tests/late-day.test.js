import test from 'node:test'
import assert from 'node:assert/strict'
import { asksLate, isLateKey, lateForOneNote, lateMemory, lateNote, latePace, withoutLateMoves } from '../api/_lib/lateAsk.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { validateNovaPlan } from '../api/_lib/novaContract.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'

test('entiende que se le atrasó el día, o que quiere correr lo que queda', () => {
  for (const text of [
    'se me atrasó todo', 'Se me atrasó todo hoy', 'se me atraso el dia', 'se me atrasaron las cosas', 'se me corrió todo, ayúdame', 'se me juntó todo', 'se me desordenó el día',
    'se me hizo tarde', 'se me hizo tarde, qué hago con lo que queda', 'todo se me atrasó', 'se me atrasó toda la mañana',
    'voy atrasado', 'voy súper atrasada', 'voy atrasada con todo', 'estoy muy atrasado hoy', 'ando atrasado una hora', 'voy una hora atrasado', 'voy 40 minutos tarde', 'voy tarde con todo',
    'me atrasé', 'me atrasé 40 minutos', 'me atrasé una hora, corre todo', 'me atrasé en la pega, reacomoda el día', 'me quedé dormido', 'me quedé dormida, reordena mi día',
    'no alcancé a hacer nada', 'no voy a alcanzar a hacer todo', 'no alcanzo a hacer todo lo de hoy', 'no alcanzo con todo',
    'reordena mi día', 'reorganízame el día', 'reorganiza lo que me queda', 'reacomoda mi tarde', 'reprograma lo que queda de hoy', 'acomoda lo que me queda del día', '¿me reordenas el día?',
    'corre todo una hora', 'corre todo lo de hoy media hora', 'mueve todo una hora más tarde', 'atrasa todo 30 minutos', 'aplaza todo lo que queda media hora', 'pasa todo para una hora más',
    'me desocupo en media hora, reordena lo que queda', 'se me alargó la reunión, corre todo lo demás', 'se me alargó la reunión y voy atrasado con todo',
    'reordena mi día y lo que no alcance déjalo para mañana', 'estoy ocupado hasta las 5, reordena mi día', 'recién me desocupo a las 5, corre lo que queda', 'me atrasé una hora, el gimnasio pásalo al lunes',
  ]) assert.equal(asksLate(text), true, text)
})

test('una sola cosa, otro día o algo que pasa siempre no es el día atrasado', () => {
  for (const text of [
    'voy tarde a la reunión', 'voy atrasado a buscar a mi hermano', 'me atrasé para la reunión de las 10', 'la reunión se atrasó una hora', 'atrasa la reunión media hora', 'el vuelo se atrasó',
    'mañana se me va a atrasar todo', 'mueve todo a mañana', 'pasa todo al lunes', 'la semana pasada se me atrasó todo', 'organiza mi día', 'ordena mi semana', 'ayúdame a organizar el día', 'reorganiza mi semana',
    'voy atrasado con el informe', 'voy atrasado en matemáticas', 'estoy atrasada con la materia', 'no alcancé a estudiar', 'me quedé dormido en la micro ayer', '¿qué tengo hoy?', 'tengo fútbol tarde',
    'borra todo lo de hoy', 'cancela todo', 'se me atrasó el pago de la luz', 'se me atrasó la regla', 'se me hizo tarde para ir al banco', 'quiero correr 30 minutos', 'salir a correr todos los días una hora',
    'correr todo el día', 'reordena mis tareas', 'mi papá viene atrasado', 'llegué tarde a la casa', 'siempre voy atrasado con todo', 'qué hago si se me atrasa todo', 'me atrasé con la entrega', 'voy tarde', 'voy tarde 10 minutos a la reunión',
  ]) assert.equal(asksLate(text), false, text)
})

test('llegar tarde a una sola cosa no es una actividad nueva ni el día entero', () => {
  for (const text of ['voy tarde a la reunión', 'voy 10 minutos tarde a la clase', 'voy atrasado al dentista', 'estoy súper atrasada para la reunión', 'llego como 20 minutos tarde a la cena', 'vamos tarde al cumpleaños'])
    assert.match(lateForOneNote(text), /no la crees/, text)
  for (const text of ['se me atrasó todo', 'voy atrasado con todo', 'voy tarde', 'tengo fútbol tarde', 'voy a la reunión en la tarde', 'el lunes llego tarde por la reunión', 'agenda reunión a las 5 de la tarde para el lunes'])
    assert.equal(lateForOneNote(text), '', text)
})

test('si se lo ofreció conversando, basta con que diga que sí', () => {
  const offered = [{ role: 'user', content: 'qué día más largo' }, { role: 'assistant', content: '¿Quieres que te reordene lo que te queda del día?' }]
  assert.equal(asksLate('sí, dale', offered), true)
  assert.equal(asksLate('no gracias', offered), false)
  assert.equal(asksLate('sí', [{ role: 'user', content: 'hola' }, { role: 'assistant', content: '¿Agendo el dentista?' }]), false)
})

test('desde cuándo retoma, o cuánto se corre, sale de lo que dijo', () => {
  for (const [text, pace] of [
    ['se me atrasó todo', 'ahora'], ['reordena mi día', 'ahora'], ['voy una hora tarde', '+60'], ['voy 40 minutos atrasado', '+40'], ['me atrasé media hora', '+30'], ['corre todo una hora', '+60'],
    ['mueve todo 20 minutos más tarde', '+20'], ['voy con 15 minutos de atraso en todo, corre lo que queda', '+15'], ['me desocupo en media hora, reordena lo que queda', 'en 30'],
    ['me faltan 20 minutos, corre todo lo demás', 'en 20'], ['dame unos 45 minutos y reordena mi día', 'en 45'], ['voy a estudiar 45 minutos y reordena lo que queda', 'ahora'],
    ['estoy ocupado hasta las 5, reordena mi día', 'en 120'], ['recién me desocupo a las 4 y media, corre lo que queda', 'en 90'], ['se me atrasó todo, el gimnasio a las 8', 'ahora'],
  ]) assert.equal(latePace(text, '15:00'), pace, text)
})

test('solo viaja si lo pidió, y con lo que dijo la persona', () => {
  const action = memoryValue => ({ type: 'save_memory', memoryKey: 'dia_atrasado', memoryValue })
  assert.deepEqual(lateMemory(action('+90'), { message: 'voy media hora atrasada' }), { key: 'dia_atrasado', value: '+30', category: 'preference' })
  assert.equal(lateMemory(action('ahora'), { message: 'qué tengo hoy' }), null)
  assert.equal(lateMemory({ ...action('ahora'), type: 'forget_memory' }, { message: 'se me atrasó todo' }), null)
  assert.ok(isLateKey('dia_atrasado') && isLateKey('Día atrasado') && !isLateKey('dia_favorito') && !isLateKey('atraso'))
  assert.equal(lateNote('voy tarde a la reunión'), '')
  assert.match(lateNote('se me atrasó todo'), /dia_atrasado/)
})

test('la IA no reordena por su cuenta; lo que la persona nombró sí va', () => {
  const late = { type: 'save_memory', memoryKey: 'dia_atrasado', memoryValue: 'ahora' }
  const events = [{ id: 'A', title: 'Estudiar historia' }, { id: 'B', title: 'Gimnasio' }], tasks = [{ id: 'T', label: 'Comprar pan' }]
  const moves = ['A', 'B'].map(id => ({ type: 'edit_event', targetEventId: id, title: '', time: '20:00' })), task = { type: 'edit_task', targetTaskId: 'T', title: '' }
  assert.deepEqual(withoutLateMoves([late, ...moves, task], { message: 'se me atrasó todo', events, tasks }), [late])
  assert.deepEqual(withoutLateMoves([late, ...moves], { message: 'se me atrasó todo, el gimnasio a las 8', events, tasks }), [moves[1], late], 'el día se ordena con lo demás ya hecho')
  assert.deepEqual(withoutLateMoves(moves, { message: 'se me atrasó todo', events, tasks }), moves, 'sin el pedido, nada cambia')
  const extra = { type: 'create_event', title: 'Dentista', time: '18:00' }
  assert.deepEqual(withoutLateMoves([late, extra], { message: 'se me atrasó todo y tengo dentista a las 6', events, tasks }), [extra, late])
})

const base = { title: '', subtitle: null, dateText: '', dateISO: null, time: null, durationMinutes: 0, category: 'otro', reminderOffsetMinutes: null, linkedToPreviousEvent: false,
  targetEventId: null, targetTaskId: null, done: null, priority: null, memoryKey: null, memoryValue: null, memoryCategory: null, alert: null, place: null, confidence: 'high' }
// Lunes 28 de diciembre, mediodía en Chile.
const dateContext = buildDateContext(Date.parse('2026-12-28T15:00:00Z'), 'America/Santiago')
const events = [{ id: 'A', title: 'Estudiar historia', date: '2026-12-28', time: '3:00 PM', endTime: '4:00 PM' }, { id: 'B', title: 'Gimnasio', date: '2026-12-28', time: '6:00 PM', endTime: '7:00 PM' }]
const ask = { type: 'save_memory', memoryKey: 'dia_atrasado', memoryValue: 'ahora' }
const plan = (userMessage, actions = [ask], extra = {}) => validateNovaPlan({ payload: { mode: 'chat_with_action', actions: actions.map(action => ({ ...base, sourceText: userMessage, ...action })),
  needsClarification: false, clarificationQuestion: null, userConfirmationText: '' }, userMessage, history: [], events, tasks: [], memories: [], known: [], dateContext, requestId: 'r',
  modes: true, sessions: true, places: true, repeats: true, late: true, ...extra })

test('llega a la app que sabe hacerlo, y a las demás no', () => {
  for (const [message, value] of [['se me atrasó todo', 'ahora'], ['reorganiza mi día', 'ahora'], ['reordéname lo que me queda de hoy', 'ahora'], ['corre todo una hora', '+60'], ['voy 40 minutos tarde', '+40'],
    ['me desocupo en media hora, reordena lo que queda', 'en 30'], ['estoy ocupado hasta las 2, reordena mi día', 'en 120'], ['me quedé dormido', 'ahora'], ['no voy a alcanzar a hacer todo', 'ahora']]) {
    const result = plan(message)
    assert.equal(result.validation.ok, true, `${message}: ${JSON.stringify(result.validation)}`)
    assert.deepEqual(result.actions.map(action => action.memory), [{ key: 'dia_atrasado', value, category: 'preference' }], message)
  }
  assert.equal(plan('se me atrasó todo', [ask], { late: false }).actions.some(action => isLateKey(action.memory?.key)), false)
  assert.equal(sanitizeNovaRequest({ message: 'hola', late: true }).body.late, true)
  assert.equal(sanitizeNovaRequest({ message: 'hola' }).body.late, false)
})

test('si además la IA mueve cosas, solo quedan las que la persona nombró', () => {
  const move = (targetEventId, time) => ({ type: 'edit_event', targetEventId, time })
  assert.deepEqual(plan('se me atrasó todo', [ask, move('A', '16:00'), move('B', '19:00')]).actions.map(action => action.type), ['save_memory'])
  const named = plan('se me atrasó todo, el gimnasio a las 8 de la noche', [ask, move('A', '16:00'), move('B', '20:00')])
  assert.deepEqual(named.actions.map(action => [action.type, action.id || action.memory?.value]), [['edit_event', 'B'], ['save_memory', 'ahora']], JSON.stringify(named.validation))
})
