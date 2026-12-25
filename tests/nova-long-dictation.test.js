// Un dictado largo trae muchas cosas y casi siempre una rareza: algo que no va,
// una duda, un día mal dicho. Esa rareza no puede llevarse la lista entera, y cada
// cambio se comprueba contra su propia frase, no contra todo lo que se dijo.
import test from 'node:test'
import assert from 'node:assert/strict'
import { executeNovaRequest } from '../api/_lib/novaRuntime.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { wirePlan, wireAction } from './helpers/novaFixtures.js'

const NOW = Date.parse('2026-12-22T13:09:10Z') // martes, 10:09 en Santiago
const TODAY = '2026-12-22', TOMORROW = '2026-12-23', THURSDAY = '2026-12-24', FRIDAY = '2026-12-25', SATURDAY = '2026-12-26'
const events = [{ id: 'e-dentista', title: 'Dentista', date: TODAY, time: '6:00 PM' },
  { id: 'e-teorias', title: 'Clase de Teorías', date: TOMORROW, time: '10:00 AM' },
  { id: 'e-gym', title: 'Gimnasio', date: TOMORROW, time: '7:00 PM' },
  { id: 'e-juan', title: 'Reunión con Juan Pablo', date: THURSDAY, time: '4:00 PM' }]
const tasks = [{ id: 't-banco', label: 'Llamar al banco', done: false }, { id: 't-regalo', label: 'Comprar regalo de la Cata', done: false },
  { id: 't-informe', label: 'Terminar el informe', done: false }]
const admin = { rpc: async name => ({ data: { focus_ai_admit: { status: 'admitted', lease_id: 'l', budget_level: 'normal' }, focus_ai_begin_attempt: { status: 'started', budget_level: 'normal' },
  focus_ai_settle_attempt: { status: 'settled' }, focus_ai_consume: { status: 'ok' }, focus_ai_finish: { status: 'completed' } }[name] }) }
/** Cada plan es lo que contesta la IA en un intento; el último se repite. */
async function ask(message, plans, extra = {}) {
  const saved = process.env.OPENAI_API_KEY; process.env.OPENAI_API_KEY = 'offline-test'
  let calls = 0
  try {
    const { body } = sanitizeNovaRequest({ message, events, tasks, clientNow: NOW, clientTimezone: 'America/Santiago', ...extra })
    const out = await executeNovaRequest({ admin, userId: 'synthetic-user', requestId: 'req-1', body, plan: 'free', track: async () => ({ ok: true }),
      callProviders: { openai: async () => {
        const plan = plans[Math.min(calls++, plans.length - 1)]
        return typeof plan === 'string' ? { status: 'incomplete', incomplete_details: { reason: 'max_output_tokens' }, output_text: plan, usage }
          : { status: 'completed', output_text: JSON.stringify(plan), usage }
      } } })
    return { ...out.body, status: out.httpStatus, calls }
  } finally { saved === undefined ? delete process.env.OPENAI_API_KEY : process.env.OPENAI_API_KEY = saved }
}
const usage = { input_tokens: 900, output_tokens: 90, input_tokens_details: { cached_tokens: 0, cache_write_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } }
const create = (title, sourceText, time, dateISO = TODAY, more = {}) => wireAction({ type: 'create_event', title, sourceText, time, dateISO, ...more })
const task = (title, sourceText, dateISO = null) => wireAction({ type: 'create_task', title, sourceText, dateISO, time: null })
const names = list => list.map(action => action.event?.title || action.task?.label || `${action.type} ${action.id}`)
const all = out => [...out.actions, ...out.proposed_actions]

const base = 'mañana tengo dentista a las nueve y después a las doce paso al banco y a las dos almuerzo con mi mamá'
const three = [create('Dentista', 'mañana tengo dentista a las nueve', '09:00', TOMORROW), create('Pasar al banco', 'después a las doce paso al banco', '12:00', TOMORROW),
  create('Almuerzo con mi mamá', 'a las dos almuerzo con mi mamá', '14:00', TOMORROW)]

for (const [what, tail] of [['algo que no quiere agendar', ' y no me agendes el gimnasio porque no voy a ir'], ['algo que no quiere borrar', ' y no borres la reunión con Juan Pablo'],
  ['una idea suelta', ' y quizás el sábado vaya al cine pero no sé'], ['un «cuando salga»', ' y cuando salga de ahí veo qué hago'],
  ['una tarea que menciona', ' y todavía me falta la tarea de cálculo que cambió de fecha'], ['los pendientes', ' y tengo hartos pendientes esta semana']])
  test(`con ${what} de por medio, las otras tres se guardan a la primera`, async () => {
    const out = await ask(base + tail, [wirePlan(three)])
    assert.deepEqual(names(out.actions), ['Dentista', 'Pasar al banco', 'Almuerzo con mi mamá'], JSON.stringify([out.mode, out.reply, out.follow_up_question, out._dropped]))
    assert.equal(out.calls, 1)
  })
test('lo que pidió no agendar no se agenda aunque la IA lo escriba', async () => {
  const out = await ask(`${base} y no me agendes el gimnasio a las siete`, [wirePlan([...three, create('Gimnasio', 'el gimnasio a las siete', '19:00', TOMORROW)])])
  assert.deepEqual(names(all(out)), ['Dentista', 'Pasar al banco', 'Almuerzo con mi mamá'])
})
test('«cuando salga de clases a las cinco» trae hora: también se guarda', async () => {
  const out = await ask(`${base} y cuando salga de clases a las cinco paso al supermercado`,
    [wirePlan([...three, create('Pasar al supermercado', 'cuando salga de clases a las cinco paso al supermercado', '17:00', TOMORROW)])])
  assert.equal(out.actions.length, 4, JSON.stringify([out.mode, out.reply, out._dropped]))
  assert.equal(out.calls, 1)
})
test('un día mal dicho deja una pregunta, no una lista perdida', async () => {
  const wrong = create('Pilates', 'el martes 23 a las seis pilates', '18:00', TOMORROW)
  const out = await ask('el jueves a las diez peluquería y a las doce busco la torta y el sábado a las once feria con mi hermana y el martes 23 a las seis pilates',
    [wirePlan([create('Peluquería', 'el jueves a las diez peluquería', '10:00', THURSDAY), create('Buscar la torta', 'a las doce busco la torta', '12:00', THURSDAY),
      create('Feria con mi hermana', 'el sábado a las once feria con mi hermana', '11:00', SATURDAY), wrong])])
  assert.deepEqual(names(all(out)), ['Peluquería', 'Buscar la torta', 'Feria con mi hermana'], JSON.stringify([out.mode, out.reply, out._dropped]))
  assert.match(out.follow_up_question, /23 de diciembre cae miércoles/)
})
test('«todos los días» repite solo lo suyo', async () => {
  const out = await ask('todos los días me levanto a las siete y mañana tengo dentista a las nueve y después almuerzo con mi mamá a las dos',
    [wirePlan([create('Levantarse', 'todos los días me levanto a las siete', '07:00', TOMORROW), create('Dentista', 'mañana tengo dentista a las nueve', '09:00', TOMORROW),
      create('Almuerzo con mi mamá', 'después almuerzo con mi mamá a las dos', '14:00', TOMORROW)])])
  assert.deepEqual(all(out).map(action => action.type), ['add_recurring_event', 'add_event', 'add_event'], JSON.stringify([out.mode, out._dropped]))
})
test('cambios, borrados, cosas nuevas y algo ya hecho en un mismo dictado', async () => {
  const message = 'oye el dentista de hoy cámbialo a las siete y la reunión con Juan Pablo muévela para el viernes a la misma hora y borra el gimnasio de mañana porque no voy a ir y agrega mañana a las ocho de la noche cine con la Cata y a las seis de la tarde del jueves comprar los regalos y lo del banco ya lo hice'
  const out = await ask(message, [wirePlan([
    wireAction({ type: 'edit_event', targetEventId: 'e-dentista', sourceText: 'el dentista de hoy cámbialo a las siete', dateISO: null, time: '19:00' }),
    wireAction({ type: 'edit_event', targetEventId: 'e-juan', sourceText: 'la reunión con Juan Pablo muévela para el viernes a la misma hora', dateISO: FRIDAY, time: '16:00' }),
    wireAction({ type: 'delete_event', targetEventId: 'e-gym', sourceText: 'borra el gimnasio de mañana porque no voy a ir' }),
    create('Cine con la Cata', 'mañana a las ocho de la noche cine con la Cata', '20:00', TOMORROW),
    create('Comprar los regalos', 'a las seis de la tarde del jueves comprar los regalos', '18:00', THURSDAY),
    wireAction({ type: 'complete_task', targetTaskId: 't-banco', sourceText: 'lo del banco ya lo hice', done: true })])])
  assert.deepEqual(all(out).map(action => action.type), ['edit_event', 'edit_event', 'delete_event', 'add_event', 'add_event', 'complete_task'],
    JSON.stringify([out.mode, out.reply, out.follow_up_question, out._dropped]))
  assert.equal(out.mode, 'proposal') // borrar siempre se confirma
  assert.equal(out.calls, 1)
})
test('contar algo nuevo no mueve lo que ya estaba otro día', async () => {
  const message = `${base} y a las cuatro y media tengo reunión con Juan Pablo por lo de la aplicación y el domingo salgo a correr a las diez`
  const quote = 'a las cuatro y media tengo reunión con Juan Pablo por lo de la aplicación', run = create('Salir a correr', 'el domingo salgo a correr a las diez', '10:00', '2026-12-27')
  const moved = wirePlan([...three, wireAction({ type: 'edit_event', targetEventId: 'e-juan', sourceText: quote, dateISO: null, time: '16:30' }), run])
  const out = await ask(message, [moved, wirePlan([...three, create('Reunión con Juan Pablo', quote, '16:30', TOMORROW), run])])
  assert.equal(out.calls, 2)
  assert.deepEqual(names(out.actions), ['Dentista', 'Pasar al banco', 'Almuerzo con mi mamá', 'Reunión con Juan Pablo', 'Salir a correr'])
  const insists = await ask(message, [moved])
  assert.equal(insists.mode, 'proposal') // si insiste, la persona lo ve antes
  assert.equal(insists.proposed_actions.length, 5)
})
test('una historia larga con una sola actividad: manda el día de esa frase', async () => {
  const out = await ask('oye sabes que hoy fue un día súper raro porque me desperté tarde y llegué atrasado pero al final salió bien y quedamos en que el sábado a las diez de la mañana voy a ayudar a la Dani con la mudanza',
    [wirePlan([create('Ayudar a la Dani con la mudanza', 'el sábado a las diez de la mañana voy a ayudar a la Dani con la mudanza', '10:00', SATURDAY)])])
  assert.equal(out.mode, 'chat_with_action', JSON.stringify([out.reply, out._dropped]))
  assert.equal(out.calls, 1)
})
test('un día dictado hora por hora no se piensa dos veces por chocar con la agenda', async () => {
  const out = await ask('mañana quiero un día bien ordenado me levanto a las siete a las ocho y media desayuno y a las diez estudio teorías y a la una almuerzo',
    [wirePlan([create('Levantarse', 'me levanto a las siete', '07:00', TOMORROW), create('Desayuno', 'a las ocho y media desayuno', '08:30', TOMORROW),
      create('Estudiar teorías', 'a las diez estudio teorías', '10:00', TOMORROW), create('Almuerzo', 'a la una almuerzo', '13:00', TOMORROW)], { mode: 'proposal' })])
  assert.equal(all(out).length, 4, JSON.stringify([out.mode, out.reply, out._dropped]))
  assert.equal(out.calls, 1)
})
test('preguntar por la hora de una tarea no frena la lista', async () => {
  const errands = [task('Comprar pan, leche y huevos', 'comprar pan leche y huevos'), task('Pagar la cuenta de la luz', 'pagar la cuenta de la luz')]
  const out = await ask(`${base} y también tengo que comprar pan leche y huevos y pagar la cuenta de la luz`, [wirePlan([...three, ...errands],
    { mode: 'clarification', needsClarification: true, clarificationQuestion: '¿A qué hora y en qué día quieres comprar pan, leche y huevos y pagar la cuenta de la luz?' })])
  assert.equal(out.calls, 1)
  assert.equal(out.actions.length, 5, JSON.stringify([out.mode, out.reply, out._dropped]))
  assert.equal(out.follow_up_question, null)
})
test('el iPhone escribe «a las 4:30»: no es la madrugada', async () => {
  // La hora de la IA se respeta; antes el servidor la cambiaba por 04:30.
  for (const [message, title, time, shown] of [['mañana tengo reunión con Pablo a las 4:30', 'Reunión con Pablo', '16:30', '4:30 PM'], ['mañana cena con mi papá a las 8:30', 'Cena con mi papá', '20:30', '8:30 PM'],
    ['mañana tengo clases a las 8:30', 'Clases', '08:30', '8:30 AM'], ['mañana reunión a las 16:30', 'Reunión', '16:30', '4:30 PM'], ['mañana turno a las 04:30', 'Turno', '04:30', '4:30 AM'],
    ['mañana el vuelo es a las 5:40', 'Vuelo', '05:40', '5:40 AM'], ['mañana a las 5:40 de la mañana salgo a trotar', 'Trotar', '05:40', '5:40 AM'],
    // Y si la IA la lee como reloj de 24 horas, tampoco queda de madrugada.
    ['mañana tengo reunión con Pablo a las 4:30', 'Reunión con Pablo', '04:30', '4:30 PM'], ['mañana almuerzo con la Cata a la 1:30', 'Almuerzo con la Cata', '01:30', '1:30 PM']]) {
    const out = await ask(message, [wirePlan([create(title, message, time, TOMORROW)])])
    assert.equal(all(out)[0]?.event.time, shown, message); assert.equal(out.calls, 1, message)
  }
  const night = await ask('el sábado a las once de la noche fiesta de la Fran y a las 2:30 me voy a la casa', [wirePlan([create('Fiesta de la Fran', 'el sábado a las once de la noche fiesta de la Fran', '23:00', SATURDAY),
    create('Irme a la casa', 'a las 2:30 me voy a la casa', '02:30', '2026-12-27')])])
  assert.deepEqual(all(night).map(action => action.event.time), ['11:00 PM', '2:30 AM'])
})
test('el texto exacto que escribió el iPhone de un audio de 69 segundos', async () => {
  const message = 'A ver te cuento todo lo que tengo mañana en la mañana tengo que ir al dentista a las 9 y después de eso tengo que pasar al banco como a las 12 a dejar unos papeles. Y a las dos de la tarde almuerzo con mi mamá en su casa. Después a las 4:30 tengo reunión con el contador. El jueves tengo partido de fútbol a las nueve de la noche y antes a las siete tengo que ir a buscar a mi hermano'
  const out = await ask(message, [wirePlan([create('Dentista', 'mañana en la mañana tengo que ir al dentista a las 9', '09:00', TOMORROW), create('Pasar al banco', 'tengo que pasar al banco como a las 12', '12:00', TOMORROW),
    create('Almuerzo con mi mamá', 'a las dos de la tarde almuerzo con mi mamá', '14:00', TOMORROW), create('Reunión con el contador', 'Después a las 4:30 tengo reunión con el contador', '16:30', TOMORROW),
    create('Partido de fútbol', 'El jueves tengo partido de fútbol a las nueve de la noche', '21:00', THURSDAY), create('Buscar a mi hermano', 'antes a las siete tengo que ir a buscar a mi hermano', '19:00', THURSDAY)])])
  assert.equal(out.calls, 1); assert.equal(out.mode, 'chat_with_action')
  assert.deepEqual(out.actions.map(action => action.event.time), ['9:00 AM', '12:00 PM', '2:00 PM', '4:30 PM', '9:00 PM', '7:00 PM'])
})
test('«no me agendes nada para el viernes» no toca los otros días', async () => {
  const out = await ask(`${base} y no me agendes nada para el viernes porque voy a estar en la playa`, [wirePlan(three)])
  assert.equal(out.actions.length, 3, JSON.stringify([out.reply, out._dropped]))
  const none = await ask('mañana tengo dentista a las nueve y a las doce banco pero no me agendes nada', [wirePlan(three.slice(0, 1))])
  assert.equal(all(none).length, 0)
  const last = await ask(`${base} y eso sería todo no agendes nada más`, [wirePlan(three)])
  assert.equal(last.actions.length, 3)
})
test('una rutina dictada de corrido: cada cosa con su propia repetición', async () => {
  const message = 'todos los días me levanto a las siete de lunes a viernes entro a trabajar a las nueve los martes y los jueves tengo inglés a las siete de la tarde y el sábado a las once peluquería'
  const out = await ask(message, [wirePlan([create('Levantarse', 'me levanto a las siete', '07:00', TOMORROW), create('Entrar a trabajar', 'entro a trabajar a las nueve', '09:00', TOMORROW),
    create('Inglés', 'tengo inglés a las siete de la tarde', '19:00', '2026-12-29'), create('Inglés', 'los martes y los jueves tengo inglés a las siete de la tarde', '19:00', THURSDAY),
    create('Peluquería', 'el sábado a las once peluquería', '11:00', SATURDAY)])])
  assert.deepEqual(all(out).map(action => action.recurrence?.pattern || null), ['daily', 'weekdays', 'weekly', 'weekly', null], JSON.stringify([out.mode, out._dropped]))
})
test('lo que se cruza con la agenda se anota igual y se avisa una sola vez, con la cuenta bien hecha', async () => {
  const out = await ask('mañana a las diez dentista y a las cuatro y media café con la Fran', [wirePlan([create('Dentista', 'mañana a las diez dentista', '10:00', TOMORROW), create('Café con la Fran', 'a las cuatro y media café con la Fran', '16:30', TOMORROW)],
    { userConfirmationText: 'El dentista del jueves choca con tu clase.' })])
  assert.equal(out.actions.length, 2)
  assert.equal(out.follow_up_question, 'Ojo, se cruza «Dentista» con «Clase de Teorías» (mañana a las 10:00). Los dejé igual; dime si muevo alguno.')
})
test('un dictado con más de treinta cosas guarda treinta y dice hasta dónde llegó', async () => {
  const many = Array.from({ length: 34 }, (_, i) => task(`Encargo número ${i + 1}`, `encargo número ${i + 1}`))
  const out = await ask(`tengo que hacer todo esto ${many.map(item => item.sourceText).join(' y ')}`, [wirePlan(many)])
  assert.equal(all(out).length, 30); assert.equal(out.calls, 1)
  assert.match(out.follow_up_question, /llegué hasta «Encargo número 30»/)
})
test('una respuesta cortada a la mitad conserva lo que alcanzó a escribir', async () => {
  const whole = JSON.stringify(wirePlan([...three, create('Partido', 'el jueves partido a las nueve de la noche', '21:00', THURSDAY)]))
  const out = await ask(`${base} y el jueves partido a las nueve de la noche`, [whole.slice(0, whole.lastIndexOf('"title":"Partido"'))])
  assert.deepEqual(names(all(out)), ['Dentista', 'Pasar al banco', 'Almuerzo con mi mamá'])
  assert.match(out.follow_up_question, /llegué hasta «Almuerzo con mi mamá»/)
})
test('una lista con horas no puede volver como una sola pregunta', async () => {
  const asked = wirePlan([], { mode: 'clarification', needsClarification: true, clarificationQuestion: '¿De qué fecha es ese miércoles?' })
  const out = await ask(base, [asked, wirePlan(three)])
  assert.equal(out.calls, 2); assert.equal(out.actions.length, 3)
})
test('cuatro mil letras entran completas, con conversación y agenda', async () => {
  const long = `${base} y ${'además tengo que ordenar los papeles del departamento '.repeat(80)}`.slice(0, 4000)
  const history = Array.from({ length: 10 }, (_, i) => ({ role: i % 2 ? 'assistant' : 'user', content: `mensaje anterior ${i} ${'x'.repeat(300)}` }))
  const out = await ask(long, [wirePlan(three)], { history, events: Array.from({ length: 30 }, (_, i) => ({ id: `e${i}`, title: `Evento guardado ${i}`, date: SATURDAY, time: '9:00 AM' })) })
  assert.equal(out.status, 200); assert.equal(out.actions.length, 3, JSON.stringify([out.mode, out.reply, out._dropped]))
})
test('ordenar la pieza es una tarea más, no un plan por revisar', async () => {
  const out = await ask(`${base} y además tengo que ordenar la pieza`, [wirePlan([...three, task('Ordenar la pieza', 'tengo que ordenar la pieza')])])
  assert.equal(out.mode, 'chat_with_action'); assert.equal(out.actions.length, 4)
  const plan = await ask('ordéname la tarde: estudiar a las cuatro y gimnasio a las seis', [wirePlan([create('Estudiar', 'estudiar a las cuatro', '16:00'), create('Gimnasio', 'gimnasio a las seis', '18:00')])])
  assert.equal(plan.mode, 'proposal')
})
test('en una lista no se repite el recibo ni se pregunta lo que ya dijo', async () => {
  const repeated = await ask(base, [wirePlan(three, { userConfirmationText: 'Agendé el dentista a las 09:00. También a las 12:00, pasar al banco.' })])
  assert.equal(repeated.follow_up_question, null)
  const asked = await ask(base, [wirePlan(three, { mode: 'clarification', needsClarification: true, clarificationQuestion: '¿A qué hora es el almuerzo con tu mamá?' })])
  assert.equal(asked.calls, 1); assert.equal(asked.actions.length, 3); assert.equal(asked.follow_up_question, null)
  const advice = await ask(`${base} y qué me recomiendas para la prueba del viernes`, [wirePlan(three, { userConfirmationText: 'Para la prueba, estudia mañana a las 16:00. ¿Te lo agendo?' })])
  assert.match(advice.follow_up_question, /¿Te lo agendo\?/)
})
test('«Entendí…» sin anotar nada, o preguntar lo que ya pidió, se piensa otra vez', async () => {
  const says = text => wirePlan([], { userConfirmationText: text })
  const understood = await ask(base, [says('Entendí: mañana dentista a las 09:00, banco a las 12:00 y almuerzo a las 14:00.'), wirePlan(three)])
  assert.equal(understood.calls, 2); assert.equal(understood.actions.length, 3)
  const errand = await ask('pan leche y huevos', [says('¿Quieres que anote una tarea para comprar pan, leche y huevos?'), wirePlan([task('Comprar pan, leche y huevos', 'pan leche y huevos')])])
  assert.equal(errand.calls, 2); assert.equal(all(errand).length, 1)
  // Si la segunda lectura sale peor, vale la primera.
  const worse = await ask(base, [wirePlan(three, { needsClarification: true, clarificationQuestion: '¿El partido es a las 9:00?' }), wirePlan([], { mode: 'clarification', needsClarification: true, clarificationQuestion: '¿Qué día?' })])
  assert.equal(worse.actions.length, 3)
  // Conversar no dispara segundas lecturas.
  assert.equal((await ask('estoy muy cansado hoy', [says('Descansa un rato. ¿Quieres que te anote una pausa a las 16:00?')])).calls, 1)
})

// 25-12-2026: un pedido dictado de unas 900 letras se rechazaba entero antes de llegar a la IA («Algo no salió como
// esperaba») y reintentarlo daba lo mismo: con la nota de los encargos al lado, no cabía en el espacio de un mensaje.
const story = ['Ayúdame con algo que tengo pendiente hace rato, organizar unos días de descanso con toda la familia', 'quiero que busques una casa o una cabaña cerca de un lago en el sur para seis personas',
  'también que compares terrenos en venta por esa zona, porque pensamos comprar algo más adelante', 'ojalá con agua, luz y buen camino, y que no quede tan lejos de un pueblo para ir a comprar',
  'nos gustaría ir la segunda quincena de febrero, porque antes tengo trabajo y los niños sus talleres', 'dime qué lugares recomiendas y cuánto sale cada uno más o menos, para poder comparar']
const told = length => { let text = ''; for (let i = 0; text.length < length; i++) text += `${text ? ' ' : ''}${story[i % story.length]}`; return text.slice(0, length).trim() }
const knows = { alarms: true, canLocate: true, topics: true, birthdays: true, errands: true, modes: true, sessions: true, repeats: true, places: true, late: true }
const memoriesOf = ['Vives en La Serena, Chile.', 'Prefieres el gimnasio en la mañana.', 'Tienes dos hijos.', 'Trabajas de lunes a viernes.']
const opening = '¿Quieres que te ayude a organizar algo de estas vacaciones?'

test('un pedido de cualquier largo llega entero a la IA, con lo último que se conversó y la agenda', async () => {
  const saved = process.env.OPENAI_API_KEY; process.env.OPENAI_API_KEY = 'offline-test'
  const plan = wirePlan([], { mode: 'chat_only', userConfirmationText: '¿Te busco cabañas para seis cerca de un lago?' })
  try {
    for (const history of [[], [{ role: 'user', content: 'hola', at: NOW - 90000 }, { role: 'assistant', content: opening, at: NOW - 60000 }]]) {
      for (let length = 100; length <= 12000; length += length < 4000 ? 100 : 1000) {
        const message = told(length), seen = []
        const { body } = sanitizeNovaRequest({ message, history, events, tasks, userMemories: memoriesOf, clientNow: NOW, clientTimezone: 'America/Santiago', ...knows })
        const out = await executeNovaRequest({ admin, userId: 'synthetic-user', requestId: 'req-1', body, plan: 'free', track: async () => ({ ok: true }),
          callProviders: { openai: async call => { seen.push(call); return { status: 'completed', output_text: JSON.stringify(plan), usage } } } })
        const where = `${length} letras, ${history.length} mensajes antes`
        assert.equal(out.httpStatus, 200, where); assert.equal(seen[0].message, message, where)
        assert.equal(seen[0].history.length, history.length, where)
        for (const event of events) assert.ok(seen[0].systemPrompt.includes(event.title), `${where}: falta ${event.title}`)
        for (const line of memoriesOf) assert.ok(seen[0].systemPrompt.includes(line), `${where}: falta «${line}»`)
      }
    }
  } finally { saved === undefined ? delete process.env.OPENAI_API_KEY : process.env.OPENAI_API_KEY = saved }
})
test('una conversación con respuestas largas y la agenda llena no botan el mensaje', () => {
  const history = Array.from({ length: 20 }, (_, i) => ({ role: i % 2 ? 'assistant' : 'user', content: 'Una respuesta larga con sus fuentes. '.repeat(170), at: NOW - (20 - i) * 60000 }))
  const full = Array.from({ length: 80 }, (_, i) => ({ id: `e-${i}`, title: `Compromiso ${i}`, date: TOMORROW, time: '5:00 PM', notes: 'x'.repeat(400) }))
  const clean = sanitizeNovaRequest({ message: 'hola', history, events: full, clientNow: NOW, clientTimezone: 'America/Santiago' })
  assert.equal(clean.error, undefined); assert.equal(clean.body.history.length, 20); assert.equal(clean.body.events.length, 80)
})
