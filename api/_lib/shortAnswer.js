// «¿A qué hora?» → «5»; «¿para qué día?» → «31», «31/12», «el primero»; «¿cuánto antes?» → «10». Lo que falta lo pone la pregunta de Focus.
// Sin eso no se sabía que «5» era una hora: la IA la entendía bien y Focus la mostraba como un plan, para «Aplicar».
const plain = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const NUMBERS = { una: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, ocho: 8, nueve: 9, diez: 10, once: 11, doce: 12 }
const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'], DAYS = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo']
const word = Object.keys(NUMBERS).join('|')
// Lo que se dice antes de contestar, y lo que puede venir después: «mmm, tipo 5 porfa». «5 minutos» y «2 personas» no son una hora.
const lead = '^(\\W*(?:(?:m{2,}|e+h+|a+h+|bueno|ok|ya|dale|s[ií]|no s[eé]|no|creo(?: que)?|mejor|puede ser|ser[ií]a|p[oó]n(?:le|lo|la)?|que sea|digamos|perd[oó]n)[\\s,.]+){0,3})'
const about = '(?:(?:tipo|tip[ií]n|como|onda|aprox(?:imadamente)?|cerca de|alrededor de|m[aá]s o menos|masomenos|por ah[ií](?: por)?|a eso de|sobre)\\s+)?'
const after = '(?=\\s*(?:$|[,;!?\\n]|\\.(?!\\d)|(?:porfa(?:vor|s)?|por favor|gracias|nom[aá]s|mejor|po|en punto|est[aá] bien|estar[ií]a bien|me acomoda|(?:de|en) la (?:ma[nñ]ana|tarde|noche|madrugada)|del d[ií]a|[ap]\\.?\\s?m\\.?|pero|y(?!\\s+(?:media|cuarto|pico|\\d|diez|cinco|quince|veint|treinta|cuarenta|cincuenta)))(?![\\p{L}\\d])))'
const start = (body, more = '') => new RegExp(`${lead}${body}${more ? after.replace('(?:$|', `(?:$|${more}|`) : after}`, 'iu'), withHour = 'a las?\\s|en la\\s|\\d{1,2}[:.]\\d\\d'
const minutes = '(\\s*(?::|\\.)\\s*[0-5]\\d|\\s+y\\s+(?:media|cuarto|pico|[0-5]?\\d|cinco|diez|quince|veinte|veinticinco|treinta|cuarenta|cincuenta))?'
const HOUR = start(`${about}(?:las?\\s+)?(\\d{1,2}|${word})${minutes}(\\s*(?:hrs?|hs|h)\\.?|\\s+horas|\\s+o'?\\s?clock)?`), DIGITS = start(`${about}(?:las?\\s+)?([01]?\\d|2[0-3])([0-5]\\d)(?:\\s*(?:hrs?|hs|h|horas))?`)
const DATE = start('(?:el\\s+|d[ií]a\\s+|el\\s+d[ií]a\\s+)?(\\d{1,2})\\s?[/-]\\s?(\\d{1,2})(?:\\s?[/-]\\s?(\\d{4}|\\d{2}))?', withHour), DAY = start('(?:el\\s+|d[ií]a\\s+|el\\s+d[ií]a\\s+)?(\\d{1,2})', withHour)
const some = '(?:un[oa]s\\s+)?', LENGTH = start(`(?:con\\s+)?${about}${some}(\\d{1,3}|un(?=\\s+d)|${word}|media)(\\s*(?:hrs?|hs|h|horas?|horitas?|mins?|minutos?|minutitos?|d[ií]as?))?(\\s+y\\s+media)?`)

const SPELLED = start(about + '(hora\\s+y\\s+(?:media|cuarto)|(?:un\\s+)?cuarto\\s+de\\s+hora|(?:un\\s+)?par\\s+de\\s+hor(?:as|itas))')
const NAME = start('((?:(?:para|pa|pal|el|este|pr[oó]ximo|d[ií]a)\\s+)*)(\\p{L}{4,9})', withHour)
const SPAN = start('((?:unos?\\s+|unas\\s+)?(?:\\d{1,2}|un|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|media)\\s+(?:d[ií]as?|semanas?|mes(?:es)?|a[nñ]os?|semestres?|quincenas?|veces|clases|sesiones))')
const UNTIL = new RegExp(`${lead}(?=(?:el|la|\\d{1,2}\\s+de\\s+(?:${MONTHS.join('|')}|setiembre)|fin(?:es)?|principios?|mediados|navidad|a[nñ]o nuevo|ma[nñ]ana|pasado|${DAYS.join('|')}|mi[eé]rcoles|s[aá]bado|${MONTHS.join('|')}|setiembre)(?![\\p{L}]))`, 'iu')
const HALF = start('(?:(?:de|en|por)\\s+(?:la\\s+)?|la\\s+)?(ma[nñ]ana|tarde|noche|madrugada)')
const SPOT = new RegExp(`${lead}(?=(?:el|la|los|las|mi|su|tu|nuestra|nuestro|casa|una?)\\s+\\p{L}|casa\\W*$)`, 'iu')
/** Distancia de una letra: «juevs», «vierne». */
const almost = (one, other) => { if (Math.abs(one.length - other.length) > 1) return false; let i = 0; while (i < one.length && one[i] === other[i]) i++; return one.slice(i + (one.length >= other.length ? 1 : 0)) === other.slice(i + (other.length >= one.length ? 1 : 0)) }
/** «A las 7», «7 y media» o «dos horas», dicho como cuándo termina: «hasta las 7», «dura dos horas». */
export function asEnd(text) {
  if (/\b(?:hasta|termin|acab|finaliz)/.test(plain(text))) return text
  return SPELLED.test(text) || /^\s*(?:h|min)/i.test(text.match(LENGTH)?.[3] || '') ? fullAnswer(text, '¿Cuánto dura?')
    : fullAnswer(text, '¿A qué hora?').replace(new RegExp(`(^|[\\s,])a (las?\\s+(?:\\d|(?:${word})(?![\\p{L}])))`, 'iu'), '$1hasta $2')
}
/** La respuesta como se diría entera. Si la pregunta no era de eso, o ya se entiende, queda igual. */
export function fullAnswer(answer, question) {
  const text = String(answer ?? ''), whole = String(question || '')
  if (!text.trim() || text.length > 200 || !/\?\s*$/.test(whole)) return text
  const asks = plain(whole.slice(Math.max(whole.lastIndexOf('¿'), 0))), hour = /\bque hora\b/.test(asks), day = /\bque (?:dia|fecha)\b|\bcuando\b/.test(asks)
  const put = (match, said) => `${match[1]}${said}${text.slice(match[0].length)}`
  // «¿Hasta cuándo?» → «dos semanas», «marzo», «el 31»: sin el «por» o el «hasta», quedaba repitiéndose sin término.
  if (/\bhasta (?:cuando|que (?:dia|fecha|mes))\b/.test(asks)) {
    const span = text.match(SPAN); if (span) return put(span, `por ${span[2]}`)
    const dated = fullAnswer(text, '¿Qué día?'), until = dated.match(UNTIL)
    return until ? `${until[1]}hasta ${dated.slice(until[1].length)}` : text
  }
  // «¿Hasta qué hora?» → «a las 7», «7 y media»: es cuándo termina, y no cuándo empieza.
  if (/\bhasta que hora\b/.test(asks) && !/\b(?:desde|a|de) que hora\b/.test(asks)) return asEnd(text)
  // «¿Dónde es?» → «la oficina»: en la oficina.
  if (/^\W*(?:y )?(?:en )?donde\b/.test(asks) && text.trim().split(/\s+/).length <= 6) { const spot = text.match(SPOT); if (spot) return `${spot[1]}en ${text.slice(spot[1].length)}` }
  // «¿De la mañana o de la noche?» → «20», «mañana». Ese «mañana» no es el día siguiente.
  if (!hour && /\b(?:am o pm|de la (?:manana|tarde) o\b)/.test(asks)) {
    const half = text.match(HALF)
    return half ? put(half, `de la ${half[2]}`) : fullAnswer(text, '¿A qué hora?')
  }
  if (day) {
    const date = text.match(DATE), [, , at, month, year] = date || []
    if (date && at >= 1 && at <= 31 && month >= 1 && month <= 12) return put(date, `el ${Number(at)} de ${MONTHS[month - 1]}${year ? ` de ${year.length === 2 ? `20${year}` : year}` : ''}`)
    if (!hour) {
      const only = text.match(DAY); if (only && only[2] >= 1 && only[2] <= 31) return put(only, `el ${Number(only[2])}`)
      const first = text.match(start('(?:el\\s+)?primero(\\s+de\\s+\\p{L}+)?')); if (first) return put(first, `el 1${first[2] || ''}`)
      const later = text.match(start('pasado')); if (later) return put(later, 'pasado mañana')
      const week = text.match(start('(?:de\\s+)?hoy\\s+en\\s+(?:ocho|8)(?:\\s+d[ií]as)?')); if (week) return put(week, 'en una semana')
      // «El juevs»: a «¿para qué día?», no puede ser otra cosa.
      const [found, , before = '', said = ''] = text.match(NAME) || [], name = said && !DAYS.some(own => plain(own) === plain(said)) ? DAYS.find(own => almost(plain(said), plain(own))) : null
      if (name) return put([found, `${text.match(NAME)[1]}${before}`], name)
    }
    return text
  }
  if (hour) {
    const digits = text.match(DIGITS); if (digits) return put(digits, `a las ${Number(digits[2])}:${digits[3]}`)
    const found = text.match(HOUR), value = found && (NUMBERS[found[2].toLowerCase()] ?? Number(found[2]))
    // «Dos horas» dura; «17 horas» es a las 17.
    if (found && value <= 24 && !(/horas/i.test(found[4] || '') && value < 13)) return put(found, `a la${value === 1 ? '' : 's'} ${found[2]}${found[3] || ''}`)
    return text
  }
  // «¿Cuánto antes?» → «10», «una hora». «¿Cuánto dura?» → «2», «90». «¿Cuánto más?» → «45».
  const before = /\bcuant[oa]s? (?:tiempo |minutos |rato )?antes\b|\bcuant[oa] (?:tiempo |anticipacion)|\banticipacion\b/.test(asks) && /\b(?:antes|anticipacion|avis\w*|recuerd\w*)\b/.test(asks), more = /\bcuanto (?:tiempo )?(?:mas|menos)\b|\bcuant[oa]s? (?:horas |minutos |tiempo )?(?:quieres que )?(?:l[oa]s? |te l[oa]s? )?(?:alarg|acort|extiend|agreg|sum)/.test(asks), lasts = more || /\bcuant[oa]s?\b/.test(asks) && /\b(?:dur\w*|demor\w*|tom\w*|tiempo|horas|minutos)\b/.test(asks)
  // «Alarga la natación» → «¿cuánto quieres que dure?» → «dos horas»: dos horas en total. Se le sumaban a lo que ya duraba.
  const whole1 = !before && !more && /\bdur/.test(asks) && !/\bcada\b/.test(asks) && !/\b(?:dur|mas|menos|total)/.test(plain(text)) ? 'dura ' : '', early = before && !/\bantes\b/.test(plain(text)) ? ' antes' : ''
  // «1:30» y «tres cuartos de hora», si preguntó cuánto.
  const clock = (before || lasts) && text.match(start('(\\d):([0-5]\\d)')), quarters = (before || lasts) && text.match(start('tres cuartos(?:\\s+de\\s+hora)?'))
  if (clock) return put(clock, `${whole1}${clock[2]} ${clock[2] === '1' ? 'hora' : 'horas'} y ${clock[3]} minutos${early}`)
  if (quarters) return put(quarters, `${whole1}45 minutos${early}`)
  const spelled = (before || lasts) && text.match(SPELLED); if (spelled) return put(spelled, `${whole1}${spelled[2]}${early}`)
  const length = (before || lasts) && text.match(LENGTH), many = length && (/media/i.test(length[2]) ? 0.5 : /^un$/i.test(length[2]) ? 1 : NUMBERS[length[2].toLowerCase()] ?? Number(length[2]))
  if (!length || more && length[4] && !(many < 4)) return text
  const written = length[3]?.trim() || (/\bcuantos minutos\b/.test(asks) && many >= 1 ? 'minutos' : ''), unit = (written && (/^h/i.test(written) && !/hora/i.test(written) ? many === 1 ? 'hora' : 'horas' : written)) || (many === 0.5 || many < (before || more ? 4 : 9) ? many === 1 || many === 0.5 ? 'hora' : 'horas' : 'minutos')
  return put(length, `${whole1}${length[2]} ${unit}${length[4] || ''}${early}`)
}
