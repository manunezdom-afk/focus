// Focus pregunta algo y se le contesta con lo justo: «5», «31», «una hora», «3 meses». Tiene que quedar a la primera y tal cual.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { fullAnswer } from '../api/_lib/shortAnswer.js'
import { clockMentions } from '../api/_lib/novaCaptureEvidence.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), HOY = '2026-12-29', MANANA = '2026-12-30', JUEVES = '2026-12-31', LUNES = '2027-01-04'
const events = [
  { id: 'ana', title: 'Reunión con Ana', date: MANANA, time: '3:00 PM', endTime: '4:00 PM', section: 'focus' },
  { id: 'yoga', title: 'Yoga', date: HOY, time: '7:00 PM', section: 'focus' }]
const tasks = [{ id: 'vestido', label: 'Comprar un vestido', date: null, done: false, priority: 'Media' }]
async function answers([request, question, answer], plan, extra = {}) {
  const history = [['user', request], ['assistant', question]].map(([role, content], i) => ({ role, content, at: clientNow - (2 - i) * 40000 }))
  const out = await ask(answer, wirePlan([wireAction({ sourceText: answer, durationMinutes: 0, ...plan })], { userConfirmationText: 'Listo.' }), { clientNow, events, tasks, history, repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 122, ...extra })
  const text = `«${question}» → «${answer}»: ${JSON.stringify([out.actions, out.proposed_actions, out.reply])}`
  assert.equal(out.calls, 1, `pensado dos veces ${text}`)
  assert.equal(out.proposed_actions.length, 0, `pide «Aplicar» ${text}`)
  assert.equal(out.actions.length, 1, text)
  return { action: out.actions[0], out, text }
}
const twelve = time => { const [hour, minute] = time.split(':').map(Number); return `${hour % 12 || 12}:${String(minute).padStart(2, '0')} ${hour < 12 ? 'AM' : 'PM'}` }

test('«¿a qué hora?»: la hora sola, escrita como sea', async () => {
  const said = { '17:00': ['5', 'cinco', '17', '17h', '17 horas', '17:00', '5 pm', '5 en punto', 'tipo 5', 'tipin 5', 'como a las 5', 'mmm, 5', 'no sé, a las 5', '5 porfa', 'a las 5, gracias'], '17:30': ['5 y media', '5:30', '5.30', '1730'], '17:10': ['5 y 10', '5 y diez'], '17:45': ['15 para las 6', 'un cuarto para las 6'], '20:00': ['8 de la noche', '20'], '12:00': ['mediodía', '12'] }
  const asks = [['recuérdame llamar a mi tía mañana', '¿A qué hora quieres que te avise?', time => ({ type: 'create_reminder', title: 'Llamar a mi tía', dateISO: MANANA, time })],
    ['mañana tengo ensayo', '¿A qué hora es?', time => ({ type: 'create_event', title: 'Ensayo', dateISO: MANANA, time })],
    ['mueve el yoga al jueves', '¿A qué hora lo dejo?', time => ({ type: 'edit_event', targetEventId: 'yoga', title: '', dateISO: JUEVES, time })]]
  for (const [request, question, plan] of asks) for (const [time, list] of Object.entries(said)) for (const answer of list) {
    const { action, text } = await answers([request, question, answer], plan(time)), saved = action.event || action.updates
    assert.equal(saved.time, twelve(time), text)
    assert.equal(saved.date, plan(time).dateISO, text)
  }
})
test('«¿para qué día?»: el día solo, con barra, abreviado o con una letra de menos', async () => {
  const said = { [JUEVES]: ['31', '31/12', 'el 31', 'pasado', 'jueves', 'el juevs', 'mmm, el jueves'], '2027-01-01': ['el primero', '1/1', 'el viernes'], [LUNES]: ['4/1', '4-1', 'el lunes'], '2027-01-05': ['05/01', 'de hoy en ocho', 'en una semana'], '2027-01-20': ['20/1', 'el 20'] }
  const asks = [['agéndame oculista a las 10', '¿Para qué día?', dateISO => ({ type: 'create_event', title: 'Oculista', dateISO, time: '10:00' })],
    ['mueve el yoga', '¿Para qué día?', dateISO => ({ type: 'edit_event', targetEventId: 'yoga', title: '', dateISO })],
    ['comprar el vestido', '¿Para qué día quieres dejar esa tarea?', dateISO => ({ type: 'edit_task', targetTaskId: 'vestido', title: '', dateISO })]]
  for (const [request, question, plan] of asks) for (const [date, list] of Object.entries(said)) for (const answer of list) {
    const { action, text } = await answers([request, question, answer], plan(date))
    assert.equal((action.event || action.updates).date, date, text)
  }
})
test('«¿cuánto antes?» y «¿cuánto dura?»: solo el número, o la medida', async () => {
  for (const [offset, list] of [[10, ['10', 'diez', '10 min']], [15, ['un cuarto de hora', '15']], [30, ['media hora', 'media']], [60, ['una', '1h', 'una horita', '60']], [120, ['2', '2h', 'dos horas']], [1440, ['un día', 'el día anterior']]]) for (const answer of list) {
    const { action, text } = await answers(['avísame antes de la reunión con Ana', '¿Cuánto antes te aviso?', answer], { type: 'edit_event', targetEventId: 'ana', title: '', reminderOffsetMinutes: offset })
    assert.deepEqual(action.updates.reminderOffsets, [offset], text)
  }
  for (const [minutes, end, list] of [[60, '10:00 AM', ['1', 'una', '1h', 'como una hora']], [90, '10:30 AM', ['1:30', 'hora y media', '90']], [120, '11:00 AM', ['2', '2h']], [45, '9:45 AM', ['tres cuartos de hora', '45']]]) for (const answer of list) {
    const { action, text } = await answers(['mañana taller a las 9', '¿Cuánto dura?', answer], { type: 'create_event', title: 'Taller', dateISO: MANANA, time: '09:00', durationMinutes: minutes })
    assert.equal(action.event.endTime, end, text)
  }
})
test('«¿hasta cuándo lo repito?»: «3 meses» o «marzo» le ponen término', async () => {
  const said = { '2027-01-31': ['fin de mes', 'el 31 de enero', '31 de enero', '31/1', 'enero', 'hasta el 31 de enero'], '2027-01-17': ['dos semanas', 'por 2 semanas'], '2027-02-03': ['un mes', 'por un mes'], '2027-04-03': ['3 meses', 'por tres meses'], '2027-03-31': ['marzo', 'hasta marzo'], '2027-01-15': ['el viernes 15', 'el 15'] }
  const plan = { type: 'create_event', title: 'Natación', dateISO: LUNES, time: '19:00' }, asked = ['quiero ir a natación los lunes a las 7 de la tarde', '¿Hasta cuándo lo repito?']
  for (const [until, list] of Object.entries(said)) for (const answer of list) {
    const { action, text } = await answers([...asked, answer], plan)
    assert.equal(action.type, 'add_recurring_event', text)
    assert.equal(action.recurrence.until, until, text)
  }
  assert.equal((await answers([...asked, '3 veces'], plan)).action.recurrence.count, 3)
  for (const answer of ['siempre', 'indefinido', 'hasta que te diga', 'sin término']) { const { action, text } = await answers([...asked, answer], plan); assert.equal(action.recurrence.until, undefined, text); assert.equal(action.recurrence.pattern, 'weekly', text) }
})
test('«¿de la mañana o de la noche?» y «¿dónde es?»', async () => {
  for (const [answer, time] of [['mañana', '8:00 AM'], ['am', '8:00 AM'], ['noche', '8:00 PM'], ['pm', '8:00 PM'], ['20', '8:00 PM'], ['a las 8 de la noche', '8:00 PM']]) {
    const { action, text } = await answers(['agéndame dentista el jueves a las 8', '¿De la mañana o de la noche?', answer], { type: 'create_event', title: 'Dentista', dateISO: JUEVES, time: time === '8:00 AM' ? '08:00' : '20:00' })
    assert.deepEqual([action.event.date, action.event.time], [JUEVES, time], text)
  }
  for (const [answer, place] of [['la oficina', 'La oficina'], ['en la oficina', 'La oficina'], ['mi casa', 'Mi casa'], ['casa', 'Casa'], ['Valparaíso', 'Valparaíso']]) {
    const { action, text } = await answers(['mañana a las 5 tengo reunión con Fran', '¿Dónde es?', answer], { type: 'create_event', title: 'Reunión con Fran', dateISO: MANANA, time: '17:00', place })
    // Un lugar de verdad va al mapa; «la oficina», al detalle.
    assert.ok(`${action.event.location || ''} ${action.event.subtitle || ''}`.toLowerCase().includes(place.toLowerCase()), text)
  }
})
test('la respuesta corta y otra cosa en el mismo mensaje: las dos', async () => {
  const both = async ([request, question, answer], more, plans) => {
    for (const whole of [false, true]) for (const link of [', y ', '. ']) {
      const message = `${answer}${link}${more}`, history = [['user', request], ['assistant', question]].map(([role, content], i) => ({ role, content, at: clientNow - (2 - i) * 40000 }))
      const out = await ask(message, wirePlan(plans.map((plan, i) => wireAction({ sourceText: whole ? message : i ? more : answer, durationMinutes: 0, ...plan })), { userConfirmationText: 'Listo.' }), { clientNow, events, tasks, history, repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 122 })
      assert.equal(out.calls, 1, message)
      assert.equal(out.actions.length, 2, `${message}: ${JSON.stringify([out.proposed_actions, out.reply])}`)
      assert.deepEqual(out.actions.map(action => [action.id || action.event?.title, (action.event || action.updates).date, (action.event || action.updates).time]), plans.map(plan => [plan.targetEventId || plan.title, plan.dateISO || undefined, plan.time ? twelve(plan.time) : undefined]), message)
    }
  }
  const oculist = { type: 'create_event', title: 'Oculista', dateISO: JUEVES, time: '10:00' }, call = { type: 'create_reminder', title: 'Llamar a mi tía', dateISO: MANANA, time: '17:00' }
  await both(['agéndame oculista a las 10', '¿Para qué día?', '31'], 'mueve el yoga a las 8', [oculist, { type: 'edit_event', targetEventId: 'yoga', title: '', time: '20:00' }])
  await both(['agéndame oculista a las 10', '¿Para qué día?', 'el juevs'], 'la reunión con Ana es el viernes a las 4', [oculist, { type: 'edit_event', targetEventId: 'ana', title: '', dateISO: '2027-01-01', time: '16:00' }])
  await both(['recuérdame llamar a mi tía mañana', '¿A qué hora quieres que te avise?', '5'], 'el sábado a las 9 tengo ensayo', [call, { type: 'create_event', title: 'Ensayo', dateISO: '2027-01-02', time: '09:00' }])
  await both(['agéndame podólogo el jueves a las 8', '¿De la mañana o de la noche?', 'mañana'], 'el sábado a las 9 tengo ensayo', [{ type: 'create_event', title: 'Podólogo', dateISO: JUEVES, time: '08:00' }, { type: 'create_event', title: 'Ensayo', dateISO: '2027-01-02', time: '09:00' }])
})
test('lo que no contesta la pregunta, o ya se entiende, queda como se escribió', () => {
  const same = { '¿A qué hora?': ['dos horas', '5 minutos', '5 personas', '5 de enero', '10-11', '5 a 7', 'de 5 a 7', '25', 'a las 5', 'mañana', '8 yoga'], '¿Para qué día?': ['32', '13/13', '5 personas', 'marzo', 'el lunes', 'cuando pueda', 'primero el pan', 'pasado mañana'], '¿Dónde es?': ['5', '31', 'ya compré el pan'], 'Listo, quedó a las 5.': ['5', '31'], '¿Cuánto cuesta?': ['10', '2'] }
  for (const [question, list] of Object.entries(same)) for (const answer of list) assert.equal(fullAnswer(answer, question), answer, `${question} ${answer}`)
  assert.equal(fullAnswer('5, y recuérdame el pan', '¿A qué hora?'), 'a las 5, y recuérdame el pan')
  assert.equal(fullAnswer('31 a las 5', '¿Para qué día?'), 'el 31 a las 5')
})
test('los minutos dichos con palabras son parte de la hora', () => {
  const at = text => clockMentions(text).map(minute => `${Math.floor(minute / 60)}:${String(minute % 60).padStart(2, '0')}`).join(' ')
  for (const [text, time] of [['a las 5 y veinte', '5:20'], ['a las 5 y treinta y cinco', '5:35'], ['a las 6 menos diez', '5:50'], ['a las 5 menos cuarto', '4:45'], ['15 para las 6', '5:45'], ['a la 1 y diez', '1:10'], ['a las 5 y diez personas', '5:00'], ['a las 5 y cinco minutos después', '5:00'], ['15 personas para las 6', '6:00']]) assert.equal(at(text), time, text)
})
