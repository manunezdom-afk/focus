// «Recuérdame el yoga», y el yoga ya está en la agenda: se dice a qué hora suena. Y lo que hay que recordar se guarda entero, sin cortarlo.
import assert from 'node:assert/strict'
import test from 'node:test'
import { errandIn } from '../api/_lib/noticeErrand.js'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const HOY = '2026-12-29', MAN = '2026-12-30', JUE = '2026-12-31'
const events = [{ id: 'yog', title: 'Yoga', date: HOY, time: '7:00 PM', endTime: '8:00 PM' }, { id: 'den', title: 'Dentista', date: MAN, time: '11:00 AM' }, { id: 'med', title: 'Médico', date: JUE, time: '10:00 AM' }, { id: 'nat', title: 'Natación', date: JUE, time: '6:00 PM', reminderOffsets: [] }]
const tasks = [{ id: 'pan', label: 'Comprar pan', done: false }, { id: 'cta', label: 'Pagar la cuenta', done: false, date: '2026-12-28' }, { id: 'bas', label: 'Sacar la basura', done: false }, { id: 'inf', label: 'Enviar el informe', done: false, date: HOY, time: '18:00' }]
const extra = { clientNow: Date.parse('2026-12-29T15:00:00-03:00'), events, tasks, history: [], iosBuild: 125, repeats: true, late: true, places: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] } }
const send = (message, plan, more = {}) => ask(message, plan, { ...extra, ...more }), changes = out => [...out.actions, ...out.proposed_actions].map(({ type, id, updates }) => [type, id, updates])
const promise = () => wirePlan([], { mode: 'chat_only', userConfirmationText: 'Claro, te lo recuerdo.' }), nothing = (id, message) => wirePlan([wireAction({ type: 'edit_event', targetEventId: id, title: '', durationMinutes: 0, sourceText: message })], { mode: 'chat_with_action', userConfirmationText: 'Listo.' })
const fresh = (type, message, more = {}) => wirePlan([wireAction({ type, title: 'Llevar los exámenes', durationMinutes: 0, sourceText: message, ...more })], { mode: 'chat_with_action' })

test('lo que hay que recordar se guarda entero: ni cortado ni con lo que sobra', () => {
  for (const [part, want] of [['recuérdame a las 6 preparar la reunión del lunes', 'Preparar la reunión del lunes'], ['recuérdame a las 6 preparar la presentación para el martes', 'Preparar la presentación para el martes'], ['recuérdame a las 5 tomar el bus de las 6', 'Tomar el bus de las 6'], ['recuérdame a las 6 comprar la torta del sábado', 'Comprar la torta del sábado'], ['recuérdame a las 6 llevar el libro de la noche', 'Llevar el libro de la noche'],
    ['recuérdame mañana a las 6 llevar la toalla', 'Llevar la toalla'], ['recuérdame a las 6 comprar pan para hoy', 'Comprar pan'], ['recuérdame llevar la toalla antes', 'Llevar la toalla'], ['avísame a las 6 que lleve la toalla antes de irme', 'Llevar la toalla'], ['recuérdame llevar los exámenes cuando salga al dentista', 'Llevar los exámenes cuando salga al dentista']]) assert.equal(errandIn(part), want, part)
})

test('ya está en la agenda y avisa: se dice a qué hora, sin escribir «Yoga» en su propio aviso', async () => {
  const yoga = '«Yoga» ya está en tu agenda hoy a las 19:00. Te aviso a las 18:50 y a las 19:00.'
  for (const [message, id, want] of [['recuérdame el yoga', 'yog', yoga], ['recuérdame el yoga de hoy', 'yog', yoga], ['avísame a la hora del yoga', 'yog', yoga], ['avísame cuando empiece el yoga', 'yog', yoga], ['no me dejes olvidar el dentista', 'den', '«Dentista» ya está en tu agenda mañana a las 11:00. Te aviso a las 10:50 y a las 11:00.'], ['recuérdame el médico', 'med', '«Médico» ya está en tu agenda el jueves 31 a las 10:00. Te aviso a las 09:50 y a las 10:00.']])
    for (const plan of [promise(), nothing(id, message)]) { const out = await send(message, plan); assert.deepEqual([out.calls, changes(out), out.reply], [1, [], want], message) }
  // Con los avisos apagados no va a sonar: se dice dónde se encienden.
  const off = await send('recuérdame el yoga', promise(), { alerts: { on: false, denied: false, standard: [10, 0] } }); assert.deepEqual([changes(off), off.reply], [[], '«Yoga» ya está en tu agenda hoy a las 19:00. Tus avisos están apagados: se encienden en Ajustes › «Avisos» › «Avisarme de lo que tengo».'])
  // Y si estaba sin avisos, se le ponen.
  const quiet = await send('recuérdame la natación', promise()); assert.deepEqual([quiet.calls, changes(quiet)], [1, [['edit_event', 'nat', { reminderOffsets: [10, 0] }]]])
})

test('una tarea que ya está: con hora se dice cuándo avisa; sin hora o atrasada, se pregunta', async () => {
  for (const [message, want] of [['recuérdame enviar el informe', '«Enviar el informe» ya está entre tus tareas hoy a las 18:00. Te aviso a las 17:30.'], ['recuérdame comprar pan', '¿A qué hora te recuerdo «Comprar pan»?'], ['recuérdame pagar la cuenta', '¿A qué hora te recuerdo «Pagar la cuenta»?'], ['que no se me olvide sacar la basura', '¿A qué hora te recuerdo «Sacar la basura»?']]) {
    const out = await send(message, promise()); assert.deepEqual([out.calls, changes(out), out.reply], [1, [], want], message)
  }
  // «No me recuerdes…» pide lo contrario.
  const never = await send('no me recuerdes sacar la basura', promise()); assert.deepEqual([changes(never), never.reply], [[], 'Me faltó esto: «no me recuerdes sacar la basura». ¿Lo hago?'])
})

test('«cuando salga al dentista», «cuando vaya al médico»: va en el aviso de esa actividad, elija lo que elija la IA', async () => {
  for (const [message, id, clock] of [['recuérdame llevar los exámenes cuando salga al dentista', 'den', '10:50'], ['recuérdame llevar los exámenes antes de salir al dentista', 'den', '10:50'], ['cuando vaya al médico recuérdame llevar los exámenes', 'med', '09:50'], ['cuando vaya al medico recuerdame llevar los exámenes', 'med', '09:50']])
    for (const plan of [promise(), nothing(id, message), fresh('create_task', message), fresh('create_reminder', message, { dateISO: id === 'den' ? MAN : JUE })]) {
      const out = await send(message, plan); assert.deepEqual([changes(out), out.follow_up_question], [[['edit_event', id, { reminderOffsets: [10, 0], reminderNotes: ['Llevar los exámenes', ''] }]], `En el aviso de las ${clock} te recuerdo «Llevar los exámenes».`], message)
    }
})
