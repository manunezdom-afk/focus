// Tests de la red anti-voseo (api/_lib/neutralize.js).
//
// Bug original: los patrones usaban `\b`, que en JS es ASCII-only. Tras una
// vocal acentuada no hay "límite de palabra", así que "Agendá… mirá… hacé…
// acá…" pasaban SIN tocar, "hacés" salía como "hazs" y "SOS"/"ésos" se
// reescribían a "eres"/"éeres".
//
// Runner: node --test (mismo que el resto de tests/).

import assert from 'node:assert/strict'
import test from 'node:test'

import { neutralizeSpanish, safeParseAssistantJSON } from '../api/_lib/neutralize.js'
import { convertOpenAIToBackendResponse } from '../api/_lib/openaiNova.js'

test('imperativos voseantes terminados en vocal acentuada SÍ se neutralizan', () => {
  const cases = [
    ['Agendá la reunión.', 'Agenda la reunión.'],
    ['Primero mirá el calendario', 'Primero mira el calendario'],
    ['Hacé una pausa', 'Haz una pausa'],
    ['Lo dejo acá', 'Lo dejo aquí'],
    ['Decime a qué hora', 'Dime a qué hora'],
    ['Si querés, agregá otra', 'Si quieres, agrega otra'],
    ['Poné un recordatorio y dejá el resto', 'Pon un recordatorio y deja el resto'],
    ['Revisá tu agenda y avisá', 'Revisa tu agenda y avisa'],
    ['Fijate en la hora, pensá y andá', 'Fíjate en la hora, piensa y ve'],
    ['Disfrutá la tarde', 'Disfruta la tarde'],
    ['mirá', 'mira'],
    ['¡Mirá!', '¡Mira!'],
  ]
  for (const [input, expected] of cases) {
    assert.equal(neutralizeSpanish(input), expected, input)
  }
})

test('presentes voseantes: forma correcta, sin engendros tipo "hazs"/"dis"/"pons"', () => {
  const cases = [
    ['¿Qué hacés mañana?', '¿Qué haces mañana?'],
    ['Decís que ponés todo', 'Dices que pones todo'],
    ['Podés moverlo. Tenés tiempo.', 'Puedes moverlo. Tienes tiempo.'],
    ['Si movés la clase, proponés otra hora', 'Si mueves la clase, propones otra hora'],
    ['agendás mucho y mirás poco', 'agendas mucho y miras poco'],
    ['pedís, preferís, incluís y sugerís', 'pides, prefieres, incluyes y sugieres'],
    ['metés, tocás y abrís', 'metes, tocas y abres'],
  ]
  for (const [input, expected] of cases) {
    assert.equal(neutralizeSpanish(input), expected, input)
  }
})

test('"sos" → "eres", pero la sigla SOS no se toca', () => {
  assert.equal(neutralizeSpanish('sos muy organizado'), 'eres muy organizado')
  assert.equal(neutralizeSpanish('Sos muy organizado'), 'Eres muy organizado')
  assert.equal(neutralizeSpanish('Llama al SOS de la clínica'), 'Llama al SOS de la clínica')
  assert.equal(neutralizeSpanish('Botón SOS activado'), 'Botón SOS activado')
})

test('conserva mayúscula inicial y MAYÚSCULAS completas', () => {
  assert.equal(neutralizeSpanish('Tenés una reunión'), 'Tienes una reunión')
  assert.equal(neutralizeSpanish('tenés una reunión'), 'tienes una reunión')
  assert.equal(neutralizeSpanish('TENÉS QUE IR'), 'TIENES QUE IR')
  assert.equal(neutralizeSpanish('Mi clase es a las 5'), 'Tu clase es a las 5')
})

test('no hay falsos positivos dentro de palabras ni en español neutro válido', () => {
  const untouched = [
    'ésos son los pendientes',            // antes: "éeres son…"
    'más allá del viernes',               // "allá" es neutro
    'Listo, incluí el recordatorio',      // pretérito 1ª persona, no voseo
    'Ya te sugerí otra hora y pedí confirmación',
    'Tu noche está libre; mándale saludos', // "dale" dentro de "mándale"
    'Leche, noche y coche',
    'Listo, agendé Dentista mañana a las 5 PM.',
  ]
  for (const s of untouched) assert.equal(neutralizeSpanish(s), s, s)
})

test('valores no-string / vacíos pasan tal cual', () => {
  assert.equal(neutralizeSpanish(''), '')
  assert.equal(neutralizeSpanish(null), null)
  assert.equal(neutralizeSpanish(undefined), undefined)
  assert.equal(neutralizeSpanish(42), 42)
})

test('keepNewlines conserva los saltos de línea; el modo por defecto los colapsa', () => {
  const input = 'Listo,  agendá eso.\n\n¿A qué hora querés?'
  assert.equal(neutralizeSpanish(input), 'Listo, agenda eso. ¿A qué hora quieres?')
  assert.equal(
    neutralizeSpanish(input, { keepNewlines: true }),
    'Listo, agenda eso.\n\n¿A qué hora quieres?',
  )
})

test('path Claude: safeParseAssistantJSON neutraliza el reply', () => {
  const parsed = safeParseAssistantJSON('{"reply":"Dale, agendá eso acá.","actions":[]}')
  assert.equal(parsed.reply, 'Claro, agenda eso aquí.')
})

test('paths DeepSeek/OpenAI: el reply del conversor también se neutraliza', () => {
  const out = convertOpenAIToBackendResponse({
    openaiPayload: {
      actions: [{ type: 'clarify', title: '¿A qué hora querés la reunión?' }],
      needsClarification: true,
      clarificationQuestion: '¿A qué hora querés la reunión?',
      userConfirmationText: 'Mirá, tenés la tarde libre.',
    },
    userMessage: 'organízame la tarde',
    history: [],
    reqId: 'r-voseo',
  })
  assert.equal(out.reply, 'Mira, tienes la tarde libre.\n\n¿A qué hora quieres la reunión?')
  assert.doesNotMatch(out.reply, /querés|tenés|mirá/i)
})
