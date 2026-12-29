// «No contestan», «no alcanzo», «se alargó media hora», «es el martes a las 4»: en el momento de una actividad se escribe sin
// nombrarla, muchas veces contestándole al aviso que acaba de sonar. La IA veía la agenda, pero no qué estaba pasando, y
// preguntaba de qué se trataba. Aquí se le dice, justo antes del mensaje y solo si es corto y la charla no venía de otra cosa.
import { saysYes } from './offerAsk.js'
import { lengthsSaid } from './sessionAsk.js'
import { addCivilDays, buildDateContext } from './dateContext.js'
import { daysSaid } from './birthdays.js'
import { dayLabel } from './novaAdvice.js'
import { clockMentions } from './novaCaptureEvidence.js'
import { tellsDone } from './doneAsk.js'
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const at = value => {
  const match = String(value || '').trim().match(/^(\d{1,2}):(\d{2})\s*(AM|PM)?$/i)
  return match ? (match[3] ? Number(match[1]) % 12 + (/pm/i.test(match[3]) ? 12 : 0) : Number(match[1])) * 60 + Number(match[2]) : null
}
const clock = total => `${String(Math.floor(total / 60) % 24).padStart(2, '0')}:${String(total % 60).padStart(2, '0')}`

/** Avisa con esta anticipación o menos; y se contesta hasta un rato después de que pasó. */
const BEFORE = 45, AFTER = 90
/** Un mensaje más largo dice de qué habla. */
const LONGEST = 70
/** Un saludo o un «gracias» no habla de nada. */
const SMALL_TALK = /^\W*(?:hola|holi|hey|buen[oa]s?(?: (?:dias?|tardes?|noches?))?|gracias|muchas gracias|vale|ok(?:ay)?|ya|listo|perfecto|genial|chao|adios|jaj\w*|si|no|que tal|como estas)\W*$/

/** «Listo», a un aviso de una tarea, la termina. */
const DONE = /^\W*(?:list[oa]|hech[oa]|ya|ya (?:esta|la hice|lo hice|quedo|termine)|terminad[oa]|termine)\W*$/
/** «Ya la saqué», «listo, ya me la tomé»: lo hizo, sin nombrarlo ni contar nada más. */
const didIt = (message, title) => tellsDone(message, title) && /^\W*(?:(?:si|ya|list[oa]|recien|oye),? )*(?:(?:me|te|se|nos|le|les|la|lo|las|los) )*(?:[a-z]{2,}(?:e|i|imos|amos)|puse|traje|hice|fui(?: a [a-z]+r)?|vi|di)(?: (?:ya|recien|hace (?:un )?rat(?:o|ito)))?\W*$/.test(norm(message))
/** Un aviso que termina ofreciendo algo. */
const OFFERS = /\b(?:si quieres|dime|dimel[oa]|te propongo|te ayudo)\b/

/** Lo de hoy que está pasando, acaba de pasar o empieza enseguida; lo más cercano primero, y no más de dos. */
export function aroundNow(body, dateContext) {
  const now = at(dateContext.currentTime24)
  if (now === null) return []
  const tasks = (body.tasks || []).filter(task => !task.done && task.time).map(task => ({ id: task.id, title: task.label, date: task.date || task.dueDate, time: task.time, isTask: true }))
  // De 22:00 a 4:00: pasada la medianoche es de ayer, y sigue.
  const yesterday = addCivilDays(dateContext.todayISO, -1)
  return [...(body.events || []), ...tasks].filter(item => item.title && at(item.time) !== null && (item.date === dateContext.todayISO || item.date === yesterday && at(item.endTime) !== null && at(item.endTime) < at(item.time) && at(item.endTime) > now)).map(item => {
    const start = at(item.time) - (item.date === yesterday ? 1440 : 0), end = item.endTime && at(item.endTime) !== null ? at(item.endTime) + (at(item.endTime) < at(item.time) && item.date !== yesterday ? 1440 : 0) : start
    return { id: item.id, title: item.title, isTask: !!item.isTask, start, end: end > start ? end : null, isOn: end > start && now >= start && now < end, ago: now - (now >= end ? end : start) }
  }).filter(item => item.isOn || item.ago >= -BEFORE && item.ago <= AFTER)
    .sort((a, b) => Math.min(Math.abs(now - a.start), Math.abs(a.ago)) - Math.min(Math.abs(now - b.start), Math.abs(b.ago))).slice(0, 2)
}

/** ¿Venían hablando de otra cosa? Si algo sonó después de lo último que se dijo, lo que escribe es por eso. */
function isTalking(live, clientNow, near, now, heard) {
  const last = live.at(-1)
  if (!last?.at || !clientNow) return !!last
  const minutes = (clientNow - last.at) / 60_000
  if (heard) return minutes < 15 && heard.minutesAgo >= minutes
  return minutes < 15 && !near.some(item => [item.start - 10, item.start, item.end].some(time => time !== null && time <= now && now - time < minutes))
}

export function nowNote(message, body, dateContext, live = []) {
  const text = norm(message).trim()
  const heard = body.alerts?.last || null
  // «Sí» a «Si quieres, te ayudo a prepararla» sí dice algo.
  if (!text || text.length > LONGEST || SMALL_TALK.test(text) && !(heard && (OFFERS.test(norm(heard.text)) && saysYes(message) || (DONE.test(text) || didIt(message, heard.title))))) return ''
  const near = aroundNow(body, dateContext).filter(item => !heard || item.id === heard.id), now = at(dateContext.currentTime24), done = heard && (DONE.test(text) || didIt(message, heard.title))
  if (!heard && !near.length || isTalking(live, body.clientNow, near, now, heard)) return ''
  const when = item => item.isOn ? `empezó a las ${clock(item.start)} y termina a las ${clock(item.end)}`
    : item.ago < 0 ? `empieza a las ${clock(item.start)}, en ${-item.ago} min` : item.end ? `terminó a las ${clock(item.end)}, hace ${item.ago} min` : `era a las ${clock(item.start)}, hace ${item.ago} min`
  const rows = near.map(item => `«${item.title}» (${item.isTask ? 'tarea, ' : ''}id=${item.id}; ${when(item)})`).join('; ')
  if (done) return ` Hace ${heard.minutesAgo} min le sonó este aviso tuyo de «${heard.title}». Te dice que ya lo hizo: ${near[0]?.isTask ? `márcala con complete_task, targetTaskId=${heard.id}, done=true` : `márcala con complete_task, targetEventId=${heard.id}, targetTaskId=null, done=true`}, y contéstale en una frase corta.`
  return (heard ? ` Hace ${heard.minutesAgo} min le sonó este aviso tuyo de «${heard.title}»: «${heard.text}».${rows ? ` En su agenda: ${rows}.` : ''} Si su mensaje no dice de qué habla, te está contestando a ese aviso: cumple ahora lo que ofreciste ahí, sin preguntar a qué se refiere.`
    : ` Ahora mismo en su agenda: ${rows}. Focus se lo acaba de avisar. Si su mensaje no dice de qué habla, habla de eso: entiéndelo así y no le preguntes a qué se refiere${near.length > 1 ? '; si puede ser de cualquiera de las dos, pregunta de cuál nombrándolas' : ''}.`)
    + ` Si no puede, no alcanza o no le contestan, muévelo con ${near[0]?.isTask ? 'edit_task' : 'edit_event'} ${free(near, body, dateContext)}, y dile a qué hora quedó. Si solo dice un día («mejor mañana»), a ese día a la misma hora.` + ' Si no va a ir o se canceló, actions=[] y pregúntale si lo quitas o lo pasas a otro día. Si dice cuánto se alargó, cambia su término. Si da el día y la hora de lo que sigue (volver, la próxima dosis, la hora que pidió, cuándo se juntan), crea una actividad nueva con el nombre de lo que es y con quién («Oculista», no «Volver» ni «Pedir hora»). Si nombra algo que falta o que quedó pendiente, anótalo con create_task; si dice que no quedó nada, no anotes nada. Si pide ideas o preguntas, dáselas ya sobre eso. Si se trabó o pide ayuda, haz tú una parte (escribe el comienzo) o pregúntale lo que te falta para hacerla; no le digas cómo hacerlo. Si solo cuenta algo («fue larga», «estuvo buena»), actions=[] y contesta a eso en una frase natural y del mismo ánimo (un «más o menos» no es una buena noticia), sin consejos ni mencionar la agenda.'
    + (heard || near[0] ? booking((near[0] || heard).title) : '') + promised(heard, endsAt(message, body, dateContext), () => free(near, body, dateContext, true))
}

/** A qué hora moverlo, o poner lo que faltó (`isNew`). La IA elegía una que ya había pasado, o encima de otra cosa. */
function free(near, body, dateContext, isNew = false) {
  const [item] = near, now = at(dateContext.currentTime24), length = item?.end ? item.end - item.start : 30
  if (near.length !== 1) return 'a otra hora de hoy que tenga libre (si ya es de noche, mañana)'
  const fits = (day, start) => (body.events || []).filter(event => (isNew || event.id !== item.id) && event.date === day && at(event.time) !== null)
    .every(event => start >= Math.max((at(event.endTime) ?? 0) + (at(event.endTime) < at(event.time) && at(event.endTime) !== null ? 1440 : 0), at(event.time) + 30) || start + length <= at(event.time))
  for (let start = Math.ceil(Math.max(now + 40, item.start + 60) / 30) * 30; start + length <= 1320 && start <= 1230; start += 30) if (fits(dateContext.todayISO, start)) return `a las ${clock(start)} de hoy, que tiene libre`
  const tomorrow = addCivilDays(dateContext.todayISO, 1)
  for (let start = item.start; start + length <= 1320; start += 30) if (fits(tomorrow, start)) return `a mañana ${tomorrow} a las ${clock(start)}, que tiene libre`
  return 'a la hora libre más cercana de mañana'
}

/** «¿Te lo agendo hoy a las 11:30?», y dice que sí a las 17:05: la IA lo ponía a las 23:30. Lo que escribe Focus va en 24 horas. */
const BOOKS = /\b(?:agend|program|reserv|guard|pong|anot|recuerd)\w*/, HOUR = '([01]?\\d|2[0-3]):([0-5]\\d)(?![\\d:])'
export function lapsedOffer(message, history = [], dateContext) {
  const last = history.at(-1), text = String(last?.content || '').replace(/\s+/g, ' ').trim(), asked = (text.match(/¿[^¿?]*\?/g) || []).at(-1)
  if (last?.role !== 'assistant' || !asked || !text.endsWith(asked) || !BOOKS.test(norm(asked)) || !saysYes(message) || clockMentions(message).length) return null
  // «de 11:00 a 20:00» parte a las 11:00.
  const [hour] = [...text.matchAll(new RegExp(`(?<![\\d:])${HOUR}`, 'g'))].filter(found => !/\d a (?:las? )?$/.test(text.slice(0, found.index))).slice(-1)
  if (!hour) return null
  const today = dateContext.todayISO, start = Number(hour[1]) * 60 + Number(hour[2])
  const from = Math.max(...['.', '?', '!', '…'].map(mark => text.lastIndexOf(mark, hour.index))) + 1, until = text.slice(hour.index).search(/[.?!…]/)
  const sentence = text.slice(from, until < 0 ? undefined : hour.index + until)
  // «Tu clase fue hoy a las 8:00. ¿Te agendo la próxima?»: esa hora no es la que ofrece.
  if (/\b(?:fue|era|estuvo|termino|empezo|tuviste|jugaste|hiciste)\b/.test(norm(sentence))) return null
  const named = [asked, sentence, text].map(part => daysSaid(part, today)).find(days => days.length) || []
  const near = ({ day, month }) => [-1, 0, 1].map(years => `${Number(today.slice(0, 4)) + years}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`)
    .sort((a, b) => Math.abs(Date.parse(a) - Date.parse(today)) - Math.abs(Date.parse(b) - Date.parse(today)))[0]
  // «¿Te pongo una alarma a las 6:15?», escrito en la tarde, es mañana.
  const written = Number.isFinite(last.at) ? buildDateContext(last.at, dateContext.tz) : null, base = last.day || written?.todayISO || today
  const days = named.length ? named.map(near) : [written && start <= at(written.currentTime24) ? addCivilDays(base, 1) : base]
  return days.every(day => day < today || day === today && start <= at(dateContext.currentTime24)) ? { text: text.slice(-300), start } : null
}
export function lapsedNote(message, body, dateContext, history = []) {
  const offer = lapsedOffer(message, history, dateContext)
  if (!offer) return ''
  return ` Acepta lo que TÚ le ofreciste («${offer.text}»), pero esa hora ya pasó. Si era un rato para algo suyo, propónselo ${free([{ start: offer.start }], body, dateContext, true)}, con mode=proposal y un solo create_event. Si era algo que pasa a esa hora, como un partido o una feria, actions=[] y dile que ya pasó.`
}

/** «Pedir hora al oculista» no es ir al oculista: «es el martes a las 4» habla de la cita, no de cuándo pedirla. */
const booking = title => /^(?:pedir|sacar|tomar|reservar|agendar|conseguir|solicitar)\b/.test(norm(title)) ? ` «${title}» es conseguir algo: el día y la hora que diga son de lo que consiguió, que se crea aparte con create_event; «${title}» no se mueve.` : ''

/** Lo que ofreció ese aviso y necesita algo nuevo: mover la siesta a las 6 no la despierta a las 6. */
function promised(heard, ends, room) {
  if (!heard) return ''
  if (/que falto y te busco hora/.test(norm(heard.text))) return ` Lo que faltó es algo nuevo, con su nombre («Capítulo 2 de química»): créalo con create_event ${room()}, y dile a qué hora quedó. «${heard.title}» de hoy no cambia.`
  if (/\b(?:lo|la) anoto\b/.test(norm(heard.text))) return ` Lo que nombre se anota con create_task (con día y hora, create_event); si es un plazo, crea «${heard.title}» para ese día. «${heard.title}» de hoy no cambia.`
  if (/a donde vas y te armo la lista/.test(norm(heard.text))) return ' La lista va completa en tu respuesta, con mode=chat_only y actions=[]; al final ofrécele guardarla.'
  if (/te despierto|pongo la alarma/.test(norm(heard.text))) return ' Una hora sola es a la que quiere despertar: crea una alarma nueva con create_reminder, y lo que ya tiene no se mueve.'
  return ends ? ` Termina a las ${ends}: crea un recordatorio nuevo con create_reminder a esa hora («Sacar la ropa»), y lo que ya tiene no se mueve.` : ''
}

/** El aviso al que contesta, si lo que escribió va con él; y si lo que ofrecía se cumple moviendo eso (`id`), alargándolo o creando algo nuevo, a la hora que buscó el servidor (`clock`). */
export function answeredAlert(message, body, dateContext, live = []) {
  const heard = body.alerts?.last
  if (!heard || !nowNote(message, body, dateContext, live)) return null
  const offer = norm(heard.text), rings = /te despierto|pongo la alarma|te aviso cuando/.test(offer), rest = /que falto y te busco hora/.test(offer)
  const clock = rest ? free(aroundNow(body, dateContext).filter(item => item.id === heard.id), body, dateContext, true).match(/\d{2}:\d{2}/)?.[0] : null
  return { heard, clock, id: rings || rest ? null : heard.id, longer: /\blo alargo\b|\bsi se alarga\b/.test(offer), later: /\bsi se atrasa\b/.test(offer), creates: rings || rest || /\b(?:agendo|anoto|pongo fecha|armo la lista)\b/.test(offer), evidence: `${heard.title}\n${heard.text}${rings ? '\nDespertar\nSacar la ropa' : ''}` }
}

/** «Sí» a «Si quieres, te ayudo a prepararla»: el aviso es lo último que dijo Focus, y se cumple como un ofrecimiento hecho en la conversación (`offerAsk.js`). */
const ASKED = [['te ayudo a', 'te ayude a'], ['te hago', 'te haga'], ['te preparo', 'te prepare'], ['averiguo', 'averigüe'], ['practicamos', 'practiquemos']]
export function acceptedAlert(body) {
  const heard = body.alerts?.last, offer = /Si quieres, ([^.]+)\.$/.exec(heard?.text || '')?.[1]
  const last = body.history?.at(-1), said = body.clientNow - (heard?.minutesAgo || 0) * 60_000, change = ASKED.find(([told]) => offer?.startsWith(told))
  if (!change || !saysYes(body.message) || last && !(last.at < said)) return []
  return [{ role: 'assistant', content: `${heard.title}. ¿Quieres que ${offer.replace(...change)}?`, at: said }]
}

/** Lo que ofreció el aviso manda: la lista va escrita, no como una tarea de 160 letras; y «50 minutos» no alarga la lavadora además de avisar. */
export function keepsPromise(payload, message, body, dateContext, live = []) {
  const heard = answeredAlert(message, body, dateContext, live)?.heard, actions = payload?.actions || []
  // La hora que aceptó ya pasó: la nueva se pregunta. La IA a veces decía «quedó para mañana» sin haberlo guardado.
  const [moved] = actions
  if (actions.length === 1 && /^create_(?:event|reminder)$/.test(moved.type) && moved.time && lapsedOffer(message, live, dateContext)) {
    const day = { [dateContext.todayISO]: 'hoy', [dateContext.tomorrow]: 'mañana' }[moved.dateISO] || `el ${dayLabel(moved.dateISO, {})}`
    return { ...payload, mode: 'proposal', userConfirmationText: `Esa hora ya pasó. ¿Te lo dejo ${day} a las ${moved.time}?` }
  }
  if (!heard || !actions.length) return payload
  const offer = norm(heard.text)
  if (/a donde vas y te armo la lista/.test(offer) && String(payload.userConfirmationText || '').length > 60 && actions.every(action => ['create_task', 'save_memory'].includes(action.type) || action.type === 'edit_event' && action.targetEventId === heard.id)) return { ...payload, mode: 'chat_only', actions: [] }
  if (/te despierto|pongo la alarma|te aviso cuando/.test(offer) && actions.some(action => /^create_/.test(action.type))) return { ...payload, actions: actions.filter(action => action.targetEventId !== heard.id) }
  return payload
}

/** «50 minutos», después de «Dime cuánto demora y te aviso cuando esté lista»: la hora a la que termina, que no viene en el mensaje. */
export function endsAt(message, body, dateContext) {
  const now = at(dateContext.currentTime24), [length] = String(message || '').length <= LONGEST ? lengthsSaid(message) : []
  return now !== null && length && now + length < 1440 && /te aviso cuando/.test(norm(body.alerts?.last?.text)) ? clock(now + length) : null
}
