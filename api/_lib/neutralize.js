// Red de seguridad anti-voseo sobre el texto que Nova le muestra al usuario
// (el system prompt ya pide español neutro; esto corrige lo que se escape).
//
// IMPORTANTE — límites de palabra: los patrones se escriben con `\b` por
// legibilidad, pero en JS `\b` es ASCII-only: una vocal acentuada NO cuenta
// como carácter de palabra. Consecuencias del `\b` crudo (bug real):
//   - `/\bagendá\b/` nunca matcheaba "agendá " (no hay límite entre "á" y el
//     espacio) → "Agendá… mirá… hacé… acá…" pasaban sin tocar;
//   - sí matcheaba dentro de "hacés" ("hacé"+"s") → "hazs", "decís" → "dis";
//   - `/\bsos\b/` matcheaba dentro de "ésos" → "éeres".
// Por eso `compile()` reemplaza el `\b` inicial/final por lookarounds Unicode
// (`\p{L}`), que tratan las letras acentuadas como letras.
const WORD_START = '(?<![\\p{L}\\p{N}_])'
const WORD_END = '(?![\\p{L}\\p{N}_])'

const RAW_PAIRS = [
  [/\bagend(a|á)lo\b/, 'agéndalo'], [/\bagendá(s?)\b/, 'agenda$1'],
  [/\bagregalo\b/, 'agrégalo'], [/\bagregá(s?)\b/, 'agrega$1'],
  [/\bbuscá(s?)\b/, 'busca$1'], [/\bbuscalo\b/, 'búscalo'],
  [/\bejecutá(s?)\b/, 'ejecuta$1'], [/\bejecutalo\b/, 'ejecútalo'],
  [/\bselecciona?lo\b/, 'selecciónalo'], [/\bseleccioná(s?)\b/, 'selecciona$1'],
  // "pedí / preferí / incluí / sugerí" a secas NO se reescriben: son
  // homógrafos del pretérito en 1ª persona ("incluí el recordatorio" = yo
  // lo incluí), que Nova usa legítimamente. Solo la forma voseante
  // inequívoca en -ís.
  [/\bpedís\b/, 'pides'], [/\bpedilo\b/, 'pídelo'],
  [/\bconectá(s?)\b/, 'conecta$1'],
  [/\bpreferís\b/, 'prefieres'],
  [/\bincluís\b/, 'incluyes'],
  [/\btenelo\b/, 'tenlo'], [/\btenélo\b/, 'tenlo'],
  [/\btratalos\b/, 'trátalos'],
  [/\bhacé\b/, 'haz'], [/\bhacelo\b/, 'hazlo'],
  [/\bproponé\b/, 'propón'], [/\bproponés\b/, 'propones'], [/\bproponelo\b/, 'propónlo'],
  [/\bsumá(s?)\b/, 'suma$1'],
  [/\bavisá(s?)\b/, 'avisa$1'], [/\bavisame\b/, 'avísame'],
  [/\bsugerís\b/, 'sugieres'],
  [/\bdecile\b/, 'dile'], [/\bdecime\b/, 'dime'], [/\bdecí\b/, 'di'], [/\bdecís\b/, 'dices'],
  [/\bponé\b/, 'pon'], [/\bponés\b/, 'pones'], [/\bponelo\b/, 'ponlo'], [/\bponete\b/, 'ponte'],
  [/\bdejá(s?)\b/, 'deja$1'], [/\bdejalo\b/, 'déjalo'],
  [/\bmové\b/, 'mueve'], [/\bmovés\b/, 'mueves'], [/\bmovelo\b/, 'muévelo'], [/\bmovelas\b/, 'muévelas'],
  [/\bborrá(s?)\b/, 'borra$1'], [/\bborralo\b/, 'bórralo'],
  [/\brevisá(s?)\b/, 'revisa$1'],
  [/\bmirá\b/, 'mira'],
  [/\bfijate\b/, 'fíjate'],
  [/\bpensá\b/, 'piensa'],
  [/\bandá\b/, 've'],
  [/\bdisfrutá\b/, 'disfruta'],
  [/\bquerés\b/, 'quieres'], [/\bquer(é|e)s\b/, 'quieres'],
  [/\bpodés\b/, 'puedes'],
  [/\btenés\b/, 'tienes'],
  [/\bsabés\b/, 'sabes'],
  [/\bhacés\b/, 'haces'],
  [/\bvenís\b/, 'vienes'],
  [/\bsos\b/, 'eres'],
  [/\bvivís\b/, 'vives'],
  [/\breferís\b/, 'refieres'],
  [/\bsentís\b/, 'sientes'],
  [/\bmandás\b/, 'mandas'],
  [/\bpensás\b/, 'piensas'],
  [/\bmirás\b/, 'miras'],
  [/\bmetés\b/, 'metes'],
  [/\btocás\b/, 'tocas'],
  [/\babrís\b/, 'abres'],
  [/\bnecesitás\b/, 'necesitas'],
  [/\bcreés\b/, 'crees'],
  [/\bdale\b/, 'claro'],
  [/\bche\b/, ''],
  [/\bacá\b/, 'aquí'],
  // "allá" NO se reescribe: es español neutro ("más allá del viernes").
  [/\bno tengo un evento\b/, 'no tienes un evento'],
  [/\bno tengo ningún evento\b/, 'no tienes ningún evento'],
  [/\btengo un evento\b/, 'tienes un evento'],
  [/\btengo una? (clase|reunión|tarea|cita|llamada)\b/, 'tienes una $1'],
  [/\bmi (clase|reunión|tarea|cita|llamada|agenda|calendario)\b/, 'tu $1'],
]

function compile(re) {
  const source = re.source
    .replace(/^\\b/, WORD_START)
    .replace(/\\b$/, WORD_END)
  return new RegExp(source, 'giu')
}

const PAIRS = RAW_PAIRS.map(([re, rep]) => [compile(re), rep])

const isAllUpper = (s) => s.length > 1 && s === s.toLocaleUpperCase('es') && s !== s.toLocaleLowerCase('es')

// Reemplazo que conserva la forma del original: "Agendá" → "Agenda",
// "TENÉS" → "TIENES". La sigla "SOS" (emergencia) no es voseo: se deja.
function replaceKeepingCase(text, re, rep) {
  return text.replace(re, (match, ...rest) => {
    if (match === 'SOS') return match
    const groups = rest.slice(0, -2)
    let out = rep.replace(/\$(\d)/g, (_, n) => groups[Number(n) - 1] ?? '')
    if (!out) return out
    if (isAllUpper(match)) return out.toLocaleUpperCase('es')
    const first = match[0]
    if (first !== first.toLocaleLowerCase('es')) {
      out = out[0].toLocaleUpperCase('es') + out.slice(1)
    }
    return out
  })
}

// `keepNewlines: true` colapsa solo espacios horizontales — para replies que
// ya traen saltos de línea intencionales (reply + "\n\n" + pregunta).
export function neutralizeSpanish(text, { keepNewlines = false } = {}) {
  if (!text || typeof text !== 'string') return text
  let out = text
  for (const [re, rep] of PAIRS) out = replaceKeepingCase(out, re, rep)
  return keepNewlines
    ? out.replace(/[^\S\n]+/g, ' ').replace(/ ?\n ?/g, '\n').trim()
    : out.replace(/\s+/g, ' ').trim()
}

export function safeParseAssistantJSON(rawText) {
  const txt = String(rawText || '').trim()
  const m = txt.match(/\{[\s\S]*\}/)
  if (!m) throw new Error('no_json_object_found')
  const candidate = JSON.parse(m[0])
  if (!candidate || typeof candidate !== 'object') throw new Error('invalid_json_shape')
  if (typeof candidate.reply !== 'string') throw new Error('missing_reply')
  if (!Array.isArray(candidate.actions)) candidate.actions = []
  candidate.reply = neutralizeSpanish(candidate.reply)
  return candidate
}
