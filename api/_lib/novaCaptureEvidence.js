// Evidence for validation and repair, never a replacement for model actions.
// Keep the original utterance intact: only the matching copy folds spelling.
const words = ['cero','una','dos','tres','cuatro','cinco','seis','siete','ocho','nueve','diez','once','doce']
const hourWord = `(?:\\d{1,2}|${words.slice(1).join('|')}|uno)`
// «A las 5 y veinte», «a las 6 menos diez»: los minutos en palabras. Se leían las 5 en punto, y Focus dudaba de la hora que se le dijo.
const minuteWord = { cinco: 5, diez: 10, quince: 15, veinte: 20, veinticinco: 25, treinta: 30, 'treinta y cinco': 35, cuarenta: 40, 'cuarenta y cinco': 45, cincuenta: 50, 'cincuenta y cinco': 55 }
const pastHour = new RegExp(`\\b((?:las?|tipo)\\s+${hourWord})\\s+y\\s+(${Object.keys(minuteWord).sort((a, b) => b.length - a.length).join('|')})\\b(?!\\s*(?:[a-z]*mente|personas?|minutos?|mins?|horas?|mil|lucas?|pesos?|dias?|semanas?|de (?:enero|febrero|marzo|abril|mayo|junio|julio|agosto|sept?iembre|octubre|noviembre|diciembre))\\b)`, 'g')
const toHour = new RegExp(`\\b(?:las?|tipo)\\s+(${hourWord})\\s+menos\\s+(cuarto|cinco|diez|quince|veinte|veinticinco|5|10|15|20|25)\\b(?!\\s*(?:personas?|minutos?|mins?|horas?|pesos?|lucas?))`, 'g')
// «Atrasa la once media hora»: la once es la comida. La hora es «las once».
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\b(la|mi|tu|su|una|esa|esta|otra|nuestra) once\b/g, '$1 merienda')
  .replace(/\b([ap])\s*\.\s*m\.?/g, '$1m').replace(pastHour, (_, hour, extra) => `${hour} y ${minuteWord[extra]}`).replace(toHour, '$2 para las $1')
const hourOf = word => /^\d/.test(word) ? Number(word) : word === 'uno' ? 1 : words.indexOf(word)
// «12 de la noche» es medianoche y «1 de la noche» es la madrugada, no las 13.
function withPeriod(hour, period) {
  const base = hour % 12
  if (/noche/.test(period)) return base < 6 ? base : base + 12
  return base + (/pm|tarde/.test(period) ? 12 : 0)
}
// «Clase 5 a 7», «turno 8 a 20»: así se escribe a la rápida, y se contestaba «¿A qué hora?». «El viernes 1 a las 5» es una fecha y
// una hora; «capítulos 5 a 7», «de 3 a 5 años» y «ganaron 3 a 1» no son horas.
const notAnHour = /^(?:el|dia|los|del|de|desde|entre|las?|numero|nro|pisos?|piezas?|salas?|capitulos?|cap|paginas?|pag|ejercicios?|unidad(?:es)?|guias?|preguntas?|temas?|partes?|modulos?|grupos?|ruta|linea|(?:gan|perd|empat)\w*|vamos|iban?|van)$/
const weekdayName = /^(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)$/
// «Clase 3 a las 5», «ensayo 2 a las 12»: el 3 es su número. «Clase 5 a 7» sí es un tramo.
const serial = /^(?:clases?|sesion|ensayo|pruebas?|control|examen|certamen|solemne|taller|reunion|junta|partido|leccion|ayudantia|semana|ronda|fecha|etapa|fase|dosis|entrega|tarea|episodio|terapia|practica|laboratorio|charla|entrevista|cita|visita|vuelta|cuota)$/
// «Entre 4 y 5 paso a buscar a Leo», «5 a 7 vuelta a casa»: en singular no cuentan nada.
const counted = /^\s*(?:%|°|(?:anos?|personas?|mil|lucas?|pesos?|km|kilometros?|cuadras?|metros|mts?|minutos?|mins?|horas?|dias?|semanas?|mes(?:es)?|kilos?|kg|gramos?|gr|veces|vueltas|puntos|goles?|hojas?|paginas?|niveles|pisos?|pasos|estaciones?|repeticiones|series|alumnos?|ninos?|invitados?|de (?:enero|febrero|marzo|abril|mayo|junio|julio|agosto|sept?iembre|octubre|noviembre|diciembre))\b)/
export function bareRanges(text) {
  const value = norm(text), at = (hour, digits, word) => (Number(hour) % 12) * 60 + Number(digits || (word === 'media' ? 30 : word ? 15 : 0))
  return [...value.matchAll(/(?<![\w:.,$#])(\d{1,2})(?:[:.]([0-5]\d)|\s+y\s+(media|cuarto))?(?:\s*(?:am|pm|hrs?))?\s+a\s+(las?\s+)?(\d{1,2})(?:[:.]([0-5]\d)|\s+y\s+(media|cuarto))?(?![\w:]|[.,]\d)/g)].filter(m => {
    const word = value.slice(0, m.index).match(/([a-z]+)\s*$/)?.[1] || ''
    return Number(m[1]) <= 24 && Number(m[5]) <= 24 && m[1] !== m[5] && !notAnHour.test(word) && !(m[4] && (weekdayName.test(word) || serial.test(word))) && !counted.test(value.slice(m.index + m[0].length))
  }).map(m => ({ index: m.index, end: m.index + m[0].length, from: at(m[1], m[2], m[3]), to: at(m[5], m[6], m[7]) }))
}
/**
 * La hora que quedó dicha sin lugar a dudas. «A las 4:30» puede ser de la mañana o de
 * la tarde igual que «a las 4»: el teléfono escribe así lo que se dicta. Solo «04:30»,
 * «16:30» o un «de la tarde» lo dejan claro. `clock24`: texto de Focus, que usa 24 horas.
 */
export function explicitClockEvidence(text, { clock24 = false } = {}) {
  const value = norm(text)
  const pattern = new RegExp(`\\b((?:a las?|tipo|(?:cerca|alrededor|eso) de las?|pasad[oa]s las?|(?:sobre|como) las?)\\s+)?(${hourWord})(?::([0-5]\\d)|\\s+y\\s+(media|cuarto)(?=\\s*(?:am|pm|de la (?:manana|madrugada|tarde|noche)|en punto)?\\b))?\\s*(am|pm|de la manana|de la madrugada|de la tarde|de la noche)?\\b`, 'g')
  const clocks = [], bare = bareRanges(text)
  for (const match of value.matchAll(pattern)) {
    // «7 a 9 pm»: las 9 de la noche es cuando termina.
    if (bare.some(range => match.index > range.index && match.index < range.end)) { clocks.push(null); continue }
    // «A las 9 y media de la noche» también lo dice entero.
    const half = match[4] ? match[4] === 'media' ? '30' : '15' : null, minutes = match[3] || half || '00', period = match[5]
    if (!match[1] && !match[3] && !period) continue
    const before = value.slice(0, match.index), after = value.slice(match.index + match[0].length)
    // «20 para las 9», «las 20 y media», «de 4 a 5 pm», «hasta las 11 pm»: esa
    // cifra no es por sí sola la hora de inicio, así que no puede contradecirla.
    if (/^\s*(?:horas?\s+|hrs?\s+)?(?:y\s+(?:media|cuarto|pico|\d{1,2}\b(?!\s*(?:horas?|minutos?|:)))|[0-5]\d\b|\.[0-5]\d\b|(?:minutos?\s+)?(?:para|pa)\s+las?\s+(?:\d|[a-z]+\b))/.test(after)
      || /\b(?:para|pa|hasta|antes de|despues de)\s+(?:las?\s+)?$/.test(before)
      || new RegExp(`\\b(?:de|desde|entre)\\s+(?:las?\\s+)?${hourWord}(?::[0-5]\\d|\\s+y\\s+(?:media|cuarto))?\\s*(?:am|pm)?\\s+(?:a|y|hasta)\\s+(?:las?\\s+)?$`).test(before + (match[1] || ''))) { clocks.push(null); continue }
    let hour = hourOf(match[2])
    if (period) {
      if (hour < 1 || hour > 12) continue
      hour = withPeriod(hour, period)
    } else if (hour <= 12 && (!match[3] || !clock24 && !/^0/.test(match[2]))) { clocks.push(null); continue } // Ambiguous starts must not turn a range end into the start.
    if (hour > 23) continue
    clocks.push(`${String(hour).padStart(2, '0')}:${minutes}`)
  }
  return clocks.length === 1 ? clocks[0] : null
}

/**
 * Horas de reloj nombradas en el texto, en minutos de una esfera de 12 horas:
 * sirve para reconocer que una hora la dijo la persona, no para elegirla.
 */
export function clockMentions(text) {
  // «a las 20 para las 10» es 9:40: ese primer «las» no nombra las 20 horas.
  const value = norm(text).replace(/\blas?\s+((?:cuarto|cinco|diez|quince|veinte|veinticinco|5|10|15|20|25)\s+(?:minutos\s+)?(?:para|pa)\s+las?\s)/g, '$1'), found = []
  const minutesOf = (mm, extra) => Number(mm || (extra === 'media' ? 30 : extra === 'cuarto' ? 15 : /^\d+$/.test(extra || '') ? extra : 0))
  const pattern = new RegExp(`(?:\\b(cuarto|cinco|diez|quince|veinte|veinticinco|5|10|15|20|25)\\s+(?:minutos\\s+)?(?:para|pa)\\s+)?(\\blas?\\s+|\\btipo\\s+)?\\b(${hourWord})(?:[:.]([0-5]\\d))?(?:\\s+y\\s+(media|cuarto|\\d{1,2}(?!\\s*(?:horas?|minutos?))))?\\s*(am\\b|pm\\b|hrs?\\b|de la (?:manana|madrugada|tarde|noche)\\b|del (?:medio ?)?dia\\b)?`, 'g')
  for (const match of value.matchAll(pattern)) {
    // «Guitarra 7 y media», «el lunes a primera hora, 8 y media»: también es una hora. «En 2 y media horas», «dura 1 y media» o «de 8 a 3 y media», no.
    const isBare = /^(?:media|cuarto)$/.test(match[5] || '') && !/(?:^|[^a-z])(?:de|desde|entre|a|hasta|en|por|durante|cada|unas?|unos|como|casi|dura|duran|dure|son|mas|menos|otras?|x|y)\s*$/.test(value.slice(0, match.index))
      && !/^\s*(?:horas?|hrs?|h|minutos?|mins?|kilos?|kg|gramos?|litros?|metros?|mts?|km|kilometros?|cuadras?|vueltas?|paginas?|anos?|meses|semanas?|dias?|tazas?|docenas?|mil|millones|veces|puntos?|porciones|pastillas?|cucharad[a-z]*)\b/.test(value.slice(match.index + match[0].length))
    if (!match[2] && !match[4] && !match[6] && !isBare) continue
    if (/^hrs?$/.test(match[6] || '') && (/\b(?:en|por|durante|dentro de|unas?|como)\s+$/.test(value.slice(0, match.index)) || /^\s+mas\b/.test(value.slice(match.index + match[0].length)))) continue
    const hour = hourOf(match[3])
    if (hour > 24) continue
    const early = { cuarto: 15, cinco: 5, diez: 10, quince: 15, veinte: 20, veinticinco: 25 }[match[1]] ?? Number(match[1] || 0)
    found.push(((hour % 12) * 60 + minutesOf(match[4], match[5]) - early + 720) % 720)
  }
  for (const word of value.match(/\b(?:mediodia|medio dia|medianoche)\b/g) || []) if (word) found.push(0)
  return found
}
export const saysClock = (text, time) => {
  const [hour, minute] = String(time).split(':').map(Number)
  return clockMentions(text).includes((hour % 12) * 60 + minute)
}

/** Tramos dichos («de nueve a once», «desde las 8:30 hasta las 10», «entre 9 y 10»), en minutos de la esfera. */
export function clockRanges(text) {
  const minuteWords = '(?:[:.]([0-5]\\d)|\\s+y\\s+(media|cuarto))?', period = '(?:\\s*(?:am|pm|hrs?)\\b|\\s+de la (?:manana|tarde|noche|madrugada))?'
  // «Reunión a las 16 a 18» también es un tramo; «a las 4 a dos cuadras», no.
  const range = new RegExp(`\\b(?:(?:de|desde|entre)\\s+(?:las?\\s+)?(${hourWord})${minuteWords}${period}\\s+(?:a|y|hasta)|a\\s+las?\\s+(${hourWord})${minuteWords}${period}\\s+a)\\s+(?:las?\\s+)?(${hourWord})${minuteWords}(?![\\w:])`, 'g')
  const at = (hour, digits, word) => (hourOf(hour) % 12) * 60 + Number(digits || (word === 'media' ? 30 : word ? 15 : 0))
  // «Entre 2 y 3 horas» es lo que dura y «entre 5 y 7 personas», cuántas son; «entre 14 y 16 horas» sí son horas del reloj.
  const value = norm(text), isClock = m => { const rest = value.slice(m.index + m[0].length); return !counted.test(rest) || /^\s+horas?\b/.test(rest) && hourOf(m[1] || m[4]) > 12 }
  return [...[...value.matchAll(range)].filter(isClock).map(m => ({ from: m[1] ? at(m[1], m[2], m[3]) : at(m[4], m[5], m[6]), to: at(m[7], m[8], m[9]) })), ...bareRanges(text).map(({ from, to }) => ({ from, to }))]
}
/** «Entre 10 y 11 llamo a Ana»: la hora ya está dicha, aunque no sea una sola. */
export const saysBetween = text => /\bentre\b/.test(norm(text)) && clockRanges(text).length > 0
/** «Como a las 7 u 8», «tipo una o dos»: más o menos a esa hora. «A las 7 o a las 9» son dos horas para elegir. */
export const saysAround = text => [...norm(text).matchAll(new RegExp(`\\b(?:las?|tipo)\\s+(${hourWord})\\s+[ou]\\s+(?:las?\\s+)?(${hourWord})\\b(?![:.]\\d)`, 'g'))]
  .some(([all, one, other]) => hourOf(other) === hourOf(one) % 12 + 1 && !counted.test(norm(text).slice(norm(text).indexOf(all) + all.length)))
/** «De nueve a once estudio»: también dijo la hora en que empieza. */
export const saysStart = (text, time) => {
  if (saysClock(text, time)) return true
  const [hour, minute] = String(time).split(':').map(Number)
  return clockRanges(text).some(range => range.from === (hour % 12) * 60 + minute)
}
/** «Entro a las 9 y salgo a las 6»: la segunda hora es el término, no otra actividad. */
export const saysEnd = (text, time, duration) => {
  const [hour, minute] = String(time).split(':').map(Number), end = (hour * 60 + minute + duration) % 720
  return clockMentions(text).includes(end) || clockRanges(text).some(range => range.to === end)
}

/**
 * La cláusula nombra una sola hora completa («dsp como a las 12») y la elegida
 * es otra. Calla ante cualquier cosa que pueda mover esa hora («las 8 y diez»,
 * «media hora antes de las 6», «hasta las 9»).
 */
export function contradictsClock(clause, time) {
  const value = norm(clause)
  if (/\b(?:antes|despues de|hasta|desde|entre|termin(?!al(?:es)?\b)\w*|dura\w*|minut\w*|mins?|horas?|horitas?|hrs?|menos|para las?|pa las?)\b/.test(value)) return false
  const rest = new RegExp(`\\b(?:las?|tipo)\\s+${hourWord}(?:[:.][0-5]\\d)?(?:\\s+y\\s+(?:media|cuarto))?(?!\\s*(?:y\\b|con\\s+\\d|en\\s+\\d|o\\b|a\\s+las?\\b|pico|\\d|(?:cinco|diez|quince|veinte|veinticinco|treinta|cuarenta|cincuenta)\\b))`)
  return rest.test(value) && clockMentions(clause).length === 1 && !saysClock(clause, time)
}

// Existing product rule: an undated personal capture is today, only if still
// upcoming. An unresolved date expression disables that default.
export function personalCaptureEvidence(text, context) {
  const value = norm(text).trim()
  if (!context?.todayISO || /[?¿;\n]|\b(?:no|nunca|jamas|quizas|tal vez|a lo mejor|creo|duda|podria|pensando|si|o|pero|borra\w*|elimina\w*|tarea|avisa\w*|recuerda\w*|acuerda\w*)\b/.test(value)) return null
  if (!/^(?:(?:hoy(?: dia)?|manana|pasado manana)\s+)?(?:te\s+)?(?:tengo(?: que)?|debo|necesito|voy|salgo|me voy)\s+\S/.test(value)) return null
  const time = explicitClockEvidence(value)
  if (!time) return null
  // «la prueba de mañana» nombra la prueba, no el día de esta actividad.
  if (/\bde manana\b/.test(value)) return null
  let dateISO, source
  if (/\bpasado manana\b/.test(value)) { dateISO = context.dayAfter; source = 'explicit' }
  else if (/\bmanana\b/.test(value.replace(/de la manana/g, ''))) { dateISO = context.tomorrow; source = 'explicit' }
  else if (/\bhoy\b/.test(value)) { dateISO = context.todayISO; source = 'explicit' }
  else {
    if (/\b(?:ayer|lunes|martes|miercoles|jueves|viernes|sabado|domingo|dia|semana|mes|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre|proxim\w*|otra|ese|entonces)\b|\d{4}-\d{2}-\d{2}|\d{1,2}[/.-]\d{1,2}/.test(value)) return null
    dateISO = context.todayISO; source = 'default_today'
    // Dicho de tarde o de noche, «a la 1 de la madrugada» es la que viene.
    if (time < '06:00' && context.currentTime24 >= '12:00') { dateISO = context.tomorrow; source = 'next_small_hours' }
  }
  if (!dateISO) return null
  return { time, dateISO, source, elapsed: dateISO < context.todayISO || dateISO === context.todayISO && time <= context.currentTime24 }
}
