// La hora de lo que se averigua en internet se comprueba en las mismas páginas. Muchas la
// escriben en UTC y el navegador la cambia al mostrarla: leído sin navegador, el «15:15» de
// un partido en laliga.com son las 16:15 de Madrid. Si ninguna página la confirma, a la
// persona se le dice el día y no la hora: mejor eso que hacerla llegar una hora corrida.
const PAGES = 5
const PER_SITE = 2
const WAIT_MS = 4000
const LONGEST = 2_000_000

const plain = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()

/** Solo páginas públicas: nada de direcciones internas ni de otros puertos. */
export function isPublicPage(url) {
  try {
    const at = new URL(url)
    return at.protocol === 'https:' && !at.port && !at.username && !at.password && /\.[a-z]{2,}$/.test(at.hostname) &&
      !/\.(?:local|localhost|localdomain|internal|intranet|lan|home|corp|test|example|invalid|arpa|onion)$/.test(at.hostname)
  } catch { return false }
}

const isFront = url => /^\/(?:[a-z]{2}(?:-[a-z]{2})?\/?)?$/i.test(new URL(url).pathname)

/** Abre una página. `gone` es que ya no existe; una caída, o que no deja leerla, no se da por perdida. */
export async function visit(url, { fetcher = fetch, signal } = {}) {
  const asked = url
  try {
    for (let hop = 0; hop < 4 && isPublicPage(url); hop++) {
      const answer = await fetcher(url, { redirect: 'manual', signal, headers: { accept: 'text/html', 'user-agent': 'Mozilla/5.0 (compatible; LinkPreview/1.0)' } })
      const next = answer.status >= 300 && answer.status < 400 && answer.headers.get('location')
      if (next) { url = new URL(next, url).href; continue }
      if (answer.status === 404 || answer.status === 410) return { html: '', gone: true }
      if (!answer.ok || !/html/i.test(answer.headers.get('content-type') || '')) return { html: '', gone: false }
      const reader = answer.body.getReader(), decoder = new TextDecoder()
      let text = ''
      while (text.length < LONGEST) {
        const { done, value } = await reader.read()
        if (done) break
        text += decoder.decode(value, { stream: true })
      }
      reader.cancel().catch(() => {})
      // Muchos sitios mandan a su portada lo que ya no tienen.
      return { html: text, gone: isFront(url) && !isFront(asked) }
    }
  } catch { /* sin respuesta a tiempo */ }
  return { html: '', gone: false }
}
const readPage = async (url, fetcher, signal) => (await visit(url, { fetcher, signal })).html

/** Lo que lee una persona, sin etiquetas ni código. */
export const visibleText = html => String(html || '').replace(/<(script|style)\b[\s\S]*?<\/\1\s*>/gi, ' ').replace(/<[^>]+>/g, ' ')
  .replace(/&nbsp;|&#160;|&#xa0;|\s+/gi, ' ').trim()

/** El instante de un día y una hora en una zona. */
export function instantIn(zone, date, time) {
  const wanted = Date.parse(`${date}T${time}:00Z`)
  const read = at => {
    const part = Object.fromEntries(new Intl.DateTimeFormat('en-CA', { timeZone: zone, hourCycle: 'h23', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit' }).formatToParts(at).map(item => [item.type, item.value]))
    return Date.parse(`${part.year}-${part.month}-${part.day}T${part.hour}:${part.minute}:00Z`)
  }
  let at = wanted
  // Dos vueltas: la diferencia puede cambiar justo ese día.
  for (let turn = 0; turn < 2; turn++) at += wanted - read(at)
  return at
}

/** Los instantes que la página da sin lugar a dudas (con su diferencia horaria, o en segundos) y dónde aparece cada uno. */
function marks(html) {
  const found = new Map()
  const add = (at, index) => { if (Number.isFinite(at)) found.set(at, [...(found.get(at) || []), index]) }
  for (const match of html.matchAll(/\b(20\d\d-\d\d-\d\dT\d\d:\d\d(?::\d\d(?:\.\d+)?)?)(Z|[+-]\d\d):?(\d\d)?/g)) add(Date.parse(match[1] + (match[2] === 'Z' ? 'Z' : `${match[2]}:${match[3] || '00'}`)), match.index)
  for (const match of html.matchAll(/(?<![\d.])(1[78]\d{8})(\d{3})?(?![\d.])/g)) add(Number(match[1]) * 1000, match.index)
  return found
}

/** ¿La hora está escrita a la vista de quien lee? «16:15», «16.15 h», «4:15 p. m.», «4 pm». */
function writes(html, time) {
  const text = visibleText(html)
  const [hour, minute] = time.split(':').map(Number), two = String(minute).padStart(2, '0')
  const twelve = `0?${hour % 12 || 12}${minute ? `[:.]${two}` : '(?:[:.]00)?'} ?${hour < 12 ? 'a' : 'p'}\\.? ?m`
  const whole = minute ? '' : `|${hour} ?(?:h|hrs?|horas)\\b`
  return new RegExp(`(?<![\\d:.])(?:0?${hour}[:.h]${two}(?!\\d|[:.]\\d| ?[ap]\\.? ?m\\b)|${twelve}${whole})`, 'i').test(text)
}

/** Cuántas palabras propias de lo averiguado («Getafe», «Bernabéu») rodean ese instante en la página. */
function company(pages, at, words) {
  return Math.max(0, ...pages.flatMap(page => (page.marks.get(at) || []).map(index => {
    const around = plain(page.html.slice(Math.max(0, index - 1200), index + 1200))
    return words.filter(word => around.includes(word)).length
  })))
}

const namesIn = text => [...new Set((String(text).match(/\p{Lu}[\p{L}\d]{3,}/gu) || []).map(plain))]

/** Cuándo es de verdad «fecha a las hora», según las páginas. `null` si no se pudo confirmar. */
export function confirmedInstant({ date, time, zone, text = '' }, cited, others = []) {
  const local = instantIn(zone, date, time), universal = instantIn('UTC', date, time)
  const pages = [cited, ...others].filter(Boolean).map(html => ({ html: html.replace(/\\u002b|&#x2b;|&#43;/gi, '+') })).map(page => ({ ...page, marks: marks(page.html) }))
  const has = at => pages.some(page => page.marks.has(at))
  if (local !== universal && has(local) && has(universal)) {
    // A las dos horas pasa algo ese día: es la que está junto a los nombres.
    const words = namesIn(text), here = company(pages, local, words), there = company(pages, universal, words)
    return here === there ? null : here > there ? local : universal
  }
  if (has(local)) return local
  if (has(universal)) return universal
  if (!cited || !writes(cited, time)) return null
  // La página trae la hora exacta de lo que anuncia ese día y no es esta.
  const starts = [...cited.matchAll(/"start(?:Date|Time)\w*"\s*:\s*"(20\d\d-\d\d-\d\dT[^"]+)"/g)].map(match => Date.parse(match[1]))
  return starts.some(at => Math.abs(at - local) < 86_400_000) ? null : local
}

/** Las páginas que se abren: la citada y las que por su dirección hablan de lo mismo. */
function chosen(url, text, consulted) {
  const words = namesIn(text), seen = new Map([[new URL(url).hostname, 1]])
  return [url, ...consulted.filter(item => item !== url && isPublicPage(item))
    .map(item => ({ item, score: words.filter(word => plain(item).includes(word)).length }))
    .sort((one, two) => two.score - one.score)
    .filter(({ item }) => { const host = new URL(item).hostname, count = (seen.get(host) || 0) + 1; seen.set(host, count); return count <= PER_SITE })
    .map(({ item }) => item)].slice(0, PAGES)
}

/** Busca la hora en las páginas y devuelve el instante confirmado, o `null`. */
export async function confirmTime({ date, time, zone, text, url }, consulted = [], { fetcher = fetch, waitMs = WAIT_MS } = {}) {
  try {
    const signal = AbortSignal.timeout(waitMs)
    const [cited, ...others] = await Promise.all(chosen(url, text, consulted).map(page => readPage(page, fetcher, signal)))
    return confirmedInstant({ date, time, zone, text }, cited, others)
  } catch { return null }
}
