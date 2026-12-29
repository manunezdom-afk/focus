// Focus guarda una lectura y ofrece la otra: «Si es mañana a las 09:30, dímelo y lo cambio.» Decírselo en corto («mañana», «sí,
// cámbialo») tiene que bastar. La IA preguntaba de nuevo, corría el día sin la hora o anotaba otra igual: el pedido se le entrega
// completo, como los otros «sí» (`yesAsk.js`). Si aquí se ofrece otra cosa con otras palabras, se agrega a `OFFER` y a la prueba.
import { addCivilDays } from './dateContext.js'
import { clockMentions } from './novaCaptureEvidence.js'
import { lastTurn } from './lastSaid.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim()
const NAMES = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado']
const weekday = iso => NAMES[new Date(`${iso}T12:00:00Z`).getUTCDay()]
const OFFER = /\bsi (?:era para el (lunes|martes|miercoles|jueves|viernes|sabado|domingo), dime|es (?:(hoy|manana) )?a las (\d{1,2}:\d{2}), dimelo y lo cambio)\./
const YES = '(?:si|sip|sii+|ya|dale|ok|okay|claro|exacto|correcto|eso|obvio|bueno|porfa|porfis|por favor|gracias|entonces|mejor|cambi[ao]l[oa]|pasal[oa]|corrigel[oa]|hazlo)'
const accepts = new RegExp(`^${YES}(?: ${YES})*$`)
// Lo que puede acompañar sin decir otra cosa. «Mañana Paula me lleva al doctor» no contesta a esto.
const LOOSE = /^(?:ah|no|si|sip|sii+|ya|dale|ok|okay|claro|exacto|correcto|perdon|uy|ay|oye|pucha|es|era|seria|eso|mejor|para|pa|el|la|lo|a|al|de|en|por|favor|porfa|porfis|gracias|entonces|cambial[oa]|pasal[oa]|dejal[oa]|ponl[oa]|muevel[oa]|corrigel[oa]|las|y|media|cuarto|hrs?|horas?|am|pm|tarde|noche|manana|hoy|temprano|dije|digo|\d{1,2}(?::\d{2})?)$/
const minutes = time => { const [, hour, minute, half] = /^(\d{1,2}):(\d{2})\s*([AP]M)?/i.exec(String(time || '').trim()) || []; return hour === undefined ? null : (Number(hour) % 12 + (half ? /p/i.test(half) ? 12 : 0 : Number(hour) >= 12 ? 12 : 0)) * 60 + Number(minute) }
const clock = total => `${String(Math.floor(total / 60)).padStart(2, '0')}:${String(total % 60).padStart(2, '0')}`
const halfOf = at => at >= 1140 || at < 300 ? 'noche' : at >= 720 ? 'tarde' : 'manana'

/** El pedido entero, o null si no contesta a eso. `message` es lo que habría escrito. */
export function acceptedReading(message, history = [], { events = [], tasks = [] } = {}, context = {}) {
  const today = context?.todayISO, turn = history.at?.(-1)?.role === 'assistant' ? lastTurn(history).map(text => text.normalize('NFC')) : []
  const offer = today ? turn.map(text => norm(text).match(OFFER)).find(Boolean) : null, said = norm(message).replace(/[^a-z0-9ñ:]+/g, ' ').trim(), words = said.split(' ')
  if (!offer || !said || said.length > 70) return null
  const [, name, day, hour] = offer, at = minutes(hour), clocks = clockMentions(message), has = word => words.includes(word)
  // Con «en la mañana» o «de la tarde», la palabra dice la mitad del día y no qué día.
  const half = said.match(/\b(?:de|en|por) la (manana|tarde|noche)\b/)?.[1] || null, spoken = said.replace(/\b(?:de|en|por) la manana\b/g, ' '), day1 = /\bmanana\b/.test(spoken) ? 'manana' : has('hoy') ? 'hoy' : null
  if (!accepts.test(said)) {
    if (!words.every(word => LOOSE.test(word) || word === name || word === String(Number(addCivilDays(today, 1).slice(8))))) return null
    if (name) {
      // «Para mañana», cuando Focus acaba de decir que quedó para hoy: el día siguiente. Con otra hora, lo entiende la IA.
      if (!has(name) && day1 !== 'manana' || day1 === 'hoy' || clocks.length || half) return null
    } else {
      if (clocks.length > 1 || clocks.some(one => one % 720 !== at % 720) || half && half !== halfOf(at) || day1 && day && day1 !== day || day1 && !day) return null
      if (!(day && day1 === day) && !clocks.length && !half) return null
    }
  }
  const titles = [...new Set(turn.filter(text => !OFFER.test(norm(text)) || /«/.test(text)).flatMap(text => [...text.matchAll(/«([^«»]{1,160})»/g)].map(([, title]) => norm(title))))]
  const open = item => item?.id && !item.done && !item.completed && !item.cancelled, target = name ? [0, 1, 2, 3, 4, 5, 6].map(ahead => addCivilDays(today, ahead + 1)).find(date => norm(weekday(date)) === name) : null
  const items = titles.map(title => {
    const same = events.filter(event => open(event) && norm(event.title) === title && (!name || event.date === today))
    // Con varias del mismo nombre, la que dice el recibo.
    const event = same.length > 1 ? same.find(one => turn.some(text => text.includes(`a las ${clock(minutes(one.time) ?? 0)}`))) || null : same[0]
    return event || tasks.find(task => open(task) && norm(task.label) === title && (!name || task.date === today)) || null
  })
  if (!items.length || items.length > 3 || items.some(item => !item) || !name && items.length > 1) return null
  const line = item => {
    const date = target || (day === 'hoy' ? today : day === 'manana' ? addCivilDays(today, 1) : item.date), time = name ? minutes(item.time) : at
    return date && `Cambia ${item.label ? 'la tarea ' : ''}«${item.title || item.label}» al ${weekday(date)} ${Number(date.slice(8))}${time === null ? '' : ` a las ${clock(time)}`}.`
  }
  const lines = items.map(line)
  return lines.every(Boolean) ? { message: lines.join(' '), said: String(message), id: items.length === 1 ? items[0].id : null, reading: true } : null
}
