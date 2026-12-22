// Dibuja en Chrome las texturas que usa Blender: notas manuscritas, avisos, dictado, días y títulos.
// Salen a tex/ (no se sube a git: se regenera con «npm run tex»).
import { chromium } from 'playwright-core';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.dirname(fileURLToPath(import.meta.url)), A = path.join(root, '../trailer-2/assets'), OUT = path.join(root, 'tex');
fs.mkdirSync(OUT, { recursive: true });
const only = process.argv[2];
const uri = (f, m) => `data:${m};base64,${fs.readFileSync(path.join(A, f)).toString('base64')}`;
const imgs = Object.fromEntries(['d-hoy', 'd-voz'].map((k) => [k, uri(`screens/${k}.jpg`, 'image/jpeg')])); imgs.icon = uri('icon.jpg', 'image/jpeg');
const fonts = [['Bold', 700], ['SemiBold', 600], ['Medium', 500]].map(([n, w]) => `@font-face{font-family:"Inter Display";font-weight:${w};src:url(${uri(`fonts/InterDisplay-${n}.woff2`, 'font/woff2')})}`).join('');

const browser = await chromium.launch({ channel: 'chrome', headless: true });
const page = await browser.newPage();
page.on('pageerror', (e) => console.error('error:', e.message)); page.on('console', (m) => m.type() === 'error' && console.error(m.text()));
await page.setContent(`<style>${fonts}</style><body></body>`);
await page.evaluate(async (imgs) => {
  await Promise.all([700, 600, 500].map((w) => document.fonts.load(`${w} 40px "Inter Display"`, 'áñ¿')));
  window.I = {}; for (const [k, v] of Object.entries(imgs)) { const i = new Image(); i.src = v; await i.decode(); I[k] = i; }
  window.C = (w, h, d) => { const c = document.createElement('canvas'); c.width = w; c.height = h; const g = c.getContext('2d'); d(g, w, h); return c; };
  window.rr = (g, x, y, w, h, r) => { g.beginPath(); g.roundRect(x, y, w, h, r); };
  window.UI = (w, px) => `${w} ${px}px system-ui, -apple-system`;
  window.rnd = (s) => () => { s |= 0; s = (s + 0x6d2b79f5) | 0; let t = Math.imul(s ^ (s >>> 15), 1 | s); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
  window.icon = (g, x, y, s) => { g.save(); rr(g, x, y, s, s, s * 0.23); g.clip(); g.drawImage(I.icon, x, y, s, s); g.restore(); };
}, imgs);

const save = async (name, fn, arg, type = 'image/png') => {
  if (only && !name.startsWith(only)) return;
  const b64 = await page.evaluate(async ([src, arg, type]) => { const c = (0, eval)(`(${src})`)(arg); return c.toDataURL(type, 0.95).split(',')[1]; }, [fn.toString(), arg, type]);
  fs.writeFileSync(path.join(OUT, name), Buffer.from(b64, 'base64')); console.log(name, (b64.length * 0.75 / 1024).toFixed(0) + ' KB');
};

/* ── Notas de papel: 16 notas manuscritas en una sola imagen ── */
const NOTES = [
  ['Llamar\nal banco', 0], ['Dentista\nmartes 16:00', 1], ['¿Pagué\nla luz?', 2], ['¡Cumple\nde mamá!', 3],
  ['Informe para\nel viernes', 0], ['Comprar\npan y leche', 1], ['Responder\na Ana', 0], ['Renovar el\npasaporte', 2],
  ['Entrenar\n19:00', 3], ['Cita médica\nlunes 9:30', 0], ['Devolver\nlos libros', 1], ['Regalo\nde Diego', 0],
  ['Reunión\n11:30', 2], ['¡No\nolvidar!', 0], ['Estudiar\npara el\nexamen', 1], ['Comprar\nlos pasajes', 0],
];
await save('notas.png', (N) => C(4096, 4096, (g) => {
  const S = 1024, r = rnd(11), pap = ['#F4F1E8', '#F2E6A6', '#DCE4F6', '#F3F0EA'], ink = ['#1B2233', '#22315F', '#1D1D22', '#7A1F2B'];
  const F = ['"Bradley Hand"', '"Noteworthy"', '"Bradley Hand"', '"Noteworthy"'];
  N.forEach(([txt, k], i) => {
    const x = (i % 4) * S, y = Math.floor(i / 4) * S; g.save(); g.beginPath(); g.rect(x, y, S, S); g.clip(); g.translate(x, y);
    g.fillStyle = pap[k]; g.fillRect(0, 0, S, S);
    // Luz desigual, fibras y la franja del adhesivo.
    const l = g.createLinearGradient(0, 0, S, S); l.addColorStop(0, 'rgba(255,255,255,.28)'); l.addColorStop(1, 'rgba(40,36,60,.12)'); g.fillStyle = l; g.fillRect(0, 0, S, S);
    const ad = g.createLinearGradient(0, 0, 0, 170); ad.addColorStop(0, 'rgba(60,50,40,.13)'); ad.addColorStop(1, 'rgba(60,50,40,0)'); g.fillStyle = ad; g.fillRect(0, 0, S, 170);
    for (let q = 0; q < 1500; q++) { g.strokeStyle = r() < 0.5 ? 'rgba(255,255,255,.10)' : 'rgba(70,60,50,.07)'; g.lineWidth = 0.6 + r() * 1.6; const a = r() * 6.28, fx = r() * S, fy = r() * S, L = 5 + r() * 26; g.beginPath(); g.moveTo(fx, fy); g.lineTo(fx + Math.cos(a) * L, fy + Math.sin(a) * L); g.stroke(); }
    const lines = txt.split('\n'), f = F[(i + (i >> 2)) % 4]; let px = 250; g.font = `bold ${px}px ${f}`;
    while (Math.max(...lines.map((s) => g.measureText(s).width)) > 840) { px -= 4; g.font = `bold ${px}px ${f}`; }
    px = Math.min(px, lines.length > 2 ? 205 : 235); g.font = `bold ${px}px ${f}`; g.fillStyle = ink[Math.floor(r() * 3)]; g.globalAlpha = 0.93;
    g.translate(S / 2, S / 2 + 20); g.rotate((r() - 0.5) * 0.09); g.textAlign = 'center'; g.textBaseline = 'middle';
    const lh = px * 1.12; lines.forEach((s, q) => { g.save(); g.translate((r() - 0.5) * 40, (q - (lines.length - 1) / 2) * lh); g.rotate((r() - 0.5) * 0.03); g.fillText(s, 0, 0); g.restore(); });
    if (i % 3 === 0) { g.strokeStyle = ink[3]; g.lineWidth = 11; g.lineCap = 'round'; const w = 300, yy = lines.length * lh * 0.5 + 34; g.beginPath(); g.moveTo(-w, yy); g.bezierCurveTo(-w * 0.3, yy - 24, w * 0.3, yy + 24, w, yy - 8); g.stroke(); }
    g.restore();
  });
}), NOTES);

/* ── Dictado: una imagen por palabra ── */
const PHRASE = 'mañana fútbol a las 9 de la noche y el miércoles cena con mi mamá a las 8 y media'.split(' ');
for (let n = 0; n <= PHRASE.length; n++) await save(`voz_${String(n).padStart(2, '0')}.jpg`, ([n, P]) => C(1320, 2868, (g) => {
  g.drawImage(I['d-hoy'], 0, 0); g.fillStyle = 'rgba(3,5,10,.56)'; g.fillRect(0, 0, 1320, 2868);
  g.save(); rr(g, 24, 1451, 1272, 1393, 88); g.clip(); g.drawImage(I['d-voz'], 0, 0);
  const px = (x, y) => { const d = g.getImageData(x, y, 1, 1).data; return `rgb(${d[0]},${d[1]},${d[2]})`; };
  g.fillStyle = px(1100, 2345); g.fillRect(118, 2280, 1060, 132);
  const l = g.createLinearGradient(330, 0, 990, 0); l.addColorStop(0, px(330, 2655)); l.addColorStop(1, px(990, 2655)); g.fillStyle = l; g.fillRect(330, 2618, 660, 74); g.restore();
  g.font = UI(500, 50); g.fillStyle = '#F0F3FC'; g.textBaseline = 'middle';
  let s = P.slice(0, n).join(' '); while (g.measureText(s).width > 1020) s = '…' + s.replace(/^…?\S+\s*/, ''); g.fillText(s, 138, 2347);
}), [n, PHRASE], 'image/jpeg');

/* ── Pantalla bloqueada (sin fondos de Apple) y avisos ── */
const BANNER = (g, x, y, W, H, a, b, now) => {
  g.save(); rr(g, x, y, W, H, 76); g.clip(); const q = g.createLinearGradient(x, y, x + W, y + H); q.addColorStop(0, '#2A3458'); q.addColorStop(1, '#322B59'); g.fillStyle = q; g.fillRect(x, y, W, H);
  icon(g, x + 44, y + (H - 128) / 2, 128); g.textBaseline = 'alphabetic'; g.fillStyle = '#fff'; g.font = UI(600, 52); g.fillText(a, x + 212, y + (H - 344) / 2 + 104);
  g.fillStyle = 'rgba(220,226,250,.62)'; g.font = UI(400, 42); g.textAlign = 'right'; g.fillText(now, x + W - 48, y + (H - 344) / 2 + 102); g.textAlign = 'left';
  g.fillStyle = '#EDF0FF'; g.font = UI(400, 51); b.forEach((s, i) => g.fillText(s, x + 212, y + (H - 344) / 2 + 188 + 70 * i)); g.restore();
};
await page.evaluate((s) => { window.BANNER = (0, eval)(`(${s})`); }, BANNER.toString());
const A1 = ['En 10 minutos', ['Recuerda que a las 15:00 tienes que', 'ir a buscar a tu hermano.']], A2 = ['Focus', ['¿Cómo te fue en el examen? Cuéntame', 'cómo saliste.']];
await save('aviso1.png', (a) => C(1200, 344, (g, w, h) => BANNER(g, 0, 0, w, h, a[0], a[1], 'Ahora')), A1);
await save('aviso2.png', (a) => C(1200, 344, (g, w, h) => BANNER(g, 0, 0, w, h, a[0], a[1], 'Ahora')), A2);
const LOCK = (g, w, h, hora) => {
  const b = g.createLinearGradient(0, 0, 0, h); b.addColorStop(0, '#0B1230'); b.addColorStop(0.55, '#0A0E1F'); b.addColorStop(1, '#130C2A'); g.fillStyle = b; g.fillRect(0, 0, w, h);
  for (const [x, y, r, c] of [[180, 900, 1100, 'rgba(58,92,232,.60)'], [1240, 1750, 1000, 'rgba(126,72,220,.55)'], [500, 2700, 800, 'rgba(48,80,220,.36)']]) { const q = g.createRadialGradient(x, y, 0, x, y, r); q.addColorStop(0, c); q.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = q; g.fillRect(0, 0, w, h); }
  g.lineWidth = 5; for (const [a, c] of [[0.66, 'rgba(167,187,255,.34)'], [-0.66, 'rgba(195,180,255,.34)']]) { g.strokeStyle = c; g.beginPath(); g.ellipse(660, 1500, 900, 470, a, 0, 7); g.stroke(); }
  g.fillStyle = '#000'; rr(g, 472, 42, 376, 110, 55); g.fill();
  g.textAlign = 'center'; g.fillStyle = 'rgba(214,222,255,.94)'; g.font = UI(600, 66); g.fillText('Lunes, 21 de diciembre', 660, 340);
  g.font = UI(600, 380); g.letterSpacing = '-6px'; g.fillText(hora, 660, 700); g.letterSpacing = '0px'; g.textAlign = 'left';
};
await page.evaluate((s) => { window.LOCK = (0, eval)(`(${s})`); }, LOCK.toString());
await save('lock0.jpg', () => C(1320, 2868, (g, w, h) => LOCK(g, w, h, '14:50')), null, 'image/jpeg');
await save('lock3.jpg', () => C(1320, 2868, (g, w, h) => LOCK(g, w, h, '18:30')), null, 'image/jpeg');
await save('lock1.jpg', (a) => C(1320, 2868, (g, w, h) => { LOCK(g, w, h, '14:50'); BANNER(g, 60, 2040, 1200, 344, a[0], a[1], 'Ahora'); }), A1, 'image/jpeg');
await save('lock2.jpg', (a) => C(1320, 2868, (g, w, h) => { LOCK(g, w, h, '18:30'); BANNER(g, 60, 2040, 1200, 344, a[0], a[1], 'Ahora'); }), A2, 'image/jpeg');

/* ── Números de los días para la ciudad del calendario (8×4) ── */
await save('dias.png', () => C(2048, 1024, (g) => { g.fillStyle = '#000'; g.fillRect(0, 0, 2048, 1024); g.fillStyle = '#fff'; g.font = '600 130px "Inter Display"'; g.textAlign = 'center'; g.textBaseline = 'middle'; for (let i = 0; i < 31; i++) g.fillText(String(i + 1), (i % 8) * 256 + 128, Math.floor(i / 8) * 256 + 134); }));
await browser.close();
