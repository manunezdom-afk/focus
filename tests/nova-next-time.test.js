// Una hora sin día es la próxima vez que den, nunca una que ya pasó. Visto el 22-12:
// a las nueve de la noche, «definir las vacaciones a las 10:30» quedó hoy en la
// mañana. Se guardaba y no aparecía en ninguna parte.
import test from 'node:test'
import assert from 'node:assert/strict'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { ask, days } from './helpers/novaPerfect.js'
import { eitherHalf, tellsPast } from '../api/_lib/novaContract.js'
import { buildDateContext } from '../api/_lib/dateContext.js'

const at = clock => Date.parse(`2026-12-22T${clock}:00-03:00`)
const context = clock => buildDateContext(at(clock), 'America/Santiago')
const create = (sourceText, dateISO, time, title = 'Definir las vacaciones con Ana', extra = {}) =>
  wirePlan([wireAction({ type: 'create_event', sourceText, title, dateISO, time, category: 'personal', ...extra })])
const text = 'definir las vacaciones con Ana a las 10:30'
const made = out => out.actions.map(({ event }) => [event.date, event.time])

test('a las nueve de la noche, «a las 10:30» queda para mañana y ofrece esta noche', async () => {
  for (const day of [days.hoy, days.mañana]) {
    const out = await ask(text, create(text, day, '10:30'), { clientNow: at('21:04'), events: [] })
    assert.deepEqual(made(out), [[days.mañana, '10:30 AM']])
    assert.equal(out.follow_up_question, 'Si es hoy a las 22:30, dímelo y lo cambio.')
    assert.equal(out.calls, 1)
  }
})

test('«hoy… a las 10:30», de noche, es a las 22:30', async () => {
  const said = `hoy tengo que ${text}`
  assert.deepEqual(made(await ask(said, create(said, days.hoy, '10:30'), { clientNow: at('21:04'), events: [] })), [[days.hoy, '10:30 PM']])
})

test('si esa hora todavía no llega, es hoy y sin aclaraciones', async () => {
  const out = await ask(text, create(text, days.hoy, '10:30'), { clientNow: at('09:00'), events: [] })
  assert.deepEqual(made(out), [[days.hoy, '10:30 AM']])
  assert.equal(out.follow_up_question, null)
})

test('un aviso que cae en minutos es para hoy, aunque la IA lo ponga mañana', async () => {
  const said = 'recuérdame la pastilla a las 10:40', reminder = day => create(said, day, '10:40', 'Tomar la pastilla', { type: 'create_reminder' })
  assert.deepEqual(made(await ask(said, reminder(days.mañana), { clientNow: at('10:35'), events: [] })), [[days.hoy, '10:40 AM']])
  assert.deepEqual(made(await ask(said, reminder(days.mañana), { clientNow: at('22:35'), events: [] })), [[days.hoy, '10:40 PM']])
  // Aceptar algo que se ofreció para mañana no lo trae a hoy.
  const offer = [{ role: 'user', content: 'quiero salir a correr' }, { role: 'assistant', content: '¿Te lo agendo mañana a las 11:00?' }]
  const kept = await ask('dale, a las 11', create('dale, a las 11', days.mañana, '11:00', 'Salir a correr'), { clientNow: at('10:35'), events: [], history: offer })
  assert.deepEqual([...kept.actions, ...(kept.proposed_actions || [])].map(({ event }) => event.date), [days.mañana])
})

test('lo que contó como hecho no se pasa a mañana', async () => {
  const said = 'almorcé con Ana a la una'
  const out = await ask(said, create(said, days.hoy, '13:00', 'Almuerzo con Ana'), { clientNow: at('21:04'), events: [] })
  assert.deepEqual(out.actions, [])
  assert.deepEqual(out.proposed_actions.map(({ event }) => [event.date, event.time]), [[days.hoy, '1:00 PM']])
  for (const past of ['me junté con Ana a las 10:30', 'fui al dentista a las 10', 'hoy desayuné a las 9', 'ya comí a las 2']) assert.equal(tellsPast(past), true, past)
  for (const next of [text, 'me juntaré con Ana a las 10', 'café con Ana a las 10', 'José viene a las 10', 'me dijeron que es a las 10', '¿qué tengo a las 10?', 'así que voy a las 10']) assert.equal(tellsPast(next), false, next)
})

test('«no, hoy» cambia el día y la hora de una vez, como sea que lo escriba la IA', async () => {
  const saved = { id: 'e-vacaciones', title: 'Definir las vacaciones con Ana', date: days.mañana, time: '10:30 AM' }
  const history = [{ role: 'user', content: text }, { role: 'assistant', content: 'Listo, Definir las vacaciones con Ana mañana a las 10:30.\nSi es hoy a las 22:30, dímelo y lo cambio.' }]
  for (const message of ['no, hoy', 'es hoy en la noche']) for (const time of ['10:30', '22:30', '21:00', null]) {
    const out = await ask(message, wirePlan([wireAction({ type: 'edit_event', targetEventId: saved.id, sourceText: message, dateISO: days.hoy, time })]),
      { clientNow: at('21:05'), events: [saved], history, discussedEventIds: [saved.id] })
    assert.deepEqual(out.actions.map(action => action.updates), [{ time: '10:30 PM', date: days.hoy }], `${message} · ${time}`)
    assert.equal(out.calls, 1)
  }
})

test('pasar algo a hoy cuando esa hora ya se fue: pregunta la hora, no lo deja en el pasado', async () => {
  const cena = { id: 'e-cena', title: 'Cena con Ana', date: days.mañana, time: '8:00 PM' }
  const out = await ask('pasa la cena con Ana a hoy', wirePlan([wireAction({ type: 'edit_event', targetEventId: cena.id, sourceText: 'pasa la cena con Ana a hoy', dateISO: days.hoy })]),
    { clientNow: at('21:05'), events: [cena], discussedEventIds: [cena.id] })
  assert.deepEqual([...out.actions, ...out.proposed_actions], [])
  assert.equal(out.reply, 'Las 20:00 de hoy ya pasaron. ¿A qué hora lo dejo?')
})

test('la IA recibe las dos opciones solo cuando de verdad hay duda', () => {
  assert.deepEqual(eitherHalf(text, [], context('21:04')), { tonight: '22:30', tomorrow: '10:30' })
  assert.deepEqual(eitherHalf('juntarme con Ana a las 7 y media', [], context('18:30')), { tonight: '19:30', tomorrow: '07:30' })
  for (const [message, clock, history = []] of [[text, '09:00'], [text, '22:40'], ['dentista a las 5', '15:30'], ['fútbol a las 21:00', '21:30'], ['salgo a las 8 de la mañana', '21:04'],
    ['mañana dentista a las 10:30', '21:04'], ['me junté con Ana a las 10:30', '21:04'], ['a las 10:30', '21:04', [{ role: 'user', content: 'el viernes tengo dentista' }]]])
    assert.equal(eitherHalf(message, history, context(clock)), null, `${message} · ${clock}`)
})

test('«recuérdame… a las 9 y media», dicho a las ocho de la noche, es esa noche', async () => {
  const remind = (said, title, day, time, extra = {}) => ask(said, create(said, day, time, title, { type: 'create_reminder' }), { clientNow: at('20:05'), events: [], ...extra })
  for (const day of [days.hoy, days.mañana]) {
    const out = await remind('recuérdame sacar la ropa a las 9 y media', 'Sacar la ropa', day, '09:30')
    assert.deepEqual(made(out), [[days.hoy, '9:30 PM']]); assert.equal(out.follow_up_question, 'Si es mañana a las 09:30, dímelo y lo cambio.')
  }
  // Un trámite a las 9 es de mañana en la mañana, y si dijo de cuál de las dos, no hay nada que aclarar.
  assert.deepEqual(made(await remind('recuérdame llamar al banco a las 9', 'Llamar al banco', days.mañana, '09:00')), [[days.mañana, '9:00 AM']])
  const morning = await remind('recuérdame sacar la ropa a las 9 y media de la mañana', 'Sacar la ropa', days.mañana, '09:30')
  assert.deepEqual(made(morning), [[days.mañana, '9:30 AM']]); assert.equal(morning.follow_up_question, null)
  // «Más ratito» ya dice que es hoy.
  const soon = await remind('a las 9 y media porfa', 'Llamar a mi mamá', days.mañana, '09:30', { history: [{ role: 'user', content: 'avísame más ratito pa llamar a mi mamá' }, { role: 'assistant', content: '¿A qué hora quieres que te avise?' }] })
  assert.deepEqual(made(soon), [[days.hoy, '9:30 PM']]); assert.equal(soon.follow_up_question, null)
})
