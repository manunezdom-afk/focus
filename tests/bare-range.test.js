// «Mañana clase 5 a 7», «jueves turno 8 a 20»: así se anota a la rápida. La IA lo entendía, y el servidor contestaba «¿A qué hora
// más o menos?» o guardaba solo la hora de inicio, porque sin «de» no lo leía como un rango.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { bareRanges, clockRanges, explicitClockEvidence } from '../api/_lib/novaCaptureEvidence.js'
import { userMentionedExplicitDuration } from '../api/_lib/durations.js'
import { asksToldHour, missedNote, shouldEscalateNova } from '../api/_lib/novaRouter.js'

const clientNow = Date.parse('2026-12-28T18:00:00-03:00') // lunes
const talk = (message, rest) => ask(message, wirePlan([wireAction({ type: 'create_event', sourceText: message, targetEventId: null, targetTaskId: null, ...rest })]), { clientNow, events: [], tasks: [], history: [], repeats: true, late: true, iosBuild: 121 })

test('se guarda con su término, sin volver a preguntar la hora', async () => {
  for (const [message, rest, want] of [
    ['mañana clase 5 a 7', { title: 'Clase', dateISO: '2026-12-29', time: '17:00', durationMinutes: 120 }, ['2026-12-29', '5:00 PM', '7:00 PM']],
    ['jueves turno 8 a 20', { title: 'Turno', dateISO: '2026-12-31', time: '08:00', durationMinutes: 720 }, ['2026-12-31', '8:00 AM', '8:00 PM']],
    ['viernes 1 almuerzo 1 a 4', { title: 'Almuerzo', dateISO: '2027-01-01', time: '13:00', durationMinutes: 180 }, ['2027-01-01', '1:00 PM', '4:00 PM']],
    ['mañana ensayo 7 a 9 pm', { title: 'Ensayo', dateISO: '2026-12-29', time: '19:00', durationMinutes: 120 }, ['2026-12-29', '7:00 PM', '9:00 PM']]
  ]) {
    const out = await talk(message, rest)
    assert.equal(out.mode, 'chat_with_action', message)
    assert.deepEqual(out.actions.map(({ event }) => [event.date, event.time, event.endTime]), [want], message)
  }
})

test('una fecha con su hora, una cuenta o un marcador no son un rango', async () => {
  for (const text of ['dentista el viernes 1 a las 5', 'dentista el 31 a las 10', 'lunes 4 a las 9 y media', 'leer capítulos 5 a 7', 'ejercicios 1 a 10', 'ganamos 3 a 1', 'juntar 3 a 5 personas', '2 a 3 horas de estudio', 'vacaciones 4 a 10 de enero', 'caminar 5 a 7 km']) {
    assert.deepEqual([bareRanges(text), clockRanges(text)], [[], []], text)
  }
  assert.equal(userMentionedExplicitDuration('dentista el viernes 1 a las 5'), false)
  assert.equal(explicitClockEvidence('el viernes 1 a las 5 pm'), '17:00'); assert.equal(explicitClockEvidence('ensayo 7 a 9 pm'), null)
  // Sin término dicho, no se inventa.
  const out = await talk('dentista el lunes 4 a las 5', { title: 'Dentista', dateISO: '2027-01-04', time: '17:00', durationMinutes: 60 })
  assert.deepEqual(out.actions.map(({ event }) => [event.time, event.endTime]), [['5:00 PM', null]])
})

test('si la IA pregunta la hora de «clase 5 a 7», se lee otra vez', () => {
  const body = { message: 'mañana clase 5 a 7', history: [], events: [], tasks: [] }, asks = reply => ({ shouldAskUser: true, reply, actions: [], proposed_actions: [], validation: { ok: true, issues: [] } }), again = result => shouldEscalateNova({ result, route: {}, nextRoute: {}, body, dateContext: { todayISO: '2026-12-28' } })
  assert.equal(asksToldHour(body.message, '¿A qué hora empieza la clase mañana?'), true); assert.equal(again(asks('¿A qué hora empieza la clase mañana?')), true)
  assert.match(missedNote(body, asks('¿A qué hora empieza la clase mañana?')), /ya viene en el mensaje/)
  // Sin una hora dicha, la pregunta hace falta.
  const open = { ...body, message: 'mañana leo capítulos 5 a 7 en clase' }
  assert.equal(asksToldHour(open.message, '¿A qué hora es la clase?'), false); assert.equal(missedNote(open, asks('¿A qué hora es la clase?')), '')
})
