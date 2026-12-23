// Personalidad de Nova — lado backend.
//
// Espejo pequeño y controlado de src/utils/novaPersonality.js. Mantenemos la
// lista aislada aquí para no crear una dependencia entre la carpeta de
// frontend y la de funciones serverless (Vercel las empaqueta por separado).
// Son 3 ids que no cambian con frecuencia; si se añade una personalidad,
// actualizar ambos lados es explícito en el PR.
//
// Este módulo exporta:
//   · NOVA_PERSONALITY_IDS        — lista canónica de ids válidos
//   · DEFAULT_NOVA_PERSONALITY    — fallback si el cliente no manda nada
//   · normalizeNovaPersonality()  — validación estricta antes de tocar prompt
//   · buildPersonalityBlock()     — tono que se injerta en el prompt del chat (novaPrompt.js)

export const NOVA_PERSONALITY_IDS = ['focus', 'cercana', 'estrategica']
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
}

export function buildPersonalityBlock(id) {
  const personality = normalizeNovaPersonality(id)
  return PERSONALITY_BLOCKS[personality]
}
