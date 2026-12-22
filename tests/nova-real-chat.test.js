// Lo que solo se vio repitiendo pedidos hechos desde un teléfono con días de uso:
// una conversación larga con preguntas y fallas viejas, eventos de hace meses y
// borrados de varios días. La IA contestaba bien con el chat vacío y mal con el lleno.
import test from 'node:test'
import assert from 'node:assert/strict'
import { relevantDiscussed, splitConversation } from '../api/_lib/novaAdvice.js'
import { NOVA_CONTEXT_MARKER, NOVA_REMINDER } from '../api/_lib/novaPrompt.js'
import { novaTierRoute, selectNovaRoutes, shouldEscalateNova } from '../api/_lib/novaRouter.js'
import { prepareNovaRoute } from '../api/_lib/novaRuntime.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { callOpenAINova } from '../api/_lib/openaiNova.js'
import { NOW, ask, days, events, tasks } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const ago = (role, content, minutes) => ({ role, content, at: NOW - minutes * 60_000 })
const FAILED = 'No pude preparar una acción verificable. Inténtalo de nuevo; no se guardó ningún evento.'
const route = (message, extra = {}) => {
  const { body } = sanitizeNovaRequest({ message, events, tasks, clientNow: NOW, clientTimezone: 'America/Santiago', ...extra })
  return prepareNovaRoute(body, buildDateContext(NOW, 'America/Santiago'), selectNovaRoutes(body)[0])
}

test('lo hablado hace rato va como dato y la charla en curso sigue como turnos', () => {
  const morning = [ago('user', 'hola', 200), ago('assistant', '¿Cuánto dura la reunión?', 199)], now = [ago('user', '¿qué tengo hoy?', 3), ago('assistant', 'Dentista a las 18:00.', 2)]
  assert.deepEqual(splitConversation([...morning, ...now], NOW), { earlier: morning, live: now })
  // Sin hora en los mensajes (versiones viejas de la app) no hay nada que separar.
  const undated = morning.map(({ role, content }) => ({ role, content }))
  assert.deepEqual(splitConversation(undated, NOW), { earlier: [], live: undated })
  const sent = route('mañana tengo peluquería a las 4', { history: [...morning, ...now] })
  assert.deepEqual(sent.history.map(item => item.content), ['¿qué tengo hoy?', 'Dentista a las 18:00.'])
  assert.deepEqual(JSON.parse(sent.systemPrompt.split(NOVA_CONTEXT_MARKER)[1]).earlierConversation, ['Persona: hola', 'Focus: ¿Cuánto dura la reunión?'])
})

test('una pregunta de Focus sin contestar sigue abierta aunque pase rato', () => {
  const asked = [ago('user', 'agéndame dentista mañana', 91), ago('assistant', '¿A qué hora es el dentista mañana?', 90)]
  assert.deepEqual(splitConversation(asked, NOW), { earlier: [], live: asked })
  const closed = [ago('user', 'gracias', 91), ago('assistant', 'De nada.', 90)]
  assert.deepEqual(splitConversation(closed, NOW), { earlier: closed, live: [] })
})

test('los avisos de fallas viejas no se le muestran a la IA como ejemplo; el último sí', () => {
  const failed = [ago('user', 'dentista mañana a las 4', 9), ago('assistant', FAILED, 9), ago('user', 'dentista mañana a las 4', 5), ago('assistant', FAILED, 5)]
  assert.deepEqual(splitConversation(failed, NOW).live.map(item => item.content), ['dentista mañana a las 4', 'dentista mañana a las 4', FAILED])
  const advice = [ago('user', 'no me alcanza el tiempo', 3), ago('assistant', 'No puedes con todo hoy: deja el informe para mañana.', 2)]
  assert.equal(splitConversation(advice, NOW).live.length, 2)
})

test('el recordatorio va justo antes del mensaje, y solo si hay conversación que imitar', async () => {
  const history = [ago('user', 'hola', 3), ago('assistant', 'Hola, ¿en qué te ayudo?', 2)]
  assert.equal(route('mañana dentista a las 4', { history }).reminder, NOVA_REMINDER)
  assert.equal(route('mañana dentista a las 4').reminder, '')
  assert.equal(route('mejor a las 6', { history, pendingProposal: { id: 'p1', originalRequest: 'mañana ordenar a las 5', actions: [{ type: 'add_event', event: { title: 'Ordenar', date: days.mañana, time: '5:00 PM' } }] } }).reminder, '')
  const saved = globalThis.fetch, sent = []
  globalThis.fetch = async (_url, options) => { sent.push(JSON.parse(options.body)); return { ok: true, json: async () => ({ status: 'completed', output_text: '{}' }) } }
  try {
    const ready = route('mañana dentista a las 4', { history })
    await callOpenAINova({ ...ready, message: 'mañana dentista a las 4', apiKey: 'offline-test' })
    assert.deepEqual(sent[0].input.slice(-2), [{ role: 'developer', content: NOVA_REMINDER }, { role: 'user', content: 'mañana dentista a las 4' }])
  } finally { globalThis.fetch = saved }
})

test('un evento de hace meses no acompaña el mensaje por una palabra suelta', () => {
  const old = { id: 'viejo', title: 'Después tengo que ir al taller', date: '2026-05-15', time: '1:00 PM' }, all = [old, ...events]
  const kept = (message, history = [], discussedEventIds = ['viejo', 'e-gym']) => relevantDiscussed({ message, history, events: all, discussedEventIds }, { todayISO: days.hoy })
  const unrelated = kept('mañana tengo peluquería a las 4')
  assert.deepEqual(unrelated.discussedEventIds, []); assert.ok(!unrelated.events.includes(old)); assert.equal(unrelated.events.length, events.length)
  const asked = kept('¿cuándo tenía que ir al taller?')
  assert.deepEqual(asked.discussedEventIds, ['viejo']); assert.ok(asked.events.includes(old))
  // Lo recién hablado de estos días sigue acompañando a «muévelo a las 8».
  assert.deepEqual(kept('muévelo a las 8', [{ role: 'user', content: 'el gimnasio' }, { role: 'assistant', content: 'Gimnasio, mañana a las 19:00.' }]).discussedEventIds, ['e-gym'])
})

test('con la hora dicha, o con algo por hacer, preguntar se piensa otra vez como sea que lo escriba', () => {
  const again = (message, reply) => shouldEscalateNova({ route: novaTierRoute('luna'), nextRoute: novaTierRoute('luna', true), body: { message, history: [] }, result: { shouldAskUser: true, reply, validation: { ok: true, issues: [] } } })
  for (const [message, reply] of [['mañana tengo peluquería a las 4', '¿Cuánto debería durar la cita en la peluquería?'], ['mañana tengo peluquería a las 4', '¿Quieres que la agende?'],
    ['mañana tengo peluquería a las 4', '¿Cuánto tiempo reservo?'], ['el 5 de enero a las 3 de la tarde tengo hora con el dermatólogo', '¿De qué año es la cita?'],
    ['tengo que comprar el regalo de la Cata', '¿Quieres que lo deje para hoy o para otra fecha?'], ['hay que pagar la luz', '¿Para cuándo?'], ['necesito llamar al seguro', '¿Qué día?']]) assert.equal(again(message, reply), true, message + reply)
  for (const [message, reply] of [['agéndame una reunión mañana con el profe', '¿A qué hora será?'], ['recuérdame llamar a mi mamá mañana', '¿A qué hora quieres que te avise?'],
    ['¿tengo algo mañana a las 4?', '¿Te refieres a la reunión?'], ['quiero descansar', '¿Qué te gustaría hacer?']]) assert.equal(again(message, reply), false, message)
})

test('«¿qué pasó?» después de una falla propone lo que no se guardó', async () => {
  const history = [ago('user', 'mañana tengo peluquería a las 4', 2), ago('assistant', FAILED, 1)]
  const plan = wirePlan([wireAction({ type: 'create_event', title: 'Peluquería', dateISO: days.mañana, time: '16:00', sourceText: 'mañana tengo peluquería a las 4' })], { userConfirmationText: 'Hubo un error y no quedó guardada.' })
  const out = await ask('¿qué pasó?', plan, { history })
  assert.equal(out.mode, 'proposal'); assert.equal(out.actions.length, 0); assert.equal(out.proposed_actions[0].event.title, 'Peluquería'); assert.equal(out.calls, 1)
  // Sin una falla de por medio, una pregunta no crea nada.
  const calm = await ask('¿qué pasó?', plan, { history: [ago('user', 'hola', 2), ago('assistant', 'Hola, ¿en qué te ayudo?', 1)] })
  assert.equal(calm.actions.length + calm.proposed_actions.length, 0)
})

const drop = id => wireAction({ type: id.startsWith('t-') ? 'delete_task' : 'delete_event', title: '', [id.startsWith('t-') ? 'targetTaskId' : 'targetEventId']: id, dateISO: null })
const all = events.map(event => event.id)
for (const [message, chosen, expected = chosen] of [
  ['borra todo lo de esta semana', all], ['elimina todos mis eventos', all], ['vacía mi semana', all], ['bórrame todo', [...all, 't-banco', 't-regalo', 't-informe']],
  ['borra todos mis pendientes', ['t-banco', 't-regalo', 't-informe']], ['elimina mis tareas', ['t-banco', 't-regalo', 't-informe']],
  ['limpia mi agenda de mañana', ['e-teorias', 'e-gym']], ['borra lo de mañana', ['e-teorias', 'e-gym']], ['cancela mis cosas de mañana', ['e-teorias', 'e-gym']],
  ['borra lo de mañana y lo del jueves', ['e-teorias', 'e-gym', 'e-juan']], ['borra todo menos el dentista', all, all.filter(id => id !== 'e-dentista')],
  ['no borres todo, solo la clase de mañana', ['e-teorias']],
]) test(`«${message}»: se muestra la lista completa y nada se borra sin confirmar`, async () => {
  const out = await ask(message, wirePlan(chosen.map(id => ({ ...drop(id), sourceText: message })), { mode: 'proposal' }))
  assert.equal(out.mode, 'proposal'); assert.equal(out.actions.length, 0); assert.equal(out.calls, 1)
  assert.deepEqual(out.proposed_actions.map(action => action.id), expected)
})

test('borrar algo que no nombró sigue sin proponerse', async () => {
  for (const message of ['borra la reunión con Pedro', 'no borres nada', 'no borres todo']) {
    const out = await ask(message, wirePlan([{ ...drop('e-dentista'), sourceText: message }], { mode: 'proposal' }))
    assert.equal(out.actions.length + out.proposed_actions.length, 0, message)
  }
})
