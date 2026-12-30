// «Estudiar mejor a las 8 y quita el yoga de hoy», con estudiar en la propuesta en pantalla: una parte la ajusta y la otra pide algo más. Leído
// todo junto, ese «quita» sacaba el bloque de estudio, o el ajuste se perdía. Aquí se separa lo que habla de la propuesta de lo que habla de otra cosa.
import { names } from './doneAsk.js'
import { leftOut, partsOf, stems } from './leftOut.js'

const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()
/** «Ponlo a las 8», «mejor más tarde», «que dure dos horas», recién mostrada: es de la propuesta aunque no la nombre. */
const OF_IT = /^(?:(?:no|ya|ok|si|dale|bueno|pero|mejor|y)[, ]+)*(?:(?:pon|dej|pas|muev|mov|corr|cambi|haz|junt|adelant|atras|acort|alarg|sac|quit)[a-z]*l[oa]s?\b|(?:mejor )?a las? \d|mas (?:tarde|temprano|cort|larg)|que (?:sean?|duren?|empiecen?|partan?|terminen?|queden?)\b)/

/**
 * `{ own, rest }`: lo que dice de la propuesta y lo que dice de otra cosa, con sus palabras. `titles`: lo que hay en la propuesta. `items`: lo guardado.
 * Una parte que no nombra nada («que dure dos horas») sigue con lo que iba. Sin nada más, `own` es el mensaje entero.
 */
export function aboutPlan(message, titles = [], items = []) {
  const text = String(message || ''), all = partsOf(text), ours = titles.filter(Boolean), saved = items.filter(item => item?.title && !item.done && !ours.some(title => norm(title) === norm(item.title)))
  if (text.length > 1500 || all.length < 1) return { own: text, rest: '' }
  const ownerOf = part => {
    const said = norm(part.text), words = stems(said)
    if (ours.some(title => names(title, said) === 2)) return 'own'
    if (saved.some(item => names(item.title, said) === 2)) return 'rest'
    if (ours.some(title => names(title, said) || stems(title).some(stem => words.includes(stem)))) return 'own'
    return saved.some(item => names(item.title, said)) || leftOut(`${part.text}${/[?]/.test(part.ends) ? '?' : ''}`, { items: saved, least: 1 }) ? 'rest' : null
  }
  const owners = []
  for (const part of all) owners.push(ownerOf(part) || (owners.some(owner => owner === 'rest') ? owners.at(-1) : OF_IT.test(norm(part.text)) || !owners.length ? 'own' : owners.at(-1)))
  const join = owner => {
    const runs = []
    all.forEach((part, index) => { if (owners[index] !== owner) return
      if (index && owners[index - 1] === owner) runs[runs.length - 1].to = part.to
      else runs.push({ from: part.from, to: part.to }) })
    return runs.map(run => text.slice(run.from, run.to)).join('. ')
  }
  return owners.includes('rest') ? { own: join('own'), rest: join('rest') } : { own: text, rest: '' }
}
