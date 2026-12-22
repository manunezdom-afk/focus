// Dibuja los textos del tráiler como PNG con transparencia (uno por línea o por palabra) y guarda sus medidas en tex/textos.json.
// Los coloca y los anima post/montaje.py.
import { chromium } from 'playwright-core';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.dirname(fileURLToPath(import.meta.url)), A = path.join(root, '../trailer-2/assets'), OUT = path.join(root, 'tex/textos');
fs.rmSync(OUT, { recursive: true, force: true }); fs.mkdirSync(OUT, { recursive: true });
const uri = (f, m) => `data:${m};base64,${fs.readFileSync(path.join(A, f)).toString('base64')}`;
const fonts = [['Bold', 700], ['SemiBold', 600], ['Medium', 500]].map(([n, w]) => `@font-face{font-family:"Inter Display";font-weight:${w};src:url(${uri(`fonts/InterDisplay-${n}.woff2`, 'font/woff2')})}`).join('');
const FRASE = [['“mañana', 30.0], ['fútbol', 30.2], ['a', 30.45], ['las', 30.5], ['9', 30.6], ['de', 30.8], ['la', 30.85], ['noche', 30.95], ['y', 31.2], ['el', 31.25], ['miércoles', 31.35], ['cena', 31.6], ['con', 31.75], ['mi', 31.8], ['mamá', 31.9], ['a', 32.1], ['las', 32.15], ['8', 32.25], ['y', 32.4], ['media”', 32.45]];
// id: [entra, sale, renglones horizontal, renglones vertical, {h: [px, x, y, alineación], v: […]}] · x/y = punto de anclaje del bloque (centro vertical), en fracción del cuadro.
const T = {
  dia: [26.25, 29.2, ['Todo tu día,', 'de un vistazo.'], ['Todo tu día,', 'de un vistazo.'], { h: [226, 0.075, 0.46, 'left'], v: [116, 0.5, 0.165, 'center'] }],
  dilo: [33.12, 34.16, ['Dilo como', 'te salga.'], ['Dilo como', 'te salga.'], { h: [240, 0.535, 0.46, 'left'], v: [122, 0.5, 0.165, 'center'] }],
  agenda: [34.30, 35.42, ['Focus', 'lo agenda.'], ['Focus', 'lo agenda.'], { h: [240, 0.535, 0.46, 'left'], v: [122, 0.5, 0.165, 'center'] }],
  espacio: [35.80, 38.36, ['Encuentra el espacio.'], ['Encuentra', 'el espacio.'], { h: [204, 0.5, 0.15, 'center'], v: [122, 0.5, 0.175, 'center'] }],
  decides: [38.66, 39.92, ['Tú decides.'], ['Tú decides.'], { h: [240, 0.535, 0.47, 'left'], v: [126, 0.5, 0.165, 'center'] }],
  costumbres: [42.50, 44.36, ['Aprende tus costumbres.'], ['Aprende tus', 'costumbres.'], { h: [204, 0.5, 0.125, 'center'], v: [118, 0.5, 0.175, 'center'] }],
  recuerda: [45.40, 47.08, ['Te lo recuerda como un amigo.'], ['Te lo recuerda', 'como un amigo.'], { h: [176, 0.5, 0.13, 'center'], v: [108, 0.5, 0.165, 'center'] }],
  escribe: [47.70, 49.25, ['Y te escribe primero.'], ['Y te escribe', 'primero.'], { h: [176, 0.5, 0.13, 'center'], v: [108, 0.5, 0.165, 'center'] }],
  menos: [54.50, 56.88, ['Menos en la cabeza.'], ['Menos en', 'la cabeza.'], { h: [280, 0.5, 0.80, 'center'], v: [146, 0.5, 0.8, 'center'] }],
  todo: [60.12, 61.42, ['Todo en un solo lugar.'], ['Todo en un', 'solo lugar.'], { h: [190, 0.5, 0.865, 'center'], v: [122, 0.5, 0.8, 'center'] }],
  vida: [62.55, 65.30, ['Más en la vida.'], ['Más en', 'la vida.'], { h: [280, 0.5, 0.83, 'center'], v: [150, 0.5, 0.8, 'center'] }],
  lema: [67.50, 99, ['Menos en la cabeza. Más en la vida.'], ['Menos en la cabeza.', 'Más en la vida.'], { h: [120, 0.5, 0.683, 'center'], v: [76, 0.5, 0.645, 'center'] }, 500],
  gratis: [69.70, 99, ['Gratis · Empieza sin cuenta'], ['Gratis · Empieza sin cuenta'], { h: [66, 0.5, 0.892, 'center'], v: [44, 0.5, 0.815, 'center'] }, 500],
};
const VELO = { recuerda: { h: 0.45, v: 0.72 }, escribe: { h: 0.45, v: 0.72 }, costumbres: { h: 0.35, v: 0.2 } };   // cuánto se oscurece el fondo detrás de un texto
const CTA = { pronto: 'Muy pronto en el App Store', tienda: 'Descárgala en el App Store' };

const browser = await chromium.launch({ channel: 'chrome', headless: true }); const page = await browser.newPage();
await page.setContent(`<style>${fonts}</style><body></body>`); await page.evaluate(() => Promise.all([700, 600, 500].map((w) => document.fonts.load(`${w} 40px "Inter Display"`, 'áñ¿“'))));
const draw = (o) => page.evaluate((o) => {
  const f = `${o.w} ${o.px}px "Inter Display"`, c = document.createElement('canvas'), g = c.getContext('2d'); g.font = f; g.letterSpacing = `${o.px * o.track}px`; const m = g.measureText(o.s), pad = Math.ceil(o.px * 0.42);
  if (o.pill) { c.width = Math.ceil(m.width + o.px * 2.3) + 2 * pad; c.height = Math.ceil(o.px * 2.05) + 2 * pad; g.fillStyle = '#fff'; g.beginPath(); g.roundRect(pad, pad, c.width - 2 * pad, c.height - 2 * pad, (c.height - 2 * pad) / 2); g.fill(); g.font = f; g.letterSpacing = `${o.px * o.track}px`; g.textBaseline = 'alphabetic'; g.textAlign = 'center'; g.fillStyle = '#0B0E1A'; g.fillText(o.s, c.width / 2, c.height / 2 + o.px * 0.355); return { d: c.toDataURL('image/png').split(',')[1], w: c.width, h: c.height, pad, adv: m.width }; }
  c.width = Math.ceil(m.width) + 2 * pad; c.height = Math.ceil(o.px * 1.22) + 2 * pad; g.font = f; g.letterSpacing = `${o.px * o.track}px`; g.textBaseline = 'alphabetic'; g.fillStyle = '#fff'; g.fillText(o.s, pad, pad + o.px * 0.97); return { d: c.toDataURL('image/png').split(',')[1], w: c.width, h: c.height, pad, adv: m.width };
}, o);
const J = { h: {}, v: {} };
for (const F of ['h', 'v']) {
  const [W, H] = F === 'h' ? [3840, 2160] : [1080, 1920];
  const put = async (name, o) => { const r = await draw({ w: 600, track: -0.022, ...o }); fs.writeFileSync(path.join(OUT, `${F}_${name}.png`), Buffer.from(r.d, 'base64')); return { file: `textos/${F}_${name}.png`, w: r.w, h: r.h, pad: r.pad, adv: r.adv }; };
  for (const [id, [t0, t1, lh, lv, P, w = 600]] of Object.entries(T)) {
    const L = F === 'h' ? lh : lv, [px, ax, ay, al] = P[F], lead = px * 1.10, out = [];
    for (let i = 0; i < L.length; i++) { const r = await put(`${id}${i}`, { s: L[i], px, w }); const x = al === 'left' ? ax * W - r.pad : ax * W - r.adv / 2 - r.pad; const y = ay * H + (i - L.length / 2) * lead - r.pad - px * 0.06; if (al === 'center' && (x + r.pad < W * 0.03 || r.adv > W * 0.94)) console.log('OJO: no cabe', F, id, i, Math.round(r.adv)); out.push({ ...r, x: Math.round(x), y: Math.round(y), t: t0 + i * 0.10 }); }
    J[F][id] = { t0, t1, px, items: out, ...(VELO[id] && { velo: VELO[id][F] }) };
  }
  // Dictado: palabra por palabra.
  const px = F === 'h' ? 150 : 74, rows = F === 'h' ? [[0, 2], [2, 8], [8, 12], [12, 15], [15, 20]] : [[0, 2], [2, 8], [8, 13], [13, 20]], top = F === 'h' ? 0.075 : 0.105, gap = px * 0.27, items = [];
  for (let r = 0; r < rows.length; r++) {
    const w = []; for (let i = rows[r][0]; i < rows[r][1]; i++) w.push([await put(`p${i}`, { s: FRASE[i][0], px }), FRASE[i][1]]);
    const ancho = w.reduce((a, [q]) => a + q.adv, 0) + gap * (w.length - 1); let x = F === 'h' ? W * 0.575 - (r ? 0 : px * 0.40) : W / 2 - ancho / 2; if (x < W * 0.03 || x + ancho > W * 0.97) console.log('OJO: dictado ancho', F, r, Math.round(x), Math.round(ancho));
    for (const [q, t] of w) { items.push({ ...q, x: Math.round(x - q.pad), y: Math.round(top * H + r * px * 1.22 - q.pad), t }); x += q.adv + gap; }
  }
  J[F].palabras = { t0: 30, t1: 32.92, px, items, palabras: true };
  for (const [k, s] of Object.entries(CTA)) { const q = F === 'h' ? 92 : 58, r = await put(`cta_${k}`, { s, px: q, pill: true, track: -0.015 }); J[F][`cta_${k}`] = { t0: 68.95, t1: 99, px: q, items: [{ ...r, x: Math.round(W / 2 - r.w / 2), y: Math.round((F === 'h' ? 0.795 : 0.742) * H - r.h / 2), t: 68.95 }], final: k }; }
}
fs.writeFileSync(path.join(root, 'tex/textos.json'), JSON.stringify(J, null, 1)); console.log('textos:', fs.readdirSync(OUT).length, 'imágenes'); await browser.close();
