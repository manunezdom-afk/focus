import test from 'node:test'
import assert from 'node:assert/strict'
import { parseEvent, parseEventLines } from '../src/utils/parseEvent.js'
import { findOverlappingEvents } from '../src/utils/eventDuration.js'

// Las fechas fijas son civiles en la zona del dispositivo. El día elegido en
// la agenda no tiene por qué coincidir con hoy.
const now = new Date(2026, 11, 19, 23, 50)
const targetDate = '2027-01-12'
const manual = text => parseEvent(text, { now, targetDate })

test('la fecha escrita tiene prioridad y los relativos parten de hoy', () => {
  const cine = manual('Cine mañana a las 19')
  assert.equal(cine.title, 'Cine')
  assert.equal(manual('Escuela mañana a las 9').date, '2026-12-20')
  assert.equal(cine.date, '2026-12-20')
  assert.equal(cine.time, '7:00 PM')
  assert.equal(cine.section, 'evening')
  assert.equal(manual('Dentista hoy a las 3 de la tarde').date, '2026-12-19')
  assert.equal(manual('Examen pasado mañana 10:30').date, '2026-12-21')
  assert.equal(manual('Reunión miércoles a las 10').date, '2026-12-23')
  assert.equal(manual('Visita 2027-03-01 a las 11').date, '2027-03-01')
  assert.equal(parseEvent('Cine mañana', { now: new Date(2026, 11, 31, 23) }).date, '2027-01-01')
})

test('sin una fecha escrita se respeta el selector, incluida la hora de la mañana', () => {
  assert.equal(manual('Clase 15:00').date, targetDate)
  assert.equal(manual('Dentista a las 6 de la mañana').date, targetDate)
  assert.equal(manual('Entrenamiento mañanero').date, targetDate)
  assert.equal(manual('Clase por la mañana').date, targetDate)
  assert.equal(parseEvent('Clase 15:00', { now }).date, '2026-12-19')
})

test('una hora HH:mm aislada se guarda como hora sin alterar el título ni inferir una duración', () => {
  const clase = manual('Clase 15:00')
  assert.equal(clase.title, 'Clase')
  assert.equal(clase.time, '3:00 PM')
  assert.equal(clase.durationMinutes, null)
  assert.equal(manual('Gym 8:00pm').time, '8:00 PM')
  assert.equal(manual('Clase 05:30').time, '5:30 AM')
  assert.equal(manual('Taller 12:15').time, '12:15 PM')
  assert.equal(manual('Traslado 00:10').time, '12:10 AM')
  assert.equal(manual('Reunión 1:1').time, '')
  assert.equal(manual('Curso 2026').time, '')
})

test('intervalos con y sin de fijan la hora y duración exactas', () => {
  for (const suffix of ['19:00 a 20:00', 'de 19 a 20', 'a las 19:00 a 20:00', '19:00–20:00', '19:00 - 20:00']) {
    const item = manual('Reunión de equipo ' + suffix)
    assert.equal(item.title, 'Reunión de equipo', suffix)
    assert.equal(item.time, '7:00 PM - 8:00 PM', suffix)
    assert.equal(item.durationMinutes, 60, suffix)
  }
  assert.equal(manual('Cine de 8 a 9 pm').time, '8:00 PM - 9:00 PM')
  assert.equal(manual('Café de 10:20 a 10:45').durationMinutes, 25)
  assert.equal(manual('Clase de 2 a 4 de la tarde').time, '2:00 PM - 4:00 PM')
  assert.equal(manual('Cita 09:00 por 30 minutos').time, '9:00 AM - 9:30 AM')
})

test('el lenguaje horario del formulario sigue aceptando horas habladas', () => {
  assert.equal(manual('Fútbol a las 5').time, '5:00 PM')
  assert.equal(manual('Clase a las 10 y media').time, '10:30 AM')
  assert.equal(manual('Clase a las 10 menos cuarto').time, '9:45 AM')
  assert.equal(manual('Almuerzo al mediodía').time, '12:00 PM')
  assert.equal(manual('Entrega a la medianoche').time, '12:00 AM')
  assert.equal(manual('Levantarme tipo 6').time, '6:00 AM')
  assert.equal(manual('Reunión a eso de las 3').time, '3:00 PM')
  assert.equal(manual('Gym a las 6 de la tarde').time, '6:00 PM')
})

test('una hora o fecha incompleta o inválida no produce un evento guardable', () => {
  for (const text of ['Cine 24:00', 'Cine 15:65', 'Cine a las 25', 'Cine a las 12:4',
    'Cine 15:', 'Clase 15:00 a', 'Cine 15:00–14:00', 'Cine 21:00 a 21:00',
    'Cine de 25 a 26', 'Clase 2026-02-30', 'Cine 23:30 por 2 horas',
    'Mañana a las 19', '15:00', '']) {
    assert.ok(manual(text).error, text)
  }
})

test('los solapamientos se evalúan en la fecha escrita', () => {
  const event = manual('Cine mañana de 19 a 20')
  const other = { id: 'tomorrow', date: '2026-12-20', time: '19:15' }
  const conflicts = findOverlappingEvents(event, [{ id: 'selected', date: targetDate, time: '19:15' }, other])
  assert.deepEqual(conflicts, [other])
})

test('la importación por texto conserva fecha y hora del evento y avisa de la línea inválida', () => {
  const { events } = parseEventLines('Cine mañana a las 19\n\nClase 15:00', now)
  assert.deepEqual(events.map(({ title, date, time, description }) => [title, date, time, description]), [
    ['Cine', '2026-12-20', '7:00 PM', ''],
    ['Clase', '2026-12-19', '3:00 PM', ''],
  ])
  const invalid = parseEventLines('Clase 15:00\n\nTaller 26:00', now)
  assert.deepEqual(invalid.events, [])
  assert.match(invalid.error, /Línea 3/)
})
