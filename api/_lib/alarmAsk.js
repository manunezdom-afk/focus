// «Despiértame a las 7», «ponme una alarma a las 6»: si la IA olvidaba marcarla, quedaba como un aviso común, que con el iPhone en silencio no se oye.
// Lo que pidió la persona manda; la IA solo pone el nombre y la hora.
import { flat } from './fromOther.js'
import { afterOffsets, beforeOffsets, temporalClauses } from './novaTemporalEvidence.js'
import { clockMentions, saysClock } from './novaCaptureEvidence.js'
import { answeredTo, lastReceipt, lastSaid } from './lastSaid.js'

const THING = '(?:alarmas?|despertador(?:es)?)', SOME = '(?:(?:una?|el|la|las|los|otra|dos|tres|mi|mis|de)\\s+)*'
/** «Sin alarma», «no me pongas alarma», «quita la alarma». */
const NOT = new RegExp(`\\b(?:sin|nada de|en vez de|en lugar de|ni|no (?:me |le |les )?(?:quiero|necesito|hace falta|pong\\w*|uses|suene|actives)|quit\\w*|sac(?:a|ar|ame|ale)|borr\\w*|elimin\\w*|apag\\w*|cancel\\w*|desactiv\\w*)\\s+(?:que suene\\s+)?${SOME}${THING}\\b|\\bno (?:me|nos) (?:despiert|levant)`
  // «Acuérdame de poner la alarma»: la pone la persona, en su reloj.
  + `|\\b(?:recuerd\\w*|acuerd\\w*|avis\\w*|(?:no|sin) (?:se me )?olvid\\w*|tengo que|hay que|debo)\\s+(?:de\\s+|que\\s+)?(?:tengo que\\s+|hay que\\s+|debo\\s+)?(?:pon(?:er|ga)|activ(?:ar|e)|dej(?:ar|e)|program(?:ar|e))\\s+${SOME}${THING}\\b`)
const WAKE = /\b(?:despi?ert|levant)[ae]n?(?:me|nos)\b|(?<!\bno )\b(?:quiero|necesito|querria|quisiera|tengo que|tenemos que|debo|hay que)\s+(?:(?:despertar|levantar)(?:me|nos|se)\b|despertar\s+(?:a las?\b|temprano|manana|antes|tipo|como\b|mas\b))|\b(?:puedes|podrias|tienes que)\s+(?:despertar|levantar)(?:me|nos)\b|\bme (?:puedes |podrias |vas a |tienes que )?despiert[ae]s\b|\bme (?:puedes|podrias|vas a|tienes que) despertar\b|\b(?:no|sin) (?:(?:me|nos) (?:puedo|podemos|quiero|queremos|vaya a|vayamos a|voy a|quede|dejes)|quiero|puedo|debo|vaya a)?\s*(?:quedar(?:me|nos)?\s+)?dormi(?:d[oa]s?|r(?:me|nos)?)\b/
const ASKS = new RegExp(`\\b(?:pon(?:me|le|les|nos|er|erme|erle|erles|ga|gas|game|es)?|crea(?:me|r)?|agreg\\w*|anad\\w*|met(?:e|eme|ele|er)|program\\w*|agend\\w*|activ\\w*|dej(?:a|ame|ale|ar)|quiero|necesito|con|suen[ae]|sonar|fij\\w*|configur\\w*|haz(?:me)?|como|avisa(?:me)? con)\\s+${SOME}${THING}\\b`
  + `|(?<!\\b(?:la|el|una?|las|los|de|del|al|mis?|tus?|sus?|esa|ese|esta|este|compr\\w{1,4}|revis\\w{1,4}|instal\\w{1,4}|arregl\\w{1,4}|prob\\w{1,4}|prueb\\w{1,4}|cotiz\\w{1,4}|busc\\w{1,4})\\s)(?:una\\s+|otra\\s+)?(?<!\\b(?:la|el|las|los|de|del|mi|tu|su|esa|esta|compr\\w{1,4}|revis\\w{1,4}|instal\\w{1,4}|arregl\\w{1,4}|cotiz\\w{1,4}|busc\\w{1,4})\\s(?:una\\s+)?)${THING}\\s+(?:a\\s+las?|en\\s+(?:una?|\\d+|dos|tres|cinco|diez|quince|veinte|media)|para|pa|(?:(?:para|pa)\\s+)?(?:el|este|esta|pasado)\\s+(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|manana|tarde|noche|\\d)|manana|hoy|tipo|como\\s+a|todos|cada|diaria|\\d)\\b|^\\W*(?:una\\s+|otra\\s+)?${THING}\\s*(?:[:,\\-–]|\\W*$)`)
const SAYS = new RegExp(`\\b${THING}\\b`)
/** «Despertar», «Alarma», «Levantarme»: no es una actividad, solo suena. */
const ONLY = /^\W*(?:despert|levantar(?:me|se|nos)|levantar\W*$|alarma|(?:poner|suena|sonar) (?:la |una )?alarma)/
export const onlySounds = title => ONLY.test(flat(String(title || '')))
/** «Despiértame 10 minutos más tarde», «ya no me despiertes»: habla de su despertador. */
export const refersToWaking = text => /\b(?:me|nos) (?:despiert|levant)\w*|\b(?:despi?ert|levant)\w*(?:me|nos)\b|\b(?:despertador|alarma)(?:es|s)?\b|\bdormir hasta\b/.test(flat(String(text || '')))
/**
 * «Mejor a las 6 y media», «no a las 7 sino a las 8»: cambia la que ya está, que suena a las `at`. «Otra a las 6 y media» o «una alarma a
 * las 6» es una más. `to`: a qué hora quedaría, en minutos.
 */
export function changesAlarm(text, at = null, to = null) {
  const said = flat(String(text || ''))
  if (/\b(?:otr[oa]|segund[oa]|tambien|ademas|aparte|una mas|igual)\b/.test(said) || new RegExp(`\\buna? ${THING}\\b`).test(said)) return false
  if (/\b(?:mejor|cambi\w*|sino|en vez|en lugar|muev\w*|corr(?:e|ela|elo|eme)|adelant\w*|atras\w*|posterg\w*|posp\w*|mas (?:tarde|temprano)|dormir hasta|(?:pas|dej)(?:a|ame|ala|alo)|que sea|ponl[ao])\b/.test(said)) return true
  // «A las 6 y media, no a las 7»: esas 7 son las de la que ya estaba.
  const not = said.match(/\bno (?:(?:me|nos) (?:despiert|levant)\w+ )?(a las? [^,;.]+)/)
  if (not && at !== null && clockMentions(not[1]).some(clock => clock % 720 === at % 720)) return true
  // «Despiértame media hora antes», sin decir de qué: de la hora que tenía.
  return at !== null && to !== null && at !== to && /\b(?:antes|despues)\b(?! del? | que )/.test(said) && [...beforeOffsets(said), ...afterOffsets(said)].includes(Math.abs(to - at))
}
/** Con dos o más ese día: «quita las alarmas», «ya no me despiertes» y «despiértame media hora más tarde» son todas; «quita la alarma», una. */
export function meansEveryAlarm(text) {
  const said = flat(String(text || ''))
  return /\b(?:alarmas|despertadores|todas|l[oa]s dos|l[oa]s tres|amb[oa]s)\b/.test(said) || !new RegExp(SAYS.source).test(said) && (/\bno (?:me|nos) despiert/.test(said) || /\b(?:despi?ert|levant)\w*(?:me|nos)\b/.test(said) && /\b(?:horas?|minutos?|media|cuarto|rato|poco) (?:mas (?:tarde|temprano)|antes|despues)\b(?! del? | que )/.test(said))
}
/** «Comprar una alarma» y «Instalan la alarma de la casa» son otra cosa. */
const isThing = title => /\b(?:alarma|despertador)/.test(flat(title)) && !ONLY.test(flat(title))
/** La del edificio, la del auto o la de incendios no es la del teléfono. */
const OTHERS = /\balarmas? (?:(?:de|contra) (?:incendios?|humos?|robos?|gas|la (?:casa|oficina|tienda|bodega|comunidad|escuela))|del (?:auto|edificio|local|departamento|depto|colegio|vecin[oa]|negocio))\b/g
/** ¿Pide que suene como alarma? */
export const wantsAlarm = (text, title = '') => { const said = flat(String(text || '')).replace(OTHERS, ' '); return !NOT.test(said) && (WAKE.test(said) || ASKS.test(said)) && !isThing(String(title || '')) }

/** Solo un día o una hora: «otra a las 6 y media», «y a las 7». Sigue hablando de lo mismo. */
const TIME = /\b(?:otr[oa]s?|tambien|manana|tarde|noche|madrugada|media|cuarto|punto|mism[oa]|para|despues|minutos?|horas?|hoy|pasado|proxim[oa]|semana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|antes|siete|ocho|nueve|diez|once|doce|cinco|seis|cuatro|tres|quince|veinte|treinta)\b/g
const isBare = text => !/[a-z]{4,}/.test(text.replace(TIME, ' '))
const wordsOf = title => (flat(String(title || '')).match(/[a-z0-9]{4,}/g) || []).map(word => word.slice(0, 5))

/** «Quita la alarma del dentista». */
export const dropsAlarm = text => new RegExp(`\\b(?:quit\\w*|sac(?:a|ar|ame|ale)|borr\\w*|elimin\\w*|apag\\w*|cancel\\w*|desactiv\\w*)\\s+${SOME}${THING}\\b`).test(flat(String(text || '')))
/** Lo que pidió antes, si esto contesta la pregunta: «Despiértame mañana» → «¿A qué hora?» → «a las 7». Si ya le guardó algo, la pregunta es por otra cosa. */
function askedBefore(message, history) {
  const from = answeredTo(history)
  return from >= 0 && !lastReceipt(history) && /\?\s*$/.test(lastSaid(history)) && !/\b(?:avis|recuerd|acuerd|notific)/.test(message) ? String(history[from].content || '') : ''
}

/** Las acciones, con la alarma en las que la piden. «Yoga a las 9 y despiértame a las 8» es para una sola; «alarmas a las 6 y a las 7», para las dos. */
export function withAlarms(actions, { message, history = [], planning = false, isAlarm = () => false, nameOf = action => action.title || '' }) {
  const said = flat(String(message || '')), names = actions.map(action => String(nameOf(action) || '')), onlyRings = index => ONLY.test(flat(names[index]))
  const clauses = temporalClauses(String(message || '')).map(clause => flat(clause)), plural = /\b(?:alarmas|despertadores)\b/.test(said), own = /\b(?:recuerd|acuerd|avis|anot|agend|tengo|hay|mueve|cambia|pasa|borra)\w*/
  const wants = clauses.map(clause => wantsAlarm(clause)), wakes = clauses.map((clause, i) => wants[i] && WAKE.test(clause) && !ASKS.test(clause))
  for (let i = 1; i < clauses.length; i++) if (!wants[i] && wants[i - 1] && !NOT.test(clauses[i]) && (isBare(clauses[i]) || plural && !own.test(clauses[i]))) { wants[i] = true; wakes[i] = wakes[i - 1] }
  /** Dónde se habla de cada una: por su hora y su nombre. */
  const homes = []
  for (const [index, action] of actions.entries()) {
    const words = wordsOf(names[index]), timed = clauses.flatMap((clause, i) => action.time && saysClock(clause, action.time) ? [i] : []), named = clauses.flatMap((clause, i) => words.some(word => clause.includes(word)) ? [i] : [])
    const free = list => list.find(i => !homes.includes(i)) ?? list[0], both = timed.filter(i => named.includes(i))
    homes.push((onlyRings(index) ? free(timed.filter(i => wants[i])) ?? free(clauses.flatMap((_, i) => wants[i] ? [i] : [])) : both.length ? free(both) : named.length ? free(named) : free(timed)) ?? -1)
  }
  const everyone = clauses.some((clause, i) => wants[i] && /\b(?:ponles|l[oa]s dos|l[oa]s tres|amb[oa]s|tod[oa]s (?:ell[oa]s|esas|esos)|cada un[oa])\b/.test(clause)), earlier = actions.length === 1 && !/\b(?:anot|agend|agreg|tengo|hay|muev|cambi|pas[ae]|corr|borr|quit|cancel|atras|adelant|posterg)/.test(said) ? askedBefore(said, history) : ''
  // «Ponme una alarma» → «¿Para qué hora?» → «corre el yoga una hora» o «mañana a las 9 médico»: es otra cosa. «A las 9 para la vitamina» sí contesta.
  const before = earlier && (wordsOf(names[0]).some(word => flat(earlier).includes(word)) || /^create_/.test(actions[0].type) && (onlyRings(0) || isBare(said) || /\bpara (?!las? \d|el \w+ a las?)/.test(said))) ? earlier : ''
  /** «Ponme alarma», sin nada propio: habla de lo que se dijo antes, o de lo primero que viene. Con otra hora es otra cosa que la IA olvidó. */
  const loose = (i, action) => wants[i] && !wakes[i] && !homes.includes(i) && (!clockMentions(clauses[i]).length || saysClock(clauses[i], action.time))
  /** «Almuerzo a las 2, despiértame antes»: esa hora es del almuerzo. En «despiértame a las 7 para estudiar» sí es la de despertar. */
  const wakesAt = (clause, time) => { const wake = clause.match(WAKE); return !wake || !clockMentions(clause).length || saysClock(clause.slice(wake.index + wake[0].length), time) || /\bantes de las?\b/.test(clause) }
  /** «Voy a dormir una siesta, despiértame a las 5», y la IA pone la siesta a las 5: esa hora es la de despertar. */
  const isWaking = (action, index) => !planning && /^create_/.test(action.type) && !onlyRings(index) && !!action.time && clauses.some((clause, i) => wakes[i] && clockMentions(clause).length > 0 && wakesAt(clause, action.time) && !wordsOf(names[index]).some(word => clause.includes(word)))
    && !clauses.some((clause, i) => !wakes[i] && saysClock(clause, action.time)) && clauses.some((clause, i) => !wakes[i] && wordsOf(names[index]).some(word => clause.includes(word)))
  actions = actions.map((action, index) => isWaking(action, index) && !actions.some((_, i) => i !== index && onlyRings(i)) ? { ...action, type: 'create_reminder', title: 'Despertar', durationMinutes: 0, alert: 'alarm' } : action)
  const rings = actions.map((action, index) => {
    if (action.title === 'Despertar' && action.alert === 'alarm') return true
    const home = homes[index]
    if (isThing(names[index])) return false
    if (before && !NOT.test(said) && wantsAlarm(before, names[0])) return true
    if (onlyRings(index)) return home >= 0 && wants[home]
    if (everyone) return true
    // «Despiértame a las 7 para el yoga de las 9»: suena el despertar, no el yoga.
    if (home >= 0 && wants[home]) return !actions.some((_, i) => i !== index && homes[i] === home && onlyRings(i)) && (!wakes[home] || wakesAt(clauses[home], action.time))
    if (home < 0) return actions.length === 1 && wantsAlarm(message, names[0]) && !wakes.some(Boolean)
    const next = clauses.findIndex((_, i) => i > home && (homes.includes(i) || wants[i])), first = home === Math.min(...homes.filter(i => i >= 0))
    return next > home && loose(next, action) || first && clauses.slice(0, home).some((_, i) => loose(i, action))
  })
  return actions.map((action, index) => {
    if (!rings[index] || action.alert === 'alarm' || action.alert === 'none') return action
    if (/^create_/.test(action.type)) return action.time ? { ...action, type: action.type === 'create_task' ? 'create_reminder' : action.type, alert: 'alarm' } : action
    return action.type === 'edit_event' && !isAlarm(action) && SAYS.test(`${said} ${flat(before)}`) ? { ...action, alert: 'alarm' } : action
  })
}
