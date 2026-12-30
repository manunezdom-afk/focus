// Focus pregunta «¿cuál?» y la persona contesta con pocas palabras: «el yoga, gracias», «la segunda», «las dos», «la de las 3».
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { chosenFrom, offeredIn } from '../api/_lib/chosen.js'
import { withoutCourtesy } from '../api/_lib/courtesy.js'
import { hasExplicitEditIntent } from '../api/_lib/calendarIntent.js'
import { whichEventQuestion } from '../api/_lib/novaPlanGuards.js'

const clientNow = Date.parse('2026-12-29T10:30:00-03:00'), HOY = '2026-12-29', MANANA = '2026-12-30', JUEVES = '2026-12-31', VIERNES = '2027-01-01', LUNES = '2027-01-04'
const event = (id, title, date, time, rest = {}) => ({ id, title, date, time, section: 'focus', ...rest })
const events = [event('yoga', 'Yoga', HOY, '7:00 PM'), event('natacion', 'Natación', HOY, '5:00 PM'), event('ana', 'Reunión con Ana', MANANA, '3:00 PM', { endTime: '4:00 PM' }), event('cena', 'Cena con Pía', VIERNES, '9:00 PM')]
const tasks = [{ id: 'pan', label: 'Comprar pan', date: HOY, done: false, priority: 'Media' }, { id: 'informe', label: 'Terminar el informe', date: null, done: false, priority: 'Media' }]
const borra = id => ({ type: 'delete_event', targetEventId: id, title: '' }), cambia = (id, rest) => ({ type: 'edit_event', targetEventId: id, title: '', ...rest }), hecha = id => ({ type: 'complete_task', targetTaskId: id, done: true, title: '' }), tarea = (id, rest) => ({ type: 'edit_task', targetTaskId: id, title: '', ...rest })
/** Pidió, Focus preguntó y contestó: lo que queda, y si fue a la primera. */
async function answers([asked, question, answer], actions, extra = {}) {
  const history = [['user', asked], ['assistant', question]].map(([role, content], i) => ({ role, content, at: clientNow - (2 - i) * 40000 }))
  const out = await ask(answer, wirePlan(actions.map(action => wireAction({ sourceText: answer, ...action })), { userConfirmationText: 'Listo.' }), { clientNow, events, tasks, history, repeats: true, late: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 122, ...extra })
  return { calls: out.calls, asksToApply: out.proposed_actions.length > 0, all: [...out.actions, ...out.proposed_actions].map(({ id, updates }) => updates ? { id, ...updates } : { id }) }
}
const same = async (talk, actions, want, asksToApply = false, extra = {}) => assert.deepEqual(await answers(talk, actions, extra), { calls: 1, asksToApply, all: want }, talk.join(' → '))

test('a «¿cuál?», con decir el nombre basta, se diga como se diga', async () => {
  for (const say of ['el yoga', 'el yoga, gracias', 'ah, el yoga', 'perdón, el yoga', 'me refiero al yoga', 'es el yoga', 'lo del yoga', 'solo el yoga', 'yoga porfa']) {
    // Hoy tiene otras cosas: por eso pregunta. Focus contestaba «No sé con certeza a qué evento te refieres».
    for (const question of ['¿Qué cosa cancelo?', '¿Cuál quieres que cancele?']) await same(['cancela lo de hoy', question, say], [borra('yoga')], [{ id: 'yoga' }], true)
    await same(['pasa eso al viernes', '¿Cuál?', say], [cambia('yoga', { dateISO: VIERNES })], [{ id: 'yoga', date: VIERNES }])
  }
  // Nombra otra, que no es de hoy: es esa.
  await same(['cancela lo de hoy', '¿Qué cosa cancelo?', 'la reunión con Ana'], [borra('ana')], [{ id: 'ana' }], true)
  for (const say of ['el pan', 'lo del pan, gracias', 'ah, el pan', 'eh, el pan']) for (const asked of ['ya lo hice', 'terminé algo']) await same([asked, '¿Cuál marco como hecha?', say], [hecha('pan')], [{ id: 'pan' }])
  // «Todo» sigue siendo todo el día.
  await same(['cancela lo de hoy', '¿Qué cosa cancelo?', 'todo'], [borra('yoga'), borra('natacion')], [{ id: 'yoga' }, { id: 'natacion' }], true)
})

test('si Focus da a elegir, valen «la primera», «la de las 3» y «las dos»', async () => {
  const question = '¿El yoga de hoy o la reunión con Ana de mañana?', yoga = { id: 'yoga', date: VIERNES }, ana = { id: 'ana', date: VIERNES }, move = id => cambia(id, { dateISO: VIERNES })
  for (const say of ['la primera', 'lo primero, gracias', 'el 1', 'el de hoy', 'el de las 7']) await same(['pasa algo al viernes', question, say], [move('yoga')], [yoga])
  for (const say of ['la segunda', 'mejor la segunda', 'la última', 'la 2', 'la de mañana', 'la de las 3', 'la de Ana', 'la que tengo mañana']) await same(['pasa algo al viernes', question, say], [move('ana')], [ana])
  for (const say of ['las dos', 'los dos porfa', 'ambas', 'todas', 'los 2']) await same(['pasa algo al viernes', question, say], [move('yoga'), move('ana')], [yoga, ana])
  // «Las 3» dice cuál, y no a qué hora queda.
  await same(['atrasa una hora algo', question, 'la de las 3'], [cambia('ana', { time: '16:00' })], [{ id: 'ana', time: '4:00 PM' }])
  await same(['pasa algo al viernes', '¿Comprar pan o terminar el informe?', 'las dos'], [tarea('pan', { dateISO: VIERNES }), tarea('informe', { dateISO: VIERNES })], [{ id: 'pan', date: VIERNES }, { id: 'informe', date: VIERNES }])
  // Lo que la IA eligió no es lo que dijo: no se cambia ni se propone esa; se piensa otra vez y, si insiste, se pregunta.
  assert.deepEqual((await answers(['pasa algo al viernes', question, 'la segunda'], [move('yoga')])).all, [])
})

test('entre tres con el mismo nombre, el orden, el día o la hora dicen cuál', async () => {
  const three = [event('hoy', 'Reunión con Ana', HOY, '3:00 PM'), event('jueves', 'Reunión con Ana', JUEVES, '10:00 AM'), event('lunes', 'Reunión con Ana', LUNES, '3:00 PM'), events[0]], question = whichEventQuestion(three.slice(0, 3), { todayISO: HOY, tomorrow: MANANA })
  for (const [id, says] of [['hoy', ['la primera', 'la de hoy', 'hoy']], ['jueves', ['la segunda', 'la del jueves', 'la de las 10', 'la del 31']], ['lunes', ['la última', 'la tercera, gracias', 'la del lunes 4']]])
    for (const say of says) await same(['mueve la reunión con Ana a las 5', question, say], [cambia(id, { time: '17:00' })], [{ id, time: '5:00 PM' }], false, { events: three })
  await same(['cancela la reunión con Ana', question, 'todas menos la última'], [borra('hoy'), borra('jueves')], [{ id: 'hoy' }, { id: 'jueves' }], true, { events: three })
})

test('lo que dice cuándo no elige nada', () => {
  const names = (item, text) => text.toLowerCase().split(/[^a-zñáéíóú]+/).includes(item.title.toLowerCase().split(' ').pop()), onDay = (text, date) => date === HOY && /\bhoy\b/.test(text) || date === MANANA && /mañana|manana/.test(text), reads = { names, onDay }
  const offered = offeredIn('¿El yoga o la reunión con Ana?', events, reads), chosen = text => { const found = chosenFrom(text, offered, reads); return found && [[...found.ids].join(), found.text] }
  assert.deepEqual(offered.map(item => item.id), ['yoga', 'ana'])
  assert.deepEqual(chosen('la segunda, pero a las 8'), ['ana', 'Reunión con Ana, pero a las 8'])
  assert.deepEqual(chosen('todas menos el yoga'), ['ana', 'Reunión con Ana'])
  // «Y cuarto» y «y media» son de la hora: se quedaba con la de las 7 en punto.
  const early = [{ id: 'a', title: 'Yoga', date: MANANA, time: '7:00 PM' }, { id: 'b', title: 'Yoga', date: MANANA, time: '7:30 PM' }], pick = (text, which = false) => { const found = chosenFrom(text, early, { ...reads, which }); return found && [...found.ids].join() }
  assert.deepEqual(['el de las 7 y media', 'el de las 7', 'el de las 7:30', 'el de las siete y media'].map(text => pick(text)), ['b', 'a', 'b', 'b'])
  // La hora sola elige si se preguntó cuál.
  assert.deepEqual([pick('7 y media'), pick('7 y media', true), pick('a las 7', true), pick('el más tarde', true), pick('a las 9', true)], [null, 'b', 'a', 'b', null])
  for (const text of ['a las dos', 'la primera semana', 'el primero de enero', 'todos los días', 'eso es todo', 'todo bien', 'lo del pan mañana', 'la 1 y media', 'a la 1', 'sí', 'el segundo piso', 'en 30 segundos', 'el 5']) assert.equal(chosen(text), null, text)
  // Pregunta cuándo: «a la 1» y «el 2» son la hora y el día.
  for (const question of ['¿A qué hora dejo el yoga y la reunión con Ana?', '¿Para qué día paso el yoga y la reunión con Ana?', '¿Cuándo es el yoga o la reunión con Ana?', 'Tienes yoga y la reunión con Ana.']) assert.deepEqual(offeredIn(question, events, reads), [], question)
})

test('un «gracias» no hace olvidar de qué se hablaba', () => {
  for (const [text, want] of [['el yoga, gracias', 'el yoga'], ['a las 5, muchas gracias!', 'a las 5'], ['el jueves a las 8, gracias, y el dentista pásalo al 7', 'el jueves a las 8, y el dentista pásalo al 7'], ['el yoga gracias y ya compré el pan', 'el yoga y ya compré el pan']]) assert.equal(withoutCourtesy(text), want)
  for (const text of ['gracias', 'no, gracias', 'sí, gracias', 'cena de acción de gracias', 'mándale las gracias a Leo', 'no, gracias. Ya compré el pan']) assert.equal(withoutCourtesy(text), text)
})

test('el «hoy» de lo que preguntó antes no es el día de lo que cuenta ahora', async () => {
  const talk = ['¿qué tengo hoy?', 'Hoy tienes yoga a las 19:00 y mañana la reunión con Ana a las 15:00. ¿Quieres que mueva algo?']
  await same([...talk, 'la reunión con Ana es a las 4'], [cambia('ana', { time: '16:00' })], [{ id: 'ana', time: '4:00 PM' }])
  await same([...talk, 'la reunión con Ana es el jueves'], [cambia('ana', { dateISO: JUEVES })], [{ id: 'ana', date: JUEVES }])
})

test('«pasa», «deja», «reprograma» y «posterga» también piden un cambio', () => {
  for (const text of ['pasa el yoga al viernes', 'pásame el yoga al viernes', 'deja eso para el viernes', 'corre eso para el viernes', 'reprograma el yoga', 'posterga eso para el lunes', 'aplaza la reunión', 'pospón el yoga']) assert.equal(hasExplicitEditIntent(text), true, text)
  for (const text of ['deja una tarea para el viernes: comprar pan', 'deja como tarea llamar al banco para el viernes', 'mi mamá pasa a buscarme el viernes', 'qué pasa el viernes', 'el bus pasa de lunes a viernes']) assert.equal(hasExplicitEditIntent(text), false, text)
})
