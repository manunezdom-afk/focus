// «Pon un temporizador de 10 minutos», «el arroz se demora 20 minutos, avísame cuando esté»: cuánto falta está dicho, contado desde ahora,
// aunque no diga «en». La IA lo calcula bien y, al comprobar, esa hora no estaba escrita en ninguna parte: preguntaba «¿A qué hora más o menos?».
import { NOT_THIS, SAYS_NOTICE, SMALL, flat, minutesOf, named, spanOf, titleOf } from './fromOther.js'
import { addCivilDays } from './dateContext.js'
import { lasting } from './leaveAsk.js'
import { clockMentions } from './novaCaptureEvidence.js'
import { sameUnit, spelledTimes } from './novaTemporalEvidence.js'
import { lengthsSaid, spoken } from './sessionAsk.js'

const TIMER = /\b(?:temporizador|timer|cronometr[a-z]*|cuenta (?:regresiva|atras)|cuentame (?:\d+|un|una|dos|tres|cuatro|cinco|diez|quince|veinte|treinta|media)\b)/
/** Algo que ya corre, o que parte ahora: lo que se demora se cuenta desde este momento. */
const RUNS = /\b(?:(?:se|me|nos) (?:(?:me|voy a) )?(?:demor|tard)[a-z]*|demoran?|tardan?|esper(?:ar|o|amos)|faltan?|quedan?|pas(?:en|e|ad[oa]s?)|cumpl[a-z]*|puse|pusimos|deje|dejamos|meti|metimos|eche|prendi|encendi|empece|empezo|voy a|vamos a|estaciono|estacione|parquimetro|horno|lavadora|secadora|siesta)\b/
const OTHER_DAY = /\b(?:manana|pasado manana|ayer|anoche|lunes|martes|miercoles|jueves|viernes|sabado|domingo|finde|semana)\b/
/** «Recuérdame llamar a Ana, la llamada dura 10 minutos»: el aviso es de otra cosa, y eso solo dice cuánto dura. */
const OWN_THING = /\b(?:avis|recuerd|acuerd)[a-z]*(?: (?:me|porfa|por favor|tu))* (?!(?:cuando|para|pa|al?|apenas|en|si|y|e|con|a|un|una|media|dos|tres|cinco|diez|quince|veinte|porfa|por favor|igual|tambien|entonces|altiro|justo|ahi|despues|luego|gracias|\d+)\b)[a-z]/
/** Los avisos van por minutos: 30 segundos es uno, y «minuto y medio», dos. Se dice (`WHOLE_MINUTES`). */
const SECONDS = /\b(?:(\d{1,3}|un|una|(?=minuto y medio)) ?minutos? (?:y|con) )?(?:(\d{1,3}) (?:segundos?|segs?)\b|(medio)\b(?! (?:dia|kilo|litro))(?: minuto\b)?)/g
const inMinutes = text => text.replace(SECONDS, (all, minutes, seconds, half) => half && !/minuto/.test(all) ? all : `${(Number(minutes) || (minutes || /^minuto/.test(all) ? 1 : 0)) + Math.ceil((half ? 30 : Number(seconds)) / 60) || 1} minutos`)
/** «Temporizador de 10», «se demora 20»: son minutos. */
const plain = text => inMinutes(flat(sameUnit(spelledTimes(String(text || '').normalize('NFC')))).replace(/\b(diez|quince|veinte|treinta|cuarenta|cincuenta|sesenta|noventa)(?: y (cinco))? (?=segundos?\b)/g, (all, tens, five) => `${{ diez: 10, quince: 15, veinte: 20, treinta: 30, cuarenta: 40, cincuenta: 50, sesenta: 60, noventa: 90 }[tens] + (five ? 5 : 0)} `))
  .replace(/^(?=.*\b(?:temporizador|timer|cronometr))(.*)$/s, line => line.replace(/\b((?:otro|otra|uno|una) (?:de|por|en) \d{1,3})(?=\s*(?:$|[,.;!?]| y | para ))/g, '$1 minutos'))
  .replace(/\b(temporizador|timer|cronometr[a-z]*|cuenta regresiva) ((?:de |por |en )?\d{1,3})(?=$|[ .,;!?]+(?:$|para|pa|y|porfa|por favor)\b|[.,;!?]*$)/g, '$1 $2 minutos')
  .replace(/\b(en|dentro de|pasen|esper(?:ar?|o)) ((?:como |unos )?(?:[5-9]|[1-9]\d|1[0-7]\d))(?= *(?:$|[,.;!?]|(?:y )?(?:me )?(?:avis|despiert|recuerd)))/g, '$1 $2 minutos')
  .replace(/\b(demoran?|tardan?|faltan|quedan) ((?:como |unos )?\d{2,3})(?= *(?:[,.;]|$| y | me | y? ?avis))/g, '$1 $2 minutos')
export const saysTimer = text => TIMER.test(plain(text))
/** Lo que se le cuenta a quien pidió segundos. */
export const wholeMinutes = message => { const text = flat(sameUnit(spelledTimes(String(message || '').normalize('NFC')))), waits = countdowns(message); return (/\bsegundos?\b|\bminutos? y medio\b|\bmedio minuto\b/.test(text)) && waits.length === 1 ? `Cuento por minutos: lo dejé en ${lasting(waits[0])}.` : '' }
/** Los minutos de ahora, al más cercano: uno de 3 minutos, pedido a los 50 segundos, no suena a los dos y algo. */
const nowOf = context => { const at = minutesOf(context?.currentTime24); return at === null ? null : at + (Math.floor(Date.parse(context.nowISO) / 1000) % 60 >= 30 ? 1 : 0) }

/** Los minutos que pueden faltar, contados desde ahora: lo que se demora, menos lo que ya lleva y menos el «10 minutos antes». */
export function countdowns(message) {
  const text = plain(message)
  if (text.length > 400 || !(SAYS_NOTICE.test(text) || TIMER.test(text)) || NOT_THIS.test(text)) return []
  const found = [...text.matchAll(new RegExp(spoken.source, 'g'))].map(match => ({ minutes: lengthsSaid(match[0])[0], before: text.slice(0, match.index), after: text.slice(match.index + match[0].length) }))
    // «Cada 20 minutos» se repite, «una hora después del yoga» parte de otra cosa, y «mañana estudio 2 horas» no es ahora.
    .filter(({ minutes, before, after }) => minutes > 0 && !/\bcada (?:como )?$|\b(?:queden|falten) (?:(?:como|unos|unas) )*$/.test(before) && !/^ (?:despues|antes) del? (?!\d)/.test(after) && !OTHER_DAY.test(before.split(/[,.;]| y /).at(-1)))
  const isLead = item => /^ (?:antes|de anticipacion|de aviso)\b/.test(item.after), isGone = item => /\bhace (?:(?:como|unos|unas|casi|mas o menos) )*$|\b(?:lleva|llevo|llevan) (?:(?:como|ya|unos|unas|casi) )*$/.test(item.before)
  const waits = found.filter(item => !isLead(item) && !isGone(item)).map(item => item.minutes), less = [0, ...found.filter(isGone).map(item => item.minutes)], leads = [0, ...found.filter(isLead).map(item => item.minutes)]
  const all = [...waits, ...(waits.length > 1 ? [waits.reduce((sum, minutes) => sum + minutes, 0)] : [])]
  return [...new Set(all.flatMap(wait => less.flatMap(gone => leads.map(lead => wait - gone - lead))).filter(minutes => minutes > 0 && minutes <= 1440))]
}

/** ¿Ese aviso nuevo suena cuando se cumple lo que dijo, contado desde ahora? */
export function ringsIn(action, message, context, items = []) {
  const now = minutesOf(context?.currentTime24), at = minutesOf(action?.time)
  if (!/^create_(?:event|reminder)$/.test(action?.type || '') || now === null || at === null || !action.dateISO || !context?.todayISO) return false
  const text = plain(message), isTimer = TIMER.test(text), runs = isTimer || RUNS.test(text), wait = Math.round((Date.parse(action.dateISO) - Date.parse(context.todayISO)) / 60_000) + at - now, waits = countdowns(message)
  if (!waits.length || !runs && OWN_THING.test(text)) return false
  // «El dentista dura una hora»: es de esa actividad, salvo que esté pasando ahora.
  const words = [...text.matchAll(/[a-z0-9]+/g)].filter(match => !SMALL.has(match[0])), isOn = item => { const { start, end } = spanOf(item); return item.date === context.todayISO && start !== null && start <= now && (end ?? start + 60) > now }
  if (!isTimer && !/\b(?:voy a|vamos a|pasen|pasado)\b/.test(text) && items.some(item => item?.id && titleOf(item) && item.date >= context.todayISO && spanOf(item).start !== null && !isOn(item) && words.some(match => named(text.slice(match.index), titleOf(item)) > 0))) return false
  // «Reunión de media hora, avísame»: eso dura la reunión. Una actividad solo si algo ya corre, o si parte ahora mismo.
  if (action.type === 'create_event' && (!runs || action.durationMinutes > 0)) return runs && Math.abs(wait) <= 2 && waits.includes(action.durationMinutes)
  return wait > 0 && waits.some(minutes => Math.abs(minutes - wait) <= 2)
}

/** Otra cosa con el que ya puso: «quita el temporizador», «agrégale 5 minutos», «¿cuánto le queda?». */
const NOT_NEW = /^(?:para|pausa|reinicia)\b|\b(?:quit|cancel|borr|elimin|sac|deten|apag|cambi|agreg|sum|alarg|extiend)[a-z]*\b|\bcuant[oa]s? (?:le |me )?(?:qued|falt)/
/**
 * «Pon un temporizador de 10 minutos»: no hay nada más que entender, traiga la IA lo que traiga. También «10 minutos», a «¿De cuántos minutos?».
 * `at`: cuál de las acciones era, o -1; `said`: el pedido entero.
 */
export function timerAsked({ message, actions = [], history = [], context }) {
  const now = nowOf(context), last = history.at(-1), before = last?.role === 'assistant' && /\?\s*$/.test(last.content || '') ? history.findLast(item => item?.role === 'user')?.content : null
  const isRest = before && saysTimer(before) && !countdowns(before).length && !saysTimer(message) && message.length <= 40 && !/[?¿]/.test(message), said = isRest ? `${String(before).replace(/[\s.!?]+$/, '')} de ${message.replace(/^\W*(?:de|como|unos)\s+/i, '')}` : message
  const waits = saysTimer(said) && !NOT_NEW.test(plain(said)) && !actions.some(action => /^(?:edit|delete)_/.test(action?.type || '')) ? countdowns(said) : []
  if (now === null || waits.length !== 1 || clockMentions(said).length) return null
  const isIt = action => /^create_(?:event|reminder|task)$/.test(action?.type || '') && (ringsIn(action, said, context) || /^(?:temporizador|timer|cronometr|alarma|aviso|cuenta)/.test(flat(String(action.title || ''))) || !action.time && action.type !== 'create_task')
  const mine = actions.filter(isIt)
  if (mine.length > 1) return null
  const at = now + waits[0], time = `${String(Math.floor(at / 60) % 24).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}`
  return { at: actions.indexOf(mine[0]), said, isRest: !!isRest, set: { dateISO: addCivilDays(context.todayISO, Math.floor(at / 1440)), time, title: String(mine[0]?.title || '').trim() || 'Temporizador' } }
}

/** Lo que ya corre, y cuánto falta: la IA no tiene que preguntar la hora. */
export function timerNote(message, context, items = []) {
  const text = plain(message), now = nowOf(context), waits = countdowns(message)
  if (now === null || waits.length !== 1 || !RUNS.test(text) && !TIMER.test(text) || OTHER_DAY.test(text) || clockMentions(message).length || items.some(item => item?.id && titleOf(item) && spanOf(item).start !== null && [...text.matchAll(/[a-z0-9]+/g)].some(match => !SMALL.has(match[0]) && named(text.slice(match.index), titleOf(item)) > 0))) return ''
  const at = now + waits[0]
  return ` Pide que le avises cuando se cumpla ese tiempo, contado desde ahora (son las ${context.currentTime24}): es ${at >= 1440 ? 'mañana' : 'hoy'} a las ${String(Math.floor(at / 60) % 24).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}. Un create_reminder a esa hora con un título corto de qué es, sin preguntar la hora.`
}
