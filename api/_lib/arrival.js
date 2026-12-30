// «Reunión a las 4, tengo que llegar media hora antes»: son dos cosas y cada una tiene su hora. La IA a veces le
// restaba la media hora a la reunión, que quedaba guardada a las 3:30, y otras no anotaba que había que llegar antes.
// Aquí la actividad vuelve a su hora y la llegada va aparte, con la cuenta hecha por el servidor.
import { clockMentions, clockRanges, saysClock, saysEnd } from './novaCaptureEvidence.js'
import { beforeOffsets, temporalClauses } from './novaTemporalEvidence.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
// «Estar estudiando dos horas antes» es otra actividad, y «avísame para llegar 10 minutos antes», un aviso.
const arriving = String.raw`(?:llegar|llegando|lleg(?:o|ue|uemos|amos|ara|aramos|are|aremos)|estar(?:e|emos)?(?! (?:\w+(?:ando|iendo|yendo)|ocupad[oa]s?|libres?|disponibles?|pendientes?|atent[oa]s?)\b)|presentar(?:me|se|nos)|(?:me|nos) cit(?:o|an|aron))`
const leaving = String.raw`(?:salir|salgo|salga|salimos|salgamos|saldre|saldremos|irme|irnos|me voy|nos vamos|(?:me tengo|nos tenemos) que ir)`
const duty = String.raw`(?:(?:tengo|tenemos|tendre|tendremos|hay|habra) que|debo|debemos|deberia|quiero|queremos|necesito|necesitamos|me gustaria|prefiero)`
const alerts = /\b(?:avis|recuerd|acuerd|record|notific|alarma|despiert|despert)/
// «Media hora antes de las 9» ya dice la hora: no hay nada que restar.
const early = String.raw`\b(?:antes|de anticipacion|de antelacion)\b(?! de las? (?:\d|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)\b)`
const doing = [['Llegar', arriving], ['Salir', leaving]].map(([verb, pattern]) => ({ verb,
  first: new RegExp(String.raw`(?<!\bpara )\b${pattern}\b(.{0,60}?)${early}(.{0,40})`),
  after: new RegExp(String.raw`\b(?:minutos?|mins?|horas?|hrs?|h)(?: y (?:media|cuarto))? ${early} ${duty} (?:ya )?${pattern}\b(.{0,60})`) }))

/** Qué tiene que hacer antes y con cuántos minutos. `null` si no lo dijo, o si son varias llegadas distintas. */
export function arrivesEarly(message) {
  // «Trabajo de 9 a 6, pero salgo media hora antes» es irse del trabajo, no ir hacia él.
  const ends = clockRanges(message).length > 0 || /\b(?:hasta|termin(?!al(?:es)?\b)\w*|acab\w*)\b/.test(norm(message))
  const found = temporalClauses(message).flatMap(clause => {
    const minutes = beforeOffsets(clause)
    if (minutes.length !== 1 || /[?¿]/.test(clause)) return []
    for (const { verb, first, after } of ends ? doing.slice(0, 1) : doing) {
      const said = first.exec(clause), later = after.exec(clause)
      // «Tengo que estar a las 8, una hora antes de la operación»: la hora que dijo ya es la de llegar.
      if (said && clockMentions(said[1]).length) return []
      const parts = said && !alerts.test(said[1]) && !alerts.test(said[2].split(/[,.;]/)[0]) ? [said[1], said[2]] : later && !alerts.test(clause.slice(0, later.index)) ? [later[1]] : null
      if (parts) return [{ verb, minutes: minutes[0], clause, where: parts.map(part => destination(part, message)).find(Boolean) || null, ready: clause.match(/\bestar (list[oa]s?)\b/)?.[1] }]
    }
    return []
  })
  return found.length === 1 ? found[0] : null
}
/** «En el aeropuerto», «a la clínica»: adónde tiene que llegar, si lo dijo. */
function destination(text, message) {
  const [, place, article, bare] = text.match(/^\s*(?:(?:ahi|alla|aca|como|ya) )*((?:al|(?:a|en|hasta)(?: (el|la|los|las|mi|tu|su))?) ([a-z]{3,})(?: del? (?:(?:la|el) )?[a-z]{3,})?)/) || []
  if (!place || clockMentions(place).length || /\b(?:hora|tiempo|punto|menos|minimo|antes|media)\b/.test(place)) return null
  // «Llegar en ayunas», «en metro» o «a pie» no es un lugar; «a Valdivia» y «a clases», sí.
  if (!article && !place.startsWith('al ') && !/^(?:casa|clases?|urgencias|recepcion|porteria)$/.test(bare) && !(String(message).match(/\p{Lu}\p{L}+/gu) || []).some(word => norm(word) === bare)) return null
  return place.replace(/^(?:en|hasta) el /, 'al ').replace(/^(?:en|hasta) /, 'a ')
}

const she = /^(?:reunion|clase|cita|prueba|entrevista|charla|cena|comida|fiesta|misa|junta|hora|consulta|terapia|sesion|funcion|presentacion|capacitacion|conferencia|ceremonia|graduacion|licenciatura|boda|pelicula|obra|feria|exposicion|ayudantia|evaluacion|defensa|audiencia|asamblea|carrera|competencia|inauguracion|universidad|oficina|clinica|doctora|psicologa|kinesiologa|peluqueria)\b/
const he = /^(?:dentista|doctor|medico|kinesiologo|psicologo|oculista|gimnasio|partido|examen|control|concierto|ensayo|taller|curso|cumpleanos|almuerzo|desayuno|asado|matrimonio|turno|trabajo|colegio|vuelo|bus|tren|evento|torneo|campeonato|entrenamiento|congreso|seminario|show|recital|funeral|bautizo|certamen|cine|teatro|viaje|banco|hospital|aeropuerto|terminal)\b/
/** «Llegar a la reunión de ventas», «Salir al dentista»: cuando la IA no le puso nombre. */
export function titleFor({ verb, where, ready }, title, message) {
  if (ready) return `Estar ${ready}`
  const own = String(title).trim(), key = norm(own), going = own.match(/^(?:Ir|Hora) (al? .+)/i)?.[1]
  if (going) return `${verb} ${going}`
  // Con sus tildes, tal como lo escribió la persona.
  const written = String(message).match(/\p{L}+/gu) || [], words = (where || '').split(' ')
  if (where && !words.some(word => word.length > 3 && key.includes(word))) return `${verb} ${words.map(word => word.length > 3 && written.find(other => norm(other) === word) || word).join(' ')}`
  const lower = own.charAt(0).toLowerCase() + own.slice(1)
  return she.test(key) ? `${verb} a la ${lower}` : he.test(key) ? `${verb} al ${lower}` : `${verb} a ${String(message).includes(own.split(' ')[0]) ? own : lower}`
}

const minutesOf = time => { const part = /^(\d{1,2}):(\d{2})$/.exec(time || ''); return part ? Number(part[1]) * 60 + Number(part[2]) : null }
const clock = at => `${String(Math.floor(at / 60)).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}`
const heading = /^(?:llegar|llegada|estar|presentar\w*|salir|salida|ir|irme|irnos|entrar|entrada)\b/
const shares = (title, clause) => (norm(title).match(/[a-z]{4,}/g) || []).some(word => norm(clause).includes(word.slice(0, 5)))
/** Dijo llegar: «Salir al dentista» a la hora en que ya tiene que estar allá la haría llegar tarde. Y al revés. */
const named = (title, verb) => verb !== 'Llegar' ? title.trim().replace(/^llegar\b/i, 'Salir')
  : title.trim().replace(/^salir (?:(?:para|hacia) (el )?)?/i, (match, el) => el ? 'Llegar al ' : /(?:para|hacia) $/i.test(match) ? 'Llegar a ' : 'Llegar ')

/**
 * Deja la actividad a su hora y le anota la llegada (`arrival`), que se agrega al final, con la hora que quede.
 * `events` es lo que ya está en la agenda, `discussed` lo que se venía hablando, `starts` a qué hora empieza cada
 * una y `same`, si dos títulos son la misma actividad.
 */
export function settleArrival(actions, { message, events = [], discussed = [], starts = () => null, same = () => false }) {
  const said = arrivesEarly(message)
  if (!said) return actions
  const { minutes, verb, where, clause: arrives } = said, at = action => minutesOf(action.time)
  const spoken = hour => saysClock(message, clock(hour)) || clockRanges(message).some(range => range.from === hour % 720)
  // «Hay que estar 15 minutos antes», después de guardar la reunión: la reunión no se mueve.
  const moves = /\b(?:cambi|muev|mover|adelant|atras|corr[ea]|reprogram|modific)/.test(norm(message))
  actions = actions.map(action => {
    const event = !moves && action?.type === 'edit_event' && events.find(({ id }) => id === action.targetEventId)
    if (!event?.date || starts(event) === null || at(action) === null || action.dateISO && action.dateISO !== event.date || starts(event) - at(action) !== minutes || spoken(at(action))) return action
    return { ...action, type: 'create_event', targetEventId: null, title: titleFor(said, event.title, message), dateISO: event.date, durationMinutes: null, reminderOffsetMinutes: null, subtitle: null }
  })
  // Sin repetir a qué hay que llegar: es a lo único que se venía hablando.
  const lately = events.filter(event => discussed.includes(event?.id) && event.date && starts(event) !== null)
  const early = action => lately.length === 1 && !where && (Date.parse(lately[0].date) - Date.parse(action.dateISO)) / 60_000 + starts(lately[0]) - at(action) === minutes
  const timed = actions.filter(action => /^create_(?:event|reminder)$/.test(action?.type || '') && action.dateISO && at(action) !== null)
  // A las 3:30, que nadie dijo, y media hora después sí la dijo: esa es la hora de la actividad.
  const moved = timed.filter(action => {
    const title = norm(action.title), own = at(action) + minutes
    if (own >= 1440 || spoken(at(action)) || !spoken(own) || heading.test(title) && !/^ir\b/.test(title)) return false
    if (timed.some(other => other !== action && other.dateISO === action.dateISO && at(other) === own)) return false
    // Al hablar del dentista que ya tiene a las 4, «llevar los exámenes» a las 3:30 es otra cosa.
    if (events.some(event => event?.date === action.dateISO && !same(event.title, action.title) && shares(event.title, message))) return false
    return !shares(action.title, arrives) || temporalClauses(message).some(clause => saysClock(clause, clock(own)) && shares(action.title, clause))
  })
  // Ya está anotada, a la hora que dijo.
  if (timed.some(action => /^(?:llegar|estar|presentar\w*|salir)\b/.test(norm(action.title)) && spoken(at(action)))) return actions
  const arrivals = timed.filter(action => !moved.includes(action) && heading.test(norm(action.title)) && !spoken(at(action)))
  if (arrivals.length > 1) return actions
  const [arrival] = arrivals, rest = timed.filter(action => action !== arrival)
  const follows = action => { const gap = (Date.parse(action.dateISO) - Date.parse(arrival.dateISO)) / 60_000 + at(action) - at(arrival); return gap === minutes || gap > 0 && gap < 1440 && shares(action.title, arrival.title) }
  // «Mañana almuerzo con Leo, y al partido tengo que llegar antes»: el almuerzo no es lo que hay que alcanzar.
  const elsewhere = !!where && events.some(event => shares(event?.title, where)) && !shares(rest[0]?.title, where)
  const main = moved.length === 1 ? moved[0] : arrival ? rest.find(follows) : rest.length === 1 && rest[0].type === 'create_event' && rest[0].alert !== 'alarm' && !elsewhere ? rest[0] : null
  if (!main) return actions.map(action => action === arrival ? { ...action, title: named(action.title, verb), early: early(action) } : action)
  const back = moved.includes(main) ? minutes : 0, length = main.durationMinutes || 0
  const settled = { ...main, time: clock(at(main) + back),
    // «Termina a las 6»: el término no se corre con el comienzo.
    durationMinutes: back && length && saysEnd(message, main.time, length) ? Math.max(length - back, 0) : main.durationMinutes,
    // Anotado como aviso, sonaba justo a la hora en que ya había que estar allá.
    reminderOffsetMinutes: main.reminderOffsetMinutes === minutes && !alerts.test(norm(message)) ? null : main.reminderOffsetMinutes,
    subtitle: heading.test(norm(main.subtitle)) && /\bantes\b/.test(norm(main.subtitle)) ? null : main.subtitle,
    arrival: { minutes, title: arrival ? named(arrival.title, verb) : titleFor(said, main.title, message) } }
  return actions.filter(action => !arrival || action !== arrival).map(action => action === main ? settled : action)
}

const ASKS = ' Tiene que LLEGAR (estar, salir) antes de que empiece: son DOS create_event. La actividad va a SU hora, la que dijo, sin restarle nada; y otra, sin duración, a la hora en que tiene que llegar («Llegar a la reunión», «Estar en el aeropuerto»; «Salir a…» solo si lo que dijo es que sale antes). Si la actividad ya está en events, crea solo la segunda, sin ofrecerla. No lo pongas como aviso. Cuánto demora el camino no lo sabes: no inventes a qué hora salir; pregunta cuánto se demora.'
/** Va justo antes del mensaje, solo si viene al caso. */
export const arrivalNote = message => arrivesEarly(message) ? ASKS : ''
