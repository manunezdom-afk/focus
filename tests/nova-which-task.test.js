// «Tengo que comprar el regalo» → «ya lo compré»: contestaba «Hay varias tareas
// posibles» aunque hubiera una sola (22-12, ensayo con la IA real).
import test from 'node:test'
import assert from 'node:assert/strict'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { ask, tasks } from './helpers/novaPerfect.js'

const regalo = { id: 't-regalo', label: 'Comprar el regalo de la Cata', done: false }
const otroRegalo = { id: 't-mama', label: 'Comprar el regalo de mi mamá', done: false, date: '2026-12-26' }
const plan = (type, targetTaskId, sourceText, extra = {}) => wirePlan([wireAction({ type, targetTaskId, sourceText, ...extra })])
const done = (id, text) => plan('complete_task', id, text, { done: true })
const chat = reply => [{ role: 'user', content: 'tengo que comprar el regalo de la Cata' }, { role: 'assistant', content: reply }]

test('con una sola tarea pendiente, es esa', async () => {
  for (const list of [[regalo], [regalo, { id: 't-vieja', label: 'Pagar la luz', done: true }]]) {
    const out = await ask('ya lo compré', done('t-regalo', 'ya lo compré'), { tasks: list, history: chat('Quedó anotado.') })
    assert.deepEqual(out.actions.map(({ type, id, done }) => [type, id, done]), [['complete_task', 't-regalo', true]])
    assert.equal(out.calls, 1)
  }
})
test('con varias, la que nombró la última respuesta, a la primera', async () => {
  const out = await ask('ya lo compré', done('t-regalo', 'ya lo compré'), { tasks, history: chat('Tarea «Comprar regalo de la Cata» agregada.') })
  assert.equal(out.actions[0]?.id, 't-regalo')
  assert.equal(out.calls, 1)
})
test('con varias y sin nombrarla, la IA lo mira otra vez y la persona ve el cambio antes', async () => {
  const out = await ask('ya lo compré', done('t-regalo', 'ya lo compré'), { tasks, history: chat('Quedó anotado.') })
  assert.equal(out.proposed_actions[0]?.id, 't-regalo')
  assert.equal(out.calls, 2)
})
test('si dos calzan con lo que dijo, pregunta cuál y las nombra', async () => {
  const out = await ask('ya compré el regalo', done('t-regalo', 'ya compré el regalo'), { tasks: [regalo, otroRegalo] })
  assert.equal(out.actions.length + out.proposed_actions.length, 0)
  assert.match(out.reply, /^Tienes más de una tarea: «Comprar el regalo de mi mamá» el sábado 26 y «Comprar el regalo de la Cata»\. ¿A cuál te refieres\?$/)
  const named = await ask('ya compré el regalo de mi mamá', done('t-mama', 'ya compré el regalo de mi mamá'), { tasks: [regalo, otroRegalo] })
  assert.equal(named.actions[0]?.id, 't-mama')
})
test('nunca borra una que no nombró', async () => {
  const out = await ask('ya lo compré', plan('delete_task', 't-banco', 'ya lo compré'), { tasks, history: [] })
  assert.equal(out.actions.length + out.proposed_actions.length, 0)
})
test('los símbolos que a veces se le escapan al modelo no llegan a la persona', async () => {
  const text = 'Descansa 20 minutos y estudia mañana a las 10:00, sin agotarte.】【。'
  const out = await ask('estoy cansado, ¿qué me recomiendas?', { ...wirePlan([]), mode: 'chat_only', userConfirmationText: text })
  assert.equal(out.reply, 'Descansa 20 minutos y estudia mañana a las 10:00, sin agotarte.')
})
