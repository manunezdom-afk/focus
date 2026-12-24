import test from 'node:test'
import assert from 'node:assert/strict'
import { birthdayMemory, birthdayNote, daysSaid, mentionsBirthday } from '../api/_lib/birthdays.js'
import { executeNovaRequest } from '../api/_lib/novaRuntime.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const todayISO = '2026-12-24' // jueves
const kept = (message, memoryValue, extra = {}) => birthdayMemory({ memoryKey: 'cumple_x', memoryValue }, { message, todayISO, ...extra })?.value

test('se reconoce cuando habla de un cumpleaños', () => {
  for (const text of ['el cumpleaños de mi mamá es el 5 de marzo', 'mi hermana ana cumple el 12 de enero', 'Diego está de cumple el sábado', 'mi papá cumplió 60 ayer', 'ana va a cumplir 30 el lunes']) assert.ok(mentionsBirthday(text), text)
  for (const text of ['espero que cumpla su palabra', 'mi jefe no cumple con los plazos', 'agenda reunión el sábado']) assert.ok(!mentionsBirthday(text), text)
})

test('los días que nombra, en la fecha que son', () => {
  const said = text => daysSaid(text, todayISO).map(({ day, month, year }) => [day, month, ...(year ? [year] : [])].join('/'))
  assert.deepEqual(said('el 12 de enero'), ['12/1'])
  assert.deepEqual(said('nació el 1 de setiembre de 1998'), ['1/9/1998'])
  assert.deepEqual(said('el primero de mayo y el 3/6'), ['1/5', '3/6'])
  assert.deepEqual(said('es el sábado'), ['26/12'])
  assert.deepEqual(said('es el jueves'), ['31/12'], 'el jueves dicho un jueves es el próximo')
  assert.deepEqual(said('es mañana'), ['25/12'])
  assert.deepEqual(said('es pasado mañana'), ['26/12'])
  assert.deepEqual(said('fue ayer'), ['23/12'])
  assert.deepEqual(said('en la mañana no puedo'), [])
  assert.deepEqual(said('el 31 de febrero'), [])
})

test('queda escrito siempre igual, con el día que dijo la persona', () => {
  assert.equal(kept('mi hermana ana cumple el 12 de enero', 'Ana, tu hermana, cumple años el 12 de enero'), 'Ana, tu hermana, cumple años el 12 de enero')
  assert.equal(kept('el sábado es el cumpleaños de mi mamá', 'Tu mamá cumple años el 27 de diciembre'), 'Tu mamá cumple años el 26 de diciembre', 'la cuenta la hace el código')
  assert.equal(kept('mi papá cumple 60 el 3 de abril', 'Tu papá cumple años el 3 de abril'), 'Tu papá cumple años el 3 de abril de 1967')
  assert.equal(kept('mi papá cumplió 60 ayer', 'Tu papá cumple años el 23 de diciembre'), 'Tu papá cumple años el 23 de diciembre de 1966')
  assert.equal(kept('mi hermana tiene 20 y cumple el 5 de marzo', 'Tu hermana cumple años el 5 de marzo'), 'Tu hermana cumple años el 5 de marzo de 2006')
  assert.equal(kept('diego cumple el 3 de mayo', 'Diego cumple años el 3 de mayo de 1990'), 'Diego cumple años el 3 de mayo', 'un año que nadie dijo')
  assert.equal(kept('diego nació el 3 de mayo de 1990, para que me avises de su cumple', 'Diego cumple años el 3 de mayo de 1990'), 'Diego cumple años el 3 de mayo de 1990')
  assert.equal(kept('mi hermana cumple el 12 de enero', 'Valentina, tu hermana, cumple años el 12 de enero'), 'Tu hermana cumple años el 12 de enero', 'un nombre inventado')
  assert.equal(kept('mi hermana cumple el 12 de enero', 'Ana, tu hermana, cumple años el 12 de enero', { memories: ['gente_ana: Ana es tu hermana'] }), 'Ana, tu hermana, cumple años el 12 de enero')
  assert.equal(kept('ana cumple el 12 de enero y diego el 3 de mayo', 'Diego cumple años el 3 de mayo', { alone: false }), 'Diego cumple años el 3 de mayo')
  assert.equal(kept('mi mamá cumple en navidad', 'Tu mamá cumple años el 25 de diciembre'), 'Tu mamá cumple años el 25 de diciembre')
  assert.equal(kept('el 12 de enero', 'Ana cumple años el 12 de enero', { history: [{ role: 'user', content: 'anota el cumple de ana' }, { role: 'assistant', content: '¿Qué día cumple años Ana?' }] }), 'Ana cumple años el 12 de enero')
  for (const value of ['Ana es tu hermana', 'Ana cumple años pronto', '']) assert.equal(kept('ana cumple años', value), undefined, value)
  assert.equal(kept('agenda reunión con ana el 12 de enero', 'Ana cumple años el 12 de enero'), undefined, 'nadie habló de un cumpleaños')
  assert.equal(birthdayMemory({ memoryKey: 'cumple_1', memoryValue: 'Ana María, tu hermana, cumple años el 12 de enero' }, { message: 'mi hermana ana maría cumple el 12 de enero', todayISO }).key, 'cumple_ana_maria')
  assert.equal(birthdayMemory({ memoryKey: 'cumple_1', memoryValue: 'Tu mamá cumple años el 5 de marzo' }, { message: 'mi mamá cumple el 5 de marzo', todayISO }).key, 'cumple_mama')
})

test('la indicación va solo si cuenta un día sin hora', () => {
  assert.match(birthdayNote('mi hermana cumple el 12 de enero', todayISO), /cumple_<nombre>/)
  assert.match(birthdayNote('el 12 de enero', todayISO, [{ role: 'assistant', content: '¿Qué día está de cumpleaños Ana?' }]), /cumple_/)
  assert.match(birthdayNote('el cumpleaños de ana es el 13, no el 12', todayISO, [], ['cumple_ana: Ana cumple años el 12 de enero.']), /misma memoryKey/)
  assert.match(birthdayNote('borra el cumpleaños de ana', todayISO, [], ['cumple_ana: Ana cumple años el 12 de enero.']), /forget_memory/)
  assert.match(birthdayNote('mi mamá cumple el 5 de enero, agéndame comprar el regalo el sábado a las 11', todayISO), /cumple_<nombre>/)
  assert.equal(birthdayNote('¿Qué le regalo a Ana, mi hermana? Cumple 30 el sábado. Le gusta: el café.', todayISO, [], ['cumple_ana: Ana, tu hermana, cumple años el 26 de diciembre (cumple 30).']), '', 'ya lo sabe')
  for (const text of ['el sábado a las 9 es el cumpleaños de mi mamá', '¿cuándo es el cumpleaños de Ana?', 'agenda reunión el sábado', 'cumpleaños de Tomás el viernes a las 8']) assert.equal(birthdayNote(text, todayISO), '', text)
})

test('contado en el chat queda en su lista, y una lista de ideas baja de línea', async t => {
  const saved = process.env.OPENAI_API_KEY; process.env.OPENAI_API_KEY = 'offline-test'
  t.after(() => { saved === undefined ? delete process.env.OPENAI_API_KEY : process.env.OPENAI_API_KEY = saved })
  t.mock.method(console, 'info', () => {})
  const status = { focus_ai_admit: 'admitted', focus_ai_begin_attempt: 'started', focus_ai_settle_attempt: 'settled', focus_ai_consume: 'ok', focus_ai_finish: 'completed' }
  const admin = { rpc: async name => ({ data: { status: status[name], lease_id: 'l', budget_level: 'normal' } }) }
  const ask = async (message, plan, extra = {}) => (await executeNovaRequest({ admin, userId: 'u', requestId: 'r', plan: 'free', track: async () => ({ ok: true }),
    body: sanitizeNovaRequest({ message, birthdays: true, clientNow: Date.parse('2026-12-24T13:00:00Z'), clientTimezone: 'America/Santiago', ...extra }).body,
    callProviders: { openai: async () => ({ output_text: JSON.stringify(plan), usage: { input_tokens: 1000, output_tokens: 100, input_tokens_details: { cached_tokens: 0, cache_write_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } } }) } })).body
  const save = (memoryKey, memoryValue) => wireAction({ type: 'save_memory', memoryKey, memoryValue, memoryCategory: 'personAlias', sourceText: 'mi hermana ana cumple el 12 de enero' })
  const told = await ask('mi hermana ana cumple el 12 de enero', wirePlan([save('cumple_ana', 'Ana, tu hermana, cumple años el 12 de enero')]))
  assert.deepEqual(told.actions.map(action => action.memory), [{ key: 'cumple_ana', value: 'Ana, tu hermana, cumple años el 12 de enero', category: 'preference' }])
  // Ya lo sabía: no se anota otra vez.
  const again = await ask('mi hermana ana cumple el 12 de enero', wirePlan([save('cumple_ana', 'Ana, tu hermana, cumple años el 12 de enero')]), { userMemories: ['cumple_ana: Ana, tu hermana, cumple años el 12 de enero (cumple 30).'] })
  assert.deepEqual(again.actions, [])
  const ideas = await ask('dame ideas de regalo', { ...wirePlan([]), mode: 'chat_only', userConfirmationText: '1. Café\\n2. Una planta' })
  assert.equal(ideas.reply, '1. Café\n2. Una planta')
})
