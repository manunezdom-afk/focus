// Cómo se deja un encargo conversando. La app lo guarda en su lista (Errands.swift), lo trabaja aparte
// (errand.js) y avisa cuando está: aquí solo se entiende que lo pidió. Viaja con la clave «encargo_…».
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
export const isErrandKey = key => /^encargo[_ ]/.test(norm(key))

const asks = new RegExp([
  String.raw`\b(?:busc(?:a|ar|ame|arme|alo|as|ues)|encuentr(?:a|ame|es)|encontrar(?:me)?|averigu(?:a|ame|ar|arme|es)|investig(?:a|ame|ar|ues)|compar(?:a|ame|ar|arme|es)|cotiz(?:a|ame|ar|arme)|consig(?:ue|ueme|as))\b`,
  String.raw`\b(?:te encargo|encargate|un encargo|(?:en|por) (?:internet|google)|en la web|online)\b`,
  String.raw`\b(?:cuanto (?:cuestan?|valen?|salen?|estan?)|donde (?:puedo |podria |conviene )?(?:compr(?:o|ar)|hay|venden|arriend[ao]n?|encuentro)|(?:los|las|el|la) mas barat[oa]s?|precios?|a que hora (?:abren?|cierran?)|(?:esta|estan) abiert[oa]s?)\b`,
  String.raw`\b(?:avis(?:a|ame|ar|arme|es)|dime|cuentame) (?:cuando|si|apenas|en cuanto)(?: \S+){0,6} (?:cambi|baj|sub|abr|sal|public|liber|suspend|cancel|agot|haya|vuelv|lleg)\w*\b`,
].join('|'))
const accepts = /^\s*(?:si|sip|dale|ya|bueno|ok(?:ay)?|obvio|claro|porfa(?:vor)?|por favor|hazlo|busca(?:lo)?|me parece|perfecto)\b/
/** Focus le ofreció buscarlo y dijo que sí. */
const accepted = (message, history) => {
  const last = history?.at?.(-1)
  return last?.role === 'assistant' && /\b(?:busque|averigue|compare|cotice|te (?:lo |los |las )?busco|buscarte|averiguarte)\b[^?]*\?/.test(norm(last.content)) && String(message).length <= 160 && accepts.test(norm(message))
}
export const asksErrand = (message, history = []) => asks.test(norm(message)) || accepted(message, history)
/** «Cancela el encargo», «ya no busques el regalo», «deja de vigilar el partido». */
export const dropsErrand = message => /\b(?:cancela|quita|borra|elimina|olvida|saca|deja de (?:buscar|vigilar|revisar|mirar|averiguar|avisarme)|ya no (?:busques|vigiles|revises|averigues|me avises|hace falta|quiero)|no (?:busques|sigas buscando|me avises))\b/.test(norm(message))

/** El encargo tal como lo pidió, listo para trabajarlo. `null` si no pidió ninguno. */
export function errandMemory(action, { message, history = [] }) {
  if (!isErrandKey(action?.memoryKey) || !asksErrand(message, history)) return null
  const value = String(action.memoryValue || '').replace(/^\s*(?:encargo|busca)\s*:\s*/i, '').replace(/[*_`#[\]]+/g, '').replace(/\s+/g, ' ').trim()
  if (value.length < 6 || value.length > 400) return null
  return { key: `encargo_${norm(action.memoryKey).replace(/^encargo[_ ]/, '').replace(/[^a-z0-9ñ]+/g, '_').replace(/^_|_$/g, '').slice(0, 40) || 'nuevo'}`, value, category: 'preference' }
}

/** Va justo antes del mensaje, solo si viene al caso y la app sabe hacer encargos. */
export function errandNote(message, memories = [], history = []) {
  if (memories.some(line => isErrandKey(line)) && dropsErrand(message)) return ' Si pide cancelar un encargo que tienes (memories encargo_…) o que dejes de vigilarlo→mode=chat_with_action con forget_memory y su memoryKey exacta, sin pedir que confirme; userConfirmationText="".'
  if (!asksErrand(message, history)) return ''
  return ' Si pide (o acepta que le hagas) buscar, averiguar, comparar o cotizar algo que está en internet: productos, precios, lugares, horarios, trámites; o que le avises si algo público cambia→mode=chat_with_action con un save_memory por encargo: memoryKey=encargo_<tema>, memoryValue=el encargo completo como se lo dejarías a otra persona: qué, para qué o para quién, presupuesto, ciudad, fechas y gustos que dijo, sin inventar. userConfirmationText="": Focus ya dice que se encarga y le avisa cuando lo tenga; no des tú opciones, precios, enlaces ni datos de memoria. Si además pregunta o pide otra cosa, hazla también. No preguntes lo que se puede buscar sin saber. Lo de su propia agenda («búscame un rato libre») y lo que sabes de sobra se contesta como siempre: no es un encargo.'
}
