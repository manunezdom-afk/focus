// «Recuérdame comprar pan a las 6», y esa tarea ya está en la lista: suena a las 6, traiga lo que traiga la IA.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const HOY = '2026-12-29', MANANA = '2026-12-30', VIERNES = '2027-01-01', clientNow = Date.parse('2026-12-29T15:00:00-03:00')
const TAREAS = [{ id: 'inf', label: 'Mandar el informe', done: false }, { id: 'pan', label: 'Comprar pan', done: false }, { id: 'cta', label: 'Pagar la cuenta de la luz', done: false, date: MANANA }, { id: 'tor', label: 'Llevar la torta', done: false, date: MANANA, time: '10:00' }]
const YOGA = [{ id: 'yog', title: 'Yoga', date: HOY, time: '7:00 PM', startTime: '7:00 PM', endTime: '8:00 PM' }]
const aviso = (title, dateISO, time) => ({ type: 'create_reminder', title, dateISO, time }), tarea = (id, title, dateISO, time) => ({ type: 'edit_task', targetTaskId: id, title, dateISO, time })
const say = async (text, plan, extra = {}) => {
  const out = await ask(text, wirePlan(plan.map(action => wireAction({ durationMinutes: 0, sourceText: text, ...action })), { mode: 'chat_with_action' }), { clientNow, events: YOGA, tasks: TAREAS, history: [], iosBuild: 124, repeats: true, late: true, places: true, alarms: true, alerts: { on: true, standard: [10, 0] }, ...extra })
  return { out, does: out.actions.map(({ type, id, event, updates }) => event ? [type, event.title, event.date, event.time] : [type, id, updates]), shown: out.proposed_actions.length }
}
const ways = (id, title, dateISO, time) => [[aviso(title, dateISO, time)], [tarea(id, title, dateISO, time)], [tarea(id, title, null, time)], [{ type: 'create_task', title, dateISO, time }], [tarea(id, title, dateISO, time), aviso(title, dateISO, time)]]

test('un aviso de una tarea que ya existe suena a la hora que se dijo', async () => {
  for (const [text, id, title, date, time, hour] of [
    ['recuérdame comprar pan a las 6', 'pan', 'Comprar pan', HOY, '18:00', '6:00 PM'], ['avísame a las 6 para comprar pan', 'pan', 'Comprar pan', HOY, '18:00', '6:00 PM'], ['recuérdame lo del pan a las 6', 'pan', 'Comprar pan', HOY, '18:00', '6:00 PM'],
    ['en una hora más recuérdame comprar pan', 'pan', 'Comprar pan', HOY, '16:00', '4:00 PM'], ['recuérdame mandar el informe mañana a las 9', 'inf', 'Mandar el informe', MANANA, '09:00', '9:00 AM'], ['recuérdame comprar pan cuando termine el yoga', 'pan', 'Comprar pan', HOY, '20:00', '8:00 PM'],
  ]) for (const plan of ways(id, title, date, time)) {
    const { out, does, shown } = await say(text, plan)
    assert.deepEqual([out.calls, shown, does], [1, 0, [['add_event', title, date, hour]]], `${text} · ${plan.map(action => action.type)}`)
  }
  // Con otro nombre, es la misma: queda con el de su tarea, y así la app las une.
  assert.deepEqual((await say('recuérdame pagar la luz mañana a las 10', [tarea('cta', 'Pagar la luz', MANANA, '10:00'), aviso('Pagar la luz', MANANA, '10:00')])).does, [['add_event', 'Pagar la cuenta de la luz', MANANA, '10:00 AM']])
  // El «recuérdame» vale para las dos; lo que se pide con otro verbo, no.
  for (const text of ['recuérdame lo del pan a las 6 y lo del informe a las 7', 'recuérdame a las 6 lo del pan y a las 7 lo del informe']) assert.deepEqual((await say(text, [tarea('pan', 'Comprar pan', HOY, '18:00'), tarea('inf', 'Mandar el informe', HOY, '19:00')])).does, [['add_event', 'Comprar pan', HOY, '6:00 PM'], ['add_event', 'Mandar el informe', HOY, '7:00 PM']], text)
  assert.deepEqual((await say('recuérdame lo del pan a las 6 y pasa el informe para hoy a las 7', [tarea('pan', 'Comprar pan', HOY, '18:00'), tarea('inf', 'Mandar el informe', HOY, '19:00')])).does, [['add_event', 'Comprar pan', HOY, '6:00 PM'], ['edit_task', 'inf', { date: HOY, time: '19:00' }]])
  assert.equal((await say('ponme una alarma para comprar pan a las 6', [tarea('pan', 'Comprar pan', HOY, '18:00')])).out.actions[0].event.alarm, true)
})

test('sin hora se pregunta, con su nombre, y la respuesta vale', async () => {
  const pregunta = '¿A qué hora te recuerdo «Comprar pan»?'
  for (const text of ['recuérdame comprar pan', 'avísame del pan', 'recuérdame el pan más tarde']) {
    const { out, does, shown } = await say(text, [tarea('pan', 'Comprar pan', HOY, '18:00')])
    assert.deepEqual([out.calls, shown, does, out.reply], [1, 0, [], pregunta], text)
  }
  const history = [{ role: 'user', content: 'recuérdame comprar pan' }, { role: 'assistant', content: pregunta }]
  for (const [text, date, time, hour] of [['a las 6', HOY, '18:00', '6:00 PM'], ['6', HOY, '18:00', '6:00 PM'], ['a las 10', MANANA, '10:00', '10:00 AM'], ['en una hora', HOY, '16:00', '4:00 PM']]) for (const plan of ways('pan', 'Comprar pan', date, time)) {
    const { out, does, shown } = await say(text, plan, { history })
    assert.deepEqual([out.calls, shown, does], [1, 0, [['add_event', 'Comprar pan', date, hour]]], `${text} · ${plan.map(action => action.type)}`)
  }
  // El día queda, y sin hora no sonaría nada: se pregunta. «Recuérdame que…» solo le suma un detalle.
  const dia = await say('recuérdame mandar el informe el viernes', [tarea('inf', 'Mandar el informe', VIERNES, null)])
  assert.deepEqual([dia.does, dia.out.follow_up_question], [[['edit_task', 'inf', { date: VIERNES }]], '¿A qué hora te recuerdo «Mandar el informe»?'])
  assert.equal((await say('recuérdame que el pan sea integral', [tarea('pan', 'Comprar pan integral', null, null)])).out.follow_up_question, null)
})

test('cambiarle la hora a la tarea sigue siendo eso, y una hora suelta es la próxima', async () => {
  for (const [text, updates] of [['pon lo del pan a las 6', { date: HOY, time: '18:00' }], ['el pan mejor a las 10', { date: MANANA, time: '10:00' }]]) for (const date of [updates.date, null]) {
    const { out, does, shown } = await say(text, [tarea('pan', 'Comprar pan', date, updates.time)])
    assert.deepEqual([out.calls, shown, does], [1, 0, [['edit_task', 'pan', updates]]], text)
  }
  // «Déjala para hoy a las 6 y recuérdame»: la hora es de la tarea, y se dice cuándo avisa.
  const deja = await say('la tarea del pan déjala para hoy a las 6 y avísame', [tarea('pan', 'Comprar pan', HOY, '18:00')])
  assert.deepEqual([deja.does, deja.out.follow_up_question], [[['edit_task', 'pan', { date: HOY, time: '18:00' }]], 'Te aviso a las 17:30.'])
  // «Posterga el informe y recuérdame el viernes a las 9»: esa hora es del aviso.
  assert.deepEqual((await say('posterga el informe y recuérdame el viernes a las 9', [tarea('inf', 'Mandar el informe', VIERNES, '09:00')])).does, [['add_event', 'Mandar el informe', VIERNES, '9:00 AM']])
  // Era para antes: la tarea se corre con su aviso, y no queda atrasada.
  assert.deepEqual((await say('recuérdame pagar la cuenta de la luz el viernes a las 10', [tarea('cta', 'Pagar la cuenta de la luz', VIERNES, '10:00')])).does, [['edit_task', 'cta', { date: VIERNES }], ['add_event', 'Pagar la cuenta de la luz', VIERNES, '10:00 AM']])
  // «Si me acuerdo» y «avisarle a alguien» no le piden nada a Focus.
  for (const text of ['mañana compro el pan a las 10 si me acuerdo', 'mañana a las 10 compro el pan y le aviso a Ana']) assert.deepEqual((await say(text, [tarea('pan', 'Comprar pan', MANANA, '10:00')])).does, [['edit_task', 'pan', { date: MANANA, time: '10:00' }]], text)
  // Ya estaba a esa hora: se dice, sin repetirla.
  const ya = await say('recuérdame llevar la torta mañana a las 10', [tarea('tor', 'Llevar la torta', MANANA, '10:00')])
  assert.deepEqual([ya.does, ya.out.reply], [[], '«Llevar la torta» ya está entre tus tareas mañana a las 10:00. Te aviso a las 09:30.'])
})
