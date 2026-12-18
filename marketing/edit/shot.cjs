// Captura cuadros sueltos para revisar:  node shot.cjs <carpeta> 6.4 8.2 12.8 …
// Con MOSAICO=1 los une en una sola imagen (mosaico.png) para verlos de un vistazo.
const { chromium } = require('playwright');
const { pathToFileURL } = require('node:url');
const { execFileSync } = require('node:child_process');
const path = require('node:path');
const fs = require('node:fs');
(async () => {
  const [dir, ...times] = process.argv.slice(2);
  fs.mkdirSync(dir, { recursive: true });
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: 1 });
  page.on('console', (m) => { if (m.type() === 'error') console.error('consola:', m.text()); });
  page.on('pageerror', (e) => console.error('error:', e.message));
  await page.goto(pathToFileURL(path.join(__dirname, 'edit.html')).href + (process.env.RENDER ? '?render=1' : '?shot=1'));
  await page.evaluate(() => window.READY);
  const files = [];
  for (const t of times) {
    await page.evaluate((x) => window.seek(x), +t);
    const f = path.join(dir, `t${(+t).toFixed(2).padStart(5, '0')}.png`);
    await page.screenshot({ path: f }); files.push(f);
  }
  await browser.close();
  if (process.env.MOSAICO && files.length > 1) {
    const cols = Math.min(files.length, +(process.env.COLS || 6)), rows = Math.ceil(files.length / cols);
    const args = ['-y', '-loglevel', 'error'];
    files.forEach((f) => args.push('-i', f));
    const lay = files.map((_, i) => `${(i % cols) * 360}_${Math.floor(i / cols) * 640}`).join('|');
    args.push('-filter_complex', files.map((_, i) => `[${i}:v]scale=360:640[v${i}]`).join(';') + ';' + files.map((_, i) => `[v${i}]`).join('') + `xstack=inputs=${files.length}:layout=${lay}:fill=black`, path.join(dir, 'mosaico.png'));
    execFileSync('ffmpeg', args, { stdio: 'inherit' });
    console.log('mosaico:', path.join(dir, 'mosaico.png'), `${cols}×${rows}`);
  }
})();
