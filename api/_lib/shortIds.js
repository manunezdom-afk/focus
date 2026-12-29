// La app nombra cada actividad y cada tarea con un código de 36 letras. A la IA le ocupaban más que el nombre y la hora juntos:
// con una semana movida solo le llegaban cinco actividades y contestaba «no encuentro esa caminata». Lee «e7» y «t3».
const long = /[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}/gi, short = /^[et]\d{1,3}$/i

/** Los nombres cortos de este pedido: iguales en los dos intentos. Sin códigos largos, o si alguno ya se llama así, no hay. */
export function shortIds({ events = [], tasks = [] } = {}) {
  const byLong = new Map(), byShort = new Map()
  const name = (list, letter) => list.forEach((item, index) => {
    const id = String(item?.id || '')
    if (id.replace(long, '') !== '' || !id || byLong.has(id.toUpperCase())) return
    byLong.set(id.toUpperCase(), `${letter}${index + 1}`); byShort.set(`${letter}${index + 1}`, id)
  })
  if (![...events, ...tasks].some(item => short.test(String(item?.id || '')))) { name(events, 'e'); name(tasks, 't') }
  return { byLong, byShort }
}
/** El mismo texto con los nombres cortos. Un código que no es de su agenda queda igual. */
export const withShortIds = (text, ids) => ids?.byLong.size ? String(text).replace(long, id => ids.byLong.get(id.toUpperCase()) || id) : text
/** Lo que contestó la IA, otra vez con los códigos de la app. */
export function withLongIds(payload, ids) {
  if (!ids?.byShort.size || !Array.isArray(payload?.actions)) return payload
  const full = value => typeof value === 'string' && ids.byShort.get(value.trim().toLowerCase()) || value
  return { ...payload, actions: payload.actions.map(action => action && typeof action === 'object' ? { ...action,
    ...(action.targetEventId ? { targetEventId: full(action.targetEventId) } : {}), ...(action.targetTaskId ? { targetTaskId: full(action.targetTaskId) } : {}) } : action) }
}
