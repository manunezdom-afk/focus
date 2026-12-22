#!/usr/bin/env node
// Mensajes dictados, largos y enredados con el modelo real (22-12-2026), después de
// quitar los bloqueos por palabras. Revisa cada respuesta con las mismas reglas que
// aplica la app instalada (build 54). No toca Supabase ni cuentas. Unos US$0,08; tope US$0,14.
// Uso: node …/enredados.mjs <salida.json> [--only=M01,M02]
import './red.mjs'
import { readFileSync, writeFileSync } from 'node:fs'
import { parseEnv } from 'node:util'
import { randomUUID } from 'node:crypto'
import { fileURLToPath } from 'node:url'
const root = fileURLToPath(new URL('../../../../', import.meta.url)), out = process.argv[2]
if (!out || out.startsWith('--')) throw new Error('uso: enredados.mjs <salida.json> [--only=…]')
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
const u = content => ({ role: 'user', content }), f = content => ({ role: 'assistant', content })
const chat = [u('A veces te mando algo y no llega'), f('Puede ser un problema temporal de conexión. Prueba reenviar el mensaje.'),
  u('No no es cuando el mensaje es muy largo y confuso como que no sé y no llega'), f('Puede pasar si el mensaje contiene muchas ideas mezcladas o queda ambiguo. Envíame una idea por mensaje o sepárala en frases breves.')]
const card = { id: 'propuesta-1', originalRequest: 'organízame la tarde', actions: [{ type: 'add_event', event: { title: 'Estudiar Teorías', date: '2026-12-22', time: '3:00 PM', endTime: '4:00 PM' } }] }
// Esperado: «día hora» por evento creado, editar/borrar/hecha/tarea; null = se lee a mano.
const cases = [
  ['M01', 'No te dije que tengo un partido de fútbol a las dos de la tarde y a las 12 o sea como en dos horas más tengo que seguir trabajando Focus', ['22 14:00', '22 12:00'], chat],
  ['M02', 'no po te dije que el partido es a las 2 y que a las 12 sigo con lo de focus', ['22 14:00', '22 12:00'], chat],
  ['M03', 'ya mira hoy día tengo que o sea primero voy a almorzar tipo 1 y después como a las 3 y media tengo que juntarme con el Nico y no sé en la noche veo una película a las 10', ['22 13:00', '22 15:30', '22 22:00']],
  ['M04', 'no me agendaste lo del fútbol a las 5 agrégalo porfa', ['22 17:00'], chat],
  ['M05', 'ya te dije que mañana a las 3 tengo hora al kine por qué no lo pusiste', ['23 15:00'], chat],
  ['M06', 'en una hora más tengo que ir a buscar a mi hermano y de ahí a las 12 y media almuerzo donde mi abuela y a las 5 vuelvo a la casa', ['22 11:09', '22 12:30', '22 17:00']],
  ['M07', 'seguir con focus a las 9 de la noche también', ['22 21:00']],
  ['M08', 'el dentista al final es a las 7', ['editar']],
  ['M09', 'ya no voy a ir al dentista', ['borrar']],
  ['M10', 'la clase de mañana no es a las 10 es a las 11', ['editar']],
  ['M11', 'pan leche y huevos', ['tarea']],
  ['M12', 'fútbol a las 8', ['22 20:00']],
  ['M13', 'oye y lo del banco ya está', ['hecha']],
  ['M14', 'no sé si alcanzo a ir al gimnasio mañana porque tengo que estudiar pero igual ponme estudiar a las 4 de la tarde mañana', ['23 16:00']],
  ['M15', 'que no se me olvide pagar la luz hoy a las 6 de la tarde', ['22 18:00']],
  ['M16', 'carrete el sábado de 10 de la noche a 3 de la mañana', ['26 22:00']],
  ['M17', 'turno en la clínica mañana desde las 11 de la noche hasta las 7 de la mañana', ['23 23:00']],
  ['M18', 'a las 4 no perdón a las 5 tengo que ir a dejar a la Cata al aeropuerto', ['22 17:00']],
  ['M19', 'tengo como mil cosas hoy, a las 11 llamar a mi mamá, a la 1 almuerzo, a las 3 reunión de trabajo, a las 5 y media gimnasio y a las 9 comida con la Cata', ['22 11:00', '22 13:00', '22 15:00', '22 17:30', '22 21:00']],
  ['M20', 'creo que a las 6 voy a pasar a ver a mi abuelo', null],
  ['M21', 'más tarde tengo que trabajar en focus tipo 4', ['22 16:00']],
  ['M22', 'la reunión con juan pablo quedó para el viernes a la misma hora', ['editar']],
  ['M23', 'no puedo a las 7 mañana al gimnasio, voy a ir a las 8 mejor', ['editar']],
  ['M24', 'el gimnasio de mañana lo voy a hacer en la mañana a las 8', ['editar']],
  ['M25', 'se me había olvidado decirte que mi hermana llega hoy a las 11 de la noche', ['22 23:00']],
  ['M26', 'y también a las 3 tengo que ir al supermercado', ['22 15:00'], [u('hoy a las 2 tengo partido de fútbol'), f('Listo, Partido de fútbol hoy a las 14:00.')]],
  ['M27', 'no entendiste nada, son dos cosas, a las 2 el partido y a las 4 voy donde el Seba', ['22 14:00', '22 16:00'], [u('a las 2 partido y a las 4 donde el seba'), f('¿A qué hora es el partido?')]],
  ['M28', 'no quiero ir al dentista pero igual tengo que comprar pasta de dientes a las 5', ['22 17:00']],
  ['M29', 'no salgo hasta las 6 de la pega así que a las 7 y media nos juntamos con los cabros', ['22 19:30']],
  ['M30', 'por qué no me contestas', null, chat],
  ['M31', 'a qué hora era lo de juan pablo', null],
  ['M32', 'estoy cansado', null],
  ['M33', 'no borres nada', null],
  ['M34', 'también ponme fútbol a las 9 de la noche', null, [], card],
  ['M35', 'qué tengo mañana', null, [], card],
  ['M36', 'y a las 6 y media tengo que ir a buscar el auto', null, [], card],
  ['M37', 'levantarme mañana a las 7 ducharme a las 7 y cuarto y salir a las 8 para la u', ['23 07:00', '23 07:15', '23 08:00']],
  ['M38', 'Tengo que terminar lo de la app hoy entonces voy a trabajar de 11 a 1 después almuerzo y de 3 a 6 sigo trabajando', null],
  ['M39', 'recuérdame no olvidar llamar al banco a las 4', ['22 16:00']],
  ['M40', 'a ver a ver hoy tengo partido pero no me acuerdo la hora creo que era a las 2 sí a las 2', ['22 14:00']],
  ['M41', 'al tiro tengo reunión y después en 3 horas más almuerzo', null],
  ['M42', 'soy alérgico a las nueces y tengo diabetes', null],
  ['M43', 'pasado mañana a primera hora tengo que entregar el informe', null],
  ['M44', 'el partido cámbialo a las 3', null, [u('a las 2 tengo partido'), f('Listo, Partido hoy a las 14:00.')]],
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
console.info = () => {}
const rows = []
let spent = 0
await Promise.all(cases.filter(([id]) => !only || only.includes(id)).map(async ([id, message, expected, history = [], open = null], index) => {
  await new Promise(resolve => setTimeout(resolve, index % 11 * 350))
  if (spent > 0.14) return
  const extra = id === 'M26' || id === 'M44' ? [ev(9, id === 'M44' ? 'Partido' : 'Partido de fútbol', 22, '2:00 PM')] : []
  const { body } = sanitizeNovaRequest({ message, novaPersonality: 'focus', mode: 'novaChat', events: [...events, ...extra], tasks, history, clientNow: NOW, clientTimezone: 'America/Santiago',
    discussedEventIds: extra.map(item => item.id), userMemories: [], ...(open ? { pendingProposal: open, pendingReview: { id: open.id, originalRequest: open.originalRequest, actionLabels: ['Crear: Estudiar Teorías'] } } : {}) })
  const raws = [], started = Date.now()
  let cost = 0
  const { body: answer } = await executeNovaRequest({ admin, userId: 'bateria-local', requestId: randomUUID(), body, plan: 'free',
    track: async event => { cost += event.cost_override_usd || 0; spent += event.cost_override_usd || 0; raws.push(event.error_type); return { ok: true } } })
  const actions = [...answer.actions || [], ...answer.proposed_actions || []]
  const got = actions.map(outcome).sort(), want = expected?.slice().sort()
  rows.push({ id, message, mode: answer.mode, reply: answer.reply, next: answer.follow_up_question, actions: actions.map(action => `${action.event?.title || action.task?.label || JSON.stringify(action.memory || action.updates || '')} [${outcome(action)}${action.event?.endTime ? `–${at(action.event.endTime)}` : ''}]`),
    ok: want ? JSON.stringify(got) === JSON.stringify(want) : null, failed: !actions.length && /^No me quedó claro qué quieres|^No pude preparar|Inténtalo de nuevo/.test(answer.reply), app: appRejects(answer, message, !!open), doubts: answer._dropped, attempts: raws.length, ms: Date.now() - started, cost })
}))
rows.sort((a, b) => a.id.localeCompare(b.id))
writeFileSync(out, JSON.stringify(rows, null, 1))
for (const row of rows) console.log(`${row.ok === false || row.failed || row.app ? '✖' : row.ok ? '✔' : '·'} ${row.id} [${row.ms} ms, ${row.attempts}] ${row.message}\n    ${row.mode}: ${row.actions.join(' / ') || row.reply}${row.next ? ` · ${row.next}` : ''}${row.doubts?.length ? ` {${row.doubts}}` : ''}${row.app ? ` · LA APP LO RECHAZA: ${row.app}` : ''}${row.failed ? ' · SIN RESPUESTA ÚTIL' : ''}`)
const times = rows.map(row => row.ms).sort((a, b) => a - b)
console.log(`\n${rows.length} mensajes · ${rows.filter(row => row.ok).length}/${rows.filter(row => row.ok !== null).length} como se esperaba · ${rows.filter(row => row.failed).length} sin respuesta útil · ${rows.filter(row => row.app).length} rechazados por la app · ${rows.filter(row => row.attempts > 1).length} pensados dos veces · mediana ${times[times.length >> 1]} ms · US$${spent.toFixed(4)}`)
