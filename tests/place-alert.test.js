import test from 'node:test'
import assert from 'node:assert/strict'
import { asksPlace, isPlaceKey, placeMemory, placeNote, withoutPlaceTwins } from '../api/_lib/placeAsk.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { validateNovaPlan } from '../api/_lib/novaContract.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'

const value = (memoryValue, message, history) => placeMemory({ type: 'save_memory', memoryKey: 'aviso_lugar', memoryValue }, { message, history })?.value

test('entiende que el aviso es por un lugar y no por una hora', () => {
  for (const text of [
    'cuando llegue a la casa recuérdame sacar la ropa', 'Cuando llegue a casa, sacar la ropa de la lavadora', 'al llegar a la casa avísame que tengo que regar',
    'apenas llegue al trabajo recuérdame mandar el correo', 'recuérdame comprar pan cuando salga de la pega', 'avísame al salir de la oficina que tengo que pasar al súper',
    'cuando vuelva a la casa tengo que lavar', 'cada vez que llegue a la oficina recuérdame marcar la entrada', 'cuando esté en la casa recuérdame botar la basura',
    'cuando pase por la farmacia recuérdame comprar vendas', 'recuérdame sacar la ropa cuando llegue', 'recuérdame llevar el paraguas cuando salga', 'al salir de la casa recuérdame las llaves',
    'cuando vaya al súper recuérdame comprar leche y huevos', 'antes de salir de la casa recuérdame apagar la estufa', 'en cuanto llegue al gimnasio avísame que tengo que pagar la mensualidad',
    'cuando llegue a la u recuérdame imprimir el informe', 'cuando llegue a la casa de mi mamá recuérdame devolverle el libro', 'llegando a la casa recuérdame sacar la carne',
    'qué tengo que hacer cuando llegue a la casa', 'cuando llegue a la casa recuérdame sacar la ropa y mañana a las 9 tengo dentista', 'cuando me vaya del trabajo recuérdame llevar el notebook', 'y también cuando salga que compre agua', 'cuando llegue que saque la ropa',
  ]) assert.equal(asksPlace(text), true, text)
})

test('un momento, otra persona o una cosa que llega no son un lugar', () => {
  for (const text of [
    'mañana llego a la casa a las 6', 'cuando llegue el pedido recuérdame pagarle', 'cuando llegue mi mamá recuérdame contarle', 'cuando salga de vacaciones quiero ir a la playa',
    'cuando salga de la reunión avísame', 'cuando salga de clases tengo que ir al dentista', 'tengo fútbol a las 9', 'voy a estudiar 45 minutos', 'recuérdame llamar a Ana mañana a las 10',
    'salí de la casa a las 8', 'quiero ir a la playa', 'cuando termine de estudiar avísame', 'avísame cuando sean las 5', 'al final del día recuérdame leer', 'cuando esté lista la comida avísame',
    'llegar temprano al trabajo mañana', 'cuando me despierte recuérdame tomar agua', 'cuando vuelva de viaje recuérdame lavar el auto',
  ]) assert.equal(asksPlace(text), false, text)
})

test('contesta en qué lugar, después de pedirlo', () => {
  const asked = [{ role: 'user', content: 'cuando llegue recuérdame sacar la ropa' }, { role: 'assistant', content: '¿A qué lugar?' }]
  assert.equal(asksPlace('a la casa', asked), true)
  assert.equal(asksPlace('a la casa'), false)
  assert.equal(asksPlace('a las 6', [{ role: 'user', content: 'tengo dentista' }, { role: 'assistant', content: '¿A qué hora?' }]), false)
  assert.equal(value('llegar | casa | sacar la ropa', 'a la casa', asked), 'llegar | casa | Sacar la ropa')
})

test('llegar, salir y «cada vez» los dice la persona, no la IA', () => {
  assert.equal(value('llegar | la casa | sacar la ropa.', 'cuando llegue a la casa recuérdame sacar la ropa'), 'llegar | casa | Sacar la ropa')
  assert.equal(value('llegar | trabajo | comprar pan', 'recuérdame comprar pan cuando salga de la pega'), 'salir | trabajo | Comprar pan')
  assert.equal(value('llegar | oficina | marcar la entrada', 'cada vez que llegue a la oficina recuérdame marcar la entrada'), 'siempre llegar | oficina | Marcar la entrada')
  assert.equal(value('siempre llegar | casa | sacar la ropa', 'cuando llegue a la casa recuérdame sacar la ropa'), 'llegar | casa | Sacar la ropa')
  assert.equal(value('salir | casa | llevar las llaves', 'al salir de la casa recuérdame las llaves y al llegar al trabajo mandar el correo'), 'salir | casa | Llevar las llaves', 'dijo las dos: vale la de cada cosa')
  assert.equal(value('llegar | casa de mi mamá | Devolverle el libro', 'cuando llegue a la casa de mi mamá recuérdame devolverle el libro'), 'llegar | casa de mi mamá | Devolverle el libro')
})

test('sin lugar, sin cosa o sin haberlo pedido, no hay aviso', () => {
  const message = 'cuando llegue a la casa recuérdame sacar la ropa'
  for (const wrong of ['', 'llegar', 'llegar | casa', 'llegar | casa | ', 'llegar | | Sacar la ropa']) assert.equal(value(wrong, message), undefined, wrong)
  assert.equal(value('llegar | casa | Sacar la ropa', 'comprar pan'), undefined)
  assert.equal(placeMemory({ type: 'forget_memory', memoryKey: 'aviso_lugar' }, { message }), null)
  assert.ok(isPlaceKey('aviso_lugar') && isPlaceKey('Avisos por lugar') && !isPlaceKey('lugar_ciudad') && !isPlaceKey('aviso_banco'))
})

test('no queda dos veces: lo mismo como tarea o con una hora inventada se quita', () => {
  const mine = { type: 'save_memory', memoryKey: 'aviso_lugar', memoryValue: 'llegar | casa | Sacar la ropa' }
  const other = { type: 'create_event', title: 'Dentista', time: '09:00' }
  assert.deepEqual(withoutPlaceTwins([mine, { type: 'create_task', title: 'Sacar la ropa' }, { type: 'create_reminder', title: 'Sacar ropa', time: '18:00' }, other]), [mine, other])
  assert.deepEqual(withoutPlaceTwins([{ type: 'create_task', title: 'Sacar la ropa' }, other]).length, 2)
})

test('la nota viaja solo cuando viene al caso', () => {
  assert.match(placeNote('cuando llegue a la casa recuérdame sacar la ropa'), /aviso_lugar/)
  assert.equal(placeNote('mañana tengo dentista a las 9'), '')
})

const base = { title: '', subtitle: null, dateText: '', dateISO: null, time: null, durationMinutes: 0, category: 'otro', reminderOffsetMinutes: null, linkedToPreviousEvent: false,
  targetEventId: null, targetTaskId: null, done: null, priority: null, memoryKey: null, memoryValue: null, memoryCategory: null, alert: null, place: null, confidence: 'high' }
const context = buildDateContext(Date.parse('2026-12-28T15:00:00Z'), 'America/Santiago')
const plan = (userMessage, actions, { places = true } = {}) => validateNovaPlan({ payload: { mode: 'chat_with_action', actions: actions.map(action => ({ ...base, sourceText: userMessage, ...action })),
  needsClarification: false, clarificationQuestion: null, userConfirmationText: '' }, userMessage, history: [], events: [], tasks: [], memories: [], known: [], dateContext: context, requestId: 'r', modes: true, sessions: true, places })
const memory = (memoryValue, sourceText) => ({ type: 'save_memory', memoryKey: 'aviso_lugar', memoryValue, ...(sourceText ? { sourceText } : {}) })

test('la app nueva lo recibe, con lo demás que pidió', () => {
  const one = plan('cuando llegue a la casa recuérdame sacar la ropa', [memory('llegar | casa | Sacar la ropa')])
  assert.equal(one.validation.ok, true, JSON.stringify(one.validation))
  assert.deepEqual(one.actions.map(action => action.memory), [{ key: 'aviso_lugar', value: 'llegar | casa | Sacar la ropa', category: 'preference' }])
  const both = plan('cuando llegue a la casa recuérdame sacar la ropa y mañana a las 9 tengo dentista',
    [memory('llegar | casa | Sacar la ropa', 'cuando llegue a la casa recuérdame sacar la ropa'), { type: 'create_event', title: 'Dentista', dateText: 'mañana', dateISO: '2026-12-29', time: '09:00', sourceText: 'mañana a las 9 tengo dentista' }])
  assert.deepEqual(both.actions.map(action => action.type), ['save_memory', 'add_event'], JSON.stringify(both.validation))
  const two = plan('cuando llegue a la casa recuérdame sacar la ropa y al salir del trabajo comprar pan',
    [memory('llegar | casa | Sacar la ropa', 'cuando llegue a la casa recuérdame sacar la ropa'), memory('salir | trabajo | Comprar pan', 'al salir del trabajo comprar pan')])
  assert.deepEqual(two.actions.map(action => action.memory.value), ['llegar | casa | Sacar la ropa', 'salir | trabajo | Comprar pan'])
  assert.equal(sanitizeNovaRequest({ message: 'hola', places: true }).body.places, true)
  assert.equal(sanitizeNovaRequest({ message: 'hola' }).body.places, false)
})
