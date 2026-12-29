// Lo que la IA alcanza a ver de la agenda. Con códigos de 36 letras y las instrucciones contadas al doble, de una semana
// movida le llegaban cinco actividades, y contestaba «no encuentro la caminata del viernes». Los nombres son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { shortIds, withLongIds, withShortIds } from '../api/_lib/shortIds.js'
import { prepareNovaRoute } from '../api/_lib/novaRuntime.js'
import { selectNovaRoutes } from '../api/_lib/novaRouter.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { addCivilDays, buildDateContext } from '../api/_lib/dateContext.js'

const NOW = Date.parse('2026-12-28T17:05:00-03:00'), HOY = '2026-12-28', ZONE = 'America/Santiago'
const id = number => `${String(number).padStart(8, '0')}-3F2A-4B7C-9D1E-A0B1C2D3E4F5`
const sees = (message, extra = {}) => { const { body } = sanitizeNovaRequest({ message, clientNow: NOW, clientTimezone: ZONE, events: [], tasks: [], history: [], repeats: true, ...extra }); return prepareNovaRoute(body, buildDateContext(NOW, ZONE), selectNovaRoutes(body)[0]) }
const read = route => JSON.parse(route.systemPrompt.slice(route.systemPrompt.lastIndexOf('{"timezone"')))

test('una semana con cinco cosas por día llega entera, con la conversación, y en el orden del calendario', () => {
  const names = ['Reunión de equipo', 'Almuerzo con Pía', 'Clase de guitarra', 'Llamar a la imprenta', 'Caminar']
  const events = Array.from({ length: 7 }, (_, day) => names.map((title, index) => ({ id: id(day * 5 + index + 1), title, date: addCivilDays(HOY, day), time: `${index + 1}:30 PM`, section: 'evening', location: 'Edificio Las Araucarias, piso 4' }))).flat()
  const tasks = Array.from({ length: 12 }, (_, index) => ({ id: id(100 + index), label: `Preparar la carpeta número ${index + 1}`, date: addCivilDays(HOY, index % 6), done: false }))
  const history = Array.from({ length: 10 }, (_, index) => ({ role: index % 2 ? 'assistant' : 'user', content: index % 2 ? 'Listo, quedó en tu agenda como me dijiste, con su hora y su lugar.' : 'ya, y además tengo que ver lo de la otra semana porque se me junta todo', at: NOW - (10 - index) * 60000 }))
  const route = sees('mueve la clase de guitarra del viernes a las 6', { events: [...events].reverse(), tasks, history }), context = read(route)
  assert.equal(route.history.length, 10); assert.equal(context.tasks.length, 12); assert.equal(context.events.length, 35)
  assert.deepEqual(context.events.map(item => item.date), [...context.events.map(item => item.date)].sort())
  assert.ok(route.inputTokens <= route.maxInputTokens)
})

test('si no caben todas, van las del día y las del nombre que dijo, aunque lo diga de otra forma', () => {
  const far = Array.from({ length: 70 }, (_, index) => ({ id: id(index + 1), title: `Turno ${index}`, date: addCivilDays(HOY, 5 + Math.floor(index / 5)), time: `${index % 5 + 1}:00 PM` }))
  const walk = { id: id(900), title: 'Caminar', date: addCivilDays(HOY, 40), time: '8:15 PM' }, friday = { id: id(901), title: 'Cena', date: addCivilDays(HOY, 4), time: '9:00 PM' }
  const events = [...far, walk, friday]
  assert.ok(read(sees('la caminata déjala a las 8', { events })).events.some(item => item.title === 'Caminar'))
  assert.ok(read(sees('¿qué tengo este viernes?', { events })).events.some(item => item.title === 'Cena'))
})

test('la IA lee «e3» y la app recibe su código entero', async () => {
  const events = [1, 2, 3].map(number => ({ id: id(number), title: ['Dentista', 'Taller', 'Caminar'][number - 1], date: '2026-12-31', time: `${number}:00 PM` })), tasks = [{ id: id(50), label: 'Llamar al banco', done: false }]
  const context = read(sees('mueve la caminata a las 6', { events, tasks }))
  assert.deepEqual([context.events.map(item => item.id), context.tasks.map(item => item.id)], [['e1', 'e2', 'e3'], ['t1']])
  assert.ok(!('section' in context.events[0]))
  const moved = await ask('mueve caminar a las 6 de la tarde', wirePlan([wireAction({ type: 'edit_event', title: '', targetEventId: 'e3', time: '18:00', sourceText: 'mueve caminar a las 6 de la tarde' })]), { clientNow: NOW, events, tasks, history: [] })
  assert.deepEqual(moved.actions.map(action => [action.type, action.id, action.updates.time]), [['edit_event', id(3), '6:00 PM']])
  const done = await ask('ya llamé al banco', wirePlan([wireAction({ type: 'complete_task', title: '', targetTaskId: 't1', done: true, sourceText: 'ya llamé al banco' })]), { clientNow: NOW, events, tasks, history: [] })
  assert.deepEqual(done.actions.map(action => [action.type, action.id]), [['complete_task', id(50)]])
})

test('un nombre corto que no existe o un código de otra cosa no se inventan', () => {
  const ids = shortIds({ events: [{ id: id(1) }], tasks: [{ id: id(2) }] })
  assert.equal(withShortIds(`a ${id(1).toLowerCase()} b ${id(2)} c ${id(9)}`, ids), `a e1 b t1 c ${id(9)}`)
  assert.deepEqual(withLongIds({ actions: [{ targetEventId: 'E1' }, { targetEventId: 'e7' }, { targetTaskId: 't1' }, { targetEventId: id(9) }] }, ids).actions, [{ targetEventId: id(1) }, { targetEventId: 'e7' }, { targetTaskId: id(2) }, { targetEventId: id(9) }])
  // Si algo ya se llama así, no se cambia ninguno.
  assert.equal(shortIds({ events: [{ id: 'e1' }, { id: id(1) }] }).byLong.size, 0)
})
