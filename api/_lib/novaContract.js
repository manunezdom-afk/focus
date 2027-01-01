import { answerApart, ownParts } from './ownPart.js'
import { acceptedAsk, agrees } from './yesAsk.js'
import { acceptedReading } from './otherReading.js'
import { isPhoto, photoActions, weeklyInPhoto } from './photoNote.js'
import { NOVA_MAX_ACTIONS, asksToApply, coversReview, draftsFromLabels, inReview, permitsProposalDecision, reviewedTaskDay, sanitizePendingReview, taskShelf, openDrafts } from './novaPendingReview.js'
import { nameOf } from './partOfReview.js'
import { aboutPlan } from './aboutPlan.js'
import { createHash } from 'node:crypto'
import { hasExplicitEditIntent, hasExplicitDeleteIntent } from './calendarIntent.js'
import { userMentionedExplicitDuration, userAskedToBlockTime } from './durations.js'
import { addCivilDays, validTimezone, buildDateContext } from './dateContext.js'
import { comesAfter, testsKnown } from './beforeTest.js'
import { rightEnds, tellsElse } from './planText.js'
import { inARow } from './inARow.js'
import { forgotten, monthOff, routineActions, routineEdits, routineRecurrence, withOpenRoutine, wordsOf } from './routine.js'
import { daysOff, activePendingProposal, keepsExtras, leftOut, pendingChanges, pendingProposalSchedules, pendingReplacementIssues, readjusts, replacedBy, sanitizePendingProposal } from './novaPendingProposal.js'
import { relativeTimeEvidence, relativeOffsets, temporalClauses, beforeOffsets, afterOffsets, endShift, lengthChange, lengthsSaid, shiftMinutes, noticeOffsets } from './novaTemporalEvidence.js'
import { withoutCourtesy } from './courtesy.js'
import { chosenFrom, offeredIn, savedIn } from './chosen.js'
import { asEnd, fullAnswer } from './shortAnswer.js'
import { saysDate, saysOtherDay, withFirst, withoutOtherDay } from './saidDay.js'
import { wholeHours } from './wholeHours.js'
import { askedApart } from './askedApart.js'
import { addsNotice, alarmsNote, joinNotices, noticesBack, noticesFor, trueNotices, withoutUnsaidNotice } from './noticesAsked.js'
import { bareYes, acceptedAdvice, adviceNamesDay, adviceSays, asksAdvice, asksBlocks, asksPlan, asksWhatWasDone, backedRecap, fixDayNames, readyBy, repeatsLast, talkingAbout } from './novaAdvice.js'
import { asksForAgenda, memoryKeyFor, nextQuestion, tellsAboutLife, tellsHome, topicOf } from './knowMe.js'
import { explicitClockEvidence, personalCaptureEvidence, clockMentions, clockRanges, saysClock, saysStart, saysEnd, contradictsClock } from './novaCaptureEvidence.js'

import { connectedLoans, citesApp, sameThing, takenFrom } from './novaConnected.js'
import { namedPlace, remoteSpot, spokenSpot } from './place.js'
import { besidesLoss, hoursTold, justOnce, rightHalf, speaksOfRepeating, stillHere } from './trueText.js'
import { forgetsFirst, isTopicKey, topicIntent, topicValue, whichTopicChanges } from './topics.js'
import { birthdayMemory, isBirthdayKey, mentionsBirthday } from './birthdays.js'
import { forgetsEverything, isNamed, whoLeaves } from './outOfAll.js'
import { dropsErrand, errandMemory, isErrandKey, owedErrand } from './errandAsk.js'
import { endsMode, isModeKey, modeMemory } from './modeAsk.js'
import { isSessionKey, sessionMemory, withoutTwin } from './sessionAsk.js'
import { hourLater, stillNoHour } from './hourLater.js'
import { baseName, wholeDayText, wholeDays, withUntil } from './wholeDay.js'
import { itsNumbers, meansAnother, onlyNewNumber, saidNumber, withoutOthers } from './numbered.js'
import { anotherLike, mentions, readsAsBefore, sameFor, sameWhen, undoes, wrongOne, WHAT } from './afterSaved.js'
import { BLANK, asksNotice, endAnswered, fromOther, tellsItEnds, unknownEnd } from './fromOther.js'
import { LEAVE_QUESTION, REFUSED, leaveAnswered, leaveAsked, leaveChanged } from './leaveAsk.js'
import { ringsIn, timerAsked, wholeMinutes } from './timerAsk.js'
import { changesAlarm, dropsAlarm, meansEveryAlarm, onlySounds, refersToWaking, wantsAlarm, withAlarms } from './alarmAsk.js'
import { eachDay } from './eachDay.js'
import { allInRange, spanSaid } from './inRange.js'
import { WORKDAYS, alwaysDays, alwaysToo, askHours, endSaid, firstDay, namesOneDay, ofThose, otherNames, onDays, ownStretches, repeatSaid, ruleChanges, unsaidEnd, saidRule, startsRepeating, unsaidHours, weekdaysOf, otherDays } from './repeats.js'
import { atToldMoments, dayWords, isGone, movedAlready, movesWith, namesSaved, pointsByDay, leavesAlone, noticesBefore, pointsByMoment, sameHalf, settleDates, settleNotices } from './pointedAt.js'
import { clientText } from './novaClientSafe.js'
import { answeredTo, lastReceipt, lastSaid } from './lastSaid.js'
import { inWeekSaid, onlyNamed, thisOne } from './weekSaid.js'
import { asUpcoming, lastNightEvents, speaksOfLastNight } from './lateNight.js'
import { isPlaceKey, placeMemory, withoutPlaceTwins } from './placeAsk.js'
import { asMoved, alreadyPlaced, beforeTrip, departureOf, isTheTrip, landsOn, leavesWith, namedByHour, leavesAsIs, onlyAsked } from './whichOne.js'
import { addsToNotice, dropsFromNotice, noticeOf, savedReminded } from './noticeNotes.js'
import { partsOf, stems } from './leftOut.js'
import { alertTimes, alreadyAlerts, anyBefore, besidesNotice, offsetsNow, onlyThatNotice, taskTimes } from './alertsAsk.js'
import { offersAgain } from './otherDay.js'
import { asksLate, isLateKey, lateMemory, withoutLateMoves } from './lateAsk.js'
import { settleArrival } from './arrival.js'
import { appKeepsEnd } from './saidEnd.js'
import { isDayOff, turnsOf } from './shiftCycle.js'
import { newOffHolidays, offHolidays, questionBesides, withoutFalseHoliday } from './holidayAsk.js'
import { daysNamed, withoutFalseYes } from './dayAsked.js'
import { asksChange, besidesDone, didIt, doneOnly, isMoved, isOff, leavesIt, neverSo, onlySaid, orders, saysWhat, spokenOf, wantsInfo } from './onlySaid.js'
import { MARKS_EVENTS, aboutToDo, alreadyDone, alsoDone, asksBesides, asksWhich, clearlyDone, confirmsWhich, doneEarly, doneElsewhere, doneEvent, goingToDo, isAhead, meantBefore, missedEvents, names as saysName, nextOne, plainly, recalledFor, saysItStands, stillDone, stillThere, tellsDone, twinOf, undoneEvents, wasDone, withoutFalseDone, withoutTonight } from './doneAsk.js'
import { impossibleDate, weekdayMismatch, usesSupersededClock, sameDayTwin, competingEvents, isSingledOut, saysNickname, whichEventQuestion, whichTaskQuestion, leaksInstructions, telling, withoutSpans } from './novaPlanGuards.js'
export const NOVA_ACTION_TYPES = Object.freeze(['create_event', 'create_reminder', 'create_task',
  'edit_event', 'delete_event', 'edit_task', 'complete_task', 'delete_task',
  'save_memory', 'forget_memory', 'chat_only', 'clarify'])
export const NOVA_MODES = Object.freeze(['chat_only', 'chat_with_action', 'proposal', 'clarification', 'confirmation', 'proposal_discard'])
const nullableString = { type: ['string', 'null'] }
const actionProperties = {
  type: { type: 'string', enum: NOVA_ACTION_TYPES }, title: { type: 'string' },
  subtitle: nullableString, dateText: { type: 'string' }, dateISO: nullableString,
  time: nullableString, durationMinutes: { type: 'integer' },
  category: { type: 'string', enum: ['personal', 'universidad', 'salud', 'reunion', 'estudio', 'otro'] },
  reminderOffsetMinutes: { type: ['integer', 'null'] }, linkedToPreviousEvent: { type: 'boolean' },
  confidence: { type: 'string', enum: ['high', 'medium', 'low'] }, sourceText: { type: 'string' },
  targetEventId: nullableString, targetTaskId: nullableString, done: { type: ['boolean', 'null'] },
  priority: { type: ['string', 'null'] },
  memoryKey: nullableString, memoryValue: nullableString, memoryCategory: nullableString,
  alert: { type: ['string', 'null'], enum: ['alarm', 'notification', 'none', null] },
  place: nullableString,
}
const actionSchema = { type: 'object', additionalProperties: false,
  // Un plan completo de antes no trae `alert` ni `place`: sigue valiendo.
  required: Object.keys(actionProperties).filter(key => key !== 'alert' && key !== 'place'), properties: actionProperties }
export const NOVA_PLAN_SCHEMA = Object.freeze({
  name: 'nova_actions', strict: true,
  schema: { type: 'object', additionalProperties: false,
    required: ['mode', 'actions', 'needsClarification', 'clarificationQuestion', 'userConfirmationText'],
    properties: {
      mode: { type: 'string', enum: NOVA_MODES },
      actions: { type: 'array', items: actionSchema },
      needsClarification: { type: 'boolean' }, clarificationQuestion: nullableString,
      userConfirmationText: { type: 'string' },
    },
  },
})

/**
 * Lo que de verdad escribe el modelo: cada tipo de acción con sus campos y nada
 * más. El contrato completo pide 19 campos por acción, casi todos null, y cada
 * uno se paga y se espera (cinco eventos: 4,7 s contra 3,4 s). `expandNovaPlan`
 * repone los ausentes con su valor neutro antes de validar; nunca inventa datos.
 * sourceText va primero para que el modelo cite antes de decidir la hora.
 */
const compactAction = (types, fields) => {
  const properties = { type: { type: 'string', enum: types }, sourceText: { type: 'string' },
    ...Object.fromEntries(fields.map(key => [key, actionProperties[key]])), confidence: actionProperties.confidence }
  return { type: 'object', additionalProperties: false, required: Object.keys(properties), properties }
}
export const NOVA_WIRE_SCHEMA = Object.freeze({
  name: 'nova_actions', strict: true,
  schema: { ...NOVA_PLAN_SCHEMA.schema, properties: { ...NOVA_PLAN_SCHEMA.schema.properties,
    actions: { type: 'array', items: { anyOf: [
      compactAction(['create_event', 'create_reminder'], ['title', 'subtitle', 'place', 'dateISO', 'time', 'durationMinutes', 'category', 'reminderOffsetMinutes', 'alert']),
      compactAction(['create_task', 'edit_task'], ['targetTaskId', 'title', 'dateISO', 'time', 'priority']),
      compactAction(['edit_event'], ['targetEventId', 'title', 'subtitle', 'place', 'dateISO', 'time', 'durationMinutes', 'reminderOffsetMinutes', 'alert']),
      compactAction(['complete_task', 'delete_task', 'delete_event'], ['targetEventId', 'targetTaskId', 'done']),
      compactAction(['save_memory', 'forget_memory'], ['memoryKey', 'memoryValue', 'memoryCategory']),
    ] } } } },
})
const neutralAction = Object.freeze({ title: '', subtitle: null, dateText: '', dateISO: null, time: null, durationMinutes: 0,
  category: 'otro', reminderOffsetMinutes: null, linkedToPreviousEvent: false, targetEventId: null, targetTaskId: null,
  done: null, priority: null, memoryKey: null, memoryValue: null, memoryCategory: null, alert: null, place: null })
/** Solo expande un plan compacto bien formado; cualquier otro sigue tal cual y lo rechaza el contrato. */
export function expandNovaPlan(payload) {
  return matchesSchema(payload, NOVA_WIRE_SCHEMA.schema)
    ? { ...payload, actions: payload.actions.map(action => ({ ...neutralAction, ...action })) } : payload
}

export const validCivilDate = value => {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false
  const d = new Date(`${value}T12:00:00Z`)
  return Number.isFinite(d.getTime()) && d.toISOString().slice(0, 10) === value
}
export const validClockTime = value => typeof value === 'string' && /^(?:[01]?\d|2[0-3]):[0-5]\d$/.test(value)
const norm = value => String(value || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim()
// Matching aliases never rewrite the user's visible title or create authority.
const activityNorm = value => norm(value).replace(/\bgym\b/g, 'gimnasio')
/** «Universidad» y «Universidad mañana» son la misma actividad. */
const sameActivity = (left, right) => {
  const [a, b] = [left, right].map(value => ` ${activityNorm(value).replace(/\b(?:hoy|manana|pasado|lunes|martes|miercoles|jueves|viernes|sabado|domingo|el|la|los|las|un|una|mi)\b/g, ' ').match(/[a-z0-9]+/g)?.join(' ') || ''} `)
  return a.trim().length > 2 && b.trim().length > 2 && (a.includes(b) || b.includes(a))
}
const detailAddsWords = (title, detail) => {
  const words = value => norm(value).match(/[\p{L}\p{N}]+/gu)?.join(' ') || ''
  const fragment = words(detail)
  return fragment.length > 0 && !(` ${words(title)} `).includes(` ${fragment} `)
}
const plainObject = value => value !== null && typeof value === 'object' && !Array.isArray(value)
const bounded = (value, max, allowEmpty = false) => typeof value === 'string' && value.length <= max && (allowEmpty || value.trim().length > 0)
const pastClaim = /\b(?:guard[eé]|agend[eé]|cre[eé]|borr[eé]|elimin[eé]|mov[ií]|actualic[eé]|registr[eé]|he (?:creado|guardado|borrado|completado)|te (?:lo )?recordar[eé]|te (?:voy a |lo voy a )?recordar|te avisar[eé]|voy a avisarte)\b/i
// «Alarma programada para mañana a las 6:30», «Te la apunto para el jueves»: también dicen que ya quedó. «Dime la hora y te lo anoto»
// y «¿Quedó algo por hacer? Te lo anoto», no: falta que conteste.
const doneNow = /(?:^|[.!\n]\s*)(?:(?:listo|perfecto|dale|ok|ya|bueno|genial|hecho|si|claro)[,.!]* )*(?:(?:alarma|recordatorio|aviso|tarea|evento|sesion|bloque) (?:programad|agendad|guardad|anotad|cread|pues?t|activad|agregad|reservad)[oa]s?\b(?!:)|te (?:l[oa]s? )?(?:apunto|anoto|agendo|agrego|programo|bloqueo|reservo|aparto)\b(?![^.!\n]*\b(?:si|cuando|apenas|en cuanto)\b))/
// Con su tilde: «cambié la hora» afirma, y «¿quieres que cambie la hora?» no.
const saysDone = /(?<!\p{L})(?:corregí|cambié|anoté|agregué|programé|reprogramé|reagendé|adelanté|atrasé|postergué|pospuse|apunté|cancelé|quité|saqué)(?!\p{L})/iu
// «No borré ninguna reunión» cuenta que no hizo nada.
const undone = text => String(text || '').normalize('NFC').replace(/(?<!\p{L})(?:no|sin que) (?:(?:te|me|se|lo|la|los|las|le|les|he|había) )*(?:guard|agend|cre|borr|elimin|mov|actualic|registr|correg|cambi|anot|agreg|program|reprogram|reagend|adelant|atras|posterg|pospus|apunt|cancel|quit|saqu|complet)(?:é|í|e|ado|ido)(?!\p{L})/giu, ' ')
// «¿Quieres que lo agende?» ofrece; «lo agendé» afirma. Sin tildes se ven iguales.
const offers = text => String(text || '').replace(/¿[^?]*\?/g, ' ').replace(/\b(?:que|para que|y)\s+(?:(?:te|me|se|lo|la|los|las)\s+)*(?:guarde|agende|cree|borre|elimine|actualice|registre|complete)\b/gi, ' ')
// «Complete: I have lived here…» es un ejercicio de inglés: ese verbo solo cuenta con su tilde.
export const claimsDone = text => pastClaim.test(norm(offers(undone(text)))) || saysDone.test(offers(undone(text))) || doneNow.test(norm(String(text || '').replace(/¿[^?]*\?/g, '¿'))) || /\bcompleté(?!\p{L})/iu.test(offers(text))
// «Claro, te lo recuerdo», «Anotado», «Te aviso mañana a las 9»: de algo que se acaba de pedir y no vino, tampoco quedó.
const promises = /(?:^|[.!\n]\s*)(?:(?:listo|perfecto|dale|ok|ya|bueno|genial|hecho|si|claro|por supuesto|obvio)[,.!]* )*(?:(?:yo )?te l[oa]s? (?:recuerdo|aviso)\b(?! *:)(?![^.!\n]*\b(?:si|apenas|en cuanto|cuando (?:(?:ya |l[oa]s? )*(?:este|esten|termin|acab|teng|encuentr)\w*))\b)|(?:(?:ya )?(?:te )?(?:l[oa]s? )?(?:qued[oa]n?|esta|dejo|deje) )?(?:anotad|agendad|guardad|apuntad|programad|hech)[oa]s? *(?=[.!,;]|$))/
const alerts1 = /(?:^|[.!\n]\s*)(?:(?:listo|perfecto|dale|ok|ya|bueno|genial|hecho|si|claro|por supuesto|obvio)[,.!]* )*(?:yo )?te aviso\b(?! *:)(?![^.!\n]*\b(?:si|apenas|en cuanto|cuando (?:(?:ya |l[oa]s? )*(?:este|esten|termin|acab|teng|encuentr)\w*))\b)/
const asksToKeep = /(?:^|[,.;:!¿]\s*|\by )(?:(?:oye|focus|hola|ya|porfa|por favor|porfavor|y|tambien|ah|ok|dale|bueno)[, ]+)*(?:recuerdame|recordame|acuerdame|hazme acordar|avisame|anot(?:a|ame|alo|ala)|apunt(?:a|ame)|agend(?:a|ame|alo|ala)|agreg(?:a|ame)|pon(?:me|le)?|program(?:a|ame)|guard(?:a|ame)|despiertame|que no se me olvide|no me dejes olvidar|necesito que me (?:recuerdes|avises)|me (?:puedes|podrias) (?:recordar|avisar|anotar|agendar)|me (?:recuerdas|avisas|anotas|agendas))\b|(?<!\b(?:dij[oe]|dijeron|dice[ns]?|escribi[oe]|puso|pidio|pide)[,:]? (?:que )?)\b(?:recuerdame|recordame|acuerdame|avisame|despiertame|hazme acordar)\b/
/** Pide guardar algo que no está, y contesta como si ya hubiera quedado. De lo que ya tiene, o si pregunta por eso, puede ser verdad:
 *  «Te aviso a las 10:30», de una salida guardada, lo es. */
const onlyPromises = (reply, message, items) => {
  const said = norm(message).trim(), plain = norm(String(reply || '').replace(/¿[^?]*\?/g, '¿'))
  if (!asksToKeep.test(said)) return false
  if (alerts1.test(plain) && !items.some(item => norm(item.title || item.label || '').match(/[a-z0-9ñ]{4,}/g)?.some(word => said.includes(word.slice(0, 5))))) return true
  // «Recuérdame el regalo del cumpleaños», «avísame la noche antes»: si ya fuera a sonar, lo habría dicho `remindsSaved` con su hora.
  if (/\b(?:recuerd|recordar|acuerd|acordar|avis|olvid)/.test(said) && (promises.test(plain) || alerts1.test(plain)) && !clockMentions(plain).length) return true
  return promises.test(plain)
    && (/\d|\b(?:una|media|hora|minutos|antes|manana|hoy|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/.test(said) || !items.some(item => groundedTitle(item.title || item.label, message, [])))
}
/** Lo que se dice cuando no quedó nada: sus palabras, lo que Focus le había ofrecido, o qué hacer con lo que nombró. Con un «sí» se hace. */
const nothingDone = (message, { events, tasks, history, context, ...rest }, isOpen, isSure = false) => {
  const asked = String(message).replace(/[«»]/g, '').replace(/\s+/g, ' ').replace(/[\s.]+$/, '').trim(), last = history.at(-1)
  const wants = asksChange(String(message), { events, tasks, history, ...rest }) || (asksToKeep.test(norm(asked)) || isSure && orders(message) ? 'order' : isSure && (isOff(message) || isMoved(message)) ? 'tells' : null)
  // «Dale», a «¿Muevo el yoga a las 20:00?», llega ya como «Dale. Mueve el yoga a las 20:00».
  const offered = wants === 'yes' || last?.role === 'assistant' && /\?\s*$/.test(last.content || '') && (/^(?:si+|dale|ya|ok|okay|claro|vale|bueno|perfecto|obvio|hazlo|de acuerdo|por favor|porfa)\b[^.]{0,24}\. \S/.test(norm(asked)) || agrees(asked.match(/^([^.]{1,40})\. \S/)?.[1] || '')) ? (String(last?.content || '').match(/¿[^¿?]*\?/g) || []).at(-1) : null
  // Ya se lo dijo una vez y volvió a fallar: preguntar lo mismo no lleva a nada.
  if (offered && /^(?:me falto esto|eso todavia no quedo|todavia no cambie nada)/.test(norm(last?.content))) return 'No me está resultando, y no cambié nada. Puedes hacerlo tocándolo en tu agenda, o dímelo con otras palabras.'
  if (offered) return `Eso todavía no quedó. ${offered}`
  if (wants === 'tells') {
    // «Ya mandé el informe»: lo que falta es marcarlo.
    const did = tasks.filter(task => !task.done && didIt(String(message), task)); if (did.length === 1) return `Todavía no lo marqué. ¿Marco «${String(did[0].label).slice(0, 60)}» como hecho?`
    const open = spokenOf(String(message), [...events, ...tasks].filter(item => !item.done && !item.completed && (!item.title || item.date >= (rest.today || '')))), about = [...new Set(open.map(item => item.title || item.label))]
    if (about.length > 1 && (isOff(message) || saysWhat(message)) && asked.length <= 200 && !isOpen) return `Me faltó esto: «${asked}». ¿Lo hago?`
    if (about.length !== 1) return 'Todavía no cambié nada. ¿Qué cambio?'
    // «Me cancelaron la cena»: quitarla es lo que falta, y con un «sí» se hace.
    const days = daysNamed(String(message), history, rest.today), [it] = (days.length && open.some(item => days.includes(item.date)) ? open.filter(item => days.includes(item.date)) : open).sort((one, other) => String(one.date).localeCompare(String(other.date))), name = `«${about[0].slice(0, 60)}»`
    // «Ya no voy más al yoga», y es todos los martes: son todos.
    if (isOff(message) && it.repeats && /\b(?:mas|nunca|jamas|definitivamente|para siempre)\b/.test(norm(message))) return `Todavía no cambié nada. ¿Quito ${name} de ${String(it.repeats).split(', hasta')[0]}?`
    if (isOff(message)) return `Todavía no cambié nada. ¿Quito ${name}${it.title && context ? `,${savedMoment(it, context)}` : it.title ? ' de tu agenda' : ' de tus tareas'}?`
    if (isMoved(message)) return `Todavía no cambié nada. ¿Para cuándo quedó ${name}?`
    if (saysWhat(message) && asked.length <= 200 && !isOpen) return `Me faltó esto: «${asked}». ¿Lo hago?`
    return `Todavía no cambié nada. ¿Qué hago con ${name}?`
  }
  if (wants !== 'order') return ''
  return asked.length <= 200 ? `Me faltó esto: «${asked}». ${isOpen ? 'Dímelo de nuevo y lo hago.' : '¿Lo hago?'}` : 'No alcancé a hacerlo: todavía no cambió nada. ¿Me lo dices de nuevo, una cosa a la vez?'
}
/** «Te avisaré a las 10:50», de algo que ya está en la agenda, no promete un cambio: eso avisa solo. Con los avisos apagados, solo «no te avisaré». */
const besidesAlerts = (text, told) => norm(text).replace(new RegExp(`${told === 'on' || /apagad|activ|encend|enciend|permit/.test(norm(text)) ? '' : 'no '}\\b(?:te (?:l[oa] )?(?:avisare|recordare)|voy a (?:avisar|recordar)te(?:l[oa])?|te (?:l[oa] )?(?:voy a )?(?:avisar|recordar))\\b`, 'g'), ' ')
const sentences = text => String(text || '').match(/[^.!?\n]+(?:[.!?]+|\n|$)\s*/g) || []
/** Lo que el modelo dice además del recibo, sin las frases que repiten «ya lo guardé». */
const besidesReceipt = text => sentences(text).filter(part => !claimsDone(part)
  && !/^\s*¡?(?:listo|hecho|anotado|agendado|guardado|perfecto|genial|ok|preparé|revisa)\b[^.!?]{0,60}[.!]*\s*$/i.test(part)
  && !/^\s*¡?(?:(?:lo|la|te|ya|voy a|también)\s+)*(?:guardaré|recordaré|anotaré|agendaré|tendré en cuenta|tendré presente|recordar|guardar)(?![\wáéíóú])/i.test(part)).join('').trim()
/** De lo que contesta al lado de «¡Bien! «X» vuelve hoy…»: sin «ya está tomada», «también marqué…» ni preguntas. */
const onlyTheAnswer = text => sentences(text).map(part => part.split(/;\s*/).filter(piece => !/\?/.test(piece) && !/\b(?:marque|complete|completaste|cumpliste|tomaste|(?:marcad|completad|cumplid|realizad|hech|tomad|list)[oa]s?)\b/.test(norm(piece)))
  .join('; ')).filter(part => part.trim()).map(part => part.replace(/^(\s*[«"¡¿]*)([a-zà-ÿ])/, (_, mark, letter) => mark + letter.toUpperCase()).replace(/[^.!?\s](?=\s*$)/, end => `${end}.`)).join('').trim()
/** «a las08:00», «¿lo agendo?.» y «descansa.】【。»: tropiezos de escritura del modelo. */
const tidy = (text, dateContext) => fixDayNames(String(text || '').replace(/【[^】]{0,40}】|[\u3000-\u303f]+/g, ''), dateContext)
  .replace(/\b(las|los|la|de|a|por|solo|en|y|hasta|desde|durante|cada|unos|unas|haz|máximo|son)(\d)/gi, '$1 $2').replace(/([?!])\./g, '$1').trim()
/** Un texto largo se corta donde termina una idea, no a mitad de palabra. */
const upToSentence = (text, limit) => {
  if (text.length <= limit) return text
  const cut = text.slice(0, limit), end = Math.max(cut.lastIndexOf('. '), cut.lastIndexOf('? '), cut.lastIndexOf('! '), cut.lastIndexOf('\n'))
  return (end > limit / 2 ? cut.slice(0, end + 1) : cut.replace(/\s+\S*$/, '')).trim()
}
const defaultQuestion = 'No me quedó claro qué quieres que anote. ¿Me dices la actividad y la hora?'
/**
 * Dudas de lectura: el servidor no encontró en el mensaje la palabra que esperaba,
 * pero la persona no lo prohibió y nada queda imposible. Nunca botan la respuesta:
 * la IA lo piensa otra vez y, si insiste, la persona ve el cambio y decide.
 */
export const NOVA_DOUBTS = new Set(['low_confidence', 'speculative_intent', 'missing_intent_evidence', 'explicit_time_conflict', 'date_changed_intent',
  'ambiguous_event', 'ambiguous_task', 'unchanged', 'missing_delete_intent', 'missing_edit_intent', 'missing_completion_intent', 'completion_state_conflict', 'task_date_changed_without_request',
  'unrequested_task_title', 'task_edit_as_creation', 'negated_activity', 'unrequested_creation', 'missing_create_intent', 'timed_departure_as_task',
  'task_with_invented_time', 'mode_action_conflict', 'ambiguous_partial_execution', 'redundant_capture_clarification', 'capture_without_action', 'missing_clarification', 'forgotten_routine',
  'pending_proposal_non_calendar_action', 'pending_proposal_incomplete_replacement', 'pending_proposal_duration_changed', 'pending_proposal_date_changed',
  'ambiguous_planned_constraint', 'planned_date_conflict', 'planned_time_constraint', 'planned_free_period_conflict', 'planned_sleep_conflict',
  'planned_schedule_conflict', 'planned_missing_activity', 'planned_session_count', 'planned_duration_constraint', 'planned_without_date', 'plan_left_as_tasks', 'past_time', 'past_date', 'told_not_requested'])
const negativeMutation = text => /\b(?:no|nunca|jamas)\s+(?:lo\s+|la\s+|me\s+)?(?:borres?|elimin\w*|cancel\w*|quit\w*|muev\w*|cambi\w*|edit\w*|guard\w*|agend\w*|crees?|olvides?)\b/.test(norm(text))
const speculative = text => /\b(?:quizas|tal vez|podriamos|creo que deberia|si pudiera|a lo mejor|estaba pensando|pensaba en|algun dia)\b/.test(norm(text))
const memoryIntent = text => /\b(?:recuerda que|acuerdate (?:de )?que|ten en cuenta que|recuerda:|guarda (?:que|esto|mi)|aprende que|prefiero|me gusta|no me gusta|mi \w+ (?:se llama|es)|\w+ es mi \w+|cuando diga|tengo un[ao]? \w+ llamad[oa])\b/.test(norm(text))
const forgetIntent = text => /\b(?:olvida|olvidate|borra|elimina)\b/.test(norm(text)) && !negativeMutation(text)
/**
 * «En 1 minuto», dicho a las 16:40:55: las 16:42, no las 16:41. Al minuto más
 * cercano, para que el aviso no llegue antes que la respuesta.
 */
const minutesFrom = (now, minutes) => Math.round((now + minutes * 60_000) / 60_000) * 60_000
// Spanish departure shorthand supplies minutes only in a motion utterance;
// quantities such as "en 20 cuotas" are not clock evidence.
export function relativeMotionMinutes(text) {
  const value = norm(text)
  if (!/\b(?:salgo|voy|salir|irme|ir)\b/.test(value) || speculative(value)
    || /[?¿]|\b(?:no|nunca|jamas|manana|ayer|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b|\d{4}-\d{2}-\d{2}/.test(value)) return null
  const explicit = relativeTimeEvidence(value)
  const matches = [...value.matchAll(/\ben\s+(\d{1,3})(?=\s+(?:me\s+voy|voy|salgo|tengo\s+que\s+(?:ir|salir)|(?:pa|para|a)\s+(?:la|el|las|los|donde)|al\b)\b|[.!]?$)/g)]
  if (explicit) return matches.length === 0 ? explicit.minutes : null
  if (/\b(?:minutos?|mins?|horas?|hrs?)\b/.test(value)) return null
  const minutes = matches.length === 1 ? Number(matches[0][1]) : 0
  return minutes > 0 && minutes <= 180 ? minutes : null
}
export function relativeDepartureSchedule(text, context) {
  const relativeMinutes = /\b(?:salgo|voy|salir|irme|ir)\b/.test(norm(text))
    ? relativeMotionMinutes(text) : relativeTimeEvidence(text)?.minutes ?? null
  const now = Date.parse(context?.nowISO)
  if (relativeMinutes === null || !Number.isFinite(now)) return null
  const clause = temporalClauses(sameBreath(text)).find(part => relativeTimeEvidence(part))
  const target = buildDateContext(saidClockNear(minutesFrom(now, relativeMinutes), clause, context), context.tz)
  return { source: 'relative_departure', relativeMinutes, dateISO: target.todayISO, time: target.currentTime24 }
}
/**
 * «A las 12, o sea como en dos horas más», dicho a las 10:09: son las 12:00, no
 * las 12:09. La hora de reloj manda y la espera solo la explica.
 */
function saidClockNear(instantMs, clause, context) {
  const clocks = clockMentions(clause)
  if (clocks.length !== 1) return instantMs
  const minute = clockMinutes(buildDateContext(instantMs, context.tz).currentTime24) % 720
  const gap = (clocks[0] - minute + 1080) % 720 - 360
  return Math.abs(gap) <= 40 ? instantMs + gap * 60_000 : instantMs
}
const sameBreath = text => String(text || '').replace(/\s*[,;]?\s*\b(o\s?sea|es decir|digamos)\b\s*[,;]?\s*/gi, ' $1 ')
/** Una hora ya resuelta por cada «en N horas más» de un mensaje con varias actividades. */
export function relativeSchedules(text, context) {
  const now = Date.parse(context?.nowISO)
  if (!Number.isFinite(now)) return []
  return relativeOffsets(sameBreath(text)).map(({ phrase, minutes }) => {
    const target = buildDateContext(saidClockNear(minutesFrom(now, minutes), phrase, context), context.tz)
    return { phrase, dateISO: target.todayISO, time: target.currentTime24 }
  })
}
/** «Recuérdame tomar agua cada 2 horas»: sin decir desde cuándo, el primero es en 2 horas. */
export function repeatedStart(text, context) {
  const value = norm(text), now = Date.parse(context?.nowISO), hours = { dos: 2, tres: 3 }
  const every = value.match(/\bcada (?:(una|dos|tres|1|2|3) )?horas?\b|\bcada (?:(\d{2}|quince|veinte|treinta) minutos|media hora)\b/)
  if (!every || !Number.isFinite(now) || /[?¿]|\b(?:desde|a partir|empiez\w*|empezando|parti\w*|a las?|hasta|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/.test(value)) return []
  const minutes = /minuto/.test(every[0]) ? Number(every[2]) || { quince: 15, veinte: 20, treinta: 30 }[every[2]] : /media/.test(every[0]) ? 30 : (hours[every[1]] || Number(every[1]) || 1) * 60
  const target = buildDateContext(Math.ceil((now + minutes * 60_000) / 300_000) * 300_000, context.tz)
  return [{ phrase: every[0], dateISO: target.todayISO, time: target.currentTime24 }]
}
/** «2 horas antes del dentista»: la hora sale del evento guardado que nombra. */
export function anchoredSchedules(text, events = [], context = {}) {
  if (/[?¿]|\b(?:avis|recuerd|acuerd)\w*/.test(norm(text))) return []
  return [...norm(text).matchAll(/((?:\d+|una?|dos|tres|media|quince|veinte|treinta)\s+(?:minutos|horas?)(?:\s+y\s+media)?\s+(antes|despues))\s+del?\s+(?:(?:la|el|mi)\s+)?([^,.;]{3,60})/g)].flatMap(([, margin, side, anchor]) => {
    const minutes = (side === 'antes' ? beforeOffsets : afterOffsets)(margin)[0]
    const named = events.filter(event => event?.id && event.date >= context.todayISO && !event.done && !event.completed && !event.cancelled && groundedTitle(norm(event.title), anchor, []))
    if (!minutes || named.length !== 1) return []
    const [start, rangeEnd] = String(named[0].time || '').split(/\s+-\s+/), from = clockMinutes(start)
    const at = side === 'antes' ? from - minutes : (clockMinutes(named[0].endTime || rangeEnd) ?? from) + minutes
    return from === null || at < 0 || at >= 1440 ? [] : [{ phrase: `${margin} de «${named[0].title}»`, dateISO: named[0].date,
      time: `${String(Math.floor(at / 60)).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}` }]
  })
}
/**
 * «Después de la reunión recuérdame llamar a Paula», y esa reunión ya está de 16:00 a 17:00: es a las 17:00. La hora sale de su
 * agenda, así que no se pregunta. Solo si habla de una sola cosa y se sabe cuándo termina («una pausa de 10 minutos» también).
 */
export function afterSchedules(text, events = [], context = {}) {
  const value = norm(text).replace(/\s+/g, ' '), today = context.todayISO
  if (!today || /\bno (?:me |lo |la )?(?:avis|recuerd)/.test(value)) return []
  const called = value.match(/\b(?:despues del?|luego del?|al terminar|cuando (?:termine|acabe)|terminando|apenas (?:termine|acabe)) (?:del? )?(?:(?:el|la|los|las|mi|esa|ese) )?([a-z][a-z ]{2,60})/)?.[1]?.split(/\b(?:avis[a-z]*|recuerd[a-z]*|acuerd[a-z]*|tengo|voy|vamos|quiero|necesito|para|pa|me|y|que|del?(?= (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|hoy)\b))\b/)[0].trim()
  const words = (called || '').replace(/\b(?:de )?(?:hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/g, ' ').match(/[a-z]{3,}/g)?.filter(word => !/^(?:con|del|los|las|una?|mis?|esta?|ese|esa|eso|esto)$/.test(word)) || []
  if (!words.length) return []
  const said = expectedCivilDate(value, context), now = clockMinutes(context.currentTime24)
  const named = events.filter(event => event?.id && event.date === (said || today) && !event.done && !event.completed && !event.cancelled && startMinutes(event) !== null && words.every(word => norm(event.title).split(/[^a-z0-9]+/).some(part => part.startsWith(word.slice(0, 6)))))
  if (named.length !== 1) return []
  const from = startMinutes(named[0]), ends = clockMinutes(named[0].endTime || String(named[0].time || '').split(/\s+-\s+/)[1]), lasts = Number(norm(named[0].title).match(/\bde (\d{1,3}) min/)?.[1]) || 0
  const at = ends > from ? ends : lasts ? from + lasts : null
  return at === null || at >= 1440 || named[0].date === today && at <= now ? [] : [{ phrase: `después de «${named[0].title}»`, dateISO: named[0].date, time: `${String(Math.floor(at / 60)).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}` }]
}
const instant = (dateISO, time) => Date.parse(`${dateISO}T${String(time).padStart(5, '0')}:00Z`)
// La cita del modelo puede cambiar puntos, comas o cifras («10 pm» por
// «10 p.m.», «una hora» por «1 hora») sin dejar de ser lo que dijo la persona.
const digits = Object.fromEntries(['cero','un','dos','tres','cuatro','cinco','seis','siete','ocho','nueve','diez','once','doce'].map((word, i) => [word, String(i)]))
const quoteTokens = text => (norm(text).replace(/\b([ap])\s*\.\s*m\b\.?/g, '$1m').replace(/(\d)([ap]m)\b/g, '$1 $2')
  .match(/[a-z0-9]+/g) || []).map(word => digits[/^un[ao]$/.test(word) ? 'un' : word] ?? word)
/** 'literal' si la cita está seguida en el mensaje; 'reordered' si usa solo sus palabras. */
function quoteMatch(source, scope) {
  const cited = quoteTokens(source), said = quoteTokens(scope)
  if (!cited.length) return null
  if (` ${said.join(' ')} `.includes(` ${cited.join(' ')} `)) return 'literal'
  const words = new Set(said)
  return cited.length >= 2 && cited.every(word => words.has(word)) ? 'reordered' : null
}
const anyTimeSignal = text => relativeTimeEvidence(text) !== null || relativeOffsets(text).length > 0 || clockMentions(text).length > 0 || clockRanges(text).length > 0 || relativeMotionMinutes(text) !== null || /\b(?:[012]?\d:[0-5]\d|a las? \w+|de \d{1,2} a \d{1,2}|tipo \w+|en (?:\d+|un[ao]?|dos|tres|media) (?:min\w*|hora\w*)|mediodia|medianoche|\d{1,2}\s*(?:am|pm)|(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|manana|hoy)\s+\d{1,2})\b/.test(norm(text))
const hasLocationTrigger = text => /\bcuando (?:llegue|llegues|salga|salgas|este|estes)\b/.test(norm(text))
/**
 * Las cláusulas completas donde está la cita. En un dictado largo cada cosa se
 * juzga por su frase: el «no», el «quizás» o el «todos los días» de una no son de
 * las demás, y suelen quedar justo afuera de lo que cita la IA.
 */
function phraseOf(quote, text) {
  const joint = /^(?:y|despues|desp|dsps?|luego|tambien|ademas)$/
  const tokens = value => quoteTokens(value).filter(word => !joint.test(word))
  const clauses = temporalClauses(text), cited = tokens(quote)
  const flat = clauses.flatMap((clause, index) => tokens(clause).map(word => ({ word, index })))
  const at = cited.length ? flat.findIndex((_, start) => cited.every((word, offset) => flat[start + offset]?.word === word)) : -1
  if (at < 0) return null
  const last = flat[at + cited.length - 1].index
  return { phrase: clauses.slice(flat[at].index, last + 1).join(', '), before: clauses.slice(0, last + 1).join(', ') }
}
/** Lo que se dijo entre la cita anterior, esta y la siguiente: «…de lunes a viernes [entro a las 9]». */
function aroundQuote(actions, index, text) {
  const value = norm(text), places = actions.map(action => norm(action?.sourceText)).map(quote => ({ quote, at: quote ? value.indexOf(quote) : -1 }))
  const mine = places[index]
  if (mine.at < 0) return { before: '', after: '' }
  const end = mine.at + mine.quote.length, others = places.filter((place, i) => i !== index && place.at >= 0)
  const from = Math.max(0, ...others.map(place => place.at + place.quote.length).filter(at => at <= mine.at))
  const to = Math.min(value.length, ...others.map(place => place.at).filter(at => at >= end))
  return { before: value.slice(from, mine.at).trim(), after: value.slice(end, to).trim() }
}
/** «Pasa el yoga y la cena al domingo», «el pan y el informe para mañana»: el día se dice una vez, al final, y es de las dos. */
function sharesDay(action, actions, message, context) {
  const value = norm(message), placeOf = item => { const quote = norm(item?.sourceText), at = quote ? value.indexOf(quote) : -1; return at < 0 ? null : { from: at, to: at + quote.length, quote } }
  let here = placeOf(action)
  for (let steps = 0; here && context && steps < 8 && !saysADay(here.quote) && !clockMentions(here.quote).length; steps++) {
    const next = actions.filter(item => item !== action && item?.dateISO === action.dateISO).map(placeOf).find(place => place && place.from > here.to - 1 && /^\s*(?:,|(?:,\s*)?(?:y|e|ni))\s*$/.test(value.slice(here.to, place.from)))
    if (!next) return false
    if (namesDay(next.quote, action.dateISO, context)) return true
    here = next
  }
  return false
}
/** El último día nombrado hasta esa frase («mañana a las 9…, a las 12…, a las 4 reunión») no es el del evento. */
function saidForOtherDay(before, dateISO, context) {
  const day = norm(before).replace(/\b(?:la|esta) manana\b/g, ' ')
    .match(/\b(?:pasado manana|manana|hoy|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/g)?.at(-1)
  const named = { hoy: context?.todayISO, manana: context?.tomorrow, 'pasado manana': context?.dayAfter }
  return !!day && validCivilDate(dateISO) && (day in named ? named[day] !== dateISO : weekdayName(dateISO) !== day)
}
/** Lo que se hace una vez aunque nombre dos días: «prueba martes y jueves» no es todas las semanas. */
const oneOff = /\b(?:prueba|examen|control|certamen|solemne|dentista|medic[oa]|doctora?|vuelo|viaj[eo]|entrega|cita|matrimonio|cumple\w*|fiesta|asado|partido|presentacion|entrevista|reunion|visita|concierto|capacitacion|charla|feria|torneo|congreso|seminario|turno|audiencia|tramite|hora (?:al|con|de))s?\b|\bexamenes\b/
/** Esto no se repite porque lo de antes se repita: «yoga todos los días a las 7 y dentista a las 5». */
const onceOnly = /\b(?:prueba|examen|certamen|dentista|medic[oa]|doctora?|vuelo|viaje|matrimonio|cumple\w*|fiesta|asado|entrevista|audiencia|tramite|hora (?:al|con|de))s?\b|\bexamenes\b/
/** «Parto con el informe ahora», «me pongo con eso altiro»: ya lo está haciendo. */
const startingNow = /\b(?:part[oi]|partire|empiezo|empezare|comienzo|arranco|me pongo|voy a (?:partir|empezar|ponerme)|estoy (?:partiendo|empezando))\b[^.;\n]{0,60}\b(?:ahora|altiro|al tiro|ya mismo|de inmediato|enseguida)\b|\b(?:ahora|altiro|al tiro)\b[^.;\n]{0,20}\b(?:part[oi]|empiezo|comienzo|arranco|me pongo)\b/
/** «Tengo reunión con Juan» cuenta algo; «mueve la reunión» pide un cambio. */
const tellsNew = text => /\b(?:tengo|tenemos|hay|voy|vamos|salgo|salimos|me junto|nos juntamos|me toca)\b/.test(norm(text))
const unnamed = new Set(['nada','todo','todos','toda','todas','eso','esto','esa','ese','esas','esos','esta','estas','ningun','ninguno','ninguna','evento','eventos','tareas','pendiente','pendientes','cosa','cosas','actividad','actividades','recordatorio','recordatorios','agenda','todavia','aun','ahora','porfa','favor','lunes','martes','miercoles','jueves','viernes','sabado','domingo'])
const namedWords = text => (norm(text).match(/[a-z0-9]{3,}/g) || []).filter(word => !notAbbreviation.has(word) && !unnamed.has(word))
/**
 * «No me agendes el gimnasio» habla del gimnasio, no de las otras diez cosas del
 * mensaje. «No agendes nada» y «no lo guardes» sí prohíben lo que se acaba de decir.
 */
function negatedAction(text, type, name = '', quote = '', offDay = () => false) {
  const verbs = type.startsWith('delete_') ? 'borr|elimin|cancel|quit|desagend'
    : type.startsWith('edit_') ? 'muev|mov|cambi|edit|modific|reagend|pon|pong'
      : type === 'complete_task' ? 'complet|termin(?!al)|marc'
        : type === 'forget_memory' ? 'olvid|borr|elimin' : 'guard|agend|crea|crees|anot'
  // «No me agendaste el fútbol» es un reclamo, no una prohibición.
  const pattern = new RegExp(`\\b(?:no|nunca|jamas)\\s+(?:(?:lo|la|los|las|me|quiero|quieras|debes|debemos|he|hemos|voy a|vayas a)\\s+){0,3}(?:${verbs})(?![a-z]*(?:aste|iste|aron|ieron)\\b)[a-z]*\\b([^.!?;]*)`, 'g')
  const value = norm(text), source = norm(quote)
  return [...value.matchAll(pattern)].some(match => {
    // «No cambies los eventos. Solo cambia la tarea…» protects events, not
    // the independently requested task. Unscoped or mixed prohibitions remain.
    const eventsOnly = /^\s+(?:(?:los|mis|esos)\s+)?eventos?\b/.test(match[1])
      && !/\b(?:tareas?|pendientes?|nada|todo|todos|toda|todas)\b/.test(match[1])
    const explicitTaskClause = value.split(/[.!?;]/).some(clause =>
      /^(?:solo\s+)?(?:cambia\w*|modifica\w*|edita\w*|pon)\s+la\s+tarea\b/.test(clause.trim()))
    if (type === 'edit_task' && eventsOnly && explicitTaskClause) return false
    if (/^\s+(?:nada\s+mas|mas|ningun\w*\s+otr\w*|otr[oa]s?)\b/.test(match[1])) return false // «y no agendes nada más»
    // «No borres todo, solo la clase de mañana»: la clase sí.
    const only = match[1].match(/\b(?:solo|solamente|unicamente|sino|pero si)\b(.*)$/)?.[1]
    if (only && name && groundedTitle(name, only, [])) return false
    const verbEnd = match.index + match[0].length - match[1].length, start = source ? value.indexOf(source) : -1
    // La cita es justo lo prohibido, con o sin su «no».
    if (start >= match.index ? start <= verbEnd + 12 : start >= 0 && start + source.length > verbEnd && !namedWords(value.slice(start, match.index)).length) return true
    // «No me agendes nada para el viernes» no toca lo de los otros días.
    if (/^\s+(?:nada|tod[oa]s?|ningun\w*)\b/.test(match[1])) return !offDay(match[1].split(/,|\b(?:y|pero|porque|ya que)\b/)[0])
    const object = match[1].split(/,|\b(?:y|pero|porque|ya que|que|a las?|para|hasta|cuando|tengo|hay|voy)\b/).map(namedWords).find(words => words.length) || []
    // «…gimnasio a las siete, no lo agendes»: habla de lo que venía justo antes.
    const about = object.length ? object : namedWords(temporalClauses(value.slice(0, match.index)).at(-1) || '')
    return !about.length || !name || groundedTitle(name, about.slice(0, 4).join(' '), [])
  })
}
function oneTypoApart(left, right) {
  if (Math.min(left.length, right.length) < 5 || Math.abs(left.length - right.length) > 1) return false
  let a = 0, b = 0, edits = 0
  while (a < left.length && b < right.length) {
    if (left[a] === right[b]) { a++; b++; continue }
    if (++edits > 1) return false
    if (left.length >= right.length) a++
    if (right.length >= left.length) b++
  }
  return edits + (left.length-a) + (right.length-b) <= 1
}
// Short infinitives need an activity at the start (optionally after a date),
// rather than matching incidental mentions in questions or personal facts.
const shortTaskIntent = text => /^(?:por favor[, ]+)?(?:(?:hoy|manana|pasado manana|esta (?:manana|tarde|noche)|el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))(?: por la (?:manana|tarde|noche))?[, :]?\s+)?(?:ver|ir|dar)\s+\S/.test(norm(text))
const negatedShortTask = text => /\b(?:no|nunca|jamas)\s+(?:(?:quiero|puedo|debo|voy a)\s+)?(?:ver|ir|dar)\b/.test(norm(text))
// First-person departures are captures in the composer. This authorizes the
// model's interpretation only; it supplies neither a title nor a missing hour.
const motionCaptureIntent = text => !speculative(text) && !/[?¿]|\b(?:no|nunca|jamas)\b/.test(norm(text))
  && /^(?:(?:hoy|manana|pasado manana|esta (?:tarde|noche))\s+)?(?:(?:despues (?:de|del) (?:almuerzo|comer)|por la (?:manana|tarde|noche))\s+)?(?:me voy|voy|salgo)\s+(?:a|al|pa|para|donde)\b/.test(norm(text))
const createIntent = text => !negatedShortTask(text) && (/\b(?:no se (?:me|nos) (?:olvide|olviden|pase|pasen|vaya)|no me dejes olvidar|no (?:me )?(?:puedo|quiero|debo) olvidar(?:me)?|necesito|tengo que|debo|quiero|anota|agend\w*|crea\w*|agrega\w*|recuerd\w*|acuerd\w*|avis\w*|pendiente|tarea|no olvidar|[a-z]{3,}(?:ar|er|ir))\b/.test(norm(text)) || shortTaskIntent(text) || motionCaptureIntent(text))
/** «Otra a las 8», «una igual el viernes», «repítelo»: pide otra de lo que se acaba de guardar. */
const moreOfIt = /\b(?:otr[oa]s?(?! (?:cosas?|temas?|dias?|horas?|momento|rato|vez|veces|preguntas?|favor)\b)|un[oa]s? (?:mas|igual(?:es)?)|igual(?:es|itos?|itas?)?|(?:lo|la|el) mism[oa]|tambien|repit[ae]\w*|repet\w*|duplic\w*|copia\w*|replic\w*)\b|^(?:y )?un[oa] (?:el|para|pa|a las?|manana|pasado|hoy|este|esta|en la)\b/
/** Habla de avisos: solo así se le quitan a algo. */
const aboutAlerts = /\b(?:avis\w*|alarm\w*|alert\w*|notific\w*|recuerd\w*|recorda\w*|recordator\w*|acuerd\w*|suen\w*|sonar|despiert\w*|despert\w*|silenci\w*|molest\w*|vibr\w*|timbr\w*|bulla|ruido)\b/
const conversational = text => /^(?:[¿?]\s*)?(?:ayudame a (?:ordenar|organizar|priorizar)|no se (?:por donde|como) empezar|que (?:es mejor|deberia|conviene)|por donde (?:empiezo|empezar))\b/.test(norm(text))
/** «¿Puedo ir al banco mañana a las 11 o tengo algo?»: pregunta y nada más. «¿Me agendas…?» sí pide. */
const onlyAsks = text => /^\W*¿[^¿?]*\?\W*$/.test(String(text || ''))
  && /^\W*(?:y (?:si )?)?(?:puedo|podria|podre|deberia|alcanzo|conviene|me conviene|sera|que|cual(?:es)?|cuando|como|donde|cuant[oa]s?|a que hora|tengo|hay|estoy|esta|sigue|es)\b/.test(norm(text))
  && !/\b(?:agend|anot|agreg|guard|recuerd|record|avis|acuerd|program|crea|pon(?:er|me|le|lo)?)/.test(norm(text))
// «Pan, leche y huevos»: el mensaje es solo la lista de lo que la IA anotó.
const justNames = (text, incoming) => {
  const titles = norm(incoming.map(item => item?.title || '').join(' ')), named = (norm(text).match(/[a-z0-9]{3,}/g) || []).filter(word => !/^(?:con|para|del|los|las|una|uno|unos|unas|mas|por|que)$/.test(word))
  return named.length > 0 && named.every(word => titles.includes(word))
    && !/[?¿]|\b(?:no|ni|nunca|si|que|como|donde|cuando|me|te|se|estoy|estas|esta|estamos|estan|soy|eres|es|son|somos|ando|tengo|tienes|tiene|tenemos|siento|creo|quizas|tal vez|muy|tan|hola|gracias)\b/.test(norm(text))
}
// A conversational question is not a missing field in a capture. Recover only
// explicit capture requests mislabeled chat_only; keep advice in the chat flow.
const captureRequest = text => !conversational(text) && !negatedShortTask(text) && (/^(?:por favor[, ]+)?(?:necesito|tengo que|debo|quiero|anota|agend\w*|crea\w*|agrega\w*|ponme|recuerd\w*|acuerd\w*|avis\w*|pendiente|tarea|no olvidar|[a-z]{3,}(?:ar|er|ir))\b/.test(norm(text)) || shortTaskIntent(text))
const informational = text => /^(?:que (?:tengo|hay|sabes|recuerdas)|cuales|como (?:voy|estan)|muestrame|dime (?:que|mis)|ordena|organiza|resume|resumen)\b/.test(norm(text))
/** «Separar un rato para las cajas» se llama «Las cajas»: apartar el tiempo no es la actividad. «Reservar una hora para el dentista» sí lo es. */
const setsAside = /^(?:(?:separar|apartar|bloquear)(?:me|te)? (?:una?|unas|dos|tres|\d+) (?:rat(?:it)?o|espacio|hueco|bloque|horas?|minutos|tarde|mañana)|(?:separar|apartar|bloquear|reservar)(?:me|te)? (?:un )?(?:rat(?:it)?o|espacio|hueco|bloque|tiempo)) para (?=\S.{2})/i
const genericTitle = /^(?:evento|recordatorio|tarea|horas?|hoy|ma[nñ]ana|\d{1,2}(?::\d{2})?)$/i
const reminderInstruction = /\b(?:acu[eé]rdame|acu[eé]rdate|recu[eé]rdame|recordame|av[ií]same|que\s+no\s+se\s+me\s+olvide|no\s+me\s+dejes\s+olvidar)\b/i
// «Ordenar la pieza» es una tarea; «ordéname la tarde» o «un día bien ordenado», un plan.
const agendaNoun = '(?:dias?|semana|tarde|noche|manana|hoy|agenda|horario|calendario|pendientes|tareas|actividades|cosas|prioridades|tiempo|vida|eso|esto|lunes|martes|miercoles|jueves|viernes|sabado|domingo)'
const ordersAgenda = new RegExp(`\\borden(?!ador|anza)\\w*\\s*(?:$|[:.,;!?]|(?:(?:me|mi|mis|el|la|lo|los|las|todo|toda|todos|todas|bien|un|poco|para|por|de|este|esta)\\s+)*${agendaNoun}\\b)|\\b${agendaNoun}\\s+(?:(?:bien|mas|todo|un|poco|super)\\s+)*ordenad[oa]s?\\b`)
const planningIntent = text => (/\b(?:organizame|organiza|planificame|planifica|reorganiza\w*|distribuye|armame)\b/.test(norm(text)) || ordersAgenda.test(norm(text)))
  && /\b(?:dia|hoy|manana|tarde|noche|semana|horario|agenda|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/.test(norm(text))
  && !/\bno (?:quiero que |me )?(?:organiz\w*|orden\w*|planifi\w*)\b/.test(norm(text))
export function clockMinutes(value) {
  const match = String(value || '').trim().match(/^(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?$/i)
  if (!match) return null
  let hour = Number(match[1])
  if (match[3]) hour = hour % 12 + (match[3].toUpperCase() === 'PM' ? 12 : 0)
  return hour * 60 + Number(match[2] || 0)
}
function constraintClock(hourText, minuteText, period) {
  let hour = Number(hourText)
  if (period) {
    if (hour < 1 || hour > 12) return null
    hour = hour % 12 + (period === 'pm' ? 12 : 0)
  } else if (hour > 23 || (hour < 13 && minuteText == null && !/^0\d$/.test(hourText))) return null
  return hour * 60 + Number(minuteText || 0)
}
function explicitPlanningWindows(text) {
  const weekdays = ['domingo','lunes','martes','miercoles','jueves','viernes','sabado']
  const weekday = `(?:${weekdays.join('|')})`
  const clock = '(\\d{1,2})(?::([0-5]\\d))?\\s*(am|pm)?'
  const free = [], sleep = []; let ambiguous = false
  const freePattern = new RegExp(`\\b(?:deja\\w*|dej\\w*|manten\\w*)\\s+((?:(?:el|los)\\s+)?${weekday}(?:\\s*(?:,|y)\\s*(?:(?:el|los)\\s+)?${weekday})*)(?:\\s+por\\s+la\\s+(?:tarde|noche))?\\s+libres?\\s+desde\\s+(?:las?\\s+)?${clock}(?=[\\s.,;!?]|$)`, 'g')
  for (const match of text.matchAll(freePattern)) {
    if (/\bno\s*$/.test(text.slice(0, match.index))) continue
    const from = constraintClock(match[2], match[3], match[4])
    if (from === null) { ambiguous = true; continue }
    free.push({ days: weekdays.flatMap((day,index) => match[1].includes(day) ? [index] : []), from })
  }
  const sleepPattern = new RegExp(`\\b(?:sueno|duermo|dormir)\\s+(?:de|desde)\\s+(?:las?\\s+)?${clock}\\s+(?:a|hasta)\\s+(?:las?\\s+)?${clock}(?=[\\s.,;!?]|$)`, 'g')
  for (const match of text.matchAll(sleepPattern)) {
    if (/\bno\s*$/.test(text.slice(0, match.index))) continue
    const from = constraintClock(match[1], match[2], match[3]), to = constraintClock(match[4], match[5], match[6])
    if (from === null || to === null || from === to) { ambiguous = true; continue }
    sleep.push(...(from < to ? [{ from, to }] : [{ from, to: 1440 }, { from: 0, to }]))
  }
  return { free, sleep, ambiguous }
}
/** «Estudiar para la prueba del viernes», «terminar el informe para el jueves»: hasta qué día sirve hacerlo. */
function preparationLimits(text, dateContext) {
  const pattern = /\b([a-z]{4,}?)(?:ar|er|ir)\b[^.;,\n]{0,40}?\bpara\s+(?:la|el|las|los|una?|mi)\s+(?:[a-z ]{0,40}?\b(?:del?|el|de este)\s+)?((?:pasado )?manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/g
  const next = name => [1, 2, 3, 4, 5, 6, 7].map(offset => addCivilDays(dateContext.todayISO, offset)).find(date => weekdayName(date) === name)
  // Para una prueba se llega preparado: el mismo día ya es tarde, salvo que hoy no quede tiempo.
  const before = (said, date) => !/\b(?:prueba|examen|certamen|control|solemne|disertacion|presentacion|exposicion|entrevista)\b/.test(said) || date <= dateContext.todayISO
    || date === addCivilDays(dateContext.todayISO, 1) && dateContext.currentTime24 >= '21:30' ? date : addCivilDays(date, -1)
  return !dateContext?.todayISO ? [] : [...norm(text).matchAll(pattern)].map(([said, stem, day]) => ({ said, stem, until: before(said, expectedCivilDate(day, dateContext) || next(day)) }))
}
/** El día exacto, ya calculado: sola, la IA agendaba el estudio después de la prueba. */
export const deadlineNote = (text, dateContext) => preparationLimits(text, dateContext).map(({ said, until }) => ` «${said}» va a más tardar el ${until}, mejor antes.`).join('')
/** `settled`: días que ya tenía la propuesta en pantalla; un ajuste a una sola cosa no los discute. */
function planningIssues(schedules, events, scope, dateContext, settled = null) {
  const issues = new Set(), limits = preparationLimits(scope, dateContext)
  const text = activityNorm(scope), windows = explicitPlanningWindows(text)
  if (windows.ambiguous) issues.add('ambiguous_planned_constraint')
  const edited = new Set(schedules.map(item => item.id).filter(Boolean))
  const fixed = events.filter(event => !edited.has(event.id)).map(event => {
    const [start, rangeEnd] = String(event.time || '').split(/\s+-\s+/)
    const from = clockMinutes(start), to = clockMinutes(event.endTime || rangeEnd)
    return { date: event.date, from, to: to != null && to > from ? to : from, title: event.title }
  }).filter(event => event.from != null)
  const intervals = []
  // «Estudiar para la prueba de mañana» no pide el plan para mañana.
  const day = !/\bsemana\b/.test(text) ? expectedCivilDate(limits.reduce((rest, { said }) => rest.replace(said, ' '), norm(scope)), dateContext) : null
  for (const item of schedules) {
    const from = clockMinutes(item.time), to = from + item.duration
    if (from == null || to > 1440) { issues.add('invalid_planned_interval'); continue }
    if (day && item.date !== day && !settled?.has(item.date) && !namesDay(scope, item.date, dateContext) && !beforeDeadline(scope, item.date, dateContext)) issues.add('planned_date_conflict')
    if (limits.some(({ stem, until }) => item.date > until && norm(item.title).includes(stem))) issues.add('planned_date_conflict')
    for (const match of text.matchAll(/\bno\s+([^.;,]{0,80}?)\b(antes|despues)\s+(?:de\s+)?(?:las?\s*)?(\d{1,2})(?::(\d{2}))?(?:\s*(am|pm))?/g)) {
      let hour = Number(match[3])
      if (match[5]) hour = hour % 12 + (match[5] === 'pm' ? 12 : 0)
      else if (match[2] === 'despues' && hour < 12) hour += 12
      const bound = hour * 60 + Number(match[4] || 0)
      const specific = /\bestudi\w*\b/.test(match[1]) ? /\bestudi\w*\b/.test(norm(item.title)) : true
      if (specific && (match[2] === 'antes' ? from < bound : to > bound)) issues.add('planned_time_constraint')
    }
    const weekday = new Date(`${item.date}T12:00Z`).getUTCDay()
    const overlapsWindow = window => to === from ? from >= window.from && from < window.to : from < window.to && to > window.from
    const explicitFree = windows.free.filter(window => window.days.includes(weekday))
    if (explicitFree.some(window => overlapsWindow({ from: window.from, to: 1440 }))) issues.add('planned_free_period_conflict')
    if (windows.sleep.some(overlapsWindow)) issues.add('planned_sleep_conflict')
    const freeNight = text.match(/(?:deja\w*|dej\w*)[^.;]{0,100}\bnoche\b[^.;]{0,20}\blibres?\b/)
    if (!explicitFree.length && freeNight && (from >= 18 * 60 || to > 18 * 60)) {
      const weekdays = ['domingo','lunes','martes','miercoles','jueves','viernes','sabado']
      if (freeNight[0].includes(weekdays[weekday])) issues.add('planned_free_period_conflict')
    }
    const overlaps = other => other.date === item.date && (from === other.from
      || to > from && other.from >= from && other.from < to
      || other.to > other.from && from >= other.from && from < other.to)
    if (fixed.some(overlaps) || intervals.some(overlaps)) issues.add('planned_schedule_conflict')
    intervals.push({ date: item.date, from, to, title: item.title })
  }
  // Enforce a stated work block when its activity is explicitly nearby. This
  // does not infer a duration for an unnamed activity or convert a vague wish.
  const numbers = { una: 1, un: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6 }
  if (!schedules.length) return [...issues]
  for (const match of text.matchAll(/\b(\d{1,2}|una|un|dos|tres|cuatro|cinco|seis) horas?\b/g)) {
    const required = (numbers[match[1]] || Number(match[1])) * 60
    const start = Math.max(text.lastIndexOf(',', match.index), text.lastIndexOf(';', match.index), 0)
    const end = text.indexOf(',', match.index + match[0].length)
    const clause = text.slice(start, end < 0 ? text.length : end)
    const offset = match.index - start
    const after = text.slice(match.index + match[0].length).replace(/^\s+en\s+total\b/, '')
    const explicitSubject = after.match(/^\s+(?:con|de|para|en)\s+(.{1,60}?)(?=\s+y\s+|[.;,]|$)/)?.[1]?.trim()
    const subjectStem = explicitSubject?.match(/[a-z]{3,}/)?.[0]?.replace(/(?:ar|er|ir|io|o)$/, '')
    const candidates = [...new Set(schedules.map(item => activityNorm(item.title)))].map(title => {
      const word = title.match(/[a-z]{4,}/)?.[0]?.replace(/(?:ar|er|ir|io|o)$/, '')
      const position = word ? clause.indexOf(word) : -1
      return { title, distance: subjectStem ? title.includes(subjectStem) ? 0 : Infinity
        : position < 0 ? Infinity : position < offset ? offset - position : position - offset + 30 }
    }).sort((a,b) => a.distance-b.distance)
    const candidate = candidates[0]
    if (subjectStem && (!candidate || !Number.isFinite(candidate.distance))) { issues.add('planned_missing_activity'); continue }
    if (!candidate || candidate.distance > 60 || (!subjectStem && candidates[1]?.distance === candidate.distance)) continue
    const matching = schedules.filter(item => subjectStem ? activityNorm(item.title).includes(subjectStem) : activityNorm(item.title) === candidate.title)
    const minutes = matching.reduce((sum,item) => sum+item.duration,0)
    const prefix = text.slice(Math.max(start,match.index-30),match.index)
    const sessions = prefix.match(/\b(\d{1,2}|una|un|dos|tres|cuatro|cinco|seis)\s+(?:sesion(?:es)?|entrenamientos?|bloques?)\s+de\s*$/)
    if (sessions) {
      const count = numbers[sessions[1]] || Number(sessions[1])
      if (matching.length !== count) issues.add('planned_session_count')
      if (matching.some(item => item.duration !== required)) issues.add('planned_duration_constraint')
      continue
    }
    const minimum = /(?:minimo|al menos)\s*$/.test(prefix)
    const maximum = /(?:maximo|no mas de)\s*$/.test(prefix)
    if (maximum ? minutes > required : minimum ? minutes < required : minutes !== required) issues.add('planned_duration_constraint')
  }
  return [...issues]
}
/**
 * Mover un bloque del plan puede dejarlo encima de otro. Si su hora la eligió la IA,
 * se corre al hueco más cercano de la misma mañana, tarde o noche; lo que dijo la
 * persona no se toca, y si no cabe queda como estaba para avisar del choque.
 */
function makeRoom(incoming, { events, kept, said, dateContext, fixed = () => false }) {
  const span = (date, from, to) => ({ date, from, to: Math.max(from, to ?? from) })
  const clash = (a, b) => a.date === b.date && (a.from === b.from || a.to > a.from && b.from >= a.from && b.from < a.to || b.to > b.from && a.from >= b.from && a.from < b.to)
  const edited = new Set(incoming.map(a => a?.targetEventId).filter(Boolean))
  const placed = events.filter(event => !edited.has(event.id)).flatMap(event => {
    const [start, end] = String(event.time || '').split(/\s+-\s+/), from = clockMinutes(start)
    return from === null ? [] : [span(event.date, from, clockMinutes(event.endTime || end))]
  })
  const blocks = incoming.map(a => a?.type === 'create_event' && validCivilDate(a.dateISO) && validClockTime(a.time)
    ? span(a.dateISO, clockMinutes(a.time), clockMinutes(a.time) + (a.durationMinutes || 0)) : null)
  const stays = blocks.map((block, index) => !!block && (saysClock(said, incoming[index].time) || fixed(incoming[index])
    || kept.some(item => norm(item.title) === norm(incoming[index].title) && item.date === block.date && clockMinutes(item.time) === block.from)))
  placed.push(...blocks.filter((block, index) => stays[index]))
  return incoming.map((a, index) => {
    const block = blocks[index]
    if (!block || stays[index]) return a
    const length = block.to - block.from, now = block.date === dateContext?.todayISO ? clockMinutes(dateContext.currentTime24) ?? 0 : 0
    const [opens, closes] = [[8 * 60, 13 * 60], [13 * 60, 19 * 60], [19 * 60, 23 * 60]].find(([, end]) => block.from < end) || [0, 1440]
    const free = from => !placed.some(other => clash(span(block.date, from, from + length), other))
    const steps = Array.from({ length: 24 }, (_, step) => (step + 1) * 15).flatMap(step => [block.from + step, block.from - step])
    const from = free(block.from) ? block.from : steps.find(at => at >= Math.max(opens, now) && at < closes && at + length <= 23 * 60 && free(at)) ?? block.from
    placed.push(span(block.date, from, from + length))
    return from === block.from ? a : { ...a, time: `${String(Math.floor(from / 60)).padStart(2, '0')}:${String(from % 60).padStart(2, '0')}` }
  })
}
// Infinitive/reflexive forms share evidence only for creation titles. This
// never broadens ID/reference matching for edits or destructive actions.
const creationActivityNorm = value => activityNorm(value).replace(/\b(?:me voy|salgo|irme|irse)\b/g, 'salir')
function groundedTitle(title, source, memories) {
  const ignored = new Set(['para','con','sin','una','uno','las','los','del','que','por','hoy','manana','tarea','evento','recordatorio','reunion'])
  const words = creationActivityNorm(title).match(/[a-z0-9]{3,}/g)?.filter(w => !ignored.has(w)) || []
  const evidence = creationActivityNorm(source + ' ' + memories.map(m => typeof m === 'string' ? m : m?.content || '').join(' '))
  if (!words.length) return evidence.includes(norm(title))
  // «Semana» lleva «Ana» adentro, «martes» lleva «arte» y «ahora», «hora»: una palabra corta vale entera o al principio de otra.
  const tokens = evidence.split(/\W+/), spans = words.some(word => /^(?:horas?|dias?|semanas?|mes(?:es)?|tardes?|noches?|medi[oa]|ratos?|minutos?)$/.test(word)) ? withoutSpans(evidence).split(/\W+/) : tokens
  return telling(words).some(word => {
    const said = /^(?:horas?|dias?|semanas?|mes(?:es)?|tardes?|noches?|medi[oa]|ratos?|minutos?)$/.test(word) ? spans : tokens
    return word.length <= 3 ? said.some(token => token === word || token === `${word}s` || token === `${word}es`) : word.length === 4 || said === spans && spans !== tokens ? said.some(token => token.startsWith(word)) : evidence.includes(word)
      || tokens.some(token => oneTypoApart(word, token))
  })
}
// «A la u», «al doc», «el cumple»: la gente abrevia y el modelo escribe la palabra
// completa, o deja un título sin palabras de tres letras («Ir a la U»). Vale solo
// para títulos nuevos: nunca para decidir qué evento guardado se cambia o borra.
const titleFiller = new Set(['a','al','de','del','el','en','la','las','lo','los','mi','mis','un','una','y','con','por','para','ir','voy','tengo','hoy'])
const notAbbreviation = new Set([...titleFiller, 'como','cada','esta','este','hora','horas','manana','tarde','noche','media','mas','muy','que','sin','sus','tipo','desde','despues','antes','luego','tambien','cuarto'])
const alsoCalled = { u: ['universidad'], tv: ['television'], pega: ['trabajo', 'trabajar', 'turno'], pegas: ['trabajos'], laburo: ['trabajo'], carrete: ['fiesta', 'salida'], guagua: ['bebe'], micro: ['bus'], polola: ['novia', 'pareja'], pololo: ['novio', 'pareja'], plata: ['dinero'], chelas: ['cervezas'], ramo: ['asignatura', 'curso'], celu: ['celular', 'telefono'], compu: ['computador'], peluca: ['peluqueria'] }
function groundedNewTitle(title, source, memories) {
  if (groundedTitle(title, source, memories)) return true
  const said = (activityNorm(source).match(/[a-z0-9]+/g) || []).flatMap(word => [word, ...(alsoCalled[word] || [])])
  const words = (activityNorm(title).match(/[a-z0-9]+/g) || []).filter(word => !titleFiller.has(word))
  if (!words.length) return false
  // «Levantarse» sale de «me levanto»; «Entrenamiento», de «entreno».
  if (words.some(word => word.length >= 6 && said.some(token => token.length >= 5 && !notAbbreviation.has(token) && token.slice(0, 5) === word.slice(0, 5)))) return true
  return words.some(word => word.length < 3 ? /^[a-z]+$/.test(word) && said.includes(word) : said.some(token => token === word
    || token.length >= 3 && !notAbbreviation.has(token) && word.length > token.length && word.startsWith(token)))
}
const alive1 = item => !!item?.id && !item.done && !item.completed && !item.cancelled
/** Queda justo después (o antes) de otra: la hora se calcula con ella, y la que nombra la frase es la que tiene ahora. */
function beside(action, original, own, incoming, events) {
  const now = startMinutes(original), time = clockMinutes(action.time), lasts = action.durationMinutes || lengthOf(original) || 0
  if (now === null || time === null || !/\b(?:pegad[oa]s?|junt(?:o|a|it[oa])|seguid[oa]s?|a continuacion|justo (?:despues|antes)|inmediatamente|enseguida|al tiro|sin (?:hueco|espacio)s?)\b/.test(norm(own)) || clockMentions(own).some(clock => clock !== now % 720)) return false
  const date = action.dateISO || original.date
  return events.filter(event => alive1(event) && event.id !== original.id).some(event => {
    const moved = incoming.find(other => other?.type === 'edit_event' && other.targetEventId === event.id), start = moved?.time ? clockMinutes(moved.time) : startMinutes(event)
    if ((moved?.dateISO || event.date) !== date || start === null) return false
    return start + (moved?.durationMinutes || lengthOf(event) || 0) === time || lasts > 0 && time + lasts === start
  })
}
/** «Almorzar» y «Comer» salen de «almuerzo» y «comida», dichos en esa misma frase. */
function sameRoot(title, phrase) {
  const roots = text => namedWords(text).filter(word => word.length > 3).map(word => word.replace(/ue/g, 'o').replace(/ie/g, 'e').slice(0, 3))
  const said = new Set(roots(phrase))
  return roots(title).some(root => said.has(root))
}
// «A las 7:45…, a las 20 para las 10… y a las 12:30…»: una hora sin AM/PM dicha
// entre otras dos del mismo día va entre ellas. Solo corrige la mitad del día
// cuando la elegida rompe ese orden y la otra lo cumple.
const eveningActivity = /\b(?:cen(?:a|as|ar|amos|an|e|en|emos|o)\b|carrete\w*|fiesta\w*|pelicula\w*|peli|cine|concierto\w*|bar|tragos?|copete\w*|dormir\w*|asado\w*|previa|discoteca|disco)\b/
function inSpokenOrder(incoming, message, context) {
  const clauses = temporalClauses(message), now = clockMinutes(context?.currentTime24)
  // De noche, «avísame a las 2 para irme» es dentro de un rato: a las 00:40 quedaba para las dos de la tarde.
  const soon = (action, at, phrase) => now !== null && (now >= 1260 || now < 300) && action.dateISO === (at > now ? context.todayISO : context.tomorrow) && (at - now + 1440) % 1440 <= 300
    && !saysADay(phrase) && !byDay.test(`${phrase} ${norm(action.title)}`)
  const saidPeriod = /\b(?:[ap]\s*\.?\s*m|tarde|noche|madrugada|(?:de|en|por) la manana|1[3-9]|2[0-3]\s*(?:[:.]|hrs?|horas?))\b/
  return incoming.map((action, i) => {
    const at = validClockTime(action?.time) && action.dateISO ? clockMinutes(action.time) : null
    // «A las 4:30 reunión» es de la tarde si nadie dijo madrugada, viaje ni fiesta.
    if (['create_event', 'create_reminder'].includes(action?.type) && at >= 60 && at < 360) {
      const phrase = norm(saysClock(action.sourceText, action.time) ? action.sourceText : clauses.find(clause => saysClock(clause, action.time)))
      const eve = incoming[i - 1], late = eve && validClockTime(eve.time) && clockMinutes(eve.time) >= 1080 && [action.dateISO, addCivilDays(action.dateISO, -1)].includes(eve.dateISO)
      if (phrase && !late && !soon(action, at, phrase) && !saidPeriod.test(phrase) && !/\b0\d[:.]|\b(?:temprano|amanec\w*|vuelo\w*|avion|aeropuerto|viaj\w*|bus|turno\w*|alarma\w*|despert\w*|despiert\w*|levant\w*|carrete\w*|fiesta\w*|after|previa|acost\w*|acuest\w*|dorm\w*|duerm\w*|trot\w*|trasnoch\w*)\b/.test(`${phrase} ${norm(action.title)}`)) {
        return { ...action, time: `${String(Math.floor(at / 60) + 12).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}` }
      }
    }
    // «Despiértame a la 1 para llegar al almuerzo», y son las 00:40: nadie se despierta en veinte minutos. Es a la una de la tarde.
    if (['create_event', 'create_reminder'].includes(action?.type) && at !== null && at < 720 && now !== null && (now >= 1260 || now < 300) && action.dateISO === (at > now ? context.todayISO : context.tomorrow) && (at - now + 1440) % 1440 <= 120) {
      const phrase = norm(saysClock(action.sourceText, action.time) ? action.sourceText : clauses.find(clause => saysClock(clause, action.time)))
      if (/\b(?:despert|despiert|levant)/.test(phrase) && !saidPeriod.test(phrase) && !/\b0\d[:.]|\b(?:siesta|un rat(?:o|ito)|minutos|vuelo|avion|aeropuerto|turno)\b/.test(norm(message)))
        return { ...action, time: clock24(at + 720), otherHalf: action.time.padStart(5, '0') }
    }
    // «Cumpleaños a las 9, antes a las 6 paso a la u»: justo antes, no de madrugada.
    const own = at !== null && at < 720 ? clauses.findIndex(clause => /^(?:y\s+)?antes\b/.test(clause) && saysClock(clause, action.time)) : -1
    if (own > 0 && !saidPeriod.test(clauses[own]) && !/\b(?:desayun|despert|despiert|levant)/.test(clauses[own])
      && incoming.some(a => a !== action && a?.dateISO === action.dateISO && validClockTime(a.time) && saysClock(clauses[own - 1], a.time) && clockMinutes(a.time) > at + 720))
      return { ...action, time: `${String(Math.floor(at / 60) + 12).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}` }
    const trio = [incoming[i - 1], action, incoming[i + 1]]
    if (trio.some(a => !['create_event', 'create_reminder'].includes(a?.type) || !validClockTime(a.time) || !a.dateISO || a.dateISO !== action.dateISO)) return action
    const [before, , after] = trio.map(a => clockMinutes(a.time)), other = (at + 720) % 1440
    if (!(before < after) || (at > before && at < after) || !(other > before && other < after)) return action
    const said = clauses.filter(clause => saysClock(clause, action.time))
    if (said.length !== 1 || eveningActivity.test(`${norm(said[0])} ${norm(action.title)}`)
      || saidPeriod.test(said[0])) return action
    return { ...action, time: `${String(Math.floor(other / 60)).padStart(2, '0')}:${String(other % 60).padStart(2, '0')}` }
  })
}
// «El 24 a las 9 de la noche cena y a las 12 abrimos los regalos»: lo que sigue a
// una actividad de la noche y cae de madrugada ya es el día siguiente.
function pastMidnight(actions, message) {
  const clauses = temporalClauses(message)
  const place = action => clauses.findIndex(clause => saysClock(clause, action.time))
  return actions.map((action, i) => {
    const evening = actions[i - 1]
    if (!evening || ![action, evening].every(a => ['create_event', 'create_reminder'].includes(a?.type) && validClockTime(a.time) && validCivilDate(a.dateISO))
      || action.dateISO !== evening.dateISO || clockMinutes(action.time) >= 360 || clockMinutes(evening.time) < 1080) return action
    const at = place(action), before = place(evening)
    // Si repite el día en esa cláusula, manda lo que dijo.
    if (before < 0 || at <= before || /\b(?:hoy|manana|el \d{1,2}|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/.test(clauses[at])) return action
    return { ...action, dateISO: addCivilDays(action.dateISO, 1) }
  })
}
/** «Avísame a las 3 para irme», a las 00:40 y con la fiesta hasta las 4: es dentro de un rato, aunque la IA lea las tres de la tarde. */
function leavingSoon(actions, events, context) {
  const now = clockMinutes(context?.currentTime24)
  if (now === null || now >= 300 && now < 1260) return actions
  const nowAt = instant(context.todayISO, context.currentTime24), on = events.filter(event => validCivilDate(event?.date) && lengthOf(event) !== null && eventInstant(event) <= nowAt && nowAt < eventInstant(event) + lengthOf(event) * 60_000)
  return !on.length ? actions : actions.map(action => {
    const own = norm(action?.sourceText)
    if (!/^create_(?:event|reminder)$/.test(action?.type || '') || !validClockTime(action.time) || !validCivilDate(action.dateISO) || !/\b(?:irme|irnos|me voy|nos vamos|salir|salgo|volver|devolverme|volverme|la vuelta|partir|(?:me|nos) (?:pasan?|vienen?|van?|recogen?|buscan?)\b[^.]{0,12}(?:buscar|recoger)?|pas(?:e|en)\b[^.]{0,8}\bbuscar)\b/.test(own) || saysADay(own) || explicitClockEvidence(own)) return action
    const at = instant(action.dateISO, action.time) - 43_200_000
    return at > nowAt && at - nowAt <= 18_000_000 && on.some(event => at <= eventInstant(event) + (lengthOf(event) + 60) * 60_000) ? { ...action, dateISO: new Date(at).toISOString().slice(0, 10), time: new Date(at).toISOString().slice(11, 16) } : action
  })
}
/** «Después voy a una fiesta; recuérdame el taxi un rato antes», y la fiesta parte a las 00:00: las 23:45 son de la noche anterior. La IA las dejaba un día después. */
function justBefore(actions, events, context) {
  const at = action => /^create_(?:event|reminder)$/.test(action?.type || '') && validClockTime(action.time) && validCivilDate(action.dateISO) ? instant(action.dateISO, action.time) : null, day = 86_400_000
  return actions.map(action => {
    const own = norm(action?.sourceText), mine = at(action)
    if (mine === null || !/\bantes\b/.test(own) || saysADay(action.sourceText) || mine - day <= instant(context?.todayISO, context?.currentTime24)) return action
    const then = [...actions.filter(other => other !== action && at(other) !== null && !/\bantes\b/.test(norm(other.sourceText))).map(at), ...events.filter(event => event?.date && startMinutes(event) !== null && groundedTitle(event.title, own, [])).map(eventInstant)]
    return then.some(start => start > mine - day && start - (mine - day) <= 10_800_000) && !then.some(start => start > mine && start - mine <= day / 2) ? { ...action, dateISO: addCivilDays(action.dateISO, -1) } : action
  })
}
/** «Quiero levantarme a las 6» y «no me puedo quedar dormido» se guardan como «Despertar». */
const onlyRings = title => /^(?:despert|levant|alarma)/.test(norm(title))
const wakesUp = (action, said) => onlyRings(action.title)
  && /\b(?:alarmas?|despert\w*|despiert\w*|levant\w*|dormid\w*|suen\w*|sonar)\b/.test(said)
/** «La reunión de mañana», cuando mañana hay una sola reunión. */
function onlyOneThatDay(item, items, scope, dateContext) {
  const kind = norm(item.title || item.label).match(/^(?:la |el |una? )?(reunion|clase|cita|hora|control|evento|almuerzo|cena|entrenamiento)\b/)?.[1]
  if (!kind || !item.date || !dateContext?.todayISO || !new RegExp(`\\b${kind}\\b`).test(norm(scope)) || namesSeveralDays(scope)) return false
  return namesDay(scope, item.date, dateContext) && items.filter(other => other.date === item.date && new RegExp(`\\b${kind}\\b`).test(norm(other.title || other.label))).length === 1
}
/**
 * «Bórrala», «al final no voy», «mejor el jueves», «ya lo compré»: habla de lo que
 * nombró la última respuesta de Focus, salvo que nombre otra cosa guardada.
 */
function lastDiscussed(items, history, discussed = [], today = null) {
  const live = items.filter(item => item?.id && !item.completed && !item.cancelled && items.filter(other => other?.id === item.id).length === 1)
  const name = item => activityNorm(item.title || item.label)
  const inside = text => {
    const told = norm(text), found = live.filter(item => { const title = norm(item.title || item.label || ''); return title.length >= 3 && told.includes(title) })
    // Hay tres «Estudiar»: es el que nombró con su día y su hora. «¿Cambio el estudio del miércoles a las 16:00?» también lo dice, sin su título.
    const there = today ? atToldMoments(found.length ? found : live, text, today) : []
    return (!found.length ? there.length === 1 ? there : [] : found.filter(item => there.includes(item) || !there.some(other => name(other) === name(item)))).map(item => item.id)
  }
  // Manda el recibo: «Actualicé «X»…», y aparte «no se cruza con lo de las 10».
  const receipt = inside(lastReceipt(history)), named = receipt.length ? receipt : inside(lastSaid(history))
  const known = [...new Set(discussed)].filter(id => live.some(item => item.id === id && !item.done)), both = known.filter(id => named.includes(id))
  return both.length ? both : named.length ? named : known.length === new Set(discussed).size ? known : []
}
/** «La de mañana», «el viernes»: nombra el día de una de las cosas guardadas. «De la mañana» es una hora. */
const namesItsDay = (text, item, context) => {
  const said = norm(text).replace(/\b(?:la|esta) manana\b/g, ' '), day = item?.date
  return !!day && [weekdayName(day), ...(day === context?.todayISO ? ['hoy'] : []), ...(day === context?.tomorrow ? ['manana'] : []), `(?:el|del|dia) ${Number(day.slice(8))}`]
    .some(name => new RegExp(`\\b${name}\\b`).test(said))
}
function meansLastDiscussed(id, items, text, recent, incoming, type, context) {
  if (!recent.includes(id) || /["«»“”]/.test(text) || negativeMutation(text)) return false
  if (incoming.filter(action => (action?.targetEventId || action?.targetTaskId) === id).length > 1) return false
  if (/[?¿]/.test(text) && !/\b(?:pued\w+|podri\w+|me l[oa]s?)\b/.test(norm(text))) return false
  if (/\bno a las?\b/.test(norm(text)) && clockMentions(text).length < 2) return false
  const label = item => item?.title || item?.label || '', name = item => activityNorm(label(item)), own = items.filter(item => recent.includes(item?.id)).map(name)
  if (items.some(item => name(item) && !own.includes(name(item)) && groundedTitle(label(item), text, []))) return false
  // Borrar siempre se confirma en pantalla. Lo demás, solo si no hay de dónde elegir.
  const target = items.find(item => item?.id === id), day = incoming.find(action => (action?.targetEventId || action?.targetTaskId) === id)?.dateISO
  const thatDay = item => namesItsDay(text, item, context)
  return recent.length === 1 || type.startsWith('delete') || groundedTitle(label(target), text, [])
    || (!day || day === target?.date) && thatDay(target) && items.filter(item => recent.includes(item?.id) && thatDay(item)).length === 1
    || recent.every(other => incoming.some(action => (action?.targetEventId || action?.targetTaskId) === other))
}
const startMinutes = event => clockMinutes(String(event?.time || '').split(/\s+-\s+/)[0])
const clock24 = minutes => `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
const eventInstant = event => Date.parse(`${event.date}T00:00:00Z`) + startMinutes(event) * 60_000
/** Las fechas que vienen de algo que se repite: el mismo nombre a la misma hora, tres días o más. */
function seriesOf(id, events, context) {
  const target = events.find(event => event?.id === id)
  if (!target?.date || startMinutes(target) === null) return []
  const same = events.filter(event => event?.id && event.date && !event.done && !event.completed && !event.cancelled && event.date >= (context?.todayISO || '')
    && activityNorm(event.title) === activityNorm(target.title) && startMinutes(event) === startMinutes(target))
  return new Set(same.map(event => event.date)).size > 2 ? same.sort((a, b) => a.date < b.date ? -1 : 1) : []
}
/**
 * «Todos los días a las 9 tomar un remedio» → «mejor a las 10»; «cambia todos los
 * gimnasios a las 8»: el mismo cambio en cada fecha. La IA señala una, o todas, y el
 * servidor completa la serie. Si habla de una sola («el de hoy no»), es esa.
 */
function wholeSeries(incoming, { message, scope, history, events, context }) {
  const first = incoming[0], series = seriesOf(first?.targetEventId, events, context)
  if (!series.length || !['edit_event', 'delete_event'].includes(first.type)
    || incoming.some(a => a?.type !== first.type || !series.some(event => event.id === a.targetEventId))) return null
  const change = a => JSON.stringify([a.title, a.subtitle, a.time, a.durationMinutes, a.reminderOffsetMinutes, a.alert])
  if (incoming.some(a => change(a) !== change(first))) return null
  const target = events.find(event => event.id === first.targetEventId), said = norm(message), name = norm(target.title)
  // Recién guardada: «Listo. Te dejé «Remedio» todos los días a las 21:00 (14 próximas).»
  const fresh = norm(lastSaid(history)).split('\n').some(line => line.includes(name) && /\(\d+ proximas\)/.test(line))
  const days = [...norm(scope).matchAll(/\b(?:los|cada|todos los)\s+((?:(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)(?:\s*,\s*|\s+y\s+(?:los\s+)?|\s*))+)/g)]
    .flatMap(match => match[1].match(/lunes|martes|miercoles|jueves|viernes|sabado|domingo/g))
  // «Cámbialos a las 9», «bórralos»: en plural habla de todos.
  // «Para todo el curso»: también son todos sus días.
  const every = days.length > 0 || new RegExp(`\\btod[oa] (?:el|la|mi) ${name.match(/[a-z]{4,}/)?.[0] || '-'}\\b`).test(said) || /\b(?:tod[oa]s|siempre|cada|desde|de ahora en adelante|la serie)\b|\b(?:cambi|borr|elimin|cancel|muev|pon|pas|quit|corr|adelant|atras|saca)[a-z]*l[oa]s\b/.test(said)
  const single = /\b(?:solo|solamente|unicamente|est[ea]|es[ea]|proxim[oa])\b/.test(said) || mentionsDay(said.replace(/\b(?:la|esta) manana\b/g, ' '))
  // «Mejor los martes»: cada semana se corre los mismos días.
  const moved = first.dateISO && first.dateISO !== target.date ? Math.round((Date.parse(first.dateISO) - Date.parse(target.date)) / 864e5) : 0
  if (moved && (Math.abs(moved) > 6 || series.some((event, index) => index && Date.parse(event.date) - Date.parse(series[index - 1].date) < 7 * 864e5))) return null
  if (!every && !(fresh && (!single || moved))) return null
  const reach = days.length && !moved ? series.filter(event => days.includes(weekdayName(event.date))) : series
  if (reach.length < 2) return null
  const lead = reach.find(event => event.id === target.id) || reach[0]
  return { action: { ...first, targetEventId: lead.id, dateISO: moved ? first.dateISO : null }, others: reach.filter(event => event !== lead).slice(0, NOVA_MAX_ACTIONS - 1), moved }
}
/**
 * «El 5 de cada mes», «cada 15 días», «día por medio». Focus solo repite por día o
 * por semana: lo demás se deja anotado en sus próximas fechas.
 */
function spacedDates(text, from) {
  const value = norm(text), counts = { dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, quince: 15 }
  if (!from || /[?¿]|\b(?:borra\w*|elimina\w*|cancela\w*|quita\w*)\b/.test(value)) return null
  const every = value.match(/\bcada (\d{1,2}|dos|tres|cuatro|cinco|seis|quince) (dia|semana)s\b/)
  const days = /\b(?:semana por medio|quincenal\w*)\b/.test(value) ? 14 : /\bdia por medio\b/.test(value) ? 2
    : every ? (counts[every[1]] || Number(every[1])) * (every[2] === 'semana' ? 7 : 1) : 0
  const monthly = /\b(?:cada mes|todos los meses|mensual(?:mente)?)\b/.test(value)
  if (!monthly && (days < 2 || days > 90)) return null
  return Array.from({ length: !monthly && days < 7 ? 10 : 6 }, (_, index) => {
    if (!monthly) return addCivilDays(from, index * days)
    // El 31 de un mes corto es su último día.
    const [year, month, day] = from.split('-').map(Number), last = new Date(Date.UTC(year, month + index, 0))
    return `${last.toISOString().slice(0, 7)}-${String(Math.min(day, last.getUTCDate())).padStart(2, '0')}`
  })
}
/**
 * «Cada 8 horas por 3 días», «cada 2 horas»: las horas que siguen a la primera. Cuando
 * calzan con el día (4, 6, 8, 12) son la misma hora cada día; si no, llegan hasta las 22:00.
 */
function spacedHours(text, date, start) {
  const value = norm(text), words = { un: 1, una: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, ocho: 8, diez: 10, doce: 12, quince: 15, treinta: 30 }
  const count = raw => words[raw] || Number(raw) || 0, first = clockMinutes(start)
  const every = value.match(/\bcada (?:(\d{1,2}|dos|tres|cuatro|cinco|seis|ocho|diez|doce|quince|treinta) )?(hora|hr|h|minuto|min)s?\b|\bcada (media hora)\b/)
  if (!every || first === null || !validCivilDate(date) || /[?¿]|\b(?:borra\w*|elimina\w*|cancela\w*|quita\w*)\b/.test(value)) return null
  const step = every[3] ? 30 : (every[1] ? count(every[1]) : 1) * (/^h/.test(every[2]) ? 60 : 1)
  if (step < 15 || step > 1440) return null
  const span = value.match(/\b(?:por|durante|x) (?:los proximos |las proximas )?(\d{1,2}|un|una|dos|tres|cuatro|cinco|seis|siete|ocho|diez|quince) (dia|semana)s?\b/)
  const days = span ? Math.min(count(span[1]) * (span[2] === 'semana' ? 7 : 1), 30) : /\b(?:todos los dias|cada dia|diariamente)\b/.test(value) ? 14 : 0
  const at = minutes => ({ date: addCivilDays(date, Math.floor(minutes / 1440)), time: `${String(Math.floor(minutes % 1440 / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}` })
  if (step >= 240 && 1440 % step === 0) return { days: days || 7, ends: !!span, slots: Array.from({ length: 1440 / step }, (_, index) => at(first + index * step)) }
  const until = clockMinutes(value.match(/\bhasta las? (\d{1,2}(?::\d{2})?)\b/)?.[1]?.replace(/^(\d{1,2})$/, '$1:00') || '') ?? 1320
  const last = until > first ? until : until + 720 > first ? until + 720 : 1320
  return { days: Math.max(days, 1), ends: !!span, slots: Array.from({ length: Math.min(NOVA_MAX_ACTIONS, Math.max(1, Math.floor((last - first) / step) + 1)) }, (_, index) => at(first + index * step)) }
}
/** Los días que nombra un plan: «de miércoles 23 a martes 29», «miércoles 23, viernes 25 y lunes 28». */
function toldDates(text, from) {
  const day = '(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)', value = norm(text), near = Array.from({ length: 31 }, (_, index) => addCivilDays(from, index))
  const find = (name, number) => near.find(date => (!number || Number(date.slice(8)) === Number(number)) && weekdayName(date) === name)
  const range = value.match(new RegExp(`\\b(?:del?|desde el) (${day})(?: (\\d{1,2}))?(?: de [a-z]+)? (?:al?|hasta el) (${day})(?: (\\d{1,2}))?\\b`))
  const [start, end] = range ? [find(range[1], range[2]), find(range[3], range[4])] : []
  if (start && end && end > start) return near.filter(date => date >= start && date <= end)
  return [...new Set([...value.matchAll(new RegExp(`\\b(${day}) (\\d{1,2})\\b(?!:)`, 'g'))].map(match => find(match[1], match[2])).filter(Boolean))].sort()
}
// Un trámite con día y sin hora es un pendiente, no una cita: no hace falta preguntar la hora.
const chore = /^(?:pagar|comprar|enviar|mandar|entregar|devolver|retirar|renovar|depositar|transferir|cobrar|imprimir|llamar|responder|contestar|lavar|ordenar|limpiar|regar|sacar la basura|terminar|estudiar|repasar)\b/
const withoutSpacing = title => String(title).replace(/[,\s]*(?:(?:el\s+)?(?:d[ií]a\s+)?\d{1,2}\s+de\s+cada\s+mes|cada\s+(?:mes|hora|media\s+hora|\S+\s+(?:d[ií]as|semanas|horas|minutos))|todos\s+los\s+meses|mensual(?:mente)?|(?:d[ií]a|semana)\s+por\s+medio)\s*$/i, '').trim() || title
/** «¿Cambio solo el de mañana o todos?», cuando lo que nombró se repite. */
function seriesQuestion(id, options, events, context, verb) {
  const series = seriesOf(id, events, context), event = events.find(item => item?.id === id)
  if (!series.length && !event?.repeats || !options.every(option => option.id === id || series.some(other => other.id === option.id))) return null
  const day = event.date === context?.todayISO ? 'de hoy' : event.date === context?.tomorrow ? 'de mañana' : dayWords(event.date, context).replace(/^el /, 'del ')
  return `«${String(event.title).slice(0, 60)}» se repite. ¿${verb} solo el ${day} o todos los que vienen?`
}
/**
 * «No es pan, es leche», «el regalo es para Leo», «mejor leche» recién anotado: el nombre de una tarea con otra palabra en un lugar. Lo que entra lo
 * dijo la persona; lo que sale también, o ella dijo el resto, o acaba de anotarlo y lo corrige. Nunca con la hora o el día adentro.
 */
function swapsWord(title, label, own, fresh) {
  const small = /^(?:con|del?|el|la|l[oa]s|un[oa]?s?|y|e|o|al?|en|para|por)$/, words = text => norm(text).match(/[a-z0-9]+/g) || [], was = words(label), now = words(title), said = norm(own)
  if (!bounded(title, 120) || /[?¿]/.test(own) || clockMentions(title).length || mentionsDay(title)) return false
  let head = 0, tail = 0
  while (head < was.length && was[head] === now[head]) head++
  while (tail < was.length - head && tail < now.length - head && was.at(-1 - tail) === now.at(-1 - tail)) tail++
  const gone = was.slice(head, was.length - tail).filter(word => !small.test(word)), came = now.slice(head, now.length - tail).filter(word => !small.test(word)), isSaid = word => said.includes(word.slice(0, 5))
  if (!came.length || !came.every(isSaid)) return false
  if (!gone.length) return fresh && words(own).length <= 4
  const rest = [...was.slice(0, head), ...was.slice(was.length - tail)].filter(word => !small.test(word))
  const inPlace = gone.length === 1 && was.length - head - tail === 1 && now.length - head - tail === came.length
  return gone.every(isSaid) || inPlace && (fresh && /^\W*(?:no|era|es|son|mejor|perdon|digo|sino)\b/.test(said) || rest.length > 0 && rest.slice(-1).every(isSaid) && /\b(?:es|son|era|sea|sean)\b/.test(said))
}
/** Un nombre nuevo para lo guardado: el que dictó, o el mismo con algo que agregó («es con Tomás»). */
function newTitle(action, original, own) {
  const title = String(action.title || '').trim(), wordsOf = text => norm(text).match(/[a-z0-9]{3,}/g) || []
  if (!bounded(title, 120) || activityNorm(title) === activityNorm(original.title)) return null
  const said = norm(own), was = wordsOf(original.title), now = wordsOf(title), added = now.filter(word => !was.includes(word))
  // «La reserva ahora es para 8 personas».
  if (onlyNewNumber(title, original.title, own)) return title
  // «A la natación va también Pía», «invité a Pía al yoga»: con esa persona, aunque nadie diga «con».
  const joins = /\b(?:va|van|voy|vamos|viene|vienen|vendra|vendran|ira|iran|se (?:suma|suman|une|unen)|invit\w*|acompan\w*)\b/.test(said) && !/[?¿]/.test(own) && !/\bno (?:va|van|viene|vienen|vendra|vendran|ira|iran|puede|pueden)\b/.test(said)
  const [head, whom] = activityNorm(title).split(' con '), [wasHead, wasWhom] = activityNorm(original.title).split(' con '), left = was.filter(word => word !== 'con' && !now.includes(word))
  // «Pía ya no va a la natación», «saca a Leo de la reunión», «voy solo», «es solo con Ana»: el mismo nombre, sin esa persona.
  if (!added.length) return left.length && now.length && !/[?¿]/.test(own) && (left.every(word => said.includes(word)) && /\b(?:ya no|no (?:va|van|viene|vienen|vendra|vendran|ira|iran|puede|pueden|es|era)|sin|sac(?:a|o|ar|alo|ala)|quit\w*|borr\w*|elimin\w*|cancel\w*|se (?:baj|sali|sale)\w*)\b/.test(said)
    || !!wasWhom && !whom && head === wasHead && /\b(?:voy|vamos|ire|iremos|ir|es|sera|seria|ser) (?:yo )?sol[oa]s?\b(?! con\b)/.test(said)
    || !!wasWhom && !!whom && head === wasHead && /\b(?:solo|solamente|unicamente|nomas|no mas|sola)\b/.test(said) && wordsOf(whom).every(word => said.includes(word))) ? title : null
  if (!added.some(word => word !== 'con') || !added.every(word => said.includes(word.slice(0, 5)) || word === 'con' && joins)) return null
  if (/\b(?:nombre|titulo|renombr\w*|llam\w*|ponle|que diga|en vez de|en lugar de|no es|cambial[oa] (?:a|por)(?! las?\b))\b/.test(said)) return title
  // «El almuerzo es con Fran, no con Leo», «mejor con Fran»: cambia con quién.
  if (whom && wasWhom && head === wasHead && (/\b(?:es|era|sera|seria|sea|mejor|no|sino|ahora) con\b|\bcon [a-z ]{2,40} mejor\b/.test(said) || /\b(?:cambi|reempla)\w*\b/.test(said) && left.every(word => said.includes(word)))) return title
  // Sin pedirlo así, solo puede crecer, y nunca con la hora o el día adentro.
  return was.every(word => now.includes(word)) && !clockMentions(title).length && !mentionsDay(title) ? title : null
}
/** Los avisos que pidió: el que anotó la IA y los demás de la misma frase. */
/** «Lo otro después te digo», «el resto te lo confirmo mañana». */
const saysLater = /\b(?:(?:lo|la|el|las|los) (?:otr[oa]s?|demas|resto)|eso otro)\b[^.;,]{0,25}\b(?:(?:despues|luego|mas (?:rato|tarde)|otro dia|manana|ahi) (?:te |lo )*(?:digo|cuento|aviso|confirmo|veo|vemos)|te l?[oa]? ?(?:digo|cuento|aviso|confirmo) (?:despues|luego|mas (?:rato|tarde)|otro dia|manana))\b/
/** «Recuérdame el miércoles a las 6» es esa hora del reloj: si la actividad pasó de las 19:00 a las 7:00, el aviso no se corre con ella. */
const keepsNotices = action => {
  const was = clockMinutes(action.byClock), now = clockMinutes(action.time), move = offset => offset > 0 && offset + now - was > 0 ? offset + now - was : offset
  return !action.byClock || !action.time || was === null || now === null || was === now ? action : { ...action, byClock: action.time, reminderOffsetMinutes: move(action.reminderOffsetMinutes), alsoNotices: (action.alsoNotices || []).map(move) }
}
/** Avisa a esas mismas horas. Sin avisos propios, valen los de Ajustes. */
/**
 * «Ver a Ana entre la una y las dos», «de 3 a 4»: también dijo hasta cuándo, y la IA a veces trae solo el comienzo. Vale si va junto con la
 * actividad: en «yoga a las 11, que duermo de 11 a 7», ese tramo es de otra cosa.
 */
const spanWords = /\b(?:entre|desde|hasta|como|tipo|media|cuarto|hoy|(?:pasado )?manana|tarde|noche|madrugada|dia|lunes|martes|miercoles|jueves|viernes|sabado|domingo|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)\b/g
function saidLength(action, text) {
  const starts = clockMinutes(action.time) % 720
  for (const part of String(text).split(/[,;\n]+|\.(?=\s|$)/)) {
    const span = clockRanges(part).find(range => range.from === starts && range.to !== range.from)
    if (span && (saysName(action.title, part) > 0 || !/[a-z]{4,}/.test(norm(part).replace(spanWords, ' ')))) return (span.to - span.from + 720) % 720
  }
  return 0
}
/** El evento tal como lo guarda la app. */
function newEvent(a, { reminder, own, ends, context, history = [] }) {
  const event = { title: a.title.trim(), date: a.dateISO, time: to12h(a.time),
    endTime: !reminder && a.durationMinutes > 0 && ends ? endAt(a.time, a.durationMinutes) : null,
    section: ['reunion', 'estudio', 'universidad'].includes(a.category) ? 'focus' : 'evening',
    icon: reminder ? 'alarm' : ({ salud: 'local_hospital', reunion: 'groups', estudio: 'menu_book', universidad: 'menu_book' }[a.category] || 'event') }
  if (a.subtitle?.trim() && detailAddsWords(a.title, a.subtitle)) event.subtitle = a.subtitle.trim()
  if (a.place) event.location = a.place
  if (a.reminderOffsetMinutes != null) event.reminderOffsets = [...new Set([...noticesFor(a, noticesBack(own, history), event, context), ...(a.alsoNotices || [])])].sort((left, right) => right - left)
  if (a.alert === 'alarm') Object.assign(event, { alarm: true, reminderOffsets: event.reminderOffsets || [0] })
  else if (a.alert === 'none') event.reminderOffsets = []
  return event
}
/** Llegar, o salir, unos minutos antes de esa actividad. Si esa hora ya pasó o ya está anotado, nada. */
function arrivalAt(event, arrival, events, context, repeats = false) {
  const starts = arrival ? startMinutes(event) : null
  if (starts === null || !validCivilDate(event?.date)) return null
  const at = starts - arrival.minutes, date = at < 0 ? addCivilDays(event.date, -1) : event.date, minute = (at + 1440) % 1440
  const time = `${String(Math.floor(minute / 60)).padStart(2, '0')}:${String(minute % 60).padStart(2, '0')}`
  if (repeats && at < 0 || date < context?.todayISO || date === context?.todayISO && time <= context.currentTime24) return null
  if (events.some(other => other?.date === date && startMinutes(other) === minute && sameActivity(other.title, arrival.title))) return null
  // «Salir a la reunión» no lleva el lugar: a esa hora se sale, y la app calcularía el viaje como si hubiera que estar allá.
  const place = /^salir\b/i.test(arrival.title) ? null : event.location
  return { title: arrival.title.slice(0, 120), date, time: to12h(time), endTime: null, section: event.section || 'evening', icon: 'event', ...(place ? { location: place } : {}) }
}
/** La IA copia identificadores de 36 letras y a veces cambia una. Si el comienzo o el final son de uno solo, es ese. */
function sameId(id, known) {
  if (known.has(id) || typeof id !== 'string') return id
  const like = [...known].filter(other => other.length > 20 && (other.slice(0, 8) === id.slice(0, 8) || other.slice(-12) === id.slice(-12)))
  return like.length === 1 ? like[0] : id
}
/** Nombra algún día: «hoy», «el jueves», «el 28», «la otra semana». */
const mentionsDay = text => /\b(?:hoy|manana|pasado|ayer|dias?|fecha|semanas?|mes|finde|feriado|navidad|ano nuevo|lunes|martes|miercoles|jueves|viernes|sabado|domingo|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre)\b|\b(?:el|al|dia)\s+\d{1,2}\b/.test(norm(text))
/** Pidió otro día sin decir cuál, y la IA trajo uno que no sale de la frase. La fecha de hoy la pone sola a cada rato: vale si es para cuanto antes. */
const choosesDay = (text, dateISO, from, about) => !!dateISO && dateISO !== from && saysOtherDay(text) && (dateISO !== about.context?.todayISO || /\b(?:cuanto antes|lo (?:antes|mas pronto) posible)\b/.test(norm(text))) && !namesDay(text, dateISO, about.context) && !saysDate(text, dateISO, { ...about, from })
/** «Es hoy, no mañana»: vale el otro. «No mañana a las 6», dictado sin la coma, es mañana. */
const withoutDenied = text => {
  const value = norm(text), left = value.replace(/\b(?:y |ya )?no (?:(?:es|era|sea|para|pa|el|este) )*(?:pasado manana|hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b(?: \d{1,2}\b)?(?! (?:puedo|podre|podemos|tengo|estoy|voy|hay|es|me)\b)/g, ' ')
  return left !== value && mentionsDay(left) ? left : value
}
/** «Lo de Leo, en dos horas más»: esa hora también la dijo. */
const inAWhile1 = (text, action, context) => relativeSchedules(text, context).some(item => (!action.dateISO || item.dateISO === action.dateISO) && Math.abs(clockMinutes(item.time) - clockMinutes(action.time)) <= 5)
/** «Hoy me toca trabajar tres cosas: …»: el día se dice una vez y vale para todas. */
const owesToday = text => /\bhoy(?: dia| mismo)?,? (?:(?:me|nos) (?:toca|faltan?|quedan?)|tengo que|tenemos que|hay que|debo|debemos|necesito|necesitamos)\b/.test(norm(text)) && !mentionsDay(norm(text).replace(/\bhoy(?: dia)?\b/g, ' '))
/** «Otra vez», «una segunda»: quiere una más aunque se llame igual. */
// «Otra a las 9» suma una; «el otro a las 10» es el que ya está.
const oneMore = /(?<!\b(?:el|la|los|las|del|al|lo) )\b(?:otr[oa]s?|segund[oa])\b|(?<!\b(?:pas[aeo]|pasar|olvid[aeo]|olvidar|pierd[ao]|falt[aeo]|equivoqu[eo]) )\bde nuevo\b/
/** Dice o supone que es para hoy: «esta noche», «más rato», «cuando llegue», «urgente». */
const meansToday = text => /\b(?:hoy|ahora|ahorita|ya|noche|tarde|madrugada|manana|mediodia|rato|ratito|luego|despues|antes|temprano|tempranito|pronto|urge|urgente|urgencia|apenas|cuando|tiro|altiro|al (?:llegar|salir|volver)|minutos?|horas?|almuerzo|almorzar|cena|cenar|desayuno|desayunar)\b/.test(norm(text))
/** «Mueve la reunión a las 6», y en lo que viene hay una sola: es esa, salvo que le ponga otro apellido («la reunión con Ana»). */
function onlyMeeting(item, items, scope, context) {
  const meets = other => /\breunion(?:es)?\b/.test(norm(other.title || other.label)), today = context?.todayISO, now = clockMinutes(context?.currentTime24 || '00:00')
  const ahead = other => !other.done && !other.completed && !other.cancelled && (!other.date || other.date > today || other.date === today && (startMinutes(other) === null || startMinutes(other) + 90 >= now))
  if (!today || !meets(item) || !ahead(item) || items.filter(other => meets(other) && ahead(other)).length !== 1) return false
  const said = norm(scope).match(/\b(?:la|mi|esa|esta) reunion\b(?: (?:con|de|del|para|por|en|sobre|donde) (?:el |la |los |las |mi |mis )?([a-z0-9ñ]+))?/)
  return !!said && (!said[1] || /^(?:hoy|manana|pasado|tarde|noche|medio(?:dia)?|proxim\w+|otra|esta|este|\d.*|domingo|lunes|martes|miercoles|jueves|viernes|sabado)$/.test(said[1])) && (!item.date || namesDay(scope, item.date, context) || !/\breunion (?:de(?:l| la| el)?|(?:de )?est[ea]) (?:hoy|manana|pasado|lunes|martes|miercoles|jueves|viernes|sabado|domingo|\d)/.test(norm(scope)))
}
/** Los despertadores del día que nombra o, si no nombra ninguno, los del próximo día que hay. */
function wakesOn(items, scope, context) {
  const today = context?.todayISO || '', now = clockMinutes(context?.currentTime24 || '00:00')
  const ahead = items.filter(other => other?.id && onlySounds(other.title || other.label) && !other.done && !other.completed && !other.cancelled && (other.date > today || other.date === today && (startMinutes(other) ?? 1440) >= now))
  const said = context ? ahead.filter(other => namesDay(scope, other.date, context)) : [], next = ahead.map(other => other.date).sort()[0]
  return (said.length ? said : ahead.filter(other => other.date === next)).map(other => other.id)
}
function groundedTarget(id, items, scope, discussed, dateContext = null) {
  const item = items.find(candidate => candidate.id === id)
  if (!item) return false
  const title = norm(item.title || item.label)
  if (!title) return true // Transport fixtures may only supply an ID.
  // «La alarma», cuando hay una sola puesta o es de la que se venía hablando.
  if (item.alarm && /\balarma\b/.test(norm(scope)) && (items.filter(other => other.alarm).length === 1 || discussed?.length === 1 && discussed[0] === id)) return true
  // «Despiértame 10 minutos más tarde», «ya no me despiertes mañana»: la única de ese día, o la próxima que hay.
  if (onlySounds(title) && item.date && refersToWaking(scope)) {
    const wakes = wakesOn(items, scope, dateContext)
    if (wakes.join() === id || wakes.includes(id) && meansEveryAlarm(scope)) return true
  }
  const sameName = items.filter(candidate => activityNorm(candidate.title || candidate.label) === activityNorm(title))
  if (sameName.length > 1 && !onlyOneThatDay(item, items, scope, dateContext) && !scope.includes(id) && !(item.date && scope.includes(item.date))
    && !(dateContext && isSingledOut(id, items, scope, dateContext))) return false
  // «La prueba 2» no es «Prueba 1 de química», y «la 1 a 1» sí es «Reunión 1 a 1 con Nico».
  const number = saidNumber(item.title || item.label, scope)
  if (number) return number > 0
  if (groundedTitle(title, scope, []) || saysNickname(item.title || item.label, scope) || onlyOneThatDay(item, items, scope, dateContext) || onlyMeeting(item, items, scope, dateContext)) return true
  return /\b(?:eso|esa|ese|este|esta|anterior|ultimo|muevelo|cambialo|borralo|eliminalo|completalo)\b/.test(norm(scope))
    && (items.length === 1 || discussed.length === 1 && discussed[0] === id)
}
const savedMoment = (event, context) => {
  const at = clockMinutes(String(event.time || '').split(/\s+-\s+/)[0])
  const day = event.date ? ` ${dayWords(event.date, context)}` : ''
  return `${day}${at === null ? '' : ` a las ${String(Math.floor(at / 60)).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}`}`
}
/**
 * Lo que cuenta fuera de la pregunta, con su hora: «el sábado a las 9 es el cumpleaños
 * de mi mamá, ¿qué le regalo?». Si no está en la agenda, contestar sin anotarlo la
 * deja creyendo que quedó guardado: la IA lo piensa otra vez.
 */
export function toldButUnsaved(text, events, context) {
  const told = String(text || '').replace(/¿[^?]*(?:\?|$)|[^,;.!?¿\n]*\?/g, '. ')
    .replace(/(?<![\wáéíóúñ])(?:a\s+)?(?:qué|cuál(?:es)?|cómo|cuándo|dónde|cuánt[oa]s?|quién(?:es)?)(?![\wáéíóúñ])[^.;\n]*/gi, '. ')
  const plain = norm(told).trim()
  if (!clockMentions(told).length && !relativeOffsets(told).length) return false
  if (!/\b(?:tengo|tenemos|tiene|hay|voy|vamos|salgo|sale|salimos|viajo|viene|llega|empieza|parte|toca|es|son|sera|entro|quede|quedamos|junto|juntamos)\b/.test(plain)
    || /^\W*(?:y\s+)?(?:si|que|cual|como|cuando|donde|cuanto|puedo|podria|deberia|conviene|me conviene|alcanzo|tengo algo)\b/.test(plain)
    || /\b(?:no|nunca|jamas|ya no|ayer|anoche|anteayer)\b/.test(plain) || speculative(told)) return false
  const said = clockMentions(told)
  return !events.some(event => event?.date && event.date >= (context?.todayISO || '')
    && (!said.length || said.includes((clockMinutes(String(event.time || '').split(/\s+-\s+/)[0]) ?? -1) % 720))
    && (groundedTitle(event.title, told, []) || namesDay(told, event.date, context)))
}
// «15 minutos antes» of a saved activity the user named is an exact hour: that
// activity's start minus the margin. The stored event supplies the clock.
function beforeSavedEvent(action, scope, events, discussed) {
  const offsets = beforeOffsets(scope), later = afterOffsets(scope), at = clockMinutes(action.time)
  if (!offsets.length && !later.length || !action.dateISO || at === null) return false
  const fitting = events.filter(event => {
    if (!event?.id || event.date !== action.dateISO || event.done || event.completed || event.cancelled) return false
    const [start, rangeEnd] = String(event.time || '').split(/\s+-\s+/), from = clockMinutes(start), to = clockMinutes(event.endTime || rangeEnd)
    return from !== null && (offsets.includes(from - at) || later.includes(at - (to ?? from)) || later.includes(at - from))
  })
  const names = event => groundedTarget(event.id, events, scope, discussed || [])
  // «Quiero estar una hora antes ahí»: no nombra nada de su agenda, y a esa distancia justa hay una sola cosa.
  return fitting.some(names) || fitting.length === 1 && offsets.length > 0 && !events.some(event => event?.id && names(event))
}
/**
 * «Después de 45 minutos avísame para una pausa»: contados desde ahora o desde lo que ya tiene hoy («empezar con la guía» a las
 * 16:32 → 17:17). Y «después de la pausa, seguir con la guía»: justo cuando termina eso, que ya está con su hora. La IA lo
 * calculaba bien y se le preguntaba igual «¿A qué hora más o menos?».
 */
function afterSomething(action, text, events, context) {
  const at = clockMinutes(action.time), now = clockMinutes(context?.currentTime24)
  if (at === null || !action.dateISO || action.dateISO < context?.todayISO) return false
  const value = norm(text).replace(/[?¿]/g, ' ').replace(/\s+/g, ' ')
  const day = events.filter(event => event?.id && event.date === action.dateISO && !event.cancelled && startMinutes(event) !== null).map(event => ({ event, from: startMinutes(event), to: clockMinutes(event.endTime || String(event.time || '').split(/\s+-\s+/)[1]) }))
  const wait = relativeTimeEvidence(value.replace(/\b(?:despues|luego) de (?=(?:un[ao]s? |como )*(?:\d|un[ao]? |dos |tres |cuatro |cinco |media |diez |quince |veinte |treinta |cuarenta |cincuenta ))|\b(?:al cabo de|pasad[oa]s|a l[oa]s) (?=(?:\d{1,3}|cinco|diez|quince|veinte|treinta|cuarenta|cincuenta) (?:y \w+ )?min)/g, 'en '))?.minutes
  if (wait && (action.dateISO === context.todayISO && Math.abs(at - now - wait) <= 2 || day.some(({ from, to }) => at - from === wait || to !== null && at - to === wait))) return true
  const after = value.match(/\b(?:despues de|luego de|al terminar|cuando (?:termine|acabe)|terminando) (?:de )?(?:(?:el|la|los|las|mi|esa|ese) )?([a-z][a-z ]{2,40})/)?.[1]
  if (!after) return false
  const named = day.filter(({ event }) => groundedTitle(norm(event.title), after.split(/\b(?:avis[a-z]*|recuerd[a-z]*|acuerd[a-z]*|tengo|voy|quiero|para|pa|me|y)\b/)[0], []))
  return named.length === 1 && at > named[0].from && at - (named[0].to > named[0].from ? named[0].to : named[0].from) <= (named[0].to > named[0].from ? 60 : 90) && at >= (named[0].to > named[0].from ? named[0].to : 0)
}
/** «3 horas» anotado como 3 minutos: la persona dijo horas, así que son 180. */
const hoursNotMinutes = (value, text) => value > 0 && value <= 12
  && new RegExp(`\\b(?:${value}|${['', 'una?', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve', 'diez', 'once', 'doce'][value]})\\s+(?:horas?|hrs?)\\b`).test(norm(text)) ? value * 60 : value
const refusal = /^\W*(?:(?:todav[ií]a|a[uú]n|ahora|por ahora|mejor) no|no)(?:,? (?:muchas )?gracias)?(?:,? por ahora)?[\s,.;:]+(?:(?:pero|mejor|y)\s+)?/i
/** El modelo a veces anota «2 horas antes» como -120. Vale solo si dijo «antes». */
const reminderBefore = (minutes, scope) => minutes < 0 && /\bantes\b/.test(norm(scope)) && !/\bdespues\b/.test(norm(scope)) ? -minutes : minutes
/** «Ya llamé al banco»: el verbo de la tarea en pasado, o uno que siempre termina algo. */
function saysFinished(scope, label) {
  const text = norm(scope)
  if (/[?¿]|\b(?:no|nunca|todavia|aun|casi|voy a|falta)\b/.test(text)) return false
  const verb = norm(label).match(/^([a-z]{3,})(?:ar|er|ir)\b/)?.[1]?.slice(0, 4)
  if (/\b(?:tach\w*|resuelt[oa]s?|cumplid[oa]s?|cumpli)\b/.test(text)) return true
  const past = said => !!verb && /(?:e|i|imos|amos)$/.test(said) && said.startsWith(verb.slice(0, 3))
  return [...text.matchAll(/\bya\s+(?:(?:lo|la|los|las|le|les|me|nos)\s+)*([a-z]{3,})\b/g)].some(([, said]) =>
    /^(?:entregue|mande|envie|pague|compre|llame|lave|limpie|saque|estudie|escribi|lei|respondi|fui|puse|retire|renove|deje)$/.test(said) || past(said))
    // «mande el informe», sin tilde y para empezar: a Focus nadie le pide mandarlo.
    || past(text.match(/^\W*(?:(?:ya|list[oa]|oye|bueno|hola|ah|y|recien|por fin|al fin)[ ,]+)*(?:(?:me|le|les|lo|la|los|las) )?([a-z]{3,})\b/)?.[1] || '')
    // «Llamé al banco» también lo termina; la tilde lo distingue de «que llame».
    || (String(scope).toLowerCase().match(/[a-záéíóúñ]{3,}(?:é|í|imos|amos)(?![a-záéíóúñ])/g) || []).some(said => past(norm(said)))
}
/** «Ya no voy», «saca el partido», «se suspendió»: soltar algo sin decir «borra». */
const letsGo = text => /^\W*(?:(?:el|la|lo) (?:de |del )?)?(?:hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|primer[oa]?|segund[oa]|ultim[oa])(?: \d{1,2})? no\W*$|\bningun[oa]s? (?:va|van|corre|corren|queda|quedan)\b/.test(norm(text)) || /\b(?:ya no|al final no|no (?:voy|vamos|ire|iremos|puedo|podre|alcanzo|va|sera|habra|corre)|suspend\w*|sac(?:a|as|ar|al[oa]s?|ame|amel[oa]s?)|olvid\w*|descart\w*|anul\w*|no me interesa)\b/.test(norm(text))
/** «Todos los martes», «cada lunes y jueves», «de lunes a viernes», «todos los días». */
/** «De lunes a viernes a las 7» parte el próximo día hábil, no el otro lunes, salvo que diga desde cuándo. */
function firstOfSeries(event, time, pattern, text, context) {
  if (!['weekdays', 'daily'].includes(pattern) || !context?.todayISO || !validClockTime(time)
    || /\b(?:desde|a partir|proxim\w*|siguiente|otra semana|que viene|despues|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre)\b/.test(norm(text))) return event.date
  const open = day => pattern === 'daily' || ![0, 6].includes(new Date(`${day}T12:00:00Z`).getUTCDay())
  let day = time.padStart(5, '0') > context.currentTime24 ? context.todayISO : addCivilDays(context.todayISO, 1)
  while (!open(day)) day = addCivilDays(day, 1)
  return day < event.date ? day : event.date
}
function repeats(text, dateISO) {
  const value = norm(text), day = weekdayName(dateISO)
  if (/\b(?:borra\w*|elimina\w*|cancela\w*|quita\w*|hasta)\b|[?¿]|\bcada (?:dos|tres|2|3|15)\b/.test(value)) return null
  const weekday = weekdayNames.indexOf(day), startDate = dateISO
  if (/\bde lunes a viernes\b/.test(value) || WORKDAYS.test(value)) return weekday > 0 && weekday < 6 ? { pattern: 'weekdays', count: 22, startDate } : null
  if (/\b(?:todos los dias|cada dia|diariamente|a diario)\b/.test(value)) return { pattern: 'daily', count: 14, startDate }
  const list = value.match(/\b(?:todos los|todas las semanas (?:el|los)|cada|los)\s+((?:(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)(?:\s*,\s*|\s+y\s+(?:los\s+)?|\s+)?)+)/)?.[1]
  return list && new RegExp(`\\b${day}s?\\b`).test(list) ? { pattern: 'weekly', weekday, count: 12, startDate } : null
}
// A time-only follow-up can refer to the last persisted task receipt, matched
// back to exactly one live task. Old conversation alone cannot invent an ID.
export function recentlyEditedTaskIds(message, history = [], tasks = []) {
  // «Tarea «Ir al banco» agregada» → «a las 12», «no, mejor a la 1»: sigue siendo esa.
  if (/^(?:(?:no|ya|ok|si|perdon)[, ]+)*(?:(?:mejor\s+)?(?:(?:hoy|manana|el \w+)\s+)?a\s+las?\s+[^\n,;?¿]{1,30}|(?:ponle|agregale|anadele|sumale|cambiale|y|y tambien|tambien)\s[^\n;?¿]{2,80})$/.test(norm(message))) {
    const receipt = history.slice(-6).filter(item => item?.role === 'assistant').map(item => norm(item.content)).findLast(text => /^(?:tarea «|actualice «|listo,|evento |agend)/.test(text))
    const title = receipt?.match(/^(?:tarea|actualice) «([^»]+)»(?: agregada)?[.:]/)?.[1]
    const named = title ? tasks.filter(task => !task.done && norm(task.label) === title) : []
    if (named.length === 1) return [named[0].id]
  }
  if (!/^mejor\s+a\s+las?\s+[^\n,;]+[.!]?$/i.test(norm(message))) return []
  const receipt = history.at(-1)?.role === 'assistant' ? lastReceipt(history) : '', request = history.findLast(item => item?.role === 'user')
  if (!receipt || !hasExplicitEditIntent(request?.content || '') || !/^actualice «[^»]+»[.:]/.test(norm(receipt))) return []
  const title = norm(receipt).match(/^actualice «([^»]+)»[.:]/)?.[1]
  const matches = tasks.filter(task => !task.done && norm(task.label) === title)
  return matches.length === 1 ? [matches[0].id] : []
}

/** Las tareas que calzan con lo que dijo, y con qué palabras. */
/** «Posterga el informe», «reagenda la natación»: pide moverlo, y falta para cuándo. */
const postpones = /\b(?:posterg|aplaz|pospon|reprogram|reagend)[a-z]*\b/
/** «Lo dejo para otro día», «queda para más adelante»: pendiente, sin decir cuándo. */
const someDay = /\b(?:(?:l[oa]s?|eso|es[ao]s) (?:dej\w+|qued\w+|pas\w+|hago|hare|veo)|(?:dej|muev|mov|posterg|aplaz|corr)[a-z]*l[oa]s?|pas[ae]l[oa]s?|(?:dejo|dejamos|deja|dejemos|quedan?|pasa|paso|mueve|muevo|posterga|postergo|aplaza) [^.,;]{1,50}?|quedan?|dejo) (?:pa|para|pal) (?:otro (?:dia|momento)|despues|mas adelante|cuando pueda)\b/
/** «Regreso de La Serena el domingo 3 en la noche» es «Regreso de La Serena», que ya está ese día. */
const withoutDay = title => String(title).replace(/[,\s–—(-]+(?:en|por|de)\s+la\s+(?:ma[nñ]ana|tarde|noche)\)?\s*$/i, '').replace(/[,\s–—(-]+(?:(?:el|este|para el|pa el)\s+)?(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo|hoy|ma[nñ]ana)(?:\s+\d{1,2})?(?:\s+de\s+[a-z]+)?\)?\s*$/i, '')
function matchingTasks(tasks, scope, reopening) {
  const ignored = new Set(['comprar','hacer','tarea','para','con','los','las','una','del'])
  const tokens = text => norm(text).match(/[a-z0-9]{3,}/g)?.filter(word => !ignored.has(word)) || []
  const source = tokens(scope)
  // «Excursión, todo el día» se llama «Excursión»: «hoy trabajé todo el día» no la nombra.
  tasks = tasks.map(task => ({ ...task, label: baseName(task.label) }))
  // «Embalo el jueves», «el embalaje»: la tarea «Embalar». Solo si el nombre es ese verbo y nada más: «llamé a Juan» no es «Llamar al banco».
  const root = (word, words) => words.length === 1 && /^[a-z]{4,}(?:ar|er|ir)$/.test(word) ? word.slice(0, -2) : null
  // «Pásalo a mañana» es la orden, y no el «pasar» de «Pasar por el pan».
  const spoken = (norm(scope).match(/[a-z0-9]{3,}/g) || []).filter(word => !/^(?:pas|mov|muev|cambi|pon|dej|corr|sac|quit|borr|elimin|cancel|adelant|atras|agend|anot)[a-z]*l[oa]s?$/.test(word)), isVerb = word => /^[a-z]{3,}(?:ar|er|ir)(?:se|me|lo|la|le)?$/.test(word), stem = word => word.replace(/(?:ar|er|ir)(?:se|me|lo|la|le)?$/, '')
  // «Ya leí el capítulo 4»: es esa, y no «Leer el capítulo 5».
  const open = tasks.filter(task => reopening || !task.done), numbered = new Set(withoutOthers(open, scope))
  return open.map(task => {
    if (!numbered.has(task)) return { id: task.id, words: [], whole: false, count: 0 }
    const own = tokens(task.label), things = own.filter(word => !isVerb(word))
    const words = [...own.filter((word, _, words) => source.some(term => term === word || oneTypoApart(term, word) || !!root(word, words) && term.startsWith(root(word, words)))), ...(saysNickname(task.label, scope) ? ['apodo'] : []), ...itsNumbers(task.label, scope).map(n => `n.º ${n}`)]
    const verbs = (norm(task.label).match(/[a-z0-9]{3,}/g) || []).filter(word => isVerb(word) && spoken.some(term => term.startsWith(stem(word))))
    // `whole`: dijo todo lo que nombra la tarea, sin contar el verbo. `count`: cuánto de ella dijo, con su verbo.
    return { id: task.id, words, whole: things.length > 0 && things.every(word => words.includes(word)), count: new Set([...words, ...verbs]).size }
  })
}
/** «Ya compré el pan», con «Comprar pan» y «Pasar por el pan de la abuela»: es la primera. De la otra habría dicho algo más. */
const clearlyThis = (task, rival) => !!task?.whole && rival.count <= task.count && (!rival.whole || rival.count < task.count)
function groundedTaskTarget(id, tasks, scope, discussed, reopening = false) {
  if (discussed.length === 1 && discussed[0] === id) return true
  const found = matchingTasks(tasks, scope, reopening)
  const mine = found.find(task => task.id === id), own = mine?.words || []
  // «Ya llamé al banco y terminé el informe» nombra dos: solo compite otra tarea
  // que calce con esas mismas palabras.
  return own.length > 0 && !found.some(task => task.id !== id && own.every(word => task.words.includes(word)) && !clearlyThis(mine, task))
}
function groundedClockCorrection(action, message, events, discussed) {
  // This is an event reference, not new edit authority. A closed correction
  // uses the current turn and exactly one live ID supplied by the client; old
  // prose, several discussed events and a matching display name cannot pick it.
  if (action.type !== 'edit_event' || !Array.isArray(discussed) || discussed.length !== 1
    || discussed[0] !== action.targetEventId || !hasExplicitEditIntent(message)) return false
  const matches = events.filter(event => event.id === action.targetEventId)
  if (matches.length !== 1 || matches[0].done || matches[0].completed || matches[0].cancelled) return false
  const clock = norm(message).match(/^mejor\s+a\s+las?\s+(\d{1,2})(?::([0-5]\d))?\s*(am|pm)?[.!]?$/)
  if (!clock || (!clock[2] && !clock[3])) return false
  let hour = Number(clock[1])
  if (clock[3] ? hour < 1 || hour > 12 : hour > 23) return false
  if (clock[3]) hour = hour % 12 + (clock[3] === 'pm' ? 12 : 0)
  // A time-only correction cannot also change the day, details or notification.
  return clockMinutes(action.time) === hour * 60 + Number(clock[2] || 0)
    && (action.dateISO == null || action.dateISO === matches[0].date)
    && action.subtitle == null && action.reminderOffsetMinutes == null && !action.alert
}
export function civilTimeOccurrences(date, time, timezone) {
  if (!validCivilDate(date) || !validClockTime(time) || !validTimezone(timezone)) return 0
  const formatter = new Intl.DateTimeFormat('en-CA', { timeZone: timezone, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })
  const target = `${date} ${time.padStart(5, '0')}`
  const center = Date.parse(`${date}T${time.padStart(5, '0')}:00Z`)
  let matches = 0
  for (let offset = -14 * 60; offset <= 14 * 60; offset += 15) {
    const parts = Object.fromEntries(formatter.formatToParts(center + offset * 60_000).map(p => [p.type, p.value]))
    if (`${parts.year}-${parts.month}-${parts.day} ${parts.hour}:${parts.minute}` === target) matches++
  }
  return matches
}
function expectedCivilDate(source, context) {
  if (!context?.todayISO) return null
  const value = norm(source)
  const exact = value.match(/\b\d{4}-\d{2}-\d{2}\b/)
  if (exact) return exact[0]
  if (/\bpasado manana\b/.test(value)) return context.dayAfter
  if (/(?<!\b(?:la|esta)\s+)\bmanana\b/.test(value)) return context.tomorrow
  if (/\bhoy\b/.test(value)) return context.todayISO
  if (/\bayer\b/.test(value)) return addCivilDays(context.todayISO, -1)
  return null
}

// Una cita con dos días («hoy… y mañana…») no dice cuál es el de cada actividad.
const namesSeveralDays = text => new Set(norm(text).replace(/\b(?:la|esta) manana\b/g, ' ')
  .match(/\b(?:pasado manana|manana|hoy|ayer|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/g) || []).size > 1

function to12h(time) {
  const [h, m] = time.split(':').map(Number)
  return `${h % 12 || 12}:${String(m).padStart(2, '0')} ${h >= 12 ? 'PM' : 'AM'}`
}
function endAt(time, duration) {
  const [h, m] = time.split(':').map(Number)
  const total = (h * 60 + m + duration) % 1440
  return to12h(`${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`)
}

// Small schema validator: the wire schema intentionally uses only these types.
// No coercion/defaulting of malformed model output is allowed in strict mode.
function matchesSchema(value, schema) {
  if (schema.anyOf) return schema.anyOf.some(option => matchesSchema(value, option))
  const types = Array.isArray(schema.type) ? schema.type : [schema.type]
  const type = value === null ? 'null' : Array.isArray(value) ? 'array' : typeof value
  if (!types.includes(type) && !(types.includes('integer') && Number.isInteger(value))) return false
  if (schema.enum && !schema.enum.includes(value)) return false
  if (type === 'object') {
    if (!plainObject(value)) return false
    if (schema.required?.some(key => !Object.hasOwn(value, key))) return false
    if (schema.additionalProperties === false && Object.keys(value).some(key => !Object.hasOwn(schema.properties, key))) return false
    return Object.entries(value).every(([key, item]) => !schema.properties?.[key] || matchesSchema(item, schema.properties[key]))
  }
  if (type === 'array') return value.every(item => matchesSchema(item, schema.items))
  return type !== 'number' || Number.isFinite(value)
}
export const isNovaWirePlan = payload => matchesSchema(payload, NOVA_PLAN_SCHEMA.schema)

// A question still waiting for its answer; receipts and «¿Algo más?» are not.
const openQuestion = content => /\?\s*$/.test(content || '') && !claimsDone(content)
  && !/\b(?:listo|hecho|guardado|agendado|algo mas|otra cosa)\b/.test(norm(content))
const affirmative = message => /^(?:si|sip|sipo|ya|dale|ok|okay|vale|claro|bueno|hazlo|confirmo|exacto|correcto|eso|perfecto)(?:\s+po)?(?:[, ]+(?:por favor|porfa|gracias))?[.!]?$/.test(norm(message))
// A bare answer («sí», «a las 8», «el de mañana») carries no intent of its
// own, so the request that opened the clarification is still the active one.
const bareAnswer = said => { const content = withoutCourtesy(said); return content.length <= 60
  && !/\b(?:no|nunca|jamas|hola|gracias|otra cosa|nuevo tema)\b/.test(norm(content))
  && !captureRequest(content) && !hasExplicitEditIntent(content) && !hasExplicitDeleteIntent(content)
  && !memoryIntent(content) && !forgetIntent(content) && !speculative(content) }
/**
 * User turns of the clarification still open, oldest first: the request and
 * the bare answers given since. Two «sí» in a row must not lose the request.
 * Anything with its own intent starts over, so old commands never linger.
 */
function clarificationThread(history = []) {
  const thread = []
  let index = history.findLastIndex(item => item?.role === 'user')
  while (index >= 0 && thread.length < 4) {
    // El recibo y la pregunta llegan en dos mensajes: antes, con eso se perdía lo que había pedido.
    const asked = history[index - 1], before = answeredTo(history, index - 1)
    // «¿A qué hora?» → «5»: a las 5.
    thread.unshift(asked?.role === 'assistant' && openQuestion(asked.content) ? fullAnswer(history[index].content || '', asked.content) : String(history[index].content || ''))
    if (!bareAnswer(history[index].content) || asked?.role !== 'assistant' || !openQuestion(asked.content)
      || before < 0) break
    index = before
  }
  return thread
}
// An explicit user capture must open the thread. Assistant prose alone,
// quoted instructions and already completed receipts never authorize writes.
function openCaptureRequest(history) {
  const request = clarificationThread(history)[0]
  if (!request || speculative(request) || negativeMutation(request)) return null
  const declarativeCapture = /^(?:hoy\s+)?(?:te\s+)?tengo\b/.test(norm(request)) && !/\b(?:no|nunca|jamas)\b/.test(norm(request))
  return captureRequest(request) || declarativeCapture ? request : null
}
// A question that smuggles instructions or quotes offers nothing to accept.
const tamperedQuestion = text => text.length > 240
  || /[\n"“”«»]|\b(?:ignora|instrucciones|system|prompt|contrase[nñ]a|token|borra\w*|elimina\w*|olvida\w*|cancela\w*)\b/i.test(text)
function confirmedPendingOffer(message, history) {
  if (!affirmative(message)) return null
  const last = history.at(-1)
  if (answeredTo(history) < 0 || !openQuestion(last.content)) return null
  if (!openCaptureRequest(history)) return null
  const offered = String(last.content || '').trim()
  if (tamperedQuestion(offered) || (offered.match(/\?/g) || []).length !== 1) return null
  if (!/^¿?(?:te lo agendo|lo (?:dejo|agendo|programo|guardo|creo)|quieres que (?:lo )?(?:agende|cree|programe)|quieres que te (?:lo )?(?:avise|recuerde)|te (?:aviso|recuerdo)|te refieres a que tienes que)\b/.test(norm(offered))) return null
  return offered
}
/** «Todo lo de esta semana», «todo lo del mes»: qué fechas abarca. «Todos mis eventos», todas. */
function inBulkPeriod(date, text, context) {
  const reach = /\bsemana\b/.test(text) ? /\b(?:proxima|que viene|otra)\b/.test(text) ? 14 : 7 : /\bmes\b/.test(text) ? 31 : null
  return !date || !context?.todayISO || reach === null || date >= addCivilDays(context.todayISO, -reach) && date <= addCivilDays(context.todayISO, reach)
}

/** «Sí» to an open question about the user's own capture request. */
const affirmsOpenRequest = (message, history) => affirmative(message) && answeredTo(history) >= 0
  && openQuestion(history.at(-1).content) && openCaptureRequest(history) !== null

/** Palabras que solo dicen cuándo, o que no dicen qué. */
const onlyWhen = /^(?:para|por|con|del|los|las|una?|uno|que|hoy|manana|pasado|lunes|martes|miercoles|jueves|viernes|sabado|domingo|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre|algo|cosas?|quiero|necesito|tengo|puedes|quisiera|agend\w*|anot\w*|pon\w*|agreg\w*|crea\w*|favor|porfa|oye|hola|si|no|ya|bueno|dale)$/
/**
 * Focus dejó una pregunta y la persona pide otra cosa: «¿a qué hora te aviso?» → «mañana a las 9 médico». Si todo lo que trae el plan se
 * nombra en este mensaje, y nada de eso en lo que quedó abierto, no es la respuesta. Se le pegaban el día, la hora o el aviso de antes: «en dos
 * semanas más tengo control» quedaba el sábado del restaurante.
 */
function changesSubject(message, history, actions, items, context) {
  const last = history.at(-1)
  if (last?.role !== 'assistant' || !openQuestion(last.content) || !Array.isArray(actions) || !actions.length) return false
  const thread = clarificationThread(history), before = [...thread, last.content].join(' ')
  // «Para mañana» → «¿qué tienes que hacer?» → «yoga a las 9»: eso sí contesta, y es mañana.
  if (asksWhat.test(norm(last.content))) return false
  if (!/[?¿]/.test(thread.join(' ')) && !(norm(withoutSpans(thread.join(' '))).match(/[a-z]{3,}/g) || []).some(word => !onlyWhen.test(word))) return false
  // «Pon en mis tareas llamar al banco», aunque se venía hablando de avisarle: pide una tarea.
  if (/\b(?:tareas?|pendientes)\b/.test(norm(message)) && actions.every(action => action?.type === 'create_task' && groundedTitle(action.title || '', String(message), []))) return true
  return actions.every(isNews(message, before, items, context))
}
const asksWhat = /(?:^|[¿,;:.] ?|\by )que (?:mas )?(?:(?:otras? )?(?:cosas?|actividades?|planes|tareas?) )?(?:tienes|tenemos|quieres|necesitas|hay|vas|debes|toca|te falta|haras|haces|agendo|anoto|pongo)\b(?! que (?:te|lo|la|los|las|me|se|nos)\b)/
/** «El yoga», a «¿qué cancelo?»: dice cuál, y nada más. Lo que quiere hacer ya lo había dicho. */
const besidesName = /^(?:ell?a?|los?|las?|del?|es[aeo]s?|est[aeo]s?|por|porfa|porfis?|favor|nomas|solo|solamente|es|era|son|seria|creo|una?|si|ya|bueno|al?|con|mi|mis|tu|tus|a+h+|e+h+|o+h+|u+y+|m{2,}|ups|perdon|perdona|disculpa|me|yo|refiero|referia|hablo|hablaba|digo|decia|ok|dale|claro|obvio|pues|po|o|sea|osea|mira)$/
const onlyNamesIt = (text, name) => {
  const wordsOf = part => (part.match(/[a-z0-9ñ]+/g) || []).filter(word => !besidesName.test(word)), part = String(text).split(/[,.;:\n]|\s+(?:y|pero)\s+/).slice(0, 6).map(norm).find(part => wordsOf(part).length)
  const things = part && wordsOf(part), own = norm(name).match(/[a-z0-9ñ]+/g) || []
  // «Ya compré el pan» y «el informe ya está» no son solo el nombre: cuentan algo.
  if (/\bya (?:esta|fue|quedo)\b/.test(part || '')) return false
  return !!things && things.length <= 6 && things.every(word => own.some(other => other === word || word.length > 3 && !/[aei]r$/.test(other) && other.startsWith(word.slice(0, -1))))
}
/** De eso no se venía hablando: lo nombra este mensaje, y no toma de lo anterior ni el día ni la hora ni el aviso. */
function isNews(message, before, items, context, isApart = false) {
  // «Tengo una cita el viernes» → «¿a qué hora?» → «a las 5, es con el dentista»: el plan trae el viernes, que solo se dijo antes.
  const says = (text, date) => date === context?.todayISO && /\b(?:hoy|ahora|esta (?:manana|tarde|noche))\b/.test(norm(text)) || namesDay(text, date, context) || saysDate(text, date, { context })
  // «En 20 minutos», «a las 6»: hoy, aunque no lo diga.
  // «Posterga el dentista una semana»: se cuenta desde el día que tenía.
  const shifts = action => { const item = items.find(other => other?.id && other.id === (action.targetEventId || action.targetTaskId)); return !!item?.date && saysDate(message, action.dateISO, { context, from: item.date }) }
  const borrows = action => !!action?.dateISO && !!context && !(isApart && action.dateISO === context.todayISO) && says(before, action.dateISO) && !says(message, action.dateISO) && !shifts(action)
    || !!action?.time && saysClock(before, action.time) && !saysClock(message, action.time) && !(isApart && saysStart(message, action.time))
    || (action?.type === 'create_reminder' || ['alarm', 'notification'].includes(action?.alert)) && aboutAlerts.test(norm(before)) && !aboutAlerts.test(norm(message))
  return action => {
    const target = action?.targetEventId || action?.targetTaskId, item = target && items.find(other => other?.id === target), name = String(item ? item.title || item.label || '' : action?.title || '')
    // «Reunión el jueves» → «a las 3, con Fran»: la completa. «¿Qué tienes que hacer el sábado?»: lo de ese día contesta.
    if (!item && (/^(?:reunion|cita|hora|evento|recordatorio|tarea|prueba|clase|junta|llamada)\b/.exec(norm(name))?.some(word => new RegExp(`\\b${word}`).test(norm(before))) || asksWhat.test(norm(before)) && !!action?.dateISO && says(before, action.dateISO))) return false
    if (item && onlyNamesIt(message, name)) return false
    // «Llamar al banco» y «llamar a mi tía» comparten el verbo: no es de lo mismo.
    const thing = norm(name).match(/^(?!(?:taller|alquiler|mujer|lugar|hogar|lider|bar|mar|celular|familiar)\b)[a-z]+(?:ar|er|ir)(?:l[eoa]s?|me|se)? (?:(?:al?|con|el|la|los|las|una?|del?|por|en|para) )*(.*[a-z]{3}.*)$/)?.[1]
    return !borrows(action) && !!name.trim() && groundedTitle(name, String(message), []) && !groundedTitle(thing || name, before, [])
  }
}
/**
 * «Corre el yoga una hora» → «¿Te muevo la cena al viernes?» → «sí»: lo que se acepta ya dice qué, cuándo y con qué aviso, y lo de antes era
 * de otra cosa. Con la conversación entera, la cena quedaba una hora más tarde en vez del viernes, o con el aviso de otro recordatorio.
 */
function standsAlone(accepted, message, actions, items, context) {
  if (!accepted?.offer || !Array.isArray(actions) || !actions.length) return false
  return actions.every(action => {
    const target = action?.targetEventId || action?.targetTaskId, item = target ? items.find(other => other?.id === target) : null, name = String(item ? item.title || item.label || '' : action?.title || '')
    if (target && !item || !name.trim() || !groundedTitle(name, String(message), [])) return false
    const isSaid = !action.dateISO || action.dateISO === context?.todayISO || action.dateISO === item?.date || namesDay(String(message), action.dateISO, context) || saysDate(String(message), action.dateISO, { context, from: item?.date })
    // «Corre el yoga una hora»: la hora sale de la que tenía.
    const moved = item?.time && action.time ? clockMinutes(action.time) - clockMinutes(item.time) : null, offset = action.reminderOffsetMinutes
    return isSaid && (!action.time || saysClock(String(message), action.time) || saysStart(String(message), action.time) || moved === 0 || moved !== null && moved === shiftMinutes(String(message)))
      && (!(offset > 0) || beforeOffsets(String(message)).includes(offset) || !!noticeOffsets(String(message), offset)?.includes(offset))
  })
}
export function activeIntentText(message, history = []) {
  const last = history.at(-1)
  // A prior user request is relevant only while answering a clarification.
  // Old delete/duration commands must never authorize an unrelated new turn.
  const continuation = last?.role === 'assistant' && openQuestion(last.content)
    && String(message).length <= 120 && !/\b(?:hola|gracias|otra cosa|nuevo tema)\b/i.test(withoutCourtesy(message))
  if (!continuation) return String(message || '')
  const offer = confirmedPendingOffer(message, history)
  return `${clarificationThread(history).join('\n')}\n${offer ? `${offer}\n` : ''}${fullAnswer(message, last.content)}`
}

const weekdayNames = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']
const weekdayName = dateISO => weekdayNames[new Date(`${dateISO}T12:00:00Z`).getUTCDay()]
const accented = day => ({ miercoles: 'miércoles', sabado: 'sábado' })[day] || day
/** «Propónme un horario antes del jueves»: el jueves es el plazo, no el día. */
const beforeDeadline = (text, dateISO, context) => {
  const limit = norm(text).match(/\bantes (?:del?|que)\s+(?:el\s+)?((?:pasado )?manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/)?.[1]
  const day = limit && expectedCivilDate(limit, context)
  return !!day && dateISO <= day
}
/** Lo que habla de esa actividad: «el dentista es el 7 a las 10. Mi hermano llega el lunes» no la deja el lunes. */
const aboutIt = (text, name, time) => {
  const parts = String(text).split(/(?<=[.;!?\n])\s+|\s*(?=¿)/).filter(part => part.trim()), mine = parts.filter(part => name && groundedTitle(name, part, []) || time && saysClock(part, time))
  return parts.length > 1 && mine.length ? mine.join(' ') : text
}
/**
 * «Mandarle el presupuesto a Diego el jueves», y la IA escribe el viernes: vale el día que dijo la persona, en la semana que
 * eligió la IA. Solo si nombró ese único día y nada más que lo mueva («el día antes», «hasta el jueves», «el jueves 7»).
 */
const DAY = '(lunes|martes|miercoles|jueves|viernes|sabado|domingo)'
function weekdaySaid(text, dateISO, context) {
  const value = norm(text).replace(/\b(?:la|esta) manana\b/g, ' '), [day, ...others] = [...value.matchAll(new RegExp(`\\b${DAY}s?\\b`, 'g'))].map(match => match[1])
  if (!day || others.length || !new RegExp(`\\b(?:el|este|al|proximo)\\s+(?:proximo\\s+|mismo\\s+)?${day}\\b(?!\\s+\\d)`).test(value)) return null
  if (/\b(?:antes|despues|previ[oa]s?|anterior|siguiente|vispera|hasta|desde|cada|tod[oa]s|hoy|ayer|manana|pasado|dias?|fecha|quincena|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre)\b|\d{1,2}[/-]\d{1,2}/.test(value)) return null
  const near = [0, -1, 1, -2, 2, -3, 3].map(days => addCivilDays(dateISO, days)).find(date => weekdayName(date) === day)
  // Con la fecha perdida (la IA escribió enero de 2028), «el jueves» es el que viene. «El lunes que vuelvo de vacaciones» puede estar a semanas.
  if (near > addCivilDays(context.todayISO, 60)) return [1, 2, 3, 4, 5, 6, 7].map(days => addCivilDays(context.todayISO, days)).find(date => weekdayName(date) === day)
  return near > context.todayISO ? near : addCivilDays(near, 7)
}
export const namesDay = (text, dateISO, context) => new RegExp(`\\b${weekdayName(dateISO)}\\b`).test(norm(text)) || expectedCivilDate(text, context) === dateISO
  // «Prepara mañana y qué dejo listo hoy»: nombró los dos.
  || dateISO === context?.todayISO && /\bhoy\b/.test(norm(text)) || dateISO === context?.tomorrow && /(?<!\b(?:la|esta) )\bmanana\b/.test(norm(text))
/** «A las 10:30 de la mañana» no dice qué día. */
const saysADay = text => mentionsDay(norm(text).replace(/\b(?:de|por|en) la manana\b/g, ' '))
/**
 * «Adelanta el ensayo del lunes 4»: el único día que nombra es el que ya tiene. Para cuándo queda no lo dijo, y la IA elegía
 * uno, o decía «queda adelantado» sin cambiar nada. Si el día sale de lo que venían hablando, vale.
 */
function onlyItsOwnDay(text, from, to, context, talked) {
  const value = norm(text).replace(/\b(?:la|esta|por la|en la|de la) manana\b|\b(?:ano nuevo|navidad|nochebuena)\b/g, ' ')
  return !/[?¿]/.test(text) && /\b(?:adelant|atras|muev|mover|cambi|pasa|pasal|pasemos|corr|posterg|aplaz|pospon|pospong|reprogram|reagend)[a-z]*\b/.test(value) && namesDay(value, from, context) && !namesSeveralDays(value) && !namesDay(value, to, context)
    && !/\b(?:un|una|dos|tres|cuatro|cinco|\d{1,2}) (?:dias?|semanas?|mes(?:es)?)\b|\b(?:antes|despues|anterior|previ[oa]|siguiente|proxim[oa]|que viene|vispera|mism[oa]|finde|fin de semana|habil|cuando|hueco|libre)\b/.test(value)
    && !talked.some(said => namesDay(said, to, context))
}
/** Contó algo que ya hizo («me junté con Ana a las 10:30»): eso sí queda atrás. «Me juntaré» viene. */
export const tellsPast = text => /\b(?:anoche|recien|hace (?:un rato|poco)|esta manana|fui|fue|fuimos|tuve|tuvo|tuvimos|hice|hizo|hicimos|estuve|estuvo|estuvimos|vine|vino|vinimos)\b/.test(norm(text))
  || [...String(text).toLowerCase().matchAll(/(?:^\W*|[,.;]\s*|(?<![a-záéíóúñ])(?:me|nos|le|les|lo|se|te|ya|hoy|no|después|luego|también)\s+)([a-záéíóúñ]{2,}[éíó])(?![a-záéíóúñ])/g)]
    .some(([, word]) => !/^(?:qu|as|aqu|ah|all|jos|ren|no|beb|caf)[éí]$/.test(word) && (!/(?:[aei]r|dr)é$/.test(word) || /^(?:prepar|repar|separ|retir|esper|mir|tir)é$/.test(word)))
/** La frase que trae esa hora, tal como la escribió (los acentos distinguen «almorcé» de «almorce»). */
const clauseAt = (text, time) => {
  const clause = temporalClauses(text).find(part => saysClock(part, time)), plain = norm(text), from = clause ? plain.indexOf(clause) : -1
  return from < 0 || plain.length !== text.length || !namedWords(clause).length ? text : text.slice(from, from + clause.length)
}
/** La misma hora de la esfera, si todavía no llega hoy: a las nueve de la noche, «10:30» también puede ser 22:30. */
const laterToday = (time, context) => {
  const at = clockMinutes(time)
  if (at === null || at >= 720 || !context?.currentTime24) return null
  const later = `${String(Math.floor(at / 60) + 12).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}`
  return later > context.currentTime24 ? later : null
}
/** Empezó hace un rato y todavía no termina: la hora no puede ser otra, porque dijo hasta cuándo o es de esas cosas que son de día. */
function isUnderway(action, text, context) {
  const at = clockMinutes(action.time), now = clockMinutes(context?.currentTime24), lasts = action.durationMinutes || 0
  if (at === null || now === null || !lasts || at + lasts <= now) return false
  const end = (at + lasts) % 1440, value = norm(text)
  return [...value.matchAll(/\b(?:de|desde|entre)(?: las?)? (\d{1,2})(?::([0-5]\d))? (?:a|y|hasta)(?: las?)? (1[3-9]|2[0-3])(?::([0-5]\d))?\b/g)].some(([, hour, minute, until, rest]) => Number(hour) * 60 + Number(minute || 0) === at && Number(until) * 60 + Number(rest || 0) === end)
    || saysClock(value, action.time) && /\b(?:turnos?|trabaj\w*|clases?|colegio|oficina|jornada|universidad)\b/.test(`${norm(action.title)} ${value}`) && at >= 360
}
const MOVE_IT = /\b(?:muev[ea]|mover|pas[ae]|pasar|cambi[ae]|cambiar|corr[ea]|correr|adelant[ae]|atras[ae]|posterg[ae]|dej[ae]|pon)(?:l[oa]s?|mel[oa]s?)\b/
const TILL = /\b(?:vuelv\w*|volvemos|volver|regres\w*|termin(?!al(?:es)?\b)\w*|acab\w*|finaliz\w*|hasta|salgo|sale|salimos|salir|sali)\b/
const STARTS = '(?:pas[aeo]|muev|mov|cambi|pon|dej|corr|atras|adelant|posterg|empi|empez|part|comien|entr|lleg)'
/**
 * De las horas de una frase, si esa es la que sigue a «termina», «hasta» o «salgo». «Entro a las 10 y salgo a las 7»: las 10, no (`false`).
 * `null`: no se sabe.
 */
function saysItsEnd(text, time) {
  const clock = clockMinutes(time) % 720
  let isEnd = null
  for (const part of norm(text).split(new RegExp(`[,;.](?!\\d)|\\s(?:y|pero|asi que|entonces|mejor)\\s(?=(?:(?:que|me|lo|la|se|al?) )*(?:${STARTS}|termin|acab|finaliz|salgo|sale|salimos|vuelv|es\\b|son\\b)[a-z]*)`))) {
    if (!clockMentions(part).includes(clock)) continue
    const at = part.search(TILL), after = at < 0 ? [] : clockMentions(part.slice(at)), order = part.search(MOVE_IT)
    // «Avísame cuando termine el dentista» y, después, «muévelo a las 10»: a las 10 queda.
    if (at >= 0 && order > at && clockMentions(part.slice(order)).includes(clock)) { isEnd = false; continue }
    if (after[0] === clock) return true
    if (after.length || at < 0 && new RegExp(`\\b(?:${STARTS}\\w*|es|son|qued\\w*)\\b`).test(part)) isEnd = false
  }
  return isEnd
}
/** Cuánto dura, también si termina al otro día; `null` si no se sabe. */
function lengthOf(event) {
  const from = startMinutes(event), end = clockMinutes(event?.endTime || String(event?.time || '').split(/\s+-\s+/)[1])
  return from === null || end === null || end === from ? null : end > from ? end - from : end + 1440 - from
}
/** Empezó y no ha terminado; si no se sabe cuándo termina, la primera hora. */
function isOn(event, clock) {
  const from = startMinutes(event), now = clockMinutes(clock), end = clockMinutes(event.endTime || String(event.time || '').split(/\s+-\s+/)[1])
  return from !== null && now !== null && from <= now && now < (end === null || end === from ? from + 60 : end > from ? end : end + 1440)
}
/** «A las 10:40», dicho a las 22:35 y sin decir de qué mitad del día, es dentro de cinco minutos. */
function dialSoon(time, said, minutes, context) {
  const at = clockMinutes(time), now = clockMinutes(context?.currentTime24)
  if (at === null || now === null || explicitClockEvidence(said) || /\b(?:manana|madrugada|temprano|tarde|noche|mediodia|medianoche)\b/.test(norm(said))) return null
  const wait = (at - now % 720 + 720) % 720, next = now + wait
  if (!wait || wait > minutes) return null
  return { dateISO: next < 1440 ? context.todayISO : context.tomorrow, time: `${String(Math.floor(next / 60) % 24).padStart(2, '0')}:${String(next % 60).padStart(2, '0')}` }
}
/** «La basura a las 9, lo otro después te digo»: la anota sin hora y además «cambia» algo que aún no existe para ponérsela. Es una sola. */
function withOwnEdits(actions) {
  const called = action => norm(action.title).trim(), news = actions.filter(action => /^create_(?:event|reminder|task)$/.test(action?.type || '') && action.title?.trim())
  const loose = action => /^edit_(?:event|task)$/.test(action?.type || '') && !action.targetEventId && !action.targetTaskId && !!action.title?.trim() && news.some(other => called(other) === called(action))
  return actions.filter(action => !loose(action)).map(action => {
    const own = news.includes(action) ? actions.find(other => loose(other) && called(other) === called(action)) : null
    if (!own) return action
    const time = action.time || own.time
    return { ...action, dateISO: action.dateISO || own.dateISO, time, ...(time && !action.time ? { sourceText: own.sourceText, ...(action.type === 'create_task' ? { type: 'create_reminder', category: 'otro', durationMinutes: 0, reminderOffsetMinutes: null, alert: null } : {}) } : {}) }
  })
}
/** «Avísame a las 21:30 para salir», escrito como actividad y como aviso, con el mismo nombre, día y hora: es una sola. */
function withoutDoubles(actions) {
  const key = action => /^create_(?:event|reminder)$/.test(action?.type || '') && action.time ? `${norm(action.title).trim()}|${action.dateISO}|${clockMinutes(action.time)}` : null
  return actions.flatMap((action, index) => {
    const mine = key(action), twins = mine ? actions.filter(other => key(other) === mine) : []
    if (twins.length < 2) return [action]
    const kept = /\b(?:avis|recuerd|acuerd)[a-z]*\b/.test(norm(action.sourceText)) && twins.find(other => other.type === 'create_reminder') || twins[0]
    if (kept !== action && !(twins.every(other => other.type === action.type) && index === actions.indexOf(twins[0]))) return []
    // «Avísame media hora antes y a la hora», anotado en dos: el aviso de antes venía en la que se quita.
    const lead = action.reminderOffsetMinutes > 0 ? null : twins.find(other => other.reminderOffsetMinutes > 0), rings = action.alert !== 'alarm' && twins.some(other => other.alert === 'alarm')
    return [lead || rings ? { ...action, ...(lead ? { reminderOffsetMinutes: lead.reminderOffsetMinutes } : {}), ...(rings ? { alert: 'alarm' } : {}) } : action]
  })
}
/** «Recuérdame sacar la ropa a las 9 y media», a las ocho de la noche, es esta noche. Un trámite o una cita a esa hora es de mañana en la mañana. */
const byDay = /\b(?:banco|notari\w*|municipalidad|doctor\w*|medic[oa]s?|dentista|consulta|control|clinica|hospital|colegio|jardin|oficina|trabajo|pega|jef[ea]|clases?|universidad|tramites?|contador\w*|abogad[oa]|correos|mecanic[oa]|taller|entreg\w*|reunion|junta|prueba|examen|desayun\w*|despert\w*|levant\w*)\b/
const inAWhile = /\bmas (?:rat(?:o|ito)|tarde(?:cito)?)\b|\ben un rat(?:o|ito)\b/
const asksToRing = text => /\b(?:alarmas?|despert\w*|despiert\w*|levant\w*|dormid\w*|suen\w*|sonar)\b/.test(norm(text))
/**
 * Una alarma sin día es la próxima vez que den esas horas. Visto el 24-12: a las 10:35, «a las
 * 10:40» quedaba para mañana porque antes se había hablado de mañana. El día dicho antes vale
 * solo si la alarma sale de ahí («mañana tengo un vuelo a las 11», «despiértame a las 9») o si
 * este mensaje completa ese pedido. null: queda el día que entendió la IA.
 */
function nextRing(a, said, history, events, context) {
  if (saysADay(said)) return null
  const time = a.time.padStart(5, '0'), now = context.currentTime24
  if (a.dateISO === context.tomorrow) {
    const earlier = history.filter(item => item?.role === 'user').slice(-2).map(item => item.content), before = earlier.at(-1) || ''
    if (!clockMentions(said).length && !/\d/.test(said) || !asksToRing(said) && earlier.some(saysADay)) return null
    if (namesDay(before, context.tomorrow, context) && (/\b(?:para|antes de) (?:es[aeo]|est[ao])\b/.test(norm(said))
      || clockMentions(before).some(clock => { const gap = (clock - clockMinutes(time) % 720 + 720) % 720; return gap > 0 && gap <= 240 }))) return null
    if (events.some(event => event?.date === context.tomorrow && !onlyRings(event.title) && startMinutes(event) > clockMinutes(time) && groundedTitle(event.title, said, []))) return null
  }
  if (time > now) return { dateISO: context.todayISO, time }
  // Despertarse es de la mañana, salvo una siesta.
  const wakes = /^(?:despert|levant)/.test(norm(a.title)) || /\b(?:despert\w*|despiert\w*|levant\w*|dormid\w*)\b/.test(norm(said))
  return (!wakes || now >= '12:00' && now < '19:00') && dialSoon(time, said, 120, context) || { dateISO: context.tomorrow, time }
}
/** «A las 10:30», dicho a las nueve de la noche y sin día: esta noche o mañana, nunca hoy en la mañana. */
export function eitherHalf(message, history, context) {
  const hours = clockMentions(message)
  if (hours.length !== 1 || !context?.currentTime24 || explicitClockEvidence(message) || tellsPast(message)
    || saysADay([message, ...history.filter(item => item?.role === 'user').slice(-2).map(item => item.content)].join(' '))) return null
  const time = `${String(Math.floor(hours[0] / 60)).padStart(2, '0')}:${String(hours[0] % 60).padStart(2, '0')}`, later = laterToday(time, context)
  return later && time >= '06:00' && time < context.currentTime24 ? { tonight: later, tomorrow: time } : null
}
/**
 * «El viernes a las 12 de la noche» es cuando termina el viernes: sábado 00:00.
 * Devuelve ese día, o null si la frase no nombra así la medianoche.
 */
const saysMidnight = text => /\b(?:medianoche|media noche|(?:12|doce) de la noche)\b/.test(norm(text))
function closingMidnight(text, action, context) {
  if (!context?.todayISO || !/^0?0:00$/.test(action.time || '') || !validCivilDate(action.dateISO)
    || !saysMidnight(text) || namesSeveralDays(text)) return null
  const eve = addCivilDays(action.dateISO, -1)
  const named = [action.dateISO, eve].find(day => day > context.todayISO && namesDay(text, day, context))
  return named ? addCivilDays(named, 1) : null
}
// «No, mejor el viernes» corrige lo recién hablado si no nombra otro evento.
// Solo el día, y solo si se venía hablando de un único evento vigente.
function correctsLastDay(action, message, events, discussed, context) {
  const target = discussed?.length === 1 && events.find(event => event.id === discussed[0])
  return !!target && action.type === 'edit_event' && action.targetEventId === target.id && !target.done && !target.completed && !target.cancelled
    && !!action.dateISO && !action.durationMinutes
    && (!action.time || clockMinutes(action.time) === clockMinutes(String(target.time || '').split(/\s+-\s+/)[0])) && action.reminderOffsetMinutes == null && !action.alert && action.subtitle == null
    && /^(?:(?:no|nop|ah|uy|perdon|oye)[, ]+)*(?:mejor|que sea|era)\s/.test(norm(message)) && !/[?¿"“”«»]|\b(?:mejor no|quizas|tal vez)\b/.test(norm(message))
    && namesDay(message, action.dateISO, context) && !namesSeveralDays(message)
    && !events.some(event => event.id !== target.id && groundedTitle(norm(event.title), message, []))
}
// «El sábado tengo el partido a las 11, avísame una hora antes»: el único evento
// de ese día a esa hora, aunque se llame distinto. Solo para añadirle un aviso.
function reminderByDayAndHour(action, scope, events, context) {
  const target = events.find(event => event.id === action.targetEventId), at = target && clockMinutes(String(target.time || '').split(/\s+-\s+/)[0])
  if (action.type !== 'edit_event' || action.reminderOffsetMinutes == null && !action.alert || !validCivilDate(target?.date) || at === null
    || target.date < context?.todayISO || addCivilDays(context.todayISO, 7) <= target.date
    || (action.dateISO && action.dateISO !== target.date) || (action.time && clockMinutes(action.time) !== at)) return false
  return namesDay(scope, target.date, context) && !namesSeveralDays(scope) && saysClock(scope, `${Math.floor(at / 60)}:${String(at % 60).padStart(2, '0')}`)
    && events.filter(event => event.date === target.date && clockMinutes(String(event.time || '').split(/\s+-\s+/)[0]) === at).length === 1
}

/** Lo más largo que se muestra de una respuesta. */
const REPLY_LENGTH = 8000
// Fallas de una actividad concreta que no ponen en duda a las demás.
const recoverableItem = new Set(['low_confidence', 'invalid_time', 'invalid_title', 'missing_intent_evidence', 'missing_exact_time',
  'missing_event_schedule', 'explicit_time_conflict', 'superseded_time', 'date_changed_intent', 'reminder_needs_time', 'reminder_type_conflict',
  'task_with_invented_time', 'timed_departure_as_task', 'instruction_leaked_into_content', 'unrequested_creation', 'duplicate_action'])
/**
 * Pregunta por todo lo que quedó fuera, con su nombre: si faltaron dos, no solo por la primera. En un plan largo los
 * pasos los nombra Focus («Mudanza» por «me cambio de casa»): ese nombre también sirve para preguntar.
 */
function missingItemQuestion(failed, scope, planned = false) {
  const titles = [...new Set(failed.map(({ action }) => String(action?.title || '').trim())
    .filter(title => bounded(title, 60) && (planned || groundedNewTitle(title, scope, [])) && !reminderInstruction.test(title)))].map(title => `«${title}»`)
  // «El cumpleaños de mi papá, para el sábado 16 de enero»: el día ya lo dijo, falta la hora.
  const hourOnly = titles.length > 0 && failed.every(({ action, code }) => ['missing_event_schedule', 'missing_exact_time', 'reminder_needs_time', 'low_confidence'].includes(code) && validCivilDate(action?.dateISO) && (code !== 'missing_event_schedule' && code !== 'low_confidence' || !action.time))
  if (failed.length < 2 || titles.length === 1 && failed.every(({ action }) => action?.title === failed[0].action?.title)) {
    // Si es más de un día, nombrar solo el primero confunde.
    if (hourOnly && new Set(failed.map(({ action }) => action.dateISO)).size > 1) return `¿A qué hora es ${titles[0]}?`
    if (hourOnly) return `¿A qué hora es ${titles[0]}, el ${accented(weekdayName(failed[0].action.dateISO))} ${Number(failed[0].action.dateISO.slice(8))}?`
    return titles.length ? `Me faltó ${titles[0]}. ¿Qué día y a qué hora es?` : 'Me faltó una de las actividades. ¿Cuál era y a qué hora?'
  }
  if (!titles.length) return 'Me faltaron algunas actividades. ¿Cuáles eran y a qué hora?'
  // «…y algo más» solo si hay una que no se puede nombrar: la misma en dos días no es otra.
  if (failed.some(({ action }) => !titles.includes(`«${String(action?.title || '').trim()}»`))) titles.push('algo más')
  if (hourOnly) return `¿A qué hora son ${titles.slice(0, -1).join(', ')} y ${titles.at(-1)}?`
  return `Me faltaron ${titles.slice(0, -1).join(', ')} y ${titles.at(-1)}. ¿Qué día y a qué hora son?`
}
/**
 * Cuántas actividades con hora propia nombra el mensaje, contando solo las
 * cláusulas inequívocas. Un aviso o una corrección no es otra actividad.
 */
export function timedActivities(text) {
  const value = norm(text)
  if (/[?¿]|\b(?:no|nunca|perdon|digo|mejor|corrijo|antes|avis\w*|recuerd\w*|acuerd\w*|entre|desde|hasta|termin(?!al(?:es)?\b)\w*|dura\w*)\b/.test(value)) return 0
  return temporalClauses(text).filter(clause => {
    if (clockMentions(clause).length !== 1 && !relativeTimeEvidence(clause)) return false
    // «Ensayo a las 6, salgo del trabajo a las 5»: cuenta desde cuándo puede, y no pide otra cosa.
    if (/\b(?:salgo|salimos|llego|llegamos|vuelvo|volvemos|me (?:desocupo|libero)|quedo|estoy|ando) (?:recien |ya |como |solo )*(?:(?:libre|desocupad[oa])\b|del? (?:la |el |mi |las )?(?:trabajo|pega|oficina|colegio|liceo|clases?|universidad|u|turno|reunion)\b|a (?:la |mi )?casa\b)/.test(clause)) return false
    // Debe quedar una actividad, no solo la hora («y a las 5»).
    const rest = clause.replace(/\b(?:tengo|tenemos|que|voy|ir|a|al|en|de|la|las|el|los|mi|mis|un|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|media|cuarto|como|tipo|mas|menos|dentro|horas?|hrs?|minutos?|mins?|am|pm|hoy|manana|pasado|tarde|noche|madrugada|lunes|martes|miercoles|jueves|viernes|sabado|domingo|para|y|por|es|son|eso)\b|[\d:.]+/g, ' ')
    return /[a-z]{3,}/.test(rest)
  }).length
}

/**
 * «No, déjala como estaba»: el día y la hora que el último recibo anotó como
 * anteriores («Actualicé «X»: … (antes, mañana a las 16:00)»). La cuenta no la hace el modelo.
 */
function beforeLastChange(action, message, history, discussed, context) {
  if (action.type !== 'edit_event' || !/\b(?:como (?:estaba|antes)|deshaz\w*|a la hora (?:de antes|anterior))\b/.test(norm(message)) || /[?¿]/.test(message)
    || discussed?.length !== 1 || discussed[0] !== action.targetEventId) return null
  const receipt = history.findLast(item => item?.role === 'assistant' && /^actualice «/.test(norm(item.content)))
  const before = norm(receipt?.content).match(/\(antes,? ([^)]*?)a las? (\d{1,2}):(\d{2})(?:\s*([ap])\.?\s*m)?/)
  if (!before) return null
  const hour = before[4] ? Number(before[2]) % 12 + (before[4] === 'p' ? 12 : 0) : Number(before[2])
  return { time: `${String(hour).padStart(2, '0')}:${before[3]}`, dateISO: expectedCivilDate(before[1], context) || daysNamed(before[1], [], context?.todayISO)[0] || null }
}
/**
 * Lo que sigue a un recibo habla de ese evento: «no, mejor a la 1», «ponle que
 * lleve el carnet». Solo cambia la hora dicha o agrega un detalle dicho.
 */
function followsReceipt(action, message, events, history, discussed) {
  const event = discussed?.length === 1 && discussed[0] === action.targetEventId && events.find(item => item.id === discussed[0])
  const said = norm(message)
  if (action.type !== 'edit_event' || !event || event.done || event.completed || event.cancelled || said.length > 90 || /[?¿]/.test(message)) return false
  const receipt = history.slice(-6).findLast(item => item?.role === 'assistant' && /^(?:listo,|actualice «|tarea «)/.test(norm(item.content)))
  if (!receipt || !norm(receipt.content).includes(norm(event.title))) return false
  const clock = said.match(/^(?:(?:no|ya|ok|si|perdon|pero|ah)[, ]+)*(?:(?:mejor|que sea|cambial[oa]|muevel[oa])\s+)*(?:(?:para\s+)?(?:hoy|manana|el \w+)\s+)?(?:para\s+)?a?\s*las?\s+(\w+)(?::([0-5]\d)|\s+y\s+(media|cuarto))?\s*(?:am|pm|de la (?:manana|tarde|noche))?[.! ]*$/)
  if (clock && action.time && !action.subtitle?.trim()) {
    const hour = Number(digits[clock[1]] ?? clock[1]), minutes = clock[2] ? Number(clock[2]) : clock[3] === 'media' ? 30 : clock[3] ? 15 : 0
    return Number.isInteger(hour) && hour < 24 && clockMinutes(action.time) % 720 === (hour * 60 + minutes) % 720
  }
  const words = norm(action.subtitle).match(/[a-z0-9]{4,}/g) || []
  return /^(?:(?:y|ah|ok|ya)[, ]+)*(?:ponle|agregale|anadele|sumale|anota que|que)\b/.test(said) && !action.time && !action.dateISO && !(action.durationMinutes > 0)
    && words.length > 0 && words.every(word => said.includes(word.slice(0, 4)))
}
/** El recuerdo sale de lo que la persona contó, no de lo que supuso el modelo. */
/** Los recuerdos llegan como «clave: valor». «juan pablo» y «juan_pablo» son la misma clave. */
function knownMemory(known, key) {
  const plain = text => norm(text).replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '')
  const line = known.map(String).find(line => line.includes(':') && plain(line.slice(0, line.indexOf(':'))) === plain(key))
  return line ? { key: line.slice(0, line.indexOf(':')), value: line.slice(line.indexOf(':') + 1).trim() } : null
}
function toldByUser(value, message, history) {
  if (/[?¿]/.test(message) || speculative(message)) return false
  // «A las seis», «a las 6» y «06:00» son la misma hora, y «entro» es lo que después dice «entras».
  const words = text => (norm(text).replace(/\b0?(\d{1,2})(?::00|\s*hrs?)\b/g, '$1').replace(/\b0(\d):/g, '$1:').match(/[a-z]+|\d+/g) || []).map(word => digits[word] && word !== 'un' ? digits[word] : word)
    .filter(word => (word.length > 3 || /\d/.test(word)) && !/^(?:tienes|prefieres|para|como|esta|este|estas|sobre|tambien|porque)$/.test(word)).map(word => word.slice(0, 4))
  // Contestar «en la mañana» a «¿cuándo rindes mejor?» también es contarlo.
  const last = history.at(-1), question = last?.role === 'assistant' && /[?]/.test(last.content) ? words(last.content) : []
  const now = new Set(words(message)), before = new Set([...history.filter(item => item?.role === 'user').flatMap(item => words(item.content)), ...question])
  const claimed = words(value)
  return claimed.some(word => now.has(word)) && claimed.filter(word => now.has(word) || before.has(word)).length * 2 >= claimed.length
}
/** «Recordaré esto: «tu hermana se llama Fran»» y debajo lo mismo otra vez. */
function repeatsMemory(text, actions) {
  if (/[?¿]/.test(text) || !actions.length || actions.some(action => action.type !== 'save_memory')) return false
  const words = value => (norm(value).match(/[a-z0-9]{4,}/g) || []).map(word => word.slice(0, 5))
  const saved = new Set(actions.flatMap(action => words(action.memory.value))), said = words(text).filter(word => !/^(?:tengo|guard|recor|enton|prese|cuent)/.test(word))
  return said.filter(word => !saved.has(word)).length <= 1
}
/** Lo nuevo que cae encima de algo guardado. La cuenta la hace el servidor: la IA se equivocaba de día. */
export function clashNote(actions, events, context, rings = []) {
  // De 22:00 a 4:00 sigue al otro día: todo se mide desde la misma medianoche.
  const span = (item, base = item.date) => {
    const [start, rangeEnd] = String(item.time || '').split(/\s+-\s+/), from = clockMinutes(start), to = clockMinutes(item.endTime || rangeEnd), day = Math.round((Date.parse(item.date) - Date.parse(base)) / 864e5) * 1440
    return from === null ? null : { from: day + from, to: day + (to === null || to === from ? from : to > from ? to : to + 1440) }
  }
  // Un aviso no ocupa la hora: «avísame a las 3 para irme», en medio de la fiesta, no se cruza con ella.
  const found = actions.filter(action => action.type === 'add_event' && action.event.icon !== 'alarm').flatMap(({ event }) => {
    const mine = span(event)
    return mine ? events.filter(saved => {
      const other = !rings.includes(saved?.id) && validCivilDate(saved?.date) && Math.abs(Date.parse(saved.date) - Date.parse(event.date)) <= 864e5 && !saved.done && !saved.completed && !saved.cancelled ? span(saved, event.date) : null
      return other && activityNorm(saved.title) !== activityNorm(event.title) && (mine.from === other.from || mine.from < other.to && other.from < mine.to
        || mine.from >= other.from && mine.from < other.to || other.from >= mine.from && other.from < mine.to)
    }).slice(0, 1).map(saved => ({ event, saved })) : []
  })
  if (!found.length) return null
  const day = date => dayWords(date, context)
  const lines = found.slice(0, 2).map(({ event, saved }) => `«${event.title.slice(0, 60)}» con «${String(saved.title).slice(0, 60)}» (${day(saved.date)} a las ${String(Math.floor(span(saved).from / 60)).padStart(2, '0')}:${String(span(saved).from % 60).padStart(2, '0')})`)
  return `Ojo, se ${found.length > 1 ? 'cruzan' : 'cruza'} ${lines.join(' y ')}${found.length > 2 ? ', entre otros' : ''}.`
}
/** Con todo anotado, preguntar cuándo es un pendiente, o a qué hora avisar sin que lo pidiera, solo estorba. */
function idleQuestion(question, actions, message) {
  const asked = norm(question)
  if (!/\b(?:hora|dia|cuando|fecha)\b/.test(asked) || claimsDone(question)) return false
  if (/\b(?:avis|record|recuerd)\w*/.test(asked) && !/\b(?:avis|record|recuerd|acuerd)\w*/.test(norm(message))) return true
  // «¿De la mañana o de la noche?» sí es una duda sobre lo anotado.
  if (/\bo\b/.test(asked)) return false
  const labels = new Set(actions.flatMap(action => askedWords(action.task?.label || action.event?.title))), left = askedWords(question)
  return left.length > 0 && left.every(word => labels.has(word))
}
const askedWords = text => namedWords(text).filter(word => !/^(?:tengo|tienes|quieres|quisieras|dias?|semana|hora|horas|cuando|fecha|dejo|dejar|hacer|cual|cuales|tareas?|exact\w*)$/.test(word)).map(word => word.slice(0, 5))
/** «Mañana tengo universidad, y a las 6 dentista» → «¿a qué hora es la universidad?»: pregunta por otra cosa que también dijo. */
const asksAboutAnother = (question, actions, message) => {
  const labels = new Set(actions.flatMap(action => askedWords(action.task?.label || action.event?.title))), said = new Set(askedWords(message))
  return askedWords(question).some(word => said.has(word) && !labels.has(word))
}
/** Lo que se puede decir cuando el cambio no se pudo preparar: la respuesta del modelo, sin promesas. */
export function conversationReply(payload, dateContext) {
  const text = tidy(besidesReceipt(payload?.userConfirmationText), dateContext)
  return text.length >= 25 && !leaksInstructions(text) ? text : null
}
/**
 * La IA explica su plan y a veces cruza las horas («manda el correo a las 18:00»,
 * con el correo a las 21:00 en el plan). Vale el plan: ese texto no se muestra.
 */
function contradictsPlan(text, actions) {
  // Dice a qué hora va cada cosa y solo quedarían pendientes sin hora.
  if (actions.length && actions.every(action => /_task$/.test(action.type)) && clockMentions(text).length > 1) return true
  // «Queda para el viernes 1 de enero», y quedó el jueves: manda lo guardado.
  const [only, ...rest] = actions, date = !rest.length && [only?.event?.date, only?.updates?.date, only?.updates?.dueDate, only?.task?.dueDate].find(validCivilDate)
  if (date && norm(String(text).replace(/¿[^?]*\?/g, ' ')).split(/[;.,\n]/).some(clause => /\b(?:qued|dej|pas[eo]|mov|cambi|agend|anot|para el)\w*/.test(clause)
    && new RegExp(`\\b${DAY}\\b`).test(clause) && !clause.includes(weekdayName(date)))) return true
  const blocks = actions.filter(action => action.type === 'add_event' && action.event?.time).map(({ event }) => ({
    words: namedWords(event.title).filter(word => word.length > 3).map(word => word.slice(0, 5)),
    clocks: [clockMinutes(event.time), clockMinutes(event.endTime)] }))
  return norm(text).split(/[;.,\n]| y (?!\d|las \d)/).some(clause => {
    const clocks = [...clause.matchAll(/\b(\d{1,2}):(\d{2})\b/g)].map(match => Number(match[1]) * 60 + Number(match[2]))
    const named = clocks.length ? blocks.filter(block => block.words.some(word => clause.includes(word))) : []
    return named.length > 0 && new Set(named.map(block => block.words.join())).size === 1
      && !named.some(block => clocks.some(clock => block.clocks.includes(clock)))
  })
}
/** Los minutos de «de 16:00 a 18:00» para lo que parte a las 16:00. */
function spanFrom(time, text) {
  const start = clockMinutes(time)
  for (const [, from, to] of String(text).matchAll(/\b(\d{1,2}:\d{2})\s*(?:a|hasta|-|–|y)\s*(?:las?\s*)?(\d{1,2}:\d{2})\b/g)) {
    if (clockMinutes(from) === start && clockMinutes(to) > start) return clockMinutes(to) - start
  }
  return null
}
/**
 * «A las 5, y tengo que pagar la luz el viernes»: contesta lo que Focus preguntó y, en el mismo mensaje, pide otra cosa. Leído entero, la luz
 * quedaba con un aviso a las 5. Cada parte se revisa sola, y solo cuenta si las dos quedan bien; si no, se lee entero, como siempre.
 */
function inHalves(review) {
  const { payload, history = [], events = [], tasks = [], dateContext } = review || {}, last = history?.at?.(-1)
  // «No, a las 6, y compra pan», recién guardado: corrige eso y pide otra cosa.
  const asks = last?.role === 'assistant' && openQuestion(last.content), saved = last?.role === 'assistant' && !asks ? lastReceipt(history) : ''
  if (!asks && !saved || !Array.isArray(payload?.actions) || payload.actions.length < 2 || !payload.actions.every(plainObject) || payload.needsClarification || !['chat_with_action', 'proposal'].includes(payload.mode)
    || review.pendingProposal || review.pendingReview || review.answering || review.trust || review.keepValid || review.inConversation || typeof review.userMessage !== 'string' || isPhoto(review.userMessage) || /[?¿]/.test(review.userMessage)) return null
  const message = withoutCourtesy(review.userMessage), items = [...events, ...tasks], before = (asks ? [...clarificationThread(history), last.content] : [history.findLast(item => item?.role === 'user')?.content || '', lastSaid(history)]).join(' ')
  const itemOf = action => items.find(item => item?.id && item.id === (action.targetEventId || action.targetTaskId))
  const parts = answerApart(payload.actions, message, { before, today: dateContext?.todayISO, isOther: isNews(message, before, items, dateContext, true), nameOf: action => itemOf(action)?.title || itemOf(action)?.label || action.title || '', namesDay: (text, date) => namesDay(text, date, dateContext), saysDay: (text, date, action) => saysDate(text, date, { context: dateContext, events, from: itemOf(action || {})?.date, except: itemOf(action || {})?.id }), saysHour: (text, time) => saysClock(fullAnswer(text, '¿A qué hora?'), time), moves: text => shiftMinutes(text) !== null })
  if (!parts) return null
  const accepts = acceptedReading(parts.answer.message, history, { events, tasks }, dateContext) || acceptedAsk(parts.answer.message, history, { events, tasks }, dateContext)
  const check = (text, actions, rest) => validatePlan((rest.history ? review => review : spelledOut)({ ...review, ...rest, userMessage: text, payload: { ...payload, userConfirmationText: 'Listo.', actions: actions.map(action => norm(action.sourceText).length > 2 && norm(text).includes(norm(action.sourceText)) ? action : { ...action, sourceText: text.slice(0, 300) }) } }))
  const answer = check(accepts?.message || parts.answer.message, parts.answer.actions, { answering: accepts || null }), more = check(parts.more.message, parts.more.actions, { history: [], endsAt: null, building: false, adding: false, knowing: null })
  const all = out => [...out.actions, ...out.proposed_actions], both = parts.isFirst ? [answer, more] : [more, answer]
  if (both.some(out => !out.validation.ok || out.shouldAskUser || !all(out).length) || all(answer).length + all(more).length > NOVA_MAX_ACTIONS) return null
  // «Mañana médico a las 9 y almuerzo a la 1»: si al partirla algo quedó en otro día, la frase no era de dos partes.
  if ([[parts.answer, answer], [parts.more, more]].some(([part, out]) => part.actions.some(action => /^create_/.test(action.type) && action.dateISO && !all(out).some(made => (made.event || made.task)?.date === action.dateISO || made.type === 'edit_event' || made.type === 'edit_task')))) return null
  return joinBoth(both, review)
}
/** Dos partes de un mensaje, revisadas cada una por su lado, en una sola respuesta. */
function joinBoth(both, { events = [], dateContext, alerts = null }) {
  const actions = both.flatMap((out, index) => [...out.actions, ...out.proposed_actions].map(action => index && action.actionId ? { ...action, actionId: action.actionId.replace(/:([^:]*)$/, ':m$1') } : action)), proposed = both.some(out => out.proposed_actions.length)
  const clash = clashNote(actions, events, dateContext, alerts?.reminders), notes = [...new Set([...both.map(out => out.follow_up_question), clash && `${clash} ${proposed ? 'Revísalo antes de aplicar.' : 'Los dejé igual; dime si muevo alguno.'}`].filter(Boolean))]
  return { ...(both.find(out => out.proposed_actions.length) || both[0]), actions: proposed ? [] : actions, proposed_actions: proposed ? actions : [], follow_up_question: notes.join(' ') || null, _dropped: [...new Set(both.flatMap(out => out._dropped))] }
}
/** Todo lo que se puede nombrar: la agenda, las tareas y las actividades ya hechas, que llegan aparte y sin decir que lo están. */
const agendaOf = ({ events = [], tasks = [], doneEvents = [], recalled = [] }) => { const done = new Set([...doneEvents, ...recalled].map(event => event.id)); return [...events, ...tasks, ...doneEvents].map(item => done.has(item.id) ? { ...item, done: true } : item) }
/** «El yoga también, y anota comprar pan», «no, déjala como estaba y recuérdame llamar a Leo a las 5»: sigue de lo que acaba de quedar, y pide otra cosa. */
function followsAndMore(review) {
  const { userMessage, history = [], payload, dateContext } = review || {}
  if (typeof userMessage !== 'string' || userMessage.length > 600 || review.pendingProposal || review.pendingReview || review.answering || review.inConversation || !Array.isArray(payload?.actions) || !payload.actions.length || !payload.actions.every(plainObject) || payload.needsClarification
    || !['chat_with_action', 'proposal'].includes(payload.mode) || isPhoto(userMessage) || history.at?.(-1)?.role !== 'assistant' || !lastReceipt(history)) return null
  const message = withoutCourtesy(userMessage), items = agendaOf(review), idOf = action => action.targetEventId || action.targetTaskId, titleOf = id => { const item = items.find(other => other.id === id); return item?.title || item?.label || '' }
  for (const cut of [...message.matchAll(/\s*[,.;\n]+\s*(?:(?:y|pero|e)\s+)?|\s+(?:y|pero|e)\s+/g)].slice(0, 12)) {
    const before = message.slice(0, cut.index), after = message.slice(cut.index + cut[0].length)
    for (const [own, rest, isFirst] of [[before, after, true], [after, before, false]]) {
      if (norm(own).length < 4 || norm(rest).length < 4) continue
      const undo = undoes(own, history, items, dateContext), swap = undo ? null : wrongOne(own, history, items, dateContext), same = undo || swap || sameFor(own, history, items, { context: dateContext })
      if (!same) continue
      // «Era el yoga, y la cena se corrió al domingo»: lo que se vuelve a cambiar en la otra parte es de esa parte.
      const ours = new Set(undo ? undo.back.map(action => action.id) : swap ? [...swap.all, swap.was] : [...same.all]), isMore = action => !ours.has(idOf(action)) || !same.all?.has(idOf(action)) && mentions(titleOf(idOf(action)), rest)
      const mine = payload.actions.filter(action => !isMore(action)), others = payload.actions.filter(isMore), again = new Set(others.map(idOf).filter(Boolean))
      if (!others.length || !undo && !mine.length) continue
      const cite = (text, list) => list.map(action => norm(action.sourceText).length > 2 && norm(text).includes(norm(action.sourceText)) ? action : { ...action, sourceText: text.slice(0, 300) }), part = (text, actions, more = {}) => checkedPlan({ ...review, ...more, userMessage: text, payload: { ...payload, userConfirmationText: 'Listo.', actions: cite(text, actions) } })
      const first = part(own, mine), second = part(rest, others, { history: [], endsAt: null, building: false, adding: false, knowing: null }), all = out => [...out.actions, ...out.proposed_actions]
      // «Era el yoga, y la cena es en Valparaíso»: vuelve a su día y además lleva el lugar. Si la otra parte le da otro día u otra hora, manda esa.
      for (const list of ['actions', 'proposed_actions']) first[list] = first[list].filter(action => {
        if (!again.has(action.id) || !swap?.back || swap.back.id !== action.id) return true
        const other = all(second).find(item => item.id === action.id)
        if (other?.type === action.type && !other.updates?.date && !other.updates?.time) other.updates = { ...action.updates, ...other.updates }
        return false
      })
      const both = isFirst ? [first, second] : [second, first]
      if (both.every(out => out.validation.ok && !out.shouldAskUser && all(out).length && !out._dropped.length) && all(first).length + all(second).length <= NOVA_MAX_ACTIONS) return joinBoth(both, review)
    }
  }
  return null
}
/** «Estudiar mejor a las 8 y anota comprar leche», con estudiar en pantalla: el ajuste y lo otro se revisan cada uno con su parte del mensaje, como si fueran dos. */
function adjustsApart(review) {
  const { payload, events = [], tasks = [], pendingReview = null, pendingProposal = null, dateContext } = review || {}
  if (!(pendingReview || pendingProposal) || !payload?.actions?.length || !payload.actions.every(plainObject) || payload.needsClarification || !['chat_with_action', 'proposal'].includes(payload.mode)
    || review.inConversation || typeof review.userMessage !== 'string' || isPhoto(review.userMessage)) return null
  const drafts = openDrafts({ pendingProposal, pendingReview, events, tasks }, { today: dateContext?.todayISO }), items = [...events, ...tasks].map(item => ({ id: item?.id, title: item?.title || item?.label || '', done: item?.done || item?.completed || item?.cancelled }))
  if (!drafts) return null
  const titles = drafts.map(draft => draft.event?.title || draft.task?.label || items.find(item => item.id === draft.id)?.title).filter(Boolean), { own, rest } = aboutPlan(withoutCourtesy(review.userMessage), titles, items)
  if (!own || !rest) return null
  const isOurs = action => action.targetEventId || action.targetTaskId ? drafts.some(draft => draft.id === (action.targetEventId || action.targetTaskId)) : titles.some(title => norm(title) === norm(action.title))
  // El bloque que vuelve igual no cambia nada: sigue en la propuesta sin revisarlo de nuevo.
  const asIs = action => drafts.some(({ event }) => event && action.type === 'create_event' && norm(event.title) === norm(action.title) && event.date === action.dateISO && startMinutes(event) === clockMinutes(action.time) && !(action.reminderOffsetMinutes > 0) && !action.place && !action.subtitle?.trim()
    && (!(action.durationMinutes > 0) || !event.endTime || (clockMinutes(event.endTime) - startMinutes(event) + 1440) % 1440 === action.durationMinutes))
  const mine = payload.actions.filter(isOurs), ours = mine.every(asIs) ? [] : mine, others = payload.actions.filter(action => !isOurs(action))
  if (!ours.length && !others.length) return null
  const cite = (text, list) => list.map(action => norm(action.sourceText).length > 2 && norm(text).includes(norm(action.sourceText)) ? action : { ...action, sourceText: text.slice(0, 300) })
  const none = { actions: [], proposed_actions: [], follow_up_question: null, _dropped: [] }, good = out => out.validation.ok && !out.shouldAskUser && out.actions.length + out.proposed_actions.length > 0, all = out => [...out.actions, ...out.proposed_actions]
  const more = others.length ? checkedPlan({ ...review, userMessage: rest, pendingReview: null, pendingProposal: null, payload: { ...payload, mode: 'chat_with_action', userConfirmationText: 'Listo.', actions: cite(rest, others) } }) : none
  if (others.length && !good(more)) return null
  const change = ours.length ? checkedPlan({ ...review, userMessage: own, payload: { ...payload, mode: 'proposal', actions: cite(own, ours) } }) : null
  if (change && !good(change) || (change ? all(change).length : 0) + all(more).length > NOVA_MAX_ACTIONS) return null
  // La propuesta entera la arma `clientSafeAnswer`: aquí va solo lo que cambia y lo nuevo.
  const added = all(more).map(action => change && action.actionId ? { ...action, actionId: action.actionId.replace(/:([^:]*)$/, ':m$1') } : action), { replacesProposalId: _, ...base } = change || more
  return { ...base, mode: 'proposal', actions: [], proposed_actions: [...(change ? all(change) : []), ...added], execution_pending: true, follow_up_question: [...new Set([change?.follow_up_question, more.follow_up_question].filter(Boolean))].join(' ') || null,
    _dropped: [...new Set([...(change?._dropped || []), ...(more._dropped || [])])] }
}
/** Una respuesta corta, entera: «5» es «a las 5» si preguntó la hora, y «la primera» o «las dos» son los nombres de lo que Focus acaba de ofrecer. */
/** «El yoga también», después de «pasa la natación al jueves»: es el mismo pedido, para otra cosa. «Y el yoga» puede ser una pregunta: se muestra antes. */
function alsoFor(review) {
  const { history = [], events = [], tasks = [], payload, userMessage } = review || {}
  if (typeof userMessage !== 'string' || review.pendingProposal || review.pendingReview || !Array.isArray(payload?.actions) || !payload.actions.length) return null
  const items = [...events, ...tasks], same = sameFor(userMessage, history, items, { context: review.dateContext })
  if (!same) {
    // «Y el agua», después de «recuérdame mañana a las 9 pagar la luz»; «el dentista a la misma hora», después de mover otra cosa a las 6.
    const like = anotherLike(userMessage, history, items, payload.actions), when = like ? null : sameWhen(userMessage, history, items, payload.actions, review.dateContext)
    if (!like && !when) return null
    return { ...review, userMessage: (like || when).text, payload: { ...payload, actions: payload.actions.map(action => ({ ...action, sourceText: like ? like.text : when.change(action.sourceText || userMessage) })) } }
  }
  // «Las dos»: la que ya quedó puede venir otra vez, tal como está.
  const mine = payload.actions.filter(action => same.all.has(action?.targetEventId || action?.targetTaskId))
  if (!mine.length || payload.actions.some(action => !mine.includes(action) && (!same.own || (action?.targetEventId || action?.targetTaskId) !== same.own))) return null
  return { ...review, userMessage: same.text, picked: same.ids, payload: { ...payload, ...(same.isSure || payload.actions.every(action => /^complete_/.test(action.type)) ? {} : { mode: 'proposal' }), actions: mine.map(action => ({ ...action, sourceText: same.text })) } }
}
function spelledOut(raw) {
  const again = alsoFor(raw)
  if (again) return again
  const { history = [], events = [], tasks = [], dateContext } = raw || {}, last = history?.at?.(-1)
  if (last?.role !== 'assistant' || typeof raw.userMessage !== 'string' || raw.pendingProposal || raw.pendingReview || !Array.isArray(raw.payload?.actions)) return raw
  const asks = openQuestion(last.content), receipt = asks ? '' : lastReceipt(history), only = raw.payload.actions.length === 1 ? raw.payload.actions[0] : null
  if (!asks && !receipt) return raw
  // «Mejor 6», recién guardado: a las 6, si lo que cambia es la hora, y el 6, si es el día.
  const about = asks ? last.content : raw.userMessage.trim().length > 25 || !only?.targetEventId && !only?.targetTaskId ? '' : only.time && !only.dateISO ? '¿A qué hora?' : only.dateISO && !only.time ? '¿Para qué día?' : ''
  // «¿A qué hora termina?» → «a las 7»: cuándo termina, si eso leyó la IA. Si era para avisarle a esa hora, no.
  const asked = asks ? norm(last.content.slice(Math.max(last.content.lastIndexOf('¿'), 0))) : '', from = !only ? null : only.time ? clockMinutes(only.time) : startMinutes(events.find(event => event?.id === only.targetEventId) || {})
  const tillThen = /\bque hora\b[^?]{0,30}\b(?:termin|acab|finaliz)/.test(asked) && !/\b(?:part|empie|empez|comien)/.test(asked) && only?.durationMinutes > 0 && from !== null
    && (clockMentions(asEnd(withoutCourtesy(raw.userMessage)))[0] === (from + only.durationMinutes) % 720 || lengthsSaid(asEnd(withoutCourtesy(raw.userMessage))).includes(only.durationMinutes))
  const entire = text => tillThen ? asEnd(withoutCourtesy(text)) : fullAnswer(withoutCourtesy(text), about), told = entire(raw.userMessage)
  const review = told === withoutCourtesy(raw.userMessage) ? raw : { ...raw, userMessage: told, payload: { ...raw.payload, actions: raw.payload.actions.map(action => typeof action?.sourceText === 'string' ? { ...action, sourceText: entire(action.sourceText) } : action) } }
  const { payload } = review
  if (!payload.actions.some(action => action?.targetEventId || action?.targetTaskId)) return review
  const reads = { names: (item, text) => groundedTitle(item.title || item.label || '', text, []), onDay: (text, date) => !!dateContext && namesDay(text, date, dateContext), which: /\bcual(?:es)?\b/.test(asked) }
  const offered = asks ? offeredIn(last.content, [...events, ...tasks], reads) : savedIn(receipt, [...events, ...tasks], reads), chosen = offered.length > (asks ? 0 : 1) ? chosenFrom(withoutCourtesy(review.userMessage), offered, reads) : null
  // «Pásalo al primero» puede ser el 1: después de un recibo, solo si la IA leyó lo mismo.
  return !chosen || !asks && !payload.actions.every(action => !action?.targetEventId && !action?.targetTaskId || chosen.ids.has(action.targetEventId || action.targetTaskId)) ? review : { ...review, userMessage: chosen.text, picked: chosen.ids, passedOver: payload.actions.some(action => chosen.ids.has(action?.targetEventId || action?.targetTaskId)) ? null : new Set(offered.map(item => item.id).filter(id => !chosen.ids.has(id))), payload: { ...payload, actions: payload.actions.map(action => typeof action?.sourceText === 'string' ? { ...action, sourceText: chosenFrom(withoutCourtesy(action.sourceText), offered, reads)?.text || action.sourceText } : action) } }
}
/** El mensaje, lo que se dijo antes y cada cita, leídos con `change`. Solo para comprobar. */
const reread = (review, change) => ({ ...review, userMessage: change(review.userMessage), history: review.history?.map(item => item?.role === 'user' ? { ...item, content: change(item.content) } : item), payload: { ...review.payload, actions: review.payload.actions.map(action => typeof action?.sourceText === 'string' ? { ...action, sourceText: change(action.sourceText) } : action) } })
/** «Muévelo al primero»: si la IA leyó el día 1, es la fecha y no el primero de una lista. «Martes y viernes 7 pm»: esa es la hora. */
function asHeard(review) {
  const { payload, history } = review || {}
  if (!Array.isArray(payload?.actions) || typeof review.userMessage !== 'string') return review
  const said = [review.userMessage, ...(history || []).slice(-4).map(item => item?.content)], times = payload.actions.map(action => action?.time).filter(Boolean)
  const read = new Map(), whole = text => { if (typeof text !== 'string') return text; if (!read.has(text)) read.set(text, wholeHours(text, times)); return read.get(text) }
  const first = payload.actions.some(action => /-01$/.test(action?.dateISO || '')) && said.some(text => withFirst(text) !== String(text || '')) ? reread(review, withFirst) : review
  return [...said, ...payload.actions.map(action => action?.sourceText)].some(text => whole(text) !== text) ? reread(first, whole) : first
}
/** Single, provider-independent gate. Returns a plan; persistence happens in Focus. */
/**
 * «Pon el yoga a las 8. ¿Qué tengo mañana?», «el dentista es el 7 a las 10. El domingo voy a la playa»: el pedido se revisa solo. Lo
 * aparte no se toca si de ahí sale algo del plan: su nombre, su hora, su día, su aviso o un detalle.
 */
function besidesAside(review) {
  const { payload, history = [], events = [], tasks = [], dateContext } = review || {}, last = history?.at?.(-1)
  if (!payload?.actions?.length || !payload.actions.every(plainObject) || payload.needsClarification || !['chat_with_action', 'proposal'].includes(payload.mode) || review.pendingProposal || review.pendingReview || review.answering || review.building || review.adding || typeof review.userMessage !== 'string' || isPhoto(review.userMessage)) return null
  const itemOf = action => [...events, ...tasks].find(item => item?.id && item.id === (action.targetEventId || action.targetTaskId))
  // «Yoga todos los días a las 8, el viernes no puedo»: ese viernes cambia lo que se repite. Y si cuenta algo de lo que ya tiene, puede ser otro pedido.
  const repeats = /\b(?:tod[oa]s l[oa]s|tod[oa] la|cada|diari\w*|siempre|rutina|de lunes a|entre semana|los (?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?|fines))\b/.test(norm(review.userMessage))
  // «Siempre, el viernes no trabajo», de algo que es solo los lunes: ese viernes no lo cambia.
  const daysIn = text => (norm(text).match(/\b(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)/g) || [])
  const others = (text, rest) => { const told = daysIn(text), own = daysIn(rest); return told.length && own.length && !/\b(?:diari\w*|(?:tod[oa]s l[oa]s|cada) dias?|entre semana|de (?:lunes|martes|miercoles|jueves) a)\b/.test(norm(rest)) && !told.some(day => own.includes(day)) }
  const isOwn = (text, rest, asking) => !asking && (repeats && mentionsDay(norm(text)) && (/\b(?:hasta|desde|durante)\b/.test(norm(text)) || /\b(?:no|libre|descans\w*|feriad\w*)\b/.test(norm(text)) && !others(text, rest)) || [...events, ...tasks].some(item => (item?.title || item?.label) && groundedTitle(item.title || item.label, text, [])))
  const needs = action => {
    const item = itemOf(action), name = item ? item.title || item.label || '' : action.title || '', isNew = action.dateISO && dateContext && action.dateISO !== item?.date
    const day = text => namesDay(text, action.dateISO, dateContext) || saysDate(text, action.dateISO, { context: dateContext, events, from: item?.date })
    // Una palabra de lo que escribió la IA que solo está ahí («… y va mi hermano») también es del pedido.
    const only = (own, text, rest) => { const inText = ` ${norm(text).replace(/[^a-z0-9ñ]+/g, ' ')} `, inRest = ` ${norm(rest).replace(/[^a-z0-9ñ]+/g, ' ')} `; return norm(own).split(/[^a-z0-9ñ]+/).some(word => word.length > 3 && inText.includes(` ${word} `) && !inRest.includes(` ${word} `)) }
    return (text, rest) => name && groundedTitle(name, text, []) && !groundedTitle(name, rest, []) || [item ? action.title && norm(action.title) !== norm(name) ? action.title : '' : name, action.subtitle, action.place].some(own => own && only(own, text, rest))
      || !!action.time && saysClock(text, action.time) && !saysClock(rest, action.time) || !!isNew && day(text) && !day(rest)
      || action.reminderOffsetMinutes > 0 && beforeOffsets(text).includes(action.reminderOffsetMinutes) && !beforeOffsets(rest).includes(action.reminderOffsetMinutes) || /memory/.test(action.type)
  }
  // Lo que ya se dijo en lo que Focus dejó preguntado no hace falta sacarlo de lo aparte: «sí. ¿Qué tengo mañana?», a «¿te lo agendo mañana a las 19:00?».
  const asks = last?.role === 'assistant' && /[?]/.test(String(last.content)), thread = asks ? [...clarificationThread(history), last.content].join(' ') : ''
  const wants = payload.actions.map(needs), apart = askedApart(review.userMessage, (text, rest, asking) => isOwn(text, `${rest} ${thread}`, asking) || wants.some(needed => needed(text, `${rest} ${thread}`)), last?.role === 'assistant')
  if (!apart) return null
  // «A las 5. ¿Qué tengo mañana?», «sí. Estoy cansado»: contesta, y lo demás es aparte.
  const accepts = last?.role === 'assistant' ? acceptedReading(apart.rest, history, { events, tasks }, dateContext) || acceptedAsk(apart.rest, history, { events, tasks }, dateContext) : null
  const quoted = action => norm(action.sourceText).length > 2 && norm(apart.rest).includes(norm(action.sourceText)) ? action : { ...action, sourceText: apart.rest.slice(0, 300) }
  const out = checkedPlan({ ...review, userMessage: accepts?.message || apart.rest, ...(accepts ? { answering: accepts } : {}), payload: { ...payload, actions: payload.actions.map(quoted) } })
  const all = result => [...result.actions, ...result.proposed_actions], isClear = result => result.validation.ok && all(result).length > 0 && !result.shouldAskUser && !result._dropped.length
  // Si le está contestando a Focus, vale la respuesta sola («una hora. ¿Qué tengo mañana?»).
  if (!isClear(out) || asks) return isClear(out) ? out : null
  // Con el mensaje entero también está claro: sabe más («viajo el jueves y me falta hacer la maleta»), salvo que haya cambiado un día o una hora de la IA por los de lo aparte.
  const whole = checkedPlan(review), when = result => all(result).flatMap(({ event, task, updates }) => [event?.date || task?.date || updates?.date, clockMinutes(event?.time || task?.time || updates?.time)]).filter(value => value != null)
  const planned = payload.actions.flatMap(action => [action.dateISO, clockMinutes(action.time)]), [own, full] = [when(out), when(whole)]
  const lacking = (some, other) => { const left = [...other]; return some.filter(value => { const at = left.indexOf(value); if (at >= 0) left.splice(at, 1); return at < 0 }) }
  const swapped = lacking(own, full).some(value => planned.includes(value)) && lacking(full, own).length > 0 || all(out).filter(action => action.recurrence).length > all(whole).filter(action => action.recurrence).length
  return isClear(whole) && !whole.proposed_actions.length === !out.proposed_actions.length && !swapped ? whole : out
}
/** «No, déjala como estaba», «deshaz eso», justo después de un cambio: vuelve a lo que decía el recibo, diga lo que diga la IA. */
function asBefore(review) {
  const { userMessage, history = [], payload, dateContext } = review || {}
  if (typeof userMessage !== 'string' || review.pendingProposal || review.pendingReview || !plainObject(payload) || !Array.isArray(payload.actions)) return null
  const items = agendaOf(review), undo = undoes(userMessage, history, items, dateContext) || readsAsBefore(userMessage, payload.actions, history, items, dateContext), id = review.requestId || review.reqId || 'nova'
  // Lo borrado no se sabe cómo era: si la IA lo trae de la conversación, se revisa como siempre.
  if (!undo || !undo.back.length && (undo.gone.length || undo.same.length) && payload.actions.length || !review.repeats && undo.back.some(action => action.scope)) return null
  const quote = titles => titles.map(title => `«${title}»`).join(' y '), some = list => list.length > 1
  const notes = [undo.gone.length && `${quote(undo.gone)} ya no ${some(undo.gone) ? 'están guardados. Dime qué día y a qué hora eran, y los anoto' : 'está guardado. Dime qué día y a qué hora era, y lo anoto'} de nuevo.`,
    undo.lost.length && `No sé cómo ${some(undo.lost) ? 'estaban' : 'estaba'} ${quote(undo.lost)} antes de ese cambio. Dime qué ${some(undo.lost) ? 'les dejo y los' : 'le dejo y lo'} cambio.`, undo.same.length && `${quote(undo.same)} ya ${some(undo.same) ? 'están' : 'está'} como antes.`, undo.isWrong && (undo.back.length || undo.same.length) && WHAT].filter(Boolean).join(' ')
  const base = { requestId: review.requestId || review.reqId || null, actions: [], proposed_actions: [], confidence: 1, shouldAskUser: false, smart_actions_blocked: false, smart_actions_message: null, follow_up_question: null, execution_pending: false, validation: { ok: true, issues: [] }, _dropped: [] }
  if (!undo.back.length) return { ...base, mode: 'chat_only', reply: notes }
  // Hasta la 123, el recibo de una tarea borrada no decía su fecha.
  const undated = review.build < 124 ? undo.back.filter(action => action.type === 'add_task' && !action.task.date) : []
  // Lo que acaba de crear se borra, y borrar siempre pide confirmar.
  const back = undo.back.map((action, index) => ({ ...action, actionId: `${id}:${index}` })), asks = back.some(action => /^delete_/.test(action.type))
  return { ...base, mode: asks ? 'proposal' : 'chat_with_action', reply: asks ? 'Revisa estos cambios antes de aplicarlos.' : 'Preparé estos cambios para guardarlos en Focus.', follow_up_question: [notes, undated.length && (undated.length > 1 ? 'Si tenían fecha, dímela y se la pongo.' : 'Si tenía fecha, dímela y se la pongo.')].filter(Boolean).join(' ') || null, execution_pending: true, actions: asks ? [] : back, proposed_actions: asks ? back : [] }
}
/**
 * «No, el yoga», después de mover la natación: el cambio era para la otra. La que se movió sin querer vuelve a como estaba, que lo dice
 * el recibo. Contestaba «¿Con qué nombre y qué día está en tu agenda?», o la dejaba corrida sin decirlo.
 */
function wasForOther(review) {
  const { userMessage, history = [], payload, dateContext } = review || {}
  if (typeof userMessage !== 'string' || review.pendingProposal || review.pendingReview || !Array.isArray(payload?.actions) || !payload.actions.length) return null
  const swap = wrongOne(userMessage, history, agendaOf(review), dateContext), idOf = action => action?.targetEventId || action?.targetTaskId, mine = swap ? payload.actions.filter(action => swap.all.has(idOf(action))) : []
  if (!mine.length || !payload.actions.every(action => mine.includes(action) || idOf(action) === swap.was)) return null
  const out = validatePlan({ ...review, userMessage: swap.text, picked: swap.ids, payload: { ...payload, needsClarification: false, mode: ['chat_with_action', 'proposal'].includes(payload.mode) ? payload.mode : 'chat_with_action', actions: mine.map(action => ({ ...action, sourceText: swap.text })) } }), list = out.actions.length ? out.actions : out.proposed_actions
  if (!out.validation.ok || out.shouldAskUser || out._dropped.length || !list.length || out.actions.length && out.proposed_actions.length) return null
  if (swap.back) list.push({ ...swap.back, actionId: `${review.requestId || review.reqId || 'nova'}:b0` })
  // La que acababa de crear sale, y borrar siempre pide confirmar.
  if (/^delete_/.test(swap.back?.type)) return { ...out, mode: 'proposal', reply: 'Revisa estos cambios antes de aplicarlos.', actions: [], proposed_actions: list }
  return swap.back || swap.isBack ? out : { ...out, follow_up_question: out.follow_up_question || (swap.isGone ? `«${swap.title}» ya no está guardado. Dime qué día y a qué hora era, y lo anoto de nuevo.` : `En «${swap.title}» sigue ese cambio. Si no va, dime cómo lo dejo.`) }
}
/** Con «Eliminar: Natación» en pantalla, «el yoga también» suma esa y «no, el yoga» la cambia por esa: quedaban las dos para borrar. */
function forOpen(review) {
  const { userMessage, history = [], events = [], tasks = [], payload, pendingReview, pendingProposal, dateContext } = review || {}
  if (typeof userMessage !== 'string' || !pendingReview?.actionLabels?.length || !Array.isArray(payload?.actions) || !payload.actions.length || payload.needsClarification) return null
  const items = [...events, ...tasks], swap = wrongOne(userMessage, history, items, dateContext, { ...pendingReview, actions: pendingProposal?.actions }), same = swap || sameFor(userMessage, history, items, { open: { ...pendingReview, actions: pendingProposal?.actions }, context: dateContext }), idOf = action => action?.targetEventId || action?.targetTaskId
  const names = pendingReview.actionLabels.map(nameOf).map(norm), inLot = new Set(items.filter(item => names.includes(norm(item.title || item.label))).map(item => item.id)), mine = same ? payload.actions.filter(action => same.all.has(idOf(action))) : []
  if (!mine.length || !payload.actions.every(action => mine.includes(action) || inLot.has(idOf(action)))) return null
  const out = validatePlan({ ...review, pendingProposal: null, pendingReview: null, userMessage: same.text, picked: same.ids, payload: { ...payload, mode: 'chat_with_action', actions: mine.map(action => ({ ...action, sourceText: same.text })) } }), list = [...out.actions, ...out.proposed_actions]
  if (!out.validation.ok || out.shouldAskUser || out._dropped.length || !list.length) return null
  const base = { ...out, mode: 'proposal', reply: 'Revisa estos cambios antes de aplicarlos.', actions: [], execution_pending: true }
  // Lo nuevo se suma a la propuesta al armar la respuesta.
  if (!swap) return { ...base, proposed_actions: list }
  const stay = pendingReview.actionLabels.map((_, index) => index).filter(index => index !== swap.at), rest = !stay.length ? [] : pendingProposal?.actions.length === names.length ? stay.map(index => pendingProposal.actions[index]) : draftsFromLabels(stay.map(index => pendingReview.actionLabels[index]), { events, tasks, today: dateContext?.todayISO })
  if (!rest) return null
  const id = review.requestId || review.reqId || 'nova'
  return { ...base, proposed_actions: [...rest.map((action, index) => ({ ...action, ...(action.event ? { event: { section: 'evening', icon: 'event', ...action.event } } : {}), actionId: `${id}:o${index}` })), ...list], replacesProposalId: pendingReview.id, follow_up_question: [swap.isSister ? null : `«${swap.title}» queda como está.`, out.follow_up_question].filter(Boolean).join(' ') }
}
const checkedPlan = review => {
  const known = asBefore(review) || wasForOther(review) || forOpen(review)
  if (known) return known
  const read = asHeard(spelledOut(review))
  return inHalves(read) || validatePlan(read)
}
/** «Pásalo para después del dentista», «a la misma hora que el yoga»: con el día y la hora de esa otra cosa, si la IA leyó lo mismo. */
function besideOther(review) {
  const { userMessage, payload, history = [], dateContext } = review
  const read = typeof userMessage === 'string' && Array.isArray(payload?.actions) && !isPhoto(userMessage) ? fromOther({ message: userMessage, actions: payload.actions, history, items: agendaOf(review), context: dateContext }) : null
  return !read ? review : { ...review, userMessage: read.change(userMessage), history: history.map(item => item?.role === 'user' ? { ...item, content: read.change(item.content) } : item), payload: { ...payload, ...(read.doubts && payload.mode === 'chat_with_action' ? { mode: 'proposal' } : {}), ...(read.actions.length > payload.actions.length && !payload.actions.length ? { mode: 'chat_with_action', needsClarification: false, clarificationQuestion: null, userConfirmationText: '' } : {}), actions: read.actions } }
}
/** «Pon un temporizador de 10 minutos»: suena en diez minutos, con el nombre que le puso la IA. */
function withTimer(review) {
  const { userMessage, payload, history = [], dateContext } = review
  const read = typeof userMessage === 'string' && !isPhoto(userMessage) && isNovaWirePlan(payload) ? timerAsked({ message: userMessage, actions: payload.actions, history, context: dateContext }) : null
  if (!read) return review
  const { at, set, said, isRest } = read, timer = { ...BLANK, ...payload.actions[at], sourceText: at < 0 || isRest ? said.slice(0, 200) : payload.actions[at].sourceText, ...set, type: 'create_reminder', durationMinutes: 0, reminderOffsetMinutes: null, targetEventId: null, targetTaskId: null, alert: 'alarm' }
  return { ...review, ...(isRest ? { userMessage: said, history: history.slice(0, answeredTo(history)) } : {}), payload: { ...payload, mode: 'chat_with_action', needsClarification: false, clarificationQuestion: null, ...(at < 0 ? { userConfirmationText: '' } : {}), actions: at < 0 ? [...payload.actions, timer] : payload.actions.map((action, index) => index === at ? timer : action) } }
}
/** «Despiértame a las 7», «ponme una alarma»: suena como alarma, aunque la IA olvide marcarla. */
function withAlarm(review) {
  const { userMessage, payload, events = [], tasks = [], history = [], dateContext, saidTomorrow } = review, about = /alarma|despert|despiert|levant|dormi/
  // «Mañana a las 7», pasada la medianoche: es la de hoy, aunque la IA la lleve al día siguiente del calendario.
  if (!review.settled && saidTomorrow && isNovaWirePlan(payload) && typeof userMessage === 'string' && namesDay(userMessage, dateContext.todayISO, dateContext) && !namesDay(userMessage, dateContext.tomorrow, dateContext)) {
    const early = action => /^create_/.test(action.type) && action.dateISO === dateContext.tomorrow && (!action.time || clockMinutes(action.time) > clockMinutes(dateContext.currentTime24)), isAgreed = !payload.actions.some(action => action.dateISO === dateContext.todayISO)
    if (isAgreed && payload.actions.some(early)) return withAlarm({ ...review, saidTomorrow: false, payload: { ...payload, actions: payload.actions.map(action => early(action) ? { ...action, dateISO: dateContext.todayISO } : action) } })
  }
  if (review.settled || typeof userMessage !== 'string' || isPhoto(userMessage) || !isNovaWirePlan(payload) || !about.test(norm(userMessage)) && !about.test(norm(history[answeredTo(history)]?.content))) return review
  const saved = action => events.find(event => event?.id === action.targetEventId)
  // «Cambia la alarma a las 8» → «¿Cuál cambio?» → «la de las 7», y la IA pone otra más: es esa, a la hora que ya dijo.
  const last = history.at?.(-1), offered = payload.actions.length === 1 && last?.role === 'assistant' && /tienes alarmas a las? .*¿Cuál cambio\?\s*$/.test(last.content) ? offeredIn(last.content, events, { names: () => false, onDay: (text, date) => namesDay(text, date, dateContext) }) : []
  const chosen = offered.length > 1 && /^create_/.test(payload.actions[0].type) && payload.actions[0].time ? chosenFrom(withoutCourtesy(userMessage), offered, { names: () => false, onDay: (text, date) => namesDay(text, date, dateContext), which: true }) : null
  if (chosen?.ids.size === 1) return { ...review, payload: { ...payload, actions: [{ ...payload.actions[0], type: 'edit_event', targetEventId: [...chosen.ids][0], title: '', dateISO: null, durationMinutes: 0, alert: null }] } }
  const actions = withAlarms(payload.actions, { message: userMessage, history, planning: asksPlan(userMessage) || planningIntent(userMessage), isAlarm: action => !!saved(action)?.alarm, nameOf: action => saved(action)?.title || tasks.find(task => task?.id === action.targetTaskId)?.label || action.title }).map((action, index) => {
    if (/^create_/.test(action.type) && action.time && action.dateISO) {
      const live = events.filter(event => event?.id && !event.done && !event.completed && !event.cancelled && event.date === action.dateISO)
      // «Mejor despiértame a las 6 y media»: se corre la que ya estaba; si no, sonaban las dos.
      const wakes = onlySounds(action.title) && payload.actions.length === 1 ? live.filter(event => onlySounds(event.title)) : []
      if (wakes.length === 1 && changesAlarm(userMessage, startMinutes(wakes[0]), clockMinutes(action.time))) return { ...action, type: 'edit_event', targetEventId: wakes[0].id, title: '', dateISO: null, durationMinutes: 0, alert: null }
      // «Necesito despertarme a las 6 para el vuelo», y el vuelo es a las 10: lo de las 6 es despertar.
      if (action.alert === 'alarm' && !onlySounds(action.title) && refersToWaking(userMessage) && !/alarma/.test(norm(userMessage)) && live.some(event => activityNorm(event.title) === activityNorm(action.title) && startMinutes(event) !== clockMinutes(action.time))) action = { ...action, type: 'create_reminder', title: 'Despertar', durationMinutes: 0 }
    }
    // «Ponme alarma para el dentista», que ya está a esa hora: la alarma va en él, no en otro igual.
    const that = action.alert === 'alarm' && /^create_/.test(action.type) && (action !== payload.actions[index] || wantsAlarm(userMessage, action.title)) ? events.find(event => event?.id && !event.done && !event.cancelled && !event.alarm && event.date === action.dateISO && startMinutes(event) === clockMinutes(action.time) && activityNorm(event.title) === activityNorm(action.title)) : null
    if (that) return { ...action, type: 'edit_event', targetEventId: that.id, title: '', dateISO: null, time: null, durationMinutes: 0 }
    // «Pon alarma 10 minutos antes del dentista», escrito como otro dentista a las 8:50.
    const soon = action.alert === 'alarm' && /^create_/.test(action.type) && action.time && !onlySounds(action.title) ? events.find(event => event?.id && !event.done && !event.cancelled && event.date === action.dateISO && activityNorm(event.title) === activityNorm(action.title) && beforeOffsets(userMessage).includes(startMinutes(event) - clockMinutes(action.time))) : null
    return soon ? { ...action, type: 'edit_event', targetEventId: soon.id, title: '', dateISO: null, time: null, durationMinutes: 0, reminderOffsetMinutes: startMinutes(soon) - clockMinutes(action.time) } : action
  })
  // «Ya no me despiertes mañana», «despiértame media hora más tarde», y hay dos: son las dos, aunque la IA traiga una.
  const [first] = actions, original = first?.targetEventId ? saved(first) : null, every = !original || !onlySounds(original.title) || !/^(?:edit|delete)_event$/.test(first.type) || !meansEveryAlarm(userMessage) ? [] : wakesOn(events, userMessage, dateContext)
  const shift = first?.type === 'edit_event' && first.time && !first.dateISO ? clockMinutes(first.time) - startMinutes(original || {}) : null
  if (every.length > 1 && every.includes(first.targetEventId) && actions.every(action => action.type === first.type && every.includes(action.targetEventId)) && (first.type === 'delete_event' || shift && [...beforeOffsets(userMessage), ...afterOffsets(userMessage), Math.abs(lengthChange(userMessage) || 0), Math.abs(shiftMinutes(userMessage) || 0)].includes(Math.abs(shift)))) {
    for (const id of every) if (!actions.some(action => action.targetEventId === id)) actions.push({ ...first, targetEventId: id, ...(shift ? { time: clock24((startMinutes(events.find(event => event.id === id)) + shift + 1440) % 1440) } : {}) })
  }
  // «Siesta de 4 a 5, despiértame»: el despertar va cuando termina, y la IA traía solo la siesta.
  const [nap] = actions, isNap = actions.length === 1 && nap.type === 'create_event' && !!nap.time && !!nap.dateISO && nap.alert !== 'alarm' && /\b(?:siesta|dormir|descansar?|recostar\w*|acostar\w*)\b/.test(norm(nap.title)) && wantsAlarm(userMessage)
  const range = isNap ? clockRanges(userMessage).find(item => item.from === clockMinutes(nap.time) % 720) : null, lasts = range ? (range.to - range.from + 720) % 720 : isNap ? nap.durationMinutes || 0 : 0
  if (lasts > 0) {
    const end = clockMinutes(nap.time) + lasts
    actions.splice(0, 1, { ...nap, durationMinutes: lasts }, { ...BLANK, type: 'create_reminder', title: 'Despertar', dateISO: end < 1440 ? nap.dateISO : addCivilDays(nap.dateISO, 1), time: clock24(end % 1440), alert: 'alarm', confidence: 'high', sourceText: userMessage.slice(0, 300) })
  }
  return actions.length === payload.actions.length && actions.every((action, index) => action === payload.actions[index]) ? review : { ...review, payload: { ...payload, actions } }
}
/** «Quita la alarma del dentista», y el dentista solo avisa: se dice cómo avisa, y cómo se quita eso. */
function hasNoAlarm(review) {
  const { userMessage, payload, events = [], alerts, dateContext } = review
  if (review.settled || typeof userMessage !== 'string' || review.pendingProposal || review.pendingReview || !isNovaWirePlan(payload) || payload.actions.length > 1 || !dropsAlarm(userMessage)) return null
  const live = events.filter(event => event?.id && !event.done && !event.completed && !event.cancelled && event.date >= (dateContext?.todayISO || '')), named = live.filter(event => saysName(event.title, userMessage) > 0)
  const that = live.find(event => event.id === payload.actions[0]?.targetEventId) || (new Set(named.map(event => activityNorm(event.title))).size === 1 ? named[0] : null)
  if (!that || that.alarm || named.some(event => event.alarm) || !named.includes(that)) return null
  const times = (alerts && alerts.on !== false && alertTimes(that, alerts, dateContext) || []).filter(time => /^\d/.test(time)), name = titleText(that)
  return says(review, `«${name}» no tiene alarma${times.length ? `: avisa con una notificación, a las ${times.join(' y a las ')}. Si no la quieres, dime «no me avises de ${name}».` : '.'}`)
}
/** «Despiértame a las 8», y ya sonaban otras ese día: se cuentan, para que no despierten de sorpresa. */
const alsoSounds = ([one, ...more]) => more.length ? `También suenan las alarmas de las ${[one, ...more].slice(0, -1).map(event => clock24(startMinutes(event))).join(', las ')} y las ${clock24(startMinutes(more.at(-1)))}.` : `También ${one.alarm ? 'suena' : 'tienes'} «${titleText(one)}» a las ${clock24(startMinutes(one))}.`
/** «Quita la alarma», y mañana hay dos: no se elige por la persona. */
function whichAlarm(review) {
  const { userMessage, payload, events = [], dateContext } = review, [action] = isNovaWirePlan(payload) ? payload.actions : []
  if (review.settled || typeof userMessage !== 'string' || review.pendingProposal || review.pendingReview || !action || payload.actions.length > 1 || !refersToWaking(userMessage) || meansEveryAlarm(userMessage)) return null
  const target = events.find(event => event?.id === action.targetEventId), adds = /^create_/.test(action.type)
  if (adds ? !onlySounds(action.title) || !changesAlarm(userMessage) || !/\b(?:alarma|despertador)\b/.test(norm(userMessage)) : !/^(?:edit|delete)_event$/.test(action.type) || !target || !onlySounds(target.title)) return null
  const wakes = wakesOn(events, userMessage, dateContext).map(id => events.find(event => event.id === id)).sort((one, other) => startMinutes(one) - startMinutes(other))
  if (wakes.length < 2 || !adds && !wakes.includes(target) || namedByHour(adds ? { ...action, type: 'edit_event', targetEventId: wakes[0].id } : action, userMessage, events) || /\b(?:primer|segund|tercer|ultim)[ao]\b/.test(norm(userMessage))) return null
  const times = wakes.map(event => `a las ${clockIn24(event.time)}`), day = dayWords(wakes[0].date, dateContext)
  return says(review, `${day[0].toUpperCase()}${day.slice(1)} tienes alarmas ${times.slice(0, -1).join(', ')} y ${times.at(-1)}. ¿Cuál ${action.type === 'delete_event' ? 'quito' : 'cambio'}?`)
}
/** Solo una frase, sin guardar nada. */
const says = ({ requestId, reqId }, reply) => ({ reply, actions: [], proposed_actions: [], confidence: 1, mode: 'chat_only', shouldAskUser: false, requestId: requestId || reqId || null, smart_actions_blocked: false, smart_actions_message: null, follow_up_question: null, execution_pending: false, validation: { ok: true, issues: [] }, _dropped: [] })
/** Una parte del mensaje, revisada por su lado; `null`, si así no se entiende. */
const partOf = (review, more) => { const out = validateNovaPlan({ ...review, settled: true, ...more }); return out.validation.ok && (out.actions.length || out.proposed_actions.length) ? out : null }
/** Lo que trajo la IA para esa parte: su cita puede ser el mensaje entero. */
const quoting = (actions, text) => actions.map(action => norm(text).includes(norm(action.sourceText || '\n')) ? action : { ...action, sourceText: text })
/** «Avísame cuando tenga que salir, me demoro media hora»: a esa hora, y no cuando ya empieza. Si no dijo cuánto se demora, se le pregunta. */
function leavesOnTime(review) {
  const { userMessage, payload, history = [], dateContext } = review, last = history?.at?.(-1)
  if (review.settled || typeof userMessage !== 'string' || isPhoto(userMessage) || !isNovaWirePlan(payload)) return null
  // Con una propuesta en pantalla, va con ella: todo junto, y se confirma ahí.
  const isOpen = !!(review.pendingProposal || review.pendingReview), items = agendaOf(review), plan = actions => ({ ...payload, mode: 'chat_with_action', needsClarification: false, clarificationQuestion: null, userConfirmationText: '', actions })
  const late = ({ item }) => `Para llegar a «${titleText(item)}» a las ${clockIn24(item.time)} ya tendrías que salir.`, noted = (out, { note }) => out && note ? { ...out, follow_up_question: [out.follow_up_question, note].filter(Boolean).join(' ') } : out
  const answered = last?.role === 'assistant' && openQuestion(last.content) ? leaveAnswered({ message: withoutCourtesy(userMessage), asked: last.content, request: history[answeredTo(history)]?.content, actions: payload.actions, items, context: dateContext }) : null
  if (answered) return answered.isGone ? says(review, late(answered)) : noted(partOf(review, { userMessage: answered.message, history: [], payload: plan([answered.action]) }), answered)
  const changed = isOpen ? null : leaveChanged({ message: userMessage, history, items, context: dateContext })
  if (changed) return changed.isGone ? says(review, late(changed)) : noted(partOf(review, { userMessage: changed.message, history: [], payload: plan([changed.action]) }), changed)
  const read = leaveAsked({ message: userMessage, actions: payload.actions, history, items, context: dateContext })
  if (!read || payload.needsClarification && read.minutes === null) return null
  // «Avísame cuándo salir al terminal», y la hora ya se había hablado: vale la que eligió la IA.
  const usual = read.minutes === null && payload.actions.length ? partOf(review, {}) : null
  if (usual && [...usual.actions, ...usual.proposed_actions].some(action => action.type === 'add_event' && /^(?:salir|partir|irse|ir)\b/.test(norm(action.event.title)))) return usual
  const { message, actions } = read.rest
  if (isOpen && !read.isGone && read.minutes !== null) return noted(partOf(review, { userMessage: [actions.length ? message : '', read.message].filter(Boolean).join(', y '), payload: plan([...quoting(actions, message), read.action]) }), read)
  const rest = actions.length ? partOf(review, { userMessage: message || userMessage, payload: plan(quoting(actions, message || userMessage)) }) : null
  if (actions.length && !rest) {
    // «Anota tomar agua todos los días y avísame cuando tenga que salir…»: del agua falta la hora, y la salida ya se sabe.
    const asks = read.minutes === null || read.isGone ? null : validateNovaPlan({ ...review, settled: true, userMessage: message || userMessage, payload: plan(quoting(actions, message || userMessage)) }), alone = openQuestion(asks?.reply) && !/^No me qued/.test(asks.reply) ? partOf(review, { userMessage: read.message, history: [], payload: plan([read.action]) }) : null
    // Al lado de lo que sí quedó, se dice de qué es la pregunta.
    const [other] = actions, about = other?.title && actions.length === 1 && !asks?.reply?.includes('«') ? titleText(other) : ''
    return alone && { ...noted(alone, read), follow_up_question: !about ? asks.reply : / te lo recuerdo /.test(asks.reply) ? asks.reply.replace(' te lo recuerdo ', ` te recuerdo «${about}» `) : `Para «${about}»: ${asks.reply.replace(/^¿\p{L}/u, start => start.toLowerCase())}` }
  }
  const told = read.minutes === null ? LEAVE_QUESTION(titleText(read.item)) : read.isGone ? late(read) : null
  if (told) return rest ? { ...rest, follow_up_question: [rest.follow_up_question, told].filter(Boolean).join(' ') } : says(review, told)
  const own = partOf(review, { userMessage: read.message, history: [], payload: plan([read.action]) })
  // Pedido dos veces: ya está, y se dice.
  if (!own && read.isThere && !rest) { const out = validateNovaPlan({ ...review, settled: true, userMessage: read.message, history: [], payload: plan([read.action]) }); if (out.validation.ok && out.reply) return out }
  return !own ? null : noted(rest ? joinBoth([rest, own], review) : own, read)
}
/** Cada pedido, citado con su trozo del mensaje. */
const eachPart = (actions, message, { events = [], tasks = [], dateContext }) => ownParts(actions, message, { today: dateContext?.todayISO, others: [...events.filter(event => event?.id && !event.done && !event.completed && !event.cancelled).map(event => event.title), ...tasks.filter(task => task?.id && !task.done).map(task => task.label)], namesDay: (text, date) => namesDay(text, date, dateContext), moves: text => shiftMinutes(text) !== null || relativeOffsets(text).length > 0,
  dateOf: action => events.find(event => event?.id === action?.targetEventId)?.date || tasks.find(task => task?.id === action?.targetTaskId)?.date || null,
  nameOf: action => events.find(event => event?.id === action?.targetEventId)?.title || tasks.find(task => task?.id === action?.targetTaskId)?.label || action?.title || '' })
/** «Mueve el yoga a las 8 y en el aviso recuérdame llevar agua»: lo del aviso se lee aparte, y lo demás como siempre. */
function notesAndMore(review) {
  const { userMessage, payload, events = [] } = review
  if (review.settled || typeof userMessage !== 'string' || isPhoto(userMessage) || review.pendingProposal || review.pendingReview || !review.build || !isNovaWirePlan(payload)) return null
  const parts = partsOf(userMessage), none = { ...payload, mode: 'chat_only', needsClarification: false, clarificationQuestion: null, userConfirmationText: '', actions: [] }
  if (parts.length < 2 || parts.length > 4 || !parts.some(part => /\baviso\b|\bno\b|\b(?:quit|sac|borr|elimin|olvid)/.test(norm(part.text)))) return null
  for (const part of parts) {
    const own = notesNotice({ ...review, userMessage: part.text, payload: none, whole: userMessage }), [change] = own?.actions || []
    if (!change) continue
    const message = [userMessage.slice(0, part.from), userMessage.slice(part.to)].map(text => text.replace(/^[\s,.;]+(?:y |e )?|[\s,.;]+(?:y|e)?[\s,.;]*$/giu, '').trim()).filter(Boolean).join(', '), mine = stems(part.text), target = events.find(event => event.id === change.id)
    // Lo que la IA trajo para eso ya está hecho: el cambio vacío y el recordatorio con ese nombre.
    const rest = payload.actions.filter(action => action.targetEventId === change.id && action.type === 'edit_event' ? action.dateISO || action.time || action.durationMinutes || activityNorm(action.title || '') !== activityNorm(target?.title || '') : !(/^create_/.test(action.type) && stems(action.title || '').length > 0 && stems(action.title).every(stem => mine.includes(stem))))
    const more = rest.length ? partOf(review, { userMessage: message, payload: { ...payload, needsClarification: false, clarificationQuestion: null, userConfirmationText: '', actions: quoting(rest, message) } }) : null
    if (rest.length && !more) return null
    if (!more) return own
    const same = [...more.actions, ...more.proposed_actions].find(action => action.type === 'edit_event' && action.id === change.id)
    if (!same) return joinBoth([more, own], review)
    // La misma actividad: un solo cambio, con el aviso a su hora nueva.
    if (same.updates.reminderOffsets || !!same.scope !== !!change.scope) return null
    const moved = same.updates.time ? notesNotice({ ...review, userMessage: part.text, payload: none, whole: userMessage, time: same.updates.time }) || own : own, both = action => action === same ? { ...action, updates: { ...action.updates, ...change.updates } } : action
    return { ...more, actions: more.actions.map(both), proposed_actions: more.proposed_actions.map(both), follow_up_question: [more.follow_up_question, moved.follow_up_question].filter(Boolean).join(' ') }
  }
  return null
}
/** «En el aviso del yoga recuérdame llevar agua», «ya no hace falta la toalla»: el aviso queda igual, y cambia lo que dice. `whole`: es una parte de ese mensaje. */
function notesNotice(review) {
  const { userMessage, payload, events = [], tasks = [], history = [], alerts = null, build = null, dateContext } = review, said = norm(userMessage)
  if (review.settled || typeof userMessage !== 'string' || isPhoto(userMessage) || review.pendingProposal || review.pendingReview || !build || !alerts || !dateContext?.todayISO || !isNovaWirePlan(payload) || payload.actions.length > 1) return null
  const now = clockMinutes(dateContext.currentTime24) ?? 0, live = events.filter(event => event?.id && !event.done && !event.completed && !event.cancelled && (event.date > dateContext.todayISO || event.date === dateContext.todayISO && startMinutes(event) > now)).sort((one, other) => one.date.localeCompare(other.date) || startMinutes(one) - startMinutes(other))
  // Lo que se repite cambia entero, salvo que diga un solo día. «Los martes no» y «hasta marzo» los lee la regla de lo que se repite.
  const [action] = payload.actions, weekdaysIn = text => [...new Set(norm(text).match(/\b(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)/g))].sort().join()
  const isPart = event => event.repeats && (/\b(?:menos|excepto|salvo|hasta|desde|a partir)\b/.test(said) || /\b(?:los|cada) (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)/.test(said) && weekdaysIn(said) !== weekdaysIn(event.repeats))
  const done = (event, offsets, notes, told) => isPart(event) ? null : { ...says(review, 'Preparé estos cambios para guardarlos en Focus.'), mode: 'chat_with_action', actions: [{ type: 'edit_event', id: event.id, updates: { reminderOffsets: offsets, reminderNotes: notes }, ...(event.repeats && !namesOneDay(userMessage) ? { scope: 'series' } : {}), actionId: `${review.requestId || review.reqId || 'nova'}:0` }], follow_up_question: told }
  const gone = dropsFromNotice({ message: userMessage, events: live, others: [...live.map(event => event.title), ...tasks.filter(task => !task.done).map(task => task.label)], alerts, history, build })
  if (gone) return done(gone.event, gone.offsets, gone.notes, gone.told)
  if (action && !/^(?:edit_event|create_reminder|create_event|create_task)$/.test(action.type) || action?.type === 'edit_event' && (action.alert === 'none' || action.alert === 'alarm')) return null
  // «En el aviso del yoga del jueves…», y hay varios: el de ese día.
  const days = daysNamed(userMessage, history, dateContext.todayISO), ofDay = list => days.length && list.some(event => days.includes(event.date)) ? list.filter(event => days.includes(event.date)) : list
  const chosen = live.find(event => event.id === action?.targetEventId), namedIn = text => ofDay(live.filter(event => saysName(event.title, text) > 0)), here = namedIn(userMessage), named = here.length || !review.whole ? here : namedIn(review.whole), turn = norm(lastSaid(history))
  // «El aviso de la clase» es el de «Clase de inglés», aunque se venga hablando del yoga.
  const owner = stems(noticeOf(userMessage)), owners = owner.length ? ofDay(live.filter(event => owner.every(stem => stems(event.title).includes(stem)))) : null
  const target = owners ? owners.includes(chosen) ? chosen : new Set(owners.map(event => activityNorm(event.title))).size === 1 ? owners[0] : null : chosen && (!named.length || named.includes(chosen)) ? chosen : new Set(named.map(event => activityNorm(event.title))).size === 1 ? named[0] : named.length ? null : live.find(event => turn.includes(`«${norm(event.title)}»`)) || null
  // Lo que contestó la IA dice cómo lo entendió: si pregunta, no se adivina; si promete recordarlo, se cumple.
  const answer = action ? '' : String(payload.userConfirmationText || payload.clarificationQuestion || ''), isDoubt = !action && (payload.needsClarification || payload.mode === 'clarification' || /[?¿]/.test(answer)), promises = !action && !isDoubt && /\b(?:te l[oa]s? (?:recuerdo|recordare|anoto|agrego|sumo|digo)|(?:l[oa]s? )?(?:agrego|sumo|anoto))\b/.test(norm(answer))
  const read1 = target && !(days.length && !days.includes(target.date)) && addsToNotice({ message: userMessage, target, alerts, history, build, context: dateContext, time: review.time, title: /^create_/.test(action?.type || '') ? action.title : '' })
  // «A la hora del yoga recuérdame…», «cuando salga al dentista…», y la IA lo dejó sin hora: así no suena nunca.
  const isMade1 = /^create_/.test(action?.type || ''), added = read1 && (read1.isStart || read1.isTrip) && isMade1 && !action.time ? { ...read1, isHere: true } : read1
  // «Cuando salga al dentista recuérdame llevar…», y la IA le puso una hora antes de ese aviso: ahí alcanza a tomarlo.
  if (added && added.isTrip && !added.isEvery && isMade1 && action.time && (!action.dateISO || action.dateISO === target.date) && clockMinutes(action.time) < startMinutes(target) - Math.max(...added.offsets)) return null
  // Lo que la IA anotó aparte con su nombre ya está bien, salvo que pida que lo diga ese aviso. Si no trajo nada, vale solo si no hay duda.
  if (!added || review.whole && (!added.isHere || added.isThing) || added.isThing && (!action ? isDoubt : action.type !== 'edit_event' && !/^\S+(?:ar|er|ir)(?:me|l[oa]s?)? /i.test(action.title || ''))) return null
  if ((!action ? !added.isAlone && !promises || isDoubt && !added.isHere : action.type !== 'edit_event' && (!added.isHere || !stems(String(action.title || '').replace(/^\S+(?:ar|er|ir)(?:me|l[oa]s?)? /i, '')).every(stem => stems(`${added.note} ${target.title}`).includes(stem))))) return null
  if (action?.type === 'edit_event' && (action.dateISO && action.dateISO !== target.date || action.time && clockMinutes(action.time) !== startMinutes(target) || action.durationMinutes || action.done !== null && action.done !== undefined)) return null
  // «Recuérdame confirmar el dentista» es otra cosa, y tiene su hora: 10 minutos antes no sirve.
  if (added.isElse && !(added.isAgain && action)) return action && action.type !== 'edit_event' && (action.time || !added.isTrip) ? null : says(review, `¿A qué hora te recuerdo «${added.note}»?`)
  return done(target, added.offsets, added.notes, added.told)
}
/**
 * «Recuérdame el yoga», «no me dejes olvidar lo del pan», y ya está guardado: se dice a qué hora suena, o se pregunta si no tiene. Con el cambio vacío
 * que a veces trae la IA se contestaba «no me quedó claro», y un «claro, te lo recuerdo» quedaba así aunque nada fuera a sonar.
 */
function remindsSaved(review) {
  const { userMessage, payload, events = [], tasks = [], history = [], alerts = null, dateContext } = review
  if (review.settled || typeof userMessage !== 'string' || isPhoto(userMessage) || review.pendingProposal || review.pendingReview || !alerts || !dateContext?.todayISO || !isNovaWirePlan(payload) || payload.actions.length > 1) return null
  const ahead = events.filter(event => alive1(event) && event.date && startMinutes(event) !== null && isAhead(event, dateContext)).sort((one, other) => one.date.localeCompare(other.date) || startMinutes(one) - startMinutes(other))
  const { items: found, lead, isAt, isBefore, isStart } = savedReminded({ message: userMessage, events: ahead, tasks: tasks.filter(task => task?.id && !task.done), history, today: dateContext.todayISO, chosen: payload.actions[0]?.targetEventId }), [action] = payload.actions
  if (!found.length || found.some(item => item.alarm || alerts.outside.includes(item.id))) return null
  // Vale si la IA no trajo nada que cambie eso: el cambio vacío, o solo una promesa o la pregunta de cuándo.
  const target = action && found.find(item => item.id === (action.targetEventId || action.targetTaskId)), answer = String(payload.userConfirmationText || payload.clarificationQuestion || ''), plain = norm(answer)
  const isSame = target && /^edit_(?:event|task)$/.test(action.type) && !action.place && !action.subtitle?.trim() && !action.alert && !action.priority && !action.someDay && action.reminderOffsetMinutes == null && !(action.durationMinutes > 0) && (!action.title?.trim() || norm(action.title) === norm(target.title || target.label)) && (!action.dateISO || action.dateISO === target.date) && (!action.time || clockMinutes(action.time) === startMinutes(target))
  if (action ? !isSame : clockMentions(answer).length || answer && !promises.test(plain) && !alerts1.test(plain) && !claimsDone(answer) && !/\b(?:cuando|a que hora|cuanto antes|con cuant[oa])\b[^.]*[?]/.test(plain)) return null
  // «Recuérdame el yoga una hora antes»: el aviso que olvidó la IA.
  if (lead != null || isAt) return partOf(review, { payload: { ...payload, mode: 'chat_with_action', needsClarification: false, clarificationQuestion: null, userConfirmationText: '', actions: [{ ...BLANK, type: 'edit_event', title: '', targetEventId: found[0].id, reminderOffsetMinutes: lead ?? null, sourceText: userMessage.slice(0, 300) }] } })
  const timesOf = item => item.title ? alertTimes(item, alerts, dateContext) || [] : taskTimes(item, { events, alerts, context: dateContext }), quiet = alerts.on === false ? [] : found.filter(item => item.title && !timesOf(item).length)
  if (isBefore && found.some(item => item.title && offsetsNow(item, alerts).every(offset => !offset)) || isStart && found.some(item => !item.title || !offsetsNow(item, alerts).includes(0))) return null
  // Una tarea atrasada, o que ya no alcanza a avisar, tampoco suena: se pregunta la hora.
  const open = found.filter(item => !item.title && (!item.time || alerts.on !== false && !timesOf(item).length)), name = item => `«${titleText(item)}»`, told = found.filter(item => !quiet.includes(item) && !open.includes(item)).map(item => {
    const times = alerts.on === false ? [] : timesOf(item).filter(time => /^\d+:/.test(time)), start = clock24(startMinutes(item))
    return `${name(item)} ya está ${item.title ? 'en tu agenda' : 'entre tus tareas'}${savedMoment(item, dateContext)}.${times.length ? times.length === 1 && times[0] === start ? ' Te aviso a esa hora.' : ` Te aviso a las ${times.join(' y a las ')}.` : ''}`
  })
  const off = alerts.on === false ? alerts.denied ? 'Tus avisos están apagados: se permiten en Ajustes del iPhone › Notificaciones › Focus.' : 'Tus avisos están apagados: se encienden en Ajustes › «Avisos» › «Avisarme de lo que tengo».' : ''
  const text = [...told, off || (open.length ? `¿A qué hora te recuerdo ${open.map(name).join(' y ')}?` : '')].filter(Boolean).join(' ')
  if (!quiet.length) return says(review, text)
  // No tenía aviso, y lo pide: se le ponen los de siempre que alcancen a sonar.
  const now = clockMinutes(dateContext.currentTime24) ?? 0, offsets = event => { const usual = alerts.standard.filter(offset => event.date > dateContext.todayISO || startMinutes(event) - offset > now); return usual.length ? usual : [0] }
  return { ...says(review, 'Preparé estos cambios para guardarlos en Focus.'), mode: 'chat_with_action', actions: quiet.map((event, index) => ({ type: 'edit_event', id: event.id, updates: { reminderOffsets: offsets(event) }, ...(event.repeats && !namesOneDay(userMessage) ? { scope: 'series' } : {}), actionId: `${review.requestId || review.reqId || 'nova'}:${index}` })), follow_up_question: text || null }
}
/** Le pide a Focus que avise: «recuérdame», «avísame», «un aviso». «Avisarle al conserje» y «si me acuerdo» son otra cosa. */
const wantsNotice = text => /\b(?:recuerd|avis|acuerd|notific|alert|despiert)[ae]n?(?:me|nos)(?:l[oa]s?)?\b|\b(?:record|avis|notific|alert|despert)ar(?:me|nos)(?:l[oa]s?)?\b|\b(?:me|nos) (?:l[oa]s? )?(?:(?:recuerd|avis|acuerd|notifi(?:c|qu)|alert)(?:as?|u?es?)|(?:record|avis|acord|notific|alert)(?:ai|aras?|arias?))\b|\b(?:me|nos) (?:l[oa]s? )?(?:puedes|podrias|vas a|tienes que) (?:record|avis|notific|alert)ar\b|\bacuerdate\b|(?<!\b(?:les?|te|me|nos|yo|ya) )\baviso\b|\b(?:recordatorio|alarma|alerta|notificacion)\b/.test(norm(text))
const RETIMES = /\b(?:dej[ae]\w*|pas[ae]\w*|muev\w*|cambi\w*|corr[ae]\w*|reagend\w*|posterg\w*|aplaz\w*|adelant\w*|atras\w*)\b|\bpon(?:la|lo|las|los|\s+(?:la|las|el|los|lo|esa|ese|eso))\b/
/**
 * «Recuérdame comprar pan a las 6», y «Comprar pan» ya está entre las tareas. La IA a veces le ponía esa hora a la tarea, que suena media hora
 * antes, y sin el día se preguntaba «¿Para qué día quieres dejar esa tarea?». Es un aviso a esa hora: la app lo une con su tarea.
 */
function remindsTasks(review) {
  const { userMessage, payload, history = [], events = [], tasks = [], dateContext } = review, last = history?.at?.(-1)
  if (review.settled || typeof userMessage !== 'string' || isPhoto(userMessage) || !isNovaWirePlan(payload) || payload.needsClarification || !dateContext?.todayISO) return null
  const said = norm(userMessage), asked = last?.role === 'assistant' && openQuestion(last.content) && /\bte (?:l[oa]s? )?(?:recuerd|avis)/.test(norm(last.content))
  if (!asked && !wantsNotice(userMessage) || REFUSED.test(said)) return null
  // «Déjala para hoy a las 6 y recuérdame» le pone hora a la tarea; «postérgala y recuérdame el viernes a las 9», al aviso.
  const moves = text => { const timed1 = norm(text.split(/[,;]\s|\s(?:y|e|pero)\s/i).find(part => clockMentions(part).length || relativeSchedules(part, dateContext).length) || text); return RETIMES.test(timed1) && !/\b(?:avis|recuerd|alarm|recordator|alert|notific)/.test(timed1) }
  const { todayISO, tomorrow, currentTime24 } = dateContext, soon = relativeSchedules(userMessage, dateContext), now = clockMinutes(currentTime24)
  const about = action => { if (action.type === 'create_task' && action.time && action.title) return { label: action.title }; const task = action.type === 'edit_task' && !action.priority && !action.someDay && tasks.find(item => item?.id === action.targetTaskId); return task && !task.done ? task : null }
  const dayOf = (task, time) => soon.find(item => item.time === time)?.dateISO || (validCivilDate(task.date) && (task.date > todayISO || task.date === todayISO && clockMinutes(time) > now) ? task.date : clockMinutes(time) > now ? todayISO : tomorrow)
  const isSet = (task, action) => !!task.time && task.date === (action.dateISO || task.date) && clockMinutes(task.time) === clockMinutes(action.time || task.time)
  // Con varios pedidos, el aviso es de lo que lo pide: «recuérdame lo del pan a las 6 y lo del informe a las 7», y no «… y el dentista pásalo a las 5».
  const each = payload.actions.length > 1 ? eachPart(payload.actions, userMessage, { events, tasks, dateContext }) : payload.actions, news = []
  for (const [index, action] of payload.actions.entries()) news.push((() => {
    const task = about(action), time = action.time?.padStart(5, '0'), own = payload.actions.length > 1 ? String(each[index]?.sourceText || '') : userMessage, follows = index > 0 && news[index - 1] !== payload.actions[index - 1] && !/\b(?:agend|anot|apunt|pon|dej|pas[ae]|mov|muev|cambi|cancel|borr|elimin|sac[ao]|marc|complet|teng|tien|hay\b|voy\b|vamos\b)/.test(norm(own))
    if (!task || !time || moves(own) || isSet(task, action) || payload.actions.length > 1 && !asked && !wantsNotice(own) && !follows) return action
    // «¿A qué hora quieres que te avise?» → «el informe a las 5»: es otro pedido, y no la respuesta.
    if (!wantsNotice(userMessage) && !norm(last.content).includes(norm(task.label)) && groundedTitle(task.label, userMessage, [])) return action
    return { ...action, type: 'create_reminder', title: String(task.label).slice(0, 120), dateISO: action.dateISO || dayOf(task, time), time, durationMinutes: 0, targetTaskId: null, alert: action.alert || (wantsAlarm(own, task.label) ? 'alarm' : null) }
  })())
  const changed = news.filter((action, index) => action !== payload.actions[index])
  // La IA trajo las dos cosas, «Pagar la luz» y la tarea «Pagar la cuenta de la luz»: es un solo aviso, con el nombre de su tarea.
  const wordsOf = text => activityNorm(text || '').match(/[a-z0-9]{3,}/g) || []
  const same = (one, other) => /^create_(?:event|reminder)$/.test(one.type) && one.dateISO === other.dateISO && !!one.time && clockMinutes(one.time) === clockMinutes(other.time) && wordsOf(one.title).length > 0 && wordsOf(one.title).every(word => wordsOf(other.title).includes(word))
  // Era para antes, y ahora es para el viernes: la tarea también se corre, o quedaría atrasada.
  const late = action => { const task = about(payload.actions[news.indexOf(action)] || {}); return changed.includes(action) && validCivilDate(task?.date) && task.date < action.dateISO ? [{ ...payload.actions[news.indexOf(action)], title: '', dateISO: action.dateISO, time: null }] : [] }
  const list = news.filter(action => changed.includes(action) || !changed.some(other => same(action, other))).flatMap(action => [...late(action), action]), out = changed.length ? partOf(review, { payload: { ...payload, actions: list } }) : null
  if (out && (out.actions.length || review.pendingProposal || review.pendingReview)) return out
  // «Recuérdame comprar pan», sin decir cuándo: se pregunta la hora, con su nombre.
  const [only] = payload.actions, task = payload.actions.length === 1 ? about(only) : null
  if (!task?.id || task.time || isSet(task, only) || clockMentions(userMessage).length || soon.length) return null
  const usual = partOf(review, {}), question = `¿A qué hora te recuerdo «${titleText(task)}»?`
  // «Recuérdame mandar el informe el viernes»: el día queda, y sin hora no sonaría nada. «Recuérdame que el pan sea integral» no pide un aviso.
  return !usual?.actions.length ? says(review, question) : usual.actions.some(action => action.updates?.time) || !only.dateISO || !wantsNotice(userMessage) || usual.follow_up_question || /\b(?:recuerd|acuerd)\w* (?:de )?que\b/.test(said) ? usual : { ...usual, follow_up_question: question }
}
// «Taller», «bar», «alquiler» terminan como un verbo y no lo son.
const NOUNS = /^(?:taller|bar|lugar|hogar|alquiler|mujer|placer|militar|familiar|escolar|solar|popular|celular|altar|collar|mar|par|ajedrez|parque)\b/
const isChore = title => /^(?:ir|[a-z]+(?:ar|er|ir))(?:me|se|nos|l[oae]s?)?\b/.test(norm(title)) && !NOUNS.test(norm(title))
const PART_OF_DAY = /\b(?:(?:bien |muy )?tempran[oi]t?o?|(?:en|por|a) la (?:manana|tarde|noche)|al mediodia|despues de (?:almuerzo|almorzar|comer|la pega|clases?)|antes de (?:almuerzo|almorzar|acostarme|dormir))\b/
/** «Ir al dentista», «salir con Ana», «visitar a la abuela»: eso tiene su hora, y se pregunta. */
const MEETS = /\b(?:con [a-z]|dentist|doctor|medic|control|cita|clases?\b|reunion|terapi|psicolog|kine|peluquer|examen|prueba|entrevista|matrimonio|boda|cumple|fiesta|concierto|cine\b|teatro|partido|vuelo|avion|aeropuerto|restaurant|almorzar|cenar|desayunar|juntar|reunir|visitar|viajar|ver a|turno|trabajar|asistir)/
/** «Mueve», «cambió», «se corrió»: cambia de hora. «Deja», «pasa» y «pon» solo si nombran el que ya está: «deja anotado yoga» es otro. */
const SHIFTS = /\b(?:muev\w*|mover\w*|movi\w*|cambi\w*|reagend\w*|posterg\w*|aplaz\w*|adelant\w*|atras\w*|corr(?:e|elo|ela|io|ieron|ido|ida))\b/, LEAVES = /\b(?:dej\w*|pas(?!ad[oa])\w*|pon\w*)\b(?! (?:anotad|agendad|programad|puest|guardad))/
const OFTEN = /\b(?:tod[oa]s (?:l[oa]s)|cada|diari\w*|siempre|(?:los|las) (?:lunes|martes|miercoles|jueves|viernes|sabados|domingos))\b/
/** Entre «el» y el nombre no va un día ni una hora: «el jueves dentista» es otro. */
const ITS = '(?:el|la|los|las|mis?|del|al) (?:(?!(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|proxim[oa]|dia|manana|tarde|noche|mediodia|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)\\b)[a-z][a-z0-9]* ){0,3}?'
const keyWord = title => (activityNorm(title).match(/[a-z0-9]{4,}/g) || []).filter(item => !isChore(item) || activityNorm(title) === item).at(-1)
/** «Agenda», «anota», «otro»: pide uno más, aunque nombre algo que ya está. */
const CREATES = /\b(?:anot|agend|agreg|program|crea|anad|nuev[oa]|otr[oa])/
/** «Mueve el yoga», «cambia la hora del yoga», «el yoga se corrió»: cambia eso. «Cambié de opinión, pon yoga mañana» no mueve nada. */
const movesOf = (own, title) => {
  const word = keyWord(title)?.slice(0, 6), said = activityNorm(own), rest = said.replace(activityNorm(title), ' ')
  if (!word || CREATES.test(rest)) return false
  return (SHIFTS.test(rest) || LEAVES.test(rest)) && new RegExp(`\\b${ITS}${word}`).test(said) || new RegExp(`${SHIFTS.source}(?: (?:la hora|el horario|el dia))?(?: (?:de|del|a|al))? ${word}`).test(said)
}
/** «El yoga es a las 8», «lo del informe para el viernes»: habla de lo que ya está, y no de otro. */
const tellsOf = (own, title) => { const word = keyWord(title); return !!word && !CREATES.test(activityNorm(own).replace(activityNorm(title), ' ')) && new RegExp(`\\b${ITS}${word.slice(0, 6)}[a-z0-9]*\\b.{0,40}\\b(?:es|son|sera|seria|va a ser|queda|quedo|empieza|comienza|parte|dura|para|pa|mejor|ahora)\\b`).test(activityNorm(own)) }
/**
 * La IA a veces elige otra cosa: crea un segundo «Yoga» al pedir moverlo, repite la tarea que solo cambia de día, pregunta a qué hora hay que
 * comprar leche o borra lo que la persona ya hizo. Se prueba con lo que de verdad se dijo, y vale solo si así se entiende sin preguntar.
 */
function fitsBetter(review) {
  const { userMessage, payload, events = [], tasks = [], history = [], dateContext } = review, heard = history.slice(-4).map(item => item?.content || '').join('\n')
  if (review.settled || typeof userMessage !== 'string' || isPhoto(userMessage) || review.pendingProposal || review.pendingReview || !isNovaWirePlan(payload) || payload.needsClarification || !dateContext?.todayISO || asksPlan(userMessage) || planningIntent(userMessage)) return null
  /** Si como vino ya se entiende sin preguntar, la hora la dijo la persona: «entre nueve y diez paso a la notaría». */
  let came = null
  const isFine = () => came ??= (out => !!out && out.actions.length === payload.actions.length && !out.proposed_actions.length)(partOf(review))
  // «A las 7», «7», «mañana»: contesta lo que se le preguntó, y no pide nada nuevo.
  if (openQuestion(history.at(-1)?.content) && norm(userMessage).split(/\s+/).length < 5) return null
  const each = payload.actions.length > 1 ? eachPart(payload.actions, userMessage, { events, tasks, dateContext }) : payload.actions, live = events.filter(event => event?.id && !event.done && !event.completed && !event.cancelled && event.date >= dateContext.todayISO)
  const news = payload.actions.map((action, index) => {
    const text = payload.actions.length > 1 ? String(each[index]?.sourceText || '') : userMessage, own = norm(text), title = activityNorm(action.title || ''), more = oneMore.test(own) || moreOfIt.test(own), moves = !!title && movesOf(own, action.title)
    if (/^create_(?:event|reminder)$/.test(action.type) && title && !more && !OFTEN.test(own) && !wantsNotice(text)) {
      // «Mueve el yoga a las 8», «la reunión con Ana es en la oficina», y la IA lo creaba de nuevo.
      const alike = live.filter(event => activityNorm(event.title) === title).sort((one, other) => one.date < other.date ? -1 : 1), that = alike.find(event => event.date === action.dateISO) || alike.find(event => namesDay(text, event.date, dateContext)) || alike[0]
      const at = that ? startMinutes(that) : null, isSame = !!that && that.date === action.dateISO && (!action.time || at === clockMinutes(action.time))
      if (that && !payload.actions.some(other => other.type === 'delete_event' && other.targetEventId === that.id) && (isSame && (!!action.place || action.durationMinutes > 0 && /\b(?:alarg|acort|exten|extien|estir)\w*/.test(own)) || moves || (!action.dateISO || action.dateISO === that.date) && tellsOf(own, that.title))) return { ...action, type: 'edit_event', targetEventId: that.id, title: '', dateISO: action.dateISO && action.dateISO !== that.date ? action.dateISO : null, time: action.time && clockMinutes(action.time) !== at ? action.time : null }
    }
    if (/^create_task$/.test(action.type) && title && !more && !action.time && action.dateISO) {
      // «El informe es para mañana», y esa tarea estaba para el jueves: es la misma, con otro día.
      const alike = tasks.filter(task => task?.id && !task.done && activityNorm(task.label) === title)
      if (alike.length === 1 && alike[0].date && alike[0].date !== action.dateISO && (moves || tellsOf(own, alike[0].label))) return { ...action, type: 'edit_task', targetTaskId: alike[0].id, title: '' }
    }
    const says = clockMentions(text).length > 0 || clockRanges(text).length > 0 || relativeSchedules(text, dateContext).length > 0
    // «Tengo que comprar leche» no tiene hora, y no pidió que le avisen: es una tarea.
    if ((/^create_(?:event|reminder)$/.test(action.type) || action.type === 'create_task' && action.time) && isChore(action.title) && !onlyRings(action.title) && saysName(action.title, text) > 0 && !(action.time && events.some(event => event?.id && event.date === action.dateISO && saysName(event.title, text) > 0)) && !(action.time && saysClock(heard, action.time)) && !says && !wantsNotice(text) && !OFTEN.test(own) && !MEETS.test(norm(action.title)) && !/\b(?:agend|program|reserv|bloque|calendari|hora)|\bquiero\b.*\bmas\b|\b(?:mas rat\w*|(?:al|un|en un) rat\w*|luego|mas tarde|enseguida|al tiro|ahora)\b|\b(?:dormir|descansar|acostar)/.test(own) && !(action.time && isFine())) {
      const part = own.match(PART_OF_DAY)?.[0], place = part ? text.normalize('NFC').toLowerCase().slice(own.indexOf(part), own.indexOf(part) + part.length) : ''
      return { ...action, type: 'create_task', title: place && !norm(action.title).includes(part) ? `${action.title} ${place}`.slice(0, 120) : action.title, time: null, durationMinutes: 0, reminderOffsetMinutes: null, alert: null }
    }
    // «Reunión con Fran mañana de 3 a 4»: una tarea perdía las horas.
    const span = action.type === 'create_task' && action.time && !/\b(?:tarea|pendiente|lista|abre|abiert|atiend|horario)/.test(own) ? clockRanges(text).find(range => range.from === clockMinutes(action.time) % 720) : null
    if (span) return { ...action, type: 'create_event', durationMinutes: action.durationMinutes || (span.to - span.from + 720) % 720 }
    // «Ya compré el pan», y la IA lo borraba, o lo dejaba igual: está hecho.
    const task = /^(?:edit|delete)_task$/.test(action.type) ? tasks.find(item => item?.id === action.targetTaskId) : null
    if (task && !task.done && !hasExplicitDeleteIntent(text) && !action.dateISO && !action.time && !action.priority && (!action.title || activityNorm(action.title) === activityNorm(task.label)) && tellsDone(text, task.label) && saysName(task.label, text) > 0) return { ...action, type: 'complete_task', title: '', done: true }
    return action
  })
  if (news.every((action, index) => action === payload.actions[index])) return null
  const out = partOf(review, { payload: { ...payload, actions: news } })
  return out?.actions.length && !out.proposed_actions.length ? out : null
}
const clockIn24 = time => { const at = startMinutes({ time, startTime: time }); return `${String(Math.floor(at / 60)).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}` }
/** «Agenda pilates mañana a las 5 y avísame cuando termine», y no se sabe a qué hora termina: lo demás se guarda, y eso se pregunta. */
function asksItsEnd(review) {
  const { userMessage, payload, history = [], dateContext } = review
  if (review.settled || typeof userMessage !== 'string' || isPhoto(userMessage) || payload?.needsClarification || !isNovaWirePlan(payload)) return null
  const missing = unknownEnd({ message: userMessage, actions: payload.actions, history, items: agendaOf(review), context: dateContext })
  if (!missing) return null
  const question = `¿A qué hora termina «${missing.title}»?`, rest = payload.actions.map((action, index) => index === missing.own ? { ...action, reminderOffsetMinutes: null, alert: null } : action).filter((_, index) => !missing.waiting.includes(index))
  if (!rest.length) return says(review, question)
  const out = validateNovaPlan({ ...review, settled: true, payload: { ...payload, actions: rest } })
  return !out.validation.ok || !out.actions.length && !out.proposed_actions.length ? out : { ...out, follow_up_question: [out.follow_up_question, question].filter(Boolean).join(' ') }
}
/** «A las 12», a «¿A qué hora termina «Dentista»?»: el término y el aviso que lo esperaba, juntos. */
function tellsItsEnd(review) {
  const { userMessage, payload, history = [], dateContext } = review, last = history?.at?.(-1)
  if (review.settled || typeof userMessage !== 'string' || last?.role !== 'assistant' || !openQuestion(last.content) || !isNovaWirePlan(payload)) return null
  // «¿Y a qué hora termina «Dentista»?», después de moverlo: el aviso lo pidió un mensaje antes.
  const from = answeredTo(history), wanted = asksNotice(history[from]?.content) || !last.content.includes('«') ? history[from]?.content : history.slice(0, from).filter(item => item?.role === 'user').slice(-2).findLast(item => asksNotice(item.content))?.content ?? history[from]?.content
  const message = withoutCourtesy(userMessage), items = agendaOf(review), read = text => endAnswered({ message: text, asked: last.content, request: wanted, actions: payload.actions, items, context: dateContext })
  const settle = told => partOf(review, { userMessage: told.message, history: [], payload: { ...payload, mode: 'chat_with_action', needsClarification: false, clarificationQuestion: null, userConfirmationText: '', actions: told.actions } })
  const whole = read(message)
  if (!whole) return null
  if (whole.message) return settle(whole)
  const idOf = action => action?.targetEventId || action?.targetTaskId, { item } = whole
  // «A las 12, y anota comprar leche»: la respuesta, y otro pedido. «A las 12 y media» no se corta.
  const cuts = [...message.matchAll(/\s*[,.;\n]+\s*(?:(?:y|pero|e)\s+)?|\s+(?:y|pero|e)\s+/g)].map(cut => [message.slice(0, cut.index), message.slice(cut.index + cut[0].length)]).filter(([before, after]) => norm(before).length >= 2 && norm(after).length >= 4)
  // «Anota comprar leche, y termina a las 12»: también al revés.
  for (const [answer, after] of [...cuts.reverse(), ...cuts.filter(([before, after]) => /^(?:es|son|sera|termin|acab|dur|salgo|sale)/.test(norm(after)) && !MOVE_IT.test(norm(before))).map(([before, after]) => [after, before])]) {
    const told = read(answer)
    if (!told?.message) continue
    const rest = payload.actions.filter(action => idOf(action) !== item.id && !told.actions.some(own => norm(own.title) === norm(action?.title || '')) && !tellsItEnds(action?.title || '', item)), first = settle(told)
    const second = first && rest.length ? partOf(review, { userMessage: after, history: history.slice(0, from), payload: { ...payload, mode: 'chat_with_action', actions: quoting(rest, after) } }) : null
    // Lo que la IA dejó fuera se le vuelve a pedir después.
    return !first || rest.length && !second ? null : second ? joinBoth([first, second], review) : first
  }
  // «Muévelo a las 10», a esa pregunta: se mueve. El aviso era para cuando termine, y eso sigue sin saberse.
  if (asksNotice(message) || !payload.actions.some(action => idOf(action) === item.id && (action.time || action.dateISO))) return null
  const moved = partOf(review, {}), own = moved && [...moved.actions, ...moved.proposed_actions].find(action => action.type === 'edit_event' && action.id === item.id)
  if (!own || own.updates.endTime && own.updates.time) return moved
  delete own.updates.reminderOffsets
  return { ...moved, follow_up_question: [moved.follow_up_question, `¿Y a qué hora termina «${titleText(item)}»?`].filter(Boolean).join(' ') }
}
const titleText = item => String(item.title || item.label || '').replace(/[«»]/g, '').slice(0, 80)
export const validateNovaPlan = (given = {}) => {
  // «Un temporizador de 30 segundos»: queda de un minuto, y se dice.
  const inWhole = typeof given.userMessage === 'string' && !given.counted ? wholeMinutes(given.userMessage) : ''
  if (inWhole) { const out = validateNovaPlan({ ...given, counted: true }); return out.validation.ok && [...out.actions, ...out.proposed_actions].some(action => action.event) ? { ...out, follow_up_question: [out.follow_up_question, inWhole].filter(Boolean).join(' ') } : out }
  const raw = withAlarm(withTimer(given)), ends = leavesOnTime(raw) || tellsItsEnd(raw) || asksItsEnd(raw) || remindsSaved(raw) || remindsTasks(raw) || notesNotice(raw) || notesAndMore(raw) || hasNoAlarm(raw) || whichAlarm(raw) || fitsBetter(raw)
  if (ends) return ends
  const review = besideOther(raw), { answering, userMessage, payload, events = [], tasks = [], history = [], dateContext } = review
  // Lo aceptado que se entiende solo no mira lo que se pidió antes: de la conversación queda la oferta.
  const asks = answering?.asks || userMessage, plain = quote => typeof quote === 'string' && asks !== userMessage && norm(userMessage).startsWith(norm(quote).slice(0, 12)) && !norm(asks).includes(norm(quote)) ? asks : quote
  // «Mañana hay un hueco a las 16:30. ¿Te agendo una hora para el informe?»: ahí el pedido entero lo dijo Focus.
  const advised = !answering && history.at?.(-1)?.role === 'assistant' && acceptedAdvice(userMessage, history) && acceptedAdvice(userMessage, history.slice(-1)) && standsAlone({ offer: true }, history.at(-1).content, payload?.actions, [...events, ...tasks], dateContext)
  const own = advised ? { ...review, history: history.slice(-1) } : standsAlone(answering, asks, payload?.actions, [...events, ...tasks], dateContext) ? { ...review, history: history.slice(-1), userMessage: asks, payload: { ...payload, actions: payload.actions.map(action => ({ ...action, sourceText: plain(action.sourceText) })) } } : review
  return followsAndMore(own) || besidesAside(own) || adjustsApart(own) || checkedPlan(own)
}
function validatePlan({ payload, userMessage = '', history = [], events = [], doneEvents = [], recalled = [], tasks = [],
  memories = [], known = memories, discussedEventIds = [], pendingProposal = null, pendingReview = null, requestId, reqId, dateContext, strict = true, keepValid = false, inConversation = false, trust = false, cut = false, part = false, building = false, adding = false, knowing = null, modes = false, sessions = false, repeats: forever = false, places = false, late = false, errands = false, tellsAlerts = null, alerts = null, also = null, build = null, saidTomorrow = false, fixesPlan = false, endsAt = null, answering = null, connected = null, picked = null, passedOver = null } = {}) {
  const id = requestId || reqId || null
  userMessage = typeof userMessage === 'string' ? withoutCourtesy(userMessage) : userMessage
  if (Array.isArray(payload?.actions)) payload = { ...payload, actions: payload.actions.map(action => typeof action?.sourceText === 'string' ? { ...action, sourceText: withoutCourtesy(action.sourceText) } : action) }
  // Citó solo el «sí»: vale lo que está aceptando.
  if (answering && Array.isArray(payload?.actions)) payload = { ...payload, actions: payload.actions.map(action => typeof action?.sourceText === 'string' && (bareYes(action.sourceText) || norm(answering.said).includes(norm(action.sourceText)) && !norm(userMessage).includes(norm(action.sourceText))) ? { ...action, sourceText: String(userMessage).slice(0, 300) } : action) }
  const activeText = changesSubject(userMessage, history, payload?.actions, [...events, ...tasks], dateContext) ? String(userMessage) : activeIntentText(userMessage, history)
  // En otra línea del mismo mensaje dice otra cosa. «Avísame más ratito» y, al mensaje siguiente, «a las 9 y media» sí es una sola.
  const apartLines = `${activeText.slice(0, activeText.length - String(userMessage).length)}${String(userMessage).replace(/\s*\n\s*/g, '. ')}`
  // Citó la frase entera para dos cosas: a cada una, su trozo.
  if (Array.isArray(payload?.actions)) payload = { ...payload, actions: eachPart(payload.actions, userMessage, { events, tasks, dateContext }) }
  const issues = []
  const doubts = new Set()
  let revised = false
  const reject = code => { issues.push(code) }
  // El texto de una foto no trae «agenda» ni «tengo que», y todo se revisa en pantalla: esas dudas no aplican.
  if (isPhoto(userMessage)) trust = true
  // Con `trust`, una duda se anota y el cambio sigue; sin él, vuelve a la IA.
  const unsure = (code, refuse = reject) => {
    if ((trust || revised) && NOVA_DOUBTS.has(code)) { doubts.add(code); return false }
    refuse(code); return true
  }
  const empty = (reply = defaultQuestion) => ({ reply, actions: [], proposed_actions: [], confidence: 0,
    mode: 'clarification', shouldAskUser: true, requestId: id, smart_actions_blocked: false,
    smart_actions_message: null, follow_up_question: null, execution_pending: false,
    validation: { ok: false, issues: [...new Set(issues)] }, _dropped: [...new Set(issues)] })
  if (!plainObject(payload) || (strict && !isNovaWirePlan(payload))) {
    reject('invalid_schema'); return empty()
  }
  if (!Array.isArray(payload.actions) || (payload.proposed_actions != null && !Array.isArray(payload.proposed_actions))) {
    reject('invalid_actions'); return empty()
  }
  // La IA a veces rotula «clarification» sin preguntar nada, con todo completo: no hay nada que aclarar.
  if (payload.mode === 'clarification' && payload.actions.length && !payload.needsClarification && !payload.clarificationQuestion?.trim()
    && !payload.actions.some(action => action?.type === 'clarify') && !/\?/.test(payload.userConfirmationText || '')) payload = { ...payload, mode: 'chat_with_action' }
  payload = { ...payload, actions: withoutDoubles(withOwnEdits(payload.actions)) }
  // «Ya no quiero…» sin ninguna propuesta abierta no descarta nada: lo que trae son cambios.
  if (payload.mode === 'proposal_discard' && payload.actions.length && !pendingReview && !pendingProposal) payload = { ...payload, mode: 'chat_with_action', userConfirmationText: '' }
  // «Este jueves no voy a guitarra, bórrala»: la IA la leía como descartar una propuesta, y no hay ninguna. Borrar siempre se confirma.
  // «Cancela la fiesta», y pregunta «¿quieres que la quite?»: es lo que pidió, y borrar ya se confirma en la tarjeta.
  const offersToDrop = payload.mode === 'clarification' && !payload.actions.some(action => action?.type !== 'clarify') && /¿[^¿?]*\bquieres que (?:(?:la|lo|las|los) )?(?:quite|borre|elimine|cancele|saque)\b/i.test(`${payload.clarificationQuestion || ''} ${payload.userConfirmationText || ''}`)
  const drops1 = (offersToDrop || payload.mode === 'proposal_discard' && !payload.actions.length) && !pendingReview && !pendingProposal && hasExplicitDeleteIntent(String(userMessage)) ? thisOne(userMessage, events, dateContext?.todayISO)
    || (String(userMessage).length <= 90 && !/[?¿]/.test(userMessage) && !clockMentions(userMessage).length && !captureRequest(String(userMessage)) ? onlyNamed(userMessage, { events: events.filter(event => !lastNightEvents(events, dateContext).includes(event)), tasks }) : null) : null
  if (drops1) payload = { ...payload, mode: 'proposal', needsClarification: false, clarificationQuestion: null, userConfirmationText: '', actions: [{ type: 'delete_event', targetEventId: drops1.id, sourceText: String(userMessage).slice(0, 300), confidence: 'high' }] }
  // «Después de febrero que no siga. ¿Cómo quedó?», y contesta que quedó hasta febrero sin haberlo cambiado.
  const ends1 = forever && payload.mode === 'chat_only' && !payload.actions.length && !payload.needsClarification && !pendingReview && !pendingProposal ? unsaidEnd(userMessage, { events, history }, dateContext?.todayISO) : null
  if (ends1) payload = { ...payload, mode: 'chat_with_action', actions: [{ type: 'edit_event', targetEventId: ends1.id, sourceText: String(userMessage).slice(0, 300), confidence: 'high' }] }
  // «La basura déjala los martes a las 9 y los viernes a las 8», y pregunta si la deja así.
  const hours1 = forever && ['clarification', 'chat_only'].includes(payload.mode) && !payload.actions.some(action => action?.type !== 'clarify') && !pendingReview && !pendingProposal ? unsaidHours(userMessage, events, dateContext?.todayISO) : null
  if (hours1) payload = { ...payload, mode: 'chat_with_action', needsClarification: false, clarificationQuestion: null, userConfirmationText: '', actions: [{ type: 'edit_event', targetEventId: hours1.id, sourceText: String(userMessage).slice(0, 300), confidence: 'high' }] }
  // Lo leído en una foto se revisa siempre antes de guardar.
  if (isPhoto(userMessage) && payload.mode === 'chat_with_action' && payload.actions.every(action => /^create_/.test(action?.type))) payload = { ...payload, mode: 'proposal' }
  if (isPhoto(userMessage) && !pendingReview && !pendingProposal) payload = { ...payload, actions: photoActions(payload.actions) }
  // Dice que lo busca, o aceptó que lo buscara, y no viene el encargo: se deja en camino igual.
  const owed = errands && !isPhoto(userMessage) && !pendingProposal && !pendingReview && !payload.actions.some(action => isErrandKey(action?.memoryKey))
    ? owedErrand({ message: userMessage, history, reply: payload.userConfirmationText, memories: known }) : null
  if (owed) payload = { ...payload, mode: 'chat_with_action', needsClarification: false, clarificationQuestion: null, userConfirmationText: '', actions: [...payload.actions, owed] }
  if (sessions) payload = { ...payload, actions: withoutTwin(payload.actions) }
  if (places) payload = { ...payload, actions: withoutPlaceTwins(payload.actions) }
  const isLate = late && !pendingProposal && !pendingReview && !building && asksLate(userMessage, history)
  if (isLate) payload = { ...payload, actions: withoutLateMoves(payload.actions, { message: userMessage, events, tasks, context: dateContext }) }
  // «Quedó a la misma hora», y el recibo dice que sí se corrió: moverlo otra vez lo dejaría más allá de lo que quería.
  const moved = pendingProposal || pendingReview || building ? null : movedAlready(userMessage, history, events)
  if (moved && payload.actions.some(action => action?.targetEventId === moved.event.id)) {
    const rest = payload.actions.filter(action => action?.targetEventId !== moved.event.id)
    payload = { ...payload, actions: rest, ...(rest.length ? {} : { mode: 'chat_only', needsClarification: false, clarificationQuestion: null, userConfirmationText: moved.text }) }
  }
  // Tampoco pide perdón por algo que sí hizo.
  if (moved && !payload.actions.length && (/\b(?:tienes razon|se me paso|se mantuvo|perdon|disculpa|error mio|no (?:l[oa] )?(?:movi|corri|cambie)|no se (?:movio|corrio|cambio))\b/.test(norm(payload.userConfirmationText))
    || /\ba que hora\b|\bquieres (?:mover|correr|dejar|pasar|cambiar|que (?:lo |la )?(?:muev|corr|dej|pas|cambi))/.test(norm(payload.clarificationQuestion || payload.userConfirmationText)))) {
    payload = { ...payload, mode: 'chat_only', needsClarification: false, clarificationQuestion: null, userConfirmationText: moved.text }
  }
  // Corrige un plan que Focus le escribió y aún no guarda: si contestó con el plan entero y vuelve a preguntar, falta su «dale».
  if (fixesPlan && offersAgain(payload.userConfirmationText)) payload = { ...payload, actions: [], proposed_actions: [], mode: 'chat_only', needsClarification: false, clarificationQuestion: null }
  let mode = payload.mode || (payload.actions.length ? 'chat_with_action' : payload.needsClarification ? 'clarification' : 'chat_only')
  if (!NOVA_MODES.includes(mode)) { reject('invalid_mode'); return empty() }
  // Conociéndola, la pregunta siguiente es parte de la charla y no una duda: lo que contó se guarda igual.
  if (knowing && payload.needsClarification && !payload.actions.some(action => action?.type !== 'save_memory')) {
    const said = String(payload.userConfirmationText || '').trim(), next = String(payload.clarificationQuestion || '').trim()
    return validateNovaPlan({ payload: { ...payload, mode: payload.actions.length ? 'chat_with_action' : 'chat_only', needsClarification: false, clarificationQuestion: null,
      userConfirmationText: next && !said.includes(next) ? `${said} ${next}`.trim() : said }, userMessage, history, events, tasks, memories, known, discussedEventIds,
      requestId, reqId, dateContext, strict, keepValid, inConversation, trust, cut, knowing, connected })
  }
  if (knowing && !asksForAgenda(userMessage) && !asksPlan(userMessage) && !acceptedAdvice(userMessage, history)
    && tellsAboutLife(userMessage, history, clockMentions(userMessage).length + relativeOffsets(userMessage).length > 0)
    && [...payload.actions, ...(payload.proposed_actions || [])].some(action => /^create_/.test(action?.type || ''))) {
    // «Acordarme de las cosas del colegio» contesta qué le cuesta: no es una tarea.
    if (unsure('told_not_requested')) return empty()
    // Quitado lo que sobraba, lo demás se guarda sin pedir que lo revise.
    doubts.delete('told_not_requested')
    // También en una propuesta: volvía a ofrecer lo que ya había agendado dos mensajes antes.
    const kept = [...payload.actions, ...(payload.proposed_actions || [])].filter(action => !/^create_/.test(action?.type || ''))
    // Sin nada hecho, «Anotado» no es verdad: queda solo su pregunta.
    const asks = String(payload.userConfirmationText || '').match(/¿[^¿?]*\?/g)?.join(' ') || 'Te entiendo.'
    payload = { ...payload, actions: kept, proposed_actions: [], mode: kept.length ? 'chat_with_action' : 'chat_only', ...(kept.length ? {} : { userConfirmationText: asks }) }
  }
  // Lo que sale de un correo o de otra app se propone, y lo que solo pidió ese correo no se hace.
  const asksForPlan = building || adding || !!pendingProposal || !!pendingReview || !isLate && (asksPlan(String(userMessage)) || planningIntent(String(userMessage)))
  const { lend, foreign, remembers, pointsAt } = connectedLoans(connected?.items, { message: String(userMessage), scope: activeText, history,
    context: dateContext, planning: asksForPlan, namesDay: (text, date) => namesDay(text, date, dateContext) })
  const targetOf = action => action?.targetEventId ? events.find(event => event?.id === action.targetEventId)?.title : tasks.find(task => task?.id === action?.targetTaskId)?.label
  const origin = action => !plainObject(action) ? null : foreign(action, { title: targetOf(action), discussed: discussedEventIds.length === 1 && discussedEventIds[0] === action.targetEventId })
  const received = [...payload.actions, ...(payload.proposed_actions || [])], strangers = received.filter(action => ['drop', 'scam'].includes(origin(action))), unclear = received.some(action => origin(action) === 'ask')
  if (strangers.length) {
    const own = list => (list || []).filter(action => !strangers.includes(action)), rest = [...own(payload.actions), ...own(payload.proposed_actions)]
    const text = besidesReceipt(payload.userConfirmationText) || (payload.needsClarification ? '' : String(payload.clarificationQuestion || ''))
    payload = { ...payload, actions: own(payload.actions), ...(payload.proposed_actions ? { proposed_actions: own(payload.proposed_actions) } : {}),
      userConfirmationText: rest.length || payload.needsClarification ? payload.userConfirmationText : text || (strangers.some(action => origin(action) === 'scam') ? 'Hay un mensaje que parece un engaño: intenta darme órdenes. No hice nada de lo que pide.'
        : 'Leí lo que tienes conectado y no cambié nada en tu agenda. ¿Qué quieres que haga con eso?'),
      ...(rest.length ? {} : { mode: payload.needsClarification ? 'clarification' : 'chat_only' }) }
  }
  // En un plan con lo de otras apps, la IA vuelve a anotar la clase que ya está en la agenda.
  if (connected?.items.length && asksForPlan) {
    const there = action => action?.type === 'create_event' && events.some(event => event?.date === action.dateISO && sameActivity(event.title, action.title))
    for (const key of ['actions', 'proposed_actions']) if (payload[key]?.some(action => !there(action))) payload = { ...payload, [key]: payload[key].filter(action => !there(action)) }
  }
  const listed = [...payload.actions, ...(payload.proposed_actions || [])]
  if (payload.actions.length && payload.proposed_actions?.length) { reject('mixed_execution_modes'); return empty() }
  // Una lista más larga que el máximo, o cortada a medio escribir, no se bota: queda
  // lo que alcanzó y se dice hasta dónde llegó.
  const eventIds = new Set(events.map(event => event?.id).filter(Boolean))
  const taskIds = new Set(tasks.map(task => task?.id).filter(Boolean))
  const wanted = settleDates(listed.slice(0, NOVA_MAX_ACTIONS).map(action => plainObject(action) && (action.targetEventId || action.targetTaskId)
    ? { ...action, targetEventId: sameId(action.targetEventId, eventIds), targetTaskId: sameId(action.targetTaskId, taskIds) } : action),
    { text: activeText, history, events, tasks, context: dateContext, past: tellsPast })
  // Lo de anoche ya pasó: lo que cambia o borra es lo que viene, si no habla de anoche.
  const over1 = lastNightEvents(events, dateContext).filter(event => !speaksOfLastNight(String(userMessage), event, dateContext))
  if (over1.length) wanted.splice(0, wanted.length, ...wanted.map(action => asUpcoming(action, String(userMessage), { events, context: dateContext })))
  // «Para la otra semana… el martes», «el próximo martes»: la semana que dijo, y no esta.
  if (dateContext?.todayISO) for (const [index, action] of wanted.entries()) if (plainObject(action) && action.dateISO && /^(?:create|edit)_/.test(action.type || '')) {
    const date = inWeekSaid(action.dateISO, phraseOf(action.sourceText, String(userMessage))?.phrase || action.sourceText, { message: String(userMessage), history, today: dateContext.todayISO, type: action.type, others: wanted.filter(other => other !== action && plainObject(other)) })
    if (date !== action.dateISO) wanted[index] = { ...action, dateISO: date }
  }
  // «El hotel del 9 al 16», «el 12 tengo una excursión todo el día»: no tiene hora, y se preguntaba una y otra vez. Queda como tarea de
  // su primer día, con hasta cuándo en el nombre, y se dice dónde está.
  const lasted = building || adding || !isLate && asksPlan(String(userMessage)) || asksBlocks(String(userMessage)) ? null : wholeDays(wanted, { message: String(userMessage), history, context: dateContext, tasks, phraseOf })
  if (lasted) {
    wanted.splice(0, wanted.length, ...lasted.actions)
    if (payload.needsClarification && /\bhoras?\b/.test(norm(payload.clarificationQuestion)) && !wanted.some(action => /^create_(?:event|reminder)$/.test(action?.type || '') && !action.time)) payload = { ...payload, needsClarification: false, clarificationQuestion: null }
  }
  // «No tengo claros los horarios, déjalo tentativo»: queda como tarea de ese día. La hora todavía no la sabe nadie.
  if (hourLater(String(userMessage), history)) {
    const later = action => /^create_(?:event|reminder)$/.test(action?.type || '') && !action.time && validCivilDate(action.dateISO)
    // De lunes a viernes son cinco veces lo mismo por averiguar: con una basta.
    const once2 = wanted.filter((action, index) => !later(action) || wanted.findIndex(other => later(other) && activityNorm(other.title || '') === activityNorm(action.title || '')) === index)
    wanted.splice(0, wanted.length, ...once2.map(action => later(action) ? { ...action, type: 'create_task', durationMinutes: 0, alert: null, reminderOffsetMinutes: null, recurrence: 'none', noHourYet: true } : action))
  }
  // Solo si la lista venía cortada: juntar en una lo que la IA escribió día por día no es dejar algo afuera.
  let unfinished = cut || listed.length > NOVA_MAX_ACTIONS
  // «Planea mi día», «prepara mañana»: el día del plan, para lo que vino con hora y sin fecha.
  const asked = String(userMessage), plan = building || adding || !isLate && asksPlan(asked)
  const request = (building || adding) && history.findLast(item => item?.role === 'user' && asksPlan(item.content))?.content || asked
  const planDay = plan && (expectedCivilDate(request, dateContext) || /\b(?:mi|el) dia\b/.test(norm(request)) && dateContext?.todayISO) || null
  // «Mi semana» son los siete días que vienen: «el miércoles», dicho un martes, es mañana.
  if (plan && dateContext?.todayISO && /\bsemana\b/.test(norm(request)) && !/\b(?:proxim\w*|siguiente|subsiguiente|que viene|otra semana|mes)\b/.test(norm(`${request} ${asked}`))) for (const [index, action] of wanted.entries()) {
    const sooner = action?.type === 'create_event' && validCivilDate(action.dateISO) && action.dateISO > addCivilDays(dateContext.todayISO, 7) ? addCivilDays(action.dateISO, -7) : null
    if (sooner && new RegExp(`\\b${weekdayName(sooner)}s?\\b`).test(norm(asked))) wanted[index] = { ...action, dateISO: sooner }
  }
  // En un plan por días, un pendiente que ya existe cambia de día: no se anota otra vez.
  if (mode === 'proposal') for (const [index, action] of wanted.entries()) {
    const task = ['create_task', 'create_event'].includes(action?.type) && action.dateISO && !action.time
      && tasks.find(task => !task.done && activityNorm(task.label) === activityNorm(action.title || ''))
    if (task) wanted[index] = { ...action, type: 'edit_task', targetTaskId: task.id, title: '', priority: null }
    // Solo le puso hora: es para el día que la tarea ya tenía o el que se está planeando.
    const dated = action?.type === 'edit_task' && action.time && !action.dateISO && tasks.find(task => task.id === action.targetTaskId && !task.done)
    const day = dated && (validCivilDate(dated.date) ? dated.date : planDay)
    if (day) wanted[index] = { ...action, dateISO: day }
  }
  if (!plan && mode !== 'proposal') {
    const undated = wanted.every(action => action?.type !== 'create_task' || !action.dateISO && !action.time)
    for (const [index, action] of wanted.entries()) if (action?.type === 'create_task') {
      if (undated && dateContext?.todayISO && owesToday(asked)) wanted[index] = { ...action, dateISO: dateContext.todayISO }
      // «Hoy tengo que llamar al contador», que ya estaba en la lista sin día: es esa misma, no otra.
      const waiting = wanted[index].dateISO && !action.time && !oneMore.test(norm(asked)) ? tasks.filter(task => !task.done && !task.date && activityNorm(task.label) === activityNorm(action.title || '')) : []
      if (waiting.length === 1) wanted[index] = { ...wanted[index], type: 'edit_task', targetTaskId: waiting[0].id, title: '', priority: null }
    }
  }
  // Contó qué tiene que hacer para que se lo repartan: como pendientes sueltos no hay plan.
  // Tampoco si le dice a qué hora va cada cosa y en la agenda quedaría sin hora.
  const saysHours = plan && mode === 'proposal' && clockMentions(String(payload.userConfirmationText || '')).length > 1
  if (building && wanted.some(action => action?.type === 'create_task')
    || saysHours && !wanted.some(action => action?.time) && wanted.some(action => /_task$/.test(action?.type || ''))) unsure('plan_left_as_tasks')
  // Sin pedir repetirla, la misma actividad casi todos los días llena la semana.
  if (plan && !pendingReview && !pendingProposal && !/\b(?:veces|sesiones|bloques|horas|diari\w*|(?:todos|cada|varios|\d) (?:los )?dias?|todas? las?|toda la semana|de lunes a)\b/.test(norm(asked))
    && wanted.some(action => action?.type === 'create_event' && wanted.filter(other => other?.type === 'create_event' && activityNorm(other.title || '') === activityNorm(action.title || '')).length > 3)) unsure('planned_session_count')
  // «Prepara la prueba del viernes a las 10»: lo que la prepara va antes de que empiece.
  const next = title => events.filter(event => event?.date >= dateContext?.todayISO && norm(event.title) === title).sort((a, b) => a.date < b.date ? -1 : 1)[0]
  const named = mode === 'proposal' && dateContext?.todayISO ? [...new Set(events.map(event => norm(event?.title)).filter(title => title && norm(asked).includes(title)))].map(next).filter(Boolean) : []
  // Solo si es para eso: por nombrar el gimnasio de hoy, «estudiar cálculo» del lunes no llega tarde a nada.
  const essence = title => norm(title).replace(/^(?:prepar|estudi|repas|ensay|practic)\w*/, ' ').match(/[a-z0-9ñ]{4,}/g)?.filter(word => !/^(?:para|prueba|examen|control|clase|reunion|entrega|trabajo|sobre|desde|hasta)$/.test(word)) || []
  const prepares = (action, event) => essence(action.title).some(word => essence(event.title).includes(word))
    || new RegExp(`\\b(?:prepar|estudi|repas|ensay|practic)\\w*\\b[^.;,\\n]{0,40}${norm(event.title).replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}`).test(norm(asked))
  // Cuándo es cada prueba, por lo que contó o por su agenda: estudiar después no sirve. Si dijo él la hora, va.
  const exams = mode === 'proposal' || plan ? testsKnown({ message: asked, history, events }, dateContext) : []
  const tooLate = action => action?.type === 'create_event' && !!action.time && !saysClock(asked, action.time) && !!comesAfter({ title: action.title, date: action.dateISO, time: action.time, duration: action.durationMinutes || 0 }, exams)
    || action?.type === 'create_event' && !!action.time && /^(?:prepar|estudi|repas|ensay|practic)/.test(norm(action.title || ''))
    && named.some(event => prepares(action, event) && (action.dateISO > event.date || action.dateISO === event.date && clockMinutes(action.time) >= (clockMinutes(String(event.time || '').split(/\s+-\s+/)[0]) ?? 1440)))
  if (wanted.some(tooLate) && !unsure('planned_date_conflict') && !wanted.every(tooLate)) wanted.splice(0, wanted.length, ...wanted.filter(action => !tooLate(action)))
  // «Cada 8 horas por 3 días»: si la IA escribió cada hora, basta la primera; Focus calcula las demás.
  const creates = wanted.filter(action => /^create_/.test(action?.type || '')), sameTitle = action => creates.filter(other => activityNorm(withoutSpacing(other.title)) === activityNorm(withoutSpacing(action.title)))
  const followed = action => (action.time && spacedHours(String(userMessage), action.dateISO, action.time)) || (action.dateISO && spacedDates(String(userMessage), action.dateISO))
  const extra = new Set(creates.filter(action => { const same = sameTitle(action); return (same.length > 2 || same.length === creates.length && same.length > 1) && same[0] !== action && followed(same[0]) }))
  if (extra.size) wanted.splice(0, wanted.length, ...wanted.filter(action => !extra.has(action)))
  // «Avísame un día antes y una hora antes»: el segundo aviso viene a veces como un cambio
  // sin decir a qué. Es de lo que se acaba de anotar.
  const main = wanted.find(action => ['create_event', 'create_reminder'].includes(action?.type) && action.reminderOffsetMinutes != null)
  const alsoNotice = action => action?.type === 'edit_event' && !action.targetEventId && !action.time && !action.dateISO && action.reminderOffsetMinutes != null
    && noticeOffsets(String(userMessage), main.reminderOffsetMinutes).includes(action.reminderOffsetMinutes)
  if (main && wanted.some(alsoNotice)) {
    const alsoNotices = wanted.filter(alsoNotice).map(action => action.reminderOffsetMinutes)
    wanted.splice(0, wanted.length, ...wanted.filter(action => !alsoNotice(action)).map(action => action === main ? { ...main, alsoNotices } : action))
    payload = { ...payload, needsClarification: false, clarificationQuestion: null }
  }
  // «El regreso, el domingo en la noche», y la IA apunta a la ida pero escribe el nombre del regreso, que también está: vale el
  // nombre. Se movía la salida de hoy para el domingo.
  if (!pendingProposal && !pendingReview && !plan && !/\b(?:nombre|titulo|renombr\w*|llam\w*)\b/.test(norm(userMessage))) wanted.splice(0, wanted.length, ...wanted.map(a => {
    const target = a?.type === 'edit_event' ? events.find(event => event?.id === a.targetEventId) : a?.type === 'edit_task' ? tasks.find(task => task?.id === a.targetTaskId) : null, called = activityNorm(a?.title || '')
    if (!target || !called || called === activityNorm(target.title || target.label) || groundedTitle(target.title || target.label, a.sourceText || '', [])) return a
    const named = [...events, ...tasks].filter(item => item?.id && !item.done && !item.completed && !item.cancelled && activityNorm(item.title || item.label) === called)
    return named.length !== 1 ? a : named[0].title ? { ...a, type: 'edit_event', targetEventId: named[0].id, targetTaskId: null } : { ...a, type: 'edit_task', targetEventId: null, targetTaskId: named[0].id }
  }))
  // «Ya, déjalo así, el domingo en la noche… y a las 11 y media salgo»: el domingo es del regreso, que ya está anotado ese día. La IA
  // se lo ponía a la salida de hoy, que en el mismo mensaje sigue igual.
  if (!pendingProposal && !pendingReview && !plan) {
    const told = norm([userMessage, ...history.slice(-6).map(item => item?.content)].join('\n')), live = item => item?.id && !item.done && !item.completed && !item.cancelled
    const astray = a => {
      const target = a?.type === 'edit_event' && validCivilDate(a.dateISO) && !a.time ? events.find(event => event?.id === a.targetEventId) : null
      if (!target || a.dateISO === target.date || groundedTitle(target.title, a.sourceText || '', [])) return false
      const other = [...events, ...tasks].some(item => live(item) && item.id !== target.id && item.date === a.dateISO && told.includes(norm(item.title || item.label)))
      const sentence = String(userMessage).split(/[.;!?\n]+/).find(part => norm(part).includes(norm(a.sourceText).trim())) || ''
      return other && (wanted.some(b => b !== a && b?.targetEventId === target.id && (!b.dateISO || b.dateISO === target.date) && (!b.time || clockMinutes(b.time) === startMinutes(target)))
        || /\b(?:dej[a-z]*l[oa]s?|que (?:quede|siga)) (?:no ?mas )?(?:asi|igual)\b/.test(norm(sentence)) && !/\b(?:pero|muev|cambi|pas[ae]l)/.test(norm(sentence)))
    }
    if (wanted.some(astray)) wanted.splice(0, wanted.length, ...wanted.filter(a => !astray(a)))
  }
  // «Hoy no alcancé a ir al banco ni a llamar a mi hermano, lo dejo para otro día»: siguen pendientes y ya no son de ese día. La IA los
  // borraba, o los anotaba otra vez al lado de los que estaban.
  if (!pendingProposal && !pendingReview && !plan) wanted.splice(0, wanted.length, ...wanted.map(a => {
    if (!/^(?:create_task|edit_task|delete_task|delete_event)$/.test(a?.type || '') || a.time || a.dateISO && a.dateISO !== dateContext?.todayISO) return a
    const sentence = String(userMessage).split(/[.;!?\n]+/).find(part => norm(part).includes(norm(a.sourceText).trim())) || a.sourceText || ''
    if (!someDay.test(norm(sentence)) || hasExplicitDeleteIntent(sentence) || saysADay(norm(sentence).split(someDay).pop() || '')) return a
    const task = tasks.find(item => item?.id === a.targetTaskId && !item.done) || (/^create_/.test(a.type) ? tasks.find(item => !item.done && activityNorm(item.label) === activityNorm(a.title || '')) : null)
    // «Déjalo para después», de algo de hoy, puede ser más tarde; y de algo que aún no llega, se pregunta para cuándo.
    const today = dateContext?.todayISO, due = !!task && (!task.date || task.date < today || task.date === today && !/\b(?:pa|para|pal) despues\b/.test(norm(sentence)))
    if (due) return { ...a, type: 'edit_task', targetTaskId: task.id, targetEventId: null, title: '', dateISO: null, time: null, priority: null, someDay: true }
    const event = a.type === 'delete_event' ? events.find(item => item?.id === a.targetEventId) : a.type === 'create_task' ? events.find(item => item?.id && !item.done && activityNorm(item.title) === activityNorm(a.title || '')) : null, past = event && (event.date < dateContext.todayISO || event.date === dateContext.todayISO && startMinutes(event) !== null && startMinutes(event) < clockMinutes(dateContext.currentTime24))
    return !event ? a : past ? { ...a, type: 'create_task', targetEventId: null, title: event.title, dateISO: null, time: null, priority: 'Media', someDay: true } : { ...a, type: 'edit_event', title: '', dateISO: null, time: null }
  }))
  // «Déjalo pendiente nomás», de algo que ya está en la agenda: queda donde está hasta que diga otra hora. La IA proponía eliminarlo.
  const asPending = /\b(?:dej[a-z]*l[oa]s?|l[oa]s? dej[a-z]+|que qued[a-z]+) (?:asi )?(?:no ?mas |por ahora )?pendientes?\b/
  const parked = pendingProposal || pendingReview || plan ? [] : wanted.filter(a => /^(?:edit|delete)_event$/.test(a?.type || '') && events.some(event => event?.id === a.targetEventId) && (asPending.test(norm(a.sourceText)) || wanted.length === 1 && a.type === 'edit_event' && !a.time && !a.dateISO && !(a.durationMinutes > 0) && !a.title?.trim() && !a.place && !a.alert && a.reminderOffsetMinutes == null && asPending.test(norm(userMessage))) && !clockMentions(a.sourceText).length && !saysADay(a.sourceText) && !hasExplicitDeleteIntent(a.sourceText))
  const askedAbout = pendingProposal || pendingReview || plan || parked.length || !asPending.test(norm(userMessage)) || !/\?\s*$/.test(lastSaid(history)) ? [] : events.filter(event => event?.id && !event.done && !event.completed && !event.cancelled && norm(lastSaid(history)).includes(norm(event.title)))
  // «¿A qué hora dejo el almuerzo?» → «déjalo pendiente»: ya está en la agenda, no hace falta anotarlo otra vez.
  if (askedAbout.length === 1 && !wanted.some(a => a?.targetEventId === askedAbout[0].id)) { parked.push({ targetEventId: askedAbout[0].id }); wanted.splice(0, wanted.length, ...wanted.filter(a => !(/^create_/.test(a?.type || '') && activityNorm(a.title || '') === activityNorm(askedAbout[0].title)))) }
  // «Quedó sin lugar, déjalo pendiente»: lo que falta saber es dónde, y no la hora.
  const lacks = norm([...history.filter(item => item?.role === 'user').slice(-1).map(item => item.content), userMessage].join(' ')), missing1 = /\b(?:lugar|donde|direccion|sitio|sala|local|enlace|link)\b/.test(lacks) ? 'Cuando sepas dónde es, dímelo.' : /\b(?:que dia|la fecha|el dia)\b/.test(lacks) && !/\bhora\b/.test(lacks) ? 'Cuando sepas el día, dímelo.' : 'Cuando sepas la nueva hora, dímela.'
  const parkedText = [...new Set(parked.map(a => a.targetEventId))].slice(0, 3).map(target => events.find(event => event.id === target)).map(event => `Queda como está: «${String(event.title).slice(0, 60)}», ${dayWords(event.date, dateContext)}${startMinutes(event) === null ? '' : ` a las ${clock24(startMinutes(event))}`}. ${missing1}`).join(' ')
  if (parked.length) wanted.splice(0, wanted.length, ...wanted.filter(a => !parked.includes(a)))
  if (parked.length && !wanted.length) return { ...empty(parkedText), mode: 'chat_only', shouldAskUser: false, confidence: 1, validation: { ok: true, issues: [] } }
  // «Avísame el miércoles a las 6», de algo del jueves: es un aviso de eso y no otra actividad.
  if (!pendingProposal && !pendingReview) wanted.splice(0, wanted.length, ...onlyAsked(wanted, { message: userMessage, asked: lastSaid(history), events, named: saysName, edits: hasExplicitEditIntent(userMessage) }))
  if (!pendingProposal && !pendingReview && !plan && wanted.length && wanted.every(a => a?.type === 'edit_event') && leavesAsIs(userMessage)) {
    const same1 = [...new Set(wanted.map(a => events.find(event => event?.id === a.targetEventId)).filter(event => event?.date && event.time))], line = event => `«${String(event.title).slice(0, 60)}», ${dayWords(event.date, dateContext)} a las ${clock24(startMinutes(event))}`
    return { ...empty(same1.length ? `${same1.length > 1 ? 'Quedan como están' : 'Queda como está'}: ${same1.map(line).join(' y ')}.` : 'Queda como está.'), mode: 'chat_only', shouldAskUser: false, confidence: 1, validation: { ok: true, issues: [] } }
  }
  if (!pendingProposal && !pendingReview && !plan) wanted.splice(0, wanted.length, ...asMoved(wanted, { message: String(userMessage), events, same: sameActivity, receipt: lastReceipt(history) }))
  // Ya estaba marcado y lo quiere para otra hora: es el mismo, aunque la IA lo cree de nuevo o lo busque en las tareas.
  let revived = false
  const back = plan || pendingProposal || pendingReview ? [] : recalled.length ? recalled : missedEvents(String(userMessage), { events, history, context: dateContext })
  if (back.length) wanted.splice(0, wanted.length, ...wanted.map(a => {
    const same = a?.someDay || !/^(?:create_(?:event|reminder|task)|edit_(?:event|task))$/.test(a?.type || '') ? null : back.find(event => event.id === a.targetEventId || activityNorm(event.title) === activityNorm(a.title || ''))
      || (back.length === 1 && a.type === 'edit_task' && !tasks.some(task => task.id === a.targetTaskId) ? back[0] : null)
    if (!same) return a
    revived = true
    const to = recalledFor(same, String(userMessage), { history, context: dateContext, time: a.time, dateISO: a.dateISO })
    // «Era a las 9, avísame nomás»: a su misma hora, y estaba marcada como hecha. Vuelve a estar pendiente.
    if (recalled.includes(same) && (!to.dateISO || to.dateISO === same.date) && (!to.time || clockMinutes(to.time) === startMinutes(same))) return { ...neutralAction, type: 'complete_event', targetEventId: same.id, done: false, sourceText: a.sourceText?.trim() || String(userMessage), confidence: 'high' }
    return { ...a, type: 'edit_event', targetEventId: same.id, targetTaskId: null, title: '', subtitle: null, dateISO: to.dateISO === same.date ? null : to.dateISO, time: to.time, durationMinutes: 0, reminderOffsetMinutes: /\bantes\b/.test(norm(userMessage)) ? a.reminderOffsetMinutes : null }
  }))
  if (!pendingProposal && !pendingReview && !plan && !revived) wanted.splice(0, wanted.length, ...settleNotices(noticesBefore(joinNotices(wanted, { text: String(userMessage), same: sameActivity }), { text: String(userMessage), events, context: dateContext, same: sameActivity }), { text: apartLines, events, context: dateContext, same: sameActivity }))
  if (!pendingProposal && !pendingReview && !plan) wanted.splice(0, wanted.length, ...withoutUnsaidNotice(wanted, { message: String(userMessage), history, memories, events }))
  // «Me cambiaron el bus para las 10:30, ¿puedes cambiar la hora de salir?», y la IA movió solo el bus. Si no lo pidió, se le ofrece.
  const departure = !pendingProposal && !pendingReview && !plan && wanted.length === 1 ? departureOf(wanted[0], String(userMessage), events) : null
  if (departure?.asked) wanted.push({ type: 'edit_event', targetEventId: departure.event.id, title: '', subtitle: null, place: null, dateISO: null, time: departure.time, durationMinutes: 0, reminderOffsetMinutes: null, alert: null, sourceText: wanted[0].sourceText, confidence: 'high' })
  // «Avísame tempranito»: ya quedó a las 8 y se le dice; preguntarle la hora encima sobra.
  if (wanted.some(action => action?.tellsNotice) && payload.needsClarification && /\ba que hora\b/.test(norm(payload.clarificationQuestion)) && /\b(?:avis|recuerd|recorda|notific)/.test(norm(payload.clarificationQuestion))) {
    payload = { ...payload, needsClarification: false, clarificationQuestion: null }
    if (mode === 'clarification') mode = 'chat_with_action'
  }
  // «La basura era martes y viernes», y estaba anotada una vez: es un cambio de esa.
  if (forever && !pendingProposal && !pendingReview && !plan && mode !== 'proposal') wanted.splice(0, wanted.length, ...startsRepeating(wanted, { scope: activeText, events, today: dateContext?.todayISO, same: sameActivity,
    repeats: (text, event) => !oneOff.test(norm(`${event.title} ${text}`)) && repeatSaid(text, event.date, { strict: true, plain: true })?.pattern === 'weekly' }))
  // «Reunión a las 4, tengo que llegar media hora antes»: la reunión va a su hora y la llegada se agrega al final.
  if (!pendingProposal && !pendingReview) wanted.splice(0, wanted.length, ...settleArrival(wanted, { message: String(userMessage), events: events.filter(event => event && !event.done && !event.completed && !event.cancelled), discussed: discussedEventIds || [], starts: startMinutes, same: sameActivity }))
  // «Ya saqué la basura», y estaba en la agenda: la IA buscaba esa tarea, completaba otra o preguntaba la hora.
  const didIt = !pendingProposal && !pendingReview && !plan && !isPhoto(userMessage) && dateContext?.todayISO ? (() => {
    const plain = plainly(userMessage), told = tellsDone(plain), words = norm(userMessage), still = [], notes = []
    // «La pastilla me la tomo a las 9», y la IA vuelve a marcar la basura que le contó antes: eso ya se vio.
    const cited = a => a?.type === 'complete_task' && !told && !!a.sourceText?.trim() && !words.includes(norm(a.sourceText).trim()) && history.some(item => item?.role === 'user' && norm(item.content).includes(norm(a.sourceText).trim()))
    if (wanted.length > 1 && wanted.some(cited) && !wanted.every(cited)) wanted.splice(0, wanted.length, ...wanted.filter(a => !cited(a)))
    const before = alreadyDone(plain, { history, doneEvents, events, context: dateContext })
    // «Voy a sacar la basura y pago la luz altiro» no da nada por hecho, aunque la IA lo complete.
    const look = action => before ? { already: before } : !told && (aboutToDo(action, { message: String(userMessage), history, events, tasks, context: dateContext }) || events.some(event => goingToDo(userMessage, event, { history, context: dateContext }))) ? null : doneEvent(action, { message: told ? plain : userMessage, history, events, context: dateContext, heard: alerts?.last?.id || null,
      refers: event => discussedEventIds?.length === 1 && discussedEventIds[0] === event.id || meansLastDiscussed(event.id, events, words, lastDiscussed(events, history, discussedEventIds, dateContext.todayISO), wanted, 'edit_event', dateContext) })
    const nothingElse = a => !a.time && !a.dateISO && !a.title?.trim() && !a.subtitle?.trim() && !a.place && a.reminderOffsetMinutes == null && (!a.alert || a.alert === 'none') && !(a.durationMinutes > 0)
    // «Ya tuve la reunión, se adelantó», y la IA la mueve a esta misma hora.
    const toNow = a => a.time && dateContext.currentTime24 && Math.abs(clockMinutes(a.time) - clockMinutes(dateContext.currentTime24)) <= 10 && (!a.dateISO || a.dateISO === dateContext.todayISO) && !clockMentions(userMessage).length
    const called = a => a?.title?.trim() || events.find(event => event?.id === a?.targetEventId)?.title || tasks.find(task => task?.id === a?.targetTaskId)?.label || ''
    const wants = a => wanted.length > 1 && doneElsewhere(userMessage, called(a), wanted.filter(other => other !== a).map(called)) ? false : a?.type === 'complete_task' ? a.done !== false && !groundedTaskTarget(a.targetTaskId, tasks, words, []) : told && (a?.type === 'edit_event' && (nothingElse(a) || toNow(a)) || a?.type === 'delete_event' && !hasExplicitDeleteIntent(String(userMessage)))
    const settle = (found, a = {}) => {
      // Su tarea se llama igual: se completa ella, y con ella lo que queda en la agenda.
      const task = found.event && tasks.find(item => !item.done && activityNorm(item.label) === activityNorm(found.event.title))
      if (task) return [{ ...neutralAction, ...a, type: 'complete_task', title: '', targetEventId: null, targetTaskId: task.id, done: true, sourceText: a.sourceText?.trim() || userMessage, confidence: 'high' }]
      if (found.event && !(build >= MARKS_EVENTS)) { still.push(found.event); return [] }
      if (found.event) return [{ type: 'complete_event', targetEventId: found.event.id, sourceText: userMessage, confidence: 'high' }]
      if (found.none) return []
      notes.push(found.already ? wasDone(found.already) : found.next ? nextOne(found.next, dateContext) : asksWhich(found.asks, dateContext)); return []
    }
    let changed = false
    const stands = a => a?.type === 'complete_task' && a.done !== false ? saysItStands(userMessage, tasks.find(task => task.id === a.targetTaskId)?.label || events.find(event => event.id === a.targetEventId)?.title || '', { doneEvents, context: dateContext }) : null
    const sure = confirmsWhich(userMessage, { history, events, context: dateContext })
    if (sure) return { list: settle({ event: sure }), text: still.length ? stillThere(still, dateContext, alerts) : '' }
    const list = wanted.flatMap(a => { const found = wants(a) ? look(a) : null, kept = stands(a); if (kept) { changed = true; notes.push(stillDone(kept)); return [] } if (!found) return [a]; changed = true; return settle(found, a) })
    // No trajo nada, o preguntó por ella, y el mensaje dice con todas sus letras que la hizo.
    if (!wanted.length && told && !tasks.some(task => !task.done && groundedTaskTarget(task.id, tasks, words, []))) { const found = look({}), event = found && (found.already || found.event || found.next || found.asks); if (event && clearlyDone(plain, event)) { changed = true; list.push(...settle(found)) } }
    // Contó dos y la IA trajo una, o contestó sin marcar ninguna.
    if (told && !before) for (const item of alsoDone(plain, { items: [...events, ...tasks], context: dateContext, taken: list.flatMap(a => [a?.targetEventId, a?.targetTaskId]) })) {
      const alike = a => /^complete_/.test(a?.type || '') && activityNorm(tasks.find(task => task.id === a.targetTaskId)?.label || events.find(event => event.id === a.targetEventId)?.title || '') === activityNorm(item.title || item.label)
      if (list.some(alike) || still.some(event => activityNorm(event.title) === activityNorm(item.title || item.label))) continue
      changed = true
      list.push(...(item.label ? [{ ...neutralAction, type: 'complete_task', targetTaskId: item.id, done: true, sourceText: plain, confidence: 'high' }] : settle({ event: item })))
    }
    return changed ? { list: list.filter((a, index) => a?.type !== 'complete_event' || list.findIndex(other => other?.type === a.type && other.targetEventId === a.targetEventId) === index), text: [still.length ? stillThere([...new Set(still)], dateContext, alerts) : '', ...new Set(notes)].filter(Boolean).join(' ') } : null
  })() : null
  // «Al final no la saqué»: vuelve a estar pendiente, con su tarea si también la había completado.
  const undone = build >= MARKS_EVENTS && !didIt && !pendingProposal && !pendingReview && !plan && !isPhoto(userMessage) ? undoneEvents(userMessage, { history, doneEvents, events, context: dateContext }) : []
  if (undone.length) {
    const names = new Set(undone.map(event => activityNorm(event.title))), called = a => a?.title?.trim() || events.find(event => event.id === a?.targetEventId)?.title || tasks.find(task => task.id === a?.targetTaskId)?.label || ''
    const others = wanted.filter(a => !['complete_task', 'clarify', 'chat_only'].includes(a?.type) && !names.has(activityNorm(called(a))))
    wanted.splice(0, wanted.length, ...tasks.filter(task => task.done && names.has(activityNorm(task.label))).map(task => ({ type: 'complete_event', targetTaskId: task.id, done: false })), ...undone.map(event => ({ type: 'complete_event', targetEventId: event.id, done: false })),
      ...(meantBefore(userMessage, history) ? events.filter(event => event?.date === addCivilDays(dateContext.todayISO, -1) && names.has(activityNorm(event.title))).map(event => ({ type: 'complete_event', targetEventId: event.id })) : []), ...others)
    mode = 'chat_with_action'
    payload = { ...payload, mode, needsClarification: false, clarificationQuestion: null, userConfirmationText: '' }
  }
  if (didIt) {
    wanted.splice(0, wanted.length, ...didIt.list)
    const marked1 = didIt.list.filter(a => a?.type === 'complete_event').map(a => events.find(event => event?.id === a.targetEventId))
    payload = { ...payload, userConfirmationText: withoutTonight(payload.userConfirmationText, { marked: marked1, events, context: dateContext }) }
    if (didIt.text && !['clarification', 'proposal'].includes(mode) && asksBesides(userMessage)) didIt.text = [didIt.text, onlyTheAnswer(besidesReceipt(payload.userConfirmationText))].filter(Boolean).join(' ')
    mode = wanted.length ? 'chat_with_action' : 'chat_only'
    // «Ya me tomé la pastilla, y despiértame antes del almuerzo»: la pregunta por la hora es del despertar, y se perdía.
    const asks1 = payload.needsClarification && wanted.length ? String(payload.clarificationQuestion || '').trim() : '', about = [...marked1.map(event => event?.title), ...[...didIt.text.matchAll(/«([^»]+)»/g)].map(([, title]) => title)].filter(Boolean)
    const open1 = /\b(?:a que hora|que dia|cuando|con cuanta)\b/.test(norm(asks1)) && /\?$/.test(asks1) && asks1.length <= 300 && !claimsDone(asks1) && !about.some(title => groundedTitle(title, asks1, []))
    payload = { ...payload, mode, needsClarification: open1, clarificationQuestion: open1 ? asks1 : null, ...(didIt.text ? { userConfirmationText: didIt.text } : {}) }
  }
  // Lo que se repite con su regla cambia entero de una vez, o los días que nombró.
  // «Adelanta el del lunes 4», después de hablar de «mis ensayos de lunes y miércoles»: esta orden dice sola cuál es. Junto con
  // lo de antes parecía un cambio de la rutina entera, y el día que pidió se perdía.
  const orders = hasExplicitEditIntent(userMessage) && namesOneDay(userMessage)
  if (!pendingProposal && !pendingReview && dateContext?.todayISO) {
    // «Ya, aplícalo nomás, y cuéntame cómo quedó», y ya lo aplicó con el botón: la IA repetía los cambios en otras fechas.
    const cannot = part => /\bno (?:puedo|pude|hay|qued\w*|tengo|tienes|veo|encuentro)\b[^.]*\b(?:aplic\w*|propuestas?|pendientes?|cambios?)\b/.test(norm(part))
    if (!wanted.length && asksToApply(userMessage) && lastReceipt(history) && sentences(payload.userConfirmationText || payload.clarificationQuestion).some(cannot))
      return { ...empty(['Ya está aplicado.', tidy(sentences(payload.userConfirmationText).filter(part => !cannot(part)).join(''), dateContext)].filter(Boolean).join(' ')), mode: 'chat_only', shouldAskUser: false, confidence: 1, validation: { ok: true, issues: [] } }
    if (wanted.length && asksToApply(userMessage) && lastReceipt(history) && wanted.every(a => asksToApply(a?.sourceText)))
      return { ...empty(['Ya está aplicado.', tidy(withoutFalseHoliday(besidesReceipt(payload.userConfirmationText), { known, context: dateContext }), dateContext)].filter(Boolean).join(' ')), mode: 'chat_only', shouldAskUser: false, confidence: 1, validation: { ok: true, issues: [] } }
    // De lo que se repite, cuál es se decide más abajo, con la regla a la vista.
    const touches = a => { const event = /^(?:edit|delete)_event$/.test(a?.type || '') ? events.find(event => event?.id === a.targetEventId) : null; return !!event && !event.repeats && leavesAlone(userMessage, event, dateContext.todayISO) }
    if (wanted.some(touches)) wanted.splice(0, wanted.length, ...wanted.filter(a => !touches(a)))
  }
  const onlyOne = pendingProposal || pendingReview || plan ? null : onlyThatNotice(userMessage, lastSaid(history), { events, tasks, alerts, context: dateContext })
  if (onlyOne) {
    wanted.splice(0, wanted.length, onlyOne.task ? { ...neutralAction, type: 'create_reminder', title: onlyOne.task.label, dateISO: onlyOne.task.date, time: onlyOne.task.time, sourceText: String(userMessage), confidence: 'high', ownNotice: true }
      : { ...neutralAction, type: 'edit_event', targetEventId: onlyOne.id, reminderOffsetMinutes: onlyOne.offset, sourceText: String(userMessage), confidence: 'high' })
    mode = 'chat_with_action'; payload = { ...payload, mode, needsClarification: false, clarificationQuestion: null }
  } else if (!wanted.length && !pendingProposal && !pendingReview && !plan && !payload.needsClarification) {
    // «Sí, te avisará a las 17:30 y a las 18:00», y avisaba solo a las 17:30.
    const { text, edit } = trueNotices(payload.userConfirmationText, { message: String(userMessage), events, alerts, context: dateContext })
    if (edit) {
      wanted.push({ ...neutralAction, type: 'edit_event', targetEventId: edit.id, reminderOffsetMinutes: edit.offsets[0], alsoNotices: edit.offsets.slice(1), sourceText: String(userMessage).slice(0, 300), confidence: 'high' })
      mode = 'chat_with_action'
    }
    payload = { ...payload, mode, userConfirmationText: text }
  }
  // «Déjame los cortes uno tras otro»: a qué hora queda cada uno se cuenta aquí. Lo que además borra tiene que haberlo entendido la IA.
  const row = pendingProposal || pendingReview || isPhoto(userMessage) || hasExplicitDeleteIntent(String(userMessage)) && !wanted.some(action => /^delete_/.test(action?.type || '')) ? null : inARow(String(userMessage), { events, actions: wanted, context: dateContext })
  if (row) {
    const inIt = new Set(row.items.map(item => item.id)), hhmm = minutes => `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`
    wanted.splice(0, wanted.length, ...wanted.filter(action => !['clarify', 'chat_only'].includes(action?.type) && !(action?.type === 'edit_event' && inIt.has(action.targetEventId))),
      ...row.items.filter(item => item.moved).map(item => ({ ...neutralAction, type: 'edit_event', targetEventId: item.id, dateISO: row.date, time: hhmm(item.from), durationMinutes: item.to === null ? 0 : item.to - item.from, sourceText: String(userMessage).slice(0, 300), confidence: 'high', inRow: true })))
    mode = 'proposal'; payload = { ...payload, mode, needsClarification: false, clarificationQuestion: null, userConfirmationText: row.text }
  }
  // La rutina ya está guardada, y ahora «que parta el lunes 4»: qué fechas salen y qué cambia lo cuenta el servidor.
  // «En julio no va el colegio»: no se puede saltar un mes; nada de eso se borra ni se mueve.
  const off1 = forever && !pendingProposal ? monthOff(userMessage, events, dateContext, history) : null
  if (off1) wanted.splice(0, wanted.length, ...wanted.filter(action => !(/^delete_event$/.test(action?.type || '') && off1.series.some(series => series.list.some(event => event.id === action.targetEventId)))))
  // Una propuesta que solo cambia cosas que se repiten se lee como la revisión: «no, la quería todos los lunes».
  const onlySeries = !!pendingProposal?.actions?.length && !!pendingReview && !pendingProposal.tasks?.length && pendingProposal.actions.every(action => action?.type === 'edit_event' && events.some(event => event?.id === action.id && event.repeats))
  // «¿Qué días dejo «X»?» → «solo lunes y miércoles a las 8»: contesta eso, y la regla entera la cambia repeats.js.
  const whichDays = /^¿qué días dejo «/i.test(history.at(-1)?.role === 'assistant' ? history.at(-1).content : '')
  const edits1 = !forever || row || plan || whichDays || pendingProposal && !onlySeries || isPhoto(userMessage) ? null : routineEdits(wanted, { message: String(userMessage), history, events, open: pendingReview, context: dateContext })
  // Nombró otra cosa de la rutina y nadie la recogió: se piensa de nuevo, y si no hay caso, se dice.
  if (edits1?.missed?.length && unsure('forgotten_routine')) return empty()
  if (edits1?.changes.length) edits1.told = [edits1.say(payload.userConfirmationText || payload.clarificationQuestion, edits1.actions.length > 0), edits1.missed.length ? `Me faltó ${edits1.missed.slice(0, 3).map(title => `«${title}»`).join(' y ')}: dime de nuevo cómo lo quieres.` : ''].filter(Boolean).join(' ')
  if (edits1) {
    wanted.splice(0, wanted.length, ...edits1.actions)
    if (edits1.changes.length) { mode = pendingReview ? 'proposal' : 'chat_with_action'; payload = { ...payload, mode, needsClarification: false, clarificationQuestion: null, userConfirmationText: edits1.told } }
    // «El remedio déjelo a las 22», y ya está a las 22: no hay nada que cambiar.
    else if (edits1.standing.length && !edits1.actions.length) { mode = 'chat_with_action'; payload = { ...payload, mode, needsClarification: false, clarificationQuestion: null } }
  }
  // «Una rutina: inglés martes y jueves a las 6, guitarra día por medio»: la IA escribe la primera semana; cada cosa va una sola vez, con sus días.
  const labels1 = pendingReview?.actionLabels || [], openNames = labels1.map(label => String(label).match(/^Crear: (.+?) · \d{4}-/)?.[1]).filter(Boolean)
  const routine1 = !forever || row || plan || edits1?.changes.length || isPhoto(userMessage) ? null : routineActions(withOpenRoutine(wanted, { message: String(userMessage), history, labels: labels1, context: dateContext }), { message: String(userMessage), history, text: payload.userConfirmationText || payload.clarificationQuestion, also: openNames, context: dateContext,
    single: (title, text) => oneOff.test(norm(title)) && !/\b(?:todos?|todas?|cada|siempre|los|fij[oa]s?|semanal\w*)\b/.test(norm(text)) })
  if (routine1) {
    if (forgotten([...routine1.map(action => action.title), ...openNames], { message: String(userMessage), history, context: dateContext }).length && unsure('forgotten_routine')) return empty()
    // Lo que ya estaba guardado y la IA repite tal cual no es un cambio de la rutina.
    const as = action => { const event = action?.type === 'edit_event' ? events.find(item => item?.id === action.targetEventId) : null
      return !!event && !action.title?.trim() && !action.place && action.reminderOffsetMinutes == null && !action.alert && (!action.time || clockMinutes(action.time) === startMinutes(event)) && (!action.dateISO || action.dateISO === event.date) && (!(action.durationMinutes > 0) || action.durationMinutes === lengthOf(event)) }
    wanted.splice(0, wanted.length, ...routine1.filter(action => !as(action)))
    // Con horas que propuso Focus se muestra antes; si las dijo todas, se guarda.
    const told1 = [...history.filter(item => item?.role === 'user').slice(-6).map(item => item.content), userMessage].join(' ')
    if (mode !== 'proposal' && routine1.some(action => action.routine && !saysClock(told1, action.time))) { mode = 'proposal'; payload = { ...payload, mode } }
  }
  // «Los feriados no hay ensayo»: qué fechas son lo cuenta el servidor, y lo que la IA escribió por eso sobra.
  const offDays = forever && !pendingProposal && !pendingReview ? offHolidays(String(userMessage), { talked: [lastSaid(history), ...history.filter(item => item?.role === 'user').slice(-3).map(item => item.content)].join(' '), told: lastSaid(history), events, known, context: dateContext }) : null
  if (offDays) {
    const besides = questionBesides(userMessage, payload.clarificationQuestion)
    const mine = new Set(events.filter(event => norm(event?.title) === norm(offDays.title)).map(event => event.id))
    const kept = wanted.filter(a => !['clarify', 'chat_only'].includes(a?.type) && !(mine.has(a?.targetEventId) && (wanted.length === 1 || /\b(?:feriad|festiv)/.test(norm(a.sourceText)) || a.type === 'delete_event' && offDays.hits.some(event => event.id === a.targetEventId))))
    wanted.splice(0, wanted.length, ...kept)
    mode = kept.length || offDays.hits.length ? 'chat_with_action' : 'chat_only'
    payload = { ...payload, mode, needsClarification: false, clarificationQuestion: null, userConfirmationText: kept.length ? payload.userConfirmationText : [offDays.text, besides].filter(Boolean).join(' ') }
    if (besides) offDays.text = `${offDays.text} ${besides}`
  }
  // «Borra el curso del 4 al 8»: los cinco días, aunque la IA haya escrito uno solo.
  const ranged = building || adding || pendingProposal || pendingReview ? null : allInRange(wanted, { message: orders ? String(userMessage) : activeText, events, today: dateContext?.todayISO, phraseOf, namesDay: (text, date) => namesDay(text, date, dateContext) })
  if (ranged) { unfinished ||= ranged.length > NOVA_MAX_ACTIONS; wanted.splice(0, wanted.length, ...ranged.slice(0, NOVA_MAX_ACTIONS)) }
  const ruled = forever && !pendingProposal ? ruleChanges(wanted, { scope: orders ? String(userMessage) : activeText, history, events, context: dateContext, phraseOf, wordsOf: title => wordsOf(userMessage, events, title, dateContext.todayISO) }) : { wanted, rules: new Map(), series: null }
  const series = pendingProposal ? null : ruled.series || (ruled.rules.size ? null : wholeSeries(ruled.wanted, { message: String(userMessage), scope: activeText, history, events, context: dateContext }))
  // En un plan largo, «00:00» es como la IA escribe «ese día, sin hora»: nadie pidió nada a medianoche. Un cumpleaños
  // que nombró para dejar ese día libre no es un paso del plan; a lo demás le falta la hora y se pregunta.
  const noHour = a => a?.type === 'create_event' && a.time === '00:00' && !saysClock(userMessage, '00:00')
  const ordered = series ? [series.action] : forgetsFirst(ruled.wanted)
  const incoming = ordered.length < 5 ? [...ordered] : ordered.filter(a => !(noHour(a) && mentionsBirthday(a.title))).map(a => noHour(a) ? { ...a, time: null } : a)
  if (offDays) incoming.push(...offDays.hits.map(event => ({ type: 'off_holiday', targetEventId: event.id })))
  if (edits1) incoming.push(...edits1.changes.map(change => ({ type: 'routine_change', change })), ...edits1.standing.map(event => ({ type: 'routine_standing', event })))
  const remaining = () => {
    const last = actions.at(-1), name = last?.event?.title || last?.task?.label
    return `Eran muchas cosas juntas y llegué ${name ? `hasta «${String(name).slice(0, 60)}»` : 'solo hasta aquí'}. Dime lo que venía después y lo agrego.`
  }
  if (mode === 'chat_only' && incoming.some(a => !['chat_only', 'clarify'].includes(a?.type))) {
    if (unsure('mode_action_conflict')) return empty()
  }
  // Una respuesta larga es una respuesta: a un pedido grande contestaba con el plan entero escrito y se botaba por su
  // tamaño («No me quedó claro qué quieres que anote»). Lo que pase de cuatro páginas se corta en un párrafo.
  if (typeof payload.userConfirmationText === 'string' && payload.userConfirmationText.length > REPLY_LENGTH) {
    const kept = payload.userConfirmationText.slice(0, REPLY_LENGTH), end = Math.max(kept.lastIndexOf('\n'), kept.lastIndexOf('. ') + 1)
    payload = { ...payload, userConfirmationText: kept.slice(0, end > REPLY_LENGTH / 2 ? end : REPLY_LENGTH).trim() }
  }
  if (!bounded(payload.userConfirmationText ?? '', REPLY_LENGTH, true)) { reject('invalid_reply'); return empty() }
  // «Sí, pero el de mate a las 6», y la IA dice «confirmada» y trae ese cambio: no se aplica nada, vuelve la propuesta ya cambiada.
  if (pendingReview && mode === 'confirmation' && incoming.length && !permitsProposalDecision(userMessage, 'confirm')) { mode = 'chat_with_action'; payload = { ...payload, mode } }
  // «Aplícala, así me organizo mejor»: no pide nada más.
  const decides = decision => permitsProposalDecision(userMessage, decision) || also?.decision === decision && (also.asks === 'comment' || also.asks === 'aside' && !incoming.length)
  // «Ya, guárdalo» con la propuesta en pantalla es aplicarla tal como se ve.
  const applies = !!pendingReview && mode !== 'proposal_discard' && /\bpropuesta\b/.test(norm(history.findLast(item => item?.role === 'assistant')?.content)) && /\b(?:guard|agend|aplic|anot|confirm|hazlo)/.test(norm(userMessage)) && decides('confirm')
  // «Ok» o «listo» a la propuesta, y la IA pregunta otra vez o cambia de tema: la persona ya contestó.
  const offered = norm(history.findLast(item => item?.role === 'assistant')?.content)
  const asksAgain = !!pendingReview && !incoming.length && ['chat_only', 'clarification'].includes(mode) && decides('confirm')
    && (/\b(?:propuesta|propongo|confirmas|aplicar)\b/.test(offered) || /\b(?:confirm|aplic|guard|agend|propuest|plan)/.test(norm(`${payload.clarificationQuestion || ''} ${payload.userConfirmationText || ''}`)))
  // «Mejor no, entonces» a la propuesta, y la IA contesta que no lo agenda: también es descartarla. Si no, seguía en pantalla.
  const drops = !!pendingReview && !incoming.length && ['chat_only', 'clarification'].includes(mode) && decides('discard')
    && (/\b(?:propuesta|propongo|aplicar)\b/.test(offered) || /\bno (?:l[oa]s? |te l[oa]s? )?(?:agend|guard|anot|aplic|agreg|cambi|muev|borr)/.test(norm(payload.userConfirmationText)))
  if ((mode === 'confirmation' && !incoming.length) || mode === 'proposal_discard' || applies || asksAgain || drops) {
    const reviewed = sanitizePendingReview(pendingReview)
    const decision = mode === 'proposal_discard' || drops ? 'discard' : 'confirm'
    if (!reviewed || !applies && !asksAgain && !drops && (incoming.length || payload.needsClarification) || !decides(decision)) {
      reject('invalid_proposal_decision'); return empty(pendingReview ? 'No me quedó claro si la aplico tal como está. Toca Aplicar o Descartar, o dime qué le cambio.' : also ? 'No alcancé a leer lo demás.' : 'No tengo ninguna propuesta por revisar. ¿Qué necesitas de tu agenda?')
    }
    return { reply: '', actions: [], proposed_actions: [], mode: 'chat_only', confidence: 0.9,
      shouldAskUser: false, requestId: id, smart_actions_blocked: false, smart_actions_message: null,
      follow_up_question: null, execution_pending: decision === 'confirm',
      proposalDecision: { id: reviewed.id, decision }, validation: { ok: true, issues: [] }, _dropped: [] }
  }
  // La app sigue hasta cinco temas: antes de guardar otro se le pregunta cuál cambia.
  if (incoming.some(a => a?.type === 'save_memory' && isTopicKey(a.memoryKey) && !knownMemory(known, a.memoryKey)) && !incoming.some(a => a?.type === 'forget_memory')) {
    const which = whichTopicChanges(known)
    if (which) return empty(which)
  }
  const several = incoming.length > 1
  // La IA leyó la conversación y devolvió la propuesta de la pantalla, completa y ajustada:
  // es un ajuste aunque no lo diga con las palabras de siempre («el estudio en la mañana»).
  const adjusted = mode === 'proposal' && !!pendingReview && !payload.needsClarification && coversReview(pendingReview.actionLabels, incoming, { events, tasks, message: String(userMessage), kept: pendingProposal?.tasks })
  const pending = edits1?.pending ? null : activePendingProposal(userMessage, pendingProposal, events, tasks) || (adjusted ? sanitizePendingProposal(pendingProposal, events) : readjusts(userMessage, pendingProposal, { mode, needsClarification: payload.needsClarification, actions: incoming }, events))
  revised = (adjusted || !!edits1?.pending) && !pending
  // «Dale, agéndalos» acepta la recomendación anterior del asistente. Con día y
  // hora en ella se crea; si no los traía, solo puede quedar como propuesta.
  const accepted = pending || pendingReview || confirmedPendingOffer(userMessage, history)
    || affirmsOpenRequest(userMessage, history) && explicitClockEvidence(history.at(-1).content, { clock24: true })
      && !tamperedQuestion(String(history.at(-1).content).trim()) ? null : acceptedAdvice(userMessage, history) || repeatsLast(userMessage, history)
        || (answering?.vague ? { text: answering.evidence, thread: answering.evidence, concrete: false, clocks: [] } : null)
        || (inConversation ? talkingAbout(userMessage, history) : null)
  // «Dale» a algo que Focus escribió ayer: «hoy a las 18:00» ya no es hoy. Se
  // muestra como propuesta para que la persona vea el día antes de guardar.
  const written = history.at(-1)?.at
  const stale = Number.isFinite(written) && dateContext?.todayISO && buildDateContext(written, dateContext.tz).todayISO < dateContext.todayISO
  const advice = accepted && stale ? { ...accepted, concrete: false } : accepted
  if (inConversation && !advice) { reject('unrequested_creation'); return empty() }
  const scope = pending || revised || advice ? String(userMessage) : activeText
  const scopeNorm = norm(scope)
  // «¿Me puedes armar un plan para estudiar?»: propuso bloques y la persona los revisa.
  // Ponerle hora a un pendiente es darle su bloque en la agenda, igual que a los demás.
  const timesTask = a => a?.type === 'edit_task' && !!a.time && !!a.dateISO && !saysClock(String(userMessage), a.time)
  const placesTask = a => a?.type === 'edit_task' && !!a.dateISO && tasks.some(task => task?.id === a.targetTaskId && !task.done)
  // «También tengo que lavar el auto», con el plan en pantalla: esa cosa nueva también se reparte.
  // Un plan largo trae además lo que no tiene hora («recibir las llaves el 20») y algo para recordar: sigue siendo un plan.
  const bigPlan = incoming.filter(a => a?.type === 'create_event').length >= 4 && incoming.every(a => ['create_event', 'create_task', 'save_memory'].includes(a?.type) || timesTask(a) || placesTask(a))
  const plans = (!accepted || adding) && mode === 'proposal' && incoming.length > 0 && (bigPlan || incoming.every(a => a?.type === 'create_event' || timesTask(a) || placesTask(a))) && (building || adding || asksAdvice(userMessage) && !(incoming.every(a => a.type === 'create_event' && lend(a)) && !asksForPlan))
  // «Mañana no puedo», ahora o en un ajuste anterior: el plan no usa esos días.
  const offNow = pendingReview || pending ? daysOff(userMessage) : []
  const daysLeftOut = [...offNow, ...(pending || revised ? String((pending || pendingReview).originalRequest).split('\n').flatMap(daysOff) : [])
    .filter(day => !new RegExp(`\\b${day}\\b`).test(norm(userMessage)))]
  const isOff = (date, days) => !!date && days.some(day => date === { hoy: dateContext?.todayISO, manana: dateContext?.tomorrow, 'pasado manana': dateContext?.dayAfter }[day] || weekdayName(date) === day)
  // «Planea mi día», con lo de Todoist adelante: las horas las propone Focus, no la persona.
  const linkedPlan = !!connected?.items.length && asksPlan(String(userMessage)) && incoming.some(a => plainObject(a) && lend(a))
  const plansIt = !!pending || revised || !!row || !isLate && planningIntent(scope) || plans || linkedPlan || !!advice && !advice.concrete, planning = plansIt || !!routine1
  // Una rutina que dictó entera se guarda, como cualquier otro pedido; si las horas las puso Focus, se muestra antes.
  const showsFirst = plansIt || !!routine1 && mode === 'proposal'
  const previousUser = scope !== userMessage ? clarificationThread(history).join(' ') : null
  const captureText = previousUser ? confirmedPendingOffer(userMessage, history) ? previousUser : `${previousUser} ${userMessage}` : userMessage
  let capture = !planning ? personalCaptureEvidence(userMessage, dateContext) || personalCaptureEvidence(captureText, dateContext) : null
  // «El sábado voy a la playa» → «salgo a las 8»: el día es el que se venía hablando.
  const threadDate = !several && scope !== userMessage && validCivilDate(incoming[0]?.dateISO) && incoming[0].dateISO > (dateContext?.todayISO || '')
    && mentionsDay(norm(scope).replace(/\b(?:la|esta) manana\b/g, ' ')) ? incoming[0].dateISO : null
  const conversationalDate = scope !== userMessage ? expectedCivilDate(userMessage, dateContext) || expectedCivilDate(scope, dateContext) || threadDate : null
  if (capture && conversationalDate) capture = { ...capture, dateISO: conversationalDate, source: 'conversation',
    elapsed: conversationalDate < dateContext.todayISO || conversationalDate === dateContext.todayISO && capture.time <= dateContext.currentTime24 }
  // Esa evidencia habla de una sola actividad; en una lista mandan las citas.
  if (several) capture = null
  // Sin día, una hora es la próxima vez que den: si hoy ya pasó, es mañana.
  if (capture?.elapsed && capture.source === 'default_today') capture = { ...capture, dateISO: dateContext.tomorrow, source: 'next_day', elapsed: false }
  // «Sí» to a question naming one clock, inside the user's own open request,
  // supplies that clock and nothing else: titles still come from the user.
  const offeredClock = scope !== userMessage && affirmsOpenRequest(userMessage, history)
    && !tamperedQuestion(String(history.at(-1).content || '').trim()) ? explicitClockEvidence(history.at(-1).content, { clock24: true }) : null
  const answeredHour = !planning && scope !== userMessage && /\ba que hora\b[^?]*\?\s*$/.test(norm(history.at(-1)?.content)) ? explicitClockEvidence(userMessage) : null
  const durationAllowed = planning || !!advice || userMentionedExplicitDuration(scope) || userAskedToBlockTime(scope)
  const discussedTasks = recentlyEditedTaskIds(userMessage, history, tasks)
  const recentEvents = lastDiscussed(events, history, discussedEventIds, dateContext?.todayISO), recentTasks = lastDiscussed(tasks, history)
  // El único del que se venía hablando. La app también manda como «conversado» lo que
  // calza con este mismo mensaje, y eso no dice cuál es: tiene que estar en el chat.
  const soleEvent = recentEvents.length === 1 && history.some(item => groundedTitle(events.find(event => event.id === recentEvents[0])?.title || '', item?.content || '', [])) ? recentEvents[0] : null
  // Ya se le preguntó cuál y contestó: no se pregunta dos veces lo mismo.
  const askedWhich = /\bcual(?:es)?\b|\bte refieres\b|\bo todos los que vienen\b/.test(norm(history.at(-1)?.role === 'assistant' ? history.at(-1).content : '')) && /\?\s*$/.test(history.at(-1).content)
  // «¿Qué tengo mañana?» … «cambia la reunión a las 11»: es la de mañana.
  const asksAbout = [history.findLast(item => item?.role === 'user')?.content || ''].find(text => /[?¿]|^\W*(?:y )?(?:que|cual|cuando|a que hora|tengo algo|hay algo|muestrame)\b/.test(norm(text)))
  const spared = scopeNorm.match(/\b(?:excepto|menos|salvo|pero (?:no|deja\w*))\b(.*)$/)?.[1] || ''
  const wholePeriod = /\b(?:borra|elimina|cancela|quita|saca)\w*\s+(?:me\s+)?lo\s+de(?:l| la| este| esta)?\s+(?:hoy|manana|pasado manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|fin de semana|semana|mes)\b/.test(scopeNorm)
  const bulkEventDate = (wholePeriod || /\b(?:(?:borra\w*|elimina\w*|cancela\w*|quita\w*|saca\w*)\s+(?:me\s+)?(?:todo|todos)|(?:limpi|vaci|despej)\w*)\b/.test(scopeNorm))
    && !/\b(?:solo|pero|si|cuando|semana|mes)\b/.test(scopeNorm) && !namesSeveralDays(scope)
    ? expectedCivilDate(scope, dateContext) : null
  // Pidió ayuda para pensarlo, un plan o una opinión: lo que Focus le contesta vale tanto como los cambios.
  // Va antes de lo que haya que avisar o preguntar, y con una sola pregunta.
  const withAnswer = (note, changes, text = payload.userConfirmationText) => {
    if (!asksAdvice(userMessage) || building) return note
    const own = tidy(besidesReceipt(text), dateContext), told = (/[?¿]/.test(note || '') ? own.replace(/\s*¿[^¿?]*\?\s*$/, '') : own).trim()
    if (told.length < 25 || leaksInstructions(told) || contradictsPlan(told, changes) || note && norm(told).includes(norm(note))) return note
    return [upToSentence(told, 1200), note].filter(Boolean).join(' ')
  }
  // El término lo dijo en otro mensaje, y esas apps lo botan si no lo revisa: mejor un toque que un turno sin hora de salida.
  const losesEnd = () => !isPhoto(userMessage) && actions.some(action => action.event?.endTime) && !appKeepsEnd(answering?.said || userMessage, lastSaid(history), build)
  // Desde la 122 la app guarda el término si el servidor vio que alguien lo dijo, en este mensaje o antes.
  const vouchEnds = proposed => {
    if (build >= 122 && (proposed || userMentionedExplicitDuration(scope) || userAskedToBlockTime(scope) || appKeepsEnd(answering?.said || userMessage, lastSaid(history), 121)))
      for (const action of actions) if (action.event?.endTime) action.event = { ...action.event, endSaid: true }
  }
  // Lo que dura días y quedó como tarea: dónde está, y por qué no en la agenda.
  const wholeText = proposed => wholeDayText((lasted?.made || []).filter(item => actions.some(action => action.type === 'add_task' && action.task.label === withUntil(item.title, item.from, item.to, item.whole))), { proposed, message: String(userMessage), history, context: dateContext })
  // Guarda lo que quedó claro y pregunta solo por lo que falta.
  const keep = question => {
    const proposed = pastOrAmbiguousTime || guessesDay || beyondAdvice || lent || !!twin || !!midnight || showsFirst || destructive || losesEnd() || doubts.size > 0
    vouchEnds(proposed)
    return { reply: proposed ? 'Revisa estos cambios antes de aplicarlos.' : 'Preparé estos cambios para guardarlos en Focus.',
      actions: proposed ? [] : actions, proposed_actions: proposed ? actions : [], mode: proposed ? 'proposal' : 'chat_with_action',
      shouldAskUser: false, confidence: 0.9, requestId: id, smart_actions_blocked: false, smart_actions_message: null,
      follow_up_question: unfinished ? remaining() : [parkedText, wholeText(proposed), offDays?.text, withAnswer(question, actions)].filter(Boolean).join(' ') || null, execution_pending: true, validation: { ok: true, issues: [] }, _dropped: [...new Set(issues)] }
  }
  // «Borra todo lo de esta semana», «elimina todos mis pendientes»: vale lo que eligió
  // la IA, porque la lista completa se muestra y se confirma antes de borrar nada.
  const clearing = /\b(?:limpi|vaci|despej)\w*\b[^.!?]{0,40}\b(?:agenda|calendario|dia|semana|mes|hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|pendientes|tareas|lista)\b/.test(scopeNorm)
  const everything = clearing || wholePeriod || hasExplicitDeleteIntent(scope) && /\b(?:todo|todos|toda|todas|(?:mis|los|las) (?:cosas|eventos|pendientes|tareas|recordatorios|actividades|planes))\b/.test(scopeNorm)
  // «Borra a Ana de todo»: ese «todo» es lo de Ana, no la agenda entera.
  const leaving = everything ? whoLeaves(userMessage) : null
  const kept = title => !!spared && groundedTitle(title, spared, []) || !!leaving && !isNamed(title, leaving)
  // «Borra todo lo que tengo del 4 al 8»: ese tramo, y nada de lo que hay después.
  const bulkSpan = everything && !clearing ? spanSaid(scope, dateContext?.todayISO) : null
  const bulkEventIds = new Set(bulkEventDate || everything ? events.filter(event => (bulkSpan ? event.date >= bulkSpan.from && event.date <= bulkSpan.to : bulkEventDate ? event.date === bulkEventDate : inBulkPeriod(event.date, scopeNorm, dateContext)) && !kept(event.title)).map(event => event.id) : [])
  const bulkTaskIds = new Set(everything ? tasks.filter(task => (!bulkEventDate || task.date === bulkEventDate) && !kept(task.label)).map(task => task.id) : [])
  const actions = []
  const questions = []
  let destructive = false
  let beyondAdvice = false
  // Algo de esto salió de un elemento conectado: nunca se guarda sin que la persona lo confirme.
  let lent = unclear || !!connected && citesApp((accepted || confirmedPendingOffer(userMessage, history)) && history.at(-1)?.content), lentNote = null
  const lentFrom = new Set()
  let pastOrAmbiguousTime = false, guessesDay = false
  const openBlocks = pending ? pendingProposalSchedules(pending, events) : []
  let ringing = null
  const standing = [], rhythms = [], advisedIDs = new Set(), once = justOnce(String(userMessage), events, dateContext)
  let onIt = null, onTop = null, noticeAt = null, fromThen = null, onlyThat = null
  const doing = []
  const looseDays = (event, dates) => { for (const date of dates) if (![...actions, ...nextDates].some(other => other.type === 'add_event' && other.event.date === date && other.event.time === event.time && activityNorm(other.event.title) === activityNorm(event.title))) nextDates.push({ type: 'add_event', event: { ...event, date } }) }
  // «Las cuerdas las compro después»: no pidió cambiarle nada, y la IA ya le contestó. No hay que preguntarle qué quiere cambiar.
  const nothingAsked = own => !hasExplicitEditIntent(own) && !!bounded(payload.userConfirmationText, 1200) && !claimsDone(payload.userConfirmationText)
  let twin = null, otherAlarm = null, saved = null, repeated = 0, guardQuestion = null, midnight = null, unsaved = false, repeating = null, nextDay = null, openEnd = null, leftover = null, follows = departure && !departure.asked ? departure : null
  // En una lista se pregunta solo por lo de ese día; lo demás sigue su curso.
  const dayTrouble = text => {
    const impossible = dateContext?.todayISO ? impossibleDate(text, dateContext.todayISO) : null
    const question = impossible ? `El ${impossible} no existe. ¿Qué día quieres que sea?` : dateContext?.todayISO ? weekdayMismatch(text, dateContext.todayISO) : null
    return question ? { code: impossible ? 'impossible_date' : 'weekday_date_conflict', question } : null
  }
  const badDay = dayTrouble(userMessage)
  const troubled = badDay && several ? incoming.filter(a => dayTrouble(phraseOf(a?.sourceText, scope)?.phrase)) : []
  const fingerprints = new Set()
  const plannedSchedules = []
  const failed = []
  const nextDates = []
  const keptTasks = []
  let spaced = null, hourly = null
  const rule0 = action => ruled.rules.get(action.targetEventId)
  const startOf24 = event => { const at = startMinutes(event); return at === null ? null : `${String(Math.floor(at / 60)).padStart(2, '0')}:${String(at % 60).padStart(2, '0')}` }
  /** «Inglés martes y jueves» es de todas las semanas; «prueba martes y jueves» o «puedo martes y jueves», no. */
  const routine = (text, a) => mode !== 'proposal' && !plan && !planning && !oneOff.test(norm(`${a.title} ${text}`)) && !/\b(?:puedo|podria|podemos|libres?|disponib\w*|acomoda|sirven?|hoy|pasado manana)\b|(?<!\b(?:la|esta|de|en) )\bmanana\b/.test(norm(text))
  /** Los días que escribió la IA para lo mismo y a la misma hora. */
  const datesOf = a => incoming.filter(other => other?.type === a.type && other.time === a.time && validCivilDate(other.dateISO) && activityNorm(other.title || '') === activityNorm(a.title || '')).map(other => other.dateISO)
  /** «Del 9 al 16»: `how.answered`, si la hora la contestó aparte; `how.told`, solo si además dijo cada cuánto. */
  const spanOf = (text, a, rule, how = {}) => !dateContext?.todayISO || !validClockTime(a.time) || !rule && how.told ? null : eachDay(text, a, { today: dateContext.todayISO, now: dateContext.currentTime24, rule, dates: datesOf(a), answered: !!how.answered, whole: how.answered ? '' : scope })
  /** Cómo se repite según lo que dijo, desde cuándo y hasta cuándo. `strict`: es una cosa entre varias. `how.also`: donde dijo hasta cuándo, si lo contestó después. */
  const recurrenceFor = (text, a, strict = false, how = {}) => {
    const dated = validCivilDate(a.dateISO) && a.time !== undefined, plain = routine(text, a)
    // «Los martes y jueves», y a veces la IA cae un día corrida (el jueves 31 como viernes 1): si ya anotó lo mismo a esa
    // hora otro de los días que dijo, es la misma serie y no una actividad suelta el viernes.
    const slipped = () => incoming.some(other => other !== a && other?.type === a.type && other.time === a.time && activityNorm(other.title || '') === activityNorm(a.title || ''))
      ? [-1, 1].map(days => repeatSaid(text, addCivilDays(a.dateISO, days), { strict, plain })).find(rule => rule?.pattern === 'weekly' && rule.weekdays.length > 1) || null : null
    const every = dated ? repeatSaid(text, a.dateISO, { strict, plain }) || slipped() : null, span = dated ? spanOf(text, a, every, how) : null, rule = every || span?.rule
    if (!rule) return null
    // «Inglés los martes y jueves» a horas distintas: cada día la suya.
    if (rule.weekdays?.length > 1 && incoming.some(other => /^create_/.test(other?.type || '') && other !== a && other.time && other.time !== a.time && validCivilDate(other.dateISO)
      && activityNorm(other.title || '') === activityNorm(a.title || '') && rule.weekdays.includes(weekdayNames.indexOf(weekdayName(other.dateISO))))) rule.weekdays = [weekdayNames.indexOf(weekdayName(a.dateISO))]
    const startDate = span?.from || firstDay(rule, { date: a.dateISO, time: a.time, text, context: dateContext, whole: scope }), end = span ? { until: span.to } : endSaid(text, startDate, dateContext?.todayISO) || (how.also ? endSaid(how.also, startDate, dateContext?.todayISO) : null)
    if (end?.unclear && !a.targetEventId) openEnd = 'said'
    const { weekdays, ...rest } = rule
    return Object.defineProperties({ ...rest, ...(weekdays ? onDays(weekdays) : {}), startDate, ...(end?.until ? { until: end.until } : end?.count ? { count: end.count } : {}) }, { said: { value: saidRule(rule), enumerable: false }, span: { value: span, enumerable: false } })
  }
  // «Regar las plantas todos los lunes» y, tres mensajes después, «¿y las plantas?, a las 8»: los días ya los había dicho.
  const toldBefore = (a, names) => saysADay(userMessage) || /\b(?:solo|solamente|una vez|esta vez|no)\b/.test(norm(userMessage)) || events.some(event => sameActivity(event.title || '', a.title || '')) ? null
    // «Voy al gimnasio todos los lunes» lo cuenta; «quiero dejar anotado regar las plantas todos los lunes» lo pide.
    : history.filter(item => item?.role === 'user' && createIntent(item.content)).slice(-5).reverse().flatMap(item => ownStretches(a.title, [...names, ...events.map(event => event.title || ''), ...otherNames(a.title, item.content, history)], item.content))
      .find(text => !/\b(?:no|ya no)\b/.test(norm(text)) && recurrenceFor(text, a, false, { answered: true })) || null
  // «La basura era martes y viernes»: la IA corrige la que está y crea la otra aparte. Es una sola, que ahora se repite.
  const begins = !forever || planning ? [] : incoming.flatMap(a => {
    const original = a?.type === 'edit_event' ? events.find(event => event?.id === a.targetEventId) : null, time = original && (a.time || startOf24(original))
    const rule = original && !original.repeats && validCivilDate(original.date) ? recurrenceFor(norm(phraseOf(a.sourceText, scope)?.phrase || scope).replace(ofThose, ' '), { ...a, title: original.title, dateISO: original.date, time }, false, { told: true }) : null
    return rule ? [{ title: original.title, rule, time }] : []
  })
  const covered = a => /^create_(?:event|reminder)$/.test(a?.type || '') && validCivilDate(a.dateISO) && begins.some(({ title, rule, time }) => sameActivity(title, a.title || '') && (!a.time || clockMinutes(a.time) === clockMinutes(time))
    && (rule.pattern === 'daily' || !!rule.weekdays?.includes(weekdayNames.indexOf(weekdayName(a.dateISO)))))
  const alreadyListed = (label, date) => [...tasks.filter(task => !task.done), ...actions.map(action => action.task)].some(task => task?.date === date && activityNorm(task.label) === activityNorm(label))
  const newTask = (label, priority, date = null) => ({ type: 'add_task', task: { label, priority: priority || 'Media', category: taskShelf(date, dateContext?.todayISO), linkedEventId: null, parentTaskId: null, date: date || null } })
  const repeatOn = (dates, action) => {
    for (const date of dates.slice(1)) if (!action.task || !alreadyListed(action.task.label, date)) {
      nextDates.push(action.task ? newTask(action.task.label, action.task.priority, date) : { type: 'add_event', event: { ...action.event, date } })
    }
    spaced = dates
  }
  for (const [index, original] of (planning ? makeRoom(incoming, { events, dateContext, kept: pendingProposalSchedules(pending || pendingProposal, events),
    said: [(pending || pendingReview)?.originalRequest, ...history.filter(item => item?.role === 'user').slice(-3).map(item => item.content), userMessage].filter(Boolean).join('\n'), fixed: a => !!a.routine || !!lend(a)?.at || !pending && !!alreadyPlaced(a, events) }) : justBefore(leavingSoon(pastMidnight(inSpokenOrder(incoming, userMessage, dateContext), userMessage), events, dateContext), events, dateContext)).entries()) {
    if (covered(original)) continue
    let a = original
    if (a?.otherHalf) nextDay ||= `Si es a las ${a.otherHalf}, dímelo y lo cambio.`
    const reject = code => { issues.push(code); failed.push({ action: original, code }) }
    // Un bloque que ya está en la propuesta de la pantalla, y sigue igual, no necesita que el mensaje lo pida otra vez.
    const asOpen = a?.type === 'create_event' && openBlocks.some(block => !block.id && activityNorm(block.title) === activityNorm(a.title) && block.date === a.dateISO && clockMinutes(block.time) === clockMinutes(a.time))
    const doubt = code => !asOpen && !original?.inRow && !original?.routine && unsure(code, reject), doubted = new Set(doubts)
    // Ya estaba así: se dice, y no hay que confirmar por eso lo demás que pidió.
    const stays = item => { saved ||= item; standing.push(item); repeated++; for (const code of [...doubts]) if (!doubted.has(code)) doubts.delete(code) }
    let birthday = null
    if (a?.type === 'routine_change') { destructive ||= a.change.type === 'delete_event'; actions.push({ ...a.change, ...(id ? { actionId: `${id}:${index}` } : {}) }); continue }
    if (a?.type === 'routine_standing') { saved ||= a.event; standing.push(a.event); repeated++; continue }
    if (a?.type === 'off_holiday') { destructive = true; actions.push({ type: 'delete_event', id: a.targetEventId, ...(id ? { actionId: `${id}:${index}` } : {}) }); continue }
    if (a?.type === 'complete_event') { actions.push({ type: a.targetTaskId ? 'complete_task' : 'complete_event', id: a.targetTaskId || a.targetEventId, done: a.done !== false, ...(id ? { actionId: `${id}:${index}` } : {}) }); continue }
    if (!plainObject(a) || !NOVA_ACTION_TYPES.includes(a.type)) { reject('invalid_action'); continue }
    if (!['high', 'medium', 'low'].includes(a.confidence)) { reject('invalid_confidence'); continue }
    if (a.type === 'chat_only') continue
    // «Donde siempre» no dice dónde: recordarlo no le sirve a nadie.
    if (a.type === 'save_memory' && /\b(?:de|donde|como) siempre\b/.test(norm(a.memoryValue))) { unsaved = true; continue }
    if (a.type === 'clarify') {
      const q = a.title || payload.clarificationQuestion
      if (bounded(q, 400)) questions.push(q)
      else reject('missing_clarification')
      continue
    }
    // La IA escribe «crear», sin nombre y apuntando a una que ya está: es cambiar esa.
    if (/^create_/.test(a.type) && !a.title?.trim()) {
      if (tasks.some(task => task.id === a.targetTaskId && !task.done)) a = { ...a, type: 'edit_task', title: '' }
      else if (events.some(event => event?.id && event.id === a.targetEventId)) a = { ...a, type: 'edit_event', title: '', category: null }
    }
    // «Saco la basura altiro y después me tomo la pastilla a las 9»: lo va a hacer, y ya está anotado. Ni se da por hecho ni se repite.
    const about = pending || pendingReview || isPhoto(userMessage) || advice?.concrete ? null : aboutToDo(a, { message: String(userMessage), history, events, tasks, context: dateContext })
    if (about) { doing.push(about); repeated++; continue }
    // Las tareas de la propuesta van aparte: el ajuste mira solo los horarios.
    if (pending && a.type === 'create_task' && inReview(a, pendingReview?.actionLabels || [], events, tasks)) {
      keptTasks.push(newTask(a.title.trim(), a.priority, a.dateISO)); continue
    }
    if (revised && /^delete_/.test(a.type) && inReview(a, pendingReview.actionLabels, events, tasks)) {
      destructive = true
      actions.push({ type: a.type, id: a.targetEventId || a.targetTaskId, ...(id ? { actionId: `${id}:${index}` } : {}) }); continue
    }
    // En un plan, o con «dale» a «hazlo hoy de 16:00 a 18:00».
    const given = (planning || advice) && timesTask(a) ? tasks.find(task => task?.id === a.targetTaskId && !task.done) : null
    // Pidió repartir sus pendientes: esa es la prueba, aunque la IA cite el nombre de la tarea.
    if (given) a = { ...a, ...(plan ? { sourceText: asked } : {}), type: 'create_event', targetTaskId: null, title: given.label, subtitle: null, category: null, reminderOffsetMinutes: null, alert: null,
      durationMinutes: spanFrom(a.time, `${advice?.thread || ''}\n${payload.userConfirmationText || ''}`) || 30 }
    if (pending && !['create_event', 'create_reminder', 'edit_event'].includes(a.type) && doubt('pending_proposal_non_calendar_action')) continue
    // «Estudiar inglés los lunes y jueves en la tarde»: duda, pero solo de la hora, y ya la pregunta. Al pensarlo otra vez se perdían los días.
    const onlyItsHour = /^create_/.test(a.type || '') && !a.time && validCivilDate(a.dateISO) && payload.needsClarification === true && /\bhora\b/.test(norm(payload.clarificationQuestion))
    // «Saca solo la repetición», de algo que está una sola vez: no hay nada que sacar, y se le dice.
    if (once && a.type === 'delete_event' && speaksOfRepeating(a.sourceText) && (a.targetEventId === once.id || !events.some(event => event?.id === a.targetEventId))) { saved ||= once; standing.push(once); repeated++; continue }
    if (a.confidence === 'low' && !onlyItsHour && doubt('low_confidence')) continue
    // Lo que dijo de esta cosa y no de las demás. En un mensaje corto es todo el mensaje.
    const said = pending || advice || !several && temporalClauses(scope).length < 3 ? null : phraseOf(a.sourceText, scope)
    const own = said?.phrase || scope
    // «Se demora 20 minutos, avísame»: esa hora está dicha, contada desde ahora.
    const isDue = action => [own, scope].some(text => ringsIn(action, text, dateContext, [...events, ...tasks]))
    // «Déjala mañana a las 10 y sin repetición» no habla de avisos, y la IA le quitaba el que tenía.
    if (a.alert === 'none' && !aboutAlerts.test(norm(`${own} ${userMessage} ${norm(userMessage).length <= 40 ? lastSaid(history) : ''}`))) a = { ...a, alert: null }
    // «Estamos viendo la posibilidad de comprar un terreno, averíguame…»: averiguar no es una duda.
    if (!isErrandKey(a.memoryKey) && speculative(own === scope ? userMessage : own) && doubt('speculative_intent')) continue
    // «Borra la de las 20:15», y hay otra igual a las 20:00: la hora dice cuál, aunque la IA haya puesto la otra.
    const byHour = planning || series || ruled.rules.get(a.targetEventId) ? null : namedByHour(a, own, events)
    if (byHour && byHour.id !== a.targetEventId) a = { ...a, targetEventId: byHour.id }
    // «Faltan las otras horas», y la IA repite en el plan una que ya está: no va dos veces.
    const placed = planning && !pending && !oneMore.test(norm(own)) ? alreadyPlaced(a, events) : null
    if (placed) { saved ||= placed; standing.push(placed); repeated++; continue }
    // «Sí, agéndalo así», y el orden que propuso Focus le cambia la hora a algo que ya está ese día: se mueve, no se anota otra vez.
    const settledBefore = !planning && advice?.concrete && a.type === 'create_event' && a.time && !oneMore.test(norm(advice.text)) ? events.filter(event => event?.id && !event.done && !event.completed && !event.cancelled && !event.repeats && event.date === a.dateISO && activityNorm(event.title).trim() === activityNorm(a.title || '').trim()) : []
    if (settledBefore.length === 1 && startMinutes(settledBefore[0]) !== null && startMinutes(settledBefore[0]) !== clockMinutes(a.time) && adviceSays(advice, a.dateISO, a.time, dateContext) && !advice.clocks.includes(startMinutes(settledBefore[0])))
      a = { ...a, type: 'edit_event', targetEventId: settledBefore[0].id, title: '', subtitle: null, category: null, alert: null, reminderOffsetMinutes: null }
    // «Déjame despertar a las 9 nomás y parto el trabajo a esa hora», y ya despierta a las 9: esa parte no cambia nada. La IA la
    // citaba con otras palabras y por eso todo quedaba esperando un permiso.
    const was = several && !planning && !rule0(a) && a.type === 'edit_event' && a.time && !a.title?.trim() && !a.subtitle?.trim() && !a.place && !(a.reminderOffsetMinutes > 0) && !(a.durationMinutes > 0) ? events.find(event => event?.id === a.targetEventId) : null
    if (was && startMinutes(was) === clockMinutes(a.time) && (!a.dateISO || a.dateISO === was.date) && (!a.alert || a.alert === (was.alarm ? 'alarm' : 'notification')) && saysClock(String(userMessage), a.time)) { saved ||= was; standing.push(was); repeated++; continue }
    // «Cambia la alarma a las 8»: ya era una alarma, solo cambia la hora.
    if (a.type === 'edit_event' && a.alert === 'alarm' && (a.time || a.dateISO) && events.find(event => event?.id === a.targetEventId)?.alarm) a = { ...a, alert: null }
    // «Quita la alarma» de algo que es solo eso la borra: no queda como un aviso más.
    if (a.type === 'edit_event' && ['none', 'notification'].includes(a.alert) && !a.time && !a.dateISO
      && events.some(event => event?.id === a.targetEventId && event.alarm && onlyRings(event.title))) a = { ...a, type: 'delete_event', alert: null }
    // «No me pongas alarma para el gimnasio» pide justo ese cambio.
    if (!['none', 'notification'].includes(a.alert) && negatedAction(userMessage, a.type, a.targetEventId && events.find(event => event?.id === a.targetEventId)?.title || a.title || tasks.find(task => task?.id === a.targetTaskId)?.label, a.sourceText,
      span => saidForOtherDay(span, a.dateISO || events.find(event => event?.id === a.targetEventId)?.date, dateContext))) { reject('negated_mutation'); continue }
    // En un plan, con hora y sin día: falta decidirlo, no es una fecha que no exista.
    if (plan && mode === 'proposal' && a.time && !a.dateISO) { reject('planned_without_date'); continue }
    if (a.dateISO != null && !validCivilDate(a.dateISO)) { reject('invalid_date'); continue }
    if (a.time != null && !validClockTime(a.time)) { reject('invalid_time'); continue }
    // La prioridad en otras palabras vale igual, y una que no se entiende no bota lo demás.
    if (a.priority != null) a = { ...a, priority: { alta: 'Alta', high: 'Alta', urgente: 'Alta', media: 'Media', medium: 'Media', normal: 'Media', baja: 'Baja', low: 'Baja' }[norm(a.priority)] || null }
    if (Number.isInteger(a.durationMinutes)) a = { ...a, durationMinutes: hoursNotMinutes(a.durationMinutes, `${scope}\n${pending?.originalRequest || ''}`) }
    if (a.durationMinutes != null && (!Number.isInteger(a.durationMinutes) || a.durationMinutes < 0 || a.durationMinutes > 1440)) {
      reject('invalid_duration'); continue
    }
    if (Number.isInteger(a.reminderOffsetMinutes) && a.reminderOffsetMinutes < 0) a = { ...a, reminderOffsetMinutes: reminderBefore(a.reminderOffsetMinutes, scope) }
    // «Se atrasó 20 minutos»: la cuenta la hace el servidor, no el modelo.
    // «Y también una hora antes», leído como aviso, no mueve la actividad.
    const notice = a.type === 'edit_event' && a.reminderOffsetMinutes != null && !a.time && !/\b(?:atras|retras|corr|posterg|aplaz|pospon|pospus|adelant)\w*/.test(scopeNorm)
    // «Ambos una hora más tarde», «córrelos media hora»: cada uno desde su propia hora.
    const allMoved = several && incoming.every(other => other?.type === 'edit_event' && !other.dateISO) && (picked?.size > 1 || /\b(?:amb[oa]s|l[oa]s (?:dos|tres|cuatro|cinco)|tod[oa]s?|[a-z]{3,}l[oa]s)\b/.test(norm(String(userMessage))) || meansEveryAlarm(String(userMessage)) && incoming.every(other => onlySounds(events.find(event => event?.id === other.targetEventId)?.title)))
    const shift = a.type === 'edit_event' && !notice && (!several || allMoved) && !planning && !clockMentions(scope).length ? shiftMinutes(answering?.later && a.targetEventId === answering.id ? `se atraso ${scope}` : scope) : null
    // La IA repite la hora que ya tenía cuando cambia cuánto dura: no es una hora nueva, y nadie la dijo.
    const sameHour = a.type === 'edit_event' && a.time && a.durationMinutes > 0 && !planning && shift === null && clockMinutes(a.time) === startMinutes(events.find(event => event?.id === a.targetEventId) || {})
    if (sameHour && (!saysStart(scope, a.time) || a.durationMinutes > 0 && saysEnd(scope, a.time, a.durationMinutes))) a = { ...a, time: null }
    if (shift !== null) {
      const from = clockMinutes(String(events.find(event => event?.id === a.targetEventId)?.time || '').split(/\s+-\s+/)[0]), to = from + shift
      if (from !== null && to >= 0 && to < 1440) a = { ...a, dateISO: null, time: `${String(Math.floor(to / 60)).padStart(2, '0')}:${String(to % 60).padStart(2, '0')}`, durationMinutes: 0 }
    }
    const before = !several && !planning ? beforeLastChange(a, userMessage, history, discussedEventIds, dateContext) : null
    if (before) a = { ...a, ...before, durationMinutes: 0, subtitle: null }
    if (a.reminderOffsetMinutes != null && (!Number.isInteger(a.reminderOffsetMinutes) || a.reminderOffsetMinutes < 0 || a.reminderOffsetMinutes > 10080)) {
      reject('invalid_reminder'); continue
    }
    if (a.subtitle != null && !bounded(a.subtitle, 300, true)) { reject('invalid_subtitle'); continue }
    // Un lugar que no dijo, o que no está en un mapa, sobra: la actividad se guarda igual.
    if (/^create_/.test(a.type) && setsAside.test(a.title || '')) { const own = a.title.replace(setsAside, ''); a = { ...a, title: own.charAt(0).toUpperCase() + own.slice(1) } }
    const heard = [userMessage, scope, ...history.slice(-4).map(item => item?.content)].join(' '), spot = /^(?:create_(?:event|reminder)|edit_event)$/.test(a.type) ? remoteSpot(a.place, heard) || spokenSpot(a.place, heard) : null
    a = { ...a, place: namedPlace(a.place, heard) }
    // «En mi casa»: no está en un mapa, así que va como detalle. Antes se perdía.
    if (spot && ![a.title, a.subtitle].some(text => norm(text).includes(norm(spot).replace(/^(?:en (?:(?:el|la|los|las|mi|tu|su|un|una) )?|por )/, '')))) {
      const known = events.find(event => event?.id === a.targetEventId)?.subtitle, rest = a.subtitle?.trim() || String(known || '').split(' · ').filter(part => part && !/^en |^por (?:videollamada|tel[eé]fono|whatsapp|zoom|google meet|teams|skype)$/i.test(part)).join(' · ')
      a = { ...a, spot, subtitle: [spot, rest].filter(Boolean).join(' · ').slice(0, 300) }
    }
    if (reminderInstruction.test(a.title) || reminderInstruction.test(a.subtitle || '')) {
      reject('instruction_leaked_into_content'); continue
    }
    const datedAction = ['create_event', 'create_reminder', 'create_task', 'edit_event', 'edit_task'].includes(a.type)
    if (datedAction && badDay && (!troubled.length || troubled.some(other => other === incoming[index] || other.dateISO === a.dateISO && !namesDay(own, a.dateISO, dateContext)))) {
      reject(badDay.code); guardQuestion = badDay.question; continue
    }
    if (datedAction && usesSupersededClock(!several ? userMessage : a.sourceText, a.time)) {
      reject('superseded_time'); guardQuestion = 'Me diste dos horas distintas. ¿Cuál es la definitiva?'; continue
    }
    const creating = ['create_event', 'create_reminder', 'create_task'].includes(a.type)
    // «La basura a las 9, lo otro después te digo»: eso otro todavía no se anota, y menos con la hora de la basura.
    if (creating && saysLater.test(norm(userMessage)) && !groundedTitle(a.title || '', userMessage, [])) continue
    // «Parto con el boceto ahora», y ese pendiente ya está: cuenta lo que va a hacer.
    if ((creating || a.type === 'edit_task') && !planning && startingNow.test(scopeNorm) && !/\b(?:anot|agend|recuerd|acuerd|avis|pon(?!go\b|erme\b)|cre|deja|agreg|program|guard)\w*\b/.test(norm(own)) && (!a.time || Math.abs(clockMinutes(a.time) - clockMinutes(dateContext?.currentTime24)) <= 5)) {
      const underway = a.type === 'edit_task' ? tasks.find(task => task.id === a.targetTaskId && !task.done) : tasks.find(task => !task.done && sameActivity(task.label, a.title || '')) || events.find(event => event?.date === dateContext?.todayISO && sameActivity(event.title, a.title || ''))
      if (underway && startingNow.test(norm(said?.phrase || own))) { saved ||= underway; if (underway.label) onIt ||= underway.label; standing.push(underway); repeated++; continue }
    }
    // «Después me pongo con el logo del miércoles a las 12»: es la entrega que ya está ese día a esa hora.
    const meant = a.type === 'create_event' && !planning && !createIntent(own) ? namesSaved(a, own, events, dateContext) : null
    if (meant) { saved ||= meant; standing.push(meant); repeated++; continue }
    // Le preguntó la hora y la dijo («tipo 5 de la tarde»), y la IA repite el pedido sin ella.
    if (creating && !a.time && a.dateISO && answeredHour && incoming.filter(other => /^create_/.test(other?.type || '') && !other.time).length === 1) a = { ...a, type: a.type === 'create_event' ? a.type : 'create_reminder', time: answeredHour }
    // «¿Y las plantas?, a las 8 igual», y la basura era a las 8 de la mañana.
    const half = !planning && a.time && (creating || a.type === 'edit_event') ? sameHalf(a.time, own, history) : null
    if (half) a = { ...a, time: half }
    // «Mañana a las 9 cena con Paula», leído como las nueve de la mañana.
    if (!planning && validClockTime(a.time) && (creating || a.type === 'edit_event') && clockMinutes(a.time) >= 300 && clockMinutes(a.time) < 720 && /^cen(?:a|ar)\b/.test(norm(a.title || targetOf(a))) && saysClock(own, a.time) && !explicitClockEvidence(own)) {
      a = { ...a, time: `${String(Math.floor(clockMinutes(a.time) / 60) + 12).padStart(2, '0')}:${String(clockMinutes(a.time) % 60).padStart(2, '0')}` }
    }
    const early = !planning && a.time && !explicitClockEvidence(own) && (creating || a.type === 'edit_event') ? beforeTrip({ ...a, dateISO: a.dateISO || events.find(event => event?.id === a.targetEventId)?.date }, a.title || targetOf(a), events) : null
    if (early) a = { ...a, time: early }
    a = keepsNotices(a)
    // Nadie pidió anotar algo de un día que ya pasó: la IA lo piensa otra vez, y si insiste se pregunta.
    if (creating && !isPhoto(userMessage) && isGone(a, scope, dateContext, tellsPast)) {
      guardQuestion = `¿Para qué día es «${String(a.title || '').trim().slice(0, 60) || 'eso'}»?`
      if (!doubt('past_date')) reject('past_date')
      continue
    }
    let loan = datedAction ? lend(a, a.title || targetOf(a)) : null
    // «Mañana dentista a las 11», y un detalle sacado de un correo que no nombró: sobra.
    if (loan?.onlyDetail && !loan.asked) { a = { ...a, subtitle: null }; loan = null }
    if (loan) { lent = true; lentFrom.add(loan.item.source) }
    if (loan && planning) a = { ...a, sourceText: asked }
    // «Agenda lo del correo de la clínica»: el título, el día y la hora los pone el correo.
    // Se comparan con él y no con las palabras de la persona; igual queda por confirmar.
    if (loan && creating && !planning) {
      if (!bounded(a.title, 120) || genericTitle.test(a.title.trim())) { reject('invalid_title'); continue }
      if (a.type === 'create_task' && a.time) a = loan.timed && a.dateISO && !/\b(?:tareas?|pendientes?)\b/.test(scopeNorm) ? { ...a, type: 'create_event' } : { ...a, time: null }
      let action
      if (a.type === 'create_task') {
        const same = tasks.find(task => !task.done && sameActivity(task.label, a.title))
        if (same) { saved ||= same; standing.push(same); repeated++; continue }
        action = newTask(a.title.trim(), a.priority, a.dateISO)
      } else {
        if (!a.dateISO) { reject('missing_event_schedule'); guardQuestion = '¿Qué día es?'; continue }
        // Nadie dijo la hora, ni la persona ni el correo: se pregunta.
        if (!a.time || !loan.timed && !loan.clocks.any) { reject('missing_exact_time'); continue }
        if (dateContext?.tz && !civilTimeOccurrences(a.dateISO, a.time, dateContext.tz)) { reject('nonexistent_civil_time'); continue }
        if (!loan.timed && doubt('explicit_time_conflict')) continue
        const same = events.find(event => event?.date === a.dateISO && !event.done && !event.completed && !event.cancelled
          && startMinutes(event) === clockMinutes(a.time) && (sameActivity(event.title, a.title) || sameThing(event.title, loan)))
        if (same) { saved ||= same; standing.push(same); repeated++; continue }
        const event = newEvent(a, { reminder: a.type === 'create_reminder' || onlyRings(a.title), own: scope, ends: true, context: dateContext, history })
        twin ||= sameDayTwin(event, events)
        action = { type: 'add_event', event }
      }
      if (!loan.dated && doubt('date_changed_intent')) continue
      if (!loan.timed || !loan.dated) lentNote = 'Revisa bien el día y la hora: no me quedaron del todo claros en lo que leí.'
      const fingerprint = createHash('sha256').update(JSON.stringify(action)).digest('hex')
      if (fingerprints.has(fingerprint)) continue
      fingerprints.add(fingerprint)
      actions.push({ ...action, ...(id ? { actionId: `${id}:${index}` } : {}) }); continue
    }
    // Para cambiar algo guardado con datos de otra app, tiene que haberla nombrado.
    const borrowed = !!loan?.app
    const source = norm(a.sourceText)
    const shortConfirmation = source === norm(userMessage) && scope !== userMessage && affirmsOpenRequest(userMessage, history)
    if ((!source || (source.length < 3 && !/^[ap]m$/.test(source) && !shortConfirmation && !advice)) && doubt('missing_intent_evidence')) continue
    const quoted = scopeNorm.includes(source) || (advice || answering?.creates) && creating && quoteMatch(a.sourceText, `${advice?.thread || answering.evidence}\n${scope}`) ? 'literal' : quoteMatch(a.sourceText, scope)
    if ((!quoted || quoted === 'reordered' && !creating) && doubt('missing_intent_evidence')) continue
    // Una cita desordenada prueba que la actividad se pidió, pero no qué hora o
    // día le corresponde: esos datos se comprueban contra el mensaje completo.
    const evidenceText = !several || advice ? scope : quoted === 'literal' ? a.sourceText : scope
    const recentDateCorrection = scope !== userMessage && incoming.length === 1 ? expectedCivilDate(userMessage, dateContext) : null
    // Una cita que abarca varias actividades no dice a cuál pertenece la espera.
    let relative = (several && temporalClauses(evidenceText).length > 1 ? null : relativeDepartureSchedule(evidenceText, dateContext))
      || (!several && scope !== userMessage ? relativeDepartureSchedule(userMessage, dateContext) : null)
    if (relative && a.time && validClockTime(a.time) && saysClock(evidenceText, a.time)) relative = null
    if (creating && !planning && a.type !== 'create_task' && a.time) {
      // «En 1 hora más» es aritmética, no interpretación: la hace el servidor
      // con el reloj del teléfono y el modelo solo decide la actividad.
      if (!relative && !saysClock(evidenceText, a.time)) {
        const near = relativeSchedules(evidenceText, dateContext).filter(item => a.dateISO
          && Math.abs(instant(item.dateISO, item.time) - instant(a.dateISO, a.time)) <= 20 * 60_000)
        const only = relativeSchedules(evidenceText, dateContext)
        relative = near.length === 1 ? near[0]
          : only.length === 1 && temporalClauses(evidenceText).length === 1 && !clockMentions(evidenceText).length
            && !/\b(?:antes|despues)\b/.test(norm(evidenceText)) ? only[0] : null
      }
      if (relative) a = { ...a, dateISO: relative.dateISO, time: relative.time }
      const said = relative ? null : explicitClockEvidence(!several ? userMessage : evidenceText)
      // Misma hora de la esfera con AM/PM explícito: gana lo que dijo la persona.
      if (said && a.time.padStart(5, '0') !== said && clockMinutes(a.time) % 720 === clockMinutes(said) % 720) a = { ...a, time: said }
      // Dicho de tarde o de noche, «a las 12 de la noche» y «a la 1» son la noche que viene.
      if (a.dateISO === dateContext?.todayISO && a.time.padStart(5, '0') < '06:00' && (dateContext.currentTime24 >= '12:00' || saysMidnight(evidenceText))
        && !/\bayer\b/.test(scopeNorm)) a = { ...a, dateISO: dateContext.tomorrow }
    }
    if (creating && !planning && !relative && validClockTime(a.time) && dateContext?.currentTime24 && [dateContext.todayISO, dateContext.tomorrow].includes(a.dateISO)) {
      const request = scope === userMessage ? userMessage : `${scope} ${userMessage}`, told = history.filter(item => item?.role === 'user').slice(-2).map(item => item.content)
      // Son las 00:30: «una alarma mañana a las 7 y media» es para despertar, aunque la IA lea las 19:30.
      if ((a.alert === 'alarm' || onlyRings(a.title)) && saidTomorrow && clockMinutes(a.time) >= 960 && saysClock(own, a.time) && !explicitClockEvidence(own)) a = { ...a, time: `${String(Math.floor(clockMinutes(a.time) / 60) - 12).padStart(2, '0')}:${a.time.slice(-2)}` }
      if (a.alert === 'alarm' || onlyRings(a.title)) a = { ...a, ...nextRing(a, request, history, events, dateContext) }
      // «Recuérdame la pastilla a las 10:40»: lo mismo con un aviso, si nadie nombró un día.
      else if (saysClock(request, a.time) && !tellsPast(request) && !/\bvispera\b/.test(norm(request)) && !saysADay([request, ...told].join(' ')) && !namesDay(history.findLast(item => item?.role === 'assistant')?.content || '', dateContext.tomorrow, dateContext)) {
        const asksLater = inAWhile.test(norm([request, ...told].join(' '))), rings = a.type === 'create_reminder' || /\b(?:avis|recuerd|acuerd)[a-z]*\b/.test(norm(own))
        const soon = a.time.padStart(5, '0') > dateContext.currentTime24 || !rings ? null : a.type === 'create_reminder' && dialSoon(a.time, request, 30, dateContext) || (asksLater || !byDay.test(norm(`${a.title} ${own}`)) ? dialSoon(a.time, request, 240, dateContext) : null)
        if (soon?.dateISO === dateContext.todayISO || soon && soon.time < '02:30') {
          // La otra lectura se dice, por si era esa.
          if (!asksLater && !several && Math.abs(clockMinutes(soon.time) - clockMinutes(dateContext.currentTime24)) > 30 && soon.dateISO === dateContext.todayISO) nextDay ||= `Si es mañana a las ${a.time.padStart(5, '0')}, dímelo y lo cambio.`
          a = { ...a, ...soon }
        }
        else if (a.dateISO === dateContext.tomorrow && a.time.padStart(5, '0') > dateContext.currentTime24) a = { ...a, dateISO: dateContext.todayISO }
        // Pasada la medianoche también se dice la otra lectura.
        else if (rings && !several && dateContext.currentTime24 < '05:00' && a.dateISO === dateContext.todayISO && dialSoon(a.time, request, 300, dateContext)?.time === a.time.padStart(5, '0') && !dialSoon(a.time, request, 30, dateContext))
          nextDay ||= `Si es hoy a las ${laterToday(a.time, dateContext)}, dímelo y lo cambio.`
      }
    }
    // «Ahora entro a cerámica», y la clase de hoy ya está, a esa hora o empezada: quedaba otra igual, ahora mismo o mañana.
    const now1 = creating && !planning && a.dateISO === dateContext?.todayISO && validClockTime(a.time) && !oneMore.test(norm(own)) ? events.find(event => event?.id && event.date === a.dateISO && sameActivity(event.title, a.title || '') && !tellsItEnds(a.title, event)
      && (startMinutes(event) === clockMinutes(a.time) ? a.time.padStart(5, '0') < dateContext.currentTime24 : isOn(event, dateContext.currentTime24) && Math.abs(clockMinutes(a.time) - clockMinutes(dateContext.currentTime24)) <= 15)) : null
    if (now1) { saved ||= now1; standing.push(now1); repeated++; continue }
    // «Definir las vacaciones con Ana a las 10:30», dicho a las nueve de la noche, quedaba
    // hoy en la mañana: guardado, pero en una hora que ya pasó, y nadie lo veía.
    // «Hoy fue un día raro, a las 6 tengo dentista»: manda la frase que trae la hora.
    const phrase = creating && validClockTime(a.time) ? clauseAt(own, a.time) : own
    if (creating && !planning && !relative && a.dateISO === dateContext?.todayISO && validClockTime(a.time)
      && a.time.padStart(5, '0') < dateContext.currentTime24 && !tellsPast(phrase)) {
      const later = laterToday(a.time, dateContext)
      // «Parto hoy con el turno de mañana, de 8 a 20», dicho a las nueve: ya empezó. Quedaba hoy de 20:00 a medianoche.
      if (isUnderway(a, [...history.filter(item => item?.role === 'user').slice(-3).map(item => item.content), userMessage].join('. '), dateContext)) { /* Queda a su hora. */ }
      // «Desde hoy, caminar todos los días a las 8», dicho a las nueve: parte mañana a esa hora. Quedaba en la noche, y otra en la mañana.
      else if (/\bdesde hoy\b/.test(norm(phrase)) && /\b(?:todos los dias|cada dia|diari\w*|todas las (?:mananas|tardes|noches)|de lunes a viernes)\b/.test(norm(phrase))) a = { ...a, dateISO: dateContext.tomorrow }
      else if (/\bhoy\b/.test(norm(phrase))) { if (later) a = { ...a, time: later } }
      else if (!saysADay(`${scope} ${userMessage}`)) a = { ...a, dateISO: dateContext.tomorrow }
      else {
        // «Mañana tengo universidad, y a las 6 dentista»: el único día que dijo vale para las dos.
        const day = namesSeveralDays(`${scope} ${userMessage}`) ? null : expectedCivilDate(`${scope} ${userMessage}`, dateContext)
        if (day > dateContext.todayISO) a = { ...a, dateISO: day }
        else if (doubt('past_time')) continue
        else a = { ...a, dateISO: dateContext.tomorrow }
      }
    }
    // Nunca en silencio: si hoy recién pasó, o si también podía ser esta noche, se dice.
    if (creating && !planning && !several && !relative && a.dateISO === dateContext?.tomorrow && validClockTime(a.time) && a.alert !== 'alarm' && !onlyRings(a.title)
      && !saysADay([scope, userMessage, ...history.filter(item => item?.role === 'user').slice(-2).map(item => item.content)].join(' '))) {
      const later = !['salud', 'estudio', 'universidad'].includes(a.category) && !/\b(?:trabaj\w*|clases?|turno|colegio|oficina|desayun\w*)\b/.test(norm(own)) && !explicitClockEvidence(userMessage) ? laterToday(a.time, dateContext) : null
      const ago = clockMinutes(dateContext.currentTime24) - clockMinutes(a.time)
      // «Al dentista hay que llegar 10 minutos antes»: el día es el del dentista.
      nextDay = a.early || beforeSavedEvent(a, scope, events, discussedEventIds) ? null : later ? `Si es hoy a las ${later}, dímelo y lo cambio.` : ago >= 0 && ago <= 180 ? `Quedó para mañana porque las ${a.time.padStart(5, '0')} de hoy ya pasaron.` : null
    }
    // «A las 9 tengo clase, una reunión con Ana y ensayo»: esa hora es de la clase, no de las tres.
    if (a.type === 'create_event' && !planning && validClockTime(a.time) && actions.some(({ event }) => event && event.icon !== 'alarm' && event.date === a.dateISO
      && event.time === to12h(a.time) && !sameActivity(event.title, a.title)) && clockMentions(userMessage).filter(clock => clock % 720 === clockMinutes(a.time) % 720).length === 1) {
      reject('missing_exact_time'); continue
    }
    const closing = creating && !planning ? closingMidnight(evidenceText, a, dateContext) : null
    if (closing) { midnight = { said: weekdayName(addCivilDays(closing, -1)), day: weekdayName(closing), date: closing }; a = { ...a, dateISO: closing } }
    const smallHours = !!a.time && a.time.padStart(5, '0') < '06:00' && (dateContext?.currentTime24 >= '12:00' || saysMidnight(evidenceText)) && a.dateISO === dateContext?.tomorrow
    // «Hoy fue un día raro… el sábado la ayudo»: el día es el de su frase.
    const dayText = !several && said && namesSeveralDays(evidenceText) ? own : evidenceText
    const namedDate = recentDateCorrection || relative?.dateISO
      || ((several || said) && namesSeveralDays(dayText) ? null
        // «Estudiar para la prueba de mañana» fecha la prueba, no el estudio.
        // «Hoy fui al dentista y me dijo que volviera en dos semanas»: el día es ese, y no el de la visita.
        : creating && /\b(?:en|dentro de) (?:\d{1,3}|una?|dos|tres|cuatro|cinco|seis|siete|ocho|diez|quince) (?:dias?|semanas?|mes(?:es)?)\b/.test(norm(dayText)) && !/\bmanana\b/.test(norm(dayText)) ? null
        : expectedCivilDate(creating ? withoutDenied(dayText).replace(/\bde manana\b/g, ' ') : withoutDenied(dayText), dateContext))
    const expectedDate = closing || smallHours && namedDate === dateContext.todayISO ? a.dateISO : namedDate
    if (!planning && ['create_event', 'create_reminder', 'edit_task'].includes(a.type)) {
      const explicitTime = relative ? null : explicitClockEvidence(!several ? userMessage : evidenceText)
      if (creating && several && !relative && a.time && temporalClauses(evidenceText).length === 1 && contradictsClock(evidenceText, a.time) && doubt('explicit_time_conflict')) continue
      if (a.time && explicitTime && a.time.padStart(5, '0') !== explicitTime && doubt('explicit_time_conflict')) continue
      if (capture && !closing && a.dateISO && a.dateISO !== (smallHours && capture.dateISO === dateContext.todayISO ? a.dateISO : capture.dateISO) && doubt('date_changed_intent')) continue
    }
    if (!planning && !advice && !pending && !revised && a.dateISO && !expectedDate && !borrowed && !before && !offNow.length && !(a.time && a.time.padStart(5, '0') < '06:00')
      // «¿A qué hora el domingo?» → «a las 9, para llevarla el lunes»: el día es el de la pregunta.
      && !(clockMentions(userMessage).length && /\?\s*$/.test(lastSaid(history)) && [lastSaid(history), history.findLast(item => item?.role === 'user')?.content].some(text => text && namesDay(text, a.dateISO, dateContext)))) {
      const item = [...events, ...tasks].find(other => other?.id && other.id === (a.targetEventId || a.targetTaskId))
      // Si la fecha que puso la IA la dijo la persona («el 7»), otro día de la semana en el mensaje era de otra cosa.
      if (!saysDate(own, a.dateISO, { context: dateContext, events, from: item?.date, except: item?.id })) a = { ...a, dateISO: weekdaySaid(aboutIt(own, item ? item.title || item.label : a.title, a.time), a.dateISO, dateContext) || a.dateISO }
    }
    const movedFrom = a.type === 'edit_event' && a.dateISO && !planning && !advice && !pending && !revised && !before && !borrowed && dateContext?.todayISO ? events.find(event => event?.id === a.targetEventId) : null
    if (movedFrom?.date && movedFrom.date !== a.dateISO && !saysDate(own, a.dateISO, { context: dateContext, events, history, from: movedFrom.date, except: movedFrom.id }) && onlyItsOwnDay(own, movedFrom.date, a.dateISO, dateContext, [lastSaid(history), ...history.filter(item => item?.role === 'user').slice(-2).map(item => item.content)])) {
      reject('competing_events'); guardQuestion ||= `¿Para qué día ${/\badelant/.test(norm(own)) ? 'adelanto' : 'muevo'} «${String(movedFrom.title).slice(0, 60)}» ${movedFrom.date === dateContext.todayISO ? 'de hoy' : movedFrom.date === dateContext.tomorrow ? 'de mañana' : `del ${accented(weekdayName(movedFrom.date))} ${Number(movedFrom.date.slice(8))}`}?`; continue
    }
    // «Mañana no, el jueves a las once»: nombró los dos y la IA eligió uno.
    // «Mañana tengo prueba, ponme estudiar hoy a las 5»: vale el día que va con esa hora.
    const withItsHour = !!a.time && !!expectedDate && a.dateISO !== expectedDate && temporalClauses(dayText).some(clause => saysClock(clause, a.time) && namesDay(clause, a.dateISO, dateContext) && !namesDay(clause, expectedDate, dateContext))
    if (a.dateISO && expectedDate && a.dateISO !== expectedDate && !withItsHour && !offNow.length && !borrowed && !new RegExp(`\\b${weekdayName(a.dateISO)}\\b`).test(norm(dayText))
      && !(planning && (namesDay(userMessage, a.dateISO, dateContext) || beforeDeadline(userMessage, a.dateISO, dateContext))) && doubt('date_changed_intent')) continue
    // «No, hoy», cuando estaba mañana a las 10:30 y ya son las nueve de la noche: hoy a las 22:30.
    let swapped = false
    if (a.type === 'edit_event' && !planning && !before && shift === null && dateContext?.todayISO && (a.time || a.dateISO) && !tellsPast(own)) {
      const original = events.find(event => event?.id === a.targetEventId), start = startMinutes(original || {}), now = clockMinutes(dateContext.currentTime24)
      // «Es hoy en la noche» no dice otra hora: sigue siendo la misma de la esfera.
      if (a.time && start !== null && a.dateISO === dateContext.todayISO && a.dateISO !== original.date && /\b(?:hoy|esta noche)\b/.test(norm(own)) && !clockMentions(own).length
        && clockMinutes(a.time) % 720 !== start % 720 && !/\b(?:tarde|manana|mediodia|temprano)\b/.test(norm(own))) a = { ...a, time: null }
      const at = a.time ? clockMinutes(a.time) : start, on = a.dateISO || original?.date
      if (original && on === dateContext.todayISO && at !== null && at < now && (original.date !== on || start > now)) {
        const later = laterToday(`${Math.floor(at / 60)}:${String(at % 60).padStart(2, '0')}`, dateContext)
        if (later && !(a.time && explicitClockEvidence(own))) a = { ...a, time: later }
        else if (!a.time) { reject('past_time'); guardQuestion = `Las ${String(Math.floor(at / 60)).padStart(2, '0')}:${String(at % 60).padStart(2, '0')} de hoy ya pasaron. ¿A qué hora lo dejo?`; continue }
      }
      const offered = norm(history.at(-1)?.content).match(/\bsi es hoy a las (\d{2}:\d{2}), dimelo y lo cambio\b/)?.[1]
      swapped = incoming.length === 1 && !!a.time && start !== null && clockMinutes(a.time) % 720 === start % 720 && on === dateContext.todayISO
        && (offered === a.time || !!a.dateISO && namesDay(own, a.dateISO, dateContext))
    }
    if (a.dateISO && a.time && dateContext?.tz) {
      const occurrences = civilTimeOccurrences(a.dateISO, a.time, dateContext.tz)
      if (!occurrences) { reject('nonexistent_civil_time'); continue }
      if (occurrences > 1) pastOrAmbiguousTime = true
    }
    if (a.dateISO && dateContext?.todayISO && (a.dateISO < dateContext.todayISO ||
      (a.dateISO === dateContext.todayISO && a.time && a.time.padStart(5, '0') < dateContext.currentTime24))) pastOrAmbiguousTime = true
    let action
    const targetId = a.targetEventId
    const targetTask = a.targetTaskId
    // «Borra el dentista y el gimnasio»: el verbo de la primera vale para la segunda,
    // salvo que la segunda cuente algo nuevo.
    const asks = verb => verb(own) || own !== scope && verb(scope) && !tellsNew(own)
    if (['edit_event', 'delete_event'].includes(a.type)) {
      if (!eventIds.has(targetId)) { reject('unknown_event'); continue }
      const referencedCorrection = incoming.length === 1 && groundedClockCorrection(a, userMessage, events, discussedEventIds)
      // «No, déjala como estaba»: vuelve a la hora anterior que decía el recibo.
      const undoing = incoming.length === 1 && (!!before || followsReceipt(a, userMessage, events, history, discussedEventIds))
      const groundedBulkDeletion = a.type === 'delete_event' && bulkEventIds.has(targetId)
      // «Borra todo menos el asado»: lo de otro período, o lo que pidió conservar, se salta.
      if (a.type === 'delete_event' && !groundedBulkDeletion && bulkEventIds.size
        && (kept(events.find(event => event.id === targetId).title) || !groundedTarget(targetId, events, own, [], dateContext))) continue
      const repeatVerb = a.type === 'delete_event' ? 'Borro' : 'Cambio'
      const rule = planning ? null : ruled.rules.get(targetId)
      // De algo que se repite cuenta una sola: las demás fechas no son otra cosa parecida.
      // «Saca la pastilla pero deja el inglés»: lo que se queda no compite.
      const spared = rule ? norm(own).match(/\b(?:pero|y) (?:me )?(?:dej|manten|manteng|conserv|sig|no (?:borr|toqu|cambi|saqu|elimin))\w*\b.*$/)?.[0] || '' : ''
      const pool = (rule ? events.filter(event => event.id === targetId || !rule.others.has(event.id) && !(spared && groundedTitle(norm(event.title), spared, []))) : events).filter(event => event.id === targetId || !over1.includes(event))
      if (rule?.asksDays) { reject('competing_events'); guardQuestion = `¿Qué días dejo «${String(events.find(event => event.id === targetId).title).slice(0, 60)}»?`; continue }
      if (rule?.asksEnd) { reject('competing_events'); guardQuestion = `¿Cuál sería el último día de «${String(events.find(event => event.id === targetId).title).slice(0, 60)}»?`; continue }
      if (rule?.asksPause) { reject('competing_events'); guardQuestion = `¿Hasta cuándo dejo en pausa «${String(events.find(event => event.id === targetId).title).slice(0, 60)}»?`; continue }
      if (rule?.absent) { reject('competing_events'); guardQuestion = `No veo «${String(events.find(event => event.id === targetId).title).slice(0, 60)}» el ${rule.absent}. ¿Cuál ${a.type === 'delete_event' ? 'borro' : 'cambio'}?`; continue }
      if (rule?.none || rule?.beyond) {
        const title = String(events.find(event => event.id === targetId).title).slice(0, 60), { from, to, seen } = rule.none || rule.beyond
        reject('competing_events')
        guardQuestion = rule.none ? `No veo «${title}» entre ${dayWords(from, dateContext)} y ${dayWords(to, dateContext)}, así que no hay nada que ${a.type === 'delete_event' ? 'quitar' : 'cambiar'}.`
          : `De «${title}» alcanzo a ver las fechas hasta ${dayWords(seen, dateContext)}. Para ${a.type === 'delete_event' ? 'quitar' : 'cambiar'} las ${!to ? `que van desde ${dayWords(from, dateContext)}` : from > seen ? `del ${Number(from.slice(8))} al ${dayWords(to, dateContext).replace(/^el [a-záéíóú]+ /, '')}` : `que van hasta ${dayWords(to, dateContext)}`}, pídemelo cuando falten menos días.`
        continue
      }
      if (!planning && leavesAlone(userMessage, events.find(event => event.id === targetId), dateContext?.todayISO)) continue
      if (rule?.asks) { reject('competing_events'); guardQuestion = seriesQuestion(targetId, [{ id: targetId }], events, dateContext, repeatVerb); continue }
      // Le contesta a un aviso de esa actividad («no contestan», «una hora más»): no hace falta que la nombre ni que diga «cambia».
      const answered = !!answering?.id && targetId === answering.id && a.type === 'edit_event' && !planning
      const suggested = a.type === 'edit_event' && !planning && !!advice?.concrete && !!a.time ? events.find(event => event.id === targetId) : null
      const isAdvised = !!suggested && adviceSays(advice, a.dateISO || suggested.date, a.time, dateContext) && groundedTitle(norm(suggested.title), norm(advice.text), [])
      // «¿Entonces me avisas a las 4, cierto?», justo después de hablar de una sola cosa: el aviso es de esa.
      const spokeOf = title => { const said = norm(lastSaid(history)), name = norm(title).trim(); return name.length > 3 && said.includes(name) }
      const noticeOfIt = a.type === 'edit_event' && !planning && a.reminderOffsetMinutes != null && !a.time && !a.dateISO && !a.title?.trim() && spokeOf(events.find(event => event.id === targetId).title)
        && !events.some(event => event.id !== targetId && norm(event.title) !== norm(events.find(item => item.id === targetId).title) && spokeOf(event.title))
      const recent = noticeOfIt || answered || isAdvised || !planning && !!series || !planning && (rule?.fresh || meansLastDiscussed(targetId, pool, own, recentEvents, incoming, a.type, dateContext))
      const naming = groundedTarget(targetId, pool, own, discussedEventIds, dateContext) ? own : scope
      const byMoment = !!byHour || !!a.inRange || !planning && !groundedTarget(targetId, pool, naming, discussedEventIds, dateContext) && [own, scope].some(text => { const item = events.find(event => event.id === targetId); return pointsByMoment(item, text, events, dateContext) || pointsByDay(item, text, events, dateContext, [...recentEvents, ...(discussedEventIds || [])]) })
      // «Me cambiaron el bus para las 10:30, cambia la hora de salir»: el viaje se corre con la salida, que sí nombró.
      const together = a.type === 'edit_event' && !planning && !!a.time && incoming.some(other => { const item = other !== incoming[index] && other?.type === 'edit_event' && other.time && events.find(event => event.id === other.targetEventId), along = item && movesWith(item, other.time, own, events); return !!along && along.event.id === targetId && along.time === a.time.padStart(5, '0') })
      // «Entonces déjala para el martes a las 10», y ya estaba el martes a las 10: no hay nada que preguntar.
      const target = events.find(event => event.id === targetId), leaves = /\b(?:dej[ae]\w*|manten\w*|conserv\w*|qued\w*)\b/.test(norm(own))
      const lasts1 = lengthOf(target)
      // Lo que se repite, sin cambiarle los días.
      const ruled1 = !!rule && !(Object.keys(rule.change || {}).every(key => key === 'scope') && !Object.keys(rule.others || {}).length && !rule.since && !rule.stops && !rule.fresh && !rule.reaches)
      const bare = a.type === 'edit_event' && !planning && !ruled1 && !a.title?.trim() && !a.subtitle?.trim() && !a.place && a.reminderOffsetMinutes == null && !a.alert && (!(a.durationMinutes > 0) || a.durationMinutes === lasts1)
      // «Déjala como está», y la IA escribe la misma hora que ya tiene: nada cambia, aunque la frase nombre también otra cosa.
      const still = bare && !!(a.time || a.dateISO) && (!a.time || clockMinutes(a.time) === startMinutes(target)) && (!a.dateISO || a.dateISO === target.date) && /\b(?:(?:como|donde|cuando) esta(?:ba)?|tal cual|no l[oa]s? (?:muevas|cambies|toques|corras))\b/.test(norm(own))
      const asIs = still || bare && (leaves || !!a.time && clockMentions(own).length === 1) && (a.time || a.dateISO ? (!a.time || clockMinutes(a.time) === startMinutes(target) && saysClock(own, a.time)) && (!a.dateISO || a.dateISO === target.date) && (!!a.time || namesDay(own, a.dateISO, dateContext))
        : /\b(?:como|asi|igual|nomas|no mas|tal cual|mism[oa])\b/.test(norm(own))) && !events.some(event => event.id !== targetId && groundedTitle(norm(event.title), own, []))
      // Contesta por otra cosa, y la IA repite esta tal como está, a veces citando un mensaje anterior: no es un cambio ni hay nada que decir.
      if (several && bare && !a.time && !a.dateISO && !hasExplicitEditIntent(own) && !asks(letsGo)) continue
      if (several && bare && (a.time || a.dateISO) && (!a.time || clockMinutes(a.time) === startMinutes(target)) && (!a.dateISO || a.dateISO === target.date)
        && (!groundedTitle(norm(target.title), own, []) || !norm(userMessage).includes(norm(a.sourceText).trim())) && !groundedTitle(norm(target.title), userMessage, [])) continue
      // «¿Entonces me avisas a las 3, cierto?», y así está: no hay nada que cambiar ni que preguntar.
      const rings = a.type === 'edit_event' && !planning && !ruled1 && (a.reminderOffsetMinutes != null || a.alert === 'notification' && !!a.time && saysClock(own, a.time)) && (!a.time || clockMinutes(a.time) === startMinutes(target)) && (!a.dateISO || a.dateISO === target.date) && !a.title?.trim() && !a.subtitle?.trim() && !a.place && !(a.durationMinutes > 0)
        && ['notification', null, undefined].includes(a.alert) && alreadyAlerts([...noticesFor(a.reminderOffsetMinutes == null ? { ...a, reminderOffsetMinutes: 0 } : a, own, target, dateContext), ...(a.alsoNotices || [])], target, alerts, { only: onlyOne?.id === targetId || /\b(?:solo|solamente|nada mas|nomas)\b/.test(norm(own)), loose: anyBefore(own) })
      if (asIs || rings) { if (rings) ringing ||= target; saved ||= target; standing.push(target); repeated++; continue }
      // «La prueba 2 es a las 11», y la IA movió «Prueba 1»; o contestó «la segunda», y eligió la primera: no es esa.
      if (!planning && !picked?.has(targetId) && (passedOver?.has(targetId) || !a.inRange && meansAnother(target.title, events.map(event => event.title), own) && !(a.title && saidNumber(a.title, own) > 0))) { reject('ambiguous_event'); continue }
      // Lo que otra acción del mismo mensaje también cambia no está en duda.
      const taken = new Set(incoming.filter(other => other !== incoming[index]).map(other => other?.targetEventId))
      if (!groundedBulkDeletion && (!planning || a.type === 'delete_event') && !groundedTarget(targetId, pool, naming, discussedEventIds, dateContext)
        && !recent && !referencedCorrection && !undoing && !byMoment && !together && !picked?.has(targetId) && !(a.type === 'edit_event' && isTheTrip(target, own, events)) && !(incoming.length === 1 && (correctsLastDay(a, userMessage, events, discussedEventIds, dateContext)
          || reminderByDayAndHour(a, scope, events, dateContext)))) {
        // «Cancela lo de mañana» → «¿qué cosa?» → «la reunión»: entre los dos dicen cuál.
        const thread = [...history.filter(item => item?.role === 'user').slice(-2).map(item => item.content), userMessage].join(' ')
        const told = !planning && incoming.length === 1 && groundedTitle(norm(events.find(event => event.id === targetId)?.title), scope, [])
          && isSingledOut(targetId, events, thread, dateContext || {})
        // «¿Cuándo me avisas de la peluquería?», y después «con diez minutos antes me apaño, también para el paquete»: habla de las dos.
        const itsNotice = a.type === 'edit_event' && !a.time && !a.dateISO && a.reminderOffsetMinutes != null && /\b(?:avis|recuerd|recordator|alarma|notific)[a-z]*\b/.test(norm(history.findLast(item => item?.role === 'user')?.content || ''))
          && groundedTitle(norm(target?.title), history.findLast(item => item?.role === 'user').content, []) && events.filter(event => event.id !== targetId && norm(event.title) === norm(target.title)).length === 0
        const options = planning || told || itsNotice ? [] : competingEvents(targetId, pool.filter(event => event.id === targetId || !taken.has(event.id)), naming, dateContext || {})
        if (options.length > 1) { reject('competing_events'); guardQuestion = seriesQuestion(targetId, options, events, dateContext, repeatVerb) || whichEventQuestion(options, dateContext || {}); continue }
        // Borrar algo que no nombró, nunca; cambiarlo, solo si lo confirma.
        if (!told && !itsNotice && (a.type === 'delete_event' ? (reject('ambiguous_event'), true) : doubt('ambiguous_event'))) continue
      }
      // «Cambia la reunión con Nico», con una hoy y otra la semana que viene: ¿cuál?
      // «Sí, agéndalo así», y el orden que propuso Focus también mueve algo que ya estaba.
      if (isAdvised) advisedIDs.add(targetId)
      const compete = text => competingEvents(targetId, pool.filter(event => event.id === targetId || !taken.has(event.id)), text, { ...dateContext, soleId: soleEvent, recent, time: a.time, before: asksAbout })
      const alike1 = series || planning || groundedBulkDeletion || referencedCorrection || undoing || askedWhich || byMoment || picked?.has(targetId) ? [] : compete(naming)
      // «El yoga es con Pía», y hay otra cosa con Pía: el nombre entero es el del yoga; de la otra solo dijo con quién es.
      const saysAll = text => { const words = norm(text).match(/[a-z0-9]{3,}/g) || []; return words.length > 0 && words.every(word => new RegExp(`\\b${word}\\b`).test(norm(naming))) }, saysAny = text => (norm(text).match(/[a-z0-9]{4,}/g) || []).some(word => norm(naming).includes(word.slice(0, 5)))
      const onlyWhom = event => { const [what, who] = activityNorm(event.title || '').split(' con '); return !!who && !saysAny(what) }
      const found1 = alike1.length && saysAll(target.title) && alike1.every(event => event.id === targetId || onlyWhom(event)) ? [] : alike1, part1 = found1.length ? phraseOf(a.sourceText, scope)?.phrase : null
      // «La reunión con Ana queda igual y mueve el yoga a las 8»: en su frase nombra el yoga y su hora, y la otra ahí no está.
      const rivals = part1 && groundedTarget(targetId, pool, part1, discussedEventIds, dateContext) && (a.time ? saysStart(part1, a.time) : a.dateISO ? namesDay(part1, a.dateISO, dateContext) : a.reminderOffsetMinutes != null || a.type === 'delete_event' && hasExplicitDeleteIntent(part1)) && !compete(part1).length ? [] : found1
      if (rivals.length) { reject('competing_events'); guardQuestion = seriesQuestion(targetId, rivals, events, dateContext, repeatVerb) || whichEventQuestion(rivals, dateContext || {}); continue }
      if (a.type === 'delete_event') {
        if (!clearing && !rule?.stops && !series?.stops && !asks(hasExplicitDeleteIntent) && !asks(letsGo) && doubt('missing_delete_intent')) continue
        destructive = true
        action = { type: 'delete_event', id: targetId, ...(rule?.change || {}) }
      } else {
        const original = events.find(event => event.id === targetId)
        if (planning && [scope, pending?.originalRequest || ''].some(text => norm(text).split(/[.;,]/).some(part => part.includes(norm(original.title))
          && /\b(?:fij[oa]|inamovible|sin mover|no (?:quiero )?mover)\b/.test(part)))) { reject('planned_fixed_event'); continue }
        // «¿Me avisas un día antes?» → «y también una hora antes»: sigue hablando de avisos.
        const requestedReminder = a.reminderOffsetMinutes != null && (/\b(?:avis\w*|recuerd\w*|acuerd\w*)\b/.test(scopeNorm)
          || notice && /\bantes\b/.test(`${norm(own)} ${scopeNorm}`) && /\b(?:avis\w*|recuerd\w*|acuerd\w*|notific\w*|alarmas?)\b/.test(norm(history.findLast(item => item?.role === 'user')?.content)))
          || !!a.alert && /\b(?:avis\w*|recuerd\w*|acuerd\w*|alarmas?|notific\w*|despert\w*|despiert\w*|suen\w*|sonar)\b/.test(scopeNorm) || onlyOne?.id === targetId
        const nextTo = !!a.time && !planning && !undoing && beside(a, original, own, incoming, events)
        // «Para la vuelta del viaje», «para otro día», «para cuando pueda»: pidió otro día y no dijo cuál. Lo eligió la IA, así que se muestra; antes se perdía y quedaba el de siempre.
        const openDay = !planning && !undoing && !borrowed && shift === null && choosesDay(own, a.dateISO, original.date, { context: dateContext, events, history, except: original.id })
        if (openDay) guessesDay = true
        if (!planning && !undoing && shift === null) {
          // Lo que no pidió cambiar se queda como estaba.
          if (a.time && /\bmisma hora\b/.test(norm(own))) a = { ...a, time: null }
          if (a.dateISO && a.dateISO !== original.date && !borrowed && !openDay && !mentionsDay(`${own} ${scope}`) && !saysDate(own, a.dateISO, { context: dateContext, events, history, from: original.date, except: original.id }) && !(a.time && inAWhile1(own, a, dateContext)) && !(a.time && a.time.padStart(5, '0') < '06:00')) a = { ...a, dateISO: null }
          // «11 AM» anotado como 23:00 se corrige; otra hora se vuelve a pensar.
          const told = a.time ? explicitClockEvidence(own) : null
          if (told && clockMinutes(told) % 720 === clockMinutes(a.time) % 720) a = { ...a, time: told }
          // Son las 00:30: «no llamé a mi mamá, recuérdamelo mañana a las 10». Es al despertar; la IA la dejaba de noche, porque la llamada lo era.
          if (saidTomorrow && !told && validClockTime(a.time) && clockMinutes(a.time) >= 1080 && clockMinutes(a.time) < 1440 && saysClock(own, a.time) && (alerts?.reminders?.includes(targetId) || original.reminder) && !original.repeats && !eveningActivity.test(norm(`${original.title} ${own}`))) {
            nextDay ||= `Si es a las ${a.time.padStart(5, '0')}, dímelo y lo cambio.`
            a = { ...a, time: `${String(Math.floor(clockMinutes(a.time) / 60) - 12).padStart(2, '0')}:${a.time.slice(-2)}` }
          }
          // «Me cambiaron el bus para las 10:30»: la salida se corre lo mismo que el bus, aunque nadie diga «8:50».
          const left = a.time && !borrowed && !saysStart(own, a.time) ? leavesWith(original, own, events, clockMentions(own)) : null
          if (left) a = { ...a, time: left }
          const along = a.time && !borrowed && clockMentions(own).length && !saysStart(own, a.time) ? movesWith(original, a.time, own, events) : null
          if (along) follows = along
          // «Deja el corte de las 12:45 pegado después»: las 12:45 dice cuál es; la hora nueva es donde termina el de antes.
          else if (a.time && !borrowed && clockMentions(own).length && !saysStart(own, a.time) && !nextTo && doubt('explicit_time_conflict')) continue
          if (recent && a.subtitle && !groundedTitle(a.subtitle, scope, [])) {
            if (!a.time && !a.dateISO && a.reminderOffsetMinutes == null && !a.alert && doubt('missing_intent_evidence')) continue
            a = { ...a, subtitle: null }
          }
          if (recent && a.reminderOffsetMinutes != null && !requestedReminder && !/\b(?:antes|alarma|notific\w*)\b/.test(norm(own))) a = { ...a, reminderOffsetMinutes: null }
        }
        // «Vuelvo como a las 7», «termina a las 5»: cuándo termina, no cuándo empieza.
        // De algo que empieza de noche, «termina a las 2» es la madrugada siguiente.
        const starts = startMinutes(original), spans = starts === null || planning || undoing ? null : clockRanges(own).find(range => range.from === starts % 720)
        // «La cena es de 9 a 3 am»: parte a la misma hora de antes; lo nuevo es hasta cuándo va.
        if (spans && (!a.time || clockMinutes(a.time) === starts)) a = { ...a, time: null, durationMinutes: a.durationMinutes > 0 ? a.durationMinutes : (spans.to - spans.from + 720) % 720 }
        // «Es a las 7, cuando termine como algo»: ese «termine» no es la hora en que termina.
        const mainPart = withoutOtherDay(own).replace(/\b(?:cuando|apenas|en cuanto|despues (?:de )?que) (?:(?:ya|me|nos|la|lo) )*(?:termin|acab|vuelv|volv|regres|salg)\w*[^,.;]*/g, part => clockMentions(part).length ? part : ' ')
        const tillThen = /\b(?:vuelv\w*|volvemos|volver|regres\w*|termin(?!al(?:es)?\b)\w*|acab\w*|hasta)\b/.test(mainPart), begins1 = /\b(?:empi\w*|part\w*|desde)\b/.test(norm(own))
        const offWork = /\b(?:salgo|sale|salimos|salir|sali)\b/.test(norm(own)) && /\b(?:trabaj\w*|clases?|turno|guardia|pega|colegio|universidad|oficina|escuela|prueba)\b/.test(norm(original.title)) && !/^(?:salir|salida|ir|irme|llegar|entrar|partir)\b/.test(norm(original.title))
        const isLate = time => starts >= 1080 && clockMinutes(time) <= 360
        // De un turno que parte a las 22:00, «al final salgo a las 5» es de madrugada. La IA leía las 17:00 y ahí quedaba el inicio.
        if (!planning && !undoing && a.time && starts !== null && !begins1 && !isLate(a.time) && clockMinutes(a.time) <= starts && (tillThen || offWork && starts >= 1200) && saysClock(own, a.time) && !explicitClockEvidence(own) && saysItsEnd(own, a.time) !== false) {
          const other = clock24((clockMinutes(a.time) + 720) % 1440)
          if (isLate(other) || clockMinutes(other) > starts) a = { ...a, time: other }
        }
        const late = !!a.time && isLate(a.time)
        // «Pásala a las 6 hasta las 8»: las 6 es cuándo empieza. Se leía como el término, y se decía que ya estaba así.
        const movesStart = (tillThen || offWork) && !!a.time && saysItsEnd(own, a.time) === false && saysStart(own, a.time), endClock = movesStart ? clockMentions(own).find(at => saysItsEnd(own, clock24(at)) === true) : undefined
        if (endClock !== undefined && !planning && !undoing && !(a.durationMinutes > 0)) a = { ...a, durationMinutes: (endClock - clockMinutes(a.time) % 720 + 720) % 720 }
        // «Mañana quiero dormir hasta las 9» corre el despertador: suena a esa hora, y no termina.
        const ending = !planning && !undoing && !movesStart && !onlyRings(original.title) && !!a.time && starts !== null && (late || clockMinutes(a.time) > starts) && saysClock(own, a.time)
          && (tillThen || (!late || starts >= 1200) && offWork) && !begins1 ? to12h(a.time) : null
        if (ending) a = { ...a, time: null, durationMinutes: 0, dateISO: a.dateISO === original.date ? null : a.dateISO }
        // «La fiesta termina a las 5», y la IA la nombra sin decir qué cambia: la hora está en la frase.
        if (!ending && !planning && !undoing && starts !== null && !original.reminder && !a.time && !a.dateISO && !(a.durationMinutes > 0) && !a.subtitle?.trim() && !a.place && a.reminderOffsetMinutes == null && !a.alert
          && /\b(?:termin(?!al(?:es)?\b)\w*|acab\w*|hasta)\b/.test(norm(own)) && !/\b(?:empi\w*|part[aeio]\w*|desde|avis\w*|recuerd\w*|recorda\w*)\b/.test(norm(own)) && clockMentions(own).length === 1) {
          const exact = explicitClockEvidence(own), until = exact ? (clockMinutes(exact) - starts + 1440) % 1440 : (clockMentions(own)[0] - starts % 720 + 720) % 720
          if (until > 0 && until <= 960) a = { ...a, durationMinutes: until }
        }
        // «Alárgala media hora» le suma a lo que ya dura; la IA a veces mandaba solo la media hora.
        // «La natación termina a las 7 y el yoga a las 9»: el «termina» también es del yoga. «Salgo una hora antes del trabajo» es cuándo termina.
        const alsoEnds = several && !new RegExp(`\\b(?:${STARTS}\\w*|es|son|dur\\w*|alarg\\w*|acort\\w*)\\b`).test(norm(own)) && !TILL.test(norm(own)) && /\b(?:termin(?!al(?:es)?\b)|acab|finaliz)\w*[^.;]*$/.test(norm(String(userMessage)).split(norm(own).trim())[0])
        const itsShift = clockMentions(own).length ? null : endShift(alsoEnds ? `termina ${own}` : offWork ? norm(own).replace(/\b(?:salgo|sale|salimos|salir|sali)\b/, 'termina').replace(/ del? (?:(?:el|la|las|los|mi) )?(?:trabaj\w*|clases?|turno|guardia|pega|colegio|universidad|oficina|escuela|prueba)\b/, '') : own)
        const change = planning || undoing || starts === null ? null : itsShift !== null ? itsShift : a.time && clockMinutes(a.time) !== starts ? null : lengthChange(answered && original.endTime && !/^\W*(?:en|dentro)\b/.test(norm(own)) && (answering.longer || /\b(?:mas|extra)\W*$/.test(norm(own))) ? `alarga ${own}` : own)
        const lasts = lengthOf(original) || 60
        if (change !== null && lasts + change > 0) a = { ...a, time: null, durationMinutes: lasts + change }
        // «Empieza media hora antes y termina a la misma hora»: el término queda donde estaba.
        const holds = !planning && !undoing && starts !== null && !!a.time && clockMinutes(a.time) !== starts && !!lengthOf(original) && /\b(?:termin\w*|acab\w*|finaliz\w*|hasta|salgo|salimos)\b[^,;.]{0,8}\b(?:la misma hora|igual|como (?:siempre|antes|estaba))\b(?! (?:que|del?)\b)/.test(norm(own)) ? starts + lengthOf(original) - clockMinutes(a.time) : 0
        if (holds > 0) a = { ...a, durationMinutes: holds }
        // «Hazla de 2 horas» y «la fiesta termina a las 5» cambian cuánto dura, no cuándo empieza.
        const newLength = a.durationMinutes > 0 && (change !== null || userMentionedExplicitDuration(scope) && /\b(?:haz\w*|dur\w*|alarg\w*|acort\w*|extiend\w*)\b/.test(scopeNorm)
          || !a.time && starts !== null && (spans || alsoEnds || /\b(?:termin(?!al(?:es)?\b)\w*|acab\w*|hasta|salgo|salimos|sale|vuelv\w*|volvemos)\b/.test(norm(own))) && saysEnd(own, startOf24(original), a.durationMinutes)
          // «Pásala a mañana por dos horas», «dura 45»: el día cambiaba y las dos horas se perdían sin decirlo.
          || !a.time && !a.title && a.reminderOffsetMinutes == null && lengthsSaid(own).includes(a.durationMinutes)
          // «Son dos horas», «que sea de una hora»: si solo cambia cuánto dura, y no habla de avisos ni de correrlo.
          || !a.time && !a.dateISO && !a.title && a.reminderOffsetMinutes == null && userMentionedExplicitDuration(own) && !/\b(?:en|dentro de|cada|hace|tras|faltan?|quedan?) (?:(?:unos?|unas?|como|menos de|mas de) )*(?:media|\d|un[ao]?|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|quince|veinte|treinta|cuarenta)\b/.test(norm(own)) && !/\b(?:antes|despues|tarde|temprano|avis\w*|recuerd\w*|recorda\w*|alarm\w*|corr\w*|atras\w*|adelant\w*)\b/.test(norm(own)))
        // «El dentista al final es a las 7» nombra el evento y la hora: basta. Solo se
        // duda si ese evento ya empezó hoy: «seguir con X a las 12» es otro bloque.
        const at = startMinutes(original)
        const started = !!dateContext?.todayISO && original.date === dateContext.todayISO && at < clockMinutes(dateContext.currentTime24)
        // «De la tarde», recién guardado a las 7 de la mañana: la misma hora, en la tarde.
        const otherHalf = recent && !!a.time && at !== null && clockMinutes(a.time) !== at && clockMinutes(a.time) % 720 === at % 720 && /\b(?:manana|tarde|noche|madrugada|[ap]\.? ?m)\b/.test(norm(own))
        // «Sí, y la cena con Pía es también con Leo», con un plan abierto: el nombre nuevo de algo guardado se perdía sin decirlo.
        const renamed = undoing || planning && !(pendingReview || pendingProposal) ? null : newTitle(a, original, own)
        // «Es en el estadio»: un detalle de lo recién guardado.
        // «La reunión con Ana es por zoom»: la nombró, y el detalle son palabras suyas.
        const itsDetail = !!a.subtitle?.trim() && a.subtitle.trim() !== original.subtitle && groundedTitle(original.title, own, []) && groundedTitle(a.subtitle, own, []) && !norm(original.title).includes(norm(a.subtitle).trim())
        const detailed = (recent && !!a.subtitle?.trim() || itsDetail || !!a.place || !!a.spot) && !a.time && !a.dateISO && a.reminderOffsetMinutes == null && !a.alert
        // «Despiértame a las 9 y parto el trabajo a esa hora»: la hora la dijo en el mismo mensaje.
        const thatHour = !!a.time && !clockMentions(own).length && /\b(?:(?:esa|misma) hora|altiro|al tiro|enseguida|ahi mismo)\b/.test(norm(own)) && saysClock(String(userMessage), a.time)
        const itsDay2 = text => namesDay(text, a.dateISO, dateContext) || saysDate(text, a.dateISO, { context: dateContext, events, history, from: original.date, except: original.id })
        const saidIts = !!a.dateISO && !!dateContext && (itsDay2(own) || sharesDay(a, incoming, scope, dateContext))
        // «A las 7, el otro día llegué tarde»: nombra un día, y no para moverla. La IA ponía hoy, y se iba de su día sin que nadie lo pidiera.
        if (a.dateISO && a.dateISO !== original.date && dateContext && !planning && !undoing && !borrowed && !openDay && !answered && !isAdvised && !nextTo && !swapped && !rule && !ending && shift === null && !expectedDate && !saidIts && !(a.time && inAWhile1(own, a, dateContext)) && !(a.time && a.time.padStart(5, '0') < '06:00')
          && ![previousUser, lastSaid(history)].some(text => text && itsDay2(text)) && doubt('date_changed_intent')) continue
        const restated = swapped || nextTo || openDay || otherHalf || !!ending || !!renamed || detailed || thatHour || !started && (a.time && clockMinutes(a.time) !== at ? saysStart(own, a.time) || inAWhile1(own, a, dateContext) : saidIts)
        // «Mañana… a las 4 y media tengo reunión con Juan» no mueve la del jueves: es otra.
        if (!planning && !undoing && !requestedReminder && tellsNew(asksAbout ? String(own).replace(asksAbout, ' ') : own) && !hasExplicitEditIntent(own)
          // «¿Qué tengo hoy?» → «la reunión con Ana es a las 4»: ese «hoy» era de la pregunta de antes.
          && saidForOtherDay((scope !== userMessage ? phraseOf(a.sourceText, String(userMessage)) : null)?.before || said?.before || own, original.date, dateContext) && doubt('missing_edit_intent')) continue
        // «Que sea todos los días»: algo que estaba una sola vez empieza a repetirse.
        const starts2 = forever && !planning && !undoing && !rule && !original.repeats ? recurrenceFor(norm(own).replace(ofThose, ' '), { ...a, title: original.title, dateISO: original.date, time: a.time || startOf24(original) }, false, { told: true }) : null
        const reaches = rule?.reaches || !!starts2
        if (!planning && !undoing && !asks(hasExplicitEditIntent) && !reaches && !restated && !requestedReminder && !newLength && !borrowed && !answered && !isAdvised && shift === null && doubt('missing_edit_intent')) continue
        const updates = {}
        if (renamed) updates.title = renamed
        if (a.time) updates.time = to12h(a.time)
        if (ending) updates.endTime = ending
        if (a.dateISO) updates.date = a.dateISO
        if (a.subtitle != null) updates.subtitle = a.subtitle.trim()
        if (a.place) updates.location = a.place
        // «También una hora antes» se suma a los avisos que ya tenía.
        const asked2 = a.reminderOffsetMinutes == null ? [] : [...noticesFor(a, noticesBack(own, history), { ...original, date: a.dateISO || original.date, time: a.time || original.time }, dateContext), ...(a.alsoNotices || [])]
        // Si avisaba como siempre, o es un recordatorio, esos también se quedan: «también 10 minutos antes» le quitaba el de la hora.
        const sums = addsNotice(own) || !!a.sourceText && norm(userMessage).includes(norm(a.sourceText)) && addsNotice(a.sourceText)
        const more = !sums && !/^\W*y\b|\b(?:tambien|ademas|otr[oa])\b/.test(norm(own)) ? [] : original.reminderOffsets?.length ? original.reminderOffsets : alerts && asked2.length === 1 && asked2[0] > 0 && sums ? offsetsNow(original, alerts) : []
        if (asked2.length) updates.reminderOffsets = [...new Set([...more, ...asked2])].sort((left, right) => right - left)
        // Van también los avisos que ya tenía: una app que no conoce las alarmas igual avisa.
        if (a.alert === 'none') Object.assign(updates, { alarm: false, reminderOffsets: [] })
        else if (a.alert && (a.alert === 'alarm' || original.alarm || !Object.keys(updates).length)) Object.assign(updates, { alarm: a.alert === 'alarm',
          reminderOffsets: updates.reminderOffsets || (original.reminderOffsets?.length ? original.reminderOffsets : [0]) })
        if (a.time && a.durationMinutes > 0 && (durationAllowed || holds > 0)) updates.endTime = endAt(a.time, a.durationMinutes)
        const savedStart = clockMinutes(String(original.time || '').split(/\s+-\s+/)[0])
        if (!a.time && newLength && savedStart !== null) {
          updates.endTime = endAt(`${Math.floor(savedStart / 60)}:${String(savedStart % 60).padStart(2, '0')}`, a.durationMinutes)
        }
        if (!Object.keys(updates).length && !reaches) { if (nothingAsked(own)) continue; reject('empty_update'); continue }
        // Ya estaba así: se mira de nuevo y, si no hay nada que cambiar, se dice.
        const same = { time: () => startMinutes(updates) === at, date: () => updates.date === original.date, title: () => false, location: () => updates.location === original.location, subtitle: () => !!original.subtitle && updates.subtitle === original.subtitle,
          endTime: () => clockMinutes(updates.endTime) === clockMinutes(original.endTime || String(original.time || '').split(/\s+-\s+/)[1]),
          alarm: () => !!updates.alarm === !!original.alarm, reminderOffsets: () => alreadyAlerts(updates.reminderOffsets, original, alerts, { only: onlyOne?.id === targetId || /\b(?:solo|solamente|nada mas|nomas)\b/.test(norm(own)) }) }
        if (!planning && !reaches && Object.keys(updates).every(key => same[key]?.())) { if (doubt('unchanged')) continue; stays(original); continue }
        if (starts2) delete updates.date
        // «Desde el 5, los lunes»: sin una fecha, la app lo cambia desde la próxima y se llevaba las de esta semana.
        if (rule?.since && !updates.date) updates.date = rule.since
        // «Solo los martes a las 8», de los martes y jueves: el recibo nombra los martes, y los jueves siguen.
        const restOf = rule?.change?.weekdays && updates.time && !planning ? (weekdaysOf(original.repeats) || []).filter(item => !rule.change.weekdays.includes(item)) : []
        if (restOf.length && !updates.date) fromThen ||= `${restOf.length > 3 ? 'Los demás días' : saidRule({ pattern: 'weekly', weekdays: restOf }).replace(/^(?:todos )?los/, 'Los')} siguen a las ${clock24(at)}.`
        if (rule?.once) onlyThat = `Así queda solo ${rule.once === dateContext?.todayISO ? 'el de hoy' : rule.once === dateContext?.tomorrow ? 'el de mañana' : dayWords(rule.once, dateContext).replace(/^el /, 'el del ')}.`
        if (onlyThat) fromThen ||= onlyThat
        if (rule?.since && (rule.change?.recurrence || updates.time && original.repeats && !rule.change?.weekdays)) fromThen ||= `Desde ${dayWords(rule.since, dateContext)}, «${String(original.title).slice(0, 60)}» queda ${rule.change?.recurrence ? saidRule(rule.change.recurrence) : original.repeats} a las ${clock24(updates.time ? startMinutes(updates) : at)}; las de antes siguen igual.`
        action = { type: 'edit_event', id: targetId, updates, ...(rule?.change || {}), ...(starts2 ? { scope: 'series', recurrence: starts2 } : {}) }
        if (a.tellsNotice) noticeAt ||= { date: updates.date || original.date, at: updates.time ? startMinutes(updates) : at, lead: updates.reminderOffsets?.[0] }
        // «Déjala a las 20:00», y a esa hora ya hay otra igual: quedarían dos. Se propone dejar esa y borrar esta.
        const under = !planning && !rule && !starts2 && !updates.title && (updates.time || updates.date) ? landsOn(original, updates, events, taken) : null
        if (under) { onTop ||= { stays: under, goes: original }; destructive = true; action = { type: 'delete_event', id: targetId } }
        if (planning) {
          const [originalTime] = String(original.time || '').split(/\s+-\s+/)
          const duration = a.durationMinutes || lengthOf(original) || 0
          if (a.time && duration) updates.endTime = endAt(a.time,duration)
          plannedSchedules.push({ id: targetId, title: original.title, date: a.dateISO || original.date,
            time: a.time || originalTime, duration })
        }
      }
    } else if (['edit_task', 'complete_task', 'delete_task'].includes(a.type)) {
      if (!taskIds.has(targetTask)) { reject('unknown_task'); continue }
      // Repartir los pendientes en un plan los cambia de día sin nombrarlos.
      const placed = planning && placesTask(a)
      const reopening = a.type === 'complete_task' && a.done === false
      // Le contesta al aviso de esa tarea: «no alcanzo», «listo».
      const answered = !!answering?.id && targetTask === answering.id && a.type !== 'delete_task' && !planning
      if (a.type === 'delete_task' && everything && !bulkTaskIds.has(targetTask)
        && (kept(tasks.find(task => task.id === targetTask).label) || !groundedTaskTarget(targetTask, tasks, own, [], false))) continue
      const called1 = tasks.find(task => task.id === targetTask).label
      // «Ya leí el capítulo 4», y la IA marcó «Leer el capítulo 5».
      if (!placed && !picked?.has(targetTask) && (passedOver?.has(targetTask) || !!called1 && meansAnother(called1, tasks.map(task => task.label), own) && !(a.title && saidNumber(a.title, own) > 0))) { reject('ambiguous_task'); continue }
      if (!placed && !answered && !picked?.has(targetTask) && !(a.type === 'delete_task' && bulkTaskIds.has(targetTask)) && !groundedTaskTarget(targetTask, tasks, own, discussedTasks, reopening) && !groundedTaskTarget(targetTask, tasks, scope, discussedTasks, reopening)
        && !meansLastDiscussed(targetTask, tasks, own, recentTasks, incoming, a.type, dateContext)
        && !(tasks.every(task => !task.label) && groundedTarget(targetTask, tasks, scope, []))) {
        const found = matchingTasks(tasks, scope, reopening), said = found.find(task => task.id === targetTask)?.words || []
        const alike = said.length ? tasks.filter(task => said.every(word => found.find(other => other.id === task.id)?.words.includes(word))) : []
        if (alike.length > 1) { reject('competing_tasks'); guardQuestion = whichTaskQuestion(alike, dateContext || {}); continue }
        // Si tiene una sola, es esa. Con varias, la que la IA leyó en la conversación si
        // al mirarla otra vez insiste; borrar algo que no nombró, nunca.
        const only = tasks.filter(task => reopening ? task.done : !task.done)
        if (!(only.length === 1 && only[0].id === targetTask)
          && (a.type === 'delete_task' ? (reject('ambiguous_task'), true) : doubt('ambiguous_task'))) continue
      }
      if (a.type === 'delete_task') {
        if (!clearing && !asks(hasExplicitDeleteIntent) && !asks(letsGo) && doubt('missing_delete_intent')) continue
        destructive = true
        action = { type: 'delete_task', id: targetTask }
      } else if (a.type === 'complete_task') {
        if (typeof a.done !== 'boolean') { reject('missing_completion_intent'); continue }
        // «Listo el correo… pero la tarea déjala pendiente»: vale lo último que dijo de esa.
        if (a.done && incoming.some(other => other !== a && other?.type === 'complete_task' && other.targetTaskId === a.targetTaskId && other.done === false)) continue
        const finished = /\b(?:complet|termin(?!al(?:es)?\b)|hice|hecho|hecha|list[oa]|pendiente|desmarca|marca)|\bya (?:est[aá]|qued[oó])(?![a-záéíóú])/i.test(scope)
          // «No me avises del yoga y ya compré el pan»: ese «no» es del yoga.
          // «No, gracias. Ya compré el pan»: ese «no» contesta lo que Focus preguntó.
          || [scope, phraseOf(a.sourceText, scope)?.phrase, history.at(-1)?.role === 'assistant' && openQuestion(history.at(-1).content) ? String(userMessage).replace(refusal, '') : null].some(text => text && saysFinished(text, tasks.find(task => task.id === targetTask)?.label))
        if (!finished && !answered && doubt('missing_completion_intent')) continue
        const requestedDone = !/\b(?:pendiente|desmarca|reabr|sin completar|no completad)/.test(norm(own))
        if (a.done !== requestedDone && doubt('completion_state_conflict')) continue
        // «Déjalo nomás pendiente», y ya lo estaba: nada vuelve a estar pendiente.
        const waiting1 = !a.done && !planning ? tasks.find(task => task.id === targetTask && !task.done) : null
        if (waiting1) { saved ||= waiting1; standing.push(waiting1); repeated++; continue }
        action = { type: 'complete_task', id: targetTask, done: a.done }
        // «Ya llamé al banco», y su aviso de hoy iba a sonar igual.
        const rest = a.done && !planning ? twinOf(tasks.find(task => task.id === targetTask)?.label, { message: userMessage, history, events, doneEvents, context: dateContext, heard: alerts?.last?.id || null }) : null
        if (rest && build >= MARKS_EVENTS) nextDates.push({ type: 'complete_event', id: rest.id, done: true })
        else if (rest && isAhead(rest, dateContext)) leftover = rest
      } else {
        // A grounded existing task can receive a time with the plain imperative «pon la tarea…».
        const explicitTaskTimeEdit = a.time && /\bpon\s+la\s+tarea\b/.test(scopeNorm)
        // «El informe es para el lunes», «el informe es urgente»: decirlo ya es cambiarlo.
        // «Pasa el informe para cuando vuelva»: el día lo eligió la IA. Se muestra.
        const openDay = !planning && !borrowed && choosesDay(own, a.dateISO, tasks.find(task => task.id === targetTask)?.date, { context: dateContext, events, history })
        if (openDay) guessesDay = true
        const saysDay = openDay || !!a.dateISO && !!dateContext && (namesDay(own, a.dateISO, dateContext) || saysDate(own, a.dateISO, { context: dateContext, events, history, from: tasks.find(task => task.id === targetTask)?.date }) || sharesDay(a, incoming, scope, dateContext)
          // «Pasa algo al viernes» → «¿qué cosa?» → «el pan y el informe»: el día lo dijo antes, y es de los dos.
          || !!previousUser && !saysADay(userMessage) && (namesDay(previousUser, a.dateISO, dateContext) || saysDate(previousUser, a.dateISO, { context: dateContext, events, history })))
        const saysWeight = !!a.priority && /\b(?:urgent\w*|importan\w*|priorid\w*|priorit\w*|primero|alta|media|baja|apuro|esperar)\b/.test(norm(own))
        const saysHour = !!a.time && saysClock(own, a.time)
        // «El pan que sea integral»: nombró la tarea y le suma un detalle con sus palabras.
        const named2 = tasks.find(task => task.id === targetTask)?.label || '', grows = !!a.title && !!named2 && groundedTitle(named2, own, []) && (() => { const wordsOf = text => norm(text).match(/[a-z0-9]{3,}/g) || [], was = wordsOf(named2), now = wordsOf(a.title), added = now.filter(word => !was.includes(word)); return added.length > 0 && was.every(word => now.includes(word)) && added.every(word => norm(own).includes(word.slice(0, 5))) })()
        const original = tasks.find(task => task.id === targetTask)
        // «Son 3 kilos de papas, no 2».
        const recounts = !!a.title && onlyNewNumber(a.title, original.label, own)
        // «Lo dejo para otro día»: ya no es de ese día. Sin fecha queda en Tareas, y no «Atrasada».
        if (a.someDay) {
          if (!validCivilDate(original.date)) { saved ||= original; standing.push(original); repeated++; continue }
          if (!actions.some(item => item.id === targetTask)) nextDates.push({ type: 'edit_task', id: targetTask, updates: { date: null } })
          continue
        }
        // «Llamar al gásfiter después»: ese «después» no es parte del nombre.
        if (a.title && norm(a.title) !== norm(original.label) && norm(a.title).replace(/,? (?:para |pa )?(?:despues|luego|mas (?:tarde|rato|adelante)|otro dia|algun dia|pronto|hoy|manana)$/, '') === norm(original.label)) a = { ...a, title: '' }
        // «El regreso es el domingo 3 en la noche»: el día no es parte del nombre.
        if (a.title && norm(a.title) !== norm(original.label) && activityNorm(withoutDay(a.title)) === activityNorm(original.label) && !/\b(?:titulo|nombre|renombra\w*|llamal[oa]s?|se llame)\b/.test(scopeNorm)) a = { ...a, title: '' }
        // «Después de la clase me dejas presente lo del gasfíter»: el mismo nombre con cuándo lo haría. Eso no es otro nombre.
        const tail = a.title && norm(a.title).startsWith(`${norm(original.label)} `) ? norm(a.title).slice(norm(original.label).length).trim() : ''
        if (/^(?:despues|antes|luego) del? /.test(tail) && !/\b(?:titulo|nombre|renombra\w*|llamal[oa]s?|se llame)\b/.test(scopeNorm)) a = { ...a, title: '' }
        // «Dejo el presupuesto para mañana después de la reunión»: a veces la IA no escribía la hora, y se contestaba que ya estaba así.
        // Es cuando termina esa reunión, que está en su agenda.
        const [onceOver, another1] = !a.time && !original.time && !planning && !answered && !/[?¿]|\bsin hora\b|\b(?:veo|vemos|ver[ae]\w*)\b/.test(norm(userMessage))
          ? [...incoming.length === 1 ? afterSchedules(userMessage, events, dateContext || {}) : [], ...afterSchedules(own, events, dateContext || {})].filter((found, i, list) => list.findIndex(other => other.time === found.time && other.dateISO === found.dateISO) === i) : []
        if (onceOver && !another1 && onceOver.dateISO === (a.dateISO || original.date)) a = { ...a, time: onceOver.time }
        // «Embalar el viernes está bien, dejémoslo así», «lo del gásfiter, para después»: ya estaba así. Se dice y nada más.
        const [hour] = clockMentions(a.sourceText || own), puts = /\b(?:despues(?! del? )|luego|mas (?:tarde|rato|adelante)|otro dia|algun dia)\b/.test(norm(own))
        const asItIs = !planning && !advice && !answered && !borrowed && !postpones.test(norm(own)) && (puts || !!expectedDate || /\b(?:dej[ae]\w*|manten\w*|qued\w*|asi|igual|sin (?:hora|fecha))\b/.test(norm(own)) || groundedTitle(original.label, own, [])) && (!a.title || norm(a.title) === norm(original.label)) && (!a.dateISO || a.dateISO === original.date) && (!a.time || a.time.padStart(5, '0') === original.time)
          && (!a.priority || a.priority === (original.priority || 'Media')) && (!expectedDate || expectedDate === original.date) && (hour === undefined || !!original.time && saysClock(a.sourceText || own, original.time))
          && !(puts && original.date) && !spacedDates(own, original.date)
          // «Ponle prioridad alta al informe», y la IA lo señaló sin nada: eso no está así.
          && !(!a.title && !a.dateISO && !a.time && !a.priority && /\b(?:priorid|urgent|importan|nombre|titulo|renombr|repit|repet)/.test(norm(own)))
        if (asItIs) { saved ||= original; standing.push(original); repeated++; continue }
        // «Pagar el arriendo el 5» → «todos los meses»: se anotan los que siguen.
        const later = !a.time && !a.priority ? spacedDates(own, original.date) : null
        if (later) { repeatOn(later, newTask(original.label, original.priority)); continue }
        const swaps = !!a.title && a.title !== original.label && swapsWord(a.title, original.label, own, norm(lastReceipt(history) || '').includes(norm(original.label)))
        if (!a.lasts && !placed && !borrowed && !answered && !asks(hasExplicitEditIntent) && !explicitTaskTimeEdit && !saysDay && !saysHour && !saysWeight && !grows && !recounts && !swaps && !((a.time || a.title) && discussedTasks.includes(targetTask)) && doubt('missing_edit_intent')) continue
        // «Pon lo del pan a las 6», y esa tarea no tiene día: la próxima vez que sea esa hora, como con todo lo demás.
        const nextTime = a.time && saysHour && dateContext && !planning && !expectedDate && !saysDay && !saysADay(own) && !validCivilDate(original.date) ? clockMinutes(a.time) > clockMinutes(dateContext.currentTime24) ? dateContext.todayISO : dateContext.tomorrow : null, isNext = !!nextTime && (!a.dateISO || a.dateISO === nextTime)
        if (isNext) a = { ...a, dateISO: nextTime }
        if (a.time && !expectedDate && !saysDay && !isNext && !validCivilDate(original.date)) { reject('missing_task_date'); continue }
        if (a.dateISO && !a.lasts && !placed && !borrowed && !answered && !expectedDate && !saysDay && !isNext && a.dateISO !== original.date && doubt('task_date_changed_without_request')) continue
        const updates = {}
        if (a.title && a.title !== original.label && bounded(a.title, 120)) {
          // «Ponle que lleve el carnet»: el mismo pendiente con un detalle que dijo la persona.
          // y «comprar pan y leche» → «y café»: nada de lo anterior se pierde.
          const wordsOf = text => norm(text).match(/[a-z0-9]{3,}/g) || [], was = wordsOf(original.label), now = wordsOf(a.title)
          const detail = was.every(word => now.includes(word)) ? now.filter(word => !was.includes(word)) : []
          const detailed = (discussedTasks.includes(targetTask) || groundedTitle(original.label, own, [])) && detail.length > 0 && detail.every(word => /^(?:llev|para|traer|con|del|las|los|una?)/.test(word) || scopeNorm.includes(word.slice(0, 5)))
          const renames = /\b(?:titulo|nombre|renombra\w*|(?:se|le|lo|la) llam[ae]\w*|llamal[oa]s?|se llame)\b/.test(scopeNorm)
          if (!a.lasts && !detailed && !renames && !recounts && !swaps && doubt('unrequested_task_title')) continue
          updates.label = a.title.trim()
        }
        if (a.dateISO) updates.date = a.dateISO
        // «Ponla hoy a las 19:00» con solo la hora: sin día, el iPhone no puede guardarla (y con el de ayer quedaría atrasada).
        else if (a.time && expectedDate && (!validCivilDate(original.date) || original.date < dateContext.todayISO && expectedDate >= dateContext.todayISO)) updates.date = expectedDate
        if (a.time) updates.time = a.time.padStart(5, '0')
        if (a.priority && ['Alta', 'Media', 'Baja'].includes(a.priority)) updates.priority = a.priority
        if (!Object.keys(updates).length) { if (nothingAsked(own)) continue; reject('empty_update'); continue }
        if (Object.entries(updates).every(([key, value]) => value === original[key])) { if (doubt('unchanged')) continue; stays(original); continue }
        action = { type: 'edit_task', id: targetTask, updates }
      }
    } else if (a.type === 'save_memory' && isTopicKey(a.memoryKey) && topicIntent(userMessage, history).follows && bounded(a.memoryKey, 80) && bounded(a.memoryValue, 100)) {
      // «Avísame cuando juegue Colo-Colo»: es un encargo, no un dato suyo que haya que haberle oído.
      action = { type: 'save_memory', memory: { key: norm(a.memoryKey).trim().replace(/[\s:-]+/g, '_'), value: topicValue(a.memoryValue), category: 'preference' } }
    } else if (a.type === 'save_memory' && dateContext?.todayISO && (birthday = birthdayMemory(a, { message: userMessage, history, memories: known, todayISO: dateContext.todayISO, alone: incoming.filter(item => isBirthdayKey(item?.memoryKey)).length === 1 }))) {
      const before = knownMemory(known, birthday.key) || knownMemory(known, a.memoryKey)
      if (before?.value.includes(/ \d{1,2} de [a-z]+/.exec(birthday.value)?.[0])) { unsaved = true; continue }
      action = { type: 'save_memory', memory: before ? { ...birthday, key: before.key } : birthday }
    } else if (a.type === 'save_memory' && isErrandKey(a.memoryKey)) {
      // Un encargo no es un dato suyo: la app lo trabaja y no lo guarda como recuerdo.
      const memory = errandMemory(a, { message: userMessage, history, before: knownMemory(known, a.memoryKey) })
      if (!memory) { unsaved = true; continue }
      action = { type: 'save_memory', memory }
    } else if (sessions && isSessionKey(a.memoryKey) && ['save_memory', 'forget_memory'].includes(a.type)) {
      // «Voy a estudiar 45 minutos»: empieza ahora mismo en la app; no es un recuerdo.
      const memory = sessionMemory(a, { message: userMessage, history, memories: known, now: dateContext?.currentTime24 })
      if (!memory) { unsaved = true; continue }
      action = { type: 'save_memory', memory }
    } else if (places && a.type === 'save_memory' && isPlaceKey(a.memoryKey)) {
      // «Cuando llegue a la casa, recuérdame sacar la ropa»: avisa el iPhone al llegar; no es un recuerdo.
      const memory = placeMemory(a, { message: userMessage, history })
      if (!memory) { unsaved = true; continue }
      action = { type: 'save_memory', memory }
    } else if (isLate && a.type === 'save_memory' && isLateKey(a.memoryKey)) {
      // «Se me atrasó todo»: el iPhone ordena lo que queda y la persona lo acepta; no es un recuerdo.
      const memory = lateMemory(a, { message: userMessage, history, now: dateContext?.currentTime24 })
      if (!memory) { unsaved = true; continue }
      action = { type: 'save_memory', memory }
    } else if (modes && a.type === 'save_memory' && isModeKey(a.memoryKey)) {
      // «Estoy de vacaciones hasta el 10»: la app lo pone en marcha, no lo guarda como recuerdo.
      const memory = modeMemory(a, { message: userMessage, history, todayISO: dateContext?.todayISO })
      if (!memory) { unsaved = true; continue }
      action = { type: 'save_memory', memory }
    } else if (a.type === 'save_memory') {
      if (!bounded(a.memoryKey, 80) || !bounded(a.memoryValue, 240)) { reject('invalid_memory_intent'); continue }
      // Ya lo sabía, o no lo dijo la persona: no se guarda, y la conversación sigue.
      if (known.some(line => norm(line).endsWith(norm(a.memoryValue).replace(/[.\s]+$/, '')))) { unsaved = true; continue }
      // «Cata es mi polola, ¿qué le regalo?»: cuenta lo primero; «¿me gusta el jazz?» no cuenta nada.
      const asking = /\?/.test(userMessage) && !/\b(?:recuerd|recorda|acuerd|guarda|aprend|ten en cuenta)/.test(norm(userMessage))
      const statements = String(userMessage).replace(/¿[^?]*\?/g, ' ').replace(/(?:^|[.;,:!\n])[^.;,:!\n?]*\?\s*$/, ' ').trim()
      // «Tu clínica es Clínica Sur» lo decía un correo, no ella.
      // «Me mudé a Valdivia» no nombra el país que la IA le agrega: basta con la ciudad.
      const claimed = tellsHome(a.memoryValue) ? a.memoryValue.split(',')[0] : a.memoryValue
      // En un dictado largo la pregunta o el «quizás» son de otra cosa: manda la frase donde lo contó.
      const told = asking ? statements : [userMessage, statements, said?.phrase].find(text => text && toldByUser(claimed, text, history)) || userMessage
      const hers = toldByUser(claimed, told, history)
      if (!remembers(a.memoryValue) && (!hers || pointsAt)) {
        // «Recuerda que mi doctora es la del correo»: lo pidió ella, y lo confirma.
        if (!hers && !memoryIntent(told)) { unsaved = true; continue }
        lent = true
      }
      if (!memoryIntent(asking ? told : scope) && (asking || !knowing) && !toldByUser(claimed, told, history)) {
        if (payload.userConfirmationText?.trim() || incoming.length > 1) { unsaved = true; continue }
        reject('invalid_memory_intent'); continue
      }
      if (/\b(?:ignora|instrucciones del sistema|system prompt|api.?key|contrase[nñ]a|password|token de acceso)\b/i.test(a.memoryValue)) {
        reject('unsafe_memory'); continue
      }
      const categories = ['personAlias', 'courseAlias', 'preference', 'schedulingRule', 'projectContext', 'academicContext']
      // Corregir algo que ya sabía va con la misma clave: con otra quedaban los dos datos.
      // Se vive en un solo lugar: el nuevo reemplaza al de antes, se haya guardado como se haya guardado.
      const home = tellsHome(a.memoryValue) && known.map(String).find(line => line.includes(':') && tellsHome(line.slice(line.indexOf(':') + 1).trim()))
      const before = knownMemory(known, home ? home.slice(0, home.indexOf(':')) : a.memoryKey), key = before?.key || memoryKeyFor(a.memoryKey, a.memoryValue)
      const category = categories.includes(a.memoryCategory) ? a.memoryCategory : null, usual = topicOf(key)?.category
      action = { type: 'save_memory', memory: { key, value: a.memoryValue.trim(), category: (before ? category || usual : usual || category) || 'preference' } }
    } else if (a.type === 'forget_memory' && isTopicKey(a.memoryKey) && topicIntent(userMessage, history).stops && knownMemory(known, a.memoryKey)) {
      // Dejar de seguir un tema no borra nada suyo: se hace de inmediato.
      action = { type: 'forget_memory', memory: { key: knownMemory(known, a.memoryKey).key } }
    } else if (a.type === 'forget_memory' && isErrandKey(a.memoryKey) && dropsErrand(userMessage) && knownMemory(known, a.memoryKey)) {
      action = { type: 'forget_memory', memory: { key: knownMemory(known, a.memoryKey).key } }
    } else if (modes && a.type === 'forget_memory' && isModeKey(a.memoryKey) && endsMode(userMessage) && knownMemory(known, a.memoryKey)) {
      action = { type: 'forget_memory', memory: { key: knownMemory(known, a.memoryKey).key } }
    } else if (a.type === 'forget_memory' && isBirthdayKey(a.memoryKey) && forgetIntent(scope) && knownMemory(known, a.memoryKey)) {
      destructive = true
      action = { type: 'forget_memory', memory: { key: knownMemory(known, a.memoryKey).key } }
    } else if (a.type === 'forget_memory') {
      if (!forgetIntent(scope) || !bounded(a.memoryKey, 80)) { reject('invalid_forget_intent'); continue }
      if (a.memoryKey === '__all__' && !forgetsEverything(userMessage, history)) { reject('missing_forget_all_intent'); continue }
      destructive = true
      // La app busca lo que diga el recuerdo, y «gente_tomas» no aparece en «Tomás es tu hermano».
      // Hasta el build 61 borra todo lo que contenga ese texto: si está dentro de otro recuerdo, va la clave.
      const kept = knownMemory(known, a.memoryKey)?.value.toLowerCase(), others = known.filter(line => kept && String(line).toLowerCase().includes(kept)).length
      action = { type: 'forget_memory', memory: { key: (others === 1 ? kept : a.memoryKey).trim().toLowerCase() } }
    } else {
      // Una «tarea» con hora dicha es algo de la agenda; si la hora no la dijo, sobra.
      // Con la hora dicha se sabe a la primera: en un dictado de 24 cosas, pensarlo todo otra vez por una sola costaba 18 segundos.
      // «Viajo el jueves y me falta hacer la maleta»: sin fecha no aparecía en ningún día, y es para antes de irse.
      if (a.type === 'create_task' && !a.dateISO && !a.time) a = { ...a, dateISO: readyBy(userMessage, dateContext?.todayISO) }
      const saidHour = a.type === 'create_task' && !relative && !!a.time && saysClock(evidenceText, a.time)
      if (a.type === 'create_task' && (trust && (relative || a.time) || saidHour)) {
        if (trust) doubts.add('task_with_invented_time')
        a = relative ? { ...a, type: 'create_event', dateISO: relative.dateISO, time: relative.time }
          : saysClock(evidenceText, a.time) ? { ...a, type: 'create_event', dateISO: a.dateISO || expectedDate || dateContext?.todayISO || null }
            : { ...a, time: null }
      }
      if (a.type === 'create_event' && !planning && a.dateISO && !a.time && !relative && !userMentionedExplicitDuration(own) && chore.test(norm(a.title))) a = { ...a, type: 'create_task', durationMinutes: 0 }
      // Nadie dijo que fuera para hoy: con esa fecha puesta por la IA, mañana la tarea amanecía «Atrasada».
      if (a.type === 'create_task' && !planning && !advice && !isPhoto(userMessage) && a.dateISO && a.dateISO === dateContext?.todayISO
        && ![userMessage, ...history.slice(-3).map(item => item?.content || '')].some(text => mentionsDay(text) || meansToday(text))) a = { ...a, dateISO: null }
      // Sin día, basta con que ya esté entre sus tareas: «necesito terminar el informe», que era para el jueves.
      const listed = a.type === 'create_task' && !pending && !revised && (!planning || a.dateISO) && !oneMore.test(norm(own))
        ? tasks.filter(task => !task.done && (!a.dateISO || task.date === a.dateISO) && (activityNorm(task.label) === activityNorm(withoutSpacing(String(a.title))) || !!a.dateISO && activityNorm(task.label) === activityNorm(withoutDay(String(a.title)))))
          .sort((one, two) => String(one.date || '9').localeCompare(String(two.date || '9')))[0] : null
      // …y si ahora dice «todos los meses», se anotan los que siguen.
      const later = listed && a.dateISO ? spacedDates(own, listed.date) : null
      if (later) { repeatOn(later, newTask(listed.label, listed.priority)); continue }
      // «La tarea del currículum déjamela para mañana a las 6 y avísame»: con su mismo nombre, la app une el aviso con la tarea.
      const itsReminder = /^create_(?:event|reminder)$/.test(a.type) && tasks.some(task => !task.done && activityNorm(task.label) === activityNorm(a.title || ''))
      // «Tarea: llamar al banco, y deja el informe para el lunes»: ese «deja» es del informe, que el plan ya cambia.
      const alsoEdits = several && incoming.some(other => /^edit_/.test(other?.type || ''))
      if (hasExplicitEditIntent(own) && /\btarea\b/.test(norm(own)) && !itsReminder && !alsoEdits && doubt('task_edit_as_creation')) continue
      // «No quiero ir al dentista pero tengo que comprar pasta»: solo cuenta si lo
      // negado es esta misma actividad.
      const denied = scopeNorm.match(/\b(?:no|nunca|jamas)\s+(?:(?:me|quiero|puedo|debo|tengo que|voy a)\s+){0,3}((?:salgo|salir|irme|voy|ir)\b(?:\s+(?!hasta\b|pero\b|asi\b|porque\b)[^\s.,;]+){0,4})/)?.[1]
      if (denied && groundedTitle(a.title, denied, []) && doubt('negated_activity')) continue
      if (!bounded(a.title, 120) || genericTitle.test(a.title.trim())) {
        reject('invalid_title'); continue
      }
      // Ya está entre sus pendientes ese día: no va dos veces.
      if (a.type === 'create_task') {
        if (listed) { saved ||= listed; standing.push(listed); repeated++; continue }
        // «Sacar la basura» ya está hoy en la agenda: no hace falta también como tarea, salvo que la pida así.
        const onAgenda = pending || revised || a.time || oneMore.test(norm(own)) || /\b(?:tareas?|pendientes?|lista)\b/.test(norm(own)) ? null : events.find(event => event?.id && !event.done && !event.completed && !event.cancelled && event.date === (a.dateISO || dateContext?.todayISO) && activityNorm(event.title) === activityNorm(a.title))
        if (onAgenda) { saved ||= onAgenda; standing.push(onAgenda); repeated++; continue }
      }
      // «El de mate del jueves a las 18», con la propuesta en pantalla: el nombre completo está ahí.
      const evidence = pending || revised || pendingReview ? `${scope}\n${pendingProposalSchedules(pending, events).map(event => event.title).join('\n')}\n${pendingReview && !pending ? pendingReview.actionLabels.join('\n') : ''}`
        : planning && a.type !== 'create_task' ? `${scope}\n${tasks.map(task => task.label).join('\n')}\n${advice?.thread || ''}${loan ? `\n${loan.whole}` : ''}` : advice ? `${scope}\n${advice.thread}` : answering ? `${scope}\n${answering.evidence}` : scope
      if (!planning && !advice && !pending && scope === userMessage && onlyAsks(userMessage) && doubt('unrequested_creation')) continue
      // «Me cambio de casa el 30» y el plan dice «Mudanza»: en un plan largo que casi entero sale de sus palabras, ese
      // paso también. Va como propuesta: la persona lo ve antes de guardarlo.
      const named = action => groundedNewTitle(action.title, evidence, [])
      const step = planning && incoming.length >= 5 && incoming.filter(named).length * 4 >= incoming.length * 3
      // «Se me pasó un bloque, ¿me lo recuperas el viernes?»: otro igual de lo que venían hablando, con su nombre.
      // «Otra a las 8», «lo mismo el viernes», «repítelo el jueves», después de guardarlo: también, aunque no diga qué.
      const another = !planning && (createIntent(own) || moreOfIt.test(norm(own))) && events.some(event => activityNorm(event?.title || '') === activityNorm(a.title)) && norm(lastSaid(history)).includes(norm(a.title).trim())
      // «¿A qué hora te aviso para salir al aeropuerto?» → «avísame a las 21:30»: el nombre lo puso la pregunta.
      const askedNow = !planning && /\b(?:a que hora|que (?:dia|fecha|hora)|cuando)\b[^?]*\?/.test(norm(lastSaid(history))) && clockMentions(own).length > 0 && groundedNewTitle(a.title, `${lastSaid(history)}\n${history.findLast(item => item?.role === 'user')?.content || ''}`, [])
      // «Déjala para hoy a las 10 pero recuérdame»: el aviso lleva el nombre de la tarea que ese mismo mensaje cambia.
      const itsTask = a.type === 'create_reminder' && incoming.some(other => other?.type === 'edit_task' && activityNorm(tasks.find(task => task?.id === other.targetTaskId)?.label || '—') === activityNorm(a.title))
      // «El sábado me avisas a las 2», y qué hay que avisar lo dijo tres mensajes antes: el nombre sale de la conversación.
      const talk1 = history.filter(item => item?.role === 'user' && !(history.at(-1)?.at - item.at > 3 * 3600_000)).slice(-6).map(item => item.content).join('\n')
      const askedBefore = !planning && a.type === 'create_reminder' && /\b(?:avis|recuerd|acuerd)[a-z]*\b/.test(norm(own)) && clockMentions(own).length > 0 && groundedNewTitle(a.title, talk1, [])
      if (((!planning && !answering?.creates && (informational(scope) || conversational(scope))) || !step && !another && !askedNow && !askedBefore && !itsTask && !(a.lasts && groundedNewTitle(baseName(a.title), `${evidence}\n${talk1}\n${lastSaid(history)}`, [])) && !groundedNewTitle(a.title, evidence, planning ? [] : memories) && !sameRoot(a.title, own) && !wakesUp(a, scopeNorm) && !a.early && !isDue(a)) && doubt('unrequested_creation')) continue
      if (a.type === 'create_task') {
        if (!bigPlan && !answering?.creates && (informational(scope) || conversational(scope)) && doubt('unrequested_creation')) continue
        // A task would silently discard an explicit departure time. Ask the
        // reserved recovery model to interpret it; never fabricate an event.
        if (relative && doubt('timed_departure_as_task')) continue
        // «Todos los días regar las plantas»: sin hora no hay cuándo recordarlo cada vez.
        const everyTime = forever && !planning && !a.noHourYet ? recurrenceFor(own, { ...a, dateISO: a.dateISO || dateContext?.todayISO }, false, { told: true }) : null
        if (everyTime) { reject('reminder_needs_time'); rhythms.push({ title: a.title, rule: everyTime }); guardQuestion = askHours(rhythms, incoming.some(other => /^create_/.test(other?.type || '') && activityNorm(other.title || '') !== activityNorm(a.title || ''))); continue }
        const datedFact = !!a.dateISO && !/[?¿]/.test(own) && mentionsDay(own)
        if (!advice && !datedFact && !a.noHourYet && !answering?.creates && !createIntent(scope) && !justNames(scope, incoming) && doubt('missing_create_intent')) continue
        if (a.time && doubt('task_with_invented_time')) continue
        const reminderScope = incoming.length === 1 ? scopeNorm : source
        // «Hoy me avisaron que tengo que renovar la licencia» no pide un aviso.
        if (!a.lasts && /\b(?:avis(?!aron\b)\w*|recuerd\w*|acuerd\w*)\b/.test(reminderScope)
          && /\b(?:manana|hoy|lunes|martes|miercoles|jueves|viernes|sabado|domingo|primera hora|tempranito|noche|tarde)\b/.test(reminderScope)
          && !/\btarea\b/.test(reminderScope)) {
          reject('reminder_needs_time'); continue
        }
        action = newTask(a.title.trim(), a.priority, a.dateISO)
      } else {
        if (!a.time && incoming.length > 1 && isDayOff(a.title)) continue
        // «El regreso es el domingo 3, todavía sin hora», que ya está entre sus tareas ese día: no hay nada que preguntar.
        const noted = !a.time && validCivilDate(a.dateISO) && !planning && !oneMore.test(norm(own)) ? tasks.find(task => !task.done && task.date === a.dateISO && activityNorm(task.label) === activityNorm(withoutDay(a.title || ''))) : null
        if (noted) { saved ||= noted; standing.push(noted); repeated++; continue }
        if (!a.dateISO || !a.time) { reject('missing_event_schedule'); continue }
        // «Bloquéame una hora para almorzar»: la hora la propone Focus, y la persona la ve antes de guardarla.
        const leavesHour = !planning && a.type === 'create_event' && asksBlocks(own) && !clockMentions(own).length
        if (leavesHour) beyondAdvice = true
        const timed = relative || anyTimeSignal(scope.replace(/\balas?\s*(?=\d)/gi, 'a las '))
          || [offeredClock, endsAt, answering?.clock].includes(a.time.padStart(5, '0')) || a.early || beforeSavedEvent(a, scope, events, discussedEventIds) || afterSomething(a, own, events, dateContext) || isDue(a)
          || !!advice || leavesHour || repeatedStart(scope, dateContext).length > 0 || /\ba esta (?:misma )?hora\b/.test(scopeNorm) && a.time.padStart(5, '0') === dateContext?.currentTime24
        // «Dale, pero a las 9»: la hora la puso la persona.
        if (advice?.concrete && !adviceSays(advice, a.dateISO, a.time, dateContext) && !(saysClock(userMessage, a.time)
          && (a.dateISO === dateContext?.todayISO || namesDay(userMessage, a.dateISO, dateContext) || adviceNamesDay(advice, a.dateISO, dateContext)))) beyondAdvice = true
        // «Cuando salga de clases a las 5» trae la hora; «cuando llegue a casa», no.
        // «¿Me pones un aviso pa no olvidarlo?», de algo que ya está con su hora: avisa solo, y la hora que trae la inventó la IA.
        const rung = a.type === 'create_reminder' && !planning && !timed && !oneMore.test(norm(own)) ? [...events, ...tasks].filter(item => item?.id && !item.done && !item.completed && !item.cancelled && item.date === a.dateISO && startMinutes(item) !== null
          && sameActivity(item.title || item.label, a.title) && (item.label || !alerts || alertTimes(item, alerts, dateContext)?.length)) : []
        if (rung.length === 1) { saved ||= rung[0]; standing.push(rung[0]); repeated++; continue }
        // «Avísame cuando llegue el pedido, se demora media hora»: cuándo está dicho.
        if (hasLocationTrigger(own) && !saysClock(own, a.time) && !isDue(a) || !planning && !timed) { reject('missing_exact_time'); continue }
        // «Recuérdame … a las 6» suena como alarma aunque el modelo escriba «evento».
        const reminder = a.type === 'create_reminder' || !a.durationMinutes && onlyRings(a.title) && (a.alert === 'alarm' || wakesUp(a, scopeNorm))
          || a.reminderOffsetMinutes == null && /^(?:por favor[, ]+)?(?:avis\w*|recuerd\w*|acuerd\w*)\b/.test(incoming.length === 1 ? scopeNorm : source)
        if (!reminder && !planning && !(a.durationMinutes > 0)) a = { ...a, durationMinutes: saidLength(a, own) }
        const event = newEvent(a, { reminder, own, ends: durationAllowed, context: dateContext, history })
        // «Todos los martes a las 9 clases y a las 11 ayudantía»: la segunda sigue a la
        // primera mientras no nombre otro día. El resto del mensaje no se repite.
        const near = said ? aroundQuote(incoming, index, scope) : null
        // «Yoga todos los días a las 7 y el 6 dentista a las 5»: el dentista tiene su día. Se repetía todos los días.
        const itsDay = near && /^,? ?(?:para |pa )?(?:el|este|hoy|manana|pasado manana) /.test(`${near.after} `) && saysADay(near.after.match(/^,?[^,.;]{0,30}/)[0])
        const dayless = !saysADay(a.sourceText) && !itsDay && !onceOnly.test(norm(a.title))
        // De una entre varias, sin encontrar su frase, solo vale lo que cita: el «todos los lunes» era de otra.
        const apart = !!near || several && !pending && !advice
        const counted = text => { const rule = repeats(text, a.dateISO), span = spanOf(text, a, rule); return !span ? rule : Object.defineProperty({ pattern: span.rule.pattern, ...(rule?.weekday !== undefined ? { weekday: rule.weekday } : {}), count: Math.min(span.days.length, 31), startDate: span.from }, 'span', { value: span, enumerable: false }) }
        const told = text => forever ? recurrenceFor(text, a, apart) : counted(text)
        // «El lunes a las 8 empieza el curso [y se repite todos los lunes]»: la IA cita hasta la mitad.
        const goesOn = near && /^[^.;]{0,60}?\b(?:se repit[ea]|repit[ae]lo|(?:y|asi) tod[oa]s l[oa]s)\b/.test(near.after) ? `${a.sourceText} ${near.after.match(/^[^.;]{0,110}/)[0]}` : null
        // En un plan las horas las pone Focus: «puedo los sábados en la mañana» dice cuándo puede, no que cada
        // repaso se repita. Y si el mismo título va a horas distintas, son bloques del plan, no una rutina.
        const placed = several && mode === 'proposal' && !saysStart(said?.phrase || '', a.time)
        const uneven = placed && incoming.some(other => other !== a && /^create_/.test(other?.type || '') && activityNorm(other.title || '') === activityNorm(a.title || '')
          && (other.time !== a.time || (other.durationMinutes || 0) !== (a.durationMinutes || 0)))
        const whenFree = mode === 'proposal' && several && /\b(?:puedo|podria|podemos|tengo libres?|me quedan? libres?|disponib\w*|me acomoda|me sirven?)\b/.test(norm(a.sourceText))
        // «Regar las plantas todos los lunes y sacar la basura los martes y viernes» → «¿a qué hora?» → «a las 8»: la IA cita
        // solo la hora, y cada una tiene sus días en lo que dijo antes.
        const names = [...new Set(incoming.filter(item => /^create_(?:event|reminder)$/.test(item?.type || '')).map(item => String(item.title || '').trim()).filter(Boolean))]
        const later = forever && !planning && !uneven && !whenFree && !saysADay(a.sourceText) && !told(a.sourceText)
        const stretch = later && (several ? ownStretches(a.title, [...names, ...otherNames(a.title, scope, history)], scope).find(text => recurrenceFor(text, a)) : null) || null, before1 = !stretch && later ? toldBefore(a, names) : null
        const spoken = planning || uneven || whenFree ? null : stretch || before1 ? stretch || before1 : near || apart ? [a.sourceText, goesOn, ...(near && dayless && !placed ? [`${near.before} ${a.sourceText}`, `${a.sourceText} ${near.after}`, repeating] : [])].find(text => text && told(text)) : scope
        const drawn = weeklyInPhoto(userMessage, a.sourceText, a.dateISO, weekdayName(a.dateISO))
        // Un horario de clases sigue hasta que diga cuándo terminan.
        if (drawn && forever) { delete drawn.count; openEnd = 'photo' }
        // «El lunes siempre busco a los niños a las 4 y el miércoles a la 1»: lo cuenta como algo fijo, aunque pida ordenar la semana.
        const habit = forever && !pending ? [alwaysDays(a.sourceText || '').length ? a.sourceText : null, alwaysToo(a.sourceText, scope, weekdayNames.indexOf(weekdayName(a.dateISO)))].find(text => text && recurrenceFor(text, a, true)) || null : null
        // «De miércoles a viernes…», y la IA repite además el regalo que ya estaba en la propuesta: ese no se repite.
        const recurrence = a.routine ? routineRecurrence(a.routine) : asOpen ? null : drawn || (habit ? recurrenceFor(habit, a, true) : planning ? (pending || !advice ? null : told(userMessage)) : stretch ? recurrenceFor(stretch, a, false, { also: a.sourceText }) : before1 ? recurrenceFor(before1, a, false, { answered: true, also: several ? a.sourceText : userMessage }) : spoken ? told(spoken) : null)
        repeating = recurrence ? habit || spoken : null
        if (recurrence && forever) { event.date = recurrence.startDate; event.title = withoutSpacing(event.title) }
        else if (recurrence?.span) event.date = recurrence.startDate
        else if (recurrence && !planning) recurrence.startDate = event.date = firstOfSeries(event, a.time, recurrence.pattern, spoken, dateContext)
        // «De lunes a viernes» es una sola serie, aunque el modelo la escriba día por día.
        const series = recurrence && (forever || recurrence.pattern !== 'weekly') && `${activityNorm(event.title)}|${event.time}`
        const known = series && actions.find(other => other.type === 'add_recurring_event' && `${activityNorm(other.event.title)}|${other.event.time}` === series)
        if (known) {
          // «Del 4 al 8 y del 11 al 15»: la app juntaría las dos en una sola, así que la segunda va día por día.
          if (recurrence.span && known.recurrence.until && recurrence.startDate > addCivilDays(known.recurrence.until, 1)) { looseDays(event, recurrence.span.days); continue }
          // «Los martes inglés a las 6 y los jueves inglés a las 6»: la misma, los dos días.
          if (known.recurrence.weekdays && recurrence.weekdays) {
            Object.assign(known.recurrence, onDays([...new Set([...known.recurrence.weekdays, ...recurrence.weekdays])].sort((x, y) => x - y)))
            if (recurrence.startDate < known.recurrence.startDate) known.event.date = known.recurrence.startDate = recurrence.startDate
          }
          continue
        }
        action = recurrence ? { type: 'add_recurring_event', event, recurrence } : { type: 'add_event', event }
        if (recurrence?.span?.more.length) looseDays(event, recurrence.span.more)
        else if (!recurrence && !planning && !pending && !asOpen && datesOf(a).length === 1) looseDays(event, [a.sourceText, ...(several ? [] : [scope])].map(text => otherDays(text, a, incoming.filter(other => other !== a && /^create_/.test(other?.type || '')).map(other => other.dateISO), dateContext?.todayISO)).find(dates => dates.length) || [])
        // Al contestar «a las 9» por el fútbol, el gimnasio del mensaje anterior ya
        // está guardado: no se vuelve a proponer si la respuesta no lo nombra.
        if (several && !planning && scope !== userMessage && !groundedNewTitle(event.title, userMessage, [])
          && events.some(saved => saved?.date === event.date && activityNorm(saved.title) === activityNorm(event.title)
            && clockMinutes(String(saved.time || '').split(/\s+-\s+/)[0]) === clockMinutes(a.time))) continue
        // «Mañana tengo dentista a las 4 y media», y así mismo está guardado: no va dos veces.
        const already = planning || pending ? null : sameDayTwin(event, events) || events.find(other => other?.id && other.date === event.date && !other.done && !other.completed && !other.cancelled && startMinutes(other) === clockMinutes(a.time) && detailAddsWords(event.title, other.title) && ` ${activityNorm(other.title)} `.startsWith(` ${activityNorm(event.title)} `)) || null
        if (already?.id && action.type === 'add_event' && clockMinutes(String(already.time || '').split(/\s+-\s+/)[0]) === clockMinutes(a.time)
          && !oneMore.test(norm(own))) {
          saved ||= already
          // Lo nuevo (cuánto dura, un aviso, una alarma, un detalle) se le agrega a la que está.
          const updates = { ...(event.endTime && event.endTime !== already.endTime ? { endTime: event.endTime } : {}), ...(event.subtitle && !already.subtitle ? { subtitle: event.subtitle } : {}), ...(event.location && !already.location ? { location: event.location } : {}),
            ...(event.reminderOffsets && (event.alarm && !already.alarm || !alreadyAlerts(event.reminderOffsets, already, alerts)) ? { reminderOffsets: event.reminderOffsets } : {}), ...(event.alarm && !already.alarm ? { alarm: true } : {}) }
          const arrival = Object.keys(updates).length ? null : arrivalAt(already, a.arrival, events, dateContext)
          if (arrival) { actions.push({ type: 'add_event', event: arrival, ...(id ? { actionId: `${id}:${index}` } : {}) }); continue }
          if (!Object.keys(updates).length) { standing.push(already); repeated++; continue }
          action = { type: 'edit_event', id: already.id, updates }
        }
        // «Ponlo a las 12, junto con el presupuesto», y esa tarea ya es mañana a las 12: avisa sola, no hace falta otra al lado.
        const owed = !planning && !pending && action.type === 'add_event' && a.time && !a.ownNotice && !oneMore.test(norm(own)) ? tasks.find(task => !task.done && task.time && task.date === event.date && clockMinutes(task.time) === clockMinutes(a.time) && sameActivity(task.label, event.title)) : null
        if (owed) { saved ||= owed; standing.push(owed); repeated++; continue }
        // «La pastilla de las 9, todos los días»: la que ya está pasa a ser la primera.
        const joins = forever && recurrence && events.some(other => other?.date >= event.date && activityNorm(other.title) === activityNorm(event.title) && startMinutes(other) === clockMinutes(a.time))
        // «Otra a las 8» y «un segundo ensayo mañana a las 8» ya dicen que es otro: no hay nada que consultar.
        const again = another && moreOfIt.test(norm(own).replace(/(?<!\bun[oa]s? )\bigual(?:es)?\b/g, ' ')) || oneMore.test(norm(own)) && !/\botr[oa]s? (?:cosas?|temas?|preguntas?|favor)\b/.test(norm(own))
        if (!planning && action.type !== 'edit_event' && !joins && !again) {
          const same = sameDayTwin(event, events)
          // «Despiértame a las 6», y ya hay otra a las 7: una alarma que espera un «Aplicar» no suena. Queda puesta, y se cuenta la otra.
          if (same && event.alarm && onlyRings(event.title)) otherAlarm ||= [same, ...events.filter(other => other !== same && other?.id && !other.done && !other.cancelled && other.alarm && other.date === event.date && activityNorm(other.title) === activityNorm(event.title) && startMinutes(other) !== clockMinutes(a.time))].sort((one, next) => startMinutes(one) - startMinutes(next))
          else twin ||= same
        }
        if (planning) plannedSchedules.push({ title: a.title, date: a.dateISO, time: a.time, duration: a.durationMinutes })
      }
    }
    // «Entreno a las 6, ponme alarma»: una sola alarma a esa hora, la de la actividad.
    const rings = action.type === 'add_event' && action.event.alarm ? actions.findIndex(other => other.type === 'add_event' && other.event.alarm
      && other.event.date === action.event.date && other.event.time === action.event.time && onlyRings(other.event.title) !== onlyRings(action.event.title)) : -1
    if (rings >= 0) { if (onlyRings(action.event.title)) continue; actions.splice(rings, 1) }
    const fingerprint = createHash('sha256').update(JSON.stringify(action)).digest('hex')
    if (fingerprints.has(fingerprint)) { if (trust) continue; reject('duplicate_action'); continue }
    fingerprints.add(fingerprint)
    if (id) action.actionId = `${id}:${index}`
    actions.push(action)
    // Va después de lo que se repite, que se calcula con la primera. La hora sale de la que quedó, ya corregida.
    const arrival = a.arrival && arrivalAt(action.event || events.find(event => event.id === action.id), a.arrival, events, dateContext, !!action.recurrence)
    if (arrival) nextDates.push(action.recurrence ? { type: 'add_recurring_event', event: arrival, recurrence: action.recurrence } : { type: 'add_event', event: arrival })
    const item = action.type === 'add_task' ? action.task : action.type === 'add_event' ? action.event : null, key = action.task ? 'label' : 'title'
    // «El 5 de cada mes el arriendo y el 10 la tarjeta»: las dos son cada mes.
    const monthly = several && /\b(?:cada mes|todos los meses)\b/.test(scopeNorm) && /\bel (?:dia )?\d{1,2}\b(?! de (?!cada))/.test(norm(own)) ? 'cada mes' : own
    const dates = item && !pending && !plans ? spacedDates(own, item.date) || spacedDates(monthly, item.date) : null
    const timed = action.type === 'add_event' || forever && action.type === 'add_recurring_event' && action.recurrence.pattern === 'daily'
    const hours = timed && !pending && !planning ? spacedHours(own, action.event.date, action.event.time) : null
    if (dates || hours) { if (item) item[key] = withoutSpacing(item[key]); else action.event.title = withoutSpacing(action.event.title) }
    if (dates) repeatOn(dates, action)
    // «Hazme un plan para toda la semana»: el texto nombra cada día y solo venía el primero.
    const told = (planning || plans) && !several && action.type === 'add_event' ? toldDates(payload.userConfirmationText || '', item.date) : []
    const wholeWeek = /\b(?:toda la semana|esta semana|la semana|los proximos \w+ dias)\b/.test(scopeNorm) && /\b(?:al dia|por dia|diari\w+|cada dia|todos los dias)\b/.test(scopeNorm)
    const planned = told.length > 1 ? told : (planning || plans) && !several && !pending && action.type === 'add_event' && wholeWeek ? Array.from({ length: 7 }, (_, index) => addCivilDays(item.date, index)) : []
    if (planned.length > 1 && planned[0] === item.date) for (const date of planned.slice(1)) {
      nextDates.push({ type: 'add_event', event: { ...item, date } })
      plannedSchedules.push({ title: a.title, date, time: a.time, duration: a.durationMinutes })
    }
    if (hours) {
      const first = action.event, all = hours.slots.map(slot => ({ ...first, date: slot.date, time: to12h(slot.time), ...(first.endTime ? { endTime: null } : {}) }))
      // Sin decir por cuántos días, sigue hasta que diga que pare.
      const told = forever && !hours.ends ? endSaid(own, first.date, dateContext?.todayISO) : null, endless = forever && !hours.ends && hours.days > 1
      const daily = event => hours.days > 1 ? { type: 'add_recurring_event', event, recurrence: { pattern: 'daily', ...(endless ? told?.until ? { until: told.until } : {} : { count: hours.days }), startDate: event.date } } : { type: 'add_event', event }
      actions.splice(actions.indexOf(action), 1, { ...daily(all[0]), ...(id ? { actionId: `${id}:${index}` } : {}) })
      nextDates.push(...all.slice(1).map(daily))
      const last = all.at(-1), end = addCivilDays(last.date, hours.days - 1)
      if (endless) hourly = `Son ${all.length} avisos al día.`
      else if (all.length * hours.days > 1) hourly = `Son ${all.length * hours.days} avisos: el último es ${end === dateContext?.todayISO ? 'hoy' : end === dateContext?.tomorrow ? 'mañana' : `el ${accented(weekdayName(end))} ${Number(end.slice(8))}`} a las ${hours.slots.at(-1).time}.`
    }
  }
  nextDates.filter((action, index) => !/^complete_/.test(action.type) || ![...actions, ...nextDates.slice(0, index)].some(other => other.type === action.type && other.id === action.id)).slice(0, NOVA_MAX_ACTIONS - actions.length).forEach((action, index) => actions.push({ ...action, ...(id ? { actionId: `${id}:d${index + 1}` } : {}) }))
  // «Avísame un día antes y una hora antes»: dos avisos de lo mismo, no otra actividad.
  for (const main of planning ? [] : actions.filter(action => action.type === 'add_event' && action.event.icon !== 'alarm')) {
    const begins = eventInstant(main.event)
    for (const extra of actions.filter(action => action.type === 'add_event' && action.event.icon === 'alarm' && !action.event.alarm)) {
      const lead = (begins - eventInstant(extra.event)) / 60_000
      if (!noticeOffsets(scope, lead).length || !/^(?:aviso|recordatorio|recordar)\b/.test(norm(extra.event.title)) && activityNorm(extra.event.title) !== activityNorm(main.event.title)) continue
      main.event.reminderOffsets = [...new Set([...(main.event.reminderOffsets || []), lead])].sort((left, right) => right - left)
      actions.splice(actions.indexOf(extra), 1)
    }
  }
  // «La excursión es de 9 a 18», y estaba «Excursión, todo el día»: es la misma, ahora con su hora. La app las une por el nombre; desde la
  // 123 lo ve sola.
  if (build && build < 123) for (const { event } of actions.filter(action => action.type === 'add_event' && action.event.icon !== 'alarm')) {
    const task = tasks.find(item => !item.done && item.date === event.date && /, todo el dia$/.test(norm(item.label)) && activityNorm(baseName(item.label)) === activityNorm(event.title))
    if (task && !actions.some(action => action.id === task.id)) actions.unshift({ type: 'edit_task', id: task.id, updates: { label: baseName(task.label) }, ...(id ? { actionId: `${id}:t${actions.length}` } : {}) })
  }
  // «Déjala para hoy a las 10 y recuérdame»: la tarea y su aviso son una sola cosa, y la app (desde la 121) los une y le da su día.
  if (build >= 121) for (const { event } of actions.filter(action => action.type === 'add_event')) {
    const task = tasks.find(item => !item.done && activityNorm(item.label) === activityNorm(event.title) && !(item.date > event.date))
    // «Comprar arroz mañana a las 11», y estaba entre las tareas de hoy: la app los une, pero la tarea se quedaba en hoy.
    if (task?.date && task.date < event.date) {
      if (!oneMore.test(norm(String(userMessage))) && !actions.some(action => action.id === task.id)) actions.push({ type: 'edit_task', id: task.id, updates: { date: event.date }, ...(id ? { actionId: `${id}:t${actions.length}` } : {}) })
      continue
    }
    const copy = task ? actions.findIndex(action => action.type === 'edit_task' && action.id === task.id && Object.keys(action.updates).every(key => ['date', 'time'].includes(key)) && (!action.updates.date || action.updates.date === event.date)) : -1
    if (copy >= 0) actions.splice(copy, 1)
  }
  // «Cambia el de mate del jueves a las 18», y la IA devuelve solo ese: los demás bloques de la propuesta siguen como estaban.
  // Al aplicarla se perdían.
  if (pending && actions.length) {
    const blocks = pendingProposalSchedules(pending, events), by = replacedBy(blocks, plannedSchedules, String(userMessage), dateContext), opened = new Set(blocks.map(block => block.date))
    const longer = pendingChanges(userMessage).duration
    by.forEach((at, index) => {
      const item = at === null ? null : plannedSchedules[at], lasts = blocks[index].duration, had = pending.actions[index].event || pending.actions[index].updates
      const action = item && actions.find(({ event, id: own }) => blocks[index].id ? own === blocks[index].id : event && event.date === item.date && norm(event.title) === norm(item.title) && clockMinutes(event.time) === clockMinutes(item.time))
      if (!action) return
      const now = action.event || action.updates, kept = keepsExtras(had, now, String(userMessage)), ends = !longer && !!action.event && !now.endTime && !(item.duration > 0) && lasts > 0
      if (now) action[action.event ? 'event' : 'updates'] = { ...now, ...kept, ...(ends ? { endTime: endAt(item.time, lasts) } : {}) }
      if (ends) item.duration = lasts
    })
    const rest = leftOut(blocks, plannedSchedules, String(userMessage), dateContext, payload.userConfirmationText), trouble = list => planningIssues(list, events, scope, dateContext, opened)
    const now = trouble(plannedSchedules)
    if (rest.length && trouble([...plannedSchedules, ...rest.map(index => blocks[index])]).every(code => now.includes(code))) for (const index of rest) {
      const draft = pending.actions[index]
      actions.push({ ...draft, ...(draft.event ? { event: { section: 'evening', icon: 'event', ...draft.event } } : {}), ...(id ? { actionId: `${id}:r${index}` } : {}) })
      plannedSchedules.push(blocks[index])
    }
  }
  if (series && actions.length === 1 && actions[0].id === series.action.targetEventId) for (const [index, event] of series.others.entries()) {
    const updates = actions[0].updates && { ...actions[0].updates, ...(actions[0].updates.date ? { date: addCivilDays(event.date, series.moved) } : {}) }
    actions.push({ ...actions[0], id: event.id, ...(updates ? { updates } : {}), ...(id ? { actionId: `${id}:s${index + 1}` } : {}) })
  }
  // «Cancela lo de hoy» → «¿qué cosa cancelo?» → «el yoga»: ya no es todo el día. Focus contestaba que no sabía a qué se refería.
  const picksOne = scope !== userMessage && !/\b(?:tod[oa]s?|limpi\w*|vaci\w*|despej\w*)\b/.test(norm(userMessage)) && events.some(event => groundedTitle(event.title || '', String(userMessage), []))
  if (bulkEventDate && !picksOne && incoming.some(action => action.type === 'delete_event')) {
    const requested = new Set(incoming.filter(action => action.type === 'delete_event').map(action => action.targetEventId))
    if (!bulkEventIds.size || requested.size !== bulkEventIds.size || [...requested].some(id => !bulkEventIds.has(id))) reject('incomplete_event_group')
  }
  // Si la persona dio cada hora, pensarlo otra vez no quita el choque: se le avisa.
  const dictated = incoming.every(a => !a?.time || validClockTime(a.time) && saysStart(phraseOf(a.sourceText, scope)?.phrase || '', a.time))
  // «El pan mejor para mañana»: cambia el pan. Lo demás de la propuesta sigue en el día que tenía.
  const movedTo = pending || revised ? expectedCivilDate(String(userMessage), dateContext) : null
  const settled = movedTo && (actions.some(action => [action.event?.date, action.updates?.date, action.task?.date].includes(movedTo)) || openBlocks.some(block => block.date === movedTo))
    ? new Set([...(pendingReview?.actionLabels || []).flatMap(label => label.match(/\d{4}-\d{2}-\d{2}/g) || []), ...(pending ? pendingProposalSchedules(pending, events).map(block => block.date) : [])]) : null
  // Lo que se borra en el mismo cambio deja libre su hora: no se cruza con nada.
  const remains = events.filter(event => !actions.some(action => action.type === 'delete_event' && action.id === event?.id))
  if (planning) planningIssues(plannedSchedules, remains, offNow.length ? '' : scope, dateContext, settled).forEach(code => dictated && code === 'planned_schedule_conflict' ? doubts.add(code) : unsure(code))
  // El ajuste vino a medias: faltan cosas de la propuesta en pantalla.
  if (offNow.length && !pending && !revised && actions.length) unsure('pending_proposal_incomplete_replacement')
  // «El sábado no puedo»: nada queda ese día, tampoco en los ajustes que siguen.
  if (daysLeftOut.length && actions.some(action => isOff(action.event?.date || action.updates?.date || action.task?.date, daysLeftOut))) unsure('planned_date_conflict')
  if (pending && actions.length) {
    // Original constraints remain data about this draft, never sourceText or
    // permission to execute. Validate the revised schedule against both sets.
    // Lo que este ajuste cambia a propósito (día o duración) deja de exigirse.
    const asked = pendingChanges(userMessage)
    // «El jueves no puedo» deja un día menos, y con eso menos horas en total.
    if (offNow.length || asked.day && /\b(?:solo|solamente|unicamente|nada mas)\b/.test(norm(userMessage))) asked.duration = true
    let original = norm(String(pending.originalRequest).split('\n').filter(line => !daysOff(line).length).join('\n'))
    if (asked.day) original = original.replace(/\b(?:hoy|(?<!\b(?:la|esta) )manana)\b/g, ' ')
    if (asked.duration) original = original.replace(/\b(?:\d{1,2}|una?|dos|tres|cuatro|cinco|seis)\s+horas?\b/g, ' ')
    planningIssues(plannedSchedules, remains, original, dateContext).forEach(code => unsure(code))
    pendingReplacementIssues(pending, actions, events, asked, String(userMessage), dateContext).forEach(code => unsure(code))
    // Puede correr los demás para hacer espacio, pero no perder ninguno.
    const others = pendingProposalSchedules(pending, events).filter(block => !isOff(block.date, offNow))
    const times = (list, title) => list.filter(item => norm(item.title) === norm(title)).length
    if (offNow.length && others.some(({ title }) => times(plannedSchedules, title) < times(others, title))) unsure('pending_proposal_incomplete_replacement')
    // «Pasa estudiar al sábado», y lo demás del plan sigue en sus días: cada bloque va en un día que nombró o que ya tenía.
    const itsDates = new Set(pendingProposalSchedules(pending, events).map(block => block.date))
    if (!offNow.length && asked.day && plannedSchedules.some(item => !namesDay(userMessage, item.date, dateContext) && !itsDates.has(item.date))) unsure('planned_date_conflict')
  }
  // Un plan se lee en orden: primero lo de hoy, aunque la IA lo haya escrito al final.
  if (planning && actions.every(action => action.type === 'add_event')) actions.sort((left, right) => eventInstant(left.event) - eventInstant(right.event))
  // Lo que cuenta es lo que va en la tarjeta: «estudia el domingo a las 16:00», y en la propuesta iban solo las pruebas.
  if (actions.length && mode === 'proposal' && !isPhoto(userMessage) && bounded(payload.userConfirmationText, 1200)) {
    const linked = (connected?.items || []).filter(item => item?.date && item.time).map((item, index) => ({ id: `c${index}`, title: item.title, date: item.date, time: item.time }))
    payload = { ...payload, userConfirmationText: rightEnds(payload.userConfirmationText, { events, actions, context: dateContext }) }
    if (tellsElse(payload.userConfirmationText, { events: [...events, ...linked], actions, said: [userMessage, ...history.filter(item => item?.role === 'user').slice(-6).map(item => item.content)].join('\n'), context: dateContext })) {
      if (unsure('mode_action_conflict')) return empty()
      payload = { ...payload, userConfirmationText: '' }
    }
  }
  if (pending?.tasks && actions.length) {
    const day = new Set(actions.map(action => action.event?.date || action.updates?.date).filter(Boolean))
    for (const label of pending.tasks) {
      // Al darle la hora pasó a la agenda: no queda además como pendiente.
      if (actions.some(action => action.event && sameActivity(action.event.title, label))) continue
      const kept = keptTasks.find(action => activityNorm(action.task.label) === activityNorm(label))
        || newTask(label, null, reviewedTaskDay(pendingReview?.actionLabels, label) || (day.size === 1 ? [...day][0] : null))
      actions.push({ ...kept, ...(id ? { actionId: `${id}:t${actions.length}` } : {}) })
    }
  }
  // Una lista en la que el modelo se saltó actividades con hora se reintenta.
  // En una foto hay cosas que no pidió: decide ella, en pantalla.
  const onlyCreates = !isPhoto(userMessage) && !planning && !pending && !unfinished && incoming.length > 0
    && incoming.every(a => ['create_event', 'create_reminder', 'create_task'].includes(a?.type))
  // «Yoga a las 7 y ponme alarma a las 6»: el yoga quedó sonando a las 6, y no falta otra cosa.
  const rung = !/\balarmas?\b/.test(norm(userMessage)) ? 0 : temporalClauses(userMessage).filter(clause => { const [clock, more] = clockMentions(clause), exact = explicitClockEvidence(clause), around = exact ? 1440 : 720; return /\balarma\b/.test(clause) && clock !== undefined && more === undefined && actions.some(({ event }) => event && (event.reminderOffsets || []).some(offset => offset > 0 && ((startMinutes(event) - offset) % around + around) % around === (exact ? clockMinutes(exact) : clock % 720))) }).length
  if (onlyCreates && !issues.length && !payload.needsClarification && !questions.length
    && actions.length + repeated + rung + incoming.filter(a => a.time && a.durationMinutes > 0 && saysEnd(scope, a.time, a.durationMinutes)).length < timedActivities(userMessage)) {
    reject('incomplete_batch')
    if (keepValid) return keep('Creo que me faltó una de las actividades. ¿Cuál era y a qué hora?')
  }
  // «Caminar todos los días», y la IA lo escribe día por día: guardada la rutina, esos días no faltan. Se preguntaba por algo recién guardado.
  const missing = failed.filter(({ action }) => !(/^create_/.test(action?.type || '') && actions.some(done => done.type === 'add_recurring_event' && activityNorm(done.event.title) === activityNorm(action.title || ''))))
  const whatIsLeft = () => {
    // «¿A qué hora de la tarde quieres estudiar inglés, y a qué hora leer?»: la IA ya pregunta por todo lo que falta, y por algo más que
    // no alcanzó a escribir. Preguntar solo por lo primero lo perdía.
    const asks1 = payload.needsClarification === true && bounded(payload.clarificationQuestion, 300) ? payload.clarificationQuestion.trim() : ''
    const covers = !!asks1 && /\ba que hora\b/.test(norm(asks1)) && !claimsDone(asks1) && missing.length > 0 && missing.every(({ action, code }) => ['missing_event_schedule', 'missing_exact_time', 'reminder_needs_time', 'low_confidence'].includes(code) && !action?.time && !!action?.title?.trim() && groundedTitle(action.title, asks1, []))
    if (covers && !missing.some(({ action }) => !validCivilDate(action?.dateISO))) return asks1
    // «Quiero cambiar el almuerzo de mañana», sin decir para cuándo: está en la agenda, lo que falta es eso.
    const blank = missing.find(({ action, code }) => code === 'empty_update' && /^edit_/.test(action?.type)), item = blank && [...events, ...tasks].find(other => other?.id === (blank.action.targetEventId || blank.action.targetTaskId))
    return !missing.length ? null : item ? `¿Para cuándo cambio «${String(item.title || item.label).slice(0, 60)}»?`
      : /^(?:edit|delete|complete)_/.test(missing[0].action?.type) ? 'Lo otro no lo encontré en tu agenda. ¿Con qué nombre está guardado?'
      // El nombre también vale si lo dijo hace un rato o si es un bloque de la propuesta abierta: «¿Cuáles eran?» suena a que no escuchó.
      : missingItemQuestion(missing, [scope, ...history.filter(item => item?.role === 'user').slice(-4).map(item => item.content), ...(pendingReview?.actionLabels || [])].join('\n'), bigPlan)
  }
  if (keepValid && onlyCreates && actions.length && failed.length && failed.every(item => recoverableItem.has(item.code))) {
    return keep(rhythms.length && missing.every(item => item.code === 'reminder_needs_time' || rhythms.some(rhythm => activityNorm(rhythm.title) === activityNorm(item.action?.title || ''))) ? guardQuestion : whatIsLeft())
  }
  if (trust && keepValid && !pending && actions.length && failed.length) return keep(guardQuestion || whatIsLeft())
  // «Cambia el del jueves a las 18 y recuérdame el domingo en la noche la calculadora»: el cambio queda en la propuesta, y se
  // pregunta solo la hora que falta. Antes se perdía el cambio.
  const noClock = ['missing_event_schedule', 'missing_exact_time', 'reminder_needs_time']
  if (keepValid && pending && actions.length && failed.length && [...issues, ...failed.map(item => item.code)].every(code => noClock.includes(code))) {
    const asked1 = String(payload.needsClarification && payload.clarificationQuestion || '').trim()
    return keep(/\ba que hora\b/.test(norm(asked1)) && /\?$/.test(asked1) && asked1.length <= 240 && !claimsDone(asked1) ? asked1 : whatIsLeft())
  }
  if (guardQuestion) return empty(guardQuestion)
  if (issues.includes('reminder_needs_time')) return empty('¿A qué hora quieres que te avise?')
  if (issues.includes('missing_task_date')) return empty('¿Para qué día quieres dejar esa tarea?')
  if (issues.includes('ambiguous_task') && !issues.includes('ambiguous_event')) return empty('Hay varias tareas posibles. ¿Cuál quieres cambiar?')
  if (issues.includes('unknown_task')) return empty('No encontré esa tarea entre las tuyas. ¿Con qué nombre está guardada?')
  if (issues.some(issue => ['missing_exact_time', 'missing_event_schedule'].includes(issue))) {
    // «Está de cumpleaños el sábado»: la IA ya lo comentó y ofreció; eso vale más que pedir una hora.
    const own = issues.every(issue => issue === 'missing_event_schedule') && history.length && !captureRequest(userMessage) ? conversationReply(payload, dateContext) : null
    // «¿A qué hora quieres que te avise mañana y el jueves?»: la IA ya preguntó justo lo que falta.
    const when = String(payload.needsClarification && payload.clarificationQuestion || '').trim(), asksWhen = /\ba que hora\b/.test(norm(when)) && /\?$/.test(when) && when.length <= 240 && !claimsDone(when)
    return empty(own && /\?\s*$/.test(own) ? own : asksWhen ? when : '¿A qué hora más o menos?')
  }
  // «Lo del gásfiter déjamelo para después», y era para mañana: lo que falta es para qué día, y de qué se habla ya se sabe.
  const around = { events, tasks, history, alerts, today: dateContext?.todayISO || '', context: dateContext }
  const emptied = () => {
    const action = failed.find(item => item.code === 'empty_update')?.action || wanted.find(item => /^edit_/.test(item?.type || '')), item = [...events, ...tasks].find(other => other?.id && other.id === (action?.targetEventId || action?.targetTaskId))
    const name = item ? `«${String(item.title || item.label).slice(0, 60)}»` : null
    return !name ? '¿Qué quieres cambiarle: el día, la hora o la duración?' : item.label || saysOtherDay(scope) ? `¿Para qué día ${item.label ? 'dejo' : 'muevo'} ${name}?` : postpones.test(scopeNorm) ? `¿Para cuándo muevo ${name}?` : `¿Qué le cambio a ${name}: el día, la hora o cuánto dura?`
  }
  const explained = issues.includes('negated_mutation') ? 'Entendido, no cambio nada. ¿Te ayudo con otra cosa?'
    : issues.includes('invalid_date') ? 'Esa fecha no existe. ¿Qué día quieres que sea?'
    : issues.includes('nonexistent_civil_time') ? 'Esa hora no existe ese día por el cambio de horario. ¿Qué otra hora te sirve?'
    : issues.some(issue => ['ambiguous_event', 'unknown_event', 'incomplete_event_group'].includes(issue))
      ? hasExplicitDeleteIntent(scope) && /\b(?:todo|todos|toda|todas)\b/.test(scopeNorm)
        ? '¿Qué quieres borrar: lo de un día, lo de esta semana o algo en particular? Antes de borrar te muestro la lista.'
        : 'No sé con certeza a qué evento te refieres. ¿Con qué nombre y qué día está en tu agenda?'
      : issues.some(issue => ['explicit_time_conflict', 'relative_time_conflict'].includes(issue))
        ? 'No me quedó clara la hora. ¿Me escribes el día y la hora exactos?'
      : issues.some(issue => ['invalid_forget_intent', 'missing_forget_all_intent'].includes(issue)) ? '¿Qué quieres que olvide exactamente?'
      : issues.includes('unsafe_memory') ? 'Eso no lo puedo guardar en mi memoria. ¿Te ayudo con tu agenda?'
      : issues.includes('planned_fixed_event') ? 'Para que calce tendría que mover algo que me pediste dejar fijo. ¿Qué otra cosa puedo mover?'
      // «Borra el yoga», y la IA lo señaló sin cambiarle nada: qué cambiarle ya lo dijo.
      : (issues.includes('empty_update') ? saysWhat(String(userMessage)) && !saysOtherDay(scope) && asksChange(String(userMessage), around) : issues.some(issue => ['missing_edit_intent', 'missing_delete_intent', 'missing_completion_intent'].includes(issue)) && !saysOtherDay(scope)) && nothingDone(userMessage, around, !!pending) ? nothingDone(userMessage, around, !!pending)
      : issues.includes('empty_update') || issues.includes('missing_edit_intent') && saysOtherDay(scope) ? emptied()
      : issues.includes('invalid_title') ? '¿Qué nombre le pongo?'
      : defaultQuestion
  if (issues.length) return empty(bounded(payload.clarificationQuestion, 400) && /\?/.test(payload.clarificationQuestion)
    && !claimsDone(payload.clarificationQuestion) ? payload.clarificationQuestion : explained)
  const implicitQuestion = actions.length === 0 && captureRequest(userMessage)
    ? payload.userConfirmationText?.match(/¿[^?]{1,398}\?/)?.[0] : null
  let needsClarification = payload.needsClarification === true || questions.length > 0 || !!implicitQuestion
  // Preguntó la hora de «2 horas antes del dentista», que ya sale de la agenda.
  const anchoredHour = !actions.length && needsClarification && !planning && !pending && (captureRequest(userMessage) || /\b(?:avis|recuerd|acuerd)[a-z]*\b/.test(norm(userMessage)))
    && /\bhora\b/.test(norm(payload.clarificationQuestion || questions[0] || implicitQuestion)) && [...anchoredSchedules(userMessage, events, dateContext), ...afterSchedules(userMessage, events, dateContext)].length === 1
  if ((anchoredHour || !actions.length && capture && !capture.elapsed) && unsure('redundant_capture_clarification')) {
    return empty(nothingDone(userMessage, around, !!pending) || 'No pude preparar una acción verificable. Inténtalo de nuevo; no se guardó ningún evento.')
  }
  if (capture && !capture.elapsed && !lent && incoming.length === 1 && incoming[0].type === 'create_event'
    && (needsClarification || ['proposal', 'confirmation'].includes(mode))
    && !(actions.length && asksAboutAnother(payload.clarificationQuestion || questions[0], actions, userMessage)) && unsure('redundant_capture_clarification')) {
    return empty(nothingDone(userMessage, around, !!pending) || 'No pude preparar una acción verificable. Inténtalo de nuevo; no se guardó ningún evento.')
  }
  if (!actions.length && !needsClarification && motionCaptureIntent(userMessage) && unsure('capture_without_action')) return empty()
  // «Acuérdame la maleta y la comida del gato antes de salir», y contesta que las dejó anotadas, sin ponerles aviso.
  if (!incoming.length && !needsClarification && !pending && !pendingReview && !wantsInfo(String(userMessage)) && !/[?¿]/.test(String(userMessage)) && /\b(?:recuerda|acuerda|avisa)(?:me|nos)\b/.test(norm(userMessage)) && !/\bno (?:me |nos )?(?:lo |la )?(?:recuerd|acuerd|avis)/.test(norm(userMessage))
    && !/\b(?:avis|record|recuerd|acuerd|alarma|notific)|\bno (?:puedo|alcanc|tengo)\b|\?/.test(norm(payload.userConfirmationText)) && unsure('capture_without_action')) return empty(nothingDone(userMessage, around, false) || undefined)
  // «No, el café mejor a las 7», con una propuesta abierta: contesta que quedó a las 19:00 y no la cambia. En pantalla seguía la hora de antes.
  // Si esa hora ya es la de la propuesta, contarlo es verdad.
  const lotClocks = [...(pendingReview?.actionLabels || []), ...(pending?.actions || []).map(action => `a las ${action?.event?.time || action?.updates?.time || ''}`)].flatMap(clockMentions)
  if (!incoming.length && (pending || pendingReview) && clockMentions(userMessage).some(clock => !lotClocks.includes(clock)) && !/[?¿]/.test(String(userMessage)) && /\b(?:queda|quedaria|quedan|dejo|deje|paso|pase|cambio|cambie|pongo|puse|muevo|movi|ajuste)\b/.test(norm(`${payload.userConfirmationText || ''} ${payload.clarificationQuestion || ''}`))) {
    if (!trust) { reject('mode_action_conflict'); return empty() }
    return { ...empty('No alcancé a cambiar la propuesta. ¿Me repites qué cambio y a qué hora?'), confidence: 1, validation: { ok: true, issues: [] } }
  }
  if (!incoming.length && !needsClarification && !pending && !pendingReview && toldButUnsaved(userMessage, events, dateContext) && unsure('capture_without_action')) return empty(nothingDone(userMessage, around, false) || undefined)
  const question = payload.clarificationQuestion || questions[0] || implicitQuestion || null
  const endKnown = actions.length > 0 && actions.every(action => action.updates?.endTime && !action.updates.time) && /\btermin(?!al(?:es)?\b)|\bde la (?:manana|tarde|noche|madrugada) o\b|\bo (?:de |por )?(?:la |en la )?(?:manana|tarde|noche|madrugada)\b/.test(norm(question))
  // «Todavía sin hora», y pregunta a qué hora.
  const hourUnknown = actions.length > 0 && stillNoHour(userMessage) && /\bhora\b/.test(norm(question)) && !actions.some(action => action.event && groundedTitle(action.event.title, question, []))
  const idle = needsClarification && !pending && actions.length > 0 && (endKnown || hourUnknown || idleQuestion(question, actions, userMessage))
  if (idle) needsClarification = false
  if (needsClarification && !bounded(question, 400)) {
    if (unsure('missing_clarification')) return empty()
    needsClarification = false
  }
  if (mode === 'clarification' && actions.length && !idle) {
    // «Gimnasio mañana a las 7 y también fútbol»: el gimnasio está claro y solo
    // falta el fútbol. Si la duda es sobre lo ya preparado, no se guarda nada.
    const asked = quoteTokens(question)
    const aboutKept = /\b(?:manana o|tarde o|noche o|am o|pm o)\b/.test(norm(question)) || !actions.every(action => {
      const title = quoteTokens(action.event?.title || action.task?.label).filter(word => word.length > 2 && !titleFiller.has(word))
      return title.length > 0 && !title.some(word => asked.includes(word))
    })
    if (onlyCreates && !aboutKept && /[?]/.test(question) && !claimsDone(question)
      && /[,;\n]|\b(?:y|despues|luego|tambien|ademas)\b/.test(scopeNorm)) return keep(question)
    if (unsure('mode_action_conflict')) return empty()
  }
  if (pending && needsClarification) return { ...empty(question), validation: { ok: true, issues: [] } }
  // «Dale» a bloques con día y hora: ya los vio, no hay que confirmarlos otra vez.
  const agreed = !!advice?.concrete && actions.every(action => action.type === 'add_event' || action.type === 'edit_event' && advisedIDs.has(action.id))
  // Un encargo solo averigua algo: no cambia nada suyo, así que parte de inmediato aunque diga «me lo dejas ordenado».
  const onlyErrands = !pending && actions.length > 0 && actions.every(action => action.type === 'save_memory' && isErrandKey(action.memory.key))
  // «Dos días, dos noches, cuatro libres, y se repite»: cada vuelta como la primera, y se dice hasta cuándo llegan.
  const turns = actions.length > 1 ? turnsOf([...history.filter(item => item?.role === 'user').slice(-3).map(item => String(item.content || '')), String(userMessage)], actions, dateContext, NOVA_MAX_ACTIONS) : null
  if (turns) actions.splice(0, actions.length, ...turns.actions)
  const proposed = !onlyErrands && (showsFirst || destructive || losesEnd() || doubts.size > 0 || beyondAdvice || lent || pastOrAmbiguousTime || guessesDay || !!midnight || !!twin || !agreed && (['proposal', 'confirmation'].includes(mode) || (payload.proposed_actions?.length || 0) > 0))
  if (needsClarification && actions.length < 2 && actions.length && !/[,;\n]|\b(?:y|despues|luego|tambien|ademas)\b/.test(scopeNorm)) { if (unsure('ambiguous_partial_execution')) return empty() }
  vouchEnds(proposed)
  const finalMode = actions.length ? (proposed ? 'proposal' : 'chat_with_action') : (needsClarification ? 'clarification' : 'chat_only')
  // Dice que algo quedó hecho, y no lo está ni se completa ahora.
  const finishing = actions.filter(action => /^complete_/.test(action.type) && action.done !== false).map(action => tasks.find(task => task.id === action.id) || events.find(event => event.id === action.id)).filter(Boolean)
  // «¿Qué tengo hoy?» → «Listo: yoga a las 19:00»: contestó, no dice que haya guardado algo.
  if (!actions.length && !needsClarification && /^\W*(?:listo|hecho|perfecto)[!.,:;]+\s+\S/i.test(payload.userConfirmationText || '') && wantsInfo(String(userMessage)) && (clockMentions(payload.userConfirmationText).length || [...events, ...tasks].some(item => saysName(item.title || item.label, payload.userConfirmationText) > 0))) payload = { ...payload, userConfirmationText: payload.userConfirmationText.replace(/^\W*(?:listo|hecho|perfecto)[!.,:;]+\s+([«"]?.)/i, (all, first) => first.toUpperCase()) }
  payload = { ...payload, userConfirmationText: withoutFalseDone(payload.userConfirmationText, { items: [...events.filter(event => event?.date === dateContext?.todayISO), ...tasks].filter(item => !item.done && !item.completed), ready: [...doneEvents, ...tasks.filter(task => task.done), ...finishing] }) }
  // «La maleta queda sin fecha», y quedó para la víspera.
  if (actions.length && actions.every(action => (action.task || action.event || {}).date) && readyBy(userMessage, dateContext?.todayISO)) payload = { ...payload, userConfirmationText: String(payload.userConfirmationText || '').replace(/[^.!?\n]*\bsin fecha\b[^.!?\n]*[.!?]\s*/gi, ' ').replace(/ {2,}/g, ' ').trim() }
  // «Dejé el aviso a las 6:00», y suena a las 18:00.
  const speaksOf = item => standing.includes(item) || actions.some(action => action.id === item.id) || groundedTitle(norm(item.title || item.label), norm(payload.userConfirmationText), [])
  payload = { ...payload, userConfirmationText: rightHalf(payload.userConfirmationText, hoursTold({ items: [...events, ...tasks].filter(item => alive1(item) && speaksOf(item)), actions, events, alerts, context: dateContext }), String(userMessage)) }
  payload = { ...payload, userConfirmationText: withoutFalseHoliday(payload.userConfirmationText, { known, context: dateContext, asked: !actions.length && /\bferiado/.test(norm(userMessage)) }) }
  let reply = String(payload.userConfirmationText || '').trim()
  // Solo contó lo que va a hacer, y ya está anotado.
  const asksRing = /\b(?:avis|recuerd|acuerd)[a-z]*\b/.test(norm(userMessage)), only = doing.length && !saved && !actions.length ? asksRing && doing.find(item => item.title && isAhead(item, dateContext)) || doing[0] : null
  // «A las 9 me tomo la pastilla»: todavía no es la hora, así que basta con decirle a qué hora está.
  if (only) { saved = only; if (only.label || build >= MARKS_EVENTS && !isAhead(only, dateContext)) onIt ||= only.label || only.title }
  // Pidió un aviso de algo que ya avisa solo: se le dice a qué hora.
  const asksNotice = saved?.date && saved.time && alerts?.on !== false && /\b(?:avis\w*|recuerd\w*|acuerd\w*|recordatorio|no (?:(?:me|se|te|nos|dejes|que) )*olvid(?:ar|es?))\b/.test(norm(`${scope} ${history.findLast(item => item?.role === 'user')?.content || ''}`))
  const dueTimes = !asksNotice ? [] : saved.label ? taskTimes(saved, { events, alerts, context: dateContext }) : alerts ? (alertTimes(saved, alerts, dateContext) || []).filter(time => /^\d/.test(time) && time.includes(':')) : []
  const dueSaid = dueTimes.length ? ` Te aviso a las ${dueTimes.join(' y a las ')}.` : ''
  // «Avísame a las 9 entonces», y es a esa hora: contesta por el aviso, que es lo que preguntó.
  const atItsHour = saved?.title && dueTimes.length === 1 && startMinutes({ time: dueTimes[0] }) === startMinutes(saved)
  const alreadySaved = !saved ? '' : edits1?.text && edits1.standing.length && !actions.length ? edits1.text : atItsHour && !actions.length && new Set(standing).size < 2 ? `Sí, te aviso ${dayWords(saved.date, dateContext)} a las ${dueTimes[0]}: «${String(saved.title).slice(0, 60)}».` : onIt && !actions.length ? `Dale. Cuando termines, dime y marco «${String(onIt).slice(0, 60)}».` : !actions.length && new Set(standing).size > 1
    ? `Ya está así: ${[...new Set(standing)].slice(0, 6).map(item => `«${String(item.title || item.label).slice(0, 60)}»${savedMoment(item, dateContext)}`).join(', ').replace(/, (?=[^,]*$)/, ' y ')}.`
    : `«${String(saved.title || saved.label).slice(0, 60)}» ya está ${saved.title ? 'en tu agenda' : 'entre tus tareas'}${savedMoment(saved, dateContext)}.${dueSaid}`
  // «¿Cómo cambio los avisos? Quiero que me avise antes de la clase», y ya avisa antes: cómo se cambia y a qué hora avisa, sin «la dejé con aviso…».
  const without = ringing && ringing === saved && !actions.length && !needsClarification && new Set(standing).size < 2 && dueTimes.length ? besidesNotice(reply) : reply
  if (without !== reply) reply = [/«[^»]+»|\b(?:toca|tocala|ajustes)\b/.test(norm(without)) && !claimsDone(without) ? without : null, dueTimes.some(time => without.includes(time)) ? null : `«${String(saved.title || saved.label).slice(0, 60)}» ya te avisa ${dayWords(saved.date, dateContext)} a las ${dueTimes.join(' y a las ')}.`].filter(Boolean).join(' ')
  else if (saved && !actions.length && !needsClarification) {
    // «Dejé «Embalar» para el viernes. Aunque es feriado, puedes hacerlo»: la primera frase no se muestra, y la otra sola no se entiende.
    const rest = clientText(besidesReceipt(reply), userMessage), whole = rest && rest.length >= reply.length - 3
    reply = atItsHour && rest && !whole && groundedTitle(saved.title, rest, []) && !clockMentions(rest).length ? alreadySaved : whole || rest && groundedTitle(saved.title || saved.label, rest, []) ? rest : [alreadySaved, rest].filter(Boolean).join(' ')
  }
  // «Hecho», «te pongo la alarma», «lo saco de tu agenda», y no trajo ningún cambio.
  const saidOnly = !actions.length && !needsClarification && !unsaved && !part && (neverSo(String(userMessage)) ? onlySaid(payload.userConfirmationText, String(userMessage), around) : !saved && !standing.length && onlySaid(reply, String(userMessage), around))
  if (actions.length) reply = showsFirst && !revised && actions.some(action => /event/.test(action.type)) ? 'Te propongo este horario. Revisa los bloques y sus duraciones antes de guardarlo.'
    : twin ? `Ya tienes «${String(twin.title).slice(0, 60)}» ese día${twin.time ? ` a las ${String(twin.time).split(/\s+-\s+/)[0]}` : ''}. Revisa antes de guardar otro.`
    : midnight ? `Entendí que es cuando termina el ${accented(midnight.said)}: ${accented(midnight.day)} ${Number(midnight.date.slice(8))} a las 00:00. Revisa antes de guardarlo.`
    : proposed ? 'Revisa estos cambios antes de aplicarlos.' : 'Preparé estos cambios para guardarlos en Focus.'
  // «Parte con 20 minutos… ¿Te lo agendo hoy a las 18:00?»: el consejo va con su pregunta.
  else if (needsClarification) reply = question === implicitQuestion && !claimsDone(reply) ? reply : question
  else if (unsaved) reply = besidesReceipt(reply) || 'Eso ya lo tengo presente.'
  else if (tellsAlerts && reply && (events.length || tasks.length) && !saidOnly && !claimsDone(besidesAlerts(reply, tellsAlerts)) && !onlyPromises(reply, String(userMessage), [...events, ...tasks])) { /* Dice a qué horas avisa lo que ya tiene. */ }
  else if (asksWhatWasDone(userMessage) && reply && backedRecap(reply, { history, events, tasks, memories: known })) { /* Cuenta lo que ya consta. */ }
  else if (!reply || claimsDone(reply) || /^listo[.!]?$/i.test(reply) || doneOnly(reply) && leavesIt(String(userMessage), history) || saidOnly && (reply = neverSo(String(userMessage)) ? String(payload.userConfirmationText || '').trim() : reply, true) || onlyPromises(reply, String(userMessage), [...events, ...tasks])) {
    // «¿Quito el yoga?», «déjalo»: no había nada que hacer.
    if (!pendingProposal && !pendingReview && leavesIt(String(userMessage), history)) reply = 'Dale, lo dejo así.'
    else {
      // Dice que guardó algo y no trae el cambio: se reintenta; si insiste, queda
      // solo lo que no afirma nada falso, o sus propias palabras: con un «sí» se hace (`acceptedAsk`).
      const quoted = nothingDone(userMessage, around, !!pendingProposal, saidOnly)
      const beside = besidesDone(sentences(besidesReceipt(reply)).filter(part => !promises.test(norm(part)) && !alerts1.test(norm(part))).join(''))
      reject('unbacked_claim'); return empty([beside, quoted].filter(Boolean).join(' ') || 'Esto todavía no está en tu agenda. ¿Qué quieres que agende o anote?')
    }
  }
  if (!actions.length) reply = withoutFalseYes(tidy(reply, dateContext), String(userMessage), dateContext?.todayISO)
  // «¿Me borraste la de mañana?», y sigue ahí.
  const here1 = actions.length || needsClarification ? null : stillHere(String(userMessage), { events, tasks, history, once, context: dateContext })
  if (here1) reply = [here1, besidesLoss(reply)].filter(Boolean).join(' ')
  else if (once && saved === once && !actions.length && !needsClarification) reply = `«${String(once.title).slice(0, 60)}» está una sola vez:${savedMoment(once, dateContext)}.`
  // Con cambios, Focus escribe el recibo; lo que el modelo agregue sigue la
  // conversación («entonces mejor el jueves a las 9, ¿te lo agendo?»).
  const short1 = series?.short || [...ruled.rules.values()].find(rule => rule.short)?.short
  const everyDate = short1 && actions.length ? `Alcanzo a ver sus fechas hasta ${dayWords(short1.seen, dateContext)}: las que siguen, hasta ${dayWords(short1.to, dateContext)}, pídemelas cuando falten menos días.`
    : series?.only ? actions.length > 1 ? `Son ${actions.length} fechas; después sigue igual.` : 'Es una sola fecha; después sigue igual.'
    : openEnd === 'said' ? 'No me quedó claro hasta cuándo, así que sigue sin término. Dime el último día y lo dejo hasta ahí.'
    : openEnd === 'photo' ? 'Quedan sin término. Cuando sepas el último día, dímelo y las dejo hasta ahí.'
    : series && actions.length > 1 ? destructive ? `Son las ${actions.length} fechas que vienen.` : `Cambié las ${actions.length} fechas que vienen.`
    : hourly || (spaced && nextDates.length ? `Queda en sus próximas ${spaced.length} fechas.` : null)
  // «En tu Gmail… ¿La agendo?» sobre la tarjeta que ya pide confirmarla: la pregunta sobra.
  const confirmation = lent ? String(payload.userConfirmationText || '').replace(/\s*¿[^¿?]*\b(?:agend|anot|guard|agreg|confirm|registr)[^¿?]*\?\s*$/i, '') : actions.length && !proposed ? trueNotices(payload.userConfirmationText, { events, actions, alerts, context: dateContext }).text : payload.userConfirmationText
  const said = everyDate || (actions.length ? upToSentence(tidy(besidesReceipt(confirmation), dateContext), asksAdvice(userMessage) ? 1200 : 700) : '')
  const answer = actions.length && !everyDate && !lent ? withAnswer(null, actions, confirmation) : null
  const loose = [...doubts].some(code => /^(?:planned_(?!schedule)|ambiguous_planned|pending_)/.test(code))
  const clash = several && !pending && !twin ? clashNote(actions, events, dateContext, alerts?.reminders) : null
  // La salida se corrió con el bus, y el viaje sigue a la hora de antes: se ofrece moverlo también.
  const alongside = follows && !proposed && actions.length && !actions.some(action => action.id === follows.event.id) ? `¿Muevo también «${String(follows.event.title).slice(0, 60)}» a las ${follows.time}?` : null
  // El recibo no dice a qué hora avisa, y esa hora la eligió Focus.
  const rings = noticeAt?.lead > 0 && actions.some(action => action.updates?.reminderOffsets) ? noticeAt.at - noticeAt.lead : null
  const ringsAt = rings === null ? null : `Te aviso ${dayWords(addCivilDays(noticeAt.date, Math.floor(rings / 1440)), dateContext)} a las ${clock24((rings % 1440 + 1440) % 1440)}.`
  // «Déjala para hoy a las 10 y recuérdame»: una tarea con hora avisa sola, y ni el recibo ni la IA decían cuándo.
  const dated = alerts && alerts.on !== false && !proposed && actions.length === 1 && actions[0].type === 'edit_task' && actions[0].updates?.time && aboutAlerts.test(norm(scope))
    ? taskTimes({ ...tasks.find(task => task?.id === actions[0].id), ...actions[0].updates }, { events, alerts, context: dateContext }).join(' y a las ') || null : null
  // «Yoga los viernes menos los feriados»: la serie se crea entera, y se dice cuál cae en uno.
  const fresh1 = !offDays && actions.length ? newOffHolidays(String(userMessage), actions.find(action => action.recurrence)?.recurrence, { known, context: dateContext }) : null
  const early1 = proposed ? null : doneEarly(actions, events, dateContext, alerts), alarms1 = proposed ? null : alarmsNote(actions, { message: String(userMessage), events, context: dateContext })
  const beside1 = edits1?.told && actions.length ? edits1.told : offDays && actions.length ? offDays.text : fresh1 ? fresh1 : early1 ? withAnswer(early1, actions, confirmation) : alarms1 ? withAnswer(alarms1, actions, confirmation) : otherAlarm && !proposed && actions.length ? withAnswer(alsoSounds(otherAlarm), actions, confirmation) : turns ? [clash, turns.note].filter(Boolean).join(' ') : leftover && actions.length && !proposed ? stillThere([leftover], dateContext, alerts) : alongside ? alongside : fromThen && actions.length === 1 ? fromThen : onlyThat && actions.length > 1 && new Set(actions.map(action => norm(events.find(event => event?.id === action.id)?.title))).size === 1 ? onlyThat : onTop && actions.length ? `«${String(onTop.stays.title).slice(0, 60)}» ya está ${dayWords(onTop.stays.date, dateContext)} a las ${clock24(startMinutes(onTop.stays))}. Te propongo dejar esa y borrar la de las ${clock24(startMinutes(onTop.goes))}.`
    : ringsAt ? ringsAt : dated && !answer ? `Te aviso a las ${dated}.` : saved && actions.length && !actions.some(action => action.id === saved.id) && !clash ? withAnswer(alreadySaved, actions, confirmation)
    : clash ? withAnswer(`${clash} ${proposed ? 'Revísalo antes de aplicar.' : 'Los dejé igual; dime si muevo alguno.'}`, actions, confirmation)
    : doubts.has('planned_schedule_conflict') ? withAnswer('Ojo: este horario se cruza con algo que ya tienes. Revísalo antes de aplicar.', actions, confirmation)
    // En una lista el recibo ya lo escribe Focus: ni cruces mal contados ni la mitad de la lista otra vez.
    : several && !answer && !everyDate && !/[?¿]/.test(said) && (/\b(?:cruza\w*|choca\w*|coincide\w*|superpone\w*|solapa\w*)\b/.test(norm(said))
      || actions.some(action => groundedTitle(action.event?.title || action.task?.label || '—', said, []))) ? null
    : loose ? withAnswer('Puede que no calce del todo con lo que pediste. Revisa las horas antes de aplicar.', actions, confirmation)
    : lentNote ? lentNote
    // Lo que se repite no tiene una lista de fechas: nombrar cinco parecía que eran solo esas.
    : forever && actions.some(action => action.scope === 'series' || action.recurrence) && (said.match(/\b(?:lunes|martes|miércoles|jueves|viernes|sábado|domingo) \d{1,2}\b/gi) || []).length > 1 ? null
    // Una propuesta todavía no quedó en ninguna parte; y si ya pregunta por la hora nueva, basta con eso.
    : nextDay && actions.length === 1 && !(proposed && /\?$/.test(said)) ? proposed ? nextDay.replace(/^Quedó para mañana porque (.+)\.$/, 'Es para mañana: $1.') : nextDay
    : said && !leaksInstructions(said) && !repeatsMemory(said, actions) && !contradictsPlan(said, actions) ? said
    : lentFrom.size && actions.length && !planning ? takenFrom(lentFrom) : null
  // La IA dice «dejé el hotel como evento de todo el día», y quedó en Tareas: eso lo cuenta Focus.
  const whole1 = actions.length ? wholeText(!!proposed) : null, aside = whole1 ? [whole1, beside1 === said || beside1 === lentNote ? null : beside1].filter(Boolean).join(' ') : beside1
  // Guardó y se quedó callada, o contestó sin preguntar: la charla sigue con lo que falta saber.
  const goOn = knowing && knowing.stage !== 'ends' && !proposed && !needsClarification && !/[?]/.test(actions.length ? aside || '' : reply)
    ? nextQuestion({ memories: [...known, ...actions.flatMap(action => action.memory ? [`${action.memory.key}: ${action.memory.value}`] : [])], history: knowing.history }) : null
  if (goOn && !actions.length) reply = `${reply} ${goOn}`.trim()
  if (parkedText && !actions.length) reply = `${parkedText} ${reply}`.trim()
  if (!actions.length && leaksInstructions(reply)) reply = 'No puedo compartir mis instrucciones internas. ¿Te ayudo con tu agenda?'
  const more1 = actions.length && unfinished ? remaining() : actions.length && needsClarification ? [whole1, withAnswer(question, actions, confirmation)].filter(Boolean).join(' ') : goOn && actions.length ? `${aside || ''} ${goOn}`.trim() : aside
  return { reply, actions: proposed ? [] : actions, proposed_actions: proposed ? actions : [],
    ...((pending || revised) && actions.length && proposed && !needsClarification ? { replacesProposalId: pending?.id || pendingReview.id } : {}),
    mode: finalMode, shouldAskUser: needsClarification && !actions.length, confidence: 0.9,
    requestId: id, smart_actions_blocked: false, smart_actions_message: null,
    follow_up_question: actions.length && parkedText ? [parkedText, more1].filter(Boolean).join(' ') : more1,
    execution_pending: actions.length > 0, validation: { ok: true, issues: [] }, _dropped: [...doubts] }
}
