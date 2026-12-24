// Conocer a la persona: qué le falta saber a Focus, cuándo está en esa charla y qué cambia con lo
// que ya sabe. La app usa los mismos temas y las mismas claves (AboutTopic en KnowMe.swift).
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()

export const TOPICS = Object.freeze([
  { id: 'ocupacion', about: 'a qué se dedica y qué estudia o en qué trabaja', ask: '¿A qué te dedicas: estudias, trabajas o las dos cosas?', category: 'academicContext', asks: /\b(?:dedicas|\best(?:udias|as estudiando)|trabajas)/,
    known: /\b(?:estudias|trabajas (?:en|de|como|para)|te dedicas|eres (?:estudiante|profesor\w*|enfermer\w*|medic\w*|abogad\w*|ingenier\w*|disenador\w*|periodista|vendedor\w*|contador\w*))\b/ },
  { id: 'lugar', about: 'en qué ciudad vive', ask: '¿En qué ciudad vives?', category: 'preference', asks: /\b(?:ciudad|donde (?:vives|estas viviendo)|en que (?:comuna|parte) vives)/, known: /\bvives en (?!(?:un|una|tu)\b|(?:(?:la|el) )?(?:casa|depto|departamento|edificio|pieza|residencia|campo|pareja|familia)\b)/ },
  { id: 'metas', about: 'qué quiere lograr en los próximos meses', ask: '¿Qué te gustaría lograr en los próximos meses?', category: 'projectContext', asks: /\b(?:lograr|\bmetas?\b|objetivo|proximos meses)/, known: /\b(?:quieres (?!evitar|que)|tu meta|te gustaria (?:lograr|aprender|terminar))/ },
  { id: 'energia', about: 'en qué momento del día rinde mejor', ask: '¿En qué momento del día rindes mejor?', category: 'schedulingRule', asks: /\b(?:rindes|energia|concentr\w+|productiv\w+)/,
    known: /\b(?:rindes|te concentras|prefieres (?:estudiar|trabajar|entrenar|hacer|ir)\b.*\b(?:manana|tarde|noche|temprano))\b/ },
  { id: 'horario', about: 'qué días y horas tiene siempre ocupados', ask: '¿Qué días y horas tienes siempre ocupados?', category: 'schedulingRule', asks: /\b(?:ocupad\w+|horarios?|turnos?)/, known: /\b(?:turnos?|trabajas de (?=\D{0,12}\d|lunes|noche|dia\b)|tienes (?:clases|ocupad\w+)|entras a|de lunes a)\b/ },
  { id: 'gente', about: 'las personas importantes de su vida y quién es cada una', ask: '¿Quiénes son las personas más importantes para ti?', category: 'personAlias', asks: /\b(?:personas|quien(?:es)?\b|familia|con quien)/,
    known: /\b(?:tus? (?:herman|mama\b|papas?\b|madre|padre|hij|polol|novi[oa]|pareja|espos|abuel|ti[oa]s?\b|prim[oa]s?\b|jef[ea])|tu (?:mejor )?amig[oa]\b|personas importantes)/ },
  { id: 'gustos', about: 'qué le gusta hacer cuando tiene tiempo', ask: '¿Qué te gusta hacer cuando tienes tiempo libre?', category: 'preference', asks: /\b(?:tiempo libre|te gusta(?!ria)|disfrut\w+|hobb\w+)/, known: /\b(?:te gustan?|te encantan?|disfrutas)\b/ },
  { id: 'ritmo', about: 'a qué hora se levanta y se duerme', ask: '¿A qué hora te levantas y a qué hora te duermes?', category: 'schedulingRule', asks: /\b(?:levant\w+|despiert\w+|duerm\w+|acuest\w+|acostarte)/, known: /\b(?:te (?:levantas|despiertas|duermes|acuestas)|levantarte|despertarte|dormirte|acostarte)\b[^.\n]{0,40}\d/ },
  { id: 'cuesta', about: 'qué le cuesta más en el día a día', ask: '¿Qué es lo que más te cuesta en el día a día?', category: 'preference', asks: /\b(?:cuesta|dificil|posterg\w+)/, known: /\b(?:te cuesta|se te olvida|postergas|dejas (?:todo )?para)\b/ },
  { id: 'libre', about: 'qué momento prefiere dejar siempre libre', ask: '¿Hay algún momento que prefieras dejar siempre libre?', category: 'schedulingRule', asks: /\b(?:(?:dejar|mantener)\b.*\blibres?|descansar)/, known: /\b(?:prefieres (?:dejar|no)|(?<!aire )(?<!tiempo )libres?)\b/ },
])
const byId = new Map(TOPICS.map(topic => [topic.id, topic]))
/** «gente_tomas» es del tema gente. */
export const topicOf = key => { const [name] = norm(key).split(/[_\s:-]/); return byId.get(name) || byId.get(`${name}s`) || null }
/** «Quieres levantarte a las 6», «te cuesta dormirte»: no es lo que hace. */
const wish = /\b(?:quieres|quisieras|te cuesta|te gustaria|tu meta|te propusiste|intentas|deberias)\b/
/** «Vives en Viña del Mar», y no «vives en una casa con patio» ni «quieres vivir en Madrid». */
export const tellsHome = value => /^(?:ahora |actualmente )?vives en /.test(norm(value)) && byId.get('lugar').known.test(norm(value))
/** La IA a veces guarda la hora de levantarse como horario: con su tema, la app la muestra donde va. */
export const memoryKeyFor = (key, value) => {
  const clean = norm(key).trim().replace(/[\s:-]+/g, '_'), rhythm = byId.get('ritmo').known.test(norm(value)) && !wish.test(norm(value))
  // «ritmo: Rindes mejor en la noche» es su energía: si no, la hora de levantarse quedaba sin preguntar.
  // Un solo lugar: «me mudé a Valdivia» reemplaza al de antes aunque la IA lo llame «ubicacion».
  if (tellsHome(value)) return 'lugar_ciudad'
  if (topicOf(clean)?.id === 'ritmo' && !rhythm && byId.get('energia').known.test(norm(value))) return clean.replace(/^ritmo/, 'energia')
  return rhythm && ['horario', 'ocupacion', undefined].includes(topicOf(clean)?.id) ? `ritmo_${clean.replace(/^(?:horario|ocupacion|otro)_?/, '') || 'dia'}` : clean
}
/** ¿Pide algo para su agenda, o solo cuenta cómo es su vida? */
export const asksForAgenda = text => /\b(?:agend|anot|apunt|recuerd|recorda|avisa|avisame|program|despierta|alarma|pon(?:me|lo|la)?\b|crea|agrega|anade|bloquea|reserva|organiza|hoy|manana\b|pasado manana|esta (?:tarde|noche|semana)|tengo que|debo\b|hay que|no (?:se me )?olvid|(?:el|este|proximo) (?:proximo )?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|\d{1,2})\b|para el)/.test(norm(text).replace(/\b(?:en|por|de) la manana\b|\bacordarme\b/g, ''))
/** Los recuerdos llegan como «clave: valor». Los anteriores a los temas se reconocen por lo que dicen. */
export const missingTopics = (memories = []) => TOPICS.filter(topic => !memories.some(line => covers(topic, String(line))))
// «Te gusta estar al aire libre» no contesta qué quiere dejar libre: con su tema en la clave, cuenta para
// ese. Solo lo que hace y sus horas se dicen juntos («eres enfermera y trabajas por turnos»).
const together = ['ocupacion', 'horario', 'ritmo']
function covers(topic, line) {
  const named = topicOf(line)?.id, said = norm(line)
  if (named === topic.id) return true
  if (named && !(together.includes(named) && together.includes(topic.id)) || topic.id === 'ritmo' && wish.test(said)) return false
  return topic.known.test(said)
}

// «Hazme preguntas para mi prueba» y «te cuento de mi semana» no hablan de ella: el «mí» cierra la frase.
export const asksToBeKnown = text => !/\bno (?:\w+ ){0,2}que me conozcas\b/.test(norm(text)) && /\b(?:me conozcas|conoceme|para conocerme|sepas mas (?:cosas )?(?:de|sobre) mi|(?:preguntame|hazme (?:unas |algunas )?preguntas?)\b.*\b(?:de|sobre|para) (?:mi|conocerme)|te cuento (?:de|sobre) mi|quiero contarte (?:de|sobre) mi)(?: vida)?(?=\s*(?:$|[,.;:!?)]|(?:mejor|para|y|mas|bien|un poco|de verdad|a fondo)\b))/.test(norm(text))
// Despedirse es casi todo el mensaje: «dormir lo suficiente» y «el otro día empecé a correr» contestan.
const closing = '(?:eso es todo|eso seria(?: todo)?|(?:no (?:quiero )?|sin )mas preguntas|nada mas|(?:con eso )?basta|(?:es |con eso es )?suficiente|(?:seguimos|sigamos|mejor) (?:despues|otro dia|manana)|otro dia|paremos|dejemoslo(?: (?:ahi|aqui))?|hasta (?:ahi|aqui)|no quiero seguir|me tengo que ir|gracias|chao|adios)'
const courtesy = '(?:ya|bueno|ok|okey|listo|dale|perfecto|muchas|mil|por (?:ahora|hoy|favor)|porfa|creo(?: que)?|focus|pero|mejor|no|si|mas|seguimos)'
const farewell = new RegExp(`^\\W*(?:${courtesy}\\W+)*${closing}(?:\\W+(?:${closing}|${courtesy}))*\\W*$`)
/** «Leer y cocinar, eso es todo» contesta y se despide a la vez. */
const stops = text => { const said = norm(text).trim(); return said.length < 400 && (farewell.test(said.slice(0, 90)) && said.length <= 90 || farewell.test((said.split(/[,.;\n]\s*/).filter(Boolean).at(-1) || '').slice(0, 90))) }
const LONGEST = 16, LONG_PAUSE = 12 * 3600_000
const lastQuestion = history => { const last = history.at(-1); return last?.role === 'assistant' ? (norm(last.content).match(/[^.!?¿\n]*\?/g) || []).at(-1) || '' : '' }
/** «¿Te lo agendo?», «¿a qué hora quieres que te avise?», «¿qué día es la prueba?»: contesta para su agenda.
 *  «¿A qué hora entrenas?» pregunta por una costumbre. */
const asksAboutAgenda = asked => /\b(?:agend|anot|avis|recuerd|program|reserv)/.test(asked)
  || /\b(?:a que hora|que dia)\b/.test(asked) && /\b(?:quieres que|es (?:la|el|tu)|hoy|manana|(?:el|este|proximo) (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|\d))\b/.test(asked)
const about = asked => TOPICS.filter(topic => topic.asks.test(asked)).map(topic => topic.id)
/** Los últimos mensajes ya no traen cómo empezó: se reconoce por lo que Focus viene preguntando. */
const isLongTalk = history => new Set(questions(history).flatMap(about)).size >= 3 && about(lastQuestion(history)).length > 0
/** ¿Está conociéndola? `null`, o en qué va la charla: 'starts', 'goes' o 'ends'. */
export function gettingToKnow(message, history = [], now = null) {
  if (asksToBeKnown(message)) return stops(message) ? null : 'starts'
  const from = history.findLastIndex(item => item?.role === 'user' && asksToBeKnown(item.content))
  if (from < 0 && !isLongTalk(history)) return null
  const since = history.slice(from + 1), asked = lastQuestion(since), said = since.filter(item => item?.role === 'user')
  // Sigue mientras lo último de Focus sea una pregunta. Si ofreció agendar algo, ya es otra conversación.
  if (!/\?\s*$/.test(since.at(-1)?.content || '') || !asked || asksAboutAgenda(asked) || said.length >= LONGEST || said.some(item => stops(item.content))) return null
  if (now && now - since.at(-1).at > LONG_PAUSE) return null
  return stops(message) ? 'ends' : 'goes'
}
const timeWords = /\b(?:a|de|del|la|las|el|al|como|tipo|en|por|y|o|media|cuarto|manana|tarde|noche|madrugada|dia|mediodia|medianoche|hrs?|am|pm|horas?|alrededor|hasta|desde|mas|menos|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|\d{1,2}(?::\d{2})?)\b/g
/** En esa charla, ¿lo que dijo es su vida o algo para su agenda? «Médico a las 4» y «comprar pan» son para
 *  anotar aunque Focus acabe de preguntar otra cosa; «a las 7» a «¿a qué hora entrenas?» es su vida. */
export function tellsAboutLife(message, history = [], hasTime = false) {
  const text = norm(message), topics = about(lastQuestion(history))
  if (/\b(?:me (?:levanto|despierto|acuesto|duermo)|entro|salgo|trabajo|estudio|entreno|juego|siempre|normalmente|suelo|todos los|todas las|los (?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)|de (?:lunes|martes) a)\b/.test(text)) return true
  if (hasTime) return topics.some(id => ['ritmo', 'horario', 'energia', 'libre'].includes(id)) || !/[a-z]{3}/.test(text.replace(timeWords, ' '))
  const errand = /^\W*(?:comprar|llamar|pagar|pasar|buscar|enviar|mandar|llevar|retirar|pedir|entregar|devolver|reservar|renovar|imprimir|cotizar|responder|contestar|agendar)\b/.test(text)
  // A «¿qué te cuesta más?» se contesta con verbos. A lo demás, «comprar pan» no contesta: decide la IA.
  return !errand || topics.includes('cuesta')
}
/** Lo que falta preguntar, sin insistir en lo que ya se preguntó en esta charla. */
const questions = history => history.filter(item => item?.role === 'assistant').flatMap(item => norm(item.content).match(/[^.!?¿\n]*\?/g) || [])
const unasked = (memories, history) => { const said = questions(history); return missingTopics(memories).filter(topic => !said.some(question => topic.asks.test(question))) }

/** Va justo antes del mensaje: cómo sigue la charla. */
export function knowMeNote(stage, { memories = [], history = [] } = {}) {
  const missing = unasked(memories, history), next = missing.slice(0, 4).map(topic => `${topic.id} (${topic.about})`).join('; ')
  if (stage === 'ends') return ' No quiere más preguntas. Si en este mensaje además contó algo de sí misma, guárdalo con save_memory; si no, mode=chat_only. En una o dos frases cálidas dile lo más útil que aprendiste de ella y en qué lo vas a usar. Sin preguntas.'
  const rules = ` Guarda con save_memory TODO lo que cuente de sí misma, una acción por dato y cada dato con su tema: metas, gustos, costumbres y lo que le cuesta también, aunque conteste con una palabra («cocinar»→gustos_cocinar «Te gusta cocinar»). Lo que cuenta de su vida se guarda, NO se agenda ni es una tarea: ni sus horas («me levanto a las 7»), ni sus metas («volver al gimnasio»), ni su semana. Solo si pide agendar o que le avisen, hazlo además. Un encargo o un compromiso suelto que no contesta tu pregunta («comprar pan», «llamar al banco», «médico a las 4») sí va a su agenda (sin día, es hoy) o a sus tareas, no a memories: hazlo y retoma tu pregunta. Usa tu pregunta anterior para entender respuestas cortas («en la mañana» a «¿cuándo rindes mejor?»→energia «Rindes mejor en la mañana»).`
  const ask = stage === 'starts' ? 'Preséntale la idea en media frase y haz la primera pregunta' : 'En userConfirmationText, SIEMPRE: una reacción humana y corta a lo que contó (sin repetirlo ni decir que lo guardaste) y tu pregunta siguiente'
  if (!missing.length) return ` Te está contando de su vida para que la conozcas.${rules} Ya sabes lo principal. En userConfirmationText: una frase con lo más útil que sabes de ella y UNA propuesta concreta que la acerque a lo que quiere, con día y hora de freeSlots según cuándo rinde; termina con «¿Te lo agendo?».`
  return ` Te está contando de su vida para que la conozcas.${rules} ${ask}: UNA sola, corta y concreta, terminada en «?», nunca de algo que ya está en memories ni repetida. Temas que faltan, en orden: ${next}. Si lo que acaba de contar da para un detalle que te sirva para ayudarla (qué días entrena, para cuándo es la meta, quién es alguien que nombró), pregunta eso una vez y sigue con el tema que falta. Si dice que no sabe o no quiere, pasa al tema siguiente sin insistir. No preguntes por salud, dinero, religión ni política. Habla de tú, cálida y simple, sin elogios exagerados.`
}
/** La IA a veces guarda y se queda callada: la charla sigue con la pregunta que toca. */
export const nextQuestion = ({ memories = [], history = [] } = {}) => unasked(memories, history)[0]?.ask || null

const minutes = text => { const [, hour, rest] = String(text).match(/(\d{1,2})(?::(\d{2}))?/) || []; return hour === undefined || +hour > 24 ? null : (+hour % 24) * 60 + +(rest || 0) }
/** Desde y hasta qué minuto ofrecerle cosas, según a qué hora se levanta y se duerme. */
export function dayHours(memories = [], [start, end]) {
  // Los sábados, «los lunes» y las vacaciones no son su día normal, y una meta no es su hora.
  const text = memories.map(norm).filter(line => !wish.test(line) && !/\b(?:fin(?:es)? de semana|lunes|martes|miercoles|jueves|viernes|sabados?|domingos?|feriados?|vacaciones)\b/.test(line.replace(/\b(?:lunes|martes) a (?:jueves|viernes|sabado|domingo)\b/g, ''))).join('\n')
  // «Te levantas temprano y te acuestas a las 11», «…y entras a las 8»: esa hora es de otra cosa.
  const hourOf = verb => text.match(new RegExp(String.raw`\b(?:${verb})\b(?:(?!\b(?:te (?:duermes|acuestas|levantas|despiertas)|dormirte|acostarte|levantarte|despertarte|entras|sales|trabajas|empiezas|tienes)\b)[^.\n]){0,40}?\b(?:las?|tipo) (\d{1,2}(?::\d{2})?)`))?.[1]
  const wake = minutes(hourOf('te (?:levantas|despiertas)|levantarte|despertarte')), bed = hourOf('te (?:duermes|acuestas)|dormirte|acostarte')
  // «Te acuestas a las 11» es de noche. «09:00» y «11:00» ya vienen en 24 horas.
  const sleep = /^(?:[7-9]|1[0-2])$/.test(bed || '') ? (+bed * 60 + 720) % 1440 : minutes(bed)
  // Un rato para partir el día, y otro para terminarlo. Un turno de noche no cabe en un solo tramo: queda lo normal.
  const from = wake !== null && wake >= 240 && wake <= 720 ? Math.min(Math.ceil((wake + 45) / 30) * 30, 780) : start
  const last = sleep === null ? null : sleep <= 180 ? 1440 : sleep >= 1200 ? sleep : null
  return [from, last === null ? end : Math.max(1140, Math.min(last - 60, 1380))]
}
