// Contestar lo que Focus preguntó, o aceptar lo que ofreció, y en el mismo mensaje completar o pedir otra cosa: cada parte queda como si viniera sola.
import test from 'node:test'
import assert from 'node:assert/strict'
import { acceptedAsk, yesWith } from '../api/_lib/yesAsk.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { ask, asUsual } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), context = buildDateContext(clientNow, 'America/Santiago'), HOY = '2026-12-29', MAN = '2026-12-30', JUE = '2026-12-31', VIE = '2027-01-01', SAB = '2027-01-02', DOM = '2027-01-03'
const events = [{ id: 'den', title: 'Dentista', date: '2027-01-05', time: '11:00 AM', section: 'focus' }, { id: 'ana', title: 'Reunión con Ana', date: MAN, time: '3:00 PM', endTime: '4:00 PM', section: 'focus' }, { id: 'cen', title: 'Cena con Pía', date: SAB, time: '8:30 PM', section: 'evening' }, { id: 'yog', title: 'Yoga', date: HOY, time: '7:00 PM', section: 'evening' }]
const tasks = [{ id: 'pan', label: 'Comprar pan', date: HOY, done: false, priority: 'Media' }, { id: 'inf', label: 'Mandar el informe', date: JUE, done: false, priority: 'Media' }]
const event = (id, rest) => ({ type: 'edit_event', targetEventId: id, title: '', ...rest }), task = (id, rest) => ({ type: 'edit_task', targetTaskId: id, title: '', ...rest }), done = id => ({ type: 'complete_task', targetTaskId: id, title: '', done: true }), drop = id => ({ type: 'delete_event', targetEventId: id, title: '' })
const make = (title, dateISO, time, rest = {}) => ({ type: 'create_event', title, dateISO, time, durationMinutes: 0, category: 'otro', ...rest }), remind = (title, dateISO, time, rest = {}) => make(title, dateISO, time, { type: 'create_reminder', alert: 'notification', ...rest }), todo = (title, dateISO = null) => ({ type: 'create_task', title, dateISO })
const said = lines => lines.filter(([, content]) => content).map(([role, content], index, all) => ({ role, content, at: clientNow - (all.length - index) * 40_000 }))
const send = (message, plan, history = [], build = 122) => ask(message, wirePlan(plan.map(wireAction), { userConfirmationText: 'Listo.' }), { clientNow, events, tasks, history, repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: build })
const plain = out => [...out.actions, ...out.proposed_actions].map(({ actionId, ...rest }) => JSON.stringify(asUsual(rest))).sort()

const others = [
  ['la reunión con Ana es el jueves', event('ana', { dateISO: JUE })], ['me cambiaron la reunión con Ana, ahora es a las 5', event('ana', { time: '17:00' })], ['avísame una hora antes de la cena con Pía', event('cen', { reminderOffsetMinutes: 60 })], ['cancela la cena con Pía', drop('cen')],
  ['ya compré el pan', done('pan')], ['lo del pan pásalo a mañana', task('pan', { dateISO: MAN })], ['tengo que pagar la luz el viernes', todo('Pagar la luz', VIE)], ['pon en mis tareas llamar al banco', todo('Llamar al banco')],
  ['recuérdame a las 6 llamar a mi hermana', remind('Llamar a mi hermana', HOY, '18:00')], ['el domingo almuerzo con Leo a la 1 y media', make('Almuerzo con Leo', DOM, '13:30')], ['taller el 9 de 10 a 13', make('Taller', '2027-01-09', '10:00', { durationMinutes: 180 })],
]
const answers = [
  ['recuérdame llamar a mi tía', '¿A qué hora quieres que te avise?', 'a las 5', remind('Llamar a mi tía', HOY, '17:00')], ['mañana tengo ensayo', '¿A qué hora es?', 'a las 7', make('Ensayo', MAN, '19:00')], ['reunión el jueves', '¿A qué hora es?', 'a las 3 con Fran', make('Reunión con Fran', JUE, '15:00')],
  ['tengo una cita el viernes', '¿A qué hora?', 'a las 5, es con el oculista', make('Oculista', VIE, '17:00')], ['mueve el yoga', '¿Para cuándo?', 'el jueves a las 8', event('yog', { dateISO: JUE, time: '20:00' })], ['cancela lo de hoy', '¿Qué cosa cancelo?', 'el yoga', drop('yog')],
  ['¿me ayudas a organizar el sábado?', '¿Qué tienes que hacer ese día?', 'ir al súper a las 11', make('Ir al súper', SAB, '11:00')], ['quiero ir a natación', '¿Te lo agendo mañana a las 19:00?', 'sí', make('Natación', MAN, '19:00')],
  ['mañana tengo que salir a las 7', '¿Te pongo una alarma a las 6:15?', 'dale', remind('Despertar', MAN, '06:15', { alert: 'alarm' })], ['ese día no puedo ir al dentista', 'El miércoles 6 lo tienes libre. ¿Te lo paso al miércoles 6 a las 11:00?', 'sí porfa', event('den', { dateISO: '2027-01-06', time: '11:00' })],
  [null, 'Mañana tienes «Reunión con Ana» a las 15:00. ¿Te aviso una hora antes?', 'ya', event('ana', { reminderOffsetMinutes: 60 })],
]
const itemOf = action => action.targetEventId || action.targetTaskId || action.title

test('la respuesta y lo otro que pide quedan como cada cosa por separado', async () => {
  const alone = await Promise.all(others.map(([message, action]) => send(message, [{ ...action, sourceText: message }])))
  let turn = 0
  for (const [before, asked, answer, action] of answers) {
    const history = said([['user', before], ['assistant', asked]]), first = await send(answer, [{ ...action, sourceText: answer }], history)
    assert.deepEqual([first.calls, plain(first).length], [1, 1], `${asked} → ${answer}`)
    for (const [index, [other, change]] of others.entries()) {
      if (itemOf(action) === itemOf(change)) continue
      const message = `${answer}${[' y ', ', ', '. ', ', y también ', '\n'][turn++ % 5]}${other}`
      for (const whole of [false, true]) {
        const out = await send(message, [{ ...action, sourceText: whole ? message : answer }, { ...change, sourceText: whole ? message : other }], history), confirms = first.proposed_actions.length || alone[index].proposed_actions.length
        assert.deepEqual([out.calls, plain(out), out.proposed_actions.length > 0], [1, [...plain(first), ...plain(alone[index])].sort(), confirms > 0], `${asked} → ${message}${whole ? ' · con la frase entera' : ''}`)
      }
    }
  }
})

test('«No, gracias», y lo que pide después no se queda con lo que Focus ofrecía', async () => {
  for (const [before, asked] of answers.slice(-4)) for (const refuses of ['no, gracias. ', 'ahora no, ', 'no, pero ']) for (const [other, change] of others) {
    const history = said([['user', before], ['assistant', asked]]), message = `${refuses}${other}`, alone = await send(other, [{ ...change, sourceText: other }]), out = await send(message, [{ ...change, sourceText: message }], history)
    assert.deepEqual([out.calls, plain(out), out.proposed_actions.length], [1, plain(alone), alone.proposed_actions.length], `${asked} → ${message}`)
  }
})

test('un sí con un detalle se guarda a la primera, con lo que ofrecía y lo que cambió', async () => {
  const show = out => [...out.actions, ...out.proposed_actions].map(({ id, event: made, updates, recurrence }) => [id || made.title, (made || updates).date, (made || updates).time, (made || updates).endTime, (made || updates).reminderOffsets, recurrence && 'se repite'].filter(Boolean).join(' '))
  const swim = [['user', 'quiero ir a natación'], ['assistant', '¿Te lo agendo mañana a las 19:00?']], notice = [['assistant', 'Mañana tienes «Reunión con Ana» a las 15:00. ¿Te aviso una hora antes?']], alarm = [['user', 'mañana tengo que salir a las 7'], ['assistant', '¿Te pongo una alarma a las 6:15?']], block = [['assistant', 'Hoy tienes la tarde libre. ¿Te aparto una hora a las 17:00 para el informe?']]
  for (const [history, message, action, want] of [
    [swim, 'sí, y avísame una hora antes', make('Natación', MAN, '19:00', { reminderOffsetMinutes: 60 }), `Natación ${MAN} 7:00 PM 60`], [swim, 'sí, pero a las 8', make('Natación', MAN, '20:00'), `Natación ${MAN} 8:00 PM`], [swim, 'sí, mejor el jueves', make('Natación', JUE, '19:00'), `Natación ${JUE} 7:00 PM`],
    [swim, 'sí, que dure una hora', make('Natación', MAN, '19:00', { durationMinutes: 60 }), `Natación ${MAN} 7:00 PM 8:00 PM`], [swim, 'sí, con Leo', make('Natación con Leo', MAN, '19:00'), `Natación con Leo ${MAN} 7:00 PM`], [swim, 'dale, en la piscina municipal', make('Natación', MAN, '19:00', { place: 'La piscina municipal' }), `Natación ${MAN} 7:00 PM`],
    [swim, 'ya, todos los miércoles', make('Natación', MAN, '19:00'), `Natación ${MAN} 7:00 PM se repite`], [notice, 'mejor media hora antes', event('ana', { reminderOffsetMinutes: 30 }), 'ana 30'], [alarm, 'sí, pero a las 6 y media', remind('Despertar', MAN, '06:30', { alert: 'alarm' }), `Despertar ${MAN} 6:30 AM 0`], [block, 'sí, pero dos horas', make('Informe', HOY, '17:00', { durationMinutes: 120 }), `Informe ${HOY} 5:00 PM 7:00 PM`],
  ]) for (const quote of [message, acceptedAsk(message, said(history), { events, tasks }, context).message]) {
    const out = await send(message, [{ ...action, sourceText: quote }], said(history))
    assert.deepEqual([out.calls, out.mode, show(out)], [1, 'chat_with_action', [want]], `${message} · ${quote}`)
  }
  // La app hasta la 121 guarda el término solo si lo dice ese mensaje: antes de perderlo, se confirma.
  const old = await send('sí', [{ ...make('Informe', HOY, '17:00', { durationMinutes: 60 }), sourceText: 'sí' }], said(block), 119)
  assert.deepEqual([old.mode, old.proposed_actions.map(({ event: made }) => made.endTime)], ['proposal', ['6:00 PM']])
})

test('solo es un detalle lo que dice cuándo, cuánto, con qué aviso, con quién o dónde', () => {
  const asks = (offer, message, before = 'quiero ir a natación') => acceptedAsk(message, said([['user', before], ['assistant', offer]]), { events, tasks }, context)?.message
  for (const [message, want] of [['sí, a las 8 y avísame media hora antes', 'sí. Agenda eso mañana a las 8 y avísame media hora antes.'], ['ya, el jueves a las 5', 'ya. Agenda eso el jueves a las 5.'], ['sí, de 5 a 6', 'sí. Agenda eso mañana de 5 a 6.'], ['sí, con Ana y Leo', 'sí. Agenda eso mañana a las 19:00 con Ana y Leo.'], ['no, mejor el viernes a las 6', 'Agenda eso el viernes a las 6.'], ['sí, y el viernes también', 'sí. Agenda eso mañana a las 19:00 y el viernes también.'], ['sí, por una hora', 'sí. Agenda eso mañana a las 19:00 por una hora.']])
    assert.equal(asks('¿Te lo agendo mañana a las 19:00?', message), want, message)
  assert.equal(asks('¿Quieres que lo quite de tu agenda?', 'sí', 'hoy no voy a ir a yoga'), 'sí. Quita «Yoga» de tu agenda.')
  assert.equal(asks('El miércoles 6 lo tienes libre. ¿Te lo paso al miércoles 6 a las 11:00?', 'dale, pásalo', 'ese día no puedo ir al dentista'), 'dale, pásalo. Pasa «Dentista» al miércoles 6 a las 11:00.')
  for (const other of ['sí, pero no sé a qué hora', 'ya, después lo veo', 'sí, y recuérdame comprar pan', 'bueno, déjame pensarlo', 'sí, ya lo hice', 'sí, ¿a qué hora es?', 'mejor no', 'sí, en un rato', 'mejor otro día', 'sí, gracias por acordarte', 'sí, y la reunión con Ana es el jueves', 'sí, y pon en mis tareas llamar al banco', 'sí, en la tarde', 'sí, más tarde', 'sí, el otro jueves', 'sí, para dos', 'sí, la semana que viene', 'sí, en dos horas', 'bueno, más o menos a esa hora']) assert.equal(yesWith(other), null, other)
  // «Mejor una hora antes» a «¿te lo agendo a las 19:00?» es a las 18:00, y no con un aviso; y a «¿lo quito?» no se sabe qué es.
  assert.equal(asks('¿Te lo agendo mañana a las 19:00?', 'mejor una hora antes'), undefined)
  assert.equal(asks('¿Quieres que lo quite de tu agenda?', 'sí, y avísame una hora antes', 'hoy no voy a ir a yoga'), undefined)
  const long = `sí, ${'a las 8 y '.repeat(2000)}`, started = performance.now()
  yesWith(long); asks('¿Te lo agendo mañana a las 19:00?', `sí, ${'con Leo y '.repeat(8)}`)
  assert.ok(performance.now() - started < 500)
})
