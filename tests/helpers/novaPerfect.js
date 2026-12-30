// Un asistente que ya entendió bien: se le da el plan hecho y se mira qué hace el servidor.
import { executeNovaRequest } from '../../api/_lib/novaRuntime.js'
import { sanitizeNovaRequest } from '../../api/_lib/novaSafety.js'

export const NOW = Date.parse('2026-12-22T13:09:10Z') // martes, 10:09 en Santiago
export const days = { hoy: '2026-12-22', mañana: '2026-12-23', jueves: '2026-12-24', viernes: '2026-12-25', sábado: '2026-12-26', domingo: '2026-12-27', lunes: '2026-12-28', martes: '2026-12-29' }
export const events = [{ id: 'e-dentista', title: 'Dentista', date: days.hoy, time: '6:00 PM' }, { id: 'e-teorias', title: 'Clase de Teorías', date: days.mañana, time: '10:00 AM', endTime: '11:30 AM' },
  { id: 'e-gym', title: 'Gimnasio', date: days.mañana, time: '7:00 PM' }, { id: 'e-juan', title: 'Reunión con Juan Pablo', date: days.jueves, time: '4:00 PM' },
  { id: 'e-partido', title: 'Partido', date: days.sábado, time: '3:00 PM' }]
export const tasks = [{ id: 't-banco', label: 'Llamar al banco', done: false }, { id: 't-regalo', label: 'Comprar regalo de la Cata', done: false }, { id: 't-informe', label: 'Terminar el informe', done: false }]
const admin = { rpc: async name => ({ data: { focus_ai_admit: { status: 'admitted', lease_id: 'l', budget_level: 'normal' }, focus_ai_begin_attempt: { status: 'started', budget_level: 'normal' },
  focus_ai_settle_attempt: { status: 'settled' }, focus_ai_consume: { status: 'ok' }, focus_ai_finish: { status: 'completed' } }[name] }) }
const usage = { input_tokens: 900, output_tokens: 90, input_tokens_details: { cached_tokens: 0, cache_write_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } }
/** `plan` es lo que contesta la IA; con una lista, una respuesta por intento. `sent`: lo último que recibió. */
export async function ask(message, plan, extra = {}) {
  const saved = process.env.OPENAI_API_KEY; process.env.OPENAI_API_KEY = 'offline-test'
  let calls = 0, sent = null
  try {
    const { body } = sanitizeNovaRequest({ message, events, tasks, clientNow: NOW, clientTimezone: 'America/Santiago', ...extra })
    // Como en focus-assistant.js: la build no viene en el pedido, se lee de quién lo manda.
    if (extra.iosBuild) body.iosBuild = extra.iosBuild
    const out = await executeNovaRequest({ admin, userId: 'synthetic-user', requestId: 'req-1', body, plan: 'free', track: async () => ({ ok: true }),
      callProviders: { openai: async options => { calls++; sent = options; return { status: 'completed', output_text: JSON.stringify(Array.isArray(plan) ? plan[Math.min(calls, plan.length) - 1] : plan), usage } } } })
    return { ...out.body, calls, sent }
  } finally { saved === undefined ? delete process.env.OPENAI_API_KEY : process.env.OPENAI_API_KEY = saved }
}

/**
 * Lo nuevo con los avisos de siempre escritos es lo mismo que sin ellos: el servidor los escribe cuando el mensaje dice «una hora antes» por otra
 * cosa, para que la app no se lo ponga también a esta.
 */
export const asUsual = action => action.event && JSON.stringify(action.event.reminderOffsets) === (action.event.icon === 'alarm' ? '[0]' : '[10,0]') ? { ...action, event: { ...action.event, reminderOffsets: undefined } } : action
