// «Sigue a Colo-Colo»: Focus mira temas por la persona y le escribe solo si pasa algo.
import test from 'node:test'
import assert from 'node:assert/strict'
import { asksToFollow, followNote, followedTopics, stopsFollowing, topicIntent, topicOfTheDay } from '../api/_lib/topics.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { selectNovaRoutes } from '../api/_lib/novaRouter.js'
import { prepareNovaRoute } from '../api/_lib/novaRuntime.js'
import { missingTopics, topicOf } from '../api/_lib/knowMe.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { ask } from './helpers/novaPerfect.js'

test('se reconoce cuando pide seguir algo, y no cuando «sigue» quiere decir otra cosa', () => {
  for (const text of ['sigue a Colo-Colo', 'quiero que sigas a la Universidad de Chile', 'quiero seguir a Bad Bunny', 'Sígueme a los Lakers', 'puedes seguir la Fórmula 1 por mí?',
    'avísame cuando juegue la Roja', 'avísame si hay conciertos de Karol G', 'mantenme al tanto de la NBA', 'cuéntame cuando salga la nueva temporada', 'sigue la Champions',
    'me avisas cuando juegue la Roja?', 'quiero que me avises cuando saque disco nuevo', 'avísame cuando haya conciertos de Karol G', 'dime cuando saque algo nuevo Bad Bunny', 'cuéntame si anuncian fechas de Coldplay'])
    assert.ok(asksToFollow(text), text)
  for (const text of ['sigue así', 'sigue con el plan', 'sigue a las 5', 'sigamos mañana', '¿qué sigue?', 'avísame cuando falten 10 minutos', 'avísame a las 6 para ir al partido', 'quiero seguir estudiando', 'ya sigue la reunión', 'mi papá sigue enfermo'])
    assert.ok(!asksToFollow(text), text)
  for (const text of ['deja de seguir a Colo-Colo', 'ya no quiero seguir la NBA', 'no me sigas más a los Lakers', 'quiero que dejes de seguir a Bad Bunny']) assert.ok(stopsFollowing(text), text)
  for (const text of ['no quiero dejar de estudiar', 'sigue a Colo-Colo']) assert.ok(!stopsFollowing(text), text)
})

test('la indicación va solo cuando viene al caso y la app sabe seguir temas', () => {
  const said = (message, extra) => {
    const { body } = sanitizeNovaRequest({ message, clientNow: Date.parse('2026-12-24T13:10:00Z'), clientTimezone: 'America/Santiago', topics: true, ...extra })
    return JSON.stringify(prepareNovaRoute(body, buildDateContext(body.clientNow, body.clientTimezone), selectNovaRoutes(body)[0]))
  }
  assert.match(said('sigue a Colo-Colo'), /memoryKey=tema_<nombre>/)
  assert.doesNotMatch(said('sigue a Colo-Colo', { topics: undefined }), /memoryKey=tema_<nombre>/, 'una versión anterior no sabe seguir temas')
  assert.doesNotMatch(said('gimnasio mañana a las 7'), /memoryKey=tema_<nombre>/)
  const five = ['uno', 'dos', 'tres', 'cuatro', 'cinco'].map(name => `tema_${name}: Tema que sigues: ${name}`)
  const asked = [{ role: 'user', content: 'sigue a Colo-Colo' }, { role: 'assistant', content: 'Ya sigo 5 temas por ti: uno, dos, tres, cuatro, cinco. ¿Cuál cambio?' }]
  assert.match(followNote('deja el tres', five, asked), /forget_memory.*save_memory/)
  assert.deepEqual(topicIntent('el tres', asked), { follows: true, stops: true })
  assert.deepEqual(topicIntent('el tres', [{ role: 'assistant', content: 'Sigo a Colo-Colo por ti.' }]), { follows: false, stops: false })
  assert.match(followNote('deja de seguir a Colo-Colo', five), /forget_memory/)
})

const save = (key, value, sourceText) => wireAction({ type: 'save_memory', memoryKey: key, memoryValue: value, memoryCategory: 'preference', sourceText })
test('lo que pide seguir se guarda aunque el nombre completo no lo haya dicho, y se puede dejar de seguir', async () => {
  const out = await ask('sigue a la católica', wirePlan([save('tema_universidad_catolica', 'Tema que sigues: Universidad Católica (equipo)', 'sigue a la católica')]), { topics: true })
  assert.deepEqual(out.actions.map(action => [action.type, action.memory.key, action.memory.value]), [['save_memory', 'tema_universidad_catolica', 'Tema que sigues: Universidad Católica (equipo)']], JSON.stringify(out))
  const loose = await ask('sigue a los lakers', wirePlan([save('tema_lakers', 'Sigues a Los Angeles Lakers (equipo).', 'sigue a los lakers')]), { topics: true })
  assert.equal(loose.actions[0]?.memory.value, 'Tema que sigues: Los Angeles Lakers (equipo)')
  // Con cinco, pregunta cuál cambia; al contestar, deja uno y sigue el otro.
  const five = ['Uno', 'Dos', 'Tres', 'Cuatro', 'Cinco'].map(name => `tema_${name.toLowerCase()}: Tema que sigues: ${name} (artista)`)
  const sixth = await ask('sigue a los lakers', wirePlan([save('tema_lakers', 'Tema que sigues: Lakers (equipo)', 'sigue a los lakers')]), { topics: true, userMemories: five })
  assert.equal(sixth.reply, 'Ya sigo 5 temas por ti: Cinco, Cuatro, Dos, Tres, Uno. ¿Cuál cambio?', JSON.stringify(sixth))
  assert.equal(sixth.actions.length, 0)
  const swap = await ask('el tres', wirePlan([save('tema_lakers', 'Tema que sigues: Lakers (equipo)', 'el tres'), wireAction({ type: 'forget_memory', memoryKey: 'tema_tres', sourceText: 'el tres' })]),
    { topics: true, userMemories: five, history: [{ role: 'user', content: 'sigue a los lakers' }, { role: 'assistant', content: sixth.reply }] })
  assert.deepEqual((swap.actions || []).map(action => [action.type, action.memory.key]), [['forget_memory', 'tema_tres'], ['save_memory', 'tema_lakers']], JSON.stringify(swap))
  // La IA lo rotula a veces como descartar una propuesta, y no hay ninguna: se hace igual, sin pedir que confirme.
  const known = { topics: true, userMemories: ['tema_colo_colo: Tema que sigues: Colo-Colo (equipo)', 'gente_ana: Ana es tu hermana'] }
  for (const mode of ['chat_with_action', 'proposal_discard']) {
    const stop = await ask('ya no quiero seguir a Colo-Colo', wirePlan([wireAction({ type: 'forget_memory', memoryKey: 'tema_colo_colo', sourceText: 'ya no quiero seguir a Colo-Colo' })], { mode, userConfirmationText: mode === 'proposal_discard' ? '¿Confirmas que quieres dejar de seguir a Colo-Colo?' : '' }), known)
    assert.equal(stop.mode, 'chat_with_action', JSON.stringify(stop))
    assert.deepEqual(stop.actions.map(action => [action.type, action.memory.key]), [['forget_memory', 'tema_colo_colo']], JSON.stringify(stop))
  }
  // Olvidar algo de su vida sí se confirma, aunque lo diga con «dejar de seguir».
  const person = await ask('ya no quiero seguir a Ana', wirePlan([wireAction({ type: 'forget_memory', memoryKey: 'gente_ana', sourceText: 'ya no quiero seguir a Ana' })], { mode: 'chat_with_action' }), known)
  assert.equal((person.actions || []).length, 0, JSON.stringify(person))
})

test('los temas no cuentan como algo que Focus sabe de la persona, y toca uno por vez', () => {
  const memories = ['tema_inter: Tema que sigues: Inter (equipo)', 'tema_bad_bunny: Tema que sigues: Bad Bunny (artista).']
  assert.deepEqual(followedTopics(memories), ['Bad Bunny (artista)', 'Inter (equipo)'])
  assert.equal(topicOf('tema_inter'), null)
  assert.equal(missingTopics(memories).length, missingTopics([]).length)
  assert.equal(topicOfTheDay(memories.slice(0, 1), '2026-12-24'), 'Inter (equipo)')
  assert.notEqual(topicOfTheDay(memories, '2026-12-24'), topicOfTheDay(memories, '2026-12-25'))
})
