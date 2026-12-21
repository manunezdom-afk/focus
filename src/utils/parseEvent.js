import { stripFillerPhrases } from './titleCleanup.js'
import {
  extractExplicitDurationMinutes,
  inferDurationFromTitle,
  composeTimeRange,
} from './eventDuration.js'

/**
 * Extracts { title, time, date, section, icon, dotColor }
 * from informal Spanish text.
 *
 * Supports colloquial patterns:
 *   "levantarme mañana tipo 7:30 para ir al gimnasio"
 *   "acuérdame que tengo gym a las 6 de la tarde"
 *   "ponme dentista el jueves a las 10 y media"
 *   "agéndame reunión mañana a eso de las 3"
 *   "reunion a las 5 y cuarto"
 */

// ── Icon guesser ──────────────────────────────────────────────────────────────

function norm(s) {
  return s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '')
}

function guessIcon(text) {
  const t = norm(text)
  if (/futbol|deporte|gym|gimnasio|ejercicio|entrena|yoga|correr|nadar|pilates|crossfit|pesas/.test(t)) return 'fitness_center'
  if (/reunion|meeting|llamada|call|videollamada|sincro|junta|zoom|teams/.test(t)) return 'groups'
  if (/almuerzo|comida|cena|desayuno|cafe|restaurante|brunch|pizza|sushi/.test(t)) return 'restaurant'
  if (/estudio|estudiar|clase|tarea|libro|leer|examen|facultad|universidad|curso/.test(t)) return 'menu_book'
  if (/trabajo|proyecto|informe|reporte|presentacion|oficina|cliente/.test(t)) return 'work'
  if (/medico|doctor|cita|dentista|consulta|hospital|clinica|turno/.test(t)) return 'local_hospital'
  if (/compras|supermercado|tienda|mercado|farmacia/.test(t)) return 'shopping_cart'
  if (/cumpleanos|fiesta|celebracion|boda|festejo/.test(t)) return 'cake'
  if (/viaje|vuelo|aeropuerto|hotel|vacaciones|pasaje/.test(t)) return 'flight'
  if (/banco|pago|factura|tramite|cobro/.test(t)) return 'account_balance'
  if (/levantarme|despertarme|despertar|alarma/.test(t)) return 'alarm'
  return 'event'
}

// ── Command prefixes (colloquial Spanish) ─────────────────────────────────────

const COMMAND_PREFIXES = [
  // Recordatorios
  'acu[eé]rdame(?:\\s+de)?',
  'recu[eé]rdame(?:\\s+de)?',
  'me\\s+recuerd[ae]s?(?:\\s+de)?',
  'no\\s+me\\s+dejes\\s+olvidar(?:\\s+de)?',
  // Anotar / agendar
  'anota(?:me)?(?:\\s+un[ao]?)?',
  'me\\s+anot[aá]s?(?:\\s+un[ao]?)?',
  'ag[eé]ndame(?:\\s+un[ao]?)?',
  'agr[eé]game(?:\\s+(?:a\\s+mi\\s+agenda|un[ao]?\\s+evento)?)?',
  // Poner / meter
  'pon(?:me)?(?:\\s+un[ao]?\\s+evento(?:\\s+de)?|\\s+en\\s+(?:mi\\s+)?(?:agenda|calendario))?',
  'met[eé]me(?:\\s+(?:en\\s+(?:la|mi)\\s+agenda|un[ao]?))?',
  // Querer / necesitar
  'quiero(?:\\s+que\\s+me\\s+(?:acu[eé]rdes|recuerdes|anotes)(?:\\s+de)?)?',
  'quiero\\s+(?:un[ao]?\\s+)?(?:evento|recordatorio)(?:\\s+de|\\s+para)?',
  'necesito(?:\\s+recordar)?(?:\\s+que)?',
  // Tener / ir
  'tengo(?:\\s+que)?',
  'voy\\s+a(?:\\s+tener)?',
  // Programar
  'program[aá]me(?:\\s+un[ao]?)?',
  'cre[aá]me(?:\\s+un[ao]?(?:\\s+evento)?)?',
]

const COMMAND_PREFIX_REGEX = new RegExp(`^(?:${COMMAND_PREFIXES.join('|')})\\s+`, 'i')
const LEADING_CONNECTOR_REGEX = /^(?:que|por\s+favor|para\s+que|un[ao]?\s+evento\s+de)\s+/i

// Palabras de contexto "mañana" (hora matutina): si aparecen, horas 5-9 → AM
const MORNING_CONTEXT_RE = /levant[ae]rme?|despert[ae]rme?|despertar|alarm[ae]|madrug[ao]r|mañanero|temprano/i

// ── Helpers ───────────────────────────────────────────────────────────────────

function normalizeWhitespace(text) {
  return text.replace(/\s+/g, ' ').trim()
}

function capitalizeFirst(text) {
  if (!text) return text
  return text.charAt(0).toUpperCase() + text.slice(1)
}

function formatHour(h24, min = 0) {
  const period = h24 >= 12 ? 'PM' : 'AM'
  const h12 = h24 % 12 === 0 ? 12 : h24 % 12
  return `${h12}:${String(min).padStart(2, '0')} ${period}`
}

function stripIntentPrefixes(text) {
  let cleaned = normalizeWhitespace(text)
  for (let i = 0; i < 5; i++) {
    const before = cleaned
    cleaned = cleaned.replace(COMMAND_PREFIX_REGEX, '').trim()
    cleaned = cleaned.replace(LEADING_CONNECTOR_REGEX, '').trim()
    if (cleaned === before) break
  }
  return normalizeWhitespace(cleaned)
}

// Solo se usa en los formularios manuales. Una hora escrita como HH:mm es
// literal. Las horas habladas sin minutos conservan la convención de Focus.
const INVALID_TIME = 'Revisa la hora. Usa un horario válido, por ejemplo 15:30.'
const INVALID_RANGE = 'Indica un intervalo del mismo día, con el final después del inicio.'
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']

function clockHour(hour, minutes, period, isMorning) {
  const h = Number(hour)
  if (h > 23 || Number(minutes) > 59) return null
  if (period) {
    if (h < 1 || h > 12) return null
    return h % 12 + (/^(pm|tarde|noche)$/i.test(period) ? 12 : 0)
  }
  if (minutes != null || hour.startsWith('0')) return h
  return h >= 1 && h <= 6 && !isMorning ? h + 12 : h
}

function extractTime(text, isMorning) {
  // No aceptar una parte de una hora inválida como si fuera la hora completa.
  for (const [clock] of text.matchAll(/\b\d+:\d*/g)) {
    if (clock !== '1:1' && !/^(?:[01]?\d|2[0-3]):[0-5]\d$/.test(clock)) return { error: INVALID_TIME }
  }

  // "de 8 a 9", "de las 8 a las 9", "19:00 a 20:00", "08:00–08:30".
  // Sin "de", exigimos los dos puntos para no confundir números con horas.
  const range = text.match(/\b(?:de\s+(?:las?\s+)?|(?:a\s+las?\s+)?(?=\d{1,2}:))(\d{1,2})(?::(\d{2}))?\s*(?:al?\s+(?:las?\s+)?|[-–—]\s*)(\d{1,2})(?::(\d{2}))?(?:\s+de\s+la\s+(tarde|noche|ma[ñn]ana|madrugada)|\s*([ap]m))?\b/i)
  if (range) {
    const [, hs, ms, he, me, partOfDay, meridiem] = range
    const period = partOfDay || meridiem
    const start = clockHour(hs, ms, period, isMorning)
    let end = clockHour(he, me, period, isMorning)
    if (start == null || end == null) return { error: INVALID_TIME }
    // "de 5 a 7" se entiende por la tarde. Nunca mover una hora HH:mm.
    if (!period && !me && end < start && end < 12 && start >= 12 && +he > start % 12) end += 12
    const duration = (end - start) * 60 + Number(me || 0) - Number(ms || 0)
    if (duration <= 0) return { error: INVALID_RANGE }
    return { h24: start, min: Number(ms || 0), duration, fullMatch: range[0] }
  }
  if (/\b\d{1,2}:\d{2}\s*(?:[-–—]|a(?:\s+las?)?)\s*$/i.test(text)) return { error: INVALID_RANGE }

  const noon = text.match(/\b(?:al?\s+mediod[íi]a|a\s+la\s+medianoche)\b/i)
  if (noon) return { h24: /noche/i.test(noon[0]) ? 0 : 12, min: 0, fullMatch: noon[0] }

  const match = text.match(/\b(?:(?:a\s+eso\s+de|como\s+a|cerca\s+de|por|a)\s+las?\s+|tipo\s+(?:las?\s+)?|(?=\d{1,2}:\d{2}(?:[ap]m)?\b)|(?=\d{1,2}\s*[ap]m\b))(\d{1,2})(?::(\d{2}))?(?:\s+(y\s+media|y\s+cuarto|menos\s+cuarto))?(?:\s+de\s+la\s+(tarde|noche|ma[ñn]ana|madrugada)|\s*([ap]m))?\b/i)
  if (!match) {
    if (/\ba\s+las?\s*(?:\d+)?\s*$/i.test(text)) return { error: INVALID_TIME }
    return null
  }
  const [, hour, minutes, fraction, period, meridiem] = match
  const h = clockHour(hour, minutes, period || meridiem, isMorning)
  if (h == null || (minutes && fraction)) return { error: INVALID_TIME }
  const adjustment = !fraction ? 0 : /menos/i.test(fraction) ? -15 : /media/i.test(fraction) ? 30 : 15
  const total = h * 60 + Number(minutes || 0) + adjustment
  if (total < 0 || total >= 1440) return { error: INVALID_TIME }
  return { h24: Math.floor(total / 60), min: total % 60, fullMatch: match[0] }
}

function isoDate(d) {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

// Las referencias relativas parten de hoy en la zona local. La selección
// del calendario solo se usa cuando el texto no contiene una fecha.
function extractDate(text, targetDate, now) {
  const match = text.match(/\b(?:pasado\s+ma[ñn]ana|(?<!\bla )ma[ñn]ana|hoy|(?:el\s+)?(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)|\d{4}-\d{2}-\d{2})\b/i)
  if (!match) return { date: targetDate || isoDate(now), text }
  const token = norm(match[0]).replace(/^el /, '')
  const cleaned = text.replace(match[0], '')
  if (/^\d/.test(token)) {
    if (isoDate(new Date(token + 'T12:00:00')) !== token) return { error: 'Revisa la fecha del evento.' }
    return { date: token, text: cleaned }
  }
  const weekday = WEEKDAYS.indexOf(token)
  const offset = weekday >= 0 ? (weekday - now.getDay() + 7) % 7 : token === 'hoy' ? 0 : token === 'manana' ? 1 : 2
  const day = new Date(now)
  day.setDate(day.getDate() + offset)
  return { date: isoDate(day), text: cleaned }
}

// ── Title cleanup ─────────────────────────────────────────────────────────────

function cleanTitle(text) {
  let t = text

  // Strip leading articles / indefinite
  t = t.replace(/^(un[ao]?|el|la|los|las)\s+/i, '')

  // Quitar muletillas y frases de relleno ("lo de", "tema de", "cosa de"…).
  t = stripFillerPhrases(t)

  // Strip "para ir a/al/en el/a la" → keep destination
  // e.g. "levantarme para ir al gimnasio" → "levantarme gimnasio"
  t = t.replace(/\s+para\s+ir\s+(?:al?|en\s+el|en\s+la|a\s+la?)\s+/gi, ' ')

  // Strip bare "para" at end
  t = t.replace(/\s+para\s*$/, '')

  // Strip trailing connectors
  t = t.replace(/\s+(con|para|de|a|en)\s*$/, '')

  // Normalize
  return normalizeWhitespace(t)
}

// ── Main export ───────────────────────────────────────────────────────────────

export function prepareEventTranscript(rawText) {
  const normalized = normalizeWhitespace(rawText || '')
  const withoutIntent = stripIntentPrefixes(normalized)
  return capitalizeFirst(withoutIntent || normalized)
}

export function parseEvent(rawText, { targetDate, now = new Date() } = {}) {
  const normalized = normalizeWhitespace(rawText || '')

  // Detect morning context before stripping intent
  const isMorning = MORNING_CONTEXT_RE.test(normalized)

  // Strip intent prefixes
  const withoutIntent = stripIntentPrefixes(normalized)

  // Extract time
  const timeResult = extractTime(withoutIntent, isMorning)
  if (timeResult?.error) return timeResult
  let text = withoutIntent
  if (timeResult) {
    text = text.replace(timeResult.fullMatch, '')
  }

  // Duración explícita: primero chequeamos si el timeResult trae un rango
  // ("de X a Y"). Si sí, ese rango es la fuente canónica y calculamos los
  // minutos directamente. Si no, buscamos patrones tipo "por 2 horas" o
  // "media hora" en el texto original. La regla se aplica ANTES de limpiar
  // el título para que ese fragmento no quede colgando en el nombre.
  let explicitDuration = timeResult?.duration ?? null
  if (explicitDuration === null) {
    explicitDuration = extractExplicitDurationMinutes(withoutIntent)
    if (explicitDuration !== null) {
      text = text
        .replace(/(?:por|durante|de)\s+(?:\d+(?:[.,]\d+)?\s+)?(?:horas?|h|min|minutos)(?:\s+y\s+media)?/i, '')
        .replace(/\bmedia\s+hora\b/i, '')
        .replace(/\b(?:un\s+)?cuarto\s+de\s+hora\b/i, '')
    }
  }

  // Extract date
  const { date, text: textAfterDate, error } = extractDate(text, targetDate, now)
  if (error) return { error }
  text = textAfterDate

  // Clean title
  text = cleanTitle(text)

  if (!text) return { error: 'Añade un título para el evento.' }
  const title = capitalizeFirst(text)

  // Build result
  const h24 = timeResult?.h24 ?? null
  const min = timeResult?.min ?? 0
  const startTime = h24 !== null ? formatHour(h24, min) : ''

  // No truncar una duración explícita a las 23:59 al pasar de día.
  if (startTime && explicitDuration !== null && (explicitDuration <= 0 || h24 * 60 + min + explicitDuration >= 1440)) {
    return { error: INVALID_RANGE }
  }

  // Inferencia por tipo de evento — usada sólo cuando no hubo duración
  // explícita. Quien consume el parse decide si confirma con chips o asume
  // el default según la preferencia del usuario.
  const inferred = explicitDuration === null ? inferDurationFromTitle(title) : null

  // El campo `time` que devolvemos siempre incluye el rango cuando hay
  // duración explícita (el usuario fue claro → no preguntamos de nuevo).
  // Cuando solo hay inferencia, devolvemos la hora de inicio sola y dejamos
  // que la UI resuelva con chips.
  const displayTime = explicitDuration && startTime
    ? composeTimeRange(startTime, explicitDuration)
    : startTime

  const section = h24 !== null && h24 >= 14 ? 'evening' : 'focus'
  const icon = guessIcon(title)
  const dotColor = section === 'evening' ? 'bg-secondary-container' : ''

  return {
    title,
    time: displayTime,
    startTime,
    date,
    section,
    icon,
    dotColor,
    // Opciones de duración para el formulario manual
    durationMinutes: explicitDuration ?? null,
    inferredDurationMinutes: inferred?.minutes ?? null,
    inferredConfidence: inferred?.confidence ?? null,
  }
}

// Importación de texto manual. Validar el lote antes de mostrar una vista
// previa y conservar la línea original para reintentar solo los fallos.
export function parseEventLines(text, now = new Date()) {
  const events = []
  const lines = text.split('\n')
  for (const [index, originalText] of lines.entries()) {
    if (!originalText.trim()) continue
    const { error, title, date, time, section, icon, dotColor } = parseEvent(originalText, { now })
    if (error) return { events: [], error: `Línea ${index + 1}. ${error}` }
    events.push({
      id: `evt-txt-${now.getTime()}-${index}-${Math.random().toString(36).slice(2, 8)}`,
      title, date, time, section, icon, dotColor, description: '', featured: false, originalText,
    })
  }
  return { events }
}
