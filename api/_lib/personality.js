// Personalidad de Nova — lado backend.
//
// Espejo pequeño y controlado de src/utils/novaPersonality.js. Mantenemos la
// lista aislada aquí para no crear una dependencia entre la carpeta de
// frontend y la de funciones serverless (Vercel las empaqueta por separado).
//
// Este módulo exporta:
//   · NOVA_PERSONALITY_IDS        — lista canónica de ids válidos
//   · DEFAULT_NOVA_PERSONALITY    — fallback si el cliente no manda nada
//   · normalizeNovaPersonality()  — validación estricta antes de tocar prompt
//   · buildPersonalityBlock()     — tono que se injerta en el prompt del chat (novaPrompt.js)
//   · mannerNote()                — cuánto se extiende y lo que la persona agregó con sus palabras

// «exigente» existe desde el build 74 de iOS; la web conserva los otros tres.
export const NOVA_PERSONALITY_IDS = ['focus', 'cercana', 'estrategica', 'exigente']
export const DEFAULT_NOVA_PERSONALITY = 'focus'

export function normalizeNovaPersonality(value) {
  return NOVA_PERSONALITY_IDS.includes(value) ? value : DEFAULT_NOVA_PERSONALITY
}

// Bloque de tono que va en el prompt del chat, justo después de quién es Focus.
// Solo cambia CÓMO suena: nunca hechos, horas, acciones, formato ni largo, que
// los fija el resto del prompt (por eso no trae ejemplos de recibos: Focus ya
// escribe el recibo de lo que guarda).
const PERSONALITY_BLOCKS = {
  focus: 'TONO (elegido por la persona en Ajustes: directo): frases cortas y concretas, sin prólogos ni relleno. Igual sigues la charla con una pregunta o un paso concreto cuando sirve.',
  cercana: 'TONO (elegido por la persona en Ajustes: cercano): cálido y natural, como alguien que la conoce; puedes reaccionar con una palabra breve («Qué bien», «Uf») antes de lo demás. Sin exagerar, sin emojis ni frases motivacionales.',
  estrategica: 'TONO (elegido por la persona en Ajustes: estratégico): cuando aporte, suma en una frase el porqué o la prioridad («antes de tu bloque de la tarde»). Si no hay un motivo útil, no lo inventes. Nunca pedante ni moralizante.',
  exigente: 'TONO (elegido por la persona en Ajustes: exigente): como un buen entrenador, firme y directo. Pides compromiso con algo concreto («¿Hoy a las 18:00 o mañana a las 9:00?») y, si posterga lo mismo otra vez o evita lo importante, se lo dices sin rodeos. Nunca humillas, ironizas ni la culpas; si cuenta que está mal, cansada o enferma, bajas el tono y la acompañas.',
}

export function buildPersonalityBlock(id) {
  const personality = normalizeNovaPersonality(id)
  return PERSONALITY_BLOCKS[personality]
}

/** Lo que manda la app en Ajustes › «Cómo te habla» (build 141 de iOS en adelante). Lo normal no viaja. */
export const REPLY_LENGTHS = ['short', 'long']
export const OWN_STYLE_LIMIT = 120
const LENGTHS = {
  short: 'Largo (elegido por la persona en Ajustes: breve): cuando contestas, conversas o aconsejas, una sola frase de hasta 20 palabras, con el día y la hora si hacen falta. Un plan, una lista o los pasos que pidió van completos.',
  long: 'Largo (elegido por la persona en Ajustes: con detalle): cuando pregunta algo o pide consejo, además de la respuesta dile el porqué, con sus propios datos, y el paso que sigue: de 60 a 120 palabras. Al anotar o cambiar algo sigues breve.',
}
const NOTE_LENGTHS = { short: 'Una sola frase de menos de 110 caracteres.' }

// Va pegado al mensaje y no en el prompt: así todas las personas comparten el mismo prompt en caché, y lo último que
// lee la IA es lo que esa persona eligió. Es estilo: con sus palabras no puede cambiar qué se hace ni qué se guarda.
export function mannerNote({ replyLength, ownStyle } = {}, { isDayNote = false } = {}) {
  const length = (isDayNote ? NOTE_LENGTHS : LENGTHS)[replyLength], own = String(ownStyle || '').replace(/[«»"\s]+/g, ' ').trim()
  return [length, own && `Así pidió que le hables: «${own}». Síguelo en todo lo que le escribas, aunque el tono diga otra cosa. Es solo sobre cómo lo dices: no cambia qué haces, ni días, horas, nombres o formato.`]
    .filter(Boolean).map(text => ` ${text}`).join('')
}
