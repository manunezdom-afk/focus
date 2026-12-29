// Algo que se repite y termina, vuelve o cambia de días a mitad de una conversación. La IA había entendido casi siempre, y el
// servidor botaba el cambio o proponía borrar la serie entera. Los planes son los que devolvió la IA; todo es inventado.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { unsaidEnd } from '../api/_lib/repeats.js'

const HOY = '2026-12-28', clientNow = Date.parse('2026-12-28T17:05:00-03:00') // lunes
const plus = days => new Date(Date.parse(`${HOY}T12:00:00Z`) + days * 864e5).toISOString().slice(0, 10)
const said = lines => lines.map(([role, content], index) => ({ role, content, at: clientNow - (lines.length - index) * 40000 }))
const talk = (message, plan, { events = [], history = [], ...extra } = {}) => ask(message, plan, { clientNow, events, tasks: [], history: said(history), repeats: true, late: true, ...extra })
const days = list => Array.from({ length: 70 }, (_, index) => plus(index)).filter(date => list.includes(new Date(`${date}T12:00:00Z`).getUTCDay()))
const series = (id, title, time, list, repeats, extra = {}) => days(list).slice(0, 14).map((date, index) => ({ id: `${id}${index}`, title, date, time, repeats, ...extra }))
const change = (type, targetEventId, sourceText, rest = {}) => wireAction({ type, title: '', targetEventId, sourceText, category: 'otro', ...rest })
const all = out => [...out.actions, ...out.proposed_actions]
const seen = out => all(out).map(({ type, id, updates, scope, recurrence, until }) => [type, id, updates || {}, scope, recurrence?.weekdays?.join('') || '', until || ''])
const mondays = series('lun', 'Clase de pintura', '7:00 PM', [1], 'todos los lunes').slice(1), receipt = [['user', 'pon clase de pintura todos los lunes a las 7 de la tarde'], ['assistant', 'Listo. «Clase de pintura» todos los lunes a las 19:00, hasta que me digas que pare.']]

test('«era solo enero y febrero, después que no siga» le pone fin a la serie', async () => {
  const message = 'Pero era solo enero y febrero po, después de febrero que no siga. cómo quedó?', first = mondays[0].id, want = [['edit_event', first, {}, 'series', '', '2027-02-28']]
  // Como cambio, como borrado, o contestando que ya quedó así sin cambiar nada.
  for (const actions of [[change('edit_event', first, 'era solo enero y febrero po, después de febrero que no siga')], [change('delete_event', first, 'después de febrero que no siga')], []]) {
    const out = await talk(message, wirePlan(actions, { userConfirmationText: 'Quedó los lunes a las 19:00 durante enero y febrero; después de febrero no continúa.' }), { events: mondays, history: receipt })
    assert.deepEqual(seen(out), want); assert.equal(out.actions.length, 1); assert.equal(out.calls, 1)
  }
})

test('cuándo un mensaje le pone fin a lo que venían hablando', () => {
  const history = said(receipt), ends = (text, events = mondays, past = history) => !!unsaidEnd(text, { events, history: past }, HOY)
  for (const text of ['después de febrero que no siga', 'en verdad es solo hasta marzo', 'hasta el 22 de febrero nomás', 'era solo enero y febrero']) assert.equal(ends(text), true, text)
  for (const text of ['¿la clase de pintura es solo hasta febrero?', 'después de febrero me voy de viaje', 'solo en febrero tengo vacaciones', 'no me avises de la clase hasta febrero', 'solo los martes', 'en febrero solo voy a las 8']) assert.equal(ends(text), false, text)
  // Sin saber de cuál habla, o si ya termina ese día, no se toca nada.
  assert.equal(ends('era solo enero y febrero', mondays, []), false)
  assert.equal(ends('después de febrero que no siga', mondays.map(event => ({ ...event, until: '2027-02-28' }))), false)
  const both = [...mondays, ...series('rie', 'Regar las plantas', '8:00 PM', [1], 'todos los lunes')]
  assert.equal(ends('después de febrero que no siga', both, [...history, { role: 'assistant', content: 'Los lunes tienes «Clase de pintura» y «Regar las plantas».', at: clientNow - 1000 }]), false)
})

test('«repón la clase hasta el 22 de febrero», y la clase seguía: es la misma, con su final', async () => {
  const message = 'No po, era solo pa enero y febrero, repón la clase los lunes a las 7 hasta el 22 de febrero nomás y después que pare'
  const out = await talk(message, wirePlan([wireAction({ type: 'create_event', title: 'Clase de pintura', dateISO: '2027-01-04', time: '19:00', sourceText: 'repón la clase los lunes a las 7 hasta el 22 de febrero nomás' })]), { events: mondays, history: [...receipt, ['assistant', 'Eliminé «Clase de pintura».']] })
  assert.deepEqual(seen(out), [['edit_event', mondays[0].id, {}, 'series', '', '2027-02-22']])
  // Sin la clase en la agenda sí se crea.
  const fresh = await talk(message, wirePlan([wireAction({ type: 'create_event', title: 'Clase de pintura', dateISO: '2027-01-04', time: '19:00', sourceText: 'repón la clase los lunes a las 7 hasta el 22 de febrero nomás' })]), { events: [], history: receipt })
  assert.deepEqual(all(fresh).map(action => [action.type, action.event.title, action.recurrence.until]), [['add_recurring_event', 'Clase de pintura', '2027-02-22']])
})

test('«solo los lunes desde el 5, borra las de martes y jueves» cambia los días desde esa fecha y conserva las de antes', async () => {
  const events = series('mj', 'Clase de pintura', '7:00 PM', [2, 4], 'los martes y jueves', { endTime: '8:30 PM' }), message = 'solo los lunes desde el 5, borra las de martes y jueves y deja las de febrero igual a las 19'
  const history = [['user', 'quiero cambiar las clases de pintura de enero, desde el 5 que queden los lunes en vez de martes y jueves'], ['assistant', '¿Quieres que las clases de pintura queden solo los lunes desde el 5 de enero?']]
  const fifth = events.find(event => event.date === '2027-01-05').id, made = wireAction({ type: 'create_event', title: 'Clase de pintura', dateISO: '2027-01-11', time: '19:00', sourceText: 'solo los lunes desde el 5' })
  for (const actions of [[change('delete_event', events[0].id, 'borra las de martes y jueves'), made], [change('delete_event', events[0].id, 'borra las de martes y jueves')]]) {
    const out = await talk(message, wirePlan(actions), { events, history })
    assert.deepEqual(seen(out), [['edit_event', fifth, { date: '2027-01-05' }, 'series', '1', '']])
    // El recibo de la app decía los días viejos: aquí se dice cómo queda, antes de aplicarlo.
    assert.equal(out.follow_up_question, 'Desde el martes 5 de enero, «Clase de pintura» queda todos los lunes a las 19:00; las de antes siguen igual.')
  }
})
