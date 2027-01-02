import test from 'node:test'
import assert from 'node:assert/strict'
import { rosterOnly, shiftNote, shiftPlan, talkedPhoto } from '../api/_lib/shiftAsk.js'
import { hoursIn, peopleIn, rangesIn, shiftsFor, tablesIn } from '../api/_lib/shiftTable.js'
import { PHOTO_MARK, weeklyInPhoto } from '../api/_lib/photoNote.js'
import { selectNovaRoutes } from '../api/_lib/novaRouter.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { ask } from './helpers/novaPerfect.js'
import { wireAction, wirePlan } from './helpers/novaFixtures.js'

// Una tabla inventada, escrita como la deja el iPhone: dos semanas distintas, cada una válida para dos tramos de febrero.
const ROSTER = `Turnos febrero 2027
Semana A
1-7 y 15-21 de febrero
Día | Horario | Tienda | Bodega
lunes: 09:00-15:00 | Ana | Leo
martes: 13:00-21:00 | Leo | Ana
miércoles: 13:00-21:00 | Ana | Leo*
jueves: 13:00-21:00 | Leo | Ana
viernes: 09:00-15:00 | Ana | Leo
sábado: 10:00-14:00 | Leo | Ana
domingo: Cerrado | - | Ambos
* Leo cambia el miércoles si hay inventario a las 18:00.
Semana B
8-14 y 22-28 de febrero
Día | Horario | Tienda | Libre
lunes: 09:00-15:00 | Leo | Ana
martes: 13:00-21:00 | Ana | Leo
miércoles: 13:00-21:00 | Leo | Ana
jueves: 13:00-21:00 | Ana | Leo
viernes: 09:00-15:00 | Leo | Ana
sábado: 10:00-14:00 | Ana | Leo
domingo: Cerrado | - | Ambos`
const now = Date.parse('2027-01-28T15:00:00Z'), today = '2027-01-28', zone = 'America/Santiago'
const photo = (note = '', text = ROSTER) => `${note ? `${note}\n\n` : ''}${PHOTO_MARK}\n${text}`
const sent = (message, more = {}) => ({ message, clientNow: now, clientTimezone: zone, events: [], tasks: [], history: [], userMemories: [], ...more })
const plan = (message, more) => shiftPlan(sent(message, more), 'r')
const brief = result => result?.proposed_actions.map(({ event }) => `${event.date} ${event.time}-${event.endTime} ${event.title}`)
const talk = (...turns) => turns.map((content, index) => ({ role: index % 2 ? 'assistant' : 'user', content, at: now - 60_000 * (turns.length - index) }))
const QUESTION = '¿De quién agendo los turnos: Ana o Leo?', label = ({ event }) => `Crear: ${event.title} · ${event.date} · ${event.time}–${event.endTime}`
const shown = (actions, id = 'p1') => ({ id, originalRequest: photo('lo de Ana'), actionLabels: actions.map(label) })

test('a photo of a roster gives one person their own shifts, on the dates the photo says', () => {
  const result = plan(photo('las cosas de ana agrégalo en los calendario que aparece ahí'))
  assert.equal(result.mode, 'proposal'); assert.equal(result.actions.length, 0); assert.ok(result.proposed_actions.every(action => action.type === 'add_event'))
  assert.deepEqual(brief(result), ['2027-02-01 9:00 AM-3:00 PM Tienda', '2027-02-02 1:00 PM-9:00 PM Bodega', '2027-02-03 1:00 PM-9:00 PM Tienda', '2027-02-04 1:00 PM-9:00 PM Bodega', '2027-02-05 9:00 AM-3:00 PM Tienda', '2027-02-06 10:00 AM-2:00 PM Bodega',
    '2027-02-09 1:00 PM-9:00 PM Tienda', '2027-02-11 1:00 PM-9:00 PM Tienda', '2027-02-13 10:00 AM-2:00 PM Tienda', '2027-02-15 9:00 AM-3:00 PM Tienda', '2027-02-16 1:00 PM-9:00 PM Bodega', '2027-02-17 1:00 PM-9:00 PM Tienda', '2027-02-18 1:00 PM-9:00 PM Bodega',
    '2027-02-19 9:00 AM-3:00 PM Tienda', '2027-02-20 10:00 AM-2:00 PM Bodega', '2027-02-23 1:00 PM-9:00 PM Tienda', '2027-02-25 1:00 PM-9:00 PM Tienda', '2027-02-27 10:00 AM-2:00 PM Tienda'])
  assert.equal(result.follow_up_question, 'Encontré 18 turnos de Ana, del 1 al 27 de febrero: 12 de «Tienda» y 6 de «Bodega». El domingo no trae hora y quedó fuera.')
  for (const words of ['agrega lo de Ana', 'Ana', 'solo los turnos de Ana', '¿me agregas los turnos de Ana?', 'hola, porfa pon en mi agenda los horarios de Ana', 'mis turnos, soy Ana', 'agrega todo menos lo de Leo', 'lo de ana, no lo de leo']) assert.equal(plan(photo(words))?.proposed_actions.length, 18, words)
})

test('if nobody is named it asks whose they are, and a name alone answers it', () => {
  assert.equal(plan(photo()).reply, QUESTION); assert.equal(plan(photo()).mode, 'clarification')
  assert.equal(plan(photo('agéndalo')).reply, QUESTION); assert.equal(plan(photo('mis turnos')).reply, '¿Cuál eres tú en la tabla: Ana o Leo?')
  for (const words of ['ana', 'soy ana', 'los de Ana', 'Las cosas de Ana agrégalas en el calendario']) assert.equal(plan(words, { history: talk(photo(), QUESTION) })?.proposed_actions.length, 18, words)
  // Lo que ya había pedido se conserva: «los de la bodega» → «Ana».
  assert.equal(plan('ana', { history: talk(photo('los de la bodega'), QUESTION) }).proposed_actions.length, 6)
  // Con otra cosa no se insiste ni se inventa.
  for (const words of ['hola', 'nada, gracias', 'mañana tengo dentista a las 5', '¿y cuándo trabaja Leo?']) assert.equal(plan(words, { history: talk(photo(), QUESTION) }), null, words)
  // Quien usa Focus sale en la tabla: «mis turnos» ya se sabe de quién son.
  assert.equal(plan(photo('mis turnos'), { userMemories: ['nombre: Ana Ruiz'] }).proposed_actions.length, 18)
  assert.ok(plan(photo('los de Leo'), { userMemories: ['nombre: Ana Ruiz'] }).proposed_actions.every(action => action.event.title.endsWith('(Leo)')))
})

test('a big team is named whole in the question, so the app can offer each name with a tap', () => {
  const team = ['Ana', 'Leo', 'Pía', 'Nico', 'Inés', 'Bruno', 'Fran', 'Marta', 'Diego'], days = [['lunes', 1], ['martes', 2], ['miércoles', 3]]
  const table = count => `Turnos febrero 2027\n${days.map(([day, number]) => `${day} ${number}: ${team.slice(0, count).map((name, index) => `${name}: ${(index + number) % 3 ? '9-15' : 'Libre'}`).join(' | ')}`).join('\n')}`
  assert.equal(plan(photo('', table(8))).reply, '¿De quién agendo los turnos: Ana, Leo, Pía, Nico, Inés, Bruno, Fran o Marta?')
  assert.match(plan(photo('', table(9))).reply, /Dime el nombre tal como sale en la tabla/)
  const asked = plan(photo('', table(8))).reply
  assert.deepEqual(brief(plan('Bruno', { history: talk(photo('', table(8)), asked) })), brief(plan(photo('los de Bruno', table(8)))))
})
test('only the part that was asked for, and never a guess', () => {
  const count = words => plan(photo(words))?.proposed_actions.length ?? null
  assert.equal(count('los de ana en la tienda'), 12); assert.equal(count('lo de ana sin la bodega'), 12); assert.equal(count('los sábados de ana'), 4); assert.equal(count('menos los sábados, lo de ana'), 14)
  assert.equal(count('lo de ana menos los sábados y los de la bodega'), 10); assert.equal(count('lo de ana menos el jueves 11 y el 13'), 16); assert.equal(count('los de ana de la tarde'), 10)
  assert.equal(count('lo de ana del 1 al 7'), 6); assert.equal(count('los de ana desde el 15'), 9); assert.equal(count('los de ana hasta el 7'), 6); assert.equal(count('los de ana de la próxima semana'), 6); assert.equal(count('los de ana de la semana del 8'), 3)
  // Lo que no se entiende lo lee la IA, con las fechas ya puestas.
  for (const words of ['¿qué días trabaja Ana?', 'qué días trabaja ana', 'agenda los turnos de Paula', 'los de ana a las 15:00', 'los de ana en color rojo', 'los de ana, ponles un nombre corto que se entienda y que diga el lugar donde me toca', 'ana y una clase de piano']) assert.equal(count(words), null, words)
})

test('a notice said along with it goes in every shift', () => {
  const offsets = words => plan(photo(words))?.proposed_actions.map(action => action.event.reminderOffsets)
  assert.deepEqual([...new Set(offsets('agrega los de ana y avísame una hora antes').map(String))], ['60'])
  assert.deepEqual([...new Set(offsets('los turnos de ana, con aviso 30 minutos antes').map(String))], ['30'])
  assert.deepEqual([...new Set(offsets('los turnos de ana y recuérdamelos con un día de anticipación').map(String))], ['1440'])
  assert.match(plan(photo('los turnos de ana y avísame un día antes y una hora antes')).follow_up_question, /Te aviso un día y una hora antes de cada uno\./)
  assert.ok(offsets('los de ana').every(value => value === undefined))
})

test('the name they want for the shifts is the one they get', () => {
  const named = words => { const result = plan(photo(words)); return result && [...new Set(result.proposed_actions.map(({ event }) => `${event.title}${event.subtitle ? ` · ${event.subtitle}` : ''}`))].sort() }
  for (const words of ['los de ana, pero ponles pega adelante', 'los de Ana y ponles «Pega» antes']) assert.deepEqual(named(words), ['Pega Bodega', 'Pega Tienda'], words)
  for (const words of ['los de ana pero con el nombre pega', 'los de ana y que se llamen pega', 'lo de ana, llámalos "pega"', 'los turnos de ana con el título pega']) assert.deepEqual(named(words), ['Pega · Bodega', 'Pega · Tienda'], words)
  assert.match(plan(photo('los de ana, ponles pega y avísame una hora antes')).follow_up_question, /Les puse «Pega»\. Te aviso una hora antes de cada uno\./)
  // El nombre de la persona no es cómo se llaman.
  for (const words of ['mi nombre es Ana, agrega mis turnos', 'los que salen con el nombre de Ana', 'los de ana, ponles un aviso una hora antes']) assert.deepEqual(named(words), ['Bodega', 'Tienda'], words)
  const mine = plan(photo('lo de Ana')).proposed_actions, renamed = plan('ponles pega', { pendingReview: shown(mine), history: talk(photo('lo de Ana'), 'Encontré 18 turnos de Ana.') })
  assert.equal(renamed.replacesProposalId, 'p1'); assert.equal(renamed.proposed_actions.length, 18); assert.deepEqual([renamed.proposed_actions[1].event.title, renamed.proposed_actions[1].event.subtitle], ['Pega', 'Bodega'])
})

test('two people, more than fit, and the ones that are missing', () => {
  const both = plan(photo('los de Ana y los de Leo'))
  assert.equal(both.proposed_actions.length, 30); assert.match(both.follow_up_question, /^Encontré 36 turnos de Ana y Leo, del 1 al 27 de febrero: 18 de Ana y 18 de Leo\. Aquí van los primeros 30: aplícalos y pídeme los que faltan\./)
  assert.ok(both.proposed_actions.every(action => /\((?:Ana|Leo)\)$/.test(action.event.title))); assert.match(both.follow_up_question, /El miércoles trae un asterisco: mira la nota de la foto\./)
  const events = both.proposed_actions.map(({ event }, index) => ({ id: `e${index}`, title: event.title, date: event.date, time: event.time, endTime: event.endTime }))
  const rest = plan('ya, ahora los que faltan', { events, history: talk(photo('los de Ana y los de Leo'), both.follow_up_question, 'Aplicar', 'Agendé 30 actividades.') })
  assert.equal(rest.proposed_actions.length, 6); assert.match(rest.follow_up_question, /Otros 30 ya estaban en tu agenda\./)
  assert.equal(plan(photo('lo de ana'), { events: plan(photo('lo de ana')).proposed_actions.map(({ event }, index) => ({ id: `a${index}`, ...event })) }).reply, 'Los turnos de Ana que salen en la foto ya están en tu agenda.')
})

test('what already passed is left out, and a clash is said before saving', () => {
  const late = { clientNow: Date.parse('2027-02-17T20:00:00Z') }
  assert.deepEqual(brief(plan(photo('lo de ana'), late)).slice(0, 2), ['2027-02-17 1:00 PM-9:00 PM Tienda', '2027-02-18 1:00 PM-9:00 PM Bodega'])
  assert.equal(plan(photo('lo de ana'), { clientNow: Date.parse('2027-03-04T15:00:00Z') }).reply, 'Los turnos de Ana que salen en la foto ya pasaron.')
  assert.match(plan(photo('lo de ana'), { events: [{ id: 'x', title: 'Dentista', date: '2027-02-02', time: '4:00 PM', endTime: '5:00 PM', section: 'evening' }] }).follow_up_question, /Dentista.*Revísalo antes de aplicar\./)
})

test('with the shifts on screen, a change is made on those same ones', () => {
  const mine = plan(photo('lo de Ana')).proposed_actions, open = (words, actions = mine, last = 'Encontré 18 turnos de Ana, del 1 al 27 de febrero.') => plan(words, { pendingReview: shown(actions), history: talk(photo('lo de Ana'), last) })
  for (const [words, count] of [['quita los de la bodega', 12], ['solo los de la tienda', 12], ['sin los sábados', 14], ['quita el del jueves 11', 17], ['saca los martes y los jueves', 10]]) {
    const result = open(words); assert.equal(result.proposed_actions.length, count, words); assert.equal(result.replacesProposalId, 'p1', words)
  }
  assert.equal(open('quita los de la bodega').follow_up_question, 'Quedan 12 turnos, del 1 al 27 de febrero.')
  assert.deepEqual(open('avísame 2 horas antes de cada uno').proposed_actions[0].event.reminderOffsets, [120])
  const swapped = open('no, los de Leo'); assert.equal(swapped.proposed_actions.length, 18); assert.equal(swapped.replacesProposalId, 'p1'); assert.match(swapped.proposed_actions[0].event.title, /\(Leo\)$/)
  const added = open('también los de Leo'); assert.equal(added.proposed_actions.length, 18); assert.equal(added.replacesProposalId, undefined)
  const both = plan(photo('los de Ana y los de Leo')).proposed_actions
  assert.ok(open('quita los de Leo', both, 'Encontré 36 turnos de Ana y Leo').proposed_actions.every(action => /\(Ana\)$/.test(action.event.title)))
  for (const words of ['aplícala', 'descártala', 'quita todo', 'mañana tengo dentista a las 5', 'gracias']) assert.equal(open(words), null, words)
  // Otra propuesta que no salió de la foto: no se toca.
  assert.equal(plan('quita los sábados', { pendingReview: { id: 'p2', originalRequest: 'x', actionLabels: ['Crear: Yoga · 2027-02-06 · 9:00 AM–10:00 AM'] }, history: talk(photo('lo de Ana'), 'Listo.') }), null)
})

test('rosters come in many shapes', () => {
  const of = (text, who, day = today) => { const tables = tablesIn(text, day); return shiftsFor(tables, who).shifts.map(({ title, date, from, to }) => `${date} ${from / 60}-${to === null ? '?' : to / 60} ${title}`) }
  // Las personas arriba y la hora en cada celda.
  assert.deepEqual(of('Turnos del 1 al 7 de febrero\nDía | Ana | Leo\nlunes: 9 a 15 hrs | 15 a 21 hrs\nmartes: Libre | 9 a 15 hrs\nmiércoles: 22:00-06:00 | Libre', 'Ana'), ['2027-02-01 9-15 Turno', '2027-02-03 22-6 Turno'])
  // El turno arriba, con su hora.
  assert.deepEqual(of('Turnos 1-7 febrero\nDía | Mañana 8:00-14:00 | Tarde 14:00-20:00\nlunes: Ana | Leo\nmartes: Leo / Pía | Ana', 'Ana'), ['2027-02-01 8-14 Turno de mañana', '2027-02-02 14-20 Turno de tarde'])
  // El puesto va en su propia columna.
  assert.deepEqual(of('Turnos 1-7 febrero\nDía | Hora | Encargado | Sucursal\nlunes: 9-13 | Ana | Centro\nmartes: 9-13 | Leo | Puerto\nviernes: 15-19 | Ana | Puerto', 'Ana'), ['2027-02-01 9-13 Centro', '2027-02-05 15-19 Puerto'])
  // Cada día con su número, también cuando pasa de un mes al otro.
  assert.deepEqual(of('Turnos febrero\nlunes 22: Ana 09:00-15:00\nmartes 23: Leo 09:00-15:00\nlunes 1: Ana 09:00-15:00', 'Ana', '2027-02-10'), ['2027-02-22 9-15 Turno', '2027-03-01 9-15 Turno'])
  // Solo el mes: la misma semana, todo el mes.
  assert.equal(of('Turnos de febrero\nDía | Hora | Encargado\nlunes: 9-13 | Ana\njueves: 9-13 | Leo', 'Ana').length, 4)
  // Una fila a la que le falta una celda no dice de qué columna es: no se inventa el lugar.
  assert.deepEqual(of('Turnos 1-7 febrero\nDía | Hora | Tienda | Bodega\nlunes: 9-13 | Ana\nmartes: 9-13 | Leo | Ana', 'Ana'), ['2027-02-01 9-13 Turno', '2027-02-02 9-13 Bodega'])
  // Dos tramos el mismo día, y dos que se llaman parecido.
  assert.deepEqual(of('Turnos 1-7 febrero\nDía | Hora | Encargado\nlunes: 9 a 13 y 15 a 19 | Ana P.\nmartes: 9-13 | Ana R.', 'Ana P.'), ['2027-02-01 9-13 Turno', '2027-02-01 15-19 Turno'])
  // «Casa» es una columna, no Casandra.
  assert.match(plan(photo('los de la casa', 'Turnos 1-7 febrero\nDía | Hora | Tienda | Casa\nlunes: 9-13 | Casandra | Leo\nmartes: 9-13 | Leo | Casandra')).reply, /^¿De quién agendo los turnos: /)
  assert.equal(shiftPlan(sent(photo('lo de ana', 'Turnos 1-7 febrero\nDía | Hora | Encargado\nlunes: 9 a 13 | Ana P.\nmartes: 9-13 | Ana R.'))), null)
})

test('names on the left, a month on the wall, and letters that stand for hours', () => {
  const of = (text, who) => { const tables = tablesIn(text, today); return shiftsFor(tables, who).shifts.map(({ title, date, from, to }) => `${date} ${from / 60}-${to / 60} ${title}`) }, both = ['2027-02-01 9-15 Turno', '2027-02-02 15-21 Turno']
  // Los nombres a la izquierda y los días arriba: la app escribe «lunes 1: Ana 09:00-15:00».
  assert.deepEqual(of('Turnos febrero 2027\nlunes 1: Ana 09:00-15:00\nlunes 1: Leo Libre\nmartes 2: Ana 15:00-21:00\nmartes 2: Leo 09:00-15:00', 'Ana'), both)
  // Un calendario del mes, con el nombre y la hora en el orden que sea.
  for (const rows of ['lunes 1: Ana 9-15 | Leo 15-21\nmartes 2: Leo 9-15 | Ana 15-21', 'lunes 1: Ana | 9-15 | Leo | 15-21\nmartes 2: Leo | 9-15 | Ana | 15-21', 'lunes 1: 9-15 | Ana | 15-21 | Leo\nmartes 2: 9-15 | Leo | 15-21 | Ana']) assert.deepEqual(of(`Turnos febrero 2027\n${rows}`, 'Ana'), both, rows)
  const letters = 'Turnos febrero 2027\nM: 09:00-15:00 T: 15:00-21:00 N: 21:00-09:00\nlunes 1: Ana M\nlunes 1: Leo T\nmartes 2: Ana T\nmartes 2: Leo Libre\nmiércoles 3: Ana Libre\nmiércoles 3: Leo N'
  assert.deepEqual(of(letters, 'Ana'), both); assert.deepEqual(of(letters, 'Leo'), ['2027-02-01 15-21 Turno', '2027-02-03 21-9 Turno'])
  assert.equal(plan(photo('', letters)).reply, QUESTION); assert.equal(plan(photo('los de leo', letters)).follow_up_question, 'Encontré 2 turnos de Leo, el 1 y el 3 de febrero.')
  // Así la escribe la app desde la build 145: el nombre de cada persona y lo que dice su casilla.
  const own = 'Turnos febrero 2027\nlunes 1: Ana: Tienda 9-15 | Leo: Bodega 9-15\nmartes 2: Ana: Bodega 15-21 | Leo: Libre\nmiércoles 3: Ana: Libre | Leo: Tienda 15-21'
  assert.deepEqual(of(own, 'Ana'), ['2027-02-01 9-15 Tienda', '2027-02-02 15-21 Bodega'])
  assert.equal(plan(photo('', own)).reply, QUESTION)
  assert.equal(plan(photo('los de ana', own)).follow_up_question, 'Encontré 2 turnos de Ana, del 1 al 2 de febrero: 1 de «Tienda» y 1 de «Bodega».')
  const coded = 'Turnos febrero 2027\nM: 09:00-15:00 T: 15:00-21:00\nlunes 1: Ana: M | Leo: T\nmartes 2: Ana: T | Leo: L\nmiércoles 3: Ana: ? | Leo: M'
  assert.deepEqual(of(coded, 'Ana'), both)
  // «L» es libre y no se comenta; lo que el iPhone no alcanzó a leer, sí.
  assert.equal(plan(photo('los de ana', coded)).follow_up_question, 'Encontré 2 turnos de Ana, del 1 al 2 de febrero. No alcancé a leer el miércoles 3: compáralo con la foto.')
  assert.equal(plan(photo('los de leo', coded)).follow_up_question, 'Encontré 2 turnos de Leo, el 1 y el 3 de febrero.')
  // La mañana y la tarde a la izquierda, y los nombres adentro.
  assert.deepEqual(of('Turnos febrero 2027\nMañana: 09:00-15:00 Tarde: 15:00-21:00\nlunes 1: Mañana | Ana\nlunes 1: Tarde | Leo\nmartes 2: Mañana | Leo\nmartes 2: Tarde | Ana', 'Ana'), both)
  // Letras que la foto no explica: no se inventa la hora.
  assert.equal(plan(photo('los de ana', letters.replace(/\nM: .+/, ''))), null)
})

test('a roster without hours asks for them once', () => {
  const text = 'Turnos febrero 2027\nlunes 1: Ana\nmartes 2: Leo\njueves 4: Ana / Leo\nsábado 6: Ana', first = plan(photo('los de ana', text))
  assert.equal(first.mode, 'clarification'); assert.equal(first.reply, 'Ana aparece 3 días, del 1 al 6 de febrero, pero la foto no dice la hora. ¿De qué hora a qué hora son sus turnos?')
  const reply = words => plan(words, { history: talk(photo('los de ana', text), first.reply) })
  assert.deepEqual(brief(reply('de 9 a 15')), ['2027-02-01 9:00 AM-3:00 PM Turno', '2027-02-04 9:00 AM-3:00 PM Turno', '2027-02-06 9:00 AM-3:00 PM Turno'])
  assert.deepEqual(brief(reply('22 a 6 hrs'))[0], '2027-02-01 10:00 PM-6:00 AM Turno')
  for (const words of ['a las 9', 'no sé', 'de 9 a 15 los lunes y de 15 a 21 los jueves']) assert.equal(reply(words), null, words)
  // De día y de noche no es la misma hora: con una sola respuesta no alcanza.
  assert.equal(plan(photo('los de ana', 'Turnos febrero 2027\nlunes 1: Ana: Día | Leo: Noche\nmartes 2: Ana: Noche | Leo: Día')), null)
})

test('a person called like a month is that person, and one who always has the same place is still a person', () => {
  const rows = 'Día | Horario | Tienda | Bodega\nlunes: 9-15 | Julio | Abril\nmartes: 15-21 | Abril | Julio\nmiércoles: 9-15 | Julio | Marta', dated = `Turnos del 1 al 7 de febrero\n${rows}`, loose = `Turnos de la tienda\n${rows}`
  for (const words of ['los de Julio', 'julio', 'agrega los turnos de Julio']) assert.deepEqual(brief(plan(photo(words, dated))), ['2027-02-01 9:00 AM-3:00 PM Tienda', '2027-02-02 3:00 PM-9:00 PM Bodega', '2027-02-03 9:00 AM-3:00 PM Tienda'], words)
  const who = plan(photo('', loose)).reply, week = plan('Abril', { history: talk(photo('', loose), who) }).reply
  // Marta va siempre a la bodega, igual que Julio y Abril: también se ofrece su nombre.
  assert.equal(who, '¿De quién agendo los turnos: Julio, Abril o Marta?'); assert.match(week, /agendo los turnos de Abril: esta, la próxima o todas\?$/)
  assert.deepEqual(brief(plan('la próxima', { history: talk(photo('', loose), who, 'Abril', week) })), ['2027-02-01 9:00 AM-3:00 PM Bodega', '2027-02-02 3:00 PM-9:00 PM Tienda'])
  // Con otro nombre, un mes sigue siendo un mes.
  assert.equal(plan(photo('los de Marta de marzo', loose)).proposed_actions.length, 5)
})

// Sin fechas en la foto, la semana la dice la persona. Una tabla («Turnos de la tienda») y dos que van seguidas («Semana 1» y «Semana 2»).
const LOOSE = 'Turnos de la tienda\nlunes: Ana: 9-15 | Leo: 15-21\nmartes: Ana: Libre | Leo: 9-15\nmiércoles: Ana: 15-21 | Leo: Libre\nsábado: Ana: 10-14 | Leo: Libre'
const SECOND = 'lunes: Ana: 15-21 | Leo: 9-15\nmartes: Ana: 9-15 | Leo: Libre\nmiércoles: Ana: Libre | Leo: 15-21\nsábado: Ana: Libre | Leo: 10-14'
const inTurn = (title, ...weeks) => [title, ...weeks.flatMap((week, index) => [`Semana ${index + 1}`, week.replace(/^Turnos.*\n/, '')])].join('\n')
const days = result => result?.proposed_actions.map(({ event }) => event.date.slice(5))
test('a roster without dates asks for the week, and one word answers it', () => {
  const asked = plan(photo('los de Ana', LOOSE)), next = ['02-01', '02-03', '02-06'], answered = (words, more = {}) => plan(words, { history: talk(photo('los de Ana', LOOSE), asked.reply), ...more })
  assert.equal(asked.reply, 'La foto no dice de qué semana es. ¿En qué semana agendo los turnos de Ana: esta, la próxima o todas?'); assert.equal(asked.mode, 'clarification')
  for (const words of ['La próxima', 'la semana que viene', 'no, la otra', 'desde el lunes 1', '1/2']) assert.deepEqual(days(answered(words)), next, words)
  for (const words of ['la del lunes 8', 'el 8 de febrero']) assert.deepEqual(days(answered(words)), ['02-08', '02-10', '02-13'], words)
  // Es jueves: de esta semana queda el sábado.
  assert.deepEqual(days(answered('Esta')), ['01-30']); assert.deepEqual(days(answered('esta y la próxima')), ['01-30', ...next])
  assert.equal(days(answered('todo febrero')).length, 12)
  const weekly = answered('Todas', { repeats: true })
  assert.deepEqual(weekly.proposed_actions.map(({ type, event, recurrence }) => [type, event.time, event.endTime, recurrence.weekdays, recurrence.startDate, recurrence.count]), [['add_recurring_event', '10:00 AM', '2:00 PM', [6], '2027-01-30', undefined], ['add_recurring_event', '9:00 AM', '3:00 PM', [1], '2027-02-01', undefined], ['add_recurring_event', '3:00 PM', '9:00 PM', [3], '2027-02-03', undefined]])
  assert.equal(weekly.follow_up_question, 'Encontré 3 turnos de Ana por semana. Se repiten todas las semanas, desde el 30 de enero.')
  // Una app que no sabe repetir para siempre recibe las veces que entiende.
  assert.ok(answered('Todas').proposed_actions.every(({ recurrence }) => recurrence.count === 12 && !recurrence.weekdays))
  // Otra cosa no es la respuesta, y lo que ya dijo no se pregunta.
  for (const words of ['hola', '¿qué tengo mañana?', 'mañana tengo dentista', 'esta no, la próxima']) assert.equal(answered(words), null, words)
  for (const words of ['los de Ana de la próxima semana', 'agrega los de Ana, parten el lunes 1']) assert.deepEqual(days(plan(photo(words, LOOSE))), next, words)
  assert.match(plan(photo('todas las cosas de Ana', LOOSE)).reply, /¿En qué semana/)
})
test('who, which ones, which week and what time are asked one at a time, and nothing said is lost', () => {
  const who = plan(photo('', LOOSE)).reply, week = plan('Ana, sin los sábados', { history: talk(photo('', LOOSE), who) }).reply
  assert.equal(who, '¿De quién agendo los turnos: Ana o Leo?'); assert.match(week, /^La foto no dice de qué semana es\./)
  const before = [photo('', LOOSE), who, 'Ana, sin los sábados', week], result = plan('la próxima', { history: talk(...before) })
  assert.deepEqual(days(result), ['02-01', '02-03'])
  // La semana ya se sabe para los de otra persona.
  assert.deepEqual(days(plan('también los de Leo', { history: talk(...before, 'la próxima', result.follow_up_question) })), ['02-01', '02-02'])
  const bare = 'Turnos\nlunes: Ana\nmartes: Leo\nmiércoles: Ana', first = plan(photo('los de Ana', bare)).reply, hours = plan('la próxima', { history: talk(photo('los de Ana', bare), first) }).reply
  assert.equal(hours, 'Ana aparece 2 días, el 1 y el 3 de febrero, pero la foto no dice la hora. ¿De qué hora a qué hora son sus turnos?')
  assert.deepEqual(brief(plan('de 9 a 15', { history: talk(photo('los de Ana', bare), first, 'la próxima', hours) })), ['2027-02-01 9:00 AM-3:00 PM Turno', '2027-02-03 9:00 AM-3:00 PM Turno'])
})
test('with the shifts on screen, the week is changed in the same words', () => {
  const first = photo('los de Ana', LOOSE), question = plan(first).reply, names = ['domingos', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábados']
  const onScreen = action => `${label(action)}${action.recurrence ? ` · ${action.recurrence.weekdays.length > 1 ? '' : 'todos '}los ${action.recurrence.weekdays.map(day => names[day]).join(' y ')} · desde ${action.recurrence.startDate}` : ''}`
  const after = (answer, words) => { const shown = plan(answer, { repeats: true, history: talk(first, question) }); return plan(words, { repeats: true, history: talk(first, question, answer, shown.follow_up_question), pendingReview: { id: 'p1', originalRequest: first, actionLabels: shown.proposed_actions.map(onScreen) } }) }
  const rules = result => result.proposed_actions.map(({ recurrence }) => recurrence && `${recurrence.startDate.slice(5)} ${recurrence.weekdays}`)
  for (const words of ['mejor la próxima', 'no, la próxima semana']) for (const answer of ['esta', 'todas']) { const result = after(answer, words); assert.deepEqual(days(result), ['02-01', '02-03', '02-06'], words); assert.equal(result.replacesProposalId, 'p1'); assert.deepEqual(rules(result), [undefined, undefined, undefined]) }
  for (const words of ['mejor todas las semanas', 'que se repitan todas las semanas']) { const result = after('la próxima', words); assert.deepEqual(rules(result), ['02-01 1', '02-03 3', '02-06 6'], words); assert.equal(result.replacesProposalId, 'p1') }
  // Lo que se repetía se sigue repitiendo si solo cambia desde cuándo, y quitar un día lo quita de la regla.
  assert.deepEqual(rules(after('todas', 'mejor desde el lunes 8')), ['02-08 1', '02-10 3', '02-13 6'])
  const fewer = after('todas', 'sin los sábados'); assert.deepEqual(rules(fewer), ['02-01 1', '02-03 3']); assert.equal(fewer.follow_up_question, 'Quedan 2 turnos por semana.'); assert.equal(fewer.replacesProposalId, 'p1')
  // La misma hora de lunes a viernes es una sola repetición, y se le saca un día igual.
  const office = photo('los de Ana', `Turnos\n${['lunes', 'martes', 'miércoles', 'jueves', 'viernes'].map(day => `${day}: Ana: 9-15 | Leo: 15-21`).join('\n')}`), asked = plan(office).reply, all = plan('todas', { repeats: true, history: talk(office, asked) })
  // El de hoy ya empezó: parte mañana, viernes.
  assert.deepEqual(rules(all), ['01-29 1,2,3,4,5'])
  const shorter = plan('sin los viernes', { repeats: true, history: talk(office, asked, 'todas', all.follow_up_question), pendingReview: { id: 'p1', originalRequest: office, actionLabels: ['Crear: Turno · 2027-01-29 · 9:00 AM–3:00 PM · de lunes a viernes · desde 2027-01-29'] } })
  assert.deepEqual([rules(shorter), shorter.follow_up_question], [['02-01 1,2,3,4'], 'Quedan 4 turnos por semana.'])
  // «También» suma, sin repetir lo que ya está en pantalla.
  const more = after('esta', 'también la próxima'); assert.deepEqual(days(more), ['02-01', '02-03', '02-06']); assert.equal(more.replacesProposalId, undefined)
  for (const answer of ['la próxima', 'todas']) assert.equal(after(answer, 'también la próxima').reply, 'Los turnos de Ana que salen en la foto ya están en la propuesta.', answer)
  assert.deepEqual(days(after('la próxima', 'también los de Leo')), ['02-01', '02-02']); assert.deepEqual(rules(after('todas', 'mejor los de Leo')), ['02-01 1', '02-02 2'])
  for (const words of ['gracias', '¿qué tengo mañana?', 'mañana tengo dentista']) assert.equal(after('la próxima', words), null, words)
})
test('with something else to do, the AI gets the same weeks and never makes them up', async () => {
  const more = ' y recuérdame comprar pan el lunes a las 8', context = { todayISO: today }
  assert.match(shiftNote(photo(`los de Ana${more}`, LOOSE), [], context, now), /SIN FECHAS: la foto trae una semana y no dice cuál es\. No la adivines/)
  assert.match(shiftNote(photo(`los de Ana${more}`, inTurn('Turnos', LOOSE, SECOND)), [], context, now), /trae 2 semanas seguidas y no dice cuáles son/)
  assert.match(shiftNote(photo(`los de Ana de la próxima semana${more}`, LOOSE), [], context, now), /Ana tiene 3: Turno, 09:00 a 15:00: 2027-02-01; Turno, 15:00 a 21:00: 2027-02-03; Turno, 10:00 a 14:00: 2027-02-06\./)
  // Ni Focus la repite después: solo si lo pidió.
  assert.equal(weeklyInPhoto(photo('los de Ana de la próxima semana', LOOSE), 'Ana: 9-15', '2027-02-01', 'lunes'), null)
  assert.ok(weeklyInPhoto(photo('los de Ana todas las semanas', LOOSE), 'Ana: 9-15', '2027-02-01', 'lunes'))
  const event = (dateISO, time, hours, sourceText) => wireAction({ type: 'create_event', title: 'Turno', dateISO, time, durationMinutes: hours * 60, sourceText })
  const result = await ask(photo(`agrega los de Ana de la próxima semana y cuéntame cómo se prepara un queque de limón`, LOOSE), wirePlan([event('2027-02-01', '09:00', 6, 'Ana: 9-15'), event('2027-02-02', '09:00', 6, 'Leo: 9-15'), event('2027-02-03', '15:00', 6, 'Ana: 15-21'), event('2027-02-06', '10:00', 4, 'Ana: 10-14')], { mode: 'proposal', userConfirmationText: 'Encontré 4 turnos en la foto.' }), { clientNow: now })
  assert.match(result.sent.reminder, /TURNOS DE LA FOTO, ya contados/)
  assert.deepEqual(result.proposed_actions.map(action => `${action.type} ${action.event.date}`), ['add_event 2027-02-01', 'add_event 2027-02-03', 'add_event 2027-02-06'])
})
// La falla: «Semana 1» y «Semana 2», bajo «Turnos febrero», se agendaban las dos encima, todas las semanas del mes.
test('weeks that follow each other are never stacked on the same days', () => {
  const two = photo('los de Ana', inTurn('Turnos febrero 2027', LOOSE, SECOND)), asked = plan(two).reply
  assert.equal(asked, 'La foto trae 2 semanas y no dice sus fechas. ¿Desde cuándo agendo los turnos de Ana: el lunes 1, el lunes 8 o el lunes 15 de febrero?')
  assert.deepEqual(brief(plan('El lunes 8', { history: talk(two, asked) })), ['2027-02-08 9:00 AM-3:00 PM Turno', '2027-02-10 3:00 PM-9:00 PM Turno', '2027-02-13 10:00 AM-2:00 PM Turno', '2027-02-15 3:00 PM-9:00 PM Turno', '2027-02-16 9:00 AM-3:00 PM Turno'])
  // Las cuatro semanas de un mes que tiene cuatro: no hay nada que preguntar. En enero, que toca cinco, sí.
  assert.deepEqual(days(plan(photo('los de Ana', inTurn('Turnos febrero 2027', LOOSE, SECOND, LOOSE, SECOND)))), ['02-01', '02-03', '02-06', '02-08', '02-09', '02-15', '02-17', '02-20', '02-22', '02-23'])
  assert.match(plan(photo('los de Ana', inTurn('Turnos marzo 2027', LOOSE, SECOND, LOOSE, SECOND))).reply, /: el lunes 1 o el lunes 8 de marzo\?$/)
  // Sin títulos, la misma persona el mismo día en dos tablas también son dos semanas.
  assert.match(plan(photo('los de Ana', `${LOOSE}\n\nTienda\n${SECOND}`)).reply, /: esta semana o la próxima\?$/)
  const loose = photo('los de Ana', inTurn('Turnos', LOOSE, SECOND)), when = plan(loose).reply, every = plan('todas las semanas', { repeats: true, history: talk(loose, when) }).reply
  assert.match(every, /Los repito cada 2 semanas\. ¿Desde cuándo/)
  const weekly = plan('la próxima', { repeats: true, history: talk(loose, when, 'todas las semanas', every) })
  assert.deepEqual(weekly.proposed_actions.map(({ recurrence }) => `${recurrence.startDate.slice(5)} ${recurrence.weekdays} ${recurrence.interval}`), ['02-01 1 2', '02-03 3 2', '02-06 6 2', '02-08 1 2', '02-09 2 2'])
  // Dos lugares a la vez, con otra gente cada día, valen los dos para todo el mes.
  assert.equal(plan(photo('los de Ana', 'Turnos febrero 2027\nTienda\nlunes: 9-15 | Ana\nmartes: 9-15 | Leo\nBodega\nlunes: 9-15 | Leo\nmartes: 9-15 | Ana')).proposed_actions.length, 8)
})

test('dates and hours as people write them', () => {
  const range = (line, context = { month: 2 }) => rangesIn(line, context, today).map(({ from, to }) => `${from}/${to}`)
  assert.deepEqual(range('1-7 y 15-21 de febrero'), ['2027-02-01/2027-02-07', '2027-02-15/2027-02-21']); assert.deepEqual(range('del 29 de marzo al 4 de abril'), ['2027-03-29/2027-04-04'])
  assert.deepEqual(range('1/2 al 7/2'), ['2027-02-01/2027-02-07']); assert.deepEqual(range('01-02-2027 al 07-02-2027'), ['2027-02-01/2027-02-07']); assert.deepEqual(range('Semana del lunes 1 al domingo 7'), ['2027-02-01/2027-02-07'])
  assert.deepEqual(rangesIn('28 de diciembre al 3 de enero', {}, '2026-12-20'), [{ from: '2026-12-28', to: '2027-01-03' }]); assert.deepEqual(range('Atención de 09:00 a 18:00'), [])
  const hours = text => hoursIn(text).map(({ from, to }) => `${from / 60}-${to === null ? '?' : to / 60}`)
  assert.deepEqual(hours('09:00-15:00'), ['9-15']); assert.deepEqual(hours('8 am - 4 pm'), ['8-16']); assert.deepEqual(hours('10 a 6'), ['10-18']); assert.deepEqual(hours('0830-1430'), ['8.5-14.5']); assert.deepEqual(hours('22:00 - 06:00'), ['22-6'])
  assert.deepEqual(hours('14:30'), ['14.5-?']); assert.deepEqual(hours('Sala 4'), [])
})

test('a school timetable, a menu or a list of tests are not rosters', () => {
  const school = 'Horario 2027\nDía | 08:30-10:00 | 10:15-11:45\nlunes: Química | Historia\nmartes: Historia | Química', dated = 'Semana del 1 al 7 de febrero\nlunes: 08:30 Química\nmartes: 10:15 Historia'
  for (const text of [school, dated, 'Menú del 1 al 7 de febrero\nlunes: Lentejas\nmartes: Pescado', 'Pruebas\nlunes 1: Química\nmiércoles 3: Historia']) for (const words of ['', 'solo química', 'agéndalo']) assert.equal(plan(photo(words, text)), null, `${words} ${text}`)
  assert.ok(weeklyInPhoto(photo('', school), 'Química', '2027-02-01', 'lunes'))
})

test('a row of a dated roster is never repeated every week', async () => {
  for (const [line, date, day] of [['lunes: 09:00-15:00 | Ana | Leo', '2027-02-01', 'lunes'], ['Ana', '2027-02-02', 'martes']]) assert.equal(weeklyInPhoto(photo(), line, date, day), null)
  // Un pedido que aquí no se entiende lo responde la IA: cada fecha queda como una sola, y las 18 caben.
  const mine = shiftsFor(tablesIn(ROSTER, today), 'Ana').shifts, clock = at => `${String(at / 60).padStart(2, '0')}:00`, days = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado']
  const actions = mine.map(({ title, date, from, to }) => wireAction({ type: 'create_event', title: `Pega ${title}`, dateISO: date, time: clock(from), durationMinutes: to - from, category: 'otro', sourceText: ROSTER.split('\n').find(line => line.startsWith(`${days[new Date(`${date}T12:00:00Z`).getUTCDay()]}:`)) }))
  const words = photo('los de ana en color rojo')
  const result = await ask(words, wirePlan(actions, { mode: 'proposal', userConfirmationText: 'Encontré los turnos de Ana.' }), { clientNow: now, events: [], tasks: [], iosBuild: 139, repeats: true })
  assert.equal(result.calls, 1); assert.equal(result.proposed_actions.length, 18); assert.ok(result.proposed_actions.every(action => action.type === 'add_event')); assert.match(result.sent.reminder, /TURNOS DE LA FOTO, ya contados y con todas sus fechas: Ana tiene 18: Tienda, 09:00 a 15:00: 2027-02-01, 2027-02-05, 2027-02-15, 2027-02-19; Bodega, 13:00 a 21:00: 2027-02-02,/); assert.doesNotMatch(result.sent.reminder, /Leo tiene/)
  // Lo que pasó con la IA real: el mismo turno en los dos lugares, uno de Leo y una cantidad que no era.
  const extra = [['Pega Tienda', '2027-02-02', 13], ['Pega Tienda', '2027-02-04', 13], ['Pega Bodega', '2027-02-01', 9], ['Pega Tienda', '2027-02-08', 9]].map(([title, dateISO, hour]) => ({ ...actions[0], title, dateISO, time: clock(hour * 60) }))
  const messy = await ask(words, wirePlan([...actions, ...extra, actions[3]], { mode: 'proposal', userConfirmationText: 'Encontré 26 turnos de Ana en la foto.' }), { clientNow: now, events: [], tasks: [], iosBuild: 139, repeats: true })
  assert.deepEqual(brief(messy), brief(result)); assert.match(messy.follow_up_question, /^Encontré 18 turnos de Ana en la foto\./); assert.doesNotMatch(messy.follow_up_question, /cruza/)
  const few = await ask(words, wirePlan(actions.filter(action => /Tienda/.test(action.title)), { mode: 'proposal', userConfirmationText: 'Encontré los turnos de Ana.' }), { clientNow: now, events: [], tasks: [], iosBuild: 139, repeats: true })
  assert.equal(few.proposed_actions.length, 12); assert.match(few.follow_up_question, /Van 12 de los 18 que tiene Ana en la foto\./)
  // Algo más que pidió en el mismo mensaje no es de la tabla: se queda.
  const also = rosterOnly({ mode: 'proposal', actions: [...actions, { ...actions[0], title: 'Dentista', dateISO: '2027-02-08', time: '16:00' }], userConfirmationText: '' }, { message: words, history: [], clientNow: now }, { todayISO: today })
  assert.equal(also.actions.length, 19)
})

test('the whole request is answered without the AI, and the photo is remembered whole', async () => {
  const first = await ask(photo('las cosas de Ana, agrégalas'), wirePlan(), { clientNow: now, events: [], tasks: [], iosBuild: 139 })
  assert.equal(first.calls, 0); assert.equal(first.proposed_actions.length, 18); assert.equal(first.proposed_actions[17].actionId, 'req-1:17')
  // La foto ya no es lo último que escribió: antes llegaba cortada a 1000 letras.
  const long = photo('', `${'Aviso para todo el equipo. '.repeat(40)}\n${ROSTER}`), history = talk(long, QUESTION, 'los de ana', first.follow_up_question, 'Aplicar', 'Agendé 18 actividades.')
  const later = await ask('también los de Leo', wirePlan(), { clientNow: now, events: [], tasks: [], iosBuild: 139, history })
  assert.equal(later.calls, 0); assert.equal(later.proposed_actions.length, 18)
  assert.equal(talkedPhoto(history, now), long); assert.equal(talkedPhoto(history, now + 2 * 864e5), null); assert.equal(talkedPhoto([]), null)
  assert.equal(sanitizeNovaRequest({ message: 'x', history: talk('a'.repeat(3000), 'b', 'c'), clientNow: now, clientTimezone: zone }).body.history[0].content.length, 1000)
  assert.equal(shiftNote('hola', [], { todayISO: today }, now), ''); assert.match(shiftNote('¿qué días trabaja Leo?', history, { todayISO: today }, now), /: Leo tiene 18: Bodega, 09:00 a 15:00: 2027-02-01/)
  assert.match(shiftNote(photo('¿quién abre el lunes 1?'), [], { todayISO: today }, now), /Ana tiene 18: .+\. Leo tiene 18: /)
  // Un menú con fechas no es de nadie, pero sus días también van contados.
  assert.match(shiftNote(photo('', 'Menú del 1 al 7 de febrero\nlunes: Lentejas\nmartes: Pescado'), [], { todayISO: today }, now), /TABLA DE LA FOTO, con las fechas de cada fila: lunes 2027-02-01: Lentejas; martes 2027-02-02: Pescado\./)
})

test('a long list has room to be written whole, whatever the everyday limit says', () => {
  const old = process.env.AI_MAX_OUTPUT_TOKENS
  try {
    process.env.AI_MAX_OUTPUT_TOKENS = '1600'
    for (const body of [{ message: photo('los de ana, pero ponles pega adelante') }, { message: 'los de ana, pero ponles pega adelante', history: talk(photo(), QUESTION), clientNow: now }]) assert.deepEqual(selectNovaRoutes(body).map(route => route.maxOutputTokens), [4000, 4000])
    assert.deepEqual(selectNovaRoutes({ message: 'comprar pan' }).map(route => route.maxOutputTokens), [1024, 1600])
  } finally { if (old === undefined) delete process.env.AI_MAX_OUTPUT_TOKENS; else process.env.AI_MAX_OUTPUT_TOKENS = old }
})

test('the people of a table are people, not its subjects or its hours', () => {
  assert.deepEqual(peopleIn(tablesIn(ROSTER, today)).sort(), ['Ana', 'Leo'])
  assert.deepEqual(peopleIn(tablesIn('Turnos 1-7 febrero\nDía | Hora | Encargado | Sucursal\nlunes: 9-13 | Ana | Centro', today)), ['Ana'])
  assert.deepEqual(peopleIn(tablesIn('Turnos 1-7 febrero\nDía | Asignatura | Encargado\nlunes: Química | Ana', today)), ['Ana'])
})
