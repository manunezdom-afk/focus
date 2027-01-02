// Focus Plus: la compra firmada por el App Store, de qué cuenta es, hasta cuándo, y qué cambia el día que se venda.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { plusFrom, readNotice, readSigned } from '../api/_lib/appStore.js'
import { savePlus } from '../api/_lib/plusPlan.js'
import { ACTION_TYPES, getLimit, getPlanDetails, getUserPlan, plansOnSale, SALE } from '../api/_lib/usageLimits.js'
import { createPlanHandler } from '../api/me/plan.js'
import { fakeStore } from './helpers/appleStore.js'

const ANA = '11111111-1111-4111-8111-111111111111', LEO = '22222222-2222-4222-8222-222222222222'
const NOW = Date.now(), DAY = 86_400_000, iso = time => new Date(time).toISOString(), store = fakeStore(), root = store.root
const bought = (extra = {}) => ({ bundleId: 'me.usefocus.app', productId: 'me.usefocus.app.plus.monthly', originalTransactionId: '2000000111', transactionId: '2000000111',
  environment: 'Production', type: 'Auto-Renewable Subscription', purchaseDate: NOW - DAY, expiresDate: NOW + 29 * DAY, appAccountToken: ANA, signedDate: NOW - 60_000, ...extra })
const buy = extra => plusFrom(bought(extra))

/** `user_plans` en memoria, con las mismas consultas que hace el servidor. */
function database(...rows) {
  const table = new Map(rows.map(row => [row.user_id, { notes: null, expires_at: null, granted_by: 'manual', ...row }])), state = { table, error: null, writes: 0 }
  const from = name => {
    if (name === 'ai_usage') { const usage = { select: () => usage, eq: () => usage, in: async () => ({ data: [], error: null }) }; return usage }
    assert.equal(name, 'user_plans')
    const tests = [], query = {
      select: () => query, limit: () => query,
      eq(key, value) { tests.push(row => row[key] === value); return query }, like(key, value) { assert.match(value, /^\d+ %$/); tests.push(row => String(row[key] || '').startsWith(value.slice(0, -1))); return query },
      async maybeSingle() { return state.error ? { data: null, error: state.error } : { data: [...table.values()].find(row => tests.every(test => test(row))) || null, error: null } },
      update: patch => ({ async eq(key, value) { state.writes++; for (const row of table.values()) if (row[key] === value) Object.assign(row, patch); return { error: null } } }),
      async upsert(row, options) { state.writes++; assert.deepEqual(options, { onConflict: 'user_id' }); if (state.gone === row.user_id) return { error: { code: '23503' } }; table.set(row.user_id, { ...table.get(row.user_id), ...row }); return { error: null } },
    }
    return query
  }
  return Object.assign(state, { from })
}
const quiet = async run => { const { info, error } = console, lines = []; console.info = console.error = (...args) => lines.push(args.join(' ')); try { return [await run(), lines] } finally { Object.assign(console, { info, error }) } }

test('only what the App Store signed counts', () => {
  const jws = store.signed(bought())
  assert.equal(readSigned(jws, { root }).originalTransactionId, '2000000111')
  // Con la raíz de Apple, que es la que rige, lo de mentira no pasa.
  assert.equal(readSigned(jws), null)
  const [head, body, signature] = jws.split('.'), other = Buffer.from(JSON.stringify(bought({ expiresDate: NOW + 999 * DAY }))).toString('base64url')
  for (const broken of [`${head}.${other}.${signature}`, `${head}.${body}`, `${head}.${body}.`, '', null, {}, 'a.b.c', jws + 'x'.repeat(30_000)]) assert.equal(readSigned(broken, { root }), null)
  // Firmado con otra clave, sin la marca del App Store, con certificados vencidos, o con una fecha que no llega.
  assert.equal(readSigned(fakeStore().signed(bought()), { root }), null)
  assert.equal(readSigned(store.signed(bought(), { header: { alg: 'none' } }), { root }), null)
  const developer = fakeStore({ marks: false }), expired = fakeStore({ to: new Date(NOW - 2 * DAY) })
  assert.equal(readSigned(developer.signed(bought()), { root: developer.root }), null)
  assert.equal(readSigned(expired.signed(bought()), { root: expired.root }), null)
  for (const signedDate of [NOW + DAY, undefined, 'hoy']) assert.equal(readSigned(store.signed(bought({ signedDate })), { root }), null)
})
test('a purchase says what it gives, until when and for which account', () => {
  assert.deepEqual(buy(), { product: 'month', original: '2000000111', account: ANA, isSandbox: false, until: iso(NOW + 29 * DAY), signedAt: NOW - 60_000 })
  assert.equal(buy({ productId: 'me.usefocus.app.plus.yearly' }).product, 'year')
  assert.equal(buy({ environment: 'Sandbox' }).isSandbox, true)
  assert.equal(buy({ appAccountToken: undefined }).account, null)
  // Devuelta: vale hasta que la devolvieron. Con el cobro fallando, hasta que Apple deja de intentar.
  assert.equal(buy({ revocationDate: NOW - 5 }).until, iso(NOW - 5))
  const late = bought({ expiresDate: NOW - DAY }), grace = { originalTransactionId: '2000000111', gracePeriodExpiresDate: NOW + 5 * DAY }
  assert.equal(plusFrom(late, grace).until, iso(NOW + 5 * DAY)); assert.equal(plusFrom(late, { ...grace, originalTransactionId: '9' }).until, iso(NOW - DAY))
  for (const wrong of [{ bundleId: 'com.otra.app' }, { productId: 'otra' }, { productId: 'toString' }, { environment: 'Xcode' }, { expiresDate: undefined }, { originalTransactionId: '1%' }]) assert.equal(buy(wrong), null)
  assert.equal(plusFrom(null), null)
})
test('a purchase belongs to one account, and it can be brought to another one', async () => {
  const db = database()
  assert.equal((await savePlus(db, buy(), { userId: ANA })).status, 'saved')
  assert.deepEqual(await getPlanDetails(db, ANA), { plan: 'plus', source: 'app_store', until: iso(NOW + 29 * DAY) })
  // Con otra cuenta de Focus en el mismo iPhone, no se reparte: se pregunta, y si dice que sí, se cambia.
  assert.equal((await savePlus(db, buy(), { userId: LEO })).status, 'other_account'); assert.equal(await getUserPlan(db, LEO), 'free')
  assert.equal((await savePlus(db, buy(), { userId: LEO, move: true })).status, 'saved')
  assert.equal(await getUserPlan(db, LEO), 'plus'); assert.equal(await getUserPlan(db, ANA), 'free')
  // También si lo que se sabía era más nuevo que la compra que tiene guardada el iPhone: pasa con la fecha buena.
  const late = database(); await savePlus(late, buy({ expiresDate: NOW + 60 * DAY, signedDate: NOW - 1000 })); assert.equal((await savePlus(late, buy(), { userId: LEO })).status, 'other_account')
  assert.equal((await savePlus(late, buy(), { userId: LEO, move: true })).status, 'saved'); assert.equal((await getPlanDetails(late, LEO)).until, iso(NOW + 60 * DAY)); assert.equal(await getUserPlan(late, ANA), 'free')
  // Al renovarse, Apple sigue nombrando la cuenta que la compró: queda en la que la tiene ahora.
  assert.equal((await savePlus(db, buy({ expiresDate: NOW + 60 * DAY, signedDate: NOW }))).status, 'saved')
  assert.equal((await getPlanDetails(db, LEO)).until, iso(NOW + 60 * DAY)); assert.equal(await getUserPlan(db, ANA), 'free')
})
test('renewals, refunds and late notices leave the account as it should be', async () => {
  const db = database()
  await savePlus(db, buy()); assert.equal(await getUserPlan(db, ANA), 'plus')
  // Un aviso viejo que llega tarde no pisa uno más nuevo.
  await savePlus(db, buy({ expiresDate: NOW + 60 * DAY, signedDate: NOW - 1000 }))
  assert.equal((await savePlus(db, buy())).status, 'older'); assert.equal((await getPlanDetails(db, ANA)).until, iso(NOW + 60 * DAY))
  assert.equal((await savePlus(db, buy({ revocationDate: NOW - 50 * DAY, signedDate: NOW }))).status, 'over'); assert.equal(await getUserPlan(db, ANA), 'free')
  // Lo que venció sin que nadie lo hubiera guardado no crea nada.
  const empty = database(); assert.equal((await savePlus(empty, buy({ expiresDate: NOW - DAY }), { userId: ANA })).status, 'over'); assert.equal(empty.writes, 0)
  // La hora del cobro: un rato más, para no cortarle mientras llega el aviso de que se renovó.
  const renewing = database({ user_id: ANA, plan: 'plus', granted_by: 'app_store', expires_at: iso(NOW - 3600_000) }); assert.equal(await getUserPlan(renewing, ANA), 'plus')
  const ended = database({ user_id: ANA, plan: 'plus', granted_by: 'app_store', expires_at: iso(NOW - DAY) }); assert.equal(await getUserPlan(ended, ANA), 'free')
})
test('what someone already had is never taken away, and a missing account is not an error', async () => {
  for (const row of [{ plan: 'admin' }, { plan: 'pro' }, { plan: 'plus' }]) { const db = database({ user_id: ANA, ...row }); assert.equal((await savePlus(db, buy())).status, 'kept'); assert.equal(db.writes, 0) }
  for (const row of [{ plan: 'early_access' }, { plan: 'free' }, { plan: 'plus', expires_at: iso(NOW - DAY) }]) { const db = database({ user_id: ANA, ...row }); assert.equal((await savePlus(db, buy())).status, 'saved'); assert.equal(await getUserPlan(db, ANA), 'plus') }
  // Dos compras en la misma cuenta: manda la que dura más.
  const two = database(); await savePlus(two, buy({ expiresDate: NOW + 90 * DAY })); assert.equal((await savePlus(two, buy({ originalTransactionId: '3000000222' }))).status, 'kept')
  assert.equal((await savePlus(two, buy({ originalTransactionId: '3000000222', expiresDate: NOW + 300 * DAY }))).status, 'saved'); assert.equal((await getPlanDetails(two, ANA)).until, iso(NOW + 300 * DAY))
  const gone = database(); gone.gone = ANA; assert.equal((await savePlus(gone, buy())).status, 'no_account')
  assert.equal((await savePlus(database(), buy({ appAccountToken: undefined }))).status, 'no_account')
  const down = database(); down.error = { code: '57014', message: 'timeout' }
  const [result, lines] = await quiet(() => savePlus(down, buy())); assert.equal(result.status, 'unavailable'); assert.doesNotMatch(lines.join(), /1111|2000000111/)
  // La compra de prueba no toca la de verdad, aunque Apple repita el número.
  const both = database(); await savePlus(both, buy()); await savePlus(both, buy({ environment: 'Sandbox', expiresDate: NOW - DAY, signedDate: NOW })); assert.equal(await getUserPlan(both, ANA), 'plus')
})
test('until it is on sale nothing changes, and then whoever was here keeps it', async () => {
  assert.equal(SALE.isOn, false)
  assert.deepEqual(getLimit('free', ACTION_TYPES.NOVA_MESSAGE), { daily: 30 }); assert.deepEqual(getLimit('free', ACTION_TYPES.ERRAND), { daily: 4, monthly: 20 })
  assert.deepEqual(plansOnSale(), { free: { messages: 10, errands: 3 }, plus: { messages: 50, errands: 30 } })
  const sale = { isOn: true, since: '2027-02-01T00:00:00Z' }, db = database()
  assert.deepEqual(getLimit('free', ACTION_TYPES.NOVA_MESSAGE, { sale }), { daily: 10 }); assert.deepEqual(getLimit('free', ACTION_TYPES.PHOTO_ANALYSIS, { sale }), { daily: 5 })
  assert.deepEqual(await getPlanDetails(db, ANA, { createdAt: '2027-01-31T20:00:00Z', sale }), { plan: 'plus', source: 'founder', until: null })
  for (const createdAt of ['2027-02-01T00:00:01Z', null, 'ayer']) assert.equal(await getUserPlan(db, ANA, { createdAt, sale }), 'free')
  assert.equal(await getUserPlan(db, ANA, { createdAt: '2027-01-01T00:00:00Z' }), 'free')
})
test('what is published carries the purchase only once it is on sale', () => {
  // Apple rechaza una función apagada: `FOCUS_PLUS` está en la configuración de pruebas, y en la de publicar solo si se vende o Apple la está mirando.
  const project = readFileSync(new URL('../ios-native/Focus.xcodeproj/project.pbxproj', import.meta.url), 'utf8')
  const settings = name => project.split('isa = XCBuildConfiguration;').filter(part => part.includes('PRODUCT_BUNDLE_IDENTIFIER = me.usefocus.app;') && part.includes(`name = ${name};`))
  assert.equal(settings('Debug').length, 1); assert.equal(settings('Release').length, 1)
  assert.match(settings('Debug')[0], /FOCUS_PLUS/); assert.equal(settings('Release')[0].includes('FOCUS_PLUS'), SALE.isOn || SALE.inReview)
})
test('the app sends its purchase and Apple its notices', async () => {
  const call = async ({ method = 'POST', body, query, user = { id: ANA, createdAt: '2027-01-01T00:00:00Z' }, db = database(), sale }) => {
    const res = { headers: {}, setHeader(key, value) { this.headers[key] = value }, status(code) { this.code = code; return this }, json(value) { this.body = value; return this }, end() { return this } }
    const [, lines] = await quiet(() => createPlanHandler({ authenticate: async () => user, getAdmin: () => db, limited: () => false, root, ...(sale ? { sale } : {}) })({ method, body, query, headers: {} }, res))
    assert.doesNotMatch(lines.join(), /1111-4111|2000000111/, 'los registros no llevan de quién es'); return { ...res, db }
  }
  const free = await call({ method: 'GET' })
  assert.equal(free.code, 200); assert.deepEqual(free.body.plus, { onSale: false, isActive: false, source: null, until: null, free: { messages: 10, errands: 3 }, paid: { messages: 50, errands: 30 } })
  const sale = { isOn: true, since: '2027-01-01T00:00:00Z' }; assert.equal((await call({ method: 'GET', sale })).body.plus.onSale, true)
  assert.deepEqual((await call({ method: 'GET', sale: { ...sale, since: '2027-02-01T00:00:00Z' } })).body.plus.source, 'founder')
  // La del dueño lo ve antes que nadie, para probarlo.
  const sees = async (plan, sale) => (await call({ method: 'GET', db: database({ user_id: ANA, plan }), sale })).body.plus.onSale
  assert.equal(await sees('admin'), true)
  // La cuenta con que revisa Apple, solo mientras mira la versión que trae los productos.
  assert.equal(await sees('early_access'), false)
  assert.equal(await sees('early_access', { isOn: false, since: null, inReview: true }), true); assert.equal(await sees('free', { isOn: false, since: null, inReview: true }), false)
  assert.equal((await call({ method: 'GET', sale, db: database({ user_id: ANA, plan: 'admin' }) })).body.plus.onSale, false)
  const paid = await call({ body: { transaction: store.signed(bought()) } })
  assert.equal(paid.code, 200); assert.equal(paid.body.purchase, 'saved'); assert.equal(paid.body.plan, 'plus'); assert.equal(paid.body.plus.isActive, true); assert.equal(paid.body.plus.until, iso(NOW + 29 * DAY)); assert.equal(paid.body.plus.onSale, false)
  const other = await call({ body: { transaction: store.signed(bought()) }, user: { id: LEO }, db: paid.db }); assert.equal(other.body.purchase, 'other_account'); assert.equal(other.body.plan, 'free')
  for (const body of [undefined, {}, { transaction: 'x' }, { transaction: fakeStore().signed(bought()) }]) assert.equal((await call({ body })).code, 400)
  assert.equal((await call({ body: {}, user: null })).code, 401); assert.equal((await call({ method: 'PUT' })).code, 405)
  // Apple: sin sesión, vale por su firma. Uno de prueba se contesta igual; si no se pudo guardar, insiste.
  const notice = (extra, data) => ({ signedPayload: store.signed({ notificationType: 'DID_RENEW', signedDate: NOW, data: { signedTransactionInfo: store.signed(bought({ expiresDate: NOW + 90 * DAY, signedDate: NOW, ...data })) }, ...extra }) }), query = { store: '1' }
  const renewed = await call({ body: notice(), query, user: null, db: paid.db }); assert.equal(renewed.code, 200); assert.equal((await getPlanDetails(paid.db, ANA)).until, iso(NOW + 90 * DAY))
  assert.equal((await call({ body: notice({ notificationType: 'REFUND' }, { revocationDate: NOW - 50 * DAY, signedDate: NOW + 1 }), query, user: null, db: paid.db })).code, 200); assert.equal(await getUserPlan(paid.db, ANA), 'free')
  assert.equal((await call({ body: { signedPayload: store.signed({ notificationType: 'TEST', signedDate: NOW }) }, query, user: null })).code, 200)
  assert.equal((await call({ body: { signedPayload: fakeStore().signed({ notificationType: 'DID_RENEW', signedDate: NOW }) }, query, user: null })).code, 400)
  const down = database(); down.error = { code: '57014' }; assert.equal((await call({ body: notice(), query, user: null, db: down })).code, 503)
  assert.equal(readNotice('x'), null)
})
