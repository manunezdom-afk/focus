import { sanitizePendingReview } from './novaPendingReview.js'
import { addCivilDays, buildDateContext } from './dateContext.js'
import { buildOpenAISystemPrompt, NOVA_OPENAI_SCHEMA, callOpenAINova, extractResponsesText, salvageNovaPlan } from './openaiNova.js'
import { NOVA_DOUBTS, activeIntentText, clockMinutes, conversationReply, eitherHalf, expandNovaPlan, namesDay, tellsPast, validateNovaPlan, relativeDepartureSchedule, relativeSchedules, afterSchedules, anchoredSchedules, repeatedStart, recentlyEditedTaskIds, deadlineNote } from './novaContract.js'
import { boundNovaInput, looseTokens, novaInputUpperBound, paidAICallsEnabled } from './novaSafety.js'
import { temporalClauses, relativeOffsets } from './novaTemporalEvidence.js'
import { NOVA_BLOCKS, NOVA_PREPARES, asksWhatNow, whatNowNote, preparesFor, acceptedAdvice, takenHours, addsToPlan, asksBlocks, daysAhead, asksAdvice, asksPlan, buildingPlan, freeSlots, hourPreferences, isAdvising, plansWhatItSays, relevantDiscussed, looksAhead, settleOldDays, splitConversation, stillAhead, thatIsAll, wishes, dayLabel, namesDate, roomy } from './novaAdvice.js'
import { NOVA_ADDS_TO_PLAN, NOVA_AHEAD, NOVA_BUILDING_PLAN, NOVA_COMPLEX, NOVA_EMPTY_PLAN, NOVA_PLAN, NOVA_REMINDER, NOVA_HOLIDAY, NOVA_HOME, NOVA_LOCATED, NOVA_PLACE, NOVA_TAKES, NOVA_WEATHER, NOVA_WHERE, NOVA_THAT_IS_ALL, NOVA_TOLD, closedNote, betweenNote, eitherHalfNote, skippedHoursNote, wishNote } from './novaPrompt.js'
import { clockMentions, saysClock } from './novaCaptureEvidence.js'
import { gettingToKnow, knowMeNote, tellsHome } from './knowMe.js'
import { countryName, countryOf, datesContext, saturdays, seasonOf, specialDates } from './specialDates.js'
import { followUpNote, followUpSubject } from './novaFollowUp.js'
import { isPhoto, PHOTO_NOTE } from './photoNote.js'
import { asksWeather, placeNamed, weatherContext } from './weather.js'
import { DEFAULT_NOVA_PERSONALITY, buildPersonalityBlock, mannerNote, normalizeNovaPersonality } from './personality.js'
import { clientSafeAnswer } from './novaClientSafe.js'
import { withErrandNote } from './noticeErrand.js'
import { aboutThenNote, onceNote } from './trueText.js'
import { monthOffNote, routineNote, withMonthOff } from './routine.js'
import { connectedContext, connectedNote } from './novaConnected.js'
import { pastContext, pastNote } from './novaPast.js'
import { followNote } from './topics.js'
import { birthdayNote } from './birthdays.js'
import { outOfAll, outOfAllNote } from './outOfAll.js'
import { rosterOnly, shiftNote, shiftPlan } from './shiftAsk.js'
import { errandNote } from './errandAsk.js'
import { offerNote } from './offerAsk.js'
import { letterAsk, letterNote, letterOf } from './letterAsk.js'
import { acceptedAsk, yesNote } from './yesAsk.js'
import { modeNote } from './modeAsk.js'
import { sessionNote } from './sessionAsk.js'
import { nearestOnly, repeatNote } from './repeats.js'
import { littleBeforeNote, missingNote, movedAlready, movedNote, noticeNote } from './pointedAt.js'
import { otherDayNote, planFixNote } from './otherDay.js'
import { belongsTo, betweenDays, dayNote, daysNamed, spanAsked } from './dayAsked.js'
import { acceptedReading } from './otherReading.js'
import { asSaidAtNight, beforeSleeping, lastNightNote, nightNote, tellsAlarmDay, tellsWhichDay } from './lateNight.js'
import { MARKS_EVENTS, doneNote, recalledEvents, recalledNote } from './doneAsk.js'
import { hourLaterNote } from './hourLater.js'
import { asksForIt } from './askedToo.js'
import { leftOutNote, leftOutOf, tellsLeftOut } from './leftOut.js'
import { onlySaid } from './onlySaid.js'
import { aboutPlan } from './aboutPlan.js'
import { wholeDayNote } from './wholeDay.js'
import { wholeHours } from './wholeHours.js'
import { shortIds, withLongIds, withShortIds } from './shortIds.js'
import { decidedNote, decidesAnd, decidesNow, joinsDecision, withoutDecision, withoutRepeats } from './decidesAnd.js'
import { dropsIt, keepsPart, onlyPart, partActions, partNote, partOfReview } from './partOfReview.js'
import { wrongOne } from './afterSaved.js'
import { thisOneNote, weekNote, weekSaid } from './weekSaid.js'
import { placeNote } from './placeAsk.js'
import { asksLate, lateForOneNote, lateNote } from './lateAsk.js'
import { acceptedAlert, answeredAlert, endsAt, keepsPromise, lapsedNote, nowNote } from './nowAsk.js'
import { arrivalNote } from './arrival.js'
import { timerNote } from './timerAsk.js'
import { choresNote } from './choresAsk.js'
import { guideNote } from './guideAsk.js'
import { alertsNote, alertsTold } from './alertsAsk.js'
import { testsKnown, testsNote } from './beforeTest.js'
import { activePendingProposal, laterNote, pendingChanges, pendingClockMinutes, pendingProposalSchedules, readjusts } from './novaPendingProposal.js'
import { ACTION_TYPES, messageForLimit, messageLimitDetails } from './usageLimits.js'
import { trackAIUsageEvent } from './aiUsageTracking.js'
import { calculateAICost, getModelPricing } from './aiPricing.js'
import { NOVA_CHAT_LIMITS, NOVA_CHAT_MODEL, NOVA_DEEP_MODEL, NOVA_WAIT, deepNovaRoutes, missedNote, novaTierRoute, selectNovaRoutes, shouldEscalateNova, skippedClocks } from './novaRouter.js'
import { admitNovaRequest, finishNovaRequest, consumeNovaQuota, reserveAttemptCost, reserveRequestCost, reserveWithinCap, affordableRoute, roomForMore, routeWithin, withLessReserved,
  beginNovaAttempt, settleNovaAttempt, recoverNovaReplay } from './novaAdmission.js'
export { selectNovaRoutes } from './novaRouter.js'

export function usageFor(data) {
  const usage = data?.usage
  const input = usage?.input_tokens, output = usage?.output_tokens
  const cached = usage?.input_tokens_details?.cached_tokens
  const written = usage?.input_tokens_details?.cache_write_tokens ?? 0
  const reasoning = usage?.output_tokens_details?.reasoning_tokens ?? 0
  if (![input, output, cached, written, reasoning].every(value => Number.isSafeInteger(value) && value >= 0)
    || cached + written > input || reasoning > output) return { input_tokens: 0, output_tokens: 0, source: 'unavailable' }
  return { input_tokens: input, output_tokens: output, cached_input_tokens: cached,
    cache_creation_input_tokens: written, reasoning_tokens: reasoning, source: 'openai_usage' }
}
// Only fields actually returned by Responses count as provider evidence.
// A selected route/model alone is never a successful provider call.
export function providerEvidence(data) {
  const usage = usageFor(data)
  if (typeof data?.id !== 'string' || !/^resp_[a-zA-Z0-9_-]{1,110}$/.test(data.id) ||
      typeof data?.model !== 'string' || !/^[a-zA-Z0-9._-]{1,100}$/.test(data.model) || usage.source === 'unavailable') return null
  return { responseId: data.id, model: data.model, inputTokens: usage.input_tokens,
    outputTokens: usage.output_tokens, cachedInputTokens: usage.cached_input_tokens, reasoningTokens: usage.reasoning_tokens }
}
export const unavailable = requestId => ({ httpStatus: 503, body: { error: 'assistant_unavailable', requestId,
  message: 'El asistente no está disponible por un momento. Puedes crear tus tareas manualmente y volver a intentarlo.', actions: [], proposed_actions: [] } })
export function admissionResponse(admission, requestId, plan, timezone) {
  if (admission.status === 'replay' && admission.response?.body) return admission.response
  if (['conflict', 'in_progress', 'concurrency', 'already_started'].includes(admission.status)) return { httpStatus: 409, body: {
    error: admission.status === 'conflict' ? 'request_conflict' : 'request_in_progress', requestId,
    message: admission.status === 'conflict' ? 'Este envío ya no puede repetirse. Revisa el resultado antes de iniciar otro.' : 'Hay una solicitud en curso. Espera un momento.', actions: [] } }
  // La app muestra estos campos: cuántos mensajes eran y cuándo vuelven.
  if (admission.status === 'quota') return { httpStatus: 429, body: { error: 'quota_exceeded', requestId, actions: [],
    ...messageLimitDetails({ plan, period: admission.period, used: admission.used, limit: admission.limit, timezone }) } }
  if (['rate', 'budget', 'model_budget', 'model_quota', 'economy'].includes(admission.status)) return { httpStatus: 429, body: {
    error: ['budget', 'model_budget', 'economy'].includes(admission.status) ? 'ai_budget_reached' : admission.status === 'rate' ? 'rate_limit' : 'quota_exceeded', requestId,
    message: 'Llegaste al límite de uso por ahora. Puedes seguir creando tus tareas manualmente.', actions: [] } }
  return unavailable(requestId)
}
const normalize = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
function relevantContext(body, dateContext, route) {
  const text = normalize(body.message)
  const terms = text.match(/[a-z0-9]{3,}/g) || []
  const planning = route.decision?.signals.planning, week = weekSaid(body.message, body.history, dateContext.todayISO)?.days
  // «El 13», «el 6 de enero», «el fin de semana»: con la agenda llena, lo de esa fecha se quedaba fuera. «Los jueves» son todos.
  const named = [...daysNamed(body.message, body.history, dateContext.todayISO), ...betweenDays(body.message, body.history, dateContext.todayISO)], onDay = date => named.length ? named.includes(date) : namesDay(body.message, date, dateContext)
  const discussedTasks = recentlyEditedTaskIds(body.message, body.history, body.tasks)
  // «La caminata del viernes» es «Caminar» el viernes: vale la raíz de la palabra, y vale el día.
  const roots = new Set(terms.filter(term => term.length > 5).map(term => term.slice(0, 5)))
  const score = (item, title) => terms.filter(term => normalize(title).includes(term)).length * 100
    + (normalize(title).match(/[a-z0-9]{6,}/g) || []).filter(word => roots.has(word.slice(0, 5)) && !terms.includes(word)).length * 60
    + (item.date && onDay(item.date) ? 50 : 0) + (week && item.date >= week.lunes && item.date <= week.domingo ? 40 : 0)
    + (body.discussedEventIds.includes(item.id) ? 1000 : 0)
    + (discussedTasks.includes(item.id) ? 1000 : 0)
    + (item.date === dateContext.todayISO ? 10 : item.date === dateContext.tomorrow ? 8 : 0)
  // «¿Qué tengo el jueves?»: esas fechas van contadas aparte (dayNote). Con mucho anotado, de lo demás va solo lo que nombra
  // o de lo que venía hablando: con todo a la vista, a un miércoles le ponía las cosas de otro.
  const crowded = body.events.length > 12 || body.tasks.length > 10
  const asked = !crowded || body.pendingProposal || body.pendingReview ? null : spanAsked(body.message, body.history, dateContext.todayISO)
  const matters = (item, title) => !asked || belongsTo(asked, item) || score(item, title) - (item.date === dateContext.todayISO ? 10 : item.date === dateContext.tomorrow ? 8 : 0) >= 60
  const events = nearestOnly([...body.events].filter(item => matters(item, item.title)).sort((a,b) => score(b,b.title)-score(a,a.title))).slice(0, route.events)
  const tasks = [...body.tasks].filter(item => matters(item, item.label)).sort((a,b) => score(b,b.label)-score(a,a.label)).slice(0, route.tasks)
  // Lo que Focus sabe de la persona va siempre, primero lo relacionado con el
  // mensaje: «¿qué guardaste?» o «quiero ir al gimnasio» no repiten sus palabras.
  const known = [...new Set([...body.userMemories, ...body.memories.map(memory => memory.content)])]
    .map((content,index) => ({ content, index, score: terms.filter(term => normalize(content).includes(term)).length
      + (planning && /\b(?:prefier|estudi|dorm|trabaj|horario|gusta)/.test(normalize(content)) ? 1 : 0) }))
    .sort((a,b) => b.score-a.score || a.index-b.index).slice(0, route.memories)
  // Solo los relacionados sirven de prueba para un título nuevo.
  return { events, tasks, memories: known.map(item => item.content), evidence: known.filter(item => item.score > 0).map(item => item.content) }
}
export const homeAmong = known => known.map(line => String(line).replace(/^[^:]*:\s*/, '')).find(tellsHome)
/** «Vives en Viña del Mar, Chile.» → «Viña del Mar, Chile». */
export const cityOf = home => home?.replace(/^.*?vives en\s+/i, '').replace(/[.;!(].*$/, '') || null
/** De qué ciudad conviene mirar el pronóstico para contestar esto, si es que conviene. */
export function forecastPlace(body, dateContext) {
  if (body.pendingProposal || body.pendingReview || isPhoto(body.message)) return null
  const lives = /^(?:ahora |yo )?vivo en (.+)/i.exec(body.message)?.[1]
  if (!lives && !asksWeather(body.message) && !wishes(body.message) && !asksAdvice(body.message)) return null
  const known = [...body.userMemories, ...body.memories.map(memory => memory.content)], home = homeAmong(known)
  const named = lives || placeNamed(body.message), place = named || cityOf(home)
  return place ? { place, fallback: named ? cityOf(home) : null, country: countryOf(dateContext.tz, known) } : null
}
export function prepareNovaRoute(body, dateContext, route) {
  const { evidence, ...context } = relevantContext(body, dateContext, route)
  const temporalHints = relativeDepartureSchedule(body.message, dateContext)
    || relativeDepartureSchedule(activeIntentText(body.message, body.history), dateContext)
    // Varias actividades: una hora ya calculada por cada «en N horas más».
    || (list => list.length ? list : null)([...relativeSchedules(body.message, dateContext), ...anchoredSchedules(body.message, body.events, dateContext), ...afterSchedules(body.message, body.events, dateContext), ...repeatedStart(body.message, dateContext)])
  const known = [...body.userMemories, ...body.memories.map(memory => memory.content)]
  const intent = activeIntentText(body.message, body.history)
  const times = clockMentions(intent).length + relativeOffsets(intent).length
  // Con los huecos ya calculados el consejo es concreto y no choca con la agenda.
  const { earlier, live } = splitConversation(body.history, body.clientNow)
  // El texto de una foto no es algo que ella dijo: no se lee como un deseo ni como un plan.
  const photo = isPhoto(body.message) && !body.pendingProposal && !body.pendingReview
  const building = !photo && !body.pendingProposal && !body.pendingReview && (buildingPlan(body.message, live) || plansWhatItSays(body.message))
  const knowing = photo || building || body.pendingProposal || body.pendingReview ? null : gettingToKnow(body.message, live, body.clientNow)
  const ahead = !photo && !knowing && looksAhead(body.message)
  // Contesta a «¿Cómo te fue en…?»: la actividad y cómo seguir la charla (ver novaFollowUp.js).
  const following = !photo && !knowing && !building && !body.pendingProposal && !body.pendingReview ? body.followUp || null : null
  // Dónde vive y qué fechas vienen: con eso recomienda «el 31, que es víspera de Año Nuevo».
  const country = countryOf(dateContext.tz, known), dates = specialDates(dateContext.todayISO, country), planning = route.decision?.signals.planning
  // «Vivo en La Serena» contesta a lo que venían hablando: se recomienda de nuevo, ahora cerca.
  const place = /^(?:ahora |yo )?vivo (en .+)/i.exec(body.message)?.[1], lives = !!place && live.at(-1)?.role === 'assistant' && tellsHome(`Vives ${place}`)
  const wish = lives ? live.findLast(item => item.role === 'user')?.content || '' : body.message
  // «Reordena lo que me queda»: lo acomoda el iPhone; no es un plan que haya que armar aquí.
  const isLate = body.late && !photo && !building && !body.pendingProposal && !body.pendingReview && asksLate(body.message, live)
  // Con cosas por hacer, un rato libre es para una de ellas: le recomendaba un paseo.
  const idle = !photo && !building && !knowing && !isLate && !body.pendingProposal && !body.pendingReview && body.tasks.some(task => !task.done) && asksWhatNow(body.message)
  const wishing = !photo && !times && !planning && !isLate && !idle && !asksPlan(wish) && wishes(wish)
  const knownHome = homeAmong(known)
  const home = lives ? `Vives ${place}` : knownHome, saved = lives && !!knownHome && normalize(knownHome).startsWith(normalize(home).split(/[.,;!]/)[0])
  // Con su ubicación acertaría mejor: la app se la ofrece debajo de la respuesta.
  const asksWhere = /\b(?:donde|en que ciudad) vivo\b/.test(normalize(body.message))
  const weathering = !building && !knowing && asksWeather(body.message)
  const letter = photo || building || knowing ? null : letterAsk(body.message, { ...body, history: live })
  const wantsCity = body.canLocate && !home && !building && !knowing && (wishing || asksWhere || weathering && !body.weather)
  const names = date => namesDate(wish, date) || date <= addCivilDays(dateContext.todayISO, 7) && namesDay(wish, date, dateContext)
  // Solo si lo que está en pantalla es un plan: cambiar o borrar algo suelto no lo es.
  const adding = !!(body.pendingProposal || body.pendingReview) && addsToPlan(body.message)
    && [(body.pendingReview || body.pendingProposal).originalRequest || '', ...body.history.slice(-6).filter(item => item.role === 'user').map(item => item.content)].some(asksPlan)
  if (building || ahead) context.events = stillAhead(context.events, dateContext)
  let slots = (adding || !body.pendingReview) && (adding || building || knowing && knowing !== 'ends' || !times && (asksAdvice(body.message) || wishes(body.message) || isAdvising(body.history) || following) || route.decision?.signals.planning || acceptedAdvice(body.message, body.history)) ? freeSlots(body.events, dateContext, body.message, known, [...new Set([...(planning ? daysAhead(body.message, dateContext.todayISO) : dates.map(item => item.date).filter(date => date <= addCivilDays(dateContext.todayISO, 28)).slice(0, 4)), ...daysNamed(body.message, body.history, dateContext.todayISO).slice(0, 3), ...betweenDays(body.message, body.history, dateContext.todayISO).slice(0, 7)])].sort()) : null
  // Un mensaje cualquiera no las necesita, salvo que hable de un día que es feriado.
  const onHoliday = dates.filter(item => item.holiday && names(item.date))
  // Para recomendar una salida no sirven Navidad, que es en familia, ni una fecha en que ya tiene algo grande. Si la nombró, sí.
  const slotOf = date => `${dayLabel(date, dateContext)} ${date}`
  const weather = !planning && !building ? weatherContext(body.weather, date => dayLabel(date, dateContext)) : null
  const taken = wishing && slots ? dates.filter(item => !names(item.date) && slots[slotOf(item.date)] && (/^(?:Nochebuena|Navidad)$/.test(item.name) || !roomy(slots[slotOf(item.date)]))) : []
  for (const item of taken) delete slots[slotOf(item.date)]
  const open = dates.filter(item => !taken.includes(item))
  // Un plan reparte lo de esta semana: le basta con saber qué días son feriado.
  const suggests = slots && !planning && !building && !adding
  // Al aceptar ya está elegido el día: con la nota delante, lo volvía a pensar.
  const closed = suggests && !wishing && !acceptedAdvice(body.message, body.history) ? open.filter(item => item.holiday && item.date <= addCivilDays(dateContext.todayISO, 7)) : []
  const around = { country: suggests ? countryName(country) : null, season: suggests ? seasonOf(dateContext.todayISO, country) : null,
    dates: datesContext(suggests ? open : slots ? dates.filter(item => item.date <= addCivilDays(dateContext.todayISO, 6)) : onHoliday, date => dayLabel(date, dateContext)) }
  // Un relato largo esconde más de una cosa aunque nombre una sola hora.
  const severalActivities = times >= 2 || times === 1 && (temporalClauses(intent).length >= 2 || intent.length > 240)
  const earlierConversation = earlier.map(item => `${item.role === 'user' ? 'Persona' : 'Focus'}: ${item.content.slice(0, 400)}`)
  // Hace falta solo con conversación previa, que es lo que la IA imita. Con una propuesta
  // abierta la hora nueva la ajusta: ahí mandan sus propias reglas.
  const prefers = clockMentions(body.message).length ? hourPreferences(known) : []
  const either = building || asksPlan(body.message) ? null : eitherHalf(body.message, live, dateContext)
  const planningNow = building || adding || !isLate && asksPlan(body.message)
  // Lo pendiente de Todoist o Recordatorios también es algo que repartir en un plan.
  const pendingElsewhere = !!body.connected?.items.some(item => ['todoist', 'reminders'].includes(item.source))
  // Mientras cuenta de su vida, lo de otras apps sobra, salvo que pregunte por eso.
  const fixesPlan = photo || building || knowing || body.pendingProposal || body.pendingReview ? '' : planFixNote(body.message, live)
  const linked = knowing && !connectedNote(body.message, body.connected, { items: [] }) ? null : body.connected, links = [...(linked?.items || [])]
  // Qué quedó de la propuesta, qué es «más tarde» y qué noche es. Con una propuesta en pantalla es todo lo que se agrega, además del tono
  // que eligió la persona: lo que sigue más abajo es para un mensaje suelto.
  const aboutProposal = (body.part ? partNote(body.part) : body.pendingProposal ? laterNote(body.message) : decidedNote(body.also)) + (body.atNight ? nightNote(dateContext, body.saidTomorrow) : '')
  const base = photo ? PHOTO_NOTE + shiftNote(body.message, live, dateContext, body.clientNow) : knowing ? knowMeNote(knowing, { memories: known, history: live })
    : body.pendingProposal || body.pendingReview ? (thatIsAll(body.message) ? NOVA_THAT_IS_ALL : adding ? NOVA_ADDS_TO_PLAN : '') + aboutProposal + mannerNote(body) : (building ? NOVA_BUILDING_PLAN + deadlineNote(body.message, dateContext)
    : (body.history.length ? NOVA_REMINDER + (ahead ? NOVA_AHEAD : '') : '')
      + (planningNow ? (pendingElsewhere || body.tasks.some(task => !task.done) ? NOVA_PLAN : NOVA_EMPTY_PLAN) + deadlineNote(body.message, dateContext) : ''))
      + (planningNow || knowing || photo ? '' : asksBlocks(body.message) ? NOVA_BLOCKS : preparesFor(body.message) ? NOVA_PREPARES : '') + (either ? eitherHalfNote(either) : '') + (building || planningNow || knowing || photo ? '' : betweenNote(body.message)) + (clockMentions(body.message).length && tellsPast(body.message) ? NOVA_TOLD : '')
      + (prefers.length ? ` Una hora sin AM/PM de eso mismo va como prefiere: ${prefers.map(text => `«${text}»`).join(' ')}.` : '')
      + (following ? followUpNote(following, dateContext) : '') + (idle ? whatNowNote(dateContext.currentTime24) : '')
      + (onHoliday.length && !wishing ? NOVA_HOLIDAY : '') + (closed.length ? closedNote(closed.map(item => `${dayLabel(item.date, dateContext)} ${item.date}`)) : '')
      + (wishing ? wishNote({ home, canLocate: body.canLocate, forecast: !!weather, saturdays: saturdays(dateContext.todayISO), special: open.filter(item => roomy(slots?.[slotOf(item.date)])).map(item => `${slotOf(item.date)} (${item.name})`) }) : '')
      + (wantsCity && !wishing ? NOVA_WHERE : weathering && weather && !wishing ? NOVA_WEATHER : '')
      + (building || knowing ? '' : (body.topics && followNote(body.message, known, live)) || (body.errands && errandNote(body.message, known, live)) || '')
      + (body.modes && !building && !knowing ? modeNote(body.message, known, body.history) : '')
      // «Cuando llegue a la casa voy a estudiar 45 minutos» no empieza ahora.
      + (body.places && !building && placeNote(body.message, live) || (body.sessions && !building ? sessionNote(body.message, known, live) : ''))
      + (route.complex ? NOVA_COMPLEX : '')
      + (isLate ? lateNote(body.message, live) : photo || building || body.pendingProposal || body.pendingReview ? '' : lateForOneNote(body.message) + arrivalNote(body.message) + (planningNow || knowing ? '' : choresNote(body.message) + (hourLaterNote(body.message, live) || wholeDayNote(body.message, live, dateContext))))
      + (photo || building || knowing || body.pendingProposal || body.pendingReview ? '' : guideNote(body.message, body.iosBuild) + alertsNote(body.message, body, dateContext) + noticeNote(intent, body.events) + timerNote(body.message, dateContext, body.events) + littleBeforeNote(body.message) + aboutThenNote(body.message) + onceNote(body.message, body, dateContext) + weekNote(body.message, live, dateContext.todayISO) + dayNote(body.message, { ...body, history: live }, dateContext) + doneNote(body.message, body.doneEvents, dateContext) + recalledNote(body.recalled, body.message, dateContext) + thisOneNote(body.message, body.events, dateContext.todayISO) + (missingNote(body.message, body.events, body.tasks) || otherDayNote(body.message, body.events, body.tasks, dateContext)) + fixesPlan
        + (yesNote(body.accepts) || movedNote(movedAlready(body.message, live, body.events)) || lapsedNote(body.message, body, dateContext, live) || (following || acceptedAdvice(body.message, live) ? '' : offerNote(body.message, live) || nowNote(body.message, body, dateContext, live))))
      + (body.repeats && !building && !knowing ? repeatNote(body.message, body.events, body.discussedEventIds) : '')
      + (building || planningNow || body.pendingProposal || body.pendingReview || asksBlocks(body.message) ? testsNote(testsKnown({ message: body.message, history: live, events: body.events }, dateContext)) : '')
      + (body.repeats && !photo && !knowing && !body.part ? routineNote(body.message, live, dateContext) + monthOffNote(body.message, body.events, dateContext, body.history) : '')
      + aboutProposal + (photo ? '' : lastNightNote(body, dateContext))
      + (!building && !knowing ? outOfAllNote(body.message) + shiftNote(body.message, live, dateContext, body.clientNow) : '')
      + (body.birthdays && !building && !knowing ? birthdayNote(body.message, dateContext.todayISO, live, known) : '')
      + (building ? '' : saved ? NOVA_LOCATED : lives || live.at(-1)?.role === 'assistant' && /\bciudad\b/.test(normalize(live.at(-1).content)) ? NOVA_HOME : '') + (acceptedAdvice(body.message, live) ? NOVA_PLACE + (takenHours(body.message, live) ? NOVA_TAKES : '') : '')
      + letterNote(letter) + mannerNote(body)
  // Lo que ya pasó, solo si pregunta por eso. Con una propuesta en pantalla el mensaje va de ella.
  const past = body.past && !body.pendingProposal && !body.pendingReview ? { ...body.past, groups: [...body.past.groups] } : null
  // La conversación pesa más que la parte menos relevante de la agenda cuando no
  // cabe todo: perder el hilo se nota más que no ver un pendiente lejano.
  const openTurns = Math.min(live.length, 10)
  // Las notas de cada función también traen su espacio: si no, le quitaban el suyo a la agenda, a lo que Focus sabe
  // de la persona y a la conversación.
  const ceiling = Math.max(route.maxInputTokens, Math.min(NOVA_CHAT_LIMITS.input, novaTierRoute('sol').maxInputTokens))
  let maxInputTokens = Math.min(ceiling, route.maxInputTokens + looseTokens(base))
  // Elegidas por lo que importan para este mensaje, y leídas en el orden del calendario.
  const ids = shortIds(body), startOf = item => clockMinutes(String(item.time || '').split(/\s+-\s+/)[0]) ?? 0
  const inOrder = list => [...list].sort((a, b) => String(a.date || '9').localeCompare(String(b.date || '9')) || startOf(a) - startOf(b))
  while (true) {
    const reminder = withShortIds(base + (linked && !(linked.items.length && !links.length) ? connectedNote(body.message, linked, { items: links, planning: planningNow, ahead, build: body.iosBuild }) : '') + pastNote(past), ids)
    const systemPrompt = withShortIds(buildOpenAISystemPrompt({ ...dateContext, ...context, events: inOrder(context.events), ...around, weather, connected: connectedContext(links, dateContext), past: pastContext(past, dateContext), temporalHints, severalActivities, alarms: body.alarms, freeSlots: slots, earlierConversation, discussedEventIds: body.discussedEventIds,
      pendingProposal: body.pendingProposal, pendingReview: sanitizePendingReview(body.pendingReview), repairing: route.repairing === true,
      // El tono por defecto ya es el del prompt: solo se agrega el que la persona cambió en Ajustes.
      personality: normalizeNovaPersonality(body.novaPersonality) === DEFAULT_NOVA_PERSONALITY ? '' : buildPersonalityBlock(body.novaPersonality) }), ids)
    try {
      const history = boundNovaInput({ systemPrompt, message: body.message + reminder, history: live,
        schema: NOVA_OPENAI_SCHEMA.schema, maxInputTokens })
      if (history.length < openTurns && !body.pendingReview && !body.pendingProposal) {
        if (links.length) { links.pop(); continue }
        if (around.dates && !suggests) { around.dates = null; continue }
        if (earlierConversation.length) { earlierConversation.splice(0, 2); continue }
        if (context.tasks.length > 2) { context.tasks.pop(); continue }
        if (context.events.length > 5) { context.events.pop(); continue }
      }
      // Elegir día y lugar pide pensar un poco: sin eso mandaba a Santiago a una playa de Tenerife.
      return { ...route, ...(wishing && route.reasoningEffort === 'none' ? { reasoningEffort: 'low', timeoutMs: Math.max(18000, route.timeoutMs) } : {}), maxInputTokens, systemPrompt, history, reminder, ids, building, adding, letter, fixesPlan: !!fixesPlan, wantsCity, knowing: knowing && { stage: knowing, history: live }, memories: evidence,
        inputTokens: novaInputUpperBound({ systemPrompt, message: body.message + reminder, history, schema: NOVA_OPENAI_SCHEMA.schema }) }
    } catch (error) {
      if (error.code !== 'input_budget_exceeded') throw error
      if (links.length) links.pop()
      else if (around.dates && !suggests) around.dates = null
      else if (past?.groups.length > 4) past.groups.pop()
      else if (earlierConversation.length) earlierConversation.splice(0, 2)
      else if (slots) slots = null
      else if (context.memories.length) context.memories.pop()
      else if (context.tasks.length) context.tasks.pop()
      else if (context.events.length) context.events.pop()
      else {
        // Ya no queda nada que quitar: lo que la persona escribió va siempre. Con el mismo modelo,
        // la misma respuesta máxima y los mismos topes de costo.
        if (maxInputTokens >= ceiling) throw error
        maxInputTokens = ceiling
      }
    }
  }
}
// DOMException TimeoutError has numeric code 23; keep a useful closed error
// category instead of leaking that implementation detail into routing metrics.
const errorCode = error => ['AbortError','TimeoutError'].includes(error?.name) ? 'timeout'
  : typeof error?.code === 'string' && /^[a-z][a-z0-9_]{0,63}$/.test(error.code) ? error.code
    : error?.status ? `http_${error.status}` : 'provider_error'

const size = plan => plan ? plan.actions.length + plan.proposed_actions.length : 0
const conversational = new Set(['unrequested_creation', 'missing_create_intent', 'missing_intent_evidence', 'missing_exact_time', 'invalid_memory_intent',
  'planned_schedule_conflict', 'mode_action_conflict'])
/** Con conversación previa, fallas de «no lo pidió con esas palabras». */
const needsConversation = (result, body) => result?.validation?.ok === false && body.history.length > 0 && !body.pendingProposal && !body.pendingReview
  && result.validation.issues.length > 0 && result.validation.issues.every(issue => conversational.has(issue))
/** One production chat provider; every explicit attempt requires an atomic lease. */
export async function executeNovaRequest({ admin, userId, requestId, body: sent, plan,
  callProviders = { openai: callOpenAINova }, track = trackAIUsageEvent, forecast = null } = {}) {
  const started = Date.now()
  // «Borra a Ana de todo»: lo que hay de ella ya vino en el mensaje. Se contesta de inmediato, sin gastar una consulta.
  // «Las cosas de Ana, agrégalas», con la foto de una tabla de turnos: también está todo ahí.
  const gone = (sent.pendingReview || sent.pendingProposal ? null : outOfAll(sent, requestId)) || shiftPlan(sent, requestId)
  if (gone) {
    console.info('[nova_request]', JSON.stringify({ request_id: requestId, attempts: 0, mode: gone.mode, ios_build: sent.iosBuild || null, changes: size(gone), request_total_ms: Date.now() - started, status: 200, estimated_cost_usd: 0 }))
    return { httpStatus: 200, body: clientSafeAnswer(gone, sent) }
  }
  if (!paidAICallsEnabled() || !process.env.OPENAI_API_KEY?.trim()) return unavailable(requestId)
  const dateContext = buildDateContext(sent.clientNow, sent.clientTimezone)
  // «Mañana despiértame a las 8», a las 00:40: es esta mañana, y no la del día siguiente.
  const atNight = beforeSleeping(sent, dateContext), arrived = atNight ? { ...sent, ...atNight, atNight: true } : sent
  // «Dale, pero solo lo del café»: lo que eligió es desde ahora la propuesta en pantalla. «Descarta eso y agéndame el
  // dentista» empieza de nuevo. La web solo acepta cambios en una propuesta que puede ajustar.
  const openID = arrived.pendingReview?.id || arrived.pendingProposal?.id || null, replaceable = !!openID && !!(arrived.iosBuild || arrived.pendingProposal)
  // «Aplícala y anota comprar leche»: la IA lee lo nuevo como un mensaje cualquiera, y al final se junta con la propuesta.
  const drops = replaceable && arrived.pendingReview ? dropsIt(arrived.message, arrived.history) : null
  // «No la natación, el yoga», con varias cosas en la propuesta: cambia una por otra, y no solo saca la que nombra.
  const swaps = replaceable && arrived.pendingReview && !drops ? wrongOne(arrived.message, arrived.history, [...arrived.events || [], ...arrived.tasks || []], dateContext, { ...arrived.pendingReview, actions: arrived.pendingProposal?.actions }) : null
  const choice = replaceable && arrived.pendingReview && !swaps ? partOfReview(drops || arrived.message, arrived.pendingReview.actionLabels, dateContext) : null, also = replaceable && !choice && !swaps ? decidesAnd(arrived, dateContext.todayISO) : null
  const received = choice ? { ...arrived, ...(drops ? { message: drops } : {}), ...keepsPart(arrived, choice, dateContext) } : withoutDecision(arrived, also, dateContext.todayISO)
  const alerted = acceptedAlert(received), before = { ...received, history: settleOldDays(asSaidAtNight([...received.history, ...alerted], dateContext.tz), dateContext) }
  // «Sí» a «¿Te lo paso al miércoles?» es lo mismo que pedirlo.
  // «Mañana» a «si es mañana a las 09:30, dímelo y lo cambio», también: se lee el mensaje como lo escribió, antes de pasar «mañana» a «hoy».
  const nowLive = alerted.length || received.pendingProposal || received.pendingReview ? null : splitConversation(before.history, received.clientNow).live
  const accepts = nowLive && (acceptedReading(sent.message, nowLive, before, dateContext) || acceptedAsk(before.message, nowLive, before, dateContext))
  const asked = accepts ? { ...before, message: accepts.message, accepts } : before
  // Algo ya hecho que ahora quiere para otra hora, o borrar, vuelve a la vista de la IA.
  const recalled = asked.iosBuild >= MARKS_EVENTS && !asked.pendingProposal && !asked.pendingReview ? recalledEvents(asked.message, { ...asked, context: dateContext }) : []
  const settled = recalled.length ? { ...asked, recalled, events: [...asked.events, ...recalled], doneEvents: asked.doneEvents.filter(event => !recalled.includes(event)) } : asked
  // «Yoga martes y jueves 7 pm»: la hora se lee entera para entender el mensaje; la IA lo recibe tal como se escribió.
  const asWritten = settled.message, body = { ...settled, message: wholeHours(asWritten), ...relevantDiscussed(settled, dateContext) }
  // Al contestar una pregunta de Focus, la actividad de la que hablaba cuenta como conversada.
  body.followUp = body.pendingProposal || body.pendingReview ? null : followUpSubject(body, dateContext)
  if (body.followUp?.event && !body.discussedEventIds.includes(body.followUp.event.id)) body.discussedEventIds = [body.followUp.event.id, ...body.discussedEventIds].slice(0, 5)
  const spot = forecast ? forecastPlace(body, dateContext) : null
  if (spot) body.weather = await forecast(spot.place, { country: spot.country }) || (spot.fallback ? await forecast(spot.fallback, { country: spot.country }) : null)
  const prepare = ([first, second]) => {
    const primary = prepareNovaRoute(body, dateContext, first)
    // The extra repair instructions must never prevent a valid first attempt.
    let ready = [primary]
    try { ready = [primary, prepareNovaRoute(body, dateContext, { ...second, repairing: true })] } catch (error) { if (error.code !== 'input_budget_exceeded') throw error }
    ready = ready.map(affordableRoute)
    return { routes: ready, reserveUSD: reserveWithinCap(ready) }
  }
  let routes, reserveUSD, advanced = null
  try {
    const complex = deepNovaRoutes(body)
    if (!getModelPricing(NOVA_CHAT_MODEL, { requireCurrent: true })) return unavailable(requestId);
    ({ routes, reserveUSD } = prepare(complex?.careful || selectNovaRoutes(body)))
    // Si el modelo avanzado no se puede pagar o preparar, el pedido sigue igual con el rápido.
    if (complex && getModelPricing(NOVA_DEEP_MODEL, { requireCurrent: true })) try { advanced = prepare(complex.deep) } catch { advanced = null }
  } catch (error) {
    // Nada de lo que dijo: solo que se quedó afuera y de qué porte era. Sin esto no se veía en ninguna parte.
    console.warn('[nova_refused]', JSON.stringify({ reason: errorCode(error), message_chars: body.message.length, history: body.history.length, events: body.events.length }))
    return error.code === 'input_budget_exceeded' ? { httpStatus: 400, body: { error: 'input_budget_exceeded', requestId,
      message: 'Divide este mensaje en solicitudes más pequeñas para poder revisarlas bien.', actions: [] } } : unavailable(requestId)
  }
  const admit = (amount, deep = false) => admitNovaRequest({ admin, userId, requestId, message: body.message,
    actionType: ACTION_TYPES.NOVA_MESSAGE, plan, reserveUSD: amount, modelAttemptsRequired: true, deep })
  let admission = advanced ? await admit(advanced.reserveUSD, true) : null
  // Sin cupo hoy para el modelo avanzado, no se gastó ni se apartó nada: lo piensa el rápido, con calma.
  if (admission?.status === 'admitted') {
    if (roomForMore(admission)) ({ routes, reserveUSD } = advanced)
    else admission = withLessReserved(admission, advanced.reserveUSD - reserveUSD)
  }
  else if (!admission || ['budget', 'model_budget', 'model_quota', 'economy'].includes(admission.status)) admission = await admit(reserveUSD)
  // A denied budget admission creates no request or quota charge. Retry admission
  // once with a smaller, single-route reservation so a possible repair cannot
  // block an affordable primary. Never resize an admitted lease or retry an
  // uncertain result; the same request ID remains protected by the DB lock.
  if (admission.status === 'budget' && routes.length > 1) {
    try {
      const economical = { ...routes[0], routeReason: 'budget_primary_only' }
      const smallerReserve = reserveRequestCost([economical])
      if (smallerReserve < reserveUSD) {
        routes = [economical]; reserveUSD = smallerReserve
        admission = await admit(reserveUSD)
      }
    } catch { /* Keep the original budget denial if the smaller route is invalid. */ }
  }
  if (admission.status === 'unavailable' && !admission.reason) {
    const recovered = await recoverNovaReplay({ admin, userId, requestId, message: body.message, actionType: ACTION_TYPES.NOVA_MESSAGE })
    if (recovered.status === 'replay') admission = recovered
  }
  if (admission.status !== 'admitted') return admissionResponse(admission, requestId, plan, body.clientTimezone)
  const leaseId = admission.lease_id
  const waits = routes[0].complex ? NOVA_WAIT.deep : NOVA_WAIT.everyday
  const signal = AbortSignal.timeout(Math.max(1, waits - (Date.now() - started)))
  let actualUSD = 0, written = 0, trackingOK = true, response = unavailable(requestId), previousError = null, attempts = 0, partial = null, trusted = null, talk = null, cited = []
  const doubted = new Set()
  for (let index = 0; index < routes.length; index++) {
    if (signal.aborted || Date.now() - started >= waits - 3000 || !paidAICallsEnabled()) break
    let route = routes[index]
    if (index > 0 && previousError === 'redundant_capture_clarification') route.routeReason = 'clarification_repair'
    // Si al primero se le acabó el tiempo, al segundo le queda poco: que conteste sin pausa.
    if (index > 0 && route.complex && waits - (Date.now() - started) < 24000) route = { ...route, reasoningEffort: 'none' }
    let attemptReserve = reserveAttemptCost(route)
    const skipped = index > 0 && response.httpStatus === 200 ? skippedClocks(body, response.body) : []
    const missed = index > 0 && response.httpStatus === 200 ? missedNote(body, response.body, dateContext) || leftOutNote(leftOutOf(body, response.body, cited, dateContext)) : ''
    // Con un mensaje largo el segundo intento cabe solo si el primero costó poco. Para
    // mirar otra vez algo que se saltó, pide el espacio que ocupó la primera respuesta.
    if (index > 0 && Math.round((actualUSD + attemptReserve) * 1e9) / 1e9 > reserveUSD) {
      const smaller = skipped.length && written ? routeWithin(route, reserveUSD - actualUSD, Math.ceil(written * 1.25) + 200) : null
      if (!smaller) break
      route = smaller; attemptReserve = reserveAttemptCost(route)
    }
    const authorization = await beginNovaAttempt({ admin, userId, requestId, leaseId, attemptIndex: index,
      route: { ...route, reason: previousError || route.routeReason }, reserveUSD: attemptReserve })
    if (authorization.status !== 'started') {
      if (response.httpStatus !== 200) response = admissionResponse(authorization, requestId, plan, body.clientTimezone)
      break
    }
    // No request is sent after a kill switch change, including during DB waits.
    if (signal.aborted || !paidAICallsEnabled()) {
      await settleNovaAttempt({ admin, userId, requestId, leaseId, attemptIndex: index, actualUSD: 0, outcome: 'failed' })
      break
    }
    let data, result, error, understood = null, quotes = []
    const attemptStarted = Date.now(); attempts++
    try {
      data = await callProviders.openai({ model: route.model, apiKey: process.env.OPENAI_API_KEY.trim(), reqId: requestId,
        message: asWritten, history: route.history, reminder: route.reminder + (skipped.length ? skippedHoursNote(skipped) : '') + missed, systemPrompt: route.systemPrompt,
        maxOutputTokens: route.maxOutputTokens, maxInputTokens: route.maxInputTokens,
        reasoningEffort: route.reasoningEffort, timeoutMs: route.timeoutMs,
        signal: AbortSignal.any([signal, AbortSignal.timeout(route.timeoutMs)]) })
      let payload, cut = false
      try {
        const output = extractResponsesText(data)
        if (output.length > 100000) throw Object.assign(new Error('output_too_large'), { code: 'output_too_large' })
        // Una lista la escribe a veces con «\n» a la vista en vez de bajar de línea.
        try { payload = expandNovaPlan(JSON.parse(output, (_, value) => typeof value === 'string' ? value.replace(/\\n/g, '\n') : value)) } catch { throw Object.assign(new Error('invalid_json'), { code: 'invalid_json' }) }
      } catch (failure) {
        payload = failure.partial ? expandNovaPlan(salvageNovaPlan(failure.partial)) : null
        if (!payload) throw failure
        cut = true
      }
      payload = withoutRepeats(withLongIds(payload, route.ids), arrived, body.also, dateContext.todayISO); body.movedBlocks = null
      // Ya se sabe con qué se queda: si la IA solo dice «aplicar» o «descartar», no hay que preguntarle de nuevo.
      if (body.part && !payload.actions?.length && ['confirmation', 'proposal_discard'].includes(payload.mode) && partActions(body, dateContext.todayISO)) payload = { ...payload, mode: 'chat_only', needsClarification: false, clarificationQuestion: null, userConfirmationText: 'De acuerdo.' }
      // Lo que devuelve reemplaza a la propuesta: vale el día que ya tenía, aunque el mensaje no lo repita.
      else if (body.part && payload.actions?.length && payload.mode === 'chat_with_action') payload = { ...payload, mode: 'proposal' }
      const openTitles = (body.pendingProposal?.actions || []).map(action => action.event?.title || body.events.find(event => event.id === action.id)?.title).filter(Boolean)
      // «Pasa estudiar al viernes», con estudiar en pantalla, y la IA lo manda como algo nuevo: se preguntaba la hora, que ya estaba ahí.
      if (body.pendingProposal && !body.part && payload.mode === 'chat_with_action' && payload.actions?.length && !payload.needsClarification && payload.actions.every(action => action.type === 'create_event' && openTitles.some(title => normalize(title) === normalize(action.title))
        || action.type === 'edit_event' && body.pendingProposal.actions.some(open => open.id && open.id === action.targetEventId))) payload = { ...payload, mode: 'proposal' }
      // Los bloques que ya están en la propuesta abierta no se piden de nuevo: al
      // contestar se juntan con lo que esta persona acaba de agregar.
      if (body.pendingProposal && payload.actions?.length > 1 && !activePendingProposal(body.message, body.pendingProposal, body.events, body.tasks) && !readjusts(body.message, body.pendingProposal, payload, body.events)) {
        const waiting = new Set([...body.pendingProposal.actions.map(action => action.event?.title), ...(body.pendingProposal.tasks || [])].filter(Boolean).map(normalize))
        const blocks = pendingProposalSchedules(body.pendingProposal, body.events), isIt = (block, other) => normalize(other.title) === normalize(block.title) && other.dateISO === block.date && pendingClockMinutes(other.time) === pendingClockMinutes(block.time)
        // «No, el jueves tengo médico a las 6», y la IA corre el estudio de las 6 a las 8: se botaba, y volvía el de las 6 junto con el médico. Esa hora la
        // propone Focus, no la dijo la persona: se junta al contestar, sin buscarla en el mensaje.
        const taken = block => { const from = pendingClockMinutes(block.time); return payload.actions.some(other => { const at = other.type === 'create_event' && !waiting.has(normalize(other.title)) && other.dateISO === block.date ? pendingClockMinutes(other.time) : null
          return from !== null && at !== null && at < from + Math.max(block.duration || 0, 1) && from < at + Math.max(other.durationMinutes || 0, 1) }) }
        // «Aplica los bloques, con el de mate del jueves a las 18»: ese cambió, y es lo que pidió. Se botaba con los demás.
        const changed = action => {
          const own = blocks.filter(block => normalize(block.title) === normalize(action.title)), there = own.filter(block => block.date === action.dateISO)
          if (!own.length || !action.dateISO || !action.time) return false
          const same = there.find(block => pendingClockMinutes(block.time) === pendingClockMinutes(action.time))
          return same ? action.durationMinutes > 0 && same.duration > 0 && action.durationMinutes !== same.duration && pendingChanges(body.message).duration
            : saysClock(body.message, action.time) || !there.length && namesDay(body.message, action.dateISO, dateContext)
        }
        const isMoved = action => action.type === 'create_event' && !!action.dateISO && !!action.time && !blocks.some(block => isIt(block, action)) && blocks.some(block => normalize(block.title) === normalize(action.title) && taken(block) && !payload.actions.some(other => isIt(block, other)))
        // «Estudiar mejor a las 8 y anota comprar leche»: cada parte se revisa sola, con los bloques tal como vinieron.
        const spoken = aboutPlan(body.message, openTitles, [...body.events, ...body.tasks].map(item => ({ title: item.title || item.label, done: item.done || item.completed || item.cancelled }))), isApart = !!spoken.own && !!spoken.rest && !payload.actions.some(isMoved)
        const added = isApart ? [] : payload.actions.filter(action => !waiting.has(normalize(action.title)) || !/^create_/.test(action.type) || !isMoved(action) && changed(action))
        if (added.length) { body.movedBlocks = payload.actions.filter(isMoved).map(({ title, dateISO, time }) => ({ title, date: dateISO, time })); payload = { ...payload, actions: added } }
      }
      quotes = (payload.actions || []).map(action => action?.sourceText)
      const turns = body.pendingProposal || body.pendingReview || route.building ? null : splitConversation(body.history, body.clientNow).live
      if (turns) payload = keepsPromise(payload, body.message, body, dateContext, turns)
      payload = rosterOnly(payload, body, dateContext)
      const review = { payload, userMessage: body.message,
        // Completa, no la recortada por presupuesto: ahí está lo que la persona pidió.
        history: body.history, events: body.events, doneEvents: body.doneEvents || [], recalled: body.recalled || [], tasks: body.tasks, memories: route.memories, known: [...body.userMemories, ...body.memories.map(memory => memory.content)], discussedEventIds: body.discussedEventIds,
        pendingProposal: body.pendingProposal, pendingReview: body.pendingReview, dateContext, requestId, cut, building: route.building, adding: route.adding, knowing: route.knowing, modes: body.modes, sessions: body.sessions, repeats: body.repeats, places: body.places, late: body.late, errands: body.errands, tellsAlerts: alertsTold(body), alerts: body.alerts || null, also: body.also || null, build: body.iosBuild || null, part: !!body.part, fixesPlan: route.fixesPlan, endsAt: endsAt(body.message, body, dateContext), answering: body.accepts || turns && answeredAlert(body.message, body, dateContext, turns), ...(body.connected ? { connected: body.connected } : {}) }
      review.saidTomorrow = !!body.saidTomorrow
      result = validateNovaPlan(review)
      // El mensaje suelto no prueba lo que pide, pero la conversación sí: se
      // muestra como propuesta, y nada se guarda sin que la persona la acepte.
      if (needsConversation(result, body)) {
        const proposed = validateNovaPlan({ ...review, inConversation: true })
        if (proposed.validation.ok && proposed.proposed_actions.length) result = proposed
      }
      if (!result.validation.ok) {
        // «Entendido, lo saco de tu agenda», y no trajo ningún cambio: eso no se contesta.
        const chat = payload.actions?.length ? null : conversationReply(payload, dateContext)
        if (chat && !(!body.part && onlySaid(chat, String(body.message), { events: body.events, tasks: body.tasks, history: body.history, alerts: body.alerts || null, today: dateContext?.todayISO || '' }))) talk = chat
        const kept = validateNovaPlan({ ...review, keepValid: true })
        if (kept.validation.ok && size(kept) > size(partial?.plan)) partial = { plan: kept, data, route, startedAt: attemptStarted, cited: quotes }
        // Lo que la IA entendió, sin exigirle a la persona palabras exactas. La
        // última lectura manda: ya sabía que la primera había dejado dudas.
        const plain = validateNovaPlan({ ...review, trust: true, keepValid: true })
        if (plain.validation.ok && (size(plain) || !size(trusted?.plan))) trusted = { plan: plain, data, route, startedAt: attemptStarted, cited: quotes }
        if (plain.validation.ok) understood = plain
      }
      result.validation.issues.forEach(issue => doubted.add(issue))
      if (!result.validation.ok) error = Object.assign(new Error('invalid_plan'), { code: 'invalid_plan' })
    } catch (failure) { error = failure }
    const usage = usageFor(data)
    const pricing = getModelPricing(route.model, { at: new Date(attemptStarted), inputTokens: usage.input_tokens })
    const known = usage.source !== 'unavailable'
    written = known ? usage.output_tokens || 0 : 0
    const estimate = known ? calculateAICost({ model: route.model, ...usage, at: new Date(attemptStarted) }).cost_usd_unrounded : attemptReserve
    actualUSD = Math.round((actualUSD + estimate) * 1e9) / 1e9
    const cacheReadSavings = known ? usage.cached_input_tokens * (pricing.input - pricing.cachedInput) / 1e6 : undefined
    const cacheWritePremium = known ? usage.cache_creation_input_tokens * (pricing.cacheWrite - pricing.input) / 1e6 : undefined
    let recorded
    try {
      recorded = await track({ admin, userId, action_type: ACTION_TYPES.NOVA_MESSAGE, endpoint: 'focus-assistant', model: route.model,
        usage, cost_override_usd: estimate, success: !error, error_type: error ? errorCode(error) : null,
        duration_ms: Date.now() - attemptStarted, metadata: { request_id: requestId, admission_lease_id: leaseId,
          provider: 'openai', provider_response_id: providerEvidence(data)?.responseId, provider_model: providerEvidence(data)?.model, tier: route.tier, reasoning_effort: route.reasoningEffort, service_tier: 'default',
          retry_attempt: index, escalated: index > 0 && route.tier !== routes[0].tier,
          routing_reason: route.routeReason, escalation_reason: previousError || 'none', complexity: route.decision.tier,
          budget_level: authorization.budget_level || admission.budget_level,
          input_token_limit: route.maxInputTokens, output_token_limit: route.maxOutputTokens,
          cost_basis: known ? 'provider_usage' : 'reservation', cached_input_tokens: usage.cached_input_tokens,
          cache_read_tokens: usage.cached_input_tokens, cache_creation_tokens: usage.cache_creation_input_tokens,
          cache_write_tokens: usage.cache_creation_input_tokens, cache_hit: known ? usage.cached_input_tokens > 0 : undefined,
          cache_read_savings_usd: cacheReadSavings, cache_write_premium_usd: cacheWritePremium,
          cache_savings_usd: known ? cacheReadSavings - cacheWritePremium : undefined,
          reasoning_tokens: usage.reasoning_tokens, output_reasoning_tokens: usage.reasoning_tokens,
          clarification: !!(result?.shouldAskUser || result?.follow_up_question), validation_ok: result?.validation?.ok === true,
          schema_valid: !!result && !result.validation.issues.includes('invalid_schema'), request_elapsed_ms: Date.now() - started,
          action_count: (result?.actions?.length || 0) + (result?.proposed_actions?.length || 0) } })
    } catch { recorded = { ok: false } }
    const settled = await settleNovaAttempt({ admin, userId, requestId, leaseId, attemptIndex: index,
      actualUSD: recorded?.ok === true ? estimate : Math.max(estimate, attemptReserve), outcome: error || recorded?.ok !== true ? 'failed' : 'success' })
    trackingOK = recorded?.ok === true && settled.status === 'settled'
    previousError = result?.validation?.issues.includes('redundant_capture_clarification') ? 'redundant_capture_clarification'
      : error ? errorCode(error) : result?.shouldAskUser ? 'resolvable_clarification' : 'none'
    if (!trackingOK) { response = unavailable(requestId); break }
    // Se pensó otra vez una respuesta que ya servía: gana la que anota más.
    const before = response.httpStatus === 200 && response.body.validation?.ok !== false ? response.body : null
    if (before && result?.validation.ok === false && size(understood) > size(before)) result = understood
    if (result && !(before && (result.validation.ok === false || size(result) < size(before)))) {
      cited = quotes
      response = { httpStatus: 200, body: { ...result,
        processing: { route: 'remote_ai', model: route.model, reason: route.routeReason,
          provider: providerEvidence(data), durationMs: Date.now() - attemptStarted, estimatedCostUSD: estimate } } }
    }
    // Lo que entendió el modelo avanzado vale más que otra lectura del rápido: ese queda para cuando falla.
    const answered = response.httpStatus === 200 && response.body.validation?.ok !== false || partial || trusted || talk
    const again = route.complex && index === 0 ? !answered && routes.length > 1 : shouldEscalateNova({ error, result, route, nextRoute: routes[index+1], body, dateContext })
      || !route.complex && !!routes[index+1] && !error && result?.validation.ok === true && !!leftOutOf(body, withErrandNote(result, body), quotes, dateContext)
    if (again && admission.budget_level !== 'economy') continue
    break
  }
  // Ningún intento quedó libre de dudas: vale lo que la IA entendió. Si faltó algo
  // imposible de completar, se guarda lo claro y se pregunta solo por eso.
  // «Tienes como idea caminar a las 8 y leer antes de dormir, pero aún no están agendadas»: lo pidió, y el primer intento sí lo anotaba.
  const unsaved = !!partial && response.httpStatus === 200 && response.body.mode === 'chat_only' && !size(response.body) && /\b(?:aun|todavia) no (?:esta|estan|queda|quedan|quedaron|l[oa]s? (?:he |tengo |deje |)?(?:agend|anot|guard|program))\w*/.test(normalize(response.body.reply || ''))
  if (trackingOK && (response.httpStatus !== 200 || response.body.validation?.ok === false || unsaved)) {
    const best = unsaved || size(partial?.plan) >= size(trusted?.plan) && partial ? partial : trusted
    if (best) cited = best.cited
    if (best) response = { httpStatus: 200, body: { ...best.plan, processing: { route: 'remote_ai', model: best.route.model,
      reason: best.route.routeReason, provider: providerEvidence(best.data), durationMs: Date.now() - best.startedAt, estimatedCostUSD: actualUSD } } }
    // Ni cambio ni propuesta, pero sí una respuesta útil: se conversa.
    else if (talk && response.httpStatus === 200 && !response.body.validation.issues.some(issue => !NOVA_DOUBTS.has(issue) && !conversational.has(issue))) {
      response.body = { ...response.body, mode: 'chat_only', reply: talk, shouldAskUser: false, confidence: 0.9, validation: { ok: true, issues: [] } }
    }
  }
  // Con una propuesta en pantalla, lo que faltó se mira antes de juntar lo nuevo con ella.
  const lacks = response.httpStatus === 200 && (body.pendingProposal || body.pendingReview) ? leftOutOf(body, response.body, cited, dateContext) : null
  if (response.httpStatus === 200) response.body = withErrandNote(clientSafeAnswer(response.body, body), body)
  if (lacks && response.body.proposed_actions?.length) response.body = tellsLeftOut(response.body, lacks, true)
  // Lo que pidió por su nombre y ninguna lectura recogió: se pregunta, no se pierde callado.
  if (response.httpStatus === 200 && !body.pendingProposal && !body.pendingReview && !body.part) {
    response.body = asksForIt(response.body, body.message, body)
    const left = leftOutOf(body, response.body, cited, dateContext)
    if (left) response.body = tellsLeftOut(response.body, left, !!also && !decidesNow(arrived, also))
  }
  if (response.httpStatus === 200 && body.repeats && !body.pendingProposal) response.body = withMonthOff(response.body, body, dateContext)
  if (response.httpStatus === 200 && (body.part || also)) response.body = body.part ? onlyPart(response.body, body, dateContext.todayISO) : joinsDecision(response.body, arrived, also, dateContext)
  if (response.httpStatus === 200) response.body = tellsAlarmDay(body.saidTomorrow ? tellsWhichDay(response.body, body, dateContext) : response.body, dateContext)
  // Lo escrito para otra persona, aparte: la app lo muestra con su botón para mandarlo.
  const letter = response.httpStatus === 200 ? letterOf(routes[0].letter, response.body) : null
  if (letter) response.body = { ...response.body, reply: letter.text, letter }
  if (response.httpStatus === 200 && routes[0].wantsCity && ['chat_only', 'clarification'].includes(response.body.mode)) response.body.wants_city = true
  if (trackingOK && response.httpStatus === 200 && (response.body.actions.length || response.body.proposed_actions.length)) {
    const quota = await consumeNovaQuota({ admin, userId, requestId, leaseId, actionType: ACTION_TYPES.NOVA_SMART_ACTION, plan })
    if (quota.status !== 'ok') response = quota.status === 'quota' ? { httpStatus: 200, body: { ...response.body,
      actions: [], proposed_actions: [], execution_pending: false, mode: 'chat_only',
      reply: messageForLimit(plan, ACTION_TYPES.NOVA_SMART_ACTION), smart_actions_blocked: true,
      smart_actions_message: messageForLimit(plan, ACTION_TYPES.NOVA_SMART_ACTION) } } : unavailable(requestId)
  }
  if (response.body.mode !== 'proposal' || !response.body.proposed_actions?.length || response.body.smart_actions_blocked) delete response.body.replacesProposalId
  if (!trackingOK) actualUSD = Math.max(actualUSD, reserveUSD)
  if (response.httpStatus === 503) response.body = { ...response.body, request_completed: true, request_retryable: true }
  const finalized = await finishNovaRequest({ admin, userId, requestId, leaseId, response, actualUSD,
    outcome: response.httpStatus === 200 ? 'success' : 'failed' })
  if (finalized.status !== 'completed') return unavailable(requestId)
  console.info('[nova_request]', JSON.stringify({ request_id: requestId, attempts, mode: response.body.mode, ios_build: body.iosBuild || null,
    ...(routes[0].complex ? { complex: routes[0].routeReason, model: response.body.processing?.model, message_chars: body.message.length } : {}),
    // Códigos cerrados, nunca texto de la persona: dicen qué hizo dudar al servidor.
    ...(doubted.size ? { doubts: [...doubted].slice(0, 8) } : {}), changes: size({ actions: response.body.actions || [], proposed_actions: response.body.proposed_actions || [] }),
    request_total_ms: Date.now() - started, status: response.httpStatus,
    estimated_cost_usd: Math.round(actualUSD * 1e9) / 1e9 }))
  return response
}
