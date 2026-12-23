// La persona contesta a algo que Focus preguntó por su cuenta («¿Cómo te fue en la reunión?»,
// un mensaje del día). La app no manda de qué actividad hablaba ese mensaje, así que aquí se
// busca en la agenda y se le dice a la IA cuál era y cómo seguir la charla: sin esto solo
// podía felicitar («¡Bien hecho!») porque no sabía de qué se trataba.
import { buildDateContext, addCivilDays } from './dateContext.js'
import { dayLabel, minutesOf } from './novaAdvice.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
/** «¿Cómo te fue…?», «¿Pudiste plantear…?», «¿Qué tal estuvo…?»: preguntas por algo que ya pasó. */
const ASKS_HOW_IT_WENT = /\b(?:(?:como|que tal)\s+(?:te\s+|les\s+|le\s+)?(?:fue|salio|salieron|estuvo|resulto|quedo|fueron|te sentiste)|pudiste|lograste|alcanzaste|conseguiste|te atreviste|llegaste a)\b/
// Palabras que están en cualquier título: que coincidan no dice de qué actividad se trata.
const COMMON = new Set(['para', 'como', 'sobre', 'antes', 'despues', 'desde', 'hasta', 'hacer', 'tengo', 'con'])
const titleWords = title => (norm(title).match(/[a-z0-9]{4,}/g) || []).filter(word => !COMMON.has(word))
const LOOK_BACK_MINUTES = 12 * 60

/** Minutos desde el inicio de `fromISO` hasta que termina la actividad (sin término, una hora). */
function endsAt(event, fromISO) {
  const [start, rangeEnd] = String(event?.time || '').split(/\s+-\s+/)
  const from = minutesOf(start)
  if (from === null || !/^\d{4}-\d{2}-\d{2}$/.test(event?.date || '')) return null
  const to = minutesOf(event.endTime || rangeEnd)
  const end = to === null ? from + 60 : to > from ? to : to + 1440
  const shift = event.date === fromISO ? 0 : event.date === addCivilDays(fromISO, 1) ? 1440 : null
  return shift === null ? null : end + shift
}

/**
 * ¿El mensaje contesta a una pregunta de Focus sobre algo que ya pasó? Devuelve la
 * pregunta y, si se encuentra, la actividad de la agenda a la que se refería.
 */
export function followUpSubject({ message, history = [], events = [] } = {}, dateContext = {}) {
  const last = history.at(-1)
  if (!message || last?.role !== 'assistant' || typeof last.content !== 'string') return null
  // «¿Cómo te fue en la entrevista? Cuéntame cuando puedas.» también es la pregunta.
  if (!(last.content.match(/[^.!?\n]*\?/g) || []).some(asked => ASKS_HOW_IT_WENT.test(norm(asked)))) return null
  const question = last.content.replace(/\s+/g, ' ').trim().slice(0, 300)
  // Desde cuándo mirar: cuando se escribió la pregunta, o ahora si no se sabe.
  const asked = Number.isFinite(last.at) ? buildDateContext(last.at, dateContext.tz) : dateContext
  const askedAt = minutesOf(asked.currentTime24)
  if (!asked.todayISO || askedAt === null) return { question, event: null }
  const yesterday = addCivilDays(asked.todayISO, -1)
  const said = norm(last.content)
  const ended = events.map(event => {
    const end = endsAt(event, yesterday)
    return end === null ? null : { event, ago: askedAt + 1440 - end, named: titleWords(event.title).filter(word => said.includes(word)).length }
  }).filter(item => item && item.ago >= 0 && item.ago <= LOOK_BACK_MINUTES + 1440)
  // Primero la que nombra la pregunta; si no nombra ninguna, la última que terminó (en las últimas 12 horas).
  const pick = ended.filter(item => item.named > 0).sort((a, b) => b.named - a.named || a.ago - b.ago)[0]
    || ended.filter(item => item.ago <= LOOK_BACK_MINUTES).sort((a, b) => a.ago - b.ago)[0]
  const event = pick?.event
  return { question, event: event ? { id: event.id, title: event.title, date: event.date, time: event.time } : null }
}

/** Va justo antes del mensaje, como las demás notas de la conversación. */
export function followUpNote({ question, event } = {}, dateContext = {}) {
  if (!question) return ''
  const when = event ? [dayLabel(event.date, dateContext) || event.date, String(event.time || '').split(/\s+-\s+/)[0]].filter(Boolean).join(' a las ') : ''
  const about = event ? `, sobre «${event.title}» (${when})` : ''
  return ` (Contesta a tu mensaje «${question}»${about}. Reacciona a lo que cuenta${event ? ' nombrando esa actividad' : ''}, como alguien que se acuerda; nunca solo «¡Bien hecho!» ni una felicitación que serviría para cualquier cosa. Sigue la charla con UNA cosa concreta: si le fue bien, pregunta qué quedó o qué sigue y ofrece anotarlo («¿Quedó algún acuerdo o algo por hacer? Te lo anoto»); si le fue mal o quedó algo pendiente, acompaña en una frase y propone el siguiente paso con día y hora de freeSlots. No inventes qué pasó ni de qué se trataba. Si cuenta algo con hora o algo por hacer, anótalo como siempre; si cuenta algo de sí que servirá en meses, save_memory. Si no hay nada que anotar, mode=chat_only.)`
}
