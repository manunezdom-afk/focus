// Las apps hasta la build 121 guardan cuándo termina algo solo si lo dice el mismo mensaje, o si la persona lo revisó antes de
// aplicar. «Turnos de 8 a 20», «¿qué día empiezan?», «el lunes»: quedaban sin término, y nadie lo decía. Son las mismas reglas de
// `NovaActionNormalizer.explicitEndPatterns` y `acceptsSaidEnd`; si allá cambian, aquí también.
const hour = String.raw`(?:\d{1,2}(?::\d{2})?|una|uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)(?:\s+y\s+(?:media|cuarto))?`
const period = String.raw`(?:\s*(?:[ap]\.?\s?m\.?|hrs?)|\s+de\s+la\s+(?:mañana|manana|tarde|noche|madrugada))?`
const ends = [String.raw`\b(?:de|desde|entre)\s+(?:la?s?\s+)?${hour}${period}\s+(?:a|y|hasta)\s+(?:la?s?\s+)?${hour}(?![\w:])`, String.raw`\b\d{1,2}(?::\d{2})?\s*(?:[ap]\.?\s*m\.?)?\s+a\s+(?:la?s?\s+)?\d{1,2}(?::\d{2})?(?![\w:])`,
  String.raw`\bhasta\s+(?:como\s+)?(?:a\s+)?(?:la?s?\s+)?${hour}(?![\w:])`, String.raw`\b(?:salgo|sale|salimos|termin(?!al(?:es)?\b)\w*|acab\w*)\s+(?:como\s+)?a\s+las?\s+${hour}(?![\w:])`,
  String.raw`\b\d{1,3}\s*(?:h|hs|hrs|min|minutos?|horas?)\b`, String.raw`\b(?:un|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|media|medio)\s+(?:hora|horas|horitas?|min|minutos?)\b`, String.raw`\bhora\s+y\s+media\b`].map(source => new RegExp(source))
const saysEnd = text => ends.some(pattern => pattern.test(String(text || '').toLowerCase()))
const yes = /^\W*(?:s[ií]p?o?|ya|dale|ok(?:ay|ey)?|vale|claro|buen[oa]|perfect[oa]|genial|excelente|hazlo|(?:ag[eé]nda|an[oó]ta|gu[aá]rda|p[oó]n|d[eé]ja)(?:me)?l[oa]s?|me (?:gusta|sirve|tinca|parece|acomoda)|por ?fa(?:vor)?)(?![\wáéíóúñ])/i

/** Si esa app va a guardar el término que manda el servidor con este mensaje. `build`: `null` es la web, que lo guarda siempre. */
export function appKeepsEnd(message, offer, build) {
  const text = String(message || '')
  if (!build || build >= 122 || saysEnd(text)) return true
  return build >= 120 && text.length <= 60 && yes.test(text) && saysEnd(String(offer || '').replace(/\S+\s+(?:min(?:utos?)?|horas?)\s+antes\b/gi, ''))
}
