// Justo después de un «Listo», lo que se dice solo se entiende con eso: «el yoga también», «no, era el yoga», «no, déjala como estaba»,
// «el dentista a la misma hora», «y el agua». Focus contestaba «No me quedó claro qué quieres que anote» o «¿Qué le cambio: el día, la hora
// o cuánto dura?», y con «Eliminar: Natación» en pantalla, «no, el yoga» dejaba las dos para borrar.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { sameFor, undoes, wrongOne } from '../api/_lib/afterSaved.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), HOY = '2026-12-29', MANANA = '2026-12-30', JUEVES = '2026-12-31', VIERNES = '2027-01-01', SABADO = '2027-01-02'
const event = (id, title, date, time, rest = {}) => ({ id, title, date, time, section: 'focus', ...rest }), task = (id, label, date = null, rest = {}) => ({ id, label, date, done: false, priority: 'Media', ...rest })
const agenda = [event('nat', 'Natación', HOY, '5:00 PM'), event('yoga', 'Yoga', HOY, '7:00 PM'), event('cena', 'Cena con Pía', SABADO, '9:00 PM'), event('ana', 'Reunión con Ana', MANANA, '3:00 PM', { endTime: '4:00 PM' }), event('den', 'Dentista', '2027-01-05', '11:00 AM')], lista = [task('informe', 'Terminar el informe', MANANA), task('pan', 'Comprar pan', HOY)]
const cambia = (id, rest) => ({ type: 'edit_event', targetEventId: id, title: '', durationMinutes: 0, ...rest }), borra = id => ({ type: 'delete_event', targetEventId: id, title: '' }), hecha = (id, done = true) => ({ type: 'complete_task', targetTaskId: id, done, title: '' }), tarea = (id, rest) => ({ type: 'edit_task', targetTaskId: id, title: '', ...rest })
const nueva = (title, rest = {}) => ({ type: 'create_task', title, ...rest }), aviso = (title, dateISO, time) => ({ type: 'create_reminder', title, dateISO, time, durationMinutes: 0, category: 'otro', alert: 'notification' })
/** Pidió, Focus lo dejó, y ahora dice algo más. `now`: cómo quedó la agenda. */
async function then([asked, receipt, now = {}], message, actions, { mode = 'chat_with_action', open = null, ...extra } = {}) {
  const events = agenda.map(item => now[item.id] ? { ...item, ...now[item.id] } : item).filter(item => now[item.id] !== null), tasks = lista.map(item => now[item.id] ? { ...item, ...now[item.id] } : item)
  const out = await ask(message, wirePlan(actions.map(action => wireAction({ sourceText: message, ...action })), { mode, userConfirmationText: 'Listo.' }), { clientNow, events: [...events, ...now.more || []], tasks, repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 123, decidesAndMore: true, history: [['user', asked], ['assistant', receipt]].map(([role, content], i) => ({ role, content, at: clientNow - (2 - i) * 40000 })), ...(open || {}), ...extra })
  const clean = list => list.map(({ actionId, ...action }) => action)
  return { calls: out.calls, does: clean(out.actions), asks: clean(out.proposed_actions), says: [out.reply, out.follow_up_question].filter(Boolean).join(' '), out }
}
const alJueves = ['pasa la natación al jueves', 'Actualicé «Natación»: el jueves 31 a las 17:00 (antes, hoy a las 17:00).', { nat: { date: JUEVES } }], aLasSeis = ['pasa la natación a las 6', 'Actualicé «Natación»: hoy a las 18:00 (antes, hoy a las 17:00).', { nat: { time: '6:00 PM' } }], hecho = ['ya hice el informe', 'Completé «Terminar el informe».', { informe: { done: true } }]

test('«el yoga también» es el mismo pedido, para el yoga', async () => {
  for (const say of ['el yoga también', 'y el yoga también', 'lo mismo con el yoga', 'haz lo mismo con el yoga', 'también el yoga', 'el yoga igual', 'ah, y el yoga también porfa']) {
    const { calls, does } = await then(alJueves, say, [cambia('yoga', { dateISO: JUEVES })])
    assert.deepEqual([calls, does], [1, [{ type: 'edit_event', id: 'yoga', updates: { date: JUEVES } }]], say)
  }
  const saved = async (before, say, action) => { const { calls, does } = await then(before, say, [action].flat()); assert.equal(calls, 1, say); return does.map(({ id, updates, done }) => [id, updates || done]) }
  assert.deepEqual(await saved(['atrasa la natación media hora', 'Actualicé «Natación»: hoy a las 17:30 (antes, hoy a las 17:00).', { nat: { time: '5:30 PM' } }], 'el yoga también', cambia('yoga', { time: '19:30' })), [['yoga', { time: '7:30 PM' }]])
  assert.deepEqual(await saved(['avísame media hora antes de la natación', 'Actualicé «Natación».', { nat: { reminderOffsets: [30] } }], 'lo mismo para la cena', cambia('cena', { reminderOffsetMinutes: 30 })), [['cena', { reminderOffsets: [30] }]])
  assert.deepEqual(await saved(hecho, 'y el pan', hecha('pan')), [['pan', true]])
  assert.deepEqual(await saved(alJueves, 'el yoga y la reunión con Ana también', [cambia('yoga', { dateISO: JUEVES }), cambia('ana', { dateISO: JUEVES })]), [['yoga', { date: JUEVES }], ['ana', { date: JUEVES }]])
  // «Y el yoga», a secas, también puede ser una pregunta: se muestra antes de guardar.
  const bare = await then(alJueves, 'y el yoga', [cambia('yoga', { dateISO: JUEVES })]); assert.deepEqual([bare.calls, bare.does.length, bare.asks.length], [1, 0, 1])
})

test('«no, era el yoga»: cambia esa, y la otra vuelve a como estaba', async () => {
  for (const say of ['no, el yoga', 'no, era el yoga', 'perdón, me refería al yoga', 'era el yoga', 'no la natación, el yoga', 'el yoga, no la natación', 'mejor el yoga', 'te dije el yoga', 'el yoga, perdón', 'no muevas la natación, mueve el yoga', 'no, el yoga de hoy']) {
    const { calls, does } = await then(alJueves, say, [cambia('yoga', { dateISO: JUEVES })])
    assert.deepEqual([calls, does], [1, [{ type: 'edit_event', id: 'yoga', updates: { date: JUEVES } }, { type: 'edit_event', id: 'nat', updates: { date: HOY, time: '5:00 PM' } }]], say)
  }
  assert.deepEqual((await then(hecho, 'no, el pan', [hecha('pan')])).does, [{ type: 'complete_task', id: 'pan', done: true }, { type: 'complete_task', id: 'informe', done: false }])
  // Lo que se borró no vuelve solo: se dice, y el yoga se confirma antes de borrarlo.
  const gone = await then(['cancela la natación', 'Eliminé «Natación».', { nat: null }], 'no, era el yoga', [borra('yoga')]); assert.deepEqual([gone.does, gone.asks], [[], [{ type: 'delete_event', id: 'yoga' }]]); assert.match(gone.says, /«Natación» ya no está guardado\. Dime qué día y a qué hora era, y lo anoto de nuevo\./)
  // Del aviso no se sabe cómo estaba: se dice.
  assert.match((await then(['avísame media hora antes de la natación', 'Actualicé «Natación».', { nat: { reminderOffsets: [30] } }], 'no, del yoga', [cambia('yoga', { reminderOffsetMinutes: 30 })])).says, /En «Natación» sigue ese cambio\./)
  // «No, el viernes», «no, a las 8»: corrigen la misma, y no nombran otra.
  for (const say of ['no, el viernes', 'no, a las 8', 'no, la natación', 'no puedo ir a yoga', 'no quiero yoga', 'no, el yoga es a las 7', 'no, ya hice el yoga', 'no, el de mañana']) assert.equal(wrongOne(say, [{ role: 'user', content: alJueves[0] }, { role: 'assistant', content: alJueves[1] }], agenda, { todayISO: HOY }), null, say)
})

test('«no, déjala como estaba», «deshaz eso»: vuelve al día y a la hora que dice el recibo', async () => {
  for (const say of ['no, déjala como estaba', 'deshaz eso', 'mejor no', 'devuélvela a como estaba', 'no, no la muevas', 'me arrepentí', 'cancela ese cambio', 'no, sigue igual'])
    // Diga lo que diga la IA: aquí no trajo nada, y antes preguntaba qué cambiarle.
    for (const plan of [[cambia('nat', { dateISO: HOY })], []]) assert.deepEqual((await then(['pasa la natación al jueves a las 6', 'Actualicé «Natación»: el jueves 31 a las 18:00 (antes, hoy a las 17:00).', { nat: { date: JUEVES, time: '6:00 PM' } }], say, plan, plan.length ? {} : { mode: 'chat_only' })).does, [{ type: 'edit_event', id: 'nat', updates: { date: HOY, time: '5:00 PM' } }], say)
  assert.deepEqual((await then(['pasa el informe al viernes', 'Actualicé «Terminar el informe»: el viernes 1 (antes, sin fecha).', { informe: { date: VIERNES } }], 'mejor no', [])).does, [{ type: 'edit_task', id: 'informe', updates: { date: null } }])
  for (const say of ['no, todavía no', 'deshaz eso', 'desmárcala', 'me equivoqué, no la he hecho', 'déjala pendiente']) assert.deepEqual((await then(hecho, say, [hecha('informe', false)])).does, [{ type: 'complete_task', id: 'informe', done: false }], say)
  // Lo que acaba de crear se borra, y borrar siempre pide confirmar.
  for (const say of ['deshaz eso', 'mejor no', 'no lo agendes', 'bórralo']) { const { does, asks } = await then(['agenda pilates el jueves a las 7', 'Listo, «Pilates» quedó el jueves 31 a las 19:00.', { more: [event('pil', 'Pilates', JUEVES, '7:00 PM')] }], say, [borra('pil')]); assert.deepEqual([does, asks], [[], [{ type: 'delete_event', id: 'pil' }]], say) }
  assert.match((await then(['avísame media hora antes de la natación', 'Actualicé «Natación».', {}], 'deshaz eso', [])).says, /^No sé cómo estaba «Natación» antes de ese cambio\. Dime qué le dejo y lo cambio\./)
  // «Entendido.» sin hacer nada, y «vuelve atrás» devolvía la hora y no el día.
  const seis = ['pasa la natación al jueves a las 6', 'Actualicé «Natación»: el jueves 31 a las 18:00 (antes, hoy a las 17:00).', { nat: { date: JUEVES, time: '6:00 PM' } }], antes = [{ type: 'edit_event', id: 'nat', updates: { date: HOY, time: '5:00 PM' } }]
  for (const say of ['noo, déjala como estaba', 'espera, no, déjala como estaba', 'vuelve atrás', 'cambié de opinión', 'quiero que vuelva a como estaba', '¿puedes deshacerlo?', '¿me la dejas como estaba?', 'olvídalo', 'al final no', 'undo']) assert.deepEqual((await then(seis, say, [], { mode: 'chat_only' })).does, antes, say)
  // Con otras palabras, si la IA trajo justo lo que el recibo dice que había.
  assert.deepEqual((await then(seis, 'uy, eso quedaba mejor en su lugar', [cambia('nat', { dateISO: HOY, time: '17:00' })])).does, antes)
  // «No te pedí eso»: lo devuelve, y pregunta qué quería.
  const wrong = await then(seis, 'no te pedí eso', []); assert.deepEqual(wrong.does, antes); assert.match(wrong.says, /¿Qué querías cambiar\?$/)
  // Lo borrado no se sabe cómo era: se dice.
  const gone = await then(['cancela la natación', 'Eliminé «Natación».', { nat: null }], 'mejor no', [], { mode: 'chat_only' })
  assert.deepEqual([gone.does, gone.asks, gone.says], [[], [], '«Natación» ya no está guardado. Dime qué día y a qué hora era, y lo anoto de nuevo.'])
  const history = [{ role: 'user', content: alJueves[0] }, { role: 'assistant', content: alJueves[1] }], events = agenda.map(item => item.id === 'nat' ? { ...item, date: JUEVES } : item)
  for (const say of ['deja el yoga como estaba', 'no, mejor a las 5', 'no la pases al jueves sino al viernes', '¿mejor no?', 'todavía no']) assert.equal(undoes(say, history, events, { todayISO: HOY }), null, say)
})

test('dos que se llaman igual: «no, la otra», «el del viernes también»', async () => {
  const dos = { events: [event('a', 'Ensayo', HOY, '8:00 PM'), event('b', 'Ensayo', VIERNES, '6:00 PM'), event('yoga', 'Yoga', HOY, '7:00 PM')] }, alas8 = ['pasa el ensayo a las 8', 'Actualicé «Ensayo»: hoy a las 20:00 (antes, hoy a las 18:00).']
  for (const say of ['no, la otra', 'no, el del viernes', 'no el de hoy, el del viernes', 'era el ensayo del viernes']) assert.deepEqual((await then(alas8, say, [cambia('b', { time: '20:00' })], dos)).does.map(({ id, updates }) => [id, updates]), [['b', { time: '8:00 PM' }], ['a', { date: HOY, time: '6:00 PM' }]], say)
  for (const say of ['el otro también', 'el del viernes también', 'los dos']) assert.deepEqual((await then(alas8, say, [cambia('b', { time: '20:00' })], dos)).does.map(({ id, updates }) => [id, updates]), [['b', { time: '8:00 PM' }]], say)
  assert.deepEqual((await then(alas8, 'déjalo como estaba', [], { ...dos, mode: 'chat_only' })).does, [{ type: 'edit_event', id: 'a', updates: { date: HOY, time: '6:00 PM' } }])
  const con = { events: [event('a', 'Reunión con Ana', JUEVES, '10:00 AM'), event('b', 'Reunión con Leo', MANANA, '5:00 PM')] }, jueves = ['pasa la reunión al jueves', 'Actualicé «Reunión con Ana»: el jueves 31 a las 10:00 (antes, mañana a las 10:00).']
  for (const say of ['no, la otra', 'no, la de Leo', 'no, con Leo', 'era la de las 5', 'no la de Ana, la de Leo']) assert.deepEqual((await then(jueves, say, [cambia('b', { dateISO: JUEVES })], con)).does.map(({ id, updates }) => [id, updates.date]), [['b', JUEVES], ['a', MANANA]], say)
  // Con la de borrar en pantalla, sumaba una y perdía la otra.
  const id = '11111111-1111-4111-8111-111111111111', open = { pendingReview: { id, originalRequest: 'cancela la reunión con Ana', actionLabels: ['Eliminar: Reunión con Ana · 31 dic · 10:00'] } }, card = ['cancela la reunión con Ana', 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.']
  for (const [say, want] of [['no, la otra', ['b']], ['no, la de Leo', ['b']], ['la otra también', ['a', 'b']], ['las dos', ['a', 'b']]]) { const { asks, out } = await then(card, say, [borra('b')], { ...con, mode: 'proposal', open }); assert.deepEqual([asks.map(action => action.id).sort(), out.replacesProposalId], [want, id], say) }
  // Con tres, «la otra» no dice cuál.
  const tres = [...dos.events, event('c', 'Ensayo', SABADO, '6:00 PM')], history = alas8.map((content, i) => ({ role: i ? 'assistant' : 'user', content }))
  assert.equal(wrongOne('no, la otra', history, tres, { todayISO: HOY }), null); assert.equal(sameFor('la otra también', history, tres, { context: { todayISO: HOY } }), null)
  // Era para esa, y a otra hora.
  for (const [say, id, time, want] of [['no, el del viernes a las 9', 'b', '21:00', '9:00 PM'], ['no, el yoga a las 9', 'yoga', '21:00', '9:00 PM']]) assert.deepEqual((await then(alas8, say, [cambia(id, { time })], dos)).does.map(({ id, updates }) => [id, updates.time]), [[id, want], ['a', '6:00 PM']], say)
  for (const say of ['no, el viernes', 'no, a las 5', 'no, el viernes a las 9', 'la de las 5 es a las 6']) assert.equal(wrongOne(say, history, dos.events, { todayISO: HOY }), null, say)
})

test('varias cosas en un recibo: todas, una sí y otra no', async () => {
  const dos = ['pasa la natación y el yoga al jueves', 'Listo. Hice 2 cambios.\n• Actualicé «Natación»: el jueves 31 a las 17:00 (antes, hoy a las 17:00)\n• Actualicé «Yoga»: el jueves 31 a las 19:00 (antes, hoy a las 19:00)', { nat: { date: JUEVES }, yoga: { date: JUEVES } }], nat = ['nat', { date: HOY, time: '5:00 PM' }], yoga = ['yoga', { date: HOY, time: '7:00 PM' }]
  for (const [say, want] of [['deshaz eso', [nat, yoga]], ['déjalos como estaban', [nat, yoga]], ['el yoga no', [yoga]], ['menos el yoga', [yoga]], ['deja el yoga como estaba', [yoga]], ['no, el yoga déjalo como estaba', [yoga]], ['solo la natación', [yoga]], ['el segundo no', [yoga]]])
    assert.deepEqual((await then(dos, say, [], { mode: 'chat_only' })).does.map(({ id, updates }) => [id, updates]), want, say)
  // Lo recién creado se muestra antes de borrarlo, y solo lo que nombra.
  const nuevos = ['mañana pilates a las 5 y guitarra a las 7', 'Listo. Te dejé 2 eventos para mañana.\n• Pilates — 17:00\n• Guitarra — 19:00', { more: [event('pil', 'Pilates', MANANA, '5:00 PM'), event('gui', 'Guitarra', MANANA, '7:00 PM')] }]
  for (const [say, want] of [['mejor no', ['pil', 'gui']], ['bórralos', ['pil', 'gui']], ['la guitarra no', ['gui']], ['solo pilates', ['gui']]]) { const { does, asks } = await then(nuevos, say, []); assert.deepEqual([does, asks.map(({ type, id }) => [type, id])], [[], want.map(id => ['delete_event', id])], say) }
  // Una serie nueva sale entera.
  const serie = ['guitarra los martes a las 6', 'Listo. Te dejé «Guitarra» todos los martes a las 18:00, hasta que me digas que pare.', { more: ['2027-01-05', '2027-01-12', '2027-01-19'].map((date, i) => event('g' + i, 'Guitarra', date, '6:00 PM')) }]
  assert.deepEqual((await then(serie, 'mejor no', [])).asks, [{ type: 'delete_event', id: 'g0', scope: 'series' }])
  // Una tarea que no tenía hora la pierde de nuevo.
  assert.deepEqual((await then(['el informe hoy a las 6', 'Actualicé «Terminar el informe»: hoy a las 18:00 (antes, mañana).', { informe: { date: HOY, time: '18:00' } }], 'déjalo como estaba', [])).does, [{ type: 'edit_task', id: 'informe', updates: { date: MANANA, time: null } }])
})

test('el hilo sigue: después de contestar, de «aplícala» o de otro «también»', async () => {
  const talk = (...list) => ({ history: list.map((content, i) => ({ role: i % 2 ? 'assistant' : 'user', content, at: clientNow - (list.length - i) * 40000 })) }), jueves = { nat: { date: JUEVES } }
  const says = async (list, now, say, plan) => (await then(['', '', now], say, plan, talk(...list)))
  assert.deepEqual((await says(['pasa la natación', '¿Para qué día la paso?', 'al jueves', alJueves[1]], jueves, 'el yoga también', [cambia('yoga', { dateISO: JUEVES })])).does.map(({ id, updates }) => [id, updates]), [['yoga', { date: JUEVES }]])
  const card = await says(['cancela la natación', 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.', 'aplícala', 'Eliminé «Natación».'], { nat: null }, 'el yoga también', [borra('yoga')]); assert.deepEqual([card.calls, card.asks], [1, [{ type: 'delete_event', id: 'yoga' }]])
  const ambas = { nat: { date: JUEVES }, yoga: { date: JUEVES } }, cadena = [alJueves[0], alJueves[1], 'el yoga también', 'Actualicé «Yoga»: el jueves 31 a las 19:00 (antes, hoy a las 19:00).']
  assert.deepEqual((await says(cadena, ambas, 'déjalos como estaban', [])).does.map(action => action.id), ['nat', 'yoga']); assert.deepEqual((await says(cadena, ambas, 'déjalo como estaba', [])).does.map(action => action.id), ['yoga'])
  // Movió la natación al jueves: «el yoga también, pero a las 8» es el jueves. Quedaba hoy.
  for (const say of ['el yoga también, pero a las 8', 'el yoga también a las 8']) { const { calls, does } = await then(alJueves, say, [cambia('yoga', { dateISO: JUEVES, time: '20:00' })]); assert.deepEqual([calls, does[0].updates.date, does[0].updates.time], [1, JUEVES, '8:00 PM'], say) }
  // «No te pedí eso» → «¿Qué querías cambiar?» → «el yoga»: el mismo pedido de antes.
  for (const say of ['el yoga', 'que pasaras el yoga', 'era el yoga']) { const { calls, does } = await says([alJueves[0], alJueves[1], 'no te pedí eso', '¿Qué querías cambiar?'], {}, say, [cambia('yoga', { dateISO: JUEVES })]); assert.deepEqual([calls, does.map(({ id, updates }) => [id, updates])], [1, [['yoga', { date: JUEVES }]]], say) }
})

test('después de tocar «Deshacer» en la app, nada se da por borrado ni se deshace dos veces', async () => {
  const boton = (asked, receipt) => ({ history: [['user', asked], ['assistant', receipt], ['assistant', 'Listo, lo dejé como estaba.']].map(([role, content], i) => ({ role, content, at: clientNow - (3 - i) * 8000 })) }), said = out => [out.reply, out.follow_up_question].filter(Boolean).join(' ')
  const borro = boton('borra la natación', 'Eliminé «Natación».'), listo = boton('ya terminé el informe', 'Completé «Terminar el informe».')
  // Decía que «Natación» ya no estaba guardada, y sí estaba.
  let { does, asks, out } = await then(['', '', {}], 'no, el yoga', [borra('yoga')], borro); assert.deepEqual([does, asks.map(action => action.id)], [[], ['yoga']]); assert.doesNotMatch(said(out), /Natación/)
  ;({ does, asks, out } = await then(['', '', {}], 'deshaz eso', [], borro)); assert.deepEqual([does, asks], [[], []]); assert.equal(out.reply, '«Natación» ya está como antes.')
  ;({ does, asks, out } = await then(['', '', {}], 'todavía no', [], listo)); assert.deepEqual([does, asks], [[], []]); assert.equal(out.reply, '«Terminar el informe» ya está como antes.')
  ;({ does, asks } = await then(['', '', {}], 'no, el pan', [hecha('pan')], listo)); assert.deepEqual([[...does, ...asks].map(({ id, done }) => [id, done])], [[['pan', true]]])
})

test('una frase normal después de un «Listo» no deshace nada', async () => {
  const pilates = ['agenda pilates mañana a las 6', 'Listo, «Pilates» quedó mañana a las 18:00.', { more: [event('pil', 'Pilates', MANANA, '6:00 PM')] }]
  // Se leía «no era pilates, era el pan», y borraba lo recién creado.
  for (const say of ['mejor compro el pan mañana', 'no, compro el pan mañana', 'mejor el pan mañana']) for (const before of [pilates, hecho, alJueves]) { const { does, asks } = await then(before, say, [tarea('pan', { dateISO: MANANA })]); assert.deepEqual([...does, ...asks].map(action => [action.type, action.id]), [['edit_task', 'pan']], say) }
  for (const say of ['nada, gracias', 'no, gracias', 'no importa', 'déjalo así', 'todavía no llego', 'no he comido', 'el yoga estuvo rico', 'no quiero ir al yoga', 'mañana no puedo', 'solo eso', 'como siempre']) for (const before of [pilates, hecho, alJueves]) { const { does, asks } = await then(before, say, [], { mode: 'chat_only' }); assert.deepEqual([does, asks], [[], []], say) }
  // Si Focus escribió por su cuenta un rato después, «mejor no» ya no habla del recibo.
  const late = [{ role: 'user', content: alJueves[0], at: 0 }, { role: 'assistant', content: alJueves[1], at: 5000 }, { role: 'assistant', content: 'Mañana tienes dentista a las 11:00.', at: 3600000 }]
  assert.equal(undoes('mejor no', late, agenda, { todayISO: HOY }), null); assert.ok(undoes('mejor no', late.slice(0, 2), agenda.map(item => item.id === 'nat' ? { ...item, date: JUEVES } : item), { todayISO: HOY }))
})

test('la misma hora, el mismo día y otra nueva igual', async () => {
  for (const say of ['el dentista a la misma hora', 'y pasa el dentista a esa misma hora']) assert.deepEqual([(await then(aLasSeis, say, [cambia('den', { time: '18:00' })])).calls, (await then(aLasSeis, say, [cambia('den', { time: '18:00' })])).does[0]?.updates], [1, { time: '6:00 PM' }], say)
  for (const say of ['pasa el yoga para ese día', 'el yoga el mismo día']) assert.deepEqual((await then(alJueves, say, [cambia('yoga', { dateISO: JUEVES })])).does.map(action => action.updates), [{ date: JUEVES }], say)
  assert.deepEqual((await then(alJueves, 'el informe para ese mismo día', [tarea('informe', { dateISO: JUEVES })])).does.map(action => action.updates), [{ date: JUEVES }])
  // «Y el agua», después de «recuérdame mañana a las 9 pagar la luz»: la hora ya la dijo.
  const luz = ['recuérdame mañana a las 9 pagar la luz', 'Listo, «Pagar la luz» quedó mañana a las 09:00.', { more: [event('luz', 'Pagar la luz', MANANA, '9:00 AM', { reminder: true })] }]
  for (const say of ['y el agua', 'el agua también', 'lo mismo con el agua']) { const { calls, does } = await then(luz, say, [aviso('Pagar el agua', MANANA, '09:00')]); assert.deepEqual([calls, does.map(({ event }) => [event.title, event.date, event.time])], [1, [['Pagar el agua', MANANA, '9:00 AM']]], say) }
  for (const say of ['leche también', 'y leche', 'súmale leche']) { const { calls, does } = await then(['anota comprar pan', 'Tarea «Comprar pan» agregada.'], say, [nueva('Comprar leche')]); assert.deepEqual([calls, does.map(({ task }) => task.label)], [1, ['Comprar leche']], say) }
})

test('y además pide otra cosa: cada parte por su lado', async () => {
  const own = (action, sourceText) => ({ ...action, sourceText })
  for (const [say, first, second] of [['el yoga también y anota llamar al banco', 'el yoga también', 'anota llamar al banco'], ['anota llamar al banco, y el yoga también', 'el yoga también', 'anota llamar al banco']]) {
    const { calls, does } = await then(alJueves, say, [own(cambia('yoga', { dateISO: JUEVES }), first), own(nueva('Llamar al banco'), second)])
    assert.deepEqual([calls, does.map(action => action.id || action.task.label).sort()], [1, ['Llamar al banco', 'yoga']], say)
  }
  const { does } = await then(alJueves, 'no, déjala como estaba. y recuérdame mañana a las 5 llamar a Leo', [own(aviso('Llamar a Leo', MANANA, '17:00'), 'recuérdame mañana a las 5 llamar a Leo')])
  assert.deepEqual(does.map(action => action.id ? [action.id, action.updates.date] : [action.event.title, action.event.time]), [['nat', HOY], ['Llamar a Leo', '5:00 PM']])
  // «Era el yoga, y la natación es en Valdivia»: vuelve a su día y además lleva el lugar.
  const both = await then(alJueves, 'era el yoga, y la natación es en Valdivia', [own(cambia('yoga', { dateISO: JUEVES }), 'era el yoga'), own(cambia('nat', { place: 'Valdivia' }), 'la natación es en Valdivia')])
  assert.deepEqual(both.does.map(({ id, updates }) => [id, updates.date, updates.location]), [['yoga', JUEVES, undefined], ['nat', HOY, 'Valdivia']])
})

test('con la propuesta en pantalla, «no, el yoga» la cambia y «el yoga también» la suma', async () => {
  const id = '11111111-1111-4111-8111-111111111111', receipt = 'Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.', card = (originalRequest, ...actionLabels) => ({ pendingReview: { id, originalRequest, actionLabels } }), cancela = ['cancela la natación', receipt]
  const natacion = card(cancela[0], 'Eliminar: Natación · 29 dic · 17:00')
  // Quedaban las dos para borrar.
  for (const say of ['no, el yoga', 'era el yoga', 'no la natación, el yoga']) { const { calls, asks, out, says } = await then(cancela, say, [borra('yoga')], { mode: 'proposal', open: natacion }); assert.deepEqual([calls, asks, out.replacesProposalId], [1, [{ type: 'delete_event', id: 'yoga' }], id], say); assert.match(says, /«Natación» queda como está\./) }
  for (const say of ['el yoga también', 'lo mismo con el yoga', 'y el yoga']) for (const plan of [[borra('yoga')], [borra('nat'), borra('yoga')]]) { const { calls, asks, out } = await then(cancela, say, plan, { mode: 'proposal', open: natacion }); assert.deepEqual([calls, asks.map(action => action.id).sort(), out.replacesProposalId], [1, ['nat', 'yoga'], id], say) }
  // De varias, solo cambia la que nombra.
  const dos = await then(['cancela la natación y la cena', receipt], 'no la natación, el yoga', [borra('yoga')], { mode: 'proposal', open: card('cancela la natación y la cena', 'Eliminar: Natación · 29 dic · 17:00', 'Eliminar: Cena con Pía · 2 ene · 21:00') })
  assert.deepEqual(dos.asks.map(action => action.id).sort(), ['cena', 'yoga'])
  assert.equal((await then(cancela, 'ya no', [], { mode: 'proposal_discard', open: natacion })).out.proposalDecision?.decision, 'discard')
})

test('solo cuenta si lo anterior dejó algo hecho, y si no dice nada más', () => {
  const talk = (...list) => list.map((content, i) => ({ role: i % 2 ? 'assistant' : 'user', content, at: i * 40000 })), reads = (say, ...list) => sameFor(say, talk(...list), agenda)?.text || null
  assert.equal(reads('el yoga también', alJueves[0], alJueves[1]), 'pasa Yoga al jueves')
  assert.equal(reads('y la cena también', alJueves[0], alJueves[1], 'el yoga también', 'Actualicé «Yoga»: el jueves 31 a las 19:00 (antes, hoy a las 19:00).'), 'pasa Cena con Pía al jueves')
  assert.equal(reads('el yoga también', 'pasa la natación de hoy al jueves', alJueves[1]), 'pasa Yoga al jueves')
  for (const say of ['el yoga a las 8 también', 'el yoga déjalo igual', 'el yoga igual que antes', 'también mañana', 'la natación también', 'y qué más tengo', '¿y el yoga?', 'igual']) assert.equal(reads(say, alJueves[0], alJueves[1]), null, say)
  assert.equal(reads('el yoga también', '¿qué tengo hoy?', 'Hoy tienes natación a las 17:00 y yoga a las 19:00.'), null); assert.equal(reads('el yoga también', 'pasa la natación al jueves', '¿A qué hora la dejo?'), null)
})
