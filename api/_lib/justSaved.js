// Lo que se corrige apenas Focus dejó algo repitiéndose: «solo este martes», «que no se repita», «solo lunes y miércoles»,
// «menos los domingos», «son 10 días». Son mensajes cortos que no dicen nada más: si sobra una palabra, decide lo de siempre.
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const DAY = '(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)', MONTH = '(?:enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|setiembre|octubre|noviembre|diciembre)'
const NUMBER = '(?:\\d{1,3}|una?|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|quince|veinte|treinta)'
// «Lunes miércoles y viernes»: así llega un dictado, sin comas.
const JOIN = `(?:\\s*,\\s*(?:(?:y|e|ni)\\s+)?|\\s+(?:y|e|ni|o)\\s+|\\s+(?=${DAY}\\b))`, LIST = `(?:${DAY} a ${DAY}|(?:${DAY}|fin(?:es)? de semana|findes?|dias (?:de semana|habiles)|entre semana)(?:${JOIN}(?:(?:los|el)\\s+)?(?:${DAY}|fin(?:es)? de semana|findes?))*)`
const STOPS = /\b(?:que )?no (?:se |l[oa]s? |me l[oa]s? )?repit\w*(?: (?:mas|nunca|siempre))?|\bsin (?:que se )?rep[ei]t\w*/
const NOT_ALL = new RegExp(`\\bno (?:es |era |son |eran |sea |seria )?(?:para |de )?(?:tod[oa]s (?:los|las)|cada) (?:dias?|semanas?|mes(?:es)?|${DAY}(?:${JOIN}${DAY})*)\\b`)
const ONE_TIME = /\b(?:(?:una sola|solo una|solamente una|por una|una|por est[ea]|por es[ea]|est[ea]|es[ea]) vez|(?:solo |solamente |por )?un(?: solo)? dia)\b/
const SPAN = /\b(?:por |en |para |durante )?(?:est[ea]|es[ea]) (fin de semana|finde|semana|mes)\b/
const ONE = new RegExp(`\\b(?:(?:el|la|lo) (?:de |del )?)?(?:hoy(?: dia)?|pasado manana|manana|(?:est[ea]|es[ea]|(?:el )?proximo|del?|el|dia) ${DAY} \\d{1,2}(?: de ${MONTH})?|(?:est[ea]|es[ea]|(?:el )?proximo) ${DAY}|(?:el |del |dia )+\\d{1,2}(?: de ${MONTH})?(?! (?:dias|semanas?|mes(?:es)?|veces|clases)\\b))\\b`, 'g')
const TIMES = new RegExp(`\\b(?:(?:por|durante|x) )?(${NUMBER}) (dias|semanas?|mes(?:es)?|anos?)(?: (?:seguid|corrid)[oa]s)?\\b`), COUNT = new RegExp(`\\b(?:(?:por|durante|x) )?(${NUMBER}) (?:veces|clases|sesiones|fechas|ensayos|reuniones|dosis|encuentros)\\b`)
// «No los jueves, los viernes» cambia uno por otro: detrás de «no», la coma sola no sigue la lista.
const DENIED = LIST.replace(JOIN, '(?:\\s*,?\\s*(?:y|e|ni|o)\\s+)')
const LEFT_OUT = new RegExp(`\\b(?:tod[oa]s (?:los dias )?)?(?:menos|excepto|salvo|sin(?: contar)?) (?:(?:el|los|en|de|dias?) )*(${LIST})\\b|\\bno (?:(?:es|son|era|eran|sea|sean) )?(?:(?:el|los|en|de|dias?) )*(${DENIED})\\b|\\b(?:(?:el|los|en|de|dias?) )*(${LIST}) (?:no|tampoco)\\b`)
const EVERY = new RegExp(`\\b(?:dia|semana) por medio\\b|\\bcada ${NUMBER} (?:dias|semanas|meses)\\b`)
const THOSE = new RegExp(`\\b(?:(el|los|en|de|dias?|para) )*(${LIST})\\b`)
// «A las 8», «es a las 8 y media», que también corrige la hora.
const HOUR = /\b(?:a las?|tipo|como a las?) (?:\d{1,2}(?:h\d{2})?|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)\b(?: y (?:media|cuarto|diez|veinte|\d{2})\b)?(?: (?:de la (?:manana|tarde|noche|madrugada)|del dia|am|pm|hrs|en punto)\b)*/
const FILLER = /\b(?:h?m{2,}|e+h+|a+h+|em+|bueno|creo|claro|dale|a ver|porfis|porfas|plis|po|no|que|es|era|seria|sera|son|eran|sea|sean|fuera|seran|por|para|pa|en|y|e|pero|ya|mejor|perdon|disculpa|digo|porfa|por favor|si|ok|oye|ah|eh|gracias|quise|quiero|queria|decir|lo|la|el|los|las|de|del|dejal[oa]|pon(?:lo|la)|clase|actividad|evento|recordatorio|tarea|cosa|alarma|aviso|ahora|entonces|solo|solamente|unicamente|nomas|mas|nada)\b/g
/**
 * `{ kept }`: quedan solo esas fechas. `{ days }`: queda en esos días de la semana. `{ out }`: salen esos. `{ every }`: «día por
 * medio». `{ said }`: lo mismo, dicho como lo entienden las reglas de repeats.js. `at`: además le cambió la hora. `{ asksDays }`: dijo que no son todos, y no cuáles. `null` si dice otra cosa.
 * `asked`: Focus preguntó qué días, así que «lunes y miércoles» son esos y no otros.
 */
export function justSaved(text, { title, mine, current, today, asked = false, namesDate, weekdayOf, daysIn, addDays }) {
  if (/[¿?]/.test(text) || String(text).length > 120 || !mine.length) return null
  let left = ` ${norm(text).replace(/(\d)[:.](\d{2})\b/g, '$1h$2').replace(/[^a-z0-9,\s]+/g, ' , ')} `.replace(/\s+/g, ' ')
  // «El yoga es solo este martes»: el nombre no agrega nada.
  for (const word of norm(title).match(/[a-z]{4,}/g) || []) if (!new RegExp(`^${DAY}$`).test(word)) left = left.replace(new RegExp(`\\b${word}\\b`, 'g'), ' ')
  left = left.replace(/\s+/g, ' ')
  const take = pattern => { const found = left.match(pattern); if (found) left = left.replace(pattern, ' , ').replace(/\s+/g, ' '); return found }
  // «A las 8, menos los domingos» deja los domingos como estaban; «a las 8 y menos los domingos» los saca.
  const apart = /\by (?:que )?(?:menos|excepto|salvo|sin|no)\b|\b(?:sabados|domingos|semana|no) y a las?\b/.test(left), hour = take(HOUR)
  const never = !!take(STOPS), notAll = take(NOT_ALL)
  const only = asked || /\b(?:solo|solamente|unicamente|nomas|nada mas)\b|\bno mas\W*$/.test(left)
  const done = result => left.replace(FILLER, ' ').replace(/[^a-z0-9]+/g, '') ? null : result
  const once = take(ONE_TIME), span = take(SPAN), dates = take(ONE)
  // «Solo este», «no todos los martes, solo este».
  const next = !once && !span && !dates && (only || notAll) && take(/\b(?:est[ea]|es[ea])\b/)
  // «Mejor los jueves», «son lunes y miércoles», «no, los lunes»: corrige los días. «Y los jueves» los suma.
  const fixes = /\b(?:mejor|no|perdon|disculpa|digo|quise|son|es|era|eran|sea|sean)\b/.test(left)
  const every = take(EVERY), times = take(TIMES), count = times ? null : take(COUNT), out = take(LEFT_OUT), those = take(THOSE)
  const some = list => /^(?:dias (?:de semana|habiles)|entre semana)/.test(list) ? [1, 2, 3, 4, 5] : daysIn(list), oneOf = found => /\bel\b/.test(found[0])
  const kinds = [once || next, span, dates, every, times || count, out, those].filter(Boolean).length, named = out && some(out[1] || out[2] || out[3])
  // «Es solo hoy y el jueves»: fechas las dos.
  const also = kinds === 2 && dates && those && oneOf(those) ? some(those[2]).map(item => mine.find(event => weekdayOf(event.date) === item)) : []
  // «No es los jueves, es los viernes», de algo de los martes y jueves: los martes y viernes.
  if (kinds === 2 && out && those && !oneOf(out) && !oneOf(those) && current && !never) {
    const days = [...new Set([...(only ? [] : current.filter(item => !named.includes(item))), ...some(those[2])])]
    return done({ days })
  }
  if (kinds > 1 && !also.length) return null
  // Con la hora, «solo este martes a las 8» cambia ese martes y los demás siguen: decide lo de siempre.
  if (hour) {
    if (never && !kinds) return done({ kept: [mine[0]], at: true })
    if (out && !those && apart && !oneOf(out)) return done({ out: named, at: true })
    if (asked && those && kinds === 1) return done({ days: some(those[2]), at: true })
    return those && kinds === 1 && only && !/\b(?:el|los)\b/.test(those[0]) ? done({ said: `solo ${/ a /.test(those[2]) ? 'de' : 'los'} ${those[2]} ${hour[0].replace(/(\d)h(\d)/, '$1:$2')}` }) : null
  }
  // «No todos los jueves, solo este», y también es de los martes: los martes siguen, así que no es una sola fecha.
  if (notAll && new RegExp(DAY).test(notAll[0]) && (current?.length || 0) > 1 && !those) return null
  if (once || next || never && !kinds) return done(only || never || notAll || once ? { kept: [mine[0]] } : null)
  if (!kinds) return notAll ? done({ asksDays: true }) : null
  if (every) return done({ every: every[0] })
  if (times) return done({ said: `solo por ${times[1]} ${times[2]}` })
  if (count) return done({ said: `solo ${count[1]} veces` })
  if (out) return done(oneOf(out) ? null : { out: named })
  if (those && !also.length) {
    const days = some(those[2]), one = oneOf(those)
    // «Que no se repita los domingos»: los demás siguen.
    if (never && !only) return done(one ? null : { out: days })
    // «Martes y jueves», recién guardado solo los martes: son esos dos.
    const wider = days.length > (current?.length || 7) && current.every(item => days.includes(item))
    if (!only && !notAll && (one || !fixes && !wider)) return null
    // «Solo el martes», de algo de los martes: es ese. De los martes y jueves: los martes.
    if (one && !(current || []).some(item => days.includes(item))) return null
    if (days.length && current?.length === days.length && days.every(item => current.includes(item))) return one ? done({ kept: [mine[0]] }) : null
    return done({ days })
  }
  if (!only && !never && !notAll) return null
  if (dates) {
    const kept = [...dates.map(date => mine.find(event => namesDate(date.trim(), event.date, today))), ...also]
    return kept.every(Boolean) ? done({ kept: [...new Set(kept)].sort((a, b) => a.date < b.date ? -1 : 1) }) : null
  }
  const sunday = addDays(today, (7 - weekdayOf(today)) % 7)
  const kept = mine.filter(event => span[1] === 'mes' ? event.date.slice(0, 7) === today.slice(0, 7) : event.date <= sunday && (span[1] === 'semana' || [0, 6].includes(weekdayOf(event.date))))
  // «Solo esta semana», un martes, de algo que parte el lunes que viene: esa vez.
  return kept.length ? done({ kept }) : mine[0].date <= addDays(today, span[1] === 'mes' ? 31 : 7) && span[1] !== 'fin de semana' && span[1] !== 'finde' ? done({ kept: [mine[0]] }) : null
}
