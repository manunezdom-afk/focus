// El lugar de una actividad: sirve para decir cuánto se demora en llegar y a qué hora salir.
const norm = value => String(value || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const words = value => norm(value).match(/[a-z0-9]+/g) || []

/** «La casa», «el gimnasio», «sala 4»: lo entiende quien lo dijo, pero en un mapa no es ningún lugar. */
const COMMON = new Set(('el la los las un una mi mis tu tus su sus de del en a al y por cerca donde mismo mismos '
  + 'casa hogar departamento depto pieza patio jardin living cocina trabajo pega oficina colegio escuela liceo universidad u uni facultad campus biblioteca '
  + 'gimnasio gym cancha estadio pileta piscina parque plaza playa mall tienda supermercado super banco notaria hospital clinica consulta doctor doctora dentista '
  + 'restaurante restaurant cafe bar iglesia centro sala piso torre edificio local taller calle esquina ciudad pueblo norte sur aca aqui alla ahi afuera '
  + 'online virtual zoom meet teams google microsoft whatsapp facetime telefono videollamada llamada internet linea').split(' '))
const SOMEONES = /^(?:(?:el|la|mi|su|tu)\s+)?(?:casa|depto|departamento|oficina|pieza)\s+(?:de|del)\b/

/** «Clínica del Parque» es un nombre; «la cancha del colegio», no. */
const isName = place => (String(place || '').match(/(?:^|\s)\p{Lu}\p{L}{3,}/gu) || []).length > 1

export const isOnTheMap = place => {
  const own = words(place).filter(word => !COMMON.has(word))
  return !SOMEONES.test(norm(place).trim()) && (own.some(word => /[a-z]{2,}/.test(word)) || isName(place) && !/\b(?:meet|teams|zoom)\b/.test(norm(place)))
}

const article = '(?:el |la |los |las |mi |tu |su |un |una )?'
/** «En mi casa», «en la sala 4»: no está en un mapa, pero es lo que dijo. Va como detalle de la actividad, nunca como su lugar. */
export function spokenSpot(place, said) {
  const clean = typeof place === 'string' ? place.normalize('NFC').replace(/\s+/g, ' ').trim() : ''
  const bare = norm(clean).replace(new RegExp(`^(?:en )?${article}`), '')
  if (!bare || clean.length > 60 || isOnTheMap(clean) || /^(?:online|virtual|internet|linea)$/.test(bare)) return null
  const heard = norm(said).replace(/\s+/g, ' ').match(new RegExp(`\\ben (${article})${bare.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}(?![a-z0-9])`))
  if (!heard) return null
  const tail = clean.slice(-bare.length)
  return `En ${heard[1]}${String(said).includes(tail) ? tail : tail.charAt(0).toLowerCase() + tail.slice(1)}`
}

/** El lugar que nombró, o null: uno que la IA supuso no se guarda, y uno que no está en un mapa tampoco. */
export function namedPlace(place, said) {
  const clean = typeof place === 'string' ? place.replace(/\s+/g, ' ').trim() : ''
  if (!clean || clean.length > 160 || !isOnTheMap(clean)) return null
  const heard = words(said), named = words(clean).filter(word => !COMMON.has(word))
  const own = named.length ? named : words(clean).filter(word => word.length > 3)
  return own.every(word => heard.some(other => other === word || word.length > 4 && other.slice(0, 5) === word.slice(0, 5))) ? clean : null
}
