// «Mandarle el presupuesto a Diego el jueves», y la IA real escribió el viernes: vale el día que dijo la persona.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask, days } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const saved = async (message, type, title, dateISO, extra = {}) => {
  const out = await ask(message, wirePlan([wireAction({ type, title, dateISO, sourceText: message, ...extra })]))
  return [...out.actions, ...out.proposed_actions].map(action => action.event?.date || action.task?.date || action.updates?.date).join()
}
test('si nombró un solo día de la semana, la fecha cae en ese día', async () => {
  assert.equal(await saved('mandarle el presupuesto a Diego el jueves', 'create_task', 'Mandarle el presupuesto a Diego', days.viernes), days.jueves)
  assert.equal(await saved('reunión con Ana el miércoles a las 3 de la tarde', 'create_event', 'Reunión con Ana', days.jueves, { time: '15:00' }), days.mañana)
  // La semana es la que eligió la IA; un martes, «el martes» es el que viene.
  assert.equal(await saved('entregar el informe el lunes de la próxima semana', 'create_task', 'Entregar el informe', '2027-01-05'), '2027-01-04')
  assert.equal(await saved('el martes pagar la luz', 'create_task', 'Pagar la luz', days.mañana), days.martes)
  assert.equal(await saved('pasa el gimnasio al viernes', 'edit_event', '', days.sábado, { targetEventId: 'e-gym' }), days.viernes)
})
test('no toca una fecha que sale de otra cosa que dijo', async () => {
  for (const [message, type, title, dateISO, extra] of [
    ['recuérdame estudiar el día antes de la prueba del viernes a las 6 de la tarde', 'create_reminder', 'Estudiar', days.jueves, { time: '18:00' }],
    ['comprar el regalo antes del sábado', 'create_task', 'Comprar el regalo', days.viernes],
    ['anota que tengo que preparar la reunión del jueves', 'create_task', 'Preparar la reunión del jueves', days.mañana],
    ['mañana comprar pan para el desayuno del domingo', 'create_task', 'Comprar pan', days.mañana],
    ['el viernes a las 2 de la mañana sale el vuelo a Lima', 'create_event', 'Vuelo a Lima', days.sábado, { time: '02:00' }],
    ['reunión con Ana el jueves 7 de enero a las 3 de la tarde', 'create_event', 'Reunión con Ana', '2027-01-07', { time: '15:00' }]]) assert.equal(await saved(message, type, title, dateISO, extra), dateISO, message)
})
