// «Quiero una rutina para enero: despertarme a las 7 de lunes a viernes, inglés martes y jueves a las 6 y guitarra día por medio». La IA
// escribía la primera semana y contaba que se repetía: al aplicarla quedaban fechas sueltas. Aquí se junta lo que fue diciendo de cada
// cosa (sus días, su hora, desde cuándo y hasta cuándo) y cada una queda como una sola que se repite.
import { addCivilDays } from './dateContext.js'
import { clockMentions, clockRanges, explicitClockEvidence } from './novaCaptureEvidence.js'
import { draftsFromLabels } from './novaPendingReview.js'
import { startsOver } from './partOfReview.js'
import { asksDay, daysNamed } from './dayAsked.js'
import { dayWords } from './pointedAt.js'
import { daysCited, daysPointed, endSaid, exceptions, movedDay, onDays, repeatSaid, saidRule, spanDays, startAt, startSaid, weekdayOf, wire, withoutDays } from './repeats.js'
import { rangeSaid } from './dateRange.js'

// «Me despierto», «juego», «me acuesto», «almuerzo»: la misma palabra que «Despertar», «Jugar», «Acostarme» y «Almorzar».
const STEMS = [[/despiert/g, 'despert'], [/\bacuest/g, 'acost'], [/\bjueg/g, 'jug'], [/\balmuerz/g, 'almorz'], [/\bduerm/g, 'dorm'], [/\b(?:lee|leo|leyendo|lectura)\b/g, 'leer'], [/\blevanto\b/g, 'levantar'], [/\briegu?/g, 'reg']]
const bare = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const norm = text => STEMS.reduce((value, [from, to]) => value.replace(from, to), bare(text)).replace(/\s+/g, ' ').trim()
const minutesOf = time => { const match = String(time || '').match(/^(\d{1,2}):(\d{2})/); return match ? Number(match[1]) * 60 + Number(match[2]) : null }
const clock = minutes => `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
const twelve = minutes => `${Math.floor(minutes / 60) % 12 || 12}:${String(minutes % 60).padStart(2, '0')} ${minutes >= 720 ? 'PM' : 'AM'}`

const CUE = /\b(?:rutinas?|habitos?|horario (?:fijo|semanal|para la semana)|semana tipo|propositos?)\b(?! (?:de|para|pa|del) (?:hoy|manana|este|esta|el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))\b)/
/** Ya quedó en la agenda: lo que venga después son cambios a lo guardado. */
const SAVED = /^(?:listo[.,]|actualice |te deje )/
/** «La rutina», después de guardarla, es esa; «otra rutina» o «una rutina para las mañanas», una nueva. */
const ANOTHER = /\b(?:una?|otr[oa]s?|nuev[oa]s?) (?:nuev[oa]s? )?(?:rutinas?|habitos?|horario|semana tipo|propositos?)\b|\b(?:rutinas?|habitos?|horario) nuev[oa]s?\b/
/** Lo que ha dicho de la rutina que está armando, en orden, o `null` si no arma ninguna o si ya la guardó. */
export function routineThread(message, history = []) {
  const said = history.slice(-14), last = said.findLastIndex(item => item?.role === 'assistant' && SAVED.test(norm(item.content)))
  const own = [...said.slice(last + 1).filter(item => item?.role === 'user').map(item => String(item.content || '')), String(message || '')]
  const first = own.findIndex(text => CUE.test(norm(text)) && (last < 0 || ANOTHER.test(norm(text))))
  return first < 0 || own.join(' ').length > 6000 ? null : own.slice(first)
}

// ---- Leer la frase por partes

const GENERIC = /\b(?:antes|despues|dormir|noches?|mananas?|tardes?|minutos?|horas?|veces|semanas?|clases?|practicar?|sesion(?:es)?|rutinas?|hacer|salir|rato|tiempo|cada|todos|todas|dias?)\b/g
// «El riego» es «Regar el jardín» y «la caminata», «Salir a caminar»: de un verbo vale la raíz, y si es corta, solo conjugada.
const ENDS = '(?:arl[oa]s?|ar|er|ir|o|a|as|an|amos|emos|imos|e|es|en|ue|ues|uen|ado|ada|ido|ando|iendo|uel[oa]s?|al[oa]s?)\\b'
const rootOf = word => { const stem = word.match(/^([a-z]{3,})(?:ar|er|ir)(?:me|se|te|nos|l[oa]s?)?$/)?.[1]; return !stem ? word.slice(0, 6) : stem.length > 3 ? stem.slice(0, 6) : `${stem === 'reg' ? 'reg(?!alos?\\b)' : stem}${ENDS}` }
const rootsOf = title => { const words = text => [...new Set((text.match(/[a-z0-9]{4,}/g) || []).map(rootOf))], own = words(norm(title).replace(GENERIC, ' ')); return own.length ? own : words(norm(title)) }
const keyOf = title => rootsOf(title).join(' ')
const titlesOf = names => [...new Set(names.filter(Boolean))].map(title => ({ title, roots: rootsOf(title) })).filter(({ roots }) => roots.length)
const sentences = text => norm(text).split(/(?<!\d)[.;!?:]+|[.;!?:]+(?!\d)|\n+/).map(part => part.trim()).filter(Boolean)
const day = '(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)', DAYS = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const MONTHS = 'enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre'
const DAILY = /\b(?:antes de (?:dormir|acostarme|irme a (?:dormir|la cama))|al (?:despertar|levantarme|acostarme|final del dia|desayuno|almuerzo|desayunar|almorzar)|en ayunas|(?:en|por) las (?:mananas|tardes|noches)|despues de (?:desayunar|almorzar|comer|cenar|desayuno|almuerzo)|con (?:el|cada) (?:desayuno|almuerzo))\b/
/** «Tomar vitaminas con el desayuno», entre otros hábitos, es de todos los días; «llamar a Ana después de almorzar», no. */
const HABITUAL = /\b(?:con (?:el|cada)|al) (?:desayuno|almuerzo)\b|\ben ayunas\b|\bantes de (?:dormir|acostarme)\b|\bal (?:despertar|acostarme)\b|\b(?:en|por) las (?:mananas|tardes|noches)\b/
const TIMES = /\b(?:\d|una?|dos|tres|cuatro|cinco|seis)(?: o (?:\d|dos|tres|cuatro|cinco|seis))? ve(?:z|ces) (?:por|a la|cada|en la) semana\b/
const HEDGES = /\b(?:puedo|podria|no puedo|tengo libres?|me quedan? libres?|disponib\w*|me acomoda|me sirven?|ocupad[oa]s?|trabajo)\b/
// «Que no choque con inglés», «sin chocar con el martes»: dice con qué no debe toparse, y no cuándo es. «Que no caiga martes ni jueves» sí.
const CLASH = new RegExp(`\\b(?:sin(?: que)?|para que no|pa que no|que no|no) (?:me |se |le |la |lo )*(?:choc|choqu|cruc|cruz|coincid|(?:cai|caig|top)(?![a-z]* (?:en |el |los |dias? )*${day}\\b)|junt|pis|qued\\w* (?:en )?(?:el|los) (?:mismos? )?dias?)[a-z]*\\b.*$`)
const STARTER = /\b(?:part|empe[zc]|empie[zc]|comen[zc]|comien[zc]|arran[cq])[a-z]*\b/
// «…a las 7, partiendo el lunes 4» sigue hablando de lo mismo; «que parta el lunes 4» es de toda la rutina.
const WHILE = /\b(?:part|empez|comenz|arranc)[a-z]*ndo\b/
const WHOLE = /\b(?:rutinas?|tod[oa]s? (?:eso|esto|esas?|esos|estas?|estos|lo)|todo|horario|habitos?|plan)\b/
// Palabras que dicen cuándo, cuánto o cómo, y no qué: «jueves a las 6», «unos 40 min», «solo por enero no más».
const WHEN = new RegExp(`\\b(?:${day}|${MONTHS}|manana|mananas|tarde|tardes|noche|noches|medio|media|cuarto|minutos?|horas?|cada|todos?|todas?|semanas?|mejor|tipo|como|unos|unas|para|desde|hasta|durante|parte|partir|partiendo|parta|partan|parto|empez\\w*|empiez\\w*|empiec\\w*|comenz\\w*|comienz\\w*|comienc\\w*|solo|solamente|nomas|tambien|ademas|despues|antes|dormir|veces|proxim[oa]|punto|menos|excepto|salvo|nunca|feriados?|sean?|seria|siempre|entonces|igual|misma?|mismo|porfa|favor|gracias|dura\\w*|temprano|despertar|quedan?|quede|queden|dejal[oa]s?|dejel[oa]s?|esa|esos|esas|este|esta|estos|uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|quince|veinte|treinta|cuarenta|cincuenta|ojala|puede|puedes|poco|bien|nada|quiero|gustaria|pero|porque|atardecer|amanecer|mediodia|dias|desayuno|almuerzo|cena|resto|noma|porfi|porfis|bueno|listo|lista|claro|cachai|sipo|yapo|dale|okey|perfecto|bacan|genial|exacto|cierto)\\b`, 'g')
const emptyOf = text => !/[a-z]{4,}/.test(text.replace(WHEN, ' ').replace(/\d+/g, ' '))
const usable = end => !!end && !end.unclear && !end.forever
/** «Que pilates termine en marzo» es «hasta marzo». */
/** «Yoga todos los días del 4 al 15»: parte el 4 y termina el 15. */
const spanIn = (text, today) => { const found = rangeSaid(text, today); return found && !found.habit ? found : null }
const lastDay = (text, from, today) => endSaid(norm(text).replace(/\b(?:que )?(?:termin(?!al(?:es)?\b)|acab)\w* (?=(?:el|en|a) )/g, 'hasta ').replace(/\bhasta en /g, 'hasta '), from, today)
/** Las horas en que empieza, sin decir si es de día o de noche: «de 8 a 3 y media» empieza a las 8. */
const NUMBERED = /\d|\b(?:una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|mediodia|medianoche)\b/
const startsAt = value => { const text = value.replace(/\b(?:no|en vez de|en lugar de) a las? [\w:]+(?: y (?:media|cuarto))?/g, ' '); if (!NUMBERED.test(text)) return []; const ranges = clockRanges(text), ends = ranges.map(range => range.to % 720); return [...new Set([...ranges.map(range => range.from % 720), ...clockMentions(text).map(minute => minute % 720).filter(minute => !ends.includes(minute))])] }

/** Cuándo dice un trozo que es: `rule` si lo dice claro, `lone` si nombra un solo día, `out` los días que no. */
const TAKES_OFF = '(?<!\\bno (?:me |te |se |nos |l[oa]s? )*)\\b(?:(?:quit|sac(?!o\\b)|elimin|borr|cancel|suspend|suspenc|anul|descart|olvid|paus|congel)[a-z]*|dej(?:a|e|es|en|ar|emos) de)\\b'
const REMOVES_ON = new RegExp(`${TAKES_OFF}[^,;]*?\\b(?:los (?:dias )?((?:${day}|fines de semana)(?:(?: y| e| ni|,)(?: los| de los)? ${day})*)|de (${day}) a (${day})\\b(?! \\d))`)
/** «Pausa el yoga de los lunes» descansa, y falta hasta cuándo: lo pregunta `ruleChange`. */
const RESTS = /\b(?:paus|congel|suspend)[a-z]*\b/
const daysNamedIn = text => [...new Set([...text.matchAll(new RegExp(day, 'g'))].map(match => DAYS.indexOf(match[0].replace(/^(sabado|domingo)s$/, '$1'))).concat(/fines de semana/.test(text) ? [0, 6] : []))]
/** «Desde el lunes 4», «hasta el viernes 29»: cuándo parte o termina, y no qué días es. */
const SINCE = new RegExp(`\\b(?:part\\w*|desde|empez\\w*|empiez\\w*|empiec\\w*|comenz\\w*|comienz\\w*|comienc\\w*|arranc\\w*|arranqu\\w*|a partir|hasta) (?:de |del )?(?:el |este |proximo )*${day}(?: \\d{1,2})?`, 'g')
const TIMELY = /\b(?:dias?|lunes|martes|miercoles|jueves|viernes|sabados?|domingos?|findes?|fin(?:es)? de|semanas?|semanal|mes(?:es)?|mensual|anos?|anual|cada|tod[oa]s?|siempre|diari|quincen|noches?|mananas?|tardes?|desayun|almuerz|almorz|almuerzo|comer|cen|dormir|despertar|levantar|acostar|ayunas)/
function rhythm(text, date) {
  if (!TIMELY.test(text) || HEDGES.test(text)) return { rule: null, lone: null, out: [] }
  const value = text.replace(CLASH, ' ').replace(SINCE, ' ')
  const drop = value.match(REMOVES_ON)
  // «Cancela el yoga excepto los lunes»: lo que nombra es lo que se queda, y lo cuenta `ruleChange`.
  if (new RegExp(TAKES_OFF).test(value) && /\b(?:menos|excepto|salvo|sin contar)\b/.test(value)) return { rule: null, lone: null, out: [] }
  // «Cancela el yoga de los lunes» dejaba solo los lunes: son los que salen, y no los que quedan.
  if (drop && !/\b(?:solo|solamente|nomas|menos|excepto|salvo)\b/.test(value)) return { rule: null, lone: null, out: RESTS.test(drop[0]) ? [] : drop[1] ? daysNamedIn(drop[1]) : spanDays(drop[0]) }
  const { always: out, sure } = exceptions(value), rule = repeatSaid(value, date, { plain: 'any' })
  if (rule || sure) return { rule: rule || null, lone: null, out: rule ? [] : out }
  const alone = [...value.matchAll(new RegExp(`\\b(${day})\\b(?! (?:\\d|que viene|proximo))`, 'g'))].map(match => DAYS.indexOf(match[1].replace(/^(sabado|domingo)s$/, '$1')))
  // «Déjala lunes nomás», «deja natación lunes a las 5 no más»: ese día y ningún otro. «El lunes yoga a las 7 nomás» habla de la hora.
  const only = '(?:solo|solamente|unicamente|nomas|noma|no mas|nada mas)', bareDay = !new RegExp(`\\b(?:el|este|del|al) (?:proximo )?${day}`).test(value)
  if (alone.length === 1 && (new RegExp(`\\b${only} (?:el |en )?${day}\\b(?! \\d)|\\b${day} ${only}\\b`).test(value) && !new RegExp(`\\b(?:este|del|al) (?:proximo )?${day}`).test(value) || bareDay && new RegExp(`\\b(?:${only}|dej[aeo]\\w*|qued\\w*)\\b`).test(value))) return { rule: { pattern: 'weekly', weekdays: alone }, lone: null, out: [] }
  return { rule: DAILY.test(value) ? { pattern: 'daily', loose: true } : null, lone: alone.length === 1 ? { pattern: 'weekly', weekdays: alone } : null, out: [] }
}
const daysOf = rule => !rule ? null : rule.pattern === 'daily' ? [0, 1, 2, 3, 4, 5, 6] : rule.pattern === 'weekdays' ? [1, 2, 3, 4, 5] : rule.pattern === 'weekly' && !(rule.interval > 1) ? rule.weekdays : null
const ruleOn = days => days.length === 7 ? { pattern: 'daily' } : days.length === 5 && !days.includes(0) && !days.includes(6) ? { pattern: 'weekdays' } : { pattern: 'weekly', weekdays: [...days].sort((a, b) => a - b) }
const equalRules = (a, b) => { if (!a || !b) return false; const [x, y] = [daysOf(a), daysOf(b)]; return x && y ? x.length === y.length && x.every(item => y.includes(item)) : saidRule(wire(a)) === saidRule(wire(b)) }

const namesIn = title => new RegExp(`(?<![a-z0-9])(?:${rootsOf(title).join('|')})[a-z]*`, 'g')
const ORDER = /\b(?:dej\w*|pon\w*|agend\w*|anot\w*|cambi\w*|quiero|agreg\w*|que|qued\w*|pas[ae]\w*|clases?|mis?|de|del|los|las|el|la)\b/g
const firstAt = ({ roots }, text) => Math.min(...roots.map(root => text.search(new RegExp(`(?<![a-z0-9])${root}`))).filter(index => index >= 0))
const hits = ({ roots }, text) => roots.filter(root => new RegExp(`(?<![a-z0-9])${root}`).test(text)).length
/** Para mirar cómo se leyó un mensaje. */
export const readParts = (message, names, date) => { const titles = titlesOf(names); return sentences(message).flatMap(sentence => split(sentence, titles, date)) }
/** «A las 9 y media» es una hora, y no dos cosas. */
const HALF_PAST = /\b(\d{1,2}|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce) y (media|cuarto|pico|(?:cinco|diez|veinte|veinticinco|treinta|\d{2})(?! (?:min|de (?:cada|\w+bre|enero|febrero|marzo|abril|mayo|junio|julio|agosto))))\b/g
/** Una frase por partes, con de quién es cada una: el nombre conocido, `null` si es de otra cosa, o la anterior si solo sigue hablando de ella. */
function split(sentence, titles, date) {
  const parts = sentence.replace(HALF_PAST, '$1_y_$2').split(/(\s*,\s*(?:y |pero |e |tambien )*|\s+(?:y|e|pero|tambien|ademas)\s+)/).map(part => part.replace(/_y_/g, ' y ')), list = []
  // Nadie cuenta una rutina en cientos de trozos.
  if (parts.length > 600) return []
  const fresh = (title, text, begins = {}) => ({ title, text, ...rhythm(text, date), clocks: startsAt(text), start: null, end: null, ...begins })
  for (let index = 0; index < parts.length; index += 2) {
    const text = parts[index], join = parts[index - 1] || '', before = list.at(-1)
    if (!text?.trim()) continue
    // «…, que no choque con inglés»: sigue hablando de la guitarra.
    const about = before?.title && CLASH.test(text) ? text.replace(CLASH, ' ') : text
    const whole = WHOLE.test(text), intro = whole && !clockMentions(text).length && !rhythm(text, date).rule && !rhythm(text, date).lone && !rhythm(text, date).out.length
    // «Dejar fijo desde marzo el horario de los niños» no es del «Colegio de los niños»: es de todo lo que sigue.
    const own = intro ? null : titles.filter(item => hits(item, about)).sort((a, b) => hits(b, about) - hits(a, about) || firstAt(a, about) - firstAt(b, about))[0]
    const starts = /\b(?:desde|a partir)\b/.test(text) || STARTER.test(text) ? text : null, ends = /\b(?:hasta|por|durante|solo|solamente|en|para|pa|indefinid\w*|siempre|termin\w*)\b/.test(text) || new RegExp(`\\b(?:dias|noches|mananas|tardes|semanas|${day}) de (?:${MONTHS})\\b`).test(text) ? text : null
    const follows = !own && !!before && !whole && (/^(?:que|si|cuando)\b/.test(text) && emptyOf(text.replace(/^(?:que|si|cuando)\b/, ' ')) || emptyOf(text) || CLASH.test(text))
    // «Parte el lunes 4 mejor», sin decir qué, es de toda la rutina; «hasta marzo», de lo que venía diciendo.
    const free = !own && (!follows || !before.title)
    const marks = { ...(starts ? { start: { text: starts, whole: free || !own && STARTER.test(text) && !WHILE.test(text) } } : {}), ...(ends ? { end: { text: ends, whole: free } } : {}) }
    if (follows) {
      const said = rhythm(text, date), clocks = startsAt(text), spread = /^\s*,/.test(join) && !/\by\b/.test(join) && (before.rule && ['daily', 'weekdays'].includes(before.rule.pattern) || exceptions(before.text).days.length > 0)
      // «…a las 7, excepto sábado a las 9»: el sábado va aparte, a esa hora.
      const other = said.out.length && clocks.length && before.clocks.length ? ruleOn(said.out) : null
      // «Inglés martes» + «jueves a las 6» es una lista; «de lunes a viernes a las 7» + «los sábados a las 9» son dos.
      if (other) list.push(fresh(before.title, text, { ...marks, rule: other, lone: null, out: [] }))
      else if ((said.rule || said.lone) && clocks.length && (before.rule || before.lone) && (before.clocks.length || spread)) list.push(fresh(before.title, text, marks))
      else {
        const joinedText = `${before.text}${join}${text}`, joined = TIMELY.test(text) || NUMBERED.test(text) ? rhythm(joinedText, date) : null
        // «Quita el riego de los domingos, que quede día por medio», «yoga todos los días, los domingos no»: la regla por un lado y lo que sale por otro.
        const parted = before.out.length && said.rule || said.out.length && before.rule
        Object.assign(before, parted ? { text: joinedText, rule: parted, lone: null, out: [...new Set([...before.out, ...said.out])] } : !joined ? { text: joinedText } : { text: joinedText, rule: joined.rule || before.rule || said.rule, lone: joined.lone || (joined.rule ? null : before.lone || said.lone), out: joined.rule ? [] : [...new Set([...before.out, ...joined.out, ...said.out])] }, { clocks: [...new Set([...before.clocks, ...clocks])],
          // «…hasta el 30 de junio, no solo el lunes 1»: lo último no dice hasta cuándo.
          start: marks.start || before.start, end: marks.end && (!before.end || lastDay(marks.end.text, date, date)) ? marks.end : before.end })
      }
      continue
    }
    // «Los martes y jueves a las 6, inglés»: los días iban antes que el nombre.
    const loose = before && !before.title && own && emptyOf(before.text) && (before.rule || before.lone) && !rhythm(text, date).rule ? list.pop() : null
    list.push(fresh(own ? own.title : null, loose ? `${loose.text}${join}${text}` : text, marks))
  }
  // «Deja el colegio y el taller hasta el 30 de junio», «yoga y pilates los martes a las 7»: lo del final es de los dos.
  for (let index = list.length - 2; index >= 0; index--) {
    const piece = list[index], after = list[index + 1]
    if (piece.title && after.title && keyOf(piece.title) !== keyOf(after.title) && !/\bno\b/.test(piece.text) && emptyOf(piece.text.replace(namesIn(piece.title), ' ').replace(ORDER, ' ')) && !piece.rule && !piece.lone && !piece.out.length && !piece.clocks.length && !piece.start && !piece.end)
      // «Colegio, robótica y dejar natación los lunes a las 5 hasta junio»: los días y la hora son de la natación.
      Object.assign(piece, /\b(?:dej|pon|pas|cambi|muev|mov|agreg|agend|anot|quier)[a-z]*\b/.test(after.text.slice(0, Math.max(0, after.text.search(namesIn(after.title))))) ? { start: after.start, end: after.end, shares: true }
        : { rule: after.rule, lone: after.lone, out: after.out, clocks: after.clocks, start: after.start, end: after.end, shares: true })
  }
  // «Yoga los lunes, pilates los martes, desde marzo»: al final de varias, es de todas.
  const named = new Set(list.map(piece => piece.title).filter(Boolean)), last = list.at(-1)
  if (named.size > 1 && last?.start && (/\b(?:desde|a partir)\b/.test(parts.at(-1)) || WHILE.test(parts.at(-1))) && emptyOf(parts.at(-1).replace(/^(?:que|si|cuando)\b/, ' '))) last.start.whole = true
  if (named.size > 1 && last?.end && parts.length > 1 && emptyOf(parts.at(-1).replace(/^(?:que|si|cuando)\b/, ' ')) && /\b(?:hasta|durante|por)\b/.test(parts.at(-1))) last.end.whole = true
  return list
}

/** Los horarios de una cosa, juntando lo que fue diciendo: `[{ rule, clocks }]`. Lo último manda; `turn` es el mensaje en que lo dijo. */
function slotsOf(pieces, { lone = true } = {}) {
  const slots = []
  for (const piece of pieces) {
    const firm = !!piece.rule && !piece.rule.loose, rule = firm ? piece.rule : lone ? piece.lone : null
    if (rule && piece.clocks.length) {
      const same = slots.find(slot => slot.clocks.some(at => piece.clocks.includes(at))), days = daysOf(rule)
      // «De lunes a jueves de 8 a 3 y los viernes de 8 a 1»: a la misma hora, pero son dos.
      const aside = same && same.turn === piece.turn && days && daysOf(same.rule) && !days.some(item => daysOf(same.rule).includes(item))
      if (same && !aside) { if (firm || same.soft) Object.assign(same, { rule, turn: piece.turn, soft: !firm }); continue }
      // «Los viernes me despierto a las 8» le quita el viernes a las 7; los mismos días a otra hora la corren.
      for (const slot of [...slots]) {
        const had = daysOf(slot.rule)
        if (days && had) { const left = had.filter(item => !days.includes(item)); if (!left.length) slots.splice(slots.indexOf(slot), 1); else if (left.length < had.length) slot.rule = ruleOn(left) }
      }
      slots.push({ rule, clocks: piece.clocks, turn: piece.turn, soft: !firm })
    } else if (rule) {
      const last = slots.at(-1), days = daysOf(rule), aside = last && last.turn === piece.turn && days && daysOf(last.rule) && !days.some(item => daysOf(last.rule).includes(item))
      if (!slots.length || aside) slots.push({ rule, clocks: [], turn: piece.turn, soft: !firm }); else if (slots.length === 1) Object.assign(slots[0], { rule, turn: piece.turn, soft: !firm })
    } else if (piece.clocks.length && slots.length === 1) slots[0].clocks = piece.clocks
    if (piece.out.length) for (const slot of [...slots]) { const left = withoutDays(slot.rule, piece.out); if (left) slot.rule = left }
  }
  return slots
}

const firstFrom = (rule, from) => Array.from({ length: 62 }, (_, days) => addCivilDays(from, days)).find(date => {
  if (rule.pattern === 'monthly' && !rule.nth) return Number(date.slice(8)) === Math.min(rule.monthDay || Number(from.slice(8)), new Date(Date.UTC(Number(date.slice(0, 4)), Number(date.slice(5, 7)), 0)).getUTCDate())
  if (rule.nth) return weekdayOf(date) === rule.weekday && (rule.nth > 0 ? Math.ceil(Number(date.slice(8)) / 7) === rule.nth : addCivilDays(date, 7).slice(5, 7) !== date.slice(5, 7))
  const days = daysOf(rule) || (rule.pattern === 'weekly' ? rule.weekdays : null)
  return !days || days.includes(weekdayOf(date))
}) || from
/** «Una rutina para enero», dicho en diciembre: parte el 1. */
function monthOf(thread, today) {
  const month = thread.map(text => norm(text).match(new RegExp(`\\b(?:rutina|habitos?|horario|propositos?)(?: nuev[oa]s?)? (?:de|para|pa|en) (?:el mes de )?(${MONTHS})\\b`))?.[1]).findLast(Boolean)
  if (!month) return null
  const [year, now] = today.split('-').map(Number), at = MONTHS.split('|').indexOf(month) + 1
  return at === now ? null : `${at < now ? year + 1 : year}-${String(at).padStart(2, '0')}-01`
}
const creates = action => /^create_(?:event|reminder)$/.test(action?.type || '') && !!String(action.title || '').trim() && /^\d{4}-\d{2}-\d{2}$/.test(action.dateISO || '') && minutesOf(action.time) !== null

// ---- Guardarla por primera vez

/**
 * Las acciones de la IA con cada cosa de la rutina una sola vez y con su regla: `{ …, routine: { rule, startDate, until, count } }`.
 * `also`: los nombres de lo que ya está en la propuesta abierta. `null` si no arma una rutina o si nada se repite.
 */
export function routineActions(actions, { message, history = [], text = '', also = [], context, single = null }) {
  const today = context?.todayISO, mine = actions.filter(creates), cued = routineThread(message, history), thread = cued || [String(message || '')]
  if (!today || !mine.length) return null
  const titles = titlesOf([...mine.map(action => action.title), ...also]), read = list => list.flatMap(sentence => split(sentence, titles, mine[0].dateISO))
  const all = thread.flatMap(sentences), said = thread.flatMap((text, turn) => read(sentences(text)).map(piece => ({ ...piece, turn }))), of = (list, title) => list.filter(piece => piece.title && keyOf(piece.title) === keyOf(title))
  const firm = title => of(said, title).some(piece => piece.rule && !piece.rule.loose)
  let habits = !!cued
  if (!cued) {
    // Sin decir «rutina», lo es si cuenta varias cosas con sus días de siempre: «yoga todos los días, pilates martes y jueves».
    const value = norm(message), repeating = [...new Map(mine.map(action => [keyOf(action.title), action.title])).values()].filter(firm)
    if (/\b(?:(?:esta|proxima|la otra) semana|semana que viene|estos dias)\b/.test(value) || repeating.length < 2 && !repeating.some(title => slotsOf(of(said, title)).length > 1) || single && repeating.some(title => single(title, of(said, title).map(piece => piece.text).join(' ')))) return null
    habits = repeating.length > 1
  }
  const answers = read([history.findLast(item => item?.role === 'assistant')?.content, text].filter(Boolean).flatMap(sentences))
  const starts = said.filter(piece => piece.start?.whole).map(piece => startSaid(piece.start.text, today)).filter(date => date && date > today).at(-1) || (cued ? monthOf(thread, today) : null), earliest = mine.map(action => action.dateISO).sort()[0]
  const whole = said.filter(piece => piece.end?.whole).map(piece => endSaid(piece.end.text, starts || earliest, today)).filter(usable).at(-1)
    || (cued ? all.filter(sentence => /\brutina\b/.test(sentence)).map(sentence => endSaid(sentence, starts || earliest, today)).filter(usable).at(-1) : null)
  const hoursOf = title => mine.filter(action => keyOf(action.title) === keyOf(title)).map(action => minutesOf(action.time))
  // «La guitarra que no quede los días de inglés», «que no choque con inglés»: los días de la otra quedan fuera; a otra hora no choca.
  const apart = (title, at) => of(said, title).flatMap(piece => {
    const told = piece.text.match(CLASH)?.[0] || '', other = told ? titles.find(item => keyOf(item.title) !== keyOf(title) && hits(item, told)) : null
    return other && (/\bdias?\b|\bcai/.test(told) || hoursOf(other.title).some(hour => Math.abs(hour - at) < 60)) ? slotsOf(of(said, other.title)).flatMap(slot => daysOf(slot.rule) || []) : []
  })
  const done = new Map(), result = []
  for (const action of actions) {
    if (!creates(action)) { result.push(action); continue }
    const at = minutesOf(action.time), slot = `${keyOf(action.title)}|${at}|${action.durationMinutes || 0}`, same = mine.filter(other => keyOf(other.title) === keyOf(action.title))
    if (done.has(slot)) { if (!done.get(slot)) result.push(action); continue }
    const own = of(said, action.title), slots = slotsOf(own, { lone: !!cued || firm(action.title) }), dates = [...new Set(same.filter(other => minutesOf(other.time) === at).map(other => other.dateISO))].sort()
    const week = [...new Set(dates.filter(date => date < addCivilDays(dates[0], 7)).map(weekdayOf))], some = own.some(piece => TIMES.test(piece.text)), loose = own.some(piece => piece.rule?.loose) ? { pattern: 'daily' } : null
    // Con dos tramos que parten a la misma hora, el que incluye ese día.
    const on = list => list.find(item => daysOf(item.rule)?.includes(weekdayOf(action.dateISO))) || list[0]
    const chosen = on(slots.filter(item => item.clocks.includes(at % 720))) || on(slots.filter(item => !item.clocks.length)) || (slots.length === 1 && same.every(other => minutesOf(other.time) === at) ? slots[0] : null)
    const told = () => slotsOf(of(answers, action.title)).find(item => !item.clocks.length || item.clocks.includes(at % 720))?.rule
    // «Tres veces por semana», sin decir cuáles: los días que eligió la IA. «Leer antes de dormir» es de todos los días.
    const rule0 = chosen?.rule || (!cued ? (habits && loose && own.some(piece => HABITUAL.test(piece.text)) ? loose : null) : some ? (week.length > 1 ? ruleOn(week) : told()) : loose || (week.length > 1 ? ruleOn(week) : told())) || action.fromOpen?.rule || null
    if (!rule0) { done.set(slot, null); result.push(action); continue }
    const rule = withoutDays(rule0, apart(action.title, at)) || rule0
    const span = own.map(piece => spanIn(piece.text, today)).filter(Boolean).at(-1)
    const from = own.filter(piece => piece.start && !piece.start.whole).map(piece => startSaid(piece.start.text, today)).filter(date => date && date > today).at(-1) || span?.from || starts || (cued ? earliest : today)
    const end = (span ? { until: span.to } : null) || own.filter(piece => piece.end && !piece.end.whole).map(piece => endSaid(piece.end.text, from, today)).filter(usable).at(-1) || whole, ends = end?.until ? { until: end.until } : end?.count ? { count: end.count } : action.fromOpen?.until ? { until: action.fromOpen.until } : {}
    const place = (repeats, time) => firstFrom(repeats, from <= today ? clock(time) > (context.currentTime24 || '00:00') ? today : addCivilDays(today, 1) : from)
    done.set(slot, rule)
    const startDate = place(rule, at)
    if (ends.until && ends.until < startDate) { result.push(action); continue }
    result.push({ ...action, dateISO: startDate, routine: { rule, startDate, ...ends } })
    // «…y los sábados a las 9», y la IA no lo escribió: es la misma cosa a otra hora.
    for (const item of slots.filter(other => other !== chosen && other.clocks.length === 1 && chosen?.clocks.length)) {
      const half = item.clocks[0] + (at >= 720 ? 720 : 0), other = `${keyOf(action.title)}|${half}|${action.durationMinutes || 0}`
      if (chosen.clocks.includes(item.clocks[0]) || done.has(other) || same.some(twin => minutesOf(twin.time) % 720 === item.clocks[0])) continue
      done.set(other, item.rule)
      const begins = place(item.rule, half)
      result.push({ ...action, dateISO: begins, time: clock(half), routine: { rule: item.rule, startDate: begins, ...ends } })
    }
  }
  return result.some(action => action.routine) ? result : null
}
/** Lo que contó con su ritmo y ninguna acción recoge: «inglés martes y jueves», y la IA solo escribió la guitarra. */
export function forgotten(names, { message, history = [], context }) {
  const thread = routineThread(message, history), titles = titlesOf(names)
  return !thread || !context?.todayISO ? [] : thread.flatMap(sentences).flatMap(sentence => split(sentence, titles, context.todayISO)).filter(piece => !piece.title && (piece.rule || piece.lone))
    .map(piece => piece.text.replace(/^.*\brutina[^:]*:\s*/, '').replace(/^(?:y|tambien|ademas|quiero) /, '').trim()).filter(text => !emptyOf(text))
}
/** La regla como la entiende la app. */
export const routineRecurrence = ({ rule: { weekdays, loose, ...rule }, startDate, until, count }) => ({ ...rule, ...(weekdays ? onDays(weekdays) : {}), startDate, ...(until ? { until } : count ? { count } : {}) })

// ---- Mientras se arma

const REMOVES = /\b(?:quit\w*|sac\w*|elimin\w*|borr\w*|sin|menos|excepto|ya no|descart\w*)\b/
/** Lo de la propuesta abierta que la IA no repitió: «y que sea solo por enero» es de todo, y devolvía una sola cosa. */
export function withOpenRoutine(actions, { message, history = [], labels = [], context }) {
  const thread = routineThread(message, history)
  if (!thread || !labels.length) return actions
  const drafts = (draftsFromLabels(labels.filter(label => /^Crear: /.test(label)), {}) || []).filter(draft => draft.event)
  if (!drafts.some(draft => draft.recurrence)) return actions
  const said = norm(message), own = actions.filter(creates), titles = titlesOf(drafts.map(draft => draft.event.title))
  // Sin nada de la IA, solo si de verdad cambia la rutina: hasta cuándo, desde cuándo o los días de una cosa.
  const changes = !/[?¿]/.test(String(message)) && sentences(message).some(sentence => usable(endSaid(sentence, context.todayISO, context.todayISO)) || startSaid(sentence, context.todayISO) || split(sentence, titles, context.todayISO).some(piece => piece.title && (piece.rule || piece.lone || piece.out.length || piece.clocks.length)))
  if (!own.length && !changes) return actions
  const missing = drafts.filter(draft => !own.some(action => keyOf(action.title) === keyOf(draft.event.title)) && !(REMOVES.test(said) && hits({ roots: rootsOf(draft.event.title) }, said) && !split(said, titles, context.todayISO).some(piece => piece.title === draft.event.title && (piece.out.length || piece.rule || piece.lone))))
  const hour = time => { const [, h, m, half] = String(time || '').match(/^(\d{1,2}):(\d{2})\s*([AP])?/i) || []; return h ? clock((Number(h) % (half ? 12 : 24)) * 60 + (/p/i.test(half || '') ? 720 : 0) + Number(m)) : null }
  return [...actions.filter(action => !missing.length || !['clarify', 'chat_only'].includes(action?.type)), ...missing.map(({ event, recurrence }) => { const time = hour(event.time), ends = hour(event.endTime), wakes = /\bdespert/.test(norm(event.title))
    const { startDate, until, ...rule } = recurrence || {}
    return { type: wakes ? 'create_reminder' : 'create_event', title: event.title, dateISO: event.date, time, durationMinutes: ends ? (minutesOf(ends) - minutesOf(time) + 1440) % 1440 : 0, alert: wakes ? 'alarm' : null, reminderOffsetMinutes: wakes ? 0 : null, sourceText: String(message).slice(0, 300), confidence: 'high', fromOpen: recurrence ? { rule, until } : true } })]
}
/** Lo que tiene que saber la IA mientras la arma. */
export function routineNote(message, history, context) {
  const thread = routineThread(message, history)
  if (!thread) {
    // «Regar el jardín día por medio al atardecer y sacar la basura lunes, miércoles y viernes a las 20:30», sin decir «rutina».
    const several = context?.todayISO ? readParts(message, [], context.todayISO).filter(piece => piece.rule && !piece.rule.loose && !emptyOf(piece.text)) : []
    return several.length < 2 || /[?¿]/.test(String(message)) ? '' : ' Cuenta varias cosas que se repiten: UN create por actividad y horario, en su primera fecha; Focus lo repite los días que dijo, así que no escribas las demás fechas. A lo que no trae hora («al atardecer», «con el desayuno») ponle tú una sensata, con mode=proposal, y dila en userConfirmationText; no la preguntes ni dejes nada fuera.'
  }
  const told = [...new Set(forgotten([], { message, history, context }))].slice(-10)
  return ` Está armando una rutina y todavía no hay nada de ella guardado: mode=proposal con TODA la rutina, también lo que nombró antes y no cambia: UN create_event por actividad y horario (despertar: create_reminder con alarm), dateISO=la primera vez; Focus lo repite con los días que dijo, así que no escribas las demás fechas ni create_task. A lo que no tiene hora ponle tú una sensata que no choque («antes de dormir», 22:30) y no la preguntes: la ajusta al verla. userConfirmationText: una frase con las horas que elegiste tú.${told.length ? ` Lo que ha contado, con lo último al final: ${told.map(text => `«${text}»`).join(', ')}.` : ''}`
}

// ---- Cambiar la que ya está guardada

const OFF = /(?<!\bno (?:l[oa]s? |me |se )?)\b(?:quit|sac(?!o\b)|elimin|borr|salt|suspend|suspenc|suspens|paus|congel|cancel)[a-z]*\b/
const NOT_THERE = /\b(?:no (?:me |se |nos |les |l[oa]s? )?(?:va|vaya|van|vayan|hay|haya|habra|teng|tien|tend|corr|sea|quier|aparez|hac|hag|avis|record|recuerd|funcion|abr|voy|vam|ire|asist|toca|toque|pong|deber|cuent|entr)[a-z]*|ni|sin|par(?:e|en|an|ar)|vacacion[a-z]*|descans[a-z]*|libres?|(?:dej|qued)[a-z]* fuera)\b/
/**
 * «En julio no va el colegio, por vacaciones»: Focus no sabe saltarse un mes, y lo daba por hecho, preguntaba a cuál se refería o
 * proponía borrar el colegio entero. `{ series, text }`, o `null` si no pide eso.
 */
export function monthOff(message, events = [], context = null, history = []) {
  const today = context?.todayISO, live = today ? seriesOf(events, today) : [], [year, now] = String(today).split('-').map(Number)
  if (!live.length) return null
  for (const sentence of sentences(message)) for (const match of sentence.matchAll(new RegExp(`(?<![a-z0-9])(${MONTHS})(?![a-z])`, 'g'))) {
    const before = sentence.slice(0, match.index)
    const during = /\b(?:en|durante|todo|por|excepto|menos|salvo)(?: todo)?(?: el mes de)? $/.test(before)
    if (!(OFF.test(sentence) || during && (NOT_THERE.test(sentence) || /\b(?:excepto|menos|salvo)(?: en)?(?: el mes de)? $/.test(before))) || /\bno (?:se|sabemos|estoy segur[oa]) (?:si|cuando|bien)\b/.test(sentence) || /\b(?:\d{1,2}|primero|uno)(?: de|\/) $|\b(?:hasta|desde|a partir del?|para|(?:termin|acab|part|emp[ei]|empie|com[ei]|comien|v[ou]el|retom|vuelv|volv)[a-z]* (?:en|a))(?: el)?(?: mes de| fin(?:es)? de| mediados de| principios de)? $/.test(before)) continue
    // «Los niños» está en varios nombres: manda lo propio de cada uno. «Y los otros horarios»: lo que se guardó junto.
    const shared = root => live.filter(series => rootsOf(series.title).includes(root)).map(series => keyOf(series.title)).filter((key, index, all) => all.indexOf(key) === index).length > 1
    // «La natación está bien, elimina julio del colegio y de robótica»: lo que nombró junto al mes, con la lista que lo sigue.
    const parts = sentence.split(/\s*,\s*/), index = sentence.slice(0, match.index).split(/\s*,\s*/).length - 1, lists = part => !!part && part.split(/[^a-z0-9]+/).filter(Boolean).every(word => /^(?:y|e|ni|el|la|los|las|de|del|al|a|en|tampoco|tambien|clases?|taller(?:es)?)$/.test(word) || live.some(series => norm(series.title).split(/\s+/).includes(word)))
    let [from, to] = [index, index + 1]; while (lists(parts[to])) to++; while (lists(parts[from - 1])) from--
    const said = norm(message), ownIn = text => live.filter(series => { const roots = rootsOf(series.title), mine = roots.filter(root => !shared(root)); return hits({ roots: mine.length ? mine : roots }, text) }), own = [parts.slice(from, to).join(' , '), sentence, said].map(ownIn).find(list => list.length) || []
    const together = own.length && /\b(?:l[oa]s (?:otr[oa]s|demas)|el resto|tod[oa]s? l[oa]s (?:horarios|actividades|clases|talleres))\b/.test(said) ? lotsOf(live, history).filter(list => list.some(series => own.includes(series))).flat() : []
    const named = live.filter(series => own.includes(series) || together.includes(series)), at = MONTHS.split('|').indexOf(match[1]) + 1, first = `${at <= now ? year + 1 : year}-${String(at).padStart(2, '0')}-01`, last = addCivilDays(first, -1)
    // «En julio tengo vacaciones, agéndame el vuelo el 5» no habla de lo que se repite.
    if (!named.length && !/\b(?:rutinas?|clases?|talleres?|tod[oa]s?|series?|eso|esas?|esos|nada)\b/.test(sentence)) continue
    // «Cancela el yoga de los lunes de enero» no es todo el yoga: esos se sacan uno por uno.
    const some = daysPointed(sentence)
    if (some.length && (named.length ? named : live).every(item => { const all = daysOf(item.rule); return all && some.some(one => all.includes(one)) && !all.every(one => some.includes(one)) })) continue
    const series = (named.length ? named : live).filter(item => item.list[0].date < first && !(item.until && item.until < first)), names = [...new Set(series.map(item => `«${item.title}»`))]
    if (!names.length) continue
    const list = names.length < 2 ? names[0] : `${names.slice(0, -1).join(', ')} y ${names.at(-1)}`, day1 = `${Number(last.slice(8))} de ${MONTHS.split('|')[Number(last.slice(5, 7)) - 1]}`
    return { series, month: match[1], last, text: `Focus todavía no puede saltarse un mes, así que en ${match[1]} ${names.length > 1 ? 'seguirían' : 'seguiría'}. Lo que sí puedo es ${names.length > 1 ? 'dejarlos' : 'dejarlo'} hasta el ${day1}; en ${MONTHS.split('|')[at % 12]} me pides que ${names.length > 1 ? 'vuelvan' : 'vuelva'}. ¿Dejo ${list} hasta el ${day1}?` }
  }
  return null
}
/** La respuesta de Focus, con lo del mes dicho tal cual es: ni «quitado» ni «¿a cuál te refieres?». */
export function withMonthOff(out, { message, events = [], history = [] }, context) {
  const off = monthOff(message, events, context, history)
  if (!off) return out
  const ids = new Set(off.series.flatMap(series => series.list.map(event => event.id))), stays = action => action.type !== 'delete_event' || !ids.has(action.id)
  const actions = (out.actions || []).filter(stays), proposed = (out.proposed_actions || []).filter(stays), changes = actions.length + proposed.length > 0
  const about = new RegExp(`\\b(?:${off.month}|vacacion\\w*|suspend\\w*|paus\\w*|elimin\\w*|borr\\w*|quit\\w*|sacar\\w*|no puedo|todavia no|a cual te refieres|que quieres cambiarle|hasta el \\d+ de)\\b`)
  const rest = String((changes ? out.follow_up_question : out.reply) || '').split(/(?<=[.!?])\s+/).filter(part => part && !about.test(norm(part))).join(' ')
  return changes ? { ...out, actions, proposed_actions: proposed, follow_up_question: [rest, off.text].filter(Boolean).join(' ') }
    : { ...out, actions: [], proposed_actions: [], mode: 'chat_only', shouldAskUser: false, execution_pending: false, follow_up_question: null, reply: [rest, off.text].filter(Boolean).join(' '), validation: { ok: true, issues: [] } }
}
/** Para la IA: lo del mes lo contesta el servidor. */
export const monthOffNote = (message, events, context, history) => { const off = monthOff(message, events, context, history); return !off ? '' : ` Pide que algo que se repite no vaya en ${off.month}. Eso lo contesta Focus aparte: no borres, cambies ni ofrezcas nada por ese mes, ni lo menciones en userConfirmationText. Haz y contesta solo lo demás que pide; si no hay nada más, mode=chat_only.` }

const escaped = text => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
/** Lo que se repite en la agenda: cada una con sus fechas por venir. */
function seriesOf(events, today) {
  const groups = new Map()
  for (const event of events) {
    const at = event?.repeats && event.date >= today ? startAt(event) : null
    if (at === null) continue
    const id = `${norm(event.title)}|${at}|${event.repeats}`
    if (!groups.has(id)) groups.set(id, { title: event.title, at, list: [], rule: repeatSaid(event.repeats, event.date, { plain: 'any' }), often: event.repeats, until: event.until || null })
    groups.get(id).list.push(event)
  }
  const all = [...groups.values()].map(series => ({ ...series, moved: [], list: series.list.sort((a, b) => a.date < b.date ? -1 : 1) }))
  // La basura es los martes y viernes a las 20, y la de hoy quedó a las 21: esa sigue siendo de la misma, y no otra aparte.
  for (const one of [...all].sort((a, b) => a.list.length - b.list.length)) {
    const main = one.list.length > 2 ? null : all.find(other => other !== one && norm(other.title) === norm(one.title) && other.often === one.often && other.until === one.until && other.list.length > one.list.length && one.list.every(event => !other.list.some(item => item.date === event.date)))
    if (main) { main.moved.push(...one.list); all.splice(all.indexOf(one), 1) }
  }
  return all
}
/** Lo que se guardó de a varias en esta conversación: «la rutina», «los horarios de los niños». */
const inReceipt = (live, text) => live.filter(series => new RegExp(`(?<![a-z0-9])${escaped(norm(series.title))}(?![a-z0-9])`).test(text))
const receiptsOf = history => history.filter(item => item?.role === 'assistant' && SAVED.test(norm(item.content))).map(item => norm(item.content))
const lotsOf = (live, history) => receiptsOf(history).map(text => inReceipt(live, text)).filter(list => list.length > 1)
/** Lo que dijo de cada cosa, para que la hora de una no caiga en otra. */
export function wordsOf(message, events, title, today) {
  const names = titlesOf([...new Set([...events.filter(event => event?.date >= today).map(event => event.title), title])])
  const pieces = sentences(message).flatMap(sentence => split(sentence, names, today)), others = pieces.some(piece => piece.title && keyOf(piece.title) !== keyOf(title))
  return others ? pieces.filter(piece => piece.title && keyOf(piece.title) === keyOf(title)).map(piece => piece.text).join(', ') : ''
}
/** «El sábado 2», «el lunes que viene», «la de mañana»: una sola fecha, y no todas las veces. */
const ONE_DATE = new RegExp(`\\b(?:del?|el|la|al) (?:este )?${day} \\d{1,2}\\b(?! ?(?::|am|pm|hrs))|\\b(?:este|esta|proximo) ${day}\\b|\\b${day} (?:que viene|proximo|siguiente)\\b|\\b(?:hoy|esta (?:semana|noche|tarde|manana)|proxima semana|semana que viene|pasado manana)\\b|(?<!\\b(?:la|las|esta) )\\bmanana\\b(?! (?:temprano )?(?:todos|siempre))`)
const STARTS = new RegExp(`${STARTER.source}|\\b(?:rutina|todo|todos|todas)\\b.*\\b(?:desde|a partir)\\b`)
const HALVES = { manana: at => at >= 300 && at < 720, tarde: at => at >= 720 && at < 1200, noche: at => at >= 1140 || at < 300 }
/** «El remedio de la noche»: cuál de los dos. */
const halfOf = (piece, title) => { const said = piece.text.match(new RegExp(`(?<![a-z0-9])(?:${rootsOf(title).join('|')})[a-z]*(?: (?!a |al |las? )[a-z]+){0,4}? (?:de|en|por) la (manana|tarde|noche)\\b`)); return said && !/\d/.test(said[0]) ? HALVES[said[1]] : null }
/** Lo que hay que cambiarle a una cosa que ya se repite, según lo que dijo de ella: `[{ series, days?, rule?, at? }]` y lo que falta crear. */
function reshape(groups, pieces, lone) {
  const slots = slotsOf(pieces, { lone }), edits = [], added = [], state = groups.map(series => ({ series, days: daysOf(series.rule) }))
  const byHour = clocks => state.find(item => clocks.includes(item.series.at % 720)), taken = new Set(slots.map(slot => byHour(slot.clocks)).filter(Boolean)), text = pieces.map(piece => piece.text).join(', ')
  const exact = pieces.map(piece => explicitClockEvidence(piece.text)).filter(Boolean).map(minutesOf), near = (clocks, item) => exact.find(at => at % 720 === clocks[0]) ?? [clocks[0], clocks[0] + 720].sort((a, b) => Math.abs(a - item.series.at) - Math.abs(b - item.series.at))[0]
  // «Portugués a las 20:00 mejor»: solo cambia la hora.
  // «La clase de guitarra del jueves a las 8 y media» es de ese día, y no de todas.
  const told = [...new Set(pieces.filter(piece => !piece.out.length && (!piece.lone || slots.length)).flatMap(piece => piece.clocks))], hours = slots.length || groups.length > 1 ? [] : told
  if (hours.length === 1 && hours[0] !== groups[0].at % 720) edits.push({ series: groups[0], at: near(hours, state[0]) })
  // «Todas las de portugués a las 18:00», «yoga lunes y miércoles a las 7», y cada día tenía su hora: quedan a la misma.
  const spread = groups.length > 1 && state.every((item, index) => item.days?.length && !state.some((other, at) => at !== index && other.days?.some(day => item.days.includes(day))))
  const one = !spread || told.length !== 1 ? null : slots.length === 1 && !slots[0].soft && state.every(item => item.days.every(day => daysOf(slots[0].rule)?.includes(day))) ? daysOf(slots[0].rule) : !slots.length && /\btod[oa]s?\b|\bl[oa]s (?:otr[oa]s|demas)\b/.test(text) ? state.flatMap(item => item.days) : null
  if (one) {
    const hour = near(told, state.find(item => item.series.at % 720 === told[0]) || state[0]), extra = one.filter(day => !state.some(item => item.days.includes(day)))
    for (const item of state) if (item.series.at !== hour) edits.push({ series: item.series, at: hour })
    if (extra.length) { const keeps = state.find(item => item.series.at === hour) || state[0], edit = edits.find(change => change.series === keeps.series), rule = ruleOn([...keeps.days, ...extra]); if (edit) Object.assign(edit, { rule, left: keeps.days }); else edits.push({ series: keeps.series, rule, left: keeps.days }) }
    return { slots, edits, added, covers: true }
  }
  // Primero los que cambian de hora: se separan de la suya. Después, los días de cada una.
  for (const slot of slots) {
    const days = daysOf(slot.rule), own = byHour(slot.clocks)
    if (own || slot.clocks.length !== 1 || !days) continue
    const inside = state.find(item => item.days && days.every(day => item.days.includes(day)))
    if (inside) {
      // «Yoga el lunes a las 8», entre otras cosas, es de ese lunes.
      if (slot.soft && slots.length < 2) continue
      if (days.length === inside.days.length && !taken.has(inside)) edits.push({ series: inside.series, at: near(slot.clocks, inside) })
      else { edits.push({ series: inside.series, days, at: near(slot.clocks, inside) }); inside.days = inside.days.filter(day => !days.includes(day)) }
    } else if (slots.length === 1 && groups.length === 1 && !slot.soft && !ALSO.test(text)) edits.push({ series: groups[0], rule: slot.rule, at: near(slot.clocks, state[0]), left: days })
    else if (!state.some(item => item.days?.some(day => days.includes(day))) && (slots.length > 1 || ALSO.test(text) && !slot.soft)) added.push({ title: groups[0].title, rule: slot.rule, at: slot.clocks[0] + (groups[0].at >= 720 ? 720 : 0), like: groups[0] })
  }
  for (const slot of slots) {
    const free = state.filter(item => !taken.has(item)), item = slot.clocks.length ? byHour(slot.clocks) : free.length === 1 ? free[0] : null
    // «El lunes yoga a las 7» no le quita los demás días.
    if (!item || slot.soft || item.days && !item.days.length) continue
    if (!equalRules(slot.rule, item.days ? ruleOn(item.days) : item.series.rule)) edits.push({ series: item.series, rule: slot.rule, left: item.days })
  }
  return { slots, edits, added, covers: slots.length > 0 || hours.length > 0 }
}
const ALSO = /\b(?:tambien|ademas|agreg\w*|sum[ae]\w*|anad\w*|otr[oa])\b/
/** Le cambia además el nombre, el lugar, el aviso o cuánto dura. Repetir lo que ya tiene no cambia nada. */
const adds = (action, event = {}) => !!(action.title?.trim() && norm(action.title) !== norm(event.title) || action.subtitle && norm(action.subtitle) !== norm(event.subtitle) || action.place && norm(action.place) !== norm(event.location)
  || action.alert && !(action.alert === 'alarm' && event.alarm) || action.reminderOffsetMinutes != null && !(event.reminderOffsets || (event.reminder || event.alarm ? [0] : [])).includes(action.reminderOffsetMinutes) || action.durationMinutes > 0 && action.durationMinutes !== lengthOf(event))
const lengthOf = event => { const from = startAt(event), to = event.endTime ? startAt({ time: event.endTime }) : null; return from === null || to === null || to === from ? 0 : (to - from + 1440) % 1440 }
const names1 = list => list.length < 2 ? list.join('') : `${list.slice(0, -1).join(', ')} y ${list.at(-1)}`
const DAY_NAMES = ['domingos', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábados'], onThose = days => days.length === 7 ? 'todos los días' : days.length === 5 && !days.includes(0) && !days.includes(6) ? 'de lunes a viernes' : `los ${names1([1, 2, 3, 4, 5, 6, 0].filter(item => days.includes(item)).map(item => DAY_NAMES[item]))}`
/** A qué hora choca con lo demás. Un aviso no ocupa la hora, y algo sin término, como tomar una pastilla, solo cuenta si pregunta si se cruza. */
const meets = (a, b, asked) => !a.ring && !b.ring && (asked || a.len > 0 && b.len > 0) && (a.at === b.at || a.at < b.at + b.len && b.at < a.at + a.len || a.len === 0 && a.at > b.at && a.at < b.at + b.len || b.len === 0 && b.at > a.at && b.at < a.at + a.len)
const occurs = (item, date) => date >= item.from && !(item.until && date > item.until) && (item.days ? item.days.includes(weekdayOf(date)) : item.series.list.some(event => event.date === date))
/** Lo que se cruza con lo que cambió, y qué queda un día, ya con los cambios. */
function afterEdits(state, before, events, { message, history, context }) {
  const today = context.todayISO, said = norm(message), asked = /\b(?:cruz|choc|choq|top[ae]|coincid|superpon|calz)\w*/.test(said) && /[?¿]/.test(message), found = []
  const sole = events.filter(event => !event?.repeats && event.date >= today && startAt(event) !== null && !event.done && !event.completed && !event.cancelled).map(event => ({ title: event.title, at: startAt(event), len: lengthOf(event), ring: !!(event.reminder || event.alarm), date: event.date }))
  const hoursOf = item => `${clock(item.at)}${item.len ? ` a ${clock((item.at + item.len) % 1440)}` : ''}`
  for (const item of state.filter(one => one.changed)) {
    for (const other of state) if (other !== item && keyOf(other.title) !== keyOf(item.title) && !(other.changed && state.indexOf(other) < state.indexOf(item)) && item.days && other.days && meets(item, other, asked) && !(item.until && other.from > item.until) && !(other.until && item.from > other.until)) {
      const was = before.find(one => one.series === item.series), days = item.days.filter(one => other.days.includes(one) && (asked || other.changed || !(was && was.at === item.at && was.days?.includes(one) && meets(was, other, asked))))
      if (days.length) found.push(`«${item.title}» se cruza ${onThose(days)} con «${other.title}» (${hoursOf(other)})`)
    }
    for (const event of sole) if (keyOf(event.title) !== keyOf(item.title) && occurs(item, event.date) && meets(item, event, asked)) found.push(`«${item.title}» se cruza ${dayWords(event.date, context)} con «${event.title}» (${hoursOf(event)})`)
  }
  const asking = (String(message).match(/[^.!?\n;]*\?/g) || [String(message)]).join(' '), dates = asksDay(asking, history) ? daysNamed(asking, history, today).filter(date => date >= today).slice(0, 2) : []
  const list = date => [...state.filter(item => occurs(item, date)), ...sole.filter(event => event.date === date)].sort((a, b) => a.at - b.at)
  const day = dates.map(date => { const items = [...new Map(list(date).map(item => [keyOf(item.title), item.title])).entries()].map(([key, title]) => `«${title}» a las ${names1(list(date).filter(item => keyOf(item.title) === key).map(item => clock(item.at)))}`), when = dayWords(date, context); return `${when[0].toUpperCase()}${when.slice(1)} ${items.length ? `tienes ${names1(items)}` : 'no tienes nada'}.` }).join(' ')
  return { asked, clash: found.length ? `Ojo: ${found.slice(0, 3).join('; ')}.` : asked ? 'Con lo que ya tienes no se cruza.' : '', day }
}
/**
 * La rutina ya guardada, y ahora «que parta el lunes 4», «yoga de lunes a viernes a las 7 y los sábados a las 9» o «el jardín no lo
 * riegues los domingos». La IA mueve una fecha, borra varias o la escribe entera otra vez: aquí se cuenta qué sale y qué cambia.
 * `null` si no es de eso, o si es un solo cambio que la IA ya escribió: ese lo termina de leer `ruleChanges`.
 */
export function routineEdits(actions, { message: last, history = [], events = [], open = null, context }) {
  const today = context?.todayISO, live = today ? seriesOf(events, today) : []
  if (!live.length) return null
  // Con un cambio de la rutina todavía sin aplicar, lo nuevo se suma a lo que ya había pedido.
  const titlesIn = label => live.filter(series => norm(label).includes(norm(series.title))).map(series => series.title)
  const pending = open && open.actionLabels?.length && open.actionLabels.every(label => /^(?:Editar|Eliminar)\b/.test(label) && titlesIn(label).length) && String(open.originalRequest || '').length < 3000 ? open : null, message = pending ? `${pending.originalRequest}\n${last}` : last
  // Lo que se guardó en esta conversación, de a varias: esa es «la rutina».
  const lots = lotsOf(live, history), shown = lots.length ? live.filter(series => lots.some(list => list.includes(series))) : inReceipt(live, receiptsOf(history).at(-1) || '')
  const names = titlesOf([...live.map(series => series.title), ...actions.filter(creates).map(action => action.title)]), asks = /[?¿]|\b(?:como|cuando) (?:me |te |nos )?qued\w*\b/, eventOf = id => events.find(event => event?.id === id)
  const asksOnly = part => asks.test(part) && !/\b(?:puedes?|podrias?)\b/.test(norm(part)) && /(?:^|[,.;] ?|\b(?:y|oye|ah) )(?:que|cual|cuando|como|cuant[oa]s?|por que|donde|a que|quien|me qued\w*|qued\w*|esta|tengo|hay|se cruza)\b/.test(norm(part))
  const read = text => String(text || '').split(/(?<=[.;!?\n])\s*/).filter(part => !asksOnly(part)).flatMap(part => sentences(part).flatMap(sentence => split(sentence, names, today)))
  const tells = piece => piece.rule || piece.lone || piece.out.length || piece.clocks.length || piece.end || piece.start
  if (pending && !read(last).some(tells)) return null
  const inCard = pending ? [...new Set(pending.actionLabels.flatMap(titlesIn))] : []
  // «Sí, déjalos hasta el 30 de junio», «la quería todos los lunes»: de lo que preguntó Focus, o de lo único que hay en la propuesta.
  const resolved = (text, before) => {
    const question = (String(before?.role === 'assistant' ? before.content : '').match(/¿[^¿?]*\?/g) || []).at(-1) || '', aimed = [...new Set(live.filter(series => norm(question).includes(`«${norm(series.title)}»`)).map(series => series.title))]
    const those = aimed.length ? aimed : inCard.length === 1 ? inCard : [], list = read(text)
    // «Martes a las 9 y viernes a las 8 nomás», y Focus preguntó por la basura: de eso. «La reunión el martes a las 9» no.
    const alone = text => emptyOf(text.replace(ORDER, ' ').replace(/\b(?:quer\w*|quier\w*|eran?|asi|falt\w*|ahora|gracias)\b/g, ' '))
    if (those.length) for (const piece of [...list]) if (!piece.title && tells(piece) && !piece.start && alone(piece.text) && (/\b(?:l[oa]s?|eso|esas?|esos|tod[oa]s?)\b|(?:ar|er|ir|[aeo])l[oa]s?\b/.test(piece.text) || those.length === 1) && !WHOLE.test(piece.text)) {
      list.splice(list.indexOf(piece), 1, ...those.map(title => ({ ...piece, title, ...(piece.end ? { end: { ...piece.end, whole: false } } : {}) })))
    }
    return list
  }
  // Cada mensaje de los que armaron la propuesta, con la pregunta que contestaba.
  const request = String(pending?.originalRequest || ''), turns = history.map((item, index) => [item, history[index - 1]]).filter(([item]) => item?.role === 'user' && String(item.content || '').trim() && request.includes(String(item.content).trim())), whole = turns.map(([item]) => String(item.content).trim()).join('\n') === request.trim()
  // «Descartar. Deja solo natación los lunes»: lo que pidió antes de eso ya no va.
  const over = turns.findLastIndex(([item]) => startsOver(item.content)), since = over < 0 ? turns : [[{ content: startsOver(turns[over][0].content) }, null], ...turns.slice(over + 1)]
  const parts = [...!pending ? [] : whole ? since.flatMap(([item, before]) => resolved(item.content, before)) : read(request), ...resolved(last, history.at(-1))]
  // «Faltó dejar los viernes a las 8»: de qué, lo dijo un poco antes.
  const earlier = parts.some(piece => !piece.title && piece.clocks.length && (piece.rule || piece.lone)) ? history.filter(item => item?.role === 'user').slice(-4).flatMap(item => sentences(item.content).flatMap(sentence => split(sentence, names, today))).filter(piece => piece.title) : []
  for (const piece of parts) if (!piece.title && piece.clocks.length && (piece.rule || piece.lone) && emptyOf(piece.text.replace(/\bfalt\w*\b/g, ' ').replace(ORDER, ' '))) {
    const same = earlier.findLast(other => other.clocks.some(at => piece.clocks.includes(at)) && equalRules(other.rule || other.lone, piece.rule || piece.lone))
    if (same) Object.assign(piece, { title: same.title }, piece.start ? { start: { ...piece.start, whole: false } } : {}, piece.end ? { end: { ...piece.end, whole: false } } : {})
  }
  // «El yoga de los lunes me cansa, mejor quítalo» dejaba solo los lunes: ahí los días dicen cuál es, y no cada cuánto pasa a ser.
  for (const piece of parts) if (piece.title && piece.rule && !piece.rule.loose && !piece.clocks.length) {
    const current = live.filter(series => keyOf(series.title) === keyOf(piece.title)).flatMap(series => daysOf(series.rule) || [])
    if (daysCited(piece.text) || movedDay(piece.text, current)) Object.assign(piece, { rule: null, lone: null, cites: true })
  }
  const own1 = key => parts.filter(piece => piece.title && keyOf(piece.title) === key), own = title => own1(keyOf(title))
  const isThat = (action, series) => /^create_(?:event|reminder)$/.test(action?.type || '') && keyOf(action.title) === keyOf(series.title) && (minutesOf(action.time) === null || minutesOf(action.time) === series.at)
  const targets = (action, groups) => /^(?:edit|delete)_event$/.test(action?.type || '') && groups.some(series => [...series.list, ...series.moved].some(event => event.id === action.targetEventId)), again = actions.filter(action => live.some(series => isThat(action, series)))

  // Desde cuándo.
  // «Desde el lunes el yoga es a las 8» cambia desde ahí, y las de antes siguen a su hora. «Que parta el lunes», en cambio, saca las de antes.
  const begin = parts.findLast(piece => piece.start && (STARTS.test(piece.start.text) || /\bdesde\b/.test(piece.start.text)) && !/\b(?:(?:borr|elimin|quit|sac|cancel|paus|suspend|deten)[a-z]*|deja de|no(?! (?:mas|solo|antes)\b))\b/.test(piece.start.text) && startSaid(piece.start.text, today)), start = begin ? startSaid(begin.start.text, today) : null, fromThen = !!begin?.title && !STARTER.test(begin.start.text) && !/\brutina\b/.test(begin.text)
  const scope = !start ? [] : begin.title && !/\brutina\b/.test(begin.text) && !begin.start?.whole ? live.filter(series => series.title === begin.title) : shown
  // Antes de esa fecha sobran; y si se adelanta, faltan. El inglés de los martes ya parte el martes 5.
  const early = series => series.rule && series.list[0].date > start && firstFrom(series.rule, start) < series.list[0].date
  const moves = scope.filter(series => series.list[0].date < start && series.list.at(-1).date >= start || early(series))

  // Qué días y a qué hora.
  const plans = [], titles = [...new Set(live.map(series => keyOf(series.title)))], talked = titles.filter(key => parts.some(piece => piece.title && keyOf(piece.title) === key && (piece.rule || piece.lone || piece.out.length || piece.clocks.length || piece.end))).length
  for (const key of titles) {
    let mine = own(live.find(series => keyOf(series.title) === key).title)
    const groups = live.filter(series => keyOf(series.title) === key), title = groups[0].title, wrote = actions.filter(action => targets(action, groups)), moving = !fromThen && moves.some(series => groups.includes(series))
    // Le cambia además el aviso, el lugar o el nombre: va en lo de la IA.
    if (!mine.length || wrote.some(action => adds(action, eventOf(action.targetEventId)))) continue
    // «Solo el de este lunes», «el del sábado 2»: es de una fecha, y lo lee la IA.
    const dated = piece => ONE_DATE.test(piece.text.replace(/\bno solo (?:el|la|los|las|este|esta|en)\b.*$/, ' ').replace(SINCE, ' '))
    if (!moving && mine.some(dated)) { if (!mine.some(piece => !dated(piece) && (piece.rule && !piece.rule.loose || piece.out.length || piece.end))) continue; mine = mine.filter(piece => !dated(piece)) }
    // «Cancela el yoga de los lunes», y la IA borró alguno: lo que sale lo cuenta `ruleChanges`, y se confirma antes de sacarlo.
    if (!moving && !pending && groups.length === 1 && daysOf(groups[0].rule) && wrote.length && wrote.every(action => action.type === 'delete_event') && !actions.some(action => creates(action) && keyOf(action.title) === key) && mine.every(piece => !piece.clocks.length && !piece.rule && !piece.lone)) continue
    const { slots, edits, added, covers } = reshape(groups, mine, mine.some(piece => piece.rule && !piece.rule.loose) || mine.filter(piece => piece.lone && piece.clocks.length).length > 1)
    // «La guitarra que no quede los días de inglés».
    const clash = mine.flatMap(piece => { const told = piece.text.match(CLASH)?.[0] || '', other = told ? names.find(item => keyOf(item.title) !== key && hits(item, told)) : null
      return !other ? [] : live.filter(series => keyOf(series.title) === keyOf(other.title) && (/\bdias?\b|\bcai/.test(told) || groups.some(mine => Math.abs(mine.at - series.at) < 60))).flatMap(series => daysOf(series.rule) || []) })
    const out = [...new Set([...mine.filter(piece => !piece.rule && !piece.lone).flatMap(piece => piece.out), ...(slots.length ? [] : clash)])]
    for (const piece of mine) {
      // «El remedio de la noche déjelo a las 22»: son dos con el mismo nombre, y dijo cuál.
      const half = groups.length > 1 && !slots.length ? halfOf(piece, title) : null, one = half ? groups.filter(series => half(series.at)) : []
      if (one.length === 1 && piece.clocks.length === 1) { const near = [piece.clocks[0], piece.clocks[0] + 720].sort((a, b) => Math.abs(a - one[0].at) - Math.abs(b - one[0].at))[0]; if (near !== one[0].at) edits.push({ series: one[0], at: near }) }
    }
    // «La vitamina a las 8, menos los domingos»: cambian de hora los demás días, y los domingos siguen como estaban.
    const later = slots.length ? [] : [...new Set(mine.filter(piece => piece.out.length && !piece.rule && !piece.lone).flatMap(piece => piece.clocks))]
    if (out.length && !slots.length) for (const series of groups) {
      const left = withoutDays(series.rule, out), at = later.length === 1 ? [later[0], later[0] + 720].sort((a, b) => Math.abs(a - series.at) - Math.abs(b - series.at))[0] : null
      if (left && !equalRules(left, series.rule)) { if (at === null || !daysOf(left)) edits.push({ series, rule: left }); else if (at !== series.at) edits.push({ series, days: daysOf(left), at }) }
    }
    // De una sola serie que la IA ya cambió, «los martes a las 9 y los viernes a las 8» lo sabe `ruleChanges`.
    const simple = wrote.length > 0 && (wrote.some(action => action.type === 'edit_event') || !edits.length && !added.length) && !actions.some(action => creates(action) && keyOf(action.title) === key) && !moving && !pending && talked < 2 && groups.length === 1 && (!out.length || later.length === 1) && slots.every(slot => daysOf(slot.rule)?.every(item => daysOf(groups[0].rule)?.includes(item)) || slots.length < 2)
    // Hasta cuándo: «por 21 días» se cuenta desde que parte.
    const from = [...groups].sort((a, b) => a.list[0].date < b.list[0].date ? -1 : 1)[0].list[0].date
    const until = mine.filter(piece => piece.end && !piece.end.whole).map(piece => lastDay(piece.end.text, from, today)).filter(usable).at(-1)?.until || null
    // «El remedio todos los días a las 22», y ya está así: no hay a cuál preguntarle.
    const said1 = slots.length ? slots : [...new Set(mine.flatMap(piece => piece.clocks))].map(at => ({ clocks: [at], soft: true })), atThat = slot => slot.clocks.length ? groups.find(series => slot.clocks.includes(series.at % 720)) : null
    const stands = !edits.length && !added.length && !out.length && said1.length > 0 && groups.length > 1 && said1.every(slot => atThat(slot) && (slot.soft || equalRules(slot.rule, atThat(slot).rule))) ? said1.map(atThat) : null
    plans.push({ title, groups, wrote, stands, changed: edits.map(change => change.series), covers: covers || out.length > 0 || !!stands, edits: simple ? [] : edits, added: simple ? [] : added, until: !simple && until && until >= today && groups.some(series => series.until !== until) ? until : null, simple })
  }
  const active = plans.filter(plan => plan.edits.length || plan.added.length || plan.until), since1 = fromThen ? moves.filter(series => plans.some(plan => plan.changed.includes(series))) : []
  since1.forEach(series => moves.splice(moves.indexOf(series), 1))
  const differs = (piece, groups) => piece.rule && !piece.rule.loose && !groups.some(series => equalRules(piece.rule, series.rule)) || piece.clocks.some(at => !groups.some(series => series.at % 720 === at)) || piece.out.some(day => groups.some(series => daysOf(series.rule)?.includes(day)))
  const missed = titles.filter(key => own1(key).some(piece => differs(piece, live.filter(series => keyOf(series.title) === key))) && !plans.some(plan => keyOf(plan.title) === key && (plan.edits.length || plan.added.length || plan.until || plan.stands || plan.covers || plan.simple)) && !actions.some(action => targets(action, live.filter(series => keyOf(series.title) === key)) || creates(action) && keyOf(action.title) === key)).map(key => live.find(series => keyOf(series.title) === key).title)
  // Una línea de la propuesta que ya no saldría, y que ahora no nombró: no se pierde callado.
  if (pending && inCard.some(title => !active.some(plan => plan.title === title) && !moves.some(series => series.title === title) && !hits({ roots: rootsOf(title) }, norm(last)))) return null
  // Sin nada de la IA hace falta que lo pida: «yoga todos los días me tiene cansada» no cambia la agenda.
  const orders = /\b(?:falt\w*|dej[aeo]\w*|cambi\w*|corri[jg]\w*|pon\w*|pas[ae]l[oa]s?|muev\w*|corr[aei]\w*|agreg\w*|anot\w*|quier[oa]\w*|necesito|mejor|er[ao]n?|debi\w*|deberi\w*|que (?:[a-z]+ ){0,3}(?:sea|sean|quede|queden|vaya|vayan|parta|partan|empiece\w*|termine\w*)|(?:no|nunca) (?:l[oa]s?|me|se) \w+|solo|nomas|no mas|hasta|termin\w*|por (?:\d+|un|una|dos|tres|cuatro) (?:dias?|semanas?|mes(?:es)?))\b/.test(norm(message))
  if (!orders && !actions.some(action => live.some(series => isThat(action, series) || series.list.some(event => event.id === action?.targetEventId)))) return null
  // «El remedio de la noche a las 22», y ya está a las 22: se dice, y no se vuelve a tocar.
  const already = list => { const told = list.flatMap(plan => plan.stands.map(series => `«${series.title}» ya está ${series.often} a las ${clock(series.at)}`)); return told.length ? `${names1(told)}.` : '' }
  if (!moves.length && !active.length) {
    // La escribe entera otra vez, o «yoga de lunes a viernes a las 7» cuando ya es así: no hay nada que cambiar.
    const said = plans.filter(plan => !plan.simple && talked > 1), same = usable(endSaid(message, today, today)) ? [] : again.filter(action => !own(action.title).some(piece => piece.rule || piece.lone) || said.some(plan => keyOf(plan.title) === keyOf(action.title)))
    const stands = plans.filter(plan => plan.stands), idle = [...actions.filter(action => action?.type === 'edit_event' && !adds(action, eventOf(action.targetEventId)) && (stands.some(plan => targets(action, plan.groups)) || talked > 1 && plans.some(plan => targets(action, plan.groups) && plan.groups.some(series => minutesOf(action.time) === null || minutesOf(action.time) === series.at))))]
    if (stands.length && !same.length && !idle.length && actions.every(action => ['clarify', 'chat_only'].includes(action?.type))) return { actions: [], changes: [], standing: stands.flatMap(plan => plan.stands.map(series => series.list[0])), text: already(stands) }
    const drop = [...same, ...idle]
    return same.length > 1 || idle.length ? { actions: actions.filter(action => !drop.includes(action)), changes: [], standing: [...new Set(drop.map(action => (live.find(series => isThat(action, series)) || live.find(series => targets(action, [series]))).list[0]))], text: stands.length && idle.length === drop.length && drop.every(action => stands.some(plan => targets(action, plan.groups))) ? already(stands) : null } : null
  }

  const changes = [], touched = new Set(), partsOn = new Map(), firstOn = (list, days) => list.find(event => !days || days.includes(weekdayOf(event.date))) || list[0]
  const tomorrow = at => clock(at) > (context.currentTime24 || '00:00') ? today : addCivilDays(today, 1), told = []
  for (const series of moves) {
    const plan = active.find(item => item.groups.includes(series)), rule = plan?.edits.find(change => change.series === series && change.rule)?.rule || series.rule, kept = series.list.filter(event => event.date >= start)
    series.list.forEach(event => touched.add(event.id))
    for (const event of [...series.list, ...series.moved]) if (event.date < start) changes.push({ type: 'delete_event', id: event.id })
    // «Día por medio» se cuenta desde el día en que parte.
    const first = rule ? firstFrom(rule, start) : null
    // «Parte la próxima semana», y es de los martes: parte el martes, no el lunes.
    partsOn.set(series, first || kept[0]?.date || start)
    if (early(series) || rule && !equalRules(rule, series.rule) || rule?.pattern === 'days' && first !== kept[0]?.date) { if (!first || !(kept[0] || series.list[0])) return null; changes.push({ type: 'edit_event', id: (kept[0] || series.list[0]).id, updates: { ...(first !== (kept[0] || series.list[0]).date ? { date: first } : {}) }, scope: 'series', recurrence: routineWire(rule) }) }
  }
  for (const plan of active) {
    for (const series of plan.groups) {
      series.list.forEach(event => touched.add(event.id))
      const kept = since1.includes(series) || moves.includes(series) && !early(series) ? series.list.filter(event => event.date >= start) : series.list, mine = plan.edits.filter(change => change.series === series), end = plan.until && plan.until !== series.until ? { until: plan.until } : {}
      const apart = mine.filter(change => change.days), rest = mine.filter(change => !change.days)
      for (const change of apart) { changes.push({ type: 'edit_event', id: firstOn(kept, change.days).id, updates: { time: twelve(change.at) }, scope: 'series', weekdays: change.days, ...end }); told.push([series.title, ruleOn(change.days), change.at, true]) }
      const rule = rest.find(change => change.rule)?.rule, moved = rest.find(change => change.at !== undefined)?.at, at = moved === series.at ? undefined : moved, left = rest.find(change => change.rule)?.left
      if (rule || at !== undefined) {
        const already = changes.find(change => change.scope === 'series' && change.recurrence && series.list.some(event => event.id === change.id))
        if (already && at === undefined) Object.assign(already, end)
        else changes.push({ type: 'edit_event', id: (since1.includes(series) ? kept[0] : firstOn(kept, left?.length ? left : daysOf(rule || series.rule))).id, updates: at !== undefined ? { time: twelve(at) } : {}, scope: 'series', ...(rule ? { recurrence: routineWire(rule) } : {}), ...end })
        told.push([series.title, rule || series.rule, at ?? series.at])
      } else if (end.until && !(apart.length && apart.flatMap(change => change.days).length === daysOf(series.rule)?.length)) changes.push({ type: 'edit_event', id: firstOn(kept, daysOf(series.rule)?.filter(day => !apart.some(change => change.days.includes(day)))).id, updates: {}, scope: 'series', until: plan.until })
    }
    for (const item of plan.added) {
      // El sábado a las 9 ya estaba, una sola vez: ese empieza a repetirse.
      const lone = events.find(event => !event?.repeats && event.date >= today && keyOf(event.title) === keyOf(item.title) && startAt(event) === item.at && daysOf(item.rule).includes(weekdayOf(event.date))), until = plan.until || item.like.until, first = firstFrom(item.rule, start && start > today ? start : tomorrow(item.at))
      if (lone) { touched.add(lone.id); changes.push({ type: 'edit_event', id: lone.id, updates: {}, scope: 'series', recurrence: routineWire(item.rule), ...(until ? { until } : {}) }) }
      else changes.push({ type: 'add_recurring_event', event: { title: item.title, date: first, time: twelve(item.at), endTime: null, section: item.at >= 1080 ? 'evening' : 'focus', icon: 'event', ...(item.like.list[0].alarm ? { alarm: true, reminderOffsets: [0] } : {}) }, recurrence: { ...routineWire(item.rule), startDate: first, ...(until ? { until } : {}) } })
      told.push([item.title, item.rule, item.at])
    }
  }
  if (!changes.length) return null
  // Lo que cambia, contado con la agenda ya cambiada.
  const first1 = series => early(series) || moves.includes(series) ? start : series.list[0].date
  const before = live.map(series => ({ series, title: series.title, days: daysOf(series.rule), at: series.at, len: lengthOf(series.list[0]), ring: !!(series.list[0].reminder || series.list[0].alarm), from: series.list[0].date, until: series.until }))
  const state = before.flatMap(item => {
    const plan = active.find(one => one.groups.includes(item.series)), mine = plan?.edits.filter(change => change.series === item.series) || [], apart = mine.filter(change => change.days), rule = mine.find(change => change.rule)?.rule, gone = apart.flatMap(change => change.days)
    const base = { ...item, from: first1(item.series), until: plan?.until || item.until, changed: mine.length > 0 }
    return [{ ...base, days: rule ? daysOf(rule) : item.days?.filter(one => !gone.includes(one)) ?? null, at: mine.find(change => !change.days && change.at !== undefined)?.at ?? item.at }, ...apart.map(change => ({ ...base, days: change.days, at: change.at }))].filter(one => !one.days || one.days.length)
  }).concat(active.flatMap(plan => plan.added.map(item => ({ series: item.like, title: item.title, days: daysOf(item.rule), at: item.at, len: 0, ring: !!item.like.list[0].alarm, from: start && start > today ? start : today, until: plan.until || item.like.until, changed: true }))))
  // «…y borra el de mañana»: esa fecha también sale, si no sale ya con lo demás.
  const named1 = daysNamed(String(last), [], today)
  for (const action of actions) { const event = action?.type === 'delete_event' && touched.has(action.targetEventId) ? eventOf(action.targetEventId) : null
    if (event && named1.includes(event.date) && REMOVES.test(norm(last)) && state.some(item => keyOf(item.title) === keyOf(event.title) && item.at === startAt(event) && occurs(item, event.date)) && !changes.some(change => change.type === 'delete_event' && change.id === event.id)) changes.push({ type: 'delete_event', id: event.id }) }
  if (changes.length > 24) return null
  // La IA escribió una hora que sí dijo y aquí no aparece: no se leyó todo, y callarlo la perdía.
  const hoursSaid = clockMentions(norm(last)).map(at => at % 720)
  if (actions.some(action => action?.type === 'edit_event' && touched.has(action.targetEventId) && minutesOf(action.time) !== null && hoursSaid.includes(minutesOf(action.time) % 720) && !state.some(item => keyOf(item.title) === keyOf(eventOf(action.targetEventId)?.title) && item.at % 720 === minutesOf(action.time) % 720)
    && !parts.some(piece => piece.title && keyOf(piece.title) === keyOf(eventOf(action.targetEventId)?.title) && piece.clocks.length))) return null
  const seen = afterEdits(state, before, events, { message: last, history, context }), swaps = before.flatMap(item => state.filter(one => one.series === item.series && one.changed && one.at !== item.at && one.days?.length === item.days?.length).map(one => [clock(item.at), clock(one.at)])).filter(([was]) => !state.some(one => clock(one.at) === was))
  // De lo que escribió la IA queda lo que contesta: con la hora nueva, y sin volver a contar cruces ni un día que ya cambió.
  const say = (told, others) => {
    const rest = !(asks.test(String(last)) || others) || seen.day ? '' : String(told || '').split(/(?<=[.!?])\s+/).filter(part => !(seen.asked || seen.clash) || !/\b(?:cruz|choc|choq|top[ae]|coincid|superp|solap|libres?)\w*/.test(norm(part))).join(' ')
    return [text, seen.day, swaps.reduce((value, [was, now]) => value.includes(now) ? value : value.replaceAll(was, now), rest), seen.clash].filter(Boolean).join(' ')
  }
  // De lunes a jueves y además los viernes, con el mismo nombre: parte el día que se dijo, y no el del viernes.
  const several = moves.length > 1, begun = several || live.some(series => series !== moves[0] && keyOf(series.title) === keyOf(moves[0]?.title)) ? start : partsOn.get(moves[0]) || start, drops = changes.some(change => change.type === 'delete_event'), named = told.filter(([, rule]) => rule).map(([title, rule, at, only]) => only ? `«${title}», ${saidRule(routineWire(rule)).replace(/^todos /, '')}, pasa a las ${clock(at)}` : `«${title}» queda ${saidRule(routineWire(rule))} a las ${clock(at)}`)
  const begins = moves.length ? `${several ? 'la rutina' : `«${moves[0].title}»`} parte el ${dayWords(begun, context).replace(/^el /, '')}${drops ? ' y salen las fechas de antes' : ''}` : ''
  // «Me borraste los despertares», y siguen ahí: se dice.
  const lost = /\b(?:borraste|sacaste|quitaste|eliminaste|desaparec\w*|perdi\w*|no (?:esta|estan|salen?|aparecen?))\b/.test(norm(message)) ? live.filter(series => !told.some(([title]) => title === series.title) && !moves.includes(series) && own(series.title).length).map(series => `«${series.title}» sigue ${series.often} a las ${clock(series.at)}`) : []
  // Sin nada que borrar, el recibo de la app ya cuenta cómo queda cada una.
  const text = [drops || lost.length ? [begins && `Así ${begins}`, ...named].filter(Boolean).join('; ').replace(/^«/, 'Así «') : '', lost.join('; ').replace(/^«/, 'Lo demás está: «')].filter(Boolean).map(part => `${part}.`).concat(already(plans.filter(plan => plan.stands))).filter(Boolean).join(' ')
  // Lo que ya queda como dijo no se vuelve a tocar.
  const settled = plans.filter(plan => !plan.simple && (plan.covers || plan.edits.length || plan.added.length)).flatMap(plan => plan.groups)
  return { changes, text, say, missed, standing: [], pending: !!pending, actions: actions.filter(action => !['clarify', 'chat_only'].includes(action?.type) && !touched.has(action?.targetEventId) && !again.includes(action)
    // Ya queda como dijo, así que no se escribe otra vez: «yoga los sábados a las 9» son los mismos sábados.
    && !(/^create_/.test(action?.type || '') && state.some(item => item.changed && keyOf(action.title) === keyOf(item.title) && (minutesOf(action.time) === null || minutesOf(action.time) === item.at)))
    && !(action?.type === 'edit_event' && !adds(action, eventOf(action.targetEventId)) && targets(action, settled))
    // Lo que la IA movió «al lunes 4» de otra cosa de la rutina ya parte ese día.
    && !(action?.type === 'edit_event' && !action.time && scope.some(series => series.list.some(event => event.id === action.targetEventId)))) }
}
const routineWire = ({ loose, ...rule }) => wire(rule)
