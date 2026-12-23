// La persona contesta a un mensaje que Focus escribió por su cuenta: «¿Cómo te fue en la
// reunión? ¿Pudiste plantear lo que necesitabas?» → «si pude hacerlo». Visto por el dueño
// el 23-12: la IA no sabía de qué reunión hablaba y solo contestaba «¡Bien hecho!».
import test from 'node:test'
import assert from 'node:assert/strict'
import { followUpSubject, followUpNote } from '../api/_lib/novaFollowUp.js'
import { executeNovaRequest, prepareNovaRoute } from '../api/_lib/novaRuntime.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { selectNovaRoutes } from '../api/_lib/novaRouter.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { buildNovaSystemPrompt } from '../api/_lib/novaPrompt.js'
import { buildPersonalityBlock } from '../api/_lib/personality.js'
import { wirePlan } from './helpers/novaFixtures.js'

const TZ = 'America/Santiago'
const NOW = Date.parse('2026-12-22T19:30:00Z') // martes 22, 16:30 en Santiago
const context = buildDateContext(NOW, TZ)
// Todo inventado: ni las personas ni las reuniones existen.
const events = [
  { id: 'e-camila', title: 'Reunión con Camila', date: '2026-12-22', time: '2:00 PM', endTime: '3:00 PM' },
  { id: 'e-almuerzo', title: 'Almuerzo con Tomás', date: '2026-12-22', time: '12:30 PM', endTime: '1:30 PM' },
  { id: 'e-gym', title: 'Gimnasio', date: '2026-12-22', time: '7:00 PM' },
  { id: 'e-dentista', title: 'Dentista', date: '2026-12-23', time: '10:00 AM' },
]
const asked = (content, minutesAgo = 20) => ({ role: 'assistant', content, at: NOW - minutesAgo * 60_000 })
const note = '¿Cómo te fue en la reunión? ¿Pudiste plantear lo que necesitabas?'
const body = (message, history, extra = {}) => sanitizeNovaRequest({ message, history, events, tasks: [], clientNow: NOW, clientTimezone: TZ, ...extra }).body

test('la pregunta por la reunión se une a la reunión que terminó, no al almuerzo ni a lo que viene', () => {
  const found = followUpSubject(body('si pude hacerlo', [asked(note)]), context)
  assert.equal(found.event?.id, 'e-camila')
  assert.equal(found.question, note)
  // Lo que viene después de la pregunta no la esconde.
  assert.equal(followUpSubject(body('bien', [asked('¿Cómo te fue en la reunión? Cuéntame cuando puedas.')]), context).event?.id, 'e-camila')
})

test('sin nombrar la actividad, es la última que terminó; nunca una que todavía no pasa', () => {
  const found = followUpSubject(body('bien, salió todo', [asked('¿Cómo te fue?')]), context)
  assert.equal(found.event?.id, 'e-camila')
  const early = followUpSubject(body('bien', [asked('¿Cómo te fue?', 200)]), context) // 13:10: aún no termina la reunión
  assert.equal(early.event, null)
})

test('solo cuenta si lo último del chat es una pregunta de Focus por algo que ya pasó', () => {
  assert.equal(followUpSubject(body('si pude hacerlo', [asked('¿Te lo agendo a las 18:00?')]), context), null)
  assert.equal(followUpSubject(body('si pude hacerlo', [asked(note), { role: 'user', content: 'ok', at: NOW - 60_000 }]), context), null)
  assert.equal(followUpSubject(body('si pude hacerlo', []), context), null)
})

test('la nota dice de qué actividad se trata, pide seguir la charla y no inventar', () => {
  const text = followUpNote({ question: note, event: { title: 'Reunión con Camila', date: '2026-12-22', time: '2:00 PM' } }, context)
  assert.match(text, /«Reunión con Camila» \(hoy martes a las 2:00 PM\)/)
  assert.match(text, /nunca solo «¡Bien hecho!»/)
  assert.match(text, /No inventes qué pasó/)
  assert.equal(followUpNote({}, context), '')
})

test('el pedido a la IA lleva la reunión como conversada, la nota y los huecos libres', async t => {
  const saved = process.env.OPENAI_API_KEY; process.env.OPENAI_API_KEY = 'offline-test'
  t.after(() => { saved === undefined ? delete process.env.OPENAI_API_KEY : process.env.OPENAI_API_KEY = saved })
  const admin = { rpc: async name => ({ data: { focus_ai_admit: { status: 'admitted', lease_id: 'l', budget_level: 'normal' }, focus_ai_begin_attempt: { status: 'started', budget_level: 'normal' },
    focus_ai_settle_attempt: { status: 'settled' }, focus_ai_consume: { status: 'ok' }, focus_ai_finish: { status: 'completed' } }[name] }) }
  const usage = { input_tokens: 900, output_tokens: 90, input_tokens_details: { cached_tokens: 0, cache_write_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } }
  const reply = '¡Qué bien que pudiste plantearlo en la reunión con Camila! ¿Quedó algún acuerdo o algo por hacer? Te lo anoto.'
  let seen
  const out = await executeNovaRequest({ admin, userId: 'synthetic-user', requestId: 'req-follow', plan: 'free', track: async () => ({ ok: true }),
    body: body('si pude hacerlo', [asked(note)], { novaPersonality: 'cercana' }),
    callProviders: { openai: async request => { seen = request; return { status: 'completed', output_text: JSON.stringify(wirePlan([], { mode: 'chat_only', userConfirmationText: reply })), usage } } } })
  assert.match(seen.reminder, /sobre «Reunión con Camila»/)
  assert.match(seen.systemPrompt, /"discussedEventIds":\["e-camila"\]/)
  assert.match(seen.systemPrompt, /"freeSlots"/)
  assert.match(seen.systemPrompt, /TONO \(elegido por la persona en Ajustes: cercano\)/)
  assert.equal(out.body.reply, reply)
  assert.deepEqual([out.body.actions, out.body.proposed_actions], [[], []])
})

test('un mensaje cualquiera no recibe la nota', () => {
  const plain = body('mañana tengo gym a las 7', [{ role: 'user', content: 'hola', at: NOW - 120_000 }, asked('Hola, ¿en qué te ayudo?', 1)])
  const route = prepareNovaRoute({ ...plain, followUp: followUpSubject(plain, context) }, context, selectNovaRoutes(plain)[0])
  assert.doesNotMatch(route.reminder, /Contesta a tu mensaje/)
})

test('el tono elegido en Ajustes llega al prompt, y sin tono el prompt queda como antes', () => {
  const base = { tz: TZ, todayISO: '2026-12-22', currentTime24: '16:30' }
  const without = buildNovaSystemPrompt(base)
  assert.doesNotMatch(without, /TONO/)
  for (const [id, word] of [['focus', 'directo'], ['cercana', 'cercano'], ['estrategica', 'estratégico'], ['otra', 'directo']]) {
    const prompt = buildNovaSystemPrompt({ ...base, personality: buildPersonalityBlock(id) })
    assert.match(prompt, new RegExp(`Ajustes: ${word}\\)`))
    // El tono va con las instrucciones fijas, antes de los datos de la persona.
    assert.ok(prompt.indexOf('TONO') < prompt.indexOf('CONTEXTO DEL USUARIO'))
    assert.doesNotMatch(buildPersonalityBlock(id), /Listo, agend/)
  }
})
