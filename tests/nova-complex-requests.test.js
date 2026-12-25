// Pedidos largos y complejos, de gente inventada: un plan con varias condiciones, un dictado
// con una pregunta al medio, un consejo que además guarda cosas. La IA los entendía y el
// servidor perdía una parte por el camino. Aquí se cuida que llegue entero.
import test from 'node:test'
import assert from 'node:assert/strict'
import { executeNovaRequest } from '../api/_lib/novaRuntime.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { clientEventTitle } from '../api/_lib/novaClientSafe.js'
import { startSaid } from '../api/_lib/repeats.js'
import { daysAhead } from '../api/_lib/novaAdvice.js'
import { wirePlan, wireAction } from './helpers/novaFixtures.js'

const NOW = Date.parse('2026-12-25T14:18:00Z') // viernes, 11:18 en Santiago
const usage = { input_tokens: 3000, output_tokens: 700, input_tokens_details: { cached_tokens: 0, cache_write_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } }
const admin = { rpc: async name => ({ data: { focus_ai_admit: { status: 'admitted', lease_id: 'l', budget_level: 'normal' }, focus_ai_begin_attempt: { status: 'started', budget_level: 'normal' },
  focus_ai_settle_attempt: { status: 'settled' }, focus_ai_consume: { status: 'ok' }, focus_ai_finish: { status: 'completed' } }[name] }) }
const app = { alarms: true, topics: true, birthdays: true, errands: true, modes: true, sessions: true, repeats: true, places: true, late: true }
const gym = { id: 'gym', title: 'Gimnasio', date: '2026-12-25', time: '12:00 PM', endTime: '1:00 PM' }
/** `sent`: cuántas veces tuvo que pensarlo la IA. */
async function ask(message, plan, extra = {}) {
  const saved = process.env.OPENAI_API_KEY; process.env.OPENAI_API_KEY = 'offline-test'
  let sent = 0
  try {
    const { body, error } = sanitizeNovaRequest({ message, clientNow: NOW, clientTimezone: 'America/Santiago', ...app, ...extra })
    assert.equal(error, undefined)
    const out = await executeNovaRequest({ admin, userId: 'synthetic-user', requestId: 'req-1', body, plan: 'free', track: async () => ({ ok: true }),
      callProviders: { openai: async () => { sent++; return { status: 'completed', output_text: JSON.stringify(plan), usage } } } })
    assert.equal(out.httpStatus, 200)
    return { ...out.body, sent, all: [...out.body.actions, ...out.body.proposed_actions] }
  } finally { if (saved === undefined) delete process.env.OPENAI_API_KEY; else process.env.OPENAI_API_KEY = saved }
}
const event = (title, dateISO, time, sourceText, fields = {}) => wireAction({ type: 'create_event', title, dateISO, time, sourceText, ...fields })
const blocks = out => out.all.map(action => `${action.event?.title || action.task?.label} ${action.event?.date || action.task?.date} ${action.event?.time || ''}`.trim())
const rule = action => [action.recurrence.pattern, (action.recurrence.weekdays || []).join(''), action.event.date].join(' ')

test('nombrar el gimnasio de hoy no borra las horas de estudio de la próxima semana', async () => {
  const said = 'ayúdame a ordenar la próxima semana: el jueves tengo prueba de cálculo y necesito estudiar por lo menos cuatro horas en total, quiero ir al gimnasio dos veces y no puedo hacer nada después de las 9 de la noche'
  const out = await ask(said, wirePlan([event('Gimnasio', '2026-12-28', '17:00', said, { durationMinutes: 60 }), event('Estudiar cálculo', '2026-12-28', '14:00', said, { durationMinutes: 120 }),
    event('Estudiar cálculo', '2026-12-29', '14:00', said, { durationMinutes: 120 }), event('Gimnasio', '2026-12-30', '17:00', said, { durationMinutes: 60 })], { mode: 'proposal', userConfirmationText: 'Quedan cuatro horas de cálculo y dos días de gimnasio.' }), { events: [gym] })
  assert.deepEqual(blocks(out), ['Estudiar cálculo 2026-12-28 2:00 PM', 'Gimnasio 2026-12-28 5:00 PM', 'Estudiar cálculo 2026-12-29 2:00 PM', 'Gimnasio 2026-12-30 5:00 PM'])
  assert.equal(out.sent, 1)
  assert.equal(out.follow_up_question, 'Quedan cuatro horas de cálculo y dos días de gimnasio.')
})

test('«parto el lunes 4 de enero» vale para toda la rutina, aunque lo diga una sola vez', async () => {
  const said = 'quiero salir a correr los martes y jueves a las 7 de la mañana, leer todas las noches a las 10 y los domingos a las 6 de la tarde dejar lista la comida. Parto el lunes 4 de enero. ¿te parece mucho?'
  const out = await ask(said, wirePlan([event('Correr', '2027-01-05', '07:00', 'correr los martes y jueves a las 7 de la mañana'), event('Leer', '2027-01-04', '22:00', 'leer todas las noches a las 10'),
    event('Dejar lista la comida', '2027-01-10', '18:00', 'los domingos a las 6 de la tarde dejar lista la comida')], { userConfirmationText: 'Vas bien: son tres cosas fijas. Si una noche no lees, retoma al día siguiente.' }))
  assert.deepEqual(out.all.map(rule), ['weekly 24 2027-01-05', 'daily  2027-01-04', 'weekly 0 2027-01-10'])
  assert.equal(out.follow_up_question, 'Vas bien: son tres cosas fijas. Si una noche no lees, retoma al día siguiente.')
})

test('desde cuándo, dicho aparte', () => {
  for (const [text, expected] of [['parto el lunes 4 de enero', '2027-01-04'], ['partiría el lunes 4', '2027-01-04'], ['a partir del 4 de enero', '2027-01-04'], ['empiezo mañana', '2026-12-26'], ['desde el lunes', '2026-12-28'],
    ['empezamos la próxima semana', '2026-12-28'], ['parto en febrero', '2027-02-01'], ['comienzo el próximo mes', '2027-01-01'],
    ['trabajo desde las 8', null], ['el partido parte a las 8', null], ['empieza el curso y dura hasta las 11', null], ['desde hoy', null]]) assert.equal(startSaid(text, '2026-12-25'), expected, text)
})

test('«puedo los sábados en la mañana» dice cuándo puede: ese repaso no se repite para siempre', async () => {
  const said = 'tengo prueba de historia el jueves 14 a las 8 y media. puedo estudiar en las tardes de lunes a viernes de 4 a 7 y los sábados en la mañana. partiría el lunes 4, ¿me armas el plan?'
  const out = await ask(said, wirePlan([event('Prueba de historia', '2027-01-14', '08:30', 'prueba de historia el jueves 14 a las 8 y media'), wireAction({ type: 'save_memory', title: '', memoryKey: 'horario_estudio', memoryValue: 'Puedes estudiar en las tardes de lunes a viernes', memoryCategory: 'preference', sourceText: 'puedo estudiar en las tardes de lunes a viernes de 4 a 7' }),
    event('Estudiar historia', '2027-01-04', '16:00', '¿me armas el plan?', { durationMinutes: 120 }), event('Repasar historia', '2027-01-09', '10:00', '¿me armas el plan?', { durationMinutes: 90 }),
    event('Estudiar historia', '2027-01-11', '16:00', 'puedo estudiar en las tardes de lunes a viernes de 4 a 7', { durationMinutes: 60 })], { mode: 'proposal' }))
  assert.deepEqual(out.all.filter(action => action.recurrence), [])
  assert.deepEqual(blocks(out).filter(line => /studiar|epasar/.test(line)), ['Estudiar historia 2027-01-04 4:00 PM', 'Repasar historia 2027-01-09 10:00 AM', 'Estudiar historia 2027-01-11 4:00 PM'])
})

test('«y se repite todos los lunes» es del curso y de nada más', async () => {
  const said = 'mañana a las 12 almuerzo con la Ana en el centro, el lunes a las 8 empieza el curso y dura hasta las 11 y se repite todos los lunes, el miércoles a las 6 de la tarde es la reunión de apoderados'
  const out = await ask(said, wirePlan([event('Almuerzo con Ana', '2026-12-26', '12:00', 'almuerzo mañana con Ana a mediodía'), event('Curso', '2026-12-28', '08:00', 'el lunes a las 8 empieza el curso y dura hasta las 11', { durationMinutes: 180 }),
    event('Reunión de apoderados', '2026-12-30', '18:00', 'el miércoles a las 6 de la tarde es la reunión de apoderados')]))
  assert.deepEqual(out.all.map(action => [action.event.title, action.recurrence ? rule(action) : null]), [['Almuerzo con Ana', null], ['Curso', 'weekly 1 2026-12-28'], ['Reunión de apoderados', null]])
})

test('el plan que pensó no se pierde por preguntar una hora, y pregunta solo lo que falta', async () => {
  const said = 'me tocó organizar el cumpleaños de mi papá para el sábado 16 de enero, somos treinta y hay dos personas celíacas. esa semana yo estoy con pruebas. ¿cómo lo hago para que no se me olvide nada?'
  const advice = 'Esta semana cierra la lista de invitados y las mesas; la primera de enero, el menú sin gluten y la torta. Así la semana de pruebas solo compras.'
  const out = await ask(said, wirePlan([event('Cumpleaños de papá', '2027-01-16', null, 'organizar el cumpleaños de mi papá para el sábado 16 de enero'),
    wireAction({ type: 'save_memory', title: '', memoryKey: 'evento_celiacos', memoryValue: 'En el cumpleaños de tu papá hay dos personas celíacas', memoryCategory: 'preference', sourceText: 'hay dos personas celíacas' })], { userConfirmationText: advice }))
  assert.equal(out.follow_up_question, `${advice} ¿A qué hora es «Cumpleaños de papá», el sábado 16?`)
})

test('si pidió opinión, el consejo llega aunque nombre lo que además anotó', async () => {
  const said = 'estoy colapsada: tengo que terminar el informe para el lunes, ordenar la casa y prometí ir a una comida mañana a las 8. dime qué hago primero y qué dejo para después'
  const advice = 'Primero avanza el informe una hora hoy. Ordenar la casa puede esperar al martes, y a la comida puedes ir un rato.'
  const out = await ask(said, wirePlan([wireAction({ title: 'Terminar el informe', dateISO: '2026-12-28', sourceText: 'terminar el informe para el lunes' }), wireAction({ title: 'Ordenar la casa', sourceText: 'ordenar la casa' }),
    event('Comida', '2026-12-26', '20:00', 'ir a una comida mañana a las 8')], { userConfirmationText: advice }))
  assert.equal(out.all.length, 3); assert.equal(out.follow_up_question, advice)
  // Sin pedir consejo, repetir la lista sobra.
  const plain = await ask('anota terminar el informe para el lunes, ordenar la casa y una comida mañana a las 8 de la noche', wirePlan([wireAction({ title: 'Terminar el informe', dateISO: '2026-12-28', sourceText: 'terminar el informe para el lunes' }),
    wireAction({ title: 'Ordenar la casa', sourceText: 'ordenar la casa' }), event('Comida', '2026-12-26', '20:00', 'una comida mañana a las 8 de la noche')], { userConfirmationText: 'Quedan el informe para el lunes, ordenar la casa y la comida.' }))
  assert.equal(plain.follow_up_question, null)
})

test('una pregunta en el mismo mensaje no borra lo que pidió recordar', async () => {
  const said = 'mañana a las 12 almuerzo con la Ana, recuérdame comprar pan. ah y la Ana es vegetariana para que te acuerdes. ¿me queda libre la tarde?'
  const out = await ask(said, wirePlan([event('Almuerzo con Ana', '2026-12-26', '12:00', 'mañana a las 12 almuerzo con la Ana'), wireAction({ sourceText: 'recuérdame comprar pan' }),
    wireAction({ type: 'save_memory', title: '', memoryKey: 'gente_ana', memoryValue: 'Ana es vegetariana', memoryCategory: 'preference', sourceText: 'la Ana es vegetariana para que te acuerdes' })], { userConfirmationText: 'Sí, mañana tienes la tarde libre desde las 13:00.' }))
  assert.deepEqual(out.all.map(action => action.memory?.value).filter(Boolean), ['Ana es vegetariana'])
  assert.equal(out.follow_up_question, 'Sí, mañana tienes la tarde libre desde las 13:00.')
})

test('un cumpleaños «el viernes» se guarda con su fecha, y sin una relación que nadie dijo', async () => {
  const said = 'el jueves tengo que comprar el regalo del Tomás, que está de cumpleaños el viernes, y el lunes pagar la luz'
  const out = await ask(said, wirePlan([wireAction({ title: 'Comprar el regalo de Tomás', dateISO: '2026-12-31', sourceText: 'el jueves tengo que comprar el regalo del Tomás' }), wireAction({ title: 'Pagar la luz', dateISO: '2026-12-28', sourceText: 'el lunes pagar la luz' }),
    wireAction({ type: 'save_memory', title: '', memoryKey: 'cumple_tomas', memoryValue: 'Tomás, tu amigo, cumple años el viernes', memoryCategory: 'preference', sourceText: 'Tomás, que está de cumpleaños el viernes' })]))
  assert.deepEqual(out.all.map(action => action.memory?.value).filter(Boolean), ['Tomás cumple años el 1 de enero'])
})

test('averiguar algo que todavía se está pensando se hace a la primera', async () => {
  const said = 'estamos viendo la posibilidad de comprar un terreno cerca de La Serena, averíguame precios y qué papeles hay que pedir'
  const out = await ask(said, wirePlan([wireAction({ type: 'save_memory', title: '', memoryKey: 'encargo_terrenos', memoryValue: 'Precios de terrenos cerca de La Serena y qué papeles pedir antes de comprar', memoryCategory: 'preference', sourceText: said })]))
  assert.equal(out.sent, 1); assert.equal(out.mode, 'chat_with_action'); assert.equal(out.actions.length, 1)
})

test('un título con dos puntos queda como lo escribió', () => {
  assert.equal(clientEventTitle('Maestro: revisar la filtración'), 'Maestro: revisar la filtración')
  assert.equal(clientEventTitle('Ordenar comer'), 'Ordenar y comer')
})

test('los huecos libres llegan hasta el día que pide', () => {
  const upTo = text => daysAhead(text, '2026-12-25').at(-1) || null
  assert.equal(upTo('ordéname la próxima semana'), '2027-01-03')
  assert.equal(upTo('la prueba es el lunes 18 a las 11'), '2027-01-18')
  assert.equal(upTo('me cambio el sábado 30 de enero'), '2027-01-30')
  for (const near of ['organiza mi semana', 'el martes a las 5', 'mañana']) assert.equal(upTo(near), null, near)
})
