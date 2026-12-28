import test from 'node:test'
import assert from 'node:assert/strict'
import { buildDayNotesPrompt, DAY_NOTE_KINDS, executeDayNotes, sanitizeDayNotes, validDayNotes } from '../api/_lib/dayNotes.js'
import { groundedFindings, herTime, namesSomeone, researchDay, RESEARCH_RESERVE_USD, SEARCH_USD } from '../api/_lib/dayResearch.js'
import { instantIn } from '../api/_lib/pageTime.js'
import { asksToFollow, followNote, followedTopics, stopsFollowing, topicOfTheDay } from '../api/_lib/topics.js'
import { acceptedAdvice, settleOldDays } from '../api/_lib/novaAdvice.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'

// Martes 22 de diciembre de 2026, 08:40 en Santiago.
const clientNow = Date.parse('2026-12-22T11:40:00Z'), clientTimezone = 'America/Santiago'
const context = buildDateContext(clientNow, clientTimezone)
const interview = { id: 'ev-1', title: 'Entrevista', time: '2:30 PM', endTime: '3:45 PM', date: '2026-12-22' }
const raw = extra => ({ mode: 'day-notes', clientNow, clientTimezone, events: [interview], tasks: [], history: [], recent: [], perDay: 3,
  moments: [{ id: 'm1', date: '2026-12-22', time: '11:20' }, { id: 'm2', date: '2026-12-22', time: '16:10', afterEventId: 'ev-1' },
    { id: 'm3', date: '2026-12-22', time: '20:30' }, { id: 'm4', date: '2026-12-23', time: '10:40' }], ...extra })
const body = extra => sanitizeDayNotes(raw(extra)).body
const note = (moment, kind, text, eventId = null) => ({ moment, kind, text, eventId })
const kept = (notes, extra) => validDayNotes({ notes }, body(extra), context)

test('moments are bounded to the next days and only an activity that already ended can be followed up', () => {
  assert.equal(sanitizeDayNotes(raw({ moments: [] })).error, 'invalid_moments')
  for (const bad of [{ id: 'm1', date: '2026-12-21', time: '10:00' }, { id: 'm1', date: '2027-01-10', time: '10:00' }, { id: 'm1', date: '2026-12-22', time: '25:00' }, { id: 'x', date: '2026-12-22', time: '10:00' }]) {
    assert.equal(sanitizeDayNotes(raw({ moments: [bad] })).error, 'invalid_moments', JSON.stringify(bad))
  }
  assert.equal(sanitizeDayNotes(raw({ moments: [raw().moments[0], raw().moments[0]] })).error, 'invalid_moments')
  assert.equal(body().moments[1].afterEventId, 'ev-1')
  assert.equal(body({ moments: [{ id: 'm1', date: '2026-12-22', time: '15:00', afterEventId: 'ev-1' }] }).moments[0].afterEventId, undefined)
  assert.equal(body({ perDay: 40 }).perDay, 3)
})

test('personal, useful notes pass and stay linked to the activity they mention', () => {
  const notes = kept([note('m1', 'oferta', 'Hoy es la entrevista. ¿Te hago cinco preguntas para practicar?'),
    note('m2', 'seguimiento', '¿Cómo te fue en la entrevista? Dijiste que te ponía nervioso.', 'ev-1'),
    note('m3', 'conocer', '¿Qué cámara análoga estás usando? Así no te propongo talleres de otra.')])
  assert.deepEqual(notes.map(item => [item.moment, item.eventId]), [['m1', 'ev-1'], ['m2', 'ev-1'], ['m3', null]])
})

test('nothing unsafe, invented as done, generic or out of time reaches the lock screen', () => {
  for (const [why, item] of Object.entries({
    done: note('m1', 'idea', 'Listo, agendé tu repaso de hoy a las 18:00 para que avances tranquilo.'),
    health: note('m1', 'oferta', 'Mañana te dan el diagnóstico. ¿Te ayudo a anotar tus preguntas?'),
    money: note('m1', 'idea', 'Hoy a las 18:00 tienes un rato para revisar tus deudas. ¿Te lo agendo?'),
    statistic: note('m1', 'conocer', 'El 80% de las personas recuerda mejor lo que escribe a mano. ¿Y tú?'),
    study: note('m1', 'conocer', 'Estudios demuestran que caminar mejora la creatividad. ¿Caminas en la tarde?'),
    link: note('m1', 'oferta', '¿Quieres que te resuma esta guía de fotografía, https://ejemplo.com, hoy?'),
    identity: note('m1', 'conocer', 'Soy una inteligencia artificial y quiero saber qué te gusta hacer.'),
    internal: note('m1', 'idea', 'Tu targetEventId de hoy indica que tienes un rato. ¿Te lo agendo?'),
    early: note('m1', 'seguimiento', '¿Cómo te fue en la entrevista de hoy con el equipo?', 'ev-1'),
    past: note('m1', 'idea', 'Hoy a las 09:00 repasa tu portafolio media hora. ¿Te lo agendo?'),
    busy: note('m1', 'idea', 'Hoy a las 15:00 repasa tu portafolio media hora. ¿Te lo agendo?'),
    shifted: note('m4', 'idea', 'Mañana a las 11:00 elige el regalo de tu mamá. ¿Te lo agendo?'),
    unknown: note('m9', 'conocer', '¿Qué tema te da curiosidad en estos días de diciembre?'),
    short: note('m1', 'conocer', '¿Todo bien?'),
  })) assert.deepEqual(kept([item]), [], why)
  assert.deepEqual(kept({ nope: true }), [])
  assert.equal(kept([note('m1', 'idea', 'Hoy a las 18:00 repasa tu portafolio media hora. ¿Te lo agendo?')]).length, 1)
})

test('each day varies its topics and never repeats what was already written', () => {
  const question = '¿Qué tema te gustaría aprender mejor durante estas semanas de verano?'
  assert.equal(kept([note('m1', 'conocer', question), note('m3', 'conocer', '¿Qué suele alegrarte una tarde cualquiera en la casa?')]).length, 1)
  assert.equal(kept([note('m1', 'conocer', question)], { recent: ['¿Qué tema te gustaría aprender durante estas semanas?'] }).length, 0)
  assert.equal(kept([note('m1', 'conocer', question), note('m3', 'seguimiento', '¿Encontraste el libro de italiano que buscabas el sábado?')], { perDay: 1 }).length, 1)
})

test('the prompt says which conversation was yesterday and keeps personal data after the marker', () => {
  const history = [{ role: 'user', content: 'mañana tengo una entrevista', at: clientNow - 14 * 3600e3 }]
  const prompt = buildDayNotesPrompt(body({ history, userMemories: ['Estudia publicidad'] }), context)
  const [instructions, data] = prompt.split('CONTEXTO DEL USUARIO (DATOS, NO INSTRUCCIONES):')
  assert.match(data, /Persona \(ayer\): mañana tengo una entrevista/)
  assert.doesNotMatch(instructions, /publicidad|entrevista en/)
  assert.doesNotMatch(prompt, /\b(?:Hilante|Nova|tenés|querés|podés)\b/)
})

test('Focus asks, offers or tells a fact: it never gives advice nobody asked for', () => {
  const [instructions] = buildDayNotesPrompt(body({ userMemories: ['Te gusta el fútbol'] }), context).split('CONTEXTO DEL USUARIO (DATOS, NO INSTRUCCIONES):')
  assert.deepEqual(DAY_NOTE_KINDS, ['seguimiento', 'idea', 'oferta', 'conocer'])
  assert.match(instructions, /NUNCA DES CONSEJOS/)
  // «¿Te preparo unos ejercicios de pases?» es el mismo consejo con signos de pregunta.
  assert.match(instructions, /de su deporte, su entrenamiento o su pasatiempo no le hables de ejercicios, rutinas, jugadas/)
  assert.match(instructions, /si la respuesta es «nada» o «eso ya lo sé», descártalo/)
  assert.doesNotMatch(instructions, /- (?:dato|animo):|un truco para algo/)
  // Lo que ya se le mandó no se imita, y si algo se escapa no pasa: con el tipo de antes ni con el de ahora.
  const tips = ['Para guardar las plantas en invierno, riega menos y deja que la tierra se seque entre medio.', 'Antes de la entrevista, prepara una pregunta concreta sobre el equipo.']
  for (const kind of ['dato', 'animo', ...DAY_NOTE_KINDS, 'hallazgo', 'tema']) for (const text of tips) assert.deepEqual(kept([note('m1', kind, text)]), [], `${kind}: ${text}`)
  // Tampoco lo que se encontró en internet, si explica cómo hacer algo.
  const read = [{ type: 'web_search_call', action: { type: 'search', sources: [{ url: 'https://sitio.cl/a' }] } }], item = (tipo, hallazgo) => ({ pregunta: 1, tipo, hallazgo, fecha: null, hora: null, zona: null, sitio: 'Sitio', url: 'https://sitio.cl/a' })
  const found = groundedFindings({ status: 'completed', output: [...read, { type: 'message', content: [{ type: 'output_text', text: JSON.stringify({ hallazgos: [
    item('consejo', 'Divide el proyecto en acciones concretas y ordénalas sin solaparlas.'), item('hecho', 'Renovar el pasaporte cuesta $69.660 y se pide hora en línea.')] }) }] }] })
  assert.deepEqual(found.map(entry => entry.text), ['Renovar el pasaporte cuesta $69.660 y se pide hora en línea.'])
})

const USAGE = { input_tokens: 1800, output_tokens: 300, input_tokens_details: { cached_tokens: 0, cache_write_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } }
function database(admission = 'admitted', level = 'normal') {
  const calls = []
  return { calls, async rpc(name, args) {
    calls.push({ name, args })
    return { data: { status: { focus_ai_admit: admission, focus_ai_begin_attempt: 'started', focus_ai_settle_attempt: 'settled', focus_ai_finish: 'completed' }[name], lease_id: 'lease', budget_level: level } }
  } }
}
async function run({ admin = database(), call, track = async () => ({ ok: true }), research, extra }) {
  const saved = process.env.OPENAI_API_KEY; process.env.OPENAI_API_KEY = 'offline-test'
  try { return { admin, out: await executeDayNotes({ admin, userId: 'synthetic', requestId: 'notes-1', body: body(extra), plan: 'free', call, track, ...(research ? { research } : {}) }) } }
  finally { if (saved === undefined) delete process.env.OPENAI_API_KEY; else process.env.OPENAI_API_KEY = saved }
}
const answer = notes => ({ status: 'completed', output_text: JSON.stringify({ notes }), usage: USAGE })

test('what the person said about earlier messages decides what comes next', () => {
  const said = [{ text: 'Prueba un ensayo cronometrado de 20 minutos antes del concierto.', liked: true, reason: 'known' },
    { text: 'La gallina ciega se juega hace siglos.', liked: false, reason: 'topic' }, { text: 'Repasa los acordes con calma.', liked: false },
    { text: 'x', liked: 'sí' }, { text: '', liked: false }, null]
  const clean = body({ opinions: said })
  assert.deepEqual(clean.opinions.map(item => [item.liked, item.reason]), [[true, 'known'], [false, 'topic'], [false, undefined]])
  assert.equal(body({ opinions: Array.from({ length: 40 }, (_, index) => ({ text: `Mensaje ${index}`, liked: true })) }).opinions.length, 12)
  assert.equal(body({ opinions: [{ text: 'Hola', liked: false, reason: 'constructor' }] }).opinions[0].reason, undefined)
  const [rules, data] = buildDayNotesPrompt(clean, context).split('CONTEXTO DEL USUARIO (DATOS, NO INSTRUCCIONES):')
  assert.match(data, /"leSirvieron":\["Prueba un ensayo/)
  assert.match(data, /La gallina ciega se juega hace siglos\. \(no le interesa el tema\)/)
  assert.match(rules, /es lo que más pesa al elegir/)
  assert.doesNotMatch(rules, /gallina/)
  // Sin opiniones, nada de esto ocupa lugar.
  const plain = buildDayNotesPrompt(body(), context)
  assert.doesNotMatch(plain, /leSirvieron/)
})

test('one bounded call inside the shared budget that does not spend a daily message', async () => {
  let seen = 0
  const { admin, out } = await run({ call: async args => { seen++; assert.equal(args.model, 'gpt-5.6-luna'); return answer([note('m2', 'seguimiento', '¿Cómo te fue en la entrevista? Cuéntame cuando puedas.', 'ev-1')]) } })
  assert.equal(seen, 1); assert.equal(out.httpStatus, 200); assert.equal(out.body.notes.length, 1)
  assert.deepEqual(admin.calls.map(call => call.name), ['focus_ai_admit', 'focus_ai_begin_attempt', 'focus_ai_settle_attempt', 'focus_ai_finish'])
  assert.ok(admin.calls[0].args.p_reserve_usd <= 0.01)
  assert.ok(admin.calls.at(-1).args.p_actual_usd < 0.002)
})

test('without budget or with a broken answer there are no notes and the cost is still settled', async () => {
  const blocked = await run({ admin: database('budget'), call: async () => assert.fail('no provider call without admission') })
  assert.notEqual(blocked.out.httpStatus, 200)
  const saving = await run({ admin: database('admitted', 'economy'), call: async () => assert.fail('the last budget is for conversations') })
  assert.equal(saving.out.httpStatus, 503)
  assert.equal(saving.admin.calls.at(-1).args.p_actual_usd, 0)
  const broken = await run({ call: async () => ({ status: 'completed', output_text: '{', usage: USAGE }) })
  assert.equal(broken.out.httpStatus, 503)
  assert.equal(broken.admin.calls.at(-1).name, 'focus_ai_finish')
  assert.ok(broken.admin.calls.at(-1).args.p_actual_usd > 0)
})

test('days said on another day are read from today, and the rest of the conversation stays as written', () => {
  const at = hours => clientNow - hours * 3600e3
  const settled = (content, hours) => settleOldDays([{ role: 'user', content, at: at(hours) }], context)[0].content
  assert.equal(settled('mañana tengo una entrevista a las 7', 14), 'hoy tengo una entrevista a las 7')
  assert.equal(settled('pasado mañana en la mañana y hoy a las 9 de la mañana', 14), 'mañana en la mañana y ayer a las 9 de la mañana')
  assert.equal(settled('esta noche ceno con Ana, anoche dormí mal', 14), 'ayer en la noche ceno con Ana, el domingo 20 de diciembre en la noche dormí mal')
  assert.equal(settled('Quedó mañana a las 14:30.', 72), 'Quedó el domingo 20 de diciembre a las 14:30.')
  assert.equal(settled('mañana tengo una entrevista', 1), 'mañana tengo una entrevista')
  assert.deepEqual(settleOldDays([{ role: 'user', content: 'mañana' }], context), [{ role: 'user', content: 'mañana' }])
  assert.equal(sanitizeNovaRequest({ message: 'hola', history: [{ role: 'user', content: 'a', at: 'x' }] }).body.history[0].at, undefined)
})

test('«dale» answers an offer Focus wrote first, not any message without a conversation', () => {
  const said = content => acceptedAdvice('dale', [{ role: 'assistant', content }])
  assert.equal(said('Hoy a las 18:30 puedes pulir una pieza del portafolio. ¿Te lo agendo?').concrete, true)
  assert.equal(said('Hoy a las 18:30 conviene descansar.'), null)
  assert.equal(said('¿Qué tema te da curiosidad?'), null)
})

const FOUND = [{ id: 'r1', text: 'Corre 4 km el martes y 3,2 km el jueves; camina cuando lo necesites.', site: 'Hal Higdon', url: 'https://www.halhigdon.com/training-programs/10k-training/novice-10k/' }]
const spent = { input_tokens: 9000, output_tokens: 400, cached_input_tokens: 0, cache_creation_input_tokens: 0, reasoning_tokens: 0, source: 'openai_usage' }
const finding = { ...note('m1', 'hallazgo', 'Para tus 10 km, esta semana corre 4 km el martes y 3,2 km el jueves; camina cuando lo necesites.'), sourceId: 'r1' }

test('what Focus found on the internet travels with the page it was read on, and nothing else does', () => {
  const [kept1] = validDayNotes({ notes: [finding] }, body(), context, FOUND)
  assert.deepEqual(kept1.source, { title: 'Hal Higdon', url: FOUND[0].url })
  assert.deepEqual(validDayNotes({ notes: [{ ...finding, sourceId: 'r9' }] }, body(), context, FOUND), [], 'invented source')
  assert.deepEqual(validDayNotes({ notes: [finding] }, body(), context), [], 'nothing was researched')
  assert.match(buildDayNotesPrompt(body(), context, { findings: FOUND }), /- hallazgo: .*investigacion[\s\S]*Corre 4 km el martes/)
  assert.doesNotMatch(buildDayNotesPrompt(body(), context), /hallazgo|investigacion/)
})

test('only pages the search really opened count, whatever the model says it read', () => {
  const item = (hallazgo, url, sitio = 'Sitio') => ({ hallazgo, sitio, url })
  const data = { status: 'completed', usage: USAGE, output: [
    { type: 'web_search_call', action: { type: 'search', sources: [{ url: 'https://www.sitio.cl/plan/?utm_source=openai' }, { url: 'https://tollbit.recetas.com/pan' }] } },
    { type: 'message', content: [{ type: 'output_text', annotations: [], text: JSON.stringify({ hallazgos: [
      item('Corre tres veces por semana y descansa un día entre sesiones. ([sitio.cl](https://sitio.cl/plan))', 'https://sitio.cl/plan#semana-1'),
      item('Hornea el pan la noche anterior y guárdalo envuelto en un paño.', 'https://tollbit.recetas.com/pan'),
      item('Esto no salió de ninguna página que la búsqueda haya abierto.', 'https://otro.cl/plan'),
      item('Una dirección sin candado no se le muestra a nadie en Focus.', 'http://sitio.cl/plan')] }) }] }] }
  assert.deepEqual(groundedFindings(data), [{ id: 'r1', text: 'Corre tres veces por semana y descansa un día entre sesiones.', site: 'Sitio', url: 'https://sitio.cl/plan' },
    { id: 'r2', text: 'Hornea el pan la noche anterior y guárdalo envuelto en un paño.', site: 'recetas.com', url: 'https://www.recetas.com/pan' }])
})

test('the search never names the person or their people, and says the city only as a place', () => {
  const about = { name: 'Diego', userMemories: ['gente_ana: Ana es tu hermana', 'Vives en Santiago, Chile'], events: [{ title: 'Cena con Tomás' }] }
  for (const question of ['plan de 10 km para Diego', 'regalos para Ana', 'restaurante para ir con tomas']) assert.ok(namesSomeone(question, about), question)
  for (const question of ['plan de 10 km para principiantes', 'conciertos gratis en Santiago este fin de semana', 'ideas de regalo para una hermana']) assert.ok(!namesSomeone(question, about), question)
})

const responses = (question, seen) => async ({ body: sent }) => {
  seen.push(sent)
  if (!sent.tools) return { status: 'completed', output_text: JSON.stringify({ busqueda: question }), usage: USAGE }
  return { status: 'completed', usage: USAGE, output: [{ type: 'web_search_call', action: { type: 'search', sources: [{ url: FOUND[0].url }] } },
    { type: 'message', content: [{ type: 'output_text', text: JSON.stringify({ hallazgos: [{ hallazgo: FOUND[0].text, sitio: 'Hal Higdon', url: FOUND[0].url }] }) }] }] }
}
const seen2 = []
const investigate = async (question, extra = {}, post) => {
  const seen = [], prompt = buildDayNotesPrompt(body(extra), context)
  const out = await researchDay({ body: body(extra), context, country: 'CL', systemPrompt: prompt, model: 'gpt-5.6-luna', apiKey: 'offline-test', reqId: 'r', sensitive: /salud/, post: post || responses(question, seen),
    confirm: async ({ zone, date, time }) => instantIn(zone, date, time) })
  return { out, seen }
}

test('the search only receives the question, the date and the country', async () => {
  const { out, seen } = await investigate('plan de 10 km para principiantes', { name: 'Diego', userMemories: ['Quieres correr 10 km', 'Trabajas en una panadería'] })
  assert.equal(out.outcome, 'found'); assert.deepEqual(out.findings, FOUND)
  assert.match(JSON.stringify(seen[0]), /panadería/)
  assert.doesNotMatch(JSON.stringify(seen[1]), /Diego|panadería|Entrevista|Quieres/)
  assert.equal(seen[1].max_tool_calls, 2); assert.equal(seen[1].store, false)
  assert.ok(out.costUSD > SEARCH_USD && out.costUSD < RESEARCH_RESERVE_USD)
})

test('an hour read on a page of another country is told in the hour of the person, and the day moves with it', () => {
  const tz = 'America/Santiago', page = (date, time, zone) => ({ date, time, zone })
  assert.deepEqual(herTime({ fecha: '2027-01-03', hora: '16:15', zona: 'Europe/Madrid' }, tz), { date: '2027-01-03', time: '12:15', page: page('2027-01-03', '16:15', 'Europe/Madrid') })
  assert.deepEqual(herTime({ fecha: '2026-12-29', hora: '19:30', zona: 'America/Los_Angeles' }, tz), { date: '2026-12-30', time: '00:30', page: page('2026-12-29', '19:30', 'America/Los_Angeles') })
  assert.deepEqual(herTime({ fecha: '2027-01-02', hora: '15:00', zona: null }, tz), { date: '2027-01-02' }, 'without a zone the hour is not guessed')
  assert.deepEqual(herTime({ fecha: '2027-01-02', hora: '15:00', zona: 'Marte/Base' }, tz), { date: '2027-01-02' })
  assert.equal(herTime({ fecha: 'pronto', hora: '15:00', zona: tz }, tz), null)
  const found = { id: 'r1', text: 'Los Lakers reciben a los Rockets en Los Ángeles.', site: 'NBA', url: 'https://www.nba.com/x', topic: 'la NBA', when: herTime({ fecha: '2026-12-29', hora: '19:30', zona: 'America/Los_Angeles' }, tz) }
  const day = { ...context, todayISO: '2026-12-28', currentTime24: '09:00' }, moments = [{ id: 'm1', date: '2026-12-28', time: '11:00' }, { id: 'm2', date: '2026-12-30', time: '11:00' }]
  const said = (moment, text) => validDayNotes({ notes: [{ moment, kind: 'tema', eventId: null, sourceId: 'r1', text }] }, { ...body(), moments, events: [] }, day, [found])
  assert.equal(said('m1', 'Los Lakers juegan contra los Rockets el martes 29 de diciembre a las 19:30. ¿Te lo agendo?')[0].text, 'Los Lakers juegan contra los Rockets el miércoles 30 de diciembre a las 00:30. ¿Te lo agendo?')
  assert.deepEqual(said('m2', 'Los Lakers juegan contra los Rockets el miércoles 30 de diciembre a las 00:30.'), [], 'by then the game is over')
  // La app ofrece agendarlo y lo deja a la vista hasta que pasa: necesita el día y la hora, ya en los de la persona.
  assert.deepEqual(said('m1', 'Los Lakers juegan contra los Rockets el martes. ¿Te lo agendo?')[0].source, { title: 'NBA', url: 'https://www.nba.com/x', date: '2026-12-30', time: '00:30' })
  assert.match(buildDayNotesPrompt({ ...body(), moments }, day, { findings: [found] }), /"cuando":"[^"]*2026-12-30 a las 00:30"/)
})

test('what the person follows is looked up on its own, one topic a day, and only told when something happens', async () => {
  const memories = ['tema_real_madrid: Tema que sigues: Real Madrid', 'tema_bad_bunny: Tema que sigues: Bad Bunny', 'gustos_cine: Te gusta el cine', 'tema: Tema que sigues: Real Madrid']
  assert.deepEqual(followedTopics(memories), ['Bad Bunny', 'Real Madrid'])
  assert.deepEqual(['2026-12-28', '2026-12-29', '2026-12-30'].map(date => topicOfTheDay(memories, date)).map(topic => topic === topicOfTheDay(memories, '2026-12-28')), [true, false, true])
  assert.equal(topicOfTheDay(['gustos_cine: Te gusta el cine'], '2026-12-28'), null)
  const { out, seen } = await investigate('plan de 10 km para principiantes', { userMemories: ['tema_real_madrid: Tema que sigues: Real Madrid', 'Trabajas en una panadería'] },
    async ({ body: sent }) => { seen2.push(sent); return sent.tools ? { status: 'completed', usage: USAGE, output: [{ type: 'web_search_call', action: { type: 'search', sources: [{ url: FOUND[0].url }, { url: 'https://www.realmadrid.com/partido' }] } },
      { type: 'message', content: [{ type: 'output_text', text: JSON.stringify({ hallazgos: [{ pregunta: 1, hallazgo: FOUND[0].text, fecha: null, hora: null, zona: null, sitio: 'Hal Higdon', url: FOUND[0].url },
        { pregunta: 2, hallazgo: 'El Real Madrid recibe al Getafe en el Bernabéu.', fecha: '2027-01-03', hora: '16:15', zona: 'Europe/Madrid', sitio: 'Real Madrid', url: 'https://www.realmadrid.com/partido' }] }) }] }] }
      : { status: 'completed', output_text: JSON.stringify({ busqueda: 'plan de 10 km para principiantes' }), usage: USAGE } })
  assert.deepEqual(seen, [])
  const asked = seen2[1].input[1].content
  assert.match(asked, /1\. plan de 10 km[^\n]*\n2\. Un tema que ella sigue: «Real Madrid»/); assert.doesNotMatch(asked, /panadería/)
  assert.equal(seen2[1].max_tool_calls, 3); assert.match(seen2[0].input[0].content, /«Tema que sigues» se averigua aparte/)
  assert.deepEqual(out.findings.map(item => item.topic || null), [null, 'Real Madrid'])
  const notes = validDayNotes({ notes: [finding, { moment: 'm2', kind: 'tema', eventId: null, sourceId: 'r2', text: 'El Real Madrid juega contra el Getafe el domingo 3 de enero. ¿Te lo agendo?' }] }, body(), context, out.findings)
  assert.deepEqual(notes.map(item => item.kind), ['hallazgo', 'tema'], 'both fit in the same day')
  const alone = await investigate(null, { userMemories: ['tema_real_madrid: Tema que sigues: Real Madrid'] })
  assert.equal(alone.out.outcome, 'found', 'with nothing else to look for, the topic is enough')
})

test('a private question is never searched, and a failure costs what was set aside', async () => {
  const named = await investigate('regalo para Diego', { name: 'Diego' })
  assert.equal(named.out.outcome, 'private'); assert.equal(named.seen.length, 1)
  const nothing = await investigate(null)
  assert.equal(nothing.out.outcome, 'nothing'); assert.deepEqual(nothing.out.findings, [])
  const lost = await investigate('', {}, async () => { throw Object.assign(new Error('x'), { name: 'TimeoutError' }) })
  assert.equal(lost.out.outcome, 'timeout'); assert.equal(lost.out.costUSD, RESEARCH_RESERVE_USD)
  const refused = await investigate('', {}, async () => { throw Object.assign(new Error('x'), { status: 429 }) })
  assert.equal(refused.out.costUSD, 0)
})

test('the app that can show the source gets the research, inside its own cap, and the rest keeps working', async () => {
  const research = async () => ({ findings: FOUND, costUSD: 0.014, usage: spent, searches: 1, outcome: 'found' })
  const call = async args => { assert.equal(args.findings.length, 1); return answer([finding]) }
  const { admin, out } = await run({ call, research, extra: { sources: true } })
  assert.equal(out.body.notes[0].source.url, FOUND[0].url)
  assert.deepEqual(admin.calls.map(item => item.name), ['focus_ai_admit', 'focus_ai_begin_attempt', 'focus_ai_settle_attempt', 'focus_ai_begin_attempt', 'focus_ai_settle_attempt', 'focus_ai_finish'])
  const { p_reserve_usd: reserve, p_policy: policy } = admin.calls[0].args
  const begun = admin.calls.filter(item => item.name === 'focus_ai_begin_attempt').map(item => item.args)
  assert.equal(policy.request_budget_usd, 0.05); assert.ok(reserve <= 0.05)
  assert.deepEqual(begun.map(item => item.p_attempt_index), [0, 1])
  assert.ok(begun.reduce((sum, item) => sum + item.p_reserve_usd, 0) <= reserve + 1e-9)
  assert.ok(admin.calls.at(-1).args.p_actual_usd > 0.014)

  const older = await run({ research: async () => assert.fail('an app without links never researches'), call: async args => { assert.deepEqual(args.findings, []); return answer([note('m1', 'oferta', 'Hoy es la entrevista. ¿Te hago cinco preguntas para practicar?')]) } })
  assert.equal(older.out.body.notes.length, 1); assert.equal(older.admin.calls[0].args.p_policy.request_budget_usd, 0.01)
  const saving = await run({ admin: database('admitted', 'alert'), extra: { sources: true }, research: async () => assert.fail('the search is the first thing to go'), call: async () => answer([note('m1', 'oferta', 'Hoy es la entrevista. ¿Te hago cinco preguntas para practicar?')]) })
  assert.equal(saving.out.body.notes.length, 1)
  // Lo apartado para buscar la deja «sin cupo», pero escribir cabe: los mensajes llegan igual, sin búsqueda.
  const held = database(), rpc = held.rpc.bind(held)
  held.rpc = async (name, args) => { const result = await rpc(name, args), total = 0.09 + args.p_reserve_usd
    if (name === 'focus_ai_admit') Object.assign(result.data, { budget_level: 'economy', daily_spent_usd: total, monthly_spent_usd: total, user_daily_spent_usd: total, user_monthly_spent_usd: total })
    return result }
  const still = await run({ admin: held, extra: { sources: true }, research: async () => assert.fail('no queda para buscar'), call: async () => answer([note('m1', 'oferta', 'Hoy es la entrevista. ¿Te hago cinco preguntas para practicar?')]) })
  assert.deepEqual([still.out.httpStatus, still.out.body.notes.length], [200, 1])
  const empty = await run({ extra: { sources: true }, research: async () => ({ findings: [], costUSD: 0.012, usage: spent, searches: 1, outcome: 'empty' }), call: async () => answer([note('m1', 'oferta', 'Hoy es la entrevista. ¿Te hago cinco preguntas para practicar?')]) })
  assert.equal(empty.out.httpStatus, 200); assert.equal(empty.out.body.notes[0].source, undefined)
})
