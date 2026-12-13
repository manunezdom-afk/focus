// Borrado de cuenta (api/auth/delete-account.js) — App Store 5.1.1(v).
//
// Contratos que estos tests fijan (handler real + supabase-js real + fetch
// falso; no se toca la red):
//   1. deleteUser se llama con soft-delete APAGADO. `deleteUser(id, true)` es
//      SOFT delete en supabase-js: la fila de auth.users queda y los FK
//      ON DELETE CASCADE no se disparan → no se borra ningún dato.
//   2. `device_pairings` (FK ON DELETE SET NULL, migración 002) se limpia a
//      mano ANTES de deleteUser.
//   3. Si ese cleanup falla, el borrado de la cuenta sigue igual.
//
// Runner: node --test (mismo que el resto de tests/).

import assert from 'node:assert/strict'
import test from 'node:test'

import {
  installFakeBackend, json, mockRes, buildAuthedReq, FAKE_USER_ID,
} from './helpers/fake-backend.js'

const backend = installFakeBackend()
const { default: deleteAccount } = await import('../api/auth/delete-account.js')

const isDeleteUser = (c) => c.method === 'DELETE' && c.url.includes(`/auth/v1/admin/users/${FAKE_USER_ID}`)
const isPairingsCleanup = (c) => c.method === 'DELETE' && c.url.includes('/rest/v1/device_pairings')

function reset({ tables = {} } = {}) {
  backend.calls.length = 0
  backend.state.tables = tables
}

test('delete-account: hard delete (should_soft_delete=false) + 200', async () => {
  reset()
  const res = mockRes()
  await deleteAccount(buildAuthedReq({ body: { confirm: 'DELETE' } }), res)

  assert.equal(res.statusCode, 200, JSON.stringify(res.body))
  assert.deepEqual(res.body, { ok: true })

  const deletes = backend.calls.filter(isDeleteUser)
  assert.equal(deletes.length, 1, 'deleteUser debe llamarse exactamente una vez')
  // Lo que viaja a GoTrue: soft delete apagado. Con `true` el usuario solo
  // queda marcado y sus datos NO se borran.
  assert.equal(deletes[0].body?.should_soft_delete, false)
})

test('delete-account: limpia device_pairings del usuario ANTES de deleteUser', async () => {
  reset()
  const res = mockRes()
  await deleteAccount(buildAuthedReq({ body: { confirm: 'DELETE' } }), res)

  const cleanupIdx = backend.calls.findIndex(isPairingsCleanup)
  const deleteIdx = backend.calls.findIndex(isDeleteUser)
  assert.ok(cleanupIdx >= 0, 'debe borrar las filas de device_pairings')
  assert.ok(deleteIdx > cleanupIdx, 'el cleanup va antes: después user_id queda NULL')
  // Filtrado SOLO por el usuario autenticado.
  const cleanupUrl = new URL(backend.calls[cleanupIdx].url)
  assert.equal(cleanupUrl.searchParams.get('user_id'), `eq.${FAKE_USER_ID}`)
})

test('delete-account: si el cleanup devuelve error de DB, la cuenta se borra igual', async () => {
  reset({
    tables: {
      device_pairings: () => json({ message: 'relation "device_pairings" does not exist', code: '42P01' }, 404),
    },
  })
  const res = mockRes()
  await deleteAccount(buildAuthedReq({ body: { confirm: 'DELETE' } }), res)

  assert.equal(res.statusCode, 200, JSON.stringify(res.body))
  assert.equal(backend.calls.filter(isDeleteUser).length, 1)
})

test('delete-account: si el cleanup lanza (red caída), la cuenta se borra igual', async () => {
  reset({
    tables: {
      device_pairings: () => { throw new Error('ECONNRESET') },
    },
  })
  const res = mockRes()
  await deleteAccount(buildAuthedReq({ body: { confirm: 'DELETE' } }), res)

  assert.equal(res.statusCode, 200, JSON.stringify(res.body))
  assert.equal(backend.calls.filter(isDeleteUser).length, 1)
})

test('delete-account: sin confirm "DELETE" no se borra nada', async () => {
  reset()
  const res = mockRes()
  await deleteAccount(buildAuthedReq({ body: { confirm: 'delete' } }), res)

  assert.equal(res.statusCode, 400)
  assert.equal(res.body.error, 'missing_confirmation')
  assert.equal(backend.calls.filter(c => c.method === 'DELETE').length, 0)
})

test('delete-account: si deleteUser falla → 500 delete_failed (el cliente puede reintentar)', async () => {
  reset()
  backend.state.routes = [{
    match: /\/auth\/v1\/admin\/users\//,
    method: 'DELETE',
    handle: () => json({ msg: 'Database error deleting user', code: 500 }, 500),
  }]
  try {
    const res = mockRes()
    await deleteAccount(buildAuthedReq({ body: { confirm: 'DELETE' } }), res)
    assert.equal(res.statusCode, 500)
    assert.equal(res.body.error, 'delete_failed')
  } finally {
    backend.state.routes = []
  }
})
