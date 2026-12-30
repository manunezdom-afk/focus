// «Borra el yoga» → «Hecho», sin haber traído ningún cambio: no puede salir así. Se piensa otra vez y, si insiste, se dice.
import assert from 'node:assert/strict'
import test from 'node:test'
import { asksChange, leavesIt, neverSo, onlySaid, saysWhat, spokenOf, wantsInfo } from '../api/_lib/onlySaid.js'
import { missedNote, shouldEscalateNova } from '../api/_lib/novaRouter.js'
import { acceptedAsk } from '../api/_lib/yesAsk.js'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const events = [{ id: 'yog', title: 'Yoga', date: '2026-12-29', time: '7:00 PM', endTime: '8:00 PM' }, { id: 'den', title: 'Dentista', date: '2026-12-30', time: '11:00 AM' }, { id: 'ens', title: 'Ensayo', date: '2026-12-31', time: '6:00 PM', alarm: true }, { id: 'nat', title: 'Natación', date: '2026-12-31', time: '9:00 AM', reminderOffsets: [] }]
const tasks = [{ id: 'pan', label: 'Comprar pan', done: false }, { id: 'inf', label: 'Enviar el informe', done: false }]
const extra = { clientNow: Date.parse('2026-12-29T15:00:00-03:00'), events, tasks, history: [], iosBuild: 125, repeats: true, late: true, places: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] } }
const talk = text => wirePlan([], { mode: 'chat_only', userConfirmationText: text }), send = (message, plans, more = {}) => ask(message, plans, { ...extra, ...more })
const empty = (type, target, sourceText, reply) => wirePlan([wireAction({ type, [type === 'edit_task' ? 'targetTaskId' : 'targetEventId']: target, title: '', durationMinutes: 0, sourceText })], { mode: 'chat_with_action', userConfirmationText: reply })
const all = out => [...out.actions, ...out.proposed_actions], offered = (user, focus) => [{ role: 'user', content: user }, { role: 'assistant', content: focus }]
const YES = ['Hecho.', 'Claro.', 'Perfecto, listo.']

test('lo que pidió cambiar y solo lo dijo: se piensa otra vez y, si insiste, se pregunta con sus palabras', async () => {
  for (const [message, ...claims] of [['mueve el yoga a las 9', 'Listo, quedó a las 21:00.', 'Perfecto, lo cambio a las 21:00.'], ['atrasa el yoga media hora', 'Listo, movido a las 19:30.'], ['pasa el dentista para el viernes', 'Listo, el dentista queda para el viernes.'],
    ['borra el yoga', 'Listo, lo saco de tu agenda.'], ['cancela el dentista', 'Dentista cancelado.'], ['elimina la tarea del pan', 'Listo, borrada.'], ['no me avises del yoga', 'Listo, no te aviso.', 'Entendido, no te molesto.'], ['quítale los avisos al yoga', 'Listo, sin avisos.'], ['silencia el yoga', 'Listo, el yoga no va a sonar.'],
    ['ponle alarma al dentista', 'Listo, te pongo la alarma.'], ['despiértame a las 7', 'Listo, te despierto a las 7.'], ['quita la alarma del ensayo', 'Listo, quité la alarma.'], ['ponle de nombre Yoga suave al yoga', 'Listo, ahora se llama Yoga suave.'], ['repite el yoga todos los martes', 'Listo, se repite todos los martes.'],
    ['anota en el yoga llevar la toalla', 'Anotado.'], ['ponle prioridad alta al informe', 'Listo, prioridad alta.'], ['deshaz eso', 'Listo, lo deshice.'], ['completa el informe', 'Listo, marcado.']]) for (const reply of [...claims, ...YES]) {
    const out = await send(message, talk(reply)); assert.deepEqual([out.calls, all(out), out.reply], [2, [], `Me faltó esto: «${message}». ¿Lo hago?`], `${message} → ${reply}`)
  }
  // La segunda vez sí lo trae.
  const gone = wirePlan([wireAction({ type: 'delete_event', targetEventId: 'yog', title: '', durationMinutes: 0, sourceText: 'borra el yoga' })], { mode: 'chat_with_action' })
  const fixed = await send('borra el yoga', [talk('Listo, lo saco de tu agenda.'), gone]); assert.deepEqual([fixed.calls, all(fixed).map(action => [action.type, action.id])], [2, [['delete_event', 'yog']]])
  // Y con un «sí» a la pregunta, también.
  const yes = await send('sí', gone, { history: offered('borra el yoga', 'Me faltó esto: «borra el yoga». ¿Lo hago?') }); assert.deepEqual([yes.calls, all(yes).map(action => action.id)], [1, ['yog']])
})

test('lo señaló sin cambiarle nada y dice que ya está', async () => {
  for (const [message, type, target] of [['borra el yoga', 'edit_event', 'yog'], ['mueve el yoga a las 9', 'edit_event', 'yog'], ['no me avises del yoga', 'edit_event', 'yog'], ['quita la alarma del ensayo', 'edit_event', 'ens'], ['elimina la tarea del pan', 'edit_task', 'pan'], ['completa el informe', 'edit_task', 'inf'], ['ponle prioridad alta al informe', 'edit_task', 'inf']]) for (const reply of YES) {
    const out = await send(message, empty(type, target, message, reply)); assert.deepEqual([out.calls, all(out), out.reply], [2, [], `Me faltó esto: «${message}». ¿Lo hago?`], `${message} → ${reply}`)
  }
  // Sin decir qué cambiar, eso es lo que se pregunta, y no hace falta pensarlo otra vez.
  const vague = await send('cambia el yoga', empty('edit_event', 'yog', 'cambia el yoga', 'Claro.')); assert.deepEqual([vague.calls, vague.reply], [1, '¿Qué le cambio a «Yoga»: el día, la hora o cuánto dura?'])
  assert.equal(saysWhat('borra el yoga'), true); assert.equal(saysWhat('mueve el yoga a las 9'), true); for (const message of ['cambia el yoga', 'cambia el yoga de los lunes', 'muéveme el yoga del martes', 'cambia la reunión de las 5', 'deja el informe para después']) assert.equal(saysWhat(message), false, message)
  for (const message of ['mueve el yoga del lunes al martes', 'cambia la reunión de las 5 para las 6', 'pasa el yoga de mañana para el viernes', 'cámbiale el nombre al yoga']) assert.equal(saysWhat(message), true, message)
})

test('contó que algo cambió, o dijo que sí, y no quedó nada', async () => {
  // La pregunta es lo que falta: con un «sí» se hace.
  for (const [message, asks, ...claims] of [['ya no voy al yoga', 'Todavía no cambié nada. ¿Quito «Yoga», hoy a las 19:00?', 'Entendido, lo saco de tu agenda.'], ['el yoga es a las 9', 'Me faltó esto: «el yoga es a las 9». ¿Lo hago?', 'Perfecto, lo cambio a las 21:00.'], ['el dentista es en Valparaíso', 'Me faltó esto: «el dentista es en Valparaíso». ¿Lo hago?', 'Listo, lo dejo en Valparaíso.'],
    ['adelantaron el dentista', 'Todavía no cambié nada. ¿Para cuándo quedó «Dentista»?', 'Listo, lo adelanto.'], ['ya mandé el informe', 'Todavía no lo marqué. ¿Marco «Enviar el informe» como hecho?', 'Listo, marcado.']]) for (const reply of [...claims, 'Hecho.', 'Claro.']) {
    const out = await send(message, talk(reply)); assert.deepEqual([out.calls, all(out), out.reply], [2, [], asks], `${message} → ${reply}`)
  }
  const yes = await send('sí', talk('Listo, borrado.'), { history: offered('ya no voy al yoga', '¿Borro «Yoga» de hoy a las 19:00?') }); assert.deepEqual([all(yes), yes.reply], [[], 'Eso todavía no quedó. ¿Borro «Yoga» de hoy a las 19:00?'])
  // Volvió a fallar: preguntar lo mismo no lleva a nada.
  const again = await send('sí', talk('Hecho.'), { history: offered('borra el yoga', 'Me faltó esto: «borra el yoga». ¿Lo hago?') }); assert.match(again.reply, /^No me está resultando, y no cambié nada\. Puedes hacerlo tocándolo/)
  const long = await send(`mueve el yoga a las 9, ${'y acuérdate de que ese día también viene Ana con los niños y hay que pasar antes por la casa '.repeat(3)}`, talk('Hecho.')); assert.equal(long.reply, 'No alcancé a hacerlo: todavía no cambió nada. ¿Me lo dices de nuevo, una cosa a la vez?')
  // Lo demás que contestó se conserva.
  const both = await send('borra el yoga, ¿a qué hora es el dentista?', talk('Listo, lo borré. El dentista es mañana a las 11:00.')); assert.match(both.reply, /^El dentista es mañana a las 11:00\. .*¿Lo hago\?$/)
})

test('lo que es verdad, explica por qué no o solo conversa se contesta igual, y a la primera', async () => {
  for (const [message, reply, history = []] of [
    ['borra el pilates', 'No tengo ningún pilates en tu agenda.'], ['mueve el yoga a las 7', 'El yoga ya es a las 19:00.'], ['pon música', 'No puedo poner música.'], ['avísame si llueve mañana', 'No puedo avisarte del clima.'], ['ponle alarma al ensayo', 'El ensayo ya tiene alarma.'], ['ponle alarma al ensayo', 'Claro, lleva alarma.'],
    ['mueve la reunión a las 8', 'No encuentro esa reunión. ¿Qué día es?'], ['agenda una reunión mañana', 'Perfecto, ¿a qué hora?'], ['no me avises de la natación', 'Tranquilo, no te aviso de la natación.'], ['cambia los avisos a 5 minutos antes', 'Eso se cambia en Ajustes › Avisos › Cuánto antes.'],
    ['recuérdame qué tengo mañana', 'Claro: mañana tienes dentista a las 11:00.'], ['ponme al día', 'Claro: hoy te queda yoga a las 19:00.'], ['agenda de mañana', 'Dentista a las 11:00.'], ['pásame la lista de tareas', 'Claro: comprar pan y enviar el informe.'], ['¿moviste el yoga?', 'No, sigue a las 19:00.'], ['¿se puede mover el yoga?', 'Claro, dime a qué hora.'],
    ['gracias', 'De nada.'], ['no, déjalo así', 'Listo, lo dejo como está.'], ['háblame más corto', 'Listo, seré breve.'], ['cambia de tema', 'Claro, ¿de qué quieres hablar?'], ['prefiero estudiar en la mañana', 'Anotado, lo tendré en cuenta.'], ['ya no tengo ganas de ir al yoga', 'Te entiendo. Descansar también cuenta.'], ['no voy a poder ir al yoga', 'Qué lástima. ¿Lo saco de tu agenda?'],
    ['agrega más detalle', 'Claro: lleva la guía, agua y un lápiz.'], ['ponme ideas para el cumpleaños de Ana', 'Te dejo unas ideas: una cena en casa, un paseo o un libro.'], ['escribe un mensaje para Ana diciendo que llego tarde', 'Claro: «Hola, Ana, voy un poco tarde. Llego en 15 minutos».'], ['explícame cómo muevo una actividad', 'Mantén presionada la actividad y toca Mover.'],
    ['sí', 'Claro: el lunes es más tranquilo porque no tienes nada en la tarde.', offered('¿qué día me conviene?', '¿Quieres que te explique por qué el lunes?')], ['no', 'Perfecto, lo dejo como está.', offered('mueve el yoga', '¿Lo muevo a las 20:00?')], ['gracias', '¡De nada!', offered('mueve el yoga a las 8', 'Listo, quedó a las 20:00.')]]) {
    const out = await send(message, talk(reply), { history }); assert.deepEqual([out.calls, all(out), out.reply], [1, [], reply], message)
  }
  // «Listo: …» para contestar una pregunta no dice que haya guardado algo.
  for (const message of ['¿qué tengo hoy?', 'agenda de hoy', '¿a qué hora es el yoga?', 'recuérdame qué tengo hoy']) { const out = await send(message, talk('Listo: yoga a las 19:00.')); assert.deepEqual([out.calls, out.reply], [1, 'Yoga a las 19:00.'], message) }
  assert.equal(wantsInfo('agenda de yoga a las 9'), false); assert.equal(wantsInfo('¿me agendas yoga a las 9?'), false)
})

test('qué pide, y qué se le dice a la IA para que lo piense otra vez', () => {
  const around = { events, tasks, history: [] }
  assert.deepEqual(['borra el yoga', 'BORRA EL YOGA', 'ponle alarma', 'sácame el dentista', 'porfa corre el yoga para mañana', 'ya no me avises del yoga', 'ya no voy al yoga', '¿ya borraste el yoga?', 'anota que prefiero la mañana', 'dame más ideas', 'gracias'].map(message => asksChange(message, around)),
    ['order', 'order', 'order', 'order', 'order', 'order', 'tells', null, null, null, null])
  assert.equal(neverSo('borra el yoga'), true); assert.equal(neverSo('mueve el yoga'), false)
  const failed = issue => ({ actions: [], proposed_actions: [], validation: { ok: false, issues: [issue] } }), body = { message: 'borra el yoga', history: [], events, tasks }
  assert.match(missedNote(body, failed('unbacked_claim')), /no devolviste ningún cambio/); assert.match(missedNote(body, failed('empty_update')), /sin ningún dato nuevo/); assert.equal(missedNote({ ...body, message: 'cambia el yoga' }, failed('empty_update')), '')
  assert.equal(shouldEscalateNova({ result: failed('empty_update'), route: {}, nextRoute: {}, body }), true); assert.equal(shouldEscalateNova({ result: failed('empty_update'), route: {}, nextRoute: {}, body: { ...body, message: 'cambia el yoga' } }), false)
})

test('nombrado a medias, o algo que no está, tampoco pasa', async () => {
  const more = { events: [{ id: 'cen', title: 'Cena con Pía', date: '2026-12-31', time: '9:00 PM' }, { id: 'reu', title: 'Reunión de equipo', date: '2026-12-30', time: '10:00 AM' }, { id: 'cer', title: 'Clase de cerámica', date: '2026-12-29', time: '6:00 PM' }], tasks: [{ id: 'inf', label: 'Enviar el informe', done: false }, { id: 'luz', label: 'Pagar la cuenta de la luz', done: false }] }
  for (const message of ['borra la cena', 'cancela cerámica', 'pasa la cena para el viernes', 'marca la luz', 'cancela lo de Pía', 'mueve la reunión a las 11', 'borra el pilates']) for (const reply of ['Hecho.', 'Listo, lo saqué de tu agenda.']) {
    const out = await send(message, talk(reply), more); assert.deepEqual([out.calls, all(out), out.reply], [2, [], `Me faltó esto: «${message}». ¿Lo hago?`], `${message} → ${reply}`)
  }
  for (const [message, asks] of [['me cancelaron la cena', 'Todavía no cambié nada. ¿Quito «Cena con Pía», el jueves 31 a las 21:00?'], ['ya pagué la luz', 'Todavía no lo marqué. ¿Marco «Pagar la cuenta de la luz» como hecho?'], ['ya no tengo que mandar el informe', 'Todavía no cambié nada. ¿Quito «Enviar el informe» de tus tareas?'], ['no puedo ir a cerámica ni a la cena', 'Me faltó esto: «no puedo ir a cerámica ni a la cena». ¿Lo hago?']]) {
    const out = await send(message, talk('Hecho.'), more); assert.deepEqual([all(out), out.reply], [[], asks], message)
  }
  const items = [...more.events, ...more.tasks], about = text => spokenOf(text, items).map(item => item.id)
  assert.deepEqual([about('la cena'), about('lo de Pía'), about('la fiesta de Pía'), about('la cena de la empresa'), about('la cuenta del gas')], [['cen'], ['cen'], [], [], []])
  // Se repite y ya no va nunca más: son todos.
  const weekly = ['2026-12-29', '2027-01-05'].map((date, index) => ({ id: `y${index}`, title: 'Yoga', date, time: '7:00 PM', repeats: 'todos los martes' }))
  assert.equal((await send('ya no voy más al yoga', talk('Hecho.'), { events: weekly })).reply, 'Todavía no cambié nada. ¿Quito «Yoga» de todos los martes?'); assert.equal((await send('me cancelaron el yoga', talk('Hecho.'), { events: weekly })).reply, 'Todavía no cambié nada. ¿Quito «Yoga», hoy a las 19:00?')
})

test('conversar, preguntar qué sabe hacer o pedir un texto no se toca', async () => {
  for (const message of ['el yoga es mi favorito', 'ya suena la alarma', 'no me molesta el yoga', 'no tengo ganas de ir al yoga', 'gracias por recordarme el yoga', 'no cambies nada', 'cambié de dentista', 'cambié de celular', '¿puedes poner alarmas?', '¿cómo te pido que me recuerdes algo?', '¿debería cancelar el yoga?', 'ojalá se cancele el yoga', 'cuéntame un chiste', 'no tengo qué ponerme para el ensayo']) for (const reply of ['Claro.', 'Perfecto, gracias por contarme.', 'Sí, claro que puedo.']) {
    const out = await send(message, talk(reply)); assert.deepEqual([out.calls, all(out), out.reply], [1, [], reply], `${message} → ${reply}`)
  }
  // «Listo: «…»» es el texto que pidió. Su nombre, o lo mismo que dijo, no lo es.
  const draft = offered('escribe un mensaje para Ana diciendo que llego tarde al ensayo', 'Claro: «Hola, Ana. Voy un poco tarde al ensayo. Llego en 15 minutos, empiecen sin mí».')
  for (const [message, history] of [['corrige este mensaje: Ana, llego a las 5 al ensayo', []], ['traduce al inglés: el ensayo se cambió a las 5', []], ['hazme un mensaje para avisar que no voy al ensayo', []], ['acórtalo', draft], ['quita la última frase', draft], ['agrega que llego a las 5', draft], ['ponlo en inglés', draft], ['cambia tarde por atrasado', draft]]) for (const reply of ['Listo: «Ana, voy atrasado. Llego en 15 minutos».', 'Quedó así: «Hola, Ana. Llego en 15 minutos».', 'Te lo dejo así: Hola, Ana. Llego en 15 minutos, empiecen sin mí.']) {
    const out = await send(message, talk(reply), { history }); assert.deepEqual([out.calls, all(out), out.reply], [1, [], reply], `${message} → ${reply}`)
  }
  for (const [message, reply] of [['ponle de nombre Yoga suave con Ana al yoga', 'Listo, ahora se llama «Yoga suave con Ana».'], ['mueve el yoga a las 8', 'Listo, moví «Yoga» a las 20:00.']]) assert.equal(onlySaid(reply, message, { events, tasks, history: draft }), true, message)
})

test('lo que queda no es lo que quedó, y a esa hora pero otro día no es así', () => {
  const said = (message, reply) => onlySaid(reply, message, { events, tasks, history: [], today: '2026-12-29' })
  for (const [message, reply] of [['ya mandé el informe, qué me queda para hoy', 'Hoy te queda el yoga a las 19:00. El informe quedó atrasado.'], ['ya mandé el informe', '¡Bien hecho! Descansa un rato.'], ['ponme el yoga hoy a las 7', 'Listo, el yoga queda hoy a las 19:00.']]) assert.equal(said(message, reply), false, reply)
  for (const [message, reply] of [['mueve el yoga a las 8', 'Te queda para las 20:00.'], ['mueve el yoga para mañana', 'Listo, queda mañana a las 19:00.'], ['pasa el yoga al jueves', 'Listo, queda el jueves a las 19:00.'], ['me cancelaron todo', 'Entendido, lo saco de tu agenda.']]) assert.equal(said(message, reply), true, reply)
})

test('cada respuesta acepta lo suyo, y «déjalo» es que no', async () => {
  const takes = (message, offer) => !!acceptedAsk(message, offered('x', offer), { events, tasks }, { todayISO: '2026-12-29', currentTime24: '15:00' })
  const off = '¿Quito «Yoga», hoy a las 19:00?', move = '¿Muevo «Yoga» a las 20:00?', mark = '¿Marco «Enviar el informe» como hecho?'
  for (const [message, offer] of [['sí', off], ['quítalo', off], ['bórralo', off], ['muévelo', move], ['dale, hazlo', move], ['márcalo', mark], ['sí', mark], ['déjalo así', '¿Lo dejo así?']]) assert.equal(takes(message, offer), true, `${offer} ${message}`)
  for (const [message, offer] of [['déjalo', off], ['déjalo así', off], ['muévelo', off], ['bórralo', move], ['déjalo', move], ['bórralo', mark], ['muévelo', mark], ['cancélalo', 'Me faltó esto: «mueve el yoga a las 8». ¿Lo hago?']]) assert.equal(takes(message, offer), false, `${offer} ${message}`)
  for (const message of ['no', 'déjalo', 'mejor déjalo así', 'nada', 'no, gracias', 'da lo mismo']) { assert.equal(leavesIt(message, offered('x', off)), true, message); assert.equal((await send(message, talk('Hecho.'), { history: offered('ya no voy al yoga', `Todavía no cambié nada. ${off}`) })).reply, 'Dale, lo dejo así.', message) }
  // El sí a lo que se ofrece trae lo que hace falta.
  const gone = say => wirePlan([wireAction({ type: 'delete_event', targetEventId: 'yog', title: '', durationMinutes: 0, sourceText: say })], { mode: 'chat_with_action' })
  for (const message of ['sí', 'quítalo']) { const out = await send(message, gone(message), { history: offered('ya no voy al yoga', `Todavía no cambié nada. ${off}`) }); assert.deepEqual([out.calls, all(out).map(action => [action.type, action.id])], [1, [['delete_event', 'yog']]], message) }
})
