// «Avísale a Paula que no puedo ir»: Focus escribe el mensaje y la app lo deja a un toque de mandarse.
import test from 'node:test'
import assert from 'node:assert/strict'
import { letterAsk, letterNote, letterOf } from '../api/_lib/letterAsk.js'
import { ask, NOW } from './helpers/novaPerfect.js'
import { wirePlan } from './helpers/novaFixtures.js'

const asked = (message, extra = {}) => letterAsk(message, { letters: true, history: [], lastLetter: null, ...extra })

test('reconoce para quién es, con sus palabras', () => {
  for (const [message, to] of Object.entries({
    'Avísale a Paula que mañana no puedo ir a la reunión': 'Paula', 'Escríbele a Diego que hoy llego tarde': 'Diego', 'Dile a mi mamá que ya voy': 'mi mamá', 'Oye Focus, dile a Ana que venga a las 5': 'Ana',
    'Pregúntale a Tomás si viene el sábado': 'Tomás', 'Mándale un WhatsApp a Diego diciendo que llego tarde': 'Diego', 'Mándale a la abuela un saludo de cumpleaños': 'la abuela', 'Escríbeme un saludo de cumpleaños para Ana': 'Ana',
    'Redáctame una disculpa para mi jefe': 'mi jefe', '¿Cómo le digo a mi jefe que no puedo ir?': 'mi jefe', '¿Qué le respondo a Nico?': 'Nico', 'Ayúdame a escribirle a Pía que no alcanzo a llegar': 'Pía', 'Recuérdale a Diego que traiga el libro': 'Diego',
    'Avísale al dentista que voy atrasado': 'el dentista', 'escribe un mensaje corto para la mamá de Leo': 'la mamá de Leo', 'Respóndele a Juan Pérez que sí, a las 4': 'Juan Pérez', 'Pídele a Marta que me mande la receta': 'Marta',
    'Escribe un saludo para Ana de cumpleaños': 'Ana', 'Mándale un mensaje a Juan Pérez diciendo que gracias': 'Juan Pérez',
  })) assert.equal(asked(message)?.to, to, message)
})
test('lo que es para anotar, para después o para otra cosa sigue como estaba', () => {
  for (const message of ['Recuérdame avisarle a Paula que no puedo ir', 'Avísame a las 5', 'Avísale mañana a Ana que no voy', 'Avisarle a Paula mañana a las 5', 'Escribir el informe', 'Tengo que escribirle a Diego', 'Tengo que avisarle a Ana que no voy', 'No olvidar decirle a Ana que traiga pan', 'Dile adiós a la pereza',
    'Mándame el resumen de la semana', 'Escríbeme un resumen de mi semana', 'Llama a mi mamá', 'Reunión con Paula a las 5', 'Prepárame un plan para la semana', 'Escribe un poema sobre el mar', 'Recuérdame mandarle el informe a Ana', '¿cómo le va a Ana?',
    'Anota que Ana me pidió el libro', 'Agenda escribirle a Ana mañana', 'Pídeme un Uber a la casa', 'Pregúntame algo', 'Dime qué tengo mañana', 'Dile a la reunión que no', 'Enviar el informe a Ana a las 4', 'cuéntame de Valparaíso', 'Más corto']) assert.equal(asked(message), null, message)
})
test('sin la app nueva, o con una propuesta en pantalla, nada cambia', () => {
  assert.equal(letterAsk('Avísale a Paula que no puedo ir', { letters: false }), null)
  assert.equal(asked('Avísale a Paula que no puedo ir', { pendingProposal: { id: 'x' } }), null)
  assert.equal(letterNote(null), '')
})
test('«más corto» es sobre el que acaba de escribir', () => {
  for (const message of ['más corto', 'Hazlo más formal', 'otra versión', 'en inglés', 'agrégale que llevo el postre', 'sin emojis']) assert.deepEqual(asked(message, { lastLetter: 'Ana' }), { to: 'Ana', again: true }, message)
  assert.equal(asked('¿qué tengo mañana?', { lastLetter: 'Ana' }), null)
  assert.equal(asked('más corto', { lastLetter: null }), null)
})
test('se manda solo el mensaje, aunque la IA le ponga algo antes', () => {
  const body = reply => ({ mode: 'chat_only', actions: [], proposed_actions: [], reply })
  assert.deepEqual(letterOf({ to: 'Diego' }, body('No puedo enviar mensajes, pero puedes escribirle: «Hola, Diego. Hoy llegaré tarde».')), { to: 'Diego', text: 'Hola, Diego. Hoy llegaré tarde' })
  assert.deepEqual(letterOf({ to: 'Ana' }, body('¡Feliz cumpleaños, Ana! Que lo pases muy bien.')), { to: 'Ana', text: '¡Feliz cumpleaños, Ana! Que lo pases muy bien.' })
  assert.equal(letterOf({ to: 'Ana' }, body('No puedo enviar mensajes.')), null)
  assert.equal(letterOf({ to: 'Ana' }, { ...body('Hola, Ana'), mode: 'clarification' }), null)
  assert.equal(letterOf(null, body('Hola, Ana')), null)
})
test('el camino completo: la nota llega a la IA y la respuesta trae el mensaje aparte', async () => {
  const plan = wirePlan([], { mode: 'chat_only', userConfirmationText: 'Hola, Paula. Mañana no voy a poder ir a la reunión.' })
  const result = await ask('Avísale a Paula que mañana no puedo ir a la reunión', plan, { letters: true })
  assert.match(JSON.stringify(result.sent), /Quiere un mensaje para Paula/)
  assert.deepEqual(result.letter, { to: 'Paula', text: 'Hola, Paula. Mañana no voy a poder ir a la reunión.' })
  const before = await ask('Avísale a Paula que mañana no puedo ir a la reunión', plan)
  assert.equal(before.letter, undefined)
  assert.doesNotMatch(JSON.stringify(before.sent), /Quiere un mensaje para/)
  assert.ok(NOW)
})
