import test from 'node:test'
import assert from 'node:assert/strict'
import { aboutIt, checkErrand, checkedOptions, CHECK_RESERVE_USD, doErrand, ERRAND_RESERVE_USD, executeErrand, honest, sanitizeErrand, writesAmount } from '../api/_lib/errand.js'
import { ERRAND_LENGTH, asksErrand, dropsErrand, errandMemory, errandNote } from '../api/_lib/errandAsk.js'
import { followNote } from '../api/_lib/topics.js'
import { admissionPolicy, quotaLimits } from '../api/_lib/novaAdmission.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { executeNovaRequest } from '../api/_lib/novaRuntime.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { ACTION_TYPES } from '../api/_lib/usageLimits.js'
import { visit } from '../api/_lib/pageTime.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const clientNow = Date.parse('2026-12-24T15:00:00Z'), clientTimezone = 'America/Santiago', context = buildDateContext(clientNow, clientTimezone)
const raw = extra => ({ mode: 'errand', clientNow, clientTimezone, request: 'Regalo para mi hermana Ana, le gusta el café, hasta $30.000', userMemories: ['gente_ana: Ana es tu hermana', 'vives: Vives en Valparaíso, Chile'], ...extra })
const body = extra => sanitizeErrand(raw(extra)).body
const usage = { input_tokens: 4000, output_tokens: 500, input_tokens_details: { cached_tokens: 0 }, output_tokens_details: { reasoning_tokens: 60 } }
const said = (value, pages = []) => ({ status: 'completed', output_text: JSON.stringify(value), usage, output: pages.length ? [{ type: 'web_search_call', action: { sources: pages.map(url => ({ url })) } }] : [] })
const plan = extra => said({ titulo: 'Regalo para tu hermana', busqueda: 'Regalo para una mujer que disfruta el café, hasta $30.000 en Valparaíso', vigila: false, pregunta: null, posible: true, ...extra })
const option = (nombre, url, extra) => ({ nombre, detalle: 'Viene con todo para empezar.', precio: null, fecha: null, hora: null, zona: null, sitio: 'Tienda', url, ...extra })
const run = (answers, { extra, pages = {}, confirm = async () => null } = {}) => {
  const sent = [], queue = [...answers]
  return doErrand({ body: body(extra), context, country: 'CL', model: 'gpt-5.6-luna', apiKey: 'x', reqId: 'r', confirm,
    open: async url => pages[url] ?? { html: '<p>sin precio</p>', gone: false },
    post: async ({ body }) => { sent.push(body); const next = queue.shift(); if (next instanceof Error) throw next; return next } }).then(result => ({ ...result, sent }))
}

test('se pide con palabras propias y nada de más llega al servidor', () => {
  assert.equal(sanitizeErrand(raw({ request: '  ' })).error, 'no_request')
  assert.equal(sanitizeErrand(null).error, 'no_request')
  assert.equal(body({ request: 'x'.repeat(900) }).request.length, 500)
  assert.deepEqual(body({ shown: ['Molinillo', '', 5, null] }).shown, ['Molinillo'])
  assert.equal(body().known, undefined)
  assert.deepEqual(body({ known: { text: 'Juega a las 18:00', search: 'hora del partido', url: 'http://sitio.cl/a' } }).known, { text: 'Juega a las 18:00', search: 'hora del partido', url: null })
})

test('a internet sale la búsqueda sin nombres, y cada opción sigue en pie y con su precio escrito', async () => {
  const [good, gone, unread, invented] = ['https://cafe.cl/molinillo', 'https://cafe.cl/agotado', 'https://otra.cl/kit', 'https://nadie.cl/x']
  const { errand, costUSD, sent, searches } = await run([
    plan({ busqueda: 'Regalo para Ana, mujer que disfruta el café, hasta $30.000 en Valparaíso' }),
    said({ resumen: 'El molinillo es el que más usaría. Cuesta $19.990 en oferta.', opciones: [option('Molinillo manual', good, { precio: '$24.990' }), option('Prensa', gone, { precio: '$9.990' }),
      option('Kit de filtrado', unread, { precio: '$28.500', detalle: 'Trae jarra y filtros. Vale $28.500.' }), option('Inventado', invented)] }, [good, gone, unread]),
  ], { pages: { [good]: { html: '<b>$24.990</b>', gone: false }, [gone]: { html: '', gone: true }, [unread]: { html: '', gone: false } } })
  assert.equal(errand.outcome, 'found')
  assert.deepEqual(errand.options.map(item => [item.title, item.price, item.unsure]), [['Molinillo manual', '$24.990', undefined], ['Kit de filtrado', '$28.500', true]], 'si la página no deja verlo, la persona sabe que tiene que confirmarlo')
  assert.equal(errand.summary, 'El molinillo es el que más usaría.', 'un precio que no es de ninguna opción no se cuenta')
  assert.equal(errand.watch, undefined)
  assert.equal(searches, 1); assert.ok(costUSD > 0.01 && costUSD < ERRAND_RESERVE_USD, String(costUSD))
  const search = JSON.stringify(sent[1].input)
  assert.doesNotMatch(search, /Ana|hermana/); assert.match(search, /Valparaíso/)
  assert.equal(sent[1].max_tool_calls, 2); assert.equal(sent[0].tools, undefined, 'quien lee lo que se sabe de ella no busca')
})

test('un precio que la página desmiente se quita, y el resumen no nombra lo que ya no está', async () => {
  const [old, front, plain] = ['https://a.cl/kit', 'https://b.cl/', 'https://c.cl/taza']
  const { errand } = await run([plan(), said({ resumen: 'Elegiría la taza por el diseño. El kit Aurora es más completo.', opciones: [option('Taza de gres', plain, { detalle: `${'Hecha a mano en gres, con asa ancha. '.repeat(5)}` }),
    option('Prensa francesa', old, { precio: '$19.990' }), option('Kit Aurora', front, { precio: '$29.990' })] }, [old, front, plain])],
  { pages: { [old]: { html: '<b>$26.990</b>', gone: false }, [front]: { html: '<p>Bienvenida</p>', gone: false } } })
  assert.deepEqual(errand.options.map(item => [item.title, item.price]), [['Taza de gres', undefined], ['Prensa francesa', undefined]])
  assert.equal(errand.summary, 'Elegiría la taza por el diseño.')
  assert.ok(errand.options[0].detail.length <= 170 && errand.options[0].detail.endsWith('ancha.'), errand.options[0].detail)
})

test('un trámite trae su respuesta completa y la página donde se comprueba', async () => {
  const read = 'https://tramites.cl/fichas/3445/1/pdf', sheet = 'https://tramites.cl/fichas/3445/1'
  const answer = { resumen: `Cuesta $69.660. Lleva tu cédula vigente. ([tramites.cl](${read}?utm_source=openai#page=2))`, opciones: [option('Renovación de pasaporte', sheet, { precio: '$69.660' })] }
  const { errand } = await run([plan(), said(answer, [read])], { pages: { [sheet]: { html: '<p>Valor: $69.660</p>', gone: false } } })
  assert.deepEqual([errand.outcome, errand.summary, errand.options[0].price, errand.options[0].source.url], ['found', 'Cuesta $69.660. Lleva tu cédula vigente.', '$69.660', sheet])
  const bare = await run([plan(), said({ ...answer, resumen: `Lleva tu cédula vigente. ([tramites.cl](${read}))`, opciones: [] }, [read])])
  assert.deepEqual([bare.errand.outcome, bare.errand.options.map(item => item.source)], ['found', [{ title: 'tramites.cl', url: read }]])
  const invented = await run([plan(), said({ resumen: 'Lleva tu cédula ([x](https://nadie.cl/a/b)).', opciones: [option('Otra ficha', 'https://tramites.cl/fichas')] }, [read])])
  assert.deepEqual([invented.errand.outcome, invented.errand.options], ['nothing', []])
})

test('un nombre dicho solo en el encargo tampoco sale', async () => {
  const { sent } = await run([plan({ busqueda: 'Regalo para Rocío, amiga que pinta' }), said({ resumen: 'No encontré nada sólido.', opciones: [] })], { extra: { request: 'Un regalo para mi amiga Rocío, que pinta', userMemories: [] } })
  assert.doesNotMatch(JSON.stringify(sent[1].input), /Rocío/)
})

test('lo que no se busca se dice, y lo que falta se pregunta', async () => {
  const asks = await run([plan({ titulo: 'Pasajes', pregunta: '¿A qué ciudad viajas?' })])
  assert.deepEqual([asks.errand.outcome, asks.errand.summary, asks.sent.length], ['question', '¿A qué ciudad viajas?', 1])
  const cannot = await run([plan({ posible: false })])
  assert.deepEqual([cannot.errand.outcome, cannot.sent.length], ['cannot', 1])
  const nothing = await run([plan(), said({ resumen: 'No encontré ninguna abierta hoy.', opciones: [] })])
  assert.deepEqual([nothing.errand.outcome, nothing.errand.summary, nothing.errand.options], ['nothing', 'No encontré ninguna abierta hoy.', []])
})

test('la página que pega la persona es la que se mira', async () => {
  const url = 'https://tienda.cl/zapatillas'
  const { sent, errand } = await run([plan({ vigila: true, busqueda: 'Si baja el precio de esas zapatillas' }), said({ resumen: 'Hoy están a su precio normal.', pendiente: true, opciones: [option('Zapatillas', url, { precio: '$59.990' })] }, [url])],
    { extra: { request: `avísame si baja de precio ${url}?utm_source=x` }, pages: { [url]: { html: '$59.990', gone: false } } })
  assert.match(JSON.stringify(sent[1].input), /Mira esta página: https:\/\/tienda\.cl\/zapatillas/)
  assert.deepEqual(errand.watch, { text: 'Hoy están a su precio normal. Precio: $59.990', url, search: 'Si baja el precio de esas zapatillas' })
})

test('una caída no inventa nada y cuenta lo que pudo costar', async () => {
  const lost = await run([plan(), Object.assign(new Error('x'), { name: 'TimeoutError' })])
  assert.deepEqual([lost.errand, lost.outcome, lost.costUSD], [null, 'timeout', ERRAND_RESERVE_USD])
  const refused = await run([Object.assign(new Error('x'), { status: 429 })])
  assert.deepEqual([refused.errand, refused.costUSD], [null, 0], 'un rechazo no se cobra')
})

test('no repite lo que ya mostró, y el día y la hora van aparte', async () => {
  const url = 'https://teatro.cl/jazz', kickoff = Date.parse('2026-12-27T00:00:00Z')
  const { errand, sent } = await run([plan(), said({ resumen: 'El sábado hay jazz.', opciones: [option('Jazz en el parque', url, { fecha: '2026-12-26', hora: '21:00', zona: 'America/Santiago' }), option('MOLINILLO', url)] }, [url])],
    { extra: { shown: ['Molinillo'] }, confirm: async item => { assert.match(item.text, /^Jazz en el parque\. /); return kickoff } })
  assert.deepEqual(errand.options.map(item => [item.title, item.source.date, item.source.time]), [['Jazz en el parque', '2026-12-26', '21:00']])
  assert.match(JSON.stringify(sent[1].input), /yaVistas: Molinillo/)
})

test('lo que hay que vigilar guarda cómo está hoy', async () => {
  const url = 'https://liga.com/partido'
  const { errand } = await run([plan({ vigila: true, busqueda: 'Hora del partido Colo-Colo contra Palestino' }), said({ resumen: 'Juegan el domingo.', opciones: [option('Colo-Colo contra Palestino', url, { detalle: 'Se juega en el Monumental.', fecha: '2026-12-27' })] }, [url])])
  assert.deepEqual(errand.watch, { text: 'Juegan el domingo. Fecha: 2026-12-27', url, search: 'Hora del partido Colo-Colo contra Palestino' })
  const past = await run([plan({ vigila: true, busqueda: 'Apertura de inscripciones de la maratón' }), said({ resumen: 'Ya abrieron en octubre.', pendiente: false, opciones: [option('Inscripciones', url)] }, [url])])
  assert.deepEqual([past.errand.outcome, past.errand.watch], ['found', undefined], 'lo que ya pasó no se sigue vigilando')
  assert.equal(past.errand.options[0].source.title, 'liga.com', 'la página se llama como es, no como quien aparece en ella')
  const nothing = await run([plan({ vigila: true, busqueda: 'Apertura de inscripciones de la maratón' }), said({ resumen: 'Todavía no abren.', opciones: [] })])
  assert.deepEqual(nothing.errand.watch, { text: 'Todavía no abren', search: 'Apertura de inscripciones de la maratón' })
})

test('volver a mirar lee la misma página, y un cambio se comprueba antes de avisar', async () => {
  const url = 'https://liga.com/partido', other = 'https://otra.com/fixture', known = { text: 'Colo-Colo contra Palestino. Fecha: 2026-12-27 18:00', search: 'Hora del partido Colo-Colo contra Palestino', url }
  const page = `<main>${'Tabla de posiciones y noticias del torneo. '.repeat(8)} Colo-Colo recibe a Palestino el domingo a las 20:30.</main>`
  const answer = extra => ({ claro: true, cambio: true, ahora: 'Cambió la hora del partido.', fecha: '2026-12-27', hora: '20:30', zona: 'America/Santiago', ...extra })
  const check = async (answers, { html = page, sure = Date.parse('2026-12-27T23:30:00Z'), was = known } = {}) => {
    const sent = [], queue = [...answers]
    const result = await checkErrand({ body: body({ known: was }), context, country: 'CL', model: 'gpt-5.6-luna', apiKey: 'x', reqId: 'r', confirm: async () => sure, open: async () => ({ html, gone: false }), post: async ({ body }) => { sent.push(body); return queue.shift() } })
    return { ...result, sent }
  }
  const same = await check([said({ claro: true, cambio: false, ahora: '', fecha: null, hora: null, zona: null })])
  assert.deepEqual([same.errand.outcome, same.errand.summary, same.errand.watch], ['same', '', known]); assert.equal(same.sent.length, 1); assert.equal(same.sent[0].tools, undefined); assert.ok(same.costUSD < 0.005)
  const changed = await check([said(answer()), said({ ...answer(), url: other }, [other])])
  assert.deepEqual([changed.errand.outcome, changed.errand.summary, changed.errand.source], ['changed', 'Cambió la hora del partido.', { title: 'otra.com', url: other, date: '2026-12-27', time: '20:30' }])
  assert.equal(changed.errand.watch.text, 'Cambió la hora del partido. Fecha: 2026-12-27 20:30')
  assert.match(JSON.stringify(changed.sent[1].input), /Compruébalo en otra parte/); assert.equal(changed.sent[1].max_tool_calls, 1); assert.ok(changed.costUSD <= CHECK_RESERVE_USD)
  const old = await check([said(answer()), said({ ...answer({ cambio: false, ahora: '' }), url: other }, [other])])
  assert.equal(old.errand.outcome, 'same', 'un partido de la temporada pasada no se avisa')
  const doubtful = await check([said(answer()), said({ ...answer(), url: 'https://nadie.com/x' }, [other])])
  assert.deepEqual([doubtful.errand.outcome, doubtful.errand.summary, doubtful.errand.watch.text], ['unclear', '', known.text], 'un cambio que ninguna página dice tampoco')
  const unsure = await check([said(answer()), said({ ...answer(), url: other }, [other])], { sure: null })
  assert.deepEqual(unsure.errand.source, { title: 'otra.com', url: other, date: '2026-12-27' }, 'sin una página que confirme la hora, se dice el día')
  const price = { text: 'Zapatillas Cushion. Precio: $64.990', search: 'Precio de las zapatillas Cushion', url }
  const shop = `<main>${'Zapatillas Cushion para correr, envío a todo el país. '.repeat(8)}<b>$49.990</b></main>`
  const cheaper = answer({ ahora: 'Bajaron de $64.990 a $49.990.', fecha: null, hora: null, zona: null })
  const dropped = await check([said(cheaper)], { html: shop, was: price })
  assert.deepEqual([dropped.errand.outcome, dropped.errand.summary, dropped.sent.length], ['changed', 'Bajaron de $64.990 a $49.990.', 1], 'el precio está escrito ahí: no hace falta buscar')
  const invented = await check([said({ ...cheaper, ahora: 'Bajaron a $39.990.' }), said({ ...cheaper, cambio: false, ahora: '', url: null })], { html: shop, was: price })
  assert.deepEqual([invented.errand.outcome, invented.sent.length], ['same', 2])
  const silent = await check([said({ ...answer(), url: other }, [other])], { html: '' })
  assert.deepEqual([silent.errand.outcome, silent.sent.length], ['changed', 1], 'si la página no abre, se busca')
  assert.equal(aboutIt('<p>Otra cosa</p>', 'Colo-Colo contra Palestino'), '')
})

test('un precio se reconoce como lo escriba la página, y uno corto solo junto a su moneda', () => {
  for (const html of ['$24.990', '$24,990', '24990', '"price":"24990"', '$ 24&nbsp;990', '$24.990,00', '"price":24990.0']) assert.ok(writesAmount(html, '24990'), html)
  for (const html of ['$124.990', '$24.9905', '249.900', '$24.990.000', '']) assert.ok(!writesAmount(html, '24990'), html)
  for (const html of ['US$ 19.99', '$19,99', '<span>$</span><b>19.99</b>', '19,99 €', '"price": "19.99"', '&#36;19.99']) assert.ok(writesAmount(html, '19.99'), html)
  for (const html of ['versión 19.99', 'a 19 cuadras', '$190', '$1.19']) assert.ok(!writesAmount(html, '19'), html)
  assert.equal(honest('El primero cuesta $24.990. Es el que elegiría. Otro sale 30 mil pesos.', ['$24.990']), 'El primero cuesta $24.990. Es el que elegiría.')
  assert.equal(honest('Todos quedan bajo tus $30 mil.', ['hasta 30.000']), 'Todos quedan bajo tus $30 mil.')
})

test('una página que ya no existe se reconoce', async () => {
  const answer = (status, headers = {}) => async () => new Response(status === 200 ? '<p>hola</p>' : null, { status, headers: { 'content-type': 'text/html', ...headers } })
  assert.equal((await visit('https://a.com/x', { fetcher: answer(404) })).gone, true)
  assert.equal((await visit('https://a.com/x', { fetcher: answer(403) })).gone, false)
  assert.deepEqual(await visit('https://a.com/x', { fetcher: answer(200) }), { html: '<p>hola</p>', gone: false })
  const toFront = async url => url.endsWith('/x') ? new Response(null, { status: 302, headers: { location: '/' } }) : new Response('<p>portada</p>', { headers: { 'content-type': 'text/html' } })
  assert.equal((await visit('https://a.com/x', { fetcher: toFront })).gone, true)
  assert.equal((await visit('https://a.com/', { fetcher: toFront })).gone, false)
})

const database = (admission = 'admitted', extra = {}) => {
  const calls = []
  return { calls, async rpc(name, args) {
    calls.push({ name, args })
    return { data: { status: { focus_ai_admit: admission, focus_ai_begin_attempt: 'started', focus_ai_settle_attempt: 'settled', focus_ai_consume: 'ok', focus_ai_finish: 'completed' }[name], lease_id: 'lease', budget_level: 'normal', ...(name === 'focus_ai_admit' ? extra : {}) } }
  } }
}
const execute = async ({ admin = database(), extra, result = { errand: { outcome: 'found', title: 'Regalo', summary: '', options: [] }, outcome: 'found', costUSD: 0.02, usage: { input_tokens: 1, output_tokens: 1 }, searches: 2 } } = {}) => {
  const saved = process.env.OPENAI_API_KEY, tracked = []; process.env.OPENAI_API_KEY = 'offline-test'
  try { return { admin, tracked, out: await executeErrand({ admin, userId: 'synthetic', requestId: 'errand-1', body: body(extra), plan: 'free', run: async () => result, track: async event => { tracked.push(event); return { ok: true } } }) } }
  finally { if (saved === undefined) delete process.env.OPENAI_API_KEY; else process.env.OPENAI_API_KEY = saved }
}

test('cada encargo aparta su costo y tiene su propio límite, sin gastar mensajes', async () => {
  const { admin, out, tracked } = await execute()
  assert.equal(out.httpStatus, 200); assert.equal(out.body.errand.title, 'Regalo')
  const admit = admin.calls.find(call => call.name === 'focus_ai_admit').args
  assert.equal(admit.p_action_type, 'errand'); assert.deepEqual(admit.p_limits, { daily: 4, monthly: 20 })
  assert.equal(admit.p_policy.max_concurrent, 1); assert.ok(ERRAND_RESERVE_USD <= admit.p_policy.request_budget_usd)
  assert.equal(tracked[0].action_type, 'errand'); assert.equal(tracked[0].cost_override_usd, 0.02)
  const again = await execute({ extra: { known: { text: 'Abre el lunes', search: 'cuándo abre' } } })
  const check = again.admin.calls.find(call => call.name === 'focus_ai_admit').args
  assert.equal(check.p_action_type, 'errand_check'); assert.ok(CHECK_RESERVE_USD < ERRAND_RESERVE_USD)
  assert.equal(admissionPolicy().max_concurrent, 2, 'conversar no espera a que termine un encargo')
  assert.deepEqual(quotaLimits('free', ACTION_TYPES.ERRAND_CHECK), { daily: 2, monthly: 45 })
})

test('sin lugar, lo dice con sus palabras', async () => {
  const quota = await execute({ admin: database('quota', { period: 'daily', used: 4, limit: 4 }) })
  assert.deepEqual([quota.out.httpStatus, quota.out.body.error, quota.out.body.message], [429, 'errand_limit', 'Hoy ya hice 4 encargos tuyos. Mañana puedo hacer más.'])
  const month = await execute({ admin: database('quota', { period: 'monthly', used: 20, limit: 20 }) })
  assert.match(month.out.body.message, /Este mes ya hice 20/)
  // La base avisa desde la mitad del presupuesto: un tercer encargo en el día todavía cabe.
  const third = await execute({ admin: database('admitted', { budget_level: 'alert', daily_spent_usd: 0.2, monthly_spent_usd: 3, user_daily_spent_usd: 0.097, user_monthly_spent_usd: 0.4 }) })
  assert.equal(third.out.httpStatus, 200)
  const tight = await execute({ admin: database('admitted', { budget_level: 'alert', daily_spent_usd: 0.8, monthly_spent_usd: 3, user_daily_spent_usd: 0.05, user_monthly_spent_usd: 0.4 }) })
  assert.deepEqual([tight.out.httpStatus, tight.out.body.error], [429, 'ai_budget_reached'])
  assert.ok(!tight.admin.calls.some(call => call.name === 'focus_ai_begin_attempt'), 'no gasta')
  const failed = await execute({ result: { errand: null, outcome: 'timeout', costUSD: 0.045, usage: { input_tokens: 1, output_tokens: 1 }, searches: 0 } })
  assert.deepEqual([failed.out.httpStatus, failed.out.body.request_retryable], [503, true])
})

test('se entiende cuándo le deja un encargo', () => {
  for (const text of ['Búscame un regalo para mi hermana, hasta 30 mil', 'averigua cuánto cuesta renovar el pasaporte', 'compárame gimnasios cerca de mi casa', '¿cuánto cuestan las entradas para la Quinta?', 'dónde compro zapatillas baratas', 'a qué hora cierra el Jumbo hoy', 'avísame si baja de precio el iPhone', 'dime cuando abran las inscripciones', 'encárgate de encontrar un gásfiter', 'cotízame un pasaje a Lima']) assert.ok(asksErrand(text), text)
  for (const text of ['agenda reunión mañana a las 9', '¿qué tengo hoy?', 'estoy cansado', 'recuérdame comprar pan', 'mueve la reunión a las 5']) assert.ok(!asksErrand(text), text)
  const offer = [{ role: 'assistant', content: '¿Quieres que te busque opciones cerca de tu casa?' }]
  const asked = [{ role: 'user', content: 'Búscame hoteles baratos en La Serena para febrero' }, { role: 'assistant', content: '¿Qué fechas quieres y cuánto quieres gastar por noche?' }]
  assert.ok(asksErrand('del 10 al 14, hasta 60 mil', asked)); assert.ok(!asksErrand('no', asked)); assert.ok(!asksErrand('del 10 al 14, hasta 60 mil', asked.slice(1)))
  assert.equal(errandMemory({ memoryKey: 'encargo_hoteles', memoryValue: 'Hoteles en La Serena del 10 al 14 de febrero para 2, hasta $60.000 la noche' }, { message: 'del 10 al 14, hasta 60 mil', history: asked }).key, 'encargo_hoteles')
  assert.ok(asksErrand('dale', offer)); assert.ok(!asksErrand('dale')); assert.ok(!asksErrand('no, gracias', offer))
  assert.ok(dropsErrand('ya no busques el regalo')); assert.ok(!dropsErrand('busca otro regalo'))
  assert.match(errandNote('búscame un regalo'), /encargo_<tema>/)
  assert.match(errandNote('cancela lo del regalo', ['encargo_regalo: Regalo para tu hermana']), /forget_memory/)
  assert.match(errandNote('¿cómo va lo del regalo?', ['encargo_regalo: Un regalo para tu hermana. Lo estoy buscando.']), /búsquedas que haces TÚ/)
  // «Avísame si cambia» no se pierde aunque la IA solo anote qué mirar; y no se le pega a otro encargo.
  const wish = 'búscame un hotel en Pucón y avísame si cambia la hora del partido del sábado'
  assert.equal(errandMemory({ memoryKey: 'encargo_partido', memoryValue: 'La hora del partido del sábado' }, { message: wish }).value, 'La hora del partido del sábado. Avísame si cambia la hora del partido del sábado.')
  assert.equal(errandMemory({ memoryKey: 'encargo_hotel', memoryValue: 'Un hotel en Pucón' }, { message: wish }).value, 'Un hotel en Pucón')
  assert.equal(errandMemory({ memoryKey: 'encargo_partido', memoryValue: 'Avisar si cambia la hora del partido' }, { message: wish }).value, 'Avisar si cambia la hora del partido')
  // Contestar lo que faltaba sigue el mismo encargo, aunque el mensaje sea una sola palabra.
  const question = [{ role: 'assistant', content: 'Para seguir con tu encargo «Un gimnasio con piscina» me falta un dato: ¿En qué comuna lo buscas?' }]
  assert.match(errandNote('en Ñuñoa', ['encargo_un_gimnasio_con_piscina: Un gimnasio con piscina.'], question), /MISMA memoryKey/)
  assert.deepEqual(errandMemory({ memoryKey: 'encargo_un_gimnasio_con_piscina', memoryValue: 'Un gimnasio con piscina en Ñuñoa' }, { message: 'en Ñuñoa', history: question }),
    { key: 'encargo_un_gimnasio_con_piscina', value: 'Un gimnasio con piscina en Ñuñoa', category: 'preference' })
  assert.equal(errandMemory({ memoryKey: 'encargo_x', memoryValue: 'Un gimnasio' }, { message: 'en Ñuñoa', history: [{ role: 'assistant', content: '¿En qué te ayudo?' }] }), null)
  assert.equal(errandNote('hola'), '')
  const said = memoryValue => errandMemory({ memoryKey: 'encargo_x', memoryValue }, { message: 'búscame eso' }).value
  assert.equal(said('Buscas un gimnasio con piscina en Ñuñoa'), 'Un gimnasio con piscina en Ñuñoa')
  assert.equal(said('Quieres saber cuánto cuesta el pasaporte'), 'Cuánto cuesta el pasaporte')
  assert.equal(said('Un regalo para Ana, la hermana de la persona, hasta $20.000'), 'Un regalo para Ana, tu hermana, hasta $20.000')
  assert.equal(said('Juguetes para los hijos de la persona'), 'Juguetes para tus hijos')
  // Agregarle un dato al que ya va en camino lo cambia; nombrarlo, no.
  const going = { key: 'encargo_hoteles_en_la_serena', value: 'Hoteles en La Serena para febrero. Lo estoy buscando.' }
  assert.match(errandNote('del 10 al 14, hasta 60 lucas', [`${going.key}: ${going.value}`]), /MISMA memoryKey y memoryValue/)
  assert.deepEqual(errandMemory({ memoryKey: 'encargo hoteles en La Serena', memoryValue: 'Hoteles en La Serena del 10 al 14 de febrero, hasta $60.000. Lo estoy buscando.' }, { message: 'del 10 al 14, hasta 60 lucas', before: going }),
    { key: going.key, value: 'Hoteles en La Serena del 10 al 14 de febrero, hasta $60.000.', category: 'preference' })
  assert.equal(errandMemory({ memoryKey: going.key, memoryValue: 'Un regalo de plantas para Ana. Ya está, con sus páginas en la pestaña Focus.' }, { message: 'mejor algo de plantas', before: going }).value, 'Un regalo de plantas para Ana.')
  assert.equal(errandMemory({ memoryKey: going.key, memoryValue: 'Hoteles en La Serena para febrero.' }, { message: '¿cómo va eso?', before: going }), null)
  assert.ok(followNote('avísame cuando juegue Colo-Colo'), 'eso ya es un tema que se sigue')
  assert.equal(followNote('búscame entradas para el partido'), '')
  assert.deepEqual(errandMemory({ memoryKey: 'encargo Regalo Ana', memoryValue: 'Encargo: un regalo para su hermana, hasta $30.000' }, { message: 'búscame un regalo para mi hermana' }), { key: 'encargo_regalo_ana', value: 'Un regalo para su hermana, hasta $30.000', category: 'preference' })
  assert.equal(errandMemory({ memoryKey: 'encargo_x', memoryValue: 'un regalo' }, { message: 'hola' }), null)
})

test('«hazme una investigación de…» es un encargo', () => {
  for (const message of ['necesito que me hagas una investigación bien completa de terrenos en la costa', 'quiero una comparación de precios de cabañas', 'hazme una cotización de pasajes a Lima'])
    assert.ok(asksErrand(message), message)
  for (const message of ['mañana tengo que entregar la investigación de historia', 'terminé la cotización del proyecto'])
    assert.equal(errandMemory({ memoryKey: 'encargo_x', memoryValue: '' }, { message }), null)
})
test('un encargo largo se acorta donde termina una idea: nunca se pierde', () => {
  const said = 'Una investigación para comprar un terreno de unos 5.000 m² entre Pichilemu y Constitución, con agua, luz cercana, rol propio, acceso todo el año y a menos de 30 minutos de un pueblo con consultorio. '
    + 'Comparar al menos tres zonas con precios de referencia por parcela, revisar qué papeles pedir antes de firmar y qué gastos hay aparte, como notaría, Conservador y contribuciones. '
    + 'Recomendar la zona más conveniente para una familia con niños pequeños, e investigar créditos o subsidios para comprar terreno y qué piden los bancos.'
  const message = `necesito que me hagas una investigación bien completa de terrenos ${'y te cuento todo lo que buscamos '.repeat(40)}`
  const { value } = errandMemory({ memoryKey: 'encargo_terrenos', memoryValue: said }, { message })
  // La app acepta hasta 500 letras (`Errands.longest`).
  assert.ok(said.length > ERRAND_LENGTH && value.length <= ERRAND_LENGTH && value.length > 300, `${value.length}`)
  assert.ok(said.startsWith(value.slice(0, -1))); assert.match(value, /contribuciones\. Recomendar la zona más conveniente para una familia con niños pequeños\.$/)
  const alert = errandMemory({ memoryKey: 'encargo_terrenos', memoryValue: said }, { message: `${message}. Avísame si cambia el precio de los terrenos en Pichilemu.` }).value
  assert.ok(alert.length <= ERRAND_LENGTH); assert.match(alert, /Avísame si cambia el precio de los terrenos en Pichilemu\.$/)
  // Sin un punto ni una coma donde cortar, al menos no queda una palabra a medias.
  assert.match(errandMemory({ memoryKey: 'encargo_x', memoryValue: 'palabra '.repeat(120) }, { message: 'búscame eso' }).value, /palabra\.$/)
})

test('pedido en el chat, llega a la app como un encargo y no como un recuerdo', async t => {
  const saved = process.env.OPENAI_API_KEY, seen = []; process.env.OPENAI_API_KEY = 'offline-test'
  t.after(() => { saved === undefined ? delete process.env.OPENAI_API_KEY : process.env.OPENAI_API_KEY = saved })
  t.mock.method(console, 'info', () => {})
  const ask = async (message, action, extra = {}) => (await executeNovaRequest({ admin: database(), userId: 'u', requestId: 'r', plan: 'free', track: async () => ({ ok: true }),
    body: sanitizeNovaRequest({ clientNow, clientTimezone, message, errands: true, ...extra }).body,
    callProviders: { openai: async request => { seen.push(JSON.stringify(request)); return { output_text: JSON.stringify(wirePlan([wireAction(action)])), usage } } } })).body
  const save = { type: 'save_memory', memoryKey: 'encargo_regalo', memoryValue: 'Regalo para su hermana, que disfruta el café, hasta $30.000', memoryCategory: 'preference' }
  const asked = await ask('búscame un regalo para mi hermana, le gusta el café, hasta 30 mil', { ...save, sourceText: 'búscame un regalo para mi hermana' })
  assert.deepEqual(asked.actions.map(action => [action.type, action.memory]), [['save_memory', { key: 'encargo_regalo', value: save.memoryValue, category: 'preference' }]])
  assert.match(seen.at(-1), /encargo_<tema>/)
  await ask('búscame un regalo para mi hermana', save, { errands: false })
  assert.doesNotMatch(seen.at(-1), /encargo_<tema>/, 'una app que no sabe de encargos no los recibe')
  const dropped = await ask('ya no busques el regalo', { type: 'forget_memory', memoryKey: 'encargo_regalo', sourceText: 'ya no busques el regalo' }, { userMemories: ['encargo_regalo: Regalo para su hermana, hasta $30.000'] })
  assert.deepEqual(dropped.actions.map(action => [action.type, action.memory?.key]), [['forget_memory', 'encargo_regalo']])
  const pharmacy = await ask('búscame una farmacia de turno que tenga mis remedios', { ...save, sourceText: 'búscame una farmacia de turno', memoryKey: 'encargo_farmacia', memoryValue: 'Farmacia de turno hoy en Valparaíso que tenga remedios con receta' })
  assert.equal(pharmacy.actions[0]?.memory.key, 'encargo_farmacia', 'lo que pide hacer no es un dato delicado que guardar')
})
