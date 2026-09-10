// Evidence for validation and repair, never a replacement for model actions.
// Keep the original utterance intact: only the matching copy folds spelling.
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
  .replace(/\b([ap])\s*\.\s*m\.?/g, '$1m')
const words = ['cero','una','dos','tres','cuatro','cinco','seis','siete','ocho','nueve','diez','once','doce']
export function explicitClockEvidence(text) {
  const value = norm(text)
  const number = `(?:\\d{1,2}|${words.slice(1).join('|')}|uno)`
  const pattern = new RegExp(`\\b(a las?\\s+)?(${number})(?::([0-5]\\d))?\\s*(am|pm|de la manana|de la madrugada|de la tarde|de la noche)?\\b`, 'g')
  const clocks = []
  for (const match of value.matchAll(pattern)) {
    if (!match[1] && !match[3] && !match[4]) continue
    let hour = /^\d/.test(match[2]) ? Number(match[2]) : match[2] === 'uno' ? 1 : words.indexOf(match[2])
    if (match[4]) {
      if (hour < 1 || hour > 12) continue
      hour = hour % 12 + (/pm|tarde|noche/.test(match[4]) ? 12 : 0)
    } else if (!match[3] && hour <= 12) { clocks.push(null); continue } // Ambiguous starts must not turn a range end into the start.
    if (hour > 23) continue
    clocks.push(`${String(hour).padStart(2, '0')}:${match[3] || '00'}`)
  }
  return clocks.length === 1 ? clocks[0] : null
}

// Existing product rule: an undated personal capture is today, only if still
// upcoming. An unresolved date expression disables that default.
export function personalCaptureEvidence(text, context) {
  const value = norm(text).trim()
  if (!context?.todayISO || /[?¿;\n]|\b(?:no|nunca|jamas|quizas|tal vez|a lo mejor|creo|duda|podria|pensando|si|o|pero|borra\w*|elimina\w*|tarea|avisa\w*|recuerda\w*|acuerda\w*)\b/.test(value)) return null
  if (!/^(?:(?:hoy(?: dia)?|manana|pasado manana)\s+)?(?:te\s+)?(?:tengo(?: que)?|debo|necesito|voy|salgo|me voy)\s+\S/.test(value)) return null
  const time = explicitClockEvidence(value)
  if (!time) return null
  let dateISO, source
  if (/\bpasado manana\b/.test(value)) { dateISO = context.dayAfter; source = 'explicit' }
  else if (/\bmanana\b/.test(value.replace(/de la manana/g, ''))) { dateISO = context.tomorrow; source = 'explicit' }
  else if (/\bhoy\b/.test(value)) { dateISO = context.todayISO; source = 'explicit' }
  else {
    if (/\b(?:ayer|lunes|martes|miercoles|jueves|viernes|sabado|domingo|dia|semana|mes|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre|proxim\w*|otra|ese|entonces)\b|\d{4}-\d{2}-\d{2}|\d{1,2}[/.-]\d{1,2}/.test(value)) return null
    dateISO = context.todayISO; source = 'default_today'
  }
  if (!dateISO) return null
  return { time, dateISO, source, elapsed: dateISO < context.todayISO || dateISO === context.todayISO && time <= context.currentTime24 }
}
