// Lo que se dice justo después de un «Listo», y que solo se entiende con eso: «el yoga también», «lo mismo con la cena», «no, era el yoga»,
// «el dentista a la misma hora», «no, déjala como estaba». Ahí no está el día, la hora ni el verbo, y Focus contestaba «No me quedó claro qué
// quieres que anote», «¿Qué le cambio: el día, la hora o cuánto dura?» o un «Entendido.» sin hacer nada. Se escribe entero, con las palabras de
// lo que pidió antes y lo que dice el recibo, solo para comprobar: la IA lee el mensaje tal como llegó.
import { chosenFrom, whenOnly } from './chosen.js'
import { withoutCourtesy } from './courtesy.js'
import { daysNamed } from './dayAsked.js'
import { answeredTo, lastReceipt, lastTurn } from './lastSaid.js'
import { clockMentions } from './novaCaptureEvidence.js'
import { asksToApply, draftsFromLabels, taskShelf } from './novaPendingReview.js'
import { withoutOthers } from './numbered.js'
import { nameOf } from './partOfReview.js'
import { dayWords } from './pointedAt.js'

const plain = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()
const SAME = /\b(?:tambien|igual|lo mismo|eso mismo|la misma|el mismo|idem)\b/
const LEAD = /^(?:(?:y|e|ah?|oh|oye|ok|okay|ya|dale|bueno|perfecto|genial|listo|super|gracias|ademas|ahora|si|porfa|por favor)[, ]+)+/
// «Haz lo mismo con el yoga», «pon igual la cena», «cambia también el dentista».
const ASKS = /^(?:(?:haz(?:me|le)?|hace(?:me|le)?|pon(?:me|le)?|dej[ae](?:me|le)?|cambi[ae](?:me|le)?|aplica(?:le)?|repite(?:lo)?|has)[, ]+)?(?:(?:tambien|igual|lo mismo|eso mismo|la misma|el mismo|idem)[, ]+)*(?:(?:haz(?:lo)?|pon(?:lo)?|cambi[ae](?:lo)?)[, ]+)?/
const TAIL = /[, ]+(?:(?:tambien|igual|lo mismo|eso mismo|idem|por ?fa(?:vor|vorcito)?|porfis|gracias|po|entonces|ya|no mas|nomas)[,. ]*)+$/
const NAME = /^(?:(?:con|para|pa|a|al|de|del|en|lo|el|la|los|las|mi|mis|tambien|igual)\s+)*/
const SMALL = new Set(['con', 'para', 'del', 'los', 'las', 'una', 'uno', 'por', 'que', 'mis', 'sus', 'tus', 'hoy'])
const words = text => (plain(text).match(/[a-z0-9ñ]+/g) || []).filter(word => (word.length > 2 || /^\d+$/.test(word)) && !SMALL.has(word))
const isLike = (a, b) => a === b || Math.min(a.length, b.length) >= 4 && (a.startsWith(b.slice(0, Math.max(4, b.length - 2))) || b.startsWith(a.slice(0, Math.max(4, a.length - 2))))
const titleOf = item => item.title || item.label || ''
/** «Terminar el informe» se nombra por «informe»: el verbo es de lo que hay que hacer. */
const core = title => { const list = words(title); return list.length > 1 && /(?:ar|er|ir)(?:me|l[eoa]s?)?$/.test(list[0]) ? list.slice(1) : list }
/** Si un texto habla de eso: «anota comprar leche» no habla de «Comprar pan». */
export const mentions = (title, text) => { const said = words(text); return core(title).some(word => said.some(other => isLike(other, word))) }
const minutesOf = time => { const at = String(time || '').match(/^(\d{1,2}):(\d{2})\s*([ap])?/i); return at ? (at[3] ? Number(at[1]) % 12 + (/p/i.test(at[3]) ? 12 : 0) : Number(at[1])) * 60 + Number(at[2]) : null }
const partsOf = said => said.split(/,?\s+y\s+|,\s*/).map(text => text.replace(NAME, '').replace(TAIL, '').trim()).filter(Boolean)
const isOf = (title, titles) => titles.some(other => plain(other) === plain(title))
const isLive = item => !item.done && !item.completed && !item.cancelled
const only = list => list.length === 1 ? list[0] : null

// «El yoga es a las 7», «ya hice el yoga»: cuenta algo, y no solo nombra.
const TELLS = /^(?:es|son|era|fue|va|van|ya|no|se|me|te|le|si|he|ha|hay|voy)$/
/** De qué habla: «el yoga», «la cena y el dentista». `null` si trae algo más («el yoga a las 8»: eso ya se entiende solo). */
function namedOnly(said, items) {
  const found = []
  for (const part of partsOf(said)) {
    const list = words(part), extra = part.split(' ').filter(word => TELLS.test(word))
    if (!list.length || list.length > 6 || extra.length && !items.some(item => extra.every(word => plain(titleOf(item)).split(' ').includes(word)))) return null
    // «Compro el pan» no nombra «Comprar pan»: dice qué va a hacer. «La compra del pan», sí.
    const names = (own, word) => own.some(other => other === word || isLike(other, word) && (!/(?:ar|er|ir)$/.test(other) || new RegExp(`\\b(?:el|la|los|las|mi) ${word}\\b`).test(said)))
    const fits = withoutOthers(items.filter(item => { const own = words(titleOf(item)); return list.every(word => names(own, word)) }), part), titles = new Set(fits.map(item => plain(titleOf(item))))
    if (!fits.length || titles.size > 1) return null
    found.push(fits)
  }
  return found.length ? found : null
}
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const isOn = (text, date, context) => daysNamed(text, [], context.todayISO).includes(date) || !/\d/.test(text) && new RegExp(`\\b${WEEKDAYS[new Date(`${date}T12:00:00Z`).getUTCDay()]}\\b`).test(plain(text))
/** «El médico de mañana», «el yoga de las 7»: dice cuál es, y no para cuándo. */
function dated(text, items, context) {
  const [, name, when] = text.match(/^(.+?) (del? (?:las? )?[^,]+)$/) || [], found = when && when.split(' ').every(word => whenOnly.test(word) || /^\d/.test(word)) ? namedOnly(name, items) : null
  if (found?.length !== 1) return null
  const clocks = clockMentions(when), fits = found[0].filter(item => clocks.length ? minutesOf(item.time) !== null && clocks.includes(minutesOf(item.time) % 720) : !!item.date && isOn(when, item.date, context))
  return fits.length ? [fits] : null
}

/**
 * Qué hizo ese recibo, línea por línea, con las palabras de la app (`receiptSentence`, `receiptList` y `taskReceipt` en
 * `FocusDataStore.swift`: si cambian allá, cambian acá). `kind`: new, series, edit, done, undone, gone u other.
 */
function rowsOf(receipt) {
  const lines = String(receipt).split('\n').map(line => line.trim()).filter(Boolean), list = lines.filter(line => line.startsWith('•')).map(line => line.replace(/^•\s*/, ''))
  return (list.length ? list : lines.slice(0, 1)).map(line => {
    const said = plain(line), title = line.match(/«([^»]+)»/)?.[1]
    // Lo que creó, en una lista, va sin comillas: «• Dentista — mañana 10:00», «• Comprar pan».
    if (!title) return list.length ? { title: line.split(/ — | {2}🔔/)[0].trim(), kind: / — .*, hasta /.test(said) ? 'series' : 'new', line, when: said.split(' — ')[1] || plain(lines[0]).replace(/^.*\bpara\b/, '') } : null
    const kind = /^actualice «/.test(said) ? 'edit' : /^complete «/.test(said) ? 'done' : /» vuelve a estar pendiente/.test(said) ? 'undone' : /^elimine (?:la tarea )?«|» ya no se repite/.test(said) ? 'gone' : /^(?:listo, |tarea )«/.test(said) ? 'new' : /^listo\. te deje «/.test(said) ? 'series' : 'other'
    return { title, kind, line, when: said.match(/»:? (?:quedo |queda )?(.+?)(?: \(antes,|[.\n]|$)/)?.[1] || '' }
  }).filter(Boolean)
}
/** Cuándo dice un pedazo del recibo: «el jueves 31 a las 18:00», «mañana 10:00». */
function momentOf(text, context) {
  const [, hour, minute] = plain(text).match(/\b(\d{1,2}):(\d{2})\b/) || [], [date] = daysNamed(plain(text).replace(/(?: a las)? \d{1,2}:\d{2}.*$/, ''), [], context.todayISO)
  return { date: date || null, clock: hour ? Number(hour) * 60 + Number(minute) : null }
}
/** Cuál es en la agenda. De dos que se llaman igual, la que quedó cuando dice el recibo. */
function ownOf(row, items, context) {
  // Lo borrado ya no está: la que queda con ese nombre es otra.
  if (row.kind === 'gone') return { id: null, title: row.title }
  const list = items.filter(item => isOf(titleOf(item), [row.title]))
  if (list.length < 2) return list[0] || null
  if (row.kind === 'done') { const done = list.filter(item => !isLive(item)); return only(done) || only(done.filter(item => item.date === context.todayISO)) }
  const { date, clock } = momentOf(row.when, context), there = item => clock === null || minutesOf(item.time) === clock
  if (row.kind === 'series') return list.filter(item => item.date && isLive(item) && there(item)).sort((a, b) => a.date < b.date ? -1 : 1)[0] || null
  return date ? only(list.filter(item => item.date === date && there(item))) : null
}
/** Cuál es la de una propuesta en pantalla: «Eliminar: Ensayo · 29 dic · 18:00». */
function shownOf(label, title, items, action) {
  const list = items.filter(item => isOf(titleOf(item), [title])), months = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'], [, day, month, hour, minute] = plain(label).match(/ · (\d{1,2}) ([a-z]{3})[a-z]*\.?(?: · (\d{1,2}):(\d{2}))?/) || []
  if (list.length < 2) return list[0] || null
  return only(action?.id ? list.filter(item => item.id === action.id) : day ? list.filter(item => item.date && Number(item.date.slice(8)) === Number(day) && months[Number(item.date.slice(5, 7)) - 1] === month && (!hour || minutesOf(item.time) === Number(hour) * 60 + Number(minute))) : [])
}
const hourOf = clock => `${Math.floor(clock / 60) % 12 || 12}:${String(clock % 60).padStart(2, '0')} ${clock >= 720 ? 'PM' : 'AM'}`
/**
 * Lo borrado, de nuevo: «Eliminé «Natación» del jueves 31 a las 17:00.» dice cómo era desde la build 124 (`removalReceipt` en
 * `FocusDataStore.swift`). Antes solo decía el nombre; de una tarea con eso alcanza, y si tenía fecha se pregunta (`undated`).
 */
function remadeOf({ title, line, when }, context) {
  // «…, con su alarma»: tiene que volver a sonar como alarma.
  const alarm = /, con su alarma\)?\.?$/.test(plain(line)) ? { reminderOffsets: [0], alarm: true } : {}
  // ««Yoga» ya no se repite: borré las que venían (todos los lunes a las 19:00, desde el lunes 4 hasta el 31 de enero).»
  const [, rule, from, to, first, last] = plain(line).match(/ borre las que venian \((.+?) (?:a las|de) (\d{1,2}:\d{2})(?: a (\d{1,2}:\d{2}))?, desde (.+?)(?: (hasta [^,)]+))?(?:, con su alarma)?\)\.?$/) || []
  if (rule) {
    const day = momentOf(first, context).date, hour = text => hourOf(momentOf(text, context).clock)
    const [series] = day && draftsFromLabels([`Crear: ${title} · ${day} · ${hour(from)}${to ? `–${hour(to)}` : ''} · ${rule}${last ? `, ${last}` : ''} · desde ${day}`], { today: context.todayISO }) || []
    return series ? { ...series, event: { ...series.event, ...(to ? { endSaid: true } : {}), ...alarm } } : null
  }
  const { date, clock } = momentOf(when, context)
  if (/^elimine la tarea «/.test(plain(line))) return { type: 'add_task', task: { label: title, priority: 'Media', category: taskShelf(date, context.todayISO), linkedEventId: null, parentTaskId: null, date, ...(clock === null ? {} : { time: hourOf(clock) }) } }
  const until = momentOf(plain(line).match(/\bde \d{1,2}:\d{2} a (\d{1,2}:\d{2})(?:, con su alarma)?\.?$/)?.[1] || '', context).clock
  return date && clock !== null ? { type: 'add_event', event: { title, date, time: hourOf(clock), endTime: until === null ? null : hourOf(until), ...(until === null ? {} : { endSaid: true }), ...alarm } } : null
}
/** Lo que devuelve esa línea a como estaba; `false` si ya volvió. «(antes, hoy a las 17:00)» trae el día y la hora; de los avisos o el lugar no dice nada: `null`. */
function backOf({ kind, line, own, title, when }, context) {
  if (kind === 'gone') return remadeOf({ title, line, when }, context)
  if (!own?.id) return null
  const isTask = !own.title
  if (kind === 'done' || kind === 'undone') return isLive(own) === (kind === 'done') ? false : { type: isTask ? 'complete_task' : 'complete_event', id: own.id, done: kind === 'undone' }
  if (kind === 'new' || kind === 'series') return { type: isTask ? 'delete_task' : 'delete_event', id: own.id, ...(kind === 'series' ? { scope: 'series' } : {}) }
  const before = kind === 'edit' ? line.match(/\(antes, ([^()]+)\)/)?.[1] : null
  if (!before) return null
  const { date, clock } = momentOf(before, context), none = isTask && /sin fecha/.test(before)
  // Una tarea que no tenía hora la pierde de nuevo.
  const unset = isTask && clock === null && !!own.time
  if (!none && !date) return null
  if (none ? !own.date : date === own.date && !unset && (clock === null || clock === minutesOf(own.time))) return false
  return { type: isTask ? 'edit_task' : 'edit_event', id: own.id, updates: none ? { date: null } : { date, ...(unset ? { time: null } : clock === null ? {} : { time: hourOf(clock) }) } }
}

const onlyYes = text => /^(?:si|sip|ya|dale|ok|okay|bueno|claro|vale|hazlo|perfecto)\b.{0,12}$/.test(plain(text))
/** Lo que se acaba de guardar: cada cosa, cuál es, cómo vuelve, y el pedido que lo dejó. Con una propuesta en pantalla (`open`), lo que ella dice. */
function justDone(history, items, { depth = 0, open = null, context = {} } = {}) {
  const last = history.at(-1)
  if (last?.role !== 'assistant' || /\?\s*$/.test(String(last.content))) return null
  if (open) return plain(open.originalRequest) && !onlyYes(open.originalRequest) ? { was: open.originalRequest, rows: open.actionLabels.map((label, at) => ({ at, title: nameOf(label), kind: 'open', own: shownOf(label, nameOf(label), items, open.actions?.length === open.actionLabels.length ? open.actions[at] : null) })) } : null
  const receipt = lastReceipt(history) || lastTurn(history).find(text => /^«[^»]+» (?:vuelve a estar pendiente|ya no se repite)/.test(plain(text))) || '', index = receipt ? answeredTo(history) : -1
  if (index < 0) return null
  // Si Focus escribió por su cuenta un rato después, lo último que se dijo es eso.
  const kept = history.slice(index + 1).find(item => plain(item?.content).includes(plain(receipt)))
  if (last.at - kept?.at > 300000) return null
  // «Deshacer», en la app, deja «Listo, lo dejé como estaba.»: eso ya volvió.
  const isBack = history.slice(index + 1).some(item => /^listo, lo deje como estaba/.test(plain(item?.content)))
  const rows = rowsOf(receipt).map((row, at) => { const own = isBack && only(items.filter(item => isOf(titleOf(item), [row.title]))) || ownOf(row, items, context), back = isBack ? false : backOf({ ...row, own }, context); return { ...row, at, own, back: back || null, isBack: back === false } })
  let asked = history[index].content
  // «Aplícala»: lo que pidió fue antes de la propuesta.
  if (asksToApply(asked)) asked = history.slice(0, index).findLast(item => item?.role === 'user')?.content || ''
  // «Y la cena también», después de «el yoga también»: lo de antes también hay que leerlo entero.
  const longer = depth < 4 ? sameFor(asked, history.slice(0, index), items, { depth: depth + 1, context }) : null, was = longer?.text || asked
  return rows.length ? { rows, was: plain(was) && !onlyYes(was) ? was : '', index, isBack, isMore: !!longer } : null
}
const titlesOf = done => done.rows.map(row => row.title)
/** Lo que pidió antes, para la otra cosa: `name` en el lugar de la que cambió. Si no la nombraba («al jueves»), con lo que dice el recibo. */
function askedFor(done, name) {
  const tokens = String(done.was).split(/(\s+)/), own = titlesOf(done).map(core), isOwn = token => own.some(list => list.some(word => isLike(word, plain(token).replace(/[^a-z0-9ñ]+/g, ''))))
  let first = -1, last = -1
  for (const [index, token] of tokens.entries()) if (/\S/.test(token) && isOwn(token)) { if (first < 0) first = index; last = index }
  if (first >= 0) {
    // «Pasa la natación de hoy al jueves»: «de hoy» decía cuál, y no vale para la otra.
    const before = tokens.slice(0, first).join('').replace(/\b(?:la|el|las|los)\s*$/i, ''), after = tokens.slice(last + 1).join('').replace(/^\s+de(?:l| la| las)?\s+(?:hoy|mañana|ayer|lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo|\d{1,2}(?::\d{2})?)(?=\s|$)/i, '')
    return `${before}${name}${after}`.replace(/\s+/g, ' ').trim()
  }
  const [{ kind, line = '' }] = done.rows
  if (kind === 'done') return `ya hice ${name}`
  if (kind === 'gone') return `borra ${name}`
  if (kind === 'undone') return `marca ${name} como pendiente`
  const [, now, before] = plain(line).match(/»: (.+?) \(antes, ([^()]+)\)/) || [], dayOf = text => text.replace(/(?: a las)? \d{1,2}:\d{2}$/, ''), clockOf = text => text.match(/\d{1,2}:\d{2}$/)?.[0]
  if (now) return ['pasa', name, dayOf(now) !== dayOf(before) && `para ${dayOf(now)}`, clockOf(now) && clockOf(now) !== clockOf(before) && `a las ${clockOf(now)}`].filter(Boolean).join(' ')
  return done.was ? `${name}: ${done.was}` : null
}

// «Reunión con Ana» y «Reunión con Leo», «Comprar pan» y «Comprar leche»: comparten de qué son, o qué hay que hacer.
const headsOf = item => [...new Set([core(titleOf(item))[0], words(titleOf(item))[0]].filter(Boolean))], isHead = (item, word) => headsOf(item).some(head => isLike(head, word))
const kinOf = (own, items) => items.filter(item => item.id !== own.id && isLive(item) && headsOf(item).some(head => isHead(own, head)))
/** «Las dos», «ambas»: la que cambió y la otra, si hay una sola más. */
const TWO = /^(?:(?:para|con|en|a|de) )?(?:l[oa]s (?:dos|2)|amb[oa]s)(?: ([a-z]{3,20}))?$/
/** «La otra», «el del viernes», «la reunión de las 5», «la de Leo»: una que se llama como la que cambió, o parecido. `null` si no hay una sola. */
function sisterOf(name, own, items, context) {
  const kin = kinOf(own, items)
  if (!kin.length) return null
  const said = name.replace(TAIL, '').replace(/^(?:a|de|por|con) (?=(?:el|la|lo) )/, '').replace(/^(?:al|del) /, 'el '), other = said.match(/^(?:(?:el|la|lo) )?otr[oa](?: (.+))?$/)
  if (other) return !other[1] || words(other[1]).every(word => isHead(own, word)) ? only(kin) : null
  const tokens = said.split(' '), short = (tokens.length > 2 && isHead(own, tokens[1]) ? [tokens[0], ...tokens.slice(2)].join(' ') : said).replace(/^(el|la|lo) con /, '$1 de ')
  if (!/^(?:el|la|lo) (?:del?|que) /.test(short)) return null
  const chosen = chosenFrom(short, [own, ...kin], { names: (item, text) => { const list = words(text); return list.length > 0 && list.every(word => words(titleOf(item)).some(one => isLike(one, word))) }, onDay: (text, date) => isOn(text, date, context) })
  const found = chosen?.ids.size === 1 ? kin.find(item => chosen.ids.has(item.id)) : null, clocks = clockMentions(short)
  // Si queda algo de la frase sin leer, o la hora no es la suya («la del viernes a las 8»), dice algo más.
  return found && plain(chosen.text) === plain(titleOf(found)) && clocks.every(clock => minutesOf(found.time) !== null && minutesOf(found.time) % 720 === clock) ? found : null
}
// «No muevas el ensayo, mueve el yoga»: el verbo es del mismo pedido.
const VERB = /^(?:(?:me |te )?(?:cambi|muev|mov|pas|pon|pus|corr|atras|adelant|borr|cancel|quit|elimin|marc|hablab|habl|refer|refier)[a-z]* )(?:a (?=el |la )|de (?=el |la ))?/
/** Lo que Focus pregunta después de deshacer algo que no era. */
export const WHAT = '¿Qué querías cambiar?'
/**
 * Lo mismo que acaba de quedar, para otra cosa guardada. `text`: el pedido entero; `ids`: de cuáles habla. `null` si no es eso,
 * si dice algo más, o si lo anterior no dejó nada hecho.
 */
export function sameFor(message, history = [], items = [], { depth = 0, open = null, context = {} } = {}) {
  // «No te pedí eso» → «¿Qué querías cambiar?» → «el yoga»: el mismo pedido de antes, para esa.
  const at = !open && String(history.at?.(-1)?.content).endsWith(WHAT) ? history.findLastIndex(item => item?.role === 'user') : -1
  if (at > 0) return sameFor(`${plain(withoutCourtesy(message)).replace(/[.!]+$/, '').replace(/^(?:no,? )?(?:(?:lo que )?(?:yo )?(?:te )?(?:queria|pedi|dije)(?: era)?(?: que)?|era(?: que)?|que(?: me)?) /, '').replace(VERB, '')} tambien`, history.slice(0, at), items, { depth: 4, context })
  const said = plain(withoutCourtesy(message)).replace(/[.!]+$/, ''), bare = said.replace(LEAD, '').replace(ASKS, '').replace(TAIL, '').trim(), two = bare.match(TWO)
  // «El yoga», a secas, después de mover otra cosa: puede ser también esa, o esa en vez de la otra. Se muestra antes.
  if (!bare || said.length > 90 || /[?¿]|\b(?:no|ni|nunca|sin|menos|excepto)\b/.test(said) || !SAME.test(said) && !/^(?:y|ah,? y|ademas) /.test(said) && !two && (open || !/^(?:el|la|los|las|lo) [a-z0-9]/.test(said))) return null
  const done = justDone(history, items, { depth, open, context })
  if (!done || done.isBack && depth < 4) return null
  const named = two ? null : namedOnly(bare, items) || dated(bare, items, context), isNews = !!named && !named.some(fits => isOf(titleOf(fits[0]), titlesOf(done))), own = isNews || done.rows.length > 1 ? null : done.rows[0].own
  // «El otro también», «y el del viernes»: otra que se llama igual, o parecido.
  const sister = !own ? null : two ? !two[1] || isHead(own, two[1]) ? only(kinOf(own, items)) : null : sisterOf(bare, own, items, context), found = sister ? [[sister]] : isNews ? named : null
  const text = found && askedFor(done, found.map(fits => titleOf(fits[0])).join(' y '))
  return text ? { text, ids: new Set(found.flatMap(fits => fits.length === 1 ? [fits[0].id] : [])), all: new Set(found.flat().map(item => item.id)), isSure: SAME.test(said) || !!two, own: own?.id || null } : null
}

const NOT_THAT = '(?:no+|nop|nono|perdon|disculpa|sorry|ups|uy|ay|chuta|pucha|mentira|error|me equivoque|oh)', MEANT = '(?:(?:era|eran|es|son|me referia|me refiero|me referi|hablaba|hablo|queria decir|quise decir|digo|(?:yo )?(?:te )?(?:dije|decia|pedi|habia dicho|hable)|lo decia|lo pedi),?(?: (?:a|de|por|para))?)'
const WRONG = [new RegExp(`^(?:${NOT_THAT}[,. ]+)+(?:${MEANT} )?(.+)$`), new RegExp(`^${MEANT} (.+)$`), /^mejor ((?:al?|con|del?|el|la|lo|los|las) .+)$/, /^(.+?),? (?:perdon|quise decir|queria decir|digo|me equivoque)$/]
/** «No la natación, el yoga», «el yoga, no la natación», «el yoga en vez de la natación»: dice las dos. */
const BOTH = [[/^(?:no,? )?no (?:era |es )?(.+?)(?:,| sino| si no)+ (?:era |es |sino )?(.+)$/, 1, 2], [/^(?:no,? )?(.+?),? (?:y )?no (.+)$/, 2, 1], [/^(?:no,? )?(.+?) en (?:vez|lugar) de(?: |l )(.+)$/, 2, 1]]
/**
 * «No, el yoga», «era la prueba 1», después de «Actualicé «Natación»…»: el cambio era para otra cosa. `text`: lo que pidió, para la que
 * dice ahora; `back`: cómo vuelve la que se cambió sin querer, sacado del recibo. `null` si no es eso.
 */
export function wrongOne(message, history = [], items = [], context = {}, open = null) {
  const said = plain(withoutCourtesy(message)).replace(/[.!]+$/, '')
  if (!said || said.length > 90 || /[?¿]/.test(said)) return null
  const done = justDone(history, items, { open, context })
  if (!done) return null
  // Lo que se borró ya no está en la agenda, y se puede nombrar igual.
  const all = [...items, ...done.rows.map(({ own }) => own).filter(own => own && !own.id)]
  let one = only(done.rows)
  const meant = () => {
    // «No esa, la otra», «no el de hoy, el del viernes»: lo que no era es lo que cambió.
    for (const [pattern, not, yes] of BOTH) {
      const match = said.match(pattern)?.map(part => part?.replace(VERB, '')), gone = match && namedOnly(match[not], all), row = gone?.length === 1 && done.rows.find(({ title }) => isOf(titleOf(gone[0][0]), [title]))
      if (row || match && one?.own && /^(?:es[aeo]|est[aeo]|(?:el|la|lo) (?:del?|con|que) .+)$/.test(match[not]) && !sisterOf(match[not], one.own, items, context)) { one = row || one; return match[yes] }
    }
    // Con «Eliminar: Ensayo» en pantalla, «el otro», a secas, es esa y no también esa.
    if (one && open && /^(?:el|la|lo) /.test(said) && !SAME.test(said) && !TELLS.test(said.split(' ')[1])) return said
    if (one) for (const pattern of WRONG) { const match = said.match(pattern); if (match && !/\b(?:no|tambien|igual)\b/.test(match[1])) return match[1].replace(VERB, '') }
    return null
  }
  const name = meant()
  if (!name || !one?.own) return null
  const { own, title, at } = one, read = text => {
    const same = namedOnly(text.replace(TAIL, ''), items) || dated(text.replace(TAIL, ''), items, context)
    if (same?.length === 1 && !isOf(titleOf(same[0][0]), titlesOf(done))) return { found: same[0] }
    const kin = same?.length > 1 ? null : sisterOf(text, own, items, context)
    return kin ? { found: [kin], isSister: true } : null
  }
  // «No, el yoga a las 9», «no, el del viernes a las 9»: era para esa, y a otra hora.
  const tokens = name.split(' '), cut = read(name) ? 0 : /^mejor /.test(said) ? -1 : tokens.findLastIndex((word, index) => index > 0 && !/^del?$/.test(tokens[index - 1]) && /^(?:al?|para|pa|el|hoy|manana|pasado|tipo)$/.test(word) && tokens.slice(index).every(other => whenOnly.test(other) || /^\d/.test(other)) && read(tokens.slice(0, index).join(' ')))
  if (cut < 0 || cut && open) return null
  const { found, isSister = false } = read(cut ? tokens.slice(0, cut).join(' ') : name), text = cut ? `pasa ${titleOf(found[0])} ${tokens.slice(cut).join(' ')}` : askedFor(done, titleOf(found[0]))
  return text ? { text, ids: new Set(found.length === 1 ? [found[0].id] : []), all: new Set(found.map(item => item.id)), back: open ? null : one.back, title, at, was: own.id, isBack: !!one.isBack, isGone: !own.id, isSister } : null
}

const HOUR = /\b(?:a|en|de|por|con|para) (?:la|esa)(?: mism[oa])? hora\b|\ba la misma\b(?! hora)|\b(?:a|en) (?:el|ese) mismo horario\b/g, DAY = /\b(?:(?:para|en|de|pa|a) )?(?:el mismo|al mismo|ese(?: mismo)?|del mismo) dia\b/g
/** «El dentista a la misma hora», «pasa el yoga para ese día», «el yoga también, pero a las 8»: la hora y el día de lo que acaba de quedar, si es lo que la IA leyó. */
export function sameWhen(message, history = [], items = [], actions = [], context = {}) {
  const said = plain(message), hasHour = said.search(HOUR) >= 0 && !/\ba la hora\b/.test(said), hasDay = said.search(DAY) >= 0, isMore = !hasHour && !hasDay && /\btambien\b/.test(said) && !/[?¿]/.test(said)
  if (!hasHour && !hasDay && !isMore || said.length > 160) return null
  const done = justDone(history, items, { context }), own = done ? done.rows.map(row => row.own).filter(item => item?.id) : []
  const clocks = [...new Set(own.map(item => minutesOf(item.time)).filter(value => value !== null))], days = [...new Set(own.map(item => item.date).filter(Boolean))]
  const reads = (key, list, value) => list.length === 1 && actions.some(action => value(action[key]) === list[0])
  if (isMore) {
    // Movió la natación al jueves; «el yoga también, pero a las 8» es el jueves a las 8. Quedaba hoy a las 8.
    const [, now, before] = done?.rows.length === 1 && plain(done.rows[0].line).match(/»: (.+?) \(antes, ([^()]+)\)/) || [], was = now && momentOf(before, context), is = now && momentOf(now, context), hasClock = clockMentions(message).length > 0, namesDay = daysNamed(message, [], context.todayISO).length > 0
    const adds = !now ? null : hasClock && !namesDay && is.date && is.date !== was.date && reads('dateISO', days, date => date) ? dayWords(days[0], context) : !hasClock && namesDay && is.clock !== null && is.clock !== was.clock && reads('time', clocks, minutesOf) ? `a las ${Math.floor(clocks[0] / 60)}:${String(clocks[0] % 60).padStart(2, '0')}` : null
    return adds ? { text: `${message} ${adds}`, change: text => `${text} ${adds}` } : null
  }
  const clock = hasHour && reads('time', clocks, minutesOf) ? clocks[0] : null, day = hasDay && reads('dateISO', days, date => date) ? days[0] : null
  if (clock === null && !day) return null
  const change = text => { let value = plain(text); if (clock !== null) value = value.replace(HOUR, `a las ${Math.floor(clock / 60)}:${String(clock % 60).padStart(2, '0')}`); return day ? value.replace(DAY, dayWords(day, context)) : value }
  return { text: change(message), change }
}

/**
 * «Y el agua», «leche también», después de «recuérdame mañana a las 9 pagar la luz» o «anota comprar pan»: otra nueva, igual a la que
 * acaba de quedar. Preguntaba «¿A qué hora más o menos?», que estaba dicha.
 */
export function anotherLike(message, history = [], items = [], actions = []) {
  const said = plain(withoutCourtesy(message)).replace(/[.!]+$/, '')
  if (!said || said.length > 90 || /[?¿\d]|\b(?:no|ni|sin|hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|hora|dia|semana|mes)\b/.test(said) || !actions.length || !actions.every(action => /^create_(?:task|reminder)$/.test(action?.type))) return null
  const done = justDone(history, items)
  if (done?.rows.length !== 1 || done.rows[0].kind !== 'new' || !done.was) return null
  const rest = said.replace(LEAD, '').replace(/^(?:(?:agreg|anot|anad|sum|pon|incluy|met|apunt)[a-z]*(?:me|le)? )/, '').replace(ASKS, '').replace(TAIL, '').trim(), list = words(rest)
  // Lo nuevo no trae nada más que su nombre, y es de lo que la IA lee.
  if (!list.length || list.length > 8 || !list.every(word => actions.some(action => words(action.title).some(other => isLike(other, word))))) return null
  const text = askedFor(done, rest.replace(/^(?:con|para|de|a) /, ''))
  return text ? { text } : null
}

const REGRETS = new RegExp(`^(?:no era (?:eso|asi)|era (?:una )?broma|me equivoque|fue (?:un )?error|fue sin querer|olvida (?:eso|lo que (?:te )?(?:dije|pedi))|olvidalo|sabes que|la verdad(?: que)?|al final|pensandolo (?:bien|mejor)|eso no|asi no|mejor|me arrep(?:enti|iento)|cambie de (?:opinion|idea|parecer)|espera(?:te)?|nada|filo|${NOT_THAT})[,. ]+`), POLITE = /(?:[, ]+(?:por ?fa(?:vor|vorcito)?|porfis|gracias|po|entonces|no mas|nomas))+$/
// «Puedes deshacerlo», «quiero que vuelva a como estaba», «¿me la dejas como estaba?».
const WISH = /^(?:(?:me |l[oa]s? )?(?:puedes|podrias|puede|podemos)|quiero|quisiera|prefiero|necesito|hay que|tienes que) (?:que )?(?:me |te |se )?/
// «Los dos», «los cambios»: también lo de justo antes.
const MANY = /\b(?:l[oa]s (?:dos|2)|amb[oa]s|estaban|eran|iban|los (?:dos )?cambios)\b|\b(?:dej|pon|devuelv|devolv|vuelv|volv)[a-z]*l[oa]s\b/
const AS_IT_WAS = '(?:asi )?(?:tal (?:y )?)?(?:como|igual(?: que| a como)?|donde) (?:estaban?|eran?|antes|iban?|tenias?|al principio)(?: antes)?', LEAVE = '(?:(?:que )?(?:me |te |se )?(?:l[oa]s? )?(?:dej|pon|volv|vuelv|devuelv|devolv|regres|manten|qued|sig)[a-z]*(?: a (?:poner|dejar)[a-z]*| a)? )?'
// El primer grupo es de cuál habla, si lo dice.
const UNDOES = [
  new RegExp(`^((?:el|la|los|las) .{3,40}?),? ${LEAVE}${AS_IT_WAS}$`), new RegExp(`^${LEAVE}(?:((?:el|la|los|las) .{3,40}?|l[oa]s (?:dos|2)|amb[oa]s) )?${AS_IT_WAS}$`),
  /^(?:(?:volv|vuelv|ech)[a-z]* )?(?:para |pa |hacia )?atras$/, /^(?:devuelve|devolve|regresa)l[oa]s?(?: a su (?:hora|dia|fecha|lugar|puesto|horario)(?: (?:de (?:antes|siempre)|original|anterior|normal))?)?$/, /^(?:undo|(?:ctrl|control|cmd|comando) ?\+? ?z)$/,
  /^(?:deshaz|deshac|desha[gc]|reviert|revert|anul)[a-z]*(?: (?:eso|esto|todo|(?:(?:el|los|es[eo]s?|est[eo]s?)(?: ultimos?| dos)?|ambos) cambios?|l[oa]s (?:dos|2)|amb[oa]s|lo (?:ultimo|anterior|de antes)))?$/, /^(?:cancel|borr|quit|olvid|sac)[a-z]* (?:el|los|es[eo]s?|est[eo]s?)(?: ultimos?)? cambios?$/, /^(?:me arrep(?:enti|iento)|cambie de (?:opinion|idea|parecer))$/, /^olvid(?:al[oa]|a eso|a lo que (?:te )?(?:dije|pedi))$/, /^no (?:me )?(?:l[oa]s? )?hagas(?: (?:eso|nada|es[eo]s? cambios?))?$/, /^(?:que )?(?:siga?|sigue|queda|quede|dejal[oa]s?) igual$/,
  /^no (?:me )?(?:l[oa]s? )?(?:muev|mov|cambi|pas|corr|toqu|modifi|atras|adelant)[a-z]*(?: ((?:el|la|los|las) .{3,40}))?$/,
  // «El yoga no», «menos el yoga»: de varias, esa vuelve.
  /^(?:menos|excepto|salvo) (.{3,40})$/, /^((?:el|la|los|las) .{3,40}?),? no$/,
]
/** «Solo la natación», de varias: las demás vuelven. */
const JUST = /^(?:(?:era|es|queria|digo|pero) )?(?:solo|solamente|unicamente|nada mas) (.{3,40})$/
const STILL = [/^(?:(?:sigue|dejal[oa]s?|queda|ponl[oa]s?|vuelvel[oa]s? a poner|marcal[oa]s?)(?: como)? )?(?:pendiente|no hech[oa])$/, /^desmarc[a-z]*$/, /^no l[oa]s? marques$/, /^(?:todavia |aun )?me falta(?: (?:todavia|aun))?$/]
// «No lo agendes», «eso no», de algo que acaba de crear; «no la borres», «vuelve a ponerla», de algo que acaba de borrar.
const UNMAKES = [/^no (?:me )?l[oa]s? (?:agend|anot|guard|cre|agreg|pon)[a-z]*$/, /^eso no$/, /^(?:borr|elimin|quit|sac|cancel)[a-z]*(?:l[oa]s?| eso)$/, /^(?:borra|elimina|quita|saca|cancela) ((?:el|la|los|las) .{3,40})$/], REMAKES = [
  /^no (?:me )?l[oa]s? (?:borr|elimin|cancel|quit|sac)[a-z]*$/, /^no (?:me )?(?:borr|elimin|cancel|quit|sac)[a-z]* ((?:el|la|los|las) .{3,40})$/, /^dejal[oa]s?$/,
  // «Vuelve a ponerla», «vuélvela a agendar», «quiero que la vuelvas a poner», «vuelve a poner la natación».
  /^(?:que )?(?:me )?(?:l[oa]s? )?(?:vuelv|volv)[a-z]* a (?:pon|agend|anot|cre|agreg|guard|dej)[a-z]*(?: ((?:el|la|los|las) .{3,40}))?$/,
  // «Ponla de nuevo», «agrega la natación otra vez».
  /^(?:me )?(?:l[oa]s? )?(?:pon|agend|anot|cre|agreg|guard)[a-z]*(?: ((?:el|la|los|las) .{3,40}?))? (?:de nuevo|otra vez|nuevamente|de vuelta)$/,
  /^(?:me )?(?:l[oa]s? )?(?:repon|recuper|restaur|devuelv|devolv)[a-z]*(?: ((?:el|la|los|las) .{3,40}))?$/, /^l[oa]s? (?:quiero|necesito) (?:de vuelta|de nuevo|otra vez)$/,
  // «No quería borrarla», «no era para borrarla», «me equivoqué».
  /^no (?:l[oa]s? )?(?:queria|quise|quiero|era|debia|debias|tenias?|habia)(?: (?:para|que))*(?: l[oa]s?)? (?:borr|elimin|cancel|quit|sac)[a-z]*(?: ((?:el|la|los|las) .{3,40}))?$/, /^(?:me equivoque|fue (?:un )?error|(?:fue )?sin querer|era (?:una )?broma)$/,
]
/** «Todavía no», «no la he hecho», «aún no lo mando»: habla de hacer eso. «Todavía no llego», «no he comido», no. */
const notYet = (form, titles) => {
  const [all, , still, word, after] = form.match(/^((todavia|aun) )?no(?: l[oa]s?)?(?: (?:he|esta|estan))?(?: ([a-z]+))?( (?:todavia|aun))?$/) || []
  return !!all && (word ? /^(?:termin|hech|hag|hic|hac|acab|complet|list|alcan)/.test(word) || titles.some(title => isLike(words(title)[0] || '', word)) : !!(still || after))
}
// «No te pedí eso», «así no»: además hay que preguntar qué quería.
const NOT_ASKED = [/^(?:yo )?no (?:te )?(?:pedi|dije|queria) (?:eso|esto|asi)$/, /^(?:eso|esto|asi) no(?: (?:era|es|fue))?(?: (?:lo que|como) (?:yo )?(?:te )?(?:queria|pedi|dije|decia))?$/, /^no (?:era|es|fue) (?:eso|asi|lo que (?:yo )?(?:te )?(?:queria|pedi|dije))$/]
/**
 * «No, déjala como estaba», «deshaz eso», «el yoga no», «solo la natación», «todavía no la hice», justo después de un «Listo». `back`: los
 * cambios que lo deshacen, sacados del recibo; `lost`: de cuáles no se sabe cómo estaban; `gone`: lo borrado; `same`: lo que ya había
 * vuelto. `null` si pide otra cosa.
 */
export function undoes(message, history = [], items = [], context = {}) {
  const heard = plain(withoutCourtesy(message)).replace(/[.!]+$/, '').replace(POLITE, ''), asked = heard.replace(/^¿+|\?+$/g, '').trim(), wish = asked.replace(WISH, '')
  // «¿Me la dejas como estaba?» lo pide; «¿mejor no?» pregunta.
  const said = /[?¿]/.test(heard) && wish === asked && !/^me (?:l[oa]s? )?(?:dejas|pones|devuelves|vuelves)\b/.test(asked) ? '' : wish
  if (!said || said.length > 70 || /[?¿\d]/.test(said.replace(/\bl[oa]s 2\b/g, ''))) return null
  const done = justDone(history, items, { context }), has = kind => done.rows.some(row => row.kind === kind), forms = [said]
  if (!done) return null
  // «No, no la muevas»: el primer «no» es el arrepentimiento, y el segundo es de lo que pide.
  while (REGRETS.test(forms.at(-1))) forms.push(forms.at(-1).replace(REGRETS, ''))
  const isWrong = forms.some(form => NOT_ASKED.some(pattern => pattern.test(form)))
  const isPlain = isWrong || has('done') && forms.some(form => notYet(form, titlesOf(done))) || /^(?:no+[, ]+)*(?:mejor(?: que)?|al final|pensandolo (?:bien|mejor)|la verdad(?: que)?|sabes que)[, ]+no$/.test(said)
  // «El yoga también» y después «déjalos como estaban»: los dos.
  const prior = done.rows.length === 1 && done.isMore && MANY.test(said) ? justDone(history.slice(0, done.index), items, { context }) : null, rows = [...(prior?.rows || []), ...done.rows]
  // Cuáles, si lo dice: «el yoga y la natación», «el segundo». `null` si nombra otra cosa.
  const which = name => {
    const found = partsOf(name).map(part => { const at = ['primer', 'segund', 'tercer', 'ultim'].findIndex(root => rows.length > 1 && new RegExp(`^${root}[oa]$`).test(part)); return at < 0 ? only(rows.filter(row => namedOnly(part.replace(/^(?:la |mi |esa )?tarea (?:del? |de la |que dec?ia |que dice )?/, ''), [{ id: '', title: row.title }]))) : at === 3 ? rows.at(-1) : rows[at] })
    return found.length && found.every(Boolean) ? found : null
  }
  const patterns = [...UNDOES, ...(has('done') ? STILL : []), ...(has('new') || has('series') ? UNMAKES : []), ...(has('gone') ? REMAKES : [])]
  let those = isPlain ? rows : null
  for (const form of forms) {
    const just = those || rows.length < 2 ? null : which(form.match(JUST)?.[1] || '')
    those ||= just ? rows.filter(row => !just.includes(row)) : null
    for (const pattern of those ? [] : patterns) { const match = form.match(pattern); if (match) those ||= !match[1] || /^(?:l[oa]s (?:dos|2)|amb[oa]s)$/.test(match[1]) ? rows : which(match[1]) }
  }
  if (!those) return null
  const titled = list => list.map(row => row.title), back = those.map(row => row.back).filter(Boolean), same = titled(those.filter(row => row.isBack)), gone = titled(those.filter(row => !row.isBack && !row.back && row.kind === 'gone')), lost = titled(those.filter(row => !row.back && !row.isBack && ['edit', 'other'].includes(row.kind) && items.some(item => isOf(titleOf(item), [row.title]))))
  return back.length || gone.length || lost.length || same.length ? { back, gone, lost, same, isWrong } : null
}
/**
 * La IA trajo justo lo que el recibo dice que había antes, el día y la hora: es deshacerlo, lo diga la persona como lo diga. Con «vuelve
 * atrás» se guardaba la hora y no el día, que no estaba en la frase.
 */
export function readsAsBefore(message, actions, history = [], items = [], context = {}) {
  // Si dice una hora o pide un aviso, hay más que deshacer.
  if (String(message).length > 90 || clockMentions(message).length || /\b(?:avis|recuerd|record|alarm|despiert)/.test(plain(message))) return null
  const done = actions?.length ? justDone(history, items, { context }) : null, rowOf = action => done?.rows.find(({ kind, own, back }) => kind === 'edit' && own?.id === (action.targetEventId || action.targetTaskId) && back?.type === action.type)
  const isBack = action => { const row = rowOf(action), { date, time } = row?.back?.updates || {}
    return !!date && (action.dateISO === date || !action.dateISO && row.own.date === date) && (time ? minutesOf(action.time) === minutesOf(time) : !action.time) && !action.title?.trim() && !action.subtitle?.trim() && !action.place && action.reminderOffsetMinutes == null && !action.alert }
  return done && actions.every(isBack) ? { back: actions.map(action => rowOf(action).back), gone: [], lost: [], same: [], isWrong: false } : null
}
