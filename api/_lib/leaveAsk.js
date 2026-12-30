// «Avísame cuando tenga que salir para el dentista, me demoro media hora»: el aviso va media hora antes de que empiece. La IA lo calculaba bien y,
// al comprobar, esa hora no estaba escrita en ninguna parte: contestaba «ya está en tu agenda, te aviso a las 10:50», cuando ya es tarde para salir.
// Si no dice cuánto se demora, se le pregunta: Focus no puede saberlo.
import { titleFor } from './arrival.js'
import { daysNamed } from './dayAsked.js'
import { addCivilDays } from './dateContext.js'
import { clockMentions } from './novaCaptureEvidence.js'
import { lastReceipt } from './lastSaid.js'
import { spelledTimes } from './novaTemporalEvidence.js'
import { dayWords } from './pointedAt.js'
import { lengthsSaid, spoken } from './sessionAsk.js'
import { fullAnswer } from './shortAnswer.js'
import { BLANK, ONLY_END, SAYS_NOTICE, SMALL, changes, clockText, flat, hasNotice, minutesOf, named, spanOf, titleOf } from './fromOther.js'

const ABOUT = '(?:(?:como|unos|unas|casi|aprox[a-z]*|mas o menos|cerca de|alrededor de|por lo menos|minimo) )*'
const LONG = '(?:(?:\\d{1,3}|una?|dos|tres|cuatro|cinco|diez|quince|veinte|treinta|cuarenta|cincuenta|media|tres cuartos|un cuarto|par)(?: de)? )?(?:min(?:uto)?s?|hrs?|horas?)(?: y (?:media|cuarto|\\d{1,2}|diez|veinte|cuarenta)(?: min(?:uto)?s?)?)?(?![a-z])'
const BY = '(?:(?:de|en|hasta|para|a|por) (?:(?:el|la|mi) )?(?:viaje|camino|trayecto|ida|auto|carro|coche|metro|micro|bus|bici(?:cleta)?|taxi|uber|tren|moto|pie|llegar|ir|alla)|caminando|manejando|andando)(?![a-z])'
// Hasta la coma, el punto o la «y» que sigue.
const TAIL = '(?:(?!\\s*[,.;!?]|\\s+(?:y|e|pero|asi que|entonces|por eso)\\s|\\s*$|\\s+(?:me )?(?:avis|recuerd|acuerd)).)*'
const TRAVEL = new RegExp([
  `(?:(?:me|nos|se|uno|yo) )*(?:demor|tard)(?:o|a|as|amos|an|e|ar)(?: (?:en|que))? ${ABOUT}${LONG}${TAIL}`,
  `(?:(?:me|nos) )(?:toma|lleva) ${ABOUT}${LONG}${TAIL}`,
  `${ABOUT}${LONG} (?:(?:me|nos|se) )*(?:demor|tard)[a-z]*${TAIL}`,
  `(?:queda|esta|estoy|estamos|vivo|vivimos) (?:lejos )?(?:como )?a ${ABOUT}${LONG}${TAIL}`,
  `(?:(?:son|es|hay|con|a) )?${ABOUT}${LONG} ${BY}${TAIL}`,
  `(?:(?:el|la) )?(?:viaje|camino|trayecto|ida)(?: (?:dura|es|son|toma|demora|tarda|me|nos|de|hasta|alla)){1,4} ${ABOUT}${LONG}${TAIL}`,
].map(pattern => `(?<![a-z0-9])(?:${pattern})`).join('|'), 'g')
/** «No me avises», «ya no me recuerdes». */
export const REFUSED = /\b(?:no|ya no|deja de|sin) (?:(?:me|nos|quiero que|hace falta que|necesito que) )*(?:avis|recuerd|acuerd|notific|alert)/
const MUST = '(?:(?:ya|no|me|nos|tener|tenga|tengamos|tengo|tenemos|debo|deba|debamos|hay|haya|toque|toca|es|sea|hora|de|que|la|a|tiempo|pueda|convenga|conviene) )*'
const LEAVE = new RegExp(`(?<![a-z0-9])(?:cuando|a que hora|en que momento|(?:al momento|a la hora) (?:en )?(?:que|de)|la hora de|con tiempo (?:para|pa|de)|a tiempo (?:para|pa|de)|para(?: que)?|pa|de|que|si|(?:recuerda|acuerda)(?:me|nos)(?= (?:salir|partir))) ${MUST}(salir|partir|irme|irnos|salga|salgamos|parta|partamos|vaya|vayamos|ir|moverme|llegar|llegue|lleguemos)(?: (?:muy )?(?:tarde|atrasad[oa]s?|a tiempo|a la hora|puntual|bien|justo))?(?: (?:de|desde) (?:(?:la|mi) )?casa)?(?![a-z])(?! (?:del?|con|temprano)\\b)`)
/** De ir, y no de cuánto dura: «el yoga se demora una hora». */
const GOING = /\b(?:me|nos) (?:demor|tard|toma|lleva)|\b(?:quedan?|estoy|estamos|vivo|vivimos)\b|\besta (?:lejos )?(?:como )?a\b|\b(?:viaje|camino|trayecto|llegar|auto|carro|coche|metro|micro|bici(?:cleta)?|taxi|uber|moto|caminando|manejando|andando)\b/
const TO = /^ (?:(?:al?|para|pa|hacia|rumbo al?) )?(?:(?:el|la|los|las|mis?) )?/
const NOTICE = '(?:(?:(?:quiero|necesito|me gustaria|puedes|podrias) (?:que )?(?:tu )?)?(?:me |nos )?(?:avis|recuerd|acuerd)[a-z]*(?: (?:tu|porfa|por favor))?|(?:pon|crea|deja)[a-z]* (?:un |una |el |la )?(?:aviso|alarma|recordatorio|alerta))'
/** Lo que no dice qué recordar: «avísame mañana con tiempo para salir». */
const FILL = /\b(?:por favor|porfa|gracias|tambien|solo|manana|pasado|hoy|en|la|el|los|las|lo|lunes|martes|miercoles|jueves|viernes|sabado|domingo|con|tiempo|anticipacion|a|de|del|que|para|pa|un|una|y|e|mejor|tu|bien|justo|ahi|cuando|antes|despues|noche|tarde|me|nos|si)\b/g
const DATE = /\b\d{1,2}(?: de (?:enero|febrero|marzo|abril|mayo|junio|julio|agosto|sep?tiembre|octubre|noviembre|diciembre))?\b/g
const SOON = new RegExp(`${NOTICE}(?: (?:con tiempo|a tiempo|cuando (?:corresponda|toque|sea (?:la )?hora)|entonces))*(?=\\s*(?:$|[,.;!?)]))`)
const LEAD = new RegExp(`(?<![a-z0-9])(?:(?:como|unos|unas) )?(${LONG}) antes $`)
/** «q» es «que»; «me demoro 45», minutos; y de «20 a 30 minutos» vale el más largo: llegar antes no le hace mal a nadie. */
const plain = text => spelledTimes(String(text || '').normalize('NFC').replace(/(?<![\p{L}\d])q(?![\p{L}\d])/giu, 'que')).replace(/(?<!\blas? )(?:\b(?:de|entre) )?\b(?<!\blas? )(\d{1,3}) (?:a|o|y|u) (\d{1,3})(?= ?(?:min|hora|hrs?\b))/gi, (all, one, two) => Number(two) > Number(one) ? two : all).replace(/\b((?:demor|tard)[a-z]*|toma|lleva) ((?:como |unos |casi )?\d{2,3})(?=\s*(?:$|[,.;!?]|(?:mejor|nom[aá]s|para|pa|en|al?|hasta|y|porfa|por)\b))(?!\s*(?:a|o|u|y|-)\s*(?:\d|media|cuarto))/gi, '$1 $2 minutos')
const WEEKDAY = '(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)'
/** «Todos los días», «cada vez que», «los lunes y miércoles»: ese aviso se repite. */
const EVERY = new RegExp(`(?<![a-z0-9])(?:(?<always>siempre que|cada vez que|(?:cada|todos los) dias? que|siempre|cada vez|todas las veces)|(?:(?:todos|todas) (?:los|las) |cada )(?:dias?(?: (?:de semana|habiles|laborales|de trabajo))?|mananas?|tardes|noches)|a diario|diariamente|de ${WEEKDAY} a ${WEEKDAY}|(?<!\\bde )(?:todos los|los|cada) ${WEEKDAY}(?:(?:, | y | e )(?:los |cada )?${WEEKDAY})*)(?![a-z])`)
/** El pedido sin eso, y eso aparte. */
function withoutRepeat(text) {
  const value = flat(text), match = value.match(EVERY)
  // «Anota tomar agua todos los días y avísame cuando tenga que salir»: eso es del agua.
  const cut = /[,.;]\s|\s(?:y|e|pero)\s/g, end = match ? match.index + match[0].length : 0, from = match ? Math.max(0, ...[...value.slice(0, match.index).matchAll(cut)].map(item => item.index + item[0].length)) : 0, to = match ? value.slice(end).search(/[,.;]\s|\s(?:y|e|pero)\s/) : -1, own = value.slice(from, to < 0 ? value.length : end + to).replace(/\b(?:siempre|cada vez|(?:cada|todos los) dias?) que\b/, 'cuando')
  if (!match || !new RegExp(NOTICE).test(own) && !LEAVE.test(own) && !new RegExp(TRAVEL.source).test(own.replace(match[0], ' ').replace(/ {2,}/g, ' '))) return { text, every: null }
  const phrase = text.slice(match.index, match.index + match[0].length), joins = /que$/.test(match[0])
  return { text: `${text.slice(0, match.index)}${joins ? 'cuando' : ''}${text.slice(match.index + match[0].length)}`.replace(/ {2,}/g, ' ').replace(/ ([,.;])/g, '$1').trim(), every: { phrase, isAlways: !!match.groups.always || /dias?$|mananas?$|diari/.test(match[0]) } }
}
/** «Todos los días», del trabajo que es de lunes a viernes: de lunes a viernes. De algo de una sola vez, «siempre» no dice nada. */
const everyOf = (every, item) => !every ? '' : every.isAlways && item.repeats ? `${String(item.repeats).split(', hasta')[0]}${/, hasta (?!que)/.test(item.repeats) ? ` hasta${item.repeats.split(', hasta')[1]}` : ''}` : /dias?$|manana|tarde|noche|diari/.test(flat(every.phrase)) ? 'todos los días' : /^(?:siempre|cada vez|todas las veces)/.test(flat(every.phrase)) ? '' : every.phrase
const words = value => [...value.matchAll(/[a-z0-9]+/g)].filter(match => !SMALL.has(match[0]))
const names = (value, item) => words(value).some(match => named(value.slice(match.index), titleOf(item)) > 0)
const isMade = item => String(item.id).startsWith('plan:')
/** «Salir a La Serena», ya anotado: a esa hora se sale, y no hay nada que preguntar. */
const isLeaving = item => /^(?:salir|salida|partir|partida|irse)\b/.test(flat(titleOf(item)))
/** «Salir al dentista», y no «Salir con Ana»: el aviso de irse a algo. */
const goesTo = item => /^(?:salir|partir|irse) (?:al?|para|pa|hacia|rumbo)\b/.test(flat(titleOf(item)))

/** «Salir al dentista», «salir a la reunión con Ana»: con el artículo que usó. */
function leaveTitle(value, item, message) {
  const name = titleOf(item), own = `${name[0].toLowerCase()}${name.slice(1)}`
  for (const match of words(value)) {
    if (!named(value.slice(match.index), name)) continue
    const said = value.slice(0, match.index).match(/\b(al|del|el|las|los|la|mis?)\s*$/)?.[1]
    if (said) return `Salir ${/^(?:al|del|el)$/.test(said) ? 'al' : `a ${said}`} ${own}`
  }
  return titleFor({ verb: 'Salir' }, name, message)
}
/**
 * Dónde está el pedido y qué hay que recordar: `what` («llevar los exámenes», o nada si solo es salir), `lead` («media hora antes de salir»).
 * `null`: «cuando salga Ana de la clase», «cuando salga la nota» no son irse.
 */
function readLeave(text, value) {
  // «Me demoro media hora para llegar al dentista»: eso es el camino, y no lo que pide.
  const said = SAYS_NOTICE.test(value) && !REFUSED.test(value) ? value.replace(TRAVEL, trip => ' '.repeat(trip.length)) : null, leave = said?.match(LEAVE) || null
  // «El dentista me queda a media hora, avísame»: para qué, está claro.
  const soon = leave || !said ? null : GOING.test((value.match(TRAVEL) || []).join(' , ')) ? said.match(SOON) : null
  if (soon) return { leave: soon, from: soon.index, lead: 0, isTo: false, isSoon: true, before: { at: soon.index }, what: '', clean: () => '' }
  if (!leave || /^lleg/.test(leave[1]) && !/^(?:para|pa|con tiempo|a tiempo)\b/.test(leave[0])) return null
  const from = leave.index, tail = value.slice(from + leave[0].length), isTo = /^ (?:al?|para|pa|hacia|rumbo) /.test(tail), isDuty = /\b(?:teng[a-z]*|debo|deba|debamos|hay|haya|toque|toca|hora|convien[a-z]*|convenga|para|pa|pueda|tiempo)\b/.test(leave[0]) || /[aei]r(?:me|nos)?$/.test(leave[1])
  if (!isTo && (!isDuty || !/^(?:\s*(?:$|[,.;!?)])| (?:y|e|pero|porque|que|si|me|nos|son|queda|esta|a tiempo|con tiempo|manana|hoy|pasado|temprano|el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)|avis[a-z]*|recuerd[a-z]*|porfa|por favor)(?![a-z]))/.test(tail))) return null
  // «Media hora antes de salir» es antes de partir; «media hora antes para salir», antes de que empiece.
  const head = value.slice(0, from), ahead = /^(?:de|que) /.test(leave[0]) ? head.match(LEAD) : null, lead = ahead ? lengthsSaid(ahead[1])[0] || 0 : 0, verb = [...head.matchAll(new RegExp(NOTICE, 'g'))].at(-1), between = verb ? { at: verb.index + verb[0].length, end: ahead?.index ?? from } : null
  // «Mañana tengo reunión, avísame, cuando tenga que salir»: el aviso va pegado, antes o después.
  const isBefore = between && !/[,.;] |\s(?:y|e|pero)\s/.test(value.slice(between.at, between.end).replace(/^[ ,]+/, '')), clean = part => flat(part).replace(TRAVEL, ' ').replace(DATE, ' ').replace(FILL, ' ').replace(/[^a-z0-9]+/g, ' ').trim()
  return { leave, from, lead, isTo, before: isBefore ? { at: verb.index - value.slice(0, verb.index).match(/(?:[\s,.;]+(?:(?:y|e|pero|asi que|entonces|por eso) )?)?$/)[0].length } : null, what: isBefore && clean(value.slice(between.at, between.end)) ? text.slice(between.at, between.end).replace(/^[\s,]+(?:(?:de|que|para)\s+)?|[\s,]+$/giu, '') : '', clean }
}
/** «1 hora y 30 minutos». */
export const lasting = minutes => [minutes >= 60 ? `${Math.floor(minutes / 60)} ${minutes < 120 ? 'hora' : 'horas'}` : '', minutes % 60 ? `${minutes % 60} ${minutes % 60 === 1 ? 'minuto' : 'minutos'}` : ''].filter(Boolean).join(' y ')
/** Un vuelo o un bus no se alcanzan llegando a la hora en que salen. La IA puede contar otro margen, si es razonable. */
function boarding(item, value, minutes, actions) {
  const title = flat(titleOf(item)), said = `${title} ${value}`
  if (/\b(?:buscar|recoger|recibir|llegada|llega|llegan|esperar)\b/.test(title)) return null
  const trip = /\bviaj[a-z]*\b/.test(title), kind = /\b(?:vuelos?|avion|embarque)\b/.test(title) || trip && /\b(?:aeropuerto|vuelo|avion)\b/.test(said) ? { usual: 120, least: 45, most: 240, name: 'del vuelo' } : /\b(?:bus|tren|ferry|barco|crucero)\b/.test(title) || trip && /\b(?:terminal|estacion|bus|tren|ferry|barco)\b/.test(said) ? { usual: 15, least: 5, most: 60, name: 'de que salga' } : null
  if (!kind) return null
  const { start } = spanOf(item), chosen = actions.filter(action => /^create_/.test(action?.type || '') && action.dateISO && minutesOf(action.time) !== null).map(action => start - minutes - minutesOf(action.time) + Math.round((Date.parse(item.date) - Date.parse(action.dateISO)) / 60_000)).find(margin => margin >= kind.least && margin <= kind.most)
  const margin = chosen ?? kind.usual
  return { margin, note: `Conté ${lasting(minutes)} de camino y llegar ${lasting(margin)} antes ${kind.name}. Si prefieres otra hora, dímela.` }
}
/** El recordatorio de salir y la frase con que se comprueba. */
function leaving(item, minutes, title, isAlarm, context, { lead = 0, value = '', actions = [], every = null } = {}) {
  const { start } = spanOf(item), board = boarding(item, value, minutes, actions), at = start - minutes - lead - (board?.margin || 0), dateISO = addCivilDays(item.date, Math.floor(at / 1440)), clock = ((at % 1440) + 1440) % 1440
  const repeat = at >= 0 && at < 1440 ? everyOf(every, item) : '', isGone = !repeat && (dateISO < context.todayISO || dateISO === context.todayISO && clock <= (minutesOf(context.currentTime24) ?? -1))
  const message = `${isAlarm ? 'ponme una alarma para' : 'recuérdame'} ${title[0].toLowerCase()}${title.slice(1).replace(':', '')} ${repeat || dayWords(dateISO, context)} a las ${clockText(clock)}${clock < 360 ? ' de la madrugada' : ''}`
  return { isGone, message, note: board?.note || null, action: { ...BLANK, type: 'create_reminder', title: title.slice(0, 120), dateISO, time: clockText(clock), sourceText: message, ...(isAlarm ? { alert: 'alarm' } : {}) } }
}

/** «Avísame media hora antes de salir»: a esa hora todavía no sale. */
const named1 = (title, lead) => lead ? `Prepararse para ${title[0].toLowerCase()}${title.slice(1)}` : title
/**
 * El pedido de avisar a la hora de salir. `minutes`: cuánto se demora, o `null` si no lo dijo; `rest`: lo demás del mensaje, con sus acciones.
 * `null`: no es eso, o ya dijo a qué hora.
 */
export function leaveAsked({ message, actions = [], history = [], items = [], context }) {
  if (typeof message !== 'string' || message.length > 500 || !context?.todayISO) return null
  const { text, every } = withoutRepeat(plain(message)), value = flat(text), read = readLeave(text, value)
  if (!read || (value.match(/\bantes\b/g) || []).length > (read.lead ? 1 : 0)) return null
  const { leave, from } = read, trips = [...value.matchAll(TRAVEL)].map(match => ({ at: match.index, end: match.index + match[0].length, lengths: lengthsSaid(text.slice(match.index, match.index + match[0].length)) })).filter(trip => trip.lengths.length && (trip.end <= from || trip.at >= from + leave[0].length))
  const isRange = trip => /\b(?:o|a|u|hasta|maximo|quizas?|a veces)\b/.test(value.slice(trip.at, trip.end).replace(/ (?:al?|para) .*$/, ' '))
  if (trips.length > 1 || trips[0] && trips[0].lengths.length > (isRange(trips[0]) ? 2 : 1) || !trips.length && /^(?:ir|vaya|vayamos)$/.test(leave[1] || '')) return null
  // De qué: lo que nombró, lo nuevo del mismo mensaje, lo que eligió la IA, o lo último que se habló.
  const made = actions.flatMap((action, index) => action?.type === 'create_event' && action.dateISO && action.time && action.title && !/^(?:salir|partir|hora de)\b/.test(flat(action.title)) ? [{ id: `plan:${index}`, title: action.title, date: action.dateISO, time: action.time }] : [])
  const live = items.filter(item => item?.id && item.title && item.date >= context.todayISO && !item.cancelled && !item.done && !item.completed && spanOf(item).start !== null)
  const idOf = action => action?.targetEventId || action?.targetTaskId, last = history.at(-1)?.role === 'assistant' ? flat(String(history.at(-1).content || '').normalize('NFC')) : ''
  // «Salir al dentista», ya anotado, es ese mismo aviso, y no adónde va.
  const isNotice = other => goesTo(other) && live.some(item => !isLeaving(item) && names(flat(titleOf(other)), item)), going1 = live.filter(isNotice), places = live.filter(item => !going1.includes(item))
  const lists = [[...made, ...places].filter(item => names(value, item)), made, places.filter(item => actions.some(action => idOf(action) === item.id || /^create_/.test(action?.type || '') && names(flat(String(action.title || '')), item))), places.filter(item => last.includes(`«${flat(item.title.normalize('NFC'))}»`))]
  // «Me demoro media hora en ducharme, avísame»: sin nombrar adónde va, no es eso.
  const found = (read.isSoon && !actions.some(action => /^(?:salir|partir)\b/.test(flat(String(action?.title || '')))) ? lists.slice(0, 2) : lists).find(list => list.length) || [], days = daysNamed(text, [], context.todayISO), onDay = found.filter(item => days.includes(item.date) || actions.some(action => action?.dateISO === item.date))
  const [item] = (onDay.length ? onDay : found).filter(item => isMade(item) || item.date > context.todayISO || spanOf(item).start > (minutesOf(context.currentTime24) ?? 0)).sort((one, two) => one.date.localeCompare(two.date) || Number(isMade(two)) - Number(isMade(one)) || spanOf(one).start - spanOf(two).start)
  if (!item || isLeaving(item) || !read.isTo && places.some(other => isLeaving(other) && other.date === item.date)) return null
  const { start } = spanOf(item), [trip] = trips, minutes = trip ? Math.max(...trip.lengths) : null
  if (minutes !== null && (minutes < 1 || minutes > 360)) return null
  // «Avísame a las 10:30 para salir al dentista»: la hora ya está dicha.
  const quiet = trip ? `${text.slice(0, trip.at)} ${text.slice(trip.end)}` : text
  if (clockMentions(quiet).some(clock => clock !== start % 720)) return null
  // Lo demás del mensaje, sin ese pedido.
  let end = from + leave[0].length
  const to = value.slice(end).match(TO), name = to ? named(value.slice(end + to[0].length), titleOf(item)) : 0
  if (name) end += to[0].length + name
  // «Cuando tenga que salir al dentista recuérdame llevar los exámenes»: también al revés.
  const { before } = read, after = before ? null : value.slice(end).match(new RegExp(`^[ ,.;]*${NOTICE}`)), later = after ? value.slice(end + after[0].length).match(/^(?:(?!\s*(?:[,.;!?]|$)|\s(?:y|e|pero)\s).)*/)[0] : '', what = read.what || (read.clean(later) ? text.slice(end + after[0].length, end + after[0].length + later.length).replace(/^[\s,]+(?:(?:de|que|para)\s+)?|[\s,]+$/giu, '') : '')
  // «Recuérdame llevar los exámenes cuando salga al dentista», sin decir cuánto se demora: vale el rato que elige la IA.
  if (what && minutes === null) return null
  const cuts = [{ at: before ? before.at : from, end: end + (after?.[0].length || 0) + (what ? later.length : 0) }, ...(trip ? [trip] : [])].sort((one, two) => two.at - one.at)
  const rest = cuts.reduce((kept, cut) => `${kept.slice(0, cut.at)} , ${kept.slice(cut.end)}`, text).replace(/(?:\s*,\s*)+(?:(?:y|e|pero|asi que|entonces|por eso)\s+)?(?=,|$)/giu, ', ').replace(/^(?:[\s,.;]|(?:y|e|pero|asi que)\s)+|[\s,.;]+$/giu, '').replace(/\s+/g, ' ').replace(/ ,/g, ',')
  const heard = flat(what).match(/[a-z0-9]{4,}/g) || [], isWhat = action => (flat(String(action?.title || '').normalize('NFC')).match(/[a-z0-9]{4,}/g) || []).some(word => heard.some(other => other.slice(0, 4) === word.slice(0, 4)))
  const isOwn = (action, index) => what && /^create_/.test(action?.type || '') && isWhat(action) || (idOf(action) === item.id ? /^edit_/.test(action.type) && hasNotice(action) && !changes(action, item) : `plan:${index}` !== item.id && /^create_(?:event|reminder|task)$/.test(action?.type || '') && (/^(?:salir|partir|irse|ir|hora de|avis|record)/.test(flat(String(action.title || ''))) || names(flat(String(action.title || '')), item) && !action.durationMinutes))
  const mine = actions.filter(isOwn), others = actions.filter((action, index) => !isOwn(action, index)).map(action => (action === actions[Number(String(item.id).slice(5))] && isMade(item) || idOf(action) === item.id) && hasNotice(action) ? { ...action, reminderOffsetMinutes: null, alert: null } : action)
  const going = mine.map(action => action.title).find(title => /^(?:salir|partir)\b/.test(flat(String(title || '')))) || leaveTitle(value, item, message), title = what ? mine.find(isWhat)?.title || `${what[0].toUpperCase()}${what.slice(1)}` : named1(going, read.lead)
  const asked = minutes === null ? {} : leaving(item, minutes, title, /\balarma|despiert/.test(value), context, { lead: read.lead, value, actions: mine, every })
  // Pedido otra vez, con otro rato: se corre el que ya está.
  const [known] = what || read.lead || every || minutes === null ? [] : going1.filter(other => names(flat(titleOf(other)), item) && daysApart(other, item) <= 1 && !(other.date === asked.action.dateISO && spanOf(other).start === minutesOf(asked.action.time)))
  const isThere = !!asked.action && going1.some(other => names(flat(titleOf(other)), item) && other.date === asked.action.dateISO && spanOf(other).start === minutesOf(asked.action.time))
  return { item, minutes, title, isThere, rest: { message: rest, actions: others }, ...asked, ...(known && asked.action ? moved(known, asked.action, context) : {}) }
}
const daysApart = (one, two) => Math.abs(Date.parse(two.date) - Date.parse(one.date)) / 86_400_000
/** El recordatorio de salir que ya está, a otra hora. */
function moved(known, { dateISO, time }, context) {
  const title = titleOf(known), message = `cambia ${title[0].toLowerCase()}${title.slice(1)} ${dayWords(dateISO, context)} a las ${time}`
  return { message, note: null, action: { ...BLANK, type: 'edit_event', targetEventId: known.id, title, dateISO: dateISO === known.date ? null : dateISO, time, sourceText: message } }
}
/** «No, me demoro una hora», recién hecho el recordatorio de salir: se corre. Lo demás que diga es de la IA. */
export function leaveChanged({ message, history = [], items = [], context }) {
  const receipt = flat(lastReceipt(history).normalize('NFC'))
  if (typeof message !== 'string' || message.length > 80 || !receipt || !context?.todayISO || /[?¿]/.test(message)) return null
  const text = plain(message), value = flat(text), lengths = lengthsSaid(text), isTrip = [...value.matchAll(TRAVEL)].length === 1
  if (lengths.length !== 1 || lengths[0] > 360 || !isTrip && !/\b(?:no|mejor|en realidad|mas bien)\b/.test(value) || value.replace(TRAVEL, ' ').replace(spoken, ' ').replace(/\b(?:no|mejor|en realidad|perdona?|ah|ay|uy|es que|ahora|creo|que|como|unos|solo|son|de hecho|si|pero|y|la verdad|me equivoque|mas bien|ups|hoy|manana)\b|[^a-z0-9]+/g, ' ').trim()) return null
  const live = items.filter(item => item?.id && item.title && item.date >= context.todayISO && !item.cancelled && !item.done && !item.completed && spanOf(item).start !== null)
  const own = live.filter(item => goesTo(item) && !item.repeats && receipt.includes(`«${flat(item.title.normalize('NFC'))}»`)), when = item => item.date + String(spanOf(item).start).padStart(4, '0')
  // «Me demoro una hora en el dentista»: eso es lo que dura.
  const isInside = [...value.matchAll(/\ben (?:(?:el|la|los|las|mis?) )?/g)].some(match => live.some(item => !isLeaving(item) && named(value.slice(match.index + match[0].length), titleOf(item)) > 0))
  const [item] = own.length !== 1 || isInside ? [] : live.filter(other => !isLeaving(other) && names(flat(titleOf(own[0])), other) && when(other) >= when(own[0])).sort((one, two) => when(one).localeCompare(when(two)))
  if (!item) return null
  const { isGone, note, action } = leaving(item, lengths[0], titleOf(own[0]), false, context, { value })
  return { item, isGone, ...moved(own[0], action, context), note }
}

export const LEAVE_QUESTION = title => `Para avisarte a tiempo de «${title.replace(/[«»]/g, '').slice(0, 80)}», ¿cuánto te demoras en llegar?`
/** «Media hora», «como 40», a «¿cuánto te demoras en llegar?»: el recordatorio de salir. `null`: no se preguntaba eso, o contestó otra cosa. */
export function leaveAnswered({ message, asked, request, actions = [], items = [], context }) {
  if ([message, asked, request].some(text => typeof text !== 'string') || !context?.todayISO || message.length > 60) return null
  const { text, every } = withoutRepeat(plain(request)), question = flat(asked.normalize('NFC')), wanted = flat(text), read = readLeave(text, wanted), heard = flat(plain(message)).trim()
  if (!/\bcuanto (?:tiempo )?(?:(?:te|se|nos|les|vas a|va a) )*(?:demor|tard|tom|llev)[a-z]*[^?]*\?\s*$/.test(question) || !read || !ONLY_END.test(heard)) return null
  const live = items.filter(item => item?.id && item.title && item.date >= context.todayISO && !item.cancelled && !item.done && !item.completed && spanOf(item).start !== null && (item.date > context.todayISO || spanOf(item).start > (minutesOf(context.currentTime24) ?? 0)))
  const inQuestion = live.filter(item => question.includes(`«${flat(item.title.normalize('NFC'))}»`)), found = inQuestion.length ? inQuestion : live.filter(item => names(wanted, item)), days = daysNamed(plain(request), [], context.todayISO), onDay = found.filter(item => days.includes(item.date))
  const [item] = (onDay.length ? onDay : found).sort((one, two) => one.date.localeCompare(two.date) || spanOf(one).start - spanOf(two).start), lengths = lengthsSaid(plain(message)).length ? lengthsSaid(plain(message)) : lengthsSaid(fullAnswer(message, '¿Cuánto antes?'))
  if (!item || lengths.length !== 1 || lengths[0] < 1 || lengths[0] > 360) return null
  return { item, ...leaving(item, lengths[0], named1(leaveTitle(wanted, item, request), read.lead), /\balarma|despiert/.test(wanted), context, { lead: read.lead, value: wanted, actions, every }) }
}
