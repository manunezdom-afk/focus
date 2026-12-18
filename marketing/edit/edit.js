/* Focus — edit vertical (9:16). Igual que el tráiler, toda la animación es una función
   pura del tiempo: seek(t) deja el cuadro exactamente como debe verse en el segundo t.
   Eso permite renderizar con varias muestras por cuadro (desenfoque de movimiento real).
   Pulso: 150 BPM (0,4 s por tiempo, 1,6 s por compás). El drop cae en el segundo 6,4. */
'use strict';
const BEAT = 0.4, BAR = 1.6, DROP = 6.4, DUR = 23.2;
const B = (n, beats = 0) => DROP + (n - 1) * BAR + beats * BEAT;   // compás n (1…) del drop + tiempos
const QS = new URLSearchParams(location.search), RENDER = QS.has('render');
const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => [...r.querySelectorAll(s)];
const els = (t) => (typeof t === 'string' ? $$(t) : Array.isArray(t) ? t : [t]);

/* ── Curvas ── */
function bez(x1, y1, x2, y2) {
  const cx = 3 * x1, bx = 3 * (x2 - x1) - cx, ax = 1 - cx - bx;
  const cy = 3 * y1, by = 3 * (y2 - y1) - cy, ay = 1 - cy - by;
  return (x) => {
    if (x <= 0) return 0; if (x >= 1) return 1;
    let u = x;
    for (let i = 0; i < 6; i++) {
      const f = ((ax * u + bx) * u + cx) * u - x, d = (3 * ax * u + 2 * bx) * u + cx;
      if (Math.abs(d) < 1e-6) break; u -= f / d;
    }
    return ((ay * u + by) * u + cy) * u;
  };
}
const E = {
  lin: (u) => u, out: bez(0.16, 1, 0.3, 1), io: bez(0.65, 0, 0.35, 1), soft: bez(0.25, 0.1, 0.25, 1),
  in: bez(0.6, 0, 0.9, 0.5), spring: bez(0.3, 1.6, 0.5, 1), hard: bez(0.8, 0, 0.2, 1),
};
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const lerp = (a, b, u) => a + (b - a) * u;
const DEF = { o: 1, s: 1 };

/* ── Motor de claves (el mismo del tráiler) ── */
const STATE = new Map();
const hooks = [];
function st(el) { let s = STATE.get(el); if (!s) { s = { el, tr: {}, n: 0 }; STATE.set(el, s); } return s; }
function key(target, prop, t, v, ease) {
  t = Math.round(t * 1e5) / 1e5;                    // 6,4 + 0,68 no debe caer una milésima antes o después que 7,08
  for (const el of els(target)) { const s = st(el); (s.tr[prop] ??= []).push({ t, v, ease, n: s.n++ }); }
}
function tw(target, props, t0, dur, ease = E.out) {
  for (const p in props) { key(target, p, t0, props[p][0], 'hold'); key(target, p, t0 + dur, props[p][1], ease); }
}
function to(target, props, t0, dur, ease = E.io) {
  for (const p in props) { key(target, p, t0, undefined, 'hold'); key(target, p, t0 + dur, props[p], ease); }
}
function set(target, props, t0) { for (const p in props) key(target, p, t0, props[p], 'hold'); }
function finalize() {
  for (const s of STATE.values()) for (const p in s.tr) {
    const a = s.tr[p].sort((x, y) => x.t - y.t || x.n - y.n);
    a.forEach((k, i) => { if (k.ease === 'hold' && a[i + 1] && a[i + 1].ease !== 'hold' && a[i + 1].n !== k.n + 1) console.error('solape', s.el.id || s.el.className, p, k.t, a[i + 1].t); });
    let prev = DEF[p] ?? 0;
    for (const k of a) { if (k.v === undefined) k.v = prev; prev = k.v; }
  }
}
function val(a, t) {
  if (t <= a[0].t) return a[0].v;
  const L = a.length - 1;
  if (t >= a[L].t) return a[L].v;
  let i = 0; while (i < L && a[i + 1].t <= t) i++;
  const A = a[i], Bk = a[i + 1];
  if (Bk.ease === 'hold') return A.v;
  return A.v + (Bk.v - A.v) * Bk.ease((t - A.t) / (Bk.t - A.t));
}
const TF = ['x', 'y', 'z', 'rx', 'ry', 'rz', 's'];
function apply(t) {
  for (const s of STATE.values()) {
    const v = {}; let hasT = false;
    for (const p in s.tr) { v[p] = val(s.tr[p], t); if (TF.includes(p)) hasT = true; }
    const css = s.el.style;
    if ('o' in v) { css.opacity = v.o.toFixed(4); css.visibility = v.o < 0.002 ? 'hidden' : 'visible'; }
    if (hasT) {
      css.transform = `translate3d(${(v.x || 0).toFixed(2)}px,${(v.y || 0).toFixed(2)}px,${(v.z || 0).toFixed(2)}px)`
        + (v.rx ? ` rotateX(${v.rx.toFixed(3)}deg)` : '') + (v.ry ? ` rotateY(${v.ry.toFixed(3)}deg)` : '')
        + (v.rz ? ` rotateZ(${v.rz.toFixed(3)}deg)` : '') + (v.s !== undefined && v.s !== 1 ? ` scale(${v.s.toFixed(4)})` : '');
    }
    if ('b' in v) css.filter = v.b > 0.05 ? `blur(${v.b.toFixed(2)}px)` : 'none';
    for (const p in v) if (p.startsWith('--')) css.setProperty(p, v[p].toFixed(4));
  }
  for (const h of hooks) h(t);
}

/* ── Texto ── */
function splitWords(el) {
  const out = [];
  for (const node of [...el.childNodes]) {
    if (node.nodeType !== 3) continue;
    const frag = document.createDocumentFragment();
    node.textContent.split(/(\s+)/).forEach((part) => {
      if (!part) return;
      if (/^\s+$/.test(part)) { frag.append(' '); return; }
      const w = document.createElement('span'); w.className = 'w'; w.textContent = part; frag.append(w); out.push(w);
    });
    node.replaceWith(frag);
  }
  return out;
}
function reveal(sel, tIn, tOut, { stagger = 0.1, dur = 0.9, outDur = 0.4 } = {}) {
  const el = $(sel), ws = splitWords(el);
  set(el, { o: 0 }, 0); set(el, { o: 1 }, tIn);
  ws.forEach((w, i) => {
    const t = tIn + i * stagger;
    set(w, { o: 0, y: 30, b: 14 }, 0);
    tw(w, { o: [0, 1], y: [30, 0], b: [14, 0] }, t, dur, E.out);
    if (tOut != null) to(w, { o: 0, b: 12, y: -8 }, tOut, outDur, E.in);
  });
  if (tOut != null) set(el, { o: 0 }, tOut + outDur);
}
/* Palabra que entra de golpe: grande → su tamaño, en un par de cuadros */
function slam(sel, tIn, tOut, from = 1.55, dur = 0.2) {
  set(sel, { o: 0, s: 1 }, 0); set(sel, { o: 1 }, tIn);
  tw(sel, { s: [from, 1] }, tIn, dur, E.out);
  to(sel, { s: 1.04 }, tIn + dur, Math.max(0.05, tOut - tIn - dur), E.lin);
  set(sel, { o: 0 }, tOut);
}
const fadeIn = (sel, t, d = 0.6, extra = {}) => { set(sel, { o: 0 }, 0); tw(sel, { o: [0, 1], ...extra }, t, d, E.out); };
const fadeOut = (sel, t, d = 0.4) => to(sel, { o: 0 }, t, d, E.soft);

/* ── La marca orbital ── */
function lens(a, b, n = 96, p = 1.55) {
  const pts = [];
  for (let i = 0; i < n; i++) {
    const th = (i / n) * Math.PI * 2, c = Math.cos(th), s = Math.sin(th);
    pts.push([a * Math.sign(c) * Math.abs(c) ** (2 / p), b * Math.sign(s) * Math.abs(s) ** (2 / p)]);
  }
  return pts;
}
const pathOf = (pts) => 'M' + pts.map((q) => q[0].toFixed(2) + ' ' + q[1].toFixed(2)).join('L') + 'Z';
$('.back').innerHTML = '<i class="cambump"></i><svg class="mark" viewBox="-50 -50 100 100"></svg>';
let gid = 0;
for (const svg of $$('svg.mark')) {
  const id = 'mg' + gid++;
  svg.innerHTML = `<defs><linearGradient id="${id}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#9BB3FF"/><stop offset="1" stop-color="#CDB9FF"/></linearGradient></defs>`
    + `<path d="${pathOf(lens(27, 41))}" stroke="url(#${id})"/><path d="${pathOf(lens(41, 28))}" stroke="url(#${id})" opacity=".82"/>`;
  svg.style.strokeLinejoin = 'round';
}
$('#orb').style.strokeWidth = 6.5;

/* ── iPhone: canto de titanio con tiras en 3D ── */
(function rim() {
  const phone = $('#phone'), W = 860, H = 1804, R = 136, D = 88, N = 14, pts = [];
  const arc = (cx, cy, a0) => { for (let i = 0; i <= N; i++) { const a = a0 + (i / N) * Math.PI / 2; pts.push([cx + R * Math.cos(a), cy + R * Math.sin(a)]); } };
  arc(W / 2 - R, -H / 2 + R, -Math.PI / 2); arc(W / 2 - R, H / 2 - R, 0); arc(-W / 2 + R, H / 2 - R, Math.PI / 2); arc(-W / 2 + R, -H / 2 + R, Math.PI);
  const mix = (c1, c2, u) => `rgb(${c1.map((c, i) => Math.round(lerp(c, c2[i], u))).join(',')})`;
  for (let i = 0; i < pts.length; i++) {
    const A = pts[i], Bp = pts[(i + 1) % pts.length], dx = Bp[0] - A[0], dy = Bp[1] - A[1], L = Math.hypot(dx, dy);
    if (L < 0.01) continue;
    const phi = Math.atan2(dy, dx), nx = dy / L, ny = -dx / L;
    const lum = clamp(0.62 * Math.abs(nx) + 0.38 * (0.5 - 0.5 * ny));
    const d = document.createElement('div'); d.className = 'strip';
    d.style.cssText = `width:${(L + 1.2).toFixed(2)}px;height:${D}px;left:${(W / 2 + (A[0] + Bp[0]) / 2 - (L + 1.2) / 2).toFixed(2)}px;top:${(H / 2 + (A[1] + Bp[1]) / 2 - D / 2).toFixed(2)}px;`
      + `transform:rotateZ(${phi}rad) rotateX(90deg);`
      + `background:linear-gradient(180deg,${mix([70, 74, 86], [214, 218, 228], lum)} 0%,${mix([22, 24, 30], [132, 137, 150], lum)} 9%,${mix([34, 36, 44], [168, 173, 186], lum)} 50%,${mix([22, 24, 30], [132, 137, 150], lum)} 91%,${mix([70, 74, 86], [214, 218, 228], lum)} 100%)`;
    phone.append(d);
  }
  phone.style.transform = 'scale3d(.5,.5,.5)';
})();
const shade = document.createElement('div'); shade.className = 'shade a'; shade.id = 'shade'; $('.screen').append(shade);

/* ── Contenido de las pantallas ── */
const TASKS = [
  ['Entregar el informe', 'Viernes'], ['Llamar a mamá', 'Hoy'], ['Estudiar economía', 'Hoy'],
  ['Pagar el internet', 'Hoy · prioridad alta'], ['Regalo para Sofi', 'Sábado'], ['Renovar el pasaporte', 'Sin fecha'],
];
const ROWS = TASKS.map(([title, meta]) => {
  const r = document.createElement('div'); r.className = 'row a';
  r.innerHTML = `<span class="chk"><svg viewBox="0 0 26 26" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="M8 13.4l3.4 3.4 6.8-7.4"/></svg></span><span class="rt"><b>${title}</b><i>${meta}</i></span>`;
  $('#rows').append(r); return r;
});
const ROW_Y = (i) => 314 + 71 * i;                 // centro de cada fila, en puntos de pantalla
const DAYS = [
  ['lun', 14, 'Hoy', [['10:30', 'Reunión de equipo'], ['13:30', 'Almuerzo con Dani'], ['21:00', 'Fútbol']]],
  ['mar', 15, 'Mañana', [['10:00', 'Dentista'], ['15:00', 'Clase de economía']]],
  ['mié', 16, null, []],
  ['jue', 17, 'Jueves', [['16:00', 'Presentación'], ['18:30', 'Estudiar con Paula']]],
  ['vie', 18, 'Viernes', [['12:00', 'Entrega del informe'], ['20:30', 'Cena con Sofi']]],
  ['sáb', 19, null, []], ['dom', 20, null, []],
];
const CHIPS = [], PANELS = {};
DAYS.forEach(([d, n, title, evs], i) => {
  const c = document.createElement('div'); c.className = 'chip'; c.innerHTML = `<i>${d}</i><b>${n}</b>`; $('#chips').append(c); CHIPS.push(c);
  if (!title) return;
  const p = document.createElement('div'); p.className = 'day a';
  p.innerHTML = `<b>${title}</b>` + evs.map(([h, tt]) => `<div class="ev"><span class="evt">${h}</span><span class="evn">${tt}</span></div>`).join('');
  $('#days').append(p); PANELS[i] = p;
});

/* ════════════════ CÁMARA ════════════════ */
const rig = $('#rig');
/* Encuadre: lleva el punto (sx, sy) de la pantalla del teléfono al punto (X, Y) del lienzo, a escala s */
const focus = (sx, sy, s, X = 540, Y = 960) => ({ x: X - 540 - s * (sx - 201), y: Y - 960 - s * (sy - 437), s });
const pose = (t, p) => set(rig, { x: 0, y: 0, rx: 0, ry: 0, rz: 0, s: 1, ...p }, t);
/* Golpes: sacudida, empujón de zoom, separación de color y (a veces) destello blanco */
const HITS = [];
const hit = (t, k = 1, o = {}) => HITS.push({ t, sh: k, pu: k, rgb: k, fl: 0, ...o });
/* Bombos del drop: los mismos pasos que music.py (semicorcheas 0, 6 y 10 de cada compás) */
const KICKS = [];
for (let n = 1; n <= 6; n++) [0, 6, 10].forEach((stp) => KICKS.push(B(n) + stp * 0.1));
const pulse = (t, tau = 0.13) => { let p = 0; for (const k of KICKS) if (t >= k && t - k < 0.9) p = Math.max(p, Math.exp(-(t - k) / tau)); return p; };

const scene = (id, a, b) => { set(id, { o: 0 }, 0); set(id, { o: 1 }, a); set(id, { o: 0 }, b); };
const tap = $('#tap');
set(tap, { o: 0, x: 0, y: 0, s: 0.6 }, 0);
function tapAt(t, x, y, d = 0.3) {
  set(tap, { x, y }, t - 0.02);
  tw(tap, { o: [0, 1], s: [1.25, 0.82] }, t, 0.07, E.out);
  to(tap, { o: 0, s: 1.5 }, t + 0.08, d - 0.1, E.out);
}
function check(i, t, d = 0.3) { set(ROWS[i], { '--c': 0 }, 0); tw(ROWS[i], { '--c': [0, 1] }, t, d, E.out); }
/* Qué pantalla se ve en cada momento (corte en seco) */
const SCREENS = [[0, 'hoy']];
const screen = (t, name) => SCREENS.push([t, name]);
const screenAt = (t) => { let n = 'hoy'; for (const [tt, nm] of SCREENS) if (t >= tt) n = nm; return n; };
const sheet = (t, up) => { set('#dim', { o: up ? 1 : 0 }, t); set('#sheet', { y: up ? 0 : 540 }, t); };
sheet(0, false);

/* ════════════════ LÍNEA DE TIEMPO ════════════════ */

/* ── Intro (0 – 6,4 s): cámara lenta, franjas de cine ── */
set('#black', { o: 1 }, 0); to('#black', { o: 0 }, 0.05, 0.6, E.soft);
set('#barT', { y: 0 }, 0); set('#barB', { y: 0 }, 0);
set('#lpBlue', { o: 0, x: 0, y: 0 }, 0); set('#lpIris', { o: 0, x: 0, y: 0 }, 0);
tw('#lpBlue', { o: [0, 0.4] }, 0.2, 3, E.soft); tw('#lpIris', { o: [0, 0.34] }, 1.0, 3, E.soft);
tw('#lpBlue', { x: [0, 120], y: [0, 160] }, 0, DUR, E.lin); tw('#lpIris', { x: [0, -120], y: [0, -160] }, 0, DUR, E.lin);

scene('#s1', 0, 3.7);
fadeIn('#slate1', 0.35, 0.8); fadeOut('#slate1', 2.9, 0.4);
const THOUGHTS = [
  [0.50, 'entregar el informe', -150, -590, -80, 58, '', 0],
  [0.85, 'llamar a mamá', 220, 320, -220, 62, 'iris', 0],
  [1.15, 'el dentista… ¿cuándo era?', -110, 480, -40, 54, '', 0],
  [1.45, 'estudiar economía', 230, -500, -300, 60, 'blue', 2],
  [1.75, 'pagar el internet', -250, 640, -150, 54, '', 0],
  [2.00, 'regalo para Sofi', -310, -480, -420, 60, '', 3],
  [2.20, 'renovar el pasaporte', 190, 600, 60, 52, 'iris', 3],
  [2.40, '¿mandé ese correo?', 280, -650, 120, 54, '', 4],
  [2.58, 'fútbol a las 21:00', -330, 350, -500, 62, 'blue', 2],
  [2.74, 'comprar pan', 340, 200, -380, 56, '', 4],
];
THOUGHTS.forEach(([t0, text, x, y, z, size, cls, blur]) => {
  const d = document.createElement('div'); d.className = 'th a ' + cls; d.textContent = text; d.style.fontSize = size + 'px';
  $('#cloud').append(d);
  const op = blur > 2 ? 0.6 : 0.9;
  set(d, { o: 0, x, y, z, b: blur + 10 }, 0);
  tw(d, { o: [0, op], b: [blur + 10, blur] }, t0, Math.min(0.6, 3.04 - t0), E.out);
  tw(d, { z: [z - 30, z + 70] }, t0, 3.05 - t0, E.lin);
  to(d, { z: z + 760, o: 0, b: blur + 16 }, 3.05, 0.6, E.in);       // se van hacia la cámara
});
reveal('#h1', 1.5, 2.95);

/* El teléfono sale de la oscuridad */
scene('#s3', 3.2, B(9));
set('#glow', { o: 0, s: 1 }, 0); tw('#glow', { o: [0, 0.45] }, 3.4, 2, E.soft);
set('#shade', { o: 0.9 }, 0); tw('#shade', { o: [0.9, 0.66] }, 3.2, 2.4, E.lin);
set(rig, { o: 0, x: 0, y: 40, s: 1.2, rx: 8, ry: -62, rz: -2 }, 0);
tw(rig, { o: [0, 1] }, 3.2, 1.3, E.soft);
tw(rig, { ry: [-62, -24], rx: [8, 4], s: [1.2, 1.4], y: [40, 0] }, 3.2, 2.4, E.lin);
set('#glare', { '--g': -30 }, 0); tw('#glare', { '--g': [-25, 135] }, 3.6, 2.0, E.io);
reveal('#h2', 4.25, 5.3, { dur: 0.7, outDur: 0.28 });
/* Tartamudeo antes del drop: la pantalla se enciende a golpes cada vez más seguidos */
[[5.6, 1.5, -20], [5.8, 1.62, -16], [6.0, 1.74, -12], [6.1, 1.84, -9], [6.2, 1.94, -6]].forEach(([t, s, ry], i) => {
  set(rig, { s, ry }, t); set('#shade', { o: 0 }, t); set('#shade', { o: 0.72 }, t + 0.05);
  hit(t, 0.35 + 0.1 * i, { fl: 0.25 });
});
set('#black', { o: 1 }, 6.26); set('#black', { o: 0 }, DROP);

/* ── Compás 1 (6,4 s): DROP · «FOCUS» detrás del teléfono ── */
to('#barT', { y: -260 }, DROP, 0.28, E.out); to('#barB', { y: 260 }, DROP, 0.28, E.out);
set('#lpBlue', { o: 1 }, DROP); set('#lpIris', { o: 0.95 }, DROP);
set('#glow', { o: 1 }, DROP); set('#shade', { o: 0 }, DROP);
hit(DROP, 1.6, { fl: 1 });
pose(DROP, { y: 150, s: 2.3, ry: -32, rx: 6, rz: -4 });
to(rig, { s: 1.2 }, DROP, 0.3, E.out); to(rig, { s: 1.27 }, DROP + 0.3, 1.2, E.lin); to(rig, { s: 2.4 }, DROP + 1.5, 0.1, E.in);
/* velocidad: deriva lenta y latigazo justo antes de cada tiempo */
to(rig, { ry: -23 }, DROP, 0.28, E.lin); to(rig, { ry: 27, rz: 4 }, DROP + 0.28, 0.12, E.io);
to(rig, { ry: 19 }, DROP + 0.4, 0.28, E.lin); to(rig, { ry: -25, rz: -3 }, DROP + 0.68, 0.12, E.io);
to(rig, { ry: -17 }, DROP + 0.8, 0.28, E.lin); to(rig, { ry: 21, rz: 3 }, DROP + 1.08, 0.12, E.io);
to(rig, { ry: 13 }, DROP + 1.2, 0.4, E.lin);
set('#glare', { '--g': -30 }, DROP); tw('#glare', { '--g': [-25, 135] }, DROP + 0.1, 1.3, E.io);

set('#giant', { o: 0, s: 1 }, 0); set('#giant', { o: 1 }, DROP);
tw('#giant', { s: [1.5, 1] }, DROP, 0.26, E.out); to('#giant', { s: 1.06 }, DROP + 0.26, 1.34, E.lin);
set('#giant', { o: 0 }, B(2));
set('#capTop', { o: 0 }, 0); set('#capTop', { o: 1 }, B(1, 1)); set('#capTop', { o: 0 }, B(2));
set('.marq', { o: 0 }, 0); set('.marq', { o: 1 }, DROP); set('.marq', { o: 0 }, B(2));

/* golpes de bombo y palmas de los compases 1 a 6 */
for (let n = 1; n <= 6; n++) {
  if (n > 1) hit(B(n), 1.1, { fl: n === 5 ? 0.9 : 0.3 });
  hit(B(n) + 0.6, 0.45); hit(B(n) + 1.0, 0.55);
  hit(B(n) + 0.4, 0.22, { sh: 0.1 }); hit(B(n) + 1.2, 0.22, { sh: 0.1 });
}

/* ── Compás 2 (8,0 s): «DILO.» · dictado ── */
const t2 = B(2);
sheet(t2, true); set('#shade', { o: 0 }, t2);
pose(t2, { ...focus(201, 610, 2.0, 540, 1180), ry: 16, rx: 5, rz: -4 });
to(rig, { ry: 11 }, t2, 0.68, E.lin); to(rig, { ry: -13, rz: 3 }, t2 + 0.68, 0.12, E.io); to(rig, { ry: -8 }, t2 + 0.8, 0.8, E.lin);
to(rig, { s: 2.14 }, t2, 1.6, E.lin);
const WORDS = [[t2, 'Mañana'], [t2 + 0.2, ' tengo'], [t2 + 0.4, ' dentista'], [t2 + 0.6, ' a las'], [t2 + 0.8, ' 10:00']];
set('#vt1', { o: 1 }, 0); set('#vt1', { o: 0 }, t2 + 0.95);
set('#vt2', { o: 0 }, 0); set('#vt2', { o: 1 }, t2 + 0.95);
tapAt(t2 + 1.2, 317, 737);
set('#go', { s: 1 }, 0); tw('#go', { s: [1, 0.9] }, t2 + 1.2, 0.08, E.out); to('#go', { s: 1 }, t2 + 1.3, 0.2, E.spring);
to('#sheet', { y: 540 }, t2 + 1.32, 0.26, E.in); to('#dim', { o: 0 }, t2 + 1.32, 0.26, E.io);
slam('#wDilo', t2, B(3));
set('#wSalga', { o: 0, y: 0 }, 0); tw('#wSalga', { o: [0, 1], y: [26, 0] }, t2 + 0.4, 0.3, E.out); set('#wSalga', { o: 0 }, B(3));

/* ── Compás 3 (9,6 s): «HILANTE LO ORDENA.» ── */
const t3 = B(3);
sheet(t3, false);
set('#starter', { o: 1 }, 0); set('#starter', { o: 0 }, t3);
set('#hc2', { o: 0 }, 0); set('#pl', { o: 0, '--ph': 0 }, 0); set('.hstack', { '--h': 22 }, 0);
set('#hc', { o: 0, y: 0, s: 1 }, 0); tw('#hc', { o: [0, 1], y: [34, 0], s: [0.88, 1] }, t3, 0.34, E.spring);
set('#man', { o: 0, y: 0 }, 0); tw('#man', { o: [0, 1], y: [30, 0] }, t3 + 0.4, 0.3, E.spring);
pose(t3, { ...focus(201, 440, 1.9, 540, 1300), ry: -15, rx: 5, rz: 3 });
to(rig, { ry: -10 }, t3, 0.68, E.lin); to(rig, { ry: 12, rz: -2 }, t3 + 0.68, 0.12, E.io); to(rig, { ry: 8 }, t3 + 0.8, 0.4, E.lin);
to(rig, { s: 1.98 }, t3, 1.2, E.lin);
/* giro completo: a mitad de vuelta, con el dorso hacia la cámara, cambia la pantalla */
to(rig, { ry: 360, rz: 0, rx: 3, x: 0, y: 130, s: 1.3 }, t3 + 1.2, 0.4, E.io);
screen(t3 + 1.4, 'pend');
slam('#wHil', t3, t3 + 1.2); slam('#wOrd', t3 + 0.8, t3 + 1.2, 1.4, 0.16);
hit(t3 + 0.8, 0.5);

/* ── Compás 4 (11,2 s): todo lo pendiente entra al teléfono ── */
const t4 = B(4);
pose(t4, { x: 0, y: 130, s: 1.3, ry: -9, rx: 3 });
to(rig, { ry: 9 }, t4, 1.2, E.lin);
to(rig, { ...focus(130, ROW_Y(1), 2.75, 480, 1060), ry: 14, rx: 4, rz: -3 }, t4 + 1.2, 0.4, E.in);
const FLY = ['entregar el informe', 'llamar a mamá', 'estudiar economía', 'pagar el internet', 'regalo para Sofi', 'renovar el pasaporte'];
FLY.forEach((text, i) => {
  const d = document.createElement('div'); d.className = 'th a'; d.textContent = text; $('#fly').append(d);
  const tl = t4 + i * 0.2, side = i % 2 ? 1 : -1, ty = 130 + 1.3 * (ROW_Y(i) - 437);
  set(d, { o: 0, x: 0, y: 0, s: 1 }, 0);
  tw(d, { o: [0, 1] }, tl - 0.2, 0.05, E.lin);
  tw(d, { x: [side * 900, -40], y: [ty + side * 90, ty], s: [1.1, 0.4] }, tl - 0.2, 0.2, E.in);
  set(d, { o: 0 }, tl);
  set(ROWS[i], { o: 0, s: 1 }, 0); tw(ROWS[i], { o: [0, 1], s: [1.12, 1] }, tl, 0.16, E.out);
  if (i % 2) hit(tl, 0.3, { sh: 0.2 });
});
set('#count', { o: 0 }, 0); set('#count', { o: 1 }, t4); set('#count', { o: 0 }, t4 + 1.2);

/* ── Compás 5 (12,8 s): «UNA · COSA · A LA · VEZ.» · una tarea hecha por tiempo ── */
const t5 = B(5);
[1, 3, 2, 4].forEach((i, k) => {
  const t = t5 + k * BEAT, sgn = k % 2 ? -1 : 1;
  pose(t, { ...focus(130, ROW_Y(i), 2.75, 480, 1060), ry: 14 * sgn, rx: 4, rz: -3 * sgn });
  to(rig, { s: 2.95, ry: 9 * sgn }, t, BEAT, E.lin);
  tapAt(t, 49, ROW_Y(i)); check(i, t + 0.02, 0.22);
  if (k) hit(t, 0.8);
});
const BEATWORDS = [[t5, 'UNA'], [t5 + 0.4, 'COSA'], [t5 + 0.8, 'A LA'], [t5 + 1.2, 'VEZ.']];

/* ── Compás 6 (14,4 s): la semana, un día por tiempo ── */
const t6 = B(6);
screen(t6, 'agenda');
const WEEK = [[0, 'LUN', -18], [1, 'MAR', 16], [3, 'JUE', -14], [4, 'VIE', 18]];
CHIPS.forEach((c) => set(c, { '--on': 0 }, 0)); Object.values(PANELS).forEach((p) => set(p, { o: 0, y: 0 }, 0));
pose(t6, { y: 150, s: 1.2, ry: -18, rx: 5, rz: -2 });
WEEK.forEach(([i, , ry], k) => {
  const t = t6 + k * BEAT, next = WEEK[k + 1];
  set(CHIPS[i], { '--on': 1 }, t); tw(PANELS[i], { o: [0, 1], y: [22, 0] }, t, 0.16, E.out);
  if (next) { set(CHIPS[i], { '--on': 0 }, t + BEAT); set(PANELS[i], { o: 0 }, t + BEAT); }
  to(rig, { ry: ry * 0.72 }, t, 0.28, E.lin);
  if (next) to(rig, { ry: next[2], rz: next[2] > 0 ? 2 : -2 }, t + 0.28, 0.12, E.io);
  if (k) { tapAt(t, 47 + i * 62, 349); hit(t, 0.7); }
});
to(rig, { s: 1.26 }, t6, 1.6, E.lin);
set('#giant', { o: 1 }, t6); set('#giant', { o: 0 }, B(7));
WEEK.forEach((_, k) => { tw('#giant', { s: [1.3, 1] }, t6 + k * BEAT, 0.18, E.out); });
set('#capTop', { o: 1 }, t6); set('#capTop', { o: 0 }, B(7));
set('.marq', { o: 1 }, t6); set('.marq', { o: 0 }, B(7));

/* ── Compás 7 (16,0 s): las cuatro pestañas, cortes cada vez más rápidos ── */
const t7 = B(7);
const TABCUT = [['hoy', 'HOY', 14], ['pend', 'PENDIENTES', -15], ['agenda', 'AGENDA', 13], ['hoy', 'HILANTE', -14]];
TABCUT.forEach(([scr, , ry], k) => {
  const t = t7 + k * 0.2;
  screen(t, scr);
  if (k === 3) { sheet(t, true); pose(t, { ...focus(201, 560, 1.75, 540, 1240), ry, rx: 4, rz: 3 }); }
  else pose(t, { y: 190, s: 1.5, ry, rx: 4, rz: ry > 0 ? -3 : 3 });
  to(rig, { s: k === 3 ? 1.86 : 1.6 }, t, 0.2, E.lin);
  hit(t, 0.75, { fl: k === 0 ? 0.5 : 0 });
});
[[t7 + 0.8, 201, 495, 3.3, 10], [t7 + 0.9, 181, 455, 2.9, -12], [t7 + 1.0, 201, 349, 2.7, 12], [t7 + 1.1, 150, 420, 2.5, -10]].forEach(([t, sx, sy, s, ry], k) => {
  screen(t, ['hoy', 'hoy', 'agenda', 'pend'][k]);
  sheet(t, k === 0);
  pose(t, { ...focus(sx, sy, s), ry, rx: 4, rz: -ry / 4 });
  to(rig, { s: s + 0.14 }, t, 0.1, E.lin);
  hit(t, 0.5);
});
/* último tiempo: zoom que atraviesa la pantalla hasta el blanco */
const tz = t7 + 1.2;
screen(tz, 'pend');
pose(tz, { y: 60, s: 1.25, ry: -6, rx: 2 });
to(rig, { ...focus(150, ROW_Y(0), 5.2), rz: 9, ry: 0 }, tz, 0.4, E.in);
const TABWORDS = TABCUT.map(([, w], k) => [t7 + k * 0.2, w]);

/* ── Compás 8 (17,6 s): silencio · «DE PENDIENTE A HECHO.» ── */
const t8 = B(8);
hit(t8, 1.5, { fl: 1 });
[1, 2, 3, 4, 5].forEach((i) => set(ROWS[i], { o: 0 }, t8));
pose(t8, { y: 262, s: 1.28, ry: -12, rx: 4 });
to(rig, { ry: 8, s: 1.35 }, t8, 1.6, E.lin);
set('#lpBlue', { o: 0.7 }, t8); set('#lpIris', { o: 0.65 }, t8);
tapAt(t8 + 0.36, 49, ROW_Y(0), 0.5); check(0, t8 + 0.38, 0.42);
to(ROWS[0], { o: 0, y: -8 }, t8 + 0.86, 0.26, E.io);
set('#empty', { o: 0, y: 14, '--d1': 0, '--d2': 0 }, 0);
tw('#empty', { o: [0, 1], y: [14, 0] }, t8 + 1.0, 0.4, E.out);
tw('#empty', { '--d1': [0, 1] }, t8 + 0.98, 0.34, E.io); tw('#empty', { '--d2': [0, 1] }, t8 + 1.24, 0.22, E.out);
slam('#wDe', t8, B(9), 1.3, 0.24); slam('#wHecho', t8 + 0.8, B(9), 1.6, 0.2);
hit(t8 + 0.8, 0.9, { fl: 0.45 });

/* ── Cierre (19,2 s) ── */
const t9 = B(9);
hit(t9, 1.7, { fl: 1 });
set('#lpBlue', { o: 0.55 }, t9); set('#lpIris', { o: 0.5 }, t9);
scene('#s5', t9, 99);
set('#s5', { s: 1 }, 0); tw('#s5', { s: [1, 1.07] }, t9, 4, E.lin);
set('#tglow', { o: 0, s: 0.7 }, 0); tw('#tglow', { o: [0, 1], s: [0.7, 1] }, t9, 0.5, E.out);
set('#tile', { o: 0, s: 1, b: 0 }, 0); tw('#tile', { o: [0, 1], s: [1.9, 1], b: [14, 0] }, t9, 0.3, E.out);
set('#shock', { o: 0, s: 1 }, 0); tw('#shock', { o: [0.9, 0], s: [1, 3.4] }, t9 + 0.04, 0.8, E.out);
set('#wm', { o: 0, y: 0, s: 1 }, 0); tw('#wm', { o: [0, 1], y: [26, 0], s: [1.18, 1] }, t9 + 0.4, 0.3, E.out);
hit(t9 + 0.4, 0.45);
set('#es', { o: 0, y: 0 }, 0); tw('#es', { o: [0, 1], y: [16, 0] }, t9 + 0.8, 0.5, E.out);
set('#eu', { o: 0 }, 0); tw('#eu', { o: [0, 1] }, t9 + 1.2, 0.6, E.soft);
to('#black', { o: 1 }, 22.3, 0.8, E.io);

/* ════════════════ GANCHOS POR CUADRO ════════════════ */
const TABS = $$('.tab'), TABI = { hoy: 0, pend: 1, agenda: 2 };
hooks.push((t) => {
  const n = screenAt(t), i = TABI[n];
  for (const k in TABI) { const el = $('#' + k); el.style.opacity = k === n ? 1 : 0; el.style.visibility = k === n ? 'visible' : 'hidden'; }
  TABS.forEach((el, k) => el.classList.toggle('on', k === i));
  $('#tabsel').style.transform = `translateX(${i * 88.5}px)`;
});
/* Dictado: palabras al ritmo y el orbe latiendo con el bombo */
hooks.push((t) => {
  $('#trans').textContent = WORDS.filter((w) => t >= w[0]).map((w) => w[1]).join('');
  const live = t >= t2 && t < t2 + 0.95 ? 1 : t >= t7 ? 0.8 : 0, p = pulse(t, 0.16);
  $('#orb').style.transform = `scale(${(1 + 0.16 * p * (live ? 1 : 0.3)).toFixed(4)}) rotate(${(Math.sin(t * 1.4) * 6).toFixed(2)}deg)`;
  [['#ring1', 0], ['#ring2', 0.5]].forEach(([id, ph]) => {
    const u = ((t * 2.5 + ph) % 1 + 1) % 1, r = $(id);
    r.style.transform = `scale(${(1 + u * 0.9).toFixed(4)})`; r.style.opacity = (live * (1 - u) * 0.75).toFixed(4);
  });
});
/* Textos que cambian con el pulso */
const SIZE = {};
const giantT = $('#giantT'), beatEl = $('#wBeat'), beatT = $('#wBeatT');
hooks.push((t) => {
  let g = 'FOCUS'; WEEK.forEach(([, d], k) => { if (t >= t6 + k * BEAT) g = d; });
  if (giantT.textContent !== g) giantT.textContent = g;
  $('#capTop').textContent = t < t6 ? 'Con Hilante' : 'Tu semana, a la vista';
  $('#countN').textContent = '0' + clamp(Math.floor((t - t4) / 0.2 + 1e-6) + 1, 1, 6);
  let w = null, tw0 = 0;
  for (const [tt, word] of BEATWORDS) if (t >= tt && t < t6) { w = word; tw0 = tt; }
  for (const [tt, word] of TABWORDS) if (t >= tt && t < t7 + 0.8) { w = word; tw0 = tt; }
  beatEl.style.visibility = w ? 'visible' : 'hidden'; beatEl.style.opacity = w ? 1 : 0;
  if (w) {
    if (beatT.textContent !== w) { beatT.textContent = w; beatT.style.fontSize = (SIZE[w] || 430) + 'px'; }
    const u = clamp((t - tw0) / 0.16);
    beatT.style.transform = `scale(${(1.4 - 0.4 * E.out(u) + 0.05 * clamp((t - tw0) / 0.4)).toFixed(4)})`;
  }
});

/* Polvo en el aire: va en cámara lenta en la intro y sale disparado en el drop */
const WSTEP = 1 / 240, WIND = new Float32Array(Math.ceil(DUR / WSTEP) + 2);
(function wind() {
  let w = 0;
  for (let i = 0; i < WIND.length; i++) {
    const t = i * WSTEP; let v;
    if (t < 5.6) v = 0.1; else if (t < 6.26) v = 0.1 + 0.5 * (t - 5.6); else if (t < DROP) v = 0;
    else if (t < t8) v = 0.9 + 3.2 * pulse(t, 0.2); else if (t < t9) v = 0.07; else v = 0.12 + 2.5 * Math.exp(-(t - t9) / 0.35);
    WIND[i] = w; w += v * WSTEP;
  }
})();
const windAt = (t) => { const f = clamp(t, 0, DUR) / WSTEP, i = Math.floor(f); return lerp(WIND[i], WIND[i + 1], f - i); };
const dcv = $('#dust'), dcx = dcv.getContext('2d');
const MOTES = (() => { let seed = 11; const rnd = () => ((seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296);
  return [...Array(84)].map(() => ({ x: rnd() * 1080, y: rnd() * 1920, z: 0.25 + rnd() * 0.75, r: 1.2 + rnd() * rnd() * 7, ph: rnd() * 6.28, a: 0.12 + rnd() * 0.5, c: rnd() < 0.4 ? '205,190,255' : '170,190,255' })); })();
hooks.push((t) => {
  const w = windAt(t); dcx.clearRect(0, 0, 1080, 1920);
  const k = t < DROP ? 0.6 : 1;
  for (const m of MOTES) {
    const y = (((m.y - w * 560 * m.z) % 1960) + 1960) % 1960 - 20, x = m.x + Math.sin(m.ph + w * 1.3 + t * 0.2) * 40 * m.z;
    const r = m.r * (0.6 + m.z), g = dcx.createRadialGradient(x, y, 0, x, y, r * 2.2);
    g.addColorStop(0, `rgba(${m.c},${(m.a * k).toFixed(3)})`); g.addColorStop(0.45, `rgba(${m.c},${(m.a * k * 0.35).toFixed(3)})`); g.addColorStop(1, `rgba(${m.c},0)`);
    dcx.fillStyle = g; dcx.beginPath(); dcx.arc(x, y, r * 2.2, 0, 6.2832); dcx.fill();
  }
});
/* Rótulos de contorno que corren por el fondo */
const MQ = [$('#mq1'), $('#mq2')]; let mqW = 1000;
MQ.forEach((el) => { el.innerHTML = '<span>FOCUS · HILANTE · </span>'.repeat(8); });
hooks.push((t) => { const w = windAt(t) * 190; MQ[0].style.transform = `translateX(${(-(w % mqW)).toFixed(2)}px)`; MQ[1].style.transform = `translateX(${((w % mqW) - mqW).toFixed(2)}px)`; });

/* Cámara: sacudida, empujón, separación de color, resplandor y destellos.
   En el render (?render=1) la separación de color, el resplandor, el grano y el etalonaje los
   aplica ffmpeg (render.cjs), que es mucho más rápido; seek() devuelve la separación del cuadro. */
const FX = { split: 0 };
const cam = $('#cam'), offR = $('#offR'), offB = $('#offB'), bloom = $('#bloom'), flash = $('#flash'), streak = $('#streak'), bg = $('#bg');
hooks.push((t) => {
  let sx = 0, sy = 0, sr = 0, pu = 0, rgb = 0, fl = 0, fs = 0;
  for (const h of HITS) {
    const d = t - h.t; if (d < 0 || d > 1.4) continue;
    const e = Math.exp(-d / 0.1);
    sx += h.sh * 24 * e * Math.sin(d * 67 + h.t * 7.3); sy += h.sh * 32 * e * Math.sin(d * 53 + h.t * 3.1 + 1.7); sr += h.sh * 0.8 * e * Math.sin(d * 59 + h.t);
    pu += h.pu * 0.06 * Math.exp(-d / 0.15); rgb += h.rgb * Math.exp(-d / 0.13);
    fl += h.fl * Math.exp(-d / 0.055); fs += h.fl * Math.exp(-d / 0.3);
  }
  if (t >= tz && t < t8) fl += 0.95 * clamp((t - tz - 0.12) / 0.28) ** 3;   // el zoom se quema a blanco
  const slow = t < DROP || (t >= t8 && t < t9) || t >= t9 + 0.6;           // cámara en mano, lenta
  if (slow) { sx += 7 * Math.sin(t * 0.83); sy += 9 * Math.sin(t * 0.61 + 1.2); sr += 0.18 * Math.sin(t * 0.47); }
  const push = t < 6.26 ? 0.06 * (t / 6.26) : 0;                            // la intro se acerca despacio
  cam.style.transform = `translate(${sx.toFixed(2)}px,${sy.toFixed(2)}px) rotate(${sr.toFixed(3)}deg) scale(${(1.04 + push + pu).toFixed(4)})`;
  const split = Math.min(rgb, 2.2) * 13 + (t >= DROP && t < t8 ? 1.5 : 0.6);
  FX.split = split;
  if (!RENDER) {
    offR.setAttribute('dx', split.toFixed(2)); offB.setAttribute('dx', (-split).toFixed(2));
    bloom.setAttribute('k3', (0.26 + 0.3 * Math.min(rgb, 1.5)).toFixed(3));
    cam.style.filter = `url(#fx) saturate(${t < DROP ? 0.78 : 1.12}) contrast(${t < DROP ? 1.04 : 1.07})`;
  }
  flash.style.opacity = Math.min(0.94, fl).toFixed(4); flash.style.visibility = fl > 0.003 ? 'visible' : 'hidden';
  streak.style.opacity = Math.min(1, fs).toFixed(4); streak.style.transform = `translateY(${t >= t9 ? -170 : t >= t8 ? 60 : 110}px) scaleX(${(0.7 + 0.5 * Math.min(1, fs)).toFixed(3)})`;
  bg.style.opacity = t < DROP || t >= t8 ? 1 : (0.72 + 0.28 * pulse(t, 0.18)).toFixed(4);
});

/* Grano de película */
const GR = [];
(function grain() {
  let seed = 7; const rnd = () => ((seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296);
  for (let k = 0; k < 8; k++) {
    const c = document.createElement('canvas'); c.width = c.height = 256; const g = c.getContext('2d'), im = g.createImageData(256, 256);
    for (let i = 0; i < im.data.length; i += 4) { const v = rnd() < 0.5 ? 0 : 255; im.data[i] = im.data[i + 1] = im.data[i + 2] = v; im.data[i + 3] = rnd() * 30; }
    g.putImageData(im, 0, 0); GR.push(`url(${c.toDataURL()})`);
  }
})();
hooks.push((t) => { const f = Math.round(t * 30); $('#grain').style.backgroundImage = GR[f % 8]; $('#grain').style.backgroundPosition = `${(f * 53) % 384}px ${(f * 97) % 384}px`; });

/* ════════════════ REPRODUCCIÓN ════════════════ */
finalize();
/* Con las fuentes ya cargadas: ajusta cada rótulo a su ancho y apila las segundas líneas */
async function fitAll() {
  await Promise.all([document.fonts.load('400 100px Anton'), document.fonts.load('italic 400 100px "Instrument Serif"'), document.fonts.load('600 100px "Inter Display"')]);
  await document.fonts.ready;
  const probe = document.createElement('span'); probe.style.cssText = 'position:absolute;visibility:hidden;white-space:nowrap;font-family:Anton;font-size:400px;letter-spacing:.004em';
  document.body.append(probe);
  const width = (txt) => { probe.textContent = txt; return probe.getBoundingClientRect().width / 4; };   // ancho a 100 px
  for (const el of $$('[data-fit]')) el.style.fontSize = Math.min(340, (+el.dataset.fit / width(el.textContent)) * 100).toFixed(1) + 'px';
  for (const [, w] of [...BEATWORDS, ...TABWORDS]) SIZE[w] = Math.min(430, (840 / width(w)) * 100);
  $('#giant').style.fontSize = ((890 / width('FOCUS')) * 100).toFixed(1) + 'px';
  const under = (a, b, gap) => { $(b).style.top = (parseFloat(getComputedStyle($(a)).top) + parseFloat($(a).style.fontSize) * 0.94 + gap) + 'px'; };
  under('#wHil', '#wOrd', 0); under('#wDe', '#wHecho', 4);
  mqW = $('#mq1 span').getBoundingClientRect().width || 1000;
  probe.remove();
}
window.DUR = DUR;
window.seek = (t) => { apply(t); return FX.split; };
const qs = QS;
if (RENDER || qs.has('shot')) document.body.classList.add('render');
if (RENDER) document.documentElement.classList.add('nofx');
window.READY = fitAll().then(() => {
  if (RENDER || qs.has('shot')) { apply(0); return true; }
  const fit = () => { const k = Math.min(innerWidth / 1080, innerHeight / 1920); $('#stage').style.transform = `scale(${k})`; };
  addEventListener('resize', fit); fit();
  const hud = $('#hud');
  if (qs.has('t')) { apply(parseFloat(qs.get('t'))); hud.textContent = qs.get('t') + ' s'; return true; }
  const audio = new Audio('out/musica.wav'); let t0 = null, playing = false, at = 0;
  const loop = () => { if (!playing) return; at = audio.currentTime > 0 && !audio.paused ? audio.currentTime : (performance.now() - t0) / 1000; if (at >= DUR) { at = 0; t0 = performance.now(); audio.currentTime = 0; } apply(at); hud.textContent = at.toFixed(1) + ' s · espacio: pausa'; requestAnimationFrame(loop); };
  const toggle = () => { playing = !playing; if (playing) { t0 = performance.now() - at * 1000; audio.currentTime = at; audio.play().catch(() => {}); loop(); } else audio.pause(); };
  apply(0); hud.textContent = 'clic o espacio para reproducir';
  addEventListener('click', toggle); addEventListener('keydown', (e) => { if (e.code === 'Space') toggle(); });
  return true;
});
