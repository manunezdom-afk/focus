// «Prueba 1 de química» y «Prueba 2 de química», «Leer el capítulo 4» y «Leer el capítulo 5», «Cálculo I» y «Cálculo II»: lo único que las
// distingue es el número, y al comparar nombres solo contaban las palabras de tres letras o más. «La prueba 2 es a las 11» preguntaba cuál de las dos.
const CARDINAL = ['cero', 'uno', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve', 'diez', 'once', 'doce', 'trece', 'catorce', 'quince', 'dieciseis', 'diecisiete', 'dieciocho', 'diecinueve', 'veinte']
const ORDINAL = ['primer', 'segund', 'tercer', 'cuart', 'quint', 'sext', 'septim', 'octav', 'noven', 'decim']
const ROMAN = { i: 1, ii: 2, iii: 3, iv: 4, v: 5, vi: 6, vii: 7, viii: 8, ix: 9, x: 10 }
const MONTHS = 'enero|febrero|marzo|abril|mayo|junio|julio|agosto|sept?iembre|octubre|noviembre|diciembre'
/** Sin tildes, en minúsculas y con «Cálculo II» como «calculo 2». En minúscula solo las que no son otra palabra («vi», «i»). */
export const plain = text => String(text || '').replace(/(?<=\p{L}{3}\s{1,3})(I{1,3}|I[VX]|VI{0,3}|X|iii?|i[vx]|viii?)(?![\p{L}\d])/gu, roman => ROMAN[roman.toLowerCase()])
  .normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()
const valueOf = word => /^\d/.test(word) ? Number(word) : CARDINAL.indexOf(word)

const N = `(?:\\d{1,4}|${CARDINAL.slice(1).join('|')})`
// «La clase 5 y media», «la prueba 3 de la tarde», «la reunión 15 de enero», «atrasa la clase 10 minutos», «la clase 5 a 7»: ahí dice cuándo o cuánto.
const STOP = `(?![a-z0-9]| ?[:/] ?\\d|[.,]\\d| ?(?:hrs?|horas?|h|am|pm|[ap]\\. ?m)\\b| y (?:media|cuarto)\\b| (?:de|en|por) la (?:manana|tarde|noche|madrugada)\\b| de (?:${MONTHS})\\b| (?:en punto|del? (?:dia|mediodia)|antes|despues|mas|menos)\\b| a \\d`
  + '| (?:min|minutos?|segundos?|dias?|semanas?|mes|meses|anos?|veces|personas?|invitad[oa]s?|kilos?|gramos|litros?|metros?|km|kilometros?|lucas?|mil|pesos|paginas?)\\b)'
// «El domingo 3», «a las 9», «cada 2», «para 8»: eso no es el nombre de nada.
const LOOSE = `(?!(?:las|los|del|una|uno|unos|unas|por|para|con|sin|que|como|tipo|entre|desde|hasta|sobre|cada|son|hay|mas|menos|casi|solo|pero|otr[oa]s|est[oa]s|es[oa]s|mis|tus|sus|lunes|martes|miercoles|jueves|viernes|sabado|domingo|hoy|manana|tarde|noche|horas?|antes|despues|luego|${MONTHS}) )`
const LABEL = new RegExp(`(?<![a-zñ0-9])${LOOSE}([a-zñ]{3,}) (?:(?:numero|nro|num|n[°º])\\.? ?|# ?)?(${N}(?: ?(?:,|y|e|o) (?:(?:la|el|las|los) )?${N})*)${STOP}`, 'g')
const SPAN = /(?<![a-zñ0-9])([a-zñ]{3,}s) (?:del? )?(\d{1,3}) al? (\d{1,3})(?![a-z0-9:]| de )/g
// «Cancela la clase 4 y pasa la 3 al viernes»: la 3 también es una clase. «A la 1» es la hora, y «el 3» puede ser el día.
const SAME = new RegExp(`(?<!(?:^|[^a-z])(?:a|de|desde|hasta|para|pa|tipo|como|sobre) )(?<![a-zñ])la (${N})${STOP}`, 'g')
const BEFORE = new RegExp(`(?<![a-zñ])(${ORDINAL.join('|')})[oa]? ([a-zñ]{3,})`, 'g')
// «TP2», «el tp 2», «ej 3».
const CODE = /(?<![a-zñ0-9])(?:([a-zñ]{1,4})-?(\d{1,3})|(tp|ep|ej|pc|pp|tc) ?(?:n[°º]?\.? ?)?(\d{1,2}))(?![a-zñ0-9:]|[.,]\d)/g
const PAIR = /(?<![\d:.,])(?:(?<![a-zñ0-9])([a-zñ]{3,}) )?(?<![\d:.,])(\d{1,2}) ?(?:a|x|vs?\.?|contra) ?(\d{1,2})(?![\d:]|[.,]\d)/g

/** «Las guías 1 y 2», «el capítulo cuatro», «la segunda dosis»: a qué cosa le pone número, y cuál. */
function labels(value) {
  const found = []
  for (const match of value.matchAll(LABEL)) for (const word of match[2].match(new RegExp(N, 'g'))) found.push({ noun: match[1], n: valueOf(word), at: match.index })
  for (const match of found.length ? value.matchAll(SAME) : []) {
    const before = found.filter(({ at, isSame }) => at < match.index && !isSame).at(-1)
    if (before) found.push({ noun: before.noun, n: valueOf(match[1]), isSame: true })
  }
  for (const match of value.matchAll(CODE)) if (!found.some(({ at }) => at === match.index)) found.push({ noun: match[1] || match[3], n: Number(match[2] || match[4]), at: match.index })
  for (const [, noun, from, to] of value.matchAll(SPAN)) if (Number(from) < Number(to) && to - from <= 20) for (let n = Number(from); n <= Number(to); n++) found.push({ noun, n })
  for (const [, root, noun] of value.matchAll(BEFORE)) found.push({ noun, n: ORDINAL.indexOf(root) + 1, isOrdinal: true })
  return found
}
// El mismo mensaje se compara con cada cosa guardada: se lee una sola vez.
const seen = new Map()
function read(text) {
  const key = String(text || '')
  if (!seen.has(key)) {
    if (seen.size >= 200) seen.clear()
    const value = plain(key)
    seen.set(key, { value, labels: /\d|[a-z]/.test(value) ? labels(value) : [], pairs: [...value.matchAll(PAIR)].map(([, noun, a, b]) => ({ noun, id: `${a}-${b}` })) })
  }
  return seen.get(key)
}
const isSame = (a, b) => a === b || `${a}s` === b || `${a}es` === b || `${b}s` === a || `${b}es` === a
const nouns = title => { const { value, labels } = read(title); return [...value.match(/[a-zñ]{3,}/g) || [], ...labels.map(({ noun }) => noun)] }

/** Los números de un nombre: «Prueba 2 de química», «Segunda dosis», «Vuelo LA 800». */
export function numbersIn(title) {
  const { value, labels } = read(title)
  return new Set([...labels.map(({ n }) => n), ...[...value.matchAll(new RegExp(`(?<![\\d:.,/])\\d{1,4}(?![\\d:/]|[.,]\\d| de (?:${MONTHS})\\b)`, 'g'))].map(match => Number(match[0]))])
}
/** «Terminé la guía 1 y la guía 2» → «guia 1», «guia 2». */
export const labelsOf = text => read(text).labels.map(({ noun, n }) => ({ noun: noun.replace(/s$/, ''), n }))
/** El número que lleva como apellido, y no una cantidad: «Prueba 2» sí, «Reserva para 6 personas» no. */
export const labelOf = title => read(title).labels.map(({ noun, n }) => `${noun} ${n}`).join()

/** 1: la frase dice el número de esta («la prueba 2»). -1: dice el de otra («la prueba 3»). 0: no lo dice. */
export function saidNumber(title, text) {
  const own = numbersIn(title), said = read(text)
  if (!own.size || !said.labels.length && !said.pairs.length) return 0
  if (read(title).pairs.some(pair => said.pairs.some(({ id }) => id === pair.id))) return 1
  const words = nouns(title), about = said.labels.filter(({ noun }) => words.some(word => isSame(word, noun)))
  if (about.some(({ n }) => own.has(n))) return 1
  if (!read(title).labels.length || !about.some(({ isOrdinal }) => !isOrdinal)) return 0
  // «La prueba 1 a las 10 y la de historia a las 12»: a «Prueba 3 de historia» la nombra la otra parte, sin su número.
  const apart = said.value.split(/[,;.]| y /).filter(part => !about.some(({ noun }) => new RegExp(`(?<![a-zñ])${noun}(?![a-zñ])`).test(part)))
  return words.some(word => word.length > 3 && !about.some(({ noun }) => isSame(word, noun)) && apart.some(part => new RegExp(`(?<![a-zñ])${word}(?![a-zñ])`).test(part))) ? 0 : -1
}
/** «Leer el libro 3» y «Leer el libro 4» son lo mismo sin su número. */
const rootOf = title => { const { value, labels } = read(title); return value.replace(new RegExp(`(?<![a-zñ])(?:${ORDINAL.join('|')})[oa]?(?![a-zñ])|\\d+|${labels.length ? `(?<![a-zñ])(?:${CARDINAL.slice(1).join('|')})(?![a-zñ])` : '(?!)'}`, 'g'), ' ').replace(/[^a-zñ]+/g, ' ').trim() }
/** «Ya leí el tercer libro», y la IA marcó «Leer el libro 4»: la frase nombra a su hermana, o dice otro número. */
export function meansAnother(title, titles, text) {
  const how = saidNumber(title, text)
  if (how) return how < 0
  const root = rootOf(title), sister = root && titles.find(other => other !== title && saidNumber(other, text) > 0 && rootOf(other) === root)
  if (!sister) return false
  // «La prueba de química el jueves y la prueba 2 el viernes»: a la que no lleva número la nombra la otra parte.
  const kinds = nouns(title).filter(word => word.length > 3)
  return !!numbersIn(title).size || !read(text).value.split(/[,;.]| y /).some(part => !labels(part).length && kinds.some(kind => new RegExp(`(?<![a-zñ])${kind}(?![a-zñ])`).test(part)))
}

/** Cuáles de sus números dice la frase: «terminé las guías 1 y 2», de «Guía 2 de mate», el 2. */
export function itsNumbers(title, text) {
  const own = numbersIn(title), words = own.size ? nouns(title) : []
  return own.size ? [...new Set(read(text).labels.filter(({ noun, n }) => own.has(n) && words.some(word => isSame(word, noun))).map(({ n }) => n))] : []
}

/** Las que pueden ser: «la prueba 2» deja fuera a «Prueba 1 de química» y a «Prueba de química». Si no dice el número de ninguna, quedan como venían. */
export function withoutOthers(items, text, nameOf = item => item.title || item.label) {
  const said = read(text)
  if (!said.labels.length && !said.pairs.length) return items
  const how = items.map(item => saidNumber(nameOf(item), text)), mine = items.filter((_, i) => how[i] === 1).flatMap(item => nouns(nameOf(item)))
  const about = [...said.labels, ...said.pairs].map(({ noun }) => noun).filter(noun => noun && mine.some(word => isSame(word, noun)))
  return items.filter((item, i) => how[i] === 1 || how[i] === 0 && !nouns(nameOf(item)).some(word => about.some(noun => isSame(word, noun))))
}

// «La 2 no», «deja la 1 y la 3», «el 4 a las 8»: con un plan de unidades o de capítulos en pantalla, el número solo dice cuál. «Las 2» son todas.
const ALONE = new RegExp(`(?<!(?:^|[^a-z])(?:a|desde|hasta|para|pa|tipo|como|sobre|antes de|despues de|hora de) )(?<![a-zñ])(?:(?:la|el) (${N})|l[ao]s (${N}(?: ?,| (?:y|e|o|ni)) ${N}(?:(?: ?,| (?:y|e|o|ni)) ${N})*))${STOP}`, 'g')
/**
 * Con un plan en pantalla, cuáles de sus bloques nombra la frase por su número, y en qué parte: «la unidad 2 no» es ese y no los otros dos.
 * `null` si no dice ningún número de ellos. `days`: los días del mes que ya ocupan, porque «el 2» puede ser la fecha.
 */
export function numberedIn(text, titles, days = []) {
  const { value, labels: said } = read(text), own = titles.map(title => read(title).labels.filter(({ isOrdinal }) => !isOrdinal)), kinds = [...new Set(own.flat().map(({ noun }) => noun))]
  if (!kinds.length) return null
  const hits = [], add = (noun, n, at, end) => own.forEach((list, index) => { if (list.some(label => label.n === n && (!noun || isSame(label.noun, noun)))) hits.push({ index, at, end }) })
  const named = said.filter(({ noun, isOrdinal, isSame: isBare }) => !isOrdinal && !isBare && kinds.some(kind => isSame(kind, noun))), taken = []
  for (const match of value.matchAll(LABEL)) if (kinds.some(kind => isSame(kind, match[1]))) {
    taken.push([match.index, match.index + match[0].length])
    for (const word of match[2].matchAll(new RegExp(N, 'g'))) add(match[1], valueOf(word[0]), match.index, match.index + match[0].length)
  }
  for (const { noun, n } of named) if (!hits.length) add(noun, n, 0, value.length)
  let bare = 0
  for (const match of kinds.length === 1 ? value.matchAll(ALONE) : []) {
    if (taken.some(([from, to]) => match.index < to && match.index + match[0].length > from)) continue
    const numbers = [...(match[1] || match[2]).matchAll(new RegExp(N, 'g'))].map(word => valueOf(word[0]))
    if (/^el /.test(match[0]) && numbers.some(n => days.includes(n))) continue
    if (!numbers.some(n => own.some(list => list.some(label => label.n === n)))) continue
    bare++
    for (const n of numbers) add(null, n, match.index, match.index + match[0].length)
  }
  return named.length || bare ? { hits, others: own.flatMap((list, index) => list.length && !hits.some(hit => hit.index === index) ? [index] : []) } : null
}

const COUNT = new RegExp(`^(?:\\d{1,4}|una?|${CARDINAL.slice(1).join('|')})$`), worth = word => /^una?$/.test(word) ? 1 : valueOf(word)
const DIGITS = new RegExp(`(?<![a-zñ0-9:.,/])(?:\\d{1,4}|${CARDINAL.slice(1).join('|')})(?![a-z0-9:/]|[.,]\\d)`, 'g')
// «A las 8», «el 8», «8 de enero», «8 minutos»: eso es cuándo, y no cuántos.
const TIMES = new RegExp(`\\b(?:a|de|desde|hasta|tipo|para|pa) las? ${N}(?:[:.]\\d{2}| y (?:media|cuarto))?|\\b(?:el|dia|lunes|martes|miercoles|jueves|viernes|sabado|domingo) \\d{1,2}\\b(?! [a-z]*(?:personas?|kilos?))|\\b\\d{1,2} de (?:${MONTHS})\\b|\\b${N} ?(?:am|pm|hrs?|horas?|min|minutos?|dias?|semanas?|meses)\\b`, 'g')
/** «La reserva ahora es para 8 personas», «son 3 kilos de papas»: el mismo nombre con otra cantidad, y la dice la frase. */
export function onlyNewNumber(title, before, text) {
  const now = read(title).value.match(/[a-zñ0-9]+/g) || [], was = read(before).value.match(/[a-zñ0-9]+/g) || [], changed = []
  if (now.length !== was.length) return false
  for (const [i, word] of now.entries()) {
    if (COUNT.test(word) && COUNT.test(was[i])) { if (worth(word) !== worth(was[i])) changed.push(worth(word)) }
    else if (!isSame(word, was[i])) return false
  }
  const said = (read(text).value.replace(TIMES, ' ').match(DIGITS) || []).map(valueOf)
  return changed.length > 0 && changed.every(n => said.includes(n))
}
