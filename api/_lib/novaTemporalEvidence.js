// Temporal evidence, not an intent parser: the model still chooses the action
// and title. Quantities are read from the original utterance, never rewritten.
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const small = ['cero','uno','dos','tres','cuatro','cinco','seis','siete','ocho','nueve','diez',
  'once','doce','trece','catorce','quince','dieciseis','diecisiete','dieciocho','diecinueve',
  'veinte','veintiuno','veintidos','veintitres','veinticuatro','veinticinco','veintiseis','veintisiete','veintiocho','veintinueve']
const numbers = Object.fromEntries(small.map((word, i) => [word, i]))
Object.assign(numbers, { un: 1, una: 1, media: 0.5, medio: 0.5, treinta: 30, cuarenta: 40, cincuenta: 50, sesenta: 60 })
const quantity = `(?:\\d{1,4}(?:[.,]\\d+)?|(?:treinta|cuarenta|cincuenta)\\s+y\\s+(?:${small.slice(1,10).join('|')})|${Object.keys(numbers).join('|')})`
const unit = '(?:minutos?|mins?|horas?|hrs?|h)'
function amount(value) {
  if (/^\d/.test(value)) return Number(value.replace(',', '.'))
  return value.split(/\s+y\s+/).reduce((sum, part) => sum + numbers[part], 0)
}

/**
 * Margins said as «15 minutos antes»: minutes before an anchor that only the
 * caller can supply (a saved activity). They are never offsets from now.
 */
export function beforeOffsets(text) {
  const pattern = new RegExp(`\\b(${quantity})\\s*(${unit})(?:\\s+y\\s+(media|cuarto))?\\s+antes\\b`, 'g')
  return [...norm(text).matchAll(pattern)].map(match => {
    const hours = /^(?:h|hora|hr)/.test(match[2])
    return amount(match[1]) * (hours ? 60 : 1) + (match[3] === 'media' ? 30 : match[3] === 'cuarto' ? 15 : 0)
  }).filter(minutes => Number.isSafeInteger(minutes) && minutes > 0 && minutes <= 1440)
}

export function relativeTimeEvidence(text) {
  const value = norm(text)
  // A different civil day/reference is not an offset from now. Nor is a
  // question, negation or tentative thought authority to schedule something.
  if (/[?¿]|\b(?:no|nunca|jamas|quizas|tal vez|podriamos|a lo mejor|manana|ayer|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b|\d{4}-\d{2}-\d{2}/.test(value)) return null
  const pattern = new RegExp(`\\b(${quantity})\\s*(${unit})(?:\\s+y\\s+(media|cuarto))?\\b`, 'g')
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
    const minutes = amount(match[1]) * (hours ? 60 : 1) + (match[3] === 'media' ? 30 : match[3] === 'cuarto' ? 15 : 0)
    if (!Number.isSafeInteger(minutes) || minutes <= 0 || minutes > 10080 || (match[3] && !hours)) continue
    evidence.push({ minutes, start: match.index, end: match.index + match[0].length,
      text: String(text).slice(match.index, match.index + match[0].length) })
  }
  return evidence.length === 1 ? evidence[0] : null
}
