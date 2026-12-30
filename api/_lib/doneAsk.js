// «Ya saqué la basura», «ya fui a yoga», «listo, llamé al banco»: cuenta que hizo algo que está en la agenda, y no en las
// tareas. La IA solo sabía completar tareas: decía «no encontré esa tarea», preguntaba la hora, o completaba otra.
import { addCivilDays } from './dateContext.js'
import { daysNamed } from './dayAsked.js'
import { baseName } from './lastingName.js'
import { saidNumber } from './numbered.js'
import { lastSaid } from './lastSaid.js'
import { clockMentions, explicitClockEvidence } from './novaCaptureEvidence.js'
import { dayWords } from './pointedAt.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
/** Desde esta build la app sabe marcar una actividad como hecha. */
export const MARKS_EVENTS = 121
const pronouns = '(?:(?:me|te|se|nos|le|les|la|lo|las|los) )*'
/** Verbos que sirven para cualquier cosa: «fui a yoga», «tuve la reunión», «hice la cama». */
const generic = '(?:fui|fuimos|hice|hicimos|tuve|tuvimos|termine|terminamos|complete|completamos|acabe|acabamos|volvi de|volvimos de|sali de|salimos de)'
const isPast = new RegExp(`\\b(?:ya|listo|lista|recien)[ ,]+${pronouns}(?:${generic}|[a-z]{2,}(?:e|i|imos|amos)|puse|traje|di|vi|estuve)\\b|\\b(?:acabo|acabamos) de [a-z]+r|\\b(?:llegue|llegamos|sali|salimos) (?:recien )?del?\\b|\\b${generic}\\b|\\b(?:ya )?(?:esta|estan|quedo|quedaron) (?:list|hech|pagad|terminad|completad)[oa]s?\\b|\\b(?:marc|dej)[a-z]* .{0,40}\\b(?:hech|completad|list|terminad)[oa]s?\\b`)
const notYet = /[?¿]|\b(?:hasta que|cuando|apenas|para que|antes de que|una vez que|ojala|espero que)\b|\b(?:todavia|aun) no\b|\bno (?:he|pude|pudimos|alcance|alcanzamos|fui|fuimos|hice|tuve|lo|la|voy|ire)\b|\bya (?:no|voy|vamos|casi|mismo|que|estoy|estamos|viene|vienen|sale|salen|empieza|tengo|quiero|puedo)\b|\bcasi\b/
/** «Ya llegué a yoga», «ya empecé a estudiar»: recién comienza. «Llegué del dentista» sí terminó. */
const starting = /\b(?:llegue|llegamos|entre|entramos|empece|empezamos|comence|comenzamos|parti|partimos|sali|salimos|me sente|nos sentamos)\b(?! (?:recien |hace \w+ )?(?:del?|bien|mal)\b)/
/**
 * «Ya, que sea los miércoles», «ya, este jueves», «ya, avísame a las 8», «listo, dale»: ese «ya» es una muletilla, y ninguna de esas palabras
 * es algo que se hizo. Una orden lleva la tilde antes del final («avísame»); lo hecho, al final («compré»).
 */
const NOT_DONE = new Set(('que porque aunque este ese donde adonde desde entre durante siempre tarde noche doce once trece catorce quince siete nueve veinte grande asi casi ahi alli aqui nadie clase cine viaje parque baile informe cafe jose bebe chile dale vale dele deme sale puede hace tiene viene quiere debe parece sigue pide dice hombre padre madre nombre parte base ambos dime dame ponme ponle hazme hazle tenme diles dile').split(' '))
const STRONG_PAST = /^(?:hice|puse|traje|tuve|estuve|anduve|pude|supe|quise|vine|dije|di|vi|fui)$/
const asDone = message => String(message || '').normalize('NFC').toLowerCase().replace(/(?<!\p{L})((?:ya|list[oa]|reci[eé]n)[ ,]+(?:(?:me|te|se|nos|le|les|la|lo|las|los) )*)(\p{L}+)/gu, (whole, lead, word) => {
  const plain = norm(word)
  if (!/[ei]$/.test(plain) || STRONG_PAST.test(plain)) return whole
  const order = /[áéíóú]\p{L}*[^éí]$/u.test(word) || /(?:avisa|recuerda|acuerda|agenda|anota|deja|cambia|pasa|manda|guarda|borra|mueve|quita|saca|crea|agrega|programa|despierta|muestra|cuenta|explica|busca|ayuda|corre|elimina|cancela|escribe|apunta)(?:me|le|les|te|nos)$/.test(plain)
  return NOT_DONE.has(plain) || order || /^ya\s*,/.test(lead) && !/[éí]$/.test(word) ? `${whole}_` : whole
})
/** Cuenta que algo ya está hecho. «Ya no voy», «ya voy», «todavía no» o una pregunta, no. `title` es lo que acaba de sonarle:
 *  «ya salí» a «Salir al aeropuerto» sí lo cumple. */
export const tellsDone = (message, title = '') => {
  const said = norm(message).replace(/\s+/g, ' '), told = norm(asDone(message)).replace(/\s+/g, ' '), verb = (norm(title).match(/^[a-z]{3,}(?:ar|er|ir)\b/) || [''])[0].slice(0, 4), began = said.match(starting)?.[0]
  return said.length <= 240 && !notYet.test(said) && isPast.test(told.replace(/\bque (?:(?!ya\b)[a-z]+ ){0,5}(?:termine|acabe|complete)\b(?= (?:en|el|a|al|antes|despues|hasta)\b)/g, ' ')) && !(began && !(verb && began.startsWith(verb.slice(0, 3))))
}

/** Lo que cuenta, sin lo que pregunta: «ya regué las plantas, ¿qué me falta?» también lo da por hecho. «Ya la saqué, ¿cierto?» pregunta. */
export const plainly = message => {
  const text = String(message || ''), rest = text.replace(/[^,.;:!?\n]*\?+/g, asked => /^[\s¿]*(?:(?:o|y) )?(?:no|si|cierto|verdad|correcto|o que|te acuerdas|ya|eh|ok)[\s?]*$/i.test(norm(asked)) ? asked : ' ')
  return /[?¿]/.test(rest) ? text : rest.replace(/\s+/g, ' ').trim()
}
/** Además de contar lo que hizo, pregunta algo de su agenda: «…, ¿qué me queda para mañana?». */
export const asksBesides = message => /\?/.test(message) && plainly(message) !== String(message).replace(/\s+/g, ' ').trim()
  || /(?:^|[,.;:] *|\b(?:y|ahora|entonces) )(?:que|cual(?:es)?|cuant[oa]s?|a que hora|cuando) (?:mas |otras? )?(?:cosas? )?(?:me |te |nos )?(?:queda|falta|toca|tengo|hay|sigue|viene|hago|es|son)\b/.test(norm(message))
/** «Me tomé la pastilla», «salí con Ana»: la tilde dice que ya pasó. «Iré», «compraré» es lo que viene. */
const simplePast = text => (String(text || '').toLowerCase().normalize('NFC').match(/\p{L}{2,}[éí](?!\p{L})/gu) || []).some(word => !/(?:[aei]ré|^(?:así|aquí|allí|ahí|también|qué|porqué|café|bebé|josé|comité))$/.test(word))
const marking = /\b(?:marc|marq|complet|tach|termin(?!al)|hech[oa]|list[oa]s?\b|realiz|cumpl|ya (?:esta|quedo))/
const SMALL = new Set(['con', 'del', 'los', 'las', 'una', 'uno', 'por', 'para', 'que', 'mis', 'sus'])
/** «Sacar» en cualquier tiempo: sac-, saqu-; «pagar»: pag-, pagu-. */
const root = verb => { const base = verb.slice(0, -2), last = base.at(-1); return last === 'c' ? `${base.slice(0, -1)}(?:c|qu)` : last === 'z' ? `${base.slice(0, -1)}[zc]` : last === 'g' ? `${base}u?` : base }
const isVerb = word => /^[a-z]{3,}(?:ar|er|ir)$/.test(word)
// Quien pregunta a veces trae el mensaje como se escribió: «Médico» no se encontraba en «cuando vaya al médico».
let heard1 = null, plain1 = ''
const normed = said => said === heard1 ? plain1 : (heard1 = said, plain1 = norm(said))
/** 2: dice todo su nombre, aunque conjugue el verbo. 1: todo menos el verbo («hice la cama» por «Tender la cama»). */
export function names(title, message) {
  const said = normed(message)
  // «Terminé la guía 1» no nombra «Guía 2 de mate», y a «Guía 1 de mate», sí.
  const number = saidNumber(title, said)
  if (number < 0) return 0
  const words = (norm(baseName(title)).match(/[a-z0-9]{3,}/g) || []).filter(word => !SMALL.has(word))
  const has = word => new RegExp(`\\b${isVerb(word) && word.length > 4 ? root(word) : word.length > 5 ? word.slice(0, -2) : word}`).test(said)
  if (number > 0) return words.length && isVerb(words[0]) && !has(words[0]) ? 1 : 2
  return !words.length ? 0 : words.every(has) ? 2 : words.length > 1 && isVerb(words[0]) && words.slice(1).every(has) ? 1 : 0
}
/** Lo que da por hecho, sin lo que le queda: «ya fui a yoga, así que hoy me queda la cena nomás». */
const aDay = '(?:hoy|manana|pasado manana|(?:el |este )?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)(?: \\d{1,2})?)'
// «Ya me tomé la pastilla y mañana almuerzo donde mi mamá»: ese día es del almuerzo. Marcaba la pastilla de mañana.
const another = new RegExp(`\\s+y\\s+(?=${aDay}\\s+[a-z])|\\s+(?=${aDay}\\s+(?:tengo|tenemos|hay|voy|vamos|toca|almuerzo|almorzamos|ceno|cenamos|debo|quiero|necesito|viene|vienen|es|hago|salgo|me|te|nos|despiert|avis|recuerd|acuerd|anot|agend|pon)[a-z]*\\b)`)
const donePart = said => said.split(another).flatMap(part => part.split(/[.,;:]+|\b(?:asi que|pero|entonces|ahora|y (?:hoy |ahora )?(?:solo )?me (?:queda|falta)n?|solo me (?:queda|falta)n?)\b/)).filter(part => isPast.test(part)).join(' , ')
/** «No me avises del yoga y ya compré el pan»: lo hecho es el pan. ¿Da por hecha otra cosa (`others`), y esta la nombra aparte? */
export function doneElsewhere(message, title, others = []) {
  const parts = String(message || '').split(/[.,;:\n]+|(?<!\p{L})(?:y|pero|entonces|as[ií] que)(?!\p{L})/iu).map(part => ({ said: norm(part).replace(/\s+/g, ' ').trim(), done: tellsDone(part) || closes(norm(part).replace(/\s+/g, ' ').trim()) })).filter(({ said }) => said)
  const has = (name, done) => parts.some(part => part.done === done && names(name, part.said))
  return !!title && has(title, false) && !has(title, true) && others.some(name => name && has(name, true))
}
const start = event => { const [, hour, minute, half] = /(\d{1,2}):(\d{2})\s*([AP]M)?/i.exec(event?.time || '') || []; return hour === undefined ? null : (Number(hour) % 12 + (half ? /p/i.test(half) ? 12 : 0 : Number(hour) >= 12 ? 12 : 0)) * 60 + Number(minute) }
const clock = minutes => `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
const plain = title => norm(title).replace(/\s+/g, ' ').trim()

/** Entre las 00:00 y las 05:00 lo de anoche todavía es «hoy» para quien no se ha acostado. */
const lastNight = context => (start({ time: context?.currentTime24 }) ?? 720) < 300 ? addCivilDays(context.todayISO, -1) : null
const isChore = event => isVerb((norm(event?.title).match(/[a-z]+/) || [''])[0])
/** De madrugada, lo que toca recién en más de cuatro horas no es lo que acaba de hacer. Un encargo suelto sí se puede hacer antes. */
const isTonights = (event, context) => !!lastNight(context) && event.date === context.todayISO && (!!event.repeats || !isChore(event)) && (start(event) ?? 0) - start({ time: context.currentTime24 }) > 240

/**
 * Lo que dio por hecho: `{ event }`; `{ next }` si se repite y hoy no tocaba; `{ asks }` si es una cita de otro día, que puede
 * no ser la misma («ya fui al dentista», y queda un control en enero); `{ none }` si habla de una de ayer que no está. `null`: no
 * es nada de la agenda.
 * `refers` dice si habla de esa sin nombrarla.
 */
export function doneEvent(action, { message, history = [], events = [], context, heard = null, refers = () => false }) {
  const today = context?.todayISO
  if (!today) return null
  const said = norm(message).replace(/\s+/g, ' '), now = start({ time: context.currentTime24 }) ?? 0
  // «La pastilla me la tomo a las 9» nombra una, y no la da por hecha.
  if (clockMentions(message).length && !tellsDone(message) && !tellsDone(plainly(action?.sourceText)) && !(simplePast(action?.sourceText) && !clockMentions(action.sourceText).length) && !marking.test(said)) return null
  const night = lastNight(context), live = events.filter(event => event?.id && event.title && event.date >= (night || today) && !event.done && !event.completed && !event.cancelled)
  const inIt = text => new Map(live.map(event => [event, names(event.title, text)]).filter(([, level]) => level)), told1 = inIt(donePart(said))
  const how = told1.size ? told1 : inIt(said), best = Math.max(0, ...how.values())
  const named = [...how].filter(([, level]) => level === best).map(([event]) => event)
  const told = live.find(event => event.id === action?.targetEventId || event.id === action?.targetTaskId) || null
  const own = told && (how.get(told) === best && best > 0 || !named.length && action.confidence !== 'low' && (refers(told) || told.id === heard || tellsDone(message))) ? told : null
  const one = own || (new Set(named.map(event => plain(event.title))).size === 1 ? named[0] : null)
  if (!one) return null
  const same = live.filter(event => plain(event.title) === plain(one.title)).sort((a, b) => a.date === b.date ? (start(a) ?? 0) - (start(b) ?? 0) : a.date < b.date ? -1 : 1)
  // «Ya me tomé la pastilla, ¿qué me queda para mañana?»: ese «mañana» es de la pregunta. Completaba la de mañana.
  const days = daysSaid(donePart(said) || plainly(action?.sourceText?.trim() || message), history, today), there = same.filter(event => days.includes(event.date))
  if (there.length) return { event: own && there.includes(own) ? own : there[0] }
  // «Ayer fui al dentista», y el de la agenda es el de hoy a las 17:00: es otra cita. Un encargo sí queda hecho antes de su día.
  if (days.length && days.every(day => day < today) && !(isChore(one) && !same[0].repeats)) return one.repeats ? { next: same.find(event => event.date >= today) || same[0] } : { none: true }
  const rang = same.find(event => event.id === heard)
  if (rang) return { event: rang }
  const [closest] = same.filter(event => event.date === today).sort((a, b) => Math.abs((start(a) ?? now) - now) - Math.abs((start(b) ?? now) - now)), past = same.findLast(event => event.date === night)
  // A las 00:30, «ya me tomé la pastilla» marcaba la de las 21:00 de ese día que recién empezaba, y esa noche ya no avisaba.
  if (past && (!closest || (start(closest) ?? now) - now > 240)) return { event: past }
  if (closest) return !isTonights(closest, context) ? { event: closest } : closest.repeats ? { next: closest } : { asks: closest }
  // Un encargo se puede hacer antes: «ya pagué el arriendo», que tocaba el 5.
  const [first] = same, chore = isChore(first)
  if (chore && (!first.repeats || first.date === addCivilDays(today, 1) || /\bmes\b/.test(norm(first.repeats)) && first.date <= addCivilDays(today, 10))) return { event: first }
  return first.repeats ? { next: first } : { asks: first }
}
/** Lo hizo, y la IA no trajo nada: solo vale con el verbo de esa actividad o uno que sirve para todo. «Hablé con Paula de la reunión» no la termina. */
export function clearlyDone(message, event) {
  const said = norm(message).replace(/\s+/g, ' '), verb = (norm(event?.title).match(/[a-z]+/) || [''])[0]
  return tellsDone(message) && (new RegExp(`\\b${generic}\\b`).test(said) || isVerb(verb) && new RegExp(`\\b${root(verb)}(?:e|i|imos|amos)\\b`).test(said))
}
/** «Lo del banco listo», «la luz pagada»: también es contarlo. «Necesito el informe listo», no. */
const closes = part => /\b(?!(?:la|las|el|los|una?|estoy|esta|este|mi|tu|su|de|en|todo) )[a-z]{3,} (?:ya )?(?:(?:esta|quedo) )?(?:list|hech|terminad|pagad|entregad|enviad|comprad)[oa]s?\W*$/.test(part) && !/\b(?:tengo|tener|necesito|quiero|debo|hay que|dejar|para|cuando|falta|sin|no)\b/.test(part)
/**
 * «Ya regué las plantas y lo del banco listo», y la IA trajo una sola o solo contestó: lo de hoy y las tareas que dio por
 * hechas, con su verbo o con todo su nombre. `items` son actividades (`title`) y tareas (`label`).
 */
export function alsoDone(message, { items = [], context, taken = [] }) {
  const today = context?.todayISO, told = tellsDone(message)
  if (!today || !told) return []
  const parts = norm(message).replace(/\s+/g, ' ').split(/[.,;:]+| y |\b(?:tambien|ademas|asi que|pero)\b/).map(part => part.trim()).filter(Boolean)
  const night = lastNight(context), called = item => item.title || item.label, open = items.filter(item => item?.id && !item.done && !item.completed && !item.cancelled && (item.label || item.date === today && !isTonights(item, context) || !!night && item.date === night))
  return open.filter(item => !taken.includes(item.id) && parts.some(part => {
    const level = names(called(item), part)
    // «Listo, pagué la luz y regué las plantas»: el «listo» vale para las dos. «Recuérdame que pague la luz» no empieza con el verbo.
    const verb = (norm(called(item)).match(/[a-z]+/) || [''])[0], begins = isVerb(verb) && new RegExp(`^(?:(?:ya|lista?o?|tambien|recien|me|le|les|lo|la|los|las|nos) )*${root(verb)}(?:e|i|imos|amos)\\b`).test(part)
    if (!(level === 2 && (begins || clearlyDone(part, { title: called(item) }))) && !(level && closes(part))) return false
    // «Lo del banco», y hay dos cosas del banco con otro nombre: no dijo cuál.
    return new Set(open.filter(other => names(called(other), part) >= level).map(other => plain(called(other)))).size === 1
  }) && open.filter(other => !other.label === !item.label && plain(called(other)) === plain(called(item))).length === 1)
}
const IRREGULAR = { hacer: 'hag', poner: 'pong', salir: 'salg', traer: 'traig', ver: 've', recoger: 'recoj' }
const orders = /\b(?:anot|agend|recuerd|acuerd|avis|pon(?!go\b|erme\b)|cre[ae]|dej|agreg|agrueg|program|guard|marc|marq|complet|cambi|muev|corr[ae]|borr|elimin|quit)[a-z]*\b|\balarma\b/
/** Cuenta que va a hacer esto, a su hora o ahora: «saco la basura altiro», «a las 9 me tomo la pastilla», «voy a yoga». Con otra hora u otro día es un cambio, y no es de aquí. */
export function goingToDo(message, item, { history = [], context }) {
  const today = context?.todayISO, title = item?.title || item?.label, verb = (norm(title).match(/[a-z]+/) || [''])[0]
  if (!today || !title || item.title && item.date !== today) return false
  const base = verb.slice(0, -2), stem = IRREGULAR[verb] || base.replace(/e([^aeiou]*)$/, '(?:e|ie|i)$1').replace(/o([^aeiou]*)$/, '(?:o|ue)$1')
  const says = isVerb(verb) ? new RegExp(`\\b${stem}o\\b|\\b(?:voy|vamos|ire|iremos|tengo que ir) a ${verb}[a-z]{0,4}\\b|\\b${verb}(?:e|emos)\\b`) : /\b(?:voy|vamos|parto|partimos|ire|iremos)\b/
  return norm(message).replace(/\s+/g, ' ').split(/[.,;:?!¿¡]+| y |\b(?:pero|despues|luego|entonces)\b/).some(part => says.test(part) && names(title, part) >= (isVerb(verb) ? 1 : 2) && !orders.test(part) && !/\bno\b/.test(part)
    && clockMentions(part).every(at => start(item) !== null && start(item) % 720 === at % 720) && daysSaid(part, history, today).every(day => day === today))
}
/** …y la IA lo marcó como hecho, lo anotó otra vez o lo pasó a esta misma hora: no hay nada que cambiar. */
export function aboutToDo(action, { message, history = [], events = [], tasks = [], context }) {
  if (!/^(?:complete_task|edit_event|edit_task|create_event|create_reminder|create_task)$/.test(action?.type || '') || action.done === false) return null
  const today = context?.todayISO, called = item => plain(item.title || item.label), live = item => item?.id && !item.done && !item.completed && !item.cancelled
  const item = /^create_/.test(action.type) ? [...events.filter(event => live(event) && event.date === today), ...tasks.filter(live)].find(other => called(other) === plain(action.title)) : tasks.find(task => live(task) && task.id === action.targetTaskId) || events.find(event => live(event) && event.id === action.targetEventId)
  if (!item || !goingToDo(message, item, { history, context })) return null
  if (action.type === 'complete_task') return item
  const now = start({ time: context.currentTime24 }), at = action.time ? start(action) : null, asksNotice = /\b(?:avis|recuerd|acuerd)[a-z]*\b|\balarma\b/.test(norm(message))
  if (at !== null && at !== start(item) && Math.abs(at - now) > 5 || action.dateISO && action.dateISO !== item.date || asksNotice && (action.alert || action.reminderOffsetMinutes != null)) return null
  return /^edit_/.test(action.type) && action.title?.trim() && plain(action.title) !== called(item) || action.place || action.durationMinutes > 0 ? null : item
}
const yesterday = (text, today) => /\b(?:ayer|anoche)\b/.test(norm(text)) ? [addCivilDays(today, -1)] : []
/** Ya la había marcado, y lo cuenta otra vez: sin esto se completaba la de mañana. */
export function alreadyDone(message, { history = [], doneEvents = [], events = [], context }) {
  const today = context?.todayISO, part = donePart(norm(message).replace(/\s+/g, ' '))
  // «Ya hice yoga, y mañana a las 10 paso al correo»: el día es de lo otro.
  if (!today || !doneEvents.length || !tellsDone(message) || daysSaid(part, history, today).some(day => day !== today)) return null
  return doneEvents.find(event => event.date === today && names(event.title, part) && !events.some(other => other?.date === today && plain(other.title) === plain(event.title))) || null
}
const unfinished = /\b(?:todavia|aun) no\b|\bdesmarc[a-z]*\b|\b(?:dej|pon|vuelv|qued)[a-z]* .{0,40}\bpendientes?\b|\bno (?:esta|estaba|estan|estaban) (?:list|hech|pagad|terminad|completad)[oa]s?\b|\bsin (?:hacer|completar)\b/
/** «No la saqué»: un verbo que sirve para todo, o el de esa actividad. «No me sirve» no la reabre. */
const unmade = (event, said) => {
  const verb = (norm(event.title).match(/[a-z]+/) || [''])[0], own = isVerb(verb) ? `|${root(verb)}(?:e|i|imos|amos|ado|ido|o)` : ''
  return unfinished.test(said) || new RegExp(`\\bno (?:he |hemos )?${pronouns}(?:he |hemos )?(?:${generic}|alcance|alcanzamos|pude|pudimos|ido|hecho|podido|alcanzado${own})\\b`).test(said)
}
/** Cuenta que eso no lo hizo: «no llamé a mi mamá». */
export const leftUndone = (event, message) => unmade(event, norm(message).replace(/\s+/g, ' ').trim())
/** «Era la de ayer», cuando Focus acaba de decir «marqué la de hoy». */
const wasBefore = /^\W*(?:(?:ah|no|perdon|oye|si|ya|es que)[, ]+)*(?:(?:era|fue|es|hablaba de|me referia a|digo|decia|la que me tome (?:era|fue)) )?(?:la|el|lo) de (?:ayer|anoche)\b[^.;?¿]{0,30}$/
/** «Sí» o «ayer», a «si hablabas de la de ayer, dime». */
const saysBefore = (said, history) => wasBefore.test(said) || /\bsi hablabas de la de ayer, dime\b/.test(norm(lastSaid(history)))
  && /^\W*(?:(?:si|sip|sii+|ah|no|ya|claro|exacto|eso|correcto|perdon|esa|era|es|la|el|lo|de|porfa|gracias|ayer|anoche)\W*)+$/.test(said) && (/\b(?:ayer|anoche)\b/.test(said) || /^\W*(?:si|sip|sii+|ya|claro|exacto|eso|correcto)\b/.test(said))
/** «La de ayer nomás, y despiértame a la 1»: contesta eso, y después pide otra cosa. */
const firstPart = said => said.split(/[,.;]+\s*(?:(?:y|pero) )?|\s+y\s+/)[0].trim()
/** Era la de ayer: la de hoy vuelve a estar pendiente y, si la de anoche sigue ahí, es la que se hizo. */
export const meantBefore = (message, history) => { const said = norm(message).replace(/\s+/g, ' ').trim(); return saysBefore(said, history) || saysBefore(firstPart(said), history) }
/** Lo que Focus acaba de completar, según su recibo. */
const lastCompleted = (history, doneEvents) => { const receipt = norm(lastSaid(history)); return doneEvents.filter(event => receipt.includes(`complete «${norm(event.title)}»`)) }
/** Los días que dice, también «ayer». */
const daysSaid = (message, history, today) => [...daysNamed(message, history, today), ...yesterday(message, today)]
/**
 * «Al final no la saqué», «todavía no voy al banco», «desmárcala»: lo que ya había marcado vuelve a estar pendiente. Lo nombra, o
 * es lo último que Focus completó. La IA no lo ve en la agenda: lo creaba de nuevo o decía que lo dejaba así, sin hacerlo.
 */
export function undoneEvents(message, { history = [], doneEvents = [], events = [], context }) {
  const today = context?.todayISO, said = norm(message).replace(/\s+/g, ' ').trim()
  // Con otra hora es otra cosa: que le avise más tarde. «Todavía no me la tomo, avísame a las 9», y es a las 21:00, la reabre.
  const clocks = clockMentions(message), atThat = event => clocks.every(at => start(event) !== null && start(event) % 720 === at % 720)
  if (today && doneEvents.length && meantBefore(message, history)) return lastCompleted(history, doneEvents).filter(event => event.date === today)
  if (!today || !doneEvents.length || said.length > 160 || /[?¿]/.test(String(message)) || clocks.length > 1) return []
  const own = event => { const verb = (norm(event.title).match(/[a-z]+/) || [''])[0]; return isVerb(verb) && new RegExp(`\\b${root(verb)}[a-z]*\\b`).test(said) }
  const recent = history.slice(-8).filter(item => item?.role === 'assistant').map(item => norm(item.content)).join('\n'), last = lastCompleted(history, doneEvents)
  // «Todavía no me la tomo», dos mensajes después: la que completó hace un rato y se dice con ese verbo.
  const marked = last.length ? last : doneEvents.filter(event => recent.includes(`complete «${norm(event.title)}»`) && own(event))
  const named = doneEvents.filter(event => names(event.title, said)), pool = (named.length ? named : said.length <= 70 ? marked : []).filter(event => unmade(event, said) && atThat(event))
  const titles = [...new Set(pool.map(event => plain(event.title)))], days = daysSaid(message, history, today)
  // Completó varias y no dice cuál.
  if (!titles.length || titles.length > 1 && !named.length && !/\b(?:las|los|ningun[oa]|nada)\b/.test(said)) return []
  return titles.flatMap(name => {
    const same = pool.filter(event => plain(event.title) === name).sort((a, b) => a.date < b.date ? 1 : -1)
    const waiting = events.some(event => event?.date === today && plain(event.title) === name)
    // «Todavía no me tomo la pastilla» es la de hoy, que sigue ahí; la de ayer no se toca. «Déjalo para mañana» la mueve.
    const one = days.length ? same.find(event => days.includes(event.date)) : (waiting ? null : same.find(event => event.date === today) || (marked.some(event => plain(event.title) === name) ? same[0] : null))
    return one ? [one] : []
  })
}
const changing = '(?:(?:borr|elimin|quit|cancel|cambi|muev|mov|atras|adelant|posterg|edit|renombr)[a-z]*|(?:pas|corr)(?:a|as|e|en|o|emos|amos|ar|er)?(?:me)?l[oa]s?|(?:pas(?:a|ar|o|emos)|corr(?:e|er|emos|o)) (?:el|la|lo|los|las))'
/**
 * «No alcancé a llamar, déjalo para mañana», «al final no la saqué, avísame a las 10», «borra la de hoy»: algo que ya había
 * marcado y ahora quiere para otra hora, otro día, o borrar. No viaja en la agenda, y la IA decía que no lo encontraba.
 */
export function recalledEvents(message, { history = [], doneEvents = [], events = [], context }) {
  const today = context?.todayISO, said = norm(message).replace(/\s+/g, ' ').trim()
  if (!today || !doneEvents?.length || said.length > 160) return []
  const named = doneEvents.filter(event => names(event.title, said)), days = daysSaid(message, history, today)
  const clocks = clockMentions(message).length > 0, change = !tellsDone(message) && new RegExp(`\\b${changing}\\b`).test(said), pronoun = new RegExp(`\\b(?:borr|elimin|quit|cancel|cambi|muev|mov|corr|pas|atras|adelant|posterg|edit|renombr)[a-z]*l[oa]s?\\b`).test(said)
  const pool = (named.length ? named : said.length <= 90 ? lastCompleted(history, doneEvents) : []).filter(event => (clocks || days.some(day => day !== event.date)) && unmade(event, said) || change && (named.length > 0 || pronoun))
  return [...new Set(pool.map(event => plain(event.title)))].flatMap(name => {
    const same = pool.filter(event => plain(event.title) === name).sort((a, b) => a.date < b.date ? 1 : -1), one = same.find(event => days.includes(event.date)) || same.find(event => event.date === today) || same[0]
    // Si le queda otra con ese nombre, «mueve yoga al jueves» es esa.
    return events.some(event => plain(event?.title) === name) && !unmade(one, said) && !days.includes(one.date) ? [] : [one]
  }).slice(0, 3)
}
/**
 * «El yoga de la mañana no lo hice, déjalo para mañana»: ya pasó y sigue en la agenda. Es ese mismo que cambia de día; la IA
 * lo anotaba de nuevo, y se le preguntaba una hora que ya tiene.
 */
export function missedEvents(message, { events = [], history = [], context }) {
  const today = context?.todayISO, said = norm(message).replace(/\s+/g, ' ').trim(), now = start({ time: context?.currentTime24 })
  if (!today || now === null || said.length > 200) return []
  const night = lastNight(context), past = events.filter(event => event?.id && (event.date === today && start(event) <= now || !!night && event.date === night) && !event.done && !event.completed && !event.cancelled && start(event) !== null && names(event.title, said) && unmade(event, said))
  const days = daysSaid(message, history, today).filter(day => day !== past[0]?.date)
  // Si ese día ya hay otra igual, no se mueve encima.
  return past.length === 1 && (days.length === 1 || !days.length && clockMentions(message).length === 1) && !events.some(event => event !== past[0] && plain(event?.title) === plain(past[0].title) && days.includes(event.date)) ? past : []
}
export const recalledNote = (events, message, context) => !events?.length ? '' : ` ${events.map(event => `${title(event)}, ${moment(event, context)},`).join(' y ')} ya estaba marcado como hecho y sigue en su agenda: ${/\b(?:borr|elimin|quit|cancel)[a-z]*\b/.test(norm(message)) ? 'delete_event de ese mismo, sin preguntar si prefiere moverlo.' : 'lo quiere para otra hora o día→edit_event de ese mismo; no crees otro.'}`
/**
 * Para cuándo lo quiere ahora: el día que dijo, o hoy, y la hora que dijo, la próxima que venga («avísame a las 10», a las
 * ocho de la noche, son las 22:00). `time` es la que entendió la IA. Sin hora dicha, conserva la suya.
 */
export function recalledFor(event, message, { history = [], context, time = null, dateISO = null }) {
  const today = context.todayISO, now = start({ time: context.currentTime24 }) ?? 0, clocks = clockMentions(message), [day] = daysSaid(message, history, today)
  if (clocks.length !== 1) return { dateISO: day || dateISO, time: clocks.length ? time : null }
  const sure = explicitClockEvidence(message), options = sure ? [start({ time: sure })] : [clocks[0], clocks[0] + 720], theirs = start({ time }), fits = theirs !== null && theirs % 720 === clocks[0]
  const next = options.find(at => at > now)
  if ((day || today) === today && next !== undefined) return { dateISO: today, time: clock(fits && theirs > now ? theirs : next) }
  return { dateISO: day || context.tomorrow, time: clock(fits ? theirs : options.find(at => at >= 720 === (start(event) ?? 0) >= 720) ?? options[0]) }
}
/** Lo que queda en la agenda con el nombre de una tarea que acaba de terminar: su aviso, o su rato. */
export function twinOf(label, { events = [], doneEvents = [], ...rest }) {
  // La de hoy ya la había marcado: la que queda es otra.
  const ready = doneEvents.some(event => event?.date === rest.context?.todayISO && plain(event.title) === plain(label))
  const same = events.filter(event => event?.title && plain(event.title) === plain(label) && !(ready && event.date !== rest.context?.todayISO))
  const found = same.length ? doneEvent({ targetEventId: same[0].id, confidence: 'high' }, { ...rest, events: same }) : null
  return found?.event || (found?.next ? null : same.find(event => event.date === rest.context?.todayISO)) || null
}
export const isAhead = (event, context) => event.date > context.todayISO || event.date === context.todayISO && (start(event) ?? 1440) > (start({ time: context.currentTime24 }) ?? 0)
const asksDone = /\bque (?:(?:mas|otras?|cosas|ya) )*(?:hice|he hecho|llevo|complete|termine|logre|alcance)\b|\bque (?:mas )?(?:me )?(?:falta|queda)n?\b|\bcuant[oa]s? .{0,24}\b(?:hice|complete|llevo|falta|queda)[a-z]*\b|\b(?:ya|hoy) (?:hice|termine|complete) todo\b|\bcomo (?:voy|estuvo (?:mi|el) dia)\b|\b(?:que|cual(?:es)?|algo) .{0,20}\b(?:marcad|complet|hech|list)[oa]s?\b|\b(?:quedo|quedaron|esta|estan|siguen?) (?:(?:marcad|como|bien|ya|todo)[oa]?s? )*(?:hech|complet|marcad|list)[oa]s?\b/
/** Lo ya hecho no viaja en la agenda: se cuenta solo si el mensaje va de eso. */
export function doneNote(message, doneEvents = [], context) {
  if (!doneEvents?.length || !context?.todayISO) return ''
  const said = norm(message), about = /[?¿]/.test(String(message)) || tellsDone(message) || unfinished.test(said) || /\b(?:borr|elimin|quit|cambi|muev|mov|edit|atras|adelant)[a-z]*\b/.test(said)
  const named = about ? doneEvents.filter(event => names(event.title, said)) : [], list = asksDone.test(said) ? doneEvents : named
  return list.length ? ` Esto YA LO HIZO y lo marcó como completado, por eso no está en events: ${list.slice(0, 8).map(event => `${title(event)} (${moment(event, context)})`).join(', ')}. ¿Lo hizo? Sí, dilo con seguridad. ¿Qué hizo? Cuenta solo eso; lo que falta va aparte y es lo de events y tasks. Si pide algo nuevo con ese nombre, hazlo como siempre.` : ''
}
/** «Entonces quedó hecho el de hoy»: habla de lo que ya está marcado. No se completa otra que se llame igual. */
export const saysItStands = (message, label, { doneEvents = [], context }) => /\b(?:quedo|quedaron|sigue|siguen|estaba|estaban) (?:(?:ya|marcad[oa]s?|como|todo) )*(?:hech|marcad|list|complet)[oa]s?\b/.test(norm(message))
  ? doneEvents.find(event => event?.date === context?.todayISO && plain(event.title) === plain(label)) || null : null
const claimed = /\b(?:hech|marcad|completad|list)[oa]s?\b|\b(?:marque|complete)\b/
/** «Basura marcada como hecha», y nadie la marcó: esa frase no va. `ready` es lo que sí está hecho o se completa ahora. */
export function withoutFalseDone(text, { items = [], ready = [] }) {
  const parts = String(text || '').match(/[^.!?\n]+(?:[.!?]+|\n|$)\s*/g) || []
  const about = (part, list) => list.some(item => names(item.title || item.label, norm(part)))
  const kept = parts.filter(part => !(claimed.test(norm(part)) && !/[?¿]|\b(?:cuando|apenas|si |no )/.test(norm(part)) && about(part, items) && !about(part, ready)))
  return kept.length === parts.length ? String(text || '') : kept.join('').trim()
}
/** Se marcó la de anoche, y la IA da por tomada también la que viene: «La de las 21:00 ya la tomaste; puedo marcarla si quieres». */
export function withoutTonight(text, { marked = [], events = [], context }) {
  const today = context?.todayISO, again = today ? marked.filter(event => event?.date < today).flatMap(event => events.filter(other => other?.date === today && !other.done && plain(other.title) === plain(event.title))) : []
  if (!again.length) return String(text || '')
  return (String(text || '').match(/[^.!?\n]+(?:[.!?]+|\n|$)\s*/g) || []).filter(part => !(again.some(event => names(event.title, norm(part)))
    && /\b(?:tomaste|hiciste|completaste|cumpliste|marcar[a-z]*|(?:hech|tomad|marcad|completad|list)[oa]s?)\b/.test(norm(part)))).join('').trim()
}
/** Contó a las ocho de la mañana algo que tocaba a las nueve de la noche: el recibo no dice cuál marcó, y esa noche ya no avisa. */
export function doneEarly(actions, events, context, alerts = null) {
  const now = start({ time: context?.currentTime24 }), done = now === null ? [] : actions.filter(action => action.type === 'complete_event' && action.done !== false).map(action => events.find(event => event?.id === action.id)).filter(event => event?.repeats && event.date === context.todayISO && start(event) - now >= 180)
  return done.length === 1 ? `Es la de hoy a las ${clock(start(done[0]))}${alerts?.on === false ? '' : ', así que de esa ya no te aviso'}. Si hablabas de la de ayer, dime.` : null
}
export const stillDone = event => `Sí, ${title(event)} ya está marcado como hecho.`
export const wasDone = event => `¡Bien! Ya habías completado ${title(event)}.`
const moment = (event, context) => `${dayWords(event.date, context)}${start(event) === null ? '' : ` a las ${clock(start(event))}`}`
const title = event => `«${String(event.title).slice(0, 60)}»`
export const nextOne = (event, context) => `¡Bien! ${title(event)} vuelve ${moment(event, context)}.`
export const asksWhich = (event, context) => `¡Bien! ¿Marco como hecha ${title(event)}, ${moment(event, context)}, o es otra?`
/** «Sí, esa», a «¿marco como hecha «Dentista», el lunes 18, o es otra?»: es esa. Volvía a preguntar lo mismo. */
export function confirmsWhich(message, { history = [], events = [], context }) {
  if (!/^\W*(?:(?:si|sip|sii+|ya|dale|claro|exacto|eso|correcto|esa|ese|esa misma|es|era|marcala|marcalo|porfa|gracias)\W*)+$/.test(norm(message))) return null
  const asked = lastSaid(history)
  return events.find(event => event?.id && !event.done && !event.completed && !event.cancelled && asked.includes(asksWhich(event, context))) || null
}
const whichDay = (event, context) => dayWords(event.date, context).replace(/^(?=hoy|mañana)/, 'de ').replace(/^el /, 'del ')
/** Para una app que todavía no sabe marcarla: la verdad, y lo que sí se puede hacer. De algo que se repite, solo esa vez. */
export function stillThere(events, context, alerts = null) {
  const ahead = events.filter(event => isAhead(event, context))
  if (!ahead.length) return '¡Bien! Eso ya quedó atrás en tu agenda, así que no hay nada que cambiar.'
  const quiet = alerts?.on === false ? '' : ahead.length > 1 ? ' para que no te avisen' : ' para que no te avise'
  return ahead.length > 1 ? `¡Bien! Siguen en tu agenda ${ahead.slice(0, 4).map(event => `${title(event)}, ${moment(event, context)}`).join('; ')}. ¿${ahead.some(event => event.repeats) ? 'Quito solo esas' : 'Las quito'}${quiet}?`
    : `¡Bien! ${title(ahead[0])} sigue en tu agenda ${moment(ahead[0], context)}. ¿${ahead[0].repeats ? `Quito solo la ${whichDay(ahead[0], context)}` : 'Lo quito'}${quiet}?`
}
