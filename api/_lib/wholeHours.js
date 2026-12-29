// «Yoga lunes, miércoles y viernes 7 de la tarde»: pegada al día y sin «a las», esa hora se leía como la fecha «viernes 7», y el
// viernes se perdía sin aviso. Para comprobar un plan se lee entera, «viernes a las 7 de la tarde». La IA recibe el mensaje como se escribió.
const left = '(?<![\\p{L}\\d])', right = '(?![\\p{L}\\d])'
const MONTH = '(?:enero|febrero|marzo|abril|mayo|junio|julio|agosto|sep?tiembre|octubre|noviembre|diciembre)', WEEKDAY = '(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bados?|domingos?)'
const DAY = `(?:${WEEKDAY}(?:\\s+\\d{1,2}(?:\\s+de\\s+${MONTH})?)?|\\d{1,2}\\s+de\\s+${MONTH}|(?:el|al)\\s+\\d{1,2}|hoy|ma[ñn]ana)`
const LIST = `${WEEKDAY}(?:(?:\\s*,\\s*|\\s+(?:y|e)\\s+|\\s+a\\s+|\\s+)(?:(?:los|el)\\s+)?${WEEKDAY})`, gap = '(?:\\s*,)?\\s+'
const number = '(?:\\d{1,2}|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)', half = '\\s+y\\s+(?:media(?!\\s+hora)|cuarto(?!\\s+de\\s+hora))', minutes = `(?:[:.][0-5]\\d|${half}|\\s+y\\s+(?:\\d{1,2}|diez|veinte|cinco))?`
const part = '\\s+(?:de|en)\\s+la\\s+(?:ma[ñn]ana|tarde|noche|madrugada)|\\s+del\\s+(?:medio\\s*)?d[ií]a|\\s*[ap]\\.?\\s?m(?:\\.|(?![\\p{L}\\d]))|\\s+en\\s+punto'
// «Mañana 2 horas de estudio» dura; «mañana 20 horas» es a las 20.
const sure = `(?:${number}${minutes}(?:${part})|\\d{1,2}[:.][0-5]\\d(?:\\s*(?:hrs?|hs|h|horas))?|(?:[7-9]|1\\d|2[0-3])\\s*hrs?|(?:1[3-9]|2[0-3])\\s*(?:hs|h|horas)|${number}${half})(?![\\p{L}\\d:]|\\s+de\\s+(?!la\\s)\\p{L})`
const units = `(?!\\s*(?:[\\p{L}\\d:]|de\\s+${MONTH})|\\s+(?:cuadras?|personas?|min(?:uto)?s?|km|kil[oó]metros?|veces|p[aá]ginas?|a[ñn]os?|d[ií]as?|semanas?|horas?|grados?|pesos|lucas)${right})`
const span = `(${number}(?:[:.][0-5]\\d|${half})?(?:\\s*(?:[ap]m|hrs?|hs|h))?\\s*(?:a|-|–|hasta)\\s*${number}(?:[:.][0-5]\\d|${half})?)`
const RANGE = new RegExp(`(${left}${DAY}${gap})${span}(?=\\s*(?:hrs?|hs|h)${right}|\\s+horas${right}|${part})`, 'giu'), CLOCKS = new RegExp(`(${left}${DAY}${gap})(\\d{1,2}:[0-5]\\d\\s*(?:a|-|–|hasta)\\s*\\d{1,2}:[0-5]\\d)`, 'giu')
// «Los martes 8 a 10», «martes y jueves 17 a 18»: de varios días, el número no puede ser una fecha.
const several = `(${left}(?:(?:los|cada|todos\\s+los)\\s+${WEEKDAY}(?:(?:\\s*,\\s*|\\s+(?:y|e)\\s+|\\s+)(?:los\\s+)?${WEEKDAY})*|${LIST}+)${gap})`
const LOOSE = new RegExp(`${several}${span}${units}`, 'giu'), ALONE = new RegExp(`(${left}(?:los|cada|todos\\s+los)\\s+${WEEKDAY}(?:(?:\\s*,\\s*|\\s+(?:y|e)\\s+|\\s+)(?:los\\s+)?${WEEKDAY})*${gap})(${number})(?=\\s*(?:$|[,;!?\\n]|\\.(?!\\d)))`, 'giu')
const CLOCK = new RegExp(`(${left}${DAY}${gap})(${sure})`, 'giu')
const at = hour => `a la${/^(?:una|0?1)(?![\p{L}\d])/iu.test(hour) ? '' : 's'} ${hour}`
/** «Yoga 19h», «reunión 20 horas»: es una hora si el plan la trae, y no «un vuelo de 20 horas». */
const LONE = new RegExp(`(?<![\\p{L}\\d:.])(?<!${left}(?:las?|en|por|durante|de|dentro\\s+de|unas?|como|casi|cada|hace|tras|son|dur\\p{L}*|demor\\p{L}*|m[aá]s|menos|otras?|x|y|a|hasta|entre|desde)\\s+)(1[3-9]|2[0-3])\\s*(hrs?|hs|h|horas)${right}(?!\\s+(?:m[aá]s|antes|despu[eé]s|seguidas|de|diarias|semanales))`, 'giu')

/** La frase con sus horas enteras. `times`: las que trae el plan, como «20:00». */
export function wholeHours(text, times = []) {
  const said = String(text ?? '')
  if (!/\d|\b(?:una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)\b/i.test(said) || said.length > 12_000) return said
  return said.replace(CLOCKS, '$1de $2').replace(RANGE, '$1de $2').replace(LOOSE, '$1de $2').replace(CLOCK, (_, day, hour) => `${day}${at(hour)}`).replace(ALONE, (_, day, hour) => /^\d/.test(hour) && !(Number(hour) >= 1 && Number(hour) <= 24) ? _ : `${day}${at(hour)}`)
    .replace(LONE, (whole, hour) => times.includes(`${hour}:00`) ? `a las ${whole}` : whole)
}
