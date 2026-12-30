import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { endShift, lengthsSaid, relativeTimeEvidence, shiftMinutes } from '../api/_lib/novaTemporalEvidence.js'

// Cuánto dura algo y cuándo termina. «Termina una hora después» corría la actividad entera, y «pásala a mañana por dos horas» perdía las dos horas.
const clientNow = Date.parse('2026-12-29T15:00:00-03:00'), HOY = '2026-12-29', MANANA = '2026-12-30', JUEVES = '2026-12-31', SABADO = '2027-01-02'
const at = (id, title, date, startTime, endTime) => ({ id, title, date, time: startTime, startTime, endTime })
const natacion = at('nat', 'Natación', JUEVES, '5:00 PM', '6:00 PM'), yoga = at('yoga', 'Yoga', MANANA, '7:00 PM', '8:00 PM'), trabajo = at('trabajo', 'Trabajo', MANANA, '9:00 AM', '6:00 PM'), cena = at('cena', 'Cena con Pía', SABADO, '9:00 PM', '11:30 PM')
const cambia = (id, change) => ({ type: 'edit_event', targetEventId: id, title: '', durationMinutes: 0, ...change }), nueva = change => ({ type: 'create_event', title: 'Pilates', dateISO: JUEVES, time: '18:00', durationMinutes: 60, ...change })
async function say(message, actions, extra = {}) {
  const out = await ask(message, wirePlan([actions].flat().map(action => wireAction({ sourceText: message, ...action })), { mode: 'chat_with_action' }), { clientNow, events: [natacion, yoga, trabajo, cena], tasks: [], history: [], iosBuild: 123, repeats: true, late: true, alarms: true, alerts: true, ...extra })
  return { calls: out.calls, does: out.actions.map(action => action.updates || [action.event.date, action.event.time, action.event.endTime]), asks: out.proposed_actions.length, says: out.reply }
}

test('termina antes o después: cambia cuándo termina, y no cuándo empieza', async () => {
  for (const [message, durationMinutes, endTime] of [['la natación termina una hora después', 120, '7:00 PM'], ['que la natación termine media hora antes', 30, '5:30 PM'], ['la natación va a terminar hora y media más tarde', 150, '7:30 PM'], ['la natación acaba 15 minutos más temprano', 45, '5:45 PM'], ['alarga la natación tres cuartos de hora', 105, '6:45 PM']]) {
    // La IA a veces repite la hora en que empieza.
    for (const time of [null, '17:00']) { const { calls, does } = await say(message, cambia('nat', { durationMinutes, time })); assert.deepEqual([calls, does], [1, [{ endTime }]], message) }
  }
  assert.deepEqual((await say('la cena termina una hora después', cambia('cena', { durationMinutes: 210 }))).does, [{ endTime: '12:30 AM' }])
  assert.deepEqual((await say('mañana salgo una hora antes del trabajo', cambia('trabajo', { durationMinutes: 480 }))).does, [{ endTime: '5:00 PM' }])
  // Sin «termina», corre la actividad entera.
  assert.deepEqual((await say('la natación es una hora más tarde', cambia('nat', { time: '18:00' }))).does, [{ time: '6:00 PM' }])
  assert.deepEqual((await say('mueve la natación una hora después, termina la reunión tarde', cambia('nat', { time: '18:00' }))).does, [{ time: '6:00 PM' }])
})

test('empieza a otra hora y termina a la misma', async () => {
  for (const message of ['la natación empieza media hora antes y termina a la misma hora', 'la natación parte media hora antes pero termina igual', 'la natación termina a la misma hora pero empieza media hora antes'])
    assert.deepEqual((await say(message, cambia('nat', { time: '16:30', durationMinutes: 90 }))).does, [{ time: '4:30 PM', endTime: '6:00 PM' }], message)
})

test('con dos horas en la frase, la que sigue a «hasta», «termina» o «salgo» es el término', async () => {
  for (const [message, id, time, durationMinutes, updates] of [
    ['pasa la natación a las 6 hasta las 8', 'nat', '18:00', 120, { time: '6:00 PM', endTime: '8:00 PM' }],
    ['mañana entro al trabajo a las 10 y salgo a las 7', 'trabajo', '10:00', 540, { time: '10:00 AM', endTime: '7:00 PM' }],
    ['mañana salgo del trabajo a las 5 y entro a las 8', 'trabajo', '08:00', 540, { time: '8:00 AM', endTime: '5:00 PM' }],
    ['mañana en el trabajo entro a las 9 y termino a las 7', 'trabajo', '09:00', 600, { endTime: '7:00 PM' }],
    ['pasa la cena a las 10 hasta las 12', 'cena', '22:00', 120, { time: '10:00 PM', endTime: '12:00 AM' }]]) assert.deepEqual((await say(message, cambia(id, { time, durationMinutes }))).does, [updates], message)
  // El «termina» es de otra cosa.
  assert.deepEqual((await say('como el trabajo termina una hora después, pasa el yoga a las 8', cambia('yoga', { time: '20:00' }))).does, [{ time: '8:00 PM' }])
  // Aunque la IA no diga cuánto dura.
  assert.deepEqual((await say('pasa la natación a las 6 hasta las 8', cambia('nat', { time: '18:00' }))).does, [{ time: '6:00 PM', endTime: '8:00 PM' }])
})

test('otro día y cuánto dura, en la misma frase', async () => {
  for (const [message, durationMinutes, endTime] of [['pasa la natación para mañana por dos horas', 120, '7:00 PM'], ['pasa la natación para mañana, dura 45', 45, '5:45 PM'], ['mueve la natación para mañana durante hora y media', 90, '6:30 PM'], ['pasa la natación para mañana hasta las 7', 120, '7:00 PM']])
    assert.deepEqual((await say(message, cambia('nat', { dateISO: MANANA, durationMinutes }))).does, [{ date: MANANA, endTime }], message)
  // Un aviso no es lo que dura.
  assert.deepEqual((await say('avísame hora y media antes de la natación', cambia('nat', { reminderOffsetMinutes: 90 }))).does, [{ reminderOffsets: [90] }])
})

test('dos actividades que terminan a otra hora', async () => {
  const first = { ...cambia('nat', { durationMinutes: 120 }), sourceText: 'la natación termina a las 7' }, second = { ...cambia('yoga', { durationMinutes: 120 }), sourceText: 'el yoga a las 9' }
  assert.deepEqual((await say('la natación termina a las 7 y el yoga a las 9', [first, second])).does, [{ endTime: '7:00 PM' }, { endTime: '9:00 PM' }])
})

test('«hora y media», «tres cuartos de hora» y «un par de horas» también son una cantidad', async () => {
  for (const [words, minutes, time, endTime] of [['hora y media', 90, '16:30', '7:30 PM'], ['tres cuartos de hora', 45, '15:45', '6:45 PM'], ['un par de horas', 120, '17:00', '8:00 PM'], ['hora y cuarto', 75, '16:15', '7:15 PM']]) {
    assert.equal(relativeTimeEvidence(`en ${words} tengo dentista`)?.minutes, minutes, words)
    const soon = await say(`recuérdame en ${words} tomar la vitamina`, { type: 'create_reminder', title: 'Tomar la vitamina', dateISO: HOY, time, durationMinutes: 0 }); assert.deepEqual([soon.calls, soon.does[0]?.[0], soon.does.length], [1, HOY, 1], words)
    assert.deepEqual((await say(`agenda pilates el jueves a las 6 por ${words}`, nueva({ durationMinutes: minutes }))).does, [[JUEVES, '6:00 PM', endTime]], words)
  }
  assert.deepEqual((await say('agenda pilates el jueves a las 6, dura 45', nueva({ durationMinutes: 45 }))).does, [[JUEVES, '6:00 PM', '6:45 PM']])
  assert.deepEqual((await say('mañana salgo del trabajo a las 6 y entro a las 9', { type: 'create_event', title: 'Trabajo', dateISO: MANANA, time: '09:00', durationMinutes: 540 }, { events: [] })).does, [[MANANA, '9:00 AM', '6:00 PM']])
})

test('«¿hasta qué hora?» y «¿cuánto quieres que dure?»: lo contestado es el término, o el total', async () => {
  const after = (request, question) => ({ history: [['user', request], ['assistant', question]].map(([role, content], i) => ({ role, content, at: clientNow - (2 - i) * 20000 })), discussedEventIds: ['nat'] })
  for (const [request, question, answer, durationMinutes, endTime] of [
    ['alarga la natación', '¿Hasta qué hora?', 'a las 7', 120, '7:00 PM'], ['alarga la natación', '¿Hasta qué hora?', '7 y media', 150, '7:30 PM'], ['alarga la natación', '¿A qué hora termina?', 'como a las 7', 120, '7:00 PM'],
    // En total, y no de más.
    ['alarga la natación', '¿Cuánto quieres que dure?', 'dos horas', 120, '7:00 PM'], ['alarga la natación', '¿Cuánto quieres que dure?', 'hora y media', 90, '6:30 PM'], ['acorta la natación', '¿Cuánto va a durar?', '45', 45, '5:45 PM'],
    // De más.
    ['alarga la natación', '¿Cuánto más?', '45', 105, '6:45 PM'], ['alarga la natación', '¿Cuánto la alargo?', 'media hora', 90, '6:30 PM']])
    assert.deepEqual((await say(answer, cambia('nat', { durationMinutes }), after(request, question))).does, [{ endTime }], `${question} → ${answer}`)
  for (const [question, answer, durationMinutes, endTime] of [['¿Hasta qué hora?', 'a las 8', 120, '8:00 PM'], ['¿A qué hora termina?', '7 y media', 90, '7:30 PM'], ['¿Cuánto dura?', 'unos 45', 45, '6:45 PM'], ['¿Cuánto quieres que dure?', 'como hora y media', 90, '7:30 PM']])
    assert.deepEqual((await say(answer, nueva({ durationMinutes }), { ...after('agenda pilates el jueves a las 6', question), events: [], discussedEventIds: [] })).does, [[JUEVES, '6:00 PM', endTime]], `${question} → ${answer}`)
  // Si la hora era para avisar, o para salir, sigue siendo cuándo empieza.
  for (const [request, question] of [['recuérdame comprar pan cuando termine la clase', '¿A qué hora termina la clase?'], ['anota mi vuelo del jueves', '¿A qué hora sale el vuelo?']])
    assert.deepEqual((await say('a las 7', { type: 'create_reminder', title: /pan/.test(request) ? 'Comprar pan' : 'Vuelo', dateISO: JUEVES, time: '19:00', durationMinutes: 0 }, { ...after(request, question), events: [], discussedEventIds: [] })).does.map(([date, time]) => [date, time]), [[JUEVES, '7:00 PM']], question)
})

test('qué se lee en cada frase', () => {
  for (const [text, minutes] of [['termina una hora después', 60], ['no, termina una hora después', 60], ['que acabe media hora más temprano', -30], ['termina una hora después de la cena', null], ['cuando termine el yoga, una hora después', null], ['no termina una hora después', null], ['empieza a las 6 y termina una hora después', null]]) assert.equal(endShift(text), minutes, text)
  for (const [text, minutes] of [['termina una hora después', null], ['cuando termine el yoga, córrela una hora', 60], ['se atrasó hora y media', 90]]) assert.equal(shiftMinutes(text), minutes, text)
  for (const [text, lengths] of [['por hora y media', [90]], ['dura 45', [45]], ['dura 2', [120]], ['en dos horas', []], ['avísame una hora antes', []], ['a la misma hora y media hora antes', []]]) assert.deepEqual(lengthsSaid(text), lengths, text)
})
