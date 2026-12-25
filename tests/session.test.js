import test from 'node:test'
import assert from 'node:assert/strict'
import { asksSession, isSessionKey, lengthsSaid, sessionMemory, sessionNote, withoutTwin } from '../api/_lib/sessionAsk.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { validateNovaPlan } from '../api/_lib/novaContract.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'

const running = ['sesion_foco: Está en una sesión de foco («Estudiar») de 45 minutos que termina a las 12:40. Le quedan 30 minutos.']
const value = (memoryValue, message, extra = {}) => sessionMemory({ type: 'save_memory', memoryKey: 'sesion_foco', memoryValue }, { message, ...extra })?.value

test('entiende que se va a concentrar ahora', () => {
  for (const text of [
    'Voy a estudiar 45 minutos', 'voy a estudiar matemáticas una hora', 'quiero leer media hora', 'empieza una sesión de foco', 'una sesión de foco de 25 minutos para el informe',
    'pon un pomodoro', 'me pongo a trabajar en el informe por hora y media', 'ahora voy a leer 20 minutos', 'estudiar 45 minutos', 'estudiar 1 hora y 20',
    'necesito concentrarme cuarenta y cinco minutos', 'voy a trabajar hasta las 6', 'voy a estudiar hasta las 7 y media', 'modo concentración', 'ayúdame a concentrarme 30 min',
    'voy a hacer la tarea de historia 40 minutos', 'voy a ordenar mi pieza media hora', 'hoy quiero una sesión de foco de 50 minutos', 'wena voy a estudiar 1h',
  ]) assert.equal(asksSession(text), true, text)
})

test('con hora, para otro día o contando algo que ya pasó, sigue siendo lo de siempre', () => {
  for (const text of [
    'mañana voy a estudiar 45 minutos', 'voy a estudiar a las 5 por 45 minutos', 'estudiar 45 minutos en la tarde', 'agenda estudiar 45 minutos', 'tengo que estudiar para la prueba',
    'estudié 45 minutos', 'ayer estudié una hora', 'fútbol 90 minutos', 'voy a dormir 20 minutos', 'reunión de 45 minutos', 'quiero estudiar 3 horas esta semana',
    'organiza mi día: estudiar 2 horas y gimnasio', 'voy a estudiar de 5 a 6', 'quiero estudiar todos los días 30 minutos', '¿cuánto debería estudiar?',
    'recuérdame estudiar en 45 minutos', 'estudiar 45 minutos, lavar la ropa y llamar a mi mamá', 'avísame en 45 minutos', 'el viernes una sesión de foco a las 5', 'comprar pan',
  ]) assert.equal(asksSession(text), false, text)
})

test('contesta cuánto rato, después de decir en qué', () => {
  const asked = [{ role: 'user', content: 'quiero estudiar' }, { role: 'assistant', content: '¿Cuánto rato?' }]
  assert.equal(asksSession('45 minutos', asked), true)
  assert.equal(asksSession('45 minutos'), false)
  assert.equal(asksSession('45 minutos', [{ role: 'user', content: 'agenda estudiar mañana' }, { role: 'assistant', content: '¿Cuánto dura?' }]), false)
})

test('las duraciones, con números o con palabras', () => {
  for (const [text, minutes] of [['media hora', 30], ['1 hora y 20', 80], ['cuarenta y cinco minutos', 45], ['hora y media', 90], ['dos horas y media', 150], ['1h', 60], ['tres cuartos de hora', 45], ['una hora y cuarto', 75], ['90 min', 90]])
    assert.deepEqual(lengthsSaid(text), [minutes], text)
  assert.deepEqual(lengthsSaid('estudiar para la prueba'), [])
})

test('la duración la dice la persona, no la IA', () => {
  assert.equal(value('45 | Estudiar', 'voy a estudiar 45 minutos'), '45 | Estudiar')
  assert.equal(value('60 | Estudiar', 'voy a estudiar 45 minutos'), '45 | Estudiar')
  assert.equal(value('0 | Leer', 'pon una sesión de foco para leer'), '0 | Leer')
  assert.equal(value('45', 'una sesión de foco'), '0', 'sin decirla, la de siempre')
  assert.equal(value('0 | Leer', 'pomodoro para leer'), '25 | Leer')
  assert.equal(value('45 | Sesión de foco', 'una sesión de foco de 45 minutos'), '45')
  assert.equal(value('600 | Estudiar', 'voy a estudiar 10 horas'), '240 | Estudiar', 'tope')
  assert.equal(value('100 | Trabajar', 'voy a trabajar hasta las 6', { now: '16:15' }), '105 | Trabajar')
  assert.equal(value('100 | Trabajar', 'voy a trabajar hasta las 6', { now: '18:15' }), undefined, 'faltan casi doce horas')
  assert.equal(value('45 | Estudiar', 'agenda estudiar mañana'), undefined, 'no lo pidió')
})

test('detenerla, seguirla, terminarla y alargarla, solo si hay una', () => {
  for (const [said, expected] of [['pausa', 'pausa'], ['detener', 'pausa'], ['sigue', 'sigue'], ['continuar', 'sigue'], ['termina', 'termina'], ['+10', '+10'], ['+900', '+240']]) {
    assert.equal(value(said, 'eso', { memories: running }), expected, said)
    assert.equal(value(said, 'eso'), undefined, said)
  }
  assert.equal(sessionMemory({ type: 'forget_memory', memoryKey: 'sesion_foco' }, { message: 'termina la sesión', memories: running }).value, 'termina')
  assert.equal(sessionMemory({ type: 'save_memory', memoryKey: 'sesion_de_psicologo', memoryValue: 'los lunes' }, { message: 'mi sesión es los lunes' }), null)
  assert.equal(isSessionKey('Sesión de foco') && isSessionKey('sesion_foco') && !isSessionKey('sesion_psicologo'), true)
})

test('la nota va solo si viene al caso', () => {
  assert.match(sessionNote('voy a estudiar 45 minutos'), /sesion_foco/)
  assert.equal(sessionNote('agenda fútbol hoy a las 9'), '')
  assert.match(sessionNote('dame un rato más', running), /\+10/)
  assert.equal(/Va a concentrarse AHORA/.test(sessionNote('dame un rato más', running)), false)
})

test('no la repite como evento, y deja lo demás que pidió', () => {
  const session = { type: 'save_memory', memoryKey: 'sesion_foco', memoryValue: '60 | Estudiar física' }, bread = { type: 'create_task', title: 'Comprar pan' }
  assert.deepEqual(withoutTwin([session, { type: 'create_event', title: 'Estudiar física', time: '12:00' }, bread]), [session, bread])
  assert.deepEqual(withoutTwin([{ type: 'create_event', title: 'Estudiar física', time: '12:00' }]), [{ type: 'create_event', title: 'Estudiar física', time: '12:00' }])
})

const base = { title: '', subtitle: null, dateText: '', dateISO: null, time: null, durationMinutes: 0, category: 'otro', reminderOffsetMinutes: null, linkedToPreviousEvent: false,
  targetEventId: null, targetTaskId: null, done: null, priority: null, memoryKey: null, memoryValue: null, memoryCategory: null, alert: null, place: null, confidence: 'high' }
const context = buildDateContext(Date.parse('2026-12-28T15:00:00Z'), 'America/Santiago')
const plan = (userMessage, action, { sessions = true, memories = [] } = {}) => validateNovaPlan({ payload: { mode: 'chat_with_action', actions: [{ ...base, type: 'save_memory', sourceText: userMessage, ...action }],
  needsClarification: false, clarificationQuestion: null, userConfirmationText: '' }, userMessage, history: [], events: [], tasks: [], memories, known: memories, dateContext: context, requestId: 'r', modes: true, sessions })

test('la app nueva la recibe; las anteriores no', () => {
  const result = plan('voy a estudiar 45 minutos', { memoryKey: 'sesion_foco', memoryValue: '45 | Estudiar' })
  assert.equal(result.validation.ok, true, JSON.stringify(result.validation))
  assert.deepEqual(result.actions.map(action => action.memory), [{ key: 'sesion_foco', value: '45 | Estudiar', category: 'preference' }])
  const ended = plan('ya terminé', { type: 'forget_memory', memoryKey: 'sesion_foco' }, { memories: running })
  assert.deepEqual(ended.actions.map(action => [action.type, action.memory.value]), [['save_memory', 'termina']])
  assert.equal(sanitizeNovaRequest({ message: 'hola', sessions: true }).body.sessions, true)
  assert.equal(sanitizeNovaRequest({ message: 'hola' }).body.sessions, false)
})
