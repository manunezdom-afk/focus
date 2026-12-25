import { novaOutputTokenLimit, boundNovaInput, HISTORY_MESSAGES } from './novaSafety.js'
import { NOVA_WIRE_SCHEMA, expandNovaPlan, validateNovaPlan } from './novaContract.js'
import { createHash } from 'node:crypto'
import { NOVA_CHAT_MODEL, NOVA_CHAT_LIMITS, NOVA_DEEP_MODEL } from './novaRouter.js'
import { splitNovaSystemPrompt } from './novaPrompt.js'
export { buildNovaSystemPrompt as buildOpenAISystemPrompt } from './novaPrompt.js'
export const NOVA_OPENAI_SCHEMA = NOVA_WIRE_SCHEMA
const OPENAI_RESPONSES_URL = 'https://api.openai.com/v1/responses'
const DEFAULT_MAX_OUTPUT_TOKENS = 1024

export async function callOpenAINova({
  message,
  systemPrompt,
  model,
  apiKey,
  reqId,
  signal,
  history,
  reminder = '',
  reasoningEffort,
  maxOutputTokens,
  maxInputTokens = 12000,
  timeoutMs,
}) {
  const selectedModel = model ?? NOVA_CHAT_MODEL
  if (![NOVA_CHAT_MODEL, NOVA_DEEP_MODEL].includes(selectedModel)) throw Object.assign(new Error('unsupported_model'), { code: 'unsupported_model' })
  const effort = reasoningEffort ?? 'none'
  if (!['none', 'low', 'medium'].includes(effort)) throw Object.assign(new Error('unsupported_reasoning'), { code: 'unsupported_reasoning' })
  // Mapear history del backend ({role: 'user'|'assistant', content}) al
  // formato Responses API (mismo role + content). Mantenemos orden cronológico.
  const historyMessages = Array.isArray(history)
    ? history
        .filter(h => h && typeof h.content === 'string' && h.content.trim().length > 0)
        .slice(-HISTORY_MESSAGES)
        .map(h => ({
          role: h.role === 'assistant' ? 'assistant' : 'user',
          content: h.content,
        }))
    : []

  const boundedHistory = boundNovaInput({ systemPrompt, message: message + reminder, history: historyMessages, schema: NOVA_OPENAI_SCHEMA.schema,
    maxInputTokens: Math.min(NOVA_CHAT_LIMITS.input, maxInputTokens) })
  const { instructions, context } = splitNovaSystemPrompt(systemPrompt)
  const cacheKey = createHash('sha256').update(instructions + JSON.stringify(NOVA_OPENAI_SCHEMA.schema)).digest('hex').slice(0, 20)
  const body = {
    model: selectedModel,
    store: false,
    service_tier: 'default',
    truncation: 'disabled',
    prompt_cache_key: `focus-nova-${cacheKey}`,
    prompt_cache_options: { mode: 'explicit', ttl: '30m' },
    // Tope de salida — Responses API usa `max_output_tokens` (NO `max_tokens`).
    // Acota costo y latencia; los tokens de reasoning cuentan acá adentro.
    max_output_tokens: novaOutputTokenLimit(maxOutputTokens, DEFAULT_MAX_OUTPUT_TOKENS, NOVA_CHAT_LIMITS.output),
    input: [
      { role: 'developer', content: [{ type: 'input_text', text: instructions, prompt_cache_breakpoint: { mode: 'explicit' } }] },
      ...(context ? [{ role: 'user', content: context }] : []),
      ...boundedHistory,
      ...(reminder ? [{ role: 'developer', content: reminder }] : []),
      { role: 'user', content: message },
    ],
    text: {
      format: {
        type: 'json_schema',
        ...NOVA_OPENAI_SCHEMA,
      },
    },
    reasoning: { effort },
  }
  return postOpenAIResponse({ body, apiKey, reqId, signal, timeoutMs })
}

/** Lo más que se espera una respuesta de OpenAI: un pedido complejo necesita más que uno de todos los días. */
const LONGEST_WAIT_MS = 90000
/** Envío único a OpenAI: mismo tope de tiempo y de tamaño para cada función. */
export async function postOpenAIResponse({ body, apiKey, reqId, signal, timeoutMs }) {
  const boundedSignal = AbortSignal.timeout(Math.max(1, Math.floor(Math.min(LONGEST_WAIT_MS,
    Number.isFinite(timeoutMs) ? timeoutMs : NOVA_CHAT_LIMITS.timeoutMs))))
    const response = await fetch(OPENAI_RESPONSES_URL, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${apiKey}`,
        'X-Request-Id': reqId || '',
      },
      body: JSON.stringify(body),
      signal: signal ? AbortSignal.any([signal, boundedSignal]) : boundedSignal,
    })

    if (!response.ok) {
      const err = new Error(`OpenAI HTTP ${response.status}`)
      err.status = response.status
      throw err
    }

    return readBoundedResponse(response)
}

async function readBoundedResponse(response) {
  const maxBytes = 256000
  if (response.body?.getReader) {
    const reader = response.body.getReader()
    const chunks = []; let size = 0
    try {
      while (true) {
        const { done, value } = await reader.read()
        if (done) break
        size += value.byteLength
        if (size > maxBytes) { await reader.cancel(); throw Object.assign(new Error('output_too_large'), { code: 'output_too_large' }) }
        chunks.push(value)
      }
      return JSON.parse(Buffer.concat(chunks).toString('utf8'))
    } finally { reader.releaseLock() }
  }
  // Lightweight offline fetch fixtures do not implement ReadableStream.
  const data = await response.json()
  if (Buffer.byteLength(JSON.stringify(data)) > maxBytes) throw Object.assign(new Error('output_too_large'), { code: 'output_too_large' })
  return data
}

const writtenText = data => (Array.isArray(data?.output) ? data.output : []).flatMap(item => Array.isArray(item?.content) ? item.content : [])
  .map(content => typeof content?.text === 'string' ? content.text : '').join('') || (typeof data?.output_text === 'string' ? data.output_text : '')

/**
 * La lista era tan larga que la respuesta se cortó a medio escribir. Las acciones
 * que alcanzó a cerrar están completas: se revisan como cualquier otra y se avisa
 * que falta el resto. Devuelve null si no hay ninguna completa.
 */
export function salvageNovaPlan(text) {
  const head = /"actions"\s*:\s*\[/.exec(String(text || ''))
  if (!head) return null
  const actions = []
  let depth = 0, from = 0, quoted = false
  for (let i = head.index + head[0].length; i < text.length; i++) {
    const char = text[i]
    if (quoted) { if (char === '\\') i++; else if (char === '"') quoted = false }
    else if (char === '"') quoted = true
    else if (char === '{') { if (!depth++) from = i }
    else if (char === '}') {
      if (--depth) continue
      try { actions.push(JSON.parse(text.slice(from, i + 1))) } catch { return null }
    } else if (char === ']' && !depth) break
  }
  return actions.length ? { mode: /"mode"\s*:\s*"proposal"/.test(text.slice(0, head.index)) ? 'proposal' : 'chat_with_action', actions, needsClarification: false, clarificationQuestion: null, userConfirmationText: '' } : null
}

/**
 * Extrae el texto JSON del payload de Responses API. Soporta ambos shapes
 * que OpenAI ha usado: `output_text` (atajo) y `output[].content[].text`.
 * Si no encuentra texto, lanza.
 */
export function extractResponsesText(data) {
  if (data?.status && data.status !== 'completed') throw Object.assign(new Error('incomplete_output'), { code: 'incomplete_output',
    // Solo si se acabó el espacio; una respuesta filtrada o cancelada no se rescata.
    ...(data.status === 'incomplete' && data.incomplete_details?.reason === 'max_output_tokens' ? { partial: writtenText(data) } : {}) })
  if (data?.output?.some(item => item?.content?.some(content => content?.type === 'refusal'))) throw Object.assign(new Error('provider_refusal'), { code: 'provider_refusal' })
  if (typeof data?.output_text === 'string' && data.output_text.length > 0) {
    return data.output_text
  }
  const output = Array.isArray(data?.output) ? data.output : []
  for (const item of output) {
    if (!item) continue
    const content = Array.isArray(item.content) ? item.content : []
    for (const c of content) {
      if (c?.type === 'refusal') throw Object.assign(new Error('provider_refusal'), { code: 'provider_refusal' })
      if (typeof c?.text === 'string' && c.text.length > 0) return c.text
      if (typeof c?.text?.value === 'string' && c.text.value.length > 0) return c.text.value
    }
  }
  throw Object.assign(new Error('empty_output'), { code: 'empty_output' })
}


export function convertOpenAIToBackendResponse(options) {
  return validateNovaPlan({ ...options, payload: expandNovaPlan(options.payload ?? options.openaiPayload) })
}
