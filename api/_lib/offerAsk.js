// Cuando Focus escribe primero, a veces ofrece hacer algo: «¿Te preparo unas preguntas para practicar?». Si la persona
// contesta «sí», lo que espera es recibirlo. Sin esto la IA volvía a preguntar («¿formal o más cercano?»), o decía «me
// encargo de buscar» y no quedaba nada en camino.
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()

const YES = /^\W*(?:si+|sip|dale|ya|bueno|ok(?:ay|ey)?|obvio|claro|porfa(?:vor)?|por favor|hazl[oa]|hagamoslo|busca(?:lo)?|me (?:parece|sirve|encantaria|gustaria)|perfecto|genial|buena|de una|de acuerdo)\b/
const NO = /^\W*(?:(?:ya|bueno|ok(?:ay|ey)?|claro|gracias|si)\W+)?(?:que |pero )?(?:mejor )?(?:no|despues|mas tarde|otro dia|paso)\b|\b(?:ahora|hoy|mejor|todavia|aun) no\b/
/** Dice que sí, con o sin un detalle: «sí», «dale, que sea corto». «Ya no» y «bueno, después» no. */
export const saysYes = message => { const said = norm(message).trim(); return said.length > 0 && said.length <= 160 && YES.test(said) && !NO.test(said) }

/** Agendar, avisar o anotar tienen su propio camino: esos los guarda la app. */
const saved = /\b(?:(?:re)?agend|avis|anot|apunt|recuerd|recorda|guard|muev|mov[ae]|borr|elimin|quit|cre[eo]\b|program|cambi|dej[eo]\b(?! (?:aqui |ya )?(?:escrit|redactad|armad|preparad|hech|list[oa]s? un))|reserv|marc|complet|alarm|despiert|agreg|anad|sum[eo]\b|pas[eo] (?:a|al|para)\b|apart|separ|bloque|corr[eo]\b|sesion|activ[eo]\b|repit)\w*|\b(?:espacio|hueco|rato|bloque)\b/
/** Lo que se entrega escrito, ahí mismo. Con «¿Te lo pongo a las 19:00?» la IA lo daba por hecho y no guardaba nada. */
const makes = /\b(?:escri[bt]|redact|prepar|resum|expli[cq]|propon|sug(?:ier|er)|muestr|cuent[eo]\b|orden[eo]|organi[cz]|repart|planifi|ayud|arm[aeo]|hag[ao]|hagamos|doy|de (?:un|algun|ideas|opciones)|dej[eo]|pas[eo]|mand[eo]|compart|hic[ie]|traduz|calcul|elij|escoj)\w*/
const offers = /\b(?:quieres|te gustaria|te sirve|prefieres) que\b|\bte (?:l[oa]s? )?(?:[a-z]{2,}o|doy)\b|\bl[oa]s? (?:hago|hagamos|busco|armo|armamos)\b|^¿\s*(?:armo|preparo|escribo|redacto|hago) /
const searches = /\b(?:bus(?:c|qu)|averigu|compar|coti[cz]|investig)\w*/
/** «¿Qué te gustaría que te prepare?» no se contesta con un sí. */
const open = /^¿\s*(?:(?:a|de|en|para|por|con) )?(?:que|cual(?:es)?|como|cuando|donde|quien(?:es)?|cuant[oa]s?)\b/
/** Un hueco de su agenda no se busca en internet. */
const ownTime = /\b(?:hueco|rato|espacio|tiempo) (?:libre|para|en tu)\b|\ben tu (?:agenda|semana)\b/

/** Lo último que escribió Focus es un ofrecimiento suyo: qué dijo, si es buscar en internet y si escribió primero. */
export function offered(history = []) {
  const last = history.at?.(-1)
  if (last?.role !== 'assistant') return null
  const text = String(last.content || '').replace(/\s+/g, ' ').trim(), asked = (text.match(/¿[^¿?]*\?/g) || []).at(-1)
  if (!asked || !text.endsWith(asked) || open.test(norm(asked)) || !offers.test(norm(asked)) || saved.test(norm(asked)) || ownTime.test(norm(asked))) return null
  return { text: text.slice(-300), asked, searches: searches.test(norm(text)), makes: makes.test(norm(asked)), first: history.at(-2)?.role !== 'user' }
}
/** El ofrecimiento que acaba de aceptar, o null. */
export const acceptedOffer = (message, history = []) => saysYes(message) ? offered(history) : null

/** Algo que ella le va a mandar a otra persona. */
const letter = /\b(?:mensaj|salud[oa]|correo|mail|redact|invitaci|felicit|respuesta|whatsapp|carta|nota para)\w*/

/** Un plan en mitad de una charla se arma con las reglas de los planes. */
const planning = /\b(?:plan|organi[cz]|reparta|repart[oa]|orden[eo])\w*/

/** Va justo antes del mensaje. Lo de buscar en internet lo dice `errandNote`: tarda, y la app avisa cuando está. */
export function offerNote(message, history = []) {
  const offer = acceptedOffer(message, history)
  if (!offer || offer.searches || !offer.makes || !offer.first && planning.test(norm(offer.asked))) return ''
  return ` Está aceptando lo que TÚ le ofreciste («${offer.text}»): entrégalo AHORA, completo y listo para usar, en userConfirmationText con mode=chat_only. Va solo eso, sin consejos ni recomendaciones aparte${letter.test(norm(offer.asked)) ? ', como lo escribiría ella y con el día de cada cosa: si es mañana, dice «mañana»' : ''}. No le preguntes de nuevo si lo quiere ni cómo lo prefiere: elige tú lo más razonable con lo que sabes de ella y, al final, dile en media frase que lo puedes cambiar. Si era organizar una salida, propón ese día con horas (cuándo salir, qué hacer allá, cuándo volver) y termina con «¿Te lo agendo?».`
}

/** El encargo que quedaría sin hacer, en palabras que se puedan leer en su lista: «Quieres correr 10 km. ¿Quieres que busque
 *  carreras cercanas y te entregue fechas?» → «Correr 10 km: carreras cercanas, con fechas». Solo si la IA no lo dejó escrito. */
export function offerErrand(message, history = []) {
  const offer = acceptedOffer(message, history)
  if (!offer?.searches) return null
  const before = offer.text.slice(0, offer.text.lastIndexOf(offer.asked)).trim(), inside = searches.test(norm(offer.asked))
  const plain = text => text.replace(/[¿?.!]+/g, ' ').replace(/\s+/g, ' ').trim()
    .replace(/^(?:quieres|te gustar[ií]a|te sirve|prefieres)\s+que\s+/i, '').replace(/\b(?:te\s+)?(?:puedo|podr[ií]a)\s+/i, '')
    .replace(/\b(?:(?:te|lo|la|los|las)\s+)*(?:busque|busco|buscar(?:te)?|averig[uü]e|averiguo|averiguar(?:te)?|compare|comparo|comparar(?:te)?|cotice|cotizo|cotizar(?:te)?|investigue|investigo|investigar|prepararte|armarte|hacerte)(?:\s+y\s+(?:te\s+)?(?:compare|comparar|comparo|busque|buscar|busco))?\s+/i, '')
    .replace(/,?\s+(?:y|para)\s+(?:te\s+)?(?:entregue|entrego|entregarte|mande|mando|mandarte|env[ií]e|env[ií]o|enviarte|d[eé]|doy|darte|arme|armo|armarte|pase|paso|pasarte)\s+/i, ', con ').trim()
  const about = before.replace(/[\s.!]+$/, '').replace(/^(?:tienes pendiente|quieres|necesitas)\s+/i, '').slice(-160)
  const wish = inside ? [about, plain(offer.asked)].filter(Boolean).join(': ') : plain(before), more = String(message).replace(/\s+/g, ' ').trim()
  return wish.length < 6 ? null : `${wish.charAt(0).toUpperCase()}${wish.slice(1)}${more.length > 25 ? `. ${more}` : ''}`
}
