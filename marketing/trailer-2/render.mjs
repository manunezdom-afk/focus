// Renderiza el tráiler con el Chrome instalado (WebGL en la GPU) y lo une con la música.
//
//   node render.mjs                         out/focus-trailer-4k.mp4 (3840×2160, 60 fps)
//   node render.mjs --size=1080x1920 …      versión vertical
//   node render.mjs --stills=1.5,12,30      hoja de cuadros sueltos en out/hoja.jpg
//
// Opciones: --fps=60 --samples=1 (multiplica las submuestras) --from=0 --to=64 --out=archivo --end=pronto
//           --workers=1 --crf=15 --cols=4 --video-only
import { chromium } from 'playwright-core';
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const root = path.dirname(fileURLToPath(import.meta.url)), out = path.join(root, 'out');
fs.mkdirSync(out, { recursive: true });
const arg = (k, d) => { const a = process.argv.find((x) => x.startsWith(`--${k}=`)); return a ? a.slice(k.length + 3) : process.argv.includes(`--${k}`) ? true : d; };
const [W, H] = arg('size', arg('stills') ? '960x540' : '3840x2160').split('x').map(Number);
const FPS = +arg('fps', 60), FROM = +arg('from', 0), TO = +arg('to', 64), Q = +arg('samples', 1), CRF = arg('crf', '15');
const END = arg('end', 'store');
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.jpg': 'image/jpeg', '.png': 'image/png', '.woff2': 'font/woff2' };

const server = http.createServer((q, r) => {
  const f = path.join(root, decodeURIComponent(new URL(q.url, 'http://x').pathname));
  if (!f.startsWith(root) || !fs.existsSync(f)) { r.writeHead(404).end(); return; }
  r.writeHead(200, { 'content-type': MIME[path.extname(f)] ?? 'application/octet-stream' }); fs.createReadStream(f).pipe(r);
}).listen(0, '127.0.0.1');
await new Promise((ok) => server.once('listening', ok));
const base = `http://127.0.0.1:${server.address().port}/index.html?w=${W}&h=${H}&fps=${FPS}&q=${Q}&end=${END}`;

const browser = await chromium.launch({ channel: 'chrome', headless: true, args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist', '--disable-frame-rate-limit'] });
async function open() {
  const page = await browser.newPage({ viewport: { width: 640, height: 360 } });
  page.on('pageerror', (e) => { console.error('error:', e.message); });
  page.on('console', (m) => { if (['error', 'warning'].includes(m.type())) console.error(m.type() + ':', m.text().slice(0, 900)); });
  await page.goto(base); await page.waitForFunction(() => window.ready || window.failed, null, { timeout: 60000 });
  return page;
}
const grab = (page, t, n, type = 'image/jpeg', q = 0.985) => page.evaluate(async ([t, n, type, q]) => window.grab(t, n, type, q), [t, n, type, q]).then((s) => Buffer.from(s, 'base64'));
// Si la GPU se queda sin memoria, Chrome pierde el contexto y todo sale negro: se abre otra página y se repite el cuadro.
async function safeGrab(slot, t, n) {
  for (let i = 0; ; i++) {
    try { return await Promise.race([grab(slot.page, t, n), new Promise((_, no) => setTimeout(() => no(new Error('sin respuesta en 60 s')), 60000).unref())]); }
    catch (e) { if (i >= 4) throw e; console.log(`cuadro ${n}: ${e.message.split('\n')[0]} · reintento ${i + 1}`); await slot.page.close().catch(() => {}); slot.page = await open(); }
  }
}
const ff = (args) => spawn('ffmpeg', ['-y', '-hide_banner', '-loglevel', 'error', ...args], { stdio: ['pipe', 'inherit', 'inherit'] });
const done = (p) => new Promise((ok, no) => p.on('close', (c) => (c ? no(new Error('ffmpeg ' + c)) : ok())));

if (arg('stills')) {
  const ts = String(arg('stills')).split(',').map(Number), cols = +arg('cols', 4), page = await open();
  const file = path.join(out, arg('out', 'hoja.jpg')), rows = Math.ceil(ts.length / cols);
  const p = ff(['-f', 'image2pipe', '-c:v', 'mjpeg', '-framerate', '1', '-i', '-', '-vf', `tile=${cols}x${rows}:padding=6:color=0x444444`, '-frames:v', '1', '-q:v', '3', file]);
  const t0 = Date.now(); for (const t of ts) p.stdin.write(await grab(page, t, Math.round(t * FPS)));
  p.stdin.end(); await done(p); console.log(file, `${ts.length} cuadros, ${((Date.now() - t0) / ts.length).toFixed(0)} ms c/u`);
} else {
  const a = Math.round(FROM * FPS), b = Math.round(TO * FPS), workers = +arg('workers', 1), pages = await Promise.all([...Array(workers)].map(open));
  const file = path.join(out, arg('out', 'focus-trailer-4k.mp4')), wav = path.join(out, 'musica.wav'), sound = fs.existsSync(wav) && !arg('video-only');
  const p = ff(['-f', 'image2pipe', '-c:v', 'mjpeg', '-framerate', String(FPS), '-i', '-', ...(sound ? ['-ss', String(FROM), '-t', String(TO - FROM), '-i', wav, '-c:a', 'aac', '-b:a', '320k'] : []),
    '-vf', 'scale=in_range=pc:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p', '-c:v', 'libx264', '-preset', arg('preset', 'medium'), '-crf', CRF, '-x264-params', 'aq-mode=3:aq-strength=0.9:deblock=-1,-1',
    '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-color_range', 'tv', '-movflags', '+faststart', file]);
  const t0 = Date.now(), buf = new Map(); let next = a, write = a, wake = [];
  const flush = async () => { while (buf.has(write)) { const d = buf.get(write); buf.delete(write); write++; if (!p.stdin.write(d)) await new Promise((ok) => p.stdin.once('drain', ok)); } wake.splice(0).forEach((w) => w()); };
  let chain = Promise.resolve();
  await Promise.all(pages.map(async (page) => {
    const slot = { page };
    while (next < b) {
      const f = next++; buf.set(f, await safeGrab(slot, f / FPS, f)); chain = chain.then(flush);
      while (buf.size > 24) await new Promise((ok) => wake.push(ok));
      if ((f - a) % 300 === 299) { const s = (Date.now() - t0) / 1000, n = f - a + 1; console.log(`${n}/${b - a} · ${s.toFixed(0)} s · faltan ${((s / n) * (b - a - n)).toFixed(0)} s`); }
    }
  }));
  await chain; p.stdin.end(); await done(p); console.log(file, `${((Date.now() - t0) / 1000).toFixed(0)} s`);
}
await browser.close(); server.close();
