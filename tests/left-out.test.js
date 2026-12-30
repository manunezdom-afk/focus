// Pide dos cosas y la IA devuelve una: se guardaba esa y de la otra nadie decía nada. Ahora se lee otra vez y, si tampoco así, se pregunta
// con las palabras de la persona. Y lo que se acepta con un «sí» no toma nada de lo que se había pedido antes.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { leftOut } from '../api/_lib/leftOut.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), HOY = '2026-12-29', MIERCOLES = '2026-12-30', VIERNES = '2027-01-01', DOMINGO = '2027-01-03'
const events = [
  { id: 'den', title: 'Dentista', date: '2027-01-05', time: '11:00 AM', section: 'focus' }, { id: 'yog', title: 'Yoga', date: HOY, time: '7:00 PM', section: 'focus' },
  { id: 'cen', title: 'Cena con Pía', date: '2027-01-02', time: '9:00 PM', section: 'evening' }, { id: 'ana', title: 'Reunión con Ana', date: MIERCOLES, time: '3:00 PM', section: 'focus' }]
const tasks = [{ id: 'pan', label: 'Comprar pan', date: HOY, done: false, priority: 'Media' }]
const planOf = (message, actions, fields = {}) => wirePlan(actions.map(action => wireAction({ sourceText: message, title: '', durationMinutes: 0, ...action })), { userConfirmationText: 'Listo.', ...fields })
async function say(message, plan, { history = [], ...extra } = {}) {
  const out = await ask(message, plan, { clientNow, events, tasks, history: history.map(([role, content], i) => ({ role, content, at: clientNow - (history.length - i) * 40000 })), repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 122, ...extra })
  return { ...out, text: `«${message}»: ${JSON.stringify([out.calls, out.actions, out.proposed_actions, out.reply, out.follow_up_question])}` }
}
const plain = out => JSON.stringify([out.actions, out.proposed_actions].map(list => list.map(({ actionId, ...action }) => JSON.stringify(action)).sort()))
const create = (title, dateISO, time, rest = {}) => ({ type: 'create_event', title, dateISO, time, ...rest }), edit = (targetEventId, rest) => ({ type: 'edit_event', targetEventId, ...rest })
const yoga = [edit('yog', { time: '20:00', sourceText: 'pon el yoga a las 8' })], leche = [{ type: 'create_task', title: 'Comprar leche', sourceText: 'anota comprar leche' }]

test('de dos pedidos la IA trae uno: guarda ese y pregunta por el otro con sus palabras', async () => {
  for (const [other, plan] of [
    ['anota comprar leche', leche], ['recuérdame mañana llamar a mi hermana a las 6', [create('Llamar a mi hermana', MIERCOLES, '18:00', { type: 'create_reminder' })]], ['mañana médico a las 9', [create('Médico', MIERCOLES, '09:00')]],
    ['la cena con Pía es el domingo', [edit('cen', { dateISO: DOMINGO })]], ['que no se me olvide el regalo de Tomás', [{ type: 'create_task', title: 'Regalo de Tomás' }]], ['tengo que pagar la luz', [{ type: 'create_task', title: 'Pagar la luz' }]]]) {
    const message = `pon el yoga a las 8 y ${other}`, out = await say(message, planOf(message, yoga))
    assert.equal(out.actions.length, 1, out.text); assert.equal(out.actions[0].id, 'yog', out.text)
    assert.equal(out.calls, 2, out.text); assert.match(out.sent.reminder, new RegExp(`faltó: «${other}»`)); assert.equal(out.follow_up_question, `Me faltó esto: «${other}». ¿Lo hago?`, out.text)
    // Con un «sí» queda igual que pidiéndolo solo.
    const alone = await say(other, planOf(other, plan.map(action => ({ ...action, sourceText: other })))), quote = `${other[0].toUpperCase()}${other.slice(1)}.`
    for (const yes of ['sí', 'dale', 'hazlo porfa']) {
      const done = await say(yes, planOf(quote, plan.map(action => ({ ...action, sourceText: quote }))), { history: [['user', message], ['assistant', 'Actualicé «Yoga»: hoy a las 20:00 (antes, hoy a las 19:00).'], ['assistant', out.follow_up_question]] })
      assert.deepEqual([done.calls, plain(done)], [1, plain(alone)], done.text)
    }
  }
})
test('si a la segunda lectura sí viene, queda todo y no pregunta nada', async () => {
  const message = 'pon el yoga a las 8 y anota comprar leche', out = await say(message, [planOf(message, yoga), planOf(message, [...yoga, ...leche])])
  assert.equal(out.calls, 2); assert.equal(out.actions.length, 2, out.text); assert.equal(out.follow_up_question, null)
})
test('lo que ya hizo, y la IA no trajo, también se nota', async () => {
  const message = 'anota comprar leche y listo el pan', out = await say(message, planOf(message, leche))
  assert.equal(out.follow_up_question, '¿Marco también «Comprar pan» como hecho?', out.text)
  assert.equal(leftOut('ya pagué la luz y ayer fui donde el gásfiter', { cited: ['ya pagué la luz'], made: ['Pagar la luz'], items: [{ title: 'Llamar al gásfiter' }] }), null)
})
test('con otra pregunta o una propuesta en pantalla solo lo avisa: ese «sí» ya tiene dueño', async () => {
  const message = 'anota comprar leche, la cena con Pía es el domingo y agéndame natación el jueves', out = await say(message, planOf(message, [...leche, create('Natación', '2026-12-31', null, { sourceText: 'agéndame natación el jueves' })]))
  assert.match(out.follow_up_question, /^Me faltó esto: «la cena con Pía es el domingo»\. Dímelo de nuevo y lo hago\. .*hora.*\?$/, out.text)
})
test('no inventa olvidos', () => {
  const items = [...events.map(event => ({ title: event.title })), { title: 'Comprar pan' }], done = { cited: ['pon el yoga a las 8'], made: ['Yoga'], items }
  for (const message of [
    // Pregunta, cuenta algo, o da el motivo.
    'pon el yoga a las 8 y qué tengo mañana', 'pon el yoga a las 8 y el domingo voy a la playa', 'pon el yoga a las 8 y avísame si se me cruza algo', 'pon el yoga a las 8 y mañana entro a las 9', 'pon el yoga a las 8, mañana tengo ensayo a las 8 nomás, cierto?',
    // Sigue hablando de lo mismo, o ubica.
    'pon el yoga a las 8 y avísame una hora antes', 'pon el yoga a las 8 y déjalo así nomás', 'pon el yoga a las 8, después del dentista', 'pon el yoga a las 8 y que dure una hora',
    // Se arrepiente, lo niega o depende de algo.
    'pon el yoga a las 8 y anota comprar leche, no, espera, mejor no', 'pon el yoga a las 8 y si llueve recuérdame el paraguas', 'pon el yoga a las 8 y no anotes la leche'
  ]) assert.equal(leftOut(message, done), null, message)
  // La alarma es lo que pide; las clases, el motivo.
  assert.equal(leftOut('mañana tengo clases a las 8, despiértame a las 6:30', { cited: ['despiértame a las 6:30'], made: ['Despertar'] }), null)
  // Lo citó, lo hizo con otras palabras, ya lo dice al contestar, o ya estaba así.
  const message = 'pon el yoga a las 8 y anota comprar leche'
  assert.equal(leftOut(message, { cited: [message], made: ['Yoga', 'Comprar leche'], items }), null); assert.equal(leftOut(message, { ...done, cited: [message], count: 2 }), null)
  // Citó el mensaje entero y trajo una sola cosa: la otra sí falta.
  assert.deepEqual(leftOut(message, { ...done, cited: [message] }), { kind: 'new', text: 'anota comprar leche' })
  assert.equal(leftOut(message, { ...done, made: ['Yoga', 'Leche'] }), null); assert.equal(leftOut(message, { ...done, told: '«Comprar leche» ya está en tus tareas.' }), null)
  assert.equal(leftOut('pon el yoga a las 8 y la reunión con Ana es a las 3', { ...done, isSo: item => item.title === 'Reunión con Ana' }), null)
  assert.deepEqual(leftOut('pon el yoga a las 8 y anota comprar pan, leche y huevos. ¿Qué tengo mañana?', { ...done, items: [] }), { kind: 'new', text: 'anota comprar pan, leche y huevos' })
})

test('lo que se acepta con un «sí» no toma la hora, el aviso ni la semana de lo que se pidió antes', async () => {
  const antes = ['corre el yoga una hora', 'recuérdame a las 6 llamar a mi hermana', 'recuérdame el dentista un día antes', 'reagenda el dentista para la próxima semana, el jueves a las 9', 'taller el 9 de 10 a 13']
  for (const [offer, plan] of [
    ['¿Te muevo la cena con Pía al viernes?', [edit('cen', { dateISO: VIERNES })]], ['La cena con Pía es el sábado. ¿La paso al domingo 3?', [edit('cen', { dateISO: DOMINGO })]], ['¿Te aviso una hora antes de la reunión con Ana?', [edit('ana', { reminderOffsetMinutes: 60 })]],
    ['¿Quieres que mueva la reunión con Ana a las 10:00?', [edit('ana', { time: '10:00' })]], ['Mañana hay un hueco a las 16:30. ¿Te agendo una hora para el informe?', [create('Informe', MIERCOLES, '16:30', { durationMinutes: 60 })]]]) {
    const alone = await say('sí', planOf('sí', plan), { history: [['assistant', offer]] }); assert.equal(alone.calls, 1, alone.text)
    for (const first of antes) for (const yes of ['sí', 'dale, hazlo']) {
      const out = await say(yes, planOf(yes, plan), { history: [['user', first], ['assistant', 'Listo.'], ['assistant', offer]] })
      assert.deepEqual([out.calls, plain(out)], [1, plain(alone)], `${first} … ${offer} ${out.text}`)
    }
  }
})
test('«lo del pan mañana», a una pregunta, dice cuál y también cuándo', async () => {
  for (const question of ['¿El pan o la cena con Pía?', '¿Muevo «Comprar pan» para otro día?']) for (const [answer, change, updates] of [['lo del pan mañana', { dateISO: MIERCOLES }, { date: MIERCOLES }], ['lo del pan a las 5', { time: '17:00' }, { time: '17:00' }], ['lo del pan para el viernes', { dateISO: VIERNES }, { date: VIERNES }]]) {
    const out = await say(answer, planOf(answer, [{ type: 'edit_task', targetTaskId: 'pan', ...change }]), { history: [['user', 'mueve algo'], ['assistant', question]] })
    assert.equal(out.calls, 1, out.text); assert.equal(out.actions.length, 1, out.text); for (const [key, value] of Object.entries(updates)) assert.equal(out.actions[0].updates[key], value, out.text)
  }
})
