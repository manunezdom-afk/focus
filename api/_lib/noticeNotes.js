// «En el aviso del yoga recuérdame llevar agua», «que lleve agua también»: el aviso ya está, y solo cambia lo que dice. Antes se contestaba
// que el yoga ya avisa, y del agua nadie decía nada. «Ya no hace falta la toalla» lo quita, y el aviso queda.
import { flat } from './fromOther.js'
import { ELSE, errandIn, itemsOf, leadsIn, listed, notesFor, notesOf, saidOf, TOLD, verbIn, WHEN, withoutItsName, withoutTrip } from './noticeErrand.js'
import { partsOf, stems } from './leftOut.js'
import { withoutCourtesy } from './courtesy.js'
import { offsetsNow } from './alertsAsk.js'
import { lastTurn } from './lastSaid.js'
import { daysNamed } from './dayAsked.js'
import { clockMentions, explicitClockEvidence } from './novaCaptureEvidence.js'

const minutes = value => { const found = String(value || '').match(/^(\d{1,2}):(\d{2})(?:\s*([AP])M)?/i); return found ? (found[3] ? Number(found[1]) % 12 + (/p/i.test(found[3]) ? 12 : 0) : Number(found[1])) * 60 + Number(found[2]) : null }
const OF = '(?: de(?:l| la| los| las| mi| mis)? (?!que )[a-z0-9 ]{2,40}?)?', PUTS = '(?:pon|agreg|sum|anot|anad|inclu[iy]|escrib)[a-z]*'
/** «Que el aviso del yoga me diga…», «ponle al aviso…», «en ese aviso anota…»: lo que sigue es lo que tiene que decir. */
const SAYS = new RegExp(`(?:\\b(?:el|ese|este|su)(?: mismo)? aviso${OF} (?:me |nos |tambien )*(?:diga|recuerde|avise|mencione)|\\b${PUTS}(?: tambien)? (?:al|en el|a ese|en ese|en su|a su)(?: mismo)? aviso${OF}|\\b(?:en el|en ese|al|a ese)(?: mismo)? aviso${OF}(?:[,:]? ${PUTS})?)(?: tambien)?[,:]? (?=(?:que|recuerd|avis|acuerd|me |el |la |los |las |un |una |[a-z]+(?:ar|er|ir)))(?:que (?:me )?(?:diga|recuerde) )?`)
const NOTICE = /\b(?:el|al|ese|este|su|mi)(?: mismo)? aviso\b/
/** «Recuérdame» dos veces: ya lo dijo el aviso. */
const ASKED = /^(?:(?:recu[eé]rda|av[ií]sa|acu[eé]rda)(?:me|nos)|me (?:recuerdes?|avises?|acuerdes?))(?: de)? /i
const AGAIN = '(?:(?:y|ah|oye|ya|bueno|tambien|ademas|porfa|perdon|uy)[, ]+)*'
/** «Y que lleve agua», «que no se me olvide el agua»: sigue de lo último que se dijo del aviso. */
const FOLLOWS = new RegExp(`^${AGAIN}que (?:(?:tambien|igual|ademas) )?(?=(?:no (?:se )?me olvide|me acuerde|[a-z]+e |[a-z]+ga |[a-z]+ja ))`)
/** «Que no se me olvide pagar la luz» puede ser otra cosa: es de la actividad si es algo que llevar, o si la IA lo entendió así. */
const WISH = new RegExp(`^${AGAIN}que (?:(?:tambien|igual|ademas) )?(?:no (?:se )?me olviden?|me acuerde)\\b`)
/** «Ah, y llevar agua». */
const ALSO = new RegExp(`^(?:(?:y|ah|oye|tambien|ademas)[, ]+)+(?=(?:llevar|traer|echar|meter|guardar|empacar|cargar|preparar)(?:me|l[oa]s?)? )`)
/** «Y agua también», «y el libro»: lo mismo que ya recordaba, con otra cosa. */
const ANOTHER = new RegExp(`^(?:y|ah,? y|tambien|y tambien)[, ]+(?!que |[a-z]+(?:ar|er|ir)(?:me|l[oa]s?)?\\b)((el |la |los |las |un |una |unos |unas |mis? )?[a-zñ]{3,}(?: (?:de |del |con |para )?(?:la |el )?[a-zñ]{3,}){0,2}?)(?:[, ]+(tambien|igual|porfa|por favor))*[.! ]*$`)
/** «Y gracias», «y el resto», «y mi hermana también», «y la natación» no son algo que llevar. */
const NOTHING = /\b(?:yoga|pilates|natacion|entrenamiento|ensayo|reunion|junta|entrevista|clases?|taller|curso|cita|partido|cena|cumple(?:anos)?|matrimonio|fiesta|concierto|vuelo|prueba|examen|asado|visita|charla|seminario|presentacion|dentista|medic[oa]|doctora?|trabajo|herman[oa]s?|mama|papa|madre|padre|papas|hij[oa]s?|prim[oa]s?|ti[oa]s?|abuel[oa]s?|novi[oa]|espos[oa]|marido|mujer|pareja|polol[oa]|amig[oa]s?|jef[ea]|colegas?|vecin[oa]s?|profesor[a]?|gente|nin[oa]s?|familia|suegr[oa]s?|sobrin[oa]s?|cunad[oa]s?|niet[oa]s?|ell[oa]s?|yo|tu|gracias|listo|perfecto|bueno|nada|todo|tod[oa]s|eso|est[oa]|punto|ahora|despues|luego|chao|bien|resto|verdad|otr[oa]s?|mism[oa]|demas|dia|hora|aviso|alarma|cosas?|hoy|manana|pasado|lunes|martes|miercoles|jueves|viernes|sabado|domingo|semana|mes|tarde|noche|temprano|siempre|nunca|solo|tambien)\b/
/** «Y agenda pilates», «y muévelo a las 8» piden otra cosa. */
const ORDERS = /^(?:(?:y|tambien|ademas|pero|mejor|porfa)[, ]+)*(?:agend|anot|agreg|cre|cambi|borr|elimin|quit|cancel|recuerd|avis|acuerd|pas|corr|busc|llam|compr|pag|mand|marc|complet|program|sum|guard|muestr|cuent|explic|ayud|dej|olvid|sac|reserv|invit|escrib|abr|ech|deb|quer|muev|pon|haz|dim|di|teng|quier|necesit|voy|hay|cuand|dond|com|porqu|per|sin|si|no|ya|sal|lleg|vuelv|termin|empiez|repit|ve|pid|prepar|lee|haga|tenemos|vamos)(?:a|e|o|go|er|os|en|as|es|emos|amos|alo|ala|elo|ela)?(?:me|le|l[oa]s?|nos|te|se)?(?= |$)/
/** Otro pedido en el mismo mensaje. Lo que sigue nombrando cosas («, el mat y la toalla») es lo mismo. */
const asksMore = (message, isSame) => partsOf(withoutCourtesy(String(message))).slice(1).some(({ text }) => { const said = flat(text); return !isSame(said) && (ORDERS.test(said) || /^[a-z]{2,}(?:ar|er|ir)(?:me|te|se|nos|l[oa]s?|les?)?(?= |$)/.test(said) || clockMentions(text).length > 0 || /\b(?:mejor|sino|en vez|en lugar|cambi)/.test(said)) })
/** «Que dure una hora», «que sea más tarde»: eso es de la actividad. */
const ITSELF = /^(?:dur|emp[ei]|com[ie]+n|termin|acab|qued|son|suen|avis|record|recuerd|rep[ei]t|cambi|m[ou]e?v|pas|corr|ser|volv|cancel|borr|elimin|sub|baj|segu|tener|hac|decir|dej)[a-z]*r(?:me|l[oa]s?)?\b/
/** Lo que se lleva o se alista para esa actividad. «Llamar a Leo» es otra cosa, y tiene su hora. */
const BRINGS = /^(?:llevar|traer|echar|meter|guardar|empacar|alistar|cargar|preparar|poner|vestir)(?:me|l[oa]s?)?\b/
/** «En una hora avísame que saque la carne», «en la noche recuérdame…»: tiene su propia hora. */
const OWN_TIME = /\b(?:(?:en|dentro de)(?: unas?| unos)?(?: \d{1,3}| una?| dos| tres| cuatro| cinco| diez| quince| veinte| treinta| media| un par de)? (?:minut|hora|hrs?\b|min\b|rat|semana|dia)[a-z]*|(?:en|por) la (?:manana|tarde|noche|madrugada)|(?:mas|al|un) (?:rat[oi]\w*|tarde)|(?:mas )?luego|despues|ahora|antes de (?:dormir|acostarme|comer|almorzar|almuerzo)|cada (?!vez\b|clase\b)[a-z0-9]+|tod[oa]s l[oa]s (?:dias|noches|mananas|tardes|semanas|meses)|(?:(?:la|el) (?:proxim|otr)[oa]|est[ea]) (?:semana|mes|ano|fin|finde|lunes|martes|miercoles|jueves|viernes|sabado|domingo)|fin de semana|finde|cuando|apenas|al (?:llegar|salir|volver|despertar))\b/
/** «Recuérdame la dirección del dentista» quiere saberla ahora. */
const TELLS = /^(?:el |la |los |las |mis? )?(?:hora|horario|dia|fecha|direccion|nombre|apellido|numero|telefono|celular|correo|mail|lugar|precio|valor|clave|contrasena|link|enlace|codigo|receta|letra|titulo|resumen|agenda|plan|lista)\b/
/** «Deja de recordarme la vitamina» pide lo contrario. */
const STOPS = /\b(?:dej[ae]\w*|par[ae]|basta|termin[ae]) (?:ya )?de\b|\b(?:no|sin|tampoco) (?:(?:me|nos|quiero|hace falta|necesito|es necesario) )*(?:que )?(?:(?:me|nos|l[oa]s?) )*(?:recuerd|record|avis|acuerd)/
const TOO = /(?:^|\s)(?:tambien|igual|ademas)(?=\s|$|[,.])/g
const tidy = text => text.replace(/\s+/g, ' ').replace(/^[\s,.;:–-]+|[\s,.;:!–-]+$/g, '')
/** «En el aviso de la clase recuérdame…»: de cuál habla, aunque no diga su nombre entero. */
export const noticeOf = message => flat(String(message || '')).match(/\baviso (?:de(?:l| la| los| las| mi| mis)?) (?!(?:que|las? \d|las? (?:una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)\b)\b)([a-z0-9 ]{2,40}?)(?= (?:que|me|nos|recuerd|avis|acuerd|pon|agreg|sum|anot|anad|inclu|escrib|tambien|dig|para|[a-z]+(?:ar|er|ir)\b)|\s*[,:.;]|\s*$)/)?.[1] || ''
/** Lo que tiene que decir un aviso que ya está. `again`: Focus acaba de hablar de ese aviso, y `last` es lo que dice. `title`: cómo lo anotó la IA. */
export function noteAsked(message, { again = false, last = '', title = '' } = {}) {
  const text = String(message || '').normalize('NFC').trim(), plain = flat(text)
  if (text.length > 200 || /[?¿]/.test(text) || STOPS.test(plain)) return null
  const says = plain.match(SAYS), follows = again && plain.match(FOLLOWS), found = again && verbIn(last) && plain.match(ANOTHER)
  const other = found && !NOTHING.test(found[1]) && (found[2] || !ORDERS.test(found[1])) && !/\p{Lu}/u.test(text.slice(plain.indexOf(found[1])).slice(0, found[1].length)) ? found : null
  const cut = value => { let rest = value, bare = flat(rest); for (const found of [...bare.matchAll(TOO)].reverse()) rest = rest.slice(0, found.index) + ' ' + rest.slice(found.index + found[0].length); return tidy(rest) }
  if (other) { const thing = cut(text.slice(plain.indexOf(other[1]), plain.indexOf(other[1]) + other[1].length)); return { note: `${last.slice(0, verbIn(last).length)} ${thing}`, isHere: true, isThing: true, isLoose: !other[2] && !other[3] } }
  const also = again && plain.match(ALSO), isToo = again && TOO.test(plain)
  TOO.lastIndex = 0
  const asked = says ? `recuérdame ${cut(text.slice(says.index + says[0].length)).replace(ASKED, '')}` : follows ? `recuérdame que ${cut(text.slice(follows[0].length))}` : also ? `recuérdame ${cut(text.slice(also[0].length))}` : cut(text), note = errandIn(asked, true)
  const isWish = !!follows && WISH.test(plain) && !!note && !BRINGS.test(flat(note)), own = title.slice(verbIn(title).length)
  // «Y que no se me olvide el agua», y la IA anotó «Llevar agua»: también lo entendió como algo que llevar.
  if (isWish && BRINGS.test(flat(title)) && stems(own).length && stems(own).every(stem => stems(note).includes(stem))) return { note: title.trim(), isHere: true, isThing: false, isLoose: false }
  const isHere = !!says || !!follows && !isWish || !!also || isToo || NOTICE.test(plain)
  return note && !ITSELF.test(flat(note)) && (isHere || !TELLS.test(flat(note))) ? { note, isHere, isThing: false, isLoose: false } : null
}
/**
 * Lo que se suma a un aviso de algo guardado, o `null`. `target` es la actividad que eligió la IA, o la que se nombra o de la que se venía hablando.
 */
export function addsToNotice({ message: said1, target, alerts, history = [], build, context = {}, time = null, title = '' }) {
  if (!alerts || alerts.on === false || !build || !target || target.alarm || alerts.outside.includes(target.id) || minutes(target.time) === null) return null
  const kept = notesOf(target, { history, build }), turn = lastTurn(history).join('\n'), again = turn.includes(`«${target.title}»`) && /\b(?:te aviso|te recuerdo)\b/i.test(turn)
  // «Cuando vaya al yoga recuérdame llevar agua»: ir al yoga es el yoga. «A la hora del yoga», el aviso de esa hora.
  const { text: message, isStart, isCut } = withoutTrip(String(said1 || '').normalize('NFC').trim(), target.title)
  const last = turn.match(TOLD)?.[4] || kept.at(-1)?.[1] || '', asked = noteAsked(message, { again, last, title: String(title || '') })
  if (!asked || asksMore(message, said => /^(?:el|la|los|las|mis?|una?|unos|unas) [a-z ]{3,30}$/.test(said) || BRINGS.test(said))) return null
  // «Y el yoga también» no es algo que llevar al yoga.
  if (asked.isThing && stems(asked.note).some(stem => stems(target.title).includes(stem))) return null
  const note = withoutItsName(asked.note, target.title), isItsOwn = (isCut && !isStart || note !== asked.note) && BRINGS.test(flat(note)), said = flat(message), leads = leadsIn(said), clocks = clockMentions(message), start = minutes(time ?? target.time)
  if (note.length < 3 || leads.length + clocks.length > 1 || OWN_TIME.test(said.replace(/\b(?:en el|en ese|al|del?) (?:mismo )?aviso(?: de (?:la|las|el|los|mi) [a-z0-9 ]{2,30}?)?(?= |$)/g, ' '))) return null
  // «Recuérdame el yoga» no pide que el aviso del yoga diga «Yoga»: ya lo dice. Tampoco «el yoga con Fran».
  const its = stems(target.title), words = stems(note)
  if (words.every(stem => its.includes(stem) || ITS_KIND.test(stem)) || !verbIn(note) && its.includes(words[0]) || isStart && leads.length + clocks.length) return null
  // Uno que ya sonó no lo va a decir.
  const now = offsetsNow(target, alerts), today = minutes(context.currentTime24), isAhead = offset => target.date !== context.todayISO || today === null || start - offset > today, before = now.filter(offset => offset > 0 && isAhead(offset)), exact = clocks.length ? minutes(explicitClockEvidence(message)) : null
  const at = isStart ? 0 : leads.length ? leads[0] : clocks.length ? before.find(offset => exact !== null ? ((start - offset) % 1440 + 1440) % 1440 === exact : ((start - offset) % 720 + 720) % 720 === clocks[0] % 720)
    // Sin decir cuándo: el aviso del que se hablaba, o el primero.
    : again && kept.length && isAhead(kept.at(-1)[0]) ? kept.at(-1)[0] : before.length ? Math.max(...before) : now.length ? 0 : undefined
  // Un aviso que todavía no tiene lo pone el camino de siempre.
  if (at === undefined || !now.includes(at) || !isAhead(at)) return null
  const offsets = [...now].sort((one, other) => other - one), notes = notesFor(offsets, kept, [at, note]), whole = notes[offsets.indexOf(at)]
  return whole.length <= 120 ? { offsets, notes, told: saidOf({ time: time ?? target.time }, at, whole), note, isHere: asked.isHere || isItsOwn, isStart, isTrip: isCut && !isStart, isEvery: /\b(?:cada vez|siempre)\b/.test(flat(said1)), isElse: ELSE.test(flat(note)) && !asked.isHere && !isStart && !leads.length && !clocks.length, isAgain: again, isThing: asked.isThing, isAlone: asked.isHere ? !asked.isLoose : BRINGS.test(flat(note)) } : null
}

/** «No me dejes olvidar», «que no se me pase», «no quiero olvidarme de». */
const FORGETS = /\bno (?:(?:me|se|te|nos|dejes|que|quiero|quisiera|puedo|debo|vayas?|a) )*(?:olvid(?:ar(?:me|nos|l[oa]s?)?|en?|es)|(?<=\bse (?:me|nos) )(?:pasen?|escapen?))\b/
/** «Recuérdame…», «no me dejes olvidar…», «ponme un aviso de…». */
const REMINDS = new RegExp(`\\b(?:recuerd|avis|acuerd)[ae](?:me|nos|te)\\b|\\b(?:me|nos) (?:recuerd|avis|acuerd)(?:as|es|a|e)\\b|\\b(?:me|nos) (?:puedes|podrias|vas a) (?:record|avis|acord)ar\\b|\\b(?:record|avis)ar(?:me|nos)\\b|\\bpon(?:me|nos|le)? (?:un |el )?(?:aviso|recordatorio)\\b|${FORGETS.source}`)
/** Pide otra cosa: otra forma de avisar, que no le avise, que la cambie, o que se la cuente. */
const OTHERWISE = /\b(?:(?:ya no|no|dej[ae]|dejes|sin) (?:(?:de|me|nos|lo|la|quiero|que) )*(?:recuerd|avis|acuerd|record)|(?:gracias )?por (?:record|avis)|no (?:tengo|tenemos|voy|vamos|hay|va|puedo|es|era|fui|haga|hacer|ir)\b|(?:despues|cuando|apenas|horas?|min|minutos?|rato|ratito|media|alarma|despertador|tod[oa]s|cada|solo|solamente|nomas|otr[oa]s?|mejor|donde|quien|como|cual|porque|por que|de que (?:era|es|va|iba|se|trat\w*)|si)\b|(?:agend|anot|apunt|agreg|anad|crea|program|guard|muev|mov|cambi|atras|adelant|posterg|reagend|borr|elimin|cancel|quit|sac[ao]|sacar|marc|complet|corr[ae]|pasa(?!d)|despiert|ayud|busc|dime|cuent))/
const WONDERS = /(?<!\p{L})(?:qué|cuál(?:es)?|quién(?:es)?|dónde|cómo|cuándo|cuánt[oa]s?)(?!\p{L})/iu
/** «La clase de yoga» es el yoga. */
const KIND = /^(?:clase|cita|sesio|reuni|turno|event|activ|tema|tarea|pendi)$/, ITS_KIND = /^(?:clase|cita|sesio|reuni|turno|event|activ)$/
/** «No quiero faltar», «hola», «gracias»: no nombra nada. */
const SO = /\b(?:(?:no (?:quiero|puedo|debo)|sin) (?:faltar?|llegar tarde|perdermel[oa])|es (?:muy |super )?importante|que no se me olvide(?=\s*(?:[,.!]|$)))/g
const POLITE = /^(?:(?:y|ya|hola|oye|ey|focus|buen[oa]s?|dias|tardes|noches|muchas|mil|gracias|porfa|porfis|por favor|porfavor|listo|eso|dale|ok|nada mas)[ ,.!?¿¡]*)*$/
/** «Avísame cuando empiece el yoga», «a la hora del yoga»: a esa hora ya avisa. */
const AT_START = /\b(?:para |pa )?(?:(?:cuando|apenas) (?:ya )?(?:empiece|empieza|comience|comienza|parta|sea|vaya a empezar)|al (?:empezar|comenzar|iniciar)|a la hora de)(?=l? )/
/** «En la mañana», «esta noche»: si no es cuando ocurre, dice cuándo avisarle. */
const PART = /\b(?:(esta) |(?:en|por|a|de) la |(la) )(manana|tarde|noche|madrugada)(?: (?:antes|anterior|previa))?\b|\bal? (mediodia)\b/, HOURS = { manana: [5, 12.5], tarde: [12, 20.5], noche: [19, 29], madrugada: [0, 7], mediodia: [11.5, 14.5] }
/**
 * Lo que ya está guardado y pide que le recuerde, sin pedir nada más: «recuérdame el yoga», «no me dejes olvidar lo del pan». `lead` o `isAt`: dijo
 * cuánto antes o a qué hora; `isBefore`, solo «antes». Una lista vacía si es otra cosa o si no se sabe de cuál habla. `events`: lo que viene, en orden.
 * `chosen`: la que eligió la IA, para «la clase» o «la cita». `isStart`: pide el aviso de cuando empieza.
 */
export function savedReminded({ message, events, tasks, history = [], today, chosen = null }) {
  const text = String(message || '').normalize('NFC'), whole = flat(text), none = { items: [] }, leads = leadsIn(whole), clocks = clockMentions(text)
  const said = whole.replace(SO, ' ').replace(FORGETS, ' ').replace(AT_START, ' ').replace(/\bla hora del?\b/g, ' ').replace(WHEN, ' '), isToo = /(?:^|\s)(?:tambien|igual|ademas)(?=\s|$|[,.])/.test(whole)
  // «Sacar la basura», «Pagar la cuenta»: ese verbo es del nombre de lo que ya está, y no un pedido.
  const mine = stems(text), itsWords = new Set([...events, ...tasks].filter(item => { const its = stems(item.title || item.label); return its.length && its.every(stem => mine.includes(stem)) }).flatMap(item => flat(String(item.title || item.label)).split(/[^a-z0-9ñ]+/)).filter(word => word.length > 3 && !/^(?:cuando|cada|solo|otr[oa]s?|mejor|donde|quien|como|tod[oa]s?|despues|media|alarma|despertador)$/.test(word)))
  const asked = said.split(' ').filter(word => !itsWords.has(word.replace(/[^a-z0-9ñ]/g, ''))).join(' ')
  if (text.length > 160 || !REMINDS.test(whole) || OTHERWISE.test(asked) || WONDERS.test(text) || leads.length + clocks.length > 1 || isToo && TOLD.test(lastTurn(history).join('\n'))) return none
  const found = partsOf(flat(withoutCourtesy(text)).replace(SO, ' ').replace(AT_START, ' ')).flatMap(part => {
    const named1 = value => stems(value).filter(stem => !/^(?:olvid|escap|pasen|vaya|puedo|debo)/.test(stem)), all = named1(part.text), own = all.filter(stem => !KIND.test(stem)), named = own.length ? own : all, days = daysNamed(part.text, history, today)
    if (!named.length) return POLITE.test(part.text) ? [] : [null]
    // «El yoga con Fran» es «Yoga»; «la cena con Leo» no es «Cena con Pía».
    const [bare, ...beside] = part.text.split(/ con (?=[a-z]+(?: y [a-z]+)?\W*$)/), alone = beside.length ? named1(bare) : []
    const fits = list => list.filter(item => { const title = item.title || item.label, its = stems(title); return (!days.length || days.includes(item.date)) && (named.every(stem => its.includes(stem)) || alone.length > 0 && !/ con /i.test(title) && alone.every(stem => its.includes(stem))) })
    const some = [...fits(events), ...fits(tasks)], picked = !some.length && !own.length && all.every(stem => ITS_KIND.test(stem)) && events.find(event => event.id === chosen)
    return [picked || (new Set(some.map(item => flat(String(item.title || item.label)))).size === 1 ? some[0] : null)]
  }), items = [...new Set(found)]
  if (!items.length || items.includes(null)) return none
  const [, isThis, isNight, ofDay, noon] = !clocks.length && whole.match(PART) || [], span = HOURS[ofDay || noon]
  if (isNight && / (?:antes|anterior|previa)\b/.test(whole) || span && !items.every(item => { const at = minutes(item.time) / 60; return item.time && (!isThis || item.date === today) && (at >= span[0] && at < span[1] || at + 24 < span[1]) })) return none
  // «El yoga de las 7» dice cuál; «el yoga a las 6», a qué hora le avisa.
  const isIts = clocks.length > 0 && items.some(item => item.time && minutes(item.time) % 720 === clocks[0] % 720)
  if (leads.length || clocks.length && !isIts) return items.length > 1 || !items[0].title || clocks.length && /\b(?:tengo|tenemos|hay|es|voy|vamos|toca)\b/.test(whole) ? none : { items, lead: leads[0] ?? null, isAt: clocks.length > 0 }
  return { items, lead: null, isAt: false, isBefore: /\bantes\b/.test(whole), isStart: AT_START.test(whole) }
}

const DROPS = /\b(?:ya no|no)\b[^,.;]{0,24}\b(?:hacen? falta|falta|necesit[oa]\w*|recuerdes|avises|llevo|llevar(?:e|la|lo|las|los)?|quiero)\b|\b(?:quit|sac|borr|elimin|olvid)(?:a|ar|e|es)(?:me|te|le|l[oa]s?)?(?: de)?\b/
const THING = '((?:el |la |los |las |una? |unos |unas |mis? )?[a-z0-9 ]{2,40}?)', START = '^(?:(?:y|oye|no|mejor|ah|entonces|porfa)[, ]+)*', CARRY = '(?:(?:que )?(?:lleve|llevo|llevar|llevare|eche|echar|traiga|traer) )?', CLOSE = '(?: (?:en|del|al) (?:el |ese )?aviso(?: [a-z ]{2,40})?)?[,. ]*(?:porfa|por favor|gracias)?[.! ]*$'
/** «Cambia la toalla por el mat», «en vez de la toalla, el mat», «ya no hace falta la toalla, mejor el mat». */
const SWAPS = [`${START}(?:cambi|reemplaz)[ae]r?(?:me|le|la|lo)?(?: lo de)? ${THING} por ${THING}`, `${START}en (?:vez|lugar) de ${CARRY}${THING},? (?:mejor )?(?:recuerdame |que me recuerdes |que diga )?${CARRY}${THING}`,
  `${START}(?:ya )?no (?:es |era |hacen? falta |necesito |voy a |quiero )?${CARRY}${THING},? (?:sino|es|era|mejor)(?: recuerdame)? ${CARRY}${THING}`].map(rule => new RegExp(rule + CLOSE, 'd'))
/** «Que no se me olvide la toalla» insiste, y no la quita. */
const INSISTS = /\bno\b[^,.;]{0,24}\bolvid|\b(?:me acuerdo|acordarme|recuerdo)\b/
/** «Ya no hace falta la toalla», «quita lo de la toalla», «cambia la toalla por el mat»: de qué aviso, y qué queda. */
export function dropsFromNotice({ message, events, others = [], alerts, history = [], build }) {
  const text = String(message || '').normalize('NFC'), said = flat(text), swap = SWAPS.map(rule => said.match(rule)).find(Boolean), now = swap && !ORDERS.test(swap[2]) && !NOTHING.test(swap[2]) && !clockMentions(text).length ? tidy(text.slice(...swap.indices[2])) : '', named = stems(now ? swap[1] : text)
  if (!alerts || !build || said.length > 120 || /[?¿]/.test(said) || INSISTS.test(said) || !named.length || !now && (!DROPS.test(said) || asksMore(text, () => false))) return null
  // «Quita lo de la toalla del yoga»: el yoga dice de cuál, y no es lo que se quita.
  const ownOf = event => { const title = stems(event.title); return named.filter(stem => !title.includes(stem)) }
  const found = events.filter(event => minutes(event.time) !== null && !event.alarm).flatMap(event => notesOf(event, { history, build }).filter(([, note]) => stems(note).some(stem => ownOf(event).includes(stem))).map(([offset, note]) => ({ event, offset, note })))
  if (!found.length || new Set(found.map(({ note }) => note)).size > 1) return null
  const [{ event, offset, note }] = found, own = ownOf(event)
  // Lo que se nombra es otra cosa guardada: esa es la que se quita.
  if (others.some(title => { const words = stems(title); return title !== event.title && words.length > 0 && words.some(word => own.includes(word)) })) return null
  const kept = notesOf(event, { history, build }), offsets = [...offsetsNow(event, alerts)].sort((one, other) => other - one)
  if (!offsets.includes(offset)) return null
  // «Quita el aviso de la toalla» no quiere ese aviso; los demás siguen.
  if (/\b(?:quit|sac|borr|elimin)[a-z]* (?:el|ese|mi) (?:aviso|recordatorio) (?:de|para|que|con) /.test(said) && kept.filter(([at]) => at === offset).length === 1 && stems(note).filter(stem => own.includes(stem)).length === own.length) {
    const start = minutes(event.time), at = start - offset, rest = offsets.filter(one => one !== offset)
    return { event, offsets: rest, notes: notesFor(rest, kept.filter(([one]) => one !== offset)), told: `Ya no te aviso ${at >= 0 ? `a las ${String(Math.floor(at / 60)).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}` : 'el día antes'}.` }
  }
  // «Llevar la toalla y agua», y ya no hace falta el agua: queda la toalla.
  const verb = note.slice(0, verbIn(note).length), items = note.slice(verb.length).split(/\. /).flatMap(itemsOf), stay = items.filter(item => !stems(item).some(stem => own.includes(stem)))
  if (now) { const at = items.findIndex(item => !stay.includes(item)), next = `${verb ? `${verb} ` : ''}${listed(items.map((item, index) => index === at ? now : item))}`, whole = verb ? next : next[0].toUpperCase() + next.slice(1)
    return at < 0 || whole.length > 120 ? null : { event, offsets, notes: notesFor(offsets, kept.map(([one, text1]) => one === offset ? [one, whole] : [one, text1])), told: saidOf(event, offset, whole) } }
  const left = stay.length && stay.length < items.length ? stay.map((item, index) => index || !verb || verbIn(item) ? item : `${verb} ${item}`).join(' y ') : '', gone = left ? items.filter(item => !stay.includes(item)).join(' y ') : note
  return { event, offsets, notes: notesFor(offsets, kept.map(([at, text]) => at === offset ? [at, left] : [at, text]).filter(([, text]) => text)), told: left ? saidOf(event, offset, left) : `${saidOf(event, offset, gone, true)} Te aviso igual.` }
}
