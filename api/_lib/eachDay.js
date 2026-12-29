// «Tengo curso del 9 al 16 a las 10» son todos esos días, y se guardaba solo el primero. «La pastilla todos los días del 9 al 16»
// quedaba desde mañana y para siempre. Aquí se calcula desde cuándo, hasta cuándo y cada cuánto va lo que tiene su rango de fechas.
import { addCivilDays } from './dateContext.js'
import { daysBetween, rangesSaid } from './dateRange.js'
import { clockMentions, clockRanges } from './novaCaptureEvidence.js'
import { exceptions, fallsOn, withoutDays } from './repeats.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ')
const weekdayOf = date => new Date(`${date}T12:00:00Z`).getUTCDay()
const minutesOf = time => { const [, hour, minute] = String(time || '').match(/^(\d{1,2}):(\d{2})$/) || []; return hour ? Number(hour) * 60 + Number(minute) : null }

/** Un viaje, un hotel o unas vacaciones duran esos días: no se hacen otra vez cada mañana. */
const STAY = /\b(?:hotel\w*|hostal\w*|hosped\w*|aloj\w*|airbnb|cabanas?|arriend\w*|arrend\w*|alquil\w*|viaj\w*|vuelos?|vacacion\w*|feriad\w*|licencia|camping|campament\w*|paseos?|crucero|gira|estadia|visita\w*|fuera|(?:estoy|estare|estaremos|estar) en)\b/
/** Un plazo se cumple una vez, aunque esté abierto varios días. */
const ONCE = /\b(?:plazos?|postul\w*|inscri\w*|matricul\w*|venc\w*|cierr\w*|cierre|entreg\w*|rebaj\w*|ofertas?|pag(?:o|os|ar|ue)|abiert[oa]s?)\b/
/** Lo que tiene sus horas cada día. */
const SESSIONS = /\b(?:turnos?|trabaj\w*|pega|oficina|clases?|curs\w*|taller(?:es)?|capacitacion\w*|entren\w*|gimnasio|ensayos?|colegio|escuela|jardin|universidad|practicas?|induccion|terapias?|tratamientos?|sesion(?:es)?|jornadas?|seminarios?|congresos?|diplomados?|ayudantias?)\b/
/** Ahí ya es otra cosa: «…, quiero ir el sábado a las 11». */
const CUT = /[,.;\n]| y (?!(?:media|cuarto)\b|(?:tambien |luego |despues )?(?:del?|desde el) \d)/
const WITH_WEEKEND = /\b(?:tambien|incluid[oa]s?|incluyendo|incluso|hasta|con) (?:el |los )?(?:fin(?:es)? de semana|findes?|sabados?|domingos?)\b|\blunes a domingo\b/
const HOUR_NEXT = /^ ?(?:a las? |desde las? |de \d|tipo |como a |todos los dias |cada dia )/, STARTS_NEXT = /^ ?(?:entr(?:o|a|amos|ando)|empez(?:amos|ando)|empiez[ao]|parte|partimos|partiendo|comienza|siempre|son|es) /
const hasClock = text => clockMentions(text).length > 0 || clockRanges(text).length > 0

/**
 * `{ rule, from, to, days, more }` de lo que se hace cada día de un rango, o `null`. `rule` es la repetición que ya dijo («todos
 * los días»); `dates`, las fechas que escribió la IA para lo mismo; `answered`, si la hora la contestó aparte. `more`: los días de
 * los otros rangos («del 4 al 8 y del 11 al 15»).
 */
export function eachDay(text, { title = '', dateISO, time, durationMinutes = 0 }, { today, now = '00:00', rule = null, dates = [], answered = false, whole = '' }) {
  if (!today || !dateISO) return null
  const all = rangesSaid(text, today, { near: dateISO }), first = all[0]
  // «La semana del 4 tengo reunión a las 9» es un día de esa semana, y no los siete.
  if (!first || first.habit || first.week && !rule) return null
  // La IA a veces cita solo «curso del 9 al 16»: la hora está en lo que sigue.
  const long = norm(whole), value = long.includes(first.text) ? long : norm(text), at = value.indexOf(first.text)
  const before = value.slice(0, at).split(CUT).at(-1), [here, next = ''] = value.slice(at + first.text.length).split(CUT), clause = `${before}${first.text}${here}`
  // «Voy a estar en La Serena del 9 al 16, recuérdame todos los días la pastilla»: esas fechas son del viaje.
  if (STAY.test(`${clause} ${rule ? '' : norm(title)}`) && !(rule && /\b(?:durante|mientras)\b/.test(before))) return null
  const works = SESSIONS.test(`${clause} ${norm(title)}`), inside = all.some(range => dateISO >= range.from && dateISO <= range.to)
  if (!rule) {
    if (!inside || ONCE.test(clause) || /^entre\b/.test(first.text)) return null
    if (!(hasClock(clause) || HOUR_NEXT.test(next) && hasClock(next) || works && (answered || STARTS_NEXT.test(next) && hasClock(next)))) return null
    // «La fiesta es del 9 al 10, desde las 22» es una sola noche.
    const start = minutesOf(time)
    if (addCivilDays(first.from, 1) === first.to && (start === null || start >= 1080 || start + durationMinutes > 1440)) return null
    // La IA puso la última fecha: lo leyó como un plazo.
    if (dateISO === first.to && dates.length < 2) return null
  }
  // Las fechas que la IA puso para lo mismo por otra frase («y el 20 también») no cuentan aquí.
  const days = all.flatMap(range => daysBetween(range, 124)), workdays = days.filter(date => weekdayOf(date) % 6), listed = [...new Set(dates)].filter(date => days.includes(date)).sort()
  let every = rule
  if (!every) {
    // «Del lunes 4 al viernes 15» de un curso son dos semanas de clases, y no el fin de semana de en medio.
    const closes = workdays.length < days.length && all.every(range => weekdayOf(range.from) % 6 && weekdayOf(range.to) % 6)
    const { days: out } = exceptions(value)
    const weekend = works && closes && !out.length && !WITH_WEEKEND.test(value) && !(listed.length > 1 && listed.some(date => !(weekdayOf(date) % 6)))
    every = weekend ? { pattern: 'weekdays' } : withoutDays({ pattern: 'daily' }, out)
    if (!every) return null
    const mine = days.filter(date => fallsOn(every, date))
    // La IA los escribió día por día y son otros: vale lo que entendió.
    if (listed.length > 1 && !(listed.every(date => mine.includes(date)) && (listed.length === mine.length || listed.length <= all.length))) return null
  }
  const fits = date => fallsOn(every, date) && (date > today || date === today && String(time || '').padStart(5, '0') > now)
  const own = daysBetween(first, 400).filter(fits)
  if (own.length < 2) return null
  return { rule: every, from: own[0], to: first.to, days: own, more: all.slice(1).flatMap(range => daysBetween(range, 60)).filter(fits) }
}
