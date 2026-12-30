// «Hecho», «Listo, te pongo la alarma», «lo saco de tu agenda», y la IA no trajo ningún cambio: no quedó nada, y la persona se confía.
// Se piensa otra vez; si insiste, se dice con sus palabras, y con un «sí» se hace (`acceptedAsk`).
import { offsetsNow } from './alertsAsk.js'
import { daysNamed } from './dayAsked.js'
import { names, tellsDone } from './doneAsk.js'
import { stems } from './leftOut.js'
import { clockMentions } from './novaCaptureEvidence.js'
import { agrees, fitsOffer } from './yesAsk.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()

// ——— Lo que pide ———
const IT = '(?:me|te|le|les|nos)?(?:l[oa]s?)?', ITS = '(?:me|le|les|nos|(?:me|te|se)?l[oa]s?)'
const OPENS = '(?:^|[,.;:!¿?\\n(] ?|\\b(?:y|e|o|pero|entonces|ahora|tambien|mejor|porfa|porfis|por favor|porfavor|oye|hey|focus|hola|ok|okay|ya|dale|bueno|asi que|nomas|altiro|al tiro) )'
const AUX = '\\b(?:quiero|quisiera|necesito|puedes|podrias|podemos|me gustaria|hay que|habria que|ayudame a|me ayudas a|te pido|favor de|vamos a|tienes que)(?: que)? (?:(?:me|te|le|les|lo|la|los|las|nos|se) )*'
const order = stems => new RegExp(`(?:${OPENS}|${AUX})(?:${stems})(?:(?:a|e|ar|er|ir)?${IT}|as|es)\\b|\\b(?:${stems})(?:a|e)?${ITS}\\b`)
const DROPS = order('borr|elimin|cancel|quit|sac|saqu|suspend|desagend|descart'), MARKS = order('marc(?!el[oa]\\b)|marqu|complet|tach')
const CHANGES = order('muev|mov|cambi|adelant|atras|retras|posterg|postergu|pospon|pospong|reagend|reprogram|aplaz|aplac|traslad|alarg|alargu|acort|extiend|extend|renombr|corrig|corrij|correg|ajust|actualiz|actualic|edit|modific|modifiqu|repit|repet|silenci|activ|desactiv|apag|apagu|enciend|encend|prend|deshaz|deshag|deshac|restaur|recuper|copi|duplic')
const KEEPS = order('agreg|agregu|anot|apunt|agend|program|guard|anad|inclu|incluy|reserv|bloque|pon|pong|cre(?=a|e[mln])')
const A_DAY = 'hoy|manana|pasado|lunes|martes|miercoles|jueves|viernes|sabado|domingo|proxim|semana|finde|\\d|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|mediodia|media hora', A_TIME = `${A_DAY}|una\\b`, WHENEVER = `(?:${A_TIME}|otr[oa] |despues|antes|mas (?:tarde|temprano)|un rato)`
const PUTS = new RegExp(`(?:${OPENS}|${AUX})(?:pas|dej|corr)(?:(?:a|e|ar|er)${IT}|as|es)\\b(?=.*\\b(?:para|pa|al?|en|hasta|unas?)? ?(?:el |la |las |los |los? )?${WHENEVER})|\\b(?:pas|dej|corr)(?:a|e)(?:me)?l[oa]s?\\b(?=.*\\b${WHENEVER})`)
const RINGS = new RegExp(`(?:${OPENS}|${AUX}|\\bque )(?:avis|recuerd|record|acuerd|despiert|despert|suen)(?:(?:a|e|ar)?${IT}|as|es)\\b|\\b(?:avis|recuerd|record|acuerd|despiert)(?:a|e)me\\b|\\bhazme acordar\\b|\\bno me dejes olvidar\\b`)
// «No me molesta» y «no suena la alarma» no piden silencio: «no me molestes» y «que no suene», sí.
const HUSHES = /\b(?:ya )?no (?:(?:me|nos|te|lo|la|se) )*(?:avis|recuerd|record|acuerd|despiert|despert|suen|molest|mand|notifiqu)(?:e|es|en)\b|\b(?:deja|dejes|para|basta) de (?:avis|record|mand|notific|molest|sonar)[a-z]*|\bno quiero (?:que (?:me |nos )?(?:avis|recuerd|suen|despiert|mand)[a-z]*|(?:mas |ningun[a]? )?(?:avis|notific|alarm|recordat)[a-z]*)|\bsin (?:avisos?|alarmas?|notificacion(?:es)?|recordatorios?|sonido)\b|\bsilenci[ae]/
// «El yoga es a las 8», «ya no voy al yoga»: no lo pide, pero dice que lo guardado cambió.
const MOVED = '(?:cancel|suspend|mov|cambi|corr|atras|adelant|posterg|aplaz|retras|reagend|reprogram|traslad)'
const TELLS = new RegExp(['\\b(?:ya )?no (?:(?:voy|vamos|va|puedo|podemos|alcanzo|alcanzamos) (?:(?:mas|nunca mas) )?(?:a |al |ir|poder)|(?:tengo|tenemos|hay)\\b(?! (?:mas |muchas? |tantas? )?(?:ganas|animos?|tiempo|plata|ideas?|energias?|fuerzas?|sueno|hambre|como|que (?:ponerme|hacer|comer|decir|regalar|llevar|contar|cocinar|usar|tomar)|nada|claro|problemas?|apuro|miedo))|es (?:a |al |el |hoy|manana|hasta ))',
  '\\bse (?:suspendio|cancelo|corrio|atraso|adelanto|cambio|movio|paso (?:al?|para)|aplazo|postergo|pospuso|reagendo)\\b', `\\b${MOVED}(?:aron|ieron)\\b|\\bpospusieron\\b|\\b(?:l[oa]s? |me |nos )pasaron (?:al?|para)\\b`,
  `\\b(?:es|son|era|sera|empieza|comienza|parte|termina|acaba|dura) (?:recien )?(?:(?:a|hasta|desde|como a) la una\\b|(?:a |al |hasta |desde |para |como )*(?:las? |los |el )?(?:${A_DAY}))`, '\\b(?:es|sera) en (?!serio|verdad|realidad|general|fin\\b|parte|el fondo)[a-z]', '\\bdura una hora\\b'].join('|'))
/** «Cambié el yoga», «el profe canceló la clase», con su tilde: cuenta lo que pasó, y no lo pide. */
const I_DID = /(?<!\p{L})(?:(?:cambi|cancel|borr|anot|agend|pas|dej|marqu|complet|quit|elimin|saqu|adelant|atras|retras|postergu|aplac|reagend|reprogram|program|agregu|apunt|guard|avis|silenci|activ|apagu)é|moví|corrí|suspendí|puse|hice)(?!\p{L})/giu, THEY_DID = /(?<!\p{L})(?:(?:cancel|cambi|atras|adelant|retras|posterg|aplaz|reagend|reprogram|traslad)ó|movió|corrió|suspendió|pospuso)(?!\p{L})/iu
/** «Recuérdame qué tengo mañana», «ponme al día»: quiere saber, no cambiar nada. */
const WANTS_INFO = /\b(?:recuerda|avisa|acuerda|recorda)me(?: [a-z]+)? (?:a que hora|que (?:tengo|hay|tenia|habia|dia|hora|era|cosas|me |teng)|cual|cuanto|donde|como|quien|por que)|\bpon(?:me|te|nos) al (?:dia|tanto|corriente)|^(?:la |mi |tu )?agenda(?: (?:del?|para))?(?: (?:el|la|este|esta|proxim[oa]))* (?:hoy|manana|pasado manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|semana|mes|finde|fin de semana|dia|\d{1,2}(?: de [a-z]+)?)(?: (?:que viene|completa?|enter[oa]|porfa|por favor))*[ .!]*$/
const ASKS_INFO = /^(?:(?:y|oye|hola|focus|porfa|bueno|ya|ok)[ ,]+)*(?:que (?:tengo|hay|tenia|habia|me (?:toca|queda|falta)|viene|sigue|hago|hice)|cual(?:es)?|cuando|a que hora|cuant[oa]s?|donde|dime|muestra|muestrame|cuentame|resumen|resume|lista(?:me)?)\b/
/** «Anota que prefiero la mañana»: eso lo aprende, no va en la agenda. */
const ABOUT_ME = /\bque (?:(?:no )?me (?:gust|encant|molest|cuest|carg|sient)|(?:no )?(?:prefiero|soy|odio|vivo|trabajo|estudio|como|uso)\b|mi [a-z]+ (?:es|se llama|vive|trabaja)\b)/
/** «Agrega más detalle», «ponle un ejemplo»: habla de lo que está contestando. */
const ITS_ANSWER = /\b(?:mas|un poco de|algo de|otr[oa]s?|un|una) (?:detalles?|ejemplos?|ideas?|humor|contexto|color|emocion|informacion|info|datos|texto|parrafos?|lineas?|explicacion|formal|informal|corto|larg[oa])\b/
/** «¿Puedes poner alarmas?», «¿cómo te pido que me avises?»: pregunta qué sabe hacer. «¿Puedes poner una alarma a las 7?» lo pide. */
const HOW = /^(?:(?:y|oye|hola|focus|pero|entonces|porfa|una (?:pregunta|duda|consulta))[ ,:]+)*(?:como|de que (?:forma|manera)|hay (?:alguna |una )?(?:forma|manera)|que pasa si|sabes como)\b/, CAN = /\b(?:puedes|podrias|sabes|se pueden?|es posible|eres capaz)\b/
const ANYTHING = /(?<!\b(?:las?|los|mis?|tus?|sus?|es[ao]s?|est[ao]s?|tod[ao]s|una?|\d+|dos|tres|cuatro|cinco) )\b(?:cosas|alarmas|avisos|recordatorios|tareas|pendientes|eventos|actividades|citas|reuniones|notificaciones|mensajes|notas|listas)\b|\balgo\b/
const asksIfCan = (message, isNamed) => { const said = norm(message).replace(/[¿?¡!]+/g, ' ').replace(/ +/g, ' ').trim(); return /[?¿]/.test(message) && (HOW.test(said) || !isNamed && !clockMentions(message).length && CAN.test(said) && ANYTHING.test(said) && !/\b(?:hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/.test(said)) }
/** «Ya suena la alarma», «siempre me avisas tarde»: cuenta cómo le va. */
const IT_RINGS = /\b(?:ya|ahora(?: si)?|si|igual|siempre|nunca|todavia|tampoco|casi) (?:me |nos )?(?:suena|avisa|recuerda|despierta)s?\b/g
const THINGS = /\b(?:alarmas?|avisos?|notificacion(?:es)?|recordatorios?|tareas?|pendientes?|eventos?|actividad(?:es)?|citas?|reunion(?:es)?|clases?|agenda|calendario|temporizador|timer|cronometro|horario|hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|mediodia|minutos?|media hora|una hora)\b/
const OFFERS = /¿[^¿?]*\b(?:muev[ao]|mover|cambi[oe]|cambiar|pas[oe]|pasar|dej[oe]|dejar|borr[oe]|borrar|elimin[oe]|eliminar|cancel[oe]|cancelar|quit[oe]|quitar|sac[oa]|saque|sacar|pong[oa]|poner|agreg(?:o|ue|ar)|anot[oe]|anotar|apunt[oe]|agend[oe]|agendar|program[oe]|programar|guard[oe]|guardar|mar(?:co|que|car)|complet[oe]|silenci[oe]|activ[oe]|desactiv[oe]|apag(?:o|ue)|atras[oe]|adelant[oe]|posterg(?:o|ue)|reagend[oe]|repit[oa]|hag[oa]|hacer|avis[oe]|recuerd[oe]|despiert[oe])(?:te|me)?(?:l[oa]s?)?\b[^¿?]*\?$/

// ——— Lo que contesta ———
const DID = '(?:movid|cambiad|borrad|eliminad|cancelad|quitad|sacad|puest|activad|desactivad|silenciad|apagad|marcad|completad|tachad|agendad|anotad|apuntad|agregad|programad|guardad|actualizad|renombrad|corregid|ajustad|reagendad|reprogramad|postergad|deshech|hech|resuelt)[oa]s?'
const YES1 = `(?:list[oa]|claro(?: que si)?|perfecto|dale|ok|okay|ya|bueno|genial|excelente|entendido|entiendo|de acuerdo|por supuesto|obvio|si|vale|bien|muy bien|super|buenisimo|recibido|con gusto|seguro|(?:atrasad|adelantad)[oa]s?|${DID})`
const ONLY_DONE = new RegExp(`^[^a-z0-9]*(?:(?:list[oa]|${DID})\\b[^a-z0-9]*)+$`), ONLY_YES = new RegExp(`^[^a-z0-9]*(?:${YES1}\\b[^a-z0-9]*)+$`), STARTS_YES = new RegExp(`^[^a-z0-9]*${YES1}\\b`), DONE1 = new RegExp(`^[^a-z0-9]*(?:(?:perfecto|dale|ok|ya|bueno|genial|si|claro|entendido)[^a-z0-9]+)*(?:list[oa]|${DID})\\b`)
const I_DO = '(?:muevo|cambio|paso|corro|adelanto|atraso|retraso|postergo|pospongo|reagendo|reprogramo|aplazo|borro|elimino|cancelo|quito|saco|pongo|marco|completo|tacho|silencio|apago|activo|desactivo|enciendo|renombro|corrijo|ajusto|actualizo|edito|modifico|agrego|anoto|agendo|programo|guardo|apunto|repito|deshago|hago|hice|deshice|puse|deje|despierto)'
const CLAIMS = new RegExp([`\\b(?:lo|la|los|las|le|les|te|te l[oa]s?|se l[oa]s?) ${I_DO}\\b`, `(?:^|[.,;:!] |\\bya )${I_DO} (?:el|la|los|las|tu|tus|«|"|una?|esa?|ese|eso)`, '\\bl[oa]s? dejo\\b', '\\bte dejo (?:el aviso|la alarma|todo|list[oa]|anotad|agendad|programad|sin|con aviso|con alarma|para|a las?)\\b',
  `\\b(?<!\\b(?:te|nos) (?=quedan? (?:en|el|hoy|manana|con|de|desde)))qued(?:o|a|aron|an|ara|aran) (?:para|a las?|en|el|hoy|manana|sin|con|de|desde|asi|${DID}|list[oa]s?)\\b`, `\\b(?:esta|estan|quedo|ya) ${DID}\\b`, `^(?:[a-z0-9«»"]+ ){1,6}${DID}\\b`, `\\b(?:alarma|aviso|recordatorio|tarea|evento|actividad|temporizador)s? ${DID}\\b`,
  '\\bno (?:te )?(?:avis(?:o|are)|recuerdo|recordare|molesto|molestare|despierto|despertare)\\b', '\\bno (?:te |me )?(?:va a |vuelve a )?(?:sonar|suena|sonara|avisa|avisar|avisara)\\b', '\\bdejo de (?:avisar|recordar|mandar|molestar)te\\b', '\\bsin (?:avisos?|alarma|notificaciones)\\b',
  '\\bte (?:despierto|despertare)\\b', '\\b(?:en|a|para) [^.,;:!?]{1,24} te (?:aviso|recuerdo)\\b', '\\b(?:ahora|desde ahora) (?:se llama|es|dura|se repite|tiene|suena|avisa)\\b', '\\bse (?:repite|repetira|llama)\\b',
  '\\b(?:mover|cambiar|borrar|quitar|pondr|dejar|agregar|anotar|agendar|marcar|eliminar|cancelar|pasar|silenciar|programar|guardar|crear|har)e\\b', '\\b(?:voy a|procedo a) (?:mover|cambiar|borrar|quitar|poner|dejar|agregar|anotar|agendar|marcar|eliminar|cancelar|pasar|silenciar|programar|guardar|crear|hacer)(?:te)?(?:l[oa]s?)?\\b'].join('|'))
/** Dice por qué no, que ya estaba así, o qué falta: eso es verdad, y no se toca. */
const WHY_NOT = new RegExp(`\\bno (?:(?:lo|la|los|las|te|me|se|le) )*(?:puedo|pude|podria|encuentro|encontre|tengo|tienes|hay|habia|veo|esta|estan|estaba|aparece|existe|alcanzo|alcance|manejo|logro|logre|puede|es posible|llego|cambie|borre|movi|hice|conozco|quedo|cambio|toco|borro|muevo)\\b|\\bya (?:esta|estan|estaba|estaban|es|era|tiene|tienes|tenia|avisa|suena|lo tienes|la tienes|lo tenias)\\b(?! (?:todo |tod[oa]s )?(?:list|${DID}))(?=[^.!]*[a-z0-9])|\\b(?:sigue[ns]?|dime|dame|cuentame|indicame|necesito|falta|cual|ajustes|toca|abre|entra|puedes|podrias|todavia|aun|igual|como estaba|sin cambios|como antes)\\b|\\bsi (?:quieres|prefieres|necesitas|te sirve|me dices)\\b|\\bcuando me\\b`)
const MORE = /¿[^¿?]*\b(?:algo|otra cosa|que|en que) mas\b[^¿?]*\?|¿(?:algo mas|otra cosa)\?/g

const clocksOf = (item, alerts, ends = false) => {
  const at = value => { const [, hour, minute, half] = String(value || '').match(/(\d{1,2}):(\d{2})\s*([AP]M)?/i) || []; return hour ? Number(hour) % 12 * 60 + Number(minute) : null }, start = at(item.time || item.startTime)
  return new Set([start, ends ? at(item.endTime) : null, ...(start === null || !alerts || !item.title ? [] : offsetsNow(item, alerts).map(offset => ((start - offset) % 720 + 720) % 720))].filter(value => value !== null))
}

const nameOf = item => String(item.title || item.label || '').normalize('NFC')
const KIND = /^(?:lo|la|el|hora|cita|reunion|clase|sesion|junta|actividad|evento|tarea|pendiente|compromiso|aviso|alarma|recordatorio|nombre|nota|dia|cuenta|boleta)s?$/
/** De qué habla, aunque lo nombre a medias: «la cena» es «Cena con Pía», y «la fiesta de Pía» no. */
export function spokenOf(message, items) {
  const whole = items.filter(item => names(nameOf(item), message) > 0); if (whole.length) return whole
  const said = norm(message).split(/[^a-z0-9ñ]+/).filter(Boolean), isIts = (title, word) => word.length > 2 && title.some(stem => word.startsWith(stem) || stem.startsWith(word) && word.length > 3)
  const shared = items.map(item => {
    const title = stems(nameOf(item)), at = said.findIndex(word => stems(word).length > 0 && isIts(title, word)); if (at < 0) return [item, 0]
    // «La fiesta de Pía», «la cena de la empresa»: el nombre que va al lado es de otra cosa.
    const back = said.slice(0, at), link = /^(?:de|del|con)$/.test(back.at(-1)) ? back.at(-2) : /^(?:la|el|las|los|mi)$/.test(back.at(-1)) && /^(?:de|con)$/.test(back.at(-2)) ? back.at(-3) : null, next = said.slice(at + 1), other = /^(?:de|con)$/.test(next[0]) ? next.slice(1).find(word => !/^(?:la|el|las|los|mi|mis|una?)$/.test(word)) : next[0] === 'del' ? next[1] : null
    return [item, link && !KIND.test(link) && !isIts(title, link) || other && stems(other).length > 0 && !isIts(title, other) ? 0 : said.filter(word => stems(word).length > 0 && isIts(title, word)).length]
  }), most = Math.max(0, ...shared.map(([, count]) => count))
  return most ? shared.filter(([, count]) => count === most).map(([item]) => item) : []
}
/** «Ya pagué la luz», y la tarea es «Pagar la cuenta de la luz». */
export const didIt = (message, item) => tellsDone(message, nameOf(item)) && (names(nameOf(item), message) > 0 || (norm(nameOf(item)).match(/^[a-z]{4,}(?=(?:ar|er|ir)\b)/) || norm(nameOf(item)).match(/^[a-z]{3}(?=(?:ar|er|ir)\b)/) || []).some(verb => new RegExp(`\\b${verb.replace(/[cgz]$/, last => ({ c: '(?:c|qu)', g: 'gu?', z: '[zc]' })[last])}(?:e|i|o|amos|imos)\\b`).test(norm(message))) && spokenOf(message, [item]).length > 0)

// ——— Lo que entrega escrito ———
const TEXTS = '(?:mensajes?|correos?|mails?|emails?|textos?|parrafos?|frases?|lineas?|oracion(?:es)?|saludos?|despedidas?|emojis?|comillas|negritas?|discursos?|cartas?|borrador(?:es)?|version(?:es)?|poemas?|cancion(?:es)?|invitacion(?:es)?|publicacion(?:es)?)'
/** «Escribe un mensaje», «tradúcelo», «quita la última frase»: habla de un texto, y no de su agenda. «Recuérdame mandar un correo» no. */
const WRITES = new RegExp(`(?:${OPENS}|${AUX})(?:(?:re)?escrib|redact|traduc|traduzc|resum|reformul)(?:e|a|ir|ar|as|es)?(?:me)?(?:l[oa]s?|les?)?\\b|\\b(?:pon|pas|dej|hag|haz|escrib|traduc|dime|di)[a-z]* (?:[a-z]+ ){0,3}?(?:en|al?) (?:ingles|espanol|portugues|frances|italiano|aleman|limpio)\\b|(?:${OPENS}|${AUX})(?:cambi|edit|corrig|corrij|acort|alarg|mejor|quit|sac|borr|elimin|agreg|pon|mov|muev|dej|hag|haz|dam|pas|ajust|modific|actualiz|revis|marc|sum|anad)[a-z]* (?:[a-z]+ ){0,3}?${TEXTS}\\b`)
const LISTED = /\b(?:tareas?|agenda|calendario|recordatorios?|pendientes?|avisos?|alarmas?)\b/
const PLAIN = /^(?:que|los|las|por|para|con|una|uno|del|listo|lista|claro|este|esta|eso|asi|ahi|mas|pero|como|muy|sin|hoy|manana|tarde|noche|lunes|martes|miercoles|jueves|viernes|sabado|domingo|\d+)$/
const wordsOf = text => (norm(text).match(/[a-z0-9ñ]{3,}/g) || []).filter(word => !PLAIN.test(word))
/** «Listo: «Ana, llego en 15 minutos»»: lo que pidió era un texto, y ahí está. El nombre de una actividad, o lo mismo que ella dijo, no lo es. */
export function givesText(reply, message, items = [], history = []) {
  const said = norm(message), own = new Set(wordsOf(message)), named = new Set(items.flatMap(item => wordsOf(nameOf(item)))), last = history.at?.(-1)?.role === 'assistant' ? String(history.at(-1).content) : ''
  const writes = text => WRITES.test(text) && !LISTED.test(text) && !(text.match(new RegExp(`\\b${TEXTS}\\b`, 'g')) || []).some(word => named.has(word)), fresh = text => wordsOf(text).filter(word => !own.has(word) && !named.has(word))
  if (writes(said) && wordsOf(reply).length > 0) return true
  if ([...String(reply).matchAll(/[«“"]([^»”"]{8,})[»”"]/g)].some(([, text]) => fresh(text).length >= Math.max(2, wordsOf(text).length * .4))) return true
  // «Acórtalo», «agrega que llego a las 5»: sigue hablando del texto que se escribió recién.
  const before = new Set(wordsOf(last)); if (last && fresh(reply).filter(word => before.has(word)).length >= 3) return true
  return history.slice(-4).some(turn => turn?.role === 'user' && writes(norm(turn.content))) && wordsOf(reply).length >= 3 && !LISTED.test(said) && !items.some(item => names(nameOf(item), message) > 0)
}

/** Qué pide cambiar de lo suyo: `order`, `tells` (cuenta que algo cambió), `yes` (acepta lo que Focus ofreció) o null. */
export function asksChange(message, { events = [], tasks = [], history = [] } = {}) {
  // «Cambié de dentista»: eso no mueve el del jueves.
  const text = String(message || '').normalize('NFC').replace(/(?<!\p{L})cambi(?:é|e|ó|o|amos|aron) de (?!hora|d[ií]a|fecha|lugar|horario|sala)\p{L}+/giu, ' '), said = norm(text.replace(I_DID, ' ')).replace(IT_RINGS, ' '), last = history.at?.(-1)
  if (last?.role === 'assistant' && agrees(message) && fitsOffer(message, String(last.content).match(/Me faltó esto: «([^»]+)»|¿[^¿?]*\?\s*$/)?.[0] || '')) return OFFERS.test(norm(last.content)) ? 'yes' : null
  if (!said || WANTS_INFO.test(said) || ITS_ANSWER.test(said)) return null
  const items = [...events, ...tasks].filter(Boolean), isNamed = spokenOf(message, items).length > 0
  if (asksIfCan(text, isNamed)) return null
  const isAbout = isNamed || THINGS.test(said) || clockMentions(message).length > 0 || history.slice(-4).some(turn => items.some(item => names(item.title || item.label, turn?.content) > 0))
  if (KEEPS.test(said) && !ABOUT_ME.test(said) && (isAbout || /\b(?:anot|agreg|apunt|agend)/.test(said)) || isAbout && [DROPS, MARKS, CHANGES, PUTS, HUSHES].some(asks => asks.test(said)) || /\b(?:deshaz|deshacer|deshace|revierte)/.test(said) || RINGS.test(said) && !ABOUT_ME.test(said)) return 'order'
  return !/[?¿]/.test(said) && (isNamed && (TELLS.test(said) || THEY_DID.test(text) || text.search(I_DID) >= 0) || items.some(item => !item.done && !item.completed && didIt(message, item))) ? 'tells' : null
}

const WHAT = new RegExp(`\\b(?:${A_TIME}|nombre|titulo|llam[ae]|lugar|notas?\\b|detalle|prioridad|repit|repet|cada |todos|todas|alarma|avis|notific|minuto|dura)`)
/** ¿Dice qué hacer con eso? «Mueve el yoga a las 8» sí; «cambia el yoga» o «déjalo para después» no, y hay que preguntarlo. */
export const saysWhat = message => {
  // «El yoga de los lunes», «la reunión de las 5»: eso dice cuál, y no a cuándo se cambia.
  const said = norm(message), rest = said.replace(new RegExp(`\\bde(?:l| la| las| los)? (?:${A_TIME})(?::\\d\\d)?[a-z]*`, 'g'), ' ')
  return WHAT.test(rest) || clockMentions(rest).length > 0 || [DROPS, MARKS, HUSHES, RINGS, TELLS].some(asks => asks.test(said))
}
/** «Me cancelaron la cena», «no puedo ir al dentista»: ya no va. Con otra hora o día («mejor el jueves»), lo que quiere es moverlo. */
export const isOff = message => { const said = norm(message); return /\b(?:cancel|suspend)(?:aron|ieron|io|o|e|i)\b|\b(?:borr|elimin|quit|saqu)e\b|\bno (?:voy|vamos|va|puedo|podemos|alcanzo|alcanzamos|tengo|tenemos|hay)\b/.test(said) && !/\b(?:mejor|para (?:el|la|manana|las?)|sino|otro dia|despues)\b/.test(said) && !clockMentions(message).length }
/** «Adelantaron el yoga», «se atrasó la cena»: lo movieron, y no dijo para cuándo. */
export const isMoved = message => { const text = String(message || '').normalize('NFC'), said = norm(text); return !clockMentions(text).length && !new RegExp(`\\b(?:${A_TIME})`).test(said) && (new RegExp(`\\b(?!cancel|suspend)${MOVED}(?:aron|ieron)\\b|\\bpospusieron\\b|\\bse (?:corrio|atraso|adelanto|cambio|movio|aplazo|postergo|pospuso|reagendo)\\b`).test(said) || THEY_DID.test(text) || /(?<!\p{L})(?:(?:cambi|adelant|atras|retras|postergu|aplac|reagend|reprogram)é|moví|corrí)(?!\p{L})/iu.test(text)) }
/** «¿Qué tengo hoy?», «agenda de hoy»: pregunta por lo que hay y no pide nada más. */
export const wantsInfo = message => { const said = norm(message).replace(/[¿?¡!]/g, ' ').replace(/ +/g, ' ').trim(); return (WANTS_INFO.test(said) || ASKS_INFO.test(said)) && ![KEEPS, DROPS, MARKS, CHANGES, HUSHES].some(asks => asks.test(said.replace(/^(?:agenda|recuerdame|ponme)\b/, ' '))) }
/** Borrar o marcar algo que sigue ahí: no puede estar «ya así». */
export const neverSo = message => { const said = norm(message); return DROPS.test(said) || MARKS.test(said) }

/** ¿Contesta como si lo hubiera hecho, sin haber traído ningún cambio? Lo que ya es así, o explica por qué no, es verdad. */
export function onlySaid(reply, message, context = {}) {
  const { events = [], tasks = [], alerts = null, today = '' } = context, told = norm(reply).replace(/\b(?:no hay|sin) problemas?\b/g, 'ok').replace(/\bbien hech[oa]s?\b/g, 'bien').replace(MORE, ' ')
  const asks = /[?¿]/.test(told), plain = told.replace(/¿[^¿?]*\?|[^.!?¿]*\?/g, ' ').trim()
  if (!plain || WHY_NOT.test(plain)) return false
  if (givesText(reply, message, [...events, ...tasks].filter(Boolean), context.history || [])) return false
  const isYes = !asks && (ONLY_YES.test(plain) || STARTS_YES.test(plain) && plain.length <= 90), claims = CLAIMS.test(plain) || !asks && DONE1.test(plain) && plain.length <= 90
  if (!isYes && !claims) return false
  // «Borra el pilates» → «Hecho.», y no hay ninguno: tampoco se hizo.
  // «Me cancelaron todo» → «Lo saco de tu agenda»: tampoco.
  const wants = asksChange(message, context) || (claims && orders(message) ? 'order' : claims && !/[?¿]/.test(message) && (isOff(message) || isMoved(message)) ? 'tells' : null)
  if (!wants || wants === 'tells' && !claims && !ONLY_YES.test(plain)) return false
  const said = norm(message), clocks = clockMentions(reply).map(clock => clock % 720)
  const all = [...events, ...tasks].filter(Boolean); let near = [...new Set([...spokenOf(message, all), ...all.filter(item => names(nameOf(item), reply) > 0)])]
  // «Quedó a las 19:00», y es a esa hora; «no te aviso», y no avisaba; «lleva alarma», y la tenía. «Déjala todos los días a las 9», y ya es así.
  if (HUSHES.test(said)) return alerts?.on !== false && !(alerts && near.length && near.every(item => item.title && !offsetsNow(item, alerts).length))
  if (MARKS.test(said)) return !near.some(item => item.done || item.completed)
  if (DROPS.test(said)) return true
  if (/\b(?:pon|pong|agreg|activ|program|quiero|con|crea)[a-z]*(?: (?:una|la|el))? alarma|\bdespiert/.test(said) && events.some(event => event?.alarm && event.date >= today && (near.includes(event) && !clockMentions(message).length || clocks.length > 0 && clocks.every(clock => clocksOf(event, alerts).has(clock))))) return false
  // La hora que pidió se mira contra la de inicio, o la de término si habló de eso: el yoga termina a las 8 y no es a las 8.
  const ends = /\b(?:hasta|termin|acab|dura)/.test(`${said} ${told}`)
  if (!clocks.length && !ends) near = near.map(item => ({ time: item.time || item.startTime, date: item.date }))
  const asked = clocks.length ? clocks : /\b(?:hoy|manana|pasado|(?<!todos los |los )(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))\b/.test(said) ? [] : clockMentions(message).map(clock => clock % 720)
  // «Mueve el yoga para mañana» → «Queda mañana a las 19:00»: a esa hora es, pero hoy.
  const days = daysNamed(message, context.history || [], today), fits = item => asked.every(clock => clocksOf(item, alerts, ends).has(clock))
  return !(asked.length > 0 && (days.length ? days.every(day => near.some(item => item.date === day && fits(item))) : near.some(fits)))
}
/** «No», «déjalo así», «da lo mismo», a lo que Focus preguntó: no hay nada que hacer. */
export const leavesIt = (message, history = []) => { const last = history.at?.(-1); return last?.role === 'assistant' && /\?\s*$/.test(String(last.content || '')) && /^(?:(?:no|nop|nada|ya|dale|bueno|ok|okay|mejor|ah|sabes que|gracias)[ ,.!]+)*(?:no|nop|nada|dej(?:a|e|emos)l[oa]s?|olvidal[oa]|olvidemosl[oa]|no importa|da (?:lo mismo|igual)|asi (?:nomas|esta bien|queda)|no te preocupes|no hace falta|no es necesario)(?:[ ,]+(?:asi|nomas|ahi|igual|tal cual|como (?:esta|estaba)|entonces|gracias|por ahora|no mas|porfa))*[ .!]*$/.test(norm(message)) && !(agrees(message) && fitsOffer(message, String(last.content).match(/¿[^¿?]*\?\s*$/)?.[0] || '')) }
/** «Hecho.», y nada más. */
export const doneOnly = reply => ONLY_DONE.test(norm(reply))
/** Pide borrar, marcar o cambiar algo, aunque no se sepa qué. */
export const orders = message => { const text = String(message || '').normalize('NFC'), said = norm(text.replace(I_DID, ' ')); return said.split(' ').length > 1 && !/[?¿]|\b(?:tema|tono|idioma|estilo|respuestas?|conversacion|manera de|forma de)\b/.test(said) && [DROPS, MARKS, CHANGES].some(asks => asks.test(said)) && !asksIfCan(text, false) }
/** Lo que contesta aparte de decir que ya está. */
export const besidesDone = text => (String(text || '').match(/[^.!?\n]+(?:[.!?]+|\n|$)\s*/g) || []).filter(part => { const said = norm(part); return WHY_NOT.test(said) || !(ONLY_YES.test(said) || DONE1.test(said) && said.length <= 90 || CLAIMS.test(said)) }).join('').trim()
