// Se estudia antes de la prueba. «Matemáticas es el lunes 4 a las 9 y biología el miércoles 6», y la IA proponía estudiar cada
// una ese mismo día, en la tarde. Cuándo es cada prueba se lee de lo que contó y de su agenda.
import { addCivilDays } from './dateContext.js'
import { clockMentions } from './novaCaptureEvidence.js'
import { daysMeant } from './novaPendingProposal.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()
const minutes = value => { const match = String(value || '').match(/^(\d{1,2}):(\d{2})\s*([AP])?/i); return match ? (match[3] ? Number(match[1]) % 12 + (/p/i.test(match[3]) ? 12 : 0) : Number(match[1])) * 60 + Number(match[2]) : null }
const TEST = '(?:pruebas?|examen(?:es)?|control(?:es)?|certamen(?:es)?|solemnes?|parcial(?:es)?|test|quiz|evaluacion(?:es)?|interrogacion(?:es)?|disertacion(?:es)?)'
const DAY = '(?:hoy|pasado manana|manana|(?:el |este |proximo )*(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)(?: \\d{1,2})?|el \\d{1,2})(?: de (?:enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre))?'
const HOUR = '(?:,? ?(?:a|tipo) las? \\d{1,2}(?::\\d{2})?(?: y (?:media|cuarto))?(?: de la (?:manana|tarde|noche)| ?[ap]\\.?m\\.?)?)?'
const IS = '(?:,? (?:(?:la|lo|las|los) )?(?:es|son|sera|cae|queda|quedo|toca|tengo|tenemos|hay|viene)(?: (?:el|para))?)?'
/** Lo que se estudia: «Estudiar matemáticas», «Repaso de historia». */
const STUDY = /^(?:estudi|repas|prepar|practic|ejercit|resum|ensayo psu|ensayo paes)|\b(?:estudio|repaso|ejercicios|guia) (?:de|para)\b/
const EMPTY = /^(?:para|sobre|bloque|clase|final|parcial|global|este|esta|unidad|capitulo|materia|estudi\w*|repas\w*|prepar\w*|practic\w*|prueba|examen|control|certamen|solemne|test|lunes|martes|miercoles|jueves|viernes|sabado|domingo|manana)$/
const wordsOf = text => (norm(text).match(/[a-z]{4,}/g) || []).filter(word => !EMPTY.test(word))
const alike = (one, other) => one.some(a => other.some(b => a === b || a.startsWith(b) || b.startsWith(a)))
const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']
function dateOf(text, context) {
  const on = daysMeant(text, context), month = MONTHS.findIndex(name => norm(text).endsWith(` de ${name}`)) + 1
  return on ? Array.from({ length: 200 }, (_, days) => addCivilDays(context.todayISO, days)).find(date => on(date) && (!month || Number(date.slice(5, 7)) === month)) || null : null
}
/** Sin la mañana o la tarde, una prueba es de día: a las 9 es a las 9:00, y a las 3, a las 15:00. */
const hourOf = text => { const clock = clockMentions(text)[0]; if (clock === undefined) return null
  return clock >= 720 || /\b(?:manana|am|a\.m)\b/.test(norm(text)) ? clock : clock >= 420 ? clock : clock + 720 }

/** Las pruebas que vienen: `[{ name, words, date, time }]`, con la hora en minutos, o `null` si no la dijo. */
export function testsKnown({ message, history = [], events = [] }, context) {
  if (!context?.todayISO) return []
  const found = [], add = (name, day, hour) => {
    const words = wordsOf(name), date = words.length ? dateOf(day, context) : null
    if (date && !found.some(test => alike(test.words, words))) found.push({ name: words.join(' '), words, date, time: hourOf(hour) })
  }
  const said = [message, ...history.filter(item => item?.role === 'user').slice(-5).reverse().map(item => item.content)].map(norm)
  const studies = [...said, ...history.slice(-4).map(item => norm(item?.content))].some(text => new RegExp(`\\bestudi|\\brepas(?:o|ar)\\b|\\b${TEST}\\b`).test(text))
  const recent = history.slice(-4).map(item => norm(item?.content)), many = text => /\b(?:pruebas|examenes|controles|certamenes|solemnes|parciales|evaluaciones)\b/.test([...recent, text].join(' '))
  if (studies) for (const text of said) {
    for (const [, name, day, hour] of text.matchAll(new RegExp(`\\b${TEST} (?:final )?(?:de|del) ([a-z]{4,}(?: [a-z]{4,})?)${IS} (${DAY})(${HOUR})`, 'g'))) add(name, day, hour)
    for (const [, day, hour, name] of text.matchAll(new RegExp(`(?<![a-z])(${DAY})(${HOUR}),? (?:tengo|tenemos|hay|es|me toca|viene) (?:la |el |un |una )?${TEST} (?:final )?(?:de|del) ([a-z]{4,})`, 'g'))) add(name, day, hour)
    // «Matemáticas es el lunes 4 a las 9 y biología el miércoles 6 a las 11»: de eso venían hablando, o de «mis pruebas».
    for (const [, name, day, hour] of text.matchAll(new RegExp(`(?:^|[,;.:] ?|\\by )(?:la de |el de )?([a-z]{4,})(?: (?:es|cae|la tengo|lo tengo|queda|toca))? ((?:el|este|manana|hoy|pasado)\\b ?${DAY.replace('(?:el |este |proximo )*', '')}|${DAY})(${HOUR})`, 'g'))) {
      if (!/^(?:tengo|quiero|necesito|puedo|tambien|despues|luego|entonces|mejor|estudi\w*|repas\w*|prueba|examen|cumpleanos|reunion|dentista|almuerzo|cena|yoga|futbol|partido|clases?|turno|viaje|trabajo|ensayo|medico|doctora?)$/.test(name)
        && (many(text) || new RegExp(`\\b${name.slice(0, 5)}`).test([...recent, text].join(' ').replace(name, ' ')))) add(name, day, hour)
    }
  }
  for (const event of events) {
    const title = norm(event?.title), subject = title.match(new RegExp(`^${TEST}(?: final| parcial| global)? (?:de |del |para )?(.+)$`))?.[1]
    if (!subject || event.done || event.completed || event.cancelled || !(event.date >= context.todayISO)) continue
    const words = wordsOf(subject), known = found.find(test => alike(test.words, words))
    if (words.length && !known) found.push({ name: words.join(' '), words, date: event.date, time: minutes(event.time) })
  }
  return found
}
/** Un bloque de estudio que quedaría después de su prueba, o encima. */
export function comesAfter({ title, date, time, duration = 0 }, tests) {
  if (!tests.length || !STUDY.test(norm(title))) return null
  const words = wordsOf(title), test = words.length ? tests.find(item => alike(item.words, words)) : tests.length === 1 ? tests[0] : null, from = minutes(time)
  return test && (date > test.date || date === test.date && test.time !== null && from !== null && from + duration > test.time) ? test : null
}
const LABELS = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado']
/** Va justo antes del mensaje, al armar un plan de estudio. */
export function testsNote(tests) {
  if (!tests.length) return ''
  const shown = tests.slice(0, 6).map(({ name, date, time }) => `${name}, ${LABELS[new Date(`${date}T12:00:00Z`).getUTCDay()]} ${date}${time === null ? '' : ` ${String(Math.floor(time / 60)).padStart(2, '0')}:${String(time % 60).padStart(2, '0')}`}`)
  return ` Sus pruebas: ${shown.join('; ')}. Estudiar va siempre ANTES de su prueba: ningún bloque de esa materia ese día después de la hora, ni los días que siguen.`
}
