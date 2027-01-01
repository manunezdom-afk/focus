import { splitNovaSystemPrompt } from './novaPrompt.js'
import { MESSAGE_LENGTH, sanitizePendingReview, proposalFromReview } from './novaPendingReview.js'
import { randomUUID } from 'node:crypto'
import { validTimezone } from './dateContext.js'
import { sanitizePendingProposal } from './novaPendingProposal.js'
import { sanitizeConnected } from './novaConnected.js'
import { sanitizePast } from './novaPast.js'
import { sanitizeAlerts } from './alertsAsk.js'
import { asSaid } from './dictated.js'
import { OWN_STYLE_LIMIT, REPLY_LENGTHS } from './personality.js'
import { isPhoto } from './photoNote.js'

// One request budget shared by every provider. Only bounded, expected fields
// reach a prompt; diagnostics never contain the user's input or provider body.
/** Mensajes de conversación que se leen: unas diez idas y vueltas. */
export const HISTORY_MESSAGES = 20
/** Lo más largo que manda la app con una foto: su texto (3400) y la nota (400). */
const PHOTO_LENGTH = 4000
/**
 * De cada mensaje anterior bastan 1000 caracteres, salvo del último que escribió la
 * persona (si contesta una pregunta sobre un dictado largo, hay que verlo completo) y
 * de la última foto: cortada, a «también los de Leo» le faltaba media tabla.
 */
const historyLimits = history => {
  const last = history.findLastIndex(item => item.role === 'user'), photo = history.findLastIndex(item => item.role === 'user' && isPhoto(item.content))
  return history.map((item, index) => ({ ...item, content: item.content.slice(0, index === last ? MESSAGE_LENGTH : index === photo ? PHOTO_LENGTH : 1000) }))
}
const text = (value, limit) => typeof value === 'string' ? value.trim().slice(0, limit) : ''
/**
 * Lo que escribió, sin miles de espacios o líneas vacías seguidas (vienen al pegar desde una tabla o un PDF): no dicen
 * nada y leerlos podía dejar al servidor pegado hasta que se acababa el tiempo.
 */
export const tidy = value => value.normalize('NFC').replace(/[^\S\n]{2,}/g, ' ').replace(/ ?\n ?/g, '\n').replace(/\n{3,}/g, '\n\n').trim()
const list = (value, limit) => Array.isArray(value) ? value.slice(0, limit) : []

export function novaRequestId(value) {
  return typeof value === 'string' && /^[a-zA-Z0-9_-]{1,64}$/.test(value)
    ? value : randomUUID()
}

export function sanitizeNovaRequest(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return { error: 'invalid_request' }
  if (typeof raw.message !== 'string' || !raw.message.trim()) return { error: 'no_message' }
  if (raw.message.length > MESSAGE_LENGTH) return { error: 'message_too_long' }
  if (raw.clientNow != null && (typeof raw.clientNow !== 'number' || !Number.isFinite(raw.clientNow) || Math.abs(raw.clientNow) >= 8.64e15)) return { error: 'invalid_client_time' }
  if (raw.clientTimezone && !validTimezone(raw.clientTimezone)) return { error: 'invalid_timezone' }
  // Lo de otras apps tiene sus propios topes y se recorta: nunca es motivo para botar el mensaje. Tampoco una
  // conversación con respuestas largas o una agenda llena, que más abajo se recortan igual: este tope es solo
  // para lo que no puede venir de la app.
  const { connected: links, past: before, ...own } = raw
  if (Buffer.byteLength(JSON.stringify(own), 'utf8') > 600_000) return { error: 'request_too_large' }
  const result = {
    message: asSaid(tidy(raw.message)),
    clientNow: typeof raw.clientNow === 'number' && Number.isFinite(raw.clientNow) ? raw.clientNow : undefined,
    clientTimezone: text(raw.clientTimezone, 80),
    novaPersonality: text(raw.novaPersonality, 20),
    // Cuánto se extiende y cómo más quiere que le hablen (build 141 en adelante).
    replyLength: REPLY_LENGTHS.includes(raw.replyLength) ? raw.replyLength : '', ownStyle: text(raw.ownStyle, OWN_STYLE_LIMIT),
    // La app que lo envía sabe poner alarmas; las anteriores solo avisan.
    alarms: raw.alarms === true,
    // No sabe dónde vive la persona y puede ofrecerle usar su ubicación: no hace falta preguntarle.
    canLocate: raw.canLocate === true,
    // Sabe seguir temas por la persona (build 82 en adelante).
    topics: raw.topics === true,
    // Tiene una lista de cumpleaños que avisa sola (build 83 en adelante).
    birthdays: raw.birthdays === true,
    // Sabe dejar algo averiguándose en internet y avisar cuando está (build 85 en adelante).
    errands: raw.errands === true,
    // Sabe estar en modo vacaciones, pruebas o calma por unos días (build 86 en adelante).
    modes: raw.modes === true,
    // Sabe llevar una sesión de foco con su reloj (build 91 en adelante).
    sessions: raw.sessions === true,
    // Guarda la regla de lo que se repite: sin un último día, sigue siempre (build 92 en adelante).
    repeats: raw.repeats === true,
    // Sabe avisar al llegar a un lugar o al salir de él (build 93 en adelante).
    places: raw.places === true,
    // Sabe ordenar lo que queda del día cuando se atrasó, y lo muestra antes de cambiarlo (build 94 en adelante).
    late: raw.late === true,
    // Con una propuesta en pantalla, sabe aplicarla o descartarla y recibir en la misma respuesta lo otro que se pidió (build 123 en adelante).
    decidesAndMore: raw.decidesAndMore === true,
    // La app muestra un mensaje con su botón para mandarlo. `lastLetter`: para quién era el que acaba de escribir, o vacío.
    letters: raw.letters === true, lastLetter: typeof raw.lastLetter === 'string' ? text(raw.lastLetter, 60).replace(/[^\p{L}\p{N} .'-]/gu, '') : null,
    history: historyLimits(list(Array.isArray(raw.history) ? raw.history.slice(-HISTORY_MESSAGES) : [], HISTORY_MESSAGES)
      .filter(h => h && ['user', 'assistant'].includes(h.role) && typeof h.content === 'string')
      .map(h => ({ role: h.role, content: h.role === 'user' ? asSaid(tidy(h.content)) : tidy(h.content), ...(Number.isFinite(h.at) && Math.abs(h.at) < 8.64e15 ? { at: h.at } : {}) }))),
    events: list(raw.events, 80).filter(e => e && !e.done && !e.completed && !e.cancelled && text(e.title, 120)).map(e => ({
      id: text(e.id, 64), title: text(e.title, 120), subtitle: text(e.subtitle, 160), ...(text(e.location, 160) ? { location: text(e.location, 160) } : {}),
      time: text(e.time, 20), endTime: text(e.endTime, 20), date: text(e.date, 10), section: text(e.section, 20),
      reminderOffsets: list(e.reminderOffsets, 5).filter(n => Number.isInteger(n) && n >= 0 && n <= 10080),
      // Lo que recuerda cada uno, en el mismo orden (build 125 en adelante).
      ...(list(e.reminderNotes, 5).some(note => text(note, 120)) ? { reminderNotes: list(e.reminderNotes, 5).map(note => text(note, 120)) } : {}),
      ...(e.alarm === true ? { alarm: true } : {}),
      ...(raw.repeats === true && text(e.repeats, 80) ? { repeats: text(e.repeats, 80), ...(/^\d{4}-\d{2}-\d{2}$/.test(String(e.until || '')) ? { until: e.until } : {}) } : {}),
    })),
    tasks: list(raw.tasks, 50).filter(t => t && text(t.label, 120)).map(t => ({
      id: text(t.id, 64), label: text(t.label, 120), done: t.done === true,
      date: text(t.date, 10), time: text(t.time, 20), priority: text(t.priority, 12), category: text(t.category, 20),
    })),
    // Lo que ya dio por hecho, de ayer en adelante (build 121 en adelante): va aparte de la agenda.
    doneEvents: list(raw.doneEvents, 12).filter(e => e && text(e.id, 64) && text(e.title, 120) && /^\d{4}-\d{2}-\d{2}$/.test(String(e.date))).map(e => ({ id: text(e.id, 64), title: text(e.title, 120), date: e.date, time: text(e.time, 20) })),
    userMemories: list(raw.userMemories, 30).map(m => text(m, 200)).filter(Boolean),
    memories: list(raw.memories, 20).filter(m => m && typeof m.content === 'string')
      .map(m => ({ key: text(m.key, 80), content: text(m.content, 200) })),
    discussedEventIds: list(raw.discussedEventIds, 5).map(id => text(id, 64)).filter(Boolean),
    // Calendar capture does not need the address book or behavioral profile.
    contacts: [], profile: null, behavior: null, location: null,
  }
  // En la web los avisos se configuran de otra forma: solo se cuenta lo de la app.
  if (raw.alarms === true) result.alerts = sanitizeAlerts(raw)
  const connected = sanitizeConnected(links)
  if (connected) result.connected = connected
  const past = sanitizePast(before)
  if (past) result.past = past
  result.pendingReview = sanitizePendingReview(raw.pendingReview)
  result.pendingProposal = sanitizePendingProposal(raw.pendingProposal, result.events) || sanitizePendingProposal(proposalFromReview(result.pendingReview), result.events)
  return { body: result }
}

export function providerFallbackEnabled() {
  return String(process.env.AI_ENABLE_PROVIDER_FALLBACK || '').trim().toLowerCase() === 'true'
}

// Operations kill switch: invalid explicit configuration fails closed.
// Omitted preserves the enabled product; false stops all paid admissions.
export function paidAICallsEnabled() {
  const setting = process.env.AI_PAID_CALLS_ENABLED
  return setting == null || setting.trim().toLowerCase() === 'true'
}

// Billing evidence is retained even when a paid response fails JSON validation.
// Awaiting the write prevents a serverless response from abandoning it.
export async function runNovaAttempt({ call, transform, record }) {
  const started = Date.now()
  let data
  let result
  let error
  try {
    data = await call()
    result = await transform(data)
    return result
  } catch (failure) {
    error = failure
    throw failure
  } finally {
    await record({ data, result, error, durationMs: Date.now() - started }).catch(() => {})
  }
}


export function novaOutputTokenLimit(value, fallback = 1024, ceiling = 2048) {
  const parsed = Number(value)
  return Number.isFinite(parsed) && parsed > 0 ? Math.max(256, Math.min(ceiling, Math.floor(parsed))) : fallback
}

export function novaInputTokenLimit(fallback = 12000) {
  const parsed = Number(process.env.AI_MAX_TOKENS_PER_REQUEST)
  return Number.isFinite(parsed) && parsed > 0 ? Math.max(512, Math.min(24_000, Math.floor(parsed))) : fallback
}

// UTF-8 bytes provide a deliberately conservative token bound for budget
// reservations. Message framing and schema also count. Never trim user intent.
// Las instrucciones y el esquema son texto nuestro y fijo: medidos con el modelo
// real ocupan 3,9 bytes por token, y se cuentan a 3. A 2 parecían el doble de lo que
// son, y a la agenda le quedaba lugar para cinco actividades. La agenda, la conversación y lo que la persona
// escribe o dicta, unos 2,6: contar el ASCII a 2 y el resto a 1 sigue sobrando. A un
// token por byte se perdía el hilo y un dictado de dos minutos no cabía.
export const looseTokens = value => {
  const bytes = Buffer.byteLength(value, 'utf8'), ascii = value.replace(/[^\x00-\x7f]/g, '').length
  return Math.ceil(ascii / 2) + bytes - ascii
}
export function novaInputUpperBound({ systemPrompt = '', message = '', history = [], schema } = {}) {
  const { instructions, context } = splitNovaSystemPrompt(systemPrompt)
  const fixed = context ? Math.ceil(Buffer.byteLength(instructions + (schema ? JSON.stringify(schema) : ''), 'utf8') / 3)
    : Buffer.byteLength(instructions + (schema ? JSON.stringify(schema) : ''), 'utf8')
  return fixed + looseTokens(context + JSON.stringify(history)) + looseTokens(message) + 256
}
export function boundNovaInput({ systemPrompt, message, history = [], schema, maxInputTokens = novaInputTokenLimit() }) {
  const boundedHistory = historyLimits(history.filter(h => h && ['user', 'assistant'].includes(h.role) && typeof h.content === 'string')
    .slice(-HISTORY_MESSAGES).map(h => ({ role: h.role, content: h.content })))
  while (boundedHistory.length && novaInputUpperBound({ systemPrompt, message, history: boundedHistory, schema }) > maxInputTokens) boundedHistory.shift()
  if (novaInputUpperBound({ systemPrompt, message, history: boundedHistory, schema }) > maxInputTokens) {
    const error = new Error('input_budget_exceeded'); error.code = 'input_budget_exceeded'; throw error
  }
  return boundedHistory
}
