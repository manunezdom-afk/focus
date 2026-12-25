// La sesión de foco: un rato para concentrarse que empieza AHORA, con su reloj en la pantalla de bloqueo
// (FocusSession.swift). Aquí solo se entiende que la pidió conversando, o que quiere detenerla, seguirla,
// terminarla o alargarla. Viaja con la clave «sesion_foco»; con hora o para otro día es un evento, como siempre.
import { clockMentions } from './novaCaptureEvidence.js'
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
export const isSessionKey = key => /^sesion[_ ](?:de[_ ])?foco\b/.test(norm(key))
/** Igual que `FocusSession.lengths`. */
export const SHORTEST = 5, LONGEST = 240

const units = { un: 1, una: 1, uno: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, ocho: 8, nueve: 9, diez: 10, quince: 15, veinte: 20, veinticinco: 25, treinta: 30, cuarenta: 40, cincuenta: 50, sesenta: 60, noventa: 90 }
const number = String.raw`(?:\d{1,3}|(?:treinta|cuarenta|cincuenta) y cinco|${Object.keys(units).join('|')})`
const valueOf = word => /^\d/.test(word) ? Number(word) : word.endsWith(' y cinco') ? units[word.split(' ')[0]] + 5 : units[word]
/** Las duraciones que se dicen: «media hora», «1 hora y 20», «cuarenta minutos». */
export const spoken = new RegExp([
  String.raw`\b(tres cuartos de hora|(?:un )?cuarto de hora|media (?:hora|horita)|(?:una )?(?:hora|horita) y media)\b`,
  String.raw`\b(${number}) ?(?:h|hs|hrs?|horas?|horitas?)\b(?: (?:y|con) (?:(media)|(cuarto)|(${number})(?: ?(?:min|mins|minutos?|minutitos?))?)\b)?`,
  String.raw`\b(${number}) ?(?:min|mins|minutos?|minutitos?)\b`,
].join('|'), 'g')
/** Las duraciones que dijo, en minutos: «media hora», «1 hora y 20», «cuarenta y cinco minutos». */
export const lengthsSaid = text => [...norm(text).matchAll(spoken)].map(([, phrase, hours, half, quarter, extra, minutes]) => {
  if (phrase) return /tres/.test(phrase) ? 45 : /cuarto/.test(phrase) ? 15 : /y media/.test(phrase) ? 90 : 30
  return hours ? valueOf(hours) * 60 + (half ? 30 : quarter ? 15 : extra ? valueOf(extra) : 0) : valueOf(minutes)
})

const named = /\b(?:sesion(?:es)? de (?:foco|focus|estudio|concentracion|trabajo|lectura)|sesion(?:es)? para (?:estudiar|concentrarme|trabajar|leer)|pomodoros?|modo (?:foco|concentracion|concentrado))\b/
/** Lo que se hace concentrado. Dormir, comer, moverse de un lugar a otro o juntarse con alguien es otra cosa. */
const focused = /\b(?:estudi(?:ar|o|e|ando)|concentrar(?:me|nos)?|concentr(?:o|ado|ada)|enfocar(?:me|nos)?|enfoco|leer|leo|lectura|repasar|repaso|trabajar|trabajo|escribir|escribo|redactar|programar|programo|codear|practicar|practico|ensayar|ensayo|meditar|medito|dibujar|dibujo|pintar|disenar|editar|avanzar|avanzo|preparar|resolver|resumir|investigar|ordenar|ordeno|limpiar|limpio|hacer (?:\S+ ){0,2}?(?:tareas?|guias?|informes?|ensayos?|trabajos?|resumen|ejercicios?|deberes)|tocar (?:la |el )?(?:guitarra|piano|bajo|bateria|violin))\b/
const starts = /\b(?:voy a|me pongo a|me voy a poner a|ponerme a|me pondre a|vamos a|quiero|necesito|dejame|ayudame a|empiezo a|empezare a|empecemos|empieza|empezar|comienzo a|inicia|iniciar|arranca|arrancar|parto a|pon|ponme|ponle|dame|cuentame|toca|ahora|altiro|al tiro|de una|ya mismo)\b/
/** Para otro momento, o para dejarlo anotado: no empieza ahora. */
const later = /\b(?:manana|pasado|hoy|noche|tarde|mediodia|lunes|martes|miercoles|jueves|viernes|sabado|domingo|semana|finde|mes|dias?|siempre|todos|todas|cada|despues|luego|antes|cuando|mas rato|proxim[oa]|agenda\w*|anota\w*|reserva\w*|bloquea\w*|recuerda\w*|recordar\w*|acuerda\w*|avisa\w*|planific\w*|organiza\w*|reparte\w*|plan|tarea nueva|ayer|anoche|estuve|estudie|lei|trabaje|termine)\b/
const until = /\bhasta (?:como )?(?:a )?las? /
const onlyLength = message => { const text = norm(message); return text.length <= 40 && lengthsSaid(text).length === 1 && text.replace(spoken, '').replace(/\b(?:por|unos?|unas|como|dale|ya|si|ok|mejor|que sean|son|solo|nomas|no mas|de|foco|porfa|por favor)\b|[^a-z]/g, '') === '' }

/** «Voy a estudiar 45 minutos», «una sesión de foco», «leo media hora», «voy a trabajar hasta las 6». */
export function asksSession(message, history = []) {
  const text = norm(message), clocks = clockMentions(message).length, ends = until.test(text)
  if (named.test(text)) return !later.test(text.replace(/\bhoy\b/g, '')) && clocks <= (ends ? 1 : 0)
  if (later.test(text)) return false
  if (focused.test(text) && (ends ? clocks === 1 : clocks === 0 && lengthsSaid(text).length > 0)) return starts.test(text) || text.length <= 60 && !/[,;]| y (?!media|cuarto|\d)/.test(text)
  // Le preguntó cuánto rato y contesta solo eso.
  const [before, last] = history.slice(-2)
  return onlyLength(message) && last?.role === 'assistant' && /\?/.test(last.content) && before?.role === 'user' && !later.test(norm(before.content)) && !clockMentions(before.content).length
    && (focused.test(norm(before.content)) || named.test(norm(before.content)))
}

const steps = [['pausa', /^(?:paus|det[ei]n|par|fren|espera)/], ['sigue', /^(?:sig|segui|contin|reanud|retom|volv)/], ['termin', /^(?:termin|acab|cort|cancel|fin|cierr|cerr)/]]
const active = memories => memories.find(line => isSessionKey(String(line).split(':')[0]))

/** Lo que la app tiene que hacer: «45 | Estudiar», «pausa», «sigue», «termina» o «+10». `null`: no era esto. */
export function sessionMemory(action, { message, history = [], memories = [], now = null }) {
  if (!isSessionKey(action?.memoryKey)) return null
  const running = active(memories), value = String(action.memoryValue || '').replace(/[«»"]/g, '').trim(), memory = value => ({ key: 'sesion_foco', value, category: 'preference' })
  if (action.type === 'forget_memory') return running ? memory('termina') : null
  const more = /^\+ ?(\d{1,3})\b/.exec(value)
  if (more) return running && Number(more[1]) > 0 ? memory(`+${Math.min(Number(more[1]), LONGEST)}`) : null
  const step = /^\d/.test(value) ? null : steps.find(([, words]) => words.test(norm(value)))?.[0]
  if (step) return running ? memory(step === 'termin' ? 'termina' : step) : null
  if (!asksSession(message, history)) return null
  const [length, ...rest] = value.split('|'), chosen = Number(/\d{1,3}/.exec(length)?.[0] || 0), said = lengthsSaid(message), ends = until.test(norm(message))
  // La duración la dice ella. Sin decirla, la app usa la de siempre.
  let minutes = said.length === 1 ? said[0] : said.includes(chosen) || said.length > 1 && chosen === said.reduce((sum, item) => sum + item, 0) ? chosen : said[0] || (ends ? chosen : 0)
  if (!said.length && /\bpomodoro/.test(norm(message))) minutes = 25
  if (ends && !said.length && now) minutes = untilClock(message, now)
  if (ends && !said.length && !(minutes >= SHORTEST && minutes <= LONGEST)) return null
  const title = rest.join('|').replace(/[*_`#[\]]+/g, '').replace(/\s+/g, ' ').trim().slice(0, 80)
  const own = title && !/^(?:sesion|foco|concentr\w*|pomodoro|en que|nada|sin tema|-)\W*(?:de (?:foco|concentracion|estudio))?$/.test(norm(title)) ? title : ''
  return memory(`${minutes ? Math.min(Math.max(minutes, SHORTEST), LONGEST) : 0}${own ? ` | ${own}` : ''}`)
}
/** «Hasta las 6»: la próxima vez que el reloj marque esa hora. */
export function untilClock(message, now) {
  const [hour, minute] = now.split(':').map(Number), [clock] = clockMentions(message)
  return clock == null ? 0 : ((clock - (hour * 60 + minute)) % 720 + 720) % 720
}

/** El rato de la sesión ya queda en su agenda: la IA a veces lo anota además como evento o tarea. */
export function withoutTwin(actions) {
  const session = actions.find(action => action?.type === 'save_memory' && isSessionKey(action.memoryKey) && /^\d/.test(String(action.memoryValue || '')))
  if (!session) return actions
  const words = text => norm(text).split(/[^a-z0-9ñ]+/).filter(word => word.length > 3), mine = new Set(words(String(session.memoryValue).split('|')[1]))
  return actions.filter(action => !/^create_/.test(action?.type || '') || action.time && !focused.test(norm(action.title)) || !words(action.title).some(word => mine.has(word)))
}

const START = ' Va a concentrarse AHORA (estudiar, leer, trabajar, practicar, ordenar) por un rato, o pide una sesión de foco o un pomodoro→mode=chat_with_action con UN save_memory: memoryKey=sesion_foco y memoryValue=«MINUTOS | en qué», corto y en infinitivo si se puede («45 | Estudiar matemáticas»). Si no dijo cuánto, 0 («0 | Leer»); un pomodoro son 25; si no dijo en qué, solo los minutos; con «hasta las 6», los minutos que faltan. No preguntes nada y no lo pongas además como evento ni tarea. userConfirmationText="": Focus ya dice a qué hora termina. Lo demás que pida en el mismo mensaje va aparte, como siempre. Dormir, comer, un viaje, un deporte o una reunión no es esto.'
const RUNNING = ' Tiene una sesión de foco andando (memories sesion_foco). Si pide detenerla, seguir, terminarla o más tiempo→mode=chat_with_action con UN save_memory: memoryKey=sesion_foco y memoryValue=«pausa», «sigue», «termina» o «+10» (los minutos de más; sin decirlos, +10); userConfirmationText="". Si pregunta cuánto le queda, contéstale con lo que dice ahí. De otra cosa, contéstale como siempre.'

/** Va justo antes del mensaje, solo si viene al caso y la app sabe de sesiones. */
export const sessionNote = (message, memories = [], history = []) => (active(memories) && norm(message).length <= 200 ? RUNNING : '') + (asksSession(message, history) ? START : '')
