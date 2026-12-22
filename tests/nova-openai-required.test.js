import test from 'node:test'
import assert from 'node:assert/strict'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { validateNovaPlan } from '../api/_lib/novaContract.js'
import { executeNovaRequest, providerEvidence } from '../api/_lib/novaRuntime.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { wirePlan, wireAction } from './helpers/novaFixtures.js'
import { pendingReviewContext, prepareProposalBatch } from '../src/utils/pendingProposal.js'
import { prepareAssistantResponse } from '../src/utils/assistantContract.js'
import { actionToSuggestion } from '../src/utils/actionToSuggestion.js'
import { resolveProposalDecision } from '../src/utils/resolveProposalDecision.js'
const now = Date.parse('2026-09-10T18:00Z'), dateContext = buildDateContext(now, 'America/Santiago')
const review = { id: 'proposal-1', originalRequest: 'Borra la tarea Comprar regalo Agustina', actionLabels: ['Eliminar tarea: Comprar regalo Agustina'] }
const fixtureResponse = plan => ({ id: 'resp_SIMULATED_ONLY', model: 'gpt-5.6-luna', status: 'completed', output_text: JSON.stringify(plan),
  usage: { input_tokens: 900, output_tokens: 150, input_tokens_details: { cached_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } } })
const request = (message, extra = {}) => sanitizeNovaRequest({ message, clientNow: now, clientTimezone: 'America/Santiago', ...extra }).body

for (const [message, decision] of [['sí', 'confirm'], ['confirmo', 'confirm'], ['ya agéndalo', 'confirm'], ['Dale, guárdalos todos porfa', 'confirm'], ['me gusta, agéndalo', 'confirm'], ['ok', 'confirm'], ['no', 'discard']]) test(`model decision ${message} is bound to the reviewed proposal`, () => {
  const output = validateNovaPlan({ payload: wirePlan([], { mode: decision === 'confirm' ? 'confirmation' : 'proposal_discard' }),
    userMessage: message, pendingReview: review, dateContext, requestId: 'new-message' })
  assert.equal(output.validation.ok, true)
  assert.deepEqual(output.proposalDecision, { id: review.id, decision })
  assert.deepEqual(output.actions, [])
})
test('a model cannot use confirmation to invent, revise or silently change targets', () => {
  for (const [message, pendingReview] of [['sí', null], ['sí pero solo la primera', review], ['quizás', review], ['no', review], ['gracias', review], ['ya, pero agéndalo más tarde', review], ['dale, agenda también el cine', review], ['me gusta', review], ['no lo agendes', review]]) {
    const result = validateNovaPlan({ payload: wirePlan([], { mode: 'confirmation' }), userMessage: message, pendingReview, dateContext })
    assert.equal(result.validation.ok, false); assert.equal(result.proposalDecision, undefined)
  }
})
test('provider evidence requires returned ID, model and usage, never a route label', () => {
  assert.equal(providerEvidence({ model: 'gpt-5.6-luna' }), null)
  assert.equal(providerEvidence({ ...fixtureResponse(wirePlan()), id: undefined }), null)
  assert.deepEqual(providerEvidence(fixtureResponse(wirePlan())), { responseId: 'resp_SIMULATED_ONLY', model: 'gpt-5.6-luna',
    inputTokens: 900, outputTokens: 150, cachedInputTokens: 0, reasoningTokens: 0 })
})

test('all four captures and short continuations invoke the injected provider once; durable replay invokes it zero times', async () => {
  const savedKey = process.env.OPENAI_API_KEY
  process.env.OPENAI_API_KEY = 'SIMULATED-NOT-A-KEY'
  const savedPaid = process.env.AI_PAID_CALLS_ENABLED
  process.env.AI_PAID_CALLS_ENABLED = 'true'
  const cases = [
    ['Te tengo que ir a jugar al fútbol a las nueve P.M.', wirePlan([wireAction({ type: 'create_event', title: 'Fútbol', sourceText: 'Te tengo que ir a jugar al fútbol a las nueve P.M.', dateISO: '2026-09-10', time: '21:00' })])],
    ['tengo que ir a un bar con la agustina a las 10 acuérdame', wirePlan([wireAction({ type: 'create_event', title: 'Ir a un bar con Agustina', sourceText: 'tengo que ir a un bar con la agustina a las 10 acuérdame', dateISO: '2026-09-10', time: '22:00', reminderOffsetMinutes: 0 })])],
    ['El en la tarea comprar regalo Agustina pónmela a las cinco', wirePlan([wireAction({ type: 'edit_task', title: '', sourceText: 'El en la tarea comprar regalo Agustina pónmela a las cinco', targetTaskId: 'task-agustina', time: '17:00' })])],
    ['hoy día como dos horas más tengo que salir a jugar fútbol', wirePlan([wireAction({ type: 'create_event', title: 'Salir a jugar fútbol', sourceText: 'hoy día como dos horas más tengo que salir a jugar fútbol', dateISO: '2026-09-10', time: '17:00' })])],
    ['sí', wirePlan([], { mode: 'confirmation' }), { pendingReview: review }],
    ['de la noche', wirePlan([], { userConfirmationText: '¿Qué día?' })],
    ['mejor a las seis', wirePlan([wireAction({ type: 'edit_task', title: '', sourceText: 'mejor a las seis', targetTaskId: 'task-agustina', time: '18:00' })]), { history: [{role:'user',content:'Cambia la tarea Comprar regalo Agustina a las cinco'}, {role:'assistant',content:'Actualicé «Comprar regalo Agustina».'}] }],
    ['comprar pan', wirePlan([wireAction()])],
  ]
  try {
    for (const [message, plan, extra = {}] of cases) {
      let stored, calls = 0
      const admin = { async rpc(name, args) {
        if (name === 'focus_ai_admit') return { data: stored ? { status: 'replay', response: stored } : { status: 'admitted', lease_id: 'lease', budget_level: 'normal' } }
        if (name === 'focus_ai_finish') { stored = args.p_response; return { data: {status:'completed'} } }
        return { data: { status: {focus_ai_begin_attempt:'started',focus_ai_settle_attempt:'settled',focus_ai_consume:'ok'}[name] } }
      } }
      const logs = []
      const args = { admin, userId: 'synthetic', requestId: 'request-'+cases.findIndex(item => item[0] === message), plan: 'free',
        body: request(message, { tasks: [{id:'task-agustina',label:'Comprar regalo Agustina',date:'2026-09-10',time:'16:00'}], ...extra }),
        track: async row => { logs.push(row); return {ok:true} }, callProviders: { openai: async input => {
          calls++; assert.equal(input.message, message)
          if (extra.pendingReview) assert.match(input.systemPrompt, /proposal-1/)
          return fixtureResponse(plan)
        } } }
      const out = await executeNovaRequest(args)
      assert.equal(out.httpStatus, 200, message)
      assert.equal(out.body.validation.ok, true, message+': '+JSON.stringify(out.body.validation))
      assert.equal(calls, 1, message)
      assert.equal(logs[0].metadata.provider_response_id, 'resp_SIMULATED_ONLY')
      assert.equal(out.body.processing.provider.model, 'gpt-5.6-luna')
      assert.deepEqual(await executeNovaRequest(args), out)
      assert.equal(calls, 1)
    }
  } finally {
    savedKey === undefined ? delete process.env.OPENAI_API_KEY : process.env.OPENAI_API_KEY = savedKey
    savedPaid === undefined ? delete process.env.AI_PAID_CALLS_ENABLED : process.env.AI_PAID_CALLS_ENABLED = savedPaid
  }
})

function pending() {
  const task = { id:'task-agustina', label:'Comprar regalo Agustina', date:'2026-09-10', time:'17:00' }
  const prepared = prepareAssistantResponse({mode:'proposal', proposed_actions:[{type:'delete_task',id:task.id}]}, {tasks:[task]}, {requestId:'original-request'})
  const row = actionToSuggestion(prepared.actions[0], {tasks:[task],batchId:review.id})
  row.payload.proposalContext = {id:review.id,originalRequest:review.originalRequest}
  return {task,suggestions:prepareProposalBatch([], [row]).next}
}
test('web approval executes original IDs once; changed snapshots reject the entire batch', () => {
  let {task,suggestions} = pending(), tasks = [task], deletions = 0
  const expected = pendingReviewContext(suggestions), decision = {id:review.id,decision:'confirm'}
  const args = () => ({suggestions, handlers:{tasks,onDeleteTask(id){deletions++;tasks=tasks.filter(item=>item.id!==id);return true}},
    approve(id){suggestions=suggestions.map(item=>item.id===id?{...item,status:'approved'}:item);return true}})
  const stale = {...args(),handlers:{...args().handlers,tasks:[{...task,time:'18:00'}]}}
  assert.equal(resolveProposalDecision(decision,expected,stale).ok,false);assert.equal(deletions,0)
  assert.equal(resolveProposalDecision(decision,expected,args()).ok,true);assert.equal(tasks.length,0)
  assert.equal(resolveProposalDecision(decision,expected,args()).ok,false);assert.equal(deletions,1)
})
