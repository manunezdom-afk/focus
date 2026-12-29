// Todos los avisos que se piden de una cosa: «media hora antes y a la hora», «también 10 minutos antes», «el aviso déjamelo a las 6». La IA
// escribe uno solo, y a la hora no sonaba nada. Y lo que Focus dice que va a sonar tiene que ser lo que suena. Todo es inventado.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { noticesFor, trueNotices } from '../api/_lib/noticesAsked.js'
import { alertsNote, asksAlerts, sanitizeAlerts } from '../api/_lib/alertsAsk.js'

const HOY = '2026-12-29', MAN = '2026-12-30', JUE = '2026-12-31', clientNow = Date.parse('2026-12-29T10:30:00-03:00') // martes
const context = { todayISO: HOY, tomorrow: MAN, currentTime24: '10:30', tz: 'America/Santiago' }
const ana = { id: 'ana', title: 'Reunión con Ana', time: '11:00 AM', endTime: '12:00 PM', date: JUE, section: 'focus' }, pill = { id: 'pas', title: 'Tomar la pastilla', time: '2:00 PM', date: HOY, section: 'evening', reminder: true }
const leo = { id: 'leo', title: 'Llamar a Leo', time: '6:00 PM', date: MAN, section: 'evening', reminder: true }, den = { id: 'den', title: 'Dentista', time: '4:00 PM', date: JUE, section: 'evening', reminderOffsets: [60] }
const edit = (event, rest = {}, sourceText) => ({ type: 'edit_event', targetEventId: event.id, title: '', ...rest, ...(sourceText ? { sourceText } : {}) }), make = (title, time, rest = {}, type = 'create_event') => ({ type, title, dateISO: MAN, time, durationMinutes: 0, category: 'otro', ...rest })
const said = lines => lines.map(([role, content], index) => ({ role, content, at: clientNow - (lines.length - index) * 40000 }))
const talk = (message, actions, { events = [ana, pill, leo, den], tasks = [], history = [], text = 'Listo.', ...extra } = {}) => ask(message, wirePlan(actions.map(action => wireAction({ sourceText: message, ...action })), { userConfirmationText: text, ...(actions.length ? {} : { mode: 'chat_only' }) }),
  { clientNow, events, tasks, history: said(history), repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 122, ...extra })
/** Lo que queda sonando, en corto: «ana 30,0», «Despertar 10,0 alarma». */
const rings = out => [...out.actions, ...out.proposed_actions].map(({ id, event, updates = {} }) => { const item = event || updates; return `${id || item.title} ${(item.reminderOffsets || ['—']).join(',')}${item.alarm ? ' alarma' : ''}` })
const check = async (rows, extra) => { for (const [message, actions, ...wanted] of rows) assert.deepEqual(rings(await talk(message, actions, extra)), wanted, message) }

test('«media hora antes y a la hora»: quedan los dos, escriba la IA el que escriba', async () => {
  await check([
    ['avísame media hora antes y a la hora de la reunión con Ana', [edit(ana, { reminderOffsetMinutes: 30 })], 'ana 30,0'], ['avísame media hora antes y a la hora de la reunión con Ana', [edit(ana, { reminderOffsetMinutes: 0 })], 'ana 30,0'],
    ['avísame de la reunión con Ana un día antes, una hora antes y a la hora misma', [edit(ana, { reminderOffsetMinutes: 60 })], 'ana 1440,60,0'], ['avísame de la reunión con Ana a la hora y 15 minutos antes', [edit(ana, { reminderOffsetMinutes: 15 })], 'ana 15,0'],
    ['la reunión con Ana déjala con aviso mañana, media hora antes y a la hora', [edit(ana, { reminderOffsetMinutes: 30 })], 'ana 1440,30,0'], ['avísame media hora antes y a las 11 de la reunión con Ana', [edit(ana, { reminderOffsetMinutes: 30 })], 'ana 30,0'],
    ['avísame de la reunión con Ana media hora antes y cuando empiece', [edit(ana, { reminderOffsetMinutes: 30 })], 'ana 30,0'], ['mañana almuerzo con Tomás a la 1, avísame media hora antes y a la hora del almuerzo', [make('Almuerzo con Tomás', '13:00', { reminderOffsetMinutes: 30 })], 'Almuerzo con Tomás 30,0'],
    ['mañana a las 6 de la tarde mandar el informe, con un aviso una hora antes y otro a la hora', [make('Mandar el informe', '18:00', { reminderOffsetMinutes: 60 })], 'Mandar el informe 60,0'],
    ['pasa la reunión con Ana a las 12 y avísame media hora antes y a la hora', [edit(ana, { time: '12:00', reminderOffsetMinutes: 30 })], 'ana 30,0'],
    // Pidió solo el de antes.
    ['avísame media hora antes de la hora de la reunión con Ana', [edit(ana, { reminderOffsetMinutes: 30 })], 'ana 30'], ['de la reunión con Ana no me avises a la hora, solo media hora antes', [edit(ana, { reminderOffsetMinutes: 30 })], 'ana 30'],
    ['de la reunión con Ana avísame media hora antes nomás', [edit(ana, { reminderOffsetMinutes: 30 })], 'ana 30'], ['recuérdame la reunión con Ana del jueves a las 11, 30 minutos antes', [edit(ana, { reminderOffsetMinutes: 30 })], 'ana 30'],
  ])
  assert.deepEqual(noticesFor({ reminderOffsetMinutes: 30 }, 'avísame media hora antes de la reunión con Ana y a la hora de almuerzo llama a Leo', ana, context), [30])
  assert.deepEqual(noticesFor({ reminderOffsetMinutes: 30 }, 'muévela al jueves a la misma hora y avísame media hora antes', ana, context), [30])
})

test('con alarma suena a su hora, y se dice que suena igual las dos veces', async () => {
  const wake = await talk('despiértame mañana a las 7 y avísame 10 minutos antes', [make('Despertar', '07:00', { alert: 'alarm', reminderOffsetMinutes: 10 }, 'create_reminder')], { text: 'Listo, a las 6:50 te llega un aviso normal y a las 7 suena la alarma.' })
  assert.deepEqual(rings(wake), ['Despertar 10,0 alarma'])
  assert.equal(wake.follow_up_question, 'Suena igual las dos veces, a las 06:50 y a las 07:00: Focus todavía no puede dejar una como alarma y otra como aviso.')
  await check([['avísame de la pastilla de las 2 media hora antes y a la hora, que suene como alarma la de la hora', [edit(pill, { reminderOffsetMinutes: 30, alert: 'alarm' })], 'pas 30,0 alarma'],
    ['que la pastilla suene como alarma media hora antes', [edit(pill, { reminderOffsetMinutes: 30, alert: 'alarm' })], 'pas 30 alarma'], ['mañana a las 11 tengo vuelo, despiértame 3 horas antes', [make('Vuelo', '11:00', { alert: 'alarm', reminderOffsetMinutes: 180 })], 'Vuelo 180 alarma']])
})

test('la misma cosa anotada dos veces, una por aviso, es una sola con sus dos avisos', async () => {
  const message = 'mañana a las 6 de la tarde mandar el informe, avísame media hora antes y a la hora misma', two = (first, second) => [message, [first, second], 'Mandar el informe 30,0'], name = 'Mandar el informe'
  await check([two(make(name, '17:30'), make(name, '18:00')), two(make(name, '18:00', { reminderOffsetMinutes: 30 }), make(name, '18:00', { alert: 'notification' }, 'create_reminder')), two(make(name, '18:00'), make(name, '17:30', { alert: 'notification' }, 'create_reminder')),
    ['mañana a las 6 de la tarde mandar el informe, avísame media hora antes', [make(name, '18:00'), make(name, '17:30', { alert: 'notification' }, 'create_reminder')], 'Mandar el informe 30']])
})

test('«también» suma al que ya tenía, y «avísame también de la reunión» no', async () => {
  await check([['avísame también 10 minutos antes de llamar a Leo', [edit(leo, { reminderOffsetMinutes: 10 })], 'leo 10,0'], ['ponle otro aviso a llamar a Leo, 10 minutos antes', [edit(leo, { reminderOffsetMinutes: 10 })], 'leo 10,0'],
    ['de la reunión con Ana avísame también una hora antes', [edit(ana, { reminderOffsetMinutes: 60 })], 'ana 60,10,0'], ['del dentista avísame también a la hora', [edit(den, { reminderOffsetMinutes: 0 })], 'den 60,0'],
    ['avísame también de la reunión con Ana media hora antes', [edit(ana, { reminderOffsetMinutes: 30 })], 'ana 30'], ['avísame 10 minutos antes de llamar a Leo', [edit(leo, { reminderOffsetMinutes: 10 })], 'leo 10'],
    // También para eso, no uno más.
    ['para llamar a Leo también me avisas diez minutos antes', [edit(leo, { reminderOffsetMinutes: 10 })], 'leo 10'],
    ['avísame de la reunión con Ana el miércoles a las 6 de la tarde y también 30 minutos antes', [edit(ana, { reminderOffsetMinutes: 30 })], 'ana 1020,30']])
})

test('un aviso de antes que nadie pidió no se guarda: a las 7 es a las 7', async () => {
  await check([['despiértame mañana a las 7', [make('Despertar', '07:00', { alert: 'alarm', reminderOffsetMinutes: 10 }, 'create_reminder')], 'Despertar 0 alarma'], ['mañana a las 6 de la tarde mandar el informe', [make('Mandar el informe', '18:00', { reminderOffsetMinutes: 30 })], 'Mandar el informe —']])
  // Lo había pedido antes, o Focus sabe que lo prefiere así.
  const row = ['mañana a las 6 de la tarde mandar el informe', [make('Mandar el informe', '18:00', { reminderOffsetMinutes: 30 })], 'Mandar el informe 30']
  await check([row], { history: [['user', 'siempre avísame media hora antes'], ['assistant', 'Dale, así lo haré.']] })
})

test('«mañana me avisas a las 3»: el día dicho antes es del aviso', async () => {
  const meeting = { id: 'cur', title: 'Reunión de curso', time: '4:00 PM', date: MAN, section: 'evening', reminderOffsets: [60] }, call = { id: 'mam', title: 'Llamar a la abuela', time: '5:00 PM', date: HOY, section: 'evening', reminder: true }
  const out = await talk('ya, perfecto entonces: a las 5 llamar a la abuela y mañana me avisas a las 3', [edit(call, { time: '17:00', reminderOffsetMinutes: 0 }, 'a las 5 llamar a la abuela')], { events: [meeting, call], history: [['user', 'la reunión de curso avísame una hora antes'], ['assistant', 'Actualicé «Reunión de curso».']] })
  assert.ok(!rings(out).some(ring => /mam (?!0$)/.test(ring)), JSON.stringify(rings(out)))
})

test('«el aviso déjamelo a las 6, no a las 5 y media»: queda ese solo', async () => {
  const plants = { id: 'pla', title: 'Regar las plantas', time: '6:00 PM', date: HOY, section: 'evening' }, history = [['user', 'la tarea de regar las plantas también para hoy a las 6'], ['assistant', 'Actualicé «Regar las plantas».'], ['assistant', 'Te aviso a las 17:50 y a las 18:00.']]
  const out = await talk('ya, pero el aviso déjamelo a las 6, no a las 5 y media', [], { events: [plants], history, text: 'El aviso de «Regar las plantas» quedó para hoy a las 18:00.' })
  assert.deepEqual(rings(out), ['pla 0'])
  // Una tarea con el mismo nombre avisa con su actividad, no media hora antes.
  const task = { id: 't', label: 'Regar las plantas', date: HOY, done: false, priority: 'Media' }
  assert.equal((await talk('la tarea de regar las plantas déjala para hoy a las 6 y recuérdame', [{ type: 'edit_task', targetTaskId: 't', title: '', dateISO: HOY, time: '18:00' }], { events: [plants], tasks: [task] })).follow_up_question, 'Te aviso a las 17:50 y a las 18:00.')
  assert.equal((await talk('la tarea de regar las plantas déjala para hoy a las 6 y recuérdame', [{ type: 'edit_task', targetTaskId: 't', title: '', dateISO: HOY, time: '18:00' }], { events: [], tasks: [task] })).follow_up_question, 'Te aviso a las 17:30.')
})

test('lo que Focus dice que suena es lo que suena', async () => {
  const report = { id: 'inf', title: 'Mandar el informe', time: '6:00 PM', date: MAN, section: 'evening', reminderOffsets: [30] }, events = [report, ana, pill], alerts = { on: true, standard: [10, 0], isKnown: true, none: [], reminders: ['pas'], outside: [] }
  const tells = (text, message = '') => trueNotices(text, { message, events, alerts, context })
  for (const text of ['«Mandar el informe» te avisa a las 17:30.', 'Te aviso hoy a las 14:00: «Tomar la pastilla».', 'No te aviso a las 18:00: el informe suena solo a las 17:30.', 'El de las 13:30 ya pasó, pero suena a las 14:00.', '¿Te aviso a las 18:00?', 'La reunión con Ana es el jueves a las 11:00.']) assert.deepEqual(tells(text), { text, edit: null }, text)
  assert.equal(tells('Sí, «Mandar el informe» te avisará a las 17:30 y a las 18:00.', '¿cuándo me avisa lo del informe?').text, '«Mandar el informe» te avisa mañana a las 17:30.')
  // Esas horas las dijo la persona: se dejan puestas en vez de desdecirse.
  const out = await talk('ya y la del informe me avisa a las 5 y media y a las 6 cierto?', [], { events, text: 'Sí, «Mandar el informe» te avisará mañana a las 17:30 y a las 18:00.' })
  assert.deepEqual(rings(out), ['inf 30,0']); assert.match(out.follow_up_question, /17:30 y a las 18:00/)
  assert.equal(asksAlerts('la del informe me avisa a las 5 y media y a las 6 cierto?'), true); assert.equal(asksAlerts('avísame a las 5 y media'), false)
  const body = { message: 'la del informe me avisa a las 5 y media y a las 6 cierto?', history: [], events, tasks: [], alerts: sanitizeAlerts({ events, clientNow }) }
  assert.match(alertsNote(body.message, body, context), /17:30.*Quiere confirmar/)
})

test('el mismo aviso para varios días, o para todo lo de un día', async () => {
  const course = ['04', '05', '06', '07', '08'].map(day => ({ id: `c${day}`, title: 'Curso de excel', date: `2027-01-${day}`, time: '10:00 AM', section: 'focus' })), every = offsets => course.map(event => `${event.id} ${offsets}`)
  await check([['el curso del 4 al 8 avísame una hora antes', [edit(course[0], { reminderOffsetMinutes: 60 })], ...every('60')], ['para todo el curso avísame una hora antes y a la hora', [edit(course[0], { reminderOffsetMinutes: 60 })], ...every('60,0')]], { events: course })
  await check([['avísame media hora antes de todo lo del jueves', [edit(ana, { reminderOffsetMinutes: 30 })], 'ana 30', 'den 30']])
})

test('«con los avisos que te dije» son los que pidió antes', async () => {
  const half = { id: 'a', title: 'Mandar el informe', time: '5:30 PM', date: MAN, section: 'evening' }, six = { ...half, id: 'b', time: '6:00 PM' }
  const out = await talk('era una sola nomás, bórrame la de las 5 y media y déjame la de las 6 con los avisos que te dije', [{ type: 'delete_event', targetEventId: 'a', title: '', sourceText: 'bórrame la de las 5 y media' }, edit(six, { reminderOffsetMinutes: 30 }, 'déjame la de las 6 con los avisos que te dije')],
    { events: [half, six], history: [['user', 'mañana a las 6 mandar el informe, avísame media hora antes y a la hora'], ['assistant', 'Listo. Te dejé 2 eventos.\n• Mandar el informe — mañana 17:30\n• Mandar el informe — mañana 18:00']] })
  assert.deepEqual([...out.actions, ...out.proposed_actions].map(({ type, id, updates }) => [type, id, updates?.reminderOffsets]), [['delete_event', 'a', undefined], ['edit_event', 'b', [30, 0]]])
})
