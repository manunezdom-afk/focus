// Los temas que la persona pidió seguir: su equipo, un artista, un torneo. La app los guarda como
// recuerdos con la clave «tema_…» (FollowedTopics.swift) y los mensajes del día miran uno por vez.
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
export const TOPIC_LIMIT = 5
export const isTopicKey = key => /^tema[_ ]/.test(norm(key))

/** «tema_colo_colo: Tema que sigues: Colo-Colo (equipo)» → «Colo-Colo (equipo)». */
export const followedTopics = (memories = []) => [...new Set(memories.map(line => (/^tema[_ ][^:]*:\s*(?:tema que sigues:\s*)?(.+)$/i.exec(String(line).trim()) || [])[1])
  .map(text => String(text || '').replace(/[*_`#[\]]+/g, '').replace(/\s+/g, ' ').replace(/[.\s]+$/, '').trim().slice(0, 80)).filter(text => text.length >= 2))].sort().slice(0, 6)
/** La app manda solo el que toca. Si llegan varios, uno por día y por turno. */
export function topicOfTheDay(memories, todayISO) {
  const topics = followedTopics(memories)
  return topics.length ? topics[Math.floor(Date.parse(`${todayISO}T00:00:00Z`) / 86400e3) % topics.length] : null
}

const happens = '(?:juegan?|jueguen?|tocan?|toquen?|salen?|salgan?|sacan?|saquen?|estren[ae]n?|anunci[ae]n?|vienen?|vengan?|lanzan?|lancen?|ha(?:y|yan?) (?:algun |algo |mas )?(?:partidos?|conciertos?|novedades|noticias|fechas?|entradas?|estrenos?|algo|carreras?|torneos?)|pas[ae]n? algo)'
const follow = new RegExp([
  String.raw`\b(?:quiero|puedes|podrias|me gustaria|necesito) (?:que (?:me )?sigas|seguir)(?: por mi)? (?:a|al|la|el|las|los|todo lo de)\b`,
  String.raw`(?:^|[.,;!?¡¿]\s*|\by )(?:sigue|sigueme|seguime|siguele)(?: por mi)? (?:a|al)\b(?! (?:las?|los) (?:\d|una\b))`,
  String.raw`\b(?:sigue|sigueme|seguir) (?:la|el|las|los)\b[^.]{0,30}\b(?:liga|copa|champions|mundial|nba|nfl|formula|f1|torneo|campeonato|seleccion|serie|equipo|banda|artista|libertadores|premier)\b`,
  String.raw`\bmantenme (?:al (?:dia|tanto)|informad[oa])\b`,
  String.raw`\b(?:avis(?:a|ar|as|es)(?:me)?|cuent(?:a|as|es)(?:me)?|contarme|dime|digas|escrib(?:e|es|as|ir)(?:me)?) (?:cuando|si|cada vez que)(?: \S+){0,4} ${happens}\b`,
].join('|'))
/** «Sigue a Colo-Colo», «avísame cuando juegue la Roja», «mantenme al tanto de Bad Bunny». */
export const asksToFollow = text => follow.test(norm(text))
/** «Deja de seguir a Colo-Colo», «ya no quiero seguir la NBA». */
export const stopsFollowing = text => /\b(?:deja(?:r)? de seguir|dejes de seguir|no (?:quiero (?:que )?)?(?:me )?(?:sigas|seguir)(?: mas)?|ya no sigas)\b/.test(norm(text))

/** Focus le dijo que ya sigue cinco y le preguntó cuál cambia. */
const askedWhich = history => { const last = history?.at?.(-1); return last?.role === 'assistant' && /\bsigo\b[^.]*\btemas\b/.test(norm(last.content)) && /\bcual\b/.test(norm(last.content)) }
/** Lo que el mensaje permite hacer con sus temas: seguir uno, dejar uno, o las dos cosas al cambiarlos. */
export function topicIntent(message, history = []) {
  const swaps = askedWhich(history)
  return { follows: swaps || asksToFollow(message), stops: swaps || stopsFollowing(message) }
}

/** El nombre como lo escribe la app, aunque la IA lo cuente de otra forma: «Sigues a los Lakers (equipo)». */
export const topicValue = value => `Tema que sigues: ${String(value || '').trim().replace(/^(?:tema que sigues:|(?:sigues?|seguir|quieres? seguir)(?: a| al)?)\s*/i, '').replace(/[.\s]+$/, '')}`
/** Al cambiar uno por otro, primero se deja el viejo: con cinco, la app no aceptaría el nuevo. */
export const forgetsFirst = actions => actions.some(action => isTopicKey(action?.memoryKey))
  ? [...actions].sort((one, other) => (other?.type === 'forget_memory') - (one?.type === 'forget_memory')) : actions
/** Ya sigue cinco y pide otro: la pregunta con que se le contesta, o null. */
export function whichTopicChanges(memories = []) {
  const topics = followedTopics(memories)
  return topics.length < TOPIC_LIMIT ? null : `Ya sigo ${topics.length} temas por ti: ${topics.map(topic => topic.replace(/ \([a-z]+\)$/, '')).join(', ')}. ¿Cuál cambio?`
}

const SAVE = 'save_memory, una acción por tema: memoryKey=tema_<nombre>, memoryValue=«Tema que sigues: <nombre> (<tipo>)», tipo equipo|artista|serie|juego|torneo, sin paréntesis si es otra cosa'
/** Va justo antes del mensaje, solo si viene al caso y la app sabe seguir temas. */
export function followNote(message, memories = [], history = []) {
  if (askedWhich(history)) return ` Si dice cuál de sus temas cambia→mode=chat_with_action con forget_memory del que deja (su memoryKey exacta de memories, tema_…) y ${SAVE} del que pidió antes; userConfirmationText="". Si no quiere cambiar ninguno, chat_only.`
  if (stopsFollowing(message)) return ' Si pide dejar de seguir un tema→mode=chat_with_action con forget_memory y su memoryKey exacta de memories (tema_…), sin pedir que confirme; userConfirmationText="". Si no lo seguías, dilo.'
  if (!asksToFollow(message)) return ''
  return ` Si pide que Focus siga algo público (equipo, artista, serie o película, videojuego, liga o torneo) o le avise cuando pase algo con eso→${SAVE}. Nombre completo como se conoce («la U»→Universidad de Chile). Nunca una persona de su vida. userConfirmationText="": Focus ya dice que lo seguirá y le escribirá. No digas fechas ni resultados: ahora no los sabes. Si además dio un día y una hora, es un evento, no un tema.`
}
