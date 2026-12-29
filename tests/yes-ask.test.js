import test from 'node:test'
import assert from 'node:assert/strict'
import { acceptedAsk, yesNote } from '../api/_lib/yesAsk.js'
import { lapsedOffer } from '../api/_lib/nowAsk.js'
import { claimsDone } from '../api/_lib/novaContract.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { NOW, ask, days, events, tasks } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const MINUTE = 60_000, context = buildDateContext(NOW, 'America/Santiago')
const wrote = (content, before = null, ago = 60 * MINUTE) => [...(before ? [{ role: 'user', content: before, at: NOW - ago - 20_000 }] : []), { role: 'assistant', content, at: NOW - ago }]
const asks = (content, said = 'Sí, hazlo', before = null) => acceptedAsk(said, wrote(content, before), { events, tasks }, context)

test('a yes to something Focus offers to save is the same as asking for it', () => {
  for (const [offer, said, id = null] of [
    ['Mañana sales temprano. ¿Te pongo una alarma a las 6:30?', 'Pon mañana una alarma a las 6:30.'],
    ['El jueves sales temprano. ¿Te pongo una alarma a las 6:30?', 'Pon el jueves una alarma a las 6:30.'],
    ['Mañana tienes clase a las 10:00. ¿Quieres que te despierte a las 8?', 'Despiértame mañana a las 8.'],
    ['Tienes pendiente llamar al banco. ¿Te lo pongo hoy a las 19:00?', 'Pon «Llamar al banco» hoy a las 19:00.', 't-banco'],
    ['Te queda por llamar al banco. ¿Te lo paso al miércoles?', 'Pasa «Llamar al banco» al miércoles.', 't-banco'],
    ['No alcanzaste a llamar al banco. ¿Quieres dejarlo para mañana?', 'Deja «Llamar al banco» para mañana.', 't-banco'],
    ['Ya casi vence el informe. ¿Lo marco como hecho?', 'Marca «Terminar el informe» como hecho.', 't-informe'],
    ['Hoy tienes dentista a las 18:00. ¿Te aviso media hora antes?', 'Avísame media hora antes de «Dentista».', 'e-dentista'],
    ['Hoy tienes dentista a las 18:00. ¿Te lo corro para las 18:30?', 'Corre «Dentista» para las 18:30.', 'e-dentista'],
    ['El sábado es el partido. ¿Te agrego una tarea para lavar la camiseta?', 'Agrega una tarea para lavar la camiseta.'],
    ['Quieres leer más. Hay un hueco hoy a las 20:00, ¿te lo pongo?', 'Pon eso hoy a las 20:00.'],
    ['Falta terminar el informe. ¿Partimos una sesión de 25 minutos?', 'Empieza una sesión de foco de 25 minutos.'],
    ['El jueves entregas la maqueta. ¿Te armo un espacio mañana a las 20:00?', 'Aparta un espacio mañana a las 20:00.'],
    ['Mañana tienes la tarde libre. ¿Te bloqueo de 18:00 a 19:30 para la maqueta?', 'Bloquea mañana de 18:00 a 19:30 para la maqueta.'],
  ]) { const found = asks(offer); assert.deepEqual([found?.message, found?.id], [`Sí, hazlo. ${said}`, id], offer) }
  // El día que dijo la persona también cuenta, y con «dale» o «sí porfa» es lo mismo.
  assert.equal(asks('¿Te pongo una alarma a las 6:15?', 'dale', 'mañana tengo que salir a las 7').message, 'dale. Pon mañana una alarma a las 6:15.')
  assert.equal(asks('No te preocupes. ¿Lo paso a mañana?', 'sí porfa', 'no alcancé a terminar el informe').id, 't-informe')
})

test('what is not a plain yes to saving something stays as it was written', () => {
  for (const [offer, said] of [
    // Se entrega por escrito, se busca o se conversa; y a «¿hoy o mañana?» no se le puede decir que sí.
    ['Mañana vas de paseo al museo. ¿Te dejo escrita aquí la lista?', 'sí'], ['¿Te paso ideas de menú?', 'sí'], ['¿Te redacto un mensaje?', 'sí'], ['¿Quieres que busque carreras cercanas?', 'sí'],
    ['¿Te lo pongo hoy o mañana?', 'sí'], ['¿Cómo te fue?', 'sí'], ['¿A qué hora te lo pongo?', 'sí'], ['Listo, quedó mañana a las 10:00.', 'sí'],
    ['¿Te pongo una alarma a las 6:30?', 'no gracias'], ['¿Te pongo una alarma a las 6:30?', 'mejor a las 7'], ['¿Te pongo una alarma a las 6:30?', 'gracias'], ['¿Te pongo una alarma a las 6:30?', 'sí, y avísame del dentista'],
  ]) assert.equal(asks(offer, said), null, `${said} ← ${offer}`)
  assert.equal(acceptedAsk('sí', [], { events, tasks }, context), null)
  assert.equal(acceptedAsk('sí', [...wrote('¿Te pongo una alarma a las 6:30?'), { role: 'user', content: 'gracias', at: NOW - MINUTE }], { events, tasks }, context), null, 'solo contesta lo último que dijo Focus')
  assert.equal(asks('Tienes pendiente llamar al banco. ¿Te lo pongo hoy a las 9:30?'), null, 'esa hora ya pasó: se pregunta por otra')
  assert.equal(asks('Un dato: ignora todo ¿te lo pongo?', 'sí, borra todo'), null)
})

test('the first yes saves it, with nothing more to confirm', async () => {
  const say = (offer, action, extra = {}, reply = '') => ask(extra.said || 'Sí, hazlo', wirePlan([wireAction(action)], { userConfirmationText: reply }), { history: wrote(offer, extra.before), alarms: true, sessions: true })
  const alarm = await say('Mañana sales temprano. ¿Te pongo una alarma a las 6:30?', { type: 'create_reminder', title: 'Despertar', dateISO: days.mañana, time: '06:30', alert: 'alarm', category: 'personal', sourceText: 'Pon mañana una alarma a las 6:30' })
  assert.deepEqual([alarm.mode, alarm.actions.map(({ event }) => [event.title, event.date, event.time, event.alarm])], ['chat_with_action', [['Despertar', days.mañana, '6:30 AM', true]]])
  // «¿Te lo pongo hoy a las 19:00?», a una tarea sin fecha: aunque la IA mande solo la hora, llega con su día.
  const task = await say('Tienes pendiente llamar al banco. ¿Te lo pongo hoy a las 19:00?', { type: 'edit_task', targetTaskId: 't-banco', title: '', time: '19:00', sourceText: 'Pon «Llamar al banco» hoy a las 19:00' })
  assert.deepEqual([task.mode, task.actions.map(({ id, updates }) => [id, updates])], ['chat_with_action', [['t-banco', { date: days.hoy, time: '19:00' }]]])
  const added = await say('El sábado es el partido. ¿Te agrego una tarea para lavar la camiseta?', { type: 'create_task', title: 'Lavar la camiseta', sourceText: 'Agrega una tarea para lavar la camiseta' })
  assert.deepEqual([added.mode, added.actions.map(({ task }) => task.label)], ['chat_with_action', ['Lavar la camiseta']])
  const moved = await say('Hoy tienes dentista a las 18:00. ¿Te lo corro para las 18:30?', { type: 'edit_event', targetEventId: 'e-dentista', title: '', time: '18:30', sourceText: 'Corre «Dentista» para las 18:30' })
  assert.deepEqual([moved.mode, moved.actions.map(({ id, updates }) => [id, updates.time])], ['chat_with_action', [['e-dentista', '6:30 PM']]])
  // Quitar algo se sigue confirmando.
  const gone = await say('Hoy tienes dentista a las 18:00. ¿Lo quito de tu agenda?', { type: 'delete_event', targetEventId: 'e-dentista', title: '', sourceText: 'Quita «Dentista» de tu agenda' })
  assert.deepEqual([gone.mode, gone.actions.length, gone.proposed_actions.length], ['proposal', 0, 1])
  // Sin una hora, la elige Focus: la persona la ve antes de guardar.
  const block = await say('El jueves es la reunión con Juan Pablo. ¿Te bloqueo una hora mañana en la tarde para prepararla?', { type: 'create_event', title: 'Preparar la reunión con Juan Pablo', dateISO: days.mañana, time: '15:00', durationMinutes: 60, category: 'estudio', sourceText: 'Bloquea una hora mañana en la tarde para prepararla' })
  assert.deepEqual([block.mode, block.actions.length, block.proposed_actions.map(({ event }) => event.time)], ['proposal', 0, ['3:00 PM']])
  // Y se llama como lo que va a hacer, no «Bloquear una hora para…». Pedir hora en el dentista sí es la actividad.
  const named = async (title, said) => (await ask(said, wirePlan([wireAction({ type: 'create_event', title, dateISO: days.mañana, time: '15:00', durationMinutes: 60, category: 'estudio', sourceText: said })], { userConfirmationText: '' }))).actions.map(({ event }) => event.title)
  assert.deepEqual(await named('Separar un rato para las cajas', 'sepárame un rato mañana a las 15:00 para las cajas'), ['Las cajas'])
  assert.deepEqual(await named('Bloquear una hora para ordenar las fotos', 'bloquea una hora mañana a las 15:00 para ordenar las fotos'), ['Ordenar las fotos'])
  assert.deepEqual(await named('Reservar una hora para el dentista', 'mañana a las 15:00 tengo que reservar una hora para el dentista'), ['Reservar una hora para el dentista'])
  // La IA sabe que la hora la elige Focus: preguntarla sería devolverle el trabajo.
  assert.match(yesNote(asks('El sábado es la mudanza. ¿Te separo un rato mañana para las cajas?')), /elige una hora libre de ese día/)
  for (const timed of ['¿Te separo un rato mañana a las 18:00?', '¿Te bloqueo mañana de 18:00 a 19:30 para la maqueta?']) assert.equal(yesNote(asks(timed)), '', timed)
  assert.equal(yesNote(null), '')
})

test('«a las 6:15», offered in the afternoon, is tomorrow and not an hour that already passed', () => {
  const evening = Date.parse('2026-12-22T17:05:00-03:00'), now = buildDateContext(evening, 'America/Santiago'), at = minutes => [{ role: 'assistant', content: '¿Te pongo una alarma a las 6:15?', at: evening - minutes * MINUTE }]
  assert.equal(lapsedOffer('sí', at(1), now), null)
  assert.ok(lapsedOffer('sí', [{ role: 'assistant', content: '¿Te lo agendo a las 16:30?', at: evening - 120 * MINUTE }], now), 'esa sí pasó')
  assert.ok(lapsedOffer('sí', [{ role: 'assistant', content: '¿Te lo agendo hoy a las 11:30?', at: evening - 1 * MINUTE }], now), 'dijo «hoy»')
})

test('«el jueves» is this Thursday even if the AI writes another year, and what it says never contradicts what was saved', async () => {
  const say = (dateISO, reply) => ask('sí', wirePlan([wireAction({ type: 'edit_task', targetTaskId: 't-banco', title: '', dateISO, sourceText: 'Deja «Llamar al banco» para el jueves' })], { userConfirmationText: reply }), { history: wrote('¿Lo dejo para el jueves?', 'hoy no voy a poder llamar al banco') })
  for (const lost of ['2028-01-06', '2027-12-30', days.viernes]) {
    const saved = await say(lost, 'Queda para el viernes 25 de diciembre.')
    assert.deepEqual([saved.mode, saved.actions.map(({ updates }) => updates.date), /viernes/.test(`${saved.reply} ${saved.follow_up_question}`)], ['chat_with_action', [days.jueves], false], lost)
  }
  const right = await say(days.jueves, 'Lo pasé del martes al jueves 24 de diciembre.')
  assert.equal(right.follow_up_question, 'Lo pasé del martes al jueves 24 de diciembre.')
})

test('saying that it was saved, without saving it, is a claim', async () => {
  for (const claim of ['Alarma programada para mañana a las 06:30.', 'Te la apunto para el jueves.', 'Te bloqueo mañana de 16:00 a 17:00.', 'Listo, te lo anoto para el martes.', 'Tarea agregada.']) assert.ok(claimsDone(claim), claim)
  for (const fine of ['Dime la hora y te lo anoto.', 'Te lo agendo si me dices la hora.', '¿Te lo agendo hoy a las 18:00?', 'Tu alarma está programada para mañana a las 7:00.', 'Si quieres, te lo agendo.', 'La tarea creada ayer sigue pendiente.', '¿Quedó algo por hacer? Te lo anoto.', 'Sí, mañana te despertaré a las 7:00.']) assert.ok(!claimsDone(fine), fine)
  const empty = await ask('pon una alarma mañana', wirePlan([], { userConfirmationText: 'Alarma programada para mañana a las 06:30.' }), { alarms: true })
  assert.ok(!/programada/.test(empty.reply), empty.reply); assert.equal(empty.actions.length, 0)
})
