// Pregunta si algo es un día y está anotado para otro; corrige un plan que Focus propuso y que nadie guardó; pide un aviso de
// algo que ya está anotado; y mueve algo después de haber hablado de otras cosas. Los planes son los que devolvió la IA; los
// nombres y las agendas son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { offersAgain, otherDayNote, planFixNote } from '../api/_lib/otherDay.js'
import { alertsNote, taskAlert } from '../api/_lib/alertsAsk.js'
import { competingEvents } from '../api/_lib/novaPlanGuards.js'

const HOY = '2026-12-28', MAN = '2026-12-29', MIE = '2026-12-30', JUE = '2026-12-31', VIE = '2027-01-01', SAB = '2027-01-02'
const clientNow = Date.parse('2026-12-28T17:05:00-03:00') // lunes
const context = { todayISO: HOY, tomorrow: MAN, currentTime24: '17:05' }
const e = (id, title, date, time, rest = {}) => ({ id, title, date, time, ...rest })
const said = lines => lines.map(([role, content], index) => ({ role, content, at: clientNow - (lines.length - index) * 40000 }))
const talk = (message, plan, { events = [], tasks = [], history = [], ...extra } = {}) => ask(message, plan, { clientNow, events, tasks, history: said(history), repeats: true, late: true, ...extra })
const event = (title, dateISO, time, sourceText, rest = {}) => wireAction({ type: 'create_event', title, dateISO, time, sourceText, ...rest })
const edit = (targetEventId, sourceText, rest = {}) => wireAction({ type: 'edit_event', title: '', targetEventId, sourceText, category: 'otro', ...rest })
const all = out => [...out.actions, ...out.proposed_actions]
const told = out => [out.reply, out.follow_up_question].filter(Boolean).join(' ')

test('«la torta la compro el 30, ¿cierto?», y está para el 31: se le dice para cuándo está', () => {
  const tasks = [{ id: 'torta', label: 'Comprar la torta', done: false, date: JUE }], events = [e('cena', 'Cena con Marta', MIE, '8:00 PM'), e('ingles', 'Clase de inglés', JUE, '7:00 PM')]
  const note = text => otherDayNote(text, events, tasks, context)
  assert.match(note('la torta la compro el 30 entonces cierto?'), /«Comprar la torta» está anotada para el jueves 31, y no para el miércoles 30\. No contestes que sí/)
  assert.match(note('¿la cena con Marta es mañana?'), /«Cena con Marta» está anotado para el miércoles 30, y no para mañana/)
  // Si calza, si pide cambiarla, si no la nombra o si pregunta por mover algo, no hay nada que advertir.
  for (const text of ['la torta la compro el 31 entonces cierto?', '¿la cena con Marta es el miércoles?', 'pasa la torta al 30, ¿ya?', '¿puedo comprar la torta el 30?', '¿tengo algo mañana?', '¿el miércoles llueve?', 'la torta la compro el 30', '¿a qué hora es la cena?'])
    assert.equal(note(text), '', text)
})

test('corregir un plan que nadie guardó pide el plan completo, y no se guarda solo el cambio', async () => {
  const plan = 'Te propongo leer lunes, miércoles y viernes a las 20:30, y caminar martes, jueves y sábado a las 08:30. ¿Te lo agendo?', history = [['user', 'quiero leer y caminar tres veces por semana, ¿me propones horarios?'], ['assistant', plan]]
  const note = (text, last = plan) => planFixNote(text, said([['user', 'x'], ['assistant', last]]))
  for (const text of ['el viernes en la noche prefiero caminar', 'mejor el martes a las 9', 'los sábados no puedo antes de las 10']) assert.match(note(text), /todavía NO está guardado[\s\S]*COMPLETO/, text)
  // Aceptarlo, dejarlo o hablar de otra cosa no es corregirlo; tampoco lo que ya quedó guardado.
  for (const text of ['sí, dale', 'no', 'mejor no', '¿qué tengo el viernes?', 'gracias']) assert.equal(note(text), '', text)
  assert.equal(note('el viernes prefiero caminar', 'Listo. Te dejé 6 eventos. ¿Te lo dejo también para el lunes, martes y miércoles?'), '')
  assert.equal(note('el viernes prefiero caminar', 'El viernes tienes libre. ¿Te lo agendo?'), '')

  const whole = 'Entonces queda así: leer lunes, miércoles y sábado a las 08:30; caminar martes y jueves a las 08:30, y viernes a las 20:30. ¿Te lo agendo?'
  assert.ok(offersAgain(whole)); assert.ok(offersAgain(`${whole} Ojo: el viernes es feriado.`)); assert.ok(!offersAgain('Listo, caminar quedó el viernes a las 20:30.'))
  const fix = 'el viernes en la noche prefiero caminar, y leer podría ser el sábado en la mañana'
  const out = await talk(fix, wirePlan([event('Caminar', VIE, '20:30', 'el viernes en la noche prefiero caminar'), event('Leer', SAB, '08:30', 'leer podría ser el sábado en la mañana')], { userConfirmationText: whole }), { history })
  assert.equal(all(out).length, 0); assert.equal(out.mode, 'chat_only'); assert.equal(out.reply, whole)
})

test('hablar antes de otras cosas no hace dudar de cuál mover', async () => {
  const events = [e('reunion', 'Reunión de curso', MIE, '3:00 PM', { endTime: '4:00 PM' }), e('ninos', 'Buscar a los niños', MIE, '4:00 PM'), e('lunes', 'Buscar a los niños', '2027-01-04', '5:00 PM')]
  const history = [['user', 'el miércoles tengo reunión a las 3 y busco a los niños a las 4, alcanzo?'], ['assistant', 'Quedan pegados: solo alcanzas si el traslado es inmediato.']]
  for (const text of ['mueve la reunión del miércoles a las 6', 'mueve la reunión a las 6 de la tarde', 'deja la reunión después de buscar a los niños, a las 6']) {
    const out = await talk(text, wirePlan([edit('reunion', text, { time: '18:00' })]), { events, history })
    assert.deepEqual(out.actions.map(action => [action.id, action.updates.time]), [['reunion', '6:00 PM']], text)
  }
  // Con dos de verdad, la pregunta de antes dice de qué día habla; y si ahora no nombra ninguna, siguen contando las que nombró.
  const two = [e('mie', 'Reunión de curso', MIE, '3:00 PM'), e('vie', 'Reunión de curso', VIE, '3:00 PM')], rivals = (id, text, before) => competingEvents(id, two, text, { ...context, before }).length
  assert.equal(rivals('mie', 'mueve la reunión a las 6'), 2)
  assert.equal(rivals('mie', 'mueve la reunión a las 6', '¿qué tengo el miércoles?'), 0); assert.equal(rivals('vie', 'mueve la reunión a las 6', '¿qué tengo el miércoles?'), 2)
  assert.equal(rivals('vie', 'mueve la reunión del viernes a las 6', '¿a qué hora es la reunión del miércoles?'), 0)
  assert.equal(rivals('mie', 'muévela a las 6', '¿a qué hora es la reunión?'), 2)
})

test('«mueve la reunión a las 6», y hay una sola: es esa, a la primera', async () => {
  const curso = e('reunion', 'Reunión de curso', MIE, '3:00 PM'), dentist = e('dentista', 'Dentista', MIE, '10:00 AM')
  const move = async (text, events, id = 'reunion') => { const out = await talk(text, wirePlan([edit(id, text, { time: '18:00' })]), { events }); return out.actions.map(action => action.id).join() }
  for (const text of ['mueve la reunión a las 6', 'cambia mi reunión a las 6 de la tarde', 'corre la reunión para las 6 pm', 'la reunión pásala a las 6', 'mueve la reunión del miércoles a las 6', 'mueve la reunión de las 3 a las 6'])
    assert.equal(await move(text, [curso, dentist]), 'reunion', text)
  // Le pone otro apellido, otro día, o hay dos: no se adivina.
  for (const text of ['mueve la reunión con Ana a las 6', 'mueve la reunión del viernes a las 6', 'mueve la reunión de presupuesto a las 6']) assert.equal(await move(text, [curso, dentist]), '', text)
  assert.equal(await move('mueve la reunión a las 6', [curso, e('otra', 'Reunión con Ana', JUE, '5:00 PM')]), '')
  // La de esta mañana ya pasó: queda una.
  assert.equal(await move('mueve la reunión a las 6', [curso, e('hoy', 'Reunión con Ana', HOY, '9:00 AM')]), 'reunion')
  // Borrarla se propone; antes preguntaba cuál.
  const out = await talk('cancela la reunión', wirePlan([wireAction({ type: 'delete_event', title: '', targetEventId: 'reunion', sourceText: 'cancela la reunión' })]), { events: [curso, dentist] })
  assert.deepEqual(out.proposed_actions.map(action => [action.type, action.id]), [['delete_event', 'reunion']]); assert.equal(out.actions.length, 0)
})

test('«déjala a las 10 y avísame tempranito» avisa a las 8 y lo dice, aunque la IA quiera preguntar la hora', async () => {
  const events = [e('auto', 'Revisar el auto', MAN, '9:00 AM')], text = 'era a las diez, no a las nueve; déjala a esa hora y avísame tempranito mañana'
  const history = [['user', 'a las nueve está bien'], ['assistant', 'Actualicé «Revisar el auto»: mañana a las 09:00 (antes, mañana a las 10:00)']]
  const change = edit('auto', 'era a las diez, no a las nueve; déjala a esa hora', { time: '10:00' }), when = { needsClarification: true, clarificationQuestion: '¿A qué hora quieres que te avise mañana?' }
  for (const plan of [wirePlan([change]), wirePlan([change], { mode: 'clarification', ...when }), wirePlan([change, event('Revisar el auto', MAN, null, 'avísame tempranito mañana', { type: 'create_reminder' })], when),
    // El aviso vino como otro recordatorio con su hora y el mismo nombre: es el de la que se movió.
    wirePlan([change, event('Revisar el auto', MAN, '08:00', 'avísame tempranito mañana', { type: 'create_reminder' })])]) {
    const out = await talk(text, plan, { events, history })
    assert.deepEqual(out.actions.map(action => [action.id, action.updates.time, action.updates.reminderOffsets]), [['auto', '10:00 AM', [120]]])
    assert.match(told(out), /Te aviso mañana a las 08:00\./); assert.doesNotMatch(told(out), /¿A qué hora/)
  }
})

test('pedir un aviso de algo que ya avisa solo no pregunta la hora ni lo anota otra vez', async () => {
  assert.equal(taskAlert({ date: MAN, time: '18:00' }, context), '17:30'); assert.equal(taskAlert({ date: HOY, time: '17:20' }, context), '17:10'); assert.equal(taskAlert({ date: HOY, time: '16:00' }, context), null); assert.equal(taskAlert({ date: MAN }, context), null)
  const tasks = [{ id: 'informe', label: 'Mandar el informe', done: false, date: MAN, time: '18:00' }], alerts = { on: true, denied: false, standard: [10, 0] }
  const text = 'mañana después de la reunión mando el informe. me pones un aviso pa no olvidarlo?'
  assert.match(alertsNote(text, { history: [], events: [], tasks, alerts }, context), /17:30/)
  assert.equal(alertsNote('ponme un aviso para comprar pan', { history: [], events: [], tasks, alerts }, context), '')
  const out = await talk(text, wirePlan([event('Mandar el informe', MAN, '17:55', 'me pones un aviso pa no olvidarlo?', { type: 'create_reminder' })]), { tasks, alerts, alarms: true })
  assert.equal(all(out).length, 0); assert.match(told(out), /«Mandar el informe» ya está entre tus tareas mañana a las 18:00\. Te aviso a las 17:30\./)
  // Con sus avisos apagados no se le promete ninguno.
  const off = await talk(text, wirePlan([event('Mandar el informe', MAN, '17:55', 'me pones un aviso pa no olvidarlo?', { type: 'create_reminder' })]), { tasks, alerts: { ...alerts, on: false }, alarms: true })
  assert.doesNotMatch(told(off), /Te aviso/)
})

test('«donde siempre» no se guarda como un recuerdo', async () => {
  const text = 'el jueves tengo ensayo a las 8 de la noche, donde siempre'
  const out = await talk(text, wirePlan([event('Ensayo', JUE, '20:00', text), wireAction({ type: 'save_memory', title: '', memoryKey: 'lugar_ensayo', memoryValue: 'Tu ensayo es en el lugar de siempre', memoryCategory: 'preference', sourceText: text })]))
  assert.deepEqual(out.actions.map(action => action.type), ['add_event'])
})
