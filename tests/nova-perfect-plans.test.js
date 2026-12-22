// La IA entendió bien: el servidor no puede rechazar, cambiar ni preguntar.
// Frases cotidianas, dictadas o escritas, con la respuesta correcta ya hecha.
// Cada una tiene que salir igual y a la primera.
import test from 'node:test'
import assert from 'node:assert/strict'
import { executeNovaRequest } from '../api/_lib/novaRuntime.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { wirePlan, wireAction } from './helpers/novaFixtures.js'

const NOW = Date.parse('2026-12-22T13:09:10Z') // martes, 10:09 en Santiago
const days = { hoy: '2026-12-22', mañana: '2026-12-23', jueves: '2026-12-24', viernes: '2026-12-25', sábado: '2026-12-26', domingo: '2026-12-27', lunes: '2026-12-28', martes: '2026-12-29' }
const events = [{ id: 'e-dentista', title: 'Dentista', date: days.hoy, time: '6:00 PM' }, { id: 'e-teorias', title: 'Clase de Teorías', date: days.mañana, time: '10:00 AM', endTime: '11:30 AM' },
  { id: 'e-gym', title: 'Gimnasio', date: days.mañana, time: '7:00 PM' }, { id: 'e-juan', title: 'Reunión con Juan Pablo', date: days.jueves, time: '4:00 PM' },
  { id: 'e-partido', title: 'Partido', date: days.sábado, time: '3:00 PM' }]
const tasks = [{ id: 't-banco', label: 'Llamar al banco', done: false }, { id: 't-regalo', label: 'Comprar regalo de la Cata', done: false }, { id: 't-informe', label: 'Terminar el informe', done: false }]
const admin = { rpc: async name => ({ data: { focus_ai_admit: { status: 'admitted', lease_id: 'l', budget_level: 'normal' }, focus_ai_begin_attempt: { status: 'started', budget_level: 'normal' },
  focus_ai_settle_attempt: { status: 'settled' }, focus_ai_consume: { status: 'ok' }, focus_ai_finish: { status: 'completed' } }[name] }) }
const usage = { input_tokens: 900, output_tokens: 90, input_tokens_details: { cached_tokens: 0, cache_write_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } }
async function ask(message, plan) {
  const saved = process.env.OPENAI_API_KEY; process.env.OPENAI_API_KEY = 'offline-test'
  let calls = 0
  try {
    const { body } = sanitizeNovaRequest({ message, events, tasks, clientNow: NOW, clientTimezone: 'America/Santiago' })
    const out = await executeNovaRequest({ admin, userId: 'synthetic-user', requestId: 'req-1', body, plan: 'free', track: async () => ({ ok: true }),
      callProviders: { openai: async () => { calls++; return { status: 'completed', output_text: JSON.stringify(plan), usage } } } })
    return { ...out.body, calls }
  } finally { saved === undefined ? delete process.env.OPENAI_API_KEY : process.env.OPENAI_API_KEY = saved }
}
const clock = text => { const m = /^(\d{1,2}):(\d{2})(?: (AM|PM))?$/.exec(text || ''); return m ? `${String(m[3] ? Number(m[1]) % 12 + (m[3] === 'PM' ? 12 : 0) : Number(m[1])).padStart(2, '0')}:${m[2]}` : text || null }
const shown = action => {
  const item = action.event || action.task || action.updates || {}
  const due = item.dueDate || item.date || null
  return [action.type.replace(/^add_|_event$|_task$/g, '') === 'recurring' ? 'serie' : action.type, item.title || item.label || action.id || '', due, clock(item.time || item.dueTime), clock(item.endTime)].map(value => value || '-').join(' ')
}
// Evento: [título, día, hora, minutos o frase]; tarea: [título, día o null].
const plus = (time, minutes) => { const [h, m] = time.split(':').map(Number), total = (h * 60 + m + minutes) % 1440; return `${String(Math.floor(total / 60)).padStart(2, '0')}:${String(total % 60).padStart(2, '0')}` }
const E = (title, day, time, more = {}) => ({ kind: 'add_event', title, day: days[day] || day, time, ...more })
const R = (title, day, time, more = {}) => ({ kind: 'reminder', title, day: days[day] || day, time, ...more })
const T = (title, day = null, more = {}) => ({ kind: 'add_task', title, day: day && (days[day] || day), time: null, ...more })
const wire = (item, message) => wireAction({ type: { add_event: 'create_event', reminder: 'create_reminder', add_task: 'create_task' }[item.kind], title: item.title, dateISO: item.day, time: item.time,
  durationMinutes: item.min || 0, sourceText: item.said || message, reminderOffsetMinutes: item.offset ?? null, ...(item.wire || {}) })
const expected = item => [item.kind === 'reminder' ? 'add_event' : item.kind, item.title, item.day, item.time, item.min && item.kind !== 'reminder' ? plus(item.time, item.min) : null].map(value => value || '-').join(' ')

const phrases = [
  // De tal hora a tal hora
  ['mañana de nueve a once estudio cálculo', E('Estudiar cálculo', 'mañana', '09:00', { min: 120 })],
  ['mañana de 9 a 11 estudio cálculo', E('Estudiar cálculo', 'mañana', '09:00', { min: 120 })],
  ['estudiar cálculo mañana de nueve a once', E('Estudiar cálculo', 'mañana', '09:00', { min: 120 })],
  ['el jueves de 3 a 5 reunión con el equipo', E('Reunión con el equipo', 'jueves', '15:00', { min: 120 })],
  ['el jueves de tres a cinco reunión con el equipo', E('Reunión con el equipo', 'jueves', '15:00', { min: 120 })],
  ['hoy de 4 a 6:30 estudio', E('Estudiar', 'hoy', '16:00', { min: 150 })],
  ['hoy de cuatro a seis y media estudio', E('Estudiar', 'hoy', '16:00', { min: 150 })],
  ['mañana clases de 8:30 a 10', E('Clases', 'mañana', '08:30', { min: 90 })],
  ['mañana clases de ocho y media a diez', E('Clases', 'mañana', '08:30', { min: 90 })],
  ['el sábado de once a una pilates', E('Pilates', 'sábado', '11:00', { min: 120 })],
  ['el viernes trabajo de 9 a 6', E('Trabajo', 'viernes', '09:00', { min: 540 })],
  ['el viernes trabajo de nueve a seis de la tarde', E('Trabajo', 'viernes', '09:00', { min: 540 })],
  ['mañana desde las 10 hasta las 12 estudio', E('Estudiar', 'mañana', '10:00', { min: 120 })],
  ['mañana desde las diez hasta las doce estudio', E('Estudiar', 'mañana', '10:00', { min: 120 })],
  ['mañana gimnasio a las 7 de la tarde por una hora', E('Gimnasio', 'mañana', '19:00', { min: 60 })],
  ['mañana a las 7 de la tarde pádel una hora y media', E('Pádel', 'mañana', '19:00', { min: 90 })],
  ['mañana a las cuatro reunión de media hora con Pablo', E('Reunión con Pablo', 'mañana', '16:00', { min: 30 })],
  ['el lunes entre las 9 y las 10 paso a la notaría', E('Pasar a la notaría', 'lunes', '09:00', { min: 60 })],
  ['mañana entre nueve y diez paso a la notaría', E('Pasar a la notaría', 'mañana', '09:00', { min: 60 })],
  ['mañana en la tarde de dos a cuatro ensayo', E('Ensayo', 'mañana', '14:00', { min: 120 })],
  // Horas dichas de mil formas
  ['mañana a eso de las cinco café con el Nico', E('Café con el Nico', 'mañana', '17:00')],
  ['mañana tipo 5 café con el Nico', E('Café con el Nico', 'mañana', '17:00')],
  ['mañana como a las 5 café con el Nico', E('Café con el Nico', 'mañana', '17:00')],
  ['mañana a las cinco y cuarto dentista', E('Dentista', 'mañana', '17:15')],
  ['mañana a un cuarto para las ocho desayuno con mi papá', E('Desayuno con mi papá', 'mañana', '07:45')],
  ['mañana a las veinte para las diez dentista', E('Dentista', 'mañana', '09:40')],
  ['mañana al mediodía almuerzo con la Cata', E('Almuerzo con la Cata', 'mañana', '12:00')],
  ['mañana a las 13 almuerzo con la Cata', E('Almuerzo con la Cata', 'mañana', '13:00')],
  ['mañana almuerzo con la Cata a la una', E('Almuerzo con la Cata', 'mañana', '13:00')],
  ['mañana a la 1 almuerzo con la Cata', E('Almuerzo con la Cata', 'mañana', '13:00')],
  ['hoy a las 20:30 comida con mis suegros', E('Comida con mis suegros', 'hoy', '20:30')],
  ['hoy a las ocho y media de la noche comida con mis suegros', E('Comida con mis suegros', 'hoy', '20:30')],
  ['hoy en la noche a las 9 veo el partido', E('Ver el partido', 'hoy', '21:00')],
  ['el vuelo sale mañana a las 6 am', E('Vuelo', 'mañana', '06:00')],
  ['mañana me levanto a las 6 y media', E('Levantarme', 'mañana', '06:30')],
  ['mañana 10am dentista', E('Dentista', 'mañana', '10:00')],
  ['dentista mañana 10 hrs', E('Dentista', 'mañana', '10:00')],
  ['dentista mañana 10', E('Dentista', 'mañana', '10:00')],
  ['mañana a primera hora, a las ocho, voy al banco', E('Ir al banco', 'mañana', '08:00')],
  ['mañana a las 5 en punto llega el técnico', E('Llega el técnico', 'mañana', '17:00')],
  ['mañana a las 11 y algo paso al correo', E('Pasar al correo', 'mañana', '11:00')],
  // Días
  ['el 5 de enero a las 10 control médico', E('Control médico', '2027-01-05', '10:00')],
  ['control médico el 5 de enero a las diez de la mañana', E('Control médico', '2027-01-05', '10:00')],
  ['pasado mañana a las 4 dentista', E('Dentista', 'jueves', '16:00')],
  ['el próximo lunes a las 9 clases', E('Clases', 'lunes', '09:00')],
  ['el lunes que viene a las 9 clases', E('Clases', 'lunes', '09:00')],
  ['este viernes a las 8 de la noche comida con la Fran', E('Comida con la Fran', 'viernes', '20:00')],
  ['el 28 a las 3 reunión con el banco', E('Reunión con el banco', 'lunes', '15:00')],
  ['el lunes 28 a las tres reunión con el banco', E('Reunión con el banco', 'lunes', '15:00')],
  ['el 31 a las diez de la noche fiesta de año nuevo', E('Fiesta de año nuevo', '2026-12-31', '22:00')],
  ['en dos días más a las cinco partido', E('Partido', 'jueves', '17:00')],
  ['la próxima semana el martes a las diez dentista', E('Dentista', 'martes', '10:00')],
  ['el martes de la próxima semana a las diez dentista', E('Dentista', 'martes', '10:00')],
  ['de mañana en ocho a las diez dentista', E('Dentista', '2026-12-30', '10:00')],
  ['el 14 de febrero comida con la Cata a las nueve de la noche', E('Comida con la Cata', '2027-02-14', '21:00')],
  ['mañana 23 a las 5 pago el dividendo', E('Pagar el dividendo', 'mañana', '17:00')],
  // Horas que faltan para algo
  ['tengo que ir a buscar a mi hermano en una hora más', E('Buscar a mi hermano', 'hoy', '11:09')],
  ['en media hora más salgo a comprar', E('Salir a comprar', 'hoy', '10:39')],
  ['recuérdame en 20 minutos sacar la ropa', R('Sacar la ropa', 'hoy', '10:29')],
  // Recordatorios
  ['recuérdame mañana a las nueve pagar la luz', R('Pagar la luz', 'mañana', '09:00')],
  ['acuérdame mañana a las 9 de pagar la luz', R('Pagar la luz', 'mañana', '09:00')],
  ['avísame hoy a las seis que tengo que llamar a mi mamá', R('Llamar a mi mamá', 'hoy', '18:00')],
  ['que no se me olvide mañana a las 10 mandar el correo', R('Mandar el correo', 'mañana', '10:00')],
  ['mañana dentista a las diez, avísame una hora antes', E('Dentista', 'mañana', '10:00', { offset: 60 })],
  ['mañana dentista a las diez y recuérdamelo media hora antes', E('Dentista', 'mañana', '10:00', { offset: 30 })],
  // Pendientes
  ['tengo que comprar pan', T('Comprar pan')], ['comprar pan', T('Comprar pan')], ['pan leche y huevos', T('Comprar pan, leche y huevos')],
  ['hay que pagar la luz antes del viernes', T('Pagar la luz', 'viernes')], ['entregar el informe el lunes', T('Entregar el informe', 'lunes')],
  ['tengo que entregar el informe el lunes', T('Entregar el informe', 'lunes')], ['acuérdame de comprar comida para el perro', T('Comprar comida para el perro')],
  ['anota que tengo que renovar el carnet', T('Renovar el carnet')], ['me falta comprar los regalos de navidad', T('Comprar los regalos de Navidad')],
  ['hoy tengo que lavar el auto', T('Lavar el auto', 'hoy')], ['mañana tengo que lavar el auto', T('Lavar el auto', 'mañana')],
  ['no puedo olvidarme de llamar al seguro', T('Llamar al seguro')], ['pucha se me olvidó pagar el gas anótalo', T('Pagar el gas')],
  ['necesito sacar hora al oculista', T('Sacar hora al oculista')], ['ponme de tarea ordenar la pieza', T('Ordenar la pieza')],
  // Como se habla
  ['oye mañana a las diez tengo dentista ya', E('Dentista', 'mañana', '10:00')],
  ['ya mira mañana a las diez me toca dentista', E('Dentista', 'mañana', '10:00')],
  ['te cuento que mañana a las diez voy al dentista', E('Dentista', 'mañana', '10:00')],
  ['eh mañana eh a las diez eh dentista', E('Dentista', 'mañana', '10:00')],
  ['mañana a las diez no a las once dentista', E('Dentista', 'mañana', '11:00')],
  ['mañana a las 10 perdón a las 11 dentista', E('Dentista', 'mañana', '11:00')],
  ['mañana no, el jueves a las once dentista', E('Dentista', 'jueves', '11:00')],
  ['creo que mañana a las diez tengo dentista', E('Dentista', 'mañana', '10:00')],
  ['si no me equivoco mañana a las diez tengo dentista', E('Dentista', 'mañana', '10:00')],
  ['mañana me junto con la Cata a las cinco', E('Juntarme con la Cata', 'mañana', '17:00')],
  ['quedé con el Nico mañana a las cinco', E('Juntarme con el Nico', 'mañana', '17:00')],
  ['me invitaron a un cumpleaños el sábado a las nueve de la noche', E('Cumpleaños', 'sábado', '21:00')],
  ['el sábado es el cumpleaños de la Cata a las ocho de la noche', E('Cumpleaños de la Cata', 'sábado', '20:00')],
  ['mañana a las diez tengo prueba de cálculo', E('Prueba de cálculo', 'mañana', '10:00')],
  ['mañana prueba de cálculo diez de la mañana', E('Prueba de cálculo', 'mañana', '10:00')],
  ['ponme dentista mañana a las diez', E('Dentista', 'mañana', '10:00')], ['agéndame dentista mañana a las diez', E('Dentista', 'mañana', '10:00')],
  ['puedes agendarme dentista mañana a las diez', E('Dentista', 'mañana', '10:00')], ['¿me anotas dentista mañana a las diez?', E('Dentista', 'mañana', '10:00')],
  ['quiero ir al cine el domingo a las siete de la tarde', E('Ir al cine', 'domingo', '19:00')],
  ['me gustaría ir al cine el domingo a las siete de la tarde', E('Ir al cine', 'domingo', '19:00')],
  ['el domingo a las 7 de la tarde vamos al cine con la Cata', E('Ir al cine con la Cata', 'domingo', '19:00')],
  ['mañana a las 10 dentista en Providencia', E('Dentista', 'mañana', '10:00', { wire: { subtitle: 'Providencia' } })],
  ['mañana a las 10 dentista, llevar la radiografía', E('Dentista', 'mañana', '10:00', { wire: { subtitle: 'Llevar la radiografía' } })],
  ['tengo hora con el doctor mañana a las 11:15', E('Hora con el doctor', 'mañana', '11:15')],
  ['mi hermano sale del colegio a las 4 mañana y lo voy a buscar', E('Buscar a mi hermano', 'mañana', '16:00')],
  // Dos o más cosas
  ['mañana dentista a las diez y almuerzo con mi mamá a la una', E('Dentista', 'mañana', '10:00', { said: 'mañana dentista a las diez' }), E('Almuerzo con mi mamá', 'mañana', '13:00', { said: 'almuerzo con mi mamá a la una' })],
  ['mañana a las 10 dentista y después a las 12 banco', E('Dentista', 'mañana', '10:00', { said: 'mañana a las 10 dentista' }), E('Banco', 'mañana', '12:00', { said: 'después a las 12 banco' })],
  ['el jueves fútbol a las nueve de la noche y antes a las siete voy a buscar a mi hermano', E('Fútbol', 'jueves', '21:00', { said: 'el jueves fútbol a las nueve de la noche' }), E('Buscar a mi hermano', 'jueves', '19:00', { said: 'antes a las siete voy a buscar a mi hermano' })],
  ['mañana dentista a las diez y comprar pan', E('Dentista', 'mañana', '10:00', { said: 'mañana dentista a las diez' }), T('Comprar pan', null, { said: 'comprar pan' })],
  ['mañana de nueve a once estudio y de once a una trabajo en el informe', E('Estudiar', 'mañana', '09:00', { min: 120, said: 'mañana de nueve a once estudio' }), E('Trabajar en el informe', 'mañana', '11:00', { min: 120, said: 'de once a una trabajo en el informe' })],
  ['mañana trabajo, entro a las 9 y salgo a las 6', E('Trabajo', 'mañana', '09:00', { min: 540 })],
  ['mañana trabajo entro a las nueve y salgo a las seis', E('Trabajo', 'mañana', '09:00', { min: 540 })],
  ['comprar pan, pagar la luz y llamar al seguro', T('Comprar pan', null, { said: 'comprar pan' }), T('Pagar la luz', null, { said: 'pagar la luz' }), T('Llamar al seguro', null, { said: 'llamar al seguro' })],
  ['mañana a las 8 gimnasio, a las 10 clases, a la 1 almuerzo con la Cata y a las 5 dentista', E('Gimnasio', 'mañana', '08:00', { said: 'mañana a las 8 gimnasio' }), E('Clases', 'mañana', '10:00', { said: 'a las 10 clases' }), E('Almuerzo con la Cata', 'mañana', '13:00', { said: 'a la 1 almuerzo con la Cata' }), E('Dentista', 'mañana', '17:00', { said: 'a las 5 dentista' })],
  ['hoy a las 12 trabajo y a las 2 partido', E('Trabajo', 'hoy', '12:00', { said: 'hoy a las 12 trabajo' }), E('Partido', 'hoy', '14:00', { said: 'a las 2 partido' })],
  ['el lunes a las 9 clases y el martes a las 11 dentista', E('Clases', 'lunes', '09:00', { said: 'el lunes a las 9 clases' }), E('Dentista', 'martes', '11:00', { said: 'el martes a las 11 dentista' })],
]
for (const [message, ...items] of phrases) test(message, async () => {
  const out = await ask(message, wirePlan(items.map(item => wire(item, message))))
  const got = [...(out.actions || []), ...(out.proposed_actions || [])]
  assert.deepEqual(got.map(shown), items.map(expected), JSON.stringify([out.mode, out.reply, out.follow_up_question, out._dropped, out.validation]))
  assert.equal(out.calls, 1, `se pensó dos veces: ${JSON.stringify(out._dropped)}`)
  items.forEach((item, i) => item.offset != null && assert.deepEqual(got[i].event.reminderOffsets, [item.offset]))
})
