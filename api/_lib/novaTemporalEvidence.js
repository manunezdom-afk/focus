// Temporal evidence, not an intent parser: the model still chooses the action
// and title. Quantities are read from the original utterance, never rewritten.
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const small = ['cero','uno','dos','tres','cuatro','cinco','seis','siete','ocho','nueve','diez',
  'once','doce','trece','catorce','quince','dieciseis','diecisiete','dieciocho','diecinueve',
  'veinte','veintiuno','veintidos','veintitres','veinticuatro','veinticinco','veintiseis','veintisiete','veintiocho','veintinueve']
const numbers = Object.fromEntries(small.map((word, i) => [word, i]))
Object.assign(numbers, { un: 1, una: 1, media: 0.5, medio: 0.5, treinta: 30, cuarenta: 40, cincuenta: 50, sesenta: 60 })
const quantity = `(?:\\d{1,4}(?:[.,]\\d+)?|(?:treinta|cuarenta|cincuenta)\\s+y\\s+(?:${small.slice(1,10).join('|')})|${Object.keys(numbers).join('|')})`
const unit = '(?:minutos?|minutitos?|mins?|horas?|horitas?|hrs?|h)'
function amount(value) {
  if (/^\d/.test(value)) return Number(value.replace(',', '.'))
  return value.split(/\s+y\s+/).reduce((sum, part) => sum + numbers[part], 0)
}

/** «Hora y media», «tres cuartos de hora», «un par de horas»: con el número escrito, que es como se buscan aquí. «A la misma hora y media hora antes», no. */
export const spelledTimes = text => text.replace(/\btres cuartos de hora\b/gi, '45 minutos').replace(/\b(?:un )?cuarto de hora\b/gi, '15 minutos').replace(/\b(?:un )?par de hor(?:as|itas)\b/gi, 'dos horas')
  .replace(/(?<!(?<![\wáéíóúñ])(?:\d{1,3}|un[ao]?|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|medi[ao]|la|las|es[ao]s?|est[ao]s?|misma|otra|cada|qu[eé]|cualquier|primera|[uú]ltima|buena|mala|mi|tu|su) )\b(hora|horita) y (media|cuarto)\b/gi, 'una $1 y $2')
const spelled = text => spelledTimes(norm(text))
/** «No, una hora después»: ese «no» corrige, y no niega. */
const corrected = text => spelled(text).replace(/^\W*(?:no\s*[,.;:]\s*)+/, '')
/** «Con 20 minutos de anticipación» es 20 minutos antes. */
const ahead = text => spelled(text).replace(/\bde (?:anticipacion|antelacion)\b/g, 'antes')
/**
 * Margins said as «15 minutos antes»: minutes before an anchor that only the
 * caller can supply (a saved activity). They are never offsets from now.
 */
export function beforeOffsets(text) {
  const pattern = new RegExp(`\\b(${quantity})\\s*(${unit})(?:\\s+y\\s+(media|cuarto))?\\s+antes\\b`, 'g')
  return [...ahead(text).matchAll(pattern)].map(match => {
    const hours = /^(?:h|hora|hr)/.test(match[2])
    return amount(match[1]) * (hours ? 60 : 1) + (match[3] === 'media' ? 30 : match[3] === 'cuarto' ? 15 : 0)
  }).filter(minutes => Number.isSafeInteger(minutes) && minutes > 0 && minutes <= 1440)
}

/**
 * «Un día antes y una hora antes», «2 horas y 10 minutos antes»: los avisos que se
 * pidieron juntos con `offset`, en minutos. «15 minutos antes para salir 10 minutos
 * antes» son dos cosas distintas y no se juntan.
 */
export function noticeOffsets(text, offset) {
  const value = ahead(text).replace(/\b(?:el dia|la noche) (?:antes|anterior)\b/g, '1 dia antes')
  const found = [...value.matchAll(new RegExp(`\\b(${quantity})\\s*(${unit}|dias?|semanas?)(?:\\s+y\\s+(media|cuarto))?\\b`, 'g'))]
  const groups = []
  found.forEach((match, index) => {
    const next = found[index + 1], from = match.index + match[0].length, before = /^\s+antes\b/.test(value.slice(from))
    const item = { before, minutes: amount(match[1]) * (match[2].startsWith('d') ? 1440 : match[2].startsWith('s') ? 10080 : /^h/.test(match[2]) ? 60 : 1) + (match[3] === 'media' ? 30 : match[3] ? 15 : 0) }
    const last = groups.at(-1)
    if (last?.open) last.items.push(item)
    else groups.push({ items: [item] })
    const gap = next ? value.slice(from, next.index) : ''
    groups.at(-1).open = before ? /^\s+antes\s*(?:,|\by\b|,\s*y\b)\s*(?:(?:tambien|despues|luego|otr[oa]|avisame|recuerdame)\s+)*$/.test(gap)
      : /^\s*(?:,|\by\b|,\s*y\b)\s*(?:(?:tambien|otr[oa])\s+)*$/.test(gap) && !/\b(?:dur\w*|por|durante)\s*$/.test(value.slice(0, match.index))
  })
  // El «antes» del final vale para toda la lista: «un día y una hora antes».
  const group = groups.find(({ items }) => items.at(-1).before && items.some(item => item.minutes === offset))
  return [...new Set((group?.items || []).map(item => item.minutes))].filter(minutes => Number.isSafeInteger(minutes) && minutes > 0 && minutes <= 10080).sort((a, b) => b - a)
}

/** «1 hora después de la clase»: minutos después de una actividad guardada. */
export function afterOffsets(text) {
  return [...spelled(text).matchAll(new RegExp(`\\b(${quantity})\\s*(${unit})(?:\\s+y\\s+(media|cuarto))?\\s+despues\\b`, 'g'))].map(minutesIn)
    .filter(minutes => Number.isSafeInteger(minutes) && minutes > 0 && minutes <= 1440)
}
const minutesIn = match => amount(match[1]) * (/^(?:h|hora|hr)/.test(match[2]) ? 60 : 1) + (match[3] === 'media' ? 30 : match[3] === 'cuarto' ? 15 : 0)

/** Habla de cuándo termina: «termina una hora después» no corre la actividad. «Cuando termine el yoga…», tampoco es su término. */
const itsEnd = /(?<!\b(?:cuando|apenas|cuanto|de que|vez que) (?:(?:ya|me|nos|se|la|lo) )*)\b(?:termin(?!al(?:es)?\b)|acab|finaliz)\w*(?![^,;.]*\b(?:termin|acab|finaliz|muev|mov|pas[aeo]|corr|atras|retras|adelant|posterg|aplaz|empi|empez|part))[^,;.]*$/

/**
 * «Se atrasó 20 minutos», «ahora es media hora más tarde»: cuánto se corre un
 * evento guardado. Es una resta o una suma, así que la hace el servidor. Un aviso
 * («avísame 10 minutos antes») o un margen respecto de otra cosa no corre nada.
 */
export function shiftMinutes(text) {
  const value = corrected(text)
  if (/[?¿]|\b(?:no|nunca|jamas|quizas|tal vez|a lo mejor)\b/.test(value)) return null
  const shifts = temporalClauses(value).filter(clause => !/\b(?:avis|recuerd|acuerd)\w*/.test(clause)).flatMap(clause =>
    [...clause.matchAll(new RegExp(`\\b(${quantity})\\s*(${unit})(?:\\s+y\\s+(media|cuarto))?\\b`, 'g'))].flatMap(match => {
      const before = clause.slice(0, match.index), after = clause.slice(match.index + match[0].length)
      if (/\b(?:en|dentro de|dura\w*|por|durante)\s*$/.test(before) || /^\s+(?:antes|despues)\s+del?\b/.test(after) || itsEnd.test(before)) return []
      const later = /^\s+(?:mas\s+tarde|despues)\b/.test(after), sooner = /^\s+(?:mas\s+temprano|antes)\b/.test(after)
      const sign = later ? 1 : sooner ? -1 : /\b(?:atras|retras|corr|posterg|aplaz|pospon|pospus)\w*/.test(before) ? 1 : /\badelant\w*/.test(before) ? -1 : 0
      return sign ? [sign * minutesIn(match)] : []
    }))
  return shifts.length === 1 && Number.isSafeInteger(shifts[0]) && Math.abs(shifts[0]) <= 720 ? shifts[0] : null
}

/** «Termina una hora después», «que acabe 15 minutos antes»: cuánto se corre el término, con signo. */
export function endShift(text) {
  const value = corrected(text).replace(/\b(?:empi|part|comien)\w* (?:a|en) la misma hora\b/g, ' ')
  if (/[?¿]|\b(?:no|nunca|jamas|quizas|tal vez|a lo mejor|empi\w*|part\w*|comien\w*|desde)\b/.test(value)) return null
  const found = [...value.matchAll(new RegExp(`\\b(${quantity})\\s*(${unit})(?:\\s+y\\s+(media|cuarto))?\\b`, 'g'))]
  if (found.length !== 1) return null
  const before = value.slice(0, found[0].index), after = value.slice(found[0].index + found[0][0].length)
  if (!itsEnd.test(before) || /^\s+(?:antes|despues|mas tarde|mas temprano)\s+(?:del?|que)\b/.test(after)) return null
  const sign = /^\s+(?:mas\s+temprano|menos|antes)\b/.test(after) ? -1 : /^\s+(?:mas|despues)\b/.test(after) ? 1 : 0
  return sign ? sign * minutesIn(found[0]) : null
}

/** «Por dos horas», «de hora y media», «dura 45»: lo que dura, en minutos. Ni un aviso, ni lo que falta, ni cuánto se corre. */
export function lengthsSaid(text) {
  const value = spelled(text)
  const units = [...value.matchAll(new RegExp(`\\b(${quantity})\\s*(${unit})(?:\\s+y\\s+(media|cuarto))?\\b`, 'g'))].filter(match => !/\b(?:en|dentro de|cada|hace|tras|faltan?|quedan?|corr\w*|atras\w*|adelant\w*|posterg\w*)(?: (?:unos|unas|como|casi))*\s*$/.test(value.slice(0, match.index)) && !/^\s+(?:antes|despues|mas|menos)\b/.test(value.slice(match.index + match[0].length))).map(minutesIn)
  // «Dura 45» son minutos, y «dura 2», horas.
  const bare = [...value.matchAll(/\bdur\w* (?:(?:unos|unas|como|casi) )*(\d{1,3})(?![\d:.,]|\s*(?:h|hr|m|min|y|dia|sem|mes|ano|vuel|vec)\w*)/g)].map(([, number]) => Number(number) <= 8 ? Number(number) * 60 : Number(number))
  return [...units, ...bare]
}

/**
 * «Alárgala media hora», «que dure 20 minutos más», «acórtala una hora»: cuánto cambia
 * lo que dura, con signo. «Hazla de 2 horas» o «alárgala a 2 horas» dicen el total.
 */
export function lengthChange(text) {
  const value = corrected(text)
  if (/[?¿]|\b(?:no|nunca|quizas|tal vez|a lo mejor)\b/.test(value)) return null
  const found = [...value.matchAll(new RegExp(`\\b(${quantity})\\s*(${unit})(?:\\s+y\\s+(media|cuarto))?\\b`, 'g'))]
  if (found.length !== 1) return null
  const before = value.slice(0, found[0].index), after = value.slice(found[0].index + found[0][0].length)
  if (/\b(?:a|de|hasta)\s*$/.test(before)) return null
  // «Alárgala, que dure dos horas»: el total. «Que dure 20 minutos más», no.
  if (/\bdur\w*(?:\s+(?:en total|como|unas?|unos?))*\s*$/.test(before) && !/^\s+(?:mas|menos|extra)\b/.test(after)) return null
  const shorter = /\b(?:acort|recort|reduc|achic)\w*/.test(before) || /^\s+(?:menos|mas\s+cort\w*)\b/.test(after)
  const longer = /\b(?:alarg|extiend|extend|agrand|prolong|agreg|sum)\w*/.test(before) || /^\s+mas\s+larg/.test(after)
    || /\bdur\w*/.test(before) && /^\s+mas\b(?!\s+(?:tarde|temprano))/.test(after)
  return shorter || longer ? (shorter ? -1 : 1) * minutesIn(found[0]) : null
}

/** «En 10 y en 20 minutos», «uno de 10 y otro de 20 minutos»: los dos son minutos. */
export const sameUnit = text => String(text || '').replace(/\b(en|de|a los) (\d{1,3})(?=(?:,| y| e)+ (?:(?:en|de|a los|otr[oa]|despu[eé]s|luego|de nuevo) )*\d{1,3} ?(min(?:uto)?s?|horas?|hrs?)\b)/gi, '$1 $2 $3')
export function relativeTimeEvidence(text) {
  const value = spelled(sameUnit(text))
  // A different civil day/reference is not an offset from now. Nor is a
  // question, negation or tentative thought authority to schedule something.
  if (/[?¿]|\b(?:no|nunca|jamas|quizas|tal vez|podriamos|a lo mejor|manana|ayer|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b|\d{4}-\d{2}-\d{2}/.test(value)) return null
  // «1 hora y 20 minutos», «2 horas 15 minutos», «una hora y media».
  const pattern = new RegExp(`\\b(${quantity})\\s*(${unit})(?:\\s+y\\s+(media|cuarto)|(?:\\s+y|\\s+con)?\\s+(${quantity})(?:\\s*(?:minutos?|mins?)|(?=\\s+mas\\b)))?\\b`, 'g')
  const evidence = []
  for (const match of value.matchAll(pattern)) {
    const before = value.slice(0, match.index), after = value.slice(match.index + match[0].length)
    const prefix = /\b(?:en|dentro de)\s*(?:(?:como|aproximadamente|unos?|unas?)\s+)?$/.test(before)
    const standalone = /^(?:hoy(?: dia)?\s*)?(?:(?:como|tipo|aproximadamente)\s*)?$/.test(before.trim())
      && /^\s+mas[.!]?\s*$/.test(after)
    const suffix = /^\s+mas\b/.test(after)
      && !/\b(?:por|durante|de|desde|hace|llevo|lleva|dura)\s*(?:como\s+)?$/.test(before)
      && (standalone || /^\s+mas\s+(?:y\s+)?(?:tengo|tenemos|me voy|nos vamos|salgo|salimos|debo|necesito|voy a)\b/.test(after)
        || /\b(?:salgo|salimos|me voy|nos vamos|tengo que salir)\s*(?:como\s+)?$/.test(before))
    if (!prefix && !suffix) continue
    // "en dos horas después del almuerzo" has an external anchor; a range
    // or alternatives do not supply a single elapsed offset either.
    if (/^\s*(?:mas\s*)?(?:antes|despues|desde|tras|o)\b/.test(after)
      || /\b(?:entre|de)\s+\S+\s+(?:y|a)\s*$/.test(before)) continue
    const hours = /^(?:h|hora|hr)/.test(match[2])
    const minutes = amount(match[1]) * (hours ? 60 : 1) + (match[3] === 'media' ? 30 : match[3] === 'cuarto' ? 15 : 0) + (match[4] ? amount(match[4]) : 0)
    if (!Number.isSafeInteger(minutes) || minutes <= 0 || minutes > 10080 || ((match[3] || match[4]) && !hours)) continue
    evidence.push({ minutes, start: match.index, end: match.index + match[0].length,
      text: String(text).slice(match.index, match.index + match[0].length) })
  }
  return evidence.length === 1 ? evidence[0] : null
}

// «10 p.m.» y «10 pm» son la misma hora; el punto no separa cláusulas.
const joinPeriod = text => norm(text).replace(/\b([ap])\s*\.\s*m\b\.?/g, '$1m').replace(/(\d)([ap]m)\b/g, '$1 $2')
// «y» separa actividades, salvo dentro de una cantidad («hora y media»,
// «cuarenta y cinco») o de una hora («las 8 y cuarto», «las 9 y 20»).
const separator = new RegExp(`[,;\\n]+|\\.(?=\\s|$)|(?<!\\bhor(?:a|ita)s?)\\s+y\\s+(?!(?:media(?!\\s+hora)|cuarto|pico|${small.slice(1, 10).join('|')}|(?<=\\b(?:las?|tipo)\\s+\\S+\\s+y\\s+)(?:diez|quince|veinte|veinticinco|treinta|cuarenta|cincuenta)|\\d{1,2})\\b(?!\\s*(?:horas?|minutos?|mins?|hrs?)\\s+(?:mas|despues)))|(?<=\\bhor(?:a|ita)s?)\\s+y\\s+(?!media\\b|cuarto\\b|(?:${quantity})\\s*(?:minutos?|mins?|mas)\\b)|(?<!(?:horas?|minutos?|mins?|hrs?)\\s+)\\b(?:despues|desp|dsps?)\\b(?!\\s+del?\\b)|\\b(?:luego|tambien|ademas|pero)\\b`, 'g')
export const temporalClauses = text => joinPeriod(sameUnit(text)).split(separator).map(part => part.trim()).filter(Boolean)
/** Cada «en N horas más» del mensaje, por separado: [{ phrase, minutes }]. */
export function relativeOffsets(text) {
  return temporalClauses(text).flatMap(clause => {
    // «la prueba de mañana» no cambia desde cuándo se cuentan las horas.
    const found = relativeTimeEvidence(clause.replace(/\bdel?\s+(?:manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/g, ' '))
    return found ? [{ phrase: clause.slice(0, 120), minutes: found.minutes }] : []
  })
}
