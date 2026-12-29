// Lo que se dice a medias en una conversación: algo sin su hora todavía, una hora que ya está, o la hora que Focus acaba de
// recomendar. Los planes son los que devolvió la IA; los nombres y las agendas son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { hourLater, hourLaterNote } from '../api/_lib/hourLater.js'
import { takenHours } from '../api/_lib/novaAdvice.js'
import { dayNote } from '../api/_lib/dayAsked.js'

const HOY = '2026-12-28', MAN = '2026-12-29', SAB = '2027-01-02'
const clientNow = Date.parse('2026-12-28T17:05:00-03:00') // lunes
const context = { todayISO: HOY, tomorrow: MAN, currentTime24: '17:05' }
const e = (id, title, date, time, rest = {}) => ({ id, title, date, time, ...rest })
const said = lines => lines.map(([role, content], index) => ({ role, content, at: clientNow - (lines.length - index) * 40000 }))
const talk = (message, plan, { events = [], tasks = [], history = [], ...extra } = {}) => ask(message, plan, { clientNow, events, tasks, history: said(history), repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, ...extra })
const edit = (targetEventId, sourceText, rest = {}) => wireAction({ type: 'edit_event', title: '', targetEventId, sourceText, category: 'otro', ...rest })
const all = out => [...out.actions, ...out.proposed_actions]
const told = out => [out.reply, out.follow_up_question].filter(Boolean).join(' ')

test('«todavía no sé la hora, déjalo pendiente» pide que quede anotado igual', () => {
  const asked = said([['user', 'la vuelta es el miércoles siguiente, déjala en la agenda'], ['assistant', '¿A qué hora es el vuelo de vuelta?']])
  for (const text of ['todavía no sé la hora, déjalo pendiente por ahora', 'la hora te la confirmo al rato', 'aún no me confirman la hora', 'después te digo']) assert.equal(hourLater(text, asked), true, text)
  for (const text of ['y me apuntas recoger a Leo en la estación mañana? la hora te la confirmo al rato', 'anota el control de Pía para el jueves, sin hora todavía']) assert.equal(hourLater(text), true, text)
  assert.match(hourLaterNote('todavía no sé la hora, déjalo pendiente', asked), /create_task/)
  // Si no quiere anotarlo, si pregunta o si habla de otra cosa, no.
  for (const text of ['no la apuntes todavía, no sé la hora', 'mejor no, después te digo', 'a las 5', 'no sé']) assert.equal(hourLater(text, asked), false, text)
  for (const text of ['no sé a qué hora es el dentista, me dices?', 'no me acuerdo a qué hora era la reunión', 'ya te digo, estoy cansado', 'no sé cuándo voy a terminar', 'agéndame gimnasio mañana a las 7']) assert.equal(hourLater(text), false, text)
})

test('«a las 4 me avisas y la junta queda a las 5» no mueve el aviso que ya estaba bien', async () => {
  const events = [e('junta', 'Junta de proyecto', MAN, '5:00 PM', { endTime: '6:00 PM', reminderOffsets: [60] })], history = [['user', 'avísame una hora antes de la junta'], ['assistant', 'Actualicé «Junta de proyecto».']]
  for (const [message, action] of [['ya, bacán entonces mañana a las 4 me avisas y la junta queda a las 5 cierto?', edit('junta', 'mañana a las 4 me avisas y la junta queda a las 5', { reminderOffsetMinutes: 60 })],
    ['ya bacán, entonces me avisas mañana a las 4 de la tarde cierto?', edit('junta', 'me avisas mañana a las 4 de la tarde', { reminderOffsetMinutes: 60 })]]) {
    const out = await talk(message, wirePlan([action]), { events, history })
    assert.deepEqual(all(out), [], message); assert.match(told(out), /«Junta de proyecto» ya está en tu agenda mañana a las 17:00\. Te aviso a las 16:00\./)
    assert.equal(out.shouldAskUser, false); assert.equal(out.calls, 1)
  }
  // Con otra hora sí cambia, y es la que dijo antes del verbo.
  const other = await talk('mañana a las 3 me avisas y la junta queda a las 5', wirePlan([edit('junta', 'mañana a las 3 me avisas y la junta queda a las 5', { reminderOffsetMinutes: 60 })]), { events, history })
  assert.deepEqual(all(other).map(action => action.updates.reminderOffsets), [[120]])
  // Sin ese aviso todavía, y hablando de una sola cosa: se pone, sin preguntar de cuál.
  const none = [e('junta', 'Junta de proyecto', MAN, '5:00 PM'), e('dent', 'Dentista', '2026-12-31', '9:00 AM')], text = 'ya bacán, entonces me avisas mañana a las 4 de la tarde cierto?'
  const set = await talk(text, wirePlan([edit('junta', text, { reminderOffsetMinutes: 60 })]), { events: none, history: [['user', 'mueve la junta a las 5'], ['assistant', 'Actualicé «Junta de proyecto»: mañana a las 17:00 (antes, mañana a las 16:00).']] })
  assert.deepEqual(set.actions.map(action => [action.id, action.updates]), [['junta', { reminderOffsets: [60] }]])
})

test('«con diez minutos antes me basta, también para el paquete»', async () => {
  const events = [e('pelu', 'Peluquería', MAN, '5:15 PM', { reminderOffsets: [10] }), e('caja', 'Recoger el paquete', SAB, '11:00 AM')], message = 'Vale, perfecto, con diez minutos antes me apaño, también para el paquete entonces'
  const out = await talk(message, wirePlan([edit('caja', 'también para el paquete entonces', { reminderOffsetMinutes: 10 })]), { events, history: [['user', 'cuándo me avisas?'], ['assistant', 'Te aviso 10 minutos antes de la peluquería. El paquete tiene aviso a las 10:50 y a las 11:00.']] })
  assert.deepEqual(out.actions.map(action => [action.id, action.updates.reminderOffsets]), [['caja', [10]]])
  // Si la IA cambia las dos, van las dos: de la peluquería venían hablando, aunque no la nombre otra vez.
  const plain = [e('pelu', 'Peluquería', MAN, '5:15 PM'), e('caja', 'Recoger el paquete', SAB, '11:00 AM')], history = [['user', '¿cuándo me avisas de la peluquería?'], ['assistant', 'Te aviso 10 minutos antes, a las 17:05. El paquete tiene aviso a las 10:50 y a las 11:00.']]
  const both = await talk(message, wirePlan([edit('pelu', 'con diez minutos antes', { reminderOffsetMinutes: 10 }), edit('caja', 'también para el paquete entonces', { reminderOffsetMinutes: 10 })]), { events: plain, history })
  assert.deepEqual(both.actions.map(action => [action.id, action.updates.reminderOffsets]), [['pelu', [10]], ['caja', [10]]]); assert.equal(both.proposed_actions.length, 0)
})

test('«ya bacán, lo hago a las 9 entonces» toma la hora recomendada y se guarda sin pedir permiso', async () => {
  const history = [['user', 'tengo que hacer el trabajo de historia, a qué hora me conviene?'], ['assistant', 'Haz el trabajo de historia mañana martes a las 09:00, cuando tienes la mañana libre. Te recomiendo avanzar al menos una hora.']]
  const out = await talk('ya bacan, lo hago a las 9 entonces y despues veo si sigo un rato mas', wirePlan([wireAction({ type: 'create_event', title: 'Trabajo de historia', dateISO: MAN, time: '09:00', category: 'estudio', sourceText: 'lo hago a las 9 entonces' })]), { history })
  assert.deepEqual(out.actions.map(action => [action.event.title, action.event.date, action.event.time]), [['Trabajo de historia', MAN, '9:00 AM']]); assert.equal(out.proposed_actions.length, 0)
  const past = said(history)
  for (const text of ['ya bacán, lo hago a las 9 entonces', 'dale, a las 9', 'ok voy a las 9 y después veo']) assert.deepEqual(takenHours(text, past), [540], text)
  for (const text of ['mejor a las 10', '¿y a las 9 no tengo nada?', 'no, a las 9 no puedo', 'a las 9 tengo dentista', 'cambia lo de las 9', 'avísame a las 9']) assert.equal(takenHours(text, past), null, text)
})

test('«despiértame a las 9 y parto el trabajo a esa hora»: cambia el trabajo, y despertar ya estaba', async () => {
  const events = [e('desp', 'Despertar', MAN, '9:00 AM', { alarm: true }), e('trab', 'Trabajo de historia', MAN, '10:00 AM')], message = 'ya pero pensandolo bien dejame despertar a las 9 nomas y parto el trabajo altiro a esa hora pa terminar antes del ensayo'
  // La primera cita no está escrita tal cual en el mensaje.
  const out = await talk(message, wirePlan([edit('desp', 'despiértame a las 9', { dateISO: MAN, time: '09:00', alert: 'alarm' }), edit('trab', 'parto el trabajo altiro a esa hora', { dateISO: MAN, time: '09:00' })]), { events, history: [['assistant', 'Mañana martes despiértate a las 09:00 y empieza el trabajo de historia a las 10:00.']] })
  assert.deepEqual(out.actions.map(action => [action.id, action.updates.time]), [['trab', '9:00 AM']]); assert.equal(out.proposed_actions.length, 0); assert.equal(out.calls, 1)
})

test('cuánto rato hay entre dos cosas lo cuenta el servidor', () => {
  const events = [e('eq', 'Reunión de equipo', SAB, '9:00 AM', { endTime: '9:30 AM' }), e('alm', 'Almuerzo', SAB, '1:00 PM', { endTime: '2:00 PM' }), e('tal', 'Taller', SAB, '1:30 PM')]
  const note = text => dayNote(text, { events, tasks: [], history: [] }, context)
  assert.match(note('qué tengo el sábado? se me junta la reunión con el almuerzo?'), /de «Reunión de equipo» \(termina 09:30\) a «Almuerzo» \(13:00\) hay 3 h 30 min, «Almuerzo» y «Taller» se cruzan/)
  assert.doesNotMatch(note('¿qué tengo el sábado?'), /hay 3 h/)
})
