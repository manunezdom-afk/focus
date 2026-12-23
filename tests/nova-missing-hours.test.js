// Varias cosas en un mensaje y a algunas les falta la hora. Visto el 22-12 con la IA
// real: quedaban como pendientes, todas a la misma hora, o en una hora que ya pasó.
import test from 'node:test'
import assert from 'node:assert/strict'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { ask, days } from './helpers/novaPerfect.js'

const NIGHT = Date.parse('2026-12-22T21:45:00-03:00')
const event = (title, dateISO, time, sourceText) => wireAction({ type: 'create_event', title, dateISO, time, sourceText, category: 'personal' })
const made = list => list.map(({ event, task }) => [event?.title || task?.label, event?.date || task?.date, event?.time || null])

test('el único día que dijo vale para todo: nada queda en una hora que ya pasó', async () => {
  const said = 'mañana tengo universidad a las 8, y a las 6 de la tarde tengo dentista'
  const out = await ask(said, wirePlan([event('Universidad', days.mañana, '08:00', 'mañana tengo universidad a las 8'), event('Dentista', days.hoy, '18:00', 'a las 6 de la tarde tengo dentista')]),
    { clientNow: NIGHT, events: [] })
  assert.deepEqual(made(out.actions), [['Universidad', days.mañana, '8:00 AM'], ['Dentista', days.mañana, '6:00 PM']])
  assert.equal(out.calls, 1)
})

test('si nombra hoy en otra frase y la IA insiste, queda en la próxima vez que den esas horas', async () => {
  const said = 'hoy fue un día raro, a las 6 de la tarde tengo dentista'
  const out = await ask(said, wirePlan([event('Dentista', days.hoy, '18:00', 'a las 6 de la tarde tengo dentista')]), { clientNow: NIGHT, events: [] })
  assert.deepEqual(made([...out.actions, ...out.proposed_actions]), [['Dentista', days.mañana, '6:00 PM']])
})

test('una hora dicha una vez es de una sola: por las otras se pregunta', async () => {
  const said = 'mañana a las 9 tengo clase, una reunión con Ana y ensayo'
  const out = await ask(said, wirePlan(['Clase', 'Reunión con Ana', 'Ensayo'].map(title => event(title, days.mañana, '09:00', said))), { events: [] })
  assert.deepEqual(made(out.actions), [['Clase', days.mañana, '9:00 AM']])
  assert.equal(out.follow_up_question, 'Me faltaron «Reunión con Ana» y «Ensayo». ¿Qué día y a qué hora son?')
  // Dos avisos a la misma hora sí son dos avisos.
  const both = 'mañana a las 9 recuérdame tomar la pastilla y sacar la basura'
  const reminders = await ask(both, wirePlan(['Tomar la pastilla', 'Sacar la basura'].map(title => wireAction({ type: 'create_reminder', title, dateISO: days.mañana, time: '09:00', sourceText: both }))), { events: [] })
  assert.equal(reminders.actions.length, 2)
})

test('guarda lo que tiene hora y pregunta por lo que no, sin pedir confirmar nada', async () => {
  const said = 'mañana tengo universidad, y a las 6 de la tarde tengo dentista'
  const out = await ask(said, wirePlan([event('Dentista', days.mañana, '18:00', 'a las 6 de la tarde tengo dentista')],
    { mode: 'clarification', needsClarification: true, clarificationQuestion: '¿A qué hora es la universidad?' }), { events: [] })
  assert.deepEqual(made(out.actions), [['Dentista', days.mañana, '6:00 PM']])
  assert.deepEqual(out.proposed_actions, [])
  assert.equal(out.follow_up_question, '¿A qué hora es la universidad?')
  assert.equal(out.calls, 1)
})

test('en un dictado largo, lo único que traía hora no se pierde', async () => {
  const said = 'mira tengo hartas cosas esta semana, lo primero es terminar el informe que me falta harto, después comprar los regalos de navidad para mi hermana, también lavar el auto que está muy sucio, el jueves ya tengo almuerzo con mi abuela a la una y media así que ese día en la tarde no puedo mucho, y ordenar mi pieza'
  const todo = ['Terminar el informe', 'Comprar los regalos de navidad', 'Lavar el auto', 'Ordenar mi pieza'].map(title => wireAction({ type: 'create_task', title, sourceText: said }))
  const lunch = event('Almuerzo con mi abuela', days.jueves, '13:30', 'el jueves ya tengo almuerzo con mi abuela a la una y media')
  const out = await ask(said, [wirePlan(todo), wirePlan([...todo, lunch])], { events: [], tasks: [] })
  assert.equal(out.calls, 2)
  assert.deepEqual(made(out.actions).at(-1), ['Almuerzo con mi abuela', days.jueves, '1:30 PM'])
  assert.equal(out.actions.length, 5)
  assert.equal((await ask(said, wirePlan([...todo, lunch]), { events: [], tasks: [] })).calls, 1)
})
