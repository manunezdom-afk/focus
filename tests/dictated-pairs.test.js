// «Ver a Ana entre una y dos»: el dictado del iPhone lo escribe «entre 1:02», y Focus lo anotaba a las 13:02. Con «entre diez y once» quedaba
// a las 10:11. Aunque la IA lo entendiera, quien la revisa leía una hora exacta y la contradecía.
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { ask, days } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { asSaid } from '../api/_lib/dictated.js'
import { clockRanges } from '../api/_lib/novaCaptureEvidence.js'

const talk = (message, action, extra = {}) => ask(message, wirePlan([wireAction({ type: 'create_event', title: 'Ver a Ana', dateISO: days.hoy, sourceText: asSaid(message), ...action })]), { iosBuild: 124, ...extra })
const saved = out => out.actions.map(({ event }) => [event.date, event.time, event.endTime])

test('lo que el dictado escribe pegado vuelve a ser dos números', () => {
  for (const [written, said] of [
    ['Ver a Ana entre 1:02', 'Ver a Ana entre 1 y 2'], ['Llamar a Ana entre 10:11', 'Llamar a Ana entre 10 y 11'], ['Reunión entre 9:10 de la mañana', 'Reunión entre 9 y 10 de la mañana'],
    ['Visita de Pía entre las 7:08', 'Visita de Pía entre las 7 y las 8'], ['entre la 1:02 ver a Ana', 'entre la 1 y las 2 ver a Ana'], ['Entre 4:05 paso a buscar a Leo', 'Entre 4 y 5 paso a buscar a Leo'],
    ['Almuerzo entre 12:02', 'Almuerzo entre 12 y 2'], ['Entre 16:18 llega el paquete', 'Entre 16 y 18 llega el paquete'], ['Entre 14:16 horas llega el técnico', 'Entre 14 y 16 horas llega el técnico'],
    ['Avísame entre 8:09 y que me recuerdes la toalla', 'Avísame entre 8 y 9 y que me recuerdes la toalla'], ['Llámame entre 1:02 y después entre 5:06', 'Llámame entre 1 y 2 y después entre 5 y 6'],
    ['entre 4:05 y una reunión a las 8', 'entre 4 y 5 y una reunión a las 8'],
    // Lo que se cuenta tampoco es una hora.
    ['Somos entre 5:07 personas', 'Somos entre 5 y 7 personas'], ['Me demoro entre 20:30 minutos', 'Me demoro entre 20 y 30 minutos'], ['Me demoro entre 2:03 horas', 'Me demoro entre 2 y 3 horas'],
    ['Estudiar las páginas 10:11', 'Estudiar las páginas 10 y 11'], ['Leer los capítulos 5:06', 'Leer los capítulos 5 y 6'], ['Los días 15:30 de cada mes pagar la luz', 'Los días 15 y 30 de cada mes pagar la luz'],
    // «Como a las siete, ocho» y «tipo diez, once»: a una de las dos.
    ['Llego como a las 78', 'Llego como a las 7 u 8'], ['Cómo a las 10 11 paso a buscar a Leo', 'Cómo a las 10 u 11 paso a buscar a Leo'], ['tipo 3 4 voy al banco', 'tipo 3 o 4 voy al banco'],
    // Una pausa al dictar deja una coma en medio.
    ['Ver a Ana entre la una, y las dos', 'Ver a Ana entre la una y las dos'], ['ver a Ana entre 1, y 2', 'ver a Ana entre 1 y 2'], ['desde las 3, hasta las 4', 'desde las 3 hasta las 4'], ['entre 10:15, y las 11', 'entre 10:15 y las 11'],
    ['Entre 4:05, a las 8 dentista', 'Entre 4 y 5, a las 8 dentista'], ['entre 9:10 a las 12 almuerzo', 'entre 9 y 10 a las 12 almuerzo'],
    // Escrito con un solo artículo se leía como las 5:06.
    ['entre las 5 y 6 de la tarde', 'entre las 5 y las 6 de la tarde'], ['entre las nueve y diez', 'entre las nueve y las diez'], ['entre las 5:30 y 6', 'entre las 5:30 y las 6']
  ]) { assert.equal(asSaid(written), said); assert.equal(asSaid(said), said, 'dos veces da lo mismo') }
})

test('una hora con sus minutos no se toca', () => {
  for (const text of ['Dentista entre la 1:30 y las dos', 'Dentista entre 1:30 y dos', 'Ensayo entre cuatro y 5:30', 'Cena entre 8:30 y 9:30', 'entre 10:15 y 11', 'entre las 10:15 y las 11', 'entre 12:10 y una de la tarde', 'entre 8:12 y 8:40 pasa el bus',
    'entre 8:12-8:40', 'entre 10:20 a 11', 'entre 10:15 y mediodía', 'entre las 5 y 20 y las 6', 'entre las 5 y 20 para las 6', 'entre la una y las dos', 'Avísame a las 8:09', 'A las 5:10 tengo dentista', 'el bus sale a las 10:11', 'reunión 10:11',
    'Entre el 10 y 11 de enero viajo', 'la reunión de las 5, a las 7 cena', 'entre 4 y 5, y una reunión a las 8', 'todos los días 7:08 sale el tren', 'páginas 10:11 de la mañana', 'a las 45 semanas', 'a las 12', 'a las 10 11', 'entre 10:30', 'entre clases 10:15 llamar', 'entre semana', '']) assert.equal(asSaid(text), text)
})

test('se guarda desde la primera hora hasta la segunda, y la IA lo recibe como se dijo', async () => {
  for (const [message, action, want] of [
    ['Ver a Ana entre 1:02', { time: '13:00', durationMinutes: 60 }, [days.hoy, '1:00 PM', '2:00 PM']],
    // La IA a veces trae solo el comienzo: el término también está dicho.
    ['Ver a Ana entre 1:02', { time: '13:00' }, [days.hoy, '1:00 PM', '2:00 PM']],
    ['Ver a Ana mañana entre 10:11', { dateISO: days.mañana, time: '10:00' }, [days.mañana, '10:00 AM', '11:00 AM']],
    ['Ver a Ana mañana entre 9:10 de la mañana', { dateISO: days.mañana, time: '09:00', durationMinutes: 60 }, [days.mañana, '9:00 AM', '10:00 AM']],
    ['Ver a Ana mañana entre las 5 y 6 de la tarde', { dateISO: days.mañana, time: '17:00' }, [days.mañana, '5:00 PM', '6:00 PM']],
    ['Ver a Ana mañana entre 14:16 horas', { dateISO: days.mañana, time: '14:00', durationMinutes: 120 }, [days.mañana, '2:00 PM', '4:00 PM']],
    ['Mañana entre 4:05 paso a buscar a Ana', { dateISO: days.mañana, time: '16:00', durationMinutes: 60, title: 'Buscar a Ana' }, [days.mañana, '4:00 PM', '5:00 PM']]
  ]) {
    const out = await talk(message, action), received = JSON.stringify(out.sent)
    assert.deepEqual([saved(out), out.calls], [[want], 1], message)
    assert.equal(out.actions[0].event.endSaid, true, 'la app conserva el término')
    assert.ok(received.includes(asSaid(message)) && (asSaid(message) === message || !received.includes(message)), message)
  }
})

test('corregir lo que quedó a la 1:02', async () => {
  const events = [{ id: 'e-ana', title: 'Ver a Ana', date: days.hoy, time: '1:02 PM' }], history = [{ role: 'user', content: 'Ver a Ana entre 1:02' }, { role: 'assistant', content: 'Listo, quedó hoy a la 1:02 PM.' }]
  const message = 'Cámbialo entre 1:02', out = await ask(message, wirePlan([wireAction({ type: 'edit_event', title: '', targetEventId: 'e-ana', time: '13:00', durationMinutes: 60, sourceText: asSaid(message) })]), { iosBuild: 124, events, history })
  assert.deepEqual(out.actions.map(action => [action.type, action.id, action.updates.time, action.updates.endTime]), [['edit_event', 'e-ana', '1:00 PM', '2:00 PM']])
  assert.ok(JSON.stringify(out.sent).includes('Ver a Ana entre 1 y 2'), 'también lo que dijo antes')
})

test('contar no es una hora, y pasar a buscar a alguien no cuenta pasos', async () => {
  for (const text of ['somos entre 5 y 7 personas', 'dura entre 2 y 3 horas', 'a las 4 a dos cuadras', 'entre 3 y 4 kilos de pan']) assert.deepEqual(clockRanges(text), [], text)
  assert.deepEqual(clockRanges('entre 4 y 5 paso a buscar a Leo'), [{ from: 240, to: 300 }]); assert.deepEqual(clockRanges('entre 14 y 16 horas'), [{ from: 120, to: 240 }])
  const out = await talk('Cena mañana a las 5, somos entre 5 y 7 personas', { title: 'Cena', dateISO: days.mañana, time: '17:00' })
  assert.deepEqual(saved(out), [[days.mañana, '5:00 PM', null]])
})

test('el término es de la actividad que lo dijo', async () => {
  const at11 = { title: 'Yoga', dateISO: days.mañana, time: '11:00' }
  for (const [message, end] of [['Yoga mañana a las 11, que hoy duermo de 11 a 7', null], ['Mañana, entre 11 y 12, yoga', '12:00 PM'], ['Yoga mañana de 11 a 12, porque trabajo de 1 a 5', '12:00 PM'], ['Mañana yoga a las 11', null]]) {
    assert.deepEqual(saved(await talk(message, at11)), [[days.mañana, '11:00 AM', end]], message)
  }
})

test('«¿A qué hora exacta?» no se pregunta cuando ya dijo entre qué horas', async () => {
  const asks = question => wirePlan([], { mode: 'clarification', needsClarification: true, clarificationQuestion: question })
  const call = (time, more = {}) => wirePlan([wireAction({ type: 'create_event', title: 'Llamar a Ana', dateISO: days.mañana, time, sourceText: 'Llamar a Ana mañana entre 10 y 11', ...more })])
  const out = await ask('Llamar a Ana mañana entre 10:11', [asks('¿A qué hora exacta quieres llamar a Ana mañana?'), call('10:00', { durationMinutes: 60 })], { iosBuild: 124 })
  assert.deepEqual([saved(out), out.calls], [[[days.mañana, '10:00 AM', '11:00 AM']], 2], 'se lee otra vez')
  for (const [message, told] of [['Llamar a Ana mañana entre 10:11', 'ya trae la hora'], ['Hoy cena con Pía como a las 78', 'ya es una hora: usa la primera'], ['Dentista mañana a las 4', ''], ['Cena mañana a las 7 o a las 9', ''], ['Comprar entre 2 y 3 kilos de pan', '']]) {
    const sent = JSON.stringify((await ask(message, call('10:00'), { iosBuild: 124 })).sent)
    assert.deepEqual(['ya trae la hora', 'ya es una hora: usa la primera'].filter(text => sent.includes(text)), told ? [told] : [], message)
  }
})

test('la app separa los números igual que el servidor', () => {
  const swift = readFileSync(new URL('../ios-native/FocusTests/SaidPairsTests.swift', import.meta.url), 'utf8')
  const [, joined, whole] = swift.split(/\/\/ (?:tabla: se separa|tabla: queda igual|fin de las tablas)\n/), pairs = [...joined.matchAll(/\("([^"]+)", "([^"]+)"\)/g)], same = [...whole.matchAll(/"([^"]+)"/g)]
  assert.ok(pairs.length >= 25 && same.length >= 25)
  for (const [, written, said] of pairs) assert.equal(asSaid(written), said)
  for (const [, text] of same) assert.equal(asSaid(text), text)
})
