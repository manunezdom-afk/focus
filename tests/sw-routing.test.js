// Router de navegación del service worker (public/sw.js).
//
// Bug: TODA navegación recibía el shell cacheado de la app — abrir
// /privacidad, /terminos o /soporte (páginas HTML independientes, las que
// revisa Apple) mostraba la app — y además la respuesta de red de esa página
// se guardaba como '/index.html', envenenando el shell.
//
// Cargamos el sw.js real en un contexto vm con un `self`/`caches`/`fetch`
// falsos y ejercitamos el listener 'fetch'.
//
// Runner: node --test (mismo que el resto de tests/).

import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import test from 'node:test'
import vm from 'node:vm'

const ORIGIN = 'https://www.usefocus.me'
const swSource = await readFile(new URL('../public/sw.js', import.meta.url), 'utf8')

function loadServiceWorker({ networkResponse }) {
  const listeners = {}
  const store = new Map() // cacheName → Map(key → Response)
  const fetched = []

  const cacheFor = (name) => {
    if (!store.has(name)) store.set(name, new Map())
    const entries = store.get(name)
    const keyOf = (k) => (typeof k === 'string' ? new URL(k, ORIGIN).pathname : new URL(k.url).pathname)
    return {
      async match(k) { return entries.get(keyOf(k)) },
      async put(k, res) { entries.set(keyOf(k), res) },
    }
  }

  const context = {
    self: {
      location: { origin: ORIGIN },
      addEventListener(type, fn) { listeners[type] = fn },
      skipWaiting: async () => {},
      clients: { claim: async () => {}, matchAll: async () => [] },
      registration: {},
    },
    caches: {
      open: async (name) => cacheFor(name),
      keys: async () => [...store.keys()],
      delete: async (name) => store.delete(name),
    },
    fetch: async (request) => {
      const url = typeof request === 'string' ? request : request.url
      fetched.push(url)
      return networkResponse(url)
    },
    URL, Response, AbortController, setTimeout, clearTimeout, Promise, console,
  }
  vm.createContext(context)
  vm.runInContext(swSource, context, { filename: 'sw.js' })

  // Dispara una navegación y devuelve si el SW la tomó (respondWith) y con qué.
  async function navigate(pathname) {
    let responded = null
    listeners.fetch({
      request: { method: 'GET', mode: 'navigate', url: `${ORIGIN}${pathname}`, destination: 'document' },
      respondWith(p) { responded = Promise.resolve(p) },
    })
    const response = responded ? await responded : null
    // deja correr el refresh en background (cache.put)
    await new Promise((r) => setTimeout(r, 10))
    return { handled: responded !== null, response }
  }

  const shellEntries = () => {
    const shell = [...store.entries()].find(([name]) => name.startsWith('focus-shell-'))
    return shell ? shell[1] : new Map()
  }

  return { navigate, fetched, shellEntries, cacheFor }
}

function htmlResponse(body, url) {
  const res = new Response(body, { status: 200, headers: { 'content-type': 'text/html; charset=utf-8' } })
  Object.defineProperty(res, 'url', { value: url })
  return res
}

const SHELL_HTML = '<!doctype html><div id="root"></div>'
const LEGAL_HTML = '<!doctype html><h1>Política de privacidad</h1>'

test('sw: /privacidad, /terminos y /soporte van directo a red (sin respondWith)', async () => {
  const sw = loadServiceWorker({ networkResponse: (url) => htmlResponse(LEGAL_HTML, url) })
  for (const path of [
    '/privacidad', '/terminos', '/soporte',
    '/privacidad.html', '/terminos.html', '/soporte.html',
    '/privacidad/', '/soporte?ref=app',
  ]) {
    const { handled } = await sw.navigate(path)
    assert.equal(handled, false, `${path} no debe ser respondida por el SW`)
  }
  assert.equal(sw.fetched.length, 0, 'el SW ni siquiera hace fetch de esas páginas')
  assert.equal(sw.shellEntries().size, 0, 'nada se guardó como shell')
})

test('sw: las rutas de la app siguen recibiendo el shell (SWR) y lo refrescan', async () => {
  const sw = loadServiceWorker({ networkResponse: (url) => htmlResponse(SHELL_HTML, url) })
  for (const path of ['/', '/focus/inbox', '/?view=day', '/privacidad-extra', '/soporte/otra']) {
    const { handled, response } = await sw.navigate(path)
    assert.equal(handled, true, `${path} es una ruta de la app`)
    assert.equal(await response.clone().text(), SHELL_HTML)
  }
  const cachedShell = sw.shellEntries().get('/index.html')
  assert.ok(cachedShell, 'la respuesta de red se guarda como shell')
  assert.equal(await cachedShell.clone().text(), SHELL_HTML)
})

test('sw: una respuesta que NO es el shell jamás se guarda como /index.html', async () => {
  // a) navegación que termina (redirect) en una página independiente
  const redirected = loadServiceWorker({
    networkResponse: () => htmlResponse(LEGAL_HTML, `${ORIGIN}/privacidad`),
  })
  await redirected.navigate('/legal')
  assert.equal(redirected.shellEntries().has('/index.html'), false)

  // b) navegación directa a un recurso no-HTML
  const svg = loadServiceWorker({
    networkResponse: (url) => {
      const res = new Response('<svg/>', { status: 200, headers: { 'content-type': 'image/svg+xml' } })
      Object.defineProperty(res, 'url', { value: url })
      return res
    },
  })
  await svg.navigate('/icons/icon.svg')
  assert.equal(svg.shellEntries().has('/index.html'), false)

  // c) error HTTP
  const failing = loadServiceWorker({
    networkResponse: () => new Response('nope', { status: 500, headers: { 'content-type': 'text/html' } }),
  })
  await failing.navigate('/')
  assert.equal(failing.shellEntries().has('/index.html'), false)
})
