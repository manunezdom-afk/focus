// La presentación vive en / y la app en /app. Estas pruebas cuidan que nada de
// lo que apuntaba a la raíz (app instalada, avisos, correos, inicio de sesión)
// se quede en la presentación.
import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import test from 'node:test'
import vm from 'node:vm'

const leer = (ruta) => readFile(new URL(`../${ruta}`, import.meta.url), 'utf8')
const ORIGEN = 'https://www.usefocus.me'

/* ── Reenvío de la presentación ── */
async function visitar(ruta, { instalada = false, standaloneIOS = false, nativa = false, veces = 0, cajas = null, red = true, tipo = 'navigate', controlada = false, yaVista = false } = {}) {
  const html = await leer('index.html'), codigo = html.match(/<script id="reenvio">([\s\S]*?)<\/script>/)[1]
  const url = new URL(ruta, ORIGEN), viajes = [], guardado = new Map([['focus-reenvio', String(veces)]]), puestos = []
  const ctx = {
    document: { documentElement: { classList: { add() {} } } },
    location: { href: url.href, search: url.search, hash: url.hash, pathname: url.pathname, replace: (u) => viajes.push(u), reload: () => viajes.push('recarga') },
    navigator: { standalone: standaloneIOS, serviceWorker: { controller: controlada ? {} : null } },
    performance: { getEntriesByType: () => [{ type: tipo }] },
    matchMedia: (q) => ({ matches: instalada && q.includes('standalone') }),
    sessionStorage: { getItem: (k) => guardado.get(k) ?? null, setItem: (k, v) => guardado.set(k, String(v)) },
    fetch: async (u) => { if (!red) throw new Error('sin red'); return { ok: true, de: u, clone() { return this } } },
    Promise,
  }
  if (yaVista) guardado.set('focus-vista', '1')
  if (nativa) ctx.Capacitor = { isNativePlatform: () => true }
  if (cajas) ctx.caches = { keys: async () => cajas, open: async (k) => ({ put: async (u, r) => puestos.push([k, u, r.de]) }) }
  ctx.window = ctx
  vm.runInNewContext(codigo, ctx)
  await new Promise((r) => setTimeout(r, 5))
  return { viajes, puestos, aLaApp: ctx.__aLaApp === true, veces: guardado.get('focus-reenvio') }
}

test('una visita normal se queda en la presentación, también con parámetros de campaña', async () => {
  for (const ruta of ['/', '/#voz', '/?utm_source=instagram', '/?modo=plano', '/?review=1']) assert.deepEqual((await visitar(ruta)).viajes, [], ruta)
})

test('avisos, correos e inicio de sesión siguen a /app con sus datos completos', async () => {
  for (const cola of ['?view=tasks', '?view=calendar&date=2026-12-24', '?confirmed=1', '?recovery=1#access_token=abc&type=recovery', '?code=xyz', '#access_token=abc&refresh_token=def', '?error=access_denied&error_code=otp_expired', '#error=access_denied&error_description=x']) {
    assert.deepEqual((await visitar('/' + cola)).viajes, ['/app' + cola], cola)
  }
  assert.deepEqual((await visitar('/focus/inbox')).viajes, ['/app'])
})

test('la app instalada y la nativa abren la app, no la presentación', async () => {
  assert.deepEqual((await visitar('/', { instalada: true })).viajes, ['/app'])
  assert.deepEqual((await visitar('/', { standaloneIOS: true })).viajes, ['/app'])
  assert.deepEqual((await visitar('/', { nativa: true })).viajes, ['/app.html'])
})

test('recargar la pestaña donde la app estaba abierta al publicar lleva a la app', async () => {
  assert.deepEqual((await visitar('/', { tipo: 'reload', controlada: true })).viajes, ['/app'])
  assert.deepEqual((await visitar('/', { tipo: 'reload', controlada: true, yaVista: true })).viajes, [])     // ya vio la presentación: se queda
  assert.deepEqual((await visitar('/', { tipo: 'reload' })).viajes, [])                                       // visita nueva sin service worker
  assert.deepEqual((await visitar('/', { controlada: true })).viajes, [])
})

test('si un service worker viejo entrega la presentación en /app, se corrige sin darlo de baja', async () => {
  const r = await visitar('/app?view=tasks', { instalada: true, cajas: ['focus-shell-abc1234', 'focus-assets-abc1234'] })
  assert.deepEqual(r.viajes, ['recarga'])
  assert.deepEqual(r.puestos, [['focus-shell-abc1234', `${ORIGEN}/app?view=tasks`, '/app'], ['focus-shell-abc1234', '/app', '/app'], ['focus-shell-abc1234', '/index.html', '/app']])
  assert.doesNotMatch(await leer('index.html'), /unregister/)
})

test('el reenvío nunca entra en bucle, ni sin conexión', async () => {
  let veces = 0, ruta = '/', saltos = 0
  while (saltos < 20) {
    const r = await visitar(ruta, { instalada: true, veces, cajas: ['focus-shell-x'], red: false })
    veces = +r.veces; if (!r.viajes.length) break
    ruta = r.viajes[0] === 'recarga' ? ruta : r.viajes[0]; saltos++
  }
  assert.ok(saltos <= 4, `dio ${saltos} saltos`)
})

/* ── Service worker ── */
async function trabajador({ guardado = {}, red } = {}) {
  const oyentes = {}, cajas = new Map(), pedidos = [], abiertas = []
  const caja = (k) => { if (!cajas.has(k)) cajas.set(k, new Map()); const m = cajas.get(k), clave = (x) => new URL(typeof x === 'string' ? x : x.url, ORIGEN).href; return { match: async (x) => m.get(clave(x)), put: async (x, r) => { m.set(clave(x), r) } } }
  const self = {
    location: new URL(ORIGEN), addEventListener: (n, f) => { (oyentes[n] ??= []).push(f) }, skipWaiting: async () => {},
    registration: { pushManager: { getSubscription: async () => null } },
    clients: { claim: async () => {}, matchAll: async () => abiertas, openWindow: async (u) => { pedidos.push(['abrir', u]) } },
  }
  const responder = red ?? (async (u) => ({ ok: true, cuerpo: 'red:' + new URL(u, ORIGEN).pathname, clone() { return this } }))
  const ctx = vm.createContext({ self, caches: { open: async (k) => caja(k), keys: async () => [...cajas.keys()], delete: async (k) => cajas.delete(k) }, fetch: async (x, o) => { const u = typeof x === 'string' ? x : x.url; pedidos.push(['red', new URL(u, ORIGEN).pathname]); return responder(u, o) }, URL, AbortController, setTimeout, clearTimeout, console, Response: class { constructor(c) { this.cuerpo = c } static error() { return { error: true } } static redirect(u) { return { va: u } } } })
  vm.runInContext(await leer('public/sw.js'), ctx)
  const version = (await leer('public/sw.js')).match(/const VERSION = '([^']+)'/)[1]
  for (const [ruta, cuerpo] of Object.entries(guardado)) await caja(`focus-shell-${version}`).put(ruta, { cuerpo })
  return {
    pedidos, abiertas, caja,
    async navegar(ruta, extra = {}) { let r; oyentes.fetch[0]({ request: { method: 'GET', mode: 'navigate', destination: 'document', url: ORIGEN + ruta, ...extra }, respondWith: (p) => { r = p } }); return r && (await r) },
    async tocarAviso(url) { let p; oyentes.notificationclick[0]({ action: '', notification: { close() {}, data: { url } }, waitUntil: (x) => { p = x } }); await p },
  }
}

test('el service worker separa la presentación de la app', async () => {
  const sw = await trabajador({ guardado: { '/app': 'app guardada', '/': 'presentación guardada' } })
  assert.equal((await sw.navegar('/app?view=tasks')).cuerpo, 'app guardada')
  assert.equal((await sw.navegar('/')).cuerpo, 'red:/')
  assert.equal((await sw.navegar('/privacidad')).cuerpo, 'red:/privacidad')
})

test('sin conexión, cada dirección abre su propia copia', async () => {
  const sw = await trabajador({ guardado: { '/app': 'app guardada', '/': 'presentación guardada' }, red: async () => { throw new Error('sin red') } })
  assert.equal((await sw.navegar('/app')).cuerpo, 'app guardada')
  assert.equal((await sw.navegar('/')).cuerpo, 'presentación guardada')
})

test('instalada en iPhone, «/» va a la app sin esperar a la red', async () => {
  const sw = await trabajador({ guardado: { '/app': 'app guardada' } }); await sw.caja('focus-instalada').put('/instalada', { cuerpo: '1' })
  assert.equal((await sw.navegar('/')).va, '/app'); assert.equal((await sw.navegar('/?view=tasks')).va, '/app?view=tasks')
  assert.deepEqual(sw.pedidos, [])
  assert.equal((await sw.navegar('/privacidad')).cuerpo, 'red:/privacidad')
  assert.match(await leer('public/sw.js'), /CURRENT_CACHES = \[[^\]]*INSTALLED_CACHE\]/)      // la marca sobrevive a cada publicación
  assert.match(await leer('app.html'), /caches\.open\('focus-instalada'\)/)
})

test('el tráiler y las texturas no pasan por el service worker', async () => {
  const sw = await trabajador()
  assert.equal(await sw.navegar('/universo/video/trailer-3.mp4', { mode: 'no-cors', destination: 'video' }), undefined)
  assert.equal(await sw.navegar('/universo/tex/hoy.webp', { mode: 'cors', destination: 'image' }), undefined)
})

test('los avisos ya enviados a / abren la app, y no reutilizan una ventana de la presentación', async () => {
  const sw = await trabajador()
  sw.abiertas.push({ url: `${ORIGEN}/`, focus() { throw new Error('no debía enfocarla') } })
  await sw.tocarAviso('/?view=tasks'); await sw.tocarAviso('/'); await sw.tocarAviso('/focus/inbox')
  assert.deepEqual(sw.pedidos.filter(([q]) => q === 'abrir').map(([, u]) => u), [`${ORIGEN}/app?view=tasks`, `${ORIGEN}/app`, `${ORIGEN}/app`])
  const idas = []; sw.abiertas.push({ url: `${ORIGEN}/app?view=calendar`, focus() { idas.push('foco') }, navigate(u) { idas.push(u) } })
  await sw.tocarAviso('/?view=tasks'); assert.deepEqual(idas, ['foco', `${ORIGEN}/app?view=tasks`])
})

/* ── Rutas, manifiesto y textos ── */
test('la app instalada arranca en /app y conserva su identidad', async () => {
  const m = JSON.parse(await leer('public/manifest.json'))
  assert.equal(m.start_url, '/app'); assert.equal(m.scope, '/')
  for (const s of m.shortcuts ?? []) assert.match(s.url, /^\/app/)
})

test('Vercel no reescribe los archivos del universo y permite el video propio', async () => {
  const c = JSON.parse(await leer('vercel.json')), regla = new RegExp('^' + c.rewrites.at(-1).source + '$')
  for (const u of ['/universo/video/trailer-3-hevc.mp4', '/universo/tex/hoy.webp', '/assets/index-x.js', '/api/push']) assert.equal(regla.test(u), false, u)
  assert.match(JSON.stringify(c.headers), /media-src 'self'/)
  assert.deepEqual(c.rewrites.find((r) => new RegExp('^' + r.source + '$').test('/focus/inbox')).destination, '/app')
})

test('la presentación no usa nombres viejos ni voseo, y todos sus archivos existen', async () => {
  const html = await leer('index.html'), visible = html.replace(/<script[\s\S]*?<\/script>/g, '').replace(/<[^>]+>/g, ' ')
  assert.doesNotMatch(visible, /\b(Hilante|Nova|vos|tenés|sos|querés|podés|hacé|decile|mirá)\b/i)
  for (const [, r] of html.matchAll(/(?:src|href|poster)="(\/universo\/[^"?]+)/g)) await readFile(new URL(`../public${r}`, import.meta.url))
})
