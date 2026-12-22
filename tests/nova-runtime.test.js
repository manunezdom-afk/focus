import test from 'node:test'
import assert from 'node:assert/strict'
import { executeNovaRequest, selectNovaRoutes } from '../api/_lib/novaRuntime.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { wirePlan, wireAction } from './helpers/novaFixtures.js'
import { splitNovaSystemPrompt, NOVA_CONTEXT_MARKER } from '../api/_lib/novaPrompt.js'
const body = message => sanitizeNovaRequest({ message, clientNow: Date.parse('2026-09-08T14:00Z'), clientTimezone: 'America/Santiago' }).body
function database({ admission = 'admitted', consume = 'ok', finish = 'completed', begin = 'started', settle = 'settled' } = {}) {
  const calls = []; let stored
  return { calls, async rpc(name, args) {
    calls.push({ name, args })
    if (name === 'focus_ai_admit') return { data: { status: admission, lease_id: 'lease-server', budget_level: 'normal', response: stored } }
    if (name === 'focus_ai_begin_attempt') return { data: { status: begin, budget_level: 'normal' } }
    if (name === 'focus_ai_settle_attempt') return { data: { status: settle } }
    if (name === 'focus_ai_consume') return { data: { status: consume } }
    if (name === 'focus_ai_finish') { stored = args.p_response; return { data: { status: finish } } }
    throw new Error('unexpected RPC')
  } }
}
function environment(overrides = {}) {
  const keys = ['NOVA_PROVIDER', 'ANTHROPIC_API_KEY', 'OPENAI_API_KEY', 'DEEPSEEK_API_KEY', 'AI_ENABLE_PREMIUM_FALLBACK', 'AI_ENABLE_PROVIDER_FALLBACK', 'ANTHROPIC_NOVA_MODEL', 'OPENAI_NOVA_MODEL', 'AI_MAX_COST_PER_REQUEST_USD', 'AI_NOVA_MAX_TIER']
  const saved = Object.fromEntries(keys.map(key => [key, process.env[key]]))
  keys.forEach(key => delete process.env[key]); Object.assign(process.env, { OPENAI_API_KEY: 'offline-test', ...overrides })
  return () => keys.forEach(key => saved[key] === undefined ? delete process.env[key] : process.env[key] = saved[key])
}
const response = plan => ({ status: 'completed', output_text: JSON.stringify(plan), usage: { input_tokens: 1000, output_tokens: 200, input_tokens_details: { cached_tokens: 0, cache_write_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } } })

test('redundant clarification repairs on Luna with the same request, bounded attempts and a durable action', async () => {
  const restore = environment(), admin = database(), seen = [], logs = []
  const message = 'Te tengo que ir a jugar al fútbol a las nueve P.M.'
  const question = '¿Te refieres a que tienes que ir a jugar fútbol hoy a las 21:00?'
  try {
    const out = await executeNovaRequest({ admin, userId: 'synthetic-user', requestId: 'capture-repair', body: body(message), plan: 'free',
      track: async entry => { logs.push(entry); return { ok: true } }, callProviders: { openai: async args => {
        seen.push(args)
        return response(seen.length === 1 ? wirePlan([], { mode: 'clarification', needsClarification: true,
          clarificationQuestion: question, userConfirmationText: question }) : wirePlan([wireAction({ type: 'create_event',
          title: 'Fútbol', sourceText: message, dateISO: '2026-09-08', time: '21:00' })]))
      } } })
    assert.deepEqual(seen.map(call => call.model), ['gpt-5.6-luna', 'gpt-5.6-luna'])
    assert.ok(seen.every(call => call.reqId === 'capture-repair'))
    assert.match(seen[1].systemPrompt, /REVISIÓN:/)
    assert.equal(out.body.actions.length, 1)
    assert.equal(out.body.mode, 'chat_with_action')
    assert.equal(out.body.actions[0].actionId, 'capture-repair:0')
    assert.deepEqual(admin.calls.at(-1).args.p_response, out)
    assert.equal(logs[0].error_type, 'invalid_plan')
    assert.equal(logs[1].metadata.routing_reason, 'clarification_repair')
    assert.ok(admin.calls.at(-1).args.p_actual_usd <= admin.calls[0].args.p_reserve_usd)
  } finally { restore() }
})

test('a repeated empty clarification fails without a success claim or a third provider attempt', async () => {
  const restore = environment(); let calls = 0
  const message = 'Hoy tengo fútbol a las nueve P.M.'
  try {
    const out = await invoke({ message, provider: async () => { calls++; return response(wirePlan([], {
      mode: 'clarification', needsClarification: true, clarificationQuestion: '¿Confirmas fútbol hoy a las 21:00?',
      userConfirmationText: '¿Confirmas fútbol hoy a las 21:00?' })) } })
    assert.equal(calls, 2)
    assert.equal(out.body.actions.length, 0)
    assert.equal(out.body.execution_pending, false)
    assert.doesNotMatch(out.body.reply, /Listo|Agendado/)
  } finally { restore() }
})

test('pending refinement reaches the provider as unsaved context and returns only a durably finished replacement', async () => {
  const restore = environment(); const admin = database(); let calls = 0
  const message = 'No quiero estudiar después de las 8 PM'
  const originalRequest = 'Organiza la tarde de mañana con una hora de estudiar economía'
  const pendingProposal = { id: 'draft-calendar-1', originalRequest, actions: [
    { type: 'add_event', event: { title: 'Estudiar economía', date: '2026-09-09', time: '8:00 PM', endTime: '9:00 PM' }, reviewedTask: { label: 'unrelated private snapshot' } },
  ] }
  const requestBody = sanitizeNovaRequest({ message, pendingProposal,
    history: [{ role: 'user', content: originalRequest }, { role: 'assistant', content: 'Preparé una propuesta pendiente.' }],
    clientNow: Date.parse('2026-09-08T14:00Z'), clientTimezone: 'America/Santiago' }).body
  try {
    const out = await executeNovaRequest({ admin, userId: 'user', requestId: 'refinement-request', body: requestBody, plan: 'free',
      track: async () => ({ ok: true }), callProviders: { openai: async args => {
        calls++; assert.equal(args.message, message)
        assert.deepEqual(args.history, requestBody.history)
        const { instructions, context } = splitNovaSystemPrompt(args.systemPrompt)
        assert.match(instructions, /pendingProposal contiene bloques NO guardados/)
        const data = JSON.parse(context.slice(NOVA_CONTEXT_MARKER.length))
        assert.deepEqual(data.events, [])
        assert.equal(data.pendingProposal.status, 'not_saved')
        assert.equal(data.pendingProposal.originalRequest, originalRequest)
        assert.equal(data.pendingProposal.actions[0].event.endTime, '9:00 PM')
        assert.doesNotMatch(context, /unrelated private snapshot/)
        return response(wirePlan([wireAction({ type: 'create_event', title: 'Estudiar economía', dateISO: '2026-09-09',
          time: '18:00', durationMinutes: 60, sourceText: message })], { mode: 'proposal' }))
      } } })
    assert.equal(calls, 1); assert.equal(out.httpStatus, 200)
    assert.deepEqual(out.body.actions, [])
    assert.equal(out.body.replacesProposalId, pendingProposal.id)
    assert.equal(out.body.proposed_actions[0].event.endTime, '7:00 PM')
    assert.deepEqual(admin.calls.at(-1).args.p_response, out)
    assert.equal(admin.calls.at(-1).name, 'focus_ai_finish')
  } finally { restore() }
})

test('blocked smart quota or uncertain finish cannot close an existing pending proposal', async () => {
  const restore = environment()
  const message = 'Ajusta la propuesta: no quiero terminar después de las 20'
  const requestBody = sanitizeNovaRequest({ message, clientNow: Date.parse('2026-09-08T14:00Z'), clientTimezone: 'America/Santiago',
    pendingProposal: { id: 'draft-calendar-2', originalRequest: 'Organiza mañana con una hora de Gym', actions: [
      { type: 'add_event', event: { title: 'Gym', date: '2026-09-09', time: '18:00', endTime: '19:00' } },
    ] } }).body
  try {
    for (const options of [{ consume: 'quota' }, { finish: 'unavailable' }]) {
      const out = await executeNovaRequest({ admin: database(options), userId: 'user', requestId: 'pending-denied', body: requestBody, plan: 'free',
        track: async () => ({ ok: true }), callProviders: { openai: async () => response(wirePlan([
          wireAction({ type: 'create_event', title: 'Gym', dateISO: '2026-09-09', time: '17:00', durationMinutes: 60, sourceText: message }),
        ], { mode: 'proposal' })) } })
      assert.equal(out.body.replacesProposalId, undefined)
      assert.equal(out.body.actions.length, 0); assert.equal(out.body.proposed_actions.length, 0)
    }
  } finally { restore() }
})
async function invoke({ admin = database(), provider, message = 'comprar pan', track = async () => ({ ok: true }) } = {}) {
  return executeNovaRequest({ admin, userId: 'user', requestId: 'request', body: body(message), plan: 'free',
    callProviders: { openai: provider || (async () => response(wirePlan([wireAction()]))) }, track })
}
for (const status of ['unavailable', 'quota', 'rate', 'concurrency', 'conflict', 'in_progress', 'budget']) {
  test(`admission ${status} never calls a paid provider`, async () => {
    const restore = environment(); let called = 0
    try { const out = await invoke({ admin: database({ admission: status }), provider: async () => { called++ } }); assert.ok(out.httpStatus >= 400); assert.equal(called, 0) } finally { restore() }
  })
}
test('one successful plan consumes smart quota, logs lease and persists replay before return', async () => {
  const restore = environment(); const admin = database(); const logs = []
  try {
    const out = await invoke({ admin, track: async event => { logs.push(event); return { ok: true } } })
    assert.equal(out.httpStatus, 200); assert.equal(out.body.actions[0].task.label, 'Comprar pan')
    assert.deepEqual(admin.calls.map(call => call.name), ['focus_ai_admit','focus_ai_begin_attempt','focus_ai_settle_attempt','focus_ai_consume','focus_ai_finish'])
    assert.equal(logs[0].metadata.admission_lease_id, 'lease-server'); assert.equal(logs[0].metadata.request_id, 'request')
    assert.equal(admin.calls.at(-1).args.p_response.body.actions[0].actionId, 'request:0')
    assert.ok(admin.calls.at(-1).args.p_actual_usd < admin.calls[0].args.p_reserve_usd)
  } finally { restore() }
})
test('unknown usage in two failed attempts retains both monetary reservations and logs every attempt', async () => {
  const restore = environment(); const admin = database(); const logs = []; let calls = 0
  try {
    const out = await invoke({ admin, provider: async () => { calls++; throw new Error('private provider body') }, track: async e => { logs.push(e); return { ok: true } } })
    assert.equal(out.httpStatus, 503); assert.equal(calls, 2); assert.equal(logs.length, 2)
    assert.equal(admin.calls.at(-1).args.p_actual_usd, admin.calls[0].args.p_reserve_usd)
    assert.doesNotMatch(JSON.stringify(logs), /private provider body/)
  } finally { restore() }
})
test('authentication failures never cause retries or cross-provider escalation', async () => {
  const restore = environment({ AI_ENABLE_PROVIDER_FALLBACK: 'true', OPENAI_API_KEY: 'offline-test' }); let calls = 0
  try { await invoke({ provider: async () => { calls++; throw Object.assign(new Error('secret'), { status: 401 }) } }); assert.equal(calls, 1) } finally { restore() }
})
test('a plan the person did not clearly ask for is thought over once and never saved on its own', async () => {
  const restore = environment(); let calls = 0; const logs = []
  try {
    const out = await invoke({ message: 'estoy cansado', provider: async () => { calls++; return response(wirePlan([wireAction({ title: 'Estoy cansado', sourceText: 'estoy cansado' })])) }, track: async event => { logs.push(event); return { ok: true } } })
    assert.equal(calls, 2); assert.equal(out.body.actions.length, 0); assert.equal(out.body.mode, 'proposal'); assert.equal(logs[0].success, false)
  } finally { restore() }
})
test('database failure to persist replay returns no actions', async () => {
  const restore = environment()
  try { const out = await invoke({ admin: database({ finish: 'unavailable' }) }); assert.equal(out.httpStatus, 503); assert.equal(out.body.actions.length, 0) } finally { restore() }
})
test('missing attempt ledger confirmation keeps conservative reservation and returns no actions', async () => {
  const restore = environment(); const admin = database()
  try { const out = await invoke({ admin, track: async () => ({ ok: false }) }); assert.equal(out.httpStatus, 503); assert.equal(admin.calls.at(-1).args.p_actual_usd, admin.calls[0].args.p_reserve_usd) } finally { restore() }
})
test('legacy provider/model overrides cannot activate a second provider or Astra', () => {
  const restore = environment({ NOVA_PROVIDER: 'anthropic', OPENAI_NOVA_MODEL: 'gpt-6-astra', AI_ENABLE_PREMIUM_FALLBACK: 'true' })
  try { assert.deepEqual(selectNovaRoutes({message:'comprar pan'}).map(route=>route.model), ['gpt-5.6-luna','gpt-5.6-luna']) } finally { restore() }
})
test('missing OpenAI key never admits a request or calls any provider', async () => {
  const restore = environment({ OPENAI_API_KEY: '', ANTHROPIC_API_KEY: 'offline-test' }); let called = false
  try { const out = await invoke({ provider: async () => { called = true } }); assert.equal(out.httpStatus, 503); assert.equal(called, false) } finally { restore() }
})
test('atomic smart quota denial strips both executable actions and proposals', async () => {
  const restore = environment()
  try { const out = await invoke({ admin: database({ consume: 'quota' }) }); assert.equal(out.body.smart_actions_blocked, true); assert.deepEqual(out.body.actions, []); assert.deepEqual(out.body.proposed_actions, []) } finally { restore() }
})

test('only durably finalized terminal failures let explicit retry use a new UUID', async () => {
  const restore = environment()
  try {
    const provider = async () => { throw Object.assign(new Error('offline'), { status: 401 }) }
    const finished = await invoke({ provider })
    assert.equal(finished.body.request_completed, true); assert.equal(finished.body.request_retryable, true)
    const uncertain = await invoke({ provider, admin: database({ finish: 'unavailable' }) })
    assert.equal(uncertain.body.request_completed, undefined)
    const notAdmitted = await invoke({ provider, admin: database({ admission: 'unavailable' }) })
    assert.equal(notAdmitted.body.request_completed, undefined)
  } finally { restore() }
})

test('a tight cap drops recovery and keeps an affordable primary', async () => {
  const restore = environment({ AI_ENABLE_PREMIUM_FALLBACK: 'true', AI_MAX_COST_PER_REQUEST_USD: '0.005' })
  const models = [], admin = database()
  try {
    const out = await invoke({ admin, provider: async ({ model }) => { models.push(model); return response(wirePlan([wireAction()])) } })
    assert.equal(out.httpStatus, 200); assert.equal(models.length, 1); assert.equal(models[0], 'gpt-5.6-luna')
    assert.ok(admin.calls[0].args.p_reserve_usd <= .005)
  } finally { restore() }
})
test('a denied fallback reservation gets one smaller admission with the same identity and one paid primary', async () => {
  const restore = environment(); const admin = database(); const original = admin.rpc.bind(admin); const models = []
  let admissions = 0
  admin.rpc = async (name, args) => {
    const result = await original(name, args)
    if (name === 'focus_ai_admit' && ++admissions === 1) result.data = { status: 'budget' }
    return result
  }
  try {
    const out = await invoke({ admin, provider: async ({model}) => { models.push(model); return response(wirePlan([wireAction()])) } })
    const admitted = admin.calls.filter(call => call.name === 'focus_ai_admit')
    assert.equal(out.httpStatus, 200); assert.deepEqual(models, ['gpt-5.6-luna']); assert.equal(admitted.length, 2)
    for (const field of ['p_request_id', 'p_user_id', 'p_fingerprint', 'p_action_type']) assert.equal(admitted[0].args[field], admitted[1].args[field])
    assert.ok(admitted[1].args.p_reserve_usd < admitted[0].args.p_reserve_usd)
    assert.equal(admin.calls.filter(call => call.name === 'focus_ai_begin_attempt').length, 1)
    assert.equal(admin.calls.filter(call => call.name === 'focus_ai_consume').length, 1)
  } finally { restore() }
})
test('a denied planning reservation may admit Luna once, while a second budget denial never pays', async () => {
  const restore = environment(); const admin = database(); const original = admin.rpc.bind(admin); const models = []
  let admissions = 0
  admin.rpc = async (name, args) => {
    const result = await original(name, args)
    if (name === 'focus_ai_admit' && ++admissions === 1) result.data = { status: 'budget' }
    return result
  }
  try {
    const out = await invoke({ admin, message: 'organízame la semana con Focus y mínimo tres horas de estudio', provider: async ({model}) => { models.push(model); return response(wirePlan()) } })
    assert.equal(out.httpStatus, 200); assert.deepEqual(models, ['gpt-5.6-luna']); assert.equal(admissions, 2)
    const blocked = database({ admission: 'budget' }); let paid = 0
    const denied = await invoke({ admin: blocked, provider: async () => { paid++ } })
    assert.equal(denied.httpStatus, 429); assert.equal(paid, 0)
    assert.deepEqual(blocked.calls.map(call => call.name), ['focus_ai_admit', 'focus_ai_admit'])
    const uncertain = database({ admission: 'unavailable' })
    await invoke({ admin: uncertain })
    assert.equal(uncertain.calls.length, 1)
  } finally { restore() }
})
test('near the budget limit even complex planning stays on Luna', async () => {
  const restore = environment(); const models = []; const admin = database(); const original = admin.rpc.bind(admin)
  admin.rpc = async (name,args) => { const result=await original(name,args); if(name==='focus_ai_admit')result.data.budget_level='economy'; return result }
  try {
    const out=await invoke({admin,message:'organízame toda la semana considerando gym, universidad, Focus y sueño; no quiero salir antes de las 9',provider:async({model})=>{models.push(model);return response(wirePlan())}})
    assert.equal(out.httpStatus,200); assert.deepEqual(models,['gpt-5.6-luna'])
  } finally { restore() }
})
test('terminal replay returns the persisted body without a new provider or quota call', async () => {
  const restore = environment(); let paid = 0
  const cached = { httpStatus: 503, body: { requestId: 'request', request_completed: true, request_retryable: true, actions: [] } }
  const admin = { async rpc(name) { assert.equal(name, 'focus_ai_admit'); return { data: { status: 'replay', response: cached } } } }
  try { const out = await invoke({ admin, provider: async () => { paid++ } }); assert.deepEqual(out,cached); assert.equal(paid,0) } finally { restore() }
})
test('malformed usage retains a complete reservation rather than treating missing tokens as free', async () => {
  const restore = environment(); const admin = database(); const logs = []
  try {
    const out = await invoke({ admin, provider: async () => ({ ...response(wirePlan()), usage: { input_tokens: 'unknown', output_tokens: 200 } }),
      track: async event => { logs.push(event); return { ok: true } } })
    assert.equal(out.httpStatus, 200); assert.equal(logs[0].usage.source, 'unavailable'); assert.ok(logs[0].cost_override_usd > 0)
  } finally { restore() }
})

test('operations kill switch prevents both admission and provider calls', async () => {
  const restore = environment(); const saved = process.env.AI_PAID_CALLS_ENABLED
  const admin = database(); let calls = 0
  try {
    for (const flag of ['false', 'not-a-valid-boolean']) {
      process.env.AI_PAID_CALLS_ENABLED = flag
      const out = await invoke({admin,provider:async()=>{calls++}})
      assert.equal(out.httpStatus,503)
    }
    assert.equal(admin.calls.length,0); assert.equal(calls,0)
  } finally { if(saved===undefined)delete process.env.AI_PAID_CALLS_ENABLED;else process.env.AI_PAID_CALLS_ENABLED=saved;restore() }
})

test('explicit zero and invalid monetary budgets never fall back to a spendable default', async () => {
  const restore = environment(); const keys=['AI_DAILY_BUDGET_USD','AI_MONTHLY_BUDGET_USD','AI_USER_DAILY_BUDGET_USD','AI_USER_MONTHLY_BUDGET_USD']
  const saved=Object.fromEntries(keys.map(key=>[key,process.env[key]]));let paid=0
  try {
    for(const key of keys) {
      for(const value of ['0','-1','not-a-number']) {
        process.env[key]=value
        const admin=database();const out=await invoke({admin,provider:async()=>{paid++}})
        assert.ok(out.httpStatus>=400);assert.equal(admin.calls.length,0)
      }
      delete process.env[key]
    }
    assert.equal(paid,0)
  } finally { for(const key of keys)if(saved[key]===undefined)delete process.env[key];else process.env[key]=saved[key];restore() }
})

test('attempt authorization and settlement are mandatory before any executable reply',async()=>{
 const restore=environment()
 try {
  for(const begin of ['already_started','unavailable','model_budget']) {
   let paid=0;const out=await invoke({admin:database({begin}),provider:async()=>{paid++;return response(wirePlan())}})
   assert.equal(paid,0);assert.ok(out.httpStatus>=400)
  }
  const out=await invoke({admin:database({settle:'unavailable'})})
  assert.equal(out.httpStatus,503);assert.deepEqual(out.body.actions,[])
 }finally{restore()}
})
test('Luna schema failure can recover once with Luna; every attempt is separately reserved and settled',async()=>{
 const restore=environment(),admin=database(),models=[],logs=[]
 try {
  const out=await invoke({admin,provider:async({model})=>{models.push(model);return response(models.length===1?{}:wirePlan([wireAction()]))},track:async e=>{logs.push(e);return{ok:true}}})
  assert.equal(out.httpStatus,200);assert.deepEqual(models,['gpt-5.6-luna','gpt-5.6-luna'])
  assert.equal(admin.calls.filter(c=>c.name==='focus_ai_begin_attempt').length,2)
  assert.equal(admin.calls.filter(c=>c.name==='focus_ai_settle_attempt').length,2)
  assert.equal(logs[1].metadata.escalated,false);assert.equal(logs[1].metadata.escalation_reason,'invalid_plan')
  assert.equal(admin.calls[0].args.p_policy.model_attempts_required,true)
 }finally{restore()}
})
test('planning retries stay on Luna, skip premium counters and stay inside the original budget',async()=>{
 const restore=environment({AI_NOVA_MAX_TIER:'sol',AI_ENABLE_PREMIUM_FALLBACK:'true'})
 try {
  for(const economy of [false,true]){
   const admin=database(),original=admin.rpc.bind(admin),models=[]
   admin.rpc=async(name,args)=>{
    const result=await original(name,args)
    if(name==='focus_ai_admit' && economy) result.data.budget_level='economy'
    return result
   }
   const out=await invoke({admin,message:'organízame el día con gym y mínimo tres horas de estudio',provider:async({model})=>{
    models.push(model)
    if(models.length===1)throw new Error('offline')
    return response(wirePlan())
   }})
   assert.equal(out.httpStatus,economy?503:200)
   assert.deepEqual(models,Array(economy?1:2).fill('gpt-5.6-luna'))
   assert.equal(admin.calls.some(c=>c.name==='focus_ai_consume'&&c.args.p_action_type==='nova_premium_message'),false)
   const attempts=admin.calls.filter(c=>c.name==='focus_ai_begin_attempt')
   assert.ok(attempts.every(c=>c.args.p_tier==='luna'&&c.args.p_model==='gpt-5.6-luna'))
   assert.ok(attempts.reduce((n,c)=>n+c.args.p_reserve_usd,0)<=.01)
  }
 }finally{restore()}
})
test('cache savings and reasoning metrics are measured; missing cache usage keeps full reservation',async()=>{
 const restore=environment(),logs=[]
 try {
  await invoke({provider:async()=>({...response(wirePlan()),usage:{input_tokens:1000,output_tokens:200,input_tokens_details:{cached_tokens:500,cache_write_tokens:100},output_tokens_details:{reasoning_tokens:80}}}),track:async e=>{logs.push(e);return{ok:true}}})
  const m=logs[0].metadata
  assert.equal(m.reasoning_effort,'none');assert.equal(m.output_reasoning_tokens,80)
  assert.equal(m.cache_hit,true);assert.ok(Math.abs(m.cache_read_savings_usd-.00009)<1e-12)
  assert.ok(Math.abs(m.cache_write_premium_usd-.000005)<1e-12)
  assert.ok(Math.abs(m.cache_savings_usd-.000085)<1e-12)
  logs.length=0
  await invoke({provider:async()=>({...response(wirePlan()),usage:{input_tokens:1000,output_tokens:200}}),track:async e=>{logs.push(e);return{ok:true}}})
  assert.equal(logs[0].metadata.cost_basis,'reservation');assert.equal(logs[0].metadata.cache_hit,undefined)
 }finally{restore()}
})

test('DOMException timeout code 23 is named timeout and retains its unknown paid reservation',async()=>{
 const restore=environment(),logs=[];let attempts=0
 try {
  await invoke({provider:async()=>{if(++attempts===1)throw new DOMException('Synthetic timeout','TimeoutError');return response(wirePlan())},track:async e=>{logs.push(e);return{ok:true}}})
  assert.equal(logs[0].error_type,'timeout');assert.equal(logs[0].metadata.cost_basis,'reservation');assert.ok(logs[0].cost_override_usd>0)
  assert.equal(logs[1].metadata.escalation_reason,'timeout')
 }finally{restore()}
})

test('al llegar al tope diario no se llama al modelo y la app recibe cuántos eran y cuándo vuelven', async () => {
  const restore = environment(); let called = false
  const admin = { async rpc(name) {
    assert.equal(name, 'focus_ai_admit')
    return { data: { status: 'quota', period: 'daily', used: 30, limit: 30 } }
  } }
  try {
    const out = await invoke({ admin, provider: async () => { called = true } })
    assert.equal(called, false); assert.equal(out.httpStatus, 429); assert.equal(out.body.error, 'quota_exceeded')
    assert.deepEqual([out.body.action_type, out.body.period, out.body.used, out.body.limit], ['nova_message', 'daily', 30, 30])
    assert.ok(Date.parse(out.body.reset_at) > Date.now()); assert.match(out.body.message, /^Usaste tus 30 mensajes de hoy/)
  } finally { restore() }
})
