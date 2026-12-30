// La IA a veces elige otra cosa de la que se pidió: crea un segundo «Yoga» al moverlo, repite una tarea o pregunta a qué hora hay que comprar leche.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const clientNow = Date.parse('2026-12-29T15:00:00-03:00'), HOY = '2026-12-29', MAN = '2026-12-30', JUE = '2026-12-31', VIE = '2027-01-01'
const events = [{ id: 'yog', title: 'Yoga', date: HOY, time: '7:00 PM', endTime: '8:00 PM' }, { id: 'nat', title: 'Natación', date: JUE, time: '5:00 PM', endTime: '6:00 PM' }]
const tasks = [{ id: 'inf', label: 'Mandar el informe', date: JUE, done: false }, { id: 'pan', label: 'Comprar pan', date: HOY, done: false }]
const make = (type, title, dateISO = null, time = null, more = {}) => ({ type, title, dateISO, time, ...more })
const send = async (message, plan, more = {}) => { const out = await ask(message, wirePlan([].concat(plan).map(action => wireAction({ durationMinutes: 0, sourceText: message, ...action })), { mode: 'chat_with_action' }), { clientNow, events, tasks, history: [], repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 124, ...more }); return { ...out, all: [...out.actions, ...out.proposed_actions] } }
const show = ({ type, id, updates, event, task, done }) => [type, id || event?.title || task?.label, ...(updates ? [updates] : event ? [event.date, event.time] : task ? [task.date ?? null] : [done])]

test('mover algo guardado lo mueve, aunque la IA lo cree de nuevo', async () => {
  for (const type of ['create_event', 'create_reminder']) for (const message of ['mueve el yoga a las 8', 'el yoga es a las 8', 'pasa el yoga para las 8']) {
    const out = await send(message, make(type, 'Yoga', HOY, '20:00'))
    assert.deepEqual([out.calls, out.actions.map(show)], [1, [['edit_event', 'yog', { time: '8:00 PM' }]]], `${message} · ${type}`)
  }
  // «La hora del yoga», dicho sin el artículo, o con el verbo después.
  for (const message of ['cambia yoga a las 8', 'cambia la hora del yoga a las 8', 'el yoga se corrió a las 8']) assert.deepEqual((await send(message, make('create_event', 'Yoga', HOY, '20:00'))).actions.map(show), [['edit_event', 'yog', { time: '8:00 PM' }]], message)
})

test('si pide uno más, lo que ya está no se mueve', async () => {
  for (const message of ['yoga mañana a las 8', 'agrega otro yoga mañana a las 8', 'cambié de opinión, agenda yoga mañana a las 8', 'cambio de planes: yoga mañana a las 8', 'estoy atrasado, agéndame yoga mañana a las 8', 'para adelantar, pon yoga mañana a las 8', 'me cambié de casa, yoga mañana a las 8', 'deja el miércoles yoga a las 8']) {
    const out = await send(message, make('create_event', 'Yoga', MAN, '20:00'))
    assert.deepEqual([out.calls, out.actions.map(show)], [1, [['add_event', 'Yoga', MAN, '8:00 PM']]], message)
  }
  // «Pasado mañana» no es «pasa».
  assert.deepEqual((await send('pasado mañana natación a las 8', make('create_event', 'Natación', JUE, '20:00'), { events: [{ ...events[1], date: MAN }] })).actions.map(show), [['add_event', 'Natación', JUE, '8:00 PM']])
  assert.deepEqual((await send('anota mandar el informe para mañana', make('create_task', 'Mandar el informe', MAN))).actions.map(({ type }) => type), ['add_task'])
})

test('una tarea que cambia de día no se repite, y la que ya se hizo se marca', async () => {
  assert.deepEqual((await send('el informe es para mañana', make('create_task', 'Mandar el informe', MAN))).actions.map(show), [['edit_task', 'inf', { date: MAN }]])
  for (const type of ['delete_task', 'edit_task']) assert.deepEqual((await send('ya compré el pan', { type, targetTaskId: 'pan', title: '' })).actions.map(show), [['complete_task', 'pan', true]], type)
})

test('lo que hay por hacer, sin hora, es una tarea; una cita sin hora la pregunta', async () => {
  for (const [message, title, label] of [['tengo que comprar leche', 'Comprar leche', 'Comprar leche'], ['mañana tengo que lavar el auto temprano', 'Lavar el auto', 'Lavar el auto temprano']]) for (const type of ['create_event', 'create_reminder']) {
    const out = await send(message, make(type, title, /mañana/.test(message) ? MAN : HOY))
    assert.deepEqual([out.all.map(({ type, task }) => [type, task?.label]), /\?/.test(out.reply)], [[['add_task', label]], false], `${message} · ${type}`)
  }
  for (const [message, title] of [['dentista el viernes', 'Dentista'], ['el viernes almuerzo con Nico', 'Almuerzo con Nico']]) assert.match((await send(message, make('create_event', title, VIE))).reply, /¿A qué hora/, message)
  // «De vuelta de la natación» sí dice cuándo.
  assert.deepEqual((await send('de vuelta de la natación paso a comprar pan', make('create_event', 'Pasar a comprar pan', JUE, '18:00'), { tasks: [] })).all.map(show), [['add_event', 'Pasar a comprar pan', JUE, '6:00 PM']])
})

test('el aviso de otra cosa no se pega a la actividad, y si la IA la olvidó se dice', async () => {
  for (const [message, rest] of [['yoga mañana a las 7 y recuérdame mandar la carta a las 9', 'recuérdame mandar la carta a las 9'], ['yoga mañana a las 7 y avísame de la pastilla a las 9', 'avísame de la pastilla a las 9'], ['yoga mañana a las 7, avísame a las 9 que tengo que llamar a Leo', 'avísame a las 9 que tengo que llamar a Leo']]) for (const sourceText of [message, 'yoga mañana a las 7']) {
    const out = await send(message, make('create_event', 'Yoga', MAN, '19:00', { sourceText }), { events: [], tasks: [] })
    assert.deepEqual([out.actions.map(({ event }) => [event.title, event.reminderOffsets || null]), out.follow_up_question], [[['Yoga', null]], `Me faltó esto: «${rest}». ¿Lo hago?`], message)
  }
  // El aviso de la misma sí queda en ella.
  for (const [message, offset] of [['yoga mañana a las 7, avísame a las 6 para salir', 60], ['yoga mañana a las 7, avísame del yoga a las 5', 120], ['yoga mañana a las 7, recuérdamelo a las 5', 120]]) assert.deepEqual((await send(message, make('create_event', 'Yoga', MAN, '19:00'), { events: [], tasks: [] })).actions.map(({ event }) => event.reminderOffsets), [[offset]], message)
  // Una sola pregunta, con sus palabras, y no «¿cuál era?».
  const two = await send('agenda yoga mañana a las 7 y dentista a las 9', make('create_event', 'Yoga', MAN, '19:00', { sourceText: 'agenda yoga mañana a las 7' }), { events: [], tasks: [] })
  assert.doesNotMatch(two.follow_up_question || '', /¿Cuál era[^?]*\?.*\?|\?.*¿Cuál era/)
})
