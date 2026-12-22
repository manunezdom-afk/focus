#!/usr/bin/env node
// 50 peticiones reales (22-12-2026): agenda enredada, consejos y conversación.
// Circuito real del servidor con base de datos simulada; no toca Supabase ni cuentas.
// Lee OPENAI_API_KEY de .env.local sin imprimirla. Gasto: unos US$0,03; se detiene en US$0,08.
// Uso: node docs/focus-2/qa/assistant-battery-2026-12-22/run.mjs <salida.json> [--only=E01,C03,D1]
import { readFileSync, writeFileSync } from 'node:fs'
import { parseEnv } from 'node:util'
import { randomUUID } from 'node:crypto'
import { fileURLToPath } from 'node:url'
const root = fileURLToPath(new URL('../../../../', import.meta.url)), out = process.argv[2]
if (!out || out.startsWith('--')) throw new Error('uso: run.mjs <salida.json> [--only=…]')
const only = process.argv.find(arg => arg.startsWith('--only='))?.slice(7).split(',')
process.env.OPENAI_API_KEY ||= parseEnv(readFileSync(root + '.env.local', 'utf8')).OPENAI_API_KEY
const { executeNovaRequest } = await import(root + 'api/_lib/novaRuntime.js')
const { sanitizeNovaRequest } = await import(root + 'api/_lib/novaSafety.js')

const NOW = Date.parse('2026-12-21T15:05:00Z') // lunes 21 de diciembre de 2026, 12:05 en Santiago
const day = n => `2026-12-${n}`
const agenda = () => ({ history: [], discussed: [], pending: null, events: [
  { id: 'E-FUTBOL', title: 'Jugar fútbol', time: '8:00 PM', endTime: '9:00 PM', date: day(21), section: 'evening' },
  { id: 'E-CLASE', title: 'Clase de Teorías de la Comunicación', time: '10:00 AM', endTime: '11:30 AM', date: day(22), section: 'focus' },
  { id: 'E-DENTISTA', title: 'Dentista', time: '4:30 PM', date: day(22), section: 'evening' },
  { id: 'E-JP', title: 'Reunión con Juan Pablo', time: '11:00 AM', endTime: '12:00 PM', date: day(23), section: 'focus' },
  { id: 'E-GYM', title: 'Gimnasio', time: '7:00 PM', endTime: '8:00 PM', date: day(23), section: 'evening' },
  { id: 'E-AMIGOS', title: 'Fútbol con los amigos', time: '11:00 AM', endTime: '12:30 PM', date: day(26), section: 'focus' }],
tasks: [
  { id: 'T-INFORME', label: 'Entregar informe de Teorías', priority: 'Alta', category: 'semana', done: false, date: day(23) },
  { id: 'T-REGALO', label: 'Comprar regalo para mi mamá', priority: 'Media', category: 'semana', done: false, date: day(24) },
  { id: 'T-LUZ', label: 'Pagar la luz', priority: 'Media', category: 'algún día', done: false },
  { id: 'T-BANCO', label: 'Llamar al banco', priority: 'Alta', category: 'hoy', done: false, date: day(21) }] })
const memories = ['Juan Pablo es mi coordinador', 'teorías = Teorías de la Comunicación', 'Prefiero entrenar en la tarde', 'Mi mamá cumple años el 24']

// Esperado: «día hora» por evento, «tarea», «editar», «borrar», «hecha»; null = se lee a mano.
const singles = [
  ['E01', 'mañana tengo clases de 8 a 10 y media, después almuerzo con la Cata a la 1 y en la tarde a las 5 me toca kine', ['22 08:00', '22 13:00', '22 17:00']],
  ['E02', 'el jueves reunión de equipo a las 9, y el viernes lo mismo a la misma hora', ['24 09:00', '25 09:00']],
  ['E03', 'pilates el martes, jueves y sábado a las 7 de la tarde', ['22 19:00', '24 19:00', '26 19:00']],
  ['E04', 'todos los martes a las 6 tengo inglés', ['22 18:00 weekly']],
  ['E05', 'mañana a las 3 paso a buscar las cosas a la casa de la Javi, me demoro como una hora, y de ahí me voy directo al aeropuerto', null],
  ['E06', 'cambia el dentista para el jueves a las 11 y avísame 2 horas antes', ['editar']],
  ['E07', 'cancela el gimnasio del miércoles', ['borrar']],
  ['E08', 'me cambiaron la reunión con Juan Pablo, ahora es media hora más tarde', ['editar']],
  ['E09', 'el dentista se atrasó 20 minutos', ['editar']],
  ['E10', 'tengo que estar en el aeropuerto a las 6 de la mañana del sábado y me demoro 40 minutos en llegar, ponme despertar una hora antes de salir', ['26 04:20', '26 06:00']],
  ['E11', 'pasado mañana a las 10 y media control, y 3 días después a la misma hora los exámenes', ['23 10:30', '26 10:30']],
  ['E12', 'la próxima semana el martes a mediodía almuerzo con mi jefa', ['29 12:00']],
  ['E13', 'el 2 de enero a las 8 pm cumple de mi papá y tengo que comprarle un regalo', ['02 20:00', 'tarea']],
  ['E14', 'anota: comprar comida del perro, renovar el carnet y mandar el correo al profe antes del miércoles', ['tarea', 'tarea', 'tarea']],
  ['E15', 'hoy a las 7 cena con mis suegros noo mentira a las 9 y media', ['21 21:30']],
  ['E16', 'ya llamé al banco', ['hecha']],
  ['E17', 'la reunión con Juan Pablo hazla de 2 horas', ['editar']],
  ['E18', 'quedé de juntarme con el Seba a las 4 pero primero tengo que pasar al correo tipo 2 y media, todo pasado mañana', ['23 14:30', '23 16:00']],
  ['E19', 'el 24 a las 9 de la noche cena y a las 12 abrimos los regalos', ['24 21:00', '25 00:00']],
  ['E20', 'en una semana más a esta misma hora tengo la entrega final', ['28 12:05']],
  ['E21', 'ponme estudiar mañana 2 horas antes del dentista', ['22 14:30']],
  ['E22', 'necesito levantarme mañana a las 5 y cuarto, salir a las 6 menos 10 y llegar a la pega a las 7', ['22 05:15', '22 05:50', '22 07:00']],
  ['C01', 'estoy colapsado con la u y la pega, qué hago', null],
  ['C02', 'me conviene ir al gimnasio hoy o mañana?', null],
  ['C03', 'cómo puedo estudiar mejor para la prueba de teorías, me distraigo mucho', null],
  ['C04', 'crees que alcanzo a estudiar 2 horas hoy?', null],
  ['C05', 'qué hago primero hoy', null],
  ['C06', 'no tengo ganas de hacer nada', null],
  ['C07', 'dormí pésimo, cómo me conviene llevar el día', null],
  ['C08', 'qué le puedo regalar a mi mamá, le gusta la jardinería', null],
  ['C09', 'tengo una entrevista de trabajo el lunes, cómo me preparo', null],
  ['C10', 'cuánto tiempo libre tengo el miércoles?', null],
  ['C11', 'me peleé con mi polola y no me puedo concentrar', null],
  ['C12', 'dame una rutina para levantarme más temprano', null],
  ['C13', 'qué opinas de mi semana, está muy pesada?', null],
  ['C14', 'hace 3 días que no voy al gym, rétame', null],
]
const conversations = [
  ['D1', ['quiero empezar a correr pero nunca parto', 'ya, qué días y horas me recomiendas', 'dale, agéndalos']],
  ['D2', ['tengo prueba de teorías el viernes y no he estudiado nada', 'me acomoda en las tardes', 'perfecto, agéndalo']],
  ['D3', ['a qué hora es el dentista mañana?', 'y después tengo algo?', 'entonces ponme cine a las 8']],
  ['D4', ['cuál es la diferencia entre inflación y deflación', 'recuérdame repasar eso mañana a las 6 de la tarde']],
  ['D5', ['hola', 'qué sabes de mí?', 'gracias, eres seco']],
]
const total = singles.length + conversations.reduce((sum, [, turns]) => sum + turns.length, 0)
if (total !== 50) throw new Error(`La batería debe tener 50 peticiones y tiene ${total}`)

const admin = { rpc: async name => ({ data: { focus_ai_admit: { status: 'admitted', lease_id: 'l', budget_level: 'normal' }, focus_ai_begin_attempt: { status: 'started', budget_level: 'normal' },
  focus_ai_settle_attempt: { status: 'settled' }, focus_ai_consume: { status: 'ok' }, focus_ai_finish: { status: 'completed' } }[name] }) }
const to24 = time => { const [, h, m, p] = time.match(/(\d+):(\d+) (AM|PM)/); return `${String(h % 12 + (p === 'PM' ? 12 : 0)).padStart(2, '0')}:${m}` }
const kinds = { add_task: 'tarea', edit_event: 'editar', edit_task: 'editar', delete_event: 'borrar', delete_task: 'borrar', complete_task: 'hecha', save_memory: 'recuerdo' }
let spent = 0
const rows = []
async function ask(id, message, state, want) {
  if (spent > 0.08) return null
  const { body } = sanitizeNovaRequest({ message, novaPersonality: 'focus', mode: 'inlineMiDia', events: state.events, tasks: state.tasks, history: state.history,
    clientNow: NOW, clientTimezone: 'America/Santiago', discussedEventIds: state.discussed, userMemories: memories, ...(state.pending ? { pendingProposal: state.pending } : {}) })
  const tries = [], started = Date.now()
  const result = await executeNovaRequest({ admin, userId: 'bateria-local', requestId: randomUUID(), body, plan: 'free',
    track: async entry => { spent += entry.cost_override_usd; tries.push(entry.error_type || 'ok'); return { ok: true } } })
  const answer = result.body, actions = [...answer.actions || [], ...answer.proposed_actions || []]
  const got = actions.map(a => a.event ? `${a.event.date.slice(8)} ${to24(a.event.time)}${a.recurrence ? ` ${a.recurrence.pattern}` : ''}` : kinds[a.type] || a.type).sort()
  rows.push({ id, message, want, got, pass: want ? JSON.stringify(got) === JSON.stringify([...want].sort()) : null, mode: answer.mode, reply: answer.reply, question: answer.follow_up_question,
    actions: actions.map(a => a.event || a.updates || a.task || a.memory || { id: a.id }), issues: answer._dropped, tries, ms: Date.now() - started })
  return answer
}
function absorb(state, message, answer) {
  state.history.push({ role: 'user', content: message }, { role: 'assistant', content: [answer.reply, answer.follow_up_question].filter(Boolean).join(' ') })
  const touched = []
  for (const action of answer.actions || []) if (action.type === 'add_event') { const id = randomUUID(); state.events.push({ id, section: 'focus', ...action.event }); touched.push(id) }
  if (touched.length) state.discussed = touched.reverse().slice(0, 5)
  const proposed = (answer.proposed_actions || []).filter(a => a.type === 'add_event')
  if (answer.mode === 'proposal' && proposed.length) state.pending = { id: randomUUID(), originalRequest: message, actions: proposed.map(a => ({ type: 'add_event',
    event: Object.fromEntries(['title', 'date', 'time', 'endTime', 'subtitle'].filter(key => a.event[key]).map(key => [key, a.event[key]])) })) }
  else if ((answer.actions || []).length) state.pending = null
}
const jobs = [...singles.filter(([id]) => !only || only.includes(id)).map(([id, message, want]) => () => ask(id, message, agenda(), want)),
  ...conversations.filter(([id]) => !only || only.includes(id)).map(([id, turns]) => async () => {
    const state = agenda()
    for (const [index, message] of turns.entries()) { const answer = await ask(`${id}.${index + 1}`, message, state, null); if (!answer) break; absorb(state, message, answer) }
  })]
const info = console.info; console.info = () => {}
await Promise.all([...Array(8)].map(async () => { while (jobs.length) await jobs.shift()() }))
console.info = info
rows.sort((a, b) => a.id.localeCompare(b.id))
const ms = rows.map(row => row.ms).sort((a, b) => a - b)
writeFileSync(out, JSON.stringify({ requests: rows.length, usd: Number(spent.toFixed(4)), medianMs: ms[ms.length >> 1], p90Ms: ms[Math.floor(ms.length * 0.9)], rows }, null, 1))
for (const row of rows) console.log(row.pass === null ? 'LEER' : row.pass ? 'OK  ' : 'MAL ', row.id, `${row.ms}ms`, row.message, '\n      →', row.mode, '|', row.got.join(', '), '|', row.actions.map(a => a.title || a.label || JSON.stringify(a)).join(' / '),
  row.pass ? '' : `\n      « ${row.reply} ${row.question || ''} » ${row.issues?.length ? row.issues : ''} ${row.tries.length > 1 ? row.tries : ''}`)
const judged = rows.filter(row => row.pass !== null)
console.log(`${judged.filter(row => row.pass).length}/${judged.length} con respuesta única · mediana ${ms[ms.length >> 1]} ms · p90 ${ms[Math.floor(ms.length * 0.9)]} ms · US$${spent.toFixed(4)}`)
