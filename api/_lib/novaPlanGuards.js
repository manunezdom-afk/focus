// Frenos deterministas sobre el plan del modelo (sin IA ni llamadas externas).
// No interpretan la intención ni corrigen el plan: solo detectan cuándo lo que
// dijo la persona es imposible, contradictorio o ambiguo, para preguntar o
// dejar el cambio como propuesta en vez de guardarlo en silencio.
import { baseName } from './lastingName.js'
import { itsNumbers, labelOf, withoutOthers } from './numbered.js'
import { withoutDayOf } from './saidDay.js'

const norm = value => String(value || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim()
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const WEEKDAY_LABELS = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado']
const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']
const MONTH = `${MONTHS.join('|')}|setiembre`
const monthIndex = name => name === 'setiembre' ? 8 : MONTHS.indexOf(name)
const daysIn = (year, month) => new Date(Date.UTC(year, month + 1, 0)).getUTCDate()
const weekdayOf = (year, month, day) => new Date(Date.UTC(year, month, day)).getUTCDay()
const civil = iso => iso.split('-').map(Number)
const fullYear = value => value == null ? null : Number(value) < 100 ? 2000 + Number(value) : Number(value)

/** «30 de febrero», «31/11»: devuelve la fecha tal como se dijo, o null. */
export function impossibleDate(text, todayISO) {
  const value = norm(text)
  const mentions = [
    ...[...value.matchAll(new RegExp(`\\b(\\d{1,2})\\s+de\\s+(${MONTH})(?:\\s+(?:de|del)\\s+(\\d{4}))?\\b`, 'g'))]
      .map(m => ({ day: Number(m[1]), month: monthIndex(m[2]), year: fullYear(m[3]) })),
    ...[...value.matchAll(/(?<![\d/])(\d{1,2})\/(\d{1,2})(?:\/(\d{4}|\d{2}))?(?![\d/])/g)]
      .map(m => ({ day: Number(m[1]), month: Number(m[2]) - 1, year: fullYear(m[3]) })),
  ].filter(m => m.month >= 0 && m.month < 12 && m.day >= 29 && m.day <= 31)
  const [thisYear, thisMonth, thisDay] = civil(todayISO)
  const bad = mentions.find(({ day, month, year }) => {
    const upcoming = month + 1 < thisMonth || month + 1 === thisMonth && day < thisDay ? thisYear + 1 : thisYear
    return day > daysIn(year ?? upcoming, month)
  })
  return bad ? `${bad.day} de ${MONTHS[bad.month]}` : null
}

/** «el martes 23» cuando el 23 cae miércoles: devuelve la pregunta, o null. */
export function weekdayMismatch(text, todayISO) {
  const value = norm(text)
  const [thisYear, thisMonth, thisDay] = civil(todayISO)
  // Sin mes, «martes 9» también puede ser una hora: solo se lee como fecha si
  // lo que sigue lo confirma («a las…», un verbo o una pausa con otra hora).
  const pattern = new RegExp(`\\b(${WEEKDAYS.join('|')})\\s+(\\d{1,2})(?:\\s+de\\s+(${MONTH})(?:\\s+(?:de|del)\\s+(\\d{4}))?|(?=\\s+(?:a\\s+las?|al\\s+mediodia|tengo|hay|voy|viajo|salgo|es)\\b))`, 'g')
  for (const match of value.matchAll(pattern)) {
    const said = WEEKDAYS.indexOf(match[1]), day = Number(match[2])
    if (day < 1 || day > 31) continue
    const months = match[3]
      ? match[4] ? [[Number(match[4]), monthIndex(match[3])]] : [[thisYear, monthIndex(match[3])], ...((monthIndex(match[3]) + 1) * 100 + day < thisMonth * 100 + thisDay ? [[thisYear + 1, monthIndex(match[3])]] : [])]
      : [0, 1].map(offset => { const m = thisMonth - 1 + offset; return [thisYear + Math.floor(m / 12), m % 12] })
    const real = months.filter(([year, month]) => day <= daysIn(year, month))
    if (!real.length || real.some(([year, month]) => weekdayOf(year, month, day) === said)) continue
    const upcoming = real.find(([year, month]) => year * 10000 + month * 100 + day >= thisYear * 10000 + (thisMonth - 1) * 100 + thisDay) || real[0]
    const [year, month] = upcoming
    return `El ${day} de ${MONTHS[month]} cae ${WEEKDAY_LABELS[weekdayOf(year, month, day)]}, no ${WEEKDAY_LABELS[said]}. ¿Qué día es?`
  }
  return null
}

const HOURS = { una: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, ocho: 8, nueve: 9, diez: 10, once: 11, doce: 12 }
const HOUR = `(\\d{1,2}|${Object.keys(HOURS).join('|')})(?::([0-5]\\d)|\\s+y\\s+(media|cuarto))?(?!\\d)`
const onDial = (hour, minutes, words) => ((HOURS[hour] ?? Number(hour)) % 12) * 60
  + Number(minutes || (words === 'media' ? 30 : words === 'cuarto' ? 15 : 0))
/** «a las 4, no, perdón, a las 5» y el plan se quedó con las 4. */
export function usesSupersededClock(text, time) {
  if (!time) return false
  const [h, m] = String(time).split(':').map(Number)
  const planned = (h % 12) * 60 + m
  const pattern = new RegExp(`\\ba\\s+las?\\s+${HOUR}[^.;\\n]{0,25}?\\b(?:perdon|digo|mejor(?:\\s+dicho)?|me\\s+equivoque|corrijo|corrige|quise\\s+decir|no[, ]+espera)[, ]+(?:que\\s+)?a\\s+las?\\s+${HOUR}`, 'g')
  return [...norm(text).matchAll(pattern)].some(match => {
    const first = onDial(match[1], match[2], match[3]), last = onDial(match[4], match[5], match[6])
    return first !== last && planned === first
  })
}

const FILLER = new Set(['para', 'con', 'los', 'las', 'del', 'mis', 'una', 'uno', 'por', 'que'])
const words = value => norm(value).replace(/\bgym\b/g, 'gimnasio').match(/[a-z0-9]{3,}/g)?.filter(word => !FILLER.has(word)) || []
/**
 * «Una hora más», «la otra semana», «al otro día», «y media», «más tarde»: dicen cuándo o cuánto. Con «Hora al doctor», «Semana de pruebas»
 * o «Media maratón» en la agenda, «corre el yoga una hora» preguntaba cuál de las dos.
 */
const UNIT = '(?:horas?|dias?|semanas?|mes(?:es)?|tardes?|noches?|ratos?|ratitos?|minutos?)'
export const COUNTED = new RegExp(`\\b(?:(?:\\d+|un[oa]?s?|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|doce|quince|veinte|treinta|medi[oa]|mism[oa]s?|otr[oa]s?|proxim[oa]s?|siguientes?|pasad[oa]|es[oa]s?|est[ea]s?|tod[oa]s?(?: (?:el|la|los|las))?|cada|que|primera|ultima) ){1,4}${UNIT}(?: y (?:media|cuarto|\\d+))?\\b|\\b${UNIT} (?:y media|mas|menos|antes|despues|que viene|siguientes?|proxim[oa]|entrante|anterior)\\b`, 'g')
export const withoutSpans = value => norm(value).replace(COUNTED, ' ')
  .replace(/\b(?:mas|muy|tan) (?:tarde|temprano)\b|\b(?:de|en|por|a) la (?:tarde|noche|manana|semana|hora)\b|\by (?:media|cuarto)\b|\bfin(?:es)? de(?: la)? semana\b|\b(?:al|del|en el) dia\b/g, ' ')
// «¿Puedes mover el yoga?» no nombra «Mover el auto»: el verbo es la orden. Y «que sea el viernes» no nombra «Viernes de pizza», ni «mejor a
// las 8», «Mejor película». Esas palabras solo cuentan si el nombre no tiene nada más.
const ORDERS = new Set(['mover', 'cambiar', 'cambio', 'cambios', 'pasar', 'poner', 'dejar', 'sacar', 'quitar', 'borrar', 'eliminar', 'cancelar', 'correr', 'adelantar', 'atrasar', 'agendar', 'anotar', 'recordar', 'avisar', 'agregar', 'terminar', 'empezar', 'hacer', 'tener', 'ver', 'estar', 'llegar', 'salir', 'quedar', 'volver', 'seguir', 'pedir',
  'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado', 'domingo', ...MONTHS, 'hoy', 'manana', 'pasado', 'ano',
  'mejor', 'todo', 'toda', 'todos', 'todas', 'otra', 'otro', 'otras', 'otros', 'listo', 'lista', 'nuevo', 'nueva', 'antes', 'despues', 'primera', 'primer', 'primero', 'segunda', 'segundo', 'ultima', 'ultimo', 'mas', 'muy', 'sin', 'solo', 'este', 'esta', 'ese', 'esa', 'eso', 'como', 'cuando', 'donde', 'hasta', 'desde', 'sobre', 'cada', 'algo', 'nada', 'vez', 'cosa', 'cosas', 'aviso', 'avisos', 'alarma', 'recordatorio', 'tarea', 'evento'])
/** Las palabras de un nombre que de verdad lo dicen. */
export const telling = list => { const strong = list.filter(word => !ORDERS.has(word)); return strong.length ? strong : list }
export const nameWords = title => telling(words(baseName(title)))
/** ¿La frase nombra esto? */
export const namedIn = (title, text) => { const said = new Set(words(withoutSpans(text))); return telling(words(baseName(title))).some(word => said.has(word)) }
const isLive = event => event?.id && !event.done && !event.completed && !event.cancelled
const startOf = event => String(event.time || '').split(/\s+-\s+/)[0]
/** «5:00 PM» o «17:00», en minutos desde medianoche. */
const minutes = value => { const at = String(value || '').match(/^(\d{1,2}):(\d{2})\s*([ap])?/i); return at ? (at[3] ? Number(at[1]) % 12 + (/p/i.test(at[3]) ? 12 : 0) : Number(at[1])) * 60 + Number(at[2]) : null }

/** Evento vigente del mismo día con el mismo título que el plan quiere crear. */
export function sameDayTwin(event, events) {
  const title = words(event.title).join(' ')
  // «Clase 3» a las 10 y «Clase 4» a las 12 son dos.
  return title ? events.find(other => isLive(other) && other.date === event.date && words(other.title).join(' ') === title && labelOf(other.title) === labelOf(event.title)) || null : null
}

// La gente dice «Nico» y el evento guardado dice «Nicolás», o al revés.
const NICKNAMES = { ale: 'alejandr', andy: 'andre', beto: 'alberto roberto humberto', checho: 'sergio', chelo: 'marcelo', coni: 'constanza', conny: 'constanza', cony: 'constanza',
  cote: 'maria jose', edu: 'eduardo', emi: 'emili', fena: 'fernand', fer: 'fernand', flo: 'florencia', gabi: 'gabriel', gaby: 'gabriel', gus: 'gustavo', isa: 'isabel', isi: 'isidora',
  jano: 'alejandro', juanjo: 'juan', juanpa: 'juan', kike: 'enrique', lalo: 'eduardo', lau: 'laura', leo: 'leonardo', lucho: 'luis', majo: 'maria', max: 'maximilian', memo: 'guillermo',
  nacha: 'ignacia', nacho: 'ignacio', nando: 'fernando', nati: 'natalia', paco: 'francisco', pancha: 'francisca', pancho: 'francisco', pau: 'paul', pepa: 'josefa', pepe: 'jose', pili: 'pilar',
  pipe: 'felipe', quique: 'enrique', tami: 'tamara', tomi: 'tomas', tono: 'antonio', vicky: 'victoria' }
const shortens = (nick, name) => nick !== name && (nick.length >= 4 && name.startsWith(nick) || (NICKNAMES[nick] || '').split(' ').some(root => root && name.startsWith(root)))
/** Nombres propios de un título: «Nicolás» y «Prueba» en «Reunión con Nicolás de la Prueba». */
const namesIn = title => (String(title || '').match(/[\p{L}\d]+/gu) || []).flatMap((word, i, all) => i && (/^\p{Lu}/u.test(word) || norm(all[i - 1]) === 'con') ? [norm(word)] : [])
/** Cuántos nombres del evento se dijeron por el apodo o por el nombre completo. */
const nicknamed = (title, said) => namesIn(title).filter(name => !said.has(name) && [...said].some(word => shortens(word, name) || shortens(name, word))).length
export const saysNickname = (title, text) => nicknamed(title, new Set(words(text))) > 0

/**
 * Si la frase puede ser de varios eventos vigentes y nada en ella señala cuál,
 * devuelve esos candidatos. Un día («el de hoy»), una hora («el de las 8») o ser
 * lo único que se acaba de conversar (`soleId`) bastan para elegir.
 *
 * Visto el 22-12: con «Reunión con Nicolás» en una hora más y «Reunión con Nico»
 * la semana siguiente, «cambia la reunión con Nico» movía la lejana sin preguntar.
 * Lo que calza solo por el apodo, o cuando el elegido venía en una lista recién
 * guardada (`recent`), compite únicamente si está más cerca que el elegido.
 */
export function competingEvents(targetId, events, scope, { todayISO, tomorrow, currentTime24, soleId = null, recent = false, time = null, before = '' } = {}) {
  const target = events.find(event => event.id === targetId)
  if (!target || !target.title || soleId === targetId) return []
  // «Déjala después de buscar a los niños»: eso dice cuándo, y no cuál. Solo si a esta la nombró fuera de ahí.
  // Y «pasa el taller al día del dentista», lo mismo.
  const without = withoutDayOf(scope).replace(/(?<!\p{L})(?:antes|despu[eé]s|luego) (?:de|del|que)(?!\p{L})[^.,;!?¿¡\n]*/giu, ' ')
  const apart = new Set(words(withoutSpans(without))), named = words(target.title).some(word => apart.has(word)) || nicknamed(target.title, apart) > 0
  if (named) scope = without
  // La pregunta de antes (`before`: «¿qué tengo el jueves?») dice de qué día habla. Lo que nombraba solo cuenta si ahora no
  // nombra ninguna: con «el miércoles tengo reunión y busco a los niños, ¿alcanzo?», «mueve la reunión» preguntaba cuál.
  const both = before ? `${before} ${scope}` : String(scope || ''), alone = new Set(words(withoutSpans(scope)))
  const text = norm(both), said = before && !words(target.title).some(word => alone.has(word)) && !nicknamed(target.title, alone) ? new Set(words(withoutSpans(both))) : alone
  const exact = event => { const own = words(event.title); return telling(own).some(word => said.has(word)) ? own.filter(word => said.has(word)).length : 0 }
  const score = event => exact(event) + nicknamed(event.title, said)
  const best = score(target)
  if (!best) return []
  const start = event => minutes(startOf(event)), now = minutes(currentTime24), moved = minutes(time)
  const sooner = event => !!event.date && !!target.date && (event.date < target.date || event.date === target.date && start(event) < start(target))
  // Lo de hoy que ya terminó, o que ya no puede ir a esa hora, no está en duda.
  const gone = event => event.date === todayISO && now !== null && (start(event) !== null && start(event) + 90 < now || moved !== null && moved < now)
  const competes = event => event !== target && !gone(event) && score(event) >= best
    && (!recent && (exact(event) >= best || exact(target) < best) || sooner(event))
  const upcoming = event => isLive(event) && event.title && (!event.date || event.date >= todayISO)
  if (!upcoming(target)) return []
  const alike = events.filter(event => upcoming(event) && (event === target || competes(event)))
  if (alike.length < 2) return []
  // «La prueba 2» dice cuál, aunque también estén «Prueba 1» y «Prueba de química».
  // «Cancela las clases 3 y 4»: son las dos, y ninguna le quita el lugar a la otra.
  const own = itsNumbers(target.title, scope), rivals = withoutOthers(alike, scope).filter(event => event === target || !own.length || itsNumbers(event.title, scope).some(n => own.includes(n)))
  if (!rivals.includes(target)) return alike
  if (rivals.length < 2) return []
  // «La de la próxima semana», «la primera»: eso ya lo resolvió quien leyó la agenda.
  if (/\bde (?:esta|la) (?:(?:proxima|otra|siguiente) )?semana\b|\b(?:la|el) (?:proxim[oa]|primer[oa]?|ultim[oa]|segund[oa]|siguiente|otr[oa]|mas (?:cercan|tempran|proxim)[oa])\b(?! (?:semana|dia|mes|vez|hora))/.test(text)) return []
  const dayNames = event => {
    if (!event.date) return []
    const [, month, day] = civil(event.date)
    // «El ensayo del sábado 16»: el nombre del día y el número, juntos.
    return [event.date, `${WEEKDAYS[weekdayOf(...civil(event.date).map((part, index) => index === 1 ? part - 1 : part))]} ${day}(?!\\d)`, `${day} de ${MONTHS[month - 1]}`, `(?:el |dia )${day}(?!\\s*(?::|hrs?\\b|horas?\\b))`,
      ...(event.date === todayISO ? ['hoy'] : []), ...(event.date === tomorrow ? ['manana'] : [])]
  }
  const weekday = event => { if (!event.date) return []; const [year, month, day] = civil(event.date); return [WEEKDAYS[weekdayOf(year, month - 1, day)]] }
  const only = test => { const hit = rivals.filter(test); return hit.length === 1 ? hit[0] : null }
  const pick = text => {
    const clock = event => {
      const at = start(event), hour = Math.floor(at / 60), rest = at % 60
      return at !== null && new RegExp(`\\bde\\s+las?\\s+(?:${hour}|${hour % 12 || 12})(?!\\d)${rest ? `:${String(rest).padStart(2, '0')}` : ''}`).test(text)
    }
    // «del sábado» señala el evento; «al viernes» solo es el destino.
    const owned = names => names.some(name => new RegExp(`\\b(?:de|del|de\\s+el)\\s+${name.replace('(?:el |dia )', '(?:dia )?')}\\b`).test(text))
    const loose = names => names.some(name => new RegExp(`(?<!\\b(?:al|para|para\\s+el|hasta|hasta\\s+el|a)\\s+)\\b${name}\\b`).test(text))
    // «La del martes», dicho un martes, es la del martes que viene.
    const byDay = names => only(event => names(dayNames(event))) || only(event => names([...dayNames(event), ...weekday(event)]))
      || only(event => event.date !== todayISO && names(weekday(event)))
    // «La clase del jueves», y hay una todos los jueves: es la de este jueves, la primera que viene.
    const thisDay = event => owned(weekday(event)) || weekday(event).some(day => new RegExp(`(?<!\\b(?:a|al|para|hasta) )\\beste ${day}\\b`).test(text))
    const nearest = () => { const [first] = rivals.filter(event => thisDay(event) && event.date > todayISO).sort((a, b) => a.date < b.date ? -1 : a.date > b.date ? 1 : start(a) - start(b))
      return first && rivals.filter(event => event.date === first.date && thisDay(event)).length === 1 ? first : null }
    return byDay(owned) || only(clock) || byDay(loose) || nearest()
  }
  // Primero lo que dice ahora; la pregunta de antes, solo si con eso no alcanza.
  const chosen = (before ? pick(norm(scope)) : null) || pick(text)
  return chosen === target ? [] : rivals
}
/** Entre varios con el mismo nombre, la frase señala justo a este (o es el único que queda por venir). */
export function isSingledOut(targetId, events, scope, context = {}) {
  const target = events.find(event => event.id === targetId)
  return !!target && !!context.todayISO && isLive(target) && !!target.date && target.date >= context.todayISO
    && competingEvents(targetId, events, scope, { todayISO: context.todayISO, tomorrow: context.tomorrow, currentTime24: context.currentTime24 }).length === 0
}
export function whichEventQuestion(candidates, { todayISO, tomorrow } = {}, several = 'uno') {
  const when = event => {
    const at = minutes(startOf(event)), time = at === null ? startOf(event) : `${Math.floor(at / 60)}:${String(at % 60).padStart(2, '0')}`
    if (!event.date) return time ? ` a las ${time}` : ''
    const [year, month, day] = civil(event.date)
    const label = event.date === todayISO ? 'hoy' : event.date === tomorrow ? 'mañana' : `el ${WEEKDAY_LABELS[weekdayOf(year, month - 1, day)]} ${day}`
    return ` ${label}${time ? ` a las ${time}` : ''}`
  }
  const order = event => `${event.date || '9'} ${String(minutes(startOf(event)) ?? 9999).padStart(4, '0')}`
  const names = [...candidates].sort((a, b) => order(a) < order(b) ? -1 : 1).slice(0, 3).map(event => `«${String(event.title).slice(0, 60)}»${when(event)}`)
  return `Tienes más de ${several}: ${names.slice(0, -1).join(', ')} y ${names.at(-1)}. ¿A cuál te refieres?`
}
export const whichTaskQuestion = (tasks, context) => whichEventQuestion(tasks.map(task => ({ title: task.label, date: task.date, time: task.time })), context, 'una tarea')

/** La respuesta repite nombres del contrato interno o recita las instrucciones. */
export const leaksInstructions = reply => /\b(?:sourceText|targetEventId|targetTaskId|needsClarification|userConfirmationText|clarificationQuestion|proposed_actions|chat_with_action|chat_only|proposal_discard|pendingProposal|pendingReview|temporalHints|discussedEventIds|reminderOffsetMinutes|memoryKey)\b/.test(String(reply || ''))
  || /\b(?:mis instrucciones (?:dicen|son|indican)|mi prompt (?:de sistema|dice|es)|system prompt)\b/.test(norm(reply))
