#!/usr/bin/env node
// Dictados LARGOS con el modelo real (22-12-2026): un minuto o más de voz, sin comas y con
// muchas actividades juntas. Comprueba que no falte ninguna y que la app instalada las acepte.
// No toca Supabase ni cuentas. Unos US$0,04; tope US$0,14.
// Uso: node …/largos.mjs <salida.json> [--only=L01,L02]
import './red.mjs'
import { readFileSync, writeFileSync } from 'node:fs'
import { parseEnv } from 'node:util'
import { randomUUID } from 'node:crypto'
import { fileURLToPath } from 'node:url'
const root = fileURLToPath(new URL('../../../../', import.meta.url)), out = process.argv[2]
if (!out || out.startsWith('--')) throw new Error('uso: largos.mjs <salida.json> [--only=…]')
const only = process.argv.find(arg => arg.startsWith('--only='))?.slice(7).split(',')
process.env.OPENAI_API_KEY ||= parseEnv(readFileSync(root + '.env.local', 'utf8')).OPENAI_API_KEY
const { executeNovaRequest } = await import(root + 'api/_lib/novaRuntime.js')
const { sanitizeNovaRequest } = await import(root + 'api/_lib/novaSafety.js')
const NOW = Date.parse('2026-12-22T13:09:10Z') // martes 22 de diciembre de 2026, 10:09 en Santiago
const uuid = n => `00000000-0000-4000-8000-0000000000${String(n).padStart(2, '0')}`
const ev = (n, title, day, time, endTime = '') => ({ id: uuid(n), title, date: `2026-12-${day}`, time, endTime, section: 'focus' })
const events = [ev(1, 'Trabajar para Focus', 22, '8:23 AM'), ev(2, 'Dentista', 22, '6:00 PM'), ev(3, 'Clase de Teorías', 23, '10:00 AM', '11:30 AM'),
  ev(4, 'Gimnasio', 23, '7:00 PM', '8:00 PM'), ev(5, 'Reunión con Juan Pablo', 24, '4:00 PM', '5:00 PM')]
const tasks = [['Llamar al banco', 22], ['Comprar regalo para mi mamá', 24]].map(([label, day], i) => ({ id: uuid(20 + i), label, done: false, priority: 'Media', category: 'semana', date: `2026-12-${day}` }))
// Esperado: «día hora» por evento y «tarea» por pendiente; null = se lee a mano.
const T = n => Array(n).fill('tarea')
const cases = [
  ['L01', 'Hola necesito que me ayudes a organizar toda la semana porque tengo muchas cosas mira mañana tengo que ir al dentista a las diez de la mañana y después de eso tengo que pasar al banco como a las doce a dejar unos papeles y a las dos de la tarde almuerzo con mi mamá en su casa y después a las cuatro y media tengo reunión con Juan Pablo por lo de la aplicación y el jueves tengo partido de fútbol a las nueve de la noche y antes a las siete tengo que ir a buscar a mi hermano al colegio y el viernes en la mañana a las nueve tengo clases y a las once prueba de economía y también tengo que comprar pan leche y huevos y pagar la cuenta de la luz antes del viernes y llamar al seguro del auto porque el otro día me llegó un correo y el sábado es el cumpleaños de la Cata a las ocho de la noche y tengo que comprarle un regalo antes así que el sábado en la mañana a las once voy al centro comercial y el domingo quiero salir a correr a las diez de la mañana y después a la una almuerzo familiar y en la tarde a las cinco tengo que estudiar para la prueba de cálculo del lunes que es a las ocho y media de la mañana y eso sería todo por ahora',
    ['23 10:00', '23 12:00', '23 14:00', '23 16:30', '24 21:00', '24 19:00', '25 09:00', '25 11:00', '26 20:00', '26 11:00', '27 10:00', '27 13:00', '27 17:00', '28 08:30', ...T(3)]],
  ['L02', 'A ver te cuento todo lo que tengo mañana en la mañana tengo que ir al dentista a las diez y después de eso tengo que pasar al banco como a las doce a dejar unos papeles eh y a las dos de la tarde almuerzo con mi mamá en su casa después a las cuatro y media tengo reunión con Juan Pablo por lo de la aplicación el jueves tengo partido de fútbol a las nueve de la noche y antes a las siete tengo que ir a buscar a mi hermano el viernes en la mañana a las nueve tengo clases y a las once prueba de economía ah y también tengo que comprar pan leche y huevos pagar la cuenta de la luz antes del viernes y llamar al seguro del auto el sábado es el cumpleaños de la Cata a las ocho de la noche y el domingo quiero salir a correr a las diez de la mañana',
    ['23 10:00', '23 12:00', '23 14:00', '23 16:30', '24 21:00', '24 19:00', '25 09:00', '25 11:00', '26 20:00', '27 10:00', ...T(3)]],
  ['L03', 'ya hoy día ha sido un caos te cuento a las once tengo que llamar a mi mamá después a las doce y media almuerzo rápido porque a la una y media tengo que estar en la oficina a las tres tengo reunión con el equipo de diseño y a las cuatro y cuarto me junto con la Fran para ver lo de la presentación después a las seis no perdón a las seis y media paso al supermercado y a las ocho comida con mis suegros y si alcanzo a las diez veo la película con la Cata',
    ['22 11:00', '22 12:30', '22 13:30', '22 15:00', '22 16:15', '22 18:30', '22 20:00', '22 22:00']],
  ['L04', 'necesito que me anotes todos los pendientes que tengo que hacer son comprar comida para el perro pagar el gas renovar el carnet de identidad llamar al seguro mandar el correo al profesor devolver el libro a la biblioteca arreglar la llave de la cocina pedir hora al oculista comprar ampolletas lavar el auto ordenar la pieza imprimir los apuntes cancelar la suscripción del gimnasio y escribirle a la tía Marta',
    T(14)],
  ['L05', 'oye sabes que hoy fue un día súper raro porque me desperté tarde y después no encontraba las llaves y cuando salí estaba lloviendo y se me mojó todo y llegué atrasado a la reunión y el jefe estaba enojado pero al final salió bien porque la presentación quedó buena y después me fui a almorzar con la Dani que hace tiempo que no la veía y conversamos harto y me contó que se va a cambiar de casa y que necesita ayuda con la mudanza entonces quedamos en que el sábado a las diez de la mañana la voy a ayudar y también me acordé de que tengo que llevarle las cajas que tengo en la bodega así que eso anótame eso porfa que si no se me olvida',
    null],
  ['L06', 'este es mi horario de la próxima semana el lunes a las ocho y media cálculo a las diez y cuarto física y a las doce programación el martes a las nueve inglés y a las once y media química el miércoles a las ocho y media cálculo de nuevo a las dos laboratorio de física y a las cuatro y media ayudantía el jueves a las diez programación y a las tres deporte y el viernes a las nueve inglés y a las once taller de proyectos',
    ['28 08:30', '28 10:15', '28 12:00', '29 09:00', '29 11:30', '30 08:30', '30 14:00', '30 16:30', '31 10:00', '31 15:00', '01 09:00', '01 11:00']],
  ['L07', 'mañana quiero un día bien ordenado entonces me levanto a las siete a las siete y media salgo a trotar hasta las ocho y cuarto después desayuno a las ocho y media de nueve a once estudio teorías de once y media a una hago el informe a la una almuerzo de dos a cuatro trabajo en Focus a las cuatro y media café con el Nico de cinco y media a siete sigo con el informe a las siete gimnasio y a las nueve comida',
    null],
  ['L08', 'el miércoles que viene o sea el treinta tengo control médico a las nueve no mentira a las nueve y media y después a las doce almuerzo con el Pedro ah no con el Pablo y en la tarde a las cinco tengo que ir a buscar el pasaporte y el treinta y uno a las nueve de la noche es la cena de año nuevo en la casa de mis papás y tengo que llevar el postre así que el treinta y uno en la mañana a las once lo preparo',
    ['30 09:30', '30 12:00', '30 17:00', '31 21:00', '31 11:00']],
  ['L09', 'ya te voy a dictar todo lo que tengo de aquí a fin de año para que quede todo anotado y no se me olvide nada mañana miércoles a las nueve de la mañana tengo que ir a dejar el auto al taller y a las once y media lo paso a buscar después a la una almuerzo con mi papá en el centro y a las cuatro reunión con el contador que me va a explicar lo de los impuestos y a las ocho de la noche ensayo con la banda el jueves en la mañana a las diez tengo que ir a comprar las cosas para la cena de navidad a las doce pasar a buscar la torta y a las nueve de la noche es la cena en la casa de mi abuela el viernes a la una almuerzo de navidad con la familia de la Cata y a las siete de la tarde vuelvo a mi casa el sábado a las once voy a la feria con mi hermana y a las cinco de la tarde cumpleaños de mi sobrino el domingo a las diez salgo en bicicleta con el grupo y a las seis de la tarde tengo que estudiar para la prueba el lunes a las ocho y media prueba de economía a las doce reunión de pauta y a las siete de la tarde gimnasio el martes a las tres de la tarde hora al dentista y a las seis pilates el miércoles treinta a las diez entrega del informe final y a las dos de la tarde despedida de la oficina y el jueves treinta y uno a las diez de la noche fiesta de año nuevo y aparte de eso me falta comprar los regalos pagar la patente del auto llamar al arquitecto y mandar las fotos a mi mamá y creo que con eso sería todo si me acuerdo de algo más te aviso',
    ['23 09:00', '23 11:30', '23 13:00', '23 16:00', '23 20:00', '24 10:00', '24 12:00', '24 21:00', '25 13:00', '25 19:00', '26 11:00', '26 17:00', '27 10:00', '27 18:00', '28 08:30', '28 12:00', '28 19:00', '29 15:00', '29 18:00', '30 10:00', '30 14:00', '31 22:00', ...T(4)]],
  ['L10', 'tengo hartas cosas esta semana y no sé por dónde empezar porque tengo la prueba de economía el lunes el informe para el viernes y además el trabajo en Focus que no avanza y encima mi mamá quiere que la acompañe al médico y mi polola está sentida porque no la he visto en toda la semana y siento que no me alcanza el tiempo para nada qué harías tú en mi lugar por dónde parto', null],
  ['L11', 'oye el dentista de hoy cámbialo a las siete y la reunión con Juan Pablo muévela para el viernes a la misma hora y borra el gimnasio de mañana porque no voy a ir y agrega mañana a las ocho de la noche cine con la Cata el jueves a las once de la mañana peluquería y a las seis de la tarde comprar los regalos y lo del banco ya lo hice', null],
  ['L12', 'mañana tengo dentista a las diez de la mañana mañana tengo dentista a las diez de la mañana y después paso al banco a las doce y después paso al banco a las doce y a las dos almuerzo con mi mamá y a las cuatro y a las cuatro reunión con el Tomás', ['23 10:00', '23 12:00', '23 14:00', '23 16:00']],
  // Tal como los escribió el iPhone de un audio de 69 y de 65 segundos (ver voice-2026-12-22).
  ['L13', 'A ver te cuento todo lo que tengo mañana en la mañana tengo que ir al dentista a las 10 y después de eso tengo que pasar al banco como a las 12 a dejar unos papeles. Y a las dos de la tarde almuerzo con mi mamá en su casa. Después a las 4:30 tengo reunión con Juan Pablo por lo de la aplicación. El jueves tengo partido de fútbol a las nueve de la noche y antes a las siete tengo que ir a buscar a mi hermano. El viernes en la mañana a las nueve tengo clases y a las 11 prueba de economía. Ay también tengo que comprar pan leche y huevos pagar la cuenta de la luz antes del viernes. Y llamar al seguro del auto el sábado es el cumpleaños de la cata a las ocho de la noche. Y el domingo quiero salir a correr a las 10 de la mañana',
    ['23 10:00', '23 12:00', '23 14:00', '23 16:30', '24 21:00', '24 19:00', '25 09:00', '25 11:00', ...T(3), '26 20:00', '27 10:00']],
  ['L14', 'Hola necesito que me ayudes a organizar toda la semana porque tengo muchas cosas mira mañana tengo que ir al dentista a las 10 de la mañana y después de eso tengo que pasar al banco como a las 12 a dejar unos papeles y a las dos de la tarde almuerzo con mi mamá en su casa y después a las 4:30 tengo reunión con Juan Pablo por lo de la aplicación y el jueves tengo partido de fútbol a las nueve de la noche y antes a las siete tengo que ir a buscar a mi hermano al colegio y el viernes en la mañana a las nueve tengo clase clases y a las 11 prueba de economía y también tengo que comprar pan leche y huevos y pagar la cuenta de la luz antes del viernes y llamar al seguro del auto porque el otro día me llegó un correo y el sábado es el cumpleaños de la cata a las ocho de la noche y tengo que comprarle un regalo antes así que el sábado en la mañana a las 11 voy al centro comercial y el domingo quiero salir a correr a las 10 de la mañana y después a la una al almuerzo familiar y en la tarde a las cinco tengo que estudiar para la Prueba de cálculo de lunes que es a las 8:30 de la mañana y eso sería todo por ahora', null],
  // Con rarezas por el medio: algo que no va, una duda, un «cuando salga», una rutina, una pregunta.
  ['L15', 'mañana tengo dentista a las nueve después a las doce paso al banco a las dos almuerzo con mi mamá y no me agendes nada para el viernes porque voy a estar en la playa y quizás el sábado vaya al cine pero todavía no sé y el jueves cuando salga del trabajo a las seis paso a buscar la torta', ['23 09:00', '23 12:00', '23 14:00', '24 18:00']],
  ['L16', 'a ver anota mi rutina todos los días me levanto a las siete de lunes a viernes entro a trabajar a las nueve los martes y los jueves tengo inglés a las siete de la tarde y el sábado a las once tengo peluquería y el domingo almuerzo donde mis papás a la una y media', null],
  ['L17', 'mañana tengo médico a las tres de la tarde y el jueves partido a las nueve de la noche y el viernes prueba de economía a las once ah y a qué hora me conviene estudiar para la prueba', null],
  ['L18', 'el jueves a las diez peluquería a las doce busco la torta y el sábado a las once feria con mi hermana y el martes veintitrés a las seis pilates y el domingo a las cinco cine', null],
  // Una pausa al hablar parte la frase: la app las une con un punto.
  ['J1', 'Tengo reunión con el contador. Mañana a las cuatro de la tarde. Y el jueves. Partido de fútbol a las nueve de la noche. Y tengo que comprar. Pan y leche', ['23 16:00', '24 21:00', 'tarea']],
  ['J2', 'Tengo reunión con el contador, mañana a las cuatro de la tarde, y el jueves, partido de fútbol a las nueve de la noche, y tengo que comprar, pan y leche', ['23 16:00', '24 21:00', 'tarea']],
  ['J3', 'Tengo reunión con el contador mañana a las cuatro de la tarde y el jueves partido de fútbol a las nueve de la noche y tengo que comprar pan y leche', ['23 16:00', '24 21:00', 'tarea']],
  ['J4', 'El sábado voy a. La casa de mi abuela a las. Cinco de la tarde. Y después. A las nueve. Tengo una fiesta', ['26 17:00', '26 21:00']],
]
const admin = { rpc: async name => ({ data: { focus_ai_admit: { status: 'admitted', lease_id: 'l', budget_level: 'normal' }, focus_ai_begin_attempt: { status: 'started', budget_level: 'normal' },
  focus_ai_settle_attempt: { status: 'settled' }, focus_ai_consume: { status: 'ok' }, focus_ai_finish: { status: 'completed' } }[name] }) }
const at = value => { const m = String(value).match(/^(\d+):(\d+) (AM|PM)$/); return `${String(Number(m[1]) % 12 + (m[3] === 'PM' ? 12 : 0)).padStart(2, '0')}:${m[2]}` }
const outcome = action => action.event ? `${action.event.date.slice(8)} ${at(action.event.time)}` : { edit_event: 'editar', delete_event: 'borrar', complete_task: action.done ? 'hecha' : 'pendiente', add_task: 'tarea' }[action.type] || action.type
/** NovaActionValidator.swift, tal como está en la build 54. */
function appRejects(answer, message, hasCard) {
  const verbs = 'jugar comer cenar almorzar dormir salir volver estudiar trabajar leer escribir llamar comprar pagar responder preparar revisar limpiar'.split(' ')
  const links = 'a para de del con sin y o u que luego después despues'.split(' ')
  const actions = answer.mode === 'proposal' ? answer.proposed_actions : answer.actions
  if (hasCard && answer.mode === 'proposal' && !answer.replacesProposalId) return 'propuesta sin reemplazo'
  if (hasCard && answer.mode === 'chat_with_action') return 'cambio directo con propuesta abierta'
  if (answer.confidence < 0.55 && answer.mode !== 'clarification') return 'confianza baja'
  for (const { event, task } of actions || []) {
    if (task && (!task.label || task.label.length > 80)) return 'tarea larga'
    if (!event) continue
    const title = event.title.toLowerCase(), words = title.split(/\s+/)
    if (!title || title.length > 60 || /\s{2,}|\b\d{1,2}:\d{2}\b|\ba las? \d{1,2}\b|\ben \d{1,3}\s*(min|hora)/.test(title)) return `título: ${title}`
    if (/\b(?:que|luego (?:de )?|despu[ée]s (?:de )?)\s*(?:llevar|volver|comer|cenar|almorzar|salir|ir|hacer|tomar|traer|estudiar|trabajar|jugar|leer)\b/.test(title)) return `encadenado: ${title}`
    if (words.some((word, i) => i && verbs.includes(word) && !links.includes(words[i - 1]))) return `verbo suelto: ${title}`
    if (event.endTime && at(event.endTime) <= at(event.time)) return `termina antes de empezar: ${title}`
  }
  return null
}
// Por qué dudó en cada intento: lo dice el registro del servidor.
const doubts = new Map()
console.info = (tag, line) => { if (tag === '[nova_request]') { const log = JSON.parse(line); doubts.set(log.request_id, log.doubts || []) } }
const rows = []
let spent = 0
await Promise.all(cases.filter(([id]) => !only || only.includes(id)).map(async ([id, message, expected, history = [], open = null], index) => {
  await new Promise(resolve => setTimeout(resolve, index % 6 * 400))
  if (spent > 0.14) return
  const extra = []
  const { body } = sanitizeNovaRequest({ message, novaPersonality: 'focus', mode: 'novaChat', events: [...events, ...extra], tasks, history, clientNow: NOW, clientTimezone: 'America/Santiago',
    discussedEventIds: extra.map(item => item.id), userMemories: [], ...(open ? { pendingProposal: open, pendingReview: { id: open.id, originalRequest: open.originalRequest, actionLabels: ['Crear: Estudiar Teorías'] } } : {}) })
  const raws = [], started = Date.now(), requestId = randomUUID()
  let cost = 0, tokens = 0
  const { body: answer } = await executeNovaRequest({ admin, userId: 'bateria-local', requestId, body, plan: 'free',
    track: async event => { tokens += event.usage?.output_tokens || 0; cost += event.cost_override_usd || 0; spent += event.cost_override_usd || 0; raws.push(event.error_type); return { ok: true } } })
  const actions = [...answer.actions || [], ...answer.proposed_actions || []]
  const got = actions.map(outcome).sort(), want = expected?.slice().sort()
  rows.push({ id, message, mode: answer.mode, reply: answer.reply, next: answer.follow_up_question, actions: actions.map(action => `${action.event?.title || action.task?.label || JSON.stringify(action.memory || action.updates || '')} [${outcome(action)}${action.recurrence ? ` ↻${action.recurrence.pattern}` : ''}${action.event?.endTime ? `–${at(action.event.endTime)}` : ''}]`),
    ok: want ? JSON.stringify(got) === JSON.stringify(want) : null, failed: !actions.length && /^No me quedó claro qué quieres|^No pude preparar|Inténtalo de nuevo/.test(answer.reply), app: appRejects(answer, message, !!open), doubts: answer._dropped, attempts: raws.length, errors: [...raws.filter(Boolean), ...doubts.get(requestId) || []], tokens, ms: Date.now() - started, cost })
}))
rows.sort((a, b) => a.id.localeCompare(b.id))
writeFileSync(out, JSON.stringify(rows, null, 1))
for (const row of rows) console.log(`${row.ok === false || row.failed || row.app ? '✖' : row.ok ? '✔' : '·'} ${row.id} [${row.ms} ms, ${row.attempts}, ${row.tokens} tokens${row.errors.length ? `, ${row.errors}` : ''}] ${row.message}\n    ${row.mode}: ${row.actions.join(' / ') || row.reply}${row.next ? ` · ${row.next}` : ''}${row.doubts?.length ? ` {${row.doubts}}` : ''}${row.app ? ` · LA APP LO RECHAZA: ${row.app}` : ''}${row.failed ? ' · SIN RESPUESTA ÚTIL' : ''}`)
const times = rows.map(row => row.ms).sort((a, b) => a - b)
console.log(`\n${rows.length} mensajes · ${rows.filter(row => row.ok).length}/${rows.filter(row => row.ok !== null).length} como se esperaba · ${rows.filter(row => row.failed).length} sin respuesta útil · ${rows.filter(row => row.app).length} rechazados por la app · ${rows.filter(row => row.attempts > 1).length} pensados dos veces · mediana ${times[times.length >> 1]} ms · US$${spent.toFixed(4)}`)
