// Renderiza el edit vertical (1080×1920) y lo une con la música.
//   python3 music.py && node render.cjs      → out/focus-edit.mp4 (60 fps, desenfoque de movimiento)
//   SCALE=0.5 FPS=30 SUB=1 node render.cjs   → borrador rápido a 540×960
//   FROM=6 TO=9 node render.cjs              → solo un tramo
// Cada cuadro final es el promedio de SUB capturas repartidas en la mitad del intervalo
// (obturador de 180°): eso da desenfoque de movimiento real en los latigazos de cámara.
// La separación de color, el resplandor, el grano y el etalonaje los pone ffmpeg.
// Requiere Playwright (Chromium), ffmpeg y las fuentes Inter e Inter Display instaladas.
const { chromium } = require('playwright');
const { pathToFileURL } = require('node:url');
const { spawn, execFileSync } = require('node:child_process');
const path = require('node:path');
const fs = require('node:fs');
const os = require('node:os');

const FPS = +(process.env.FPS || 60), SUB = +(process.env.SUB || 3), SHUTTER = +(process.env.SHUTTER || 0.5);
const WORKERS = +(process.env.WORKERS || 4), SCALE = +(process.env.SCALE || 1), CRF = process.env.CRF || '17';
const FROM = +(process.env.FROM || 0), TO = +(process.env.TO || 23.2), DROP = 6.4;
const out = path.join(__dirname, 'out');
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'focus-edit-'));
fs.mkdirSync(out, { recursive: true });

(async () => {
  const first = Math.round(FROM * FPS), last = Math.round(TO * FPS), total = last - first;
  const split = new Float32Array(total);
  let done = 0;
  const t0 = Date.now();
  const per = Math.ceil(total / WORKERS);
  const segs = await Promise.all([...Array(WORKERS)].map(async (_, w) => {
    const a = first + w * per, b = Math.min(last, a + per);
    if (a >= b) return null;
    const seg = path.join(tmp, `seg${w}.mkv`);
    const vf = SUB > 1 ? ['-vf', `tmix=frames=${SUB},select='not(mod(n+1\\,${SUB}))',setpts=N/(${FPS}*TB)`] : [];
    const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS * SUB), '-c:v', 'png', '-i', '-',
      ...vf, '-r', String(FPS), '-c:v', 'libx264rgb', '-preset', 'ultrafast', '-crf', '0', seg], { stdio: ['pipe', 'inherit', 'inherit'] });
    const closed = new Promise((res, rej) => ff.on('close', (c) => (c ? rej(new Error('ffmpeg ' + c)) : res())));
    const browser = await chromium.launch();
    const page = await browser.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: SCALE });
    page.on('pageerror', (e) => console.error('error:', e.message));
    await page.goto(pathToFileURL(path.join(__dirname, 'edit.html')).href + '?render=1');
    await page.evaluate(() => window.READY);
    for (let f = a; f < b; f++) {
      for (let j = 0; j < SUB; j++) {
        const s = await page.evaluate((t) => window.seek(t), (f + (j * SHUTTER) / SUB) / FPS);
        split[f - first] = Math.max(split[f - first], s);
        const png = await page.screenshot({ type: 'png' });
        if (!ff.stdin.write(png)) await new Promise((r) => ff.stdin.once('drain', r));
      }
      if (++done % 120 === 0) console.log(`${done}/${total} cuadros · ${((Date.now() - t0) / 1000).toFixed(0)} s`);
    }
    await browser.close();
    ff.stdin.end(); await closed;
    return seg;
  }));

  // Separación de color: un valor por cuadro, enviado a rgbashift con sendcmd
  const cmds = path.join(tmp, 'split.cmd'), list = path.join(tmp, 'segs.txt');
  let prev = -1; const lines = [];
  split.forEach((v, i) => { const px = Math.round(v * SCALE); if (px !== prev) { lines.push(`${(i / FPS).toFixed(5)} rgbashift rh ${px}, rgbashift bh ${-px};`); prev = px; } });
  fs.writeFileSync(cmds, lines.join('\n') + '\n');
  fs.writeFileSync(list, segs.filter(Boolean).map((s) => `file '${s}'`).join('\n') + '\n');

  const d = Math.max(0, DROP - FROM).toFixed(3);       // el etalonaje cambia en el drop
  const post = [
    'format=gbrp', `sendcmd=f=${cmds}`, 'rgbashift=rh=0:bh=0:edge=smear', 'split[a][b]',
  ].join(',') + `;[b]gblur=sigma=${(26 * SCALE).toFixed(1)},lutrgb=r='clip((val-56)*1.5,0,255)':g='clip((val-56)*1.5,0,255)':b='clip((val-56)*1.5,0,255)'[glow]`
    + `;[a][glow]blend=all_mode=screen:all_opacity=0.42,`
    + `eq=saturation=0.8:contrast=1.04:enable='lt(t,${d})',eq=saturation=1.14:contrast=1.07:enable='gte(t,${d})',`
    + `noise=c0s=7:c0f=t+u,scale=out_color_matrix=bt709:out_range=tv,format=yuv420p[v]`;
  const mp4 = path.join(out, process.env.NAME || 'focus-edit.mp4');
  const audio = path.join(out, 'musica.wav');
  const args = ['-y', '-loglevel', 'error', '-f', 'concat', '-safe', '0', '-r', String(FPS), '-i', list];
  if (fs.existsSync(audio)) args.push('-ss', String(FROM), '-i', audio);
  args.push('-filter_complex', `[0:v]${post}`, '-map', '[v]');
  if (fs.existsSync(audio)) args.push('-map', '1:a', '-c:a', 'aac', '-b:a', '256k', '-shortest');
  args.push('-c:v', 'libx264', '-preset', 'slow', '-crf', CRF, '-profile:v', 'high', '-x264-params', 'aq-mode=3',
    '-color_primaries', 'bt709', '-color_trc', 'bt709', '-colorspace', 'bt709', '-movflags', '+faststart', mp4);
  execFileSync('ffmpeg', args, { stdio: 'inherit' });
  fs.rmSync(tmp, { recursive: true, force: true });
  console.log('listo:', mp4, (fs.statSync(mp4).size / 1e6).toFixed(1) + ' MB ·', ((Date.now() - t0) / 1000).toFixed(0), 's');
})();
