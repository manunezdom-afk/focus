// Lo que escribe el dictado del iPhone cuando se dicen dos números seguidos: «entre una y dos» queda «entre 1:02», «entre diez y once»
// queda «entre 10:11» y «las páginas dos y tres», «las páginas 2:03». Se leía como una hora con sus minutos, y Focus anotaba a las 13:02.
// Aquí vuelven a ser dos números, antes de que nadie lea el mensaje: ni la IA ni quien la revisa tienen que saber cómo escribe el teléfono.
// Espejo de `SaidPairs` en la app: si cambia uno, cambia el otro.
const HOURS = 'una|uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce'
const HOUR = `(?:\\d{1,2}(?::[0-5]\\d)?|(?:${HOURS})(?![\\p{L}\\d]))(?:\\s+y\\s+(?:media|cuarto)(?![\\p{L}]))?`
const START = '(?<![\\p{L}\\d])'
/** «Entre 5:07 personas», «entre 20:30 minutos»: se está contando algo, así que valen todos los números. Siempre son varios: «paso a buscar a Leo» no cuenta pasos. */
const COUNTED = /^\s*(?:%|(?:minutos|minutitos|mins?|segundos|horas|horitas|hrs|d[ií]as|semanas|meses|a[nñ]os|veces|personas|invitad[oa]s|ni[nñ][oa]s|alumn[oa]s|mil|lucas|pesos|kilos|kg|gramos|litros|metros|mts?|cent[ií]metros|km|kil[oó]metros|cuadras|pasos|vueltas|p[aá]ginas|hojas|cosas|unidades|porciones|tazas|cucharadas|puntos|repeticiones|series)(?![\p{L}\d]))/iu
/**
 * Lo que sigue es el otro límite («entre 10:15 y las 11», «entre 8:12-8:40»): ahí sí es una hora con sus minutos. «Y una reunión» no lo es, y en
 * «entre 9:10 a las 12 almuerzo» empieza otra cosa. Una pausa al dictar deja una coma: «entre 10:15, y las 11».
 */
const JOINS = '(?:,?\\s*(?:y|hasta)\\s+(?:(?:las?|el)\\s+)?|\\s*(?:e|a|al|o|u)\\s+|\\s*[-–—]\\s*)'
const LIMIT = new RegExp(`^${JOINS}(?:\\d|una(?=\\s*(?:$|[,.;:!?)]|(?:de|del|en|con|para|y)\\s))|(?:${HOURS.replace('una|uno|', '')})(?![\\p{L}\\d])|medio ?d[ií]a|medianoche)`, 'iu')
const EXACT_LIMIT = new RegExp(`^${JOINS}\\d{1,2}:[0-5]\\d`, 'iu')
const BETWEEN = new RegExp(`${START}(entre\\s+)(las?\\s+|los\\s+)?(\\d{1,2}):([0-5]\\d)(?![\\d:])`, 'giu')
const LISTED = new RegExp(`${START}(?<!todos\\s)(los\\s+d[ií]as\\s+|(?:cap[ií]tulos|p[aá]ginas|p[aá]gs?\\.?|hojas|ejercicios|preguntas|gu[ií]as|unidades|temas|m[oó]dulos|partes|lecciones|l[aá]minas|actividades|problemas|art[ií]culos|episodios|vers[ií]culos|n[uú]meros)\\s+)(\\d{1,2}):([0-5]\\d)(?![\\d:])`, 'giu')
/** «Entre las 5 y 6»: son dos horas. Escrito así se leía como las 5:06. */
const ONE_ARTICLE = new RegExp(`${START}(entre\\s+)(las?)(\\s+${HOUR}\\s+y\\s+)(?=${HOUR})`, 'giu')
/** «Como a las siete, ocho» queda «como a las 78», y «tipo diez, once», «tipo 10 11»: es más o menos a una de esas dos. */
const GLUED = new RegExp(`${START}((?:a|para|de|sobre|hasta|desde)\\s+las\\s+|tipo\\s+(?:las\\s+)?)(34|45|56|67|78|89)(?![\\d:.,])`, 'giu')
const LOOSE = new RegExp(`${START}((?:tipo|c[oó]mo|m[aá]s o menos|eso de|cerca de|alrededor de|sobre)\\s+(?:a\\s+)?(?:las?\\s+)?)(\\d{1,2}) (\\d{1,2})(?![\\d:.,])`, 'giu')
/** «Entre la una… y las dos», «desde las tres… hasta las cuatro»: la pausa deja una coma en medio, y ya no se leía como un tramo. */
const PAUSED = new RegExp(`${START}(entre\\s+(?:las?\\s+)?${HOUR}(?=,\\s+y\\s)|desde\\s+(?:las?\\s+)?${HOUR}(?=,\\s+hasta\\s)),(?=\\s+(?:y|hasta)\\s+(?:las?\\s+)?${HOUR})`, 'giu')
const either = (one, other) => `${one} ${/^(?:8|11)$/.test(String(other)) ? 'u' : 'o'} ${other}`

export function asSaid(text) {
  if (typeof text !== 'string' || !/\d|entre/i.test(text)) return text
  return text
    .replace(PAUSED, (all, before, at, whole) => /^\s+y\s+un[ao]\s+(?!(?:de|en|con|para|y)\s)\p{L}/iu.test(whole.slice(at + all.length)) ? all : before)
    .replace(BETWEEN, (all, between, article, one, two, at, whole) => {
      const rest = whole.slice(at + all.length), first = Number(one), second = Number(two)
      const isCount = COUNTED.test(rest) && !(first > 12 && /^\s*(?:horas?|hrs?)(?![\p{L}])/iu.test(rest))
      // «Entre 10:30» solo no son dos horas, y con el otro límite detrás, «10:15» son las diez y cuarto.
      if (!isCount && (!second || second > 24 || second === first || first > 24 || (second % 5 ? EXACT_LIMIT : LIMIT).test(rest))) return all
      return `${between}${article || ''}${first} y ${/^la/i.test(article || '') && !isCount ? 'las ' : ''}${second}`
    })
    .replace(LISTED, (all, before, one, two, at, whole) => Number(two) > Number(one) && !LIMIT.test(whole.slice(at + all.length)) && !/^\s*(?:[ap]\.?\s?m\b|hrs?\b|de la (?:ma[nñ]ana|tarde|noche))/iu.test(whole.slice(at + all.length)) ? `${before}${Number(one)} y ${Number(two)}` : all)
    .replace(ONE_ARTICLE, (all, between, article, middle, at, whole) => {
      const rest = whole.slice(at + all.length), next = rest.match(new RegExp(`^${HOUR}`, 'iu'))?.[0] || '', after = rest.slice(next.length)
      // «Entre las 5 y 20 y las 6» son las 5:20, y «entre las 5 y 10 para las 6», otra hora.
      return LIMIT.test(after) || COUNTED.test(after) || /^\s*(?:minutos?\s+)?(?:para|pa)\s+las?\s/iu.test(after) || Number(next) > 24 ? all : `${between}${article}${middle}las `
    })
    .replace(GLUED, (all, before, pair, at, whole) => COUNTED.test(whole.slice(at + all.length)) ? all : `${before}${either(pair[0], pair[1])}`)
    .replace(LOOSE, (all, before, one, two, at, whole) => Number(two) === Number(one) % 12 + 1 && Number(one) <= 12 && !COUNTED.test(whole.slice(at + all.length)) ? `${before}${either(one, two)}` : all)
}
