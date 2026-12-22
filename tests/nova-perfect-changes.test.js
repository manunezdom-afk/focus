// Cambiar, borrar, completar, seguir una conversación o solo conversar: si la IA
// entendió bien, el servidor no rechaza, no cambia y no vuelve a preguntar.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask, days, events } from './helpers/novaPerfect.js'
import { wirePlan, wireAction } from './helpers/novaFixtures.js'

const day = name => days[name] || name
const change = (id, more = {}) => ({ type: 'edit_event', targetEventId: id, title: events.find(event => event.id === id)?.title || more.title, dateISO: null, ...more, ...(more.dateISO ? { dateISO: day(more.dateISO) } : {}) })
const remove = id => ({ type: 'delete_event', targetEventId: id, title: '' })
const done = id => ({ type: 'complete_task', targetTaskId: id, title: '', done: true })
const undone = id => ({ type: 'complete_task', targetTaskId: id, title: '', done: false })
const drop = id => ({ type: 'delete_task', targetTaskId: id, title: '' })
const task = (id, more = {}) => ({ type: 'edit_task', targetTaskId: id, title: '', dateISO: null, ...more, ...(more.dateISO ? { dateISO: day(more.dateISO) } : {}) })
const make = (title, dateISO, time, more = {}) => ({ type: 'create_event', title, dateISO: day(dateISO), time, ...more })
const note = (title, dateISO = null, more = {}) => ({ type: 'create_task', title, dateISO: dateISO && day(dateISO), time: null, ...more })
const memory = (memoryKey, memoryValue, memoryCategory = 'preference') => ({ type: 'save_memory', title: '', memoryKey, memoryValue, memoryCategory })

const clock = text => { const m = /^(\d{1,2}):(\d{2})(?: (AM|PM))?$/.exec(text || ''); return m ? `${String(m[3] ? Number(m[1]) % 12 + (m[3] === 'PM' ? 12 : 0) : Number(m[1])).padStart(2, '0')}:${m[2]}` : null }
const seen = action => {
  const item = action.event || action.task || action.updates || action.memory || {}
  const parts = [action.type, action.id || item.title || item.label || item.key]
  if (action.type === 'complete_task') parts.push(action.done)
  const due = item.dueDate || item.date, at = clock(item.time || item.dueTime), end = clock(item.endTime)
  if (due) parts.push(due); if (at) parts.push(at); if (end) parts.push(`hasta ${end}`)
  if (item.reminderOffsets) parts.push(`avisa ${item.reminderOffsets}`)
  if (item.priority && action.type === 'edit_task') parts.push(item.priority)
  if (action.updates?.label) parts.push(action.updates.label)
  return parts.join(' ')
}
const user = content => ({ role: 'user', content }), focus = content => ({ role: 'assistant', content })
const salon = { id: 'e-salon', title: 'Peluquería', date: days.mañana, time: '4:00 PM' }
const justSaved = { events: [...events, salon], discussedEventIds: ['e-salon'], history: [user('mañana tengo peluquería a las 4'), focus('Listo, Peluquería mañana a las 16:00.')] }
const justSavedTwo = { events: [...events, { id: 'e-pilates', title: 'Pilates', date: days.hoy, time: '8:00 PM' }, { id: 'e-ingles', title: 'Clases de inglés', date: days.mañana, time: '6:00 PM' }], discussedEventIds: ['e-ingles', 'e-pilates'],
  history: [user('anótame pilates hoy a las 8 de la noche y clases de inglés mañana a las 6'), focus('Listo. Te dejé 2 eventos.\n• Pilates — hoy 20:00\n• Clases de inglés — mañana 18:00')] }
const justNoted = { tasks: [{ id: 't-banco', label: 'Llamar al banco', done: false }, { id: 't-helado', label: 'Comprar helado', done: false }], history: [user('tengo que comprar helado'), focus('Tarea «Comprar helado» agregada.')] }

const cases = [
  // Cambiar la hora o el día
  ['mueve el dentista a las 7', [change('e-dentista', { time: '19:00' })], ['edit_event e-dentista 19:00']],
  ['cambia el dentista a las 7 de la tarde', [change('e-dentista', { time: '19:00' })], ['edit_event e-dentista 19:00']],
  ['cambia el dentista para las siete y media', [change('e-dentista', { time: '19:30' })], ['edit_event e-dentista 19:30']],
  ['el dentista es a las 7 no a las 6', [change('e-dentista', { time: '19:00' })], ['edit_event e-dentista 19:00']],
  ['el dentista al final es a las siete', [change('e-dentista', { time: '19:00' })], ['edit_event e-dentista 19:00']],
  ['me cambiaron la hora del dentista para las 7', [change('e-dentista', { time: '19:00' })], ['edit_event e-dentista 19:00']],
  ['me movieron el dentista al jueves a las 5', [change('e-dentista', { dateISO: 'jueves', time: '17:00' })], ['edit_event e-dentista 2026-12-24 17:00']],
  ['el dentista se cambió para mañana', [change('e-dentista', { dateISO: 'mañana' })], ['edit_event e-dentista 2026-12-23']],
  ['el dentista se corrió para mañana a las 5', [change('e-dentista', { dateISO: 'mañana', time: '17:00' })], ['edit_event e-dentista 2026-12-23 17:00']],
  ['pasa el gimnasio de mañana para las 8', [change('e-gym', { time: '20:00' })], ['edit_event e-gym 20:00']],
  ['pasa el gimnasio para el jueves', [change('e-gym', { dateISO: 'jueves' })], ['edit_event e-gym 2026-12-24']],
  ['mejor el gimnasio a las 8 de la noche', [change('e-gym', { time: '20:00' })], ['edit_event e-gym 20:00']],
  ['mañana voy al gimnasio a las 8 en vez de las 7', [change('e-gym', { time: '20:00' })], ['edit_event e-gym 20:00']],
  ['adelanta el dentista una hora', [change('e-dentista', { time: '17:00' })], ['edit_event e-dentista 17:00']],
  ['atrasa el gimnasio media hora', [change('e-gym', { time: '19:30' })], ['edit_event e-gym 19:30']],
  ['la reunión con Juan Pablo es a las 5 no a las 4', [change('e-juan', { time: '17:00' })], ['edit_event e-juan 17:00']],
  ['la reunión con Juan Pablo al final es el viernes', [change('e-juan', { dateISO: 'viernes' })], ['edit_event e-juan 2026-12-25']],
  ['posterga la reunión con juan pablo para el lunes a la misma hora', [change('e-juan', { dateISO: 'lunes' })], ['edit_event e-juan 2026-12-28']],
  ['reagenda la reunión con juan pablo para el lunes a las 10', [change('e-juan', { dateISO: 'lunes', time: '10:00' })], ['edit_event e-juan 2026-12-28 10:00']],
  ['juan pablo no puede el jueves, dejémoslo para el lunes a las 10', [change('e-juan', { dateISO: 'lunes', time: '10:00' })], ['edit_event e-juan 2026-12-28 10:00']],
  ['el partido del sábado es a las 4', [change('e-partido', { time: '16:00' })], ['edit_event e-partido 16:00']],
  ['el partido se cambió al domingo', [change('e-partido', { dateISO: 'domingo' })], ['edit_event e-partido 2026-12-27']],
  ['oye el partido lo cambiaron para el domingo a las 12', [change('e-partido', { dateISO: 'domingo', time: '12:00' })], ['edit_event e-partido 2026-12-27 12:00']],
  ['el gimnasio va a durar una hora y media', [change('e-gym', { durationMinutes: 90 })], ['edit_event e-gym hasta 20:30']],
  ['haz que el gimnasio dure dos horas', [change('e-gym', { durationMinutes: 120 })], ['edit_event e-gym hasta 21:00']],
  // Avisos
  ['avísame 30 minutos antes del dentista', [change('e-dentista', { reminderOffsetMinutes: 30 })], ['edit_event e-dentista avisa 30']],
  ['recuérdame el dentista una hora antes', [change('e-dentista', { reminderOffsetMinutes: 60 })], ['edit_event e-dentista avisa 60']],
  ['ponle un aviso de 15 minutos al gimnasio', [change('e-gym', { reminderOffsetMinutes: 15 })], ['edit_event e-gym avisa 15']],
  ['quiero que me avises media hora antes del partido', [change('e-partido', { reminderOffsetMinutes: 30 })], ['edit_event e-partido avisa 30']],
  // Borrar
  ['borra el dentista', [remove('e-dentista')], ['delete_event e-dentista']], ['cancela el dentista', [remove('e-dentista')], ['delete_event e-dentista']],
  ['elimina el gimnasio de mañana', [remove('e-gym')], ['delete_event e-gym']], ['quita el gimnasio de mañana', [remove('e-gym')], ['delete_event e-gym']],
  ['saca el partido del sábado', [remove('e-partido')], ['delete_event e-partido']], ['ya no voy al dentista', [remove('e-dentista')], ['delete_event e-dentista']],
  ['al final no voy al gimnasio mañana', [remove('e-gym')], ['delete_event e-gym']], ['no voy a ir al partido, bórralo', [remove('e-partido')], ['delete_event e-partido']],
  ['se canceló la reunión con Juan Pablo', [remove('e-juan')], ['delete_event e-juan']], ['me cancelaron el dentista', [remove('e-dentista')], ['delete_event e-dentista']],
  ['se suspendió el partido', [remove('e-partido')], ['delete_event e-partido']], ['olvida el dentista, no voy a ir', [remove('e-dentista')], ['delete_event e-dentista']],
  ['borra el dentista y el gimnasio', [remove('e-dentista'), remove('e-gym')], ['delete_event e-dentista', 'delete_event e-gym']],
  ['borra todo lo de mañana', [remove('e-teorias'), remove('e-gym')], ['delete_event e-teorias', 'delete_event e-gym']],
  // Pendientes hechos
  ['ya llamé al banco', [done('t-banco')], ['complete_task t-banco true']], ['llamé al banco', [done('t-banco')], ['complete_task t-banco true']],
  ['listo lo del banco', [done('t-banco')], ['complete_task t-banco true']], ['ya está lo del banco', [done('t-banco')], ['complete_task t-banco true']],
  ['ya compré el regalo de la Cata', [done('t-regalo')], ['complete_task t-regalo true']], ['ya le compré el regalo a la cata', [done('t-regalo')], ['complete_task t-regalo true']],
  ['terminé el informe', [done('t-informe')], ['complete_task t-informe true']], ['por fin terminé el informe', [done('t-informe')], ['complete_task t-informe true']],
  ['ya hice el informe', [done('t-informe')], ['complete_task t-informe true']], ['el informe ya quedó listo', [done('t-informe')], ['complete_task t-informe true']],
  ['marca como hecho llamar al banco', [done('t-banco')], ['complete_task t-banco true']], ['tacha lo del banco', [done('t-banco')], ['complete_task t-banco true']],
  ['ya llamé al banco y terminé el informe', [done('t-banco'), done('t-informe')], ['complete_task t-banco true', 'complete_task t-informe true']],
  ['al final no llamé al banco, déjalo pendiente', [undone('t-banco')], ['complete_task t-banco false'], { tasks: [{ id: 't-banco', label: 'Llamar al banco', done: true }] }],
  // Cambiar o borrar pendientes
  ['borra la tarea de llamar al banco', [drop('t-banco')], ['delete_task t-banco']], ['quita lo del banco de mis pendientes', [drop('t-banco')], ['delete_task t-banco']],
  ['ya no tengo que llamar al banco', [drop('t-banco')], ['delete_task t-banco']],
  ['cambia lo de llamar al banco para mañana', [task('t-banco', { dateISO: 'mañana' })], ['edit_task t-banco 2026-12-23']],
  ['lo del banco déjalo para el viernes', [task('t-banco', { dateISO: 'viernes' })], ['edit_task t-banco 2026-12-25']],
  ['el informe es para el lunes', [task('t-informe', { dateISO: 'lunes' })], ['edit_task t-informe 2026-12-28']],
  ['pon el informe como urgente', [task('t-informe', { priority: 'Alta' })], ['edit_task t-informe Alta']],
  ['el informe es lo más importante', [task('t-informe', { priority: 'Alta' })], ['edit_task t-informe Alta']],
  // Dos cosas de distinto tipo
  ['ya llamé al banco y mañana a las 5 tengo pádel', [{ ...done('t-banco'), sourceText: 'ya llamé al banco' }, make('Pádel', 'mañana', '17:00', { sourceText: 'mañana a las 5 tengo pádel' })], ['complete_task t-banco true', 'add_event Pádel 2026-12-23 17:00']],
  ['mueve el dentista a las 7 y agrega comprar pan', [{ ...change('e-dentista', { time: '19:00' }), sourceText: 'mueve el dentista a las 7' }, note('Comprar pan', null, { sourceText: 'agrega comprar pan' })], ['edit_event e-dentista 19:00', 'add_task Comprar pan']],
  ['borra el gimnasio de mañana y pon natación a las 7 de la tarde', [{ ...remove('e-gym'), sourceText: 'borra el gimnasio de mañana' }, make('Natación', 'mañana', '19:00', { sourceText: 'pon natación a las 7 de la tarde' })], ['delete_event e-gym', 'add_event Natación 2026-12-23 19:00']],
  // Justo después de anotar algo
  ['mejor a las 5 y media', [change('e-salon', { title: 'Peluquería', time: '17:30' })], ['edit_event e-salon 17:30'], justSaved],
  ['no, a las 5', [change('e-salon', { title: 'Peluquería', time: '17:00' })], ['edit_event e-salon 17:00'], justSaved],
  ['perdón, es a las cinco', [change('e-salon', { title: 'Peluquería', time: '17:00' })], ['edit_event e-salon 17:00'], justSaved],
  ['perdón, es el jueves', [change('e-salon', { title: 'Peluquería', dateISO: 'jueves' })], ['edit_event e-salon 2026-12-24'], justSaved],
  ['cámbiala para el jueves', [change('e-salon', { title: 'Peluquería', dateISO: 'jueves' })], ['edit_event e-salon 2026-12-24'], justSaved],
  ['mejor el jueves a la misma hora', [change('e-salon', { title: 'Peluquería', dateISO: 'jueves' })], ['edit_event e-salon 2026-12-24'], justSaved],
  ['una hora más tarde', [change('e-salon', { title: 'Peluquería', time: '17:00' })], ['edit_event e-salon 17:00'], justSaved],
  ['avísame una hora antes', [change('e-salon', { title: 'Peluquería', reminderOffsetMinutes: 60 })], ['edit_event e-salon avisa 60'], justSaved],
  ['dura dos horas', [change('e-salon', { title: 'Peluquería', durationMinutes: 120 })], ['edit_event e-salon hasta 18:00'], justSaved],
  ['bórrala', [remove('e-salon')], ['delete_event e-salon'], justSaved], ['al final no voy', [remove('e-salon')], ['delete_event e-salon'], justSaved],
  ['al final no voy, bórrala', [remove('e-salon')], ['delete_event e-salon'], justSaved], ['no, borra eso', [remove('e-salon')], ['delete_event e-salon'], justSaved],
  ['y también banco a las 12', [make('Banco', 'mañana', '12:00')], ['add_event Banco 2026-12-23 12:00'], justSaved],
  ['ah y a las 7 cena con mi mamá', [make('Cena con mi mamá', 'mañana', '19:00')], ['add_event Cena con mi mamá 2026-12-23 19:00'], justSaved],
  // Justo después de anotar varias cosas o un pendiente
  ['borra las dos cosas que te acabo de decir', [remove('e-pilates'), remove('e-ingles')], ['delete_event e-pilates', 'delete_event e-ingles'], justSavedTwo],
  ['bórralas', [remove('e-pilates'), remove('e-ingles')], ['delete_event e-pilates', 'delete_event e-ingles'], justSavedTwo],
  ['borra la de inglés', [remove('e-ingles')], ['delete_event e-ingles'], justSavedTwo],
  ['borra la segunda', [remove('e-ingles')], ['delete_event e-ingles'], justSavedTwo],
  ['pásalas para el jueves', [change('e-pilates', { title: 'Pilates', dateISO: 'jueves' }), change('e-ingles', { title: 'Clases de inglés', dateISO: 'jueves' })], ['edit_event e-pilates 2026-12-24', 'edit_event e-ingles 2026-12-24'], justSavedTwo],
  ['pilates mejor a las 9', [change('e-pilates', { title: 'Pilates', time: '21:00' })], ['edit_event e-pilates 21:00'], justSavedTwo],
  ['ya lo compré', [done('t-helado')], ['complete_task t-helado true'], justNoted], ['ya está', [done('t-helado')], ['complete_task t-helado true'], justNoted],
  ['al final no, bórralo', [drop('t-helado')], ['delete_task t-helado'], justNoted], ['para mañana', [task('t-helado', { dateISO: 'mañana' })], ['edit_task t-helado 2026-12-23'], justNoted],
  // Después de preguntar qué tiene
  ['borra las dos', [remove('e-teorias'), remove('e-gym')], ['delete_event e-teorias', 'delete_event e-gym'], { history: [user('qué tengo mañana'), focus('Mañana tienes Clase de Teorías a las 10:00 y Gimnasio a las 19:00.')] }],
  ['el gimnasio muévelo a las 8', [change('e-gym', { time: '20:00' })], ['edit_event e-gym 20:00'], { history: [user('qué tengo mañana'), focus('Mañana tienes Clase de Teorías a las 10:00 y Gimnasio a las 19:00.')] }],
  ['borra todo lo de mañana menos el gimnasio', [remove('e-teorias')], ['delete_event e-teorias']], ['cancela todo lo de mañana', [remove('e-teorias'), remove('e-gym')], ['delete_event e-teorias', 'delete_event e-gym']],
  // Contestar lo que preguntó Focus
  ['a las 5', [make('Reunión con el profe', 'mañana', '17:00')], ['add_event Reunión con el profe 2026-12-23 17:00'], { history: [user('mañana tengo reunión con el profe'), focus('¿A qué hora es la reunión con el profe?')] }],
  ['a las cinco y media', [make('Reunión con el profe', 'mañana', '17:30')], ['add_event Reunión con el profe 2026-12-23 17:30'], { history: [user('mañana tengo reunión con el profe'), focus('¿A qué hora es la reunión con el profe?')] }],
  ['como a las 5', [make('Reunión con el profe', 'mañana', '17:00')], ['add_event Reunión con el profe 2026-12-23 17:00'], { history: [user('mañana tengo reunión con el profe'), focus('¿A qué hora es la reunión con el profe?')] }],
  ['el viernes', [make('Reunión con el profe', 'viernes', '17:00')], ['add_event Reunión con el profe 2026-12-25 17:00'], { history: [user('tengo reunión con el profe a las 5'), focus('¿Qué día es la reunión con el profe?')] }],
  // Lo que cuenta de su vida
  ['recuerda que los martes entreno con Pablo', [memory('entrenamiento', 'Los martes entrenas con Pablo')], ['save_memory entrenamiento']],
  ['mi hermano se llama Tomás', [memory('hermano', 'Tu hermano se llama Tomás', 'personAlias')], ['save_memory hermano']],
  ['soy alérgico al maní', [memory('alergia', 'Eres alérgico al maní')], ['save_memory alergia']],
  ['me gusta entrenar en la mañana', [memory('entrenamiento', 'Prefieres entrenar en la mañana')], ['save_memory entrenamiento']],
  ['acuérdate de que no como carne', [memory('comida', 'No comes carne')], ['save_memory comida']],
]
for (const [message, actions, expected, extra] of cases) test(`${extra?.history ? '… ' : ''}${message}`, async () => {
  const out = await ask(message, wirePlan(actions.map(action => wireAction({ sourceText: message, ...action }))), extra)
  const got = [...(out.actions || []), ...(out.proposed_actions || [])]
  assert.deepEqual(got.map(seen), expected, JSON.stringify([out.mode, out.reply, out.follow_up_question, out._dropped, out.validation]))
  assert.equal(out.calls, 1, `se pensó dos veces: ${JSON.stringify(out._dropped)}`)
})

const talk = [
  ['hola', '¡Hola! ¿Qué quieres dejar listo hoy?'], ['gracias', 'De nada. Aquí estoy.'], ['jajaja ya', 'Aquí sigo cuando me necesites.'],
  ['¿qué tengo mañana?', 'Mañana tienes Clase de Teorías a las 10:00 y Gimnasio a las 19:00.'], ['que tengo mañana', 'Mañana tienes Clase de Teorías a las 10:00 y Gimnasio a las 19:00.'],
  ['¿a qué hora es el dentista?', 'El dentista es hoy a las 18:00.'], ['a que hora es el partido', 'El partido es el sábado a las 15:00.'],
  ['¿qué tengo pendiente?', 'Tienes tres pendientes: llamar al banco, comprar el regalo de la Cata y terminar el informe.'],
  ['¿tengo algo el domingo?', 'No, el domingo lo tienes libre.'], ['¿cuándo juego?', 'Juegas el sábado a las 15:00.'],
  ['estoy súper cansado', 'Suena a un día pesado. Hoy solo te queda el dentista a las 18:00; después puedes descansar.'],
  ['hoy no voy a ir al gimnasio, estoy muerto', 'Descansa, te hace falta. Tu próximo gimnasio es mañana a las 19:00.'],
  ['estoy estresado con el informe', 'Parte por una sola sección, la más corta. Con 25 minutos ya se ve distinto.'],
  ['¿qué me recomiendas hacer hoy?', 'Termina el informe esta mañana, llama al banco antes de almorzar y llega con calma al dentista de las 18:00.'],
  ['¿qué hago primero, el informe o el regalo?', 'El informe. El regalo te toma un rato y puedes comprarlo después del dentista.'],
  ['dame un consejo para estudiar mejor', 'Estudia en bloques de 25 minutos y cierra cada uno explicando en voz alta lo que aprendiste.'],
  ['me peleé con mi polola', 'Lo siento, eso pesa. Si quieres, cuéntame qué pasó.'], ['me fue mal en la prueba', 'Lo siento. Una prueba no te define; si quieres, vemos juntos qué reforzar.'],
  ['me fue bien en la prueba', '¡Qué buena noticia! Te lo mereces.'], ['¿qué puedes hacer?', 'Puedo anotar, mover o borrar cosas de tu agenda, recordarte pendientes y ayudarte a organizar el día.'],
  ['no sé qué hacer hoy', 'Tienes la tarde libre hasta las 18:00: es buen momento para terminar el informe.'],
]
for (const [message, reply] of talk) test(`conversar: ${message}`, async () => {
  const out = await ask(message, wirePlan([], { userConfirmationText: reply }))
  assert.equal(out.reply, reply, JSON.stringify([out.mode, out.follow_up_question, out._dropped, out.validation]))
  assert.deepEqual([out.actions || [], out.proposed_actions || [], out.calls], [[], [], 1])
})
