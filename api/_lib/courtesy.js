// «Hola, ¿cómo estás? Mejor a las 8», «déjalo a las 8, ¿ok?»: el saludo y el «¿ok?» no son la pregunta. Con ellos, Focus creía que se le
// preguntaba algo, dudaba de un cambio claro y pedía que lo aplicaran. La IA sí los lee, para contestar el saludo.
// «¿Cierto?», «¿verdad?» y «¿no?» quedan: esos piden confirmar, y no cambiar.
const greeting = /^\s*(?:(?:hol[ai]s?|hey|oye|buen(?:as|os)(?: (?:d[ií]as|tardes|noches))?|focus)[\s,!.]{0,4})*¿?\s?(?:c[oó]mo (?:est[aá]s?|te va|va(?: todo)?|andas|amaneciste|vas)(?: hoy)?|qu[eé] tal(?: (?:todo|est[aá]s?|va(?: todo)?))?|todo bien|est[aá]s ah[ií]|me (?:escuchas|lees)|qu[eé] hay)\s?\?+[\s,!.]*/iu
const tag = /[\s,.]{0,4}¿?\s?(?<!\p{L})(?:ok(?:ey|ay|a|i)?|ya|dale|s[ií]|bueno|vale|sale|te parece(?: bien)?|(?:est[aá]s )?de acuerdo|cachai|entendiste|me entiendes|puede ser|se puede|por ?fa(?:vor|s)?|gracias|listo|estamos)\s?\?+\s*$/iu
// «El yoga, gracias»: contesta lo mismo que «el yoga». Con el «gracias», Focus olvidaba de qué se venía hablando. «No, gracias» queda entero.
const thanks = /[\s,.;!]*(?<!\p{L})(?<!\b(?:de|las|dar|darle|doy|mis|unas)\s)(?:(?:muchas|mil|much[ií]simas|hartas)\s)?gracias(?:\s(?:focus|de antemano|igual|po))?[\s!.]*$/iu
// «El jueves a las 8, gracias, y el dentista pásalo al 7»: en medio tampoco dice nada.
const inside = /[\s,]{0,4}(?<!\p{L})(?<!\b(?:de|las|dar|darle|doy|mis|unas)\s)(?:(?:muchas|mil|much[ií]simas)\s)?gracias(?=\s?(?:[,.;!\n]|(?:y|pero)\s))/iu
const withoutThanks = text => {
  const last = text.slice(-50).match(thanks)?.[0] || '', rest = text.slice(0, text.length - last.length), whole = last && /\p{L}{3}/u.test(rest.slice(0, 400)) ? rest : text
  const found = whole.slice(0, 200).match(inside), before = found && whole.slice(0, found.index)
  return before && /\p{L}{3}|\d/u.test(before) ? before + whole.slice(found.index + found[0].length) : whole
}
export const withoutCourtesy = text => {
  const whole = withoutThanks(String(text ?? ''))
  if (!whole.includes('?')) return whole
  // Solo se miran las puntas: un mensaje enorme no puede volver lento esto.
  const start = whole.slice(0, 90).match(greeting)?.[0].length || 0, last = whole.slice(start).slice(-50).match(tag)?.[0] || '', body = whole.slice(start, whole.length - last.length)
  // «¿Me cambias el yoga a las 8 porfa?» sigue siendo una pregunta, sin el «porfa»; en «¿a las 8 está ok?», el «ok» es la pregunta.
  const inside = !/¿/.test(last) && body.lastIndexOf('¿') > body.lastIndexOf('?'), polite = /por ?fa|gracias/i.test(last), rest = !last || !inside ? body : polite ? `${body}?` : `${body}${last}`
  return rest !== whole && /\p{L}\s.{0,40}[\p{L}\d]|\p{L}{5}/su.test(rest.slice(0, 400)) ? rest : whole
}
