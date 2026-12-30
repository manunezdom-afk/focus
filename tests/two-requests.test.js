// Varios pedidos en un mensaje: el resultado es la suma de cada uno por separado, aunque la IA cite la frase entera para todos.
import test from 'node:test'
import assert from 'node:assert/strict'
import { doneElsewhere } from '../api/_lib/doneAsk.js'
import { ownParts } from '../api/_lib/ownPart.js'
import { ask, asUsual } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), HOY = '2026-12-29', MAN = '2026-12-30', JUE = '2026-12-31', VIE = '2027-01-01', SAB = '2027-01-02', DOM = '2027-01-03', LUN = '2027-01-04'
const events = [{ id: 'den', title: 'Dentista', date: '2027-01-05', time: '11:00 AM', section: 'focus' }, { id: 'ana', title: 'Reunión con Ana', date: MAN, time: '3:00 PM', endTime: '4:00 PM', section: 'focus' }, { id: 'cen', title: 'Cena con Pía', date: SAB, time: '8:30 PM', section: 'evening' }, { id: 'yog', title: 'Yoga', date: HOY, time: '7:00 PM', section: 'evening' }]
const tasks = [{ id: 'pan', label: 'Comprar pan', date: HOY, done: false, priority: 'Media' }, { id: 'inf', label: 'Mandar el informe', date: JUE, done: false, priority: 'Media' }]
const event = (id, rest) => ({ type: 'edit_event', targetEventId: id, title: '', ...rest }), task = (id, rest) => ({ type: 'edit_task', targetTaskId: id, title: '', ...rest }), done = id => ({ type: 'complete_task', targetTaskId: id, title: '', done: true }), drop = id => ({ type: 'delete_event', targetEventId: id, title: '' })
const make = (title, dateISO, time, rest = {}) => ({ type: 'create_event', title, dateISO, time, durationMinutes: 0, category: 'otro', ...rest }), remind = (title, dateISO, time) => make(title, dateISO, time, { type: 'create_reminder', alert: 'notification' }), todo = (title, dateISO = null) => ({ type: 'create_task', title, dateISO })
const send = (message, plan) => ask(message, wirePlan(plan.map(wireAction), { userConfirmationText: 'Listo.' }), { clientNow, events, tasks, history: [], repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 122 })
const plain = list => list.map(({ actionId, ...rest }) => JSON.stringify(asUsual(rest))).sort()

const phrases = [
  ['corre el yoga una hora', event('yog', { time: '20:00' })], ['no me avises del yoga', event('yog', { alert: 'none' })], ['yoga a las 8 mejor', event('yog', { time: '20:00' })], ['la reunión con Ana mejor a las 4 y media', event('ana', { time: '16:30' })], ['la reunión con Ana quedó para el jueves', event('ana', { dateISO: JUE })],
  ['la reunión con Ana termina a las 5', event('ana', { durationMinutes: 120 })], ['posterga el dentista una semana', event('den', { dateISO: '2027-01-12' })], ['reagenda el dentista para la próxima semana, el jueves a las 9', event('den', { dateISO: '2027-01-07', time: '09:00' })], ['recuérdame el dentista un día antes', event('den', { reminderOffsetMinutes: 1440 })],
  ['avísame una hora antes de la cena con Pía', event('cen', { reminderOffsetMinutes: 60 })], ['la cena con Pía se corrió para el domingo a las 9', event('cen', { dateISO: DOM, time: '21:00' })], ['la cena con Pía es también con Leo', event('cen', { title: 'Cena con Pía y Leo' })],
  ['ya compré el pan', done('pan')], ['lo del pan pásalo a mañana', task('pan', { dateISO: MAN })], ['mandé el informe', done('inf')], ['el informe a las 5', task('inf', { dateISO: JUE, time: '17:00' })],
  ['mañana a las 9 médico', make('Médico', MAN, '09:00')], ['almuerzo con Leo el domingo a la 1 y media', make('Almuerzo con Leo', DOM, '13:30')], ['en dos semanas más tengo control a las 10', make('Control', '2027-01-12', '10:00')], ['taller el 9 de 10 a 13', make('Taller', '2027-01-09', '10:00', { durationMinutes: 180 })],
  ['recuérdame a las 6 llamar a mi hermana', remind('Llamar a mi hermana', HOY, '18:00')], ['recuérdame mañana regar las plantas a las 6', remind('Regar las plantas', MAN, '18:00')], ['tengo que pagar la luz el viernes', todo('Pagar la luz', VIE)], ['que no se me olvide el regalo de Tomás', todo('Regalo de Tomás')],
]
const alone = Promise.all(phrases.map(async ([message, action]) => { const out = await send(message, [{ ...action, sourceText: message }]); assert.deepEqual([out.calls, out.actions.length], [1, 1], message); return plain(out.actions) }))
const itemOf = action => action.targetEventId || action.targetTaskId || action.title

test('dos pedidos en una frase, unidos como sea, quedan como cada uno por separado', async () => {
  const each = await alone, joints = [' y ', ', ', '. ', ' pero ', ', pero ', ' y también ', '\n']
  let turn = 0
  for (const [i, [first, a]] of phrases.entries()) for (const [j, [second, b]] of phrases.entries()) {
    if (itemOf(a) === itemOf(b)) continue
    const message = `${first}${joints[turn++ % joints.length]}${second}`
    for (const whole of [false, true]) {
      const out = await send(message, [{ ...a, sourceText: whole ? message : first }, { ...b, sourceText: whole ? message : second }])
      assert.deepEqual([out.calls, plain(out.actions), out.proposed_actions.length], [1, [...each[i], ...each[j]].sort(), 0], `${message}${whole ? ' · con la frase entera' : ''}`)
    }
  }
})

const show = action => { const body = action.updates || action.event || action.task || {}; return action.type.startsWith('delete') ? `-${action.id}` : action.type === 'complete_task' ? `✓${action.id}` : `${action.id || `+${body.title || body.label}`}${body.date ? ` ${body.date}` : ''}${body.time ? ` ${body.time}` : ''}${body.reminderOffsets ? ` [${body.reminderOffsets}]` : ''}` }
test('lo que comparten dos pedidos (el verbo, el día, el aviso) vale para los dos, y lo de uno no pasa al otro', async () => {
  for (const [message, plan, want] of [
    ['mueve el yoga a las 8, la cena con Pía a las 9 y el dentista a las 10', [['mueve el yoga a las 8', event('yog', { time: '20:00' })], ['la cena con Pía a las 9', event('cen', { time: '21:00' })], ['el dentista a las 10', event('den', { time: '10:00' })]], ['yog 8:00 PM', 'cen 9:00 PM', 'den 10:00 AM']],
    ['cancela el yoga y la cena con Pía', [['cancela el yoga', drop('yog')], ['la cena con Pía', drop('cen')]], ['-yog', '-cen']],
    ['recuérdame el dentista un día antes y la cena con Pía una hora antes', [['recuérdame el dentista un día antes', event('den', { reminderOffsetMinutes: 1440 })], ['la cena con Pía una hora antes', event('cen', { reminderOffsetMinutes: 60 })]], ['den [1440]', 'cen [60]']],
    ['avísame una hora antes del dentista y de la cena con Pía', [['avísame una hora antes del dentista', event('den', { reminderOffsetMinutes: 60 })], ['de la cena con Pía', event('cen', { reminderOffsetMinutes: 60 })]], ['den [60]', 'cen [60]']],
    ['avísame mañana a las 9 del dentista y el sábado a las 6 de la cena con Pía', [['avísame mañana a las 9 del dentista', event('den', { reminderOffsetMinutes: 8760 })], ['el sábado a las 6 de la cena con Pía', event('cen', { reminderOffsetMinutes: 150 })]], ['den [8760]', 'cen [150]']],
    ['pasa el yoga y la cena con Pía al domingo', [['pasa el yoga', event('yog', { dateISO: DOM })], ['la cena con Pía al domingo', event('cen', { dateISO: DOM })]], [`yog ${DOM}`, `cen ${DOM}`]],
    ['el pan y el informe para mañana', [['el pan', task('pan', { dateISO: MAN })], ['el informe para mañana', task('inf', { dateISO: MAN })]], [`pan ${MAN}`, `inf ${MAN}`]],
    ['ya compré el pan y mandé el informe', [['ya compré el pan', done('pan')], ['mandé el informe', done('inf')]], ['✓pan', '✓inf']],
    ['mañana médico a las 9, almuerzo con Leo a la 1 y oculista a las 5', [['mañana médico a las 9', make('Médico', MAN, '09:00')], ['almuerzo con Leo a la 1', make('Almuerzo con Leo', MAN, '13:00')], ['oculista a las 5', make('Oculista', MAN, '17:00')]], [`+Médico ${MAN} 9:00 AM`, `+Almuerzo con Leo ${MAN} 1:00 PM`, `+Oculista ${MAN} 5:00 PM`]],
    ['el lunes reunión con Fran a las 10 y el jueves con Nico a las 11', [['el lunes reunión con Fran a las 10', make('Reunión con Fran', LUN, '10:00')], ['el jueves con Nico a las 11', make('Reunión con Nico', JUE, '11:00')]], [`+Reunión con Fran ${LUN} 10:00 AM`, `+Reunión con Nico ${JUE} 11:00 AM`]],
    ['no me avises del yoga ni de la cena con Pía', [['no me avises del yoga', event('yog', { alert: 'none' })], ['ni de la cena con Pía', event('cen', { alert: 'none' })]], ['yog []', 'cen []']],
    ['la reunión con Ana queda igual y mueve el yoga a las 8', [['mueve el yoga a las 8', event('yog', { time: '20:00' })]], ['yog 8:00 PM']],
    ['el dentista no lo muevas, solo la cena con Pía al domingo', [['solo la cena con Pía al domingo', event('cen', { dateISO: DOM })]], [`cen ${DOM}`]],
  ]) for (const whole of [false, true]) {
    const out = await send(message, plan.map(([quote, action]) => ({ ...action, sourceText: whole ? message : quote })))
    assert.deepEqual([out.calls, [...out.actions, ...out.proposed_actions].map(show)], [1, want], `${message}${whole ? ' · con la frase entera' : ''}`)
  }
})

test('cada cosa queda con su trozo de la frase, y si no se ve claro la cita no se toca', () => {
  const parts = (message, ...items) => ownParts(items.map(([title, time = null, dateISO = null]) => ({ type: 'create_event', title, time, dateISO, sourceText: message })), message, { today: HOY, nameOf: action => action.title, namesDay: (text, date) => date === MAN && /mañana/.test(text) }).map(action => action.sourceText)
  assert.deepEqual(parts('mueve el yoga a las 8 y la cena con Pía a las 9', ['Yoga', '20:00'], ['Cena con Pía', '21:00']), ['mueve el yoga a las 8', 'la cena con Pía a las 9'])
  assert.deepEqual(parts('Taller a las 8 y media, el jueves a las 5, Oculista', ['Taller', '20:30'], ['Oculista', '17:00']), ['Taller a las 8 y media', 'el jueves a las 5, Oculista'])
  assert.deepEqual(parts('la cena con Pía es también con Leo y almuerzo con Leo a la 1', ['Cena con Pía'], ['Almuerzo con Leo', '13:00']), ['la cena con Pía es también con Leo', 'almuerzo con Leo a la 1'])
  // El día va antes y es de las dos.
  assert.deepEqual(parts('mañana médico a las 9 y almuerzo a la 1', ['Médico', '09:00', MAN], ['Almuerzo', '13:00', MAN]), ['mañana médico a las 9', 'almuerzo a la 1'])
  for (const [message, ...items] of [['yoga con Ana a las 8', ['Yoga', '20:00'], ['Ana', '20:00']], ['estudiar química y biología mañana a las 5', ['Estudiar química', '17:00', MAN], ['Estudiar física', '17:00', MAN]], ['el yoga a las 8 y la cena a las 9, y el yoga también el jueves', ['Yoga', '20:00'], ['Cena', '21:00']]])
    assert.deepEqual(parts(message, ...items)[0], message)
  const long = 'el yoga y la cena, '.repeat(700), started = performance.now()
  parts(long, ...Array.from({ length: 30 }, (_, i) => [`${['Yoga', 'Cena', 'Taller'][i % 3]} ${i}`, '20:00', MAN]))
  assert.ok(performance.now() - started < 1000)
})

test('«No me avises del yoga y ya compré el pan»: lo hecho es el pan', () => {
  for (const [message, title, others, want] of [['no me avises del yoga y ya compré el pan', 'Yoga', ['Comprar pan'], true], ['ya compré el pan, y no me avises más del yoga', 'Yoga', ['Comprar pan'], true], ['ya fui a yoga, no me avises más', 'Yoga', ['Comprar pan'], false], ['ya regué las plantas y lo del banco listo', 'Llamar al banco', ['Regar las plantas'], false], ['ya fui a yoga y compré el pan', 'Yoga', ['Comprar pan'], false]])
    assert.equal(doneElsewhere(message, title, others), want, message)
})

test('el aviso que quedó puesto no se cuenta como algo que faltó, y lo que falta de verdad sí', async () => {
  // La IA cita solo «yoga mañana a las 7», y el aviso va dentro del yoga.
  const yoga = (message, more = {}) => ask(message, wirePlan([wireAction({ ...make('Yoga', MAN, '19:00'), sourceText: 'yoga mañana a las 7', ...more })], { mode: 'chat_with_action' }), { clientNow, events: [], tasks: [], history: [], repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 124 })
  for (const why of ['para salir', 'para alcanzar a llegar', 'para prepararme', 'para llevar la toalla', 'por si acaso', '']) for (const [how, more] of [['avísame a las 6', { reminderOffsetMinutes: 60 }], ['avísame media hora antes', { reminderOffsetMinutes: 30 }], ['ponme alarma a las 6', { reminderOffsetMinutes: 60, alert: 'alarm' }]]) {
    const message = `yoga mañana a las 7 y ${how} ${why}`.trim(), out = await yoga(message, more)
    assert.deepEqual([out.calls, out.actions.map(({ event }) => [event.title, event.time, event.reminderOffsets]), out.follow_up_question || ''], [1, [['Yoga', '7:00 PM', [more.reminderOffsetMinutes]]], ''], message)
  }
  for (const missing of ['recuérdame a las 6 comprar pan', 'avísame a las 6 para llamar a Leo', 'ponme alarma a las 6 de la mañana', 'anota comprar pan']) {
    const out = await yoga(`yoga mañana a las 7 y ${missing}`, { reminderOffsetMinutes: 60 })
    assert.match(out.follow_up_question || '', /falt/, missing)
  }
})
