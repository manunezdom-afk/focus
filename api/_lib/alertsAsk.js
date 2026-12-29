// «¿Me vas a avisar de la reunión?»: la IA veía la actividad sin `reminderOffsets` y contestaba que no tenía ningún aviso, cuando toda
// actividad con hora avisa sola. Las horas se calculan aquí con las mismas reglas de la app (`FocusEvent.alertOffsets`) y van dichas.
import { dayLabel } from './novaAdvice.js'
import { clockMentions } from './novaCaptureEvidence.js'
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const list = value => Array.isArray(value) ? value : []
const minutes = value => list(value).filter(lead => Number.isInteger(lead) && lead >= 0 && lead <= 10080).slice(0, 5)

/** El último aviso que le sonó, con lo que decía (desde la 119): ver `nowAsk.js`. Pasadas dos horas ya no se le contesta. */
function heard(last, clientNow) {
  const text = value => String(value || '').replace(/\s+/g, ' ').trim()
  const minutesAgo = (Number(clientNow) - Number(last?.at)) / 60_000
  return last && text(last.title) && text(last.text) && minutesAgo >= -1 && minutesAgo <= 120
    ? { id: String(last.id || '').slice(0, 64), title: text(last.title).slice(0, 160), text: text(last.text).slice(0, 320), minutesAgo: Math.max(0, Math.round(minutesAgo)) } : null
}

/** Cómo avisa su iPhone. Las versiones hasta la 117 no lo mandan: se cuenta lo que trae Focus de fábrica (`isKnown` es si lo mandó). */
export function sanitizeAlerts(raw) {
  const own = raw.alerts && typeof raw.alerts === 'object' && !Array.isArray(raw.alerts) ? raw.alerts : null
  const ids = pick => list(raw.events).slice(0, 80).filter(event => event && pick(event)).map(event => String(event.id || '').slice(0, 64)).filter(Boolean)
  return { on: own?.on !== false, denied: own?.denied === true, standard: own ? minutes(own.standard) : [10, 0], isKnown: !!own, last: heard(own?.last, raw.clientNow),
    // Una lista vacía es «sin aviso»; que no venga es «lo de siempre».
    none: ids(event => Array.isArray(event.reminderOffsets) && !event.reminderOffsets.length && event.alarm !== true && event.reminder !== true),
    reminders: ids(event => event.reminder === true),
    // Lo del calendario del iPhone lo avisa el iPhone, no Focus.
    outside: ids(event => event.outside === true) }
}

const NOUN = '(?:avisos?|alarmas?|alertas?|recordatorios?|notificacion(?:es)?)'
/** Pregunta por un aviso, o pide que le avise de algo sin decir cuándo. */
const ASKS = new RegExp(`\\b(?:me (?:l[oa]s? )?(?:vas a|va a|iras a) (?:avis|record|son)ar|vas a (?:avis|record)ar(?:me)?|me avis(?:as|aras)|cuanto (?:tiempo )?antes (?:me )?avis\\w*|(?:a que hora|cuando) (?:me )?(?:vas a |va a )?(?:avis|suen|son)\\w*|(?:tengo|tienes?|tienen|hay|quedo|quedaron|esta|estan|que|cuales?|cuantos?) (?:(?:son|algun|alguna|los?|las?|un|una|mis|con|puest[oa]s?|mas) )*${NOUN}|puest[oa]s? (?:el|la|un|una|algun|alguna|los|las) ${NOUN}|avisame (?:de|del|lo de|antes de|por)|quiero que me avises (?:de|del|lo de|antes de))\\b`)
/** Con cuándo ya es un pedido completo, y al llegar a un lugar avisa el iPhone. */
const SAID = /\b(?:\d+|un|una|dos|tres|cinco|diez|quince|veinte|treinta|cuarenta|media|cuarto de) (?:min\w*|h|hrs?|horas?|dias?|semanas?)\b|\bavis\w* (?:si|cuando|apenas|al|en cuanto)\b|\b(?:cuando|al) (?:lleg|sal|vuelv|entr|termin(?!al(?:es)?\b))\w*/
/** «¿La del currículum me avisa a las 5 y media y a las 6, cierto?»: dice las horas para confirmarlas. */
const CHECKS = /\b(?:me (?:l[oa]s? )?(?:avis(?:as?|aras?)|vas? a avisar)|suenan?|sonaran?)\b[^.;]*(?:\b(?:cierto|verdad|correcto)\b ?\?|,? (?:o )?no ?\?)/
export const asksAlerts = message => {
  const text = norm(message)
  return text.length <= 300 && (ASKS.test(text) && !SAID.test(text) && !clockMentions(message).length || CHECKS.test(text) && clockMentions(message).length > 0)
}
/** «¿Me pones un aviso pa no olvidarlo?», sin decir cuándo. «Tempranito» o «en la mañana» ya lo dicen. */
const WANTS = /\b(?:pon(?:es|me|le|er|erme)?|dej(?:as|ame|a)|cre(?:as|ame|a)|haz(?:me)?|haces|hacer|quiero|necesito) (?:(?:un|una|algun) )?(?:avis(?:o|ito)|alerta|recordatorio|notificacion)\b/
const LATER = /\b(?:temprano|tempranito|primera hora|(?:en|por|a) la (?:manana|tarde|noche)|vispera|antes)\b/
/** También «¿y del partido?», si lo anterior que escribió fue preguntar por un aviso. */
const asksHere = ({ message, history = [], events = [], tasks = [] }) => asksAlerts(message) || wantsKnown(message, [...events, ...tasks]) || /^\W*y\b/.test(norm(message)) && norm(message).length <= 60 && !SAID.test(norm(message)) && !clockMentions(message).length
  && asksAlerts([...history].reverse().find(entry => entry.role === 'user' && entry.content !== message)?.content)

const clock = total => `${String(Math.floor(total / 60)).padStart(2, '0')}:${String(total % 60).padStart(2, '0')}`
const at = value => {
  const match = String(value || '').trim().match(/^(\d{1,2}):(\d{2})\s*(AM|PM)?$/i)
  return match ? (match[3] ? Number(match[1]) % 12 + (/pm/i.test(match[3]) ? 12 : 0) : Number(match[1])) * 60 + Number(match[2]) : null
}
const lead = value => value % 1440 === 0 && value ? `${value / 1440} día${value === 1440 ? '' : 's'} antes` : value % 60 === 0 && value ? `${value / 60} h antes` : `${value} min antes`

/** La hora a la que avisa una tarea que tiene la suya: media hora antes, o lo más cerca que todavía se pueda. */
export function taskAlert(task, { todayISO, currentTime24 } = {}) {
  const due = at(task?.time), now = at(currentTime24) ?? 0, lead = due === null ? undefined : [30, 10, 0].find(value => value <= due && (task.date > todayISO || due - value > now))
  return lead === undefined ? null : clock(due - lead)
}

const isLive = event => !!event?.id && !event.done && !event.completed && !event.cancelled
/** La actividad que se llama igual que una tarea, ese día: la app las une, y avisa ella (`TaskAlert.plan`). Se decía «te aviso a las 17:30» y sonaba a las 17:50. */
const pairOf = (task, events) => list(events).find(event => isLive(event) && at(event.time) !== null && (!task.date || event.date === task.date) && norm(event.title).trim() === norm(task.label || task.title).trim())
/** A qué horas avisa de verdad una tarea con hora: por su actividad, si la tiene, o media hora antes. */
export function taskTimes(task, { events = [], alerts = null, context = {} }) {
  const pair = alerts ? pairOf(task, events) : null
  return (pair ? alertTimes(pair, alerts, context) || [] : [taskAlert(task, context)]).filter(time => /^\d+:/.test(time || ''))
}

// «Llamar a Ana», sin término: puede ser un recordatorio, que suena solo a su hora. Ante la duda no se promete el de antes.
const ACTION = /^(?:\w+[aei]r)(?:me|te|se|le|les|lo|la|los|las|nos)?\b/
const isReminder = (event, alerts) => alerts.reminders.includes(event.id) || !alerts.isKnown && !event.endTime && ACTION.test(norm(event.title))
/** Con cuántos minutos de antelación avisa ahora; una lista vacía si no avisa. Lo mismo que `FocusEvent.alertOffsets` en la app. */
export const offsetsNow = (event, alerts) => { const own = minutes(event.reminderOffsets); return own.length ? own : event.alarm === true || isReminder(event, alerts) ? [0] : alerts.none.includes(event.id) ? [] : alerts.standard }
/** Si ya avisa así. «Avísame a las 9» de algo de las 21:00 ya está con el aviso a su hora, aunque avise también antes, salvo que quiera solo ese. */
export function alreadyAlerts(offsets, event, alerts, { only = false, loose = false } = {}) {
  const asked = [...new Set(offsets)], now = alerts ? alerts.outside.includes(event?.id) ? [] : offsetsNow(event, alerts) : event?.reminderOffsets || []
  return asked.length > 0 && now.length > 0 && asked.every(offset => now.includes(offset)) && (now.length === asked.length || !only && (loose || asked.length === 1 && asked[0] === 0))
}
/** «Quiero que me avise antes de la clase», sin decir cuánto: si ya avisa antes, está hecho, y no hay que quitarle el de la hora. */
export const anyBefore = text => /\bantes\b/.test(norm(text)) && !/\d|\b(?:minutos?|min|horas?|dias?|rat\w+|poco|poquito|cuarto|media|harto|bien|mucho|noche|vispera)\b/.test(norm(text)) && !clockMentions(text).length
/**
 * «Te aviso a las 18:50 y a las 19:00» → «no, con el de las 18:50 estoy bien»: se queda solo con ese aviso. La IA lo entendía, y
 * se le contestaba «no me quedó claro qué quieres que anote». `null`: no habla de eso, o no se sabe de cuál.
 */
export function onlyThatNotice(message, said, { events = [], tasks = [], alerts = null, context = {} }) {
  // «El aviso déjamelo a las 6, no a las 5 y media»: la segunda es la que no quiere.
  const text = norm(message).replace(/,? ?\b(?:y |pero )?no (?:(?:el|la) de )?(?:a )?las? [^,.;]{1,24}/g, ' '), clocks = clockMentions(text)
  const moves = /\b(?:el |los )?avisos?\b[^.;]{0,30}\b(?:dejam?e?l[oa]|pon(?:me)?l[oa]|pasal[oa]|cambial[oa]|que (?:sea|suene|quede|llegue)|mejor)\b|\b(?:deja|pon|pasa|cambia)(?:me)? (?:el|ese) aviso\b|\bavisame (?:mejor )?a las?\b/.test(text)
  if (!alerts || text.length > (moves ? 160 : 90) || clocks.length !== 1 || !/\bte aviso\b/.test(norm(said)) || !moves && !/\b(?:estoy bien|esta bien|basta|bastaria|nomas|no mas|solo|solamente|me quedo|dejal[oa]|alcanza|suficiente)\b/.test(text)) return null
  const found = events.filter(event => event?.id && !event.done && !event.completed && !event.cancelled && at(event.time) !== null && String(said).includes(`«${String(event.title).slice(0, 60)}»`))
    .flatMap(event => { const times = (alertTimes(event, alerts, context) || []).map(at).filter(time => time !== null), one = times.find(time => time % 720 === clocks[0] % 720)
      return times.length > 1 && one !== undefined ? [{ id: event.id, offset: at(event.time) - one }] : [] })
  if (found.length || !moves) return found.length === 1 ? found[0] : null
  // Una tarea avisa siempre media hora antes. A su hora misma, un recordatorio con su nombre: la app los une y suena ese.
  const owed = tasks.filter(task => !task.done && at(task.time) !== null && at(task.time) % 720 === clocks[0] % 720 && String(said).includes(`«${String(task.label).slice(0, 60)}»`) && !pairOf(task, events))
  return owed.length === 1 ? { task: owed[0] } : null
}
/** Lo que falta por sonar de una actividad: «10:50 y 11:00». */
export function alertTimes(event, alerts, { todayISO, currentTime24 } = {}) {
  const start = at(event.time)
  if (start === null || alerts.outside.includes(event.id)) return null
  const offsets = offsetsNow(event, alerts)
  const passed = event.date === todayISO ? at(currentTime24) ?? -1 : -1
  return [...new Set(offsets)].sort((a, b) => b - a).filter(value => value > start || start - value > passed).map(value => value > start ? lead(value) : clock(start - value))
}

const FILLER = /^(?:para|tengo|tienes?|hay|esta|este|esa|ese|algo|algun\w*|antes|hora|horas|cuando|cuanto|puest[oa]s?|avis\w*|alarma\w*|alert\w*|record\w*|recuerd\w*|notific\w*|quiero|manana|pasado|semana|favor|lunes|martes|miercoles|jueves|viernes|sabado|domingo)$/
const wordsOf = text => (norm(text).match(/[a-z0-9]{3,}/g) || []).filter(word => !FILLER.test(word) && !/^(?:del?|las?|los|una?s?|con|por|que|mis?|vas|voy|sus?|hoy)$/.test(word))
/** «la reunión» nombra «Reunión con Ana»; «los partidos», «Partido». */
const names = (message, title) => { const said = wordsOf(message); return wordsOf(title).some(word => said.some(other => word === other || Math.min(word.length, other.length) > 3 && (word.startsWith(other) || other.startsWith(word)))) }
/** Nombra esa cosa y no solo su verbo: «comprar pan» no es «Comprar el regalo». */
const namesIt = (message, title) => { const own = wordsOf(title), things = own.filter(word => !/(?:ar|er|ir)$/.test(word)), said = wordsOf(message)
  return (things.length ? things : own).some(word => said.some(other => word === other || Math.min(word.length, other.length) > 3 && (word.startsWith(other) || other.startsWith(word)))) }
const REQUEST = /\bavisame\b|\bquiero que me avises\b/
/** Pide un aviso de algo que ya está anotado y con hora. Si es de algo nuevo, es un recordatorio y lo anota la IA. */
function wantsKnown(message, items) {
  const text = norm(message)
  return text.length <= 300 && WANTS.test(text) && !SAID.test(text) && !LATER.test(text) && !clockMentions(message).length
    && items.some(item => !item?.done && at(item?.time) !== null && namesIt(message, item.title || item.label))
}

/**
 * Va justo antes del mensaje, solo si viene al caso. Qué avisa, a qué hora y qué falta ponerle se decide aquí: con la regla
 * general sola, a «avísame del almuerzo», que tenía el aviso quitado, la IA contestaba que ya le avisaba.
 */
export function alertsNote(message, body, dateContext) {
  if (!body.alerts || !asksHere({ message, history: body.history, events: body.events, tasks: body.tasks })) return ''
  const { alerts } = body, { todayISO } = dateContext, now = at(dateContext.currentTime24) ?? 0
  const tasks = body.tasks.filter(task => !task.done && !(at(task.time) !== null && pairOf(task, body.events))).map(({ label, ...task }) => ({ ...task, title: label, isTask: true }))
  const ahead = [...body.events, ...tasks].filter(item => at(item.time) !== null && (item.date > todayISO || item.date === todayISO && at(item.time) > now))
    .sort((a, b) => a.date.localeCompare(b.date) || at(a.time) - at(b.time))
  const timesOf = item => !item.isTask ? alertTimes(item, alerts, dateContext)
    : [taskAlert(item, dateContext)].filter(Boolean)
  const row = item => {
    const times = timesOf(item)
    const start = clock(at(item.time)), isAll = !item.isTask && !item.alarm && times?.length && !times.includes(start) && alerts.standard.includes(0)
    return `«${item.title}» (${item.isTask ? 'tarea, ' : ''}${dayLabel(item.date, dateContext)} ${item.date}, ${clock(at(item.time))}): ${times === null ? 'está en su calendario del iPhone; Focus no la avisa' : times.length ? `${item.alarm ? 'suena como alarma a las ' : ''}${times.join(' y ')}${isAll ? `, y nada a las ${start}` : ''}` : 'sin aviso'}`
  }
  const wants = wantsKnown(message, ahead)
  const named = ahead.filter(item => (wants ? namesIt : names)(message, item.title)), asked = wants || REQUEST.test(norm(message)) ? named : []
  if (!alerts.on) {
    const rings = ahead.filter(item => item.alarm).slice(0, 4)
    return ` Sus avisos están apagados: Focus no le avisa de lo que tiene${rings.length ? `, salvo sus alarmas: ${rings.map(row).join('; ')}` : ''}. ${alerts.denied ? 'Se permiten en Ajustes del iPhone › Notificaciones › Focus' : 'Se encienden en Ajustes › «Avisos» › «Avisarme de lo que tengo»'}. Contéstale eso, corto, con actions=[]; no le preguntes cuándo ni cambies nada: al encenderlos avisan solos.`
  }
  const usual = alerts.standard.map(value => value ? `${value} minutos antes` : 'a la hora').join(' y ')
  const rows = [...named, ...ahead.filter(item => !named.includes(item))].slice(0, 6).map(row)
  const facts = ` Avisos de verdad, uno por uno: ${rows.length ? `${rows.join('; ')}. ` : ''}${usual ? `Lo que se anota con hora sin elegirle otro aviso avisa solo ${usual}` : 'Eligió que las actividades avisen solo si lo pide'}; una tarea con hora, 30 minutos antes; una sin hora no avisa.`
  const silent = asked.length === 1 && !timesOf(asked[0])?.length ? asked[0] : null
  if (silent) return `${facts} Te pide un aviso para «${silent.title}», que no tiene: pónselo ahora con edit_event, targetEventId=${silent.id}, reminderOffsetMinutes=${silent.date === todayISO && at(silent.time) - now <= 10 ? 0 : 10}, sin preguntar cuándo.`
  if (asked.length && asked.every(item => timesOf(item)?.length)) return `${facts} Te pide un aviso que ya tiene: actions=[], no le preguntes cuándo; dile a qué hora le avisas y que puede pedirte otra anticipación.`
  if (CHECKS.test(norm(message)) && clockMentions(message).length) return `${facts} Quiere confirmar a qué hora le avisas: si alguna de las horas que dice no está aquí, pónsela con edit_event (reminderOffsetMinutes) y dile cómo quedó; si están todas, contéstale que sí, con sus horas.`
  return `${facts} Si pregunta por un aviso, contesta con lo que dice aquí de cada cosa, corto; si algo no tiene, dilo y ofrécele ponérselo. Un aviso es una notificación; alarma es solo lo que aquí «suena como alarma»: si pregunta por una y no hay, dilo y ofrécele ponerla.`
}

/** Lo que puede afirmar sin hacer un cambio: «te avisaré a las 10:50» si avisa, «no te avisaré» si no. */
export const alertsTold = body => !body.alerts || !asksHere(body) ? null : body.alerts.on ? 'on' : 'off'

const LEAVES = /(?:^|[\s,«])(?:(?:la|lo|le|las|los|te|se) )?(?:dej(?:e|are|o)|pus\w*|pondre|pongo|agregu?e\w*|configur(?:e|are)|program(?:e|are)|active|queda(?:ra)?|quedo|puedo (?:tambien )?(?:dejar|poner|agregar|configurar|programar)(?:le|la|lo)?|(?:he|ha|queda) (?:dejad|puest|agregad|configurad|programad)[oa])\b[^.;!?\n]*\b(?:avis\w*|recordatorios?|anticipacion|minutos|min)\b/
/** «La dejé con aviso 10 minutos antes», y ya avisaba: lo que contestó, sin esa parte. */
export const besidesNotice = text => (String(text || '').match(/[^.;!?\n]+(?:[.;!?]+(?!\d)|\n|$)\s*/g) || []).filter(part => !LEAVES.test(norm(part))).join('').trim()
  .replace(/[;,]$/, '.').replace(/([.!?]\s+)(\p{Ll})/gu, (_, end, letter) => end + letter.toUpperCase())
