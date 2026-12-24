import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { TOPICS, dayHours, gettingToKnow, knowMeNote, memoryKeyFor, missingTopics, nextQuestion, tellsAboutLife, topicOf } from '../api/_lib/knowMe.js'
import { freeSlots } from '../api/_lib/novaAdvice.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { NOW, ask, days } from './helpers/novaPerfect.js'
import { wireAction } from './helpers/novaFixtures.js'

const start = 'Quiero que me conozcas mejor. Hazme una pregunta corta a la vez.'
const chat = (...lines) => lines.map((content, index) => ({ role: index % 2 ? 'assistant' : 'user', content, at: NOW - (lines.length - index) * 20000 }))
const memory = (memoryKey, memoryValue, extra) => ({ type: 'save_memory', sourceText: '', memoryKey, memoryValue, memoryCategory: null, confidence: 'high', ...extra })
const plan = (actions, reply = '', extra) => ({ mode: actions.length ? 'chat_with_action' : 'chat_only', actions, needsClarification: false, clarificationQuestion: null, userConfirmationText: reply, ...extra })
const tell = (message, plan, extra) => ask(message, { ...plan, actions: plan.actions.map(action => ({ ...action, sourceText: message })) }, extra)
const saved = out => out.actions.filter(action => action.type === 'save_memory').map(action => `${action.memory.key} = ${action.memory.value}`)

test('la charla para conocerla empieza, sigue mientras Focus pregunta y termina cuando ella quiere', () => {
  for (const text of [start, 'conóceme', 'pregúntame cosas para conocerme mejor', 'hazme preguntas sobre mí']) assert.equal(gettingToKnow(text), 'starts', text)
  for (const text of ['¿qué tengo mañana?', 'quiero conocer París', 'agenda conocer a mi sobrina mañana a las 5', 'no quiero que me conozcas, eso es todo']) assert.equal(gettingToKnow(text), null, text)
  const talk = chat(start, '¿A qué te dedicas?', 'estudio publicidad', 'Recordaré esto: «Estudias publicidad».\n¿Qué quieres lograr?')
  for (const text of ['titularme', 'no sé', 'en marzo', 'mi hermano Tomás']) assert.equal(gettingToKnow(text, talk), 'goes', text)
  for (const text of ['ya, eso es todo por ahora', 'gracias', 'no más preguntas', 'basta']) assert.equal(gettingToKnow(text, talk), 'ends', text)
  // Ya se cerró, o Focus pasó a otra cosa: un mensaje nuevo es un mensaje cualquiera.
  assert.equal(gettingToKnow('mañana dentista a las 11', [...talk, ...chat('eso es todo', 'Gracias por contarme.')]), null)
  assert.equal(gettingToKnow('sí', chat(start, 'Rindes en la mañana: estudia mañana a las 9. ¿Te lo agendo?')), null)
})

test('se pregunta lo que falta, en orden y sin insistir', () => {
  assert.equal(missingTopics([]).length, TOPICS.length)
  const known = ['ocupacion_estudios: Estudias publicidad', 'gente_tomas: Tomás es tu hermano', 'Preferencia: Te gusta el jazz', 'despertar: Te levantas a las 07:00']
  assert.deepEqual(missingTopics(known).map(topic => topic.id), ['lugar', 'metas', 'energia', 'horario', 'cuesta', 'libre'])
  assert.equal(nextQuestion({ memories: known }), '¿En qué ciudad vives?')
  known.push('lugar_ciudad: Vives en Valdivia')
  assert.equal(nextQuestion({ memories: known }), '¿Qué te gustaría lograr en los próximos meses?')
  // Contestó «no sé»: aunque la pregunta tuviera otras palabras, no vuelve.
  assert.equal(nextQuestion({ memories: known, history: chat(start, 'Dale. ¿Cuál es tu meta más importante?') }), '¿En qué momento del día rindes mejor?')
  const note = knowMeNote('goes', { memories: known, history: chat(start, '¿Qué quieres lograr en los próximos meses?') })
  assert.match(note, /Temas que faltan, en orden: energia .*; horario .*; cuesta .*; libre/); assert.doesNotMatch(note, /orden:.*metas \(/)
  assert.match(knowMeNote('goes', { memories: TOPICS.map(topic => `${topic.id}_x: algo`) }), /UNA propuesta concreta/)
  for (const topic of TOPICS) assert.ok(topic.asks.test(topic.ask.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()), topic.id)
  assert.equal(topicOf('meta_titularse').id, 'metas'); assert.equal(topicOf('otro_dato'), null); assert.equal(topicOf('GENTE'). id, 'gente')
})

test('lo que contesta se guarda por separado y la charla sigue con otra pregunta', async () => {
  const history = chat(start, '¿A qué te dedicas?')
  const out = await tell('soy enfermera y trabajo por turnos', plan([memory('ocupacion_enfermera', 'Eres enfermera'), memory('horario_turnos', 'Trabajas por turnos')]), { history })
  assert.equal(out.calls, 1); assert.deepEqual(saved(out), ['ocupacion_enfermera = Eres enfermera', 'horario_turnos = Trabajas por turnos'])
  assert.deepEqual(out.actions.map(action => action.memory.category), ['academicContext', 'schedulingRule'])
  assert.equal(out.follow_up_question, '¿En qué ciudad vives?', 'La IA se quedó callada: sigue lo que falta')
  const own = await tell('cocinar', plan([memory('gustos_cocinar', 'Te gusta cocinar')], 'Qué rico. ¿Qué es lo que más cocinas?'), { history: chat(start, '¿Qué te gusta hacer en tu tiempo libre?') })
  assert.deepEqual(saved(own), ['gustos_cocinar = Te gusta cocinar']); assert.equal(own.follow_up_question, 'Qué rico. ¿Qué es lo que más cocinas?')
  // La pregunta que sigue no es una duda sobre lo que contó.
  const asked = await tell('titularme este año', plan([memory('metas_titularse', 'Quieres titularte este año')], 'Buena meta.', { mode: 'clarification', needsClarification: true, clarificationQuestion: '¿Para qué mes?' }), { history: chat(start, '¿Qué quieres lograr?') })
  assert.deepEqual(saved(asked), ['metas_titularse = Quieres titularte este año']); assert.equal(asked.follow_up_question, 'Buena meta. ¿Para qué mes?')
  const unsure = await tell('no sé', plan([], 'Está bien.'), { history: chat(start, '¿Qué quieres lograr en los próximos meses?') })
  assert.equal(unsure.actions.length, 0); assert.equal(unsure.reply, 'Está bien. ¿A qué te dedicas: estudias, trabajas o las dos cosas?')
  const end = await tell('eso es todo', plan([], 'Gracias por contarme. Voy a cuidar tus mañanas.'), { history })
  assert.doesNotMatch(end.reply, /\?/)
})

test('lo que cuenta de pasada también se guarda, y nadie más lo inventa', async () => {
  const wake = await tell('me levanto a las 6 porque entro a trabajar a las 8', plan([memory('ritmo_despertar', 'Te levantas a las 06:00 porque entras a trabajar a las 08:00')]))
  assert.equal(wake.calls, 1); assert.deepEqual(saved(wake), ['ritmo_despertar = Te levantas a las 06:00 porque entras a trabajar a las 08:00'])
  const said = await tell('normalmente me acuesto a las once y media', plan([memory('ritmo_dormir', 'Te acuestas a las 11 y media')]))
  assert.equal(saved(said).length, 1)
  const invented = await tell('mañana dentista a las 11', plan([memory('gustos_futbol', 'Te gusta jugar fútbol los domingos')], 'Anotado.'))
  assert.equal(saved(invented).length, 0)
  const question = await tell('¿me gusta el jazz?', plan([memory('gustos_jazz', 'Te gusta el jazz')], 'No me lo has contado.'), { history: chat(start, '¿A qué te dedicas?') })
  assert.equal(saved(question).length, 0)
  const secret = await tell('mi contraseña del banco es gato', plan([memory('otro_clave', 'Tu contraseña del banco es gato')], 'Eso no lo guardo.'), { history: chat(start, '¿A qué te dedicas?') })
  assert.equal(secret.actions.length, 0)
})

test('contar algo de su vida no crea tareas ni eventos, y pedirlo sí', async () => {
  const history = chat(start, '¿Qué es lo que más te cuesta en el día a día?'), said = 'acordarme de las cosas del colegio de los niños'
  const task = { type: 'create_task', sourceText: said, targetTaskId: null, title: 'Cosas del colegio', dateISO: null, time: null, priority: 'Media', confidence: 'high' }
  const right = memory('cuesta_colegio', 'Te cuesta acordarte de las cosas del colegio de los niños', { sourceText: said })
  const out = await ask(said, [plan([task]), plan([right])], { history })
  assert.equal(out.calls, 2); assert.deepEqual(out.actions.map(action => action.type), ['save_memory'])
  const stubborn = await ask(said, plan([task]), { history })
  assert.deepEqual(stubborn.actions, []); assert.match(stubborn.reply, /\?$/)
  const asked = 'recuérdame comprar la cartulina', real = await ask(asked, plan([{ ...task, sourceText: asked, title: 'Comprar la cartulina' }]), { history })
  assert.deepEqual(real.actions.map(action => action.type), ['add_task'])
  // La hora de levantarse queda en su tema aunque la IA la llame horario.
  const wake = await tell('como a las 7 y media', plan([memory('horario_levantarse', 'Sueles levantarte alrededor de las 07:30')]), { history: chat(start, '¿A qué hora te levantas?') })
  assert.deepEqual(saved(wake), ['ritmo_levantarse = Sueles levantarte alrededor de las 07:30'])
})

test('las horas de la persona deciden cuándo se le ofrece algo', () => {
  const usual = [480, 1320]
  assert.deepEqual(dayHours([], usual), usual)
  assert.deepEqual(dayHours(['ritmo_despertar: Te levantas a las 06:00 porque entras a trabajar a las 08:00', 'ritmo_dormir: Te acuestas a las 22:00'], usual), [420, 1260])
  assert.deepEqual(dayHours(['ritmo: Te levantas alrededor de las 07:30 y te duermes cerca de las 00:00'], usual), [510, 1380])
  assert.deepEqual(dayHours(['ritmo_dormir: Te duermes a las 09:00'], usual), usual, 'Un turno de noche no cabe en un tramo')
  const context = buildDateContext(NOW, 'America/Santiago'), slots = memories => JSON.stringify(freeSlots([], context, '', memories))
  assert.match(slots([]), /08:00/); assert.doesNotMatch(slots(['ritmo: Te levantas a las 10:00']), /08:00/); assert.match(slots(['ritmo: Te levantas a las 10:00']), /11:00/)
})
test('en esa charla también se agenda lo que pide', async () => {
  const history = chat(start, '¿A qué te dedicas?')
  const event = (sourceText, title, dateISO, time) => wireAction({ type: 'create_event', sourceText, title, dateISO, time })
  const dentist = 'tengo dentista el viernes a las 4', bread = 'tengo que comprar pan'
  const friday = await ask(dentist, plan([event(dentist, 'Dentista', days.viernes, '16:00')]), { history })
  assert.ok(friday.actions.some(action => action.type === 'add_event'), JSON.stringify(friday))
  const task = await ask(bread, plan([{ type: 'create_task', sourceText: bread, targetTaskId: null, title: 'Comprar pan', dateISO: null, time: null, priority: 'Media', confidence: 'high' }]), { history })
  assert.deepEqual(task.actions.map(action => action.type), ['add_task'])
  // Contestar una pregunta sobre su agenda no es contar su vida.
  for (const question of ['¿A qué hora quieres que te avise el viernes?', '¿Te agendo una hora de gimnasio el viernes a las 18:00?', '¿Qué día es la prueba?'])
    assert.equal(gettingToKnow('a las 9', chat(start, question)), null, question)
  assert.equal(gettingToKnow('a las 7', chat(start, '¿A qué hora te levantas?')), 'goes')
})

test('un pedido corto se agenda aunque Focus acabe de preguntar otra cosa', async () => {
  const history = chat(start, '¿A qué te dedicas: estudias, trabajas o las dos cosas?')
  const event = (sourceText, title, time) => wireAction({ type: 'create_event', sourceText, title, dateISO: days.hoy, time })
  const doctor = await ask('médico a las 4 de la tarde', plan([event('médico a las 4 de la tarde', 'Médico', '16:00')]), { history })
  assert.equal(doctor.calls, 1); assert.deepEqual(doctor.actions.map(action => action.type), ['add_event'])
  const bread = await ask('comprar pan', plan([wireAction({ title: 'Comprar pan', sourceText: 'comprar pan' })]), { history })
  assert.deepEqual(bread.actions.map(action => action.type), ['add_task'])
  // Lo que no era para agendar tampoco vuelve como propuesta, ni se dice «Anotado» sin haber anotado.
  const energy = chat(start, 'Anoté Médico. ¿En qué momento del día rindes mejor?')
  const again = await ask('en la noche', { ...plan([]), mode: 'proposal', proposed_actions: [event('en la noche', 'Médico', '16:00')], userConfirmationText: 'Anotado. ¿Qué te gusta hacer?' }, { history: energy })
  assert.deepEqual([...again.actions, ...again.proposed_actions || []], [])
  assert.doesNotMatch(again.reply, /Anotado/); assert.match(again.reply, /\?/)
  for (const [text, question, time] of [['a las 7 de la tarde', '¿A qué hora entrenas?', true], ['como a las 7 y media', '¿A qué hora te levantas?', true], ['trabajo de 9 a 6', '¿A qué te dedicas?', true],
    ['terminar la tesis', '¿Qué te gustaría lograr?', false], ['comprar cosas y no ordenarlas', '¿Qué es lo que más te cuesta en el día a día?', false], ['mis papás', '¿Quiénes son las personas más importantes para ti?', false]])
    assert.ok(tellsAboutLife(text, chat(start, question), time), text)
  for (const [text, time] of [['a las 6 voy al gimnasio', true], ['reunión con Ana a las 5 de la tarde', true], ['tengo prueba de cálculo a las 10', true], ['llamar al banco', false]])
    assert.ok(!tellsAboutLife(text, history, time), text)
})

test('la charla llega al final aunque el chat solo mande los últimos veinte mensajes', () => {
  const answers = ['estudio publicidad', 'en Valdivia', 'titularme', 'en la mañana', 'lunes y miércoles de 10 a 1', 'mi hermano Tomás', 'la fotografía', 'a las 7 y a las 12', 'dejar todo para el final', 'los domingos']
  const history = [...chat(start, TOPICS[0].ask)]
  answers.forEach((answer, index) => {
    assert.equal(gettingToKnow(answer, history.slice(-20), NOW), 'goes', `respuesta ${index + 1}`)
    history.push({ role: 'user', content: answer, at: NOW }, { role: 'assistant', content: 'Recordaré esto: «algo».', at: NOW }, { role: 'assistant', content: `Qué bien. ${TOPICS[index + 1]?.ask || '¿Te lo agendo?'}`, at: NOW })
  })
  assert.equal(gettingToKnow('sí', history.slice(-20), NOW), null)
  // Al otro día es otra conversación, y una sola pregunta suelta no es una charla.
  assert.equal(gettingToKnow('médico a las 4', chat(start, TOPICS[0].ask), NOW + 24 * 3600_000), null)
  assert.equal(gettingToKnow('en la mañana', chat('organiza mi semana', '¿En qué momento del día rindes mejor?')), null)
})

test('un oficio no es un horario, ni rendir en la noche es la hora de levantarse', () => {
  const missing = missingTopics(['ocupacion_garzon: Trabajas de garzón los fines de semana', `${memoryKeyFor('ritmo', 'Rindes mejor en la noche')}: Rindes mejor en la noche`]).map(topic => topic.id)
  assert.ok(missing.includes('horario') && missing.includes('ritmo') && !missing.includes('energia'), missing.join())
  assert.ok(!missingTopics(['ocupacion_x: Tienes ocupados los martes y jueves de 20:00 a 22:00']).some(topic => topic.id === 'horario'))
  assert.ok(!missingTopics(['ocupacion_x: Trabajas de 9 a 18']).some(topic => topic.id === 'horario'))
  assert.equal(memoryKeyFor('ritmo_despertar', 'Te levantas a las 07:00'), 'ritmo_despertar')
})

test('contestar no es despedirse', () => {
  const talk = chat(start, '¿Qué te gusta hacer cuando tienes tiempo libre?')
  for (const text of ['dormir lo suficiente', 'ahorrar lo suficiente para viajar', 'me tengo que ir al trabajo a las 8 todos los días', 'el otro día empecé a correr y me encantó', 'no quiero contestar eso', 'nada'])
    assert.equal(gettingToKnow(text, talk), 'goes', text)
  for (const text of ['leer y cocinar, eso es todo', 'eso es todo', 'ya, gracias', 'mejor otro día', 'no quiero más preguntas', 'me tengo que ir', 'ya basta, muchas gracias'])
    assert.equal(gettingToKnow(text, talk), 'ends', text)
  // Preguntar por una costumbre no corta la charla ni da por contestado el horario.
  assert.equal(gettingToKnow('martes y jueves', chat(start, 'Buena. ¿Qué días entrenas?')), 'goes')
  assert.ok(missingTopics(['gustos_x: Te gusta entrenar']).some(topic => topic.id === 'horario'))
  assert.match(knowMeNote('goes', { memories: ['lugar_ciudad: Vives en Valdivia'], history: chat(start, '¿Qué días entrenas?') }), /horario \(/)
})

test('hablar de otra cosa «mía» no empieza la charla', () => {
  for (const text of ['te cuento de mi semana: el lunes tengo dentista a las 4', 'hazme preguntas para mi prueba de historia', 'pregúntame cosas de mi examen', 'el sábado a las 5 vienen a conocerme mis suegros'])
    assert.equal(gettingToKnow(text), null, text)
  for (const text of ['te cuento de mí: estudio publicidad', 'quiero que me conozcas un poco más', 'hazme preguntas para conocerme', 'quiero contarte sobre mi vida', 'pregúntame cosas sobre mí'])
    assert.equal(gettingToKnow(text), 'starts', text)
})

test('un gusto no contesta otro tema y una meta no es su hora', () => {
  assert.deepEqual(missingTopics(['gustos_amigos: Te gusta salir con tus amigos', 'gustos_aire: Te gusta estar al aire libre']).length, TOPICS.length - 1)
  assert.ok(missingTopics(['cuesta_x: Te cuesta levantarte temprano', 'metas_x: Quieres levantarte a las 06:00']).some(topic => topic.id === 'ritmo'))
  assert.ok(!missingTopics(['ocupacion_x: Eres enfermera y trabajas por turnos']).some(topic => topic.id === 'horario'))
  const usual = [480, 1320]
  assert.deepEqual(dayHours(['ritmo_finde: Los fines de semana te levantas a las 11:00', 'metas_x: Quieres levantarte a las 06:00', 'ritmo_despertar: Te levantas a las 07:00'], usual), [480, 1320])
  assert.deepEqual(dayHours(['ritmo_finde: Los fines de semana te levantas a las 11:00'], usual), usual)
  assert.deepEqual(dayHours(['ritmo: Te levantas temprano y te acuestas a las 11'], usual), [480, 1320])
  assert.deepEqual(dayHours(['ritmo_lunes: Los lunes te levantas a las 05:00', 'ritmo: De lunes a viernes te levantas a las 09:00'], usual), [600, 1320])
  assert.deepEqual(dayHours(['ritmo: Te levantas temprano porque entras a trabajar a las 8'], usual), usual)
  assert.deepEqual(dayHours(['ritmo: Te levantas a las 7 y te acuestas a las 10'], usual), [480, 1260])
})

test('lo que cuenta antes de preguntar se guarda, y corregir u olvidar encuentra lo que ya sabía', async () => {
  const gift = await tell('Cata es mi polola, ¿qué le regalo?', plan([memory('gente_cata', 'Cata es tu polola', { memoryCategory: 'personAlias' })], 'Algo que hable de ustedes.'))
  assert.deepEqual(saved(gift), ['gente_cata = Cata es tu polola'])
  const nurse = await tell('soy enfermera, ¿qué más quieres saber?', plan([memory('ocupacion_enfermera', 'Eres enfermera')], 'Qué lindo. ¿Qué te gustaría lograr?'), { history: chat(start, '¿A qué te dedicas?') })
  assert.deepEqual(saved(nurse), ['ocupacion_enfermera = Eres enfermera'])
  const study = await tell('estudio psicología', plan([memory('ocupacion_estudios', 'Estudias psicología')], 'Qué interesante. ¿Qué te gustaría lograr?'), { history: chat(start, '¿A qué te dedicas?') })
  assert.deepEqual(saved(study), ['ocupacion_estudios = Estudias psicología'])
  const later = await tell('ahora me levanto a las 8', plan([memory('despertar', 'Te levantas a las 08:00')]), { userMemories: ['despertar: Te levantas a las 07:00'] })
  assert.deepEqual(saved(later), ['despertar = Te levantas a las 08:00'])
  const boss = await tell('Juan Pablo ahora es mi jefe', plan([memory('juan_pablo', 'Juan Pablo es tu jefe', { memoryCategory: 'personAlias' })]), { userMemories: ['juan pablo: Juan Pablo (coordinador)'] })
  assert.deepEqual(saved(boss), ['juan pablo = Juan Pablo es tu jefe'])
  const said = 'olvida que Tomás es mi hermano'
  const forget = await tell(said, plan([wireAction({ type: 'forget_memory', memoryKey: 'gente_tomas' })]), { userMemories: ['gente_tomas: Tomás es tu hermano'] })
  const two = await tell('olvida que trabajo', plan([wireAction({ type: 'forget_memory', memoryKey: 'ocupacion_trabajo' })]), { userMemories: ['ocupacion_trabajo: Trabajas', 'horario_turnos: Trabajas por turnos'] })
  assert.deepEqual([...two.actions, ...two.proposed_actions || []].map(action => action.memory?.key), ['ocupacion_trabajo'])
  assert.deepEqual([...forget.actions, ...forget.proposed_actions || []].map(action => action.memory?.key), ['tomás es tu hermano'])
})

test('la app y el servidor usan los mismos temas, en el mismo orden', () => {
  const swift = readFileSync(new URL('../ios-native/Focus/Models/KnowMe.swift', import.meta.url), 'utf8')
  const inApp = swift.match(/enum AboutTopic[^{]*\{\s*case ([^\n]+)/)[1].split(',').map(name => name.trim())
  assert.deepEqual(inApp, (Array.isArray(TOPICS) ? TOPICS : Object.values(TOPICS)).map(topic => topic.id))
})
