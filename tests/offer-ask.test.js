import test from 'node:test'
import assert from 'node:assert/strict'
import { acceptedOffer, offerErrand, offerNote, saysYes } from '../api/_lib/offerAsk.js'
import { asksErrand, owedErrand } from '../api/_lib/errandAsk.js'
import { claimsDone } from '../api/_lib/novaContract.js'
import { clientText } from '../api/_lib/novaClientSafe.js'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const wrote = content => [{ role: 'assistant', content }], after = content => [{ role: 'user', content: 'tengo una prueba el jueves' }, { role: 'assistant', content }]
const PRACTICE = 'El miércoles tienes la prueba de inglés. ¿Te preparo unas preguntas para practicar?'
const RACES = 'Quieres correr 10 km. ¿Quieres que busque carreras cercanas y te entregue fechas e inscripciones?'

test('a yes is a yes, and «ya no» or «bueno, después» are not', () => {
  for (const said of ['sí', 'Si', 'dale', 'ya po', 'bueno', 'ok', 'porfa', 'claro que sí', 'sí, que sea corto', 'me encantaría', 'hazlo']) assert.ok(saysYes(said), said)
  for (const said of ['no', 'no gracias', 'ya no', 'bueno, después', 'mejor no', 'sí pero ahora no', 'gracias', '¿cuánto cuesta?', 'mañana tengo dentista', '']) assert.ok(!saysYes(said), said)
})

test('what Focus offered is delivered when the person says yes, without asking again', () => {
  assert.match(offerNote('sí', wrote(PRACTICE)), /entrégalo AHORA, completo.*sin consejos ni recomendaciones aparte/)
  assert.match(offerNote('Sí, hazlo', wrote(PRACTICE)), /entrégalo AHORA/)
  assert.match(offerNote('bueno', wrote('El viernes lo tienes libre. ¿Te ayudo a organizar una ida a Isla Negra?')), /propón ese día con horas/)
  // Lo que se busca en internet va como encargo; lo que se agenda, avisa o anota lo guarda la app; y sin un sí no hay nada que entregar.
  for (const [said, offer] of [['sí', RACES], ['sí', 'Hay un hueco hoy a las 11:30, ¿te lo agendo?'], ['sí', '¿Te aviso media hora antes?'], ['sí', '¿Te busco un hueco libre para el gimnasio?'],
    ['sí', '¿Qué te gustaría que te prepare?'], ['sí', '¿Cómo te fue en la entrevista?'], ['no gracias', PRACTICE], ['mañana tengo fútbol a las 8', PRACTICE]]) assert.equal(offerNote(said, wrote(offer)), '', `${said} ← ${offer}`)
  // Lo que se guarda en la app nunca se «entrega»: la IA contestaba «Alarma programada» sin haberla puesto.
  for (const offer of ['¿Te pongo una alarma a las 6:30?', '¿Te agrego una tarea para comprar el regalo?', '¿Te lo pongo hoy a las 19:00?', '¿Te lo paso al miércoles?', '¿Te aparto un rato mañana a las 18:00?', '¿Te bloqueo una hora mañana?', '¿Quieres que te despierte a las 8?',
    '¿Te la corro para las 21:30?', '¿Te armo un espacio mañana a las 20:00?', '¿Te la apunto para el jueves?', '¿La sumo a tus tareas?', '¿Te lo reagendo?', '¿Partimos una sesión de 25 minutos?']) assert.equal(offerNote('Sí, hazlo', wrote(`El miércoles entregas la maqueta. ${offer}`)), '', offer)
  for (const offer of ['¿Te dejo escrito un saludo?', '¿Te redacto un mensaje para confirmarla?']) assert.match(offerNote('Sí, hazlo', wrote(`Mañana es la reunión. ${offer}`)), /entrégalo AHORA.*si es mañana, dice «mañana»/, offer)
  // Una lista no es un mensaje: hablarle de mensajes hacía que la IA agregara uno.
  for (const offer of ['¿Te dejo escrita aquí la lista?', '¿Te doy ideas de regalo?', '¿Armo una lista de lo que falta?', '¿Te paso ideas de menú?']) assert.match(offerNote('Sí, hazlo', wrote(`Mañana es la reunión. ${offer}`)), /entrégalo AHORA.*recomendaciones aparte\. No le preguntes/, offer)
  // Un plan en mitad de una charla se arma con las reglas de los planes.
  assert.equal(offerNote('sí', after('¿Quieres que te arme un plan para la semana?')), '')
  assert.notEqual(offerNote('sí', after(PRACTICE)), '')
})

test('accepting a search always leaves it on its way, even if the AI only says it will', async () => {
  assert.ok(acceptedOffer('sí porfa', wrote(RACES)).searches); assert.ok(asksErrand('sí porfa', wrote(RACES)))
  assert.ok(!asksErrand('ya no, gracias', wrote(RACES)), 'decir que no nunca deja un encargo')
  assert.equal(offerErrand('sí', wrote(RACES)), 'Correr 10 km: carreras cercanas, con fechas e inscripciones')
  assert.equal(offerErrand('dale', wrote('Para el viaje a Valdivia, puedo comparar arriendos de autos y enviarte una lista con precios. ¿Quieres que lo haga?')), 'Para el viaje a Valdivia, arriendos de autos, con una lista con precios')
  const promise = wirePlan([], { userConfirmationText: 'Me encargo de buscar carreras cercanas y te aviso cuando tenga fechas.' })
  const kept = await ask('sí porfa', promise, { errands: true, history: wrote(RACES) })
  assert.deepEqual(kept.actions.map(action => [action.type, action.memory.key.startsWith('encargo_'), action.memory.value]), [['save_memory', true, 'Correr 10 km: carreras cercanas, con fechas e inscripciones']])
  // Lo que escribió la IA vale más que la frase armada.
  const own = await ask('sí porfa', wirePlan([wireAction({ type: 'save_memory', title: '', memoryKey: 'encargo_carreras', memoryValue: 'Carreras de 10 km en enero cerca de Valdivia, con inscripción y precio', memoryCategory: 'preference', sourceText: 'sí porfa' })]), { errands: true, history: wrote(RACES) })
  assert.deepEqual(own.actions.map(action => action.memory.value), ['Carreras de 10 km en enero cerca de Valdivia, con inscripción y precio'])
  const said = await ask('ya no, gracias', wirePlan([], { userConfirmationText: 'De acuerdo.' }), { errands: true, history: wrote(RACES) })
  assert.deepEqual([said.actions.length, said.reply], [0, 'De acuerdo.'])
})

test('«me encargo de buscarlo» without the errand is never left as an empty promise', () => {
  const owed = (message, reply, memories = []) => owedErrand({ message, history: [], reply, memories })?.memoryValue ?? null
  assert.equal(owed('búscame un gimnasio barato en Valdivia', 'Me encargo de buscarlo y te aviso.'), 'búscame un gimnasio barato en Valdivia')
  assert.equal(owed('¿cómo va lo del gimnasio?', 'Sigo en eso, te aviso cuando esté.', ['encargo_gimnasio: Un gimnasio. Lo estoy buscando.']), null)
  assert.equal(owed('voy a buscar a mi hermano a las 6', 'Te aviso cuando sea la hora.'), null, 'ir por alguien no es un encargo')
  assert.equal(owed('gracias', 'De nada. Voy a buscar siempre la mejor hora.'), null)
})

test('an English exercise is not a claim that something was completed', () => {
  assert.equal(claimsDone('Complete: “I have lived here ___ 2020.”'), false); assert.equal(claimsDone('Completé tu tarea.'), true)
  assert.equal(clientText('1. Complete the sentence: “I have lived here ___ 2020.”\nRespuesta: since', 'sí'), '1. Fill in the sentence: “I have lived here ___ 2020.”\nRespuesta: since')
  assert.equal(clientText('Completé tu tarea. ¿Seguimos?', 'gracias'), '¿Seguimos?')
})
