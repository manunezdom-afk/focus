// Frases de todos los días con el plan correcto de la IA. Se guardan a la primera, y nada de lo que no viene al caso cambia el resultado: ni otras
// cosas de la agenda con nombres parecidos, ni un saludo, ni una pregunta de antes que quedó sin contestar.
import test from 'node:test'
import assert from 'node:assert/strict'
import { tellsDone } from '../api/_lib/doneAsk.js'
import { withoutCourtesy } from '../api/_lib/courtesy.js'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), HOY = '2026-12-29', MAN = '2026-12-30', JUE = '2026-12-31', VIE = '2027-01-01', SAB = '2027-01-02', LUN = '2027-01-04'
const events = [{ id: 'den', title: 'Dentista', date: '2027-01-05', time: '11:00 AM', section: 'focus' }, { id: 'ana', title: 'Reunión con Ana', date: MAN, time: '3:00 PM', endTime: '4:00 PM', section: 'focus' }, { id: 'cen', title: 'Cena con Pía', date: SAB, time: '8:30 PM', section: 'evening' }, { id: 'yog', title: 'Yoga', date: HOY, time: '7:00 PM', section: 'evening' }]
const tasks = [{ id: 'pan', label: 'Comprar pan', date: HOY, done: false, priority: 'Media' }, { id: 'inf', label: 'Mandar el informe', date: JUE, done: false, priority: 'Media' }]
const event = (id, rest) => ({ type: 'edit_event', targetEventId: id, title: '', ...rest }), task = (id, rest) => ({ type: 'edit_task', targetTaskId: id, title: '', ...rest }), done = id => ({ type: 'complete_task', targetTaskId: id, title: '', done: true })
const make = (title, dateISO, time, rest = {}) => ({ type: 'create_event', title, dateISO, time, durationMinutes: 0, category: 'otro', ...rest }), remind = (title, dateISO, time) => make(title, dateISO, time, { type: 'create_reminder', alert: 'notification' })
const phrases = [
  ['corre el yoga una hora', [event('yog', { time: '20:00' })]], ['¿puedes mover el yoga a las 8?', [event('yog', { time: '20:00' })]], ['yoga a las 8 mejor', [event('yog', { time: '20:00' })]], ['atrasa la reunión con Ana media hora', [event('ana', { time: '15:30' })]], ['la reunión con Ana quedó para el jueves', [event('ana', { dateISO: JUE })]],
  ['la reunión con Ana es por zoom', [event('ana', { subtitle: 'Por zoom' })]], ['la reunión con Ana termina a las 5', [event('ana', { durationMinutes: 120 })]], ['posterga el dentista una semana', [event('den', { dateISO: '2027-01-12' })]], ['el dentista me lo pasaron para el 7', [event('den', { dateISO: '2027-01-07' })]], ['avísame una hora antes de la cena con Pía', [event('cen', { reminderOffsetMinutes: 60 })]],
  ['ya compré el pan', [done('pan')]], ['mandé el informe', [done('inf')]], ['lo del pan pásalo a mañana', [task('pan', { dateISO: MAN })]], ['el informe a las 5', [task('inf', { dateISO: JUE, time: '17:00' })]], ['el pan que sea integral', [task('pan', { title: 'Comprar pan integral' })]],
  ['mañana a las 9 médico', [make('Médico', MAN, '09:00')]], ['agéndame médico el 7 a las 9', [make('Médico', '2027-01-07', '09:00')]], ['en dos semanas más tengo control a las 10', [make('Control', '2027-01-12', '10:00')]], ['taller mañana de 10 a 1', [make('Taller', MAN, '10:00', { durationMinutes: 180 })]],
  ['recuérdame a las 6 llamar a mi hermana', [remind('Llamar a mi hermana', HOY, '18:00')]], ['tengo que pagar la luz el viernes', [{ type: 'create_task', title: 'Pagar la luz', dateISO: VIE }]], ['pagar la luz antes del 5', [{ type: 'create_task', title: 'Pagar la luz', dateISO: LUN }]], ['que no se me olvide el regalo de Tomás', [{ type: 'create_task', title: 'Regalo de Tomás' }]],
]
const say = async (message, plan, { extra = [], more = [], history = [] } = {}) => {
  const out = await ask(message, wirePlan(plan.map(action => wireAction({ sourceText: message, ...action })), { userConfirmationText: 'Listo.' }), { clientNow, events: [...events, ...extra], tasks: [...tasks, ...more], history, repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 122 })
  return JSON.stringify([out.calls, out.actions, out.proposed_actions, out.actions.length ? out.follow_up_question : out.reply])
}
const base = new Map()
const usual = async (message, plan) => { if (!base.has(message)) base.set(message, await say(message, plan)); return base.get(message) }

test('se guardan a la primera, sin dudar ni proponer', async () => {
  for (const [message, plan] of phrases) { const [calls, actions, proposed] = JSON.parse(await usual(message, plan)); assert.deepEqual([calls, actions.length, proposed.length], [1, plan.length, 0], message) }
})

test('otra cosa de la agenda que nadie nombró no cambia nada', async () => {
  const named = ['Hora al doctor', 'Café con Ema', 'Semana de exámenes', 'Día de limpieza', 'Media maratón', 'Mover el auto', 'Cambio de aceite', 'Viernes de pizza', 'Mejor película del año', 'Tarde de juegos', 'Pagar la patente de enero', 'Aviso al banco', 'Arte']
  for (const [i, title] of named.entries()) for (const [message, plan] of phrases)
    assert.equal(await say(message, plan, { extra: [{ id: `otro${i}`, title, date: '2027-01-08', time: '1:15 PM', section: 'evening' }], more: [{ id: `tarea${i}`, label: `${title} otra vez`, date: null, done: false }] }), await usual(message, plan), `${message} · con «${title}»`)
})

test('un saludo, un «¿ok?» o escribir sin tildes tampoco', async () => {
  for (const say2 of [text => `hola, ${text}`, text => `hola focus, ¿cómo estás? ${text}`, text => `${text}, ¿ok?`, text => `${text} porfa 🙏`, text => `ya, ${text}`, text => text.toUpperCase(), text => text.normalize('NFD').replace(/[\u0300-\u036f]/g, '')])
    for (const [message, plan] of phrases) assert.equal(await say(say2(message), plan), await usual(message, plan), say2(message))
  assert.equal(withoutCourtesy('el yoga es a las 8, ¿cierto?'), 'el yoga es a las 8, ¿cierto?')
  assert.equal(withoutCourtesy('¿ok?'), '¿ok?')
  assert.equal(withoutCourtesy('¿me cambias el yoga a las 8 porfa?'), '¿me cambias el yoga a las 8?')
  assert.equal(withoutCourtesy('¿a las 8 está ok?'), '¿a las 8 está ok?')
  const started = performance.now()
  for (const long of [`hola${' '.repeat(12000)}?`, `a${',.'.repeat(6000)}ok?`, '¿sí'.repeat(4000)]) withoutCourtesy(long)
  assert.ok(performance.now() - started < 1000)
})

test('Focus dejó una pregunta y se le pide otra cosa: no se le pega el día, la hora ni el aviso de antes', async () => {
  for (const before of [['¿puedes buscar un restaurante para el sábado?', 'Encontré tres. ¿Quieres que te agende uno?'], ['recuérdame llamar a mi tía', '¿A qué hora quieres que te avise?'], ['agéndame peluquería el viernes', '¿A qué hora?'], ['todos los lunes natación', '¿A qué hora?'], ['¿qué tengo el sábado?', 'El sábado tienes la cena. ¿Quieres que te avise una hora antes?'],
    ['mueve el almuerzo', '¿Para cuándo lo muevo?'], ['ponme una alarma', '¿Para qué hora?'], ['estoy cansado', 'Se nota que fue una semana pesada. ¿Quieres que mueva algo de hoy?']]) {
    const history = before.map((content, i) => ({ role: i ? 'assistant' : 'user', content, at: clientNow - (2 - i) * 60000 }))
    for (const [message, plan] of phrases.filter(([message]) => !(/cena/.test(message) && /cena/.test(before[1])))) assert.equal(await say(message, plan, { history }), await usual(message, plan), `${before[1]} → ${message}`)
  }
})

test('y cuando sí le contesta, vale lo que pidió antes', async () => {
  for (const [asked, question, answer, plan, want] of [
    ['recuérdame llamar a mi tía', '¿A qué hora quieres que te avise?', 'mañana a las 9', remind('Llamar a mi tía', MAN, '09:00'), [MAN, '9:00 AM']], ['recuérdame llamar a mi tía', '¿A qué hora quieres que te avise?', 'mejor a mi mamá, a las 5', remind('Llamar a mi mamá', HOY, '17:00'), [HOY, '5:00 PM']],
    ['agéndame peluquería el jueves', '¿A qué hora?', 'a las 4', make('Peluquería', JUE, '16:00'), [JUE, '4:00 PM']], ['agéndame peluquería el jueves', '¿A qué hora?', 'mejor el viernes a las 4', make('Peluquería', VIE, '16:00'), [VIE, '4:00 PM']],
    ['reunión el jueves', '¿A qué hora es?', 'a las 3 con Fran', make('Reunión con Fran', JUE, '15:00'), [JUE, '3:00 PM']], ['tengo una cita el viernes', '¿A qué hora?', 'a las 5, es con el oculista', make('Oculista', VIE, '17:00'), [VIE, '5:00 PM']], ['el sábado hay asado', '¿A qué hora y dónde?', 'a las 2 donde Leo', make('Asado', SAB, '14:00', { place: 'Donde Leo' }), [SAB, '2:00 PM']],
    ['¿me ayudas a organizar el sábado?', '¿Qué tienes que hacer ese día?', 'ir al súper a las 11', make('Ir al súper', SAB, '11:00'), [SAB, '11:00 AM']], ['quiero ir a natación', '¿Te lo agendo mañana a las 19:00?', 'dale, pero a las 8', make('Natación', MAN, '20:00'), [MAN, '8:00 PM']]]) {
    const history = [asked, question].map((content, i) => ({ role: i ? 'assistant' : 'user', content, at: clientNow - (2 - i) * 60000 })), [calls, [saved]] = JSON.parse(await say(answer, [plan], { history }))
    assert.deepEqual([calls, saved?.event?.date, saved?.event?.time], [1, ...want], `${asked} → ${answer}`)
  }
})

test('la tarea que se nombró entera gana a la que solo comparte una palabra', async () => {
  const other = { id: 'abu', label: 'Pasar por el pan de la abuela', date: '2027-01-08', done: false }
  for (const [message, plan] of phrases.filter(([message]) => /\bpan\b/.test(message))) assert.equal(await say(message, plan, { more: [other] }), await usual(message, plan), message)
  const [, , , asks] = JSON.parse(await say('lo del pan pásalo a mañana', [task('pan', { dateISO: MAN })], { more: [{ id: 'pan2', label: 'Pan', date: '2027-01-08', done: false }] }))
  assert.match(asks, /^Tienes más de una tarea: «Comprar pan»/)
})

test('«Ya, este jueves mejor», «ya, avísame a las 8»: ese «ya» no dice que algo esté hecho', () => {
  for (const text of ['ya, que sea todos los miércoles', 'ya, este jueves mejor', 'ya, avísame a las 8', 'ya dejame eso para mañana', 'ya dale', 'listo, dale', 'ya, nueve y media', 'ya, puede ser el jueves', 'ya, así está bien', 'ya, café con Leo a las 5', 'ya, siempre a las 8', 'listo, que quede así']) assert.equal(tellsDone(text), false, text)
  for (const text of ['ya compré el pan', 'ya compre el pan', 'ya, llamé al banco', 'listo, mande el correo', 'recién almorcé', 'ya termine', 'ya puse la lavadora', 'listo, ya fui a yoga', 'ya me la tomé']) assert.equal(tellsDone(text), true, text)
})
