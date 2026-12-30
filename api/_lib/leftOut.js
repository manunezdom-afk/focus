// «La reunión es a las 4 y anota comprar leche», y la IA devolvió solo lo primero: se guardaba eso, y de lo otro nadie decía nada.
// Se busca la parte del mensaje que pide algo y que no salió en nada: ni en lo que la IA citó, ni en lo que hizo, ni en lo que contesta.
// Ante cualquier duda, no falta: sirve para leerlo otra vez y, si tampoco así, para preguntar con las palabras de la persona.
import { openDrafts } from './novaPendingReview.js'
import { isAsking, isTelling } from './askedApart.js'
import { clockMentions, clockRanges, explicitClockEvidence } from './novaCaptureEvidence.js'
import { daysNamed } from './dayAsked.js'
import { MARKS_EVENTS, names, tellsDone } from './doneAsk.js'
import { labelsOf } from './numbered.js'
import { beforeOffsets } from './novaTemporalEvidence.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()
const FILLER = '(?:(?:oye|hola|y|e|pero|ah|eh|ya|ok|okay|bueno|dale|listo|focus|ademas|tambien|porfa|porfis|por favor|por fa|de paso|entonces|ahora|luego|despues|igual|al final|por ultimo|gracias|te pido que|quiero que|necesito que|me puedes|puedes|podrias|me podrias)[\\s,.:]+)*'
const DAY = '(?:hoy|pasado manana|manana|(?:este |el |proximo |el proximo )?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)(?: \\d{1,2})?|el \\d{1,2}(?: de [a-z]+)?)'
/** «Mañana a las 9…», «en una hora…», «el jueves…»: cuándo, antes de decir qué. */
const WHEN = `(?:(?:${DAY}|a las? \\w+(?::\\d{2})?(?: y (?:media|cuarto))?|(?:en|dentro de) \\w+ (?:minutos?|horas?|dias?|semanas?)(?: mas)?|en la (?:manana|tarde|noche)|temprano)[\\s,]+)*`
/** Pide algo nuevo: «anota…», «recuérdame…», «que no se me olvide…», «tarea: …». «Avísame si se cruza» o «recuérdame qué tengo» consultan, y «agéndalo» es lo de antes. */
const NEW = new RegExp(`^${FILLER}${WHEN}(?:(?:que )?no (?:se me|me) (?:olvide|olvides|dejes olvidar)|(?:nueva |nuevo )?(?:tarea|recordatorio|evento|pendiente|nota) ?:|(?:agenda|agendar|anota|anotar|apunta|apuntar|agrega|agregar|anade|anadir|crea|crear|programa|programar|pon|recuerda|recordar|acuerda|avisa|avisar|despierta)(?:me|nos)?\\b(?! (?:que|si|cuant[oa]s?|cual(?:es)?|como|donde|quien|cuando|a que|con (?:tiempo|anticipacion|calma))\\b(?! (?:tengo que|tenemos que|hay que|debo|debemos|[a-z]+[ae] (?:a|al|el|la|los|las|un|una|mi|mis)\\b))))`)
/** «Tengo que pagar la luz», «comprar leche»: algo por hacer, si no es el motivo de otra cosa. */
const MUST = new RegExp(`^${FILLER}${WHEN}(?:(?:tengo|tenemos|hay) que |(?:me falta|debo|necesito) )?(?!(?:ayer|mujer|lugar|celular|taller|familiar|hogar|bar|mar|descartar|aplicar|guardar)\\b)(?:[a-z]{2,}(?:ar|er|ir)(?:l[eoa]s?|me|se)?|ir)\\b`)
const VERB = '(?:muev[ae]|mover|pas[ae]|pasar|cambi[ae]|cambiar|corr[ea]|correr|atras[ae]|adelant[ae]|posterg(?:a|ue)|reagend[ae]|borr[ae]|borrar|elimin[ae]|eliminar|cancel[ae]|cancelar|quit[ae]|quitar|sac(?:a|ar)|dej[ae]|dejar|pon)'
/** De algo guardado: «mueve el yoga», «el yoga muévelo al jueves», «se canceló la reunión», «me cambiaron el dentista», «la cena es en Valparaíso», «ya no voy a yoga». */
const CHANGE = new RegExp(`^${FILLER}(?:mejor )?(?:me )?${VERB}(?:me)?(?:l[oa]s?)?\\b|\\b(?:mueve|muev|pasa|cambia|corre|atrasa|adelanta|posterga|borra|elimina|cancela|quita|saca|deja|pon)(?:me)?l[oae]s?\\b|\\b(?:se|me|nos)(?: l[oa]s?)? (?:cancel|suspend|corri|atras|adelant|cambi|pas|movi|poster)[a-z]*(?:o|aron|eron)\\b|\\b(?:es|era|sera|va a ser|queda|quedo) (?:tambien |ahora |mejor )?(?:con|en|por (?:zoom|meet|teams|telefono|video)|para|a las?|el|hoy|manana|pasado|urgente|importante)\\b|\\b(?:dura|que dure|que sea|termina)\\b|\\bya no (?:voy|vamos|va|hay|tengo|puedo)\\b|\\bno me avis`)
/** «Yoga a las 8 mejor», «el inglés a las 7»: empieza por lo que nombra. «En el dentista a las 12» solo ubica otra cosa. */
const PLACES = /^(?:antes|despues|luego|durante|para|pa|en|a|al|desde|hasta|con|sin|cerca|por|porque|cuando|donde|que|como|entre|igual|tipo)\b/
/** «No, mejor», «si llueve», «olvídalo»: eso ya no se pide, o depende de otra cosa. */
const NOT_ASKED = /\b(?:nunca|ni|tampoco|espera|olvida(?:lo|la|te)|perdon|digo|si|ojala|quizas?|tal vez|capaz|a lo mejor|puedo|podemos|podria|seria|estaba|tenia|era|fue)\b|(?<!\bya )\bno\b(?! (?:se me|me (?:olvide|dejes|avis)))/
const RETRACTED = /\bno,|\b(?:no no|espera|perdon|digo|mejor no|me equivoque|olvidalo|mentira|en vez|en lugar)\b/
/** «Ya no voy al yoga», «quita el dentista»: que ya esté a esa hora no lo cumple. */
const DROPS = /\b(?:borr|elimin|cancel|quit|suspend|sac(?:a|ar|al[oa])\b)|\b(?:ya no|no me avis)/
/** «Listo el pan», «el informe ya está», «mandé el informe»: lo da por hecho, como `tellsDone` y además en corto. */
const didIt = (part, title) => {
  const said = norm(part), [verb = ''] = norm(title).match(/^[a-z]{3,}(?=(?:ar|er|ir)\b)/) || []
  // «Fui donde el gásfiter» no es «Llamar al gásfiter»: sin su verbo, solo en corto.
  return tellsDone(part) && names(title, said) === 2 || /^(?:(?:y|ya) )*list[oa]s? (?:el|la|los|las|lo del?)\b/.test(said) || /\bya (?:esta|estan|quedo|quedaron)(?: (?:list|hech)[oa]s?)?\W*$/.test(said)
    || !!verb && (String(part).toLowerCase().normalize('NFC').match(/(?<!\p{L})\p{L}+[éí](?!\p{L})/gu) || []).some(word => norm(word).startsWith(verb.slice(0, 4)) && norm(word).length <= verb.length + 2)
}
const STOP = new Set(('hola oye focus porfa porfis favor gracias dale bueno mejor entonces tambien ademas despues antes para pero como cuando donde porque quiero quisiera necesito tengo tenemos tiene tener hacer hago haga que con del los las una uno unos unas por mis sus tus esta este esto estos estas ese esa eso esos esas aquel algo nada solo otra otro otras otros misma mismo mucho poco bien igual listo lista cosa cosas nomas asi poh pos tipo ahi aqui alla cada todo toda todos todas siempre dia dias semana semanas mes meses ano finde hora horas hrs media cuarto minuto minutos min mins rato ratito hoy manana ayer pasado lunes martes miercoles jueves viernes sabado sabados domingo domingos proximo proxima tarde noche madrugada mediodia medianoche temprano tempranito primero segundo dos tres cuatro cinco seis siete ocho nueve diez once doce quince veinte treinta enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre aviso avisos alarma alarmas recordatorio recordatorios evento eventos tarea tareas nota agenda calendario prioridad pendiente pendientes olvide olvides olvidar dejes hay desde hasta entre sobre mas menos dentro ir voy vamos sea son fue era ser estar estoy puedes podrias tiempo').split(' '))
const VERBS = /^(?:agend|anot|apunt|agreg|anad|recuerd|record|acuerd|avis|despiert|despert|pon(?:er|me|le|lo|la|ga|gas)?$|crea|program|guard|muev|mov|pas(?:a|ar|al[oa]|e)$|cambi|corr(?:e|er|el[oa])$|atras|adelant|posterg|reagend|borr|elimin|cancel|quit|sac(?:a|ar|al[oa])$|dej|marc|complet)/
/** Lo que nombra: «llamar a mi hermana» → «llama», «herma». */
export const stems = text => [...new Set((norm(text).match(/[a-z0-9ñ]{3,}/g) || []).filter(word => !STOP.has(word) && !VERBS.test(word) && !/^\d+$/.test(word)).map(word => word.slice(0, 5)))]
const JOINT = /([.;!?\n]+(?!\d)|,(?!\d)|\s+(?:y|e|pero|además|ademas)\s+(?!(?:media|cuarto|pico|\d{1,2}|un|una|dos|tres|cinco|diez|quince|veinte)\b))/iu
/** Las partes, cada una con el signo que la cierra: «¿cierto?» pregunta. `from` y `to`: dónde está en el mensaje. */
export const partsOf = message => {
  const cut = String(message).split(JOINT), found = []
  for (let i = 0, at = 0; i < cut.length; i += 2) {
    if (/[\p{L}\d]/u.test(cut[i])) found.push({ text: cut[i].trim(), ends: cut[i + 1] || '', from: at + cut[i].length - cut[i].trimStart().length, to: at + cut[i].trimEnd().length })
    at += cut[i].length + (cut[i + 1] || '').length
  }
  return found
}
/** «Mañana médico a las 9», «cena con Pía el sábado a las 8»: con su hora, y sin verbo que lo pida. «Mañana entro a las 9» solo cuenta. */
const TIMED = new RegExp(`^${FILLER}${WHEN}(?:(?:tengo|tenemos|hay|el|la|los|las|un|una|mi|proximo|proxima)\\s+)*(?:veo a|vemos a|me junto con|nos juntamos con|quedamos con|medico|doctora?|dentista|oculista|psicolog[oa]|kine|terapia|peluqueria|veterinari[oa]|reunion|junta|entrevista|clases?|taller|curso|ensayo|control|cita|hora (?:con|al|en|de)|partido|almuerzo|cena|desayuno|cumpleanos|cumple|matrimonio|fiesta|concierto|vuelo|prueba|examen|certamen|yoga|pilates|natacion|entrenamiento|asado|visita|charla|seminario|presentacion)\\b`)
/** Lo que dice de un aviso, y no de qué es. «Para salir» y «para preparar el bolso» van con la actividad; «para llamar a Leo» es otra cosa. */
const OF_NOTICE = /^(?:empie|empez|comie|parta|parti|inici|termi|acabe|alarm|aviso|avise|recor|notif|media|cuart|horas?$|minut|rato|ratit|tiemp|antic|calma|punto|manan|noche|tarde|celul|telef|sonar|suene|dia|dias)/
const ERRAND = /^ (?:para|por si) (?:ir a |pasar a )?(?:llam|compr|pag|mand|envi|escrib|ped|retir|busc|recog|pas|confirm|termin|estudi|le|tom|reg|sac|lav|cocin|dej|entreg|contest|respond|agend|reserv|imprim)(?:ar|er|ir)\b/
/** Con «despiértame» o «avísame» al lado, lo demás puede ser solo el motivo. */
const REASON = /\b(?:despiert|avis|recuerd|acuerd|antes (?!del? \d)|desde|hasta|asi que|por eso|porque|para (?:llegar|salir|estar))/

/**
 * Lo primero que pide y no salió en nada, con sus palabras, o `null`. `cited`: lo que la IA citó de cada cosa. `made`: los nombres de lo que
 * hizo. `told`: lo que contesta. `items`: lo que ya está guardado; `isSo(item, texto)`: ya está como lo pide. `least`: cuántas partes hacen falta
 * para mirarlo; con una basta para saber si un texto pide algo.
 */
export function leftOut(message, { cited = [], made = [], told = '', items = [], isSo = () => false, isRung = null, ringsThen = () => false, isMade = () => false, isNotice = false, count = made.length, least = 2 } = {}) {
  const text = String(message || '')
  if (text.length > 1500 || RETRACTED.test(norm(text))) return null
  // «Mañana tengo ensayo a las 8, ¿cierto?»: ese «cierto» es de lo que va antes.
  const all = partsOf(text).reduce((list, part) => /^¿?(?:es |no es )?(?:cierto|verdad|no|o no|si|ya|ok)$/.test(norm(part.text)) && list.length ? [...list.slice(0, -1), { ...list.at(-1), ends: '?' }] : [...list, part], [])
  if (all.length < least) return null
  // Citar el mensaje entero para una sola cosa no dice de cuál habla: así quedaba callado lo que la IA olvidó. Ahí falta solo lo que se pide
  // con todas sus letras («recuérdame a las 9…») y a una hora en que no quedó nada.
  const every = cited.map(norm).filter(Boolean), isWide = quote => all.filter(part => quote.includes(norm(part.text))).length > 1, quotes = every.filter(quote => !isWide(quote)), wide = every.filter(isWide), seen = new Set(stems([...made, told].join(' . ')))
  // «Terminé la guía 1 y la guía 2», y marcó la 1: comparten el nombre, y la que falta es la 2.
  const counted = labelsOf([...cited, ...made, told].join(' . '))
  const kindOf = ({ text: part, ends }) => {
    // «Después del veterinario» dice cuándo, no qué; «avísame antes de la cena» sí. «Avísame para sacarlo» es de lo que ya nombró.
    const plain = norm(part), said = /\b(?:avis|recuerd|alarma)/.test(plain) ? plain : plain.replace(/\b(?:antes|despues|durante|cerca) del? .*$/, '').trim(), own = stems(said.replace(/\b[a-z]{2,}(?:ar|er|ir)l[oae]s?\b/g, ' '))
    // «Yoga a las 7, avísame a las 9 de la noche», y no quedó ningún aviso a esa hora: también faltó, aunque no nombre nada.
    if (own.every(stem => OF_NOTICE.test(stem)) && /\b(?:avis|recuerd|acuerd|notifi|alarma)/.test(said) && !DROPS.test(said) && !NOT_ASKED.test(said) && !isAsking(`${part}${ends}`) && (clockMentions(part).length === 1 || beforeOffsets(said).length === 1) && all.length === 2 && isRung && !isNotice && !isRung(part, seen) && !isMade(part)) return { kind: 'new' }
    if (!own.length || said.length > 160 || NOT_ASKED.test(said) || isAsking(`${part}${ends}`)) return null
    const itself = labelsOf(part), isOther = itself.some(({ noun }) => counted.some(label => label.noun === noun)) && !itself.some(({ noun, n }) => counted.some(label => label.noun === noun && label.n === n))
    if (quotes.some(quote => quote.includes(plain)) || !isOther && (own.some(stem => seen.has(stem)) || quotes.some(quote => plain.includes(quote) || stems(quote).some(stem => own.includes(stem))))) return null
    if (wide.some(quote => quote.includes(plain)) && (count >= all.length || !NEW.test(said) || isMade(part) || ringsThen(part))) return null
    const asks = NEW.test(said), hours = clockMentions(part).length + clockRanges(part).length, named = items.filter(item => item.title && !item.done && names(item.title, said))
    if (/\?/.test(ends) && !asks || !DROPS.test(said) && named.some(item => isSo(item, part))) return null
    if (named.length && didIt(part, named[0].title)) return { kind: 'done', title: named[0].title }
    if (asks && isRung?.(part, seen)) return null
    if (asks) return { kind: 'new' }
    if (named.length) return CHANGE.test(said) || !PLACES.test(said) && (hours || new RegExp(`\\b${DAY}\\b`).test(said)) ? { kind: 'change', title: named[0].title } : null
    if (isTelling(part) || REASON.test(norm(text))) return null
    return MUST.test(said) ? { kind: 'new' } : hours === 1 && TIMED.test(said) ? { kind: 'timed' } : null
  }
  // «Terminé la guía 1 y la guía 2», «anota leer el capítulo 7, el capítulo 8 y el 9»: a las otras les falta el verbo, que es el de la primera.
  // «La prueba 1 es el 5 y la 2 el 12»: le falta el nombre.
  let lead = null
  for (const [index, said] of all.entries()) {
    const [, number] = /(?:^|\s)(\d{1,3})\W*$/.exec(said.text) || [], [same] = labelsOf(said.text), theirs = lead && labelsOf(lead)[0]
    const whole = theirs && number && /\d{1,3}\W*$/.test(lead) && (/^(?:la|el) \d{1,3}$/.test(norm(said.text)) || /^(?:(?:la|el|los|las|mi) )?[a-zñ]{3,} \d{1,3}$/.test(norm(said.text)) && same?.noun === theirs.noun) ? lead.replace(/\d{1,3}(?=\W*$)/, number)
      : theirs && !same && /^la \d{1,3} /.test(norm(said.text)) ? said.text.replace(/^(\s*la)\s+(?=\d)/i, `$1 ${lead.match(/(\p{L}{3,})\s+\d{1,3}/u)?.[1]} `) : null
    const part = whole ? { ...said, text: whole } : said, found = kindOf(part)
    if (!whole && same) lead = said.text
    if (!found) continue
    // «Anota comprar pan y leche»: la leche va con el pan.
    let to = part.to
    for (let next = index + 1, joint = part.ends; next < all.length && /^(?:,|\s+[ye]\s+)$/i.test(joint); joint = all[next].ends, next++) {
      const more = all[next], said = norm(more.text)
      if (kindOf(more) || !stems(more.text).length || said.split(' ').length > 3 || CHANGE.test(said) || NEW.test(said) || clockMentions(more.text).length || stems(more.text).some(stem => seen.has(stem))) break
      to = more.to
    }
    return { ...found, text: part === said ? text.slice(part.from, to) : part.text }
  }
  return null
}

const minutes = time => { const [, hour, minute, half] = /(\d{1,2}):(\d{2})\s*([AP]M)?/i.exec(time || '') || []; return hour === undefined ? null : (Number(hour) % 12 + (half && /p/i.test(half) ? 12 : !half && Number(hour) >= 12 ? 12 : 0)) * 60 + Number(minute) }
/** «Ese», «el otro», «más corto»: habla de la propuesta en pantalla, aunque no la nombre. */
const OF_IT = /\b(?:otr[oa]s?|mism[oa]s?|es[aeo]s?|solo|solamente|bloques?|propuesta|plan|horario|resto|demas|mas (?:cort|larg)[oa]s?|mas (?:tarde|temprano))\b/
const LIMITS = /\b(?:descans|dorm|par|relaj|respir|sal|termin|acab|lleg|est|ten|hac|pod|empez|part|almorz|com|cen|desayun|levant|acost|estudi|repas|entren|trabaj|viaj|volv)(?:ar|er|ir)(?:me|se|l[oa]s?)?\b/
/**
 * Lo que faltó en esta respuesta, o `null`. `cited`: las citas del plan de donde salió. Con una propuesta en pantalla, `result` es lo que se entendió ahora,
 * antes de juntarlo con ella: «estudiar mejor a las 8 y anota comprar leche», y vuelve solo una de las dos.
 */
export function leftOutOf(body, result, cited = [], { todayISO = null } = {}) {
  const done = [...(result?.actions || []), ...(result?.proposed_actions || [])], isOpen = !!(body.pendingProposal || body.pendingReview)
  if (!done.length || body.part || result.shouldAskUser) return null
  const drafts = isOpen ? openDrafts(body, { today: todayISO }) : []
  if (!drafts) return null
  const blocks = drafts.filter(action => action.event).map((action, index) => ({ id: `propuesta-${index}`, ...action.event }))
  // El bloque que vuelve tal como estaba no cuenta como hecho: «muévelo a las 5 y anota comprar leche», y sigue a las 6.
  const stands = ({ event }) => !!event && blocks.some(block => norm(block.title) === norm(event.title) && block.date === event.date && minutes(block.time) === minutes(event.time) && (!event.endTime || minutes(block.endTime) === minutes(event.endTime)))
  const saved = [...(body.events || []).map(event => { const change = drafts.find(action => action.id === event.id)?.updates; return change ? { ...event, ...change, title: change.title || event.title } : event }), ...blocks, ...(body.tasks || [])], nameOf = id => saved.filter(item => item.id === id).map(item => item.title || item.label)
  const made = done.filter(action => !stands(action)).flatMap(({ id, event, task, updates, ...rest }) => [...nameOf(id), ...nameOf(event?.linkedEventId), JSON.stringify([event, task, updates, rest.memory, rest.content])])
  const marks = !body.iosBuild || body.iosBuild >= MARKS_EVENTS, items = saved.map(item => ({ title: item.title || item.label, date: item.date, time: item.time, done: item.done || item.completed || item.cancelled, isEvent: !!item.title }))
  const isSo = (item, part) => {
    const clocks = clockMentions(part).map(clock => clock % 720), days = daysNamed(part, [], todayISO)
    return clocks.length + days.length > 0 && (!clocks.length || clocks.includes(minutes(item.time) % 720)) && (!days.length || days.includes(item.date))
  }
  /** «Avísame a las 6 para salir», y el yoga de las 7 quedó avisando a las 6: ya está, aunque la IA no lo haya citado. Se decía «Me faltó esto…». */
  const alerts = done.filter(action => !stands(action)).flatMap(({ id, event, updates }) => {
    const item = event || { ...(body.events || []).find(other => other.id === id), ...updates }, at = minutes(item.time)
    return at === null ? [] : [{ at, offsets: Array.isArray(item.reminderOffsets) ? item.reminderOffsets : item.alarm ? [0] : body.alerts?.standard || [10, 0] }]
  })
  // La app pone sola «dos horas antes» cuando viene una sola actividad sin avisos.
  const itself = done.length === 1 && !!done[0].event && !Array.isArray(done[0].event.reminderOffsets) ? beforeOffsets(norm(body.message)).slice(0, 1) : []
  const ringsThen = part => {
    const plain = norm(part), exact = minutes(explicitClockEvidence(part)), around = exact === null ? 720 : 1440, clocks = clockMentions(part).map(clock => exact ?? clock % 720), leads = beforeOffsets(plain)
    return alerts.some(({ at, offsets }) => clocks.length ? clocks.every(clock => offsets.some(offset => ((at - offset) % around + around) % around === clock))
      : leads.length ? leads.every(lead => offsets.includes(lead) || itself.includes(lead)) : offsets.length > 0 && /\b(?:antes|a la hora|a esa hora|con (?:tiempo|anticipacion|calma)|en punto)\b/.test(plain))
  }
  // «Que me duche» quedó en el aviso como «Ducharme».
  const saysWhat = done.some(({ event, updates }) => (event || updates)?.reminderNotes?.some(Boolean))
  const isRung = (part, seen) => {
    const plain = norm(part), about = plain.replace(/ (?:para|por si)\b(?! las? \d).*$/, why => ERRAND.test(why) ? why : '')
    return /\b(?:avis|recuerd|acuerd|notifi|alarma|recordatorio)/.test(plain) && (saysWhat || !stems(about).some(stem => !seen.has(stem) && !OF_NOTICE.test(stem))) && ringsThen(part)
  }
  const found = leftOut(body.message, { cited, made, told: result.follow_up_question || '', items, isSo, isRung, ringsThen, count: done.length, isNotice: done.some(({ event }) => event && (event.alarm || event.icon === 'alarm')), isMade: part => { const clocks = clockMentions(part).map(clock => clock % 720); return clocks.length > 0 && clocks.every(clock => alerts.some(({ at }) => at % 720 === clock)) } })
  // Lo que cuenta mientras ajusta un plan («necesito descansar el sábado») es para armarlo, y no algo que anotar.
  if (isOpen && found && (OF_IT.test(norm(found.text)) || !NEW.test(norm(found.text)) && !['timed', 'change', 'done'].includes(found.kind) && LIMITS.test(norm(found.text)))) return null
  return found?.kind === 'done' && !marks && !items.some(item => item.title === found.title && !item.isEvent) ? null : found
}
/** Para leerlo otra vez. */
export const leftOutNote = left => left ? ` También pide esto, y faltó: «${left.text.slice(0, 160)}». Devuélvelo junto con todo lo demás.` : ''
/**
 * Si tampoco así, se dice con sus palabras. Con un «sí» se hace (`acceptedAsk`). Con otra pregunta o una propuesta en pantalla, ese «sí» ya
 * tiene dueño: solo se avisa, y la pregunta queda al final.
 */
export function tellsLeftOut(out, left, hasProposal = false) {
  // «Creo que me faltó una de las actividades. ¿Cuál era?»: es esta, y se dice con sus palabras.
  const asked = (out.follow_up_question || '').replace(/(?:Creo que m|M)e falt(?:ó una|aron algunas) de las actividades\. ¿[^?]*\?\s*/, '').trim(), isOpen = hasProposal || /\?/.test(asked) || out.proposed_actions?.length > 0, quote = left.text.replace(/[«»]/g, '').slice(0, 200)
  if (isOpen) return { ...out, follow_up_question: [`Me faltó esto: «${quote}». Dímelo de nuevo y lo hago.`, asked].filter(Boolean).join(' ') }
  return { ...out, follow_up_question: [asked, left.kind === 'done' ? `¿Marco también «${left.title}» como hecho?` : `Me faltó esto: «${quote}». ¿Lo hago?`].filter(Boolean).join(' ') }
}
