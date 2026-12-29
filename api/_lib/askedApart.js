// «Pon el yoga a las 8. ¿Qué tengo mañana?», «el dentista ahora es el 7 a las 10. El domingo voy a la playa»: pide una cosa, y además
// pregunta o cuenta otra. Ese otro día se leía como parte del pedido: el dentista quedaba el domingo, o se pensaba dos veces y había que
// tocar «Aplicar». Aquí se separa lo que no es del pedido para revisarlo solo. La IA lee y contesta el mensaje entero.
import { clockMentions, clockRanges } from './novaCaptureEvidence.js'
import { relativeTimeEvidence } from './novaTemporalEvidence.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ')
const LEAD = '^\\W*(?:(?:oye|hola|buenas|buenos dias|buenas (?:tardes|noches)|y|pero|ah|eh|ya|focus|por cierto|ademas|tambien|una (?:consulta|pregunta|duda)|otra (?:consulta|pregunta|cosa)|consulta|pregunta|dime|cuentame|de paso|igual|entonces|ahora|bueno|ok|gracias|porfa|por favor)[\\s,.:]+)*\\W*'
/** «¿Qué tal si lo pasamos al jueves?» y «¿por qué no a las 9?» son parte del pedido. */
const OPEN = new RegExp(`${LEAD}(?:(?:a|de|en|para|por|con|desde|hasta) )?(?:que|cual(?:es)?|cuando|cuant[oa]s?|donde|como|quien(?:es)?)\\b(?! (?:tal (?:si|a|el|la|las|para|en)|te parece (?:si|a|el|la|las|que)|no\\b|si\\b))`)
const LOOKUP = new RegExp(`${LEAD}(?:(?:hoy|pasado manana|manana|(?:el|est[ea]|la) [a-z]+(?: \\d{1,2})?|la (?:proxima|otra) semana|en la (?:manana|tarde|noche)|a las \\d{1,2}(?::\\d{2})?)[\\s,]+)*(?:(?:ya|no|me|se|si|te|lo|la|aun|todavia) )*(?:tengo|tenia|tenemos|hay|habia|quedan?|quedaban?|quedo|quede|estoy|esta(?:ba|n)?|alcanzo|alcanza|cruzan?|puede|puedo|juntan?|topan?|chocan?|tienes|sabes|crees|cierto|verdad|llueve|va a llover|hace (?:frio|calor)|era|es|fue)\\b`)
const ASKS_FOR = /\b(?:agend|anot|apunt|guard|recuerd|recorda|acuerd|avis|despiert|pon(?:er|ga|me|lo|la|le|gas)?\b|muev|mover|mov[ae]|pas(?:a|e|as|es|ar|emos|amos|al[oa]|arl[oa])\b|cambi|borr|elimin|cancel|quit|sac(?:a|as|ar|al[oa])\b|agreg|sum(?:a|as|ar)\b|cre(?:a|as|ar)\b|program|reagend|posterg|pospon|aplaz|atras|adelant|corr(?:e|es|er|el[oa]|erl[oa])\b|dej(?:a|as|e|es|ar|amos|emos|al[oa]|arl[oa])\b|marc|complet|renombr|repit|repet|busc|investig|hag(?:as|amos|a)\b|hac(?:es|emos)\b|haz)[a-z]*/
const QUESTION = '(?:(?:a|de|en|para|por|con)\\s+)?(?:qué|cuál(?:es)?|cuándo|cuánt[oa]s?|dónde|cómo|quién(?:es)?)\\s'
const starts = new RegExp(`^[^\\p{L}]*(?:(?:oye|y|pero|ah|ya|dime|cuéntame|además|también|por cierto)[\\s,]+)*${QUESTION}`, 'iu')
/** «Y que tengo mañana», «a que hora era lo de Leo», sin tilde ni signos, como se escribe casi siempre. «Que es con la doctora» y «que tengo que ir» no preguntan. */
const BARE = new RegExp(`${LEAD}(?:(?:que(?: (?:cosas?|mas|otra cosa|otras cosas|eventos?|actividades|reuniones|pendientes|tareas))?|cuant[oa]s?(?: [a-z]+)?) (?:(?:me|se|te|nos|ya|no|mas) )*(?:tengo|tenia|tenemos|teniamos|hay|habia|quedan?|quedaban?|tocan?|faltan?|recomiendas?|aconsejas|sugieres|conviene|hago|hacemos|opinas|crees|piensas|sigue|viene|cuesta|dura|demora)|(?:a que hora|cuando|donde|cual(?:es)?(?: [a-z]+)?|quien(?:es)?|como|cuant[oa]) (?:(?:me|se|te|nos|ya|no|le) )*(?:es|era|son|eran|fue|esta(?:ba|n)?|tengo|tenia|tenemos|quedo|queda|empieza|empezaba|parte|sale|salia|llega|llegaba|termina|terminaba|toca|puedo|conviene|dura|demora))\\b`)
/** «Mañana tengo ensayo a las 8 nomás, cierto»: el «cierto» del final pregunta, con signo o sin él. */
const TAGGED = /, ?(?:(?:es|no es) )?(?:cierto|verdad)\W*$/
const plain = part => norm(part).replace(/[¿¡]/g, ' ').replace(/^[\s,.;:!-]+/, '').replace(/\s+/g, ' ').trim()
/** ¿Esa frase solo pregunta? Con signo, con su «qué» o su «cuándo» acentuados, o con la forma de siempre. */
export const isAsking = part => {
  const said = plain(part), signed = /[?¿]/.test(part) || TAGGED.test(said), bare = BARE.test(said) && !NOT_JUST_TOLD.test(said)
  if (!signed && !bare && !starts.test(part)) return false
  // «¿O mejor a las 9?» todavía no decide.
  if (ASKS_FOR.test(said) || /^(?:o|mejor|y si|seria|sera|capaz)\b|\bo mejor\b/.test(said)) return false
  return bare || (signed || starts.test(part)) && OPEN.test(said) || signed && LOOKUP.test(said)
}
const WHEN = '(?:(?:hoy|ayer|anoche|anteayer|pasado manana|manana|est[ea] [a-z]+|(?:el|la) (?:proximo |proxima |otro |otra )?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|semana|finde|fin de semana|mes)(?: \\d{1,2})?|en la (?:manana|tarde|noche))[\\s,]+)*'
const WHO = '(?:(?:yo|mi|mis|su|sus|el|la|los|las|un|una|con|nosotros|nuestr[oa]s?) (?!lunes|martes|miercoles|jueves|viernes|sabado|domingo)(?:[a-z]+ ){0,4}?)?'
/** «El viernes no trabajo», «mi hermano llega el lunes», «estoy cansado»: cuenta algo suyo. «Tengo que llamar» es algo por hacer. */
const TELLS = new RegExp(`${LEAD}(?:es que |porque |ya que |como |resulta que |fijate que )?${WHEN}${WHO}(?:(?:ya|no|me|se|nos|le|les|te|todavia|aun|recien|siempre|casi|igual) )*(?:voy|vamos|van|va|fui|fuimos|fue|viajo|viajamos|viaja|tengo|tenemos|tuve|tuvimos|tiene|estoy|estamos|estuve|estuvimos|estare|estaremos|esta|ando|andamos|anduve|dormi|trabajo|trabajamos|trabaje|salgo|salimos|sali|llego|llega|llegan|llegamos|vuelvo|volvemos|vuelve|vuelven|viene|vienen|juego|jugamos|junto|juntamos|toca|toco|quedo|quede|siento|duele|celebr[a-z]+|cumple|es|era|son|ha sido|hay|puedo|podemos|encant[a-z]+|gust[a-z]+|carg[a-z]+|cans[a-z]+)\\b`)
const NOT_JUST_TOLD = /\b(?:tengo|tenemos|tiene|hay|habria|debo|deberia|necesito|necesitamos|quiero|queremos|quisiera|voy|vamos|falta|toca) (?:que |a )?(?!(?:lugar|mujer|celular|taller|familiar|hogar|bar|ayer)\b)[a-z]*(?:ar|er|ir)(?:l[eoa]s?|me|se|te|nos)?\b/
/** Contar otra cosa no trae horas ni pide nada. «Con Leo», «es el jueves» o «no, mejor el viernes» siguen hablando del pedido. */
export const isTelling = part => {
  const said = plain(part).replace(/[.,;!]+$/, '')
  return !/[?¿]/.test(part) && said.split(' ').length > 1 && !clockMentions(said).length && !clockRanges(said).length && !relativeTimeEvidence(said) && !ASKS_FOR.test(said) && !NOT_JUST_TOLD.test(said)
    && !/^(?:(?:y|pero) )?(?:no,|mejor|perdon|digo|o|salvo|menos|excepto|si|aunque|que|es|son|era|solo|solamente|con|en|a|para|de|del|al|sin|cerca|desde|hasta|tambien|igual|lo|la)\b(?! (?:que|semana|proxima|otra) )/.test(said) && !/\b(?:mejor|en vez|en lugar|salvo|excepto|a menos|siempre que|tod[oa]s l[oa]s|cada|los (?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?|dias|fines))\b/.test(said) && TELLS.test(said)
}
const cutQuestion = new RegExp(`(?:,\\s*|\\s+y\\s+|\\s+)(?=(?:oye,?\\s+)?${QUESTION}[^.]*\\?)|(?:,\\s*|\\s+y\\s+)(?=${QUESTION})`, 'iu'), cutTold = /(?:,\s*(?:(?:y|e|pero|porque|ya que)\s+)?|\s+(?:y|pero|porque|ya que)\s+)/iu
/** «…, el domingo voy a la playa» también va aparte; «lunes, miércoles y viernes» y «con Ana, el jueves» no. */
const pieces = part => {
  const found = []
  let rest = part
  for (let from = 0, tries = 0; tries++ < 120;) {
    const next = rest.slice(from).match(cutTold)
    if (!next) break
    const at = from + next.index, end = at + next[0].length, before = rest.slice(0, at), after = rest.slice(end), stop = after.search(cutTold), one = stop < 0 ? after : after.slice(0, stop)
    if (isTelling(one) || isAsking(one)) { found.push(before); rest = after; from = 0; continue }
    // «El domingo voy a la playa, comprar pan a las 6»: lo que cuenta va primero.
    if (isTelling(before) || isAsking(before)) { found.push(before); rest = after; from = 0; continue }
    from = end
  }
  return [...found, rest]
}
const TAG = /^(?:(?:es |no es )?(?:cierto|verdad|asi)|no|o no|si|o me equivoco)\W*$/
/** «El dentista es el 7, mañana tengo ensayo a las 8, ¿cierto?» y «a qué hora era lo de mañana, el dentista es el 7», con una sola coma. */
const byComma = part => {
  const cuts = [...part.matchAll(/,\s+(?:y\s+)?|\s+y\s+/gi)].map(match => [match.index, match.index + match[0].length])
  // «Mañana tengo ensayo a las 8, ¿cierto?»: ese «cierto» es de toda la frase.
  if (cuts.length === 1 && TAG.test(plain(part.slice(cuts[0][1]))) && isAsking(part)) return [part]
  if ((/\?\s*$/.test(part) || TAGGED.test(plain(part))) && !/^\s*¿/.test(part)) for (const [at, end] of cuts.slice().reverse()) if (!TAG.test(plain(part.slice(end))) && isAsking(part.slice(end))) return [...pieces(part.slice(0, at)), part.slice(end)]
  if (!/[?¿]/.test(part) && starts.test(part)) for (const [at, end] of cuts) if (isAsking(part.slice(0, at))) return [part.slice(0, at), ...pieces(part.slice(end))]
  return /[?¿]/.test(part) ? [part] : pieces(part)
}
/**
 * `{ rest, aside }`: lo que pide, y lo que solo pregunta o cuenta. `isNeeded(texto, resto, pregunta)`: algo del plan sale de ahí. `null` si no trae
 * las dos cosas, o no se ve claro. `answers`: le está contestando a Focus, y basta con «sí» o «mejor 6».
 */
export function askedApart(message, isNeeded = () => false, answers = false) {
  // El punto de «11 p.m. tengo fútbol» o «el Dr. Rojas» no termina la frase.
  const text = String(message || '').replace(/\b(?:[ap]\.\s?m|hrs?|mins?|dra?|sra?|srta|prof|av|avda|depto|n[°º]?|etc)\./gi, short => short.replaceAll('.', '\u0001'))
  if (text.length > 3000 || !/\p{L}/u.test(text)) return null
  const parts = (text.match(/¿[^?\n]*\??|(?:[^.!?\n¿]|\.(?=\d))+[.!?\n]*|[.!?\n]+/g) || []).flatMap(part => /^\s*¿/.test(part) ? [part] : part.split(cutQuestion)).flatMap(byComma).map(part => part.replaceAll('\u0001', '.')).filter(part => /[\p{L}\d]/u.test(part))
  if (parts.length < 2 || parts.length > 60) return null
  const loose = parts.map(part => isAsking(part) || isTelling(part))
  if (!loose.some(Boolean)) return null
  const only = part => /^(?:(?:oye|hola|focus|y|ya|ah|eh|bueno|ok|dale|buenas|gracias)[\s,.!]*)+$/.test(plain(part))
  const join = keep => parts.filter((part, index) => keep(index) && !only(part)).map(part => part.trim().replace(/[\s,;]+(?:y|e|pero|porque|y oye|oye)?$/i, '')).filter(Boolean).map(part => /[.!?]$/.test(part) ? part : `${part}.`).join(' ')
  const out = loose.map((one, index) => one && !isNeeded(parts[index], join(other => other !== index && !loose[other]), isAsking(parts[index])))
  const rest = join(index => !out[index]).replace(/^[\s,.;]+/, '').replace(out.some(Boolean) ? /^(?:y|e|pero|entonces|ah)[\s,]+(?=\S)/i : /^$/, '').replace(/\.$/, '')
  return out.some(Boolean) && (answers ? /[\p{L}\d]/u.test(rest) : (rest.match(/\p{L}{2,}/gu) || []).length > 1) ? { rest, aside: join(index => out[index]) } : null
}
