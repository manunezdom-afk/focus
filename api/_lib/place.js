// El lugar de una actividad: sirve para decir cuánto se demora en llegar y a qué hora salir.
const norm = value => String(value || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const words = value => norm(value).match(/[a-z0-9]+/g) || []

/** «La casa», «el gimnasio», «sala 4»: lo entiende quien lo dijo, pero en un mapa no es ningún lugar. */
const COMMON = new Set(('el la los las un una mi mis tu tus su sus de del en a al y por cerca donde mismo mismos '
  + 'casa hogar departamento depto pieza patio jardin living cocina trabajo pega oficina colegio escuela liceo universidad u uni facultad campus biblioteca '
  + 'gimnasio gym cancha estadio pileta piscina parque plaza playa mall tienda supermercado super banco notaria hospital clinica consulta doctor doctora dentista '
  + 'restaurante restaurant cafe bar iglesia centro sala piso torre edificio local taller calle esquina ciudad pueblo norte sur aca aqui alla ahi afuera '
  + 'aula salon laboratorio lab auditorio anfiteatro box planta grande chica chico principal reuniones juntas conferencias clases '
  + 'online virtual zoom meet teams google microsoft whatsapp facetime telefono videollamada llamada internet linea').split(' '))
const SOMEONES = /^(?:(?:el|la|mi|su|tu)\s+)?(?:casa|depto|departamento|oficina|pieza)\s+(?:de|del)\b/

/** «Clínica del Parque» es un nombre; «la cancha del colegio», no. */
const isName = place => (String(place || '').match(/(?:^|\s)\p{Lu}\p{L}{3,}/gu) || []).length > 1

// «Sala Grande 2», con mayúsculas o sin ellas, es una sala de algún edificio.
const ROOM = /^(?:(?:la|el)\s+)?(?:sala|aula|salon|oficina|piso|laboratorio|lab|box|auditorio)\s+(?:grande|chic[ao]|principal|\d+|de (?:reuniones|juntas|clases|conferencias|profesores))\b/

export const isOnTheMap = place => {
  const own = words(place).filter(word => !COMMON.has(word))
  return !ROOM.test(norm(place).trim()) && !SOMEONES.test(norm(place).trim()) && (own.some(word => /[a-z]{2,}/.test(word)) || isName(place) && !/\b(?:meet|teams|zoom)\b/.test(norm(place)))
}

const article = '(?:el |la |los |las |mi |tu |su |un |una )?'
const REMOTE = [[/^video ?(?:llamadas?|conferencias?)$/, 'Por videollamada', /\bvideo ?(?:llamad|conferenci)/], [/^(?:llamadas?|telefono|fono|celular)$/, 'Por teléfono', /\b(?:llamad|telefon|fono\b|celular)/], [/^whats ?app$/, 'Por WhatsApp', /\bwh?ats? ?ap/], [/^zoom$/, 'Por Zoom', /\bzoom\b/],
  [/^(?:google )?meet$/, 'Por Google Meet', /\bmeet\b/], [/^(?:microsoft )?teams$/, 'Por Teams', /\bteams\b/], [/^skype$/, 'Por Skype', /\bskype\b/], [/^(?:on ?line|linea|internet|virtual|remot[oa]|a distancia|distancia)$/, 'En línea', /\b(?:on ?line|en linea|internet|virtual|remot[oa]|a distancia)\b/]]
/** «Déjala por videollamada», y la IA lo escribe como el lugar: es cómo va a ser. Se perdía, y Focus preguntaba otra cosa. */
export function remoteSpot(place, said) {
  const bare = norm(place).replace(/\s+/g, ' ').trim().replace(/^(?:por|en|via|de forma|modalidad)\s+/, '').replace(/^(?:una?|la)\s+/, '')
  return REMOTE.find(([is, , heard]) => is.test(bare) && heard.test(norm(said)))?.[1] || null
}

/** «En mi casa», «en la sala 4»: no está en un mapa, pero es lo que dijo. Va como detalle de la actividad, nunca como su lugar. */
export function spokenSpot(place, said) {
  const clean = typeof place === 'string' ? place.normalize('NFC').replace(/\s+/g, ' ').trim() : ''
  const bare = norm(clean).replace(new RegExp(`^(?:en )?${article}`), '')
  if (!bare || clean.length > 60 || isOnTheMap(clean) || /^(?:online|virtual|internet|linea)$/.test(bare)) return null
  const own = bare.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), heard = norm(said).replace(/\s+/g, ' ').match(new RegExp(`\\ben (${article})${own}(?![a-z0-9])`))
    // «Agrégale lugar: sala grande 2», sin decir «en».
    || ROOM.test(bare) && norm(said).replace(/\s+/g, ' ').match(new RegExp(`(?<![a-z0-9])(${article})${own}(?![a-z0-9])`))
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
