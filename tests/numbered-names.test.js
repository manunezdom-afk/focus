// «Prueba 1 de química» y «Prueba 2 de química», «Leer el capítulo 4» y «Leer el capítulo 5»: solo las distingue el número.
// Al comparar nombres contaban las palabras de tres letras o más, y «la prueba 2 es a las 11» preguntaba cuál de las dos.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { meansAnother, onlyNewNumber, saidNumber, withoutOthers } from '../api/_lib/numbered.js'
import { leftOut } from '../api/_lib/leftOut.js'
import { partOfReview } from '../api/_lib/partOfReview.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), MANANA = '2026-12-30', JUEVES = '2026-12-31', LUNES = '2027-01-04'
const event = (id, title, date, time, rest = {}) => ({ id, title, date, time, section: 'focus', ...rest }), task = (id, label, date = null) => ({ id, label, date, done: false, priority: 'Media' })
const events = [event('p1', 'Prueba 1 de química', '2027-01-05', '9:00 AM'), event('p2', 'Prueba 2 de química', '2027-01-12', '9:00 AM'), event('c3', 'Clase 3 de cerámica', '2027-01-07', '6:00 PM'), event('c4', 'Clase 4 de cerámica', '2027-01-14', '6:00 PM'),
  event('d1', 'Primera dosis de la vacuna', MANANA, '10:00 AM'), event('d2', 'Segunda dosis de la vacuna', '2027-01-27', '10:00 AM'), event('m1', 'Cálculo I', LUNES, '9:00 AM', { endTime: '10:30 AM' }), event('m2', 'Cálculo II', LUNES, '11:00 AM', { endTime: '12:30 PM' }),
  event('uno', 'Reunión 1 a 1 con Nico', MANANA, '3:00 PM'), event('ana', 'Reunión con Ana', MANANA, '5:00 PM'), event('res', 'Reserva para 6 personas', '2027-01-02', '9:00 PM'), event('once', 'Once con Valentina', JUEVES, '6:00 PM')]
const tasks = [task('k4', 'Leer el capítulo 4'), task('k5', 'Leer el capítulo 5', MANANA), task('g1', 'Guía 1 de mate'), task('g2', 'Guía 2 de mate', MANANA), task('t1', 'Informe TP1'), task('t2', 'Informe TP2'), task('pan', 'Comprar 2 kilos de pan')]
const cambia = (id, rest) => ({ type: 'edit_event', targetEventId: id, title: '', durationMinutes: 0, ...rest }), borra = id => ({ type: 'delete_event', targetEventId: id, title: '' }), hecha = id => ({ type: 'complete_task', targetTaskId: id, done: true, title: '' }), tarea = (id, rest) => ({ type: 'edit_task', targetTaskId: id, title: '', ...rest })
async function says(message, actions, { history = [], mode = 'chat_with_action', ...extra } = {}) {
  const out = await ask(message, wirePlan(actions.map(action => wireAction({ sourceText: message, ...action })), { mode, userConfirmationText: 'Listo.' }), { clientNow, events, tasks, repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 123, history: history.map(([role, content], i) => ({ role, content, at: clientNow - (history.length - i) * 40000 })), ...extra })
  return { ...out, all: [...out.actions, ...out.proposed_actions], ids: [...out.actions, ...out.proposed_actions].map(({ id }) => id) }
}

test('el número dice cuál: se cambia esa a la primera, sin preguntar', async () => {
  for (const [message, action, id] of [
    ['la prueba 2 de química es a las 11', cambia('p2', { time: '11:00' }), 'p2'], ['la prueba dos es a las 11', cambia('p2', { time: '11:00' }), 'p2'], ['la primera prueba de química es a las 11', cambia('p1', { time: '11:00' }), 'p1'], ['mueve la prueba 1 al jueves 7', cambia('p1', { dateISO: '2027-01-07' }), 'p1'], ['avísame una hora antes de la prueba 2', cambia('p2', { reminderOffsetMinutes: 60 }), 'p2'],
    ['la clase 3 de cerámica es a las 7', cambia('c3', { time: '19:00' }), 'c3'], ['la segunda dosis es a las 11', cambia('d2', { time: '11:00' }), 'd2'], ['mueve la dosis 2 al 28', cambia('d2', { dateISO: '2027-01-28' }), 'd2'], ['cálculo II es a las 12', cambia('m2', { time: '12:00' }), 'm2'], ['calculo 2 es a las 12', cambia('m2', { time: '12:00' }), 'm2'], ['cálculo uno es a las 8', cambia('m1', { time: '08:00' }), 'm1'],
    ['la reunión 1 a 1 es a las 4', cambia('uno', { time: '16:00' }), 'uno'], ['ya leí el capítulo 4', hecha('k4'), 'k4'], ['terminé el capítulo cinco', hecha('k5'), 'k5'], ['ya hice la guía 2 de mate', hecha('g2'), 'g2'], ['la guía 1 es para el jueves', tarea('g1', { dateISO: JUEVES }), 'g1'], ['ya entregué el TP2', hecha('t2'), 't2'], ['el tp 1 es para el jueves', tarea('t1', { dateISO: JUEVES }), 't1'],
  ]) {
    const out = await says(message, [action])
    assert.deepEqual([out.calls, out.actions.map(({ id }) => id)], [1, [id]], message)
  }
  // Borrar sigue pidiendo confirmar, y es esa.
  for (const [message, id] of [['cancela la clase 4 de cerámica', 'c4'], ['borra la prueba 1', 'p1'], ['cancela la reunión 1 a 1', 'uno'], ['cancela cálculo I', 'm1']]) { const out = await says(message, [borra(id)]); assert.deepEqual([out.calls, out.proposed_actions.map(action => action.id)], [1, [id]], message) }
})

test('si la IA elige la que tiene otro número, esa no se toca ni se propone', async () => {
  for (const [message, action, other] of [
    ['la prueba 2 de química es a las 11', cambia('p1', { time: '11:00' }), 'p1'], ['cancela la clase 4 de cerámica', borra('c3'), 'c3'], ['ya leí el capítulo 4', hecha('k5'), 'k5'], ['la guía 2 es para el jueves', tarea('g1', { dateISO: JUEVES }), 'g1'], ['la segunda dosis es a las 11', cambia('d1', { time: '11:00' }), 'd1'], ['cálculo II es a las 12', cambia('m1', { time: '12:00' }), 'm1'], ['el TP2 es para el jueves', tarea('t1', { dateISO: JUEVES }), 't1'],
    // De esa no hay ninguna guardada.
    ['la prueba 3 es el 20', cambia('p2', { dateISO: '2027-01-20' }), 'p2'], ['ya terminé la guía 3', hecha('g2'), 'g2'],
  ]) assert.ok(!(await says(message, [action])).ids.includes(other), message)
})

test('a «¿cuál?» se contesta con el número, y es la que lleva ese número', async () => {
  const pruebas = [['user', 'la prueba de química es a las 11'], ['assistant', 'Tienes más de uno: «Prueba 1 de química» el martes 5 a las 9:00 y «Prueba 2 de química» el martes 12 a las 9:00. ¿A cuál te refieres?']]
  for (const [say, id] of [['la 2', 'p2'], ['2', 'p2'], ['la dos', 'p2'], ['la segunda', 'p2'], ['la 1', 'p1'], ['la primera', 'p1']]) { const out = await says(say, [cambia(id, { time: '11:00' })], { history: pruebas }); assert.deepEqual([out.calls, out.actions.map(action => action.id)], [1, [id]], say) }
  // «La 4» entre «Clase 3» y «Clase 4» no es la cuarta de la lista.
  const clases = [['user', 'la clase de cerámica es a las 7'], ['assistant', 'Tienes más de uno: «Clase 3 de cerámica» el jueves 7 a las 18:00 y «Clase 4 de cerámica» el jueves 14 a las 18:00. ¿A cuál te refieres?']]
  for (const [say, id] of [['la 4', 'c4'], ['la 3', 'c3'], ['3', 'c3'], ['la segunda', 'c4']]) { const out = await says(say, [cambia(id, { time: '19:00' })], { history: clases }); assert.deepEqual([out.calls, out.actions.map(action => action.id)], [1, [id]], say) }
  assert.deepEqual((await says('la 2', [cambia('p1', { time: '11:00' })], { history: pruebas })).all, [])
})

test('varias en un mensaje, nuevas al lado de las guardadas, y la que faltó', async () => {
  const own = (action, sourceText) => ({ ...action, sourceText })
  assert.deepEqual((await says('la prueba 1 es a las 10 y la prueba 2 a las 11', [own(cambia('p1', { time: '10:00' }), 'la prueba 1 es a las 10'), own(cambia('p2', { time: '11:00' }), 'la prueba 2 a las 11')])).actions.map(({ id, updates }) => [id, updates.time]), [['p1', '10:00 AM'], ['p2', '11:00 AM']])
  assert.deepEqual((await says('cancela la clase 4 y pasa la 3 al viernes 8', [own(borra('c4'), 'cancela la clase 4'), own(cambia('c3', { dateISO: '2027-01-08' }), 'pasa la 3 al viernes 8')])).ids.sort(), ['c3', 'c4'])
  assert.deepEqual((await says('cancela las clases 3 y 4', [borra('c3'), borra('c4')])).ids, ['c3', 'c4'])
  const nueva = await says('agéndame la prueba 3 de química el 19 a las 9', [{ type: 'create_event', title: 'Prueba 3 de química', dateISO: '2027-01-19', time: '09:00', durationMinutes: 0, category: 'estudio' }])
  assert.deepEqual([nueva.calls, nueva.actions.map(({ event }) => event.title)], [1, ['Prueba 3 de química']])
  // «Ensayo 1» a las 10 y «Ensayo 2» a las 12, el mismo día: son dos, y no la misma repetida.
  const dos = await says('mañana ensayo 1 a las 10 y ensayo 2 a las 12', [own({ type: 'create_event', title: 'Ensayo 1', dateISO: MANANA, time: '10:00', durationMinutes: 0, category: 'otro' }, 'mañana ensayo 1 a las 10'), own({ type: 'create_event', title: 'Ensayo 2', dateISO: MANANA, time: '12:00', durationMinutes: 0, category: 'otro' }, 'ensayo 2 a las 12')])
  assert.deepEqual([dos.calls, dos.actions.map(({ event }) => event.title)], [1, ['Ensayo 1', 'Ensayo 2']])
  // Comparten el nombre: faltaba decir cuál no se hizo.
  for (const [message, cited, made, items, text] of [
    ['terminé la guía 1 y la guía 2', 'terminé la guía 1', 'Guía 1 de mate', tasks.map(item => ({ title: item.label, done: item.id === 'g1' })), 'terminé la guía 2'], ['anota leer el capítulo 7, el capítulo 8 y el 9', 'anota leer el capítulo 7, el capítulo 8', 'Leer el capítulo 7 . Leer el capítulo 8', [], 'anota leer el capítulo 9'],
    ['la prueba 1 es el 5 y la 2 el 12', 'la prueba 1 es el 5', 'Prueba 1 de química', events, 'la prueba 2 el 12'], ['mañana ensayo 1 a las 10 y ensayo 2 a las 12', 'mañana ensayo 1 a las 10', 'Ensayo 1', [], 'ensayo 2 a las 12'],
  ]) assert.equal(leftOut(message, { cited: [cited], made: made.split(' . '), items })?.text, text, message)
  assert.equal(leftOut('terminé las guías 1 y 2', { cited: ['terminé las guías 1 y 2'], made: ['Guía 1 de mate', 'Guía 2 de mate'], items: [] }), null)
})

test('con un plan en pantalla, «la unidad 2 no» saca esa y «la 1 a las 8» cambia la 1', async () => {
  const id = '11111111-1111-4111-8111-111111111111', lot = [['Estudiar unidad 1', JUEVES, '18:00', '6:00 PM', '7:00 PM'], ['Estudiar unidad 2', '2027-01-01', '18:00', '6:00 PM', '7:00 PM'], ['Estudiar unidad 3', '2027-01-02', '11:00', '11:00 AM', '12:00 PM']], originalRequest = 'organízame el estudio de las tres unidades'
  const actionLabels = lot.map(([title, date, , from, to]) => `Crear: ${title} · ${date} · ${from}–${to}`), open = { events: [], tasks: [], pendingReview: { id, originalRequest, actionLabels }, pendingProposal: { id, originalRequest, actions: lot.map(([title, date, , time, endTime]) => ({ type: 'add_event', event: { title, date, time, endTime, section: 'focus', icon: 'event' } })) }, history: [['user', originalRequest], ['assistant', 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.']], mode: 'proposal' }
  const block = (n, rest = {}) => ({ type: 'create_event', title: lot[n - 1][0], dateISO: lot[n - 1][1], time: lot[n - 1][2], durationMinutes: 60, category: 'estudio', ...rest }), left = out => out.proposed_actions.map(({ event }) => [Number(event.title.at(-1)), event.time])
  for (const say of ['la unidad 2 no', 'la 2 no', 'saca la 2', 'sin la unidad dos', 'deja la 1 y la 3', 'quédate con la 1 y la 3', 'solo la 1 y la 3']) assert.deepEqual(left(await says(say, [block(1), block(3)], open)), [[1, '6:00 PM'], [3, '11:00 AM']], say)
  // La IA devuelve solo el que cambió: los otros siguen.
  for (const say of ['la 1 a las 8', 'la unidad 1 mejor a las 8']) assert.deepEqual(left(await says(say, [block(1, { time: '20:00' })], open)).sort(), [[1, '8:00 PM'], [2, '6:00 PM'], [3, '11:00 AM']], say)
  assert.deepEqual(left(await says('la unidad 2 no y la 3 a las 5', [block(1), block(3, { time: '17:00' })], open)), [[1, '6:00 PM'], [3, '5:00 PM']])
  const part = message => partOfReview(message, actionLabels, { todayISO: '2026-12-29', tomorrow: MANANA, dayAfter: JUEVES })
  assert.deepEqual(part('la 2 no'), { keep: [0, 2], left: [1] }); assert.deepEqual(part('me quedo con la 1'), { keep: [0], left: [1, 2] })
  // «El 2» también es el día del tercer bloque, «a la 1» es la hora, y la unidad 4 no está: ahí no elige.
  for (const say of ['el 2 no', 'a la 1 no puedo', 'agrega la unidad 4', 'la 1 a las 8']) assert.equal(part(say), null, say)
})

test('una cantidad, una hora o una fecha al lado del nombre no es su número', async () => {
  for (const [title, text, want] of [
    ['Prueba 2 de química', 'la prueba 2 es a las 11', 1], ['Prueba 2 de química', 'la prueba es a las 2', 0], ['Prueba 2 de química', 'la prueba 3 de la tarde', 0], ['Prueba 2 de química', 'pasa la prueba al 3', 0], ['Prueba 2 de química', 'la prueba 13 de enero', 0], ['Prueba 2 de química', 'atrasa la prueba 10 minutos', 0], ['Prueba 2 de química', 'la prueba 5 a 7', 0], ['Prueba 2 de química', 'la prueba 3', -1],
    ['Clase 3 de cerámica', 'la clase dura 2 horas', 0], ['Clase 3 de cerámica', 'la clase 4 veces por semana', 0], ['Leer el capítulo 5', 'ya leí los capítulos 4 al 6', 1], ['Reunión 1 a 1 con Nico', 'la reunión es a la 1', 0], ['Prueba 3 de historia', 'la prueba 1 a las 10 y la de historia a las 12', 0],
  ]) assert.equal(saidNumber(title, text), want, `«${title}» en «${text}»`)
  // Lo que no lleva número también se puede nombrar al lado de lo que sí.
  const names = ['Prueba de química', 'Prueba 2 de química']
  assert.equal(meansAnother(names[0], names, 'la prueba 2 es a las 11'), true); assert.equal(meansAnother(names[0], names, 'la prueba de química el jueves y la prueba 2 el viernes'), false)
  assert.deepEqual(withoutOthers(['Prueba 1 de química', 'Prueba 2 de química', 'Clase de química', 'Cena'].map(title => ({ title })), 'la prueba 2 es a las 11').map(item => item.title), ['Prueba 2 de química', 'Clase de química', 'Cena'])
  // Cambiar la cantidad es cambiarle el nombre.
  for (const [message, action, want] of [['la reserva ahora es para 8 personas', cambia('res', { title: 'Reserva para 8 personas' }), 'Reserva para 8 personas'], ['que sean 3 kilos de pan', tarea('pan', { title: 'Comprar 3 kilos de pan' }), 'Comprar 3 kilos de pan']]) { const out = await says(message, [action]); assert.deepEqual([out.calls, out.actions.map(({ updates }) => updates.title || updates.label)], [1, [want]], message) }
  assert.equal(onlyNewNumber('Reserva para 8 personas', 'Reserva para 6 personas', 'la reserva es a las 8'), false)
  // «La once» es la comida de la tarde, y no las 11.
  const once = await says('atrasa la once media hora', [cambia('once', { time: '18:30' })]); assert.deepEqual([once.calls, once.actions.map(({ id, updates }) => [id, updates.time])], [1, [['once', '6:30 PM']]])
})
