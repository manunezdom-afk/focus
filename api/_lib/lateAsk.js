// «Se me atrasó todo»: ordenar otra vez lo que queda de HOY. Lo calcula el iPhone con su agenda (LateDay.swift) y la
// persona lo acepta en pantalla. Aquí solo se entiende que lo pidió, y desde cuándo retoma o cuánto se corre.
// Viaja con la clave «dia_atrasado»: «ahora», «en 30» o «+40».
import { clockMentions } from './novaCaptureEvidence.js'
import { spoken, lengthsSaid, untilClock } from './sessionAsk.js'
import { pointsByMoment } from './pointedAt.js'
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
export const isLateKey = key => /^dia[_ ]?atrasado\b/.test(norm(key))
/** Más que esto ya no es hoy. */
const LONGEST = 720

const rest = String.raw`(?:lo que (?:me |nos |te )?(?:queda|quedaba|falta|faltaba|viene|venia|sigue|seguia)\b|el resto\b|lo demas\b)`
const all = String.raw`(?:todo\b|todas (?:las|mis) (?:cosas|actividades)\b|toda (?:la|mi) (?:manana|tarde|noche|agenda)\b|(?:el|mi|este) (?:dia|horario)\b|(?:la|mi|esta) (?:agenda|tarde|manana|noche)\b|(?:las|mis) (?:cosas|actividades)\b|lo (?:de hoy|mio)\b|lo que (?:tengo|tenia)\b|${rest})`
/** «Voy tarde A la reunión», «atrasado CON el informe»: una cosa, no el día. */
const notOne = String.raw`(?! (?:a|al|para|con|en|de|donde)\b(?! ${all}))`
const whole = new RegExp([
  String.raw`\bse (?:me|nos) (?:va a |fue |esta |ha )?(?:atras|retras|corr|junt|desorden|desarm|desajust|complic|enred)\w* ${all}`,
  String.raw`\btodo se (?:me|nos) (?:va a |fue |esta |ha )?(?:atras|retras|corr|junt|desorden|desarm|complic|enred)\w*`,
  String.raw`\bse (?:me|nos) hizo tarde\b(?! (?:para|de|en|a|al)\b)`,
  String.raw`\b(?:voy|vengo|vamos|estoy|estamos|ando|andamos|sigo|quede|quedamos) (?:atrasad|retrasad)[oa]s?\b${notOne}`,
  String.raw`\b(?:voy|vengo|vamos|ando) tarde (?:con|en) ${all}`,
  // «Me atrasé en la reunión» es lo que la demoró; «para la reunión», a lo que llega tarde.
  String.raw`\b(?:me|nos) (?:atrase|retrase|atrasamos|retrasamos)\b(?! (?:a|al|para|con|de)\b(?! ${all}))`,
  String.raw`\b(?:me|nos) quede(?:mos)? dormid[oa]s?\b`,
  String.raw`\bno (?:creo que )?(?:voy a |vamos a )?(?:alcance|alcanzo|alcanzar|alcanzare|alcanzamos|llego)\b (?:a |con )?(?:(?:hacer|terminar|ver) )?(?:nada\b|${all})`,
  String.raw`\bre(?:orden|organi[zc]|acomod|program|agend|arm|ajust|planific|distribu)\w* (?:me )?${all}`,
  String.raw`\b(?:acomod|ajust|orden|organi[zc]|cuadr)\w* (?:me )?${rest}`,
  String.raw`\b(?:corre|correme|corras|correr|corramos|mueve|mueveme|muevas|mover|movamos|atrasa|atrasame|atrases|atrasar|aplaza|aplazar|posterga|postergar|pospon|posponer|empuja|empujar|pasa|pasame|pasar) (?!todo el dia\b)${all}`,
].join('|'))
/** «Voy 40 minutos tarde», «vengo tarde una hora»: con cuánto, es el día entero. */
const howLate = /\b(?:voy|vengo|vamos|ando|estoy) tarde\b(?! (?:a|al|para)\b)/
/** Adornos que no cambian lo que pide. */
const filler = /\b(?:como|unos|unas|mas o menos|aprox\w*|casi|super|muy|re|harto|bien|medio|un poco|bastante|demasiado|hoy|ya|igual|tan|mega|full)\b/g
/** Otro día, o algo que pasa a veces: no es lo de ahora. */
const elsewhere = /\b(?:manana|ayer|anoche|anteayer|lunes|martes|miercoles|jueves|viernes|sabado|domingo|semanas?|finde|mes|proxim[oa]s?|siempre|nunca|a veces|cada vez|cuando|si|por que|suelo|evitar|para no|no me|no nos)\b/
const daytime = /\b(?:(?:de|en|por) )?(?:(?:toda )?(?:la|mi|esta)) manana\b/g

const clauses = text => norm(text).split(/[,.;:!?¿¡\n]+| y (?!media\b|cuarto\b|\d)| pero | asi que | porque /).map(part => part.trim()).filter(Boolean)
const isLate = clause => {
  if (elsewhere.test(clause.replace(daytime, ' '))) return false
  const bare = clause.replace(spoken, ' ').replace(filler, ' ').replace(/\s+/g, ' ').trim()
  return whole.test(bare) || howLate.test(bare) && lengthsSaid(clause).length > 0
}
const accepts = /^\W*(?:si|dale|ya|ok(?:ay)?|bueno|claro|porfa|por favor|hazlo|obvio|de una|perfecto)\b/
const offers = /\b(?:reorden|reorgani[zc]|reacomod|acomod|corr[aeo]|muev)\w*.{0,40}\b(?:dia|agenda|tarde|todo|lo que te queda|lo que queda|el resto)\b/

/** «Se me atrasó todo», «voy una hora tarde», «reordena lo que me queda», «corre todo media hora». */
export function asksLate(message, history = []) {
  if (clauses(message).some(isLate)) return true
  // Se lo ofreció conversando y dice que sí.
  const last = history.at(-1), text = norm(message)
  return last?.role === 'assistant' && /\?/.test(last.content) && offers.test(norm(last.content)) && text.length <= 60 && accepts.test(text) && !elsewhere.test(text.replace(accepts, ' '))
}

/** Desde cuándo retoma, o cuánto se corre todo: sale de lo que dijo, no de la IA. */
export function latePace(message, now = null) {
  const text = norm(message)
  for (const match of text.matchAll(spoken)) {
    const [minutes] = lengthsSaid(match[0]), before = text.slice(Math.max(0, match.index - 40), match.index), after = text.slice(match.index + match[0].length, match.index + match[0].length + 25)
    if (!minutes || minutes > LONGEST) continue
    if (/\b(?:en|dentro de|dame|faltan?|quedan?) (?:(?:unos|unas|como|otr[ao]s?|mas o menos|aprox\w*) )*$/.test(before)) return `en ${minutes}`
    // «Voy a estudiar 45 minutos y reordena lo que queda»: esos minutos son de estudiar.
    if (/(?:tarde|atras|retras|corr[aeo]|corri|muev|mov|aplaz|posterg|pospon|empuj|pasa)/.test(before) || /^ (?:mas )?(?:tarde|de atraso|de retraso|atras|retras)/.test(after)) return `+${minutes}`
  }
  if (now && clockMentions(message).length === 1 && /\b(?:hasta|desocup\w*|termin(?!al(?:es)?\b)\w*|retom\w*|salgo|vuelvo|llego|libre|puedo|parto|empiezo|sigo) (?:recien )?(?:como )?(?:a |tipo )?las? /.test(text)) {
    const minutes = untilClock(message, now)
    if (minutes > 0) return `en ${minutes}`
  }
  return 'ahora'
}

/** Lo que la app tiene que hacer. `null`: no era esto. */
export function lateMemory(action, { message, history = [], now = null }) {
  if (action?.type !== 'save_memory' || !isLateKey(action.memoryKey) || !asksLate(message, history)) return null
  return { key: 'dia_atrasado', value: latePace(message, now), category: 'preference' }
}

/** El iPhone acomoda el día y la persona lo acepta: lo que la IA movió por su cuenta sobra. Lo que ella nombró, va. */
export function withoutLateMoves(actions, { message, events = [], tasks = [], context = null }) {
  const late = action => action?.type === 'save_memory' && isLateKey(action.memoryKey)
  if (!actions.some(late)) return actions
  const words = text => norm(text).split(/[^a-z0-9ñ]+/).filter(word => word.length > 3).map(word => word.slice(0, 6)), said = new Set(words(message))
  const named = title => words(title).some(word => said.has(word))
  const kept = actions.filter(action => {
    if (!/^(?:create|edit|delete|complete)_/.test(action?.type || '')) return true
    const id = action.targetEventId || action.targetTaskId, target = id && [...events, ...tasks].find(item => item?.id === id)
    // «Corre todo una hora y lo de las 8 déjalo para mañana»: lo nombró por su hora.
    return named(target ? target.title || target.label : action.title) || !!target && !!context && pointsByMoment(target, message, events, context)
  })
  // El día se ordena con lo demás ya hecho.
  return [...kept.filter(action => !late(action)), ...kept.filter(late)]
}

const ASKS = ' Se le atrasó el día, o pide correr o reordenar lo que le queda de HOY. El iPhone ya sabe hacerlo con su agenda y se lo muestra para que decida→mode=chat_with_action con UN save_memory: memoryKey=dia_atrasado y memoryValue=«ahora», «en 30» (retoma en esos minutos) o «+40» (todo, esos minutos más tarde). No preguntes nada, no muevas, crees ni borres tú ninguna actividad por esto y no digas cómo quedó. userConfirmationText="": Focus ya le contesta. Lo puntual que además pida va aparte, en su propia acción, como siempre: «el gimnasio a las 8» la mueve, «ya no voy al gimnasio» la borra, «tengo que comprar pan» se anota.'
/** Va justo antes del mensaje, solo si viene al caso y la app sabe ordenar el día. */
export const lateNote = (message, history = []) => asksLate(message, history) ? ASKS : ''

/** «Voy tarde a la reunión»: a una cosa que ya tiene, no una actividad nueva. */
const forOne = /\b(?:voy|vengo|llego|llegare|estoy|ando|voy a llegar|vamos|llegamos) (?:(?:muy|super|re|un poco|algo|como|unos?|unas?|\d+|minutos?|min|media|hora) )*(?:tarde|atrasad[oa]s?|retrasad[oa]s?) (?:(?:unos?|unas?|como|\d+|minutos?|min|media|hora) )*(?:a|al|para)\b/
export const lateForOneNote = message => forOne.test(norm(message)) && !asksLate(message)
  ? ' Va tarde a algo puntual: no es una actividad nueva, no la crees ni la cambies. mode=chat_only: en una o dos frases, ofrécele correrlo si depende de la persona, y si hay alguien esperando dale un mensaje corto listo para copiar que avise que va tarde (con los minutos solo si los dijo).'
  : ''
