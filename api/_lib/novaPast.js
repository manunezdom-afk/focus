// «¿Cuándo fue la última vez que…?»: el teléfono busca hacia atrás en la agenda (Focus, el
// calendario del iPhone y Google Calendar) y manda solo lo que puede servir. Es información para
// contestar: lo que ya pasó no se cambia ni se vuelve a agendar.
import { dayLabel } from './novaAdvice.js'
import { carriesSecret } from './novaClientSafe.js'

const APPS = { focus: 'Focus', calendar: 'el calendario del iPhone', google: 'Google Calendar' }
const known = Object.keys(APPS)
const listed = value => known.filter(app => Array.isArray(value) && value.includes(app))
const names = list => list.map(app => APPS[app]).join(', ').replace(/, ([^,]*)$/, ' y $1')
export const PAST_LIMITS = Object.freeze({ groups: 30, times: 12, allTimes: 60, title: 100 })

const clean = value => (typeof value === 'string' ? value.slice(0, 1000) : '').replace(/\b(?:https?:\/\/|www\.)\S+/gi, ' ')
  .replace(/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/gu, ' ').replace(/\s+/g, ' ').trim().slice(0, PAST_LIMITS.title)
const civil = value => typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value) && Number.isFinite(Date.parse(`${value}T12:00:00Z`))
  && new Date(`${value}T12:00:00Z`).toISOString().slice(0, 10) === value ? value : null
/** «2026-12-01 19:00», o solo el día si duró todo el día. */
const moment = value => {
  const [day, clock] = typeof value === 'string' ? value.split(' ') : []
  return civil(day) ? { date: day, time: /^(?:[01]\d|2[0-3]):[0-5]\d$/.test(clock) ? clock : null } : null
}

/** Con topes: lo que sobra se recorta, nunca bota el mensaje. `null` si el teléfono no buscó. */
export function sanitizePast(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw) || !civil(raw.since)) return null
  let left = PAST_LIMITS.allTimes
  const groups = (Array.isArray(raw.groups) ? raw.groups : []).slice(0, PAST_LIMITS.groups).flatMap(group => {
    const title = clean(group?.title)
    if (!title || carriesSecret(title)) return []
    const times = (Array.isArray(group.times) ? group.times : []).slice(0, Math.min(PAST_LIMITS.times, left)).map(moment).filter(Boolean)
    left -= times.length
    const total = Number.isInteger(group.total) && group.total >= times.length && group.total < 100000 ? group.total : times.length
    return times.length ? [{ title, total, times }] : []
  })
  const from = civil(raw.from), to = civil(raw.to)
  return { since: raw.since, ...(from && to && from <= to ? { from, to } : {}), apps: listed(raw.apps), unavailable: listed(raw.unavailable),
    match: ['name', 'elsewhere', 'other'].includes(raw.match) ? raw.match : 'other', groups }
}

const DAY = 86_400_000
/** «ayer», «hace 3 semanas»: el modelo no tiene que restar fechas. */
export function ago(date, todayISO) {
  const days = Math.round((Date.parse(`${todayISO}T12:00:00Z`) - Date.parse(`${date}T12:00:00Z`)) / DAY)
  if (!(days >= 0)) return ''
  if (days < 2) return days ? 'ayer' : 'hoy'
  if (days < 14) return `hace ${days} días`
  if (days < 60) return `hace ${Math.round(days / 7)} semanas`
  const months = Math.round(days / 30.44)
  return months < 24 ? `hace ${months} meses` : `hace ${Math.floor(months / 12)} años`
}

export function pastContext(past, dates) {
  if (!past?.groups.length) return null
  return past.groups.map(({ title, total, times }) => ({ title, ...(total > 1 ? { total } : {}),
    times: times.map(({ date, time }, index) => [date, time, dayLabel(date, dates), index ? '' : `(${ago(date, dates.todayISO)})`].filter(Boolean).join(' ')) }))
}

/** Lo que ocupa, para no pagarlo con conversación ni agenda. */
export const pastRoom = past => past ? 350 + past.groups.reduce((sum, group) => sum + 14 + Math.ceil(group.title.length / 2.5) + group.times.length * 16, 0) : 0

export function pastNote(past) {
  if (!past) return ''
  const { since, from, to, apps, unavailable, match, groups } = past
  const range = from ? from === to ? ` el ${from}` : ` entre el ${from} y el ${to}` : ` desde el ${since}`
  const where = names(apps) || 'Focus'
  return ` Si pregunta por algo que ya pasó, past trae lo que encontré en ${where}${match === 'elsewhere' ? ` desde el ${since}` : range}: times va de lo más nuevo a lo más viejo y total es cuántas veces está. Contesta directo y breve, con el día y la fecha en palabras y, si sirve, hace cuánto; está en su agenda, no es prueba de que fue: por la última vez, «la última que tienes es…». Solo pregunta→mode=chat_only sin acciones, y no ofrezcas agendar; si además pide agendar o cambiar algo, van las dos: la acción y la respuesta en userConfirmationText. No muestres nombres de campos ni fechas como 2026-01-31.`
    + (groups.length && match === 'elsewhere' ? ` De eso no hay nada${range}: dilo y cuenta la más cercana de past.` : '')
    + (groups.length && match === 'other' && from ? ` past son todas sus actividades${range}: contesta con las que respondan a su pregunta; si ninguna, di que no lo encontraste.` : '')
    + (groups.length && match === 'other' && !from ? ' Ningún título calza con sus palabras: past son otras actividades suyas. Si una es claramente lo mismo dicho de otra forma, contesta con esa y di cómo se llama; si no, di que no lo encontraste y no nombres las demás.' : '')
    + (!groups.length ? ` No hay nada${range}: si pregunta por eso, dilo así, sin inventar.` : '')
    + (unavailable.length ? ` Ahora no se pudo leer ${names(unavailable)}: dilo, porque puede faltar algo.` : '')
    + (!apps.some(app => app !== 'focus') && !unavailable.length && (!groups.length || match !== 'name') ? ' Solo pude mirar lo guardado en Focus: si no aparece, cuéntale que en Ajustes → Conexiones puede conectar su calendario para buscar también ahí.' : '')
}
