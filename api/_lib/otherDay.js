// «La opción vegetariana la compro el 30 entonces, ¿cierto?», y está anotada para el 31: la IA contestaba que sí. Y «el viernes
// prefiero caminar», sobre un plan que Focus acaba de escribir y todavía no guarda: devolvía solo ese cambio y el resto se perdía.
import { hasExplicitEditIntent } from './calendarIntent.js'
import { daysNamed } from './dayAsked.js'
import { dayWords } from './pointedAt.js'
import { lastSaid } from './lastSaid.js'
import { clockMentions } from './novaCaptureEvidence.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ')
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const isDate = value => /^\d{4}-\d{2}-\d{2}$/.test(value || '')
const thingsIn = title => { const words = norm(title).match(/[a-z0-9]{4,}/g) || [], things = words.filter(word => !/(?:ar|er|ir)$/.test(word) && !/^(?:para|desde|hasta|sobre|entre|cosas?|lista)$/.test(word)); return things }
/** Va justo antes del mensaje: pregunta si algo es un día, y está anotado para otro. */
export function otherDayNote(message, events = [], tasks = [], context) {
  const today = context?.todayISO, text = String(message || '')
  if (!today || text.length > 400 || !/\?|\b(?:cierto|verdad|o no|correcto|no cierto)\b/.test(norm(text)) || hasExplicitEditIntent(text)) return ''
  const items = [...events, ...tasks.map(task => ({ ...task, title: task.label }))].filter(item => item?.id && !item.done && !item.completed && !item.cancelled && isDate(item.date) && item.date >= today)
  for (const part of text.split(/[.;!?¿¡\n]|,(?!\d)| (?:pero|y despu[eé]s|y luego) /).filter(part => part.trim())) {
    const said = daysNamed(part, [], today), words = norm(part).match(/[a-z0-9]{4,}/g) || []
    if (!said.length || /\b(?:pas[ao]\w*|muev\w*|cambi\w*|puedo|podria|podemos|libre)\b/.test(norm(part))) continue
    const named = items.filter(item => { const things = thingsIn(item.title); return things.length > 0 && things.filter(word => words.some(other => other === word || other.slice(0, 5) === word.slice(0, 5))).length >= Math.min(2, things.length) })
    if (!named.length || named.some(item => said.includes(item.date)) || new Set(named.map(item => norm(item.title))).size > 1) continue
    const item = [...named].sort((a, b) => a.date < b.date ? -1 : 1)[0], wanted = said[0]
    return ` «${String(item.title).slice(0, 80)}» está anotad${item.label ? 'a' : 'o'} para ${dayWords(item.date, context)}, y no para ${dayWords(wanted, context)}. No contestes que sí: dile para cuándo está y pregúntale si se lo pasas a ${dayWords(wanted, context)}, con actions=[].`
  }
  return ''
}

/** Va justo antes del mensaje: corrige un plan de varios días que Focus propuso conversando y que nadie ha guardado. */
export function planFixNote(message, history = []) {
  const said = lastSaid(history), value = norm(said), text = norm(message)
  if (!/\bte l[oa]s? (?:agend|anot|guard|dej)\w*[^¿?]*\?\s*$/.test(value) || /^(?:listo|actualice)\b/.test(value) || text.length > 300) return ''
  const days = WEEKDAYS.filter(day => new RegExp(`\\b${day}s?\\b`).test(value)).length
  const corrects = WEEKDAYS.some(day => new RegExp(`\\b${day}s?\\b`).test(text)) || clockMentions(message).length > 0
  if (days < 3 || !corrects || /^\W*(?:no|nada|olvidalo|mejor no)\W*$/.test(text) || !/\b(?:prefier\w*|mejor|podria|puede|cambi\w*|en vez|en lugar|no puedo|que sea|sea|muev\w*|pas[ae]\w*|dej[ae]\w*)\b/.test(text)) return ''
  return PLAN_FIX
}
/** ¿Contestó con el plan entero y su «¿te lo agendo?»? Entonces todavía no hay nada que guardar. */
export const offersAgain = text => /¿[^¿?]*\b(?:agend|anot|guard|dej)[^¿?]*\?/i.test(String(text || '')) && WEEKDAYS.filter(day => new RegExp(`\\b${day}s?\\b`).test(norm(text))).length > 2
const PLAN_FIX = ' Está corrigiendo el plan que le acabas de escribir y que todavía NO está guardado. Cambia solo lo que pide: todo lo demás sigue en los mismos días y a las mismas horas que le escribiste. Escribe el plan COMPLETO ya corregido, cada cosa con sus días y su hora, sin choques, y pregúntale si se lo agendas. mode=chat_only, actions=[].'
