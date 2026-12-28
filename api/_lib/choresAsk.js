// «Tengo que ordenar la pieza y lavar el auto»: la persona cuenta lo que tiene que hacer. Sin día ni hora, la IA a veces
// contestaba en qué orden hacerlo y no anotaba nada, y la persona se quedaba creyendo que estaba guardado.
import { asksAdvice, asksPlan } from './novaAdvice.js'
import { clockMentions } from './novaCaptureEvidence.js'
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()

const owes = /(?<!\bno |\bno me |\bno nos )\b(?:(?:tengo|tenemos|tendre|tendremos) que|hay que|debo|debemos|(?:me|nos) (?:toca|faltan?|quedan?)(?! (?:poco|nada|mucho|tiempo|alguien|solo)\b)|necesito|necesitamos)\b(?! (?:que|ayuda|un consejo|consejo|saber|entender|hablar contigo|tu)\b)/
/** Con un día o una parte del día suele ser una cita, y ahí falta la hora: eso ya se entiende y se pregunta bien. */
const appointed = /\b(?:manana|lunes|martes|miercoles|jueves|viernes|sabados?|domingos?|madrugada|mediodia|tarde|noche|noches|todos los|todas las|cada|cuando|\d{1,2} de [a-z]+|dentista|medic[oa]|doctora?|citas?|consulta|reunion(?:es)?|clases?|partido|cumpleanos|matrimonio|turno|vuelo|aeropuerto|entrevista)\b/
/** Lo dice, no lo pregunta, y sin hora: con hora es una actividad y va a la agenda. */
export const tellsChores = message => {
  const text = norm(message)
  // «Esta semana tengo que renovar el pasaporte» no pide que le ordenen la semana.
  return text.length <= 600 && owes.test(text) && !appointed.test(text) && !asksAdvice(text.replace(/\bsemana\b/g, '')) && !asksPlan(message) && !clockMentions(message).length
}

const ASKS = ' Cuenta algo que tiene que hacer. Lo concreto (un quehacer, un trámite, una compra, un trabajo pendiente)→mode=chat_with_action con UN create_task por cada cosa, sin preguntar cuándo; un consejo corto puede ir además en userConfirmationText, nunca en vez de anotarlo. Una cita, un turno o una visita necesita su hora: pregúntala. Una meta amplia («bajar de peso»), una decisión o algo que le cuesta o le preocupa se conversa: ahí no anotes nada.'
/** Va justo antes del mensaje, solo si viene al caso. */
export const choresNote = message => tellsChores(message) ? ASKS : ''
