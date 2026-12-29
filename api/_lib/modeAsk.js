// Los modos por unos días: vacaciones, semana de pruebas y con calma. La app los guarda (FocusMode.swift):
// cambian cuánto escribe Focus, a qué hora y sobre qué. Aquí solo se entiende que lo pidió o lo contó
// conversando. Viajan con la clave «modo_…» y las fechas ya calculadas.
import { addCivilDays } from './dateContext.js'
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
export const isModeKey = key => /^modo[_ ]/.test(norm(key))
/** Más que esto no son unas vacaciones: igual que `FocusMode.longest`. */
export const LONGEST_MODE = 92

const kinds = [['vacaciones', /vacacion/], ['pruebas', /prueba|examen|estudi|finales/], ['calma', /calma|tranquil|descans|silenci|pausa/]]
const kindOf = key => kinds.find(([, words]) => words.test(norm(key).replace(/^modo[_ ]/, '')))?.[0] || null

const exams = '(?:pruebas|examenes|finales|certamenes|solemnes)'
const asks = new RegExp([
  String.raw`\bmodo (?:de |en )?(?:vacaciones|vacacion|semana de ${exams}|${exams}|estudio|calma|con calma|tranquilo|descanso|silencio)\b`,
  // Que está o estará de vacaciones, no que hable de ellas: «definir las vacaciones», «¿dónde voy de vacaciones?».
  String.raw`\b(?:estoy|toy|estamos|tamos|estare|estaremos|ando|andamos|andare|sali|salgo|salimos|saldre|me voy|nos vamos|me fui|parto|partimos|entro|empiezo|quedo|sigo) (?:\S+ ){0,3}?(?:de|en|a) (?:mis |nuestras )?vacaciones\b`,
  String.raw`\b(?:mis|nuestras) vacaciones (?:son|empiezan|parten|comienzan|duran|van|terminan|se alargan)\b`,
  String.raw`\b(?:alarg|extiend|exten|acort|cambi)\w* (?:\S+ ){0,2}?vacaciones\b`,
  String.raw`\b(?:estoy|toy|ando|estare|entro|empiezo|sigo) (?:\S+ ){0,3}?(?:en|con) (?:la |mi |una )?(?:semana de |epoca de |periodo de )?${exams}\b`,
  String.raw`\b(?:tengo|tendre|empieza|empiezan|comienza|comienzan|parte|parten|se viene|se vienen) (?:\S+ ){0,2}?(?:(?:semana|epoca|periodo) de ${exams}|${exams} toda la semana|(?:mis|las|los) ${exams})\b`,
].join('|'))
/** Por un tiempo dicho. «No me escribas más» es otra cosa: eso se apaga en Ajustes. */
const span = String.raw`(?:hoy|manana|hasta|por (?:unos|un|algunos|varios|\d+|dos|tres|cuatro|cinco)|(?:est[ae]|el|la|todo el|toda la|unos|un par de|algunos) (?:dias?|semana|finde|fin de semana|mes|rato))`
const quiet = new RegExp([
  String.raw`\bno (?:me |quiero que me )(?:escrib|habl|mand|molest|propon|envi|interrump)\w*\b[^.!?]{0,60}\b${span}\b`,
  String.raw`\b(?:dejame|quiero estar|necesito estar) (?:tranquil[oa]|en paz|descansar|sol[oa])\b[^.!?]{0,40}\b${span}\b`,
  String.raw`\b(?:quiero|necesito|dame) (?:unos|un par de|algunos|dos|tres) dias (?:de (?:calma|descanso|silencio|paz)|tranquil[oa]s|sin (?:mensajes|que me escribas|avisos|propuestas))\b`,
].join('|'))
/** Pregunta por un lugar, un precio o una fecha: habla de vacaciones, no las empieza. */
const only = /\b(?:donde|que lugar|cuanto (?:cuesta|vale|sale)|recomiend\w*|ideas?|panoramas?|cotiza\w*|busca\w*)\b/
export const asksMode = message => {
  const text = norm(message)
  return quiet.test(text) || asks.test(text) && (/\bmodo\b/.test(text) || !only.test(text) || !/\?/.test(text))
}

/** Con uno puesto: «ya volví de vacaciones», «saca el modo calma», «ya puedes escribirme». */
export const endsMode = message => new RegExp([
  String.raw`\b(?:termin(?!al(?:es)?\b)|quit|sac|desactiv|apag|cancel|sal|cort|elimin|deja)\w* (?:\S+ ){0,3}?(?:modo|vacaciones|${exams})\b`,
  String.raw`\b(?:ya )?(?:volvi|volvimos|llegue|llegamos|regrese|regresamos|termine|terminamos) (?:\S+ ){0,3}?(?:de |del |las |mis |con )*(?:vacaciones|viaje|${exams})\b`,
  String.raw`\b(?:se )?(?:me )?(?:acab|termin)(?:o|aron|e) (?:\S+ ){0,3}?(?:vacaciones|${exams})\b`,
  String.raw`\b(?:ya|ahora si) (?:me )?puedes (?:volver a )?(?:escribirme|escribir|hablarme|proponerme|molestarme)\b`,
  String.raw`\bvuelve a (?:escribirme|hablarme|proponerme|lo normal|como estaba)\b`,
].join('|')).test(norm(message))

const dated = /\d|\b(?:hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|semana|finde|mes|quincena|ano nuevo|navidad|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|setiembre|octubre|noviembre|diciembre|dos|tres|cuatro|cinco|seis|siete|diez|quince|veinte)\b/
const real = iso => /^\d{4}-\d{2}-\d{2}$/.test(iso) && !Number.isNaN(Date.parse(`${iso}T12:00:00Z`)) && new Date(`${iso}T12:00:00Z`).toISOString().slice(0, 10) === iso

/** El modo que pidió, con fechas que sirven. Sin una fecha dicha, la app propone hasta cuándo. */
export function modeMemory(action, { message, history = [], todayISO }) {
  const kind = isModeKey(action?.memoryKey) ? kindOf(action.memoryKey) : null
  if (!kind || !todayISO) return null
  // La fecha pudo decirla recién: «estoy de vacaciones» y, después, «hasta el 10».
  const said = [message, ...history.slice(-2).map(item => item.content)].some(text => dated.test(norm(text)))
  const value = said ? String(action.memoryValue || '') : '', limit = addCivilDays(todayISO, LONGEST_MODE)
  const day = word => { const iso = value.match(new RegExp(`${word} (\\d{4}-\\d{2}-\\d{2})`))?.[1]; return iso && real(iso) && iso >= todayISO && iso <= limit ? iso : null }
  let until = day('hasta'), from = day('desde')
  // «Mañana salgo de vacaciones»: esa fecha es la partida, no el último día.
  if (until && !from && leaves.test(norm(message)) && !ends.test(norm(message))) [from, until] = [until, null]
  if (from === todayISO || until && from > until) from = null
  return { key: `modo_${kind}`, value: [from && `desde ${from}`, until && `hasta ${until}`].filter(Boolean).join(' ') || 'sin fecha', category: 'preference' }
}
const leaves = /\b(?:salgo|salimos|parto|partimos|me voy|nos vamos|empiezo|empiezan|empieza|empezamos|entro|comienzo|comienzan|parten|desde)\b/
const ends = /\b(?:hasta|vuelv\w*|regres\w*|termin(?!al(?:es)?\b)\w*|al (?:\d|lunes|martes|miercoles|jueves|viernes|sabado|domingo)|dias?|semanas?|mes|quincena|finde|fin de semana)\b/

const START = ' Si cuenta que está o estará de vacaciones o en semana de pruebas, si quiere que por unos días no le escribas, o si pide uno de esos modos→mode=chat_with_action con UN save_memory: memoryKey=modo_vacaciones, modo_pruebas o modo_calma (no escribirle); memoryValue=«hasta AAAA-MM-DD», con el último día incluido, o «desde AAAA-MM-DD hasta AAAA-MM-DD» si parte otro día; si solo dijo cuándo parte («mañana salgo»), «desde AAAA-MM-DD»; sin ninguna fecha, «sin fecha». No le preguntes hasta cuándo. userConfirmationText="": Focus ya dice qué cambia. Las pruebas o planes con día que nombre van además como evento, cada uno. Si solo pregunta algo sobre sus vacaciones, contéstale como siempre.'
const END = ' Si pide terminar el modo que tiene puesto (memories modo_…), o cuenta que ya volvió o que ya se acabó→mode=chat_with_action con forget_memory y su memoryKey exacta, sin pedir que confirme; userConfirmationText="".'

/** Lo que cambia en los mensajes del día mientras dura. La app ya manda menos momentos. */
export function dayModeRule(memories = []) {
  const kind = kindOf(memories.find(isModeKey)?.split(':')[0] || '')
  if (kind === 'vacaciones') return '\n- Está de VACACIONES (modo_vacaciones): esto manda sobre lo demás. Nada de tareas, estudio, trabajo, metas ni productividad, ni preguntas para conocerla. Solo algo que la haga disfrutar más ese día (un panorama, un lugar, una comida, cómo aprovechar el clima) o que le sirva para un plan de su agenda. Si no hay nada así de concreto, no escribas.'
  if (kind === 'pruebas') return '\n- Está en SEMANA DE PRUEBAS (modo_pruebas): esto manda sobre lo demás. Escribe solo de sus pruebas, las que ves en la agenda: cómo estudiar ESE ramo en el tiempo que queda, qué repasar el día antes, cómo llegar mejor, o un descanso concreto entre dos bloques. Nada de otros temas ni preguntas para conocerla.'
  return ''
}

/** Va justo antes del mensaje, solo si viene al caso y la app sabe de modos. */
export function modeNote(message, memories = [], history = []) {
  const active = memories.some(line => isModeKey(line)), text = norm(message)
  // «Hasta el otro domingo», justo después de contarlo, o más tarde nombrándolo.
  const about = /\bvacacion|\bmodo\b|\bprueba|\bescrib/
  const moves = active && /\b(?:hasta|vuelvo|volvemos|regreso|regresamos)\b/.test(text)
    && (about.test(text) || history.slice(-2).some(item => item.role === 'user' && asksMode(item.content)))
  return (active && endsMode(message) ? END : '') + (asksMode(message) || moves ? START : '')
}
