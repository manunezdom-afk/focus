// «Todavía no sé la hora, déjalo pendiente»: lo que contó se anota igual, como tarea de ese día. Focus contestaba «lo dejo
// pendiente hasta que sepas la hora» y no guardaba nada: el vuelo de vuelta no quedaba en ninguna parte.
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const unknown = /\bno (?:tengo|tenemos) (?:muy |tan |nada )?clar[oa]s?\b[^.;!?]{0,25}\b(?:horas?|horarios?)\b|\btentativ[oa]s?\b|\b(?:horas?|horarios?) (?:por|sin) (?:confirmar|definir)\b|\b(?:no (?:se|sabemos|tengo|me acuerdo|recuerdo|estoy segur[oa])\b[^.;!?]{0,25}\b(?:hora|horario|cuando|dia)|(?:todavia|aun) no (?:l[oa] )?(?:se|sabemos|tengo|me (?:l[oa] )?(?:dicen|confirman|avisan|pasan|han (?:dicho|confirmado|avisado)))|(?:despues|luego|mas rato|al rato|manana|mas tarde|ahi) te (?:l[oa] )?(?:digo|confirmo|aviso|cuento|paso)|la hora (?:te )?(?:la )?(?:te la )?(?:digo|confirmo|paso|aviso|veo)|(?:hora|dia) (?:por confirmar|pendiente|por definir)|sin (?:una )?hora|falta (?:que me confirmen )?la hora)\b/
const keeps = /\b(?:dej[ae]l[oa]s?|dejame|queda|qued[ae]n|anot\w*|apunt\w*|agend\w*|pon|ponl[oa]|ponme|guard\w*|pendiente)\b/
const refuses = /\b(?:no (?:l[oa]s? )?(?:anotes|apuntes|agendes|pongas|guardes)|mejor no|olvidal[oa]|dejal[oa] (?:asi|ahi))\b/
/** «El regreso es el domingo en la noche, todavía sin hora»: dicho así, preguntarla sobra. */
export const stillNoHour = message => /\b(?:todavia|aun|por ahora) sin (?:la )?hora\b|\bsin hora (?:todavia|aun|por ahora|definida)\b|\b(?:todavia|aun) no (?:se|sabemos|tengo|tenemos) (?:la |a que )hora\b/.test(norm(message))
/** No sabe la hora (o el día) y quiere que quede: contesta la pregunta de Focus, o lo dice al pedirlo. */
export function hourLater(message, history = []) {
  const said = norm(message), last = history.at(-1)
  if (said.length > 300 || refuses.test(said) || !unknown.test(said)) return false
  const asked = last?.role === 'assistant' && /\b(?:a que hora|que dia|que hora|cuando)\b[^?]*\?\s*$/.test(norm(last.content))
  return asked || keeps.test(said)
}
const NOTE = ' Todavía no sabe la hora (o el día) y quiere que quede anotado: create_task con el nombre de eso, tomado de la conversación, y su dateISO si dijo el día; sin hora y sin preguntar. En userConfirmationText, dile que quedó sin hora y que cuando la sepa te la diga. Si ya está en tasks, no lo repitas.'
/** Va justo antes del mensaje. */
export const hourLaterNote = (message, history) => hourLater(message, history) ? NOTE : ''
