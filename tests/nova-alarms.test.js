// «Despiértame a las 9» pone una alarma, no un aviso que no despierta a nadie.
import test from 'node:test'
import assert from 'node:assert/strict'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { ask, days, events } from './helpers/novaPerfect.js'
import { buildNovaSystemPrompt } from '../api/_lib/novaPrompt.js'

const create = (title, dateISO, time, sourceText, extra) => wireAction({ type: 'create_reminder', title, dateISO, time, sourceText, alert: 'alarm', ...extra })
const change = (id, sourceText, extra) => wireAction({ type: 'edit_event', targetEventId: id, title: '', sourceText, ...extra })
const done = async (message, plan, extra) => {
  const out = await ask(message, plan, extra)
  assert.equal(out.calls, 1, `${message}: ${JSON.stringify(out)}`)
  assert.equal(out.mode, 'chat_with_action', `${message}: ${JSON.stringify(out)}`)
  return out.actions
}

test('pedir que lo despierten pone una alarma a la hora', async () => {
  for (const [message, time, title] of [['despiértame a las 9', '09:00', 'Despertar'], ['quiero despertarme a las 9 AM', '09:00', 'Despertar'],
    ['quiero levantarme mañana a las 6:30', '06:30', 'Despertar'], ['no me puedo quedar dormido mañana, a las 6', '06:00', 'Despertar'], ['ponme una alarma mañana a las 4:30', '04:30', 'Alarma']]) {
    const [action] = await done(message, wirePlan([create(title, days.mañana, time, message)]))
    assert.equal(action.type, 'add_event')
    assert.equal(action.event.alarm, true, message)
    assert.deepEqual(action.event.reminderOffsets, [0], message)
    assert.equal(action.event.icon, 'alarm', message)
    assert.equal(action.event.date, days.mañana)
    assert.match(action.event.time, time === '04:30' ? /^4:30 AM$/ : /AM$/, message)
  }
})
test('varias alarmas en un mensaje, y la que se repite', async () => {
  const several = 'ponme alarmas mañana a las 7, a las 7:10 y a las 7:20'
  const actions = await done(several, wirePlan(['07:00', '07:10', '07:20'].map((time, i) => create('Alarma', days.mañana, time, ['mañana a las 7', 'a las 7:10', 'a las 7:20'][i]))))
  assert.deepEqual(actions.map(action => [action.event.time, action.event.alarm]), [['7:00 AM', true], ['7:10 AM', true], ['7:20 AM', true]])
  const weekly = 'despiértame de lunes a viernes a las 7'
  const [series] = await done(weekly, wirePlan([create('Despertar', days.mañana, '07:00', weekly)]))
  assert.equal(series.type, 'add_recurring_event')
  assert.equal(series.event.alarm, true)
})
test('la próxima vez que den esas horas: hoy si aún no llegan, mañana si ya pasaron', async () => {
  const early = Date.parse('2026-12-22T09:10:00Z') // 06:10 en Santiago
  for (const [message, time, clientNow, date] of [['despiértame a las 9', '09:00', early, days.hoy], ['despiértame a las 9', '09:00', undefined, days.mañana],
    ['despiértame mañana a las 9', '09:00', early, days.mañana], ['despiértame de lunes a viernes a las 7', '07:00', early, days.hoy]]) {
    const [action] = await done(message, wirePlan([create('Despertar', /lunes/.test(message) ? days.lunes : days.mañana, time, message)]), clientNow ? { clientNow } : {})
    assert.equal(action.event.date, date, message)
  }
  const thread = [{ role: 'user', content: 'mañana tengo un vuelo a las 11' }, { role: 'assistant', content: 'Listo, Vuelo mañana a las 11:00.' }]
  const [flight] = await done('despiértame a las 9', wirePlan([create('Despertar', days.mañana, '09:00', 'despiértame a las 9')]), { clientNow: early, history: thread })
  assert.equal(flight.event.date, days.mañana)
})
const clock = time => Date.parse(`2026-12-22T${time}:00-03:00`)
const talk = (...lines) => lines.map((content, i) => ({ role: i % 2 ? 'assistant' : 'user', content }))
test('faltan cinco minutos: la alarma es para hoy, aunque la IA la ponga mañana', async () => {
  for (const [message, now, time, date, at, history] of [
    ['quiero una alarma a las 10:40', '10:35', '10:40', 'hoy', '10:40 AM'],
    ['ponme una alarma en la mañana a las 10:40', '10:35', '10:40', 'hoy', '10:40 AM'],
    ['ponme una alarma a las 10:40 de la mañana', '10:35', '10:40', 'hoy', '10:40 AM'],
    // Lo que se habló antes nombraba otros días y no tiene que ver con la alarma.
    ['despiértame a las 10:40', '10:35', '10:40', 'hoy', '10:40 AM', talk('qué tengo mañana', 'Mañana tienes «Gimnasio» a las 19:00.')],
    ['quiero una alarma para las 10:40', '10:35', '10:40', 'hoy', '10:40 AM', talk('quiero ir algún día a la playa', 'Te recomiendo el jueves 31.', 'acuérdame celebrar la Navidad a las 8', 'Listo.')],
    ['quiero una alarma para las 10:40', '10:35', '10:40', 'hoy', '10:40 AM', talk('mañana tengo gimnasio a las 7', 'Listo. Gimnasio mañana a las 07:00.')],
    // De noche, «10:40» es dentro de cinco minutos, no mañana en la mañana.
    ['quiero una alarma a las 10:40', '22:35', '10:40', 'hoy', '10:40 PM'],
    ['ponme una alarma a las 12', '23:20', '12:00', 'mañana', '12:00 AM'],
    ['voy a dormir siesta, despiértame a las 4', '15:30', '04:00', 'hoy', '4:00 PM'],
    // Y lo que sí es de mañana se queda en mañana.
    ['despiértame a las 10:40', '22:35', '10:40', 'mañana', '10:40 AM'],
    ['ponme una alarma a las 10:40 de la mañana', '22:35', '10:40', 'mañana', '10:40 AM'],
    ['ponme una alarma mañana a las 10:40', '10:35', '10:40', 'mañana', '10:40 AM'],
    ['ponme una alarma a las 7', '22:35', '07:00', 'mañana', '7:00 AM'],
    ['ponme una alarma a las 11', '10:35', '11:00', 'mañana', '11:00 AM', talk('mañana tengo reunión con Diego a las 12', 'Listo. Reunión con Diego mañana a las 12:00.')],
    ['a las 10:40', '10:35', '10:40', 'mañana', '10:40 AM', talk('despiértame mañana', '¿A qué hora quieres que te despierte mañana?')],
    ['sí', '06:10', '07:00', 'mañana', '7:00 AM', talk('no sé a qué hora levantarme mañana', '¿Te pongo una alarma mañana a las 07:00?')]
  ]) {
    const out = await ask(message, wirePlan([create(/despiért|levant|desp/.test(message) ? 'Despertar' : 'Alarma', days.mañana, time, message)]), { clientNow: clock(now), events: [], ...(history ? { history } : {}) })
    const made = [...(out.actions || []), ...(out.proposed_actions || [])]
    assert.deepEqual(made.map(({ event }) => [event.date, event.time, event.alarm]), [[days[date], at, true]], `${now} «${message}»: ${JSON.stringify(out).slice(0, 400)}`)
  }
})
test('la alarma de algo que ya está mañana se queda en mañana', async () => {
  const [action] = await done('ponme una alarma a las 9 para la clase de Teorías', wirePlan([create('Alarma', days.mañana, '09:00', 'ponme una alarma a las 9 para la clase de Teorías')]), { clientNow: clock('08:00') })
  assert.deepEqual([action.event.date, action.event.time], [days.mañana, '9:00 AM'])
})
test('una actividad con alarma conserva lo que dura y cuánto antes suena', async () => {
  const message = 'mañana reunión con Ana de 9 a 11, ponme una alarma 30 minutos antes'
  const [action] = await done(message, wirePlan([wireAction({ type: 'create_event', title: 'Reunión con Ana', dateISO: days.mañana, time: '09:00', durationMinutes: 120,
    category: 'reunion', reminderOffsetMinutes: 30, alert: 'alarm', sourceText: message })]))
  assert.equal(action.event.alarm, true)
  assert.deepEqual(action.event.reminderOffsets, [30])
  assert.equal(action.event.endTime, '11:00 AM')
  assert.notEqual(action.event.icon, 'alarm')
})
test('un recordatorio normal no se vuelve alarma', async () => {
  const message = 'recuérdame llamar al banco a las 6'
  const [action] = await done(message, wirePlan([create('Llamar al banco', days.hoy, '18:00', message, { alert: null })]))
  assert.equal('alarm' in action.event, false)
  assert.equal('reminderOffsets' in action.event, false)
})
test('poner, cambiar y quitar la alarma de algo que ya está', async () => {
  const saved = events.map(event => event.id === 'e-gym' ? { ...event, alarm: true, reminderOffsets: [0] } : event)
  const [put] = await done('ponle una alarma al dentista', wirePlan([change('e-dentista', 'ponle una alarma al dentista', { alert: 'alarm' })]))
  assert.deepEqual(put.updates, { alarm: true, reminderOffsets: [0] })
  const [kept] = await done('que el partido suene como alarma', wirePlan([change('e-partido', 'que el partido suene como alarma', { alert: 'alarm' })]),
    { events: events.map(event => event.id === 'e-partido' ? { ...event, reminderOffsets: [30, 0] } : event) })
  assert.deepEqual(kept.updates, { alarm: true, reminderOffsets: [30, 0] })
  const [moved] = await done('cambia la alarma del gimnasio a las 8 de la noche', wirePlan([change('e-gym', 'cambia la alarma del gimnasio a las 8 de la noche', { time: '20:00', alert: 'alarm' })]), { events: saved })
  assert.deepEqual(moved.updates, { time: '8:00 PM' })
  const [off] = await done('quítale la alarma al gimnasio', wirePlan([change('e-gym', 'quítale la alarma al gimnasio', { alert: 'notification' })]), { events: saved })
  assert.deepEqual(off.updates, { alarm: false, reminderOffsets: [0] })
})
test('quitar una alarma que es solo eso la borra, con confirmación', async () => {
  const saved = [...events, { id: 'e-despertar', title: 'Despertar', date: days.mañana, time: '9:00 AM', alarm: true, reminderOffsets: [0] }]
  const out = await ask('quita la alarma', wirePlan([change('e-despertar', 'quita la alarma', { alert: 'notification' })]), { events: saved, discussedEventIds: ['e-despertar'] })
  assert.equal(out.mode, 'proposal', JSON.stringify(out))
  assert.deepEqual(out.proposed_actions.map(action => [action.type, action.id]), [['delete_event', 'e-despertar']])
})
test('una actividad y «Despertar» a la misma hora son una sola alarma', async () => {
  const message = 'mañana entreno a las 6 am, ponme alarma'
  const train = wireAction({ type: 'create_event', title: 'Entrenar', dateISO: days.mañana, time: '06:00', category: 'salud', alert: 'alarm', sourceText: message })
  for (const plan of [[train, create('Despertar', days.mañana, '06:00', 'ponme alarma')], [create('Despertar', days.mañana, '06:00', 'ponme alarma'), train]]) {
    assert.deepEqual((await done(message, wirePlan(plan))).map(action => [action.event.title, action.event.alarm]), [['Entrenar', true]])
  }
})
test('«no me avises» y «no me pongas alarma» apagan el aviso de esa actividad', async () => {
  for (const message of ['no me avises del dentista', 'no me pongas alarma para el dentista']) {
    const [action] = await done(message, wirePlan([change('e-dentista', message, { alert: 'none' })]))
    assert.deepEqual(action.updates, { alarm: false, reminderOffsets: [] }, message)
  }
  const message = 'mañana tengo dentista a las 4, no me avises'
  const [created] = await done(message, wirePlan([wireAction({ type: 'create_event', title: 'Dentista', dateISO: days.mañana, time: '16:00', category: 'salud', alert: 'none', sourceText: 'mañana tengo dentista a las 4' })]))
  assert.deepEqual(created.event.reminderOffsets, [])
})
test('cambiar la hora no toca los avisos aunque la IA nombre el aviso de siempre', async () => {
  const [action] = await done('cambia el dentista a las 7', wirePlan([change('e-dentista', 'cambia el dentista a las 7', { time: '19:00', alert: 'notification' })]))
  assert.deepEqual(action.updates, { time: '7:00 PM' })
})
test('las reglas de alarma van solo a la app que sabe ponerlas', () => {
  assert.match(buildNovaSystemPrompt({ alarms: true }), /ALARMA \(alert\)/)
  assert.doesNotMatch(buildNovaSystemPrompt({}), /ALARMA \(alert\)/)
  assert.match(buildNovaSystemPrompt({}), /esta versión de la app solo avisa con notificaciones/)
})
