// «Borra a Pía de todo»: contestaba «No pude guardarlo: todavía no puedo hacerlo. ¿Me lo dices de otra forma?». La app no leía ningún olvido, porque el
// servidor lo mandaba sin su texto; y la IA traía un solo recuerdo, cuando ella pidió que saliera de todas partes.
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { forgetsEverything, leavesAll, outOfAll, whoLeaves, without } from '../api/_lib/outOfAll.js'
import { ask, days } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const userMemories = ['gente_pia: Pía es tu amiga', 'primas: Ana y Pía son tus primas', 'cumple_pia: Pía, tu amiga, cumple años el 12 de enero', 'rutina_yoga: Haces yoga los lunes']
const events = [{ id: 'e-almuerzo', title: 'Almuerzo con Pía', date: days.jueves, time: '1:00 PM' }, { id: 'e-cena', title: 'Cena con Ana y Pía', date: days.mañana, time: '8:00 PM' },
  { id: 'e-dentista', title: 'Dentista', date: days.mañana, time: '6:00 PM' }, { id: 'e-ensayo', title: 'Ensayo', subtitle: 'con Pía', date: days.viernes, time: '6:00 PM', repeats: 'todos los viernes' },
  { id: 'e-ensayo2', title: 'Ensayo', subtitle: 'con Pía', date: '2027-01-01', time: '6:00 PM', repeats: 'todos los viernes' }]
const tasks = [{ id: 't-regalo', label: 'Comprar regalo de Pía', done: false }, { id: 't-pan', label: 'Comprar pan', done: false }, { id: 't-llamar', label: 'Llamar a Leo y Pía', done: false }]
const agenda = { events, tasks, userMemories, repeats: true }
const changes = result => [...result.actions, ...result.proposed_actions || []].map(action => [action.type, action.id || action.memory.key, action.updates?.title || action.updates?.label || action.scope || (action.type === 'save_memory' ? action.memory.value : '')].filter(Boolean).join(' '))
const all = ['edit_event e-cena Cena con Ana', 'delete_event e-almuerzo', 'delete_event e-ensayo series', 'delete_task t-regalo', 'edit_task t-llamar Llamar a Leo', 'forget_memory gente_pia', 'save_memory primas Ana es tu prima', 'forget_memory cumple_pia']
const noAnswer = wirePlan([], { mode: 'chat_only', userConfirmationText: 'No debía preguntarle a la IA.' })

test('«borra a Pía de todo»: la agenda, las tareas y lo que Focus sabe de ella, todo a la vista antes de aplicar', async () => {
  for (const message of ['borra a pía de todo', 'Elimina a Pía de todos lados por favor', 'borra todo lo de Pía', 'bórrame todo lo que tenga que ver con Pía', 'borra a Pía de todo, ya no es mi amiga', 'saca a mi amiga de todas partes']) {
    const result = await ask(message, noAnswer, agenda)
    assert.deepEqual(changes(result), all, message)
    assert.equal(result.mode, 'proposal')
    assert.deepEqual(result.actions, [], 'Nada se borra sin que lo confirme')
    assert.equal(result.calls, 0, 'No gasta una consulta')
  }
  // Solo lo que Focus sabe: la agenda queda como está.
  assert.deepEqual(changes(await ask('olvida todo lo que sabes de Pía', noAnswer, agenda)), all.slice(-3))
  // Dos personas de una vez.
  assert.deepEqual(changes(await ask('borra a Pía y a Leo de todo', noAnswer, { ...agenda, userMemories: [] })), ['edit_event e-cena Cena con Ana', 'delete_event e-almuerzo', 'delete_event e-ensayo series', 'delete_task t-regalo', 'delete_task t-llamar'])
})

test('lo que no es sacar a alguien de todo lo sigue leyendo la IA', async () => {
  for (const message of ['borra todo lo de mañana', 'borra todo lo del lunes', 'borra a ella de todo', 'bórrala de todo', 'borra a Pía', 'borra todo', 'borra todo lo de la semana', 'quita las alarmas de todo', 'olvida que Pía es mi amiga',
    'borra a Pía de todo y agenda yoga a las 8', 'olvida todo lo que sabes de mí', 'borra el almuerzo con Pía']) assert.equal(leavesAll(message), null, message)
  // «El trabajo» no es alguien, y de Nico no hay nada.
  for (const message of ['borra todo lo del trabajo', 'borra a Nico de todo']) assert.equal(outOfAll({ ...agenda, message }), null, message)
  assert.deepEqual(whoLeaves('borra a Pía de todo y agenda yoga a las 8'), ['pia'])
  const isPia = text => / pia /.test(` ${text.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()} `)
  assert.deepEqual(['Cena con Pía y Ana', 'Cena con Ana, Pía y Leo', 'Juego con Leo, Pía e Inés', 'Cena con Pía'].map(text => without(text, isPia)), ['Cena con Ana', 'Cena con Ana y Leo', 'Juego con Leo e Inés', null])
})

test('ese «todo» nunca es todo lo que Focus sabe, ni la agenda entera', async () => {
  const everything = wirePlan([wireAction({ type: 'forget_memory', memoryKey: '__all__', sourceText: 'borra a Pía de todo' }), wireAction({ type: 'delete_event', targetEventId: 'e-dentista', title: 'Dentista', sourceText: 'borra a Pía de todo' }),
    wireAction({ type: 'delete_event', targetEventId: 'e-almuerzo', title: 'Almuerzo con Pía', sourceText: 'borra a Pía de todo' })], { mode: 'proposal' })
  const more = await ask('borra a Pía de todo y agenda yoga mañana a las 8', everything, agenda)
  assert.ok(more.calls > 0)
  assert.ok(!changes(more).some(change => /__all__|dentista/.test(change)), JSON.stringify(changes(more)))
  for (const message of ['olvida todo lo que sabes de mí', 'olvida todo', 'borra toda tu memoria', 'elimina todos mis recuerdos', 'olvida todo sobre mí por favor']) {
    assert.ok(forgetsEverything(message), message)
    const result = await ask(message, wirePlan([wireAction({ type: 'forget_memory', memoryKey: '__all__', sourceText: message })], { mode: 'proposal' }), agenda)
    assert.deepEqual([changes(result), result.mode], [['forget_memory __all__'], 'proposal'], message)
  }
  for (const message of ['borra todo', 'borra todo lo de mañana', 'bórrala de todo', 'borra a Pía de todo']) assert.ok(!forgetsEverything(message), message)
  assert.ok(forgetsEverything('todo', [{ role: 'assistant', content: '¿Qué quieres que olvide exactamente?' }]))
})

test('la app puede leer todo lo que se le pide olvidar', async () => {
  // Lo que la app exige en un recuerdo: sin una de estas partes, bota la orden.
  const swift = readFileSync(new URL('../ios-native/Focus/Services/NovaService.swift', import.meta.url), 'utf8')
  const needs = [...swift.match(/private struct MemoryDecoded: Decodable \{([^}]+)\}/)[1].matchAll(/let (\w+): String$/gm)].map(([, name]) => name)
  assert.ok(needs.includes('key'))
  for (const [message, memoryKey, mode, memories, extra] of [['olvida que Pía es mi amiga', 'gente_pia', 'proposal', userMemories], ['borra el cumpleaños de Pía', 'cumple_pia', 'proposal', userMemories, { birthdays: true }],
    ['ya no quiero seguir a Los Faros', 'tema_los_faros', 'chat_with_action', ['tema_los_faros: Tema que sigues: Los Faros (artista)'], { topics: true }], ['ya volví de vacaciones', 'modo_vacaciones', 'chat_with_action', ['modo_vacaciones: Vacaciones hasta 2027-01-10'], { modes: true }],
    ['ya no busques el regalo', 'encargo_regalo', 'chat_with_action', ['encargo_regalo: Regalo para Ana'], { errands: true }]]) {
    const result = await ask(message, wirePlan([wireAction({ type: 'forget_memory', memoryKey, sourceText: message })], { mode }), { events, tasks, userMemories: memories, ...extra })
    const [forgets] = [...result.actions, ...result.proposed_actions || []]
    assert.equal(forgets?.type, 'forget_memory', `${message} ${JSON.stringify(result.reply)}`)
    for (const name of [...needs, 'value']) assert.ok(typeof forgets.memory[name] === 'string' && forgets.memory[name], `${message}: falta ${name}`)
  }
})
