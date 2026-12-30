// «Recuérdame comprar pan» → «Claro, te lo recuerdo», sin nada guardado: no puede salir así. Se piensa otra vez y, si insiste, se dice.
import assert from 'node:assert/strict'
import test from 'node:test'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

const extra = { clientNow: Date.parse('2026-12-29T15:00:00-03:00'), events: [{ id: 'yog', title: 'Yoga', date: '2026-12-30', time: '7:00 PM', reminderOffsets: [10, 0] }], tasks: [{ id: 'inf', label: 'Informe', done: false }], history: [], iosBuild: 125, repeats: true, late: true, places: true, alarms: true, alerts: { on: true, denied: false, standard: [10, 0] } }
const talk = text => wirePlan([], { mode: 'chat_only', userConfirmationText: text }), send = (message, plans, more = {}) => ask(message, plans, { ...extra, ...more })
const make = (type, title, sourceText, more = {}) => wirePlan([wireAction({ type, title, durationMinutes: 0, sourceText, ...more })], { mode: 'chat_with_action' })
const all = out => [...out.actions, ...out.proposed_actions].map(({ type, event, task }) => [type, event?.title || task?.label])

test('una promesa sin nada guardado se piensa otra vez', async () => {
  for (const [message, promise, plan, wanted] of [
    ['recuérdame comprar pan', 'Claro, te lo recuerdo.', make('create_task', 'Comprar pan', 'recuérdame comprar pan'), ['add_task', 'Comprar pan']],
    ['anota comprar pilas', 'Anotado.', make('create_task', 'Comprar pilas', 'anota comprar pilas'), ['add_task', 'Comprar pilas']],
    ['avísame mañana a las 9 que llame al banco', 'Claro, te aviso mañana a las 9.', make('create_reminder', 'Llamar al banco', 'avísame mañana a las 9 que llame al banco', { dateISO: '2026-12-30', time: '09:00' }), ['add_event', 'Llamar al banco']],
    ['agenda pilates el jueves a las 8', 'Perfecto, queda agendado.', make('create_event', 'Pilates', 'agenda pilates el jueves a las 8', { dateISO: '2026-12-31', time: '20:00' }), ['add_event', 'Pilates']]]) {
    const out = await send(message, [talk(promise), plan]); assert.deepEqual([out.calls, all(out)], [2, [wanted]], message)
    // Si insiste, no se queda en la promesa: lo dice con sus palabras, y con un «sí» se hace.
    const lost = await send(message, [talk(promise), talk(promise)]); assert.deepEqual([all(lost), lost.reply], [[], `Me faltó esto: «${message}». ¿Lo hago?`], message)
    const yes = await send('sí', plan, { history: [{ role: 'user', content: message }, { role: 'assistant', content: lost.reply }] }); assert.deepEqual([yes.calls, all(yes)], [1, [wanted]], message)
  }
})

test('lo que es verdad, o solo conversa, se contesta igual', async () => {
  for (const [message, reply] of [['¿me vas a avisar del yoga?', 'Sí, te lo recuerdo a las 18:50.'], ['¿me recuerdas el yoga?', 'Sí, te lo recuerdo a las 18:50 y a la hora.'], ['recuérdame el yoga', 'Claro, te aviso a las 18:50 y a la hora.'], ['¿ya anotaste el yoga?', 'Ya está anotado.'], ['¿a qué hora era el yoga?', 'Te lo recuerdo: es a las 19:00.'],
    ['¿cuándo me avisas?', 'Te aviso 10 minutos antes y a la hora.'], ['avísame si llueve mañana', 'No puedo avisarte del clima.'], ['recuérdame cómo se llama el dentista', 'No tengo anotado su nombre.'], ['prefiero estudiar en la mañana', 'Anotado, lo tendré en cuenta.'], ['pon música', 'No puedo poner música.'], ['¿cómo se dice hecho en inglés?', 'Hecho se dice «done».']]) {
    const out = await send(message, talk(reply)); assert.deepEqual([out.calls, all(out), out.reply], [1, [], reply], message)
  }
})
