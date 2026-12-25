// Pedidos largos y complejos, de gente inventada: un plan con varias condiciones, un dictado
// con una pregunta al medio, un consejo que además guarda cosas. La IA los entendía y el
// servidor perdía una parte por el camino. Aquí se cuida que llegue entero.
import test from 'node:test'
import assert from 'node:assert/strict'
import { executeNovaRequest } from '../api/_lib/novaRuntime.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { clientEventTitle } from '../api/_lib/novaClientSafe.js'
import { startSaid } from '../api/_lib/repeats.js'
import { asksPlan, daysAhead, wantsPlan } from '../api/_lib/novaAdvice.js'
import { asksErrand } from '../api/_lib/errandAsk.js'
import { needsDeepModel } from '../api/_lib/novaRouter.js'
import { roomForMore, withLessReserved } from '../api/_lib/novaAdmission.js'
import { wirePlan, wireAction } from './helpers/novaFixtures.js'

const NOW = Date.parse('2026-12-25T14:18:00Z') // viernes, 11:18 en Santiago
const usage = { input_tokens: 3000, output_tokens: 700, input_tokens_details: { cached_tokens: 0, cache_write_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } }
const admin = { rpc: async name => ({ data: { focus_ai_admit: { status: 'admitted', lease_id: 'l', budget_level: 'normal' }, focus_ai_begin_attempt: { status: 'started', budget_level: 'normal' },
  focus_ai_settle_attempt: { status: 'settled' }, focus_ai_consume: { status: 'ok' }, focus_ai_finish: { status: 'completed' } }[name] }) }
const app = { alarms: true, topics: true, birthdays: true, errands: true, modes: true, sessions: true, repeats: true, places: true, late: true }
const gym = { id: 'gym', title: 'Gimnasio', date: '2026-12-25', time: '12:00 PM', endTime: '1:00 PM' }
/** `sent`: cuántas veces tuvo que pensarlo la IA. */
async function ask(message, plan, extra = {}) {
  const saved = process.env.OPENAI_API_KEY; process.env.OPENAI_API_KEY = 'offline-test'
  let sent = 0
  try {
    const { body, error } = sanitizeNovaRequest({ message, clientNow: NOW, clientTimezone: 'America/Santiago', ...app, ...extra })
    assert.equal(error, undefined)
    const out = await executeNovaRequest({ admin, userId: 'synthetic-user', requestId: 'req-1', body, plan: 'free', track: async () => ({ ok: true }),
      callProviders: { openai: async () => { sent++; return { status: 'completed', output_text: JSON.stringify(plan), usage } } } })
    assert.equal(out.httpStatus, 200)
    return { ...out.body, sent, all: [...out.body.actions, ...out.body.proposed_actions] }
  } finally { if (saved === undefined) delete process.env.OPENAI_API_KEY; else process.env.OPENAI_API_KEY = saved }
}
const event = (title, dateISO, time, sourceText, fields = {}) => wireAction({ type: 'create_event', title, dateISO, time, sourceText, ...fields })
const blocks = out => out.all.map(action => `${action.event?.title || action.task?.label} ${action.event?.date || action.task?.date} ${action.event?.time || ''}`.trim())
const rule = action => [action.recurrence.pattern, (action.recurrence.weekdays || []).join(''), action.event.date].join(' ')

test('nombrar el gimnasio de hoy no borra las horas de estudio de la próxima semana', async () => {
  const said = 'ayúdame a ordenar la próxima semana: el jueves tengo prueba de cálculo y necesito estudiar por lo menos cuatro horas en total, quiero ir al gimnasio dos veces y no puedo hacer nada después de las 9 de la noche'
  const out = await ask(said, wirePlan([event('Gimnasio', '2026-12-28', '17:00', said, { durationMinutes: 60 }), event('Estudiar cálculo', '2026-12-28', '14:00', said, { durationMinutes: 120 }),
    event('Estudiar cálculo', '2026-12-29', '14:00', said, { durationMinutes: 120 }), event('Gimnasio', '2026-12-30', '17:00', said, { durationMinutes: 60 })], { mode: 'proposal', userConfirmationText: 'Quedan cuatro horas de cálculo y dos días de gimnasio.' }), { events: [gym] })
  assert.deepEqual(blocks(out), ['Estudiar cálculo 2026-12-28 2:00 PM', 'Gimnasio 2026-12-28 5:00 PM', 'Estudiar cálculo 2026-12-29 2:00 PM', 'Gimnasio 2026-12-30 5:00 PM'])
  assert.equal(out.sent, 1)
  assert.equal(out.follow_up_question, 'Quedan cuatro horas de cálculo y dos días de gimnasio.')
})

test('«parto el lunes 4 de enero» vale para toda la rutina, aunque lo diga una sola vez', async () => {
  const said = 'quiero salir a correr los martes y jueves a las 7 de la mañana, leer todas las noches a las 10 y los domingos a las 6 de la tarde dejar lista la comida. Parto el lunes 4 de enero. ¿te parece mucho?'
  const out = await ask(said, wirePlan([event('Correr', '2027-01-05', '07:00', 'correr los martes y jueves a las 7 de la mañana'), event('Leer', '2027-01-04', '22:00', 'leer todas las noches a las 10'),
    event('Dejar lista la comida', '2027-01-10', '18:00', 'los domingos a las 6 de la tarde dejar lista la comida')], { userConfirmationText: 'Vas bien: son tres cosas fijas. Si una noche no lees, retoma al día siguiente.' }))
  assert.deepEqual(out.all.map(rule), ['weekly 24 2027-01-05', 'daily  2027-01-04', 'weekly 0 2027-01-10'])
  assert.equal(out.follow_up_question, 'Vas bien: son tres cosas fijas. Si una noche no lees, retoma al día siguiente.')
})

test('desde cuándo, dicho aparte', () => {
  for (const [text, expected] of [['parto el lunes 4 de enero', '2027-01-04'], ['partiría el lunes 4', '2027-01-04'], ['a partir del 4 de enero', '2027-01-04'], ['empiezo mañana', '2026-12-26'], ['desde el lunes', '2026-12-28'],
    ['empezamos la próxima semana', '2026-12-28'], ['parto en febrero', '2027-02-01'], ['comienzo el próximo mes', '2027-01-01'],
    ['trabajo desde las 8', null], ['el partido parte a las 8', null], ['empieza el curso y dura hasta las 11', null], ['desde hoy', null]]) assert.equal(startSaid(text, '2026-12-25'), expected, text)
})

test('«puedo los sábados en la mañana» dice cuándo puede: ese repaso no se repite para siempre', async () => {
  const said = 'tengo prueba de historia el jueves 14 a las 8 y media. puedo estudiar en las tardes de lunes a viernes de 4 a 7 y los sábados en la mañana. partiría el lunes 4, ¿me armas el plan?'
  const out = await ask(said, wirePlan([event('Prueba de historia', '2027-01-14', '08:30', 'prueba de historia el jueves 14 a las 8 y media'), wireAction({ type: 'save_memory', title: '', memoryKey: 'horario_estudio', memoryValue: 'Puedes estudiar en las tardes de lunes a viernes', memoryCategory: 'preference', sourceText: 'puedo estudiar en las tardes de lunes a viernes de 4 a 7' }),
    event('Estudiar historia', '2027-01-04', '16:00', '¿me armas el plan?', { durationMinutes: 120 }), event('Repasar historia', '2027-01-09', '10:00', '¿me armas el plan?', { durationMinutes: 90 }),
    event('Estudiar historia', '2027-01-11', '16:00', 'puedo estudiar en las tardes de lunes a viernes de 4 a 7', { durationMinutes: 60 })], { mode: 'proposal' }))
  assert.deepEqual(out.all.filter(action => action.recurrence), [])
  assert.deepEqual(blocks(out).filter(line => /studiar|epasar/.test(line)), ['Estudiar historia 2027-01-04 4:00 PM', 'Repasar historia 2027-01-09 10:00 AM', 'Estudiar historia 2027-01-11 4:00 PM'])
})

test('«y se repite todos los lunes» es del curso y de nada más', async () => {
  const said = 'mañana a las 12 almuerzo con la Ana en el centro, el lunes a las 8 empieza el curso y dura hasta las 11 y se repite todos los lunes, el miércoles a las 6 de la tarde es la reunión de apoderados'
  const out = await ask(said, wirePlan([event('Almuerzo con Ana', '2026-12-26', '12:00', 'almuerzo mañana con Ana a mediodía'), event('Curso', '2026-12-28', '08:00', 'el lunes a las 8 empieza el curso y dura hasta las 11', { durationMinutes: 180 }),
    event('Reunión de apoderados', '2026-12-30', '18:00', 'el miércoles a las 6 de la tarde es la reunión de apoderados')]))
  assert.deepEqual(out.all.map(action => [action.event.title, action.recurrence ? rule(action) : null]), [['Almuerzo con Ana', null], ['Curso', 'weekly 1 2026-12-28'], ['Reunión de apoderados', null]])
})

test('el plan que pensó no se pierde por preguntar una hora, y pregunta solo lo que falta', async () => {
  const said = 'me tocó organizar el cumpleaños de mi papá para el sábado 16 de enero, somos treinta y hay dos personas celíacas. esa semana yo estoy con pruebas. ¿cómo lo hago para que no se me olvide nada?'
  const advice = 'Esta semana cierra la lista de invitados y las mesas; la primera de enero, el menú sin gluten y la torta. Así la semana de pruebas solo compras.'
  const out = await ask(said, wirePlan([event('Cumpleaños de papá', '2027-01-16', null, 'organizar el cumpleaños de mi papá para el sábado 16 de enero'),
    wireAction({ type: 'save_memory', title: '', memoryKey: 'evento_celiacos', memoryValue: 'En el cumpleaños de tu papá hay dos personas celíacas', memoryCategory: 'preference', sourceText: 'hay dos personas celíacas' })], { userConfirmationText: advice }))
  assert.equal(out.follow_up_question, `${advice} ¿A qué hora es «Cumpleaños de papá», el sábado 16?`)
})

test('si pidió opinión, el consejo llega aunque nombre lo que además anotó', async () => {
  const said = 'estoy colapsada: tengo que terminar el informe para el lunes, ordenar la casa y prometí ir a una comida mañana a las 8. dime qué hago primero y qué dejo para después'
  const advice = 'Primero avanza el informe una hora hoy. Ordenar la casa puede esperar al martes, y a la comida puedes ir un rato.'
  const out = await ask(said, wirePlan([wireAction({ title: 'Terminar el informe', dateISO: '2026-12-28', sourceText: 'terminar el informe para el lunes' }), wireAction({ title: 'Ordenar la casa', sourceText: 'ordenar la casa' }),
    event('Comida', '2026-12-26', '20:00', 'ir a una comida mañana a las 8')], { userConfirmationText: advice }))
  assert.equal(out.all.length, 3); assert.equal(out.follow_up_question, advice)
  // Sin pedir consejo, repetir la lista sobra.
  const plain = await ask('anota terminar el informe para el lunes, ordenar la casa y una comida mañana a las 8 de la noche', wirePlan([wireAction({ title: 'Terminar el informe', dateISO: '2026-12-28', sourceText: 'terminar el informe para el lunes' }),
    wireAction({ title: 'Ordenar la casa', sourceText: 'ordenar la casa' }), event('Comida', '2026-12-26', '20:00', 'una comida mañana a las 8 de la noche')], { userConfirmationText: 'Quedan el informe para el lunes, ordenar la casa y la comida.' }))
  assert.equal(plain.follow_up_question, null)
})

test('una pregunta en el mismo mensaje no borra lo que pidió recordar', async () => {
  const said = 'mañana a las 12 almuerzo con la Ana, recuérdame comprar pan. ah y la Ana es vegetariana para que te acuerdes. ¿me queda libre la tarde?'
  const out = await ask(said, wirePlan([event('Almuerzo con Ana', '2026-12-26', '12:00', 'mañana a las 12 almuerzo con la Ana'), wireAction({ sourceText: 'recuérdame comprar pan' }),
    wireAction({ type: 'save_memory', title: '', memoryKey: 'gente_ana', memoryValue: 'Ana es vegetariana', memoryCategory: 'preference', sourceText: 'la Ana es vegetariana para que te acuerdes' })], { userConfirmationText: 'Sí, mañana tienes la tarde libre desde las 13:00.' }))
  assert.deepEqual(out.all.map(action => action.memory?.value).filter(Boolean), ['Ana es vegetariana'])
  assert.equal(out.follow_up_question, 'Sí, mañana tienes la tarde libre desde las 13:00.')
})

test('un cumpleaños «el viernes» se guarda con su fecha, y sin una relación que nadie dijo', async () => {
  const said = 'el jueves tengo que comprar el regalo del Tomás, que está de cumpleaños el viernes, y el lunes pagar la luz'
  const out = await ask(said, wirePlan([wireAction({ title: 'Comprar el regalo de Tomás', dateISO: '2026-12-31', sourceText: 'el jueves tengo que comprar el regalo del Tomás' }), wireAction({ title: 'Pagar la luz', dateISO: '2026-12-28', sourceText: 'el lunes pagar la luz' }),
    wireAction({ type: 'save_memory', title: '', memoryKey: 'cumple_tomas', memoryValue: 'Tomás, tu amigo, cumple años el viernes', memoryCategory: 'preference', sourceText: 'Tomás, que está de cumpleaños el viernes' })]))
  assert.deepEqual(out.all.map(action => action.memory?.value).filter(Boolean), ['Tomás cumple años el 1 de enero'])
})

test('averiguar algo que todavía se está pensando se hace a la primera', async () => {
  const said = 'estamos viendo la posibilidad de comprar un terreno cerca de La Serena, averíguame precios y qué papeles hay que pedir'
  const out = await ask(said, wirePlan([wireAction({ type: 'save_memory', title: '', memoryKey: 'encargo_terrenos', memoryValue: 'Precios de terrenos cerca de La Serena y qué papeles pedir antes de comprar', memoryCategory: 'preference', sourceText: said })]))
  assert.equal(out.sent, 1); assert.equal(out.mode, 'chat_with_action'); assert.equal(out.actions.length, 1)
})

test('un título con dos puntos queda como lo escribió', () => {
  assert.equal(clientEventTitle('Maestro: revisar la filtración'), 'Maestro: revisar la filtración')
  assert.equal(clientEventTitle('Ordenar comer'), 'Ordenar y comer')
})

test('los huecos libres llegan hasta el día que pide', () => {
  const upTo = text => daysAhead(text, '2026-12-25').at(-1) || null
  assert.equal(upTo('ordéname la próxima semana'), '2027-01-03')
  assert.equal(upTo('la prueba es el lunes 18 a las 11'), '2027-01-18')
  assert.equal(upTo('me cambio el sábado 30 de enero'), '2027-01-30')
  for (const near of ['organiza mi semana', 'el martes a las 5', 'mañana']) assert.equal(upTo(near), null, near)
})

// «Cuando sean complejos cambia el modelo de IA a uno un poco más avanzado» (el dueño, 2026-12-25).
const LUNA = 'gpt-5.6-luna', TERRA = 'gpt-5.6-terra'
const move = 'me cambio de casa el sábado 30 de enero y no sé por dónde partir: hay que contratar el camión, avisar en el colegio la dirección nueva, pedir el internet y embalar todo, y yo solo tengo los fines de semana y los martes en la tarde. además el 20 de enero me entregan las llaves y antes no puedo llevar nada. hazme un plan con fechas para no andar corriendo la última semana'
const steps = [event('Contratar el camión', '2027-01-02', '10:00', 'contratar el camión', { durationMinutes: 60 }), event('Avisar en el colegio la dirección nueva', '2027-01-05', '16:00', 'avisar en el colegio la dirección nueva', { durationMinutes: 60 }),
  event('Pedir el internet', '2027-01-09', '10:00', 'pedir el internet', { durationMinutes: 60 }), event('Embalar lo que no se usa', '2027-01-16', '10:00', 'embalar todo', { durationMinutes: 180 }),
  event('Embalar la cocina', '2027-01-23', '10:00', 'embalar todo', { durationMinutes: 180 }), event('Cerrar las últimas cajas', '2027-01-26', '16:00', 'embalar todo', { durationMinutes: 180 })]
const whole = wirePlan(steps, { mode: 'proposal', userConfirmationText: 'Repartí todo desde el 2 de enero y dejé la última semana solo para cerrar cajas.' })
/** Por dónde pasó: el modelo de cada intento, lo que se apartó y lo que dijo la base. */
async function route(message, answers, { extra = {}, admit = () => ({}) } = {}) {
  const saved = process.env.OPENAI_API_KEY; process.env.OPENAI_API_KEY = 'offline-test'
  const calls = [], admitted = [], begun = []
  const reply = { focus_ai_settle_attempt: { status: 'settled' }, focus_ai_consume: { status: 'ok' }, focus_ai_finish: { status: 'completed' } }
  const db = { rpc: async (name, args) => {
    if (name === 'focus_ai_admit') { admitted.push(args); return { data: { status: 'admitted', lease_id: 'l', budget_level: 'normal', ...admit(args) } } }
    if (name === 'focus_ai_begin_attempt') { begun.push(args); return { data: { status: 'started', budget_level: 'normal' } } }
    return { data: reply[name] }
  } }
  try {
    const { body, error } = sanitizeNovaRequest({ message, clientNow: NOW, clientTimezone: 'America/Santiago', ...app, ...extra })
    assert.equal(error, undefined)
    const out = await executeNovaRequest({ admin: db, userId: 'synthetic-user', requestId: 'req-1', body, plan: 'free', track: async () => ({ ok: true }),
      callProviders: { openai: async call => { calls.push(call); const answer = [].concat(answers)[calls.length - 1] ?? [].concat(answers).at(-1)
        if (answer instanceof Error) throw answer
        return { status: 'completed', output_text: JSON.stringify(answer), usage } } } })
    return { ...out.body, status: out.httpStatus, calls, admitted, begun, models: calls.map(call => call.model), all: [...(out.body.actions || []), ...(out.body.proposed_actions || [])] }
  } finally { if (saved === undefined) delete process.env.OPENAI_API_KEY; else process.env.OPENAI_API_KEY = saved }
}
const failure = (message, fields) => Object.assign(new Error(message), fields)

test('lo complejo lo piensa el modelo avanzado, una sola vez', async () => {
  const out = await route(move, whole)
  assert.deepEqual([out.status, out.mode, out.all.length], [200, 'proposal', 6])
  assert.deepEqual(out.models, [TERRA])
  assert.deepEqual([out.calls[0].reasoningEffort, out.begun[0].p_tier, out.begun[0].p_model], ['none', 'terra', TERRA])
  assert.match(out.calls[0].reminder, /Pedido complejo/)
  // Aparta más que un mensaje de todos los días, siempre dentro de los totales del día y del mes, que no cambian.
  const [{ p_policy: policy, p_reserve_usd: reserve }] = out.admitted
  assert.ok(reserve > 0.01 && reserve <= policy.request_budget_usd && policy.request_budget_usd <= 0.1, String(reserve))
  assert.deepEqual([policy.daily_budget_usd, policy.monthly_budget_usd, policy.user_daily_budget_usd, policy.user_monthly_budget_usd], [1, 15, 0.15, 1.5])
})
test('si el modelo avanzado falla, contesta el rápido: nunca queda sin respuesta', async () => {
  for (const broken of [failure('no está', { status: 404 }), failure('caído', { status: 503 }), failure('muchos', { status: 429 }), failure('tarde', { name: 'TimeoutError' }), failure('negado', { code: 'provider_refusal' })]) {
    const out = await route(move, [broken, whole])
    assert.deepEqual([out.status, out.models, out.all.length], [200, [TERRA, LUNA], 6], broken.message)
  }
})
test('sin presupuesto para el avanzado lo piensa el rápido con calma, y tampoco se rechaza', async () => {
  const poor = await route(move, whole, { admit: args => args.p_policy.request_budget_usd > 0.05 ? { status: 'budget', budget_level: 'blocked' } : {} })
  assert.deepEqual([poor.status, poor.models, poor.calls[0].reasoningEffort, poor.admitted.length], [200, [LUNA], 'low', 2])
  assert.ok(poor.admitted[1].p_reserve_usd <= 0.01)
  // Lo apartado para el avanzado deja a la persona «sin cupo», pero el rápido cabe: si el primero falla, hay un segundo intento.
  const spent = args => { const total = 0.08 + args.p_reserve_usd; return { budget_level: total >= 0.135 ? 'economy' : 'alert', daily_spent_usd: total, monthly_spent_usd: total, user_daily_spent_usd: total, user_monthly_spent_usd: total } }
  const again = await route(move, [{ nada: true }, whole], { admit: spent })
  assert.deepEqual([again.status, again.models, again.admitted.length], [200, [LUNA, LUNA], 1])
  // Ya gastó casi todo lo suyo de hoy: lo que queda es para conversar.
  const tight = await route(move, whole, { admit: () => ({ user_daily_spent_usd: 0.14 }) })
  assert.deepEqual([tight.status, tight.models, tight.admitted.length], [200, [LUNA], 1])
})
test('una respuesta larga llega entera, en vez de «no me quedó claro qué quieres que anote»', async () => {
  const long = `Sí se puede, pero con poco margen.\n\nLo urgente esta semana:\n${Array.from({ length: 60 }, (_, i) => `- Paso ${i + 1}: conseguir a la persona que falta y confirmar cuándo puede.`).join('\n')}`
  const said = 'necesito que me ayudes a pensar: nos cambiamos de casa en enero, somos cuatro, hay que embalar todo y yo trabajo hasta tarde casi todos los días. mi hermano ofreció ayudar los domingos y todavía no buscamos camión ni avisamos en el colegio. ¿tú crees que alcanzamos o es mejor correrlo para febrero? ¿qué harías primero, y qué puedo dejar para el final sin que se me junte todo?'
  const out = await ask(said, wirePlan([], { mode: 'chat_only', userConfirmationText: long }))
  assert.ok(long.length > 4000); assert.equal(out.sent, 1)
  assert.match(out.reply, /^Sí se puede, pero con poco margen\./); assert.match(out.reply, /Paso 60: conseguir/)
  const endless = await ask(said, wirePlan([], { mode: 'chat_only', userConfirmationText: long.repeat(4) }))
  assert.ok(endless.reply.length > 4000 && endless.reply.length <= 8000); assert.match(endless.reply, /\.$/)
})
test('qué es complejo y qué no', () => {
  const deep = (message, extra = {}) => needsDeepModel({ message, history: [], errands: true, ...extra })
  const advice = 'necesito que me ayudes a pensar algo bien. me ofrecieron otro trabajo, pagan más pero queda a una hora y media de mi casa y hay que ir los cinco días, ahora estoy a 20 minutos y voy tres días a la oficina. en el actual me llevo bien con mi jefa pero no hay ninguna posibilidad de subir en dos años. tengo que responder el lunes. ¿qué harías tú y qué debería preguntarles antes de decir que sí?'
  const exams = 'tengo tres pruebas en enero: biología el martes 12 a las 10, historia el jueves 14 a las 8 y media y matemáticas el lunes 18 a las 11. matemáticas es la que más me cuesta. puedo estudiar en las tardes de lunes a viernes de 4 a 7 y los sábados en la mañana. no quiero estudiar más de dos horas seguidas, ¿me armas el plan?'
  for (const text of [move, advice, exams]) assert.equal(deep(text), true, text.slice(0, 40))
  const dictated = 'mañana a las 9 y media dentista, a las 12 almuerzo con Ana, a las 4 paso al banco, a las 6 reunión de apoderados y a las 9 comida en la casa de Tomás. '
  for (const text of ['hola', 'agenda dentista mañana a las 5', 'organízame el día', 'qué tengo mañana', 'hazme un plan para estudiar inglés', dictated, dictated.repeat(12)]) assert.equal(deep(text), false, text.slice(0, 40))
  // Ajustar lo que ya está en pantalla y dejar un encargo tampoco lo necesitan.
  assert.equal(deep(move, { pendingReview: { id: 'p-1' } }), false)
  assert.equal(deep('búscame tres terrenos de 5000 metros cerca de la costa, con agua, luz y rol propio, para construir una casa más adelante. ' + 'Que tengan buen acceso en invierno y no queden lejos de un pueblo. '.repeat(20)), false)
  assert.equal(deep('Hoy pasó de todo y quiero contarte con calma cómo me siento con mi familia y con el trabajo. '.repeat(14)), true)
})
test('un plan largo nombra sus pasos con sus palabras y no se piensa dos veces', async () => {
  const named = [...steps, event('Recibir las llaves', '2027-01-20', null, 'el 20 de enero me entregan las llaves'), event('Mudanza', '2027-01-30', null, 'el sábado 30 de enero')]
  const out = await ask(move, wirePlan(named, { mode: 'proposal', userConfirmationText: 'Repartí todo desde el 2 de enero.' }))
  assert.equal(out.sent, 1); assert.equal(out.all.length, 6)
  assert.match(out.follow_up_question, /¿A qué hora son «Recibir las llaves» y «Mudanza»\?/)
})
test('un cumpleaños que deja libre ese día no queda como actividad a medianoche', async () => {
  const said = `${move}. el domingo 17 de enero es el cumpleaños de mi mamá y ese día no quiero hacer nada`
  const out = await ask(said, wirePlan([...steps, event('Cumpleaños de mamá', '2027-01-17', '00:00', 'el domingo 17 de enero es el cumpleaños de mi mamá'), event('Recibir las llaves', '2027-01-20', '00:00', 'el 20 de enero me entregan las llaves')],
    { mode: 'proposal', userConfirmationText: 'Repartí todo desde el 2 de enero.' }))
  assert.deepEqual([out.sent, out.all.length], [1, 6]); assert.ok(!blocks(out).some(line => /12:00 AM|Cumplea/.test(line)))
  assert.match(out.follow_up_question, /¿A qué hora es «Recibir las llaves», el miércoles 20\?/)
})
test('un dictado largo con una «tarea» que lleva hora se entiende a la primera', async () => {
  const said = 'mañana a las 9 llamo al banco, a las 12 almuerzo con Ana, a las 4 dentista y a las 7 clase de cerámica'
  const out = await ask(said, wirePlan([wireAction({ type: 'create_task', title: 'Llamar al banco', dateISO: '2026-12-26', time: '09:00', sourceText: 'a las 9 llamo al banco' }), event('Almuerzo con Ana', '2026-12-26', '12:00', 'a las 12 almuerzo con Ana'),
    event('Dentista', '2026-12-26', '16:00', 'a las 4 dentista'), event('Clase de cerámica', '2026-12-26', '19:00', 'a las 7 clase de cerámica')]))
  assert.equal(out.sent, 1)
  assert.deepEqual(blocks(out), ['Llamar al banco 2026-12-26 9:00 AM', 'Almuerzo con Ana 2026-12-26 12:00 PM', 'Dentista 2026-12-26 4:00 PM', 'Clase de cerámica 2026-12-26 7:00 PM'])
})
test('miles de espacios o líneas vacías pegadas no dejan al servidor pegado', async () => {
  const started = Date.now()
  for (const gap of [' '.repeat(11900), '\t \u00a0'.repeat(3900), '\n \n'.repeat(3900), ' .'.repeat(5900), 'y '.repeat(5900)]) {
    const out = await ask(`mañana a las 5${gap}dentista`, wirePlan([event('Dentista', '2026-12-26', '17:00', 'dentista')]))
    assert.equal(out.all.length, 1)
  }
  assert.ok(Date.now() - started < 6000, `${Date.now() - started} ms`)
  assert.equal(sanitizeNovaRequest({ message: 'lunes:   dentista \n\n\n\n martes: banco' }).body.message, 'lunes: dentista\n\nmartes: banco')
})
test('pide un plan aunque antes diga lo que no quiere', () => {
  for (const text of ['no quiero estudiar de noche, organízame la semana', 'Ayúdame a planear mi semana']) assert.equal(asksPlan(text), true, text)
  for (const text of ['no quiero estudiar más de dos horas seguidas, ¿me armas el plan?', 'hazme un plan con fechas', 'necesito un plan para enero']) assert.equal(wantsPlan(text), true, text)
  for (const text of ['no quiero que me organices el día', 'tengo que ordenar la semana de mi jefe', 'no me hagas un plan', 'mañana tengo un plan con Ana']) assert.equal(asksPlan(text) || wantsPlan(text), false, text)
})
test('«lo paso a buscar» no es un encargo para averiguar', () => {
  for (const text of ['tengo que ir a buscar a mi hermano en una hora', 'lo voy a buscar al jardín a las 6', 'mañana paso a buscar los lentes']) assert.equal(asksErrand(text), false, text)
  for (const text of ['búscame un hotel en Valparaíso', 'ayúdame a buscar un regalo', 'investígame terrenos']) assert.equal(asksErrand(text), true, text)
})
test('contestar algo sobre un mensaje muy largo no lo deja fuera de la conversación', async () => {
  const long = `${'Te cuento todo con calma, porque son muchas cosas de la casa nueva. '.repeat(140)}y el sábado tengo que recibir al maestro`
  assert.ok(long.length > 9000 && long.length < 12000)
  const history = [{ role: 'user', content: long, at: NOW - 60000 }, { role: 'assistant', content: '¿A qué hora recibes al maestro el sábado?', at: NOW - 50000 }]
  const out = await route('a las 5', wirePlan([event('Recibir al maestro', '2026-12-26', '17:00', 'a las 5')]), { extra: { history } })
  assert.equal(out.status, 200)
  assert.equal(out.calls[0].history[0].content, long)
})
test('queda lugar para algo más caro solo si no le quita la conversación a nadie', () => {
  const spent = (user_daily_spent_usd, rest = {}) => roomForMore({ budget_level: 'alert', daily_spent_usd: 0.3, monthly_spent_usd: 4, user_daily_spent_usd, user_monthly_spent_usd: 0.4, ...rest })
  assert.equal(spent(0.13), true); assert.equal(spent(0.14), false)
  assert.equal(spent(0.05, { daily_spent_usd: 0.8 }), false); assert.equal(spent(0.05, { monthly_spent_usd: 12 }), false); assert.equal(spent(0.05, { user_monthly_spent_usd: 1.2 }), false)
  assert.equal(roomForMore({ budget_level: 'economy' }), false); assert.equal(roomForMore({ budget_level: 'normal' }), true); assert.equal(roomForMore(), true)
  // Lo apartado cuenta en el nivel que dice la base: con menos apartado, el nivel es otro.
  const held = { status: 'admitted', budget_level: 'economy', daily_spent_usd: 0.14, monthly_spent_usd: 0.5, user_daily_spent_usd: 0.14, user_monthly_spent_usd: 0.3 }
  const level = less => withLessReserved(held, less).budget_level
  assert.deepEqual([level(0.026), level(0.09), level(0.003), level(0)], ['alert', 'normal', 'economy', 'economy'])
  assert.equal(withLessReserved({ status: 'admitted', budget_level: 'economy' }, 0.05).budget_level, 'economy', 'sin los montos no se supone nada')
})
