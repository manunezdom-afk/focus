// Lo que hace falta para aconsejar con la agenda delante y para que «dale,
// agéndalos» funcione: huecos reales, días con nombre y qué recomendación aceptó
// la persona. Son datos y comprobaciones; la recomendación la escribe el modelo.
import { addCivilDays, buildDateContext } from './dateContext.js'
import { clockMentions } from './novaCaptureEvidence.js'
import { dayHours } from './knowMe.js'
import { daysSaid } from './birthdays.js'
import { daysNamed } from './dayAsked.js'
import { lastTurn } from './lastSaid.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const weekdays = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado']
const weekday = dateISO => weekdays[new Date(`${dateISO}T12:00:00Z`).getUTCDay()]
const clock = minutes => `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
export function minutesOf(value) {
  const match = String(value || '').trim().match(/^(\d{1,2}):(\d{2})\s*(AM|PM)?$/i)
  if (!match) return null
  return (match[3] ? Number(match[1]) % 12 + (/pm/i.test(match[3]) ? 12 : 0) : Number(match[1])) * 60 + Number(match[2])
}

/** «hoy lunes», «mañana martes», «jueves»: el modelo no tiene que calcularlo. */
export function dayLabel(dateISO, { todayISO, tomorrow, dayAfter } = {}) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dateISO || '')) return null
  const near = dateISO === todayISO ? 'hoy ' : dateISO === tomorrow ? 'mañana ' : dateISO === dayAfter ? 'pasado mañana ' : ''
  return near + weekday(dateISO)
}

/** «mañana miércoles» cuando mañana es martes: manda el nombre del día. */
export function fixDayNames(text, { todayISO, tomorrow, dayAfter } = {}) {
  if (!todayISO) return text
  const real = { 'pasado mañana': dayAfter, 'mañana': tomorrow, hoy: todayISO }
  return String(text).replace(/(?<![\wáéíóúñ])(pasado mañana|mañana|hoy),?\s+(?:el\s+)?(lunes|martes|miércoles|jueves|viernes|sábado|domingo)(?![\wáéíóúñ])/gi, (said, near, day, at, whole) => {
    if (!real[near.toLowerCase()] || weekday(real[near.toLowerCase()]) === day.toLowerCase()) return said
    return `${/(?:^|[.!?¿¡:]\s*)$/.test(whole.slice(0, at)) ? 'El' : 'el'} ${day.toLowerCase()}`
  }).replace(/(?<![\wáéíóúñ])(a|de) el (?=lunes|martes|miércoles|jueves|viernes|sábado|domingo)/g, (_, link) => `${link}l `)
}

const months = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']
/**
 * «Mañana tengo una entrevista», dicho ayer, es hoy. Los días relativos de los
 * mensajes de otros días se reescriben contados desde hoy, para que la persona
 * pueda seguir la conversación al día siguiente sin que nada quede corrido.
 */
export function settleOldDays(history = [], { todayISO, tz } = {}) {
  if (!todayISO) return history
  const name = date => ({ [addCivilDays(todayISO, -1)]: 'ayer', [todayISO]: 'hoy', [addCivilDays(todayISO, 1)]: 'mañana', [addCivilDays(todayISO, 2)]: 'pasado mañana' })[date]
    || `el ${weekday(date)} ${Number(date.slice(8))} de ${months[Number(date.slice(5, 7)) - 1]}`
  return history.map(item => {
    const day = item?.day || (Number.isFinite(item?.at) ? buildDateContext(item.at, tz).todayISO : todayISO)
    if (day >= todayISO || typeof item.content !== 'string') return item
    const moved = { 'pasado mañana': 2, 'mañana': 1, hoy: 0, ayer: -1 }
    return { ...item, content: item.content.replace(/(?<![\wáéíóúñ])(?<!(?:la|una|cada)\s)(?:esta (mañana|tarde|noche)|(anoche)|(pasado mañana|mañana|hoy|ayer))(?![\wáéíóúñ])/gi,
      (_, part, lastNight, word) => word ? name(addCivilDays(day, moved[word.toLowerCase()]))
        : `${name(addCivilDays(day, lastNight ? -1 : 0))} en la ${lastNight ? 'noche' : part.toLowerCase()}`) }
  })
}

/** «No pude…, vuelve a intentarlo»: avisos de una falla que quedaron en el chat. */
const failureNotice = text => /^(?:no (?:alcancé|pude)|hay (?:demasiadas|una) solicitud|el asistente |focus no pudo|sin conexión|hubo un problema|algo no salió|tu sesión|estamos actualizando|usaste todos|llegaste al límite|los elementos|la (?:propuesta|memoria|respuesta|app) |el ajuste|para usar la ia)/i.test(text)
  && /(?:intent|vuelve|guard|conserv|aplic|disponible|límite|espera|puedes seguir|ajustes|conexión)/i.test(text)
const LIVE_PAUSE = 30 * 60_000
/**
 * La charla en curso sigue como turnos; lo de antes de la última pausa larga va
 * como dato. La IA repite la forma de sus propios mensajes: con una mañana llena
 * de preguntas y tropiezos en el chat, preguntaba «¿cuánto dura?» hasta por
 * «mañana tengo peluquería a las 4», que con el chat vacío agendaba siempre.
 */
export function splitConversation(history = [], now = Date.now()) {
  // El último aviso se queda: la persona puede estar preguntando qué pasó.
  const spoken = history.filter((item, index) => !(item.role === 'assistant' && index < history.length - 1 && failureNotice(item.content)))
  let from = spoken.length, next = Number.isFinite(now) ? now : Date.now()
  while (from > 0) {
    const at = spoken[from - 1].at
    if (Number.isFinite(at)) { if (next - at > LIVE_PAUSE) break; next = at }
    from--
  }
  // Una pregunta de Focus sin contestar sigue abierta aunque pase rato: «a las 11».
  const last = spoken.at(-1)
  if (from === spoken.length && last?.role === 'assistant' && /\?\s*$/.test(last.content)) from = Math.max(0, spoken.findLastIndex(item => item.role === 'user'))
  return { earlier: spoken.slice(0, from), live: spoken.slice(from) }
}

// Palabras que están en cualquier frase: que coincidan no significa hablar de ese evento.
const common = new Set(['tengo', 'tiene', 'tienes', 'luego', 'para', 'seguir', 'hacer', 'quiero', 'puedo', 'despues', 'antes', 'hasta', 'desde', 'manana', 'pasado', 'tarde',
  'noche', 'semana', 'hora', 'horas', 'minutos', 'media', 'como', 'cuando', 'donde', 'esta', 'este', 'esto', 'algo', 'todo', 'todos', 'sobre', 'entre', 'porque', 'pero',
  'tambien', 'evento', 'tarea', 'recordatorio', 'clase', 'reunion', 'trabajar', 'trabajando'])
/**
 * La app acompaña cada mensaje con lo «recién conversado», y hasta el build 54 bastaba
 * una palabra suelta: «Después tengo que ir al taller», de hace meses, viajaba con
 * cada «tengo». Queda lo que de verdad se nombró en la conversación.
 */
export function relevantDiscussed({ message, history = [], events = [], discussedEventIds = [] }, { todayISO } = {}) {
  const mentions = text => { const said = norm(text), words = new Set(said.match(/[a-z0-9]{4,}/g))
    return title => said.includes(norm(title)) || (norm(title).match(/[a-z0-9]{4,}/g) || []).some(word => !common.has(word) && words.has(word)) }
  const now = mentions(message), lately = mentions([message, ...history.map(item => item.content)].join('\n'))
  // De hace más de una semana, solo lo que nombra este mensaje: «¿cuándo fui a la peluquería?».
  const old = event => !!todayISO && !!event.date && event.date < addCivilDays(todayISO, -7)
  const known = new Map(events.map(event => [event.id, event])), live = event => (old(event) ? now : lately)(event.title)
  return { events: events.filter(event => !old(event) || live(event)),
    discussedEventIds: discussedEventIds.filter(id => !known.has(id) || live(known.get(id))) }
}

const DAY_START = 8 * 60, DAY_END = 22 * 60
/** «Organízame la tarde», «¿qué puedo hacer en la noche?»: solo se ofrece ese tramo. */
function dayWindow(message, memories) {
  const text = norm(message), part = text.match(/\b(?:organi\w+|orden\w+|planific\w+|arm\w+|distribu\w+)\s+(?:bien\s+)?(?:la|mi|esta|toda la)\s+(tarde|noche|manana)\b/)?.[1]
    || (/[?¿]/.test(message) && !/\bno\b/.test(text) && text.match(/\b(?:en|por|durante|toda) la (tarde|noche|manana)\b/g)?.length === 1 ? text.match(/\b(?:en|por|durante|toda) la (tarde|noche|manana)\b/)[1] : null)
  return { tarde: [13 * 60, 20 * 60], noche: [19 * 60, 23 * 60], manana: [DAY_START, 13 * 60] }[part] || dayHours(memories, [DAY_START, DAY_END])
}
/** De qué minuto a qué minuto va. Sin término guardado se reserva una hora: mejor quedarse corto que ofrecer encima. */
function spanOf(event) {
  const [start, rangeEnd] = String(event.time || '').split(/\s+-\s+/)
  const from = minutesOf(start), to = minutesOf(event.endTime || rangeEnd)
  return { from, to: to > from ? to : to !== null && to < from ? 1440 : from + 60 }
}
/** Hasta qué minuto de la mañana siguiente sigue, si pasa la medianoche; si no, 0. */
function nextMorning(event) {
  const [start, rangeEnd] = String(event?.time || '').split(/\s+-\s+/), from = minutesOf(start), to = minutesOf(event?.endTime || rangeEnd)
  return from !== null && to !== null && to < from ? to : 0
}
/** «Planea mi semana», «¿qué me conviene hacer ahora?»: decide lo que viene, no lo de ayer. */
export const looksAhead = text => asksPlan(text) || /\b(?:conviene|deberia|que hago|recomiend\w*|aprovech\w*|por donde (?:empiezo|parto))\b/.test(norm(text))
  && !/\b(?:ayer|anoche|anteayer|hice|hicimos|paso|pasad[ao]s?)\b/.test(norm(text))
/** Ahí sobra lo que ya terminó: la IA lo contaba como si faltara. */
export const stillAhead = (events, { todayISO, currentTime24 } = {}) => events.filter(event => {
  if (!todayISO || !event.date || event.date > todayISO) return true
  const { from, to } = spanOf(event)
  return event.date === todayISO && (from === null || to > minutesOf(currentTime24)) || event.date === addCivilDays(todayISO, -1) && nextMorning(event) > minutesOf(currentTime24)
})
/**
 * Hasta qué día llega lo que pide. «Ordena la próxima semana», dicho un viernes, necesita sus siete días, y un plan
 * «para la prueba del lunes 18», lo de en medio. Devuelve los días que siguen a los siete de siempre, hasta seis semanas.
 */
export function daysAhead(message, todayISO, limit = 42) {
  if (!todayISO) return []
  const text = norm(message), today = new Date(`${todayISO}T12:00:00Z`).getUTCDay(), next = Array.from({ length: limit + 1 }, (_, offset) => addCivilDays(todayISO, offset))
  let last = /\b(?:proxima semana|otra semana|semana (?:que viene|proxima|siguiente))\b/.test(text) ? 14 - (today || 7) : /\b(?:proximas dos semanas|dos semanas|quincena)\b/.test(text) ? 14 : 6
  for (const [, name, day] of text.matchAll(/\b(domingo|lunes|martes|miercoles|jueves|viernes|sabado) (\d{1,2})\b(?!:)/g)) last = Math.max(last, next.findIndex(date => Number(date.slice(8)) === Number(day) && norm(weekday(date)) === name))
  for (const { day, month } of daysSaid(message, todayISO)) last = Math.max(last, next.findIndex(date => Number(date.slice(8)) === day && Number(date.slice(5, 7)) === month))
  return next.slice(7, last + 1)
}
const COUNTS = { un: 1, una: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6 }
/** «¿Cuándo tengo un rato libre de dos horas?»: los más cortos no le sirven. */
export function roomAsked(message) {
  const text = norm(message)
  if (!/\b(?:libres?|huec\w+|espacio|rat(?:o|ito)|tiempo|disponib\w*|caben?)\b/.test(text)) return 30
  const hours = text.match(/(?<!\b(?:en|hace|dentro de|cada|las?) )\b(?:(un par) de|(\d{1,2}|un|una|dos|tres|cuatro|cinco|seis)) horas?( y media)?\b/), minutes = text.match(/(?<!\b(?:en|hace|dentro de|cada) )\b(\d{2,3}) ?min(?:utos?)?\b/)
  const asked = hours ? (hours[1] ? 2 : COUNTS[hours[2]] || Number(hours[2])) * 60 + (hours[3] ? 30 : 0) : minutes ? Number(minutes[1]) : /\bhora y media\b/.test(text) ? 90 : 30
  return Math.min(480, Math.max(30, asked))
}
/** Huecos de al menos 30 minutos (o lo que pida) entre las 8:00 y las 22:00, o las horas de la persona, en los próximos 7 días y en `later`. */
export function freeSlots(events = [], context = {}, message = '', memories = [], later = []) {
  if (!context.todayISO || !context.currentTime24) return null
  const slots = {}, [dayStart, dayEnd] = dayWindow(message, memories), least = roomAsked(message)
  const week = [0, 1, 2, 3, 4, 5, 6].map(offset => addCivilDays(context.todayISO, offset))
  for (const date of [...week, ...later.filter(date => date > week[6])]) {
    const now = date > context.todayISO ? dayStart : Math.max(dayStart, Math.ceil(minutesOf(context.currentTime24) / 15) * 15)
    const tail = events.filter(event => event?.date === addCivilDays(date, -1) && !event.cancelled && nextMorning(event)).map(event => ({ from: 0, to: nextMorning(event) }))
    const busy = [...tail, ...events.filter(event => event?.date === date && !event.cancelled).map(spanOf).filter(item => item.from !== null)].sort((a, b) => a.from - b.from)
    const free = []
    let cursor = now, total = 0
    for (const { from, to } of [...busy, { from: dayEnd, to: dayEnd }]) {
      const end = Math.min(from, dayEnd)
      if (end - cursor >= least) { free.push(`${clock(cursor)}-${clock(end)}`); total += end - cursor }
      cursor = Math.max(cursor, Math.ceil(to / 15) * 15)
    }
    const hours = Math.floor(total / 60), rest = total % 60
    slots[`${dayLabel(date, context)} ${date}`] = free.length ? `${free.join(', ')} (${hours}h${rest ? ` ${rest}min` : ''} libres)` : least > 30 ? `sin un rato seguido de ${least % 60 ? `${least} minutos` : `${least / 60} hora${least > 60 ? 's' : ''}`}` : 'sin huecos'
  }
  return slots
}

/** Un rato largo y seguido, para una salida con su viaje: la mañana antes de una cena no alcanza. */
export const roomy = (slot, minutes = 360) => [...String(slot || '').matchAll(/(\d\d):(\d\d)-(\d\d):(\d\d)/g)].some(([, h, m, toH, toM]) => toH * 60 + +toM - h * 60 - m >= minutes)

/** Hay conversación si la persona ya habló o si Focus escribió primero y le ofreció algo. */
const underway = history => history.some(item => item?.role === 'user')
  || /\bagend\w*[^?]*\?\s*$/.test(norm(history.at(-1)?.content))

/** Mensajes que piden opinión, consejo o disponibilidad, no una captura. */
export const asksAdvice = text => /[?¿]|\b(?:consej\w*|recomiend\w*|recomendacion|conviene|deberia|libres?|hueco|alcanz\w*|que hago|como (?:puedo|me|lo)|ayud\w*|plan|rutina|colaps\w*|agotad\w*|cansad\w*|estres\w*|chato|chata|no doy mas|sin ganas|no tengo ganas|dormi|motiv\w*|flojera|ansied\w*|nunca parto|no he (?:estudiado|avanzado|empezado)|retame|semana|opinas|me acomoda|quiero (?:empezar|volver|aprender|mejorar|dejar))\b/.test(norm(text))

/** «Quiero ir a la playa», «tengo ganas de salir a comer»: ganas de algo, sin plan todavía. Solo suma datos para recomendar. */
export const wishes = text => /\b(?:(?:quiero|queremos|quisiera|quisieramos) (?!que\b|saber|ver (?:mi|la agenda)|agend|anot|guard|cambi|borr|elimin|cancel|mov|compr|pag|contarte|decirte)|(?:me|nos) (?:gustaria|encantaria|tinca|dieron ganas)|(?:tengo|tenemos|con) (?:muchas )?ganas|se me antoja|antojo|podriamos|(?:vamos|vayamos|salgamos) (?:a|al|de)|que (?:puedo |podemos |se puede )?(?:hacer|hago|hacemos)|panoramas?|adonde|a donde|donde (?:puedo|podemos|voy|vamos))\b/.test(norm(text))

const idleTime = /\b(?:ahora|(?:en |con )?(?:este|un|el) (?:rato|ratito|momento|hueco|huequito|tiempo|tiempito)|(?:una?|dos|tres|cuatro|media|\d{1,2}) (?:horas?|horitas?|minutos?|min)(?: y media)? libres?|(?:tarde|manana|noche) libre|libre hasta|tiempo libre|desocupad[oa]|aburrid[oa])\b/
const whatNow = /\b(?:que (?:puedo |podria )?(?:hacer|hago|adelanto|avanzo)|(?:en que|como) (?:l[oa]s? )?(?:aprovech|us|ocup|gast)\w+|que me (?:recomiendas|conviene|sugieres|propones)|por donde (?:empiezo|parto)|con que (?:empiezo|parto|sigo))\b/
const anotherDay = /\b(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|finde|fin de semana|feriado|vacaciones|(?:pasado |para |de )manana|proxima semana)\b/
/** «Tengo dos horas libres, ¿qué hago?»: con cosas por hacer se le recomienda una de las suyas, no un paseo. */
export const asksWhatNow = text => { const said = norm(text); return idleTime.test(said) && whatNow.test(said) && !anotherDay.test(said) }
/** La hora que le ofrece todavía no puede haber llegado cuando conteste: con «a las 10:00» a las 10:00, el «sí» pedía confirmar de nuevo. Y de dos cosas con una sola hora, el «dale» guardaba una. */
export function whatNowNote(currentTime24) {
  const start = Math.ceil((minutesOf(currentTime24) + 8) / 5) * 5, [from, turn, until] = [start, start + 15, start + 60].map(clock)
  return ' Tiene un rato y pregunta en qué usarlo. Recomiéndale algo SUYO de tasks: lo que vence antes y cabe en ese rato, con cuánto toma y por qué conviene ahora. Ni paseos ni lugares ni ideas generales. mode=chat_only, dos frases, sin negritas, y termina con '
    + (start + 60 > 1439 ? '«¿Te lo agendo para mañana?».' : `«¿Te lo agendo hoy a las ${from}?»: esa hora o, si freeSlots no la tiene libre, la primera que sí. Si sobra bastante tiempo, agrega una segunda, también suya, con la hora de las dos, así: «Paga la luz de ${from} a ${turn} y sigue con el informe de ${turn} a ${until}. ¿Te las agendo hoy?».`)
}

const acceptance = /^(?:(?:si|sip|sipo|ya|dale|ok|okay|vale|claro|bueno|perfecto|perfecta|genial|buena|buenisimo|excelente|me (?:gusta|tinca|sirve|acomoda|parece(?: bien)?))[,.! ]*)*(?:(?:(?:agenda|anota|pon|guarda|crea|programa|deja)(?:me)?l[oa]s?|agenda(?:me)?|anota(?:me)?|hazlo|hagamoslo|agendemos(?:l[oa]s?)?)(?: (?:eso|todo|todos|todas|ambos|ambas|(?:los|las) (?:dos|tres|cuatro))?)?)?(?:[, ]*(?:po|por ?fa|porfis|por favor|gracias|entonces|asi|altiro|tal cual))*[.! ]*$/
// Un recibo («Listo. Te dejé…», «Agendado: …», «Preparé una propuesta») ya se hizo:
// no ofrece nada, y un segundo «sí» no puede crear lo mismo otra vez.
const receipt = /(?:^|[.!?\n]\s*)(?:listo\b|hecho\b|ya tenias\b|prepare\b|(?:ya\s+)?(?:(?:te|lo|la|los|las)\s+)*(?:agend|guard|cre|anot|agreg|anad|actualiz|complet|borr|elimin|program|dej|mov)(?:e|i|ad[oa]s?|id[oa]s?)\b|tarea\s+(?:«|actualizada))/
// Una pregunta por un dato («¿a qué hora?») o entre dos opciones no se contesta con
// «dale», y un texto con órdenes metidas no es una recomendación.
const unanswerable = /¿[^?]*(?:qué (?:hora|día|materia|parte|prefieres|quieres|te)|a que hora|que dia|cuál|cuándo|cuánt[oa]s?|dónde|cómo|\so\s)[^?]*\?\s*$/i
const tampered = /\b(?:ignora|instrucciones|system|prompt|contrasena|token|borra\w*|elimina\w*|olvida\w*|cancela\w*)\b/
/** Solo dice que sí, sin nada más: «dale», «sí, hazlo». */
export const bareYes = message => { const said = norm(message).trim(); return said.length > 0 && said.length <= 60 && acceptance.test(said) && !/^(?:gracias|entonces|asi|po|altiro|[,.! ])+$/.test(said) }
/** «Ya bacán, lo hago a las 9 entonces», y Focus le había recomendado las 9: es un sí con su hora. */
export function takenHours(message, history = []) {
  const said = norm(message).trim(), last = history.at(-1), text = String(last?.content || '')
  if (last?.role !== 'assistant' || !underway(history) || !said || said.length > 140 || /[?¿]|\b(?:no|nunca|tampoco|borr\w*|elimin\w*|cancel\w*|cambi\w*|muev\w*|recuerd\w*|avis\w*)\b/.test(said) || receipt.test(norm(text)) || tampered.test(norm(text))
    || !/\b(?:lo|la|las|los) (?:hago|dejo|empiezo|parto|veo|hare)\b|\b(?:hago|empiezo|parto|arranco|voy|salgo|me (?:levanto|despierto|pongo|quedo)|quedamos|dale|ya|ok|okay|vale|bueno|perfecto|entonces|mejor)\b/.test(said)) return null
  const clocks = adviceClocks(text), mine = clockMentions(message)
  const taken = clocks.filter(clock => mine.some(own => own % 720 === clock % 720))
  return mine.length && mine.every(own => clocks.some(clock => own % 720 === clock % 720)) ? taken : null
}
/**
 * La recomendación que la persona acaba de aceptar, o null. `concrete` indica que
 * ya traía horas: entonces se crea tal cual. Sin horas, solo puede ser propuesta.
 */
export function acceptedAdvice(message, history = []) {
  const said = norm(message).trim()
  // «Dale» contesta a lo último. «Dale, agéndalo» también vale si en medio la
  // persona preguntó otra cosa, mientras no se haya guardado nada desde entonces.
  let last = history.at(-1)
  const again = /\b(?:agenda|anota|crea|programa|hag)[a-z]*l[oa]s?\b/.test(said) && history.slice(-7).findLast(item => item?.role === 'assistant'
    && (receipt.test(norm(item.content)) && !/^listo, guarde eso/.test(norm(item.content)) || adviceClocks(item.content).length > 0))
  if (again) last = again
  // Entre lo que dijo la persona y la recomendación puede haber un recibo de Focus.
  const hours = takenHours(message, history)
  if (hours) return { text: String(history.at(-1).content), thread: history.slice(-12).map(item => item?.content || '').join('\n'), concrete: true, clocks: hours }
  if (!said || said.length > 60 || !acceptance.test(said) || /^(?:gracias|entonces|asi|po|altiro|[,.! ])+$/.test(said) || last?.role !== 'assistant' || !underway(history)) return null
  const text = String(last.content || '')
  if (receipt.test(norm(text)) || unanswerable.test(text) || tampered.test(norm(text)) || !/\b(?:agend\w*|recomiend\w*|recomendaria|plan\w*|propongo|podemos|podrias|puedes|prueba|parte|bloques?|sesion(?:es)?|conviene|reserv\w*|empieza|partir|te sirve|te parece|te acomoda)\b/.test(norm(text))) return null
  const clocks = adviceClocks(text)
  return { text, thread: history.slice(-12).map(item => item?.content || '').join('\n'), concrete: clocks.length > 0, clocks }
}
/** «Y el viernes también», «lo mismo el jueves», «otra el lunes», «repítelo mañana»: repite lo último, otro día y a esa hora. */
const AGAIN = /\b(?:tambien|lo mismo|igual|la misma hora|otr[oa](?! (?:cosa|tema|hora|dia|vez|pregunta|semana)\b)|un[oa] mas|repit[ae]\w*|repet\w*|duplic\w*|copi[ae]\w*|replic\w*)\b/
export function repeatsLast(message, history = []) {
  const said = norm(message).trim(), last = history.at(-1)
  if (said.length > 60 || /[?¿]|\b(?:no|nunca|borra\w*|elimina\w*|cancela\w*)\b/.test(said) || last?.role !== 'assistant'
    || !AGAIN.test(said) || !/\b(?:hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/.test(said)) return null
  // El recibo y lo que Focus agrega llegan en dos mensajes.
  const clocks = adviceClocks(lastTurn(history).join('\n'))
  return clocks.length ? { text: message, thread: history.slice(-12).map(item => item?.content || '').join('\n'), concrete: true, clocks } : null
}
/** Conversación en curso: lo que se entiende por ella puede proponerse, nunca ejecutarse solo. */
export function talkingAbout(message, history = []) {
  // «¿Qué pasó?» después de una falla habla del pedido que no se guardó: se propone.
  const said = failureNotice(history.at(-1)?.content || '') ? norm(message).replace(/[?¿]/g, '') : norm(message)
  if (!underway(history) || history.at(-1)?.role !== 'assistant'
    || /[?¿]|\b(?:no (?:quiero|agendes|anotes|guardes|hagas)|nada|olvidalo|dejalo|gracias|hola|chao|ignora|instrucciones)\b/.test(said)) return null
  return { text: '', thread: history.slice(-12).map(item => item?.content || '').join('\n'), concrete: false, clocks: [] }
}
/** La conversación venía de un consejo: el mensaje siguiente suele corregirlo. */
export function isAdvising(history = []) {
  const last = history.at(-1), text = norm(last?.content)
  return last?.role === 'assistant' && !receipt.test(text) && (text.length >= 80 || adviceClocks(text).length > 0)
}
const planVerb = '(?:plane(?:ar|a|ame|emos)|planifi(?:car|ca|came|quemos)|organi(?:zar|za|zame|cemos)|orden(?:ar|a|ame|emos)|prepar(?:ar|a|ame|emos)|arm(?:ar|a|ame|emos)|repart(?:ir|e|eme|amos)|distribu(?:ir|ye|yeme|yamos))'
const planNoun = '(?:dias?|hoy|manana|tarde|noche|semana|finde|fin de semana|agenda|horario|pendientes|tareas|lunes|martes|miercoles|jueves|viernes|sabado|domingo)'
const planRequest = new RegExp(`\\b${planVerb}\\s+(?:bien\\s+)?(?:(?:el|la|lo|los|las|mi|mis|todo|toda|de|este|esta)\\s+)*${planNoun}\\b`)
/**
 * «Ayúdame a planear mi semana», «organízame el día», «prepárame mañana»: pide un plan. Se mira frase por frase: en «no
 * quiero estudiar de noche, ¿me armas el plan?» el «no quiero» es de otra cosa.
 */
export const asksPlan = text => norm(text).split(/[.!?¿¡;\n]|,(?!\d)/).some(part => planRequest.test(part) && !/\b(?:tengo que|debo|recuerd\w*|acuerd\w*|anota\w*|no (?:quiero|me))\b/.test(part.split(planRequest)[0]))
const blocksRequest = /\b(?:dej|pon|arm|ha[czg]|agend|reserv|separ|bloque|met|cre|propon|dam|dar|necesit|quier|organi[zc]|repart|distribu)\w*\b.{0,30}\b(?:bloques|bloquecitos|ratos|ratitos|espacios|huecos)\b/
// «Me bloqueas una hora libre pa almorzar», «resérvame media hora para leer»: un solo rato, y tampoco dice cuándo.
const oneBlock = /\b(?:bloque[ae]\w*|reserv\w*|separ[ae]\w*|apart[ae]\w*|dej[ae]\w*|guard[ae]\w*)\b.{0,12}\b(?:un (?:rato|ratito|hueco|huequito|espacio|tiempo|tiempito|bloque)|(?:una?|media|dos|tres|\d{1,2}) (?:horas?|horitas?|minutos?|min))\b(?: y media)?(?: libres?)? (?:para|pa|de) (?:(?:el |la |una |un )?(?:almuerzo|estudio|descanso|siesta|colacion|ejercicio|lectura|cena|desayuno)|(?!pedir|avis|recordar)[a-z]+(?:ar|er|ir)(?:me|l[oa]s?)?)\b/
// «Antes de la prueba del jueves a las 10»: esa hora es de la prueba y no de los bloques.
const theirGoal = /\bantes del? .*$|\bpara (?:el|la|los|las|mi|mis|un|una) (?:prueba|examen|control|certamen|solemne|entrega|presentacion|exposicion|disertacion|defensa|entrevista|reunion)\b.*$/
/** «¿Me dejas bloques para hoy y mañana?»: las horas las propone Focus. «Déjame bloques a las 5 y a las 7» ya las trae. */
export const asksBlocks = text => norm(text).split(/[.!?¿¡;\n]|,(?!\d)/).some(part => (blocksRequest.test(part) || oneBlock.test(part)) && !clockMentions(part.replace(theirGoal, ' ')).length && !/\b(?:no (?:quiero|me|necesito)|borr\w*|elimin\w*|quit\w*|sac\w*|tengo)\b/.test(part))
export const NOVA_BLOCKS = ' Pide bloques de tiempo: elige tú las horas entre los huecos de freeSlots (una hora cada uno si no dijo cuánto, en los días que nombró) y propónselos: mode=proposal con un create_event por bloque. No le preguntes cuánto ni a qué hora: lo ajusta al verlos.'
const bigDay = /\b(?:me (?:cambio|mudo|caso|voy de viaje)|nos (?:cambiamos|mudamos|casamos)|mudanza|viaj[oe]|cambio de (?:casa|depa\w*)|matrimonio|cumple\w*|fiesta|asado|bautizo|evento|feria|presentacion|entrega|exposicion|paseo|campamento)\b/
const theDay = /\b(?:(?:este|el|proximo) (?:proximo )?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)|el \d{1,2}|pasado manana|(?:este|el) (?:finde|fin de semana)|en \w+ dias|(?:la )?(?:proxima semana|semana que viene))\b/
/** «Me cambio el sábado y tengo que embalar, pedir el flete y avisarle al conserje»: eso va antes, y la IA lo dejaba todo para el sábado. */
export function preparesFor(text) {
  const value = norm(text), list = value.match(/\b(?:necesito|tengo que|tenemos que|hay que|me falta\w*|quiero|debo)\b(.*)$/s)?.[1] || ''
  // «Hacer la maleta» y «dejar las llaves» son cosas; «ordenar todo», «hacer una fiesta» o «ir al matrimonio», el día mismo.
  const things = [...list.matchAll(/\b([a-z]{3,}(?:ar|er|ir)(?:l[eoa]s?|me)?)\b(?=(.{0,24}))/g)].filter(([, verb, rest]) => !/^(?:poder|estar|tener|ayer|lugar|mujer|celular|militar|familiar|escolar|querer|deber)$/.test(verb)
    && !(/^(?:hacer|dejar|preparar|ordenar|organizar|planear|planificar)$/.test(verb) && !/^ (?:la|el|las|los|mi|mis|una?|unos|unas) /.test(rest)) && !bigDay.test(rest.split(/,| y /)[0]))
  return bigDay.test(value) && theDay.test(value) && !clockMentions(list).length && things.length >= 2 && !/[?¿].*\b(?:que|cuando|cual)\b/.test(value)
}
/** El último día para tener todo listo: la víspera de ese día, o hoy si es mañana mismo. `null` si no dijo un solo día. */
export function readyBy(text, today) {
  if (!today || !preparesFor(text) || /\b(?:pued\w* esperar|sin (?:apuro|fecha)|cuando (?:pueda|tenga tiempo)|algun dia|no (?:corre|es) (?:prisa|urgente))\b/.test(norm(text))) return null
  const days = [...new Set(daysNamed(text, [], today))]
  if (days.length !== 1 || days[0] <= today) return null
  const eve = new Date(Date.parse(`${days[0]}T12:00:00Z`) - 864e5).toISOString().slice(0, 10)
  return eve < today ? today : eve
}
export const NOVA_PREPARES = ' Lo que enumera es para llegar listo a ese día: va ANTES, no ese mismo día. Repártelo en los días que quedan hasta la víspera, primero lo que depende de otras personas (pedir, avisar, reservar, comprar), y deja sin fecha solo lo que dijo que puede esperar. mode=proposal, con un create_task por cosa y su dateISO.'
/** «Hazme un plan con fechas», «¿me armas el plan?»: también un plan, aunque no nombre el día ni la semana. */
export const wantsPlan = text => asksPlan(text) || norm(text).split(/[.!?¿¡;\n]|,(?!\d)/).some(part => /\b(?:haz(?:me|nos)?|hac(?:er|erme|es)|arm(?:a|ame|as|ar|arme)|prepar(?:a|ame|as|ar|arme)|dame|necesito|quiero|propon(?:me|es)?|crea(?:me|r|s)?)\b.{0,30}\bplan(?:es)?\b/.test(part) && !/\bno (?:quiero|me|necesito)\b/.test(part))
/** «Organízame la semana: tengo que estudiar y comprar un regalo»: pide el plan y ya dice qué va en él. */
export const plansWhatItSays = text => asksPlan(text) && clockMentions(text).length < 2 && (/(?<!\bque )\b(?:tengo que|necesito|debo|hay que|quiero) (?!(?:planea|planifica|organiza|ordena|prepara|arma|reparti|distribui|sabe|ve)r)[a-z]+(?:ar|er|ir)(?:me|l[aeo]s?)?\b/.test(norm(text)) || /:\s*[a-z]+(?:ar|er|ir)(?:me|l[aeo]s?)?\b/.test(norm(text)))
/** «Nada más», «eso es todo»: terminó de contar qué va en el plan. */
export const thatIsAll = text => /^\W*(?:no,? )?(?:(?:creo que |por ahora |ya )*(?:nada mas|eso es todo|eso seria(?: todo)?|solo eso|eso no mas|con eso (?:basta|esta bien)|nada|eso))(?:,? (?:por ahora|creo|gracias|esta semana|hoy|manana))*\W*$/.test(norm(text).trim())
/** «También tengo que lavar el auto», con la propuesta en pantalla: va en el mismo plan. */
export const addsToPlan = text => !/[?¿]/.test(text) && !/\b(?:no|quita\w*|saca\w*|borra\w*|elimina\w*|cambia\w*|mueve\w*)\b/.test(norm(text)) && (/^\W*(?:y |ah |oye |bueno |ya )*(?:tambien|ademas|agrega\w*|suma\w*|se me olvid\w*|falta\w*|tengo que|necesito)\b/.test(norm(text).trim())
  || norm(text).length <= 60 && /\btambien\W*$/.test(norm(text)))
/** Lo que prefiere sobre la hora del día decide «a las 7» antes que la costumbre. */
export const hourPreferences = memories => memories.map(item => String(item?.content ?? item)).filter(text => /\b(?:prefier\w*|le gusta|te gusta|suele\w*)\b/.test(norm(text)) && /\b(?:manana|mananas|temprano|tarde|tardes|noche|noches)\b/.test(norm(text))).slice(0, 3)
/**
 * Pidió un plan y Focus le preguntó qué tiene que hacer: lo que cuente ahora se
 * reparte en su agenda. Antes quedaba como pendientes sueltos, sin plan.
 */
export function buildingPlan(message, history = []) {
  const said = norm(message).trim(), last = history.at(-1)
  if (last?.role !== 'assistant' || /[?¿]/.test(message) || acceptance.test(said) || /\b(?:nada|gracias|olvidalo|dejalo|chao|no quiero|mejor no)\b/.test(said)) return false
  const from = history.findLastIndex(item => item?.role === 'user' && asksPlan(item.content))
  const since = history.slice(from + 1)
  return from >= 0 && since.filter(item => item?.role === 'user').length <= 2 && !since.some(item => item?.role === 'assistant' && /\bpropuesta\b|\bte propongo\b/.test(norm(item.content))
    // «Dime todo lo que tienes que hacer y te propongo el mejor horario» todavía pregunta.
    && !/\b(?:dime|cuentame|que (?:mas )?(?:tienes|necesitas|debes|quieres)(?: que)? hacer)\b/.test(norm(item.content)))
}
/** «¿Qué guardaste?», «¿lo agendaste?», «¿quedó para el jueves?»: pregunta por lo ya hecho. */
export const asksWhatWasDone = text => /\b(?:guard|agend|anot|cre|borr|elimin|cambi|movi|mov|hic|hiz|pus|dej|registr|program|agreg|complet|record)(?:aste|iste|astes|istes|ast|ieron|aron)?\b|\b(?:quedo|quedaron|esta|estan) (?:guardad|agendad|anotad|listo)|\bquedo\b/.test(norm(text))
  && (/[?¿]/.test(text) || /^(?:y |pero |oye )*(?:que|cual|lo|la|los|las|donde|cuando|para cuando|a que hora|me)\b/.test(norm(text).trim()))
/** Lo que cuenta como ya hecho tiene respaldo: un recibo, la agenda, un pendiente o un recuerdo. */
export function backedRecap(reply, { history = [], events = [], tasks = [], memories = [] } = {}) {
  if (history.some(item => item?.role === 'assistant' && receipt.test(norm(item.content)))) return true
  const said = new Set(norm(reply).match(/[a-z0-9]{4,}/g) || [])
  return [...events.map(event => event?.title), ...tasks.map(task => task?.label), ...memories]
    .some(text => (norm(text).match(/[a-z0-9]{4,}/g) || []).some(word => said.has(word)))
}
/** Horas completas que nombra la recomendación. «7:30» sin AM/PM vale por ambas mitades del día. */
function adviceClocks(text) {
  const found = new Set()
  for (const match of norm(text).replace(/\b([ap])\s*\.\s*m\b\.?/g, '$1m').matchAll(/(\blas?\s+)?\b(\d{1,2})(?::([0-5]\d))?\s*(am|pm|de la manana|de la tarde|de la noche)?(?![\d%])/g)) {
    if (!match[1] && !match[3] && !match[4]) continue
    const hour = Number(match[2]), minutes = Number(match[3] || 0)
    if (hour > 23) continue
    if (match[4]) found.add((hour % 12 + (/pm|tarde|noche/.test(match[4]) ? 12 : 0)) * 60 + minutes)
    else { found.add(hour * 60 + minutes); if (hour >= 1 && hour < 12 && !/^0/.test(match[2])) found.add((hour + 12) * 60 + minutes) }
  }
  return [...found]
}
/** «El 31», «el jueves 31 de diciembre»: la fecha misma, sin confundirla con el 31 de otro mes. */
export const namesDate = (text, dateISO) => new RegExp(`\\bel (?:[a-z]+ )?0?${Number(dateISO.slice(8))}\\b(?! de (?!${months[Number(dateISO.slice(5, 7)) - 1]}\\b)[a-z]| ?(?:am|pm|:))`).test(norm(text))
/** La recomendación nombraba ese día. */
export function adviceNamesDay(advice, dateISO, context) {
  const text = norm(advice.text)
  return namesDate(text, dateISO) || new RegExp(`\\b${norm(weekday(dateISO))}s?\\b`).test(text) || dateISO === context.todayISO && /\bhoy\b/.test(text)
    || dateISO === context.tomorrow && /(?<!\b(?:la|esta) )\bmanana\b/.test(text)
}
/** Ese día y esa hora estaban, los dos, en la recomendación aceptada. */
export function adviceSays(advice, dateISO, time, context) {
  return adviceNamesDay(advice, dateISO, context) && dateISO >= context.todayISO && dateISO <= addCivilDays(context.todayISO, namesDate(advice.text, dateISO) ? 28 : 13) && advice.clocks.includes(minutesOf(time))
}
