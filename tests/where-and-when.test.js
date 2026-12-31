// Focus sabe dónde vive la persona y qué fechas vienen, y con eso recomienda sin preguntar.
import test from 'node:test'
import assert from 'node:assert/strict'
import { countryOf, datesContext, easter, saturdays, seasonOf, specialDates } from '../api/_lib/specialDates.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { selectNovaRoutes } from '../api/_lib/novaRouter.js'
import { prepareNovaRoute } from '../api/_lib/novaRuntime.js'
import { adviceSays, acceptedAdvice, asksWhatNow, dayLabel, freeSlots, wishes } from '../api/_lib/novaAdvice.js'
import { NOVA_CONTEXT_MARKER } from '../api/_lib/novaPrompt.js'
import { buildDayNotesPrompt, sanitizeDayNotes } from '../api/_lib/dayNotes.js'
import { memoryKeyFor, missingTopics, tellsHome } from '../api/_lib/knowMe.js'
import { ask } from './helpers/novaPerfect.js'

const NOW = Date.parse('2026-12-24T13:10:00Z') // jueves, 10:10 en Santiago
const today = buildDateContext(NOW, 'America/Santiago')
const holidays = (code, year) => specialDates(`${year}-01-01`, code, { days: 364, limit: 99 }).filter(item => item.holiday).map(item => item.date.slice(5))
const route = (message, extra = {}) => {
  const { body } = sanitizeNovaRequest({ message, clientNow: NOW, clientTimezone: 'America/Santiago', ...extra })
  return prepareNovaRoute(body, buildDateContext(body.clientNow, body.clientTimezone), selectNovaRoutes(body)[0])
}
const context = ready => JSON.parse(ready.systemPrompt.split(NOVA_CONTEXT_MARKER)[1])
const home = ['lugar_ciudad: Vives en Santiago, Chile']

test('los feriados de Chile se calculan, con los que se corren y los que se agregan', () => {
  assert.deepEqual([2024, 2025, 2026, 2027].map(easter), ['2024-03-31', '2025-04-20', '2026-04-05', '2027-03-28'])
  assert.deepEqual(holidays('CL', 2026), ['01-01', '04-03', '04-04', '05-01', '05-21', '06-21', '06-29', '07-16', '08-15', '09-18', '09-19', '10-12', '10-31', '11-01', '12-08', '12-25'])
  // 2027: San Pedro al lunes 28, el 17 de septiembre por ley, y el 12 de octubre al lunes 11.
  assert.deepEqual(holidays('CL', 2027), ['01-01', '03-26', '03-27', '05-01', '05-21', '06-21', '06-28', '07-16', '08-15', '09-17', '09-18', '09-19', '10-11', '10-31', '11-01', '12-08', '12-25'])
  // 2023: el 2 de enero y el 27 de octubre (las iglesias evangélicas cayeron martes).
  assert.ok(holidays('CL', 2023).includes('01-02') && holidays('CL', 2023).includes('10-27'))
})

test('en otros países, los suyos; sin saber el país, no se afirma ninguno', () => {
  assert.deepEqual(holidays('CO', 2026), ['01-01', '01-12', '03-23', '04-02', '04-03', '05-01', '05-18', '06-08', '06-15', '06-29', '07-20', '08-07', '08-17', '10-12', '11-02', '11-16', '12-08', '12-25'])
  assert.deepEqual(holidays('MX', 2026), ['01-01', '02-02', '03-16', '05-01', '09-16', '11-16', '12-25'])
  assert.deepEqual(holidays(null, 2026), [])
  assert.ok(specialDates('2026-12-24', null).some(item => item.name === 'Navidad' && !item.holiday))
  assert.deepEqual([countryOf('America/Santiago'), countryOf('Europe/Madrid'), countryOf('Asia/Tokyo'), countryOf('America/Santiago', ['lugar_ciudad: Vives en Madrid, España'])], ['CL', 'ES', null, 'ES'])
  assert.deepEqual([seasonOf('2026-12-24', 'CL'), seasonOf('2026-12-24', 'ES'), seasonOf('2026-07-10', 'CL'), seasonOf('2026-07-10', 'CO')], ['verano', 'invierno', 'invierno', null])
})

test('las fechas llegan con su día y su fin de semana largo', () => {
  assert.deepEqual(datesContext(specialDates('2026-12-24', 'CL'), date => dayLabel(date, today)), {
    'hoy jueves 2026-12-24': 'Nochebuena', 'mañana viernes 2026-12-25': 'Navidad, feriado, fin de semana largo de viernes a domingo',
    'jueves 2026-12-31': 'víspera de Año Nuevo', 'viernes 2027-01-01': 'Año Nuevo, feriado, fin de semana largo de viernes a domingo' })
  assert.deepEqual(saturdays('2026-12-24', 3), ['2026-12-26', '2027-01-02', '2027-01-09']); assert.equal(saturdays('2026-12-26', 1)[0], '2026-12-26')
})

test('«quiero ir a la playa»: va con dónde vive, la estación, las fechas y el 31 libre, y piensa un poco', () => {
  const ready = route('quiero ir a la playa', { userMemories: home }), data = context(ready)
  assert.equal(data.country, 'Chile'); assert.equal(data.season, 'verano'); assert.equal(data.dates['jueves 2026-12-31'], 'víspera de Año Nuevo')
  assert.match(data.freeSlots['jueves 2026-12-31'], /libres/, 'El 31 está a más de una semana y también se ve')
  assert.match(ready.reminder, /no le preguntes qué día/); assert.match(ready.reminder, /jueves 2026-12-31 \(víspera de Año Nuevo\)/)
  assert.match(ready.reminder, /LUGAR: Vives en Santiago, Chile\./); assert.doesNotMatch(ready.reminder.split('Elige una')[0], /Navidad|Nochebuena/)
  assert.equal(ready.reasoningEffort, 'low')
  // Sin saber la ciudad, igual recomienda y la pide de paso.
  assert.match(route('quiero ir a la playa').reminder, /no sabes en qué ciudad vive: recomienda igual/)
  // Navidad es en familia: no se ofrece, salvo que la nombre.
  assert.ok(!Object.keys(data.freeSlots).some(day => /12-2[45]/.test(day))); assert.ok(Object.keys(context(route('quiero ir a la playa el 25')).freeSlots).some(day => day.includes('12-25')))
  // Con una cena el 31 no se ofrece ese día, aunque tenga la mañana libre; si lo nombra, sí se ve.
  const busy = route('quiero ir a la playa', { events: [{ id: 'e1', title: 'Cena familiar', date: '2026-12-31', time: '1:00 PM', endTime: '11:00 PM' }] })
  assert.doesNotMatch(busy.reminder, /2026-12-31/); assert.equal(context(busy).freeSlots['jueves 2026-12-31'], undefined); assert.equal(context(busy).dates['jueves 2026-12-31'], undefined)
})

test('una app que puede usar la ubicación del iPhone no le pide que escriba dónde vive', async () => {
  const beach = route('quiero ir a la playa', { canLocate: true })
  assert.ok(beach.wantsCity); assert.match(beach.reminder, /no le preguntes ni le pidas dónde vive/); assert.doesNotMatch(beach.reminder, /si te cuenta en qué ciudad vive/)
  // Las apps anteriores siguen preguntándolo, y quien ya lo contó no ve la oferta.
  assert.ok(!route('quiero ir a la playa').wantsCity); assert.ok(!route('quiero ir a la playa', { canLocate: true, userMemories: home }).wantsCity)
  assert.ok(route('¿sabes dónde vivo?', { canLocate: true }).wantsCity); assert.ok(!route('comprar pan', { canLocate: true }).wantsCity)
  const plan = { mode: 'chat_only', needsClarification: false, clarificationQuestion: null, userConfirmationText: 'Te recomiendo ir el jueves 31 de diciembre a las 10:00 a Viña del Mar. ¿Te lo agendo?', actions: [] }
  assert.equal((await ask('quiero ir a la playa', plan, { canLocate: true })).wants_city, true)
  assert.equal((await ask('quiero ir a la playa', plan)).wants_city, undefined)
})

test('con la ciudad que dio el iPhone recomienda de nuevo, sin guardarla otra vez', () => {
  const history = [{ role: 'user', content: 'quiero ir a la playa' }, { role: 'assistant', content: 'Te recomiendo ir el jueves 31 de diciembre a las 10:00 a Viña del Mar. ¿Te lo agendo?' }]
  const ready = route('Vivo en La Serena', { history, canLocate: true, userMemories: ['lugar_ciudad: Vives en La Serena, Chile'] })
  assert.match(ready.reminder, /LUGAR: Vives en La Serena\./); assert.match(ready.reminder, /no uses save_memory/); assert.ok(!ready.wantsCity)
  assert.equal(ready.reasoningEffort, 'low'); assert.match(context(ready).freeSlots['jueves 2026-12-31'], /libres/)
  // Si lo escribió ella, todavía hay que guardarlo.
  assert.match(route('vivo en La Serena', { history }).reminder, /save_memory lugar_ciudad/)
  assert.equal(route('vivo en La Serena').reminder, '')
  // Se mudó: lo de antes no cuenta como guardado. Y «vivo en una casa» no dice la ciudad.
  const moved = route('Ahora vivo en Valdivia', { history, userMemories: home }).reminder
  assert.match(moved, /save_memory lugar_ciudad/); assert.match(moved, /LUGAR: Vives en Valdivia\./)
  assert.doesNotMatch(route('vivo en una casa con patio', { history, userMemories: home }).reminder, /LUGAR: Vives en una casa/)
})

test('un mensaje cualquiera no carga con esto', () => {
  const plain = route('comprar pan'), data = context(plain)
  assert.equal(data.dates, undefined); assert.equal(data.country, undefined); assert.equal(plain.reminder, ''); assert.equal(plain.reasoningEffort, 'none')
  for (const text of ['quiero que me recuerdes comprar pan', 'quiero comprar un regalo', 'quiero agendar una reunión', 'comprar pan', 'tengo dentista mañana a las 4']) assert.ok(!wishes(text), text)
  for (const text of ['quiero ir a la playa', 'tengo ganas de salir a comer', 'me dieron ganas de nadar', '¿qué puedo hacer el sábado?', 'me gustaría subir un cerro', 'vamos a la playa']) assert.ok(wishes(text), text)
  // Con la hora dicha hay que anotarlo, no recomendar.
  assert.doesNotMatch(route('quiero ir a la playa el sábado a las 11').reminder, /recomiéndaselo/)
})

test('un rato libre es para algo suyo, no para un paseo', () => {
  const tasks = [{ id: 'a', label: 'Escribir el informe', done: false }]
  for (const text of ['Tengo dos horas libres ahora, ¿qué hago?', '¿Qué hago ahora?', 'tengo la tarde libre, ¿qué me recomiendas?', 'tengo libre hasta las 5, en qué lo aprovecho', 'me queda media hora libre, qué adelanto', 'estoy desocupada, por dónde parto']) {
    const { reminder } = route(text, { tasks })
    assert.ok(asksWhatNow(text), text); assert.match(reminder, /algo SUYO de tasks/, text); assert.doesNotMatch(reminder, /LUGAR:/, text)
  }
  // La hora que ofrece todavía no llega cuando conteste que sí.
  assert.match(route('¿Qué hago ahora?', { tasks }).reminder, /«¿Te lo agendo hoy a las 10:20\?»/)
  // Sin nada por hacer, se le recomienda algo; otro día sigue siendo un panorama.
  assert.match(route('¿Qué hago ahora?').reminder, /LUGAR:/); assert.match(route('¿qué hago el sábado?', { tasks }).reminder, /LUGAR:/)
  for (const text of ['quiero ir a la playa', '¿qué hago el sábado?', 'tengo libre el sábado, qué puedo hacer', 'recuérdame en un rato sacar la ropa', '¿qué puedo hacer con la app?', 'ahora tengo clase', 'qué hago si no suena la alarma']) assert.ok(!asksWhatNow(text), text)
})

test('si habla de un día que es feriado, Focus lo sabe', () => {
  const dentist = route('dentista mañana a las 10')
  assert.deepEqual(Object.keys(context(dentist).dates), ['mañana viernes 2026-12-25']); assert.match(dentist.reminder, /feriado/)
  assert.equal(route('dentista el lunes a las 10').reminder, '')
})

test('si pregunta cuándo comprar algo, sabe que en Navidad está cerrado', () => {
  const closed = /tiendas y oficinas cerradas por feriado: mañana viernes 2026-12-25\./
  assert.match(route('¿cuándo compro el regalo?').reminder, closed)
  assert.doesNotMatch(route('quiero ir a la playa').reminder, closed, 'para una salida, el feriado sirve')
  assert.doesNotMatch(route('dale', { history: [{ role: 'user', content: '¿cuándo compro el regalo?' }, { role: 'assistant', content: 'Te recomiendo comprarlo hoy a las 17:00.' }] }).reminder, closed, 'el día ya está elegido')
})

test('aceptar «el 31» agenda el 31 aunque falte más de una semana', () => {
  const history = [{ role: 'user', content: 'quiero ir a la playa' }, { role: 'assistant', content: 'Te recomiendo ir el 31 de diciembre a las 10:00 a Viña del Mar. ¿Te lo agendo?' }]
  const advice = acceptedAdvice('dale', history)
  assert.ok(adviceSays(advice, '2026-12-31', '10:00', today)); assert.ok(!adviceSays(advice, '2027-01-31', '10:00', today)); assert.ok(!adviceSays(advice, '2026-12-30', '10:00', today))
  assert.ok(freeSlots([], today, '', [], ['2026-12-31'])['jueves 2026-12-31']); assert.equal(Object.keys(freeSlots([], today)).length, 7)
})

test('dónde vive se guarda una sola vez, aunque se mude o la IA le cambie el nombre', async () => {
  assert.equal(memoryKeyFor('ubicacion', 'Vives en Viña del Mar'), 'lugar_ciudad')
  for (const text of ['Vives en Viña del Mar', 'Vives en La Serena', 'Vives en Las Condes']) assert.ok(tellsHome(text), text)
  for (const text of ['Vives en una casa con patio', 'Vives en la casa de tu abuela', 'Vives con tus papás', 'Quieres vivir en Madrid']) assert.ok(!tellsHome(text), text)
  assert.ok(!missingTopics(home).some(topic => topic.id === 'lugar'))
  const said = 'me mudé a Valdivia'
  const plan = { mode: 'chat_with_action', needsClarification: false, clarificationQuestion: null, userConfirmationText: '',
    actions: [{ type: 'save_memory', sourceText: said, memoryKey: 'lugar_actual', memoryValue: 'Vives en Valdivia, Chile', memoryCategory: null, confidence: 'high' }] }
  for (const [before, key] of [['lugar_ciudad: Vives en Santiago, Chile', 'lugar_ciudad'], ['ubicacion: Vives en Santiago', 'ubicacion']]) {
    const out = await ask(said, plan, { userMemories: [before] })
    assert.deepEqual(out.actions.map(action => `${action.memory.key} = ${action.memory.value}`), [`${key} = Vives en Valdivia, Chile`])
  }
})

test('los avisos que escribe Focus también saben qué fecha viene', () => {
  const { body } = sanitizeDayNotes({ clientNow: NOW, clientTimezone: 'America/Santiago', userMemories: home, events: [], tasks: [], history: [], moments: [{ id: 'm1', date: '2026-12-26', time: '11:00' }] })
  const data = JSON.parse(buildDayNotesPrompt(body, today).split(NOVA_CONTEXT_MARKER)[1])
  assert.equal(data.pais, 'Chile'); assert.equal(data.estacion, 'verano'); assert.equal(data.fechas['jueves 2026-12-31'], 'víspera de Año Nuevo')
})
