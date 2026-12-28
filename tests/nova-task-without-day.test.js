// Una tarea que nadie fechó llegaba marcada «hoy», y se quedaba en Hoy para siempre.
import test from 'node:test'
import assert from 'node:assert/strict'
import { validateNovaPlan } from '../api/_lib/novaContract.js'
import { draftsFromLabels, taskShelf } from '../api/_lib/novaPendingReview.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const today = '2026-09-10', tomorrow = '2026-09-11'
const note = (userMessage, title, dateISO = null, { history = [], type = 'create_task' } = {}) => {
  const out = validateNovaPlan({ userMessage, tasks: [], events: [], history, dateContext: buildDateContext(Date.parse('2026-09-10T13:00:00Z'), 'America/Santiago'),
    payload: wirePlan([wireAction({ type, title, dateISO, time: null, sourceText: userMessage })]) })
  assert.equal(out.validation.ok, true, `${userMessage}: ${JSON.stringify(out.validation)}`)
  assert.equal(out.actions[0]?.type, 'add_task', JSON.stringify(out.actions))
  return [out.actions[0].task.date, out.actions[0].task.category]
}

test('sin fecha no es de hoy: queda en Tareas', () => {
  assert.deepEqual(note('comprar pan', 'Comprar pan'), [null, 'algún día'])
  assert.deepEqual(note('anota llamar al contador', 'Llamar al contador'), [null, 'algún día'])
})
test('la que dice cuándo va en su lugar', () => {
  assert.deepEqual(note('hoy tengo que pintar la reja', 'Pintar la reja', today), [today, 'hoy'])
  assert.deepEqual(note('mañana tengo que comprar pintura', 'Comprar pintura', tomorrow), [tomorrow, 'semana'])
})
test('si la IA pone hoy y nadie lo dijo, no se le cree: mañana amanecía «Atrasada»', () => {
  assert.deepEqual(note('tengo que ordenar la bodega', 'Ordenar la bodega', today), [null, 'algún día'])
})
test('lo que supone que es hoy se respeta, también si venía de antes en la conversación', () => {
  for (const [said, title] of [['esta noche ver la serie', 'Ver la serie esta noche'], ['más rato tengo que lavar el auto', 'Lavar el auto'], ['es urgente, tengo que llamar al banco', 'Llamar al banco'],
    ['cuando llegue tengo que regar las plantas', 'Regar las plantas']]) assert.deepEqual(note(said, title, today), [today, 'hoy'], said)
  const history = [{ role: 'user', content: '¿qué me falta hoy?' }, { role: 'assistant', content: 'Hoy tienes libre desde las 15:00.' }]
  assert.deepEqual(note('tengo que comprar pan', 'Comprar pan', today, { history }), [today, 'hoy'])
})
test('una propuesta que espera respuesta tampoco la marca de hoy', () => {
  assert.equal(draftsFromLabels(['Añadir tarea: Comprar pan'])[0].task.category, 'algún día')
  assert.deepEqual([taskShelf(null, today), taskShelf(today, today), taskShelf('2026-09-09', today), taskShelf(tomorrow, today), taskShelf(tomorrow)], ['algún día', 'hoy', 'hoy', 'semana', 'hoy'])
})
