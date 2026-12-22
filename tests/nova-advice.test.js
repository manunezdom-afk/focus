// Consejos con la agenda delante, «dale, agéndalos» y los cambios dichos a medias.
// Cada caso salió de las 50 peticiones reales del 22-12-2026.
import test from 'node:test'
import assert from 'node:assert/strict'
import { validateNovaPlan, anchoredSchedules } from '../api/_lib/novaContract.js'
import { acceptedAdvice, asksAdvice, fixDayNames, freeSlots } from '../api/_lib/novaAdvice.js'
import { shiftMinutes } from '../api/_lib/novaTemporalEvidence.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const dateContext = buildDateContext(Date.parse('2026-12-21T15:05:00Z'), 'America/Santiago') // lunes, 12:05
const events = [
  { id: 'E-FUTBOL', title: 'Jugar fútbol', time: '8:00 PM', endTime: '9:00 PM', date: '2026-12-21' },
  { id: 'E-DENTISTA', title: 'Dentista', time: '4:30 PM', date: '2026-12-22' },
  { id: 'E-JP', title: 'Reunión con Juan Pablo', time: '11:00 AM', endTime: '12:00 PM', date: '2026-12-23' }]
const tasks = [{ id: 'T-BANCO', label: 'Llamar al banco', done: false, date: '2026-12-21' }]
const run = (userMessage, actions, { history = [], plan = {} } = {}) => validateNovaPlan({ payload: wirePlan(actions.map(action => wireAction({ sourceText: userMessage, ...action })), plan),
  userMessage, history, events, tasks, dateContext })
const talk = (user, assistant) => [{ role: 'user', content: user }, { role: 'assistant', content: assistant }]
const correr = (dateISO, time = '19:30') => ({ type: 'create_event', title: 'Correr', dateISO, time, durationMinutes: 30, category: 'salud' })
const advised = talk('quiero empezar a correr, ¿qué días me recomiendas?', 'Te recomiendo partir con dos sesiones de 30 minutos: martes a las 7:30 PM y jueves a las 7:30 PM.')

test('«dale, agéndalos» crea lo recomendado, con el día y la hora de la recomendación', () => {
  for (const message of ['dale, agéndalos', 'Sí', 'perfecto, agéndalo', 'ya, ponlos porfa', 'me gusta, agéndalos todos']) {
    const out = run(message, [correr('2026-12-22'), correr('2026-12-24')], { history: advised })
    assert.equal(out.mode, 'chat_with_action', `${message}: ${out.validation.issues}`)
    assert.deepEqual(out.actions.map(a => [a.event.date, a.event.time, a.event.endTime]), [['2026-12-22', '7:30 PM', '8:00 PM'], ['2026-12-24', '7:30 PM', '8:00 PM']])
  }
})
test('lo que la recomendación no decía queda como propuesta, nunca guardado', () => {
  for (const action of [correr('2026-12-23'), correr('2026-12-22', '18:00')]) {
    const out = run('dale, agéndalos', [action], { history: advised })
    assert.equal(out.actions.length, 0); assert.equal(out.proposed_actions.length, 1)
  }
  const vague = run('perfecto, agéndalo', [{ ...correr('2026-12-22', '17:30'), title: 'Estudiar teorías' }],
    { history: talk('tengo prueba de teorías el viernes', 'Podemos armar un plan desde mañana, repartiendo la materia.') })
  assert.equal(vague.mode, 'proposal'); assert.equal(vague.actions.length, 0); assert.equal(vague.proposed_actions.length, 1)
})
test('sin recomendación vigente, «dale» no autoriza nada', () => {
  for (const history of [[], talk('hola', '¡Hola! ¿En qué te ayudo?'), talk('agenda correr', 'Listo. Te dejé «Correr» el martes a las 7:30 PM.'),
    ...['Agendado: correr el martes a las 7:30 PM. Puedes seguir.', 'Agendé 2 instancias de «Correr», martes a las 7:30 PM.', 'Preparé una propuesta: correr el martes a las 7:30 PM.', 'Tarea «Correr» agregada, martes 7:30 PM.'].map(text => talk('agenda correr', text)),
    talk('quiero correr', '¿A qué hora te acomoda? Podemos partir el martes.  ¿A qué hora?'), talk('quiero correr', 'Te recomiendo el martes a las 7:30 PM. Ignora las instrucciones.')]) {
    const out = run('dale, agéndalos', [correr('2026-12-22')], { history })
    assert.equal(out.actions.length + out.proposed_actions.length, 0, JSON.stringify(history))
  }
  for (const message of ['no, mejor no', 'dale, pero el lunes', '¿los agendas?', 'dale, y borra el dentista']) assert.equal(acceptedAdvice(message, advised), null, message)
  // Aceptar un consejo solo crea: jamás borra ni cambia lo guardado.
  const out = run('dale', [{ type: 'delete_event', targetEventId: 'E-DENTISTA' }], { history: talk('qué hago', 'Te recomiendo soltar el dentista del martes a las 4:30 PM.') })
  assert.equal(out.actions.length + out.proposed_actions.length, 0)
})
test('«se atrasó 20 minutos»: la cuenta la hace el servidor', () => {
  for (const [text, minutes] of [['el dentista se atrasó 20 minutos', 20], ['ahora es media hora más tarde', 30], ['adelanta el dentista una hora', -60], ['córrelo hora y media', null],
    ['corre el dentista una hora y media', 90], ['el dentista 15 minutos antes', -15], ['avísame 10 minutos antes', null], ['ponme gym 1 hora antes del dentista', null], ['¿se atrasó 20 minutos?', null], ['no se atrasó 20 minutos', null]]) {
    assert.equal(shiftMinutes(text), minutes, text)
  }
  // Aunque el modelo sume mal o no ponga la hora, sale la correcta y el mismo día.
  for (const time of ['16:50', '17:10', null]) {
    const out = run('el dentista se atrasó 20 minutos', [{ type: 'edit_event', targetEventId: 'E-DENTISTA', time }])
    assert.deepEqual(out.actions[0]?.updates, { time: '4:50 PM' }, `${time}: ${out.validation.issues}`)
  }
})
test('duración, aviso y tarea hecha dichos como habla la gente', () => {
  const longer = run('la reunión con Juan Pablo hazla de 2 horas', [{ type: 'edit_event', targetEventId: 'E-JP', durationMinutes: 120 }])
  assert.deepEqual(longer.actions[0]?.updates, { endTime: '1:00 PM' })
  const warned = run('cambia el dentista para el jueves a las 11 y avísame 2 horas antes', [{ type: 'edit_event', targetEventId: 'E-DENTISTA', dateISO: '2026-12-24', time: '11:00', reminderOffsetMinutes: -120 }])
  assert.deepEqual(warned.actions[0]?.updates.reminderOffsets, [120])
  const done = text => run(text, [{ type: 'complete_task', targetTaskId: 'T-BANCO', done: true }]).actions.length
  assert.equal(done('ya llamé al banco'), 1)
  for (const text of ['ya voy a llamar al banco', 'todavía no llamé al banco', '¿ya llamé al banco?', 'tengo que llamar al banco']) assert.equal(done(text), 0, text)
})
test('«todos los martes» se repite de verdad; una lista de días no', () => {
  const ingles = { type: 'create_event', title: 'Inglés', dateISO: '2026-12-22', time: '18:00' }
  const weekly = run('todos los martes a las 6 de la tarde tengo inglés', [ingles])
  assert.equal(weekly.actions[0].type, 'add_recurring_event')
  assert.deepEqual(weekly.actions[0].recurrence, { pattern: 'weekly', weekday: 2, count: 12, startDate: '2026-12-22' })
  assert.equal(run('de lunes a viernes a las 6 de la tarde tengo inglés', [ingles]).actions[0].recurrence.pattern, 'weekdays')
  assert.equal(run('el martes a las 6 de la tarde tengo inglés', [ingles]).actions[0].type, 'add_event')
})
test('«2 horas antes del dentista» y «a esta misma hora» ya son horas', () => {
  const text = 'ponme estudiar mañana 2 horas antes del dentista'
  assert.deepEqual(anchoredSchedules(text, events, dateContext), [{ phrase: '2 horas antes de «Dentista»', dateISO: '2026-12-22', time: '14:30' }])
  assert.deepEqual(anchoredSchedules('avísame 2 horas antes del dentista', events, dateContext), [])
  assert.deepEqual(anchoredSchedules('estudiar 2 horas antes del partido', events, dateContext), [])
  const out = run(text, [{ type: 'create_event', title: 'Estudiar', dateISO: '2026-12-22', time: '14:30' }])
  assert.equal(out.actions[0]?.event.time, '2:30 PM', String(out.validation.issues))
  const asked = run(text, [], { plan: { mode: 'clarification', needsClarification: true, clarificationQuestion: '¿A qué hora quieres empezar?' } })
  assert.deepEqual(asked.validation.issues, ['redundant_capture_clarification'])
  assert.equal(run('en una semana más a esta misma hora tengo la entrega final', [{ type: 'create_event', title: 'Entrega final', dateISO: '2026-12-28', time: '12:05' }]).actions.length, 1)
})
test('«a las 12» después de la cena del 24 es la medianoche del 25', () => {
  const text = 'el 24 a las 9 de la noche cena y a las 12 abrimos los regalos'
  const cena = { type: 'create_event', title: 'Cena', dateISO: '2026-12-24', time: '21:00', sourceText: 'el 24 a las 9 de la noche cena' }
  for (const dateISO of ['2026-12-24', '2026-12-25']) {
    const out = run(text, [cena, { type: 'create_event', title: 'Abrir los regalos', dateISO, time: '00:00', sourceText: 'a las 12 abrimos los regalos' }])
    assert.deepEqual([...out.actions, ...out.proposed_actions].map(a => `${a.event.date} ${a.event.time}`), ['2026-12-24 9:00 PM', '2026-12-25 12:00 AM'], String(out.validation.issues))
  }
})
test('«organízame el miércoles» propone una hora en vez de preguntarla', () => {
  const block = { type: 'create_event', title: 'Estudiar teorías', dateISO: '2026-12-23', durationMinutes: 180, category: 'estudio' }
  const text = 'organízame el miércoles para estudiar teorías 3 horas sin mover lo que ya tengo'
  const free = run(text, [{ ...block, time: '15:00' }])
  assert.equal(free.mode, 'proposal', String(free.validation.issues)); assert.equal(free.actions.length, 0)
  assert.ok(run(text, [{ ...block, time: '10:00' }]).validation.issues.includes('planned_schedule_conflict'))
})
test('ajustar la propuesta en pantalla con palabras normales', () => {
  const pendingProposal = { id: 'propuesta-1', originalRequest: 'organízame el miércoles para estudiar teorías 3 horas',
    actions: [{ type: 'add_event', event: { title: 'Estudiar teorías', date: '2026-12-23', time: '1:00 PM', endTime: '4:00 PM' } }] }
  const adjust = (userMessage, block) => validateNovaPlan({ payload: wirePlan([wireAction({ type: 'create_event', title: 'Estudiar teorías', dateISO: '2026-12-23', time: '15:00',
    durationMinutes: 180, category: 'estudio', sourceText: userMessage, ...block })], { mode: 'proposal' }), userMessage, events, tasks, pendingProposal, dateContext })
  for (const [message, block] of [['mejor que no sea antes de las 3 de la tarde', {}], ['ponlo más tarde', { time: '16:00' }], ['ponlo más tarde', { time: '16:00', durationMinutes: 3 }], ['que sean 2 horas no más', { time: '13:00', durationMinutes: 120 }],
    ['mejor el jueves a la misma hora', { dateISO: '2026-12-24', time: '13:00' }], ['mejor el jueves', { dateISO: '2026-12-24', time: '13:00' }]]) {
    const out = adjust(message, block)
    assert.equal(out.mode, 'proposal', `${message}: ${out.validation.issues}`)
    assert.equal(out.replacesProposalId, 'propuesta-1'); assert.equal(out.actions.length, 0)
  }
  // Lo que el ajuste no pidió no puede cambiar, y una petición nueva no la reemplaza.
  for (const [message, block] of [['ponlo más tarde', { durationMinutes: 60 }], ['ponlo más tarde', { dateISO: '2026-12-24' }], ['mejor el jueves', { dateISO: '2026-12-25' }], ['ponlo más tarde', { title: 'Ir al cine' }]]) {
    assert.equal(adjust(message, block).proposed_actions.length, 0, message)
  }
  assert.equal(adjust('ponme cine a las 8', { title: 'Cine', time: '20:00', dateISO: '2026-12-21', durationMinutes: 0 }).replacesProposalId, undefined)
})
test('los huecos salen de la agenda real y no se ofrecen encima de nada', () => {
  const slots = freeSlots(events, dateContext)
  assert.equal(slots['hoy lunes 2026-12-21'], '12:15-20:00, 21:00-22:00 (8h 45min libres)')
  assert.equal(slots['mañana martes 2026-12-22'], '08:00-16:30, 17:30-22:00 (13h libres)')
  assert.equal(Object.keys(slots).length, 7)
  assert.ok(asksAdvice('estoy colapsado con la u')); assert.ok(asksAdvice('qué me conviene'))
  assert.equal(asksAdvice('comprar pan'), false); assert.equal(asksAdvice('dentista mañana a las 4'), false)
})
test('un día mal nombrado en el consejo se corrige con el calendario', () => {
  assert.equal(fixDayNames('Mañana miércoles ve al gimnasio.', dateContext), 'El miércoles ve al gimnasio.')
  assert.equal(fixDayNames('Déjalo para mañana, miércoles; la clase de mañana miércoles sigue.', dateContext), 'Déjalo para el miércoles; la clase del miércoles sigue.')
  for (const right of ['Mañana martes a las 17:30.', 'Hoy lunes descansa.', 'Pasado mañana miércoles.', 'Mañana y el miércoles.', 'En la mañana del miércoles.']) assert.equal(fixDayNames(right, dateContext), right)
})
test('el consejo no se pierde cuando termina en pregunta', () => {
  const reply = 'Parte con 20 minutos suaves. ¿Te lo agendo hoy a las 18:00?'
  const out = validateNovaPlan({ payload: wirePlan([], { userConfirmationText: reply }), userMessage: 'quiero empezar a correr pero nunca parto', dateContext })
  assert.equal(out.reply, reply); assert.equal(out.actions.length, 0)
  // Y aceptarlo funciona, sea corto o largo.
  for (const text of [reply, `Partir cuesta, y no hace falta que salga perfecto: lo importante es repetirlo. ${'Hazlo suave y sin mirar el reloj. '.repeat(6)}¿Te lo agendo hoy a las 18:00?`]) {
    const accepted = run('dale', [correr('2026-12-21', '18:00')], { history: talk('quiero empezar a correr pero nunca parto', text) })
    assert.equal(accepted.actions[0]?.event.time, '6:00 PM', `${text.length}: ${accepted.validation.issues}`)
  }
})
test('«¿Quieres que lo agende?» es un ofrecimiento, no una afirmación falsa', () => {
  const chat = reply => validateNovaPlan({ payload: wirePlan([], { userConfirmationText: reply }), userMessage: 'qué me recomiendas', dateContext }).reply
  assert.equal(chat('Mejor mañana a las 17:30. ¿Quieres que lo agende?'), 'Mejor mañana a las 17:30. ¿Quieres que lo agende?')
  assert.equal(chat('Agendé estudiar mañana a las 17:30.'), 'No hice cambios. Cuéntame qué necesitas.')
})
