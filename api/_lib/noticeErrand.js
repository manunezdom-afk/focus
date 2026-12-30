// «Yoga a las 7, avísame a las 6 y media que lleve la toalla»: si la IA ponía solo el aviso del yoga, sonaba a esa hora y de la toalla
// nadie decía nada. La app sabe mostrar un texto en cada aviso («Tu nota: …»): va ahí. «Para salir» o «por si acaso» son del aviso mismo.
import { flat } from './fromOther.js'
import { wantsAlarm } from './alarmAsk.js'
import { partsOf, stems } from './leftOut.js'
import { beforeOffsets } from './novaTemporalEvidence.js'
import { clockMentions, explicitClockEvidence } from './novaCaptureEvidence.js'

const ASKS = /\b(?:avis(?:a|e|ar)(?:me|nos)|(?:me|nos) avis(?:as|es)|recuerd(?:a|e)(?:me|nos)|recordar(?:me|nos)|(?:me|nos) recuerd(?:as|es)|acuerd(?:a|e)(?:me|nos)|pon(?:me|nos|le|les) (?:un |una )?(?:aviso|alarma|recordatorio)|notifica(?:me|nos))\b/
const N = '(?:una?|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|quince|veinte|veinticinco|treinta|cuarenta|cuarenta y cinco|media|\\d{1,3})'
const DAY = '(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)', LEAD = `(?:unos |unas |como |con )?${N} (?:minutos?|min|horas?|hrs?|hs|h)(?: y (?:media|cuarto))?`
/** Cuándo suena: nada de eso es lo que hay que recordar. */
export const WHEN = new RegExp(`(?:^|\\s)(?:(?:tipo |como |a eso de |antes de |desde |para |pa )?(?:a )?las? ${N}(?::\\d{2})?(?: y (?:media|cuarto|${N}))?(?: (?:de|en|por) la (?:manana|tarde|noche|madrugada)| ?[ap]\\.? ?m\\b\\.?| en punto)?(?: del? (?:hoy|pasado manana|manana|${DAY}))?`
  + `|${LEAD}(?: de anticipacion| antes(?: de (?:eso|esa hora|que (?:empiece|empieze|comience|parta)))?)|(?:un |el )?(?:dia|rato|ratito) (?:antes|anterior)|la noche (?:antes|anterior)|(?:ese|el) mismo dia|antes(?! de )|(?:(?:de|para|pa|hasta) )?(?:hoy|pasado manana|manana)|(?:el |este )?${DAY}|(?:en|por) la (?:manana|tarde|noche)(?: del? (?:hoy|manana|${DAY}))?)(?=[\\s,.;:!]|$)`, 'g')
/** «La reunión del lunes», «el bus de las 7»: ahí el día y la hora dicen cuál, y sin ellos el texto quedaba cortado («Preparar la reunión del»). */
const OF_IT = /(?:^|\s)(del?|para|pal?|hasta)$/, HOUR = /^\s*(?:a )?las? /
/** «Llevar agua y», «la torta para»: lo que queda colgando al sacar el cuándo. */
const HANGS = /(?:[\s,]+(?:del?|para|pal?|al?|en|con|y|e|o|por|la|el|los|las|cuando|si|desde|hasta))+$/i
/** «Llevar la toalla media hora antes de salir», «antes de salir llevar la toalla»: salir dice cuándo. «15 minutos antes de echar la toalla», qué. */
const BEFORE = new RegExp(`(?:^|\\s)((?:${LEAD} |(?:un |el )?(?:dia|rato|ratito) |justo )?antes)( de (?:[a-z]{2,}(?:ar|er|ir)|ir)(?:me|nos|se)?)(?![a-z])`)
/** «Media hora antes del yoga llevar la toalla»: ahí termina el nombre. «La cena familiar» y «la hora de comer» siguen. */
const DOES = '(?<! (?:de|del|a|al|para|pa|por|sin|con|y|o|la|el|mi)) (?!(?:familiar|escolar|particular|popular|regular|muscular|militar|similar|auxiliar|celular|taller|lugar|hogar|alquiler|mujer|collar|primer|tercer|super|ayer)\\b)(?:[a-z]{2,}(?:ar|er|ir)|ver|dar)(?:me|te|se|nos|l[oa]s?|les?)?(?= |$)'
const INF = /^(?:[a-z]{2,}(?:ar|er|ir)|ir|oir|reir|ver|dar)(?:me|te|se|nos|l[oa]s?|les?|mel[oa]s?|sel[oa]s?)?(?![a-z])/, NOUN = /^(?:taller|bar|lugar|hogar|alquiler|mujer|celular|collar|ajedrez)\b/
const OF_WHICH = new RegExp(`(\\bantes) (?:del|de(?: la| los| las| el| mi| mis| cada)?) (?!(?:que|eso|esa|salir|[a-z]{2,}(?:ar|er|ir)(?:me|te|se|nos|l[oa]s?|les?)?)\\b)[a-z0-9 ]{2,50}?(?= (?:para|pa|que) |${DOES}|\\s*[,.;:!]|\\s*$)`)
/** Lo que hace el aviso de la actividad por sí solo. */
const GOING = /^(?:no )?(?:sal|part|lleg|alcanz|est|prepar|alist|arregl|and|corr|apur|sab|acord|olvid|levant|despert)(?:ar|er|ir)(?:me|nos|se)?\b(?: (?:a tiempo|temprano|listo|lista|con (?:tiempo|calma)|de (?:la )?casa|a (?:la|el|las|los|llegar)|al)\b.*)?$|^(?:tener|contar con|darme|hacerme) (?:el |mas |algo de )?(?:tiempo|rato|animo)\b|^ir(?:me|nos|se)?\b(?!(?:me|nos)? a [a-z]{2,}(?:ar|er|ir)\b)/
const IRREGULAR = { ponga: 'poner', pida: 'pedir', haga: 'hacer', vaya: 'ir', recoja: 'recoger', traiga: 'traer', diga: 'decir', lea: 'leer', coma: 'comer', beba: 'beber', escriba: 'escribir', imprima: 'imprimir', riegue: 'regar', caliente: 'calentar', devuelva: 'devolver', prenda: 'prender', envuelva: 'envolver', meta: 'meter', almuerce: 'almorzar', cuelgue: 'colgar', cuente: 'contar', vea: 'ver', de: 'dar', este: null }
/** «Media hora antes que llegue Leo»: eso dice cuándo. */
const HAPPENS = /^(?:llegue|empiece|comience|termine|acabe|cierre|abra|salga|parta|venga|vuelva|pase|se vaya|anochezca|amanezca|oscurezca)\b/
/** «Que me duche», y no «que me pase a buscar Leo». */
const ONESELF = /^(?:duch|ban|lav|vist|arregl|afeit|tom|llev|pong|maquill|cepill|abrig|cambi|sac|com)/
/** «Lleve» → «llevar», «saque» → «sacar». Lo que no es seguro no se adivina. */
const verbOf = word => word in IRREGULAR ? IRREGULAR[word] : /(?:^|[^q])(?:ue|ie)(?:[bcdfghjklmnpqrstvxyz]+|gu|qu)e$/.test(word) ? null : /[a-z]{2,}que$/.test(word) ? word.replace(/que$/, 'car') : /[a-z]{2,}gue$/.test(word) ? word.replace(/gue$/, 'gar') : /[a-z]{2,}ce$/.test(word) ? word.replace(/ce$/, 'zar') : /[a-z]{2,}e$/.test(word) ? word.replace(/e$/, 'ar') : null

const MANY = { un: 1, una: 1, el: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5 }
/** «Media hora antes», y también «un día antes». */
export const leadsIn = said => [...beforeOffsets(said), ...[...said.matchAll(/\b(un|una|el|dos|tres|cuatro|cinco|\d) (dia|semana)s? (?:antes|anterior)\b/g)].map(([, many, unit]) => (MANY[many] || Number(many)) * (unit === 'dia' ? 1440 : 10080))]
const ALSO_DAY = /\b(?:hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|semana|mes)\b/
/** Lo que hay que recordar, con las palabras de la persona, o `null` si el aviso es solo de la actividad. `isMore`: se suma a otra cosa, con su artículo. */
export function errandIn(part, isMore = false) {
  const text = String(part || '').normalize('NFC'), said = flat(text), asks = said.match(ASKS)
  if (!asks) return null
  let rest = text.slice(asks.index + asks[0].length), plain = flat(rest)
  // «Llevar la toalla media hora antes del yoga»: del yoga ya es el aviso. «Media hora antes de echar la toalla» sí dice qué.
  const whose = plain.match(OF_WHICH)
  if (whose) { const from = whose.index + whose[1].length, to = whose.index + whose[0].length; rest = `${rest.slice(0, from)} ${rest.slice(to)}`; plain = `${plain.slice(0, from)} ${plain.slice(to)}` }
  // Se quita cuándo, en los dos textos a la vez.
  const cut = (from, to) => { rest = `${rest.slice(0, from)} ${rest.slice(to)}`; plain = `${plain.slice(0, from)} ${plain.slice(to)}` }, says = until => /[a-z]/.test(plain.slice(0, until).replace(WHEN, ' ').replace(/\b(?:que|de|a|para|pa|tambien|igual|porfa|entonces)\b/g, ''))
  const before = plain.match(BEFORE)
  if (before) {
    const verb = before.index + before[0].length, next = plain.slice(verb).match(new RegExp(`${DOES}|\\bque |[,;]`))
    if (!says(before.index)) cut(before.index, next ? verb + next.index : verb - before[2].length)
    else if (!/^\s*(?:justo )?antes$/.test(before[1])) cut(before.index, verb + (plain.slice(verb).match(/[,.;:!]|$/).index))
  }
  for (const found of [...plain.matchAll(WHEN)].reverse()) {
    const link = plain.slice(0, found.index).match(OF_IT), isWhich = new RegExp(`${DAY}$`).test(found[0]) ? /^(?:del?|para|pal?|hasta)$/ : HOUR.test(found[0]) ? /^de$/ : null
    if (link && isWhich?.test(link[1])) { if (says(link.index)) continue; cut(link.index, found.index + found[0].length) } else cut(found.index, found.index + found[0].length)
  }
  const tidy = () => { rest = rest.replace(/\s+/g, ' ').replace(/^[\s,.;:–-]+|[\s,.;:!–-]+$/g, '').replace(/[\s,]+(?:porfa|porfis|por favor|gracias|tambi[eé]n|igual)$/i, '').replace(/^(?:tambi[eé]n|igual|adem[aá]s)[\s,]+/i, '').replace(HANGS, ''); plain = flat(rest) }, drop = length => { rest = rest.slice(length); tidy() }
  tidy()
  // «Ponle un aviso al yoga media hora antes para llevar la toalla».
  const target = /^pon/.test(asks[0]) && plain.match(/^(?:al?|para el|para la)(?: la| los| las| mi| mis| ese| esa)? (?!que )[a-z0-9 ]{2,40}? (?=(?:para|pa|que) )/)
  if (target) drop(target[0].length)
  if (!plain || /[?¿]/.test(rest) || /^(?:por ?que|ya que|si|cuando|donde|cual|como|cuant[oa]s?|por si)\b/.test(plain)) return null
  const isBefore = /\bantes[\s,]*$/.test(said.slice(0, said.lastIndexOf(plain))) || /\bantes\b/.test(said) && !clockMentions(text).length
  const link = plain.match(/^(?:(?:para|pa) que|para|pa|que|de que|de|a)(?= )/)?.[0] || ''
  let title = null, isKept = false
  if (link) drop(link.length)
  if (/que$/.test(link)) {
    const must = plain.match(/^(?:yo )?(?:tengo que|tenemos que|hay que|debo|debemos|necesito|me falta|toca)(?= )/), forgets = plain.match(/^no (?:se me|me) olviden?(?= )/), wishes = plain.match(/^(no )?(?:(me|te|se|nos|le|les|lo|la|los|las) )?([a-z]+)(?= |$)/)
    if (must || forgets) { drop((must || forgets)[0].length); isKept = !!forgets }
    else {
      if (isBefore && !/^(?:para|pa)/.test(link) && HAPPENS.test(plain)) return null
      const verb = wishes && !wishes[1] && (wishes[2] !== 'me' || ONESELF.test(wishes[3])) ? verbOf(wishes[3]) : null
      // «Que llame Leo»: lo hace otra persona.
      if (!verb || /^\s*\p{Lu}/u.test(rest.slice(wishes[0].length))) return null
      const tail = rest.slice(wishes[0].length); title = `${verb}${wishes[2] || ''}${tail}`; plain = flat(title)
    }
  }
  title ??= rest
  // «Para alcanzar a ducharme» es para ducharse.
  const reaches = plain.match(/^(?:alcanzar a|poder|empezar por) (?=[a-z]{2,}(?:ar|er|ir))/)
  if (reaches) { title = title.slice(reaches[0].length); plain = plain.slice(reaches[0].length) }
  if (INF.test(plain) && !NOUN.test(plain)) { if (GOING.test(plain)) return null }
  // «Recuérdame a las 7 el pasaporte».
  else if (/^(?:el|la|los|las|mis?|una?|unos|unas) [a-z]{3,}/.test(plain) && (['', 'de'].includes(link) || isKept)) title = isMore ? title : bareOf(title)
  else return null
  title = title.trim()
  return title.length >= 3 && title.length <= 80 && title.split(/\s+/).length <= 10 ? isMore && !verbIn(title) ? title : title[0].toUpperCase() + title.slice(1) : null
}
const bareOf = text => text.replace(/^(?:el|la|los|las|una?|unos|unas) /i, '')
/** El único aviso del mensaje que dice qué recordar: qué, y cuánto antes o a qué hora. Con dos avisos o dos horas no se adivina de cuál es. */
export function noticeErrand(message, isMade = () => false) {
  const parts = partsOf(message), asking = parts.filter(part => ASKS.test(flat(part.text)))
  if (asking.length !== 1) return null
  const [part] = asking, title = errandIn(part.text)
  if (!title || !stems(title).length) return null
  // «Antes del yoga, media hora antes, recuérdame llevar la toalla»: cuánto antes lo dijo al empezar.
  const inPart = clockMentions(part.text).length + leadsIn(flat(part.text)).length > 0, when = inPart ? part.text : message, clocks = inPart ? clockMentions(when) : [], leads = leadsIn(flat(when)), exact = inPart ? explicitClockEvidence(when) : null
  if (clocks.length + leads.length !== 1) return null
  // «Que lleve la toalla y el agua», «y comprar el adaptador»: lo que sigue sin su propia hora también va, si no quedó por su cuenta.
  const follows = ({ text }) => { const said = flat(text); return !clockMentions(text).length && !leadsIn(said).length && !ALSO_DAY.test(said) && !isMade(text) && (/^(?:el|la|los|las|mis?|una?|unos|unas) [a-z ]{3,30}$/.test(said) || INF.test(said) && !NOUN.test(said) && !GOING.test(said) && text.length <= 40) }
  let whole = title
  for (let last = part, next = parts[parts.indexOf(part) + 1]; next && /^\s*(?:y|e|,)\s*$/i.test(last.ends) && follows(next); last = next, next = parts[parts.indexOf(next) + 1]) whole += `${/,/.test(last.ends) ? ',' : ' y'} ${next.text}`
  return { title: whole.length <= 80 ? whole : title, lead: leads[0] ?? null, clock: clocks.length && !exact ? clocks[0] % 720 : null, at: exact ? minutes(exact) : null, sourceText: part.text }
}
const minutes = value => { const found = String(value || '').match(/^(\d{1,2}):(\d{2})(?:\s*([AP])M)?/i); return found ? (found[3] ? Number(found[1]) % 12 + (/p/i.test(found[3]) ? 12 : 0) : Number(found[1])) * 60 + Number(found[2]) : null }
export const verbIn = text => flat(text).match(/^(?:[a-z]{2,}(?:ar|er|ir)|ver|dar)(?:me|te|se|nos|l[oa]s?|les?)?(?= )/)?.[0] || ''
export const TOLD = /En (?:el aviso de las (\d{1,2}):(\d{2})|ese aviso) (ya no )?te recuerdo «([^»]+)»/
/** Qué dice cada aviso según lo que Focus contó en la conversación: hasta la build 124 la app no lo manda. */
function toldIn(history, title) {
  const kept = new Map()
  history.forEach((item, index) => {
    const [, hour, minute, isGone, note] = item?.role === 'assistant' && String(item.content || '').match(TOLD) || []
    if (!note) return
    let from = index
    while (history[from]?.role === 'assistant' && !String(history[from].content).includes(`«${title}»`)) from--
    if (history[from]?.role !== 'assistant') return
    const at = hour ? Number(hour) * 60 + Number(minute) : null
    if (isGone) kept.delete(at); else kept.set(at, note)
  })
  return [...kept]
}
/** Lo que ya recuerdan sus avisos, como `[cuánto antes, qué]`. */
export function notesOf(event, { history = [], build = null } = {}) {
  const offsets = event?.reminderOffsets || [], start = minutes(event?.time), before = offsets.filter(offset => offset > 0)
  if (build >= 125 || event?.reminderNotes) return offsets.flatMap((offset, index) => event.reminderNotes?.[index] ? [[offset, event.reminderNotes[index]]] : [])
  return toldIn(history, event?.title).flatMap(([at, note]) => {
    const offset = at === null || start === null ? before[0] : offsets.find(one => ((start - one) % 1440 + 1440) % 1440 === at) ?? (before.length === 1 ? before[0] : undefined)
    return offset === undefined ? [] : [[offset, note]]
  })
}
/** «La toalla y agua», «agua, el mat y la botella»: cada cosa. */
export const itemsOf = text => text.split(/,\s+(?:y |e )?|\s+(?:y|e)\s+/).map(item => item.trim()).filter(Boolean)
export const listed = items => items.length > 1 ? `${items.slice(0, -1).join(', ')} ${/^h?i(?!e)/i.test(flat(items.at(-1))) ? 'e' : 'y'} ${items.at(-1)}` : items.join('')
/** «Llevar la toalla» y «Llevar agua» son «Llevar la toalla y agua». Sin verbo («el agua»), vale el que ya tenía. */
export function joined(old, now) {
  if (!now || old && stems(now).every(stem => stems(old).includes(stem))) return old
  if (!old) { const own = verbIn(now) ? now : bareOf(now); return own[0].toUpperCase() + own.slice(1) }
  const verb = verbIn(now), was = verbIn(old)
  return was && (!verb || verb === was) && !/\. /.test(old) ? `${old.slice(0, was.length)} ${listed([...itemsOf(old.slice(was.length)), ...itemsOf(now.slice(verb.length))])}` : `${old}. ${now[0].toUpperCase()}${now.slice(1)}`
}
/** Los textos con esos avisos: cada uno sigue en el suyo, y lo que decía uno que ya no está lo dice el de más antes. */
export function notesFor(offsets, kept, [at, note] = []) {
  const first = Math.max(...offsets)
  // Sin ningún aviso, no queda quién lo diga.
  return offsets.map(offset => [...kept.filter(([own]) => own === offset || offset === first && !offsets.includes(own)).map(([, text]) => text), ...(offset === at ? [note] : [])].reduce(joined, ''))
}
export const saidOf = (event, offset, note, isGone = false) => { const start = minutes(event.time), at = start === null ? -1 : start - offset
  return `En ${at >= 0 ? `el aviso de las ${clock24(at)}` : 'ese aviso'} ${isGone ? 'ya no ' : ''}te recuerdo «${note}».` }
/** «Cuando vaya al yoga», «antes de salir al dentista», «cada vez que tenga clase»; y «a la hora del yoga», «cuando empiece la clase». */
const GOES = /(?:^|[\s,])(?:(?:para |pa )?cuando|cada vez que|siempre que|apenas|antes de(?: que)?|si|al) (?:me |yo |ya |nos )?(?:vaya(?:mos)?(?: saliendo| a salir)?|voy|vamos|salga(?:mos)?|salgo|parta|parto|tenga(?:mos)?(?: que (?:ir(?:me)?|salir|partir))?|tengo|toque|haya|ir(?:me)?|salir|partir)(?= )|(?:^|[\s,])(?:para )?(?:el|ese) dia(?= del? )/g
const STARTS = /(?:^|[\s,])(?:(?:para |pa )?a la hora|(?:para |pa )?(?:cuando|apenas) (?:ya )?(?:empiece|empieza|comience|comienza|sea|parta|vaya a empezar)|al (?:empezar|comenzar|iniciar|inicio|comienzo))(?= )/g
const TO_IT = /^ (?:(?:al?|para|pa|en|con|de|del|el|la|los|las|mis?) )*/, CLOSES = new RegExp(`^(?:\\s*$|\\s*[,.;:!]| (?:que|me|nos|recuerd|avis|acuerd|no) ?|${DOES})`)
/**
 * Ir a la actividad es la actividad, y no algo que recordar: «llevar los exámenes cuando salga al dentista» quedaba «Llevar los exámenes cuando
 * salga». `isStart`: lo pide para cuando empieza.
 */
export function withoutTrip(text, title) {
  const own = stems(title), plain = flat(text)
  for (const [rule, isStart] of [[GOES, false], [STARTS, true]]) for (const found of own.length ? plain.matchAll(rule) : []) {
    let from = found.index + found[0].length, to = null
    // «Cuando salga del yoga» es después.
    if (!isStart && !/dia$/.test(found[0]) && /^ del? /.test(plain.slice(from))) continue
    from += plain.slice(from).match(TO_IT)?.[0].length || 0
    for (const word of plain.slice(from).matchAll(/(?:^| )([a-z0-9ñ]+)/g)) { const [stem] = stems(word[1]); if (stem && !own.includes(stem)) break; if (stem) to = from + word.index + word[0].length }
    if (to !== null && CLOSES.test(plain.slice(to))) return { text: `${text.slice(0, found.index)} ${text.slice(to)}`.replace(/\s+/g, ' ').replace(/^[\s,]+|[\s,]+$/g, ''), isStart, isCut: true }
  }
  return { text, isStart: false, isCut: false }
}
/** «Llevar agua al yoga»: el yoga ya es el aviso. «Entrar a la natación» es la natación misma: no queda nada que recordar. */
export function withoutItsName(whole, title) {
  const { text } = withoutTrip(whole, title), own = stems(title), found = flat(text).match(/\s+(?:al?|para(?: el| la)?|en(?: el| la)?|del?)(?: la| los| las| el| mi)? ([a-z0-9ñ ]{3,40})$/)
  if (!own.length || !found || !stems(found[1]).length || !stems(found[1]).every(stem => own.includes(stem))) return text
  const rest = text.slice(0, found.index)
  return / /.test(rest.trim()) || /^\s+para/.test(found[0]) ? rest : ''
}
/**
 * El aviso de esa actividad dice también qué hay que recordar. Si eso ya quedó por su cuenta, nada. Solo en la app: la web no muestra ese texto.
 * Una alarma suena con el nombre de la actividad: la que pidió para otra cosa va aparte, con el suyo.
 */
export function withErrandNote(result, body) {
  const all = [...(result?.actions || []), ...(result?.proposed_actions || [])], itemOf = ({ event, updates }) => event || updates
  if (!body.iosBuild || body.part || !all.some(({ event, updates }) => event || updates?.reminderOffsets)) return result
  const savedAs = id => (body.events || []).find(event => event.id === id), titleOf = action => action.event?.title || action.task?.label || action.updates?.title || savedAs(action.id)?.title || ''
  // «Recuérdame a las 6 el yoga» nombra la actividad, y «Llevar la toalla» puede haber quedado como otro aviso.
  const isMade = text => { const own = stems(text); return all.some(action => { const other = stems(titleOf(action)); return other.length > 0 && (own.every(stem => other.includes(stem)) || other.every(stem => own.includes(stem))) }) }
  const found = noticeErrand(body.message, isMade)
  if (!found) return result
  const startOf = action => minutes(itemOf(action)?.time ?? savedAs(action.id)?.time)
  // «Media hora antes» que la IA olvidó: la app lo pone sola en lo único nuevo, y sin su texto.
  const [first] = all, bare = found.lead > 0 && all.length === 1 && first.event && first.event.reminderOffsets == null && startOf(first) !== null
  const offsetsOf = action => bare ? [found.lead, 0] : itemOf(action)?.reminderOffsets || []
  const rings = action => { const from = startOf(action)
    return offsetsOf(action).find(offset => offset > 0 && (found.lead !== null ? offset === found.lead : from !== null && (found.at !== null ? ((from - offset) % 1440 + 1440) % 1440 === found.at : ((from - offset) % 720 + 720) % 720 === found.clock))) }
  const owners = all.filter(action => rings(action) !== undefined)
  if (owners.length !== 1 || itemOf(owners[0]).reminderNotes) return result
  const [owner] = owners
  found.title = withoutItsName(found.title, titleOf(owner))
  if (!found.title || isMade(found.title)) return result
  const which = rings(owner), at = startOf(owner) - which, place = (list, now) => (list || []).flatMap(action => action === owner ? now : [action])
  const swap = (now, told) => ({ ...result, actions: place(result.actions, now), proposed_actions: place(result.proposed_actions, now), follow_up_question: [told, result.follow_up_question].filter(Boolean).join(' ') || null })
  // También la que la IA dejó como un aviso más («ponme alarma a las 10 para tomar agua»), y lo que es otra cosa: «recuérdame a las 6 comprar pan».
  const rung = itemOf(owner).alarm || body.alarms && wantsAlarm(found.sourceText)
  if (rung || found.lead === null && ELSE.test(flat(found.title))) {
    const { alarm, reminderOffsets, ...rest } = itemOf(owner), date = rest.date || savedAs(owner.id)?.date
    if (owner.type === 'add_recurring_event' || !(at >= 0) || !date || offsetsOf(owner).filter(offset => offset > 0).length > 1) return result
    const left = owner.event ? [{ ...owner, event: rest }] : Object.keys(rest).length ? [{ ...owner, updates: rest }] : []
    return swap([...left, { type: 'add_event', event: { title: found.title, date, time: clockOf(at), endTime: null, section: owner.event?.section || 'evening', icon: 'alarm', reminderOffsets: [0], ...(rung ? { alarm: true } : {}) }, ...(owner.actionId ? { actionId: owner.actionId.replace(/:([^:]*)$/, ':n$1') } : {}) }], null)
  }
  // Lo que ya recordaba sigue, junto con esto.
  const key = owner.event ? 'event' : 'updates', offsets = offsetsOf(owner), kept = owner.updates ? notesOf(savedAs(owner.id), { history: body.history, build: body.iosBuild }) : [], notes = notesFor(offsets, kept, [which, found.title])
  return swap([{ ...owner, [key]: { ...owner[key], reminderOffsets: offsets, reminderNotes: notes } }], saidOf({ time: clockOf(startOf(owner)) }, which, notes[offsets.indexOf(which)]))
}
/** Se hace aparte de la actividad: a esa hora es un recordatorio con su nombre. */
export const ELSE = /^(?:ir a |pasar a |salir a )?(?:llam|compr|pag|mand|envi|escrib|contest|respond|busc|recog|retir|entreg|reserv|agend|confirm|reg|pase|bot|deposit|transfer|cobr|renov|cancel)(?:ar|er|ir)|^pasar (?:por|al?) |^sacar (?:la basura|al? )|^tomar (?:el |la |los |las |mis? )?(?:pastilla|remedio|vitamina|antibiotico|jarabe|medicamento)/
const clock24 = at => `${String(Math.floor(at / 60)).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}`
const clockOf = at => `${Math.floor(at / 60) % 12 || 12}:${String(at % 60).padStart(2, '0')} ${at < 720 ? 'AM' : 'PM'}`
