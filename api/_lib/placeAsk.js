// Un aviso por lugar: «cuando llegue a la casa, recuérdame sacar la ropa». Avisa el iPhone al llegar o al salir
// (PlaceAlert.swift). Aquí solo se entiende qué, dónde y cuándo: dónde queda ese lugar no sale del iPhone.
// Viaja con la clave «aviso_lugar»: «llegar | casa | Sacar la ropa». Con hora, sigue siendo un recordatorio.
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
export const isPlaceKey = key => /^avisos?[_ ](?:de[_ ]|por[_ ])?lugar(?:es)?\b|^avisos?_lugar/.test(norm(key))

const moments = String.raw`(?:cuando|apenas|en cuanto|una vez que|cada vez que|siempre que|al tiro que|altiro que|luego que|despues (?:de )?que|antes de que|la proxima vez que|el dia que)`
const who = String.raw`(?:(?:yo|ya|nosotros|ahora|recien|por fin) )*`
// Llega ella: «cuando llegue a la casa», «cuando llegue recuérdame…». «Cuando llegue el pedido» o «mi mamá» es otra cosa.
const arriving = new RegExp([
  String.raw`\b${moments} ${who}(?:llegue|llego|lleguemos|vuelva|vuelvo|volvamos|regrese|regreso|entre|pase|paso|pasemos|vaya|voy|este|estoy|estemos|ande|ando)(?: (?:de vuelta|de nuevo|otra vez|cerca))?(?: (?:a|al|en|por|de|del|donde|para)\b|(?= *[,.;:]| *$| (?:que|(?:me )?(?:recuerd|avis|acuerd|record|tengo que|quiero|necesito))))`,
  String.raw`\b(?:al|antes de|despues de) (?:llegar|volver|regresar|entrar|pasar|estar)(?: (?:de vuelta|de nuevo|otra vez|cerca))?(?: (?:a|al|en|por|de|del|donde)\b|(?= *[,.;:]| *$| (?:me )?(?:recuerd|avis|acuerd|record|tengo que)))`,
  String.raw`\b(?:llegando|volviendo|entrando|pasando|estando) (?:a|al|en|por|de|del)\b`,
].join('|'))
const leaving = new RegExp([
  String.raw`\b${moments} ${who}(?:(?:me )?(?:salga|salgo|salgamos|vaya|voy|retire)|deje|dejo)(?: (?:de|del)\b|(?= *[,.;:]| *$| (?:que|(?:me )?(?:recuerd|avis|acuerd|record|tengo que|quiero|necesito))))`,
  String.raw`\b(?:al|antes de|despues de) (?:salir|irme|retirarme)(?: (?:de|del)\b|(?= *[,.;:]| *$| (?:me )?(?:recuerd|avis|acuerd|record|tengo que)))`,
  String.raw`\bsaliendo (?:de|del)\b`,
].join('|'))
/** Salir de vacaciones o de una reunión, volver de un viaje, estar listo: un momento, no un lugar. */
const moment = /\b(?:de|del|en|a|al) (?:la |el |una? |mis? |las |los )?(?:vacaciones|viaje|reunion|junta|prueba|examen|clases?|turno|llamada|partido|ducha|bano|cama|dieta|novia|novio|pololo|polola|acuerdo|efectivo|linea|vivo|serio|tiempo|punto|final|fin|mes|ano|navidad|verano|invierno|\d+)\b/
const wants = /\b(?:recuerd|recorda|acuerd|acorda|avis|dime|dile|que no se me olvide|no se me vaya a olvidar|no olvid|tengo que|hay que|debo|necesito|quiero|ponme|pon|anota)/

const said = text => { const plain = norm(text); return { arrives: arriving.test(plain), leaves: leaving.test(plain), plain } }

/** «Cuando llegue a la casa, recuérdame sacar la ropa», «avísame al salir de la pega», «al volver a casa tengo que regar». */
export function asksPlace(message, history = []) {
  const { arrives, leaves, plain } = said(message)
  if (arrives || leaves) {
    const found = (arriving.exec(plain) || leaving.exec(plain)), rest = plain.slice(found.index)
    return !moment.test(rest.slice(0, found[0].length + 24).replace(/\bclases? de\b/g, '')) && (wants.test(plain) || plain.length <= 90)
  }
  // Le preguntó en qué lugar, o qué recordarle, y contesta solo eso.
  const [before, last] = history.slice(-2)
  return plain.length <= 80 && last?.role === 'assistant' && /\?/.test(last.content) && before?.role === 'user' && asksPlace(before.content)
}

const articles = /^(?:(?:a|en|de|del|al|por|hacia|desde) )?(?:(?:la|el|lo|los|las|mi|mis|su|sus|tu|tus|una?|donde) )*/i
/** Lo que la app tiene que hacer: «llegar | casa | Sacar la ropa», con «siempre» delante si es cada vez. `null`: no era esto. */
export function placeMemory(action, { message, history = [] }) {
  if (action?.type !== 'save_memory' || !isPlaceKey(action.memoryKey) || !asksPlace(message, history)) return null
  const parts = String(action.memoryValue || '').split('|').map(part => part.replace(/[«»"*_`#[\]]+/g, '').replace(/\s+/g, ' ').trim())
  if (parts.length < 3) return null
  const [when, where, ...rest] = parts, title = rest.join(' ').replace(/[.\s]+$/, '').slice(0, 120)
  const place = where.replace(articles, '').replace(/[.\s]+$/, '').slice(0, 60)
  if (!title || !place) return null
  const own = said(message), before = said(history.at(-2)?.content), { arrives, leaves } = own.arrives || own.leaves ? own : before
  // Llegar o salir lo dice ella; solo si nombró las dos cosas vale lo que entendió la IA.
  const out = arrives !== leaves ? leaves : /sal|ir|dej/.test(norm(when))
  const every = /\b(?:cada vez que|siempre que|siempre|todos los dias|cada dia|todas las veces)\b/.test(own.plain)
  return { key: 'aviso_lugar', value: `${every ? 'siempre ' : ''}${out ? 'salir' : 'llegar'} | ${place} | ${title.charAt(0).toUpperCase()}${title.slice(1)}`, category: 'preference' }
}

/** Queda en Tareas con su lugar: la IA a veces lo anota además como tarea, o como recordatorio con una hora inventada. */
export function withoutPlaceTwins(actions) {
  const words = text => norm(text).split(/[^a-z0-9]+/).filter(word => word.length > 3).map(word => word.slice(0, 6))
  const mine = actions.filter(action => action?.type === 'save_memory' && isPlaceKey(action.memoryKey)).map(action => new Set(words(String(action.memoryValue).split('|').slice(2).join(' '))))
  if (!mine.length) return actions
  return actions.filter(action => !/^create_/.test(action?.type || '') || !mine.some(set => { const title = words(action.title); return title.length > 0 && title.every(word => set.has(word)) }))
}

const ASKS = ' Pide que le avise AL LLEGAR a un lugar o AL SALIR de él («cuando llegue a la casa, recuérdame sacar la ropa»): el iPhone sabe hacerlo sin hora→mode=chat_with_action con UN save_memory por cosa: memoryKey=aviso_lugar y memoryValue=«llegar | casa | Sacar la ropa» («salir | trabajo | Comprar pan»; si es cada vez, «siempre llegar | gimnasio | Marcar la entrada»). El lugar, como lo dijo y sin artículo; sin decirlo, el lugar del que venían hablando o casa. La cosa, corta y en infinitivo. No preguntes la hora ni dónde queda (la app se lo pide), y no lo pongas además como tarea ni recordatorio. userConfirmationText="": Focus ya le contesta. Lo demás del mensaje va aparte, como siempre. NO es esto si dice la hora de eso mismo («a las 6, cuando llegue»), si llega otra persona o una cosa («cuando llegue el pedido») o si es un momento («cuando salga de la reunión»): ahí, lo de siempre. Si solo pregunta qué tiene para cuando llegue, contéstale con memories avisos_lugar.'
/** Va justo antes del mensaje, solo si viene al caso y la app sabe avisar por lugar. */
export const placeNote = (message, history = []) => asksPlace(message, history) ? ASKS : ''
