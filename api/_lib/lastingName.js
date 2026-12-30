// Lo que dura varios días o el día entero queda como tarea, y su nombre lo dice: «Hotel en La Serena, hasta el sábado 16», «Excursión, todo
// el día» (`wholeDay.js`). La app lo lee para no darlo por atrasado ni buscarle un rato (`FocusTask.lastDay`): si cambia aquí, cambia allá.
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ')
const MONTHS = 'enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre'
const day1 = `(?:(?:domingo|lunes|martes|miercoles|jueves|viernes|sabado)(?: \\d{1,2})?|\\d{1,2})(?: de (?:${MONTHS}))?`
const SUFFIX = new RegExp(`(?:[,;:] ?| )\\(?(?:hasta (?:el )?${day1}|(?:del?|desde el) ${day1} (?:al?|hasta el) ${day1}(?: de \\d{4})?|todo el dia|(?:el )?dia (?:completo|entero)|sin hora(?: [a-z]+)?)\\)?$`)
/** El nombre sin sus fechas: «Hotel en Valparaíso, hasta el sábado 16», «Hotel (del 9 al 16)». */
export function baseName(title) {
  const whole = String(title || '').normalize('NFC').replace(/\s+/g, ' ').trim(), at = norm(whole).search(SUFFIX)
  return at > 0 ? whole.slice(0, at).trim() : whole
}
