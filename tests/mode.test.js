import test from 'node:test'
import assert from 'node:assert/strict'
import { asksMode, endsMode, isModeKey, modeMemory, modeNote } from '../api/_lib/modeAsk.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { buildDayNotesPrompt } from '../api/_lib/dayNotes.js'
import { validateNovaPlan } from '../api/_lib/novaContract.js'

const today = '2026-12-28'
const memory = (key, value, message, history) => modeMemory({ type: 'save_memory', memoryKey: key, memoryValue: value }, { message, history, todayISO: today })

test('entiende que está de vacaciones, en pruebas o que quiere calma', () => {
  for (const text of [
    'Estoy de vacaciones hasta el 10 de enero', 'pon el modo vacaciones', 'activa modo semana de pruebas', 'me voy de vacaciones el viernes', 'nos vamos mañana de vacaciones',
    'ya salí de vacaciones!', 'mis vacaciones son del 3 al 15', 'alarga mis vacaciones hasta el 20', 'estoy en semana de pruebas', 'ando con pruebas toda la semana, ayúdame',
    'la próxima semana tengo semana de exámenes', 'empiezan las pruebas el lunes', 'tengo exámenes toda la semana', 'entro en época de finales',
    'no me escribas hasta el lunes', 'por favor no me propongas nada por unos días', 'déjame tranquilo hoy', 'necesito unos días de calma', 'dame dos días sin mensajes',
    'quiero el modo con calma', 'estoy de vacaciones, ¿qué hago hoy?',
    'wena toy en semana de pruebas pofa ayudame', 'toy de vacaciones hasta el lunes',
  ]) assert.equal(asksMode(text), true, text)
})

test('hablar de vacaciones o de una prueba no es pedir un modo', () => {
  for (const text of [
    'definir las vacaciones con Ana a las 10:30', '¿a dónde me voy de vacaciones este año?', 'busca ideas para las vacaciones', 'tengo prueba de historia el jueves',
    'agenda estudiar para la prueba del viernes', '¿cuánto cuesta ir de vacaciones a Pucón?', 'hoy tengo fútbol a las 9', 'no me escribas más', 'tengo que comprar el pasaje de las vacaciones',
    'quiero estar tranquilo con la plata', 'se suspendió la prueba', 'mi hermana está de vacaciones', 'no me hables de tú',
  ]) assert.equal(asksMode(text), false, text)
})

test('entiende que se acabó, y solo si tiene uno puesto', () => {
  for (const text of ['ya volví de vacaciones', 'termina el modo vacaciones', 'saca el modo calma', 'se acabaron las vacaciones', 'terminé las pruebas', 'por fin se acabaron los exámenes', 'ya puedes escribirme', 'vuelve a escribirme', 'llegamos de vacaciones ayer'])
    assert.equal(endsMode(text), true, text)
  for (const text of ['estoy de vacaciones', 'agenda fútbol a las 9', 'terminé la tarea de historia', 'mañana vuelvo al gimnasio']) assert.equal(endsMode(text), false, text)
  assert.equal(modeNote('ya volví de vacaciones', []), '')
  assert.match(modeNote('ya volví de vacaciones', ['modo_vacaciones: hasta 2027-01-10']), /forget_memory/)
  assert.match(modeNote('mejor hasta el 15, sigo de vacaciones', ['modo_vacaciones: hasta 2027-01-10']), /save_memory/)
  assert.equal(modeNote('agenda fútbol hoy a las 9', ['modo_vacaciones: hasta 2027-01-10']), '')
  // Lo aclara justo después de contarlo.
  const told = [{ role: 'user', content: 'mañana salgo de vacaciones' }, { role: 'assistant', content: 'Vacaciones desde mañana hasta el lunes: las tareas esperan.' }]
  assert.match(modeNote('hasta el otro domingo', ['modo_vacaciones: Está de vacaciones del 2026-12-29 al 2027-01-04.'], told), /save_memory/)
  assert.equal(modeNote('hasta el otro domingo', [], told), '')
  assert.equal(modeNote('la reunión es hasta las 5', ['modo_vacaciones: hasta 2027-01-10'], [{ role: 'user', content: 'agenda reunión hoy a las 4' }]), '')
})

test('guarda el modo con fechas que sirven', () => {
  assert.deepEqual(memory('modo_vacaciones', 'hasta 2027-01-10', 'estoy de vacaciones hasta el 10'), { key: 'modo_vacaciones', value: 'hasta 2027-01-10', category: 'preference' })
  assert.equal(memory('modo_vacaciones', 'desde 2027-01-03 hasta 2027-01-10', 'mis vacaciones son del 3 al 10').value, 'desde 2027-01-03 hasta 2027-01-10')
  assert.equal(memory('modo_vacaciones', 'desde 2026-12-28 hasta 2027-01-10', 'del 28 al 10').value, 'hasta 2027-01-10', 'parte hoy')
  assert.equal(memory('modo_vacaciones', 'desde 2026-12-29', 'mañana salgo de vacaciones').value, 'desde 2026-12-29')
  assert.equal(memory('modo_vacaciones', 'hasta 2026-12-29', 'mañana salgo de vacaciones').value, 'desde 2026-12-29', 'esa fecha es la partida')
  assert.equal(memory('modo_vacaciones', 'hasta 2026-12-29', 'mañana salgo al sur de vacaciones').value, 'desde 2026-12-29')
  assert.equal(memory('modo_vacaciones', 'hasta 2027-01-04', 'me voy de vacaciones hasta el lunes').value, 'hasta 2027-01-04')
  assert.equal(memory('modo_vacaciones', 'hasta 2027-01-04', 'me voy de vacaciones por una semana').value, 'hasta 2027-01-04')
  assert.equal(memory('modo_pruebas', 'desde 2027-01-10 hasta 2027-01-04', 'tengo pruebas del 10 al 4').value, 'hasta 2027-01-04')
  assert.equal(memory('modo_vacaciones', 'hasta 2026-12-20', 'estoy de vacaciones hasta el 20').value, 'sin fecha', 'ya pasó')
  assert.equal(memory('modo_vacaciones', 'hasta 2027-12-20', 'estoy de vacaciones hasta diciembre').value, 'sin fecha', 'un año no son vacaciones')
  assert.equal(memory('modo_vacaciones', 'hasta 2027-02-31', 'hasta el 31').value, 'sin fecha', 'no existe')
  assert.equal(memory('modo_vacaciones', 'hasta 2027-01-10', 'estoy de vacaciones').value, 'sin fecha', 'la fecha la inventó la IA')
  assert.equal(memory('modo_vacaciones', 'hasta 2027-01-10', 'hasta el 10', [{ role: 'user', content: 'estoy de vacaciones' }]).value, 'hasta 2027-01-10')
  assert.equal(memory('modo_semana_de_pruebas', 'sin fecha', 'estoy en semana de pruebas').key, 'modo_pruebas')
  assert.equal(memory('modo_calma', 'hasta 2027-01-04', 'no me escribas hasta el lunes').key, 'modo_calma')
  assert.equal(memory('modo_avion', 'hasta 2027-01-04', 'pon modo avión hasta el lunes'), null)
  assert.equal(memory('vacaciones', 'hasta 2027-01-04', 'hasta el lunes'), null)
  assert.equal(isModeKey('Modo vacaciones: hasta el 10') && !isModeKey('moda: jeans'), true)
})

const base = { title: '', subtitle: null, dateText: '', dateISO: null, time: null, durationMinutes: 0, category: 'otro', reminderOffsetMinutes: null, linkedToPreviousEvent: false,
  targetEventId: null, targetTaskId: null, done: null, priority: null, memoryKey: null, memoryValue: null, memoryCategory: null, alert: null, place: null, confidence: 'high' }
const context = buildDateContext(Date.parse('2026-12-28T15:00:00Z'), 'America/Santiago')
const plan = (userMessage, action, { modes = true, memories = [] } = {}) => validateNovaPlan({ payload: { mode: 'chat_with_action', actions: [{ ...base, type: 'save_memory', sourceText: userMessage, ...action }],
  needsClarification: false, clarificationQuestion: null, userConfirmationText: '' }, userMessage, history: [], events: [], tasks: [], memories, known: memories, dateContext: context, requestId: 'r', modes })

test('la app nueva recibe el modo; las anteriores siguen como estaban', () => {
  const said = 'Estoy de vacaciones hasta el 10 de enero'
  const result = plan(said, { memoryKey: 'modo_vacaciones', memoryValue: 'hasta 2027-01-10' })
  assert.equal(result.validation.ok, true, JSON.stringify(result.validation))
  assert.deepEqual(result.actions.map(action => action.memory), [{ key: 'modo_vacaciones', value: 'hasta 2027-01-10', category: 'preference' }])
  const old = plan(said, { memoryKey: 'modo_vacaciones', memoryValue: 'Estás de vacaciones hasta el 10 de enero' }, { modes: false })
  assert.equal(old.actions[0]?.memory.value, 'Estás de vacaciones hasta el 10 de enero')
})

test('termina el modo que tiene puesto sin pedir que confirme', () => {
  const result = plan('ya volví de vacaciones', { type: 'forget_memory', memoryKey: 'modo_vacaciones' }, { memories: ['modo_vacaciones: Vacaciones hasta 2027-01-10'] })
  assert.equal(result.validation.ok, true, JSON.stringify(result.validation))
  assert.deepEqual(result.actions.map(action => [action.type, action.memory.key]), [['forget_memory', 'modo_vacaciones']])
})

test('los mensajes del día respetan el modo', () => {
  const body = { events: [], tasks: [], history: [], recent: [], moments: [{ id: 'm1', date: '2026-12-28', time: '16:00' }], perDay: 1 }
  const prompt = userMemories => buildDayNotesPrompt({ ...body, userMemories }, context)
  assert.match(prompt(['modo_vacaciones: Vacaciones hasta 2027-01-10']), /Está de VACACIONES/)
  assert.match(prompt(['modo_pruebas: Semana de pruebas hasta 2027-01-02']), /Está en SEMANA DE PRUEBAS/)
  assert.doesNotMatch(prompt(['gustos_playa: Te gusta la playa']), /VACACIONES|SEMANA DE PRUEBAS/)
})
