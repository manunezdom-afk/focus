import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { cycleOf, isDayOff, turnsOf } from '../api/_lib/shiftCycle.js'
import { clientSafeAnswer } from '../api/_lib/novaClientSafe.js'

// Lunes 28 de diciembre, 17:05.
const clientNow = Date.parse('2026-12-28T17:05:00-03:00'), HOY = '2026-12-28', context = { todayISO: HOY, tomorrow: '2026-12-29', currentTime24: '17:05' }
const said = 'anótame mis turnos: dos días de mañana de 8 a 20, después dos noches de 20 a 8 y luego cuatro días libres, y se repite el ciclo'
const shift = (title, date, time, end) => ({ type: 'add_event', event: { title, date, time, endTime: end } })
const morning = date => shift('Turno de mañana', date, '8:00 AM', '8:00 PM'), night = date => shift('Turno de noche', date, '8:00 PM', '8:00 AM')
const dates = out => out.actions.map(action => action.event.date.slice(5))

test('cuántos días dura una vuelta, contados por la persona', () => {
  for (const [text, days, off] of [[said, 8, 4], ['trabajo en turno 7x7', 14, 7], ['4 días de turno y 3 libres', 7, 3], ['trabajo cuatro noches y descanso cuatro días', 8, 4], ['turnos de 3 días y descanso los otros 3', 6, 3], ['dos mañanas, dos tardes, dos noches y dos libres', 8, 2]]) {
    const cycle = cycleOf(text); assert.deepEqual([cycle?.days, cycle?.parts.filter(part => part.off).reduce((sum, part) => sum + part.days, 0)], [days, off], text)
  }
  for (const text of ['tengo dos reuniones y tres clases', 'una mesa de 2 x 3 metros', 'el lunes tengo dos turnos y el martes libre', 'quiero dos días libres']) assert.equal(cycleOf(text), null, text)
})

test('un ciclo de turnos queda anotado por varias vueltas, y se dice que no se repite solo', () => {
  const first = [morning(HOY), morning('2026-12-29'), night('2026-12-30'), night('2026-12-31')], out = turnsOf([said], first, context, 30)
  assert.deepEqual(dates(out), ['12-28', '12-29', '12-30', '12-31', '01-05', '01-06', '01-07', '01-08', '01-13', '01-14', '01-15', '01-16', '01-21', '01-22', '01-23', '01-24'])
  assert.equal(out.note, 'Son 4 vueltas, hasta el domingo 24 de enero: todavía no sé repetir un ciclo de turnos sin fin.')
  // La IA contó cinco días libres, o se saltó un turno: cuenta lo que dijo la persona.
  assert.deepEqual(dates(turnsOf([said], [...first, morning('2027-01-06'), morning('2027-01-07')], context, 30)), dates(out)); assert.deepEqual(dates(turnsOf([said], first.filter((_, index) => index !== 1), context, 30)), dates(out))
  // Si no calza con lo que contó, no se multiplica el error.
  const odd = turnsOf([said], [morning(HOY), night('2027-01-01')], context, 30); assert.deepEqual([dates(odd), odd.note], [['12-28', '01-01'], 'Por ahora son solo esas fechas: todavía no sé repetir un ciclo de turnos.'])
  // Caben treinta cambios, y lo que no es un turno va una sola vez.
  const week = turnsOf(['turno 7x7 desde hoy, de 8 a 20, y mañana dentista'], [...Array.from({ length: 7 }, (_, index) => morning(new Date(Date.parse(HOY) + index * 864e5).toISOString().slice(0, 10))), shift('Dentista', '2026-12-29', '9:00 AM')], context, 30)
  assert.deepEqual([week.actions.length, week.actions.filter(action => action.event.title === 'Dentista').length], [29, 1])
  for (const [text, actions] of [['agéndame dos reuniones', [shift('Reunión', HOY, '6:00 PM'), shift('Reunión', '2026-12-29', '6:00 PM')]], ['turno hoy y mañana de 8 a 20', [morning(HOY), morning('2026-12-29')]]]) assert.equal(turnsOf([text], actions, context, 30), null, text)
})

test('«el ciclo se repite desde hoy» no se dice, y un día libre no pregunta la hora', async () => {
  const text = 'parten este lunes 28 con el turno de mañana', act = (title, dateISO, time) => wireAction({ type: 'create_event', title, dateISO, time, durationMinutes: time ? 720 : 0, reminderOffsetMinutes: null, sourceText: text })
  const list = [act('Turno de mañana', HOY, '08:00'), act('Turno de mañana', '2026-12-29', '08:00'), act('Turno de noche', '2026-12-30', '20:00'), act('Turno de noche', '2026-12-31', '20:00')], history = [{ role: 'user', content: said }, { role: 'assistant', content: '¿Qué día comienza el ciclo de turnos?' }]
  for (const plan of [list, [...list, act('Día libre', '2027-01-01', null)]]) {
    const out = await ask(text, wirePlan(plan, { userConfirmationText: 'El ciclo se repite desde hoy.' }), { clientNow, events: [], tasks: [], history, repeats: true, iosBuild: 121 })
    assert.equal(out.mode, 'proposal'); assert.equal(out.proposed_actions.length, 16)
    assert.equal(out.follow_up_question, 'Son 4 vueltas, hasta el domingo 24 de enero: todavía no sé repetir un ciclo de turnos sin fin. Por ahora una actividad llega hasta las 23:59 de su día.')
    assert.ok(out.proposed_actions.every(action => action.event.date !== '2027-01-01'))
  }
  for (const title of ['Día libre', '4 días libres', 'Descanso', 'Días de descanso', 'Libre']) assert.equal(isDayOff(title), true, title)
  for (const title of ['Tiempo libre con Ana', 'Clase libre', 'Descanso activo']) assert.equal(isDayOff(title), false, title)
})

test('que una actividad se corta a las 23:59 se dice aunque haya otra cosa que contar', () => {
  const body = follow_up_question => ({ mode: 'proposal', reply: '', actions: [], proposed_actions: [night('2026-12-30')], follow_up_question }), note = 'Por ahora una actividad llega hasta las 23:59 de su día.'
  assert.equal(clientSafeAnswer(body(null)).follow_up_question, note); assert.equal(clientSafeAnswer(body('Se cruza con «Cena» a las 21:00.')).follow_up_question, `Se cruza con «Cena» a las 21:00. ${note}`)
  // Con una pregunta, lo último que se lee es la pregunta.
  assert.equal(clientSafeAnswer(body('¿Qué día es el otro turno?')).follow_up_question, `${note} ¿Qué día es el otro turno?`)
})
