// Lo que Focus cuenta es lo que va en la tarjeta, se estudia antes de la prueba y «uno tras otro» se cuenta en el servidor. Los
// planes son los que devolvió la IA; las personas y las agendas son inventadas.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { comesAfter, testsKnown, testsNote } from '../api/_lib/beforeTest.js'
import { rightEnds, tellsElse } from '../api/_lib/planText.js'
import { inARow } from '../api/_lib/inARow.js'
import { alertsNote, alreadyAlerts, anyBefore, besidesNotice } from '../api/_lib/alertsAsk.js'
import { hourLater } from '../api/_lib/hourLater.js'
import { thisOne } from '../api/_lib/weekSaid.js'

const HOY = '2026-12-29', MIE = '2026-12-30', JUE = '2026-12-31', VIE = '2027-01-01', SAB = '2027-01-02', DOM = '2027-01-03', LUN = '2027-01-04', MAR = '2027-01-05', MIE6 = '2027-01-06'
const at = hour => Date.parse(`${HOY}T${hour}:00-03:00`), context = { todayISO: HOY, tomorrow: MIE, dayAfter: JUE, currentTime24: '09:15' }, alerts = { on: true, denied: false, standard: [10, 0], none: [], outside: [], reminders: [], isKnown: true }
const act = (type, sourceText, rest = {}) => wireAction({ type, title: '', targetEventId: null, targetTaskId: null, sourceText, ...rest })
const talk = (message, actions, { hour = '09:15', text = '', mode, question, history = [], events = [], tasks = [], ...extra } = {}) => ask(message,
  actions.some(Array.isArray) ? actions.map(plan => wirePlan(plan, { userConfirmationText: text, ...(mode ? { mode } : {}) })) : wirePlan(actions, { userConfirmationText: text, ...(mode ? { mode } : {}), ...(question ? { needsClarification: true, clarificationQuestion: question } : {}) }),
  { clientNow: at(hour), events, tasks, history: history.map(([role, content], index) => ({ role, content, at: at(hour) - (history.length - index) * 40000 })), repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0], none: [] }, iosBuild: 122, ...extra })
const all = out => [...out.actions, ...out.proposed_actions], told = out => [out.reply, out.follow_up_question].filter(Boolean).join(' ')
const U = content => ({ role: 'user', content }), F = content => ({ role: 'assistant', content })

test('cuándo es cada prueba sale de lo que contó o de su agenda', () => {
  const known = (message, history = [], events = []) => testsKnown({ message, history, events }, context).map(({ name, date, time }) => `${name} ${date} ${time}`).join(' | ')
  assert.equal(known('historia es el lunes 4 a las 9 y química el miércoles 6 a las 11, una hora y media cada una', [U('necesito un plan para estudiar historia y química'), F('¿Para qué fecha necesitas historia y química?')]), `historia ${LUN} 540 | quimica ${MIE6} 660`)
  assert.equal(known('tengo tres pruebas en enero: biología el martes 12 a las 10, historia el jueves 14 a las 8 y media y física el lunes 18 a las 11'), 'biologia 2027-01-12 600 | historia 2027-01-14 510 | fisica 2027-01-18 660')
  assert.equal(known('mañana a las 3 tengo la prueba de química'), `quimica ${MIE} 900`)
  assert.equal(known('el examen de anatomía es el 14 de febrero'), 'anatomia 2027-02-14 null')
  assert.equal(known('ponme bloques para estudiar', [], [{ id: 'e1', title: 'Prueba de física', date: MAR, time: '9:00 AM' }]), `fisica ${MAR} 540`)
  // Estudiar un día no es la prueba, ni lo es otra cosa con día y hora.
  for (const text of ['quiero estudiar inglés el lunes a las 5', 'mañana almuerzo con Ana y el jueves dentista a las 4', 'el lunes tengo reunión a las 9 y quiero repasar física el martes', 'hoy fui al control de la niña y mañana estudio con Pía']) assert.equal(known(text), '', text)
  const tests = testsKnown({ message: 'la prueba de historia es el lunes 4 a las 9', history: [], events: [] }, context), late = (title, date, time) => !!comesAfter({ title, date, time, duration: 90 }, tests)
  assert.deepEqual([late('Estudiar historia', LUN, '13:00'), late('Repasar historia', MAR, '13:00'), late('Estudiar historia', DOM, '13:00'), late('Estudiar química', MAR, '13:00'), late('Yoga', MAR, '13:00')], [true, true, false, false, false])
  assert.match(testsNote(tests), /historia, lunes 2027-01-04 09:00/); assert.equal(testsNote([]), '')
})

const exams = 'historia es el lunes 4 a las 9 y química el miércoles 6 a las 11, una hora y media cada una estaría bien'
const studying = [['user', 'necesito armar un plan para estudiar historia y química, en las mañanas no puedo'], ['assistant', '¿Para qué fecha necesitas tener listas historia y química?']]
const study = (title, dateISO, time = '15:00') => act('create_event', exams, { title, dateISO, time, durationMinutes: 90, category: 'estudio' })

test('un plan para estudiar no deja nada para después de la prueba', async () => {
  const late = [study('Estudiar historia', LUN), study('Estudiar química', MIE6)], good = [study('Estudiar historia', DOM), study('Estudiar química', MAR)]
  const out = await talk(exams, [late, good], { mode: 'proposal', history: studying })
  assert.equal(out.calls, 2); assert.deepEqual(out.proposed_actions.map(({ event }) => event.date), [DOM, MAR])
  // Si insiste en uno, ese no va y los demás sí.
  const most = await talk(exams, [...good, study('Estudiar historia', LUN)], { mode: 'proposal', history: studying })
  assert.deepEqual(most.proposed_actions.map(({ event }) => event.date), [DOM, MAR])
})

test('si cuenta bloques que no van en la tarjeta, se piensa otra vez', async () => {
  const only = [act('create_event', 'historia es el lunes 4 a las 9', { title: 'Prueba de historia', dateISO: LUN, time: '09:00' }), act('create_event', 'química el miércoles 6 a las 11', { title: 'Prueba de química', dateISO: MIE6, time: '11:00' })]
  const text = 'Te propongo estudiar historia el domingo 3 a las 16:00 y química el martes 5 a las 16:00. ¿Te lo agendo así?'
  const out = await talk(exams, [only, [...only, study('Estudiar historia', DOM, '16:00'), study('Estudiar química', MAR, '16:00')]], { mode: 'proposal', text, history: studying })
  assert.equal(out.calls, 2); assert.equal(out.proposed_actions.length, 4); assert.match(told(out), /domingo 3 a las 16:00/)
  // Y si vuelve igual, no se cuenta lo que no está.
  const same = await talk(exams, only, { mode: 'proposal', text, history: studying })
  assert.equal(same.proposed_actions.length, 2); assert.doesNotMatch(told(same), /16:00/)
})

const cuts = [['c1', 'Corte Pía', '10:00 AM', '10:40 AM'], ['c2', 'Corte Tomás', '10:40 AM', '11:20 AM'], ['c3', 'Corte y barba Fran', '12:00 PM', '12:40 PM'], ['c4', 'Corte Nico', '4:00 PM', '4:40 PM']].map(([id, title, time, endTime]) => ({ id, title, date: HOY, time, endTime }))
const move = (id, time, endTime) => ({ type: 'edit_event', id, updates: { time, ...(endTime ? { endTime } : {}) } }), gone = id => ({ type: 'delete_event', id })
const chain = [gone('c1'), move('c2', '10:00 AM'), move('c3', '10:40 AM', '11:20 AM'), move('c4', '11:20 AM', '12:00 PM')]

test('lo que cuenta de cada cosa es la hora que tiene en la tarjeta', () => {
  const else1 = (actions, text) => !!tellsElse(text, { events: cuts, actions, said: 'historia es el lunes 4 a las 9', context }), add = (title, date, time) => ({ type: 'add_event', event: { title, date, time } })
  assert.equal(else1(chain, 'Quedan seguidos: Tomás 10:00, Fran 10:40 y Nico 11:20. Terminas a las 12:00.'), false)
  assert.equal(else1([...chain.slice(0, 3), move('c4', '1:20 PM')], 'Tomás 10:00–10:40, Fran 10:40–11:20 y Nico 11:20–12:00.'), true)
  assert.equal(else1(chain.slice(0, 2), 'Puedo dejarlos seguidos: Tomás 10:00–10:40, Fran 10:40–11:20 y Nico 11:20–12:00.'), true)
  assert.equal(else1(chain.slice(0, 2), 'Muevo a Tomás de las 10:40 a las 10:00. Fran sigue a las 12:00 y Nico a las 16:00.'), false)
  assert.equal(else1([add('Estudiar', VIE, '3:00 PM'), add('Estudiar', SAB, '3:00 PM')], 'Estudias el viernes 1, sábado 2 y domingo 3 a las 15:00.'), true)
  // Lo que borra, lo que dijo la persona, un rato libre y otra opción no son inventos.
  for (const text of ['Preparé la propuesta para borrar «Corte Nico» de hoy a las 16:00.', 'La prueba es el lunes 4 a las 9:00.', 'El jueves tienes libre desde las 18:00.', 'Si prefieres, podría ser el viernes a las 18:00.']) assert.equal(else1([gone('c4')], text), false, text)
  const ends = text => rightEnds(text, { events: cuts, actions: chain, context })
  assert.equal(ends('Queda un hueco de 12:00 a 16:00 para agregar otro. Terminas hoy a las 16:40.'), 'Queda un hueco desde las 12:00 para agregar otro. Terminas hoy a las 12:00.')
  assert.equal(ends('Terminarías a las 12:00.'), 'Terminarías a las 12:00.')
})

test('«uno tras otro»: la hora de cada uno la cuenta el servidor', async () => {
  const text = 'cancela el corte de Pía y corre el de Tomás para las 10:00. después déjame los cortes de 40 min uno tras otro y dime qué hueco queda para meter uno más y a qué hora termino hoy'
  // La IA movió uno solo y contó otra cosa.
  const out = await talk(text, [act('delete_event', 'cancela el corte de Pía', { targetEventId: 'c1' }), act('edit_event', 'corre el de Tomás para las 10:00', { targetEventId: 'c2', time: '10:00' })], { mode: 'proposal', text: 'Queda un hueco de 12:00 a 16:00. Terminas a las 16:40.', events: cuts })
  assert.equal(out.calls, 1); assert.deepEqual(out.proposed_actions.map(({ type, id, updates }) => [type, id, updates?.time, updates?.endTime]), [['delete_event', 'c1', undefined, undefined], ['edit_event', 'c2', '10:00 AM', '10:40 AM'], ['edit_event', 'c3', '10:40 AM', '11:20 AM'], ['edit_event', 'c4', '11:20 AM', '12:00 PM']])
  assert.match(told(out), /«Corte Nico» 11:20–12:00\. Desde las 12:00 te queda libre\. Hoy terminas a las 12:00\./)
  const row = (message, events = cuts, actions = []) => inARow(message, { events, actions, context })?.items.map(item => `${item.title.split(' ').at(-1)} ${item.from}`).join(', ') || null
  assert.equal(row('déjame los cortes seguidos'), 'Pía 600, Tomás 640, Fran 680, Nico 720')
  // El almuerzo no se mueve: la cadena sigue cuando termina.
  assert.equal(row('ponme los cortes de hoy uno tras otro desde las 11', [...cuts, { id: 'a', title: 'Almuerzo', date: HOY, time: '1:00 PM', endTime: '2:00 PM' }]), 'Pía 660, Tomás 700, Fran 740, Nico 840')
  for (const message of ['quiero ir tres días seguidos a yoga', '¿tengo cortes seguidos hoy?', 'déjame las clases seguidas', 'no me dejes los cortes tan pegados']) assert.equal(row(message), null, message)
})

test('«a las 9», contestando por el domingo, es el domingo aunque nombre para qué es', async () => {
  const text = 'a las 9 de la noche está bien, para acordarme de llevar la guía el lunes', history = [['user', 'y me recuerdas el domingo en la noche llevar la guía para la prueba de historia el lunes 4?'], ['assistant', '¿A qué hora quieres que te avise el domingo en la noche?']]
  const out = await talk(text, [act('create_reminder', text, { title: 'Llevar la guía', dateISO: DOM, time: '21:00' })], { history })
  assert.equal(all(out)[0].event.date, DOM)
  // Sin esa pregunta, el día que nombra es el de la actividad.
  assert.equal(all(await talk('recuérdame llevar la guía el lunes a las 9 de la noche', [act('create_reminder', 'recuérdame llevar la guía el lunes a las 9 de la noche', { title: 'Llevar la guía', dateISO: DOM, time: '21:00' })]))[0].event.date, LUN)
})

test('«borra el de hoy… no, espera, solo el de mañana»: vale lo último', async () => {
  const visits = [{ id: 'd1', title: 'Dentista', date: HOY, time: '5:00 PM' }, { id: 'd2', title: 'Dentista', date: MIE, time: '9:00 AM' }], text = 'borra el dentista de hoy a las 5… no, espera, solo el de mañana a las 9'
  const out = await talk(text, [], { mode: 'proposal_discard', text: 'No borraré el de hoy.', events: visits })
  assert.deepEqual(all(out).map(({ type, id }) => [type, id]), [['delete_event', 'd2']])
  assert.equal(thisOne('borra el dentista de hoy, no el de mañana', visits, HOY)?.id, 'd1')
})

test('el aviso: solo el que tiene, y no se le quita el de la hora', async () => {
  const yoga = { id: 'y', title: 'Clase de yoga', date: MIE, time: '7:00 PM', endTime: '8:00 PM' }
  assert.match(alertsNote('¿cuánto antes me va a avisar?', { history: [], tasks: [], events: [{ ...yoga, reminderOffsets: [10] }], alerts }, context), /18:50, y nada a las 19:00/)
  assert.match(alertsNote('¿cuánto antes me va a avisar?', { history: [], tasks: [], events: [yoga], alerts }, context), /18:50 y 19:00[.;]/)
  const text = 'quiero que me avise antes de la clase de yoga mañana'
  assert.equal(all(await talk(text, [act('edit_event', text, { targetEventId: 'y', reminderOffsetMinutes: 10, alert: 'notification' })], { events: [yoga] })).length, 0)
  // Y no dice que la dejó con un aviso que ya tenía.
  const how = 'cómo cambio los avisos? quiero que me avise antes de la clase de yoga mañana', out = await talk(how, [act('edit_event', 'quiero que me avise antes de la clase de yoga mañana', { targetEventId: 'y', reminderOffsetMinutes: 10, alert: 'notification' })], { events: [yoga], text: 'Para cambiarlos: Ajustes › «Avisos» › «Cuándo». También puedes tocar la clase › «Aviso»; la dejé con aviso 10 minutos antes.' })
  assert.equal(told(out), 'Para cambiarlos: Ajustes › «Avisos» › «Cuándo». También puedes tocar la clase › «Aviso». «Clase de yoga» ya te avisa mañana a las 18:50 y a las 19:00.')
  assert.equal(besidesNotice('Toca la clase y luego «Aviso». La he dejado con aviso 10 minutos antes; si quieres otro intervalo, dímelo.'), 'Toca la clase y luego «Aviso». Si quieres otro intervalo, dímelo.')
  assert.deepEqual(['avísame antes de la clase', 'avísame un rato antes de la clase', 'avísame 30 minutos antes', 'avísame de la clase'].map(anyBefore), [true, false, false, false])
  assert.deepEqual([alreadyAlerts([10], yoga, alerts), alreadyAlerts([10], yoga, alerts, { loose: true }), alreadyAlerts([10], yoga, alerts, { loose: true, only: true })], [false, true, false])
})

test('«no tengo claros los horarios, déjalo tentativo» queda como tarea, sin preguntar la hora', async () => {
  const text = 'no tengo claros los horarios, déjalo tentativo con Ana y le pregunto a qué hora puede llevarlos de miércoles a viernes'
  assert.equal(hourLater(text), true); assert.equal(hourLater('no tengo claro qué cocinar'), false)
  const out = await talk(text, [MIE, JUE, VIE].map(dateISO => act('create_event', text, { title: 'Coordinar con Ana los horarios', dateISO })))
  assert.deepEqual(all(out).map(({ type, task }) => [type, task?.label, task?.date]), [['add_task', 'Coordinar con Ana los horarios', MIE]])
})

test('lo que ya estaba en la propuesta conserva su aviso, y no pasa a repetirse', async () => {
  const gift = { title: 'Comprar el regalo', date: MIE, time: '10:00 AM', endTime: '11:30 AM', reminderOffsets: [60] }, party = { title: 'Cumpleaños', date: SAB, time: '5:00 PM', reminderOffsets: [60], location: 'Casa de Pía' }, originalRequest = 'ordéname la semana: comprar un regalo y el cumpleaños el sábado a las 5, avísame con tiempo'
  const open = { pendingProposal: { id: 'p', originalRequest, actions: [gift, party].map(event => ({ type: 'add_event', event })) }, pendingReview: { id: 'p', originalRequest, actionLabels: [`Crear: Comprar el regalo · ${MIE} · 10:00 AM–11:30 AM`, `Crear: Cumpleaños · ${SAB} · 5:00 PM`] }, history: [['user', originalRequest], ['assistant', 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.']] }
  const text = 'de miércoles a viernes, yo los busco el jueves a las 12:30', both = [act('create_event', text, { title: 'Comprar el regalo', dateISO: MIE, time: '10:00', durationMinutes: 90 }), act('create_event', text, { title: 'Cumpleaños', dateISO: SAB, time: '17:00' }), act('create_event', 'yo los busco el jueves a las 12:30', { title: 'Buscar a los niños', dateISO: JUE, time: '12:30' })]
  for (const plan of [both, both.slice(2)]) {
    const out = await talk(text, plan, { ...open, mode: 'proposal' }), kept = title => out.proposed_actions.find(({ event }) => event?.title === title)
    assert.deepEqual(kept('Comprar el regalo').event.reminderOffsets, [60]); assert.equal(kept('Comprar el regalo').type, 'add_event'); assert.equal(kept('Cumpleaños').event.location, 'Casa de Pía')
  }
})
