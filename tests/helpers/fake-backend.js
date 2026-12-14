// Helper compartido por los tests a nivel handler. NO es un test (no matchea
// tests/*.test.js): instala un `globalThis.fetch` falso que enruta por URL,
// así los handlers corren de punta a punta con el supabase-js REAL pero sin
// tocar la red:
//   - Supabase Auth  (/auth/v1/user, /auth/v1/admin/users/:id)
//   - Supabase REST  (/rest/v1/<tabla>)
//   - Proveedores externos (DeepSeek, Anthropic, …) vía `routes`
//
// Uso:
//   const backend = installFakeBackend({ routes: [{ match: /deepseek/, handle: () => json({...}) }] })
//   ... backend.calls → [{ url, method, body }]
//
// IMPORTANTE: llamar ANTES de importar los handlers (import dinámico), porque
// supabase-js captura `fetch` al crear el cliente y el admin se cachea.

export const FAKE_SUPABASE_URL = 'http://supabase.test'
export const FAKE_USER_ID = '11111111-2222-4333-8444-555555555555'
export const FAKE_JWT = 'fake.jwt.token'

export function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json' },
  })
}

export function installFakeBackend({ routes = [], tables = {} } = {}) {
  process.env.SUPABASE_URL = FAKE_SUPABASE_URL
  process.env.SUPABASE_SERVICE_ROLE_KEY = 'service-role-test-key'

  const calls = []
  const state = { routes, tables }

  globalThis.fetch = async (input, init = {}) => {
    const url = typeof input === 'string' ? input : (input?.url || String(input))
    const method = String(init?.method || input?.method || 'GET').toUpperCase()
    let body = init?.body
    if (typeof body === 'string') {
      try { body = JSON.parse(body) } catch { /* se deja como string */ }
    }
    const call = { url, method, body }
    calls.push(call)

    for (const route of state.routes) {
      if (route.match.test(url) && (!route.method || route.method === method)) {
        return route.handle(call, init)
      }
    }

    const u = new URL(url)
    if (u.origin === FAKE_SUPABASE_URL) {
      // Auth: validar JWT → usuario fijo.
      if (u.pathname === '/auth/v1/user') {
        return json({ id: FAKE_USER_ID, aud: 'authenticated', role: 'authenticated', email: 'persona@example.com' })
      }
      // Auth admin: deleteUser.
      if (u.pathname.startsWith('/auth/v1/admin/users/')) return json({})
      // REST: filas configurables por tabla; por defecto, lista vacía.
      if (u.pathname.startsWith('/rest/v1/')) {
        const table = u.pathname.slice('/rest/v1/'.length)
        const rows = state.tables[table]
        if (typeof rows === 'function') return rows(call, init)
        if (method === 'GET') return json(Array.isArray(rows) ? rows : [])
        return json([], method === 'POST' ? 201 : 200)
      }
    }
    throw new Error(`fake-backend: request no enrutada ${method} ${url}`)
  }

  return { calls, state }
}

export function mockRes() {
  return {
    statusCode: null,
    body: null,
    headers: {},
    setHeader(k, v) { this.headers[k] = v },
    status(code) { this.statusCode = code; return this },
    json(body) { if (this.statusCode == null) this.statusCode = 200; this.body = body; return this },
    end() { return this },
    send() { return this },
  }
}

let ipCounter = 0

// Cada request usa una IP distinta para no chocar con el rate limit en memoria.
export function buildAuthedReq({ body = {}, method = 'POST', headers = {} } = {}) {
  ipCounter += 1
  return {
    method,
    headers: {
      origin: 'https://www.usefocus.me',
      host: 'www.usefocus.me',
      'sec-fetch-site': 'same-origin',
      authorization: `Bearer ${FAKE_JWT}`,
      ...headers,
    },
    body,
    socket: { remoteAddress: `198.51.100.${ipCounter}` },
    query: {},
  }
}
