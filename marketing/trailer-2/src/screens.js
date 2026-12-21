// Texturas: capturas reales de la app, más tres lienzos armados con textos reales:
// la hoja de voz (con la frase del guion), la pantalla de bloqueo y los días de «Tus costumbres».
import * as THREE from 'three';

const UI = (w, px) => `${w} ${px}px system-ui, -apple-system, "SF Pro Display"`;
export const PHRASE = [['mañana', 22.0], ['fútbol', 22.2], ['a', 22.45], ['las', 22.5], ['9', 22.6], ['de', 22.8], ['la', 22.85], ['noche', 22.95], ['y', 23.2], ['el', 23.25], ['miércoles', 23.35], ['cena', 23.6], ['con', 23.75], ['mi', 23.8], ['mamá', 23.9], ['a', 24.1], ['las', 24.15], ['8', 24.25], ['y', 24.4], ['media', 24.45]];

export function buildScreens(raw, renderer) {
  const aniso = renderer.capabilities.getMaxAnisotropy();
  const tex = (src) => { const t = src instanceof HTMLCanvasElement ? new THREE.CanvasTexture(src) : new THREE.Texture(src); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = aniso; t.generateMipmaps = true; t.minFilter = THREE.LinearMipmapLinearFilter; t.needsUpdate = true; return t; };
  const canvas = (w, h, draw) => { const c = document.createElement('canvas'); c.width = w; c.height = h; draw(c.getContext('2d'), w, h); return c; };
  const rr = (g, x, y, w, h, r) => { g.beginPath(); g.roundRect(x, y, w, h, r); };
  const T = Object.fromEntries(Object.entries(raw).map(([k, v]) => [k, tex(v)]));

  // Hoja de voz: la captura real con Hoy detrás y la frase del guion en su cuadro.
  T.voz = (n) => {
    T._voz ??= {};
    return (T._voz[n] ??= tex(canvas(1320, 2868, (g) => {
      g.drawImage(raw['d-hoy'], 0, 0); g.fillStyle = 'rgba(3,5,10,.56)'; g.fillRect(0, 0, 1320, 2868);
      g.save(); rr(g, 24, 1451, 1272, 1393, 88); g.clip(); g.drawImage(raw['d-voz'], 0, 0);
      const px = (x, y) => { const d = g.getImageData(x, y, 1, 1).data; return `rgb(${d[0]},${d[1]},${d[2]})`; };
      const box = px(1100, 2345); g.fillStyle = box; g.fillRect(118, 2280, 1060, 132);
      const l = g.createLinearGradient(330, 0, 990, 0); l.addColorStop(0, px(330, 2655)); l.addColorStop(1, px(990, 2655)); g.fillStyle = l; g.fillRect(330, 2618, 660, 74);
      g.restore();
      g.font = UI(500, 50); g.fillStyle = '#F0F3FC'; g.textBaseline = 'middle';
      let s = PHRASE.slice(0, n).map((w) => w[0]).join(' '); while (g.measureText(s).width > 1020) s = '…' + s.replace(/^…?\S+\s*/, '');
      g.fillText(s, 138, 2347);
    })));
  };

  // Pantalla de bloqueo propia: sin fondos de Apple, con el aviso real de la app.
  const icon = (g, x, y, s) => { g.save(); rr(g, x, y, s, s, s * 0.23); g.clip(); g.drawImage(raw.icon, x, y, s, s); g.restore(); };
  T.lock = tex(canvas(1320, 2868, (g, w, h) => {
    const b = g.createLinearGradient(0, 0, 0, h); b.addColorStop(0, '#0B1230'); b.addColorStop(0.55, '#0A0E1F'); b.addColorStop(1, '#130C2A'); g.fillStyle = b; g.fillRect(0, 0, w, h);
    for (const [x, y, r, c] of [[180, 900, 1100, 'rgba(58,92,232,.55)'], [1240, 1750, 1000, 'rgba(126,72,220,.50)'], [500, 2700, 800, 'rgba(48,80,220,.32)']]) { const q = g.createRadialGradient(x, y, 0, x, y, r); q.addColorStop(0, c); q.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = q; g.fillRect(0, 0, w, h); }
    g.lineWidth = 5; for (const [a, c] of [[0.66, 'rgba(167,187,255,.30)'], [-0.66, 'rgba(195,180,255,.30)']]) { g.strokeStyle = c; g.beginPath(); g.ellipse(660, 1500, 900, 470, a, 0, 7); g.stroke(); }
    g.fillStyle = '#000'; rr(g, 472, 42, 376, 110, 55); g.fill();
    g.textAlign = 'center'; g.fillStyle = 'rgba(214,222,255,.92)'; g.font = UI(600, 66); g.fillText('Lunes, 21 de diciembre', 660, 340);
    g.font = UI(600, 380); g.letterSpacing = '-6px'; g.fillText('14:50', 660, 700); g.letterSpacing = '0px';
  }));
  const NW = 1200, NH = 344;
  T.aviso = tex(canvas(NW, NH, (g) => {
    const b = g.createLinearGradient(0, 0, NW, NH); b.addColorStop(0, '#26304F'); b.addColorStop(1, '#2C2650'); g.fillStyle = b; g.fillRect(0, 0, NW, NH);
    icon(g, 44, 108, 128); g.textBaseline = 'alphabetic'; g.fillStyle = '#FFFFFF'; g.font = UI(600, 52); g.fillText('En 10 minutos', 212, 104);
    g.fillStyle = 'rgba(220,226,250,.62)'; g.font = UI(400, 42); g.textAlign = 'right'; g.fillText('Ahora', NW - 48, 102); g.textAlign = 'left';
    g.fillStyle = '#EDF0FF'; g.font = UI(400, 51); g.fillText('Recuerda que a las 15:00 tienes que', 212, 188); g.fillText('ir a buscar a tu hermano.', 212, 258);
  }));

  // Días de la cuadrícula de costumbres: normal, con «Entrenar» y el que falta.
  const DW = 300, DH = 300, dias = [[30, 1, 2, 3, 4, 5, 6], [7, 8, 9, 10, 11, 12, 13], [14, 15, 16, 17, 18, 19, 20], [21, 22, 23, 24, 25, 26, 27]];
  const day = (n, mode) => canvas(DW, DH, (g) => {
    const b = g.createLinearGradient(0, 0, DW, DH);
    if (mode === 'on') { b.addColorStop(0, '#1E6A54'); b.addColorStop(1, '#174A52'); } else if (mode === 'miss') { b.addColorStop(0, '#26345F'); b.addColorStop(1, '#33285F'); } else { b.addColorStop(0, '#151C30'); b.addColorStop(1, '#141827'); }
    g.fillStyle = b; g.fillRect(0, 0, DW, DH);
    g.fillStyle = mode ? '#fff' : 'rgba(200,210,240,.72)'; g.font = UI(600, 78); g.fillText(String(n), 32, 104);
    if (mode === 'on') { g.font = UI(600, 46); g.fillStyle = '#C9F5E2'; g.fillText('Entrenar', 32, 212); g.font = UI(500, 40); g.fillStyle = 'rgba(201,245,226,.75)'; g.fillText('19:00', 32, 262); }
    if (mode === 'miss') { g.font = UI(600, 120); g.fillStyle = '#C3CEFF'; g.textAlign = 'center'; g.fillText('?', DW / 2 + 40, 250); }
  });
  T.day = {}; dias.forEach((r, i) => r.forEach((n, j) => { T.day[`${i}${j}`] = tex(day(n, '')); if (!j) T.day[`${i}x`] = tex(day(n, i < 3 ? 'on' : 'miss')); }));

  // Botón final.
  T.cta = (s) => tex(canvas(1500, 230, (g, w, h) => { const b = g.createLinearGradient(0, 0, w, 0); b.addColorStop(0, '#3355CE'); b.addColorStop(1, '#6C50D0'); g.fillStyle = b; g.fillRect(0, 0, w, h); g.fillStyle = '#fff'; g.font = '600 92px "Inter Display"'; g.letterSpacing = '-1.5px'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(s, w / 2, h / 2 + 4); }));
  return T;
}
