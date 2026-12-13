// Las INSTRUCCIONES al modelo no deben estar escritas en voseo: un prompt que
// dice "usá / confirmá / esperá / si lo usás / emitís / decís…" sesga al modelo
// hacia el voseo, justo lo que las reglas de estilo prohíben en el reply.
//
// Se excluyen las líneas que LISTAN las palabras prohibidas ("NO digas: …",
// "PROHIBIDO: …") — ahí el voseo aparece a propósito, como contraejemplo.
//
// Runner: node --test (mismo que el resto de tests/).

import assert from 'node:assert/strict'
import test from 'node:test'

import { buildSystemPrompt } from '../api/_lib/systemPrompt.js'
import { buildOpenAISystemPrompt } from '../api/_lib/openaiNova.js'
import { buildDeepSeekJsonAppendix } from '../api/_lib/deepseekNova.js'
import { buildDateContext } from '../api/_lib/dateContext.js'

// Imperativos y presentes voseantes inequívocos (no existen en español neutro).
const VOSEO_RE = new RegExp(
  '(?<![\\p{L}])(' + [
    'usá', 'usás', 'confirmá', 'esperá', 'emitís', 'decís', 'incluís', 'mentís', 'evitá',
    'agendá', 'agregá', 'buscá', 'mirá', 'hacé', 'hacés', 'poné', 'ponés', 'dejá', 'mové',
    'querés', 'podés', 'tenés', 'sabés', 'necesitás', 'pensá', 'andá', 'fijate', 'decime',
    'preguntá', 'respondé', 'devolvé', 'elegí', 'asumí', 'creá', 'tomá', 'tratá', 'recordá',
    'mantené', 'seguí', 'vos',
  ].join('|') + ')(?![\\p{L}])',
  'iu',
)

function instructionLines(prompt) {
  return prompt
    .split('\n')
    .filter(line => !/NO digas|PROHIBIDO/.test(line))
}

function assertNoVoseo(prompt, label) {
  for (const line of instructionLines(prompt)) {
    const m = line.match(VOSEO_RE)
    assert.equal(m, null, `${label}: voseo "${m?.[0]}" en → ${line.trim().slice(0, 160)}`)
  }
}

const dateContext = buildDateContext(Date.UTC(2026, 6, 13, 15, 0, 0), 'America/Santiago')

test('system prompt (path Claude) sin instrucciones en voseo — todas las personalidades', () => {
  for (const novaPersonality of ['focus', 'cercana', 'estrategica']) {
    const prompt = buildSystemPrompt({
      dateContext,
      weatherContext: 'Clima no disponible en este momento.',
      contacts: [{ name: 'Marcia', tel: '123' }],
      profile: { chronotype: 'morning', role: 'student' },
      // Con avoid_kinds se emite la línea "EVITA sugerir…" (antes "EVITÁ").
      behavior: {
        period_days: 30, sample_size: 10, real_peak_window: { start: 9, end: 11 },
        busy_weekday: 'martes', slow_weekday: 'viernes', approval_rate: 0.5,
        approved_count: 5, rejected_count: 5, top_approved_kind: 'move_event',
        avoid_kinds: ['focus_block'], top_categories: [{ category: 'estudio', count: 3 }],
        nova_favorite_hour: 9, engagement_trend: 'bajando',
      },
      memories: [{ category: 'fact', content: 'Estudia ingeniería' }],
      events: [{ id: 'e1', title: 'Gym', time: '7:00 AM', date: '2026-07-13', section: 'focus' }],
      tasks: [{ id: 't1', label: 'Comprar pan' }],
      novaPersonality,
      discussedEventIds: ['e1'],
    })
    assert.ok(prompt.includes('EVITA sugerir'))
    assertNoVoseo(prompt, `systemPrompt[${novaPersonality}]`)
  }
})

test('prompt OpenAI/DeepSeek sin instrucciones en voseo', () => {
  const prompt = buildOpenAISystemPrompt({
    tz: dateContext.tz, todayISO: dateContext.todayISO, tomorrow: dateContext.tomorrow,
    dayAfter: dateContext.dayAfter, currentTime24: dateContext.currentTime24,
    weekDates: dateContext.weekDates, memories: ['Le dice "la U" a la universidad'],
    events: [{ id: 'e1', title: 'Gym', time: '7:00 AM', date: '2026-07-13' }],
    tasks: [{ id: 't1', label: 'Comprar pan' }],
    discussedEventIds: ['e1'],
  })
  assertNoVoseo(prompt, 'openaiPrompt')
  assertNoVoseo(buildDeepSeekJsonAppendix(dateContext.todayISO), 'deepseekAppendix')
})
