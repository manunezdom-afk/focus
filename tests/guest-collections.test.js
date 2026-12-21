import test from 'node:test'
import assert from 'node:assert/strict'
import { createHookHarness } from './helpers/hookHarness.js'
import { cachedRows, collectionCacheKey } from '../src/utils/collectionCache.js'
import { clearPrivateUserDataLocal, clearAllUserDataLocal } from '../src/lib/privacyCleanup.js'

for (const [name, payload] of [
  ['Tasks', { label: 'Preparar informe', linkedEventId: 'meeting', parentTaskId: 'project' }],
  ['Events', { title: 'Cine', time: '7:00 PM', date: '2026-12-20' }],
]) {
  const list = name.toLowerCase()
  const create = 'add' + name.slice(0, -1)
  const remove = 'delete' + name.slice(0, -1)
  const mount = () => createHookHarness('../../src/hooks/use' + name + '.js', 'use' + name)

  test(list + ': guest collection has a separate key from both accounts and unowned records', () => {
    assert.equal(collectionCacheKey(list, null), 'focus_' + list + '_guest')
    assert.equal(collectionCacheKey(list, 'A'), 'focus_' + list + '_A')
    assert.notEqual(collectionCacheKey(list), 'focus_' + list)
    const item = { id: 'one', ...payload }
    assert.deepEqual(cachedRows(list, { invalid: true }), [])
    const rows = cachedRows(list, [null, 12, { id: 'empty' }, { id: 'bad', ...payload, date: {} }, item, item])
    assert.deepEqual(rows.map(row => row.id), ['one'])
    if (name === 'Tasks') {
      assert.equal(rows[0].priority, 'Media')
      assert.equal(rows[0].category, 'hoy')
      assert.equal(rows[0].parentTaskId, 'project')
      assert.equal(rows[0].linkedEventId, 'meeting')
    }
  })

  test(list + ': guest restart, later edits and rejected writes preserve existing items', () => {
    const initial = mount()
    try {
      initial.setUser(null)[create]({ id: 'one', ...payload })
      assert.equal(initial.calls.length, 0)
    } finally { initial.close() }
    const next = mount()
    try {
      next.cache.set(name + ':guest', structuredClone(initial.cache.get(name + ':guest')))
      const guest = next.setUser(null)
      assert.deepEqual(guest[list].map(row => row.id), ['one'])
      next.rejectWrites = true
      assert.equal(guest[create]({ id: 'two', ...payload }), null)
      assert.equal(guest[remove]('one'), false)
      assert.deepEqual(next.render()[list], guest[list])
      next.rejectWrites = false
      guest[create]({ id: 'two', ...payload })
      assert.deepEqual(next.cache.get(name + ':guest').map(row => row.id), ['one', 'two'])
      assert.equal(guest[remove]('one'), true)
      assert.deepEqual(next.cache.get(name + ':guest').map(row => row.id), ['two'])
      assert.equal(next.calls.length, 0)
    } finally { next.close() }
  })

  test(list + ': old callbacks and delayed cloud reads never enter a new guest session', async () => {
    const env = mount()
    try {
      const accountA = env.render()
      const guest = env.setUser(null)
      guest[create]({ id: 'guest-item', ...payload })
      assert.equal(accountA[create]({ id: 'old-account-item', ...payload }), null)
      assert.equal(accountA[remove]('guest-item'), false)
      const accountB = env.setUser('B')
      assert.deepEqual(accountB[list], [])
      accountB[create]({ id: 'signed-item', ...payload })
      assert.equal(guest[create]({ id: 'signed-item', ...payload }), null)
      env.setUser(null)
      assert.equal(guest[create]({ id: 'old-guest-item', ...payload }), null)
      for (const read of env.reads) read.resolve([{ id: 'late', ...payload }])
      assert.deepEqual((await env.flush())[list].map(row => row.id), ['guest-item'])
      assert.deepEqual(env.cache.get(name + ':B').map(row => row.id), ['signed-item'])
      assert.equal(env.calls.length, 1)
    } finally { env.close() }
  })

  test(list + ': guest list follows storage changes from other tabs only while signed out', () => {
    const env = mount()
    try {
      env.setUser(null)
      env.cache.set(name + ':guest', [{ id: 'from-another-tab', ...payload }])
      const event = Object.assign(new Event('storage'), { key: collectionCacheKey(list) })
      window.dispatchEvent(event)
      assert.equal(env.render()[list][0].id, 'from-another-tab')
      env.setUser('B')
      window.dispatchEvent(event)
      assert.deepEqual(env.render()[list], [])
    } finally { env.close() }
  })
}

test('sign-out keeps only explicit guest lists and progress, deletion removes those too', () => {
  const guestKeys = ['focus_tasks_guest', 'focus_events_guest', 'focus_planner_blocks_guest']
  const allKeys = [...guestKeys, 'focus_tasks', 'focus_events', 'focus_planner_blocks',
    'focus_tasks_A', 'focus_events_A', 'focus_planner_blocks_A', 'focus_tasks_guest_other']
  const data = new Map(allKeys.map(key => [key, 'test']))
  const previous = globalThis.localStorage
  try {
    globalThis.localStorage = {
      get length() { return data.size },
      key(index) { return [...data.keys()][index] },
      removeItem(key) { data.delete(key) },
    }
    clearPrivateUserDataLocal()
    assert.deepEqual([...data.keys()], guestKeys)
    clearAllUserDataLocal()
    assert.equal(data.size, 0)
  } finally { globalThis.localStorage = previous }
})
