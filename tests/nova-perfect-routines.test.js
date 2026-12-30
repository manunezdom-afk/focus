// Rutinas, fechas sin hora, horas indirectas, listas dictadas sin comas y peticiones
// en forma de pregunta: con el plan ya bien hecho, el servidor lo deja pasar igual.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask, days } from './helpers/novaPerfect.js'
import { wirePlan, wireAction } from './helpers/novaFixtures.js'
const D = days
const clock = t => { const m = /^(\d{1,2}):(\d{2})(?: (AM|PM))?$/.exec(t || ''); return m ? `${String(m[3] ? Number(m[1]) % 12 + (m[3] === 'PM' ? 12 : 0) : Number(m[1])).padStart(2, '0')}:${m[2]}` : null }
const see = a => { const i = a.event || a.task || a.updates || a.memory || {}; return [a.type.replace('add_', '').replace('recurring_event', 'serie'), i.title || i.label || i.key || a.id, i.dueDate || i.date, clock(i.time || i.dueTime), clock(i.endTime), a.recurrence && `${a.recurrence.pattern}${a.recurrence.weekday ?? ''}x${a.recurrence.count}`, i.reminderOffsets?.length ? `-${i.reminderOffsets}` : null].filter(x => x != null).join(' ') }
// [mensaje, [ [tipo,título,día,hora,min,dicho,extra] … ], esperado?]
const E = (t, d, h, m = 0, s, x) => ({ type: 'create_event', title: t, dateISO: D[d] || d, time: h, durationMinutes: m, s, ...x })
const R = (t, d, h, s, x) => ({ type: 'create_reminder', title: t, dateISO: D[d] || d, time: h, durationMinutes: 0, s, ...x })
const T = (t, d = null, s, x) => ({ type: 'create_task', title: t, dateISO: d && (D[d] || d), time: null, s, ...x })
const L = [
  // rutinas
  ['todos los días a las 8 de la mañana tomar la pastilla', [E('Tomar la pastilla', 'mañana', '08:00')], ['serie Tomar la pastilla 2026-12-23 08:00 dailyx14']],
  ['recuérdame todos los días a las 10 de la noche tomar la pastilla', [R('Tomar la pastilla', 'hoy', '22:00')], ['serie Tomar la pastilla 2026-12-22 22:00 dailyx14']],
  ['los martes y jueves tengo inglés a las 6', [E('Inglés', 'martes', '18:00'), E('Inglés', 'jueves', '18:00')], ['serie Inglés 2026-12-29 18:00 weekly2x12', 'serie Inglés 2026-12-24 18:00 weekly4x12']],
  ['de lunes a viernes trabajo de 9 a 6', [E('Trabajo', 'mañana', '09:00', 540)], ['serie Trabajo 2026-12-23 09:00 18:00 weekdaysx22']],
  ['cada domingo a la una almuerzo con mi familia', [E('Almuerzo con mi familia', 'domingo', '13:00')], ['serie Almuerzo con mi familia 2026-12-27 13:00 weekly0x12']],
  ['todos los sábados a las 11 fútbol con los amigos', [E('Fútbol con los amigos', 'sábado', '11:00')], ['serie Fútbol con los amigos 2026-12-26 11:00 weekly6x12']],
  ['entreno los lunes miércoles y viernes a las 7 de la mañana', [E('Entrenar', 'lunes', '07:00'), E('Entrenar', 'mañana', '07:00'), E('Entrenar', 'viernes', '07:00')], ['serie Entrenar 2026-12-28 07:00 weekly1x12', 'serie Entrenar 2026-12-23 07:00 weekly3x12', 'serie Entrenar 2026-12-25 07:00 weekly5x12']],
  // días sin hora
  ['el 3 de marzo es el cumpleaños de mi mamá', [T('Cumpleaños de mi mamá', '2027-03-03')]], ['el viernes es el cumple de la Cata', [T('Cumpleaños de la Cata', 'viernes')]],
  ['el 15 de enero vence la patente', [T('Pagar la patente', '2027-01-15')]], ['el lunes tengo que entregar el trabajo de historia', [T('Entregar el trabajo de historia', 'lunes')]],
  ['mañana tengo que ir al supermercado', [T('Ir al supermercado', 'mañana')]], ['el jueves hay que sacar la basura', [T('Sacar la basura', 'jueves')]],
  ['esta semana tengo que terminar el informe de gastos', [T('Terminar el informe de gastos')]], ['antes del 30 tengo que pagar el arriendo', [T('Pagar el arriendo', '2026-12-30')]],
  // horas indirectas
  ['mañana después de almuerzo paso al banco tipo 3', [E('Pasar al banco', 'mañana', '15:00')]], ['hoy en la noche a las 8 y media cena con mis papás', [E('Cena con mis papás', 'hoy', '20:30')]],
  ['mañana a las 7 y cuarto de la mañana paso a buscar al Nico', [E('Pasar a buscar al Nico', 'mañana', '07:15')]], ['mañana 16:45 kinesiólogo', [E('Kinesiólogo', 'mañana', '16:45')]],
  ['mañana a las 9 am llamada con el cliente por 45 minutos', [E('Llamada con el cliente', 'mañana', '09:00', 45)]], ['mañana a las 3 y media de la tarde hasta las 5 reunión de equipo', [E('Reunión de equipo', 'mañana', '15:30', 90)]],
  ['el sábado a mediodía asado en la casa de mi tío', [E('Asado en la casa de mi tío', 'sábado', '12:00')]], ['hoy a medianoche vence el plazo del proyecto', [E('Vence el plazo del proyecto', 'mañana', '00:00')]],
  ['en dos horas más tengo que estar en el aeropuerto', [E('Estar en el aeropuerto', 'hoy', '12:09')]], ['en una hora y media más salgo al aeropuerto', [E('Salir al aeropuerto', 'hoy', '11:39')]],
  ['recuérdame en 10 minutos apagar el horno', [R('Apagar el horno', 'hoy', '10:19')]], ['avísame en media hora que tengo que salir', [R('Salir', 'hoy', '10:39')]],
  // La IA no marcó la alarma, y suena igual: a su hora.
  ['mañana despiértame a las 7', [R('Despertar', 'mañana', '07:00')], ['event Despertar 2026-12-23 07:00 -0']], ['ponme una alarma mañana a las 6:30', [R('Alarma', 'mañana', '06:30')], ['event Alarma 2026-12-23 06:30 -0']],
  // pedirlo como pregunta
  ['¿puedes anotar que mañana a las 4 tengo dentista?', [E('Dentista', 'mañana', '16:00')]], ['¿me recuerdas mañana a las 9 llamar al doctor?', [R('Llamar al doctor', 'mañana', '09:00')]],
  ['podrías agendarme una reunión el jueves a las 11 con Pablo', [E('Reunión con Pablo', 'jueves', '11:00')]], ['¿me ayudas a anotar unas cosas? pagar el agua, pagar la luz y llamar a mi abuela', [T('Pagar el agua', null, 'pagar el agua'), T('Pagar la luz', null, 'pagar la luz'), T('Llamar a mi abuela', null, 'llamar a mi abuela')]],
  // listas dictadas sin comas
  ['tengo que comprar pan pagar la luz llamar al banco del estado y lavar el auto', [T('Comprar pan', null, 'comprar pan'), T('Pagar la luz', null, 'pagar la luz'), T('Llamar al Banco del Estado', null, 'llamar al banco del estado'), T('Lavar el auto', null, 'lavar el auto')]],
  ['mañana a las 9 clases a las 11 dentista a las 3 reunión y a las 6 gimnasio nuevo', [E('Clases', 'mañana', '09:00', 0, 'mañana a las 9 clases'), E('Dentista', 'mañana', '11:00', 0, 'a las 11 dentista'), E('Reunión', 'mañana', '15:00', 0, 'a las 3 reunión'), E('Gimnasio nuevo', 'mañana', '18:00', 0, 'a las 6 gimnasio nuevo')]],
  ['el jueves a las 10 médico el viernes a las 12 almuerzo con Pedro y el sábado a las 9 de la noche cumpleaños del Diego', [E('Médico', 'jueves', '10:00', 0, 'el jueves a las 10 médico'), E('Almuerzo con Pedro', 'viernes', '12:00', 0, 'el viernes a las 12 almuerzo con Pedro'), E('Cumpleaños del Diego', 'sábado', '21:00', 0, 'el sábado a las 9 de la noche cumpleaños del Diego')]],
  ['hoy tengo que estudiar para la prueba de mañana que es a las 10', [T('Estudiar para la prueba', 'hoy', 'hoy tengo que estudiar para la prueba de mañana'), E('Prueba', 'mañana', '10:00', 0, 'la prueba de mañana que es a las 10')]],
  ['mañana tengo una reunión a las 10 y otra a las 4', [E('Reunión', 'mañana', '10:00', 0, 'mañana tengo una reunión a las 10'), E('Reunión', 'mañana', '16:00', 0, 'otra a las 4')]],
  ['mañana a las 10 tengo que ir al banco y de ahí a la notaría como a las 11 y media', [E('Ir al banco', 'mañana', '10:00', 0, 'mañana a las 10 tengo que ir al banco'), E('Ir a la notaría', 'mañana', '11:30', 0, 'de ahí a la notaría como a las 11 y media')]],
  // explicaciones que rodean la petición
  ['el viernes no puedo en la mañana porque tengo clases a las 9, así que agéndame el doctor a las 4', [E('Clases', 'viernes', '09:00', 0, 'el viernes no puedo en la mañana porque tengo clases a las 9'), E('Doctor', 'viernes', '16:00', 0, 'agéndame el doctor a las 4')]],
  ['mi mamá me pidió que la lleve al doctor mañana a las 3', [E('Llevar a mi mamá al doctor', 'mañana', '15:00')]], ['mi jefe quiere que nos juntemos el lunes a las 9', [E('Reunión con mi jefe', 'lunes', '09:00')]],
  ['me toca turno el sábado de 8 de la mañana a 8 de la noche', [E('Turno', 'sábado', '08:00', 720)]], ['tengo pasajes para el 2 de enero a las 7 de la mañana a Lima', [E('Viaje a Lima', '2027-01-02', '07:00')]],
  ['voy a ver una película con mi polola hoy a las 9', [E('Ver una película con mi polola', 'hoy', '21:00')]], ['no te olvides que mañana a las 12 viene el gásfiter', [E('Viene el gásfiter', 'mañana', '12:00')]],
  ['ah y anota que el domingo a las 5 juega la selección', [E('Partido de la selección', 'domingo', '17:00')]], ['anota ahí: dentista jueves 4 y media', [E('Dentista', 'jueves', '16:30')]],
  ['porfa anota pagar el internet', [T('Pagar el internet')]],
  ['quiero empezar a leer todos los días a las 10 de la noche', [E('Leer', 'hoy', '22:00')], ['serie Leer 2026-12-22 22:00 dailyx14']],
  ['bloquéame mañana de 10 a 12 para trabajar en la tesis', [E('Trabajar en la tesis', 'mañana', '10:00', 120)]], ['reserva el jueves en la tarde de 3 a 5 para estudiar', [E('Estudiar', 'jueves', '15:00', 120)]],
]
const wanted = a => a.type === 'create_task' ? ['task', a.title, a.dateISO] : ['event', a.title, a.dateISO, a.time, a.durationMinutes && a.type !== 'create_reminder' ? (() => { const [h, m] = a.time.split(':').map(Number), t = h * 60 + m + a.durationMinutes; return `${String(Math.floor(t / 60)).padStart(2, '0')}:${String(t % 60).padStart(2, '0')}` })() : null]
for (const [message, actions, expected] of L) test(message, async () => {
  const out = await ask(message, wirePlan(actions.map(({ s, ...a }) => wireAction({ sourceText: s || message, ...a }))))
  const got = [...(out.actions || []), ...(out.proposed_actions || [])]
  assert.deepEqual(got.map(see), expected || actions.map(a => wanted(a).filter(x => x != null).join(' ')), JSON.stringify([out.mode, out.reply, out.follow_up_question, out._dropped, out.validation]))
  assert.equal(out.calls, 1, `se pensó dos veces: ${JSON.stringify(out._dropped)}`)
  if (!out.actions?.length) throw new Error('quedó como propuesta: ' + out.reply)
})

test('un recordatorio con día y sin hora pregunta a qué hora avisar', async () => {
  const message = 'recuérdame comprar el regalo de mi papá el viernes'
  const out = await ask(message, wirePlan([wireAction({ sourceText: message, type: 'create_task', title: 'Comprar el regalo de mi papá', dateISO: D.viernes })]))
  assert.equal(out.reply, '¿A qué hora quieres que te avise?')
})
