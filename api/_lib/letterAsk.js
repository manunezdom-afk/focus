// «Avísale a Paula que mañana no puedo ir», «Escríbeme un saludo para Ana»: Focus escribe el mensaje y la app lo deja a un toque de
// mandarse por WhatsApp (pedido del dueño, 31-12-2026). Antes la IA preguntaba si lo redactaba, o contestaba «no puedo enviar
// mensajes». Solo si la app dice que sabe mostrarlo (`letters`).
import { acceptedOffer } from './offerAsk.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()

const START = '^\\W*(?:(?:oye|hola|focus|por favor|porfa(?:vor)?|ya|bueno|ok)\\W+)*(?:(?:me )?(?:puedes|podrias|ayudame a|ayudas a|quiero|necesito)\\s+)?'
const VERB = '(?:escrib[ei](?:r)?|avis[ae]r?|di(?:g|c)?(?:a|i)?(?:r)?|cuent[ae]|contar|pregunt[ae]r?|respond[ei]r?|contest[ae]r?|mand[ae]r?|envi[ae]r?|recuerd[ae]|recordar|pid[ei]|pedir|confirm[ae]r?|agradec[ei]r?|explic[ae]r?|invit[ae]r?|felicit[ae]r?|coment[ae]r?)'
/** Para quién: «a Paula», «al dentista», «a mi mamá», «a la abuela». */
const WHO = "((?:a la|a el|a mi|a mis|a los|a las|al|a|para el|para la|para mi|para mis|para) (?:[\\p{L}'.-]+)(?: (?:de(?: la| el| mi)?|del) [\\p{L}'.-]+| [\\p{L}'.-]+){0,2}?)"
const THING = '(?:un|una|el|la|unas|unos|algun)?\\s*(?:mensaj\\w+|whats ?app|wsp|texto|saludo\\w*|invitacion\\w*|felicitacion\\w*|disculpa\\w*|respuesta|agradecimiento|recordatorio|palabras|correo|mail|email)'

const ORDERS = [
  // «Avísale a Paula que mañana no puedo ir», «Pregúntale a Ana si viene».
  new RegExp(`${START}${VERB}(?:le|les|selo|sela)? ${WHO}(?:,? (?:que|si|para que|por que|cuando|donde|como|cuanto|cual|a que|de que)\\b|:)`, 'u'),
  // «Mándale un WhatsApp a Diego diciendo que llego tarde», «Mándale a Ana un saludo de cumpleaños».
  new RegExp(`${START}(?:mand[ae]r?|envi[ae]r?|escrib[ei]r?|redact[ae]r?|dej[ae]r?|haz|hacer|prepar[ae]r?)(?:le|les|me|nos)? ${THING}(?: (?:de|por|muy|bien|corto|breve|formal|bonito|lindo|simple|amable|carinoso|gracioso|cumpleanos|gracias|disculpa|agradecimiento|animo|ano nuevo|feliz|navidad)){0,4} ${WHO}(?=$|[\\s,.:;?!])`, 'u'),
  new RegExp(`${START}(?:mand[ae]r?|envi[ae]r?|escrib[ei]r?)(?:le|les)? ${WHO} ${THING}`, 'u'),
  // «¿Cómo le digo a mi jefe que no puedo ir?», «¿qué le respondo a Ana?».
  new RegExp(`^\\W*(?:como|que) (?:le|les) (?:digo|escribo|respondo|contesto|explico|pido|aviso|pongo|mando) ${WHO}(?=$|[\\s,.:;?!])`, 'u'),
]
/** Mandarlo otro día no se puede: eso queda anotado. «Avísale mañana a Ana que…», «recuérdame avisarle a Ana». */
const LATER = /^\W*(?:recuerdame|recordarme|acuerdame|anota|agenda|avisame|apunta|crea)\b|\b(?:agenda|anota|recuerdame|recordarme)\b/
const WHEN = /\b(?:manana|pasado manana|hoy|esta (?:tarde|noche)|el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)|a las? \d|en (?:una|dos|tres|\d+) (?:hora|minuto)|cuando)\b/
/** «Más corto», «más formal», «otra versión»: sobre el que acaba de escribir. */
const CHANGES = /^\W*(?:(?:hazlo|ponlo|dejalo|escribelo|que sea|un poco|pero|y|mejor)\s+)*(?:(?:mas|menos) (?:cort|larg|brev|formal|informal|carinos|cercan|simple|direct|amabl|gracios|ser)\w*|otr[ao](?: (?:version|opcion|forma))?|en ingles|tradu\w+|sin (?:emoji|tilde|signo)\w*|(?:agreg|pon|sum|quit|sac|cambi)\w+le?\b.*)/
const NOBODY = /^(?:a|al|para)(?: (?:la|el|los|las|mi|mis))? (?:reunion|clase|prueba|dentista a|semana|dia|agenda|calendario|lista|proxima|proximo|hoy|manana|que|si|las? \d)\b/

/** «a mi mamá» → «mi mamá»; «al dentista» → «el dentista». Con las palabras de la persona, tildes incluidas. */
function person(raw, message) {
  const at = norm(message).indexOf(raw), plain = [...String(message || '').replace(/\s+/g, ' ').trim()]
  // Sin tildes el largo es el mismo; si no calza, sirven las palabras sin ellas.
  const same = plain.length === norm(message).length && at >= 0
  // «la mamá de Leo», «Juan Pérez»: lo que sigue al nombre también es el nombre. «Para Ana de cumpleaños» no.
  const more = same ? /^(?: (?:de(?: la| el| mi)?|del) (?!cumplea|parte|a[nñ]o|navidad|gracias|disculpa|agradec|despedida|que\b)[\p{L}'-]+| \p{Lu}[\p{L}'-]*){0,2}/u.exec(plain.slice(at + raw.length).join(''))?.[0] ?? '' : ''
  const own = same ? plain.slice(at, at + raw.length).join('') + more : raw
  return own.replace(/^al\s+/i, 'el ').replace(/^(?:a|para)\s+/i, '').replace(/[\s,.:;]+$/, '').trim() || null
}

/** `{ to }` si pide un mensaje para alguien. `to: null`: lo pide y no dice para quién. */
export function letterAsk(message, body = {}) {
  if (body.letters !== true || body.pendingProposal || body.pendingReview) return null
  const text = norm(message)
  if (!text || text.length > 600 || LATER.test(text)) return null
  if (body.lastLetter !== undefined && body.lastLetter !== null && text.length <= 80 && CHANGES.test(text)) return { to: body.lastLetter || null, again: true }
  for (const order of ORDERS) {
    const found = order.exec(text)
    if (!found || NOBODY.test(found[1])) continue
    // El cuándo entre el verbo y el recado es para mandarlo después; dentro del recado es parte de lo que dice.
    if (WHEN.test(found[0].slice(0, found.index + found[0].length).replace(found[1], ' '))) return null
    return { to: person(found[1].replace(/^(a|al|para) /, '$1 '), message) }
  }
  const offer = acceptedOffer(message, body.history || [])
  return offer && !offer.searches && /\b(?:mensaj|salud[oa]|redact|invitaci|felicit|respuesta|whatsapp)\w*/.test(norm(offer.asked)) ? { to: null, offered: true } : null
}

/** Va justo antes del mensaje. */
export function letterNote(ask) {
  if (!ask) return ''
  if (ask.offered) return ' En userConfirmationText va SOLO el texto del mensaje: la app lo muestra con un botón para mandarlo.'
  const who = ask.to ? ` para ${ask.to}` : ''
  return ` Quiere un mensaje${who}, listo para mandarlo${ask.again ? ': cambia el que acabas de escribir como te pide' : ''}: mode=chat_only y en userConfirmationText va SOLO el texto del mensaje, como lo escribiría ella (en primera persona, breve, natural, con los datos que dio y sin inventar motivos ni horas). Saluda por el nombre si es alguien cercano. Sin comillas, sin «puedes escribirle», sin preguntarle nada, sin consejos y sin guardar nada: la app lo muestra con un botón para mandarlo por WhatsApp.`
}

/** Lo que se manda: el texto entre comillas si la IA igual lo puso así; si no, la respuesta entera. */
export function letterOf(ask, body) {
  if (!ask || body?.mode !== 'chat_only' || body.actions?.length || body.proposed_actions?.length) return null
  const reply = String(body.reply || '').trim(), quoted = [...reply.matchAll(/[«“"]([^«»“”"]{12,})[»”"]/g)].map(match => match[1].trim()).sort((a, b) => b.length - a.length)[0]
  const text = quoted || reply
  if (text.length < 8 || text.length > 1500 || !quoted && /^(?:no puedo|lo siento|claro[,.]? (?:aqui|puedes)|puedes (?:decir|escribir))/.test(norm(text))) return null
  return { to: ask.to, text }
}
