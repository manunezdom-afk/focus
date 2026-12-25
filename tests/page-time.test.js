import test from 'node:test'
import assert from 'node:assert/strict'
import { confirmedInstant, confirmTime, instantIn, isPublicPage } from '../api/_lib/pageTime.js'
import { researchDay } from '../api/_lib/dayResearch.js'

const game = { date: '2027-01-03', time: '15:15', zone: 'Europe/Madrid', text: 'Real Madrid juega contra Getafe por LaLiga en el Santiago Bernabéu.' }
const kickoff = Date.parse('2027-01-03T15:15:00Z')
const event = (home, away, at) => `<script type="application/ld+json">{ "@type": "SportsEvent", "startDate": "${at}", "name": "${home} - ${away}" }</script>`

test('a page that writes its hours in UTC for whoever reads it without a browser does not shift the hour', () => {
  const page = event('Villarreal', 'Sevilla', '2027-01-03T13:00:00+00:00') + event('Real Madrid', 'Getafe CF', '2027-01-03T15:15:00+00:00') + '<td>15:15</td>'
  assert.equal(confirmedInstant(game, page), kickoff, 'the 15:15 of the page is 16:15 in Madrid')
  assert.equal(confirmedInstant({ ...game, time: '16:15' }, page), kickoff, 'the same game told by its local hour')
  assert.equal(confirmedInstant({ ...game, time: '16:15' }, '', [page]), kickoff, 'the cited page did not open, another one it read says it')
  assert.equal(confirmedInstant({ ...game, time: '19:45' }, page), null, 'an hour no page says')
  assert.equal(confirmedInstant(game, `<script>{"startTime":${kickoff}}</script>`), kickoff, 'milliseconds')
  assert.equal(confirmedInstant(game, '<script>{"at":"2027-01-03T16:15:00\\u002B0100"}</script>'), kickoff, 'escaped offset')
})

test('an hour written in the text of the page is the local one', () => {
  const at = instantIn('America/Santiago', '2027-01-09', '21:00'), show = { date: '2027-01-09', time: '21:00', zone: 'America/Santiago', text: 'Concierto de jazz en el Teatro Nacional.' }
  for (const said of ['Sábado 9 de enero, 21:00 hrs.', 'desde las 21.00 h', 'a las 9 p. m.', 'a las 9:00&nbsp;pm', 'a las 21 horas']) assert.equal(confirmedInstant(show, `<p>${said}</p>`), at, said)
  for (const said of ['Sábado 9 de enero', 'a las 9 a. m.', 'a las 19:00', 'marcador 121:00', '<script>"21:00"</script>']) assert.equal(confirmedInstant(show, `<p>${said}</p>`), null, said)
  assert.equal(confirmedInstant(show, ''), null)
  const other = '<p>21:00</p>' + event('Concierto', 'jazz', '2027-01-09T20:30:00-03:00')
  assert.equal(confirmedInstant(show, other), null, 'the page gives another exact hour for that day')
})

test('when both hours are taken that day, the one next to the names counts', () => {
  const filler = 'x'.repeat(3000), both = event('Real Madrid', 'Getafe CF', '2027-01-03T15:15:00Z') + filler + event('Girona', 'Betis', '2027-01-03T14:15:00Z')
  assert.equal(confirmedInstant(game, both), kickoff)
  assert.equal(confirmedInstant({ ...game, text: 'Un partido de la liga española.' }, both), null)
})

test('only public pages are opened, and none that fails stops the message', async () => {
  for (const url of ['http://sitio.cl/a', 'https://127.0.0.1/a', 'https://[::1]/a', 'https://localhost/a', 'https://sitio.internal/a', 'https://sitio.cl:8443/a', 'https://u:p@sitio.cl/a', 'file:///etc/hosts', 'nada']) assert.equal(isPublicPage(url), false, url)
  assert.equal(isPublicPage('https://www.laliga.com/partido'), true)
  const opened = [], html = event('Real Madrid', 'Getafe CF', '2027-01-03T15:15:00+00:00')
  const answer = (body, init = {}) => new Response(body, { headers: { 'content-type': 'text/html' }, ...init })
  const fetcher = async url => {
    opened.push(url)
    if (url.includes('bloqueada')) return answer('no', { status: 403 })
    if (url.includes('mueve')) return answer(null, { status: 302, headers: { location: 'http://169.254.169.254/latest' } })
    if (url.includes('caida')) throw new Error('sin red')
    return answer(html)
  }
  const ask = (url, consulted) => confirmTime({ ...game, url }, consulted, { fetcher })
  assert.equal(await ask('https://a.com/bloqueada', ['https://b.com/caida', 'https://liga.com/real-madrid-getafe']), kickoff)
  opened.length = 0
  assert.equal(await ask('https://a.com/mueve', []), null)
  assert.deepEqual(opened, ['https://a.com/mueve'], 'it never follows a page into an internal address')
  opened.length = 0
  await ask('https://a.com/1', ['https://a.com/2', 'https://a.com/3', 'https://b.com/1', 'https://b.com/2', 'https://b.com/3', 'https://c.com/getafe', 'https://d.com/1'])
  assert.equal(opened.length, 5); assert.ok(opened.includes('https://c.com/getafe')); assert.equal(opened.filter(url => url.startsWith('https://a.com')).length, 2)
  // Una página que no contesta mantiene abierta la conexión. Aquí la reemplaza un reloj: sin nada pendiente, Node 22 daba la prueba por cortada.
  const silent = (_, { signal }) => new Promise((_, reject) => {
    const held = setTimeout(() => {}, 5000)
    signal.addEventListener('abort', () => { clearTimeout(held); reject(signal.reason) })
  })
  assert.equal(await confirmTime({ ...game, url: 'https://a.com/lenta' }, [], { waitMs: 20, fetcher: silent }), null)
})

test('without a page that confirms it, the person hears the day and not the hour', async () => {
  const usage = { input_tokens: 10, output_tokens: 10, input_tokens_details: { cached_tokens: 0 }, output_tokens_details: { reasoning_tokens: 0 } }
  const post = async ({ body }) => body.tools
    ? { status: 'completed', usage, output: [{ type: 'web_search_call', action: { sources: [{ url: 'https://www.liga.com/x' }] } }, { type: 'message', content: [{ type: 'output_text', text: JSON.stringify({ hallazgos: [{ pregunta: 1, hallazgo: 'Real Madrid juega contra Getafe, a las 15:15 h, en el Santiago Bernabéu.', fecha: game.date, hora: game.time, zona: game.zone, sitio: 'Liga', url: 'https://www.liga.com/x' }] }) }] }] }
    : { status: 'completed', usage, output_text: '{"busqueda":null}' }
  let told
  const look = async confirm => { const [found] = (await researchDay({ body: { userMemories: ['tema_real_madrid: Tema que sigues: Real Madrid (equipo)'], events: [] }, context: { todayISO: '2026-12-28', currentTime24: '09:00', tz: 'America/Santiago' }, country: 'CL', systemPrompt: '', model: 'gpt-5.6-luna', apiKey: 'offline-test', reqId: 'r', sensitive: /salud/, post, confirm })).findings; told = found.text; return found.when }
  assert.deepEqual(await look(async (asked, pages) => { assert.equal(asked.time, '15:15'); assert.deepEqual(pages, ['https://www.liga.com/x']); return kickoff }), { date: '2027-01-03', time: '12:15', page: { date: '2027-01-03', time: '15:15', zone: 'Europe/Madrid' } })
  assert.deepEqual(await look(async () => null), { date: '2027-01-03' })
  assert.equal(told, 'Real Madrid juega contra Getafe, en el Santiago Bernabéu.')
})
