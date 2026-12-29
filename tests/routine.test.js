// Rutinas: los días que quedan fuera («todos los días menos los domingos»), armar varias cosas de una vez, cambiar la que ya está
// guardada y el mes que no va. Los planes son los que devolvió la IA; las personas y sus horarios son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { endSaid, exceptions, repeatSaid, startSaid } from '../api/_lib/repeats.js'
import { monthOff } from '../api/_lib/routine.js'

const HOY = '2026-12-29', MIE = '2026-12-30', JUE = '2026-12-31', VIE = '2027-01-01', LUN = '2027-01-04' // hoy es martes
const clientNow = Date.parse(`${HOY}T10:30:00-03:00`), context = { todayISO: HOY, tomorrow: MIE, currentTime24: '10:30' }
const talk = (message, actions, { events = [], history = [], text = 'De acuerdo.', mode, ...extra } = {}) => ask(message, wirePlan(actions, { userConfirmationText: text, mode: mode || (actions.length ? 'chat_with_action' : 'chat_only') }),
  { clientNow, events, tasks: [], repeats: true, history: history.map(([role, content], index) => ({ role, content, at: clientNow - (history.length - index) * 40000 })), ...extra })
const act = (type, sourceText, rest = {}) => wireAction({ type, title: '', targetEventId: null, targetTaskId: null, sourceText, ...rest })
/** Una serie como la manda la app: sus próximas fechas, cada una con la regla escrita. */
const series = (id, title, from, time, repeats, falls, rest = {}) => {
  const list = []
  for (let index = 0; list.length < 10; index++) { const date = new Date(Date.parse(`${from}T12:00:00Z`) + index * 864e5); if (falls(date.getUTCDay(), index)) list.push({ id: `${id}${list.length + 1}`, title, date: date.toISOString().slice(0, 10), time, repeats, ...rest }) }
  return list
}
const on = (...days) => day => days.includes(day), daily = () => true, everyOther = (_, index) => index % 2 === 0
const all = out => [...out.actions, ...out.proposed_actions], told = out => [out.reply, out.follow_up_question].filter(Boolean).join(' ')
const week = rule => !rule ? '' : rule.weekdays ? ` [${rule.weekdays}]` : ` [${rule.pattern}${rule.interval ? ` ${rule.interval}` : ''}]`
/** Lo que cambia, en una línea por cosa: «edit y1 9:00 AM solo [6] →2027-03-31». */
const did = out => all(out).map(({ type, id, event, updates = {}, weekdays, recurrence, until, scope }) => type === 'delete_event' ? `borra ${id}`
  : type === 'edit_event' ? `${id}${updates.date ? ` ${updates.date}` : ''}${updates.time ? ` ${updates.time}` : ''}${weekdays ? ` solo [${weekdays}]` : ''}${week(recurrence)}${until ? ` →${until}` : ''}${scope === 'series' ? '' : ' (una fecha)'}`
    : `${event?.title} ${event?.date} ${event?.time}${week(recurrence)}${recurrence?.until ? ` →${recurrence.until}` : ''}`)
const saved = names => [['user', 'quiero una rutina'], ['assistant', `Listo. Hice ${names.length} cambios.\n${names.map(name => `• «${name}» queda así`).join('\n')}`]]

const yoga = series('y', 'Yoga', MIE, '7:00 AM', 'de lunes a sábado', on(1, 2, 3, 4, 5, 6)), pilates = series('p', 'Pilates', JUE, '8:00 PM', 'los martes y jueves', on(2, 4))
const wake = series('d', 'Despertar', VIE, '7:00 AM', 'de lunes a viernes', on(1, 2, 3, 4, 5), { alarm: true, reminderOffsets: [0] }), english = series('i', 'Inglés', '2027-01-05', '6:00 PM', 'los martes y jueves', on(2, 4))
const guitar = series('g', 'Guitarra', VIE, '7:00 PM', 'día por medio', everyOther), read = series('l', 'Leer', VIE, '10:30 PM', 'todos los días', daily)
const vitamin = [...series('m', 'Tomar la vitamina', MIE, '9:00 AM', 'todos los días', daily), ...series('n', 'Tomar la vitamina', HOY, '9:00 PM', 'todos los días', daily)], garden = series('r', 'Regar el jardín', MIE, '7:30 PM', 'día por medio', everyOther)
const school = series('c', 'Colegio de los niños', '2027-03-01', '8:00 AM', 'de lunes a viernes', on(1, 2, 3, 4, 5)), swim = series('w', 'Natación de los niños', '2027-03-02', '5:00 PM', 'los martes y jueves', on(2, 4))
const robots = series('t', 'Taller de robótica', '2027-03-03', '4:00 PM', 'todos los miércoles', on(3), { endTime: '6:00 PM' })
const january = [...wake, ...english, ...guitar, ...read], kids = [...school, ...swim, ...robots]
const ofJanuary = saved(['Despertar', 'Inglés', 'Guitarra', 'Leer']), ofKids = saved(['Colegio de los niños', 'Natación de los niños', 'Taller de robótica'])

test('«menos», «excepto», «pero no» y «los domingos no» dejan esos días fuera', () => {
  for (const [text, want] of [['leer todos los días excepto lunes y jueves', '0,2,3,5,6'], ['yoga todos los días menos los domingos', '1,2,3,4,5,6'], ['regar las plantas de lunes a viernes a las 8 pero no los miércoles', '1,2,4,5'], ['la vitamina todos los días a las 9, los domingos no', '1,2,3,4,5,6'],
    ['todos los días menos los fines de semana', 'weekdays'], ['día por medio sin martes ni jueves', '1,3,5'], ['día por medio, pero nunca los domingos', '1,3,5'], ['los lunes y miércoles pero no los viernes', '1,3'],
    // Aquí no se saca nada: corrigen cuántas veces es, o hablan de una fecha.
    ['leer todas las noches, no los lunes nomás', 'daily'], ['guitarra es día por medio, no todos los lunes', 'days 2'], ['todos los días menos el lunes 4', 'daily'], ['yoga los martes y jueves', '2,4']]) {
    const rule = repeatSaid(text, MIE, { plain: true }); assert.equal(rule?.weekdays?.join() || [rule?.pattern, rule?.interval].filter(Boolean).join(' '), want, text)
  }
  // «El jueves no tengo inglés» es de este jueves; «no olvides que los lunes…» no quita nada.
  assert.deepEqual(exceptions('el jueves no tengo ingles').always, []); assert.deepEqual(exceptions('el jardin no lo riegues los domingos').always, [0]); assert.deepEqual(exceptions('no olvides que los lunes hay ensayo').days, [])
})

test('y así queda guardado: antes se guardaban justo los días que no eran', async () => {
  for (const [text, title, time, want] of [['ponme leer a las 10 de la noche todos los días excepto lunes y jueves', 'Leer', '22:00', '[0,2,3,5,6]'], ['yoga a las 7 de la mañana todos los días menos los domingos', 'Yoga', '07:00', '[1,2,3,4,5,6]'], ['recuérdame regar las plantas de lunes a viernes a las 8 de la mañana pero no los miércoles', 'Regar las plantas', '08:00', '[1,2,4,5]']]) {
    const out = await talk(text, [act('create_event', text, { title, dateISO: MIE, time })]), [line] = did(out)
    assert.equal(all(out).length, 1, text); assert.ok(line.endsWith(want), `${text}: ${line}`)
  }
})

test('desde cuándo y hasta cuándo, dicho como se dice', () => {
  assert.equal(startSaid('que parta el lunes 4 y solo por enero', HOY), LUN); assert.equal(startSaid('empezar un hábito por 21 días', HOY), null)
  for (const [text, want] of [['por 21 días', '2027-01-20'], ['leer todas las noches de enero', '2027-01-31'], ['solo por enero', '2027-01-31'], ['que en febrero no siga', '2027-01-31']]) assert.equal(endSaid(text, '2026-12-31', HOY)?.until, want, text)
})

test('varias cosas de una vez: cada una con sus días, su hora y su final', async () => {
  const text = 'yoga todos los días menos domingo a las 7, el sábado a las 9, pilates martes y jueves a las 8 de la noche hasta marzo y llamar a mi abuela los domingos a las 6 de la tarde'
  const out = await talk(text, [act('create_event', text, { title: 'Yoga', dateISO: MIE, time: '07:00' }), act('create_event', text, { title: 'Yoga', dateISO: '2027-01-02', time: '09:00' }), act('create_event', text, { title: 'Pilates', dateISO: JUE, time: '20:00' }), act('create_event', text, { title: 'Llamar a mi abuela', dateISO: '2027-01-03', time: '18:00' })])
  assert.equal(out.mode, 'chat_with_action') // Todas las horas las dijo: se guarda.
  assert.deepEqual(did(out).sort(), [`Llamar a mi abuela 2027-01-03 6:00 PM [0]`, 'Pilates 2026-12-29 8:00 PM [2,4] →2027-03-31', 'Yoga 2026-12-30 7:00 AM [weekdays]', 'Yoga 2027-01-02 9:00 AM [6]'])
})

const changes = [ // [mensaje, agenda, lo que escribió la IA, lo que cambia, historia]
  ['el yoga de los sábados déjalo a las 9 y que pilates termine en marzo', [...yoga, ...pilates], [], ['y4 9:00 AM solo [6]', 'p1 →2027-03-31']],
  ['los viernes me despierto a las 8 y leer pásalo a las 11 de la noche', january, [], ['d1 8:00 AM solo [5]', 'l1 11:00 PM'], ofJanuary],
  ['la guitarra que no caiga martes ni jueves, y solo hasta fin de enero', january, [], ['g1 [1,3,5] →2027-01-31'], ofJanuary],
  ['El jardín no lo riegues los domingos y la vitamina de la noche déjala a las 22', [...vitamin, ...garden], [], ['n1 10:00 PM', 'r1 [1,3,5]']],
  ['quita el riego de los domingos, que quede día por medio nomás', garden, [], ['r1 [1,3,5]']],
  ['la vitamina de la noche cámbiala a las 9 y media', [...vitamin, ...garden], [], ['n1 9:30 PM']],
  ['cambia todas las sesiones de portugués a las 18:00', [...series('a', 'Estudiar portugués', MIE, '7:00 PM', 'los miércoles y viernes', on(3, 5)), ...series('b', 'Estudiar portugués', '2027-01-03', '10:00 AM', 'todos los domingos', on(0))], [], ['a1 6:00 PM', 'b1 6:00 PM']],
  ['deja solo natación los lunes a las 5 hasta el 30 de junio', kids, [], ['w1 [1] →2027-06-30'], ofKids],
  ['colegio, robótica y dejar natación solo los lunes a las 5 hasta el 30 de junio', kids, [], ['c1 →2027-06-30', 'w1 [1] →2027-06-30', 't1 →2027-06-30'], ofKids],
  // La IA la escribía otra vez, además de cambiarla.
  ['el yoga de los sábados déjalo a las 9 y pilates solo hasta marzo', [...yoga, ...pilates], [['create_event', { title: 'Yoga', dateISO: '2027-01-02', time: '09:00' }]], ['y4 9:00 AM solo [6]', 'p1 →2027-03-31']],
  ['yoga déjalo solo de lunes a viernes y borra el de mañana', yoga, [['delete_event', { targetEventId: 'y1' }]], ['y1 [weekdays]', 'borra y1']]
]
test('cambiar una rutina guardada cambia eso, y lo demás sigue como estaba', async () => {
  for (const [text, events, wrote, want, history = []] of changes) {
    const out = await talk(text, wrote.map(([type, rest]) => act(type, text, rest)), { events, history })
    assert.deepEqual(did(out).sort(), [...want].sort(), text); assert.equal(out.calls, 1, text)
  }
})

test('«que parta el lunes 4»: salen las fechas de antes, y se muestra antes de aplicarlo', async () => {
  const out = await talk('oye, el viernes 1 no debería estar, que la rutina parta el lunes 4 nomás', [], { events: january, history: ofJanuary })
  assert.equal(out.mode, 'proposal'); assert.match(told(out), /la rutina parte el lunes 4 y salen las fechas de antes/)
  assert.deepEqual(did(out).sort(), ['borra d1', 'borra g1', 'borra g2', 'borra l1', 'borra l2', 'borra l3', 'g3 2027-01-04 [days 2]'])
})

test('una fecha no es la rutina: «el lunes que viene», «la del martes», «la de mañana»', async () => {
  const trash = series('b', 'Sacar la basura', HOY, '8:00 PM', 'los martes y viernes', on(2, 5)), plants = series('q', 'Regar las plantas', LUN, '6:00 PM', 'todos los lunes', on(1))
  for (const text of ['el lunes que viene regar las plantas a las 7 mejor', 'cambia la basura del martes a las 8 y media', 'me gusta el yoga los lunes a las 7', 'yoga todos los días me tiene cansada']) assert.deepEqual(did(await talk(text, [], { events: [...trash, ...plants, ...yoga] })), [], text)
  const text = 'cambia la basura del martes a las 8 y media'
  assert.deepEqual(did(await talk(text, [act('edit_event', text, { targetEventId: 'b1', time: '20:30' })], { events: [...trash, ...plants] })), ['b1 8:30 PM (una fecha)'])
})

test('lo que ya está así se dice, y no pregunta a cuál se refiere', async () => {
  const out = await talk('la vitamina déjala todos los días a las 9 de la noche, por favor', [], { events: vitamin })
  assert.deepEqual(all(out), []); assert.doesNotMatch(told(out), /A cuál te refieres/); assert.equal(out.calls, 1)
})

test('un cambio de la rutina sin aplicar, y ahora otro: van juntos en la misma propuesta', async () => {
  const first = 'que la rutina parta el lunes 4 y los viernes despiértame a las 8', labels = ['Eliminar: Despertar · 1 ene · 07:00', 'Eliminar: Guitarra · 1 ene · 19:00', 'Eliminar: Guitarra · 3 ene · 19:00', 'Editar Guitarra: día por medio · todas las que vienen', 'Eliminar: Leer · 1 ene · 22:30', 'Eliminar: Leer · 2 ene · 22:30', 'Eliminar: Leer · 3 ene · 22:30', 'Editar Despertar: inicio 8:00 AM · las de los viernes']
  const out = await talk('y la guitarra que quede lunes, miércoles y viernes', [], { events: january, pendingReview: { id: 'uno', originalRequest: first, actionLabels: labels }, history: [...ofJanuary, ['user', first], ['assistant', 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.']] })
  assert.equal(out.mode, 'proposal'); assert.equal(out.replacesProposalId, 'uno')
  assert.deepEqual(did(out).sort(), ['borra d1', 'borra g1', 'borra g2', 'borra l1', 'borra l2', 'borra l3', 'd6 8:00 AM solo [5]', 'g3 2027-01-04 [1,3,5]'].sort())
  // Con algo más en la tarjeta, no se pierde callado.
  const more = await talk('y la guitarra que quede lunes, miércoles y viernes', [], { events: january, pendingReview: { id: 'dos', originalRequest: 'agenda dentista el jueves a las 5 y que la rutina parta el lunes 4', actionLabels: [`Crear: Dentista · ${JUE} · 5:00 PM`, ...labels] }, history: ofJanuary })
  assert.ok(!all(more).length || did(more).some(line => /Dentista/.test(line)))
})

test('un mes que no va: se dice que todavía no se puede, se ofrece el último día y no se borra nada', async () => {
  for (const text of ['en julio no hay colegio', 'en julio los niños están de vacaciones, así que pausa el colegio', 'elimina julio del colegio de los niños', 'saca la natación en julio', 'el colegio que no vaya en julio']) {
    const off = monthOff(text, kids, context); assert.equal(off?.last, '2027-06-30', text); assert.match(off.text, /^Focus todavía no puede saltarse un mes.*¿Dejo .* hasta el 30 de junio\?$/, text)
  }
  for (const text of ['no he pagado el colegio de julio', 'no sé si en julio siga con natación', 'el colegio termina en julio', 'el 5 de julio no hay colegio', 'desde julio la natación a las 6', 'en julio tengo vacaciones, agéndame el vuelo el 5', '¿qué tengo en julio?']) assert.equal(monthOff(text, kids, context), null, text)
  // Solo lo que nombró, aunque «los niños» esté en varios nombres.
  assert.deepEqual(monthOff('la hora de natación está bien, elimina julio completo del colegio y del taller de robótica', kids, context).series.map(item => item.title), ['Colegio de los niños', 'Taller de robótica'])
  const text = 'en julio no hay colegio', out = await talk(text, [act('delete_event', text, { targetEventId: 'c1' })], { events: kids })
  assert.deepEqual(all(out), []); assert.match(told(out), /¿Dejo «Colegio de los niños» hasta el 30 de junio\?/)
})

test('y con un «sí» queda hecho', async () => {
  const request = 'en julio no hay colegio ni natación', offer = monthOff(request, kids, context).text, history = [['user', request], ['assistant', offer]]
  for (const text of ['sí', 'dale', 'ya po', 'sí, hazlo', 'sí, déjalos hasta el 30 de junio']) assert.deepEqual(did(await talk(text, [], { events: kids, history })).sort(), ['c1 →2027-06-30', 'w1 →2027-06-30'], text)
  assert.deepEqual(did(await talk('no, déjalos como están', [], { events: kids, history })), [])
})
