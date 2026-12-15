// Renderiza el tráiler cuadro a cuadro y lo une con la música.
//   python3 music.py && node render.cjs            → out/focus-trailer.mp4 (1080p, 30 fps)
//   BITRATE=3900k node render.cjs                  → dos pasadas, unos 28 MB (para compartir)
//   FPS=60 node render.cjs                         → más fluido, tarda el doble
// Requiere Playwright (Chromium) y ffmpeg. Las fuentes Inter e Inter Display deben estar instaladas.
const { chromium } = require('playwright');
const { pathToFileURL } = require('node:url');
const { execFileSync } = require('node:child_process');
const path = require('node:path');
const fs = require('node:fs');
const os = require('node:os');

const FPS = +(process.env.FPS || 30), WORKERS = +(process.env.WORKERS || 4), CRF = process.env.CRF || '24';
const FROM = +(process.env.FROM || 0), TO = +(process.env.TO || 55);
const out = path.join(__dirname, 'out');
const frames = process.env.FRAMES || fs.mkdtempSync(path.join(os.tmpdir(), 'focus-trailer-'));
fs.mkdirSync(out, { recursive: true }); fs.mkdirSync(frames, { recursive: true });

(async () => {
  const first = Math.round(FROM * FPS), last = Math.round(TO * FPS), total = last - first;
  let done = 0;
  const t0 = Date.now();
  await Promise.all([...Array(WORKERS)].map(async (_, w) => {
    const browser = await chromium.launch();
    const page = await browser.newPage({ viewport: { width: 1920, height: 1080 }, deviceScaleFactor: 1 });
    page.on('pageerror', (e) => console.error('error:', e.message));
    await page.goto(pathToFileURL(path.join(__dirname, 'trailer.html')).href + '?render=1');
    await page.evaluate(() => document.fonts.ready);
    for (let f = first + w; f < last; f += WORKERS) {
      await page.evaluate((t) => window.seek(t), f / FPS);
      await page.screenshot({ path: path.join(frames, String(f - first).padStart(5, '0') + '.png') });
      if (++done % 150 === 0) console.log(`${done}/${total} cuadros · ${((Date.now() - t0) / 1000).toFixed(0)} s`);
    }
    await browser.close();
  }));
  const mp4 = path.join(out, process.env.NAME || 'focus-trailer.mp4');
  const audio = path.join(out, 'musica.wav');
  const args = ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(frames, '%05d.png')];
  if (fs.existsSync(audio)) args.push('-ss', String(FROM), '-i', audio, '-c:a', 'aac', '-b:a', '256k', '-shortest');
  const video = ['-c:v', 'libx264', '-preset', 'slow', '-pix_fmt', 'yuv420p', '-profile:v', 'high', '-x264-params', 'aq-mode=3',
    '-color_primaries', 'bt709', '-color_trc', 'bt709', '-colorspace', 'bt709', '-movflags', '+faststart'];
  if (process.env.BITRATE) {            // dos pasadas: tamaño de archivo predecible (BITRATE=3900k ≈ 28 MB)
    const log = path.join(frames, 'x264');
    execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(frames, '%05d.png'), ...video,
      '-b:v', process.env.BITRATE, '-pass', '1', '-passlogfile', log, '-an', '-f', 'null', '/dev/null'], { stdio: 'inherit' });
    args.push(...video, '-b:v', process.env.BITRATE, '-pass', '2', '-passlogfile', log, mp4);
  } else args.push(...video, '-crf', CRF, mp4);
  execFileSync('ffmpeg', args, { stdio: 'inherit' });
  console.log('listo:', mp4, (fs.statSync(mp4).size / 1e6).toFixed(1) + ' MB', '· cuadros en', frames);
})();
