// Lo que termina de madrugada: una fiesta de 22:00 a 4:00, un turno de noche. Hasta la build 121 se guardaba hasta las 23:59;
// desde la 122 queda entero, y pasada la medianoche sigue siendo lo que está pasando. Las agendas son inventadas.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { clientSafeAnswer } from '../api/_lib/novaClientSafe.js'
import { dayNote } from '../api/_lib/dayAsked.js'
import { aroundNow } from '../api/_lib/nowAsk.js'
import { freeSlots, stillAhead } from '../api/_lib/novaAdvice.js'
import { pendingProposalSchedules } from '../api/_lib/novaPendingProposal.js'

const EVE = '2026-12-31', NEW = '2027-01-01' // jueves y viernes
const at = (date, hour) => Date.parse(`${date}T${hour}:00-03:00`)
const party = { id: 'fiesta', title: 'Fiesta', date: EVE, time: '10:00 PM', endTime: '3:00 AM' }
const lunch = { id: 'almuerzo', title: 'Almuerzo con mis papás', date: NEW, time: '2:00 PM' }
const talk = (when, message, plan, { events = [party, lunch], iosBuild = 122, ...extra } = {}) => ask(message, plan, { clientNow: at(...when), events, tasks: [], history: [], repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild, ...extra })
const act = (type, sourceText, rest = {}) => wireAction({ type, title: '', targetEventId: null, targetTaskId: null, sourceText, ...rest })
const all = out => [...out.actions, ...out.proposed_actions]

test('de 22:00 a 4:00 queda entero, y la app sabe que ese término se dijo', async () => {
  const text = 'el 31 tengo fiesta de 10 de la noche a 4 de la mañana'
  const plan = wirePlan([act('create_event', text, { title: 'Fiesta', dateISO: EVE, time: '22:00', durationMinutes: 360 })])
  const out = await talk(['2026-12-29', '18:00'], text, plan, { events: [] }), [{ event }] = out.actions
  assert.deepEqual([event.date, event.time, event.endTime, event.endSaid], [EVE, '10:00 PM', '4:00 AM', true])
  const sent = clientSafeAnswer(out, { message: text, events: [], alerts: null, iosBuild: 122 })
  assert.equal(sent.actions[0].event.endTime, '4:00 AM'); assert.doesNotMatch(String(sent.follow_up_question || ''), /23:59/)
  // Las builds anteriores no lo guardan: llega hasta las 23:59, y se dice.
  const old = clientSafeAnswer(await talk(['2026-12-29', '18:00'], text, plan, { events: [], iosBuild: 121 }), { message: text, events: [], alerts: null, iosBuild: 121 })
  assert.equal(old.actions[0].event.endTime, '11:59 PM'); assert.match(old.follow_up_question, /hasta las 23:59 de su día/); assert.equal(old.actions[0].event.endSaid, undefined)
})

test('un término que nadie dijo no se da por dicho', async () => {
  const text = 'el 31 tengo fiesta a las 10 de la noche'
  const out = await talk(['2026-12-29', '18:00'], text, wirePlan([act('create_event', text, { title: 'Fiesta', dateISO: EVE, time: '22:00', durationMinutes: 360 })]), { events: [] })
  assert.equal(out.actions[0].event.endSaid, undefined); assert.equal(out.actions[0].event.endTime, null)
})

test('«la fiesta termina a las 5»: cambia cuándo termina, y basta con nombrarla', async () => {
  const text = 'la fiesta termina a las 5 al final'
  // La IA a veces nombra la fiesta y no escribe el cambio: la hora está en la frase.
  for (const durationMinutes of [420, 0]) for (const when of [[EVE, '20:00'], [NEW, '00:40']]) {
    const out = await talk(when, text, wirePlan([act('edit_event', text, { targetEventId: 'fiesta', durationMinutes })]))
    assert.deepEqual(all(out).map(action => [action.id, action.updates]), [['fiesta', { endTime: '5:00 AM' }]], `${when} ${durationMinutes}`)
  }
  const meeting = { id: 'reunion', title: 'Reunión', date: EVE, time: '3:00 PM', endTime: '4:00 PM' }
  const out = await talk([EVE, '09:00'], 'la reunión termina a las 5', wirePlan([act('edit_event', 'la reunión termina a las 5', { targetEventId: 'reunion', durationMinutes: 0 })]), { events: [meeting] })
  assert.deepEqual(all(out).map(action => action.updates), [{ endTime: '5:00 PM' }])
})

test('alargarla una hora, o correrla, cuenta lo que dura de verdad', async () => {
  const longer = await talk([EVE, '20:00'], 'alarga la fiesta una hora', wirePlan([act('edit_event', 'alarga la fiesta una hora', { targetEventId: 'fiesta', durationMinutes: 60 })]))
  assert.deepEqual(all(longer).map(action => action.updates), [{ endTime: '4:00 AM' }])
  assert.deepEqual(pendingProposalSchedules({ actions: [{ type: 'add_event', event: party }] }).map(item => item.duration), [300])
})

test('pasada la medianoche, la fiesta es lo que está pasando', () => {
  const context = { todayISO: NEW, tomorrow: '2027-01-02', currentTime24: '00:40' }, body = { events: [party, lunch], tasks: [] }
  assert.match(dayNote('¿qué tengo hoy?', { events: [party, lunch] }, context), /ahora mismo «Fiesta», desde anoche a las 22:00 y hasta las 03:00/)
  assert.deepEqual(aroundNow(body, context).map(item => item.title).includes('Fiesta'), true)
  assert.deepEqual(stillAhead([party, lunch], context).map(event => event.id), ['fiesta', 'almuerzo'])
  // Terminada, ya no.
  const later = { ...context, currentTime24: '08:00' }
  assert.doesNotMatch(dayNote('¿qué tengo hoy?', { events: [party, lunch] }, later), /Fiesta/)
  assert.deepEqual(stillAhead([party, lunch], later).map(event => event.id), ['almuerzo'])
  // Y antes de medianoche no ha terminado, aunque termine a una hora «menor».
  assert.doesNotMatch(dayNote('¿qué tengo hoy?', { events: [party] }, { todayISO: EVE, tomorrow: NEW, currentTime24: '22:30' }), /ya pasó/)
})

test('después de un turno de noche, el rato libre empieza cuando termina', () => {
  const shift = { id: 'turno', title: 'Turno de noche', date: EVE, time: '10:00 PM', endTime: '10:00 AM' }
  const slots = freeSlots([shift], { todayISO: EVE, tomorrow: NEW, currentTime24: '09:00' }, '¿a qué hora tengo libre mañana?')
  assert.match(slots['mañana viernes 2027-01-01'], /^10:00-22:00/); assert.match(slots['hoy jueves 2026-12-31'], /^09:00-22:00/)
})

test('de noche, «avísame a las 2 para irme» es dentro de un rato', async () => {
  // A las 00:40 la IA lo entendía, y el servidor lo cambiaba por las dos de la tarde.
  const text = 'avísame a las 2 para irme', plan = wirePlan([act('create_reminder', text, { title: 'Irme', dateISO: NEW, time: '02:00' })])
  const out = await talk([NEW, '00:40'], text, plan)
  assert.deepEqual(out.actions.map(({ event }) => [event.date, event.time]), [[NEW, '2:00 AM']]); assert.equal(out.follow_up_question, 'Si es hoy a las 14:00, dímelo y lo cambio.')
  const before = await talk([EVE, '22:30'], text, plan)
  assert.deepEqual(before.actions.map(({ event }) => [event.date, event.time]), [[NEW, '2:00 AM']])
  // Una reunión con el contador «a las 4», dicha a esa hora, sigue siendo de la tarde.
  const meeting = 'a las 4 tengo reunión con el contador'
  const day = await talk([NEW, '00:40'], meeting, wirePlan([act('create_event', meeting, { title: 'Reunión con el contador', dateISO: NEW, time: '04:00' })]))
  assert.deepEqual(day.actions.map(({ event }) => event.time), ['4:00 PM'])
  const tomorrow = 'mañana a las 4 paso a ver a mis papás'
  const next = await talk([EVE, '22:30'], tomorrow, wirePlan([act('create_event', tomorrow, { title: 'Ver a mis papás', dateISO: NEW, time: '04:00' })]))
  assert.deepEqual(next.actions.map(({ event }) => event.time), ['4:00 PM'])
})
