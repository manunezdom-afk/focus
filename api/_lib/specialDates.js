// Dónde está la persona y qué fechas vienen. Son datos calculados: la IA los usa para
// recomendar («el 31 es víspera de Año Nuevo y lo tienes libre»), no los adivina.
import { addCivilDays } from './dateContext.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const pad = value => String(value).padStart(2, '0')
const iso = (year, month, day) => `${year}-${pad(month)}-${pad(day)}`
/** 0 = domingo. */
const weekday = date => new Date(`${date}T12:00:00Z`).getUTCDay()
const nth = (year, month, day, count) => addCivilDays(iso(year, month, 1), (day - weekday(iso(year, month, 1)) + 7) % 7 + 7 * (count - 1))
const nextMonday = date => addCivilDays(date, (8 - weekday(date)) % 7)

/** Domingo de Pascua (calendario gregoriano). */
export function easter(year) {
  const a = year % 19, b = Math.floor(year / 100), c = year % 100, h = (19 * a + b - Math.floor(b / 4) - Math.floor((b - Math.floor((b + 8) / 25) + 1) / 3) + 15) % 30
  const l = (32 + 2 * (b % 4) + 2 * Math.floor(c / 4) - h - c % 4) % 7, m = Math.floor((a + 11 * h + 22 * l) / 451)
  return iso(year, Math.floor((h + l - 7 * m + 114) / 31), (h + l - 7 * m + 114) % 31 + 1)
}

const COUNTRIES = {
  CL: { name: 'Chile', zones: /^(?:America\/(?:Santiago|Punta_Arenas|Coyhaique)|Pacific\/Easter|Chile\/)/, south: true },
  AR: { name: 'Argentina', zones: /^America\/(?:Argentina\/|Buenos_Aires)/, south: true },
  UY: { name: 'Uruguay', zones: /^America\/Montevideo/, south: true }, PY: { name: 'Paraguay', zones: /^America\/Asuncion/, south: true },
  PE: { name: 'Perú', zones: /^America\/Lima/, south: true }, BO: { name: 'Bolivia', zones: /^America\/La_Paz/, south: true },
  MX: { name: 'México', zones: /^America\/(?:Mexico_City|Cancun|Merida|Monterrey|Chihuahua|Ciudad_Juarez|Ojinaga|Mazatlan|Bahia_Banderas|Hermosillo|Tijuana|Matamoros)|^Mexico\//, south: false },
  ES: { name: 'España', zones: /^(?:Europe\/Madrid|Atlantic\/Canary|Africa\/Ceuta)/, south: false },
  US: { name: 'Estados Unidos', zones: /^(?:America\/(?:New_York|Detroit|Chicago|Denver|Phoenix|Los_Angeles|Boise|Anchorage|Indiana\/|Kentucky\/|North_Dakota\/)|Pacific\/Honolulu|US\/)/, south: false },
  // Cerca del ecuador no hay verano ni invierno que contar.
  CO: { name: 'Colombia', zones: /^America\/Bogota/ }, EC: { name: 'Ecuador', zones: /^(?:America\/Guayaquil|Pacific\/Galapagos)/ },
  VE: { name: 'Venezuela', zones: /^America\/Caracas/ }, CR: { name: 'Costa Rica', zones: /^America\/Costa_Rica/ }, PA: { name: 'Panamá', zones: /^America\/Panama/ },
  GT: { name: 'Guatemala', zones: /^America\/Guatemala/ }, SV: { name: 'El Salvador', zones: /^America\/El_Salvador/ }, HN: { name: 'Honduras', zones: /^America\/Tegucigalpa/ },
  NI: { name: 'Nicaragua', zones: /^America\/Managua/ }, DO: { name: 'República Dominicana', zones: /^America\/Santo_Domingo/ }, PR: { name: 'Puerto Rico', zones: /^America\/Puerto_Rico/ },
}
/** Su país: el que contó al decir dónde vive, o el de la hora de su teléfono. */
export function countryOf(tz, memories = []) {
  const home = memories.map(item => norm(item?.content ?? item)).filter(line => /\bvives en\b/.test(line)).join('\n')
  const told = Object.keys(COUNTRIES).find(code => new RegExp(`\\b${norm(COUNTRIES[code].name)}\\b`).test(home))
  return told || Object.keys(COUNTRIES).find(code => COUNTRIES[code].zones.test(tz || '')) || null
}
export const countryName = code => COUNTRIES[code]?.name || null
export function seasonOf(date, code) {
  const south = COUNTRIES[code]?.south
  if (south === undefined || !date) return null
  const month = Number(date.slice(5, 7)), quarter = Math.floor(month % 12 / 3)
  return ['verano', 'otoño', 'invierno', 'primavera'][south ? quarter : (quarter + 2) % 4]
}

/** Los feriados de cada país en un año: `[fecha, nombre]`. Sin su lista, solo los que comparten todos. */
function holidays(code, year) {
  const sunday = easter(year), at = (month, day, name) => [iso(year, month, day), name], from = (days, name) => [addCivilDays(sunday, days), name]
  const newYear = at(1, 1, 'Año Nuevo'), christmas = at(12, 25, 'Navidad'), work = at(5, 1, 'Día del Trabajo'), friday = from(-2, 'Viernes Santo')
  if (code === 'CL') {
    // San Pedro y el Encuentro de Dos Mundos se corren al lunes (ley 19.668).
    const moved = (month, day, name) => { const date = iso(year, month, day), on = weekday(date); return [on >= 2 && on <= 4 ? addCivilDays(date, 1 - on) : on === 5 ? addCivilDays(date, 3) : date, name] }
    const churches = iso(year, 10, 31), patria = weekday(iso(year, 9, 18))
    return [newYear, ...(weekday(iso(year, 1, 2)) === 1 ? [at(1, 2, 'feriado por Año Nuevo')] : []), friday, from(-1, 'Sábado Santo'), work, at(5, 21, 'Glorias Navales'),
      // El solsticio de invierno, en hora de Chile.
      at(6, year % 4 < 2 ? 20 : 21, 'Día de los Pueblos Indígenas'), moved(6, 29, 'San Pedro y San Pablo'), at(7, 16, 'Virgen del Carmen'), at(8, 15, 'Asunción de la Virgen'),
      ...([2, 6].includes(patria) ? [at(9, 17, 'feriado de Fiestas Patrias')] : []), at(9, 18, 'Fiestas Patrias'), at(9, 19, 'Glorias del Ejército'), ...(patria === 3 ? [at(9, 20, 'feriado de Fiestas Patrias')] : []),
      moved(10, 12, 'Encuentro de Dos Mundos'), [weekday(churches) === 2 ? addCivilDays(churches, -4) : weekday(churches) === 3 ? addCivilDays(churches, 2) : churches, 'Día de las Iglesias Evangélicas'],
      at(11, 1, 'Todos los Santos'), at(12, 8, 'Inmaculada Concepción'), christmas]
  }
  if (code === 'AR') {
    const moved = (month, day, name) => { const date = iso(year, month, day), on = weekday(date); return [on === 2 || on === 3 ? addCivilDays(date, 1 - on) : on === 4 || on === 5 ? addCivilDays(date, 8 - on) : date, name] }
    return [newYear, from(-48, 'Carnaval'), from(-47, 'Carnaval'), at(3, 24, 'Día de la Memoria'), at(4, 2, 'Día del Veterano'), friday, work, at(5, 25, 'Revolución de Mayo'), moved(6, 17, 'Paso a la Inmortalidad de Güemes'),
      at(6, 20, 'Día de la Bandera'), at(7, 9, 'Día de la Independencia'), moved(8, 17, 'Paso a la Inmortalidad de San Martín'), moved(10, 12, 'Día de la Diversidad Cultural'), moved(11, 20, 'Día de la Soberanía'), at(12, 8, 'Inmaculada Concepción'), christmas]
  }
  if (code === 'MX') return [newYear, [nth(year, 2, 1, 1), 'Día de la Constitución'], [nth(year, 3, 1, 3), 'Natalicio de Benito Juárez'], work, at(9, 16, 'Día de la Independencia'), [nth(year, 11, 1, 3), 'Día de la Revolución'], christmas]
  if (code === 'CO') {
    const moved = (date, name) => [nextMonday(date), name]
    return [newYear, moved(iso(year, 1, 6), 'Reyes'), moved(iso(year, 3, 19), 'San José'), from(-3, 'Jueves Santo'), friday, work, from(43, 'Ascensión'), from(64, 'Corpus Christi'), from(71, 'Sagrado Corazón'), moved(iso(year, 6, 29), 'San Pedro y San Pablo'),
      at(7, 20, 'Día de la Independencia'), at(8, 7, 'Batalla de Boyacá'), moved(iso(year, 8, 15), 'Asunción'), moved(iso(year, 10, 12), 'Día de la Raza'), moved(iso(year, 11, 1), 'Todos los Santos'), moved(iso(year, 11, 11), 'Independencia de Cartagena'), at(12, 8, 'Inmaculada Concepción'), christmas]
  }
  if (code === 'PE') return [newYear, from(-3, 'Jueves Santo'), friday, work, at(6, 7, 'Batalla de Arica'), at(6, 29, 'San Pedro y San Pablo'), at(7, 23, 'Día de la Fuerza Aérea'), at(7, 28, 'Fiestas Patrias'), at(7, 29, 'Fiestas Patrias'), at(8, 6, 'Batalla de Junín'),
    at(8, 30, 'Santa Rosa de Lima'), at(10, 8, 'Combate de Angamos'), at(11, 1, 'Todos los Santos'), at(12, 8, 'Inmaculada Concepción'), at(12, 9, 'Batalla de Ayacucho'), christmas]
  if (code === 'ES') return [newYear, at(1, 6, 'Reyes'), friday, work, at(8, 15, 'Asunción de la Virgen'), at(10, 12, 'Fiesta Nacional'), at(11, 1, 'Todos los Santos'), at(12, 6, 'Día de la Constitución'), at(12, 8, 'Inmaculada Concepción'), christmas]
  if (code === 'US') return [newYear, at(7, 4, 'Día de la Independencia'), [nth(year, 9, 1, 1), 'Día del Trabajo'], [nth(year, 11, 4, 4), 'Acción de Gracias'], christmas]
  return code ? [newYear, friday, work, christmas] : []
}
/** Fechas que importan aunque ese día se trabaje. */
function occasions(code, year) {
  const may = code === 'MX' ? iso(year, 5, 10) : code === 'ES' ? nth(year, 5, 0, 1) : code === 'AR' ? nth(year, 10, 0, 3) : ['CL', 'CO', 'PE', 'EC', 'UY', 'VE', 'US', 'PR'].includes(code) ? nth(year, 5, 0, 2) : null
  const father = code === 'ES' ? iso(year, 3, 19) : ['CL', 'AR', 'MX', 'CO', 'PE', 'EC', 'VE', 'US', 'PR'].includes(code) ? nth(year, 6, 0, 3) : null
  return [[iso(year, 2, 14), 'San Valentín'], ...(may ? [[may, 'Día de la Madre']] : []), ...(father ? [[father, 'Día del Padre']] : []),
    [iso(year, 10, 31), 'Halloween'], [iso(year, 12, 24), 'Nochebuena'], [iso(year, 12, 31), 'víspera de Año Nuevo'], ...(code ? [] : [[iso(year, 1, 1), 'Año Nuevo'], [iso(year, 12, 25), 'Navidad']])]
}

/** Lo que viene, en orden: `{ date, name, holiday, long }`. `long`: de cuándo a cuándo va el fin de semana largo. */
export function specialDates(todayISO, code, { days = 35, limit = 6 } = {}) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(todayISO || '')) return []
  const year = Number(todayISO.slice(0, 4)), last = addCivilDays(todayISO, days), found = new Map()
  for (const [list, holiday] of [[holidays, true], [occasions, false]]) for (const [date, name] of [...list(code, year), ...list(code, year + 1)]) {
    if (date < todayISO || date > last) continue
    const known = found.get(date)
    found.set(date, { date, name: known ? `${known.name} y ${name}` : name, holiday: holiday || !!known?.holiday })
  }
  const off = date => [0, 6].includes(weekday(date)) || !!found.get(date)?.holiday
  return [...found.values()].sort((a, b) => a.date.localeCompare(b.date)).slice(0, limit).map(item => {
    if (!item.holiday) return item
    let from = item.date, to = item.date
    while (off(addCivilDays(from, -1))) from = addCivilDays(from, -1)
    while (off(addCivilDays(to, 1))) to = addCivilDays(to, 1)
    const length = Math.round((Date.parse(to) - Date.parse(from)) / 864e5) + 1
    return length >= 3 ? { ...item, long: [from, to] } : item
  })
}
/** Los sábados que vienen, con su fecha: para proponer «el 16 de enero» sin calcularlo. */
export const saturdays = (todayISO, count = 5) => Array.from({ length: count }, (_, week) => addCivilDays(todayISO, (6 - weekday(todayISO) + 7) % 7 + 7 * week))
const dayNames = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado']
/** Para la IA: `{ 'jueves 2026-12-31': 'víspera de Año Nuevo' }`. `label` pone «hoy» y «mañana». */
export const datesContext = (found, label) => Object.fromEntries(found.map(({ date, name, holiday, long }) => [`${label(date)} ${date}`,
  `${name}${holiday ? ', feriado' : ''}${long ? `, fin de semana largo de ${dayNames[weekday(long[0])]} a ${dayNames[weekday(long[1])]}` : ''}`]))
