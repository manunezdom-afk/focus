// «Borra a Ana de todo»: sale de la agenda, de las tareas y de lo que Focus sabe. Qué hay de ella lo mira el servidor en lo que mandó la app, sin
// preguntarle a la IA: traía un solo recuerdo, y de «todo» podía entender «todo lo que sabes». Siempre es una propuesta: cada cosa se ve antes de
// aplicarla.
import { NOVA_MAX_ACTIONS } from './novaPendingReview.js'

const plain = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim()

const VERB = '(?:borr[ae]|elimin[ae]|quit[ae]|saca|saque|olvid[ae])(?:r|me|te|l[oa]s?)*'
const LEAD = '(?:(?:oye|hola|focus|ok|ya|mejor|ahora|por favor|porfa|porfavor|necesito|quiero|quisiera|puedes|podrias|me|ayudame a|hay que|que) )*'
const ALL = '(?:de|en) (?:absolutamente )?(?:todo|todos (?:los )?(?:lados|lugares|partes|sitios)|todas (?:las )?partes|toda la (?:app|aplicacion)|toda mi (?:agenda|vida)|mi vida)|por completo|completamente|del todo|para siempre|definitivamente'
const END = '(?: (?:por favor|porfa|porfavor|gracias|ya|de una vez|focus))*'
const KNOWS = '(?:sabes|sepas|recuerd\\w+|conoces)'
const HAS = `(?:teng\\w+ (?:algo )?(?:que ver|relacion)|(?:se )?relacion\\w+|hay\\w*|tengo|tienes|teng\\w+|diga|mencion\\w+|nombr\\w+|${KNOWS})`
/** «Borra a Ana de todo», «elimina a mi ex por completo». */
const whole = new RegExp(`^${LEAD}${VERB} (?:todo (?:lo )?(?:de|del) )?(.{2,60}?) (?:${ALL})${END}$`)
/** «Borra todo lo de Ana», «elimina todo lo que tenga que ver con Ana». */
const about = new RegExp(`^${LEAD}${VERB} (?:absolutamente )?todo (?:lo )?(?:que )?(${HAS}(?: (?:guardado|anotado|agendado))? )?(?:de|del|sobre|con|a|al|acerca de|respecto a|relacionad[oa] (?:con|a)) (.{2,60}?)${END}$`)

const LINKS = new Set(['a', 'al', 'la', 'el', 'los', 'las', 'mi', 'mis', 'tu', 'tus', 'su', 'sus', 'de', 'del', 'lo'])
// «Borra todo lo del lunes», «borra a ella de todo»: eso no nombra a nadie, y lo sigue leyendo la IA.
const NOT_A_NAME = new Set(`hoy manana ayer pasado lunes martes miercoles jueves viernes sabado domingo semana mes ano dia dias tarde noche madrugada enero febrero marzo
  abril mayo junio julio agosto septiembre setiembre octubre noviembre diciembre agenda calendario tarea tareas pendiente pendientes lista evento eventos actividad
  actividades recordatorio recordatorios alarma alarmas aviso avisos memoria memorias recuerdo recuerdos ti mio mia mios tuyo eso esto esa ese esos esas aquello
  aqui ahi alla app aplicacion focus todo todos todas plan planes propuesta propuestas cosa cosas ella ellos ellas conversacion chat historial mensaje mensajes foto cuenta
  datos sabes hay tengo y o que no si otra otro anterior`.split(/\s+/))
// Otra cosa que pide en el mismo mensaje: «y agéndame yoga a las 8».
const asksMore = /\b(?:agend|anot|crea|cree|agreg|pon|recuerd|recorda|muev|mover|cambi|avis|program|llam|compr|mand|escrib|busc|dime|cuent)\w*|\d/
const KIN = /^(?:mama|papa|madre|padre|hermano|hermana|hijo|hija|ex|novi[oa]|polol[oa]|espos[oa]|marido|pareja|amig[oa]|jef[ea]|ti[oa]|prim[oa]|abuel[oa]|suegr[oa]|cunad[oa]|soci[oa]|vecin[oa]|profe(?:sora?)?)$/

/** A quién hay que sacar de todas partes: `{ whom, memoryOnly }`, o null si el mensaje no pide eso, o pide además otra cosa. */
export function leavesAll(message) {
  const parts = String(message || '').split(/[.;,!?¡¿\n]+/).map(plain).filter(part => part && !/^(?:por favor|porfa|porfavor|gracias|oye|hola|focus|ok|ya)$/.test(part))
  const found = parts.map(part => ({ part, all: whole.exec(part), lot: about.exec(part) })).filter(({ all, lot }) => all || lot)
  if (found.length !== 1 || parts.some(part => part !== found[0].part && asksMore.test(part))) return null
  const [{ all, lot }] = found
  // «A Ana y a Leo»: los dos.
  const whom = (all ? all[1] : lot[2]).split(/ [ye] /).map(name => name.split(' ').filter((_, i, words) => i >= words.findIndex(word => !LINKS.has(word))))
  if (whom.some(words => !words.length || words.length > 4 || LINKS.has(words.at(-1)) || words.some(word => NOT_A_NAME.has(word) || /\d/.test(word)))) return null
  // «Borra todo lo del trabajo» no dice que sea alguien; «borra a Ana de todo», sí.
  return { whom: whom.map(words => words.join(' ')), isLoose: !all, memoryOnly: !all && /^olvid/.test(found[0].part.replace(new RegExp(`^${LEAD}`), '')) && new RegExp(`^${KNOWS}`).test(lot[1] || '') }
}

/** «Borra a Ana de todo y agéndame yoga a las 8»: a quién se refiere ese «todo», aunque pida más. */
export const whoLeaves = message => [message, ...String(message || '').split(/[.;,!?¡¿\n]+|\s+y\s+/)].map(leavesAll).find(Boolean)?.whom || null
export const isNamed = (text, names) => { const said = ` ${plain(text)} `; return names.some(name => said.includes(` ${name} `)) }

/** Solo así se borra todo lo que Focus sabe de la persona: «olvida todo lo que sabes de mí», «borra tu memoria». */
export function forgetsEverything(message, history = []) {
  const text = plain(message).replace(new RegExp(`${END}$`), ''), wanted = '(?:olvid|borr|elimin|limpi|vaci)\\w*', me = '(?: (?:de|sobre|acerca de) mi)'
  const said = `todo lo que (?:sabes|recuerdas|conoces|aprendiste|has aprendido|tienes guardado|te (?:conte|dije|he contado|he dicho))${me}?`
  // «Borra todo» puede ser la agenda: «todo» a secas es la memoria solo cuando dice «olvida».
  return [`\\bolvid\\w* (?:de )?todo${me}?$`, `\\b${wanted} (?:de )?(?:${said}|todo${me})$`, `\\b${wanted} (?:\\w+ ){0,2}?(?:memorias?|recuerdos)(?: enter[ao]s?)?${me}?$`].some(pattern => new RegExp(pattern).test(text))
    // «¿Qué quieres que olvide exactamente?» → «todo».
    || history.at(-1)?.role === 'assistant' && /\bque quieres que olvide\b/.test(plain(history.at(-1).content)) && new RegExp(`^(?:si )?(?:${said}|todo${me}?|toda (?:la |tu )?memoria)$`).test(text)
}

const NAME = "\\p{Lu}[\\p{L}'’-]*(?: \\p{Lu}[\\p{L}'’-]*)*"
const SEVERAL = new RegExp(`${NAME}(?:(?:,| y| e) ${NAME})+`, 'gu')
/** «Cena con Ana y Pía» sin Pía es «Cena con Ana». Si era solo con ella, null: no queda nada. */
export function without(text, isIt) {
  let changed = false
  const left = String(text || '').replace(SEVERAL, list => {
    const names = list.split(/, | y | e /), others = names.filter(name => !isIt(name))
    if (!others.length || others.length === names.length) return list
    changed = true
    return others.length === 1 ? others[0] : `${others.slice(0, -1).join(', ')} ${/^(?:i|hi(?!e))/i.test(plain(others.at(-1))) ? 'e' : 'y'} ${others.at(-1)}`
  })
  return changed && !isIt(left) ? left : null
}

/** «Tomás es tu hermano»: al borrar a su hermano, también lo que dice Tomás. Con dos hermanos no se adivina cuál. */
function namesFor(who, known) {
  const called = known.map(({ value }) => new RegExp(`^(${NAME}),? (?:es )?(?:tu|mi) (.+)`, 'u').exec(value)).filter(found => found && ` ${plain(found[2])} `.startsWith(` ${who} `)).map(found => plain(found[1]))
  const names = [...new Set(called)]
  return names.length > 1 ? null : [who, ...names]
}

/** Lo que hay que borrar, como lo lee la app, o null si no hay nada con ese nombre (o el mensaje no pide eso). */
export function outOfAll(body, requestId = null) {
  const asked = leavesAll(body?.message)
  if (!asked) return null
  const known = [...(body.userMemories || []).filter(line => line.includes(':')).map(line => ({ key: line.slice(0, line.indexOf(':')).trim(), value: line.slice(line.indexOf(':') + 1).trim() })),
    ...(body.memories || []).filter(memory => memory.key).map(memory => ({ key: memory.key, value: memory.content }))]
  const each = asked.whom.map(who => namesFor(who, known))
  if (!each.every(Boolean)) return null
  const names = each.flat(), isIt = text => isNamed(text, names)
  const events = [...body.events || [], ...body.doneEvents || []], tasks = body.tasks || []
  if (asked.isLoose && !asked.whom.some(who => KIN.test(who)) && !known.some(memory => /^(?:gente|cumple)[_ ]/.test(memory.key) && isIt(`${memory.key} ${memory.value}`))
    && !(String(body.message).match(/(?<=\p{L}[ ])\p{Lu}[\p{L}'’-]+/gu) || []).some(isIt) && !events.some(event => new RegExp(` (?:con|a|de) (?:mi )?(?:${names.join('|')}) `).test(` ${plain(event.title)} `))) return null
  const memories = known.filter(memory => isIt(memory.key) || isIt(memory.value)).map(memory => {
    // «Ana y Pía son tus primas» sin Pía: «Ana es tu prima».
    const left = isIt(memory.key) ? null : without(memory.value, isIt), rest = left && new RegExp(`^${NAME} son\\b`, 'u').test(left) ? (/^(.+?) son tus ([\p{L}]+)s$/u.exec(left.replace(/\.$/, ''))?.slice(1).join(' es tu ') ?? null) : left
    return rest ? { type: 'save_memory', memory: { key: memory.key, value: rest, category: 'personAlias' } } : { type: 'forget_memory', memory }
  })
  const series = new Set(), agenda = []
  for (const event of asked.memoryOnly ? [] : events) {
    if (![event.title, event.subtitle, event.location, ...event.reminderNotes || []].some(isIt)) continue
    const turn = event.repeats ? `${plain(event.title)}|${event.time}|${event.repeats}` : null, all = turn ? { scope: 'series' } : {}
    if (turn && series.has(turn)) continue
    if (turn) series.add(turn)
    const updates = Object.fromEntries(['title', 'subtitle'].map(key => [key, without(event[key], isIt)]).filter(([, text]) => text)), left = { ...event, ...updates }
    agenda.push({ date: event.date, action: Object.keys(updates).length && ![left.title, left.subtitle, left.location].some(isIt) ? { type: 'edit_event', id: event.id, updates, ...all } : { type: 'delete_event', id: event.id, ...all } })
  }
  const todo = (asked.memoryOnly ? [] : tasks).filter(task => isIt(task.label)).map(task => {
    const label = without(task.label, isIt)
    return label ? { type: 'edit_task', id: task.id, updates: { label } } : { type: 'delete_task', id: task.id }
  })
  const found = [...agenda.sort((one, other) => String(one.date).localeCompare(String(other.date))).map(item => item.action), ...todo, ...memories]
  if (!found.length) return null
  const actions = found.slice(0, NOVA_MAX_ACTIONS).map((action, index) => requestId ? { ...action, actionId: `${requestId}:${index}` } : action)
  return { reply: 'Revisa estos cambios antes de aplicarlos.', actions: [], proposed_actions: actions, mode: 'proposal', shouldAskUser: false, confidence: 0.9, requestId, smart_actions_blocked: false, smart_actions_message: null,
    follow_up_question: found.length > actions.length ? `Encontré ${found.length} cosas: aquí van ${actions.length}. Aplícalas y vuelve a pedírmelo para las que faltan.` : null, execution_pending: true, validation: { ok: true, issues: [] }, _dropped: [] }
}

/** Si además pide otra cosa, o hay una propuesta en pantalla, lo lee la IA: que no sea un solo recuerdo, ni todo lo que Focus sabe. */
export const outOfAllNote = message => whoLeaves(message) || new RegExp(`\\b${VERB} (?:(?:a )?(?:\\w+ ){1,3})?de todo\\b`).test(plain(message))
  ? ' «Borra a X de todo»→mode=proposal con delete_event y delete_task de cada cosa que nombre a X y forget_memory con la memoryKey exacta de cada memoria suya; nunca __all__.' : ''
