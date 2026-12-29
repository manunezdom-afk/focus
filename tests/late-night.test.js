// Entre las 00:00 y las 04:59 «mañana» es el día que acaba de empezar: a las 00:40 del martes, «mañana despiértame a las 8» quedaba
// para el miércoles y no sonaba cuando la persona la esperaba. Los nombres y las agendas son inventados.
import test from 'node:test'
import assert from 'node:assert/strict'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'
import { asSaidAtNight, beforeSleeping, nightNote, tellsAlarmDay, tellsWhichDay } from '../api/_lib/lateNight.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { clientText } from '../api/_lib/novaClientSafe.js'

const TZ = 'America/Santiago', MAR = '2026-12-29', MIE = '2026-12-30'
const at = hour => Date.parse(`${MAR}T${hour}:00-03:00`), context = hour => buildDateContext(at(hour), TZ)
/** Cómo se lee de madrugada. `null`: tal como lo escribió. */
const read = (message, extra = {}, hour = '00:40') => beforeSleeping({ message, ...extra }, context(hour))?.message ?? null
const focus = (...lines) => lines.map((content, index) => ({ role: 'assistant', content, at: at('00:38') + index }))
const dentist = { id: 'den', title: 'Dentista', date: MAR, time: '5:00 PM' }, alarm = { id: 'des', title: 'Despertar', date: MAR, time: '8:00 AM', alarm: true }
const lunch = { id: 'alm', title: 'Almuerzo con Leo', date: MIE, time: '1:00 PM' }

test('de madrugada, «mañana» es el día que acaba de empezar', () => {
  for (const [text, want] of [['mañana despiértame a las 8', 'hoy despiértame a las 8'], ['Despiértame mañana a las 8 porfa', 'Despiértame hoy a las 8 porfa'], ['despertame manana a las 8', 'despertame hoy a las 8'], ['mañana en la mañana tengo dentista', 'hoy en la mañana tengo dentista'],
    ['pasado mañana a las 10 yoga', 'el miércoles a las 10 yoga'], ['deja el informe para pasado mañana', 'deja el informe para el miércoles'], ['deja el informe pa mañana', 'deja el informe pa hoy'], ['¿qué tengo mañana?', '¿qué tengo hoy?'],
    ['mañana martes a las 10 yoga', 'hoy martes a las 10 yoga'], ['mañana 29 a las 10', 'hoy 29 a las 10'], ['mañana 8 am yoga', 'hoy 8 am yoga'], ['mañana 9:30 clase', 'hoy 9:30 clase'],
    // El martes que acaba de empezar, y no el de la semana que viene.
    ['el martes a las 10 tengo dentista', 'hoy a las 10 tengo dentista'], ['déjalo para el martes', 'déjalo para hoy']]) assert.equal(read(text), want, text)
})

test('lo que dice qué día es, o no es un día, queda como lo escribió', () => {
  for (const text of ['mañana miércoles a las 10 yoga', 'mañana 30 a las 10 yoga', 'pasado mañana jueves', 'en la mañana tengo dentista', 'buenas noches, hasta mañana', 'nos vemos mañana', 'cada mañana a las 7', 'todas las mañanas a las 7',
    'los martes a las 10 yoga', 'el martes 5 a las 10', 'el próximo martes a las 10', 'el martes y el jueves a las 7', 'el martes que viene', 'el miércoles a las 10', '¿qué tengo hoy?']) assert.equal(read(text), null, text)
  for (const hour of ['05:00', '08:00', '23:59']) assert.equal(read('mañana a las 10 yoga', {}, hour), null, hour)
  assert.equal(read('mañana a las 10 yoga', {}, '04:59'), 'hoy a las 10 yoga')
  // Ya sonó su despertador: ya durmió.
  assert.equal(read('mañana a las 10 yoga', { events: [{ ...alarm, time: '4:00 AM' }] }, '04:20'), null)
})

test('lo que ya es hoy, y se pasa para mañana, es el día siguiente', () => {
  assert.equal(read('el dentista pásalo para mañana', { events: [dentist] }), null)
  assert.equal(read('el dentista déjalo mañana a las 6', { events: [dentist] }), 'el dentista déjalo hoy a las 6')
  assert.equal(read('pasa el informe para mañana', { events: [dentist], tasks: [{ id: 't', label: 'Mandar el informe', date: '2026-12-28' }] }), 'pasa el informe para hoy')
  const kept = focus('Listo, «Despertar» quedó hoy a las 08:00.', 'Ya es martes 29, así que quedó para hoy. Si era para el miércoles, dime.')
  assert.equal(read('no, para mañana', { events: [alarm], history: kept }), null); assert.equal(read('y mañana a las 10 yoga', { events: [alarm], history: kept }), 'y hoy a las 10 yoga')
  // «El almuerzo de mañana», y el único almuerzo es el del miércoles: es ese.
  assert.equal(read('el almuerzo con Leo de mañana pásalo a las 2', { events: [dentist, lunch] }), null)
  assert.equal(read('el dentista de mañana pásalo a las 2', { events: [dentist, lunch] }), 'el dentista de hoy pásalo a las 2')
})

test('si Focus ya habló de «mañana» por el día siguiente, los dos hablan de ese', () => {
  for (const line of ['Listo, «Yoga» quedó mañana a las 17:00.', 'Mañana miércoles 30 no tienes nada.', '«Comprar entradas» ya está entre tus tareas mañana.']) assert.equal(read('y mañana a las 6 también', { history: focus(line) }), null, line)
  // Una despedida, o lo que dijo antes de la medianoche, no dice cuál.
  for (const line of ['Que descanses, hablamos mañana.', 'Listo. Mañana seguimos con el informe.']) assert.equal(read('mañana despiértame a las 8', { history: focus(line) }), 'hoy despiértame a las 8', line)
  assert.equal(read('mejor mañana a las 6', { history: [{ role: 'assistant', content: 'Listo, «Yoga» quedó mañana a las 17:00.', at: at('00:38') - 3600e3 }] }), 'mejor hoy a las 6')
  assert.equal(read('ah y mañana a las 10 voy al banco', { events: [alarm], history: focus('¡Que descanses! Mañana suena tu alarma a las 08:00.') }), 'ah y hoy a las 10 voy al banco')
})

test('lo que escribió esa noche se lee igual al día siguiente', () => {
  const user = (content, hour) => ({ role: 'user', content, at: at(hour) }), reply = (content, hour) => ({ role: 'assistant', content, at: at(hour) }), texts = list => asSaidAtNight(list, TZ).map(item => item.content)
  assert.deepEqual(texts([user('mañana despiértame a las 8', '00:40'), reply('Listo, «Despertar» quedó hoy a las 08:00.', '00:41'), user('mañana a las 10 yoga', '09:00')]), ['hoy despiértame a las 8', 'Listo, «Despertar» quedó hoy a las 08:00.', 'mañana a las 10 yoga'])
  assert.equal(texts([user('mañana despiértame a las 8', '00:40'), reply('Listo, «Despertar» quedó mañana a las 08:00.', '00:41')])[0], 'mañana despiértame a las 8')
  assert.equal(texts([user('mañana a las 10 yoga', '00:40'), reply('Listo. Hablamos mañana.', '00:41')])[0], 'hoy a las 10 yoga')
})

test('le dice una vez qué día quedó, y siempre cuándo suena una alarma', () => {
  const night = context('00:40'), made = (date, rest = {}) => ({ actions: [{ type: 'add_event', event: { date, ...rest } }], follow_up_question: null })
  const once = tellsWhichDay(made(MAR), {}, night).follow_up_question
  assert.equal(once, 'Ya es martes 29, así que quedó para hoy. Si era para el miércoles, dime.'); assert.equal(clientText(once, 'mañana despiértame a las 8'), once)
  assert.equal(tellsWhichDay(made(MAR), { history: focus(once) }, night).follow_up_question, null); assert.equal(tellsWhichDay(made('2027-01-04'), {}, night).follow_up_question, null)
  assert.equal(tellsWhichDay({ proposed_actions: [{ type: 'edit_task', updates: { date: MAR } }], follow_up_question: '¿Algo más?' }, {}, night).follow_up_question, 'Ya es martes 29, así que va para hoy. Si era para el miércoles, dime. ¿Algo más?')
  assert.equal(tellsWhichDay({ actions: [...made(MAR).actions, ...made(MIE).actions] }, {}, night).follow_up_question, 'Ya es martes 29: «hoy» es el martes y «mañana», el miércoles 30.')
  assert.equal(tellsAlarmDay(made(MIE, { alarm: true }), night).follow_up_question, 'Suena el miércoles 30.')
  for (const [answer, when] of [[made(MIE, { alarm: true }), context('12:00')], [made(MIE), night], [made(MAR, { alarm: true }), night]]) assert.equal(tellsAlarmDay(answer, when).follow_up_question, null)
  assert.match(nightNote(night), /ya empezó el martes 29: la persona todavía no duerme/); assert.doesNotMatch(nightNote(night, false), /todavía no duerme/)
})

test('la alarma de «mañana», pedida a las 00:40, queda para esa mañana', async () => {
  const text = 'mañana despiértame a las 8 porfa', talk = (message, action, extra = {}) => ask(message, wirePlan([wireAction(action)]), { clientNow: at('00:40'), events: [dentist, lunch], tasks: [], alarms: true, alerts: { on: true, denied: false, standard: [10, 0] }, iosBuild: 120, ...extra })
  const wakes = { type: 'create_reminder', title: 'Despertar', dateISO: MAR, time: '08:00', alert: 'alarm', sourceText: 'hoy despiértame a las 8 porfa' }
  const out = await talk(text, wakes)
  assert.deepEqual(out.actions.map(({ event }) => [event.title, event.date, event.time, event.alarm]), [['Despertar', MAR, '8:00 AM', true]])
  assert.equal(out.follow_up_question, 'Ya es martes 29, así que quedó para hoy. Si era para el miércoles, dime.')
  // «El martes»: dijo cuál, y no hay nada que explicarle.
  const tuesday = await talk('el martes a las 10 tengo reunión con Paula', { type: 'create_event', title: 'Reunión con Paula', dateISO: MAR, time: '10:00', sourceText: 'hoy a las 10 tengo reunión con Paula' })
  assert.deepEqual(tuesday.actions.map(({ event }) => event.date), [MAR]); assert.equal(tuesday.follow_up_question, null)
})
