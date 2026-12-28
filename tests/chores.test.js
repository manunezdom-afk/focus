// «Tengo que ordenar la pieza y lavar el auto»: se anota, no solo se aconseja; y lo que ya estaba no va dos veces.
import test from 'node:test'
import assert from 'node:assert/strict'
import { choresNote, tellsChores } from '../api/_lib/choresAsk.js'
import { ask, days } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const chore = (title, sourceText, dateISO = null) => wireAction({ type: 'create_task', title, dateISO, time: null, sourceText })
const says = (message, ...actions) => ask(message, wirePlan(actions))
const made = out => (out.actions || []).map(action => action.type === 'add_task' ? [action.task.label, action.task.date] : [action.type, action.id, action.updates])

test('reconoce lo que la persona dice que tiene que hacer', () => {
  for (const text of ['tengo que ordenar la pieza y lavar el auto', 'Esta semana tengo que renovar el pasaporte', 'Hoy me toca trabajar tres cosas: la presentación, el módulo y la encuesta',
    'hay que pagar la luz', 'necesito terminar el informe', 'me faltan dos cosas: imprimir los boletos y hacer la maleta', 'debo entregar el ensayo']) assert.ok(tellsChores(text), text)
  assert.match(choresNote('tengo que lavar el auto'), /create_task/)
})
test('una pregunta, una cita, un plan o lo que no tiene que hacer siguen como estaban', () => {
  for (const text of ['tengo que estudiar para la prueba, ¿cómo lo hago?', 'el jueves tengo que ir al dentista', 'mañana a las 5 tengo que buscar a Leo', 'tengo que levantarme temprano mañana',
    'organízame la semana: tengo que estudiar y correr', 'no tengo que ir a la oficina', 'ya no me queda nada', 'me queda poco tiempo', 'necesito que me ayudes', 'necesito un consejo', 'cuando llegue a la casa tengo que sacar la basura',
    'tengo que tomarme la pastilla todas las noches', 'hoy tengo que ir al dentista', 'tengo reunión a las 4']) assert.equal(choresNote(text), '', text)
})
test('«hoy» se dice una vez y vale para toda la lista', async () => {
  const said = 'Hoy me toca trabajar tres cosas: la presentación, el módulo de ventas y la encuesta'
  const list = ['Trabajar en la presentación', 'Trabajar en el módulo de ventas', 'Trabajar en la encuesta']
  assert.deepEqual(made(await says(said, ...list.map(title => chore(title, said)))), list.map(title => [title, days.hoy]))
  // Aquí «hoy» es cuándo lo supo.
  const told = 'hoy me avisaron que tengo que renovar la licencia'
  assert.deepEqual(made(await says(told, chore('Renovar la licencia', told))), [['Renovar la licencia', null]])
  const both = 'hoy tengo que lavar el auto y mañana comprar pan'
  assert.deepEqual(made(await says(both, chore('Lavar el auto', both), chore('Comprar pan', both, days.mañana))), [['Lavar el auto', null], ['Comprar pan', days.mañana]])
})
test('la que ya estaba sin día pasa a ese día, no se anota otra', async () => {
  const said = 'hoy tengo que llamar al banco'
  assert.deepEqual(made(await says(said, chore('Llamar al banco', said, days.hoy))), [['edit_task', 't-banco', { date: days.hoy }]])
  const more = 'mañana tengo que llamar al banco de nuevo'
  assert.deepEqual(made(await says(more, chore('Llamar al banco', more, days.mañana))), [['Llamar al banco', days.mañana]])
})
test('la que ya estaba no va dos veces, aunque tenga día', async () => {
  const said = 'necesito terminar el informe', tasks = [{ id: 't-otro', label: 'Terminar el informe', done: false, date: days.lunes }, { id: 't-informe', label: 'Terminar el informe', done: false, date: days.jueves }]
  const out = await ask(said, wirePlan([chore('Terminar el informe', said)]), { tasks })
  assert.deepEqual(made(out), [])
  assert.match(out.reply, /«Terminar el informe» ya está entre tus tareas/)
  assert.match(out.reply, /jueves/)
  // Con otra cosa al lado, esa sí se anota.
  const both = 'necesito terminar el informe y comprar pilas'
  assert.deepEqual(made(await ask(both, wirePlan([chore('Terminar el informe', both), chore('Comprar pilas', both)]), { tasks })), [['Comprar pilas', null]])
  // Hecha, se puede volver a anotar.
  assert.deepEqual(made(await ask(said, wirePlan([chore('Terminar el informe', said)]), { tasks: [{ ...tasks[0], done: true }] })), [['Terminar el informe', null]])
})
