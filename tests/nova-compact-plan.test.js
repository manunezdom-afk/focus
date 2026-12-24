// El modelo escribe un plan corto; Focus repone lo que falta antes de validar.
import test from 'node:test'
import assert from 'node:assert/strict'
import { NOVA_WIRE_SCHEMA, NOVA_PLAN_SCHEMA, NOVA_ACTION_TYPES, expandNovaPlan, isNovaWirePlan, validateNovaPlan } from '../api/_lib/novaContract.js'
import { buildDateContext } from '../api/_lib/dateContext.js'

const plan = (actions, extra = {}) => ({ mode: 'chat_with_action', actions, needsClarification: false, clarificationQuestion: null, userConfirmationText: '', ...extra })
const event = { type: 'create_event', sourceText: 'dentista a las 5 de la tarde', title: 'Dentista', subtitle: null, place: null, dateISO: '2026-12-21', time: '17:00',
  durationMinutes: 0, category: 'salud', reminderOffsetMinutes: null, alert: null, confidence: 'high' }

test('un plan corto se expande al contrato completo y se valida igual', () => {
  const full = expandNovaPlan(plan([event]))
  assert.equal(isNovaWirePlan(full), true)
  const out = validateNovaPlan({ payload: full, userMessage: 'hoy dentista a las 5 de la tarde', dateContext: buildDateContext(Date.parse('2026-12-21T15:00:00Z'), 'America/Santiago') })
  assert.equal(out.actions[0].event.title, 'Dentista', JSON.stringify(out.validation))
})
test('expandir no arregla ni inventa: un plan mal formado se rechaza', () => {
  const { time, ...withoutTime } = event
  for (const bad of [plan([withoutTime]), plan([{ ...event, extra: 1 }]), plan([{ ...event, type: 'delete_event' }]), plan([{ type: 'delete_event', sourceText: 'x', confidence: 'high' }]), { actions: [event] }, null, 'x']) {
    assert.equal(expandNovaPlan(bad), bad)
    assert.equal(isNovaWirePlan(expandNovaPlan(bad)), false)
  }
})
test('cada tipo ejecutable tiene un solo formato corto, y es menor que el completo', () => {
  const variants = NOVA_WIRE_SCHEMA.schema.properties.actions.items.anyOf
  const types = variants.flatMap(item => item.properties.type.enum)
  assert.deepEqual([...types].sort(), NOVA_ACTION_TYPES.filter(type => !['chat_only', 'clarify'].includes(type)).sort())
  const full = NOVA_PLAN_SCHEMA.schema.properties.actions.items.required.length
  for (const item of variants) { assert.equal(item.additionalProperties, false); assert.ok(item.required.length <= full - 6) }
})
