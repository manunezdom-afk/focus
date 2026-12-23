// La parte web de «Conexiones»: la ficha que identifica a Focus ante Todoist y Notion, y la página
// que le devuelve la respuesta a la app de iPhone.
import test from 'node:test'
import assert from 'node:assert/strict'
import vm from 'node:vm'
import { readFile, stat } from 'node:fs/promises'

const leer = (ruta) => readFile(new URL(`../${ruta}`, import.meta.url), 'utf8')
const FICHA = 'public/conexiones/focus-ios.json'

async function abrir(ruta) {
  const pagina = await leer('public/conectar.html')
  const guion = pagina.match(/<script>([\s\S]*?)<\/script>/)[1]
  const url = new URL(ruta, 'https://www.usefocus.me')
  const elementos = Object.fromEntries(['titulo', 'detalle', 'volver'].map((id) => [id, { textContent: '', href: '/', hidden: true }]))
  const pasos = []
  vm.runInNewContext(guion, {
    URLSearchParams,
    location: { search: url.search, replace: (u) => pasos.push(['ir', u]) },
    history: { replaceState: (_, __, u) => pasos.push(['limpiar', u]) },
    document: { getElementById: (id) => elementos[id] },
  })
  return { pasos, elementos }
}

test('la ficha de Focus cumple lo que piden Todoist y Notion', async () => {
  const texto = await leer(FICHA), ficha = JSON.parse(texto)
  // El identificador tiene que ser, letra por letra, la dirección donde está publicada, sin redirección de por medio.
  assert.equal(ficha.client_id, 'https://www.usefocus.me/' + FICHA.replace('public/', ''))
  assert.deepEqual(ficha.redirect_uris, ['https://www.usefocus.me/api/conectar', 'https://www.usefocus.me/conectar'])
  assert.equal(ficha.token_endpoint_auth_method, 'none')
  assert.deepEqual(ficha.grant_types, ['authorization_code', 'refresh_token'])
  assert.ok((await stat(new URL(`../${FICHA}`, import.meta.url))).size < 5 * 1024)
  assert.doesNotMatch(texto, /secret"|client_secret/)
})

test('la app usa la misma ficha y la misma dirección de vuelta', async () => {
  const ficha = JSON.parse(await leer(FICHA)), swift = await leer('ios-native/Focus/Services/ConnectorAuth.swift')
  assert.ok(swift.includes(`"${ficha.client_id}"`))
  assert.ok(swift.includes(`"${ficha.redirect_uris[0]}"`))
  assert.ok(swift.includes('"me.usefocus.app"'))
})

test('la página de vuelta le pasa a la app solo la respuesta, y borra el código de la dirección', async () => {
  const { pasos, elementos } = await abrir('/conectar?code=a%2Bb%26c&state=xyz&iss=https%3A%2F%2Fmcp.notion.com&otra=no')
  const app = 'me.usefocus.app://conectar?code=a%2Bb%26c&state=xyz&iss=https%3A%2F%2Fmcp.notion.com'
  assert.deepEqual(pasos, [['limpiar', '/conectar'], ['ir', app]])
  assert.equal(elementos.volver.href, app)          // si el iPhone no salta solo, queda el botón
  assert.equal(elementos.volver.hidden, false)
})

test('decir que no también vuelve a la app', async () => {
  const { pasos } = await abrir('/conectar?error=access_denied&state=xyz')
  assert.deepEqual(pasos.at(-1), ['ir', 'me.usefocus.app://conectar?state=xyz&error=access_denied'])
})

test('abierta por curiosidad, la página no salta a ningún lado', async () => {
  const { pasos, elementos } = await abrir('/conectar')
  assert.deepEqual(pasos, [['limpiar', '/conectar']])
  assert.match(elementos.detalle.textContent, /Ajustes → Conexiones/)
  assert.equal(elementos.volver.hidden, true)
})

test('la vuelta de una conexión no pasa por el service worker', async () => {
  const oyentes = {}
  const self = { location: new URL('https://www.usefocus.me'), addEventListener: (n, f) => { oyentes[n] = f } }
  vm.runInNewContext(await leer('public/sw.js'), { self, caches: {}, URL, console })
  let respondio = false
  oyentes.fetch({ request: { method: 'GET', mode: 'navigate', url: 'https://www.usefocus.me/conectar?code=1&state=2' }, respondWith: () => { respondio = true } })
  assert.equal(respondio, false)
})
