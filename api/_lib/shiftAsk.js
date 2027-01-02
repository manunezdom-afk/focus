// «Las cosas de Ana, agrégalas al calendario», con la foto de una tabla de turnos. Quién va, qué día y a qué hora ya está
// escrito en ella: el servidor cruza la fila, la columna y las fechas sin preguntarle a la IA, que repetía cada fila todas
// las semanas, confundía a quién le tocaba y, con muchos turnos, dejaba la lista a medias. Siempre es una propuesta. Si pide
// algo que aquí no se entiende, lo lee la IA, con las fechas de cada fila ya puestas.
import { addCivilDays, buildDateContext } from './dateContext.js'
import { clashNote } from './novaContract.js'
import { NOVA_MAX_ACTIONS } from './novaPendingReview.js'
import { beforeOffsets } from './novaTemporalEvidence.js'
import { partActions } from './partOfReview.js'
import { isPhoto, PHOTO_MARK } from './photoNote.js'
import { onDays, weekdaysOf } from './repeats.js'
import { DAYS, MONTHS, arePeople, datedFrom, hoursIn, mondayOf, monthOf, peopleIn, plain, sameOne, shiftsFor, tablesIn, weekday, wordsIn } from './shiftTable.js'

const DAY_NAMES = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado']
/** Lo que se dice para pedirlo. */
const ASKS = /^(?:agreg|agend|anot|anad|guard|inclu|program|registr|crea|sub[ei]|pon|met[ae]|pas[ae](?!d)|sum[ae]|quier|quisier|necesit|pued[ea]|podria|ayud|haz|hag[ao]|dej[ae])/
/** Y las palabras que no le ponen ninguna condición. */
const SMALL = new Set(`a aca ahi al alla alli aparece aparecen aqui asi calendario calendarios celular como con corresponde corresponden cosa cosas de del dia dias dice dicen e
  el ella ellas en es ese eso esos esa esas esta estan estas este esto estos figura figuran sale salen donde llamo evento eventos actividad actividades favor fecha fechas focus foto gracias guardia guardias hola hora horas
  horario horarios imagen iphone jornada jornadas la las le les lista lo los me mes meses mi mia mias mio mios mis nombre nomas oye para pega planilla por porfa porfavor porfis que se
  semana semanas ser solamente solo son soy su sus tabla tal te telefono tengo ti tiene tienen toca tocan toda todas todo todos trabaja trabajan trabajar trabajo tu turno turnos tus un
  una unos unas va van y ya yo tambien ademas entonces mejor agenda`.split(/\s+/))
const REFUSES = /^(?:menos|sin|excepto|salvo|no|tampoco|quit[aeo]\w*|sac[aoue]\w*|saqu\w*|borr\w*|elimin\w*)$/
const QUESTION = /^\W*(?:y )?(?:a |en )?(?:que|cuando|cuantos?|cuantas?|quien(?:es)?|donde|cual(?:es)?|como)\b/
const MINE = /\b(?:mi|mis|mi[oa]s?|yo|soy)\b/
const ROTA = /\b(?:turnos?|guardias?|rotativ\w+|dotacion|rol de|horarios? de trabajo)\b/
/** Lo que pregunta Focus cuando no le dicen de quién: con eso, un nombre solo ya es la respuesta. */
const whose = /¿(?:De quién agendo los turnos|Cuál eres tú en la tabla)/
/** Y cuando la tabla no trae ninguna hora: «de 9 a 15» las completa. */
const HOURLESS = /(?:^|\n)(.+?) aparecen? .+, pero la foto no dice la hora\. ¿De qué hora a qué hora/
/** Y cuando no trae ninguna fecha: «esta», «la próxima», «desde el lunes 8» o «todas». */
const WEEKLESS = /¿(?:En qué semana|Desde cuándo) agendo los turnos de (.+?): /, REPEATS = /\bLos repito cada \d+ semanas\b/
/** De quién son los que acaba de proponer: «mejor la próxima» habla de esa persona. Con una fecha suelta («el sábado 6») puede ser solo ese día. */
const OF = /\bturnos? de (.+?)(?: en «[^»]+»)?(?:, (?:el|del) \d| por semana| en \d+ semanas| que salen en la foto)/i, WEEKISH = /\b(?:semanas?|proxim[ao]|siguiente|otra|esta|viene|desde|partir|todas|siempre|repit\w*)\b/
const quantity = String.raw`(?:\d{1,3}|una?|dos|tres|cuatro|cinco|diez|quince|veinte|treinta|media|horas?|hrs?|h|minutos?|min|dias?|y|de|con|anticipacion|antelacion|antes)`
/** «Y avísame una hora antes»: la única condición que no cambia qué turnos son. */
const NOTICE = new RegExp(String.raw`[,.;]?\s*(?:\b(?:y|con|pero|ponles?|pon|dame|un|unos)\b\s*)*(?:que\s+)?(?:me\s+)?\b(?:avis|record|recuerd|alert|notific)[a-z]*(?:[\s,]+${quantity}\b)*[\s,]+(?:antes|anticipacion|antelacion)\b(?:\s+de\s+(?:cada\s+(?:uno|turno)|entrar|empezar)\b)?`)
const EVERYONE = /\b(?:de|para) (?:tod[oa]s|l[oa]s dos|amb[oa]s)\b|^\W*(?:tod[oa]s|(?:de )?l[oa]s dos|amb[oa]s)\W*$/
/** «Los que faltan», cuando no cupieron todos de una vez. */
const REST = /\b(?:l[oa]s?|el) (?:que )?(?:falt\w+|quedan?)\b|\bel resto\b|\bl[oa]s (?:demas|otr[oa]s|siguientes)\b/
/** «Con el nombre pega», «que se llamen Trabajo», «ponles pega adelante»: cómo se llaman en la agenda. «Mi nombre es Ana» no es eso. */
const NAMED = new RegExp(String.raw`[,;.]?\s*(?:\b(?:y|pero)\s+)?(?<!\bmi\s)\b(?:(?:que\s+)?se\s+llamen?|que\s+digan?|ll[aá]ma(?:l[oa]s|les?)|(?:(?:ponles?|pon|con|de)\s+)?(?:(?:el|de)\s+)?(?:nombre|t[ií]tulo)(?:\s+(?:de|sea))?|ponles(?!\s+(?:a|al|l[oa]s?|el|mis?|en|todo|esto|eso|una?|avisos?|alarmas?|recordatorios?|color)\b))\s+[«"“'‘]?([^«»"“”‘’,.;:\n]{2,40}?)[»"”'’]?(\s+(?:adelante|delante|antes|primero|al\s+(?:principio|comienzo|inicio)))?(?=\s*(?:$|[,.;\n])|\s+(?:y|pero)\s)`, 'iu')
/** Lo mismo, dicho de una forma que no se alcanza a leer: eso lo mira la IA. */
const RENAMES = /\b(?:nombres?|titulos?)\b(?!\s+(?:es\s+|de\s+)*persona\d)|\bponles\b(?!\s+(?:a|al|l[oa]s?|el|mis?|en|todo|esto|eso)\b)|\b(?:llam[ae]l\w+|se llamen?|renombr\w+|titul[ae]\w+|que digan?)\b/
const isMonth = word => MONTHS.includes(word) || word === 'setiembre'

/** Con qué palabra dice ese nombre: «Ana», o «Leonardo» si en la tabla sale «Leo». `taken`: palabras que ya son otra cosa («casa» no es Casandra). */
function saysName(name, words, taken = []) {
  const [first, second] = wordsIn(name), isOther = word => taken.includes(word) || SMALL.has(word) || ASKS.test(word) || REFUSES.test(word) || isMonth(word) || DAYS.includes(word.replace(/s$/, '')) || DAYS.includes(word)
  const at = words.findIndex(word => word === first || !isOther(word) && (first.length > 2 && word.length > 4 && word.startsWith(first) || word.length > 2 && first.startsWith(word)))
  return at < 0 ? [] : second && words[at + 1] && (words[at + 1] === second || second.startsWith(words[at + 1])) ? [at, at + 1] : [at]
}
/**
 * Qué parte pide, trozo por trozo: «los de la bodega», «menos los sábados», «quita el del jueves 11». Dentro de un trozo se cumple todo; entre
 * trozos, cualquiera. Null si queda una palabra que no se entiende.
 */
function partsOf(text, heads, names) {
  const marked = text.replace(/\b(?:entre|desde|del?) (?:el )?(\d{1,2}) (?:y|al?|hasta) (?:el )?(\d{1,2})\b/g, ' tramo$1a$2 ').replace(/\b(?:desde|a partir) (?:del? )?(?:el )?(\d{1,2})\b/g, ' tramo$1a31 ').replace(/\bhasta (?:el )?(\d{1,2})\b/g, ' tramo1a$1 ')
    .replace(/\bsemana (?:que (?:empieza|parte|comienza) )?(?:del|el) (\d{1,2})\b/g, ' semana$1 ').replace(/\best[ae] semana\b/g, ' semanaya ')
    .replace(/\b(?:otra|proxima|siguiente) semana\b|\bsemana (?:que viene|proxima|siguiente)\b/g, ' semanaque ').replace(/\b(?:(?:de|en|por) la|(?:en )?las) (manana|tarde|noche)s?\b/g, ' parte$1 ').replace(/\bpasado manana\b/g, ' pasadomanana ')
  const groups = [], whom = new Set(), out = new Set()
  let drop = false, joined = false, wasSomeone = false
  // «Lo de Ana menos los sábados» son dos trozos: el segundo empieza donde se niega.
  for (const piece of marked.replace(new RegExp(`\\b(?=${REFUSES.source.slice(1, -1)}\\b)`, 'g'), ' , ').split(/([,.;:\n]+|\b(?:y|e|ni|pero)\b)/)) {
    if (/^(?:[,.;:\n]+|y|e|ni|pero)$/.test(piece)) { joined = /^(?:y|e|ni)$/.test(piece); continue }
    const words = piece.match(/[a-z0-9]+/g) || [], group = { weekdays: [], days: [], spans: [], dates: [], weeks: [], parts: [], words: [] }, refuses = words.some(word => REFUSES.test(word)), isSomeone = words.some(word => /^persona\d+$/.test(word))
    if (!words.length) continue
    // «Menos los sábados y los domingos» sigue quitando; «menos los sábados, lo de Ana», no.
    drop = refuses || drop && !words.some(word => ASKS.test(word)) && (!isSomeone || joined && wasSomeone)
    joined = false; wasSomeone = isSomeone
    for (const [index, word] of words.entries()) {
      const day = DAYS.indexOf(word.replace(/^(sabado|domingo)s$/, '$1')), before = words[index - 1]
      if (/^persona\d+$/.test(word)) (drop ? out : whom).add(names[Number(word.slice(7))])
      else if (day >= 0) group.weekdays.push(day)
      else if (/^\d{1,2}$/.test(word) && Number(word) > 0 && Number(word) < 32 && (/^(?:el|dias?|del)$/.test(before || '') || DAYS.includes(before) || !index && groups.at(-1)?.days.length)) group.days.push(Number(word))
      else if (/^tramo\d+a\d+$/.test(word)) group.spans.push(word.slice(5).split('a').map(Number))
      else if (/^semana(?:\d+|ya|que)$/.test(word)) group.weeks.push(word.slice(6))
      else if (/^parte(?:manana|tarde|noche)$/.test(word)) group.parts.push(word.slice(5))
      else if (/^(?:hoy|manana|pasadomanana)$/.test(word)) group.dates.push(['hoy', 'manana', 'pasadomanana'].indexOf(word))
      else if (!REFUSES.test(word) && !SMALL.has(word) && !ASKS.test(word) && !isMonth(word) && !/^20\d\d$/.test(word)) group.words.push(word)
    }
    if (group.words.length && !heads.some(head => group.words.every(word => head.includes(word)))) return null
    const says = Object.values(group).some(list => list.length)
    // «Quita eso»: no dice qué.
    if (refuses && !says && !isSomeone) return null
    if (says) groups.push({ ...group, drop })
  }
  return { groups, whom: [...whom], out: [...out] }
}
/** ¿Está ese turno en lo que pidió? */
function passes({ title, column, date, from }, groups, today) {
  const words = [...wordsIn(title), ...wordsIn(column)], week = Array.from({ length: 7 }, (_, index) => addCivilDays(mondayOf(date), index)), part = from === undefined ? null : from < 720 ? 'manana' : from < 1200 ? 'tarde' : 'noche'
  const meets = group => (!group.weekdays.length || group.weekdays.includes(weekday(date))) && (!group.days.length || group.days.includes(Number(date.slice(8)))) && group.spans.every(([first, last]) => Number(date.slice(8)) >= first && Number(date.slice(8)) <= last) && (!group.dates.length || group.dates.some(away => addCivilDays(today, away) === date))
    && (!group.weeks.length || group.weeks.some(which => which === 'ya' ? week.includes(today) : which === 'que' ? week.includes(addCivilDays(today, 7)) : week.some(iso => Number(iso.slice(8)) === Number(which))))
    && (!group.parts.length || group.parts.includes(part)) && group.words.every(word => words.includes(word))
  const keeps = groups.filter(group => !group.drop)
  return !groups.some(group => group.drop && meets(group)) && (!keeps.length || keeps.some(meets))
}
const SPOKEN_DATE = String.raw`(?:(${DAYS.join('|')})\s+)?(\d{1,2})(?:\s?\/\s?(\d{1,2})|\s+(?:de\s+)?(${MONTHS.join('|')}|setiembre))?(?![\d/:.])`
/**
 * Qué semana dice: la de hoy, la que viene, la del lunes 8, todas o un mes entero. `rest` es lo mismo sin esas palabras. Null si no dice ninguna.
 * `answers`: Focus acaba de preguntarlo, y «la próxima» o «todas» bastan; si no, «todas» puede ser otra cosa («todas las cosas de Ana»).
 * `people`: quienes salen en la tabla; «los de Julio» es Julio, no el mes.
 */
function weekSaid(text, today, people, answers = false) {
  let rest = String(text || '').normalize('NFC')
  const take = pattern => { const found = plain(rest).match(pattern); if (found) rest = `${rest.slice(0, found.index)} ${rest.slice(found.index + found[0].length)}`; return found }
  const lead = String.raw`(?:\b(?:desde|a partir|parten?|partiendo|empieza[n]?|empezando|comienza[n]?|en|de|para|la|el|del|semana|que)\s+)*`
  const again = String.raw`(?:\b(?:que\s+)?(?:se\s+)?(?:repit\w+|repet\w+)\s+)?(?:\b(?:en|de|para|son|es)\s+)?`
  const every = !!take(new RegExp(answers ? again + String.raw`\b(?:tod[oa]s(?:\s+las\s+semanas)?|cada\s+semana|semanalmente|siempre|fij[oa]s?)\b` : again + String.raw`\b(?:todas\s+las\s+semanas|cada\s+semana|semanalmente|siempre)\b`))
  const both = answers && !!take(/\b(?:l[oa]s\s+dos|ambas)\b/), froms = []
  const dated = take(new RegExp(answers ? lead + String.raw`\b` + SPOKEN_DATE : String.raw`\b(?:desde|a partir|parten?|partiendo|empieza[n]?|empezando|comienza[n]?|semana)\s+${lead}${SPOKEN_DATE}`))
  if (dated) {
    const [, day, number, slash, name] = dated, month = Number(slash) || monthOf(name)
    const date = Array.from({ length: 200 }, (_, index) => addCivilDays(today, index - 6)).find(iso => Number(iso.slice(8)) === Number(number) && (!month || Number(iso.slice(5, 7)) === month) && (!day || weekday(iso) === DAYS.indexOf(day)))
    if (!date) return null
    froms.push(mondayOf(date))
  }
  if (take(new RegExp(answers ? lead + String.raw`\b(?:est[ae]|actual|ahora|hoy)\b(?:\s+(?:misma\s+)?semana\b)?` : String.raw`(?:\b(?:en|de|para)\s+)?\best[ae](?:\s+misma)?\s+semana\b`)) || both) froms.push(mondayOf(today))
  if (take(new RegExp(answers ? lead + String.raw`\b(?:otra|proxim[ao]|siguiente|viene|sigue|manana)\b(?:\s+semana\b)?(?:\s+que\s+viene\b)?` : String.raw`(?:\b(?:en|de|para|la)\s+)*\b(?:(?:otra|proxima|siguiente)\s+semana|semana\s+(?:que\s+(?:viene|sigue)|proxima|siguiente))\b`)) || both) froms.push(addCivilDays(mondayOf(today), 7))
  // «Todas las semanas de febrero» termina con el mes.
  const month = froms.length ? null : take(new RegExp(String.raw`(?:\b(?:en|de|todo|el|mes)\s+)*\b(${[...MONTHS, 'setiembre'].filter(name => !people.some(who => wordsIn(who).includes(name))).join('|')})\b`))
  return month ? { every: false, month: monthOf(month[1]), froms, rest } : every || froms.length ? { every, froms: [...new Set(froms)].sort(), rest } : null
}
/** Lo mismo, cuando contesta la pregunta: tiene que ser solo eso. «¿Qué tengo mañana?» es otra cosa. */
function weekAnswered(text, today, people) {
  const own = String(text || '').replace(/^\s*(?:no|mejor)\s*[,.;]\s*/i, ''), said = /[?¿]/.test(own) || QUESTION.test(plain(own)) ? null : weekSaid(own, today, people, true)
  return said && wordsIn(said.rest).every(word => SMALL.has(word) || ASKS.test(word) || /^(?:si|ok|dale|creo|seria|mejor|desde|parte|empieza|comienza)$/.test(word)) ? said : null
}
/** Lo que respondió la persona cuando Focus le preguntó eso, después de la última foto. */
function repliedTo(question, history) {
  const from = history.findLastIndex(item => item?.role === 'user' && isPhoto(item.content)), at = history.findLastIndex((item, index) => index > from && item?.role === 'assistant' && question.test(String(item.content || '')))
  return at < 0 ? '' : String(history.slice(at + 1).find(item => item?.role === 'user')?.content || '')
}
/** Lo último que dijo manda: «mejor la próxima» es solo esa. «Desde el lunes 8» cambia desde cuándo, y lo que se repetía se sigue repitiendo. */
const thenSaid = (before, week, text, repeats) => !week ? before : { every: week.every || repeats || !!before?.every && /\b(?:desde|partir|part\w+|empie\w+|comien\w+)\b/.test(plain(text)), ...(week.month || week.froms.length ? { month: week.month, froms: week.froms } : { month: before?.month, froms: before?.froms || [] }) }
/**
 * La tabla sin fechas, con las semanas que dijo la persona: al pedirlo, ahora o cuando Focus se las preguntó.
 * `isEvery`: se repite. `isMonth`: todo un mes. Las tablas vuelven iguales si todavía no se sabe desde cuándo.
 */
function weeksSaid(tables, { photo, note, message, history, today, weekless = null }) {
  const isNew = message === null, people = peopleIn(tables), noted = weekSaid(note, today, people)
  const from = history.findLastIndex(item => item?.role === 'user' && isPhoto(item.content)), at = history.findLastIndex((item, index) => index > from && item?.role === 'assistant' && WEEKLESS.test(String(item.content || '')))
  const answered = (text, isFirst) => isFirst || WEEKISH.test(plain(text)) ? weekAnswered(text, today, people) : null
  const asking = isNew ? null : weekless ? weekAnswered(message, today, people) : at >= 0 && answered(message, false) || weekSaid(message, today, people)
  let told = thenSaid(null, noted, note)
  if (!isNew) {
    const first = repliedTo(whose, history), repeats = at >= 0 && REPEATS.test(history[at].content)
    told = thenSaid(told, weekSaid(first, today, people), first)
    if (at >= 0) for (const [index, { content }] of history.slice(at + 1).filter(item => item?.role === 'user').entries()) told = thenSaid(told, answered(content, !index), content, !index && repeats)
    told = thenSaid(told, asking, message, !!weekless && repeats)
  }
  const isMonth = !!told?.month, starts = !!told && (isMonth || told.froms.length > 0)
  const dated = isMonth ? tablesIn(`Turnos de ${MONTHS[told.month - 1]}\n${photo}`, today) : starts || told?.every && tables[0].weeks === 1 ? datedFrom(tables, starts ? told.froms : [mondayOf(today)]) : tables
  return { tables: dated, note: noted ? noted.rest : note, rest: asking ? asking.rest : message, isAnswer: !!asking, isEvery: !!told?.every && !isMonth }
}
const isLooseTable = tables => tables.length > 0 && tables.every(table => table.weeks > 0 && !table.isDated)
/** De quién lo pide, qué parte y con qué aviso. Null si pide otra cosa. */
function wanted(all, tables) {
  const names = peopleIn(tables), calls = String(all).match(NAMED), isCall = calls && !names.some(name => saysName(name, wordsIn(calls[1])).length), called = isCall ? { text: calls[1].trim()[0].toUpperCase() + calls[1].trim().slice(1), isFirst: !!calls[2] } : null, asked = isCall ? String(all).replace(calls[0], ' ') : all
  const whole = plain(asked), notice = whole.match(NOTICE)?.[0] || '', notices = notice ? [...new Set([...beforeOffsets(notice.replace(/\b(?:anticipacion|antelacion)\b/g, 'antes')), .../\b(?:un|1) dia\b/.test(notice) ? [1440] : []])].sort((a, b) => b - a) : null
  const everyone = EVERYONE.test(whole.replace(notice, '')), text = whole.replace(notice, ' ').replace(EVERYONE, ' '), found = [...text.matchAll(/[a-z0-9]+/g)], words = found.map(([word]) => word), asks = words.some(word => ASKS.test(word))
  if (words.length > 40 || notices && !notices.length || /\d\s?[:.]\s?\d{2}\b/.test(text) || (/[?¿]/.test(asked) || QUESTION.test(text)) && !asks) return null
  const heads = [...new Set(tables.flatMap(table => table.columns || []))].map(wordsIn), hits = names.map((name, index) => ({ name, index, at: saysName(name, words, heads.flat()) })).filter(hit => hit.at.length)
  // «Ana Ruiz», con otra Ana en la tabla: es la que nombró entera. Con «Ana» a secas no se adivina.
  const named = hits.filter(hit => !hits.some(other => other !== hit && other.at[0] === hit.at[0] && other.at.length > hit.at.length))
  if (named.some(hit => named.some(other => other !== hit && other.at[0] === hit.at[0] && !sameOne(other.name, hit.name)))) return null
  let marked = text
  for (const { index, at } of [...named].sort((a, b) => b.at[0] - a.at[0])) {
    const start = found[at[0]].index, last = found[at.at(-1)], end = last.index + last[0].length
    if (!/persona\d+/.test(marked.slice(start, end + 1))) marked = `${marked.slice(0, start)}persona${index}${marked.slice(end)}`
  }
  const said = RENAMES.test(marked) ? null : partsOf(marked, heads, names)
  // «Del 1 al 7», en una tabla que cruza de un mes a otro: no dice de cuál.
  if (!said || said.groups.some(group => group.spans.length) && new Set(tables.flatMap(table => table.rows.flatMap(row => row.dates.map(date => date.slice(0, 7))))).size > 1) return null
  const isOut = name => said.out.some(other => sameOne(other, name)), whom = (everyone ? names : said.whom).filter(name => !isOut(name))
  return whom.length > 4 ? null : { whom, out: said.out, rest: names.filter(name => !isOut(name)), groups: said.groups, isMine: MINE.test(text), asks, months: words.filter((word, index) => isMonth(word) && !named.some(hit => hit.at.includes(index))).map(monthOf), notices, called }
}
/** «Pega Tienda», o «Pega» con el lugar debajo. */
const calledAs = (called, title) => !called ? { title } : called.isFirst ? { title: `${called.text} ${title}` } : { title: called.text, ...(plain(title) === plain(called.text) || title === 'Turno' ? {} : { subtitle: title }) }

const eventOf = ({ who, title, date, from, to }, { called, named, notices }) => ({ ...calledAs(called, named ? `${title} (${who})` : title), date, time: twelve(from), endTime: to === null ? null : twelve(to), section: 'evening', icon: 'event', ...(notices ? { reminderOffsets: notices } : {}) })

const minutes = value => { const match = String(value || '').split(/\s+-\s+/)[0].trim().match(/^(\d{1,2}):(\d{2})\s*(AM|PM)?$/i); return match ? (match[3] ? Number(match[1]) % 12 + (/pm/i.test(match[3]) ? 12 : 0) : Number(match[1])) * 60 + Number(match[2]) : null }
const twelve = at => `${Math.floor(at / 60) % 12 || 12}:${String(at % 60).padStart(2, '0')} ${at < 720 ? 'AM' : 'PM'}`
const listed = (items, link = 'y') => items.length < 2 ? items.join('') : `${items.slice(0, -1).join(', ')} ${link === 'o' ? /^h?o/i.test(plain(items.at(-1))) ? 'u' : 'o' : /^h?i(?!e)/i.test(plain(items.at(-1))) ? 'e' : 'y'} ${items.at(-1)}`
const dayOf = date => `${Number(date.slice(8))} de ${MONTHS[Number(date.slice(5, 7)) - 1]}`
const between = (from, to) => from === to ? `el ${dayOf(from)}` : from.slice(0, 7) === to.slice(0, 7) ? `del ${Number(from.slice(8))} al ${dayOf(to)}` : `del ${dayOf(from)} al ${dayOf(to)}`
/** «Del 1 al 27 de febrero»; si son dos días sueltos, los dos. */
const spanned = items => { const days = [...new Set(items.map(item => item.date))]; return days.length === 2 && addCivilDays(days[0], 1) !== days[1] ? days[0].slice(0, 7) === days[1].slice(0, 7) ? `el ${Number(days[0].slice(8))} y el ${dayOf(days[1])}` : `el ${dayOf(days[0])} y el ${dayOf(days[1])}` : between(days[0], days.at(-1)) }
const inWeek = (a, b) => (a + 6) % 7 - (b + 6) % 7
/** «El jueves y el viernes». */
const daysNamed = days => { const text = listed([...new Set(days)].sort(inWeek).map(day => `el ${DAY_NAMES[day]}`)); return text && text[0].toUpperCase() + text.slice(1) }
const spoken = lead => lead === 1440 ? 'un día' : lead === 60 ? 'una hora' : lead % 60 === 0 ? `${lead / 60} horas` : lead > 60 ? `${Math.floor(lead / 60)} h ${lead % 60} min` : `${lead} minutos`
const toldName = called => called ? `Les puse «${called.text}»${called.isFirst ? ' adelante' : ''}.` : null
const toldNotices = notices => notices ? `Te aviso ${listed(notices.map(spoken))} antes de cada uno.` : null
/** «: 12 de «Tienda» y 6 de «Bodega»». */
function counted(items, key) {
  const groups = [...new Set(items.map(item => item[key]))].map(name => ({ name, times: items.filter(item => item[key] === name).length })).sort((a, b) => b.times - a.times)
  return groups.length > 1 && groups.length <= 4 ? `: ${listed(groups.map(({ name, times }) => `${times} de ${key === 'who' ? name : `«${name}»`}`))}` : ''
}

const answer = (requestId, fields) => ({ actions: [], proposed_actions: [], mode: 'chat_only', shouldAskUser: false, confidence: 0.9, requestId, smart_actions_blocked: false, smart_actions_message: null,
  follow_up_question: null, execution_pending: false, validation: { ok: true, issues: [] }, _dropped: [], ...fields })
const proposal = (requestId, actions, text, open) => answer(requestId, { reply: 'Revisa estos cambios antes de aplicarlos.', mode: 'proposal', proposed_actions: requestId ? actions.map((action, index) => ({ ...action, actionId: `${requestId}:${index}` })) : actions, execution_pending: true,
  follow_up_question: text, ...(open ? { replacesProposalId: open } : {}) })

/** La última foto de la conversación, si es de hoy: «los de Leo también» habla de ella. */
export function talkedPhoto(history = [], now = null) {
  const item = (history || []).slice(-8).findLast(one => one?.role === 'user' && isPhoto(one.content))
  return item && !(now && item.at && now - item.at > 864e5) ? item.content : null
}
const parts = content => { const [note, ...rest] = String(content).split(PHOTO_MARK); return { note: note.trim(), photo: rest.join(PHOTO_MARK) } }

/** «Quita los de la bodega», «sin los sábados», «avísame una hora antes», con los turnos en pantalla: se ajustan esos mismos. */
function adjusted(sent, { groups, notices, whom, out, called }, today, requestId) {
  const drafts = groups.length || notices || called || out.length || whom.length ? partActions(sent, today) : null
  // Los que se repiten: «sin los sábados» le saca ese día a la regla. Una fecha suelta la mira la IA.
  const daysOf = ({ event, recurrence: rule }) => ({ weekly: rule?.weekdays || [weekday(event.date)], weekdays: [1, 2, 3, 4, 5], daily: [0, 1, 2, 3, 4, 5, 6] })[rule?.pattern]
  const isWeekly = !!drafts?.length && drafts.every(action => action?.type === 'add_recurring_event' && daysOf(action))
  if (!drafts?.length || !isWeekly && !drafts.every(action => action?.type === 'add_event') || isWeekly && groups.some(group => group.days.length || group.spans.length || group.dates.length || group.weeks.length)) return null
  const on = (day, from) => addCivilDays(from, (day - weekday(from) + 7) % 7), each = isWeekly ? drafts.flatMap(action => daysOf(action).map(day => ({ ...action, of: action, event: { ...action.event, date: on(day, action.event.date) } }))) : drafts
  // «Solo los de Ana», «quita los de Leo», cuando hay de los dos: el nombre está en el título.
  const isOf = (title, names) => names.some(name => plain(title).endsWith(`(${plain(name)})`)), cuts = groups.length || out.length || whom.length
  const left = each.filter(({ event }) => passes({ title: event.title, date: event.date, from: minutes(event.time) }, groups, today) && !isOf(event.title, out) && (!whom.length || isOf(event.title, whom) || !/\)$/.test(event.title)))
  if (!left.length || cuts && left.length === each.length) return null
  const events = left.map(action => action.event), cycle = isWeekly && drafts[0].recurrence.interval || 1, when = isWeekly ? cycle > 1 ? ` cada ${cycle} semanas` : ' por semana' : `, ${spanned(events)}`
  const text = `${events.length === 1 ? 'Queda 1 turno' : `Quedan ${events.length} turnos`}${when}${counted(events, 'title')}.`
  const kept = !isWeekly ? left : drafts.flatMap(action => {
    const dates = left.filter(item => item.of === action).map(item => item.event.date).sort()
    return dates.length === daysOf(action).length ? [action] : dates.length ? [{ ...action, event: { ...action.event, date: dates[0] }, recurrence: { ...action.recurrence, pattern: 'weekly', ...onDays(dates.map(weekday).sort((x, y) => x - y)), startDate: dates[0] } }] : []
  })
  return proposal(requestId, notices || called ? kept.map(action => ({ ...action, event: { ...action.event, ...(called ? calledAs(called, action.event.title) : {}), ...(notices ? { reminderOffsets: notices } : {}) } })) : kept, [cuts ? text : null, toldName(called), toldNotices(notices)].filter(Boolean).join(' '), sent.pendingReview.id)
}

/** Los turnos de esa persona, listos para revisar, o la pregunta que falta. Null si no es eso: lo lee la IA. */
export function shiftPlan(sent, requestId = null) {
  const isNew = isPhoto(sent?.message), message = String(sent?.message || ''), content = isNew ? message : message.length <= 200 ? talkedPhoto(sent?.history, sent?.clientNow) : null
  if (!content) return null
  const context = buildDateContext(sent.clientNow, sent.clientTimezone), today = context.todayISO, { note: written, photo } = parts(content), history = sent.history || []
  let tables = tablesIn(photo, today)
  // Sin fechas en la foto, la semana la dice la persona: al pedirlo o cuando Focus se la pregunta.
  const isLoose = isLooseTable(tables)
  if (!tables.length || !isLoose && !tables.every(table => table.isDated) || !ROTA.test(plain(content))) return null
  const told = history.filter(item => item?.role === 'assistant').map(item => String(item.content || '')), last = told.at(-1) || '', answers = !isNew && whose.test(last)
  const weekless = isNew || !isLoose ? null : last.match(WEEKLESS)?.[1], week = isLoose ? weeksSaid(tables, { photo, note: written, message: isNew ? null : message, history, today, weekless }) : null
  if (weekless && !week.isAnswer) return null
  if (week) tables = week.tables
  const note = week ? week.note : written, isEvery = !!week?.isEvery
  // «De 9 a 15», cuando la tabla no traía la hora.
  const hourless = isNew ? null : last.match(HOURLESS)?.[1], said = hourless ? hoursIn(message) : []
  if (hourless && (said.length !== 1 || said[0].to === null || wordsIn(message).length > 12)) return null
  // «Aplícalos y pídeme los que faltan» → «los que faltan»: los mismos nombres, sin los que ya están en la agenda.
  const before = !isNew && REST.test(plain(message)) ? told.slice(-4).findLast(text => /pídeme los que faltan/.test(text))?.match(/turnos? de (.+?)(?: en «[^»]+»)?, (?:el|del) \d/)?.[1] : null
  const rest = (!isNew && week ? week.rest : message).replace(/^\s*(?:no|nop|perd[oó]n|mejor|ya|ok|s[ií]|dale)\s*(?:[,.:;]+\s*|(?=l[oa]s? de\b))/iu, '')
  // «Mejor la próxima», con los de Ana recién propuestos: los mismos, en otra semana.
  const again = !isNew && !weekless && week?.isAnswer && !peopleIn(tables).some(name => saysName(name, wordsIn(message)).length) ? last.match(OF)?.[1] : null
  const own = isNew ? note : before || hourless || weekless ? `agrega los de ${before || hourless || weekless}` : again ? `agrega los de ${again}, ${rest}` : rest, asked = wanted(own, tables)
  if (!asked) return null
  // Lo que está en pantalla, ¿salió de esta tabla?
  const open = sent.pendingReview || null, isMore = /\b(?:tambien|ademas|sum\w*|falt\w*)\b|^\W*y\b/.test(plain(message)), heads = [...new Set(tables.flatMap(table => table.columns || []))].map(plain), isOurs = !!open && open.actionLabels.every(label => /^Crear: /.test(label) && (/^Crear: Turno\b/.test(label) || heads.some(head => plain(label).includes(head))))
  const shownFor = isOurs ? open.actionLabels.join(' ') : ''
  if (!isNew && !again && isOurs && !asked.whom.some(who => !last.includes(who) && !shownFor.includes(who))) { const change = adjusted(sent, asked, today, requestId); if (change) return change }
  // «Ana», a secas, es la respuesta cuando Focus acaba de preguntar algo; si no, hace falta que pida agregarlo.
  if (!isNew && !answers && !(asked.whom.length && (asked.asks || /\?\s*$/.test(last) || /\b(?:l[oa]s?|cosas|turnos|horarios?) de\b/.test(plain(own))))) return null
  // Lo que ya había pedido cuando Focus le preguntó algo: «los de la bodega» → «Ana, sin los sábados» → «la próxima».
  const atFirst = answers || weekless || hourless || again ? wanted(note, tables) : null, then = weekless || hourless || again ? wanted(repliedTo(whose, history), tables) : null
  if (answers && !atFirst) return null
  const first = atFirst || then ? { groups: then?.groups.length ? then.groups : atFirst?.groups, months: then?.months.length ? then.months : atFirst?.months, notices: then?.notices || atFirst?.notices, called: then?.called || atFirst?.called, isMine: atFirst?.isMine } : null
  const people = peopleIn(tables), line = (sent.userMemories || []).find(text => /^(?:nombre|apodo|mi_nombre)\s*:/.test(plain(text))) || '', me = String(sent.name || line.slice(line.indexOf(':') + 1)).trim()
  const isMine = asked.isMine || !!first?.isMine, self = me ? people.find(name => sameOne(name, me)) : null
  // «Agrega todo menos lo de Leo»: los demás.
  const others = asked.out.length && !asked.whom.length && asked.rest.length <= 4 ? asked.rest : []
  const whom = asked.whom.length ? asked.whom : isMine ? [self].filter(Boolean) : people.length === 1 ? people : others
  if (!whom.length) {
    if (people.length < 2 || people.length > 12 || !arePeople(tables, people)) return null
    const few = people.length <= 8 ? listed(people, 'o') : null
    const reply = isMine ? few ? `¿Cuál eres tú en la tabla: ${few}?` : '¿Cuál eres tú en la tabla? Dime el nombre tal como sale.' : few ? `¿De quién agendo los turnos: ${few}?` : '¿De quién agendo los turnos? Dime el nombre tal como sale en la tabla.'
    // Ya se lo preguntó y contestó otra cosa: no se repite lo mismo.
    return answers && last.includes(reply) ? null : answer(requestId, { mode: 'clarification', shouldAskUser: true, reply })
  }
  if (isLoose && !tables.every(table => table.isDated)) {
    const { weeks, starts: mondays } = tables[0], open = mondays.filter(day => addCivilDays(day, 7 * weeks - 1) >= today).slice(0, 4), names = listed(whom)
    if (open.length === 1) tables = datedFrom(tables, open)
    else {
      const from = open.map((day, index) => `el lunes ${Number(day.slice(8))}${open[index + 1]?.slice(0, 7) === day.slice(0, 7) ? '' : ` de ${MONTHS[Number(day.slice(5, 7)) - 1]}`}`)
      const reply = weeks > 1 ? `La foto trae ${weeks} semanas y no dice sus fechas.${isEvery ? ` Los repito cada ${weeks} semanas.` : ''} ¿Desde cuándo agendo los turnos de ${names}: ${open.length ? listed(from, 'o') : 'esta semana o la próxima'}?`
        : `La foto no dice de qué semana es. ¿En qué semana agendo los turnos de ${names}: esta, la próxima o todas?`
      return last.includes(reply) ? null : answer(requestId, { mode: 'clarification', shouldAskUser: true, reply })
    }
  }
  const groups = asked.groups.length ? asked.groups : first?.groups || [], months = asked.months.length ? asked.months : first?.months || [], notices = asked.notices || first?.notices || null, called = asked.called || first?.called || null, names = listed(whom)
  const found = whom.map(who => { const read = shiftsFor(tables, who); return { who, ...read, ...(hourless ? { shifts: read.noHour.filter(item => !item.isClosed && !item.isUnread).map(item => ({ ...item, from: said[0].from, to: said[0].to })), noHour: [] } : {}) } }), all = found.flatMap(({ who, shifts }) => shifts.map(shift => ({ ...shift, who }))).sort((a, b) => a.date.localeCompare(b.date) || a.from - b.from)
  const asks = all.filter(shift => (!months.length || months.includes(Number(shift.date.slice(5, 7)))) && passes(shift, groups, today)), now = minutes(context.currentTime24)
  const ahead = asks.filter(({ date, from, to }) => date > today || date === today && (to === null ? from : to <= from ? 1440 : to) > now)
  // Si no es quien usa Focus, son varias personas o ya hay turnos de otra de la misma tabla, el nombre dice de quién es cada uno.
  const isAnother = told.some(text => people.some(name => !whom.some(who => sameOne(name, who)) && new RegExp(`\\bturnos? de ${plain(name).replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\b`).test(plain(text))))
  const named = whom.length > 1 || isAnother || !!me && !sameOne(whom[0], me), events = sent.events || []
  const saved = shift => events.some(event => event?.date === shift.date && minutes(event.time) === shift.from && (plain(event.title).includes(plain(shift.title)) || called && plain(event.title).includes(plain(called.text))) && (whom.length < 2 || plain(event.title).includes(plain(shift.who))))
  const left = found.flatMap(item => item.noHour).filter(item => passes(item, groups, today)), outside = left.filter(item => !item.isUnread).map(item => weekday(item.date))
  const isOut = outside.length && new Set(outside).size < 4 ? `${daysNamed(outside)} ${new Set(outside).size > 1 ? 'no traen hora y quedaron' : 'no trae hora y quedó'} fuera.` : null
  // «No, los de Leo», con los de Ana en pantalla: los cambia. «También los de Leo» los suma, sin repetir los que ya están ahí.
  const replaces = !isNew && isOurs && !isMore ? open.id : null, isShown = shift => !isNew && isOurs && isMore && open.actionLabels.some(label => {
    if (!plain(label).startsWith(plain(`Crear: ${eventOf(shift, { called, named }).title} · `)) || !label.includes(` · ${twelve(shift.from)}`)) return false
    const [, rule, since] = label.match(/ · ([^·]+) · desde (\d{4}-\d{2}-\d{2})$/) || []
    return rule ? shift.date >= since && !!weekdaysOf(rule)?.includes(weekday(shift.date)) : label.includes(` · ${shift.date} · `)
  })
  if (isEvery && asks.length) {
    // «Todas»: una repetición por cada hora, desde la primera vez que falta. Dos semanas que se alternan se repiten cada dos.
    const cycle = 7 * tables[0].weeks, next = shift => { let date = shift.date; while (date < today || date === today && shift.from <= now) date = addCivilDays(date, cycle); return { ...shift, date } }, series = new Map()
    for (const shift of asks) { const key = [shift.who, shift.title, shift.from, shift.to, cycle > 7 ? mondayOf(shift.date) : '', sent.repeats ? '' : shift.date].join('|'), one = next(shift); if (!saved(one)) series.set(key, [...series.get(key) || [], one]) }
    const actions = [...series.values()].map(list => list.sort((a, b) => a.date.localeCompare(b.date))).sort((a, b) => a[0].date.localeCompare(b[0].date) || a[0].from - b[0].from).map(list => ({ type: 'add_recurring_event', event: eventOf(list[0], { called, named, notices }),
      recurrence: { pattern: 'weekly', ...(sent.repeats ? onDays([...new Set(list.map(item => weekday(item.date)))].sort((a, b) => a - b)) : { weekday: weekday(list[0].date), count: Math.ceil(12 / (cycle / 7)) }), ...(cycle > 7 ? { interval: cycle / 7 } : {}), startDate: list[0].date } }))
    const unread = [...new Set(left.filter(item => item.isUnread).map(item => weekday(item.date)))]
    if (!actions.length) return answer(requestId, { reply: `Los turnos de ${names} que salen en la foto ya están en tu agenda.` })
    return proposal(requestId, actions.slice(0, NOVA_MAX_ACTIONS), [`Encontré ${asks.length} ${asks.length === 1 ? 'turno' : 'turnos'} de ${names} ${cycle > 7 ? `en ${cycle / 7} semanas` : 'por semana'}${counted(asks, whom.length > 1 ? 'who' : 'title')}. ${sent.repeats ? `Se repiten ${cycle > 7 ? `cada ${cycle / 7} semanas` : 'todas las semanas'}` : 'Van por tres meses'}, desde el ${dayOf(actions[0].event.date)}.`,
      toldName(called), toldNotices(notices), isOut, unread.length ? `No alcancé a leer ${listed(unread.map(day => `el ${DAY_NAMES[day]}`))}: ${unread.length > 1 ? 'compáralos' : 'compáralo'} con la foto.` : null].filter(Boolean).join(' '), replaces)
  }
  if (ahead.length && ahead.every(isShown)) return answer(requestId, { reply: `Los turnos de ${names} que salen en la foto ya están en la propuesta.` })
  const fresh = ahead.filter(shift => !saved(shift) && !isShown(shift)), kept = ahead.filter(saved).length, shownToo = ahead.length - fresh.length - kept, bare = all.length ? [] : found.flatMap(item => item.noHour).filter(item => !item.isClosed && !item.isUnread && item.date >= today && (!months.length || months.includes(Number(item.date.slice(5, 7)))) && passes(item, groups, today))
  // «Día» y «Noche» sin explicar no son la misma hora: con una sola respuesta no alcanza.
  if (new Set(bare.map(item => item.title)).size > 1) return null
  if (bare.length) { const days = new Set(bare.map(item => item.date)).size; return answer(requestId, { mode: 'clarification', shouldAskUser: true, reply: `${names} ${whom.length > 1 ? 'aparecen' : 'aparece'} ${days === 1 ? '1 día' : `${days} días`}, ${spanned(bare.sort((a, b) => a.date.localeCompare(b.date)))}, pero la foto no dice la hora. ¿De qué hora a qué hora ${whom.length > 1 ? 'son sus turnos' : days === 1 ? 'es su turno' : 'son sus turnos'}?` }) }
  if (!fresh.length) return asks.length || !groups.length ? answer(requestId, { reply: ahead.length ? `Los turnos de ${names} que salen en la foto ya están en tu agenda.` : asks.length ? `Los turnos de ${names} que salen en la foto ya pasaron.` : `En la foto no encontré turnos con hora para ${names}. ¿Busco los de otra persona?` }) : null
  const shown = fresh.slice(0, NOVA_MAX_ACTIONS), actions = shown.map(shift => ({ type: 'add_event', event: eventOf(shift, { called, named, notices }) }))
  const clash = clashNote(actions, events, context), unread = [...new Set(left.filter(item => item.isUnread && item.date >= today).map(item => item.date))], starred = fresh.filter(shift => shift.isStarred).map(shift => weekday(shift.date))
  const only = groups.some(group => !group.drop && group.words.length) && new Set(fresh.map(shift => shift.title)).size === 1 ? ` en «${fresh[0].title}»` : ''
  const text = [`Encontré ${fresh.length} ${fresh.length === 1 ? 'turno' : 'turnos'} de ${names}${only}, ${spanned(fresh)}${counted(fresh, whom.length > 1 ? 'who' : 'title')}.`,
    fresh.length > shown.length ? `Aquí van los primeros ${shown.length}: aplícalos y pídeme los que faltan.` : null, toldName(called), toldNotices(notices),
    isOut,
    unread.length ? unread.length > 3 ? `Hay ${unread.length} días que no alcancé a leer: compáralos con la foto.` : `No alcancé a leer ${listed(unread.map(date => `el ${DAY_NAMES[weekday(date)]} ${Number(date.slice(8))}`))}: ${unread.length > 1 ? 'compáralos' : 'compáralo'} con la foto.` : null,
    starred.length ? `${daysNamed(starred)} ${new Set(starred).size > 1 ? 'traen' : 'trae'} un asterisco: mira la nota de la foto.` : null,
    kept ? `${kept === 1 ? 'Otro ya estaba' : `Otros ${kept} ya estaban`} en tu agenda.` : null, shownToo > 0 ? `${shownToo === 1 ? 'Otro ya estaba' : `Otros ${shownToo} ya estaban`} en la propuesta.` : null,
    clash ? `${clash} Revísalo antes de aplicar.` : null].filter(Boolean).join(' ')
  return proposal(requestId, actions, text, replaces)
}

/** Las tablas de turnos de las que se habla, y quiénes nombra. */
function rosterOf(message, history, todayISO, now) {
  const isNew = isPhoto(message), content = isNew ? message : talkedPhoto(history, now), { note, photo } = content ? parts(content) : {}, read = content && todayISO ? tablesIn(photo, todayISO) : [], isRota = !!content && ROTA.test(plain(content))
  const week = isRota && isLooseTable(read) && arePeople(read, peopleIn(read)) ? weeksSaid(read, { photo, note, message: isNew ? null : message, history: history || [], today: todayISO }) : null, tables = week?.tables || read
  if (!tables.length || !week && !tables.every(table => table.isDated)) return null
  const people = isRota ? peopleIn(tables) : [], words = wordsIn(isNew ? note : message)
  return { tables, people, named: people.filter(name => saysName(name, words).length), isLoose: !tables.every(table => table.isDated), isEvery: !!week?.isEvery }
}
/**
 * Lo que la IA sacó de la foto, revisado contra la tabla: ni los de otra persona, ni el lugar de la columna de al lado. Medido con la IA
 * real: a veces agendaba el mismo turno en los dos lugares, y decía una cantidad que no era.
 */
export function rosterOnly(plan, { message, history, clientNow } = {}, { todayISO } = {}) {
  const roster = Array.isArray(plan?.actions) && plan.actions.some(action => action?.type === 'create_event') ? rosterOf(message, history, todayISO, clientNow) : null
  if (!roster?.named.length || roster.isLoose || roster.isEvery) return plan
  const { tables, people, named } = roster, heads = [...new Set(tables.flatMap(table => table.columns || []))].map(wordsIn).filter(words => words.length), at = ({ date, from }) => `${date} ${clock(from)}`
  const mine = named.flatMap(name => shiftsFor(tables, name).shifts).filter(shift => shift.date >= todayISO), theirs = new Set(people.filter(name => !named.includes(name)).flatMap(name => shiftsFor(tables, name).shifts).map(at)), seen = new Set()
  const actions = plan.actions.filter(action => {
    if (action?.type !== 'create_event' || !action.dateISO || !action.time) return true
    const key = `${action.dateISO} ${action.time}`, own = mine.filter(shift => at(shift) === key), words = wordsIn(action.title), places = heads.filter(head => head.every(word => words.includes(word))), twin = `${key} ${words.join(' ')}`
    if (seen.has(twin) || !own.length && theirs.has(key) || own.length && places.length && !places.some(place => own.some(shift => place.every(word => wordsIn(`${shift.title} ${shift.column}`).includes(word))))) return false
    seen.add(twin)
    return true
  })
  const count = actions.filter(action => action?.type === 'create_event').length, total = new Set(mine.map(shift => `${at(shift)} ${shift.title}`)).size, said = String(plan.userConfirmationText || '')
  const text = said.replace(/\b\d{1,3}(?=\s+(?:turnos?|actividad(?:es)?|eventos?|horarios?)\b)/, number => Number(number) === total || Number(number) === count ? number : `${count}`)
  return { ...plan, actions, userConfirmationText: count < total && plan.mode !== 'clarification' ? `${text} Van ${count} de los ${total} que tiene ${listed(named)} en la foto.`.trim() : text }
}
const clock = at => `${String(Math.floor(at / 60)).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}`
/**
 * Los turnos de la foto para la IA, ya contados por persona y con sus fechas. Medido con la IA real: leyendo la tabla por su cuenta
 * acertaba los días y las horas, pero dejaba fuera una de las dos columnas.
 */
export function shiftNote(message, history, { todayISO } = {}, now = null) {
  const roster = rosterOf(message, history, todayISO, now)
  if (!roster) return ''
  if (roster.isLoose) return ` TABLA DE TURNOS SIN FECHAS: la foto trae ${roster.tables[0].weeks > 1 ? `${roster.tables[0].weeks} semanas seguidas y no dice cuáles son` : 'una semana y no dice cuál es'}. No la adivines ni la repitas cada semana por tu cuenta: si la persona no lo dijo, pregúntaselo (mode=clarification) y nombra de quién son los turnos.`
  if (roster.isEvery) return ''
  const { tables, people, named } = roster, ahead = dates => dates.filter(date => date >= todayISO), whom = named.length ? named : arePeople(tables, people) ? people : []
  const lists = whom.map(who => {
    const shifts = shiftsFor(tables, who).shifts.filter(shift => shift.date >= todayISO), groups = new Map()
    for (const { title, date, from, to } of shifts) { const key = `${title}, ${clock(from)}${to === null ? '' : ` a ${clock(to)}`}`; groups.set(key, [...groups.get(key) || [], date]) }
    return shifts.length ? `${who} tiene ${shifts.length}: ${[...groups].map(([key, dates]) => `${key}: ${dates.join(', ')}`).join('; ')}` : ''
  }).filter(Boolean)
  const text = lists.join('. ')
  if (text && text.length <= 4000) return ` TURNOS DE LA FOTO, ya contados y con todas sus fechas: ${text}. Son todos los que hay y valen solo para esas fechas: no se repiten cada semana. Si pide agendar los de alguien, un create_event por cada fecha de esa persona, sin saltarse ninguna ni ningún lugar, con title=el lugar salvo que pida otro nombre. Si no dice de quién, pregúntaselo (mode=clarification).`
  const rows = tables.flatMap(({ columns, rows: all, isMonth }) => isMonth ? [] : all.filter(row => ahead(row.dates).length).map(row => `${DAY_NAMES[row.day]} ${ahead(row.dates).join(', ')}: ${row.cells.map((cell, index) => columns?.length === row.cells.length ? `${columns[index]}=${cell}` : cell).join(' | ')}`))
  return rows.length && rows.length <= 40 ? ` TABLA DE LA FOTO, con las fechas de cada fila: ${rows.join('; ')}. Vale solo para esas fechas: no se repite cada semana.` : ''
}
