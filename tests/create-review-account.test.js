import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { REVIEW_EMAIL, sampleData, provisionReviewAccount, runReviewSetup } from '../scripts/create-review-account.mjs'

const id = '64976e66-9d50-45cf-ba9f-1b2ee4634daf'
const now = new Date('2026-12-19T14:00:00Z')
const options = { password: 'synthetic-test-only', now }

function fakeAdmin() {
  const state = { user: null, events: [], failedTable: null,
    tables: { user_plans: [], focus_events: [], focus_tasks: [] } }
  const auth = {
    async createUser({ email, app_metadata }) {
      state.events.push('create')
      if (state.user) return { error: { message: 'duplicate' } }
      state.user = { id, email, app_metadata }
      return { data: { user: state.user } }
    },
    async getUserById(askedId) {
      assert.equal(askedId, id)
      return { data: { user: state.user } }
    },
  }
  const admin = {
    auth: { admin: auth },
    from(name) {
      const rows = state.tables[name]
      assert.ok(rows)
      return {
        select(columns) {
          return {
            limit(count) {
              assert.equal(count, 0)
              state.events.push('check-' + name)
              if (state.missing === name) return { error: {} }
              const file = name === 'user_plans' ? '015_user_plans' : '018_focus_native_v1'
              const sql = readFileSync(new URL('../supabase/migrations/' + file + '.sql', import.meta.url), 'utf8')
              const definition = sql.split('CREATE TABLE IF NOT EXISTS public.' + name + ' (')[1].split('\n);')[0]
              for (const column of columns.split(',')) assert.match(definition, new RegExp('^\\s*' + column + '\\s', 'm'))
              return { data: [] }
            },
            eq(key, owner) {
              assert.equal(key, 'user_id')
              assert.equal(owner, id)
              return { limit: count => ({ data: rows.filter(row => row.user_id === owner).slice(0, count) }) }
            },
          }
        },
        insert(batch) {
          state.events.push('insert-' + name)
          if (state.failedTable === name) return { error: {} }
          assert.ok(batch.every(row => row.user_id === id))
          rows.push(...batch)
          return { error: null }
        },
      }
    },
  }
  return { admin, state }
}

test('App Review usa simulación local por defecto', async () => {
  const output = []
  await runReviewSetup([], line => output.push(line))
  assert.match(output[0], /Simulación local sin cambios/)
  await assert.rejects(runReviewSetup(['--apply', '--resume']), /Usa/)
})

test('App Review comprueba el esquema antes de crear y respeta el plan temporal', async () => {
  const { admin, state } = fakeAdmin()
  state.missing = 'focus_tasks'
  await assert.rejects(provisionReviewAccount(admin, options), /esquema/)
  assert.equal(state.user, null)
  state.missing = null
  assert.deepEqual(await provisionReviewAccount(admin, options), { user_plans: 1, focus_events: 6, focus_tasks: 5 })
  const { user_plans: [plan], focus_events: events, focus_tasks: tasks } = state.tables
  assert.equal(state.user.email, REVIEW_EMAIL)
  assert.equal(plan.plan, 'early_access')
  assert.equal(Date.parse(plan.expires_at), now.getTime() + 120 * 86400000)
  assert.ok(events.every(row => row.source === 'local' && row.start_time && row.title))
  assert.equal(events[0].start_time, '2026-12-19T12:00:00.000Z')
  assert.ok(tasks.every(row => ['alta', 'media', 'baja'].includes(row.priority)))
  assert.ok(tasks.every(row => ['hoy', 'semana', 'algun_dia'].includes(row.category)))
})

test('App Review rechaza una cuenta existente, aunque su usuario haya copiado la marca', async () => {
  const { admin, state } = fakeAdmin()
  state.user = { id, email: REVIEW_EMAIL, user_metadata: { focus_purpose: 'focus-app-review-v1' } }
  await assert.rejects(provisionReviewAccount(admin, options), /ya existe/)
  await assert.rejects(provisionReviewAccount(admin, { resumeId: id }), /no coincide/)
  await assert.rejects(provisionReviewAccount(admin, { resumeId: '' }), /UUID/)
  assert.equal(state.events.some(item => item.startsWith('insert-')), false)
})

test('App Review se recupera de un lote fallido sin duplicar ni sustituir datos existentes', async () => {
  const { admin, state } = fakeAdmin()
  state.failedTable = 'focus_tasks'
  await assert.rejects(provisionReviewAccount(admin, options), /focus_tasks/)
  state.failedTable = null
  state.tables.focus_events[0].title = 'Editado por el revisor'
  const resume = { resumeId: id, now }
  assert.deepEqual(await provisionReviewAccount(admin, resume), { user_plans: 0, focus_events: 0, focus_tasks: 5 })
  assert.deepEqual(await provisionReviewAccount(admin, resume), { user_plans: 0, focus_events: 0, focus_tasks: 0 })
  assert.equal(state.tables.focus_events[0].title, 'Editado por el revisor')
  assert.equal(state.events.filter(item => item === 'create').length, 1)
  state.tables.user_plans[0].plan = 'pro'
  await assert.rejects(provisionReviewAccount(admin, resume), /plan existente/)
  assert.equal(state.tables.user_plans[0].plan, 'pro')
})

test('App Review detiene la carga si no se puede asignar el plan', async () => {
  const { admin, state } = fakeAdmin()
  state.failedTable = 'user_plans'
  await assert.rejects(provisionReviewAccount(admin, options), /user_plans/)
  assert.equal(state.tables.focus_events.length, 0)
  assert.equal(state.tables.focus_tasks.length, 0)
})

test('App Review suma días civiles en Santiago al cambiar el horario de verano', () => {
  const { tasks } = sampleData(id, new Date('2026-04-04T03:30:00Z'))
  assert.equal(tasks[2].due_date, '2026-04-04')
  assert.equal(tasks[1].due_date, '2026-04-05')
})

test('App Review rechaza contraseñas incompatibles antes de crear la cuenta', async () => {
  const { admin, state } = fakeAdmin()
  for (const password of ['corta', 'a'.repeat(129)]) {
    await assert.rejects(provisionReviewAccount(admin, { password }), /12 y 128/)
    assert.equal(state.user, null)
    assert.deepEqual(state.events, [])
  }
})
