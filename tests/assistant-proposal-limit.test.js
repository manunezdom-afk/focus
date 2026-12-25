import test from 'node:test'
import assert from 'node:assert/strict'
import { prepareAssistantResponse } from '../src/utils/assistantContract.js'
import { PROPOSAL_CONTEXT_LIMIT } from '../src/utils/pendingProposal.js'

const requestId = 'next-request'
const id = 'original-batch'
const action = { type: 'add_event', event: { title: 'Estudiar', date: '2027-09-10', time: '18:00' } }
const replacement = { mode: 'proposal', requestId, confidence: 1, replacesProposalId: id, proposed_actions: [action] }

function context(originalRequest) {
  return {
    pendingProposal: { id, originalRequest, actions: [action] },
    pendingReview: { id, originalRequest, actionLabels: ['Estudiar'] },
  }
}

test('an oversized replacement returns a specific error and leaves the reviewed batch intact', () => {
  const sent = context('Organiza la tarde ' + '😀'.repeat(7985))
  const before = structuredClone(sent)
  const message = 'No quiero estudiar después de las 20'
  const result = prepareAssistantResponse(replacement, sent, { requestId, message })
  assert.equal(result.ok, false)
  assert.equal(result.message, PROPOSAL_CONTEXT_LIMIT)
  assert.deepEqual(result.receipts, [])
  assert.deepEqual(sent, before)
  const stale = prepareAssistantResponse({ ...replacement, replacesProposalId: 'old-batch' }, sent, { requestId, message })
  assert.equal(stale.ok, false)
  assert.notEqual(stale.message, PROPOSAL_CONTEXT_LIMIT)
})

test('the 16000 UTF-16 boundary includes the separator and accepts a shorter revision', () => {
  const sent = context('a'.repeat(15998))
  const prepare = message => prepareAssistantResponse(replacement, sent, { requestId, message })
  assert.equal(prepare('😀').message, PROPOSAL_CONTEXT_LIMIT)
  assert.equal(prepare('x').kind, 'review')
})

test('a full calendar proposal still accepts model decisions, clarifications and conversation', () => {
  const sent = context('a'.repeat(16000))
  for (const [message, decision] of [['sí', 'confirm'], ['no', 'discard']]) {
    const model = { mode: 'chat_only', requestId, proposalDecision: { id, decision }, confidence: 1 }
    const result = prepareAssistantResponse(model, sent, { requestId, message })
    assert.equal(result.kind, 'proposal_decision')
    assert.deepEqual(result.decision, model.proposalDecision)
    assert.deepEqual(result.actions, [])
  }
  for (const mode of ['chat_only', 'clarification']) {
    const result = prepareAssistantResponse({ mode, requestId, reply: '¿Qué horario prefieres?' },
      sent, { requestId, message: '¿Qué opciones tengo?' })
    assert.equal(result.kind, 'chat')
    assert.deepEqual(result.actions, [])
  }
})
