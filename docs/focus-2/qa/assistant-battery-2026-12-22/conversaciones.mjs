#!/usr/bin/env node
// Conversaciones largas con el modelo real, turno a turno y como las vive la app:
// recibos en el historial, propuestas en pantalla, recuerdos y agenda que cambian.
// Marca con «REGLA» cada vez que el servidor cambió lo que escribió el modelo.
// No toca Supabase ni cuentas. Unos US$0,03; se detiene en US$0,12.
// Uso: node …/conversaciones.mjs <salida.json> [--only=V1,V4] [--effort=low] [--model=gpt-5.6-terra]
import { readFileSync, writeFileSync } from 'node:fs'
import { parseEnv } from 'node:util'
import { randomUUID } from 'node:crypto'
import { fileURLToPath } from 'node:url'
const root = fileURLToPath(new URL('../../../../', import.meta.url)), out = process.argv[2]
if (!out || out.startsWith('--')) throw new Error('uso: conversaciones.mjs <salida.json> [--only=…]')
const option = name => process.argv.find(arg => arg.startsWith(`--${name}=`))?.slice(name.length + 3)
const only = option('only')?.split(','), effort = option('effort'), model = option('model')
process.env.OPENAI_API_KEY ||= parseEnv(readFileSync(root + '.env.local', 'utf8')).OPENAI_API_KEY
const code = option('code') || root
const { executeNovaRequest } = await import(code + 'api/_lib/novaRuntime.js')
const { sanitizeNovaRequest } = await import(code + 'api/_lib/novaSafety.js')
const { callOpenAINova, extractResponsesText } = await import(code + 'api/_lib/openaiNova.js')
const { calculateAICost } = await import(code + 'api/_lib/aiPricing.js')
// Solo para comparar: cambia el modelo o el esfuerzo al salir, sin tocar el producto.
const realFetch = globalThis.fetch
if (effort || model) globalThis.fetch = (url, init) => realFetch(url, { ...init, body: JSON.stringify({ ...JSON.parse(init.body),
  ...(model ? { model } : {}), ...(effort ? { reasoning: { effort }, max_output_tokens: 2400 } : {}) }) })

const NOW = Date.parse('2026-12-22T11:26:00Z') // martes 22 de diciembre de 2026, 8:26 en Santiago
const ev = (title, date, time, endTime = '') => ({ id: randomUUID(), title, date: `2026-12-${date}`, time, endTime, section: 'focus' })
const task = (label, date) => ({ id: randomUUID(), label, done: false, priority: 'Media', category: 'semana', ...(date ? { date: `2026-12-${date}` } : {}) })
const light = () => ({ events: [ev('Trabajar para Focus', 22, '8:23 AM'), ev('Clase de Teorías', 23, '10:00 AM', '11:30 AM')], tasks: [task('Llamar al banco', 22)], memories: [] })
// Una agenda de verdad: aquí es donde antes solo cabían los dos últimos mensajes.
const full = () => ({ events: [22, 23, 24, 26, 28, 29, 30, 31].flatMap(d => [ev('Clase de Teorías de la Comunicación', d, '10:00 AM', '11:30 AM'), ev('Almuerzo con el equipo', d, '1:30 PM', '2:30 PM'), ev('Reunión con Juan Pablo', d, '4:00 PM', '5:00 PM')]),
  tasks: ['Entregar informe de Teorías', 'Comprar regalo para mi mamá', 'Pagar la luz', 'Llamar al banco', 'Renovar el carnet', 'Mandar el correo al profe', 'Lavar la ropa', 'Pedir hora al dentista', 'Leer el capítulo 4', 'Ordenar el escritorio', 'Cambiar la ampolleta', 'Revisar el contrato'].map((label, i) => task(label, 23 + i % 5)),
  memories: ['pareja: Cata es tu polola', 'coordinador: Juan Pablo es tu coordinador'] })
const conversations = [
  ['V1', light, ['quiero empezar a ir al gimnasio denuevo pero nunca me dan ganas', 'me gusta ir en la mañana al sportlife', 'que guardaste ?', 'dale agéndalo', 'y el viernes también', 'a qué hora me quedó?']],
  ['V2', full, ['tengo una entrevista de trabajo el lunes y estoy nervioso', 'es para una agencia de publicidad', 'qué me podrían preguntar', 'buena, y cuándo me preparo?', 'sí pero el domingo no puedo', 'dale']],
  ['V3', full, ['hola', 'estoy chato de la u', 'es que tengo que entregar el informe y no he partido', 'como 3 horas yo creo', 'mejor en dos partes', 'ya agéndalo']],
  ['V4', light, ['mañana tengo que ir al banco', 'a las 12', 'ponle que lleve el carnet', 'qué fue lo que anotaste?', 'no, mejor a la 1']],
  ['V5', full, ['mi hermana se llama Fran y vive en Viña', 'está de cumpleaños el sábado', 'qué le puedo regalar', 'le gusta leer', 'ya, un libro entonces', 'recuérdame comprarlo el jueves a las 6', 'cómo se llamaba mi hermana?', 'agenda ir a verla el sábado a las 12']],
  ['V6', light, ['recomiéndame una película para hoy en la noche', 'algo más corto', 'ya la primera', 'a qué hora la veo?', 'ok agéndala']],
  ['V7', full, ['qué tengo mañana', 'y pasado?', 'cuál es más importante', 'mueve la reunión de mañana una hora más tarde', 'no, déjala como estaba']],
  ['V8', light, ['quiero aprender inglés', 'tengo 20 minutos al día', 'en las mañanas no puedo', 'y los fines de semana?', 'ok hagámoslo de lunes a viernes']],
  ['V9', full, ['qué sabes de mí', 'prefiero estudiar en la noche', 'entonces cuándo estudio para teorías?', 'no me entendiste, te dije que en la noche']],
  ['V10', light, ['me carga levantarme temprano', 'pero mañana tengo clases a las 10', 'no entiendo, qué me recomiendas entonces', 'no, eso no me sirve', 'más simple po']],
  // Escritas después de corregir: miden, no se usaron para ajustar nada.
  ['N1', full, ['ando con mucha pega y no sé por dónde partir', 'lo del contrato me tiene mal', 'es que no lo entiendo mucho', 'con quién lo podría ver?', 'buena idea, mañana le digo', 'recuérdamelo después del almuerzo']],
  ['N2', light, ['quiero salir a correr', 'pero vivo en un cerro', 'los martes y jueves puedo', 'en la tarde tipo 7', 'dale', 'y qué me pongo?']],
  ['N3', light, ['tengo que comprar pan, leche y huevos', 'y café', 'cuándo puedo ir?', 'ya, a esa hora', 'mejor mañana', 'qué tenía que comprar?']],
  ['N4', full, ['mi polola está enojada conmigo', 'se me olvidó nuestro aniversario', 'era el domingo', 'qué hago', 'me gusta la segunda', 'agéndala para el sábado en la noche']],
  ['N5', light, ['el viernes viajo a La Serena', 'en bus', 'sale a las 11 de la noche', 'qué debería llevar', 'cuándo hago la maleta?', 'ya ponlo']],
  ['N6', full, ['cancela lo de mañana en la tarde', 'la reunión', 'sí', 'uy no, la necesito', 'y el almuerzo a qué hora era?']],
  ['N7', light, ['hola qué puedes hacer', 'ya, ayúdame a dormir mejor', 'me acuesto como a las 2', 'imposible tan temprano', 'ok probemos con eso', 'desde hoy']],
  ['N8', full, ['tengo prueba de teorías el lunes', 'son 4 capítulos', 'he leído uno', 'ármame un plan', 'el sábado no', 'perfecto']],
]
const admin = { rpc: async name => ({ data: { focus_ai_admit: { status: 'admitted', lease_id: 'l', budget_level: 'normal' }, focus_ai_begin_attempt: { status: 'started', budget_level: 'normal' },
  focus_ai_settle_attempt: { status: 'settled' }, focus_ai_consume: { status: 'ok' }, focus_ai_finish: { status: 'completed' } }[name] }) }
const dayName = date => date === '2026-12-22' ? 'hoy' : date === '2026-12-23' ? 'mañana' : `el ${new Date(`${date}T12:00:00Z`).toLocaleDateString('es-CL', { weekday: 'long', day: 'numeric', timeZone: 'UTC' })}`
const label = action => action.event ? `${action.event.title} ${dayName(action.event.date)} a las ${action.event.time}${action.event.endTime ? `–${action.event.endTime}` : ''}${action.recurrence ? ' (se repite)' : ''}`
  : action.task?.label || action.memory?.value || action.memory?.key || `${action.type} ${JSON.stringify(action.updates || {})}`
/** Lo mismo que hace la app: guardar y escribir el recibo. */
function apply(state, actions) {
  const lines = []
  for (const action of actions) {
    if (action.event) { const event = { id: randomUUID(), ...action.event }; state.events.push(event); state.discussed = [event.id]; lines.push(`Listo, ${label(action)}.`) }
    else if (action.type === 'add_task') { state.tasks.push({ id: randomUUID(), done: false, ...action.task }); lines.push(`Tarea «${action.task.label}» agregada.`) }
    else if (action.type === 'save_memory') { state.memories = [...state.memories.filter(line => !line.startsWith(`${action.memory.key}:`)), `${action.memory.key}: ${action.memory.value}`]; lines.push(`Recordaré esto: «${action.memory.value.replace(/[. ]+$/, '')}».`) }
    else if (action.type === 'edit_event') { const event = state.events.find(item => item.id === action.id); if (event) { const before = `${dayName(event.date)} a las ${event.time}`; Object.assign(event, action.updates); state.discussed = [event.id]; lines.push(`Actualicé «${event.title}»: ${dayName(event.date)} a las ${event.time}${action.updates.time || action.updates.date ? ` (antes, ${before})` : ''}.`) } }
    else if (action.type === 'delete_event') { state.events = state.events.filter(item => item.id !== action.id); lines.push('Evento eliminado.') }
    else if (action.type === 'edit_task') { const item = state.tasks.find(entry => entry.id === action.id); if (item) { Object.assign(item, action.updates); lines.push(`Actualicé «${item.label}».`) } }
    else lines.push('Tarea actualizada.')
  }
  return lines.join('\n')
}
console.info = () => {}
let spent = 0
const rows = []
await Promise.all(conversations.filter(([id]) => !only || only.includes(id)).map(async ([id, make, turns]) => {
  const state = { ...make(), history: [], discussed: [], pending: null }
  for (const [index, message] of turns.entries()) {
    if (spent > 0.14) return
    const { body } = sanitizeNovaRequest({ message, novaPersonality: 'focus', mode: 'novaChat', events: state.events, tasks: state.tasks, history: state.history.slice(-20),
      clientNow: NOW + index * 60000, clientTimezone: 'America/Santiago', discussedEventIds: state.discussed, userMemories: state.memories,
      ...(state.pending ? { pendingProposal: state.pending, pendingReview: { id: state.pending.id, originalRequest: state.pending.originalRequest, actionLabels: state.pending.actions.map(label) } } : {}) })
    const raws = [], tokens = [], started = Date.now()
    const { body: answer } = await executeNovaRequest({ admin, userId: 'bateria-local', requestId: randomUUID(), body, plan: 'free', track: async () => ({ ok: true }),
      callProviders: { openai: async request => {
        const data = await callOpenAINova(request); raws.push(extractResponsesText(data))
        const usage = data.usage, cached = usage.input_tokens_details?.cached_tokens || 0
        tokens.push([usage.input_tokens, cached, usage.output_tokens, request.history.length])
        spent += calculateAICost({ model: model || request.model, input_tokens: usage.input_tokens, output_tokens: usage.output_tokens, cached_input_tokens: cached,
          cache_creation_input_tokens: usage.input_tokens_details?.cache_write_tokens || 0, reasoning_tokens: 0, source: 'openai_usage' }).cost_usd_unrounded
        return data } } })
    const ms = Date.now() - started, shown = []
    if (answer.proposalDecision) {
      const accepted = answer.proposalDecision.decision === 'confirm'
      shown.push(accepted ? apply(state, state.pending.actions) : 'De acuerdo. No apliqué la propuesta.'); state.pending = null
    } else if (answer.mode === 'proposal' && answer.proposed_actions?.length) {
      state.pending = { id: randomUUID(), originalRequest: answer.replacesProposalId ? `${state.pending.originalRequest}\n${message}` : message, actions: answer.proposed_actions }
      shown.push([answer.follow_up_question, 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.'].filter(Boolean).join('\n\n'))
    } else if (answer.actions?.length) shown.push(apply(state, answer.actions), ...(answer.follow_up_question ? [answer.follow_up_question] : []))
    else shown.push(answer.reply)
    state.history.push({ role: 'user', content: message }, ...shown.map(content => ({ role: 'assistant', content })))
    let said = ''; try { const plan = JSON.parse(raws.at(-1)); said = plan.userConfirmationText || plan.clarificationQuestion || '' } catch { /* sin texto */ }
    const actions = [...answer.actions || [], ...answer.proposed_actions || []]
    const ruled = answer.validation?.ok === false || !actions.length && !answer.proposalDecision && said.trim() !== shown[0]
    rows.push({ id: `${id}.${index + 1}`, message, shown, mode: answer.mode, actions: actions.map(label), ms, attempts: raws.length, ruled, issues: answer._dropped, raws, tokens })
  }
}))
const order = row => conversations.findIndex(([id]) => row.id.startsWith(`${id}.`)) * 100 + Number(row.id.split('.')[1])
rows.sort((a, b) => order(a) - order(b))
writeFileSync(out, JSON.stringify(rows, null, 1))
for (const row of rows) {
  console.log(`\n${row.id} [${row.ms} ms${row.attempts > 1 ? `, ${row.attempts} intentos` : ''}] TÚ: ${row.message}`)
  console.log(`   FOCUS${row.mode === 'proposal' ? ' (propuesta: ' + row.actions.join(' / ') + ')' : ''}: ${row.shown.join('\n   · ')}`)
  if (row.ruled) console.log(`   REGLA ${row.issues?.join(',')} · el modelo escribió: ${row.raws.map(raw => raw.slice(0, 420)).join('\n     2.º ')}`)
}
const times = rows.map(row => row.ms).sort((a, b) => a - b)
console.log(`\n${rows.length} turnos · ${rows.filter(row => row.ruled).length} con respuesta cambiada por reglas · mediana ${times[times.length >> 1]} ms · p90 ${times[Math.floor(times.length * 0.9)]} ms · mensajes de historial máx. ${Math.max(...rows.flatMap(row => row.tokens.map(item => item[3])))} · tokens máx. ${Math.max(...rows.flatMap(row => row.tokens.map(item => item[0])))} · US$${spent.toFixed(4)}`)
