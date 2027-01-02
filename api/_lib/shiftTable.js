// Una tabla de turnos leída en una foto: qué días vale, quién va en cada fila y a qué hora. Aquí solo se lee; lo que se
// hace con ella está en `shiftAsk.js`. El iPhone escribe cada fila como «lunes: 09:00-15:00 | Ana | Leo», y lo que hay
// encima (el mes, los días en que vale, el nombre de cada columna) tal como está en la foto.
import { addCivilDays } from './dateContext.js'

export const plain = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
export const wordsIn = text => plain(text).match(/[a-z0-9]+/g) || []
export const DAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
export const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']
const MONTH = String.raw`(?:de\s+)?(ene(?:ro)?|feb(?:rero)?|mar(?:zo)?|abr(?:il)?|mayo?|jun(?:io)?|jul(?:io)?|ago(?:sto)?|sep(?:t(?:iembre)?)?|set(?:iembre)?|oct(?:ubre)?|nov(?:iembre)?|dic(?:iembre)?)\b\.?`
export const monthOf = name => name ? MONTHS.findIndex(month => month.startsWith(plain(name).replace(/^set/, 'sep').slice(0, 3))) + 1 : 0

const pad = number => String(number).padStart(2, '0'), stamp = iso => Date.parse(`${iso}T12:00:00Z`)
export const weekday = iso => new Date(stamp(iso)).getUTCDay()
/** La fecha, o null si ese mes no tiene ese día. */
const civil = (year, month, day) => {
  const iso = `${year}-${pad(month)}-${pad(day)}`, at = stamp(iso)
  return month >= 1 && month <= 12 && Number.isFinite(at) && new Date(at).toISOString().slice(0, 10) === iso ? iso : null
}
/** Sin año escrito, el que la deja más cerca, y antes hacia adelante: en diciembre, «5 de febrero» es el que viene. */
const nearest = (month, day, today) => [-1, 0, 1].map(step => civil(Number(today.slice(0, 4)) + step, month, day)).filter(Boolean)
  .map(iso => ({ iso, far: stamp(iso) - stamp(today) })).sort((a, b) => (a.far < 0 ? -3 : 1) * a.far - (b.far < 0 ? -3 : 1) * b.far)[0]?.iso || null

const DATE = String.raw`(\d{1,2})(?:\s?\/\s?(\d{1,2})(?:\s?\/\s?(?:20)?\d{2})?)?(?:\s*${MONTH})?(?:\s*(?:del?\s+)?(20\d\d))?`
const RANGE = new RegExp(String.raw`(?<![\d/:.])${DATE}\s*(?:-|–|—|\bal?\b|\bhasta\b)\s*(?:el\s+)?(?:(?:${DAYS.join('|')})\s+)?${DATE}(?![\d/:])`, 'g')
const hasClock = text => /\d\s?[:h]\s?\d{2}\b/.test(text)
/** «1-7 y 15-21 de febrero», «del 29 de marzo al 4 de abril», «1/2 al 7/2»: los tramos de días que dice una línea. */
export function rangesIn(line, { month = 0, year = 0 } = {}, today) {
  const text = plain(line).replace(/\b(\d{1,2})[-.](\d{1,2})(?:[-.]\d{2,4})?(\s+al?\s+(?:el\s+)?)(\d{1,2})[-.](\d{1,2})(?:[-.]\d{2,4})?\b/g, '$1/$2$3$4/$5')
  if (hasClock(text)) return []
  const found = [...text.matchAll(RANGE)].map(([, from, n1, m1, y1, to, n2, m2, y2]) => ({ from: Number(from), to: Number(to), first: Number(n1) || monthOf(m1), last: Number(n2) || monthOf(m2), year: Number(y2 || y1) || year }))
  // «1-7 y 15-21 de febrero»: el mes se escribe una vez, al final.
  let next = 0
  for (const range of [...found].reverse()) { range.last ||= range.first && range.from <= range.to ? range.first : next; next = range.first || range.last || next }
  let before = 0
  return found.flatMap(range => {
    const last = range.last || before || month
    if (!last) return []
    const first = range.first || (range.from <= range.to ? last : last === 1 ? 12 : last - 1)
    before = last
    const to = range.year ? civil(range.year, last, range.to) : nearest(last, range.to, today), from = to && civil(Number(to.slice(0, 4)) - (first > last ? 1 : 0), first, range.from)
    return from && from <= to && stamp(to) - stamp(from) <= 62 * 864e5 ? [{ from, to }] : []
  })
}
const daysOf = ({ from, to }) => { const days = []; for (let day = from; day <= to; day = addCivilDays(day, 1)) days.push(day); return days }

const ROW = new RegExp(String.raw`^(${DAYS.join('|')})(?:\s+(\d{1,2})(?:\s?\/\s?(\d{1,2})(?:\s?\/\s?\d{2,4})?)?)?\s*:\s*(?=\S)`)
function rowOf(line) {
  const [start, day, number, month] = plain(line).match(ROW) || []
  return start ? { day: DAYS.indexOf(day), number: Number(number) || null, month: Number(month) || null, cells: line.slice(start.length).split(/\s*\|\s*/).map(cell => cell.trim()) } : null
}
const OWN = /^(\p{L}[^:|]{0,39}):\s+(\S.*)$/u
/** «Semana 1», «Segunda semana», «Semana par»: tablas que van una después de otra. */
const WEEK = /\bsemana\s*(?:n[°º.]*\s*)?(?:\d{1,2}|[a-e]|i{1,3}|iv|v|par|impar|uno|dos|tres|cuatro|cinco)\b|\b(?:primera|segunda|tercera|cuarta|quinta|[1-5]\s?(?:a|ra|da|ta|°|º|ª))\s+semana\b/, isWeek = table => table.intro.some(line => WEEK.test(plain(line)))
export const mondayOf = date => addCivilDays(date, -((weekday(date) + 6) % 7))
/** El día 8 que cae lunes: el del mes que dice la foto o, si no dice ninguno, el que esté más cerca. */
function dateOf(row, context, today, previous) {
  const month = row.month || context.month
  if (!month) return Array.from({ length: 75 }, (_, index) => addCivilDays(today, index - 14)).find(iso => iso >= (previous || '') && Number(iso.slice(8)) === row.number && weekday(iso) === row.day) || null
  const first = context.year ? civil(context.year, month, row.number) : nearest(month, row.number, today)
  // Del 29 de un mes al 4 del que sigue, bajo el título de un solo mes.
  const [year, place] = (first || today).split('-').map(Number), after = previous && first < previous ? civil(place === 12 ? year + 1 : year, place === 12 ? 1 : place + 1, row.number) : first
  return after && weekday(after) === row.day ? after : null
}

/**
 * Cada tabla de la foto: el nombre de sus columnas y sus filas, con las fechas de cada una. `isDated`: la foto dice qué días son. `isByPerson`: los
 * nombres iban a la izquierda y los días arriba; el iPhone escribe «lunes 1: Ana: Tienda 9-15 | Leo: Libre», y aquí queda una fila por persona.
 */
export function tablesIn(text, today) {
  const lines = String(text || '').normalize('NFC').split('\n').map(line => line.trim()).filter(Boolean), tables = []
  const outside = lines.filter(line => !rowOf(line) && !hasClock(plain(line))).map(plain)
  const named = outside.map(line => line.match(new RegExp(String.raw`\b(${MONTHS.join('|')}|setiembre)\b`))?.[1]).find(Boolean), year = Number(outside.map(line => line.match(/\b20\d\d\b/)?.[0]).find(Boolean)) || 0
  const context = { month: monthOf(named), year }
  let intro = [], table = null
  for (const line of lines) {
    const row = rowOf(line)
    if (!row) { if (table) { table = null; intro = [] } intro.push(line); continue }
    if (!table) { table = { intro, rows: [] }; tables.push(table) }
    table.rows.push(row)
  }
  const place = row => (row.day + 6) % 7
  for (const [index, each] of tables.entries()) {
    const head = each.intro.findLast(line => line.includes(' | '))?.split(/\s*\|\s*/).map(cell => cell.trim()) || null
    each.ranges = []
    for (const line of [...each.intro].reverse()) if ((each.ranges = rangesIn(line, context, today)).length) break
    // Una nota suelta en medio de la tabla la parte en dos: lo que sigue es la misma, con sus columnas y sus fechas.
    const last = tables[index - 1], goesOn = last && !head && !each.ranges.length
    each.isMore = !!goesOn && place(each.rows[0]) > place(last.rows.at(-1)) && !isWeek(each)
    if (each.isMore) each.ranges = last.ranges
    // El primer nombre es el de los días («Día», «Fecha»), salvo que no lo hayan escrito.
    const fits = width => each.rows.some(row => row.cells.length === width), isDay = head && /^(?:dias?|fechas?|semanas?)\b/.test(plain(head[0]))
    each.isByPerson = each.rows.every(row => row.cells.every(cell => OWN.test(cell)))
    if (each.isByPerson) { each.columns = null; each.rows = each.rows.flatMap(row => row.cells.map(cell => ({ ...row, cells: cell.match(OWN).slice(1) }))); continue }
    each.columns = goesOn ? last.columns : !head ? null : isDay || fits(head.length - 1) && !fits(head.length) ? head.slice(1) : fits(head.length) ? head : null
  }
  for (const each of tables) {
    let previous = null
    for (const row of each.rows) {
      const date = row.number && !each.ranges.length ? dateOf(row, context, today, previous) : null
      if (date) previous = date
      row.dates = each.ranges.length ? each.ranges.flatMap(daysOf).filter(iso => weekday(iso) === row.day && (!row.number || Number(iso.slice(8)) === row.number)) : date ? [date] : []
    }
    each.isDated = each.rows.some(row => row.dates.length)
  }
  // Sin ninguna fecha en las filas ni en los títulos.
  if (tables.length && tables.every(each => !each.isDated && !each.rows.some(row => row.number))) {
    let count = 0
    for (const each of tables) each.week = each.isMore ? count - 1 : count++
    const weeks = count > 1 && areWeeks(tables) ? count : 1, from = !context.month ? null : context.year ? civil(context.year, context.month, 1) : nearest(context.month, 1, today), to = from && addCivilDays(addCivilDays(from, 31).slice(0, 8) + '01', -1)
    const mondays = []
    if (from) for (let monday = mondayOf(from); monday <= to; monday = addCivilDays(monday, 7)) mondays.push(monday)
    // «Turnos de enero», y debajo una sola semana: vale para todo el mes. «Semana 1» a «Semana 4» son las cuatro de ese mes, si tiene cuatro.
    const isSure = weeks === 1 || weeks === mondays.length
    for (const each of tables) {
      Object.assign(each, { weeks, week: weeks > 1 ? each.week : 0, starts: weeks > 1 ? mondays.slice(0, mondays.length - weeks + 1) : [] })
      if (!from || !isSure) continue
      each.isDated = true; each.isMonth = weeks === 1
      for (const row of each.rows) row.dates = (weeks === 1 ? daysOf({ from, to }) : [addCivilDays(mondays[each.week], place(row))]).filter(iso => weekday(iso) === row.day && iso >= from && iso <= to)
    }
  }
  const legend = legendIn(lines.filter(line => !rowOf(line) && !line.includes(' | ')))
  return tables.map(({ columns, rows, isDated, isMonth, isByPerson, week = 0, weeks = 0, starts = [] }) => ({ columns, rows, isDated, isMonth: !!isMonth, legend, isByPerson: !!isByPerson, week, weeks, starts }))
}
/** ¿Son semanas distintas? Lo dicen los títulos, o la misma persona, que va el mismo día en dos tablas. Si no, son dos lugares a la vez. */
function areWeeks(tables) {
  const seen = new Set()
  return tables.some(isWeek) || tables.some(({ rows, isByPerson }) => {
    const own = new Set(rows.flatMap(row => (isByPerson ? row.cells.slice(0, 1) : row.cells.flatMap(cell => peopleOf(cell))).map(name => `${row.day} ${said(name)}`))), twice = [...own].some(key => seen.has(key))
    own.forEach(key => seen.add(key))
    return twice
  })
}
/** Una tabla sin fechas, en las semanas que dijo la persona. Si la foto trae varias, van seguidas desde la primera. */
export const datedFrom = (tables, mondays) => tables.map(table => ({ ...table, isDated: true, rows: table.rows.map(row => ({ ...row, dates: (table.weeks > 1 ? [addCivilDays(mondays[0], 7 * table.week)] : mondays).map(monday => addCivilDays(monday, (row.day + 6) % 7)) })) }))

const CLOCK = String.raw`(\d{1,2})(?:\s?[:.h]\s?(\d{2}))?\s?(?:hrs?\b\.?|horas\b|h\b)?\s?([ap]\.?\s?m\b\.?)?`
const SPAN = new RegExp(String.raw`(?<![\d:./])${CLOCK}\s*(?:-|–|—|\bal?\b|\bhasta\b)\s*(?:las?\s)?\s*${CLOCK}(?![\d:])`, 'g')
const glued = text => String(text || '').normalize('NFC').replace(/\b([01]\d|2[0-3])([0-5]\d)(\s*(?:-|–|—|a)\s*)([01]\d|2[0-3])([0-5]\d)\b/g, '$1:$2$3$4:$5')
const half = (hour, said) => hour % 12 + (/^p/.test(said) ? 12 : 0)
/** «09:00-15:00», «9 a 15 hrs», «8 am - 4 pm»: de qué minuto a qué minuto. Con dos tramos («9 a 13 y 15 a 19»), los dos. */
export function hoursIn(cell) {
  const text = plain(glued(cell)), spans = [...text.matchAll(SPAN)].flatMap(match => {
    const [whole, h1, m1, p1, h2, m2, p2] = match
    let from = Number(h1), to = Number(h2)
    if (from > 24 || to > 24 || Number(m1 || 0) > 59 || Number(m2 || 0) > 59) return []
    if (p1 || p2) {
      const first = p1 || (from % 12 < to % 12 ? p2 : /^p/.test(p2) ? 'am' : 'pm'), last = p2 || (to % 12 > from % 12 ? p1 : /^p/.test(p1) ? 'am' : 'pm')
      from = half(from, first); to = half(to, last)
    }
    // «10 a 6»: de las diez a las seis de la tarde. «22 a 6» sí pasa de un día al otro.
    from = from * 60 + Number(m1 || 0); to = to * 60 + Number(m2 || 0)
    if (!p1 && !p2 && to <= from && from <= 720 && to <= 720) to += 720
    return from % 1440 === to % 1440 ? [] : [{ from: from % 1440, to: to % 1440, at: match.index, end: match.index + whole.length }]
  })
  if (spans.length) return spans
  const alone = text.match(/(?<![\d:.])([01]?\d|2[0-3])[:.]([0-5]\d)(?![\d:])(?:\s?hrs?\b\.?)?/)
  return alone ? [{ from: Number(alone[1]) * 60 + Number(alone[2]), to: null, at: alone.index, end: alone.index + alone[0].length }] : []
}
const NOT_CODES = /^(?:de|del|la|el|en|al|es|un|y|o|a|con|por|se|su|hr|hrs|am|pm)$/
/** «M: 08:00-14:00», «T = 14 a 20», «Noche (22:00-06:00)»: qué hora es cada letra de la tabla. */
function legendIn(lines) {
  const legend = new Map()
  for (const line of lines) for (const [index, { from, to, at }] of hoursIn(line).entries()) {
    const code = plain(glued(line)).slice(index ? hoursIn(line)[index - 1].end : 0, at).match(/(?<![a-z0-9])([a-z]{1,2}\d?|\d|mananas?|tardes?|noches?|madrugadas?)\s*[:=(–—-]*\s*(?:de\s+)?$/)?.[1]
    if (to !== null && code && !NOT_CODES.test(code) && !legend.has(code)) legend.set(code, { from, to })
  }
  return legend
}
/** La hora de una celda: la que trae escrita o la de su letra. */
const hoursOf = (cell, legend) => { const spans = hoursIn(cell); return spans.length || !legend?.size ? spans : wordsIn(cell).filter(word => legend.has(word)).map(word => legend.get(word)) }
const withoutHours = cell => { let text = glued(cell); for (const { at, end } of hoursIn(cell).reverse()) text = `${text.slice(0, at)} ${text.slice(end)}`; return text }
const clean = text => withoutHours(text).replace(/[*•·|()[\]]+/g, ' ').replace(/\s+/g, ' ').replace(/^[\s.,:;–—-]+|[\s.,:;–—-]+$/g, '')

const FREE = /^(?:dias? )?(?:libres?|descansos?|off|francos?|no trabaja\w*|vacaciones|licencia|permiso|feriado|cerrad[oa]|sin turno|ningun[oa]|nadie|n a|x)?$/, PART = /^(?:turno (?:de )?(?:la )?)?(?:dia|manana|tarde|noche|madrugada|am|pm)s?$/
const EVERYONE = /^(?:amb[oa]s|compartid[oa]s?|tod[oa]s|l[oa]s dos|todo el (?:equipo|personal)|equipo|junt[oa]s)$/
const SOMEONE = /^(?:turnos?|personas?|personal|nombres?|quien(?: va)?|encargad\w*|responsables?|a cargo|trabajador\w*|funcionari\w*|equipo|asignad\w*|titular\w*|colaborador\w*|vendedor\w*|vendedora?s?)$/
const PLACE = /^(?:puestos?|lugar(?:es)?|sucursal(?:es)?|areas?|funcion(?:es)?|cargos?|rol(?:es)?|actividad(?:es)?|tareas?|local(?:es)?|salas?|seccion(?:es)?|sector(?:es)?|estacion(?:es)?)$/
// «Asignatura», «Ramo»: lo que hay debajo no son personas.
const THING = /^(?:asignaturas?|ramos?|materias?|cursos?|clases?|modulos?|talleres?|pruebas?|examen(?:es)?|evaluacion(?:es)?|contenidos?|temas?|detalles?|observacion(?:es)?|notas?|comentarios?)$/
const said = text => wordsIn(text).join(' ')
const OFF = /^(?:libre\w?|descansos?|off|francos?|vacaciones|licencia|permiso|feriado|cerrad[oa])$/, SPLIT = /\s*[/,+&;]\s*|\s+[ye]\s+/i
/** ¿Esa casilla dice que no trabaja? «L», si la foto explica las demás letras, también. */
const isOff = (cell, legend) => { const words = wordsIn(withoutHours(cell)); return words.length > 0 && words.every(word => OFF.test(word) && !/^cerrad/.test(word) || legend?.size > 0 && /^(?:l|li|lib)$/.test(word)) }
/** «Ana», de «Ana M» o de «Ana libre». */
const nameIn = (part, legend) => clean(clean(part).split(' ').filter(word => !OFF.test(said(word)) && !legend?.has(said(word))).join(' '))
/** «Ana / Leo», «Ana y Leo», «Ana*»: quiénes están en esa celda. */
const peopleOf = (cell, legend) => withoutHours(cell).split(SPLIT).map(part => nameIn(part, legend)).filter(name => /\p{L}{2}/u.test(name) && !FREE.test(said(name)) && !PART.test(said(name)))
/** «Ana» y «Ana P.» son la misma; «Ana P.» y «Ana R.», no. */
export const sameOne = (one, other) => { const a = wordsIn(one), b = wordsIn(other); return a.length > 0 && a[0] === b[0] && (a.length < 2 || b.length < 2 || a[1][0] === b[1][0]) }

/** Quiénes salen en las tablas, como están escritos y del que más aparece al que menos. */
export function peopleIn(tables) {
  const found = []
  const add = name => { const known = found.find(other => said(other.name) === said(name)); known ? known.times++ : found.push({ name, times: 1 }) }
  for (const { columns, rows, legend, isByPerson } of tables) for (const row of rows) for (const [index, cell] of row.cells.entries()) {
    if (isByPerson && index) continue
    const title = columns?.length === row.cells.length ? said(clean(columns[index])) : ''
    if (!PLACE.test(title) && !THING.test(title) && !/^(?:hora|horario|jornada)/.test(title)) for (const name of peopleOf(cell, legend)) if (!EVERYONE.test(said(name)) && name.split(' ').length <= 4) add(name)
  }
  // «Día | Ana | Leo», con la hora en cada celda: el nombre está arriba.
  for (const { columns, rows, legend } of tables) for (const [index, column] of (columns || []).entries()) {
    const own = rows.filter(row => row.cells.length === columns.length).map(row => row.cells[index])
    if (columns.length > 1 && own.length && own.every(cell => hoursOf(cell, legend).length || FREE.test(said(cell))) && own.some(cell => hoursOf(cell, legend).length) && !/^(?:hora|jornada|turno)/.test(said(column)) && clean(column)) add(clean(column))
  }
  return found.sort((a, b) => b.times - a.times).map(({ name }) => name)
}

/**
 * ¿Son personas? «Matemáticas» e «Historia» también se repiten: lo son si van en más de una columna, si la columna dice «Encargado», si cada columna
 * es de alguien o si, sin columnas, cada cual lleva su hora. Quien sale siempre en la misma lo es si en esa columna también va una de ellas.
 */
export const arePeople = (tables, names) => {
  const places = names.map(name => new Set(tables.flatMap(({ columns, rows, legend, isByPerson }) => rows.flatMap(row => row.cells.flatMap((cell, index) => !(isByPerson && index) && peopleOf(cell, legend).some(one => sameOne(one, name)) ? [columns?.length === row.cells.length ? said(clean(columns[index])) : row.cells.some(other => hoursOf(other, legend).length) ? 'turno' : `${index}`] : [])))))
  const isSure = under => under.size !== 1 || SOMEONE.test([...under][0]), shared = new Set(places.filter(isSure).flatMap(under => [...under]))
  return names.length > 0 && places.every(under => isSure(under) || shared.has([...under][0]))
}

const sentence = text => { const name = text.length > 4 && text === text.toUpperCase() ? text.toLowerCase() : text; return name ? name[0].toUpperCase() + name.slice(1) : name }
/** Cómo se llama ese turno: lo que dice su columna («Bodega»). «Encargado» o «Tarde» no dicen dónde: queda «Turno», «Turno de tarde». */
function titleOf(column, row, columns) {
  const name = clean(column), text = said(name), at = columns?.findIndex(other => other !== column && PLACE.test(said(clean(other)))) ?? -1, place = at >= 0 && columns.length === row.cells.length ? clean(row.cells[at]) : ''
  const part = text.match(/^(?:turno (?:de )?(?:la )?)?(manana|tarde|noche|madrugada)$/)?.[1]
  if (part) return place ? sentence(place) : `Turno de ${part === 'manana' ? 'mañana' : part}`
  return !text || SOMEONE.test(text) || /^(?:am|pm)$/.test(text) ? sentence(place) || 'Turno' : /^\d+$/.test(text) ? `Turno ${text}` : sentence(name).slice(0, 80)
}

/**
 * Los turnos de alguien, uno por fecha, en orden. `noHour`: las fechas en que aparece sin una hora («domingo | Cerrado | Ambos»). `isStarred`: su
 * nombre lleva un asterisco, y la foto lo explica en una nota. `isUnread`: hay algo escrito que el iPhone no alcanzó a leer.
 */
export function shiftsFor(tables, who) {
  const shifts = [], noHour = [], inOrder = (a, b) => a.date.localeCompare(b.date) || (a.from || 0) - (b.from || 0)
  for (const { columns, rows, legend, isByPerson } of tables) for (const row of rows) {
    const heads = columns?.length === row.cells.length ? columns : null, spans = row.cells.map(cell => hoursOf(cell, legend)), isUnread = row.cells.includes('?'), own = heads ? heads.findIndex(column => sameOne(clean(column), who)) : -1, isClosed = row.cells.some(cell => /^cerrad[oa]$/.test(said(cell)))
    for (const [index, cell] of row.cells.entries()) {
      const part = own >= 0 ? cell : withoutHours(cell).split(SPLIT).find(one => peopleOf(one, legend).some(name => sameOne(name, who) || EVERYONE.test(said(name))))
      if (own >= 0 ? index !== own : part === undefined || isByPerson && index) continue
      const head = heads?.[index] || '', column = own >= 0 ? nameIn(cell, legend) : isByPerson ? nameIn(row.cells[1], legend).replace(/^\?$/, '') : head
      // «Ana libre», o su nombre bajo la columna «Libre».
      if (clean(part).split(' ').some(word => OFF.test(said(word))) && !hoursIn(cell).length || own >= 0 && FREE.test(said(clean(cell))) && !spans[index].length || own < 0 && said(clean(head)) && FREE.test(said(clean(head)))) continue
      // La hora está en su celda, en la más cercana de la fila o arriba, en el nombre de la columna. Entre dos igual de cerca, del mismo lado que en el resto de la fila.
      const side = spans[0].length ? 1 : -1, beside = [...row.cells.keys()].filter(other => spans[other].length).sort((a, b) => Math.abs(a - index) - Math.abs(b - index) || (a - b) * side)[0]
      const hours = spans[index].length ? spans[index] : beside !== undefined ? spans[beside] : hoursIn(head)
      // «Ana | Libre»: lo dice la casilla de al lado.
      if (!hours.length && row.cells.some(cell => isOff(cell, legend))) continue
      const title = titleOf(column, row, heads), isStarred = /\*/.test(part)
      for (const date of row.dates) {
        if (!hours.length) noHour.push({ title, column: head, date, isClosed, isStarred, isUnread })
        for (const { from, to } of hours) if (!shifts.some(other => other.date === date && other.from === from && other.title === title)) shifts.push({ title, column: head, date, from, to, isStarred })
      }
    }
  }
  return { shifts: shifts.sort(inOrder), noHour: noHour.sort(inOrder) }
}
