// Focus da a elegir («¿el yoga o la reunión con Ana?») y la persona contesta «la primera», «la de las 3», «las dos». Qué eligió se lee de
// lo que Focus acaba de ofrecer. Antes eso no contaba: pedía «Aplicar» sin necesidad, preguntaba otra vez cuál, o leía «las 3» como la hora nueva.
import { clockMentions } from './novaCaptureEvidence.js'
import { labelOf, numbersIn } from './numbered.js'

// Mismo largo que lo que escribió: así se sabe qué palabras cambiar por el nombre.
const plain = text => [...String(text || '')].map(letter => { const bare = letter.normalize('NFD')[0].toLowerCase(); return bare.length === letter.length ? bare : letter }).join('')
const minutesOf = item => { const at = String(item?.time || '').split(/\s+-\s+/)[0].match(/^(\d{1,2}):(\d{2})\s*([ap])?/i); return at ? (at[3] ? Number(at[1]) % 12 + (/p/i.test(at[3]) ? 12 : 0) : Number(at[1])) * 60 + Number(at[2]) : null }
const atClock = (item, clocks) => minutesOf(item) !== null && clocks.includes(minutesOf(item) % 720)

/**
 * Lo que Focus ofreció, en el orden en que lo nombró. Vacío si no se sabe: dos con el mismo nombre y sin decir el día ni la hora.
 * `names(item, text)` y `onDay(text, date)` son las del que llama.
 */
export function offeredIn(question, items, { names, onDay }) {
  const text = String(question || ''), asks = plain(text.slice(Math.max(text.lastIndexOf('¿'), 0)))
  // «¿A qué hora muevo el yoga y la reunión?»: ahí «a la 1» y «el 2» dicen cuándo.
  if (text.length > 1200 || !/\?\s*$/.test(text) || /\b(?:que (?:hora|dia|fecha|tan)|cuando|cuant[oa]s?|donde|como|por que|con quien)\b/.test(asks)) return []
  // «Mañana tienes alarmas a las 07:00 y a las 07:15. ¿Cuál quito?»: se nombran por su hora.
  const alarms = /\balarmas a las? \d/.test(plain(text)) ? items.filter(item => item?.alarm) : []
  return inOrder(text, alarms.length ? alarms : items, { names: alarms.length ? (item, part) => atClock(item, clockMentions(part)) : names, onDay })
}
/** «Listo. Te dejé 2 eventos: • Dentista… • Almuerzo…» → «el segundo es a las 2»: los de ese recibo. */
export const savedIn = (receipt, items, reads) => /^listo\b[^\n]{0,80}\n/.test(plain(receipt)) && String(receipt).length <= 4000 ? inOrder(receipt, items, reads) : []
function inOrder(text, items, { names, onDay }) {
  const found = []
  // Los nombres entre comillas no se parten: «Cena con Pía y Leo».
  for (const part of text.replace(/«[^«»]{1,120}»/g, name => name.replace(/\s/g, '\u00a0')).split(/[;•\n?¿]|,(?!\d)| (?:o|u|y|e|ni) |(?<=\p{L}{2,})[.:](?=\s)/u)) {
    let here = items.filter(item => item?.id && names(item, part.replace(/\u00a0/g, ' ')))
    // «Prueba 1 de química» el martes 5 y «Prueba 2 de química» el martes 12, a la misma hora: el nombre entero, y después el número del día.
    const said = plain(part.replace(/\u00a0/g, ' '))
    for (const only of [item => said.includes(`«${plain(item.title || item.label).trim()}»`), item => item.date && onDay(part, item.date), item => item.date && new RegExp(`(?<![\\d:])${Number(item.date.slice(8))}(?![\\d:])`).test(said), item => atClock(item, clockMentions(part)), item => item.date && item.date === found[0]?.date])
      if (here.length > 1 && here.some(only)) here = here.filter(only)
    if (here.length > 1) return []
    if (here.length && !found.includes(here[0])) found.push(here[0])
  }
  return found
}

// «El de hoy», «la de las 3»: solo dice cuándo. «Lo del pan mañana» habla del pan.
export const whenOnly = /^(?:l|la|las|los|el|de|del|en|por|a|al|que|y|hoy|manana|pasado|tarde|noche|mediodia|medio|dia|media|cuarto|am|pm|hrs?|horas?|lunes|martes|miercoles|jueves|viernes|sabado|domingo|enero|febrero|marzo|abril|mayo|junio|julio|agosto|sep?tiembre|octubre|noviembre|diciembre|proxim[oa]|siguiente|viene|un[ao]?|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|porfa|gracias|nomas)$/
const COUNT = ['uno', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve', 'diez']
const ORDER = [['primer', 0], ['segund', 1], ['tercer', 2], ['cuart', 3], ['quint', 4], ['ultim', -1]]
// Después de «la primera» no viene otra cosa: «la primera semana» y «el primero de enero» no eligen.
const ends = '(?=\\s*(?:$|[.,;:!\\n]|(?:y|e|pero|porfa|por favor|gracias|nomas|no mas|solamente|solo|si|a las?|para|pa|al|de (?:las|los|esas|esos)|que|es|era|va|queda|sea|mejor|tambien|dura)(?![a-z])))'
/** Lo que eligió con esa respuesta: `{ ids, text }`, y `text` es la respuesta con los nombres puestos. `null` si no dice cuál. */
export function chosenFrom(answer, offered, { names, onDay, which = false }) {
  const whole = String(answer || ''), said = plain(whole), all = offered.length
  // Entre «Guía 2» y «Guía 3», «la 2» es la Guía 2 y no la segunda que se nombró.
  const numbered = offered.some(item => labelOf(item.title || item.label)), byNumber = n => offered.filter(item => numbersIn(item.title || item.label).has(n))
  if (!all || !said.trim() || said.length > 160) return null
  // `spots`: qué pedazo de la respuesta señala qué.
  const spots = [], add = (from, to, items, of = '') => { if (!spots.some(spot => from < spot.to && to > spot.from)) spots.push({ from, to, items, of }) }
  const but = said.match(/\b(?:menos|excepto|salvo)\b/)?.index ?? said.length
  // «Las dos», y no «a las dos» ni «la de las dos».
  const count = { 2: '(?:dos|2)', 3: '(?:tres|3)', 4: '(?:cuatro|4)' }[all]
  for (const pattern of [/(?<![a-z])(?<!\b(?:es|seria|fue|era) )(?:a )?tod[oa]s?\b(?! (?:el|la|los|las|mi|mis|bien|listo|ok|claro)\b)(?: (?:ell[oa]s|es[oa]s|est[oa]s))?/g, all === 2 && /(?<![a-z])(?:a )?amb[oa]s(?: cosas)?\b/g,
    !!count && new RegExp(`(?<!\\b(?:a|de|desde|hasta|para|pa|tipo|como|son|antes|despues) )(?<![a-z])l[oa]s ${count}(?: (?:cosas?|actividades|tareas))?${ends}`, 'g')])
    if (pattern) for (const match of said.matchAll(pattern)) if (match.index < but) add(match.index, match.index + match[0].length, offered)
  if (all > 1) for (const [root, at] of ORDER) for (const match of said.matchAll(new RegExp(`(?<![a-z])(?:(?:la|el|lo|es[ao]|las|los|del|al) |^\\W*)${root}[oa]?${ends}`, 'g'))) {
    const item = offered[at < 0 ? all - 1 : at], no = /\bno $/.test(said.slice(0, match.index)) || /^\s+no\b/.test(said.slice(match.index + match[0].length))
    // «La segunda», entre «Dosis 2» y «Dosis 3»: puede ser cualquiera de las dos.
    if (numbered && at > 0 && byNumber(at + 1).length === 1 && byNumber(at + 1)[0] !== item) continue
    // «Avísame al segundo», «al primero», es de esas cosas; «pásalo al primero», el 1 del mes.
    if (/^al /.test(match[0]) && !/^\W*$|\b[a-z]{2,}(?:me|le|melo|mele)\b[^.;,]*$/.test(said.slice(0, match.index))) continue
    if (item) add(match.index, match.index + match[0].length, no ? [] : [item], /^del /.test(match[0]) ? 'de ' : /^al /.test(match[0]) ? 'a ' : '')
  }
  // «El 2», y no «a la 1», «el 2, dentista a las 9» ni «la 1 y media».
  if (all > 1 && said.trim().length < 25) for (const match of said.matchAll(new RegExp(`(?<![a-z])(?<!\\b(?:a|de|desde|hasta|para|pa|tipo|como|son|antes|despues) )(?:(?:la opcion|el numero|la|el|opcion|numero) |^\\W*)(\\d{1,2}|${COUNT.join('|')})${ends}(?! y (?:media|cuarto|\\d))(?! (?:a|para|pa|al|de|que)\\b)`, 'g'))) {
    const n = /^\d/.test(match[1]) ? Number(match[1]) : COUNT.indexOf(match[1]) + 1, own = byNumber(n), item = own.length === 1 && numbered ? own[0] : numbered ? null : offered[n - 1]
    if (item) add(match.index, match.index + match[0].length, [item])
  }
  // «La de las 3», «el de hoy», «la que tengo con Ana».
  for (const match of said.matchAll(/(?<![a-z])(?:la|el|lo|es[ao]|est[ae]) (?:que (?:es|era|tengo|tenia|hay|esta|queda|cae)|de(?=l?\s))(l? [^,.;\n]*?)(?=[,.;\n]|\s(?:y(?! (?:media|cuarto|pico|diez|cinco|quince|veinte|veinticinco|treinta|cuarenta|cincuenta|0?5|[1-5]\d)(?![a-z\d]))|pero)\s|$)/g)) {
    const [part, what] = match, clocks = clockMentions(/^l? (?:las?) /.test(what) ? `a${what.replace(/^l/, '')}` : what), at = minute => minute !== null && (/\bla manana\b/.test(what) ? minute < 720 : /\bla tarde\b/.test(what) ? minute >= 720 && minute < 1200 : /\bla noche\b/.test(what) && minute >= 1140)
    const bare = (what.match(/[a-z]+/g) || []).every(word => whenOnly.test(word))
    const fits = (bare ? [item => clocks.length > 0 && atClock(item, clocks), item => !!item.date && onDay(what, item.date), item => at(minutesOf(item))] : [item => names(item, what)]).map(fit => offered.filter(fit)).find(list => list.length)
    // «Lo del pan mañana»: el nombre llega hasta «pan», y «mañana» sigue siendo cuándo.
    const own = (plain(fits?.[0]?.title || fits?.[0]?.label).match(/[a-z0-9ñ]{3,}/g) || []).map(word => word.slice(0, 5)), named = bare ? [] : [...part.matchAll(/[a-z0-9ñ]{3,}/g)].filter(({ 0: word }) => own.some(start => word.startsWith(start)))
    if (fits?.length === 1) add(match.index, match.index + (named.length ? named.at(-1).index + named.at(-1)[0].length : part.length), fits)
  }
  // «¿Cuál quito?» → «7 y cuarto», «la más tarde»: ahí la hora dice cuál, y no cuándo.
  if (!spots.length && which && all > 1) {
    const bare = said.replace(/\b(?:porfa|por favor|gracias|nomas|si|ya|ok|mejor|solo|en punto)\b/g, ' ').replace(/[^a-z0-9:. ]/g, ' ').trim(), when = item => `${item.date || ''} ${String(minutesOf(item) ?? 0).padStart(4, '0')}`, sorted = [...offered].sort((one, other) => when(one) < when(other) ? -1 : 1)
    const clocks = /^(?:(?:l?a|l?as|l|el|de|y|e|media|cuarto|quince|diez|cinco|veinte|treinta|am|pm|manana|tarde|noche|una|dos|tres|cuatro|seis|siete|ocho|nueve|once|doce|[\d:.]+)\s*)+$/.test(bare) ? clockMentions(/\b(?:a )?las? \d|\blas? [a-z]+/.test(bare) ? bare.replace(/\bde las?\b/g, 'a las') : `a las ${bare.replace(/^(?:(?:la|el|de) )+/, '')}`) : []
    const hit = clocks.map(clock => offered.filter(item => atClock(item, [clock]))), items = clocks.length && hit.every(list => list.length === 1) ? [...new Set(hit.flat())]
      : /^(?:la|el)(?: de| que (?:es|suena|va|esta))? (?:mas (?:tarde|tardia|tardio)|al final|ultim[ao])$/.test(bare) ? [sorted.at(-1)] : /^(?:la|el)(?: de| que (?:es|suena|va|esta))? (?:mas (?:tempran[oa]|pronto)|primero|antes)$/.test(bare) ? [sorted[0]] : []
    if (items.length) add(0, said.length, items)
  }
  // «¿Te refieres al yoga?» → «ese mismo»: había una sola.
  if (!spots.length && all === 1) for (const match of said.matchAll(/^(\W*(?:(?:si|sip|ya|claro|exacto|correcto|dale|eso)\W+)*)(?:es[aeo]|est[aeo])(?: mism[oa])?(?=\W*(?:porfa|por favor|gracias)?\W*$)/g)) add(match[1].length, match[0].length, offered)
  if (!spots.length) return null
  const spared = new Set([...spots.filter(spot => spot.from > but).flatMap(spot => spot.items), ...but < said.length ? offered.filter(item => names(item, said.slice(but))) : []]), kept = items => items.filter(item => !spared.has(item))
  const before = spots.filter(spot => spot.from < but).sort((a, b) => a.from - b.from), ids = new Set(before.flatMap(spot => kept(spot.items)).map(item => item.id))
  if (!ids.size) return null
  let text = '', end = 0
  for (const { from, to, items, of } of before) { text += whole.slice(end, from) + of + kept(items).map(item => item.title || item.label).join(' y '); end = to }
  // Lo que venía después de «menos» ya se restó.
  const rest = whole.slice(end, but) + (but < said.length ? said.slice(but).match(/^[^,.;\n]*([\s\S]*)$/)[1] : '')
  return { ids, text: (text + rest).replace(/[^\S\n]+/g, ' ').trim() }
}
