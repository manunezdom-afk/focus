/* Focus — tráiler. Toda la animación es una función pura del tiempo: seek(t) deja
   la escena exactamente como debe verse en el segundo t. Así se puede previsualizar
   en vivo y también renderizar cuadro a cuadro (render.mjs) sin perder sincronía. */
'use strict';
const DUR = 55, BEAT = 0.6, M0 = 13.2;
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
  in: bez(0.6, 0, 0.9, 0.5), spring: bez(0.3, 1.5, 0.5, 1), slow: bez(0.33, 0, 0.2, 1),
};
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const lerp = (a, b, u) => a + (b - a) * u;
const DEF = { o: 1, s: 1 };

/* ── Motor de claves ── */
const STATE = new Map();
const hooks = [];
function st(el) { let s = STATE.get(el); if (!s) { s = { el, tr: {}, n: 0 }; STATE.set(el, s); } return s; }
function key(target, prop, t, v, ease) {
  for (const el of els(target)) { const s = st(el); (s.tr[prop] ??= []).push({ t, v, ease, n: s.n++ }); }
}
/* tw: de A a B · to: desde el valor que tenga hasta B · set: salto en seco */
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
    // una interpolación no puede empezar antes de que termine la anterior: se quedaría congelada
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
  const A = a[i], B = a[i + 1];
  if (B.ease === 'hold') return A.v;
  return A.v + (B.v - A.v) * B.ease((t - A.t) / (B.t - A.t));
}
const TF = ['x', 'y', 'z', 'rx', 'ry', 'rz', 's'];
function apply(t) {
  for (const s of STATE.values()) {
    const v = {}; let hasT = false;
    for (const p in s.tr) { v[p] = val(s.tr[p], t); if (TF.includes(p)) hasT = true; }
    const el = s.el, css = el.style;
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

/* ── Texto: aparición palabra a palabra ── */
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
function reveal(sel, tIn, tOut, { stagger = 0.11, dur = 1.0, outDur = 0.5 } = {}) {
  const el = $(sel), ws = splitWords(el);
  set(el, { o: 0 }, 0); set(el, { o: 1 }, tIn);
  ws.forEach((w, i) => {
    const t = tIn + i * stagger;
    set(w, { o: 0, y: 34, b: 14 }, 0);
    tw(w, { o: [0, 1], y: [34, 0], b: [14, 0] }, t, dur, E.out);
    if (tOut != null) to(w, { o: 0, b: 10, y: -8 }, tOut, outDur, E.in);
  });
  if (tOut != null) set(el, { o: 0 }, tOut + outDur);
}
const fadeIn = (sel, t, d = 0.6, extra = {}) => { set(sel, { o: 0 }, 0); tw(sel, { o: [0, 1], ...extra }, t, d, E.out); };
const fadeOut = (sel, t, d = 0.4) => to(sel, { o: 0 }, t, d, E.soft);

/* ── La marca orbital: dos lazos entrelazados ── */
function lens(a, b, n = 96, p = 1.55) {
  const pts = [];
  for (let i = 0; i < n; i++) {
    const th = (i / n) * Math.PI * 2, c = Math.cos(th), s = Math.sin(th);
    pts.push([a * Math.sign(c) * Math.abs(c) ** (2 / p), b * Math.sign(s) * Math.abs(s) ** (2 / p)]);
  }
  return pts;
}
const pathOf = (pts) => 'M' + pts.map((q) => q[0].toFixed(2) + ' ' + q[1].toFixed(2)).join('L') + 'Z';
let gid = 0;
for (const svg of $$('svg.mark')) {
  const id = 'mg' + gid++;
  svg.innerHTML = `<defs><linearGradient id="${id}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#9BB3FF"/><stop offset="1" stop-color="#CDB9FF"/></linearGradient></defs>`
    + `<path d="${pathOf(lens(27, 41))}" stroke="url(#${id})"/><path d="${pathOf(lens(41, 28))}" stroke="url(#${id})" opacity=".82"/>`;
  svg.style.strokeLinejoin = 'round';
}
$('#orb').style.strokeWidth = 6.5;

/* ── iPhone: canto de titanio hecho con tiras en 3D ── */
(function rim() {
  const phone = $('#phone'), W = 860, H = 1804, R = 136, D = 88, N = 14, pts = [];
  const arc = (cx, cy, a0) => { for (let i = 0; i <= N; i++) { const a = a0 + (i / N) * Math.PI / 2; pts.push([cx + R * Math.cos(a), cy + R * Math.sin(a)]); } };
  arc(W / 2 - R, -H / 2 + R, -Math.PI / 2); arc(W / 2 - R, H / 2 - R, 0); arc(-W / 2 + R, H / 2 - R, Math.PI / 2); arc(-W / 2 + R, -H / 2 + R, Math.PI);
  const mix = (c1, c2, u) => `rgb(${c1.map((c, i) => Math.round(lerp(c, c2[i], u))).join(',')})`;
  for (let i = 0; i < pts.length; i++) {
    const A = pts[i], B = pts[(i + 1) % pts.length], dx = B[0] - A[0], dy = B[1] - A[1], L = Math.hypot(dx, dy);
    if (L < 0.01) continue;
    const phi = Math.atan2(dy, dx), nx = dy / L, ny = -dx / L;
    const lum = clamp(0.62 * Math.abs(nx) + 0.38 * (0.5 - 0.5 * ny));
    const d = document.createElement('div'); d.className = 'strip';
    d.style.cssText = `width:${(L + 1.2).toFixed(2)}px;height:${D}px;left:${(W / 2 + (A[0] + B[0]) / 2 - (L + 1.2) / 2).toFixed(2)}px;top:${(H / 2 + (A[1] + B[1]) / 2 - D / 2).toFixed(2)}px;`
      + `transform:rotateZ(${phi}rad) rotateX(90deg);`
      + `background:linear-gradient(180deg,${mix([70, 74, 86], [214, 218, 228], lum)} 0%,${mix([22, 24, 30], [132, 137, 150], lum)} 9%,${mix([34, 36, 44], [168, 173, 186], lum)} 50%,${mix([22, 24, 30], [132, 137, 150], lum)} 91%,${mix([70, 74, 86], [214, 218, 228], lum)} 100%)`;
    phone.append(d);
  }
  phone.style.transform = 'scale3d(.5,.5,.5)';
})();

/* ── Contenido de las pantallas ── */
const TASKS = [
  ['Entregar el informe', 'Viernes'], ['Llamar a mamá', 'Hoy'], ['Estudiar economía', 'Hoy'],
  ['Pagar el internet', 'Hoy · prioridad alta'], ['Regalo para Sofi', 'Sábado'], ['Renovar el pasaporte', 'Sin fecha'],
];
const rowsEl = $('#rows');
const ROWS = TASKS.map(([title, meta]) => {
  const r = document.createElement('div'); r.className = 'row a';
  r.innerHTML = `<span class="chk"><svg viewBox="0 0 26 26" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="M8 13.4l3.4 3.4 6.8-7.4"/></svg></span><span class="rt"><b>${title}</b><i>${meta}</i></span>`;
  rowsEl.append(r); return r;
});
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
  p.innerHTML = `<b>${title}</b>` + evs.map(([h, t]) => `<div class="ev"><span class="evt">${h}</span><span class="evn">${t}</span></div>`).join('');
  $('#days').append(p); PANELS[i] = p;
});

/* ── Pensamientos del primer acto ── */
const THOUGHTS = [
  [4.70, 'entregar el informe el viernes', -370, -250, -100, 66, '', 0],
  [5.60, 'llamar a mamá', 440, 130, -250, 64, 'iris', 0],
  [6.40, 'el dentista… ¿cuándo era?', -430, 265, -40, 60, '', 0],
  [7.05, 'estudiar economía', 480, -300, -340, 66, 'blue', 0],
  [7.60, 'regalo para Sofi', -690, -10, -520, 66, '', 2.5],
  [8.10, 'pagar el internet', 130, 390, -150, 56, '', 0],
  [8.50, 'responderle al profesor', 400, -110, 90, 58, '', 2],
  [8.85, 'reunión de equipo, 10:30', -160, -430, -430, 62, 'blue', 3],
  [9.15, 'fútbol a las 21:00', 760, 350, -540, 66, '', 4],
  [9.40, 'renovar el pasaporte', -610, 420, 130, 60, 'iris', 4],
  [9.62, '¿mandé ese correo?', 640, -20, 170, 62, '', 5],
  [9.80, 'la presentación del jueves', -80, 190, -640, 66, '', 5],
  [9.96, 'no olvidar las llaves', -640, -330, 210, 64, '', 7],
  [10.10, 'cerrar la propuesta', 210, -470, 110, 58, 'blue', 5],
  [10.22, 'comprar pan', 820, -420, -300, 60, '', 3],
  [10.32, 'pedir hora al médico', -860, 180, -260, 56, 'iris', 3],
];
const cloud = $('#cloud');
THOUGHTS.forEach(([t0, text, x, y, z, size, cls, blur]) => {
  const d = document.createElement('div'); d.className = 'th a ' + cls; d.textContent = text; d.style.fontSize = size + 'px';
  cloud.append(d);
  const life = 11.4 - t0, op = blur > 3 ? 0.62 : 0.92;
  set(d, { o: 0, x, y, z, b: blur + 10 }, 0);
  if (t0 > 9.6) tw(d, { o: [0, op * 0.5], b: [blur + 12, blur + 7] }, t0, 0.6, E.out);   // llegan ya fuera de foco
  else tw(d, { o: [0, op], b: [blur + 10, blur] }, t0, 0.7, E.out);
  tw(d, { z: [z - 40, z + 46 * life + 30], x: [x, x * 1.06], y: [y, y * 1.06] }, t0, life, E.lin);
  if (t0 <= 9.6) to(d, { b: blur + 9, o: op * 0.42 }, 10.35, 0.7, E.io);   // cambio de foco hacia la pregunta final
});
const q = document.createElement('div'); q.className = 'th a'; q.textContent = '¿y qué más era?'; q.style.cssText = 'font-size:128px;color:#fff';
cloud.append(q);
set(q, { o: 0, b: 16, z: -60 }, 0);
tw(q, { o: [0, 1], b: [16, 0] }, 10.45, 0.55, E.out); tw(q, { z: [-60, 20] }, 10.45, 0.95, E.lin);

/* ── Pensamientos que entran al teléfono ── */
const FLY = [
  ['entregar el informe', -640, -250], ['llamar a mamá', 600, -190], ['estudiar economía', -600, 60],
  ['pagar el internet', 640, 110], ['regalo para Sofi', -560, 330], ['renovar el pasaporte', 600, 370],
];
const fly = $('#fly'); fly.style.zIndex = 3;
const LAND = (i) => 24.9 + i * BEAT;
FLY.forEach(([text, x, y], i) => {
  const d = document.createElement('div'); d.className = 'th a'; d.textContent = text; fly.append(d);
  const tl = LAND(i), ty = -123 + 71 * i, tx = -40;
  set(d, { o: 0, x, y, s: 1, b: 8 }, 0);
  const ts = 23.8 + i * 0.08;
  tw(d, { o: [0, 0.95], b: [8, 0] }, ts, 0.5, E.out);
  tw(d, { y: [y + 14, y] }, ts, tl - 0.62 - ts, E.soft);
  to(d, { x: tx, y: ty, s: 0.3 }, tl - 0.62, 0.62, E.in);
  to(d, { o: 0 }, tl - 0.2, 0.2, E.lin);
  to(d, { b: 5 }, tl - 0.4, 0.4, E.lin);
  // la fila correspondiente aparece cuando el pensamiento aterriza
  set(ROWS[i], { o: 0, s: 0.94 }, 0);
  tw(ROWS[i], { o: [0, 1], s: [0.94, 1] }, tl - 0.06, 0.5, E.spring);
});

/* ════════════════ LÍNEA DE TIEMPO ════════════════ */
const scene = (id, a, b) => { set(id, { o: 0 }, 0); set(id, { o: 1 }, a); set(id, { o: 0 }, b); };

/* Fondo */
set('#lpBlue', { o: 0, x: 0, y: 0 }, 0); set('#lpIris', { o: 0, x: 0, y: 0 }, 0);
tw('#lpBlue', { o: [0, 0.38] }, 0.3, 3, E.soft); tw('#lpIris', { o: [0, 0.3] }, 2, 4, E.soft);
tw('#lpBlue', { x: [0, 160], y: [0, 60] }, 0, 11.4, E.lin); tw('#lpIris', { x: [0, -140], y: [0, -50] }, 0, 11.4, E.lin);
set('#lpBlue,#lpIris', { o: 0 }, 11.4);
tw('#lpBlue', { o: [0, 0.8] }, 13.2, 2.4, E.soft); tw('#lpIris', { o: [0, 0.7] }, 13.2, 2.4, E.soft);
tw('#lpBlue', { x: [-80, 200], y: [0, 80] }, 13.2, 30, E.lin); tw('#lpIris', { x: [80, -200], y: [0, -80] }, 13.2, 30, E.lin);
set('#lpBlue,#lpIris', { o: 0 }, 38.4);
tw('#lpBlue', { o: [0, 0.75] }, 39.6, 1.2, E.soft); tw('#lpIris', { o: [0, 0.65] }, 39.6, 1.2, E.soft);
to('#lpBlue', { o: 0.5 }, 43.2, 1); to('#lpIris', { o: 0.45 }, 43.2, 1);

/* Acto 1 */
scene('#s1', 0, 11.4);
fadeIn('#slate1', 0.5, 0.9); fadeOut('#slate1', 4.0, 0.5);
reveal('#h1', 1.3, 4.0);
set('#cloud', { s: 1, rz: 0 }, 0); tw('#cloud', { s: [1, 1.12], rz: [0, -1.2] }, 4.6, 6.8, E.in);

/* «Suéltalo.» */
scene('#s2', 11.4, 13.2);
set('#h2', { o: 0, s: 0.975, b: 12 }, 0);
tw('#h2', { o: [0, 1], b: [12, 0] }, 11.72, 0.65, E.out); tw('#h2', { s: [0.975, 1.012] }, 11.72, 1.48, E.lin);
to('#h2', { o: 0, b: 8 }, 12.86, 0.32, E.in);

/* Actos 2 y 3: el teléfono */
scene('#s3', 13.2, 38.4); set('#s3', { o: 1 }, 39.6); set('#s3', { o: 0 }, 43.2);
const rig = $('#rig');
set(rig, { o: 0, x: 0, y: 110, s: 0.9, rx: 12, ry: -34, rz: 0 }, 0);
tw(rig, { o: [0, 1] }, 13.2, 1.3, E.soft);
tw(rig, { y: [110, 0], s: [0.9, 1.0], rx: [12, 4], ry: [-34, -15] }, 13.2, 2.3, E.out);
to(rig, { x: 410, s: 0.97, rx: 3, ry: -14 }, 15.5, 1.6, E.io);
to(rig, { ry: -8 }, 17.2, 6.25, E.lin);
to(rig, { x: 0, s: 1, rx: 0, ry: 0 }, 23.5, 1.3, E.io);
to(rig, { s: 1.03 }, 24.85, 3.95, E.lin);
set(rig, { x: -385, y: -118, s: 2.02, rx: 5, ry: 19, rz: -3 }, 28.8);          // macro: Pendientes
to(rig, { x: -350, y: -128, s: 2.14, ry: 14 }, 28.8, 4.8, E.lin);
set(rig, { x: -440, y: 0, s: 0.99, rx: 3, ry: 17, rz: 0 }, 33.6);              // Agenda
to(rig, { ry: 10, s: 1.02 }, 33.6, 4.8, E.lin);
set(rig, { x: 0, y: 0, s: 0.98, rx: 0, ry: 0, rz: 0 }, 38.4);                   // viernes por la tarde
to(rig, { s: 1.3, y: -52 }, 39.6, 3.7, E.slow);

set('#glow', { o: 0, x: 0, y: 0, s: 1 }, 0); tw('#glow', { o: [0, 1] }, 13.4, 2, E.soft);
to('#glow', { x: 410 }, 15.5, 1.6, E.io); to('#glow', { x: 0 }, 23.5, 1.3, E.io);
set('#glow', { x: -300, s: 1.5 }, 28.8); set('#glow', { x: -440, s: 1 }, 33.6); set('#glow', { x: 0 }, 38.4);
to('#glow', { s: 1.25 }, 39.6, 3.6, E.slow);

/* Brillo del cristal */
set('#glare', { '--g': -30 }, 0);
tw('#glare', { '--g': [-25, 135] }, 13.5, 2.4, E.io);
tw('#glare', { '--g': [-25, 135] }, 28.8, 4.8, E.lin);
tw('#glare', { '--g': [140, -25] }, 33.6, 4.8, E.lin);
tw('#glare', { '--g': [-25, 135] }, 39.8, 3.2, E.io);

/* Titulares junto al teléfono */
reveal('#h3', 16.0, 20.0);
reveal('#h4', 20.65, 23.3);
reveal('#h5', 29.1, null); set('#h5', { o: 0 }, 33.6);
reveal('#h6', 33.95, null); set('#h6', { o: 0 }, 38.4);

/* Pantallas */
set('#hoy', { o: 1, x: 0 }, 0); to('#hoy', { o: 0, x: -24 }, 24.25, 0.4, E.io); set('#hoy', { o: 0 }, 24.7);
set('#pend', { o: 0, x: 24 }, 0); to('#pend', { o: 1, x: 0 }, 24.35, 0.45, E.out);
set('#pend', { o: 0 }, 33.6); set('#pend', { o: 1 }, 38.4);
set('#agenda', { o: 0 }, 0); set('#agenda', { o: 1 }, 33.6); set('#agenda', { o: 0 }, 38.4);
set('#tabsel', { x: 0 }, 0); to('#tabsel', { x: 88.5 }, 24.25, 0.45, E.out); set('#tabsel', { x: 177 }, 33.6); set('#tabsel', { x: 88.5 }, 38.4);
const TABS = $$('.tab');
hooks.push((t) => { const on = t < 24.45 ? 0 : t < 33.6 ? 1 : t < 38.4 ? 2 : 1; TABS.forEach((el, i) => el.classList.toggle('on', i === on)); });
hooks.push((t) => { $('#clock').textContent = t < 38.4 ? '7:18' : '18:03'; });

/* Toques */
const tap = $('#tap');
set(tap, { o: 0, x: 0, y: 0, s: 0.6 }, 0);
function tapAt(t, x, y) {
  set(tap, { x, y }, t - 0.02);
  tw(tap, { o: [0, 1], s: [1.25, 0.82] }, t, 0.16, E.out);
  to(tap, { o: 0, s: 1.5 }, t + 0.18, 0.4, E.out);
}

/* Dictado */
tapAt(16.2, 84, 348);
set('#dim', { o: 0 }, 0); tw('#dim', { o: [0, 1] }, 16.32, 0.5, E.out); to('#dim', { o: 0 }, 19.8, 0.45, E.io);
set('#sheet', { y: 540 }, 0); tw('#sheet', { y: [540, 0] }, 16.32, 0.75, E.out); to('#sheet', { y: 540 }, 19.8, 0.5, E.in);
set('#vt1', { o: 1 }, 0); to('#vt1', { o: 0 }, 18.95, 0.25, E.soft);
set('#vt2', { o: 0 }, 0); tw('#vt2', { o: [0, 1] }, 19.05, 0.3, E.soft);
const WORDS = [[17.2, 'Mañana'], [17.48, ' tengo'], [17.84, ' dentista'], [18.12, ' a'], [18.27, ' las'], [18.55, ' 10:00']];
hooks.push((t) => {
  $('#trans').textContent = WORDS.filter((w) => t >= w[0]).map((w) => w[1]).join('');
  // el orbe respira mientras escucha
  const live = clamp((t - 16.9) / 0.3) * clamp((19.0 - t) / 0.3);
  const lvl = live * (0.5 + 0.5 * Math.sin(t * 9.1) * Math.sin(t * 5.3 + 1));
  $('#orb').style.transform = `scale(${(1 + 0.07 * lvl + 0.015 * Math.sin(t * 2.2)).toFixed(4)}) rotate(${(Math.sin(t * 0.9) * 4).toFixed(2)}deg)`;
  [['#ring1', 0], ['#ring2', 0.5]].forEach(([id, ph]) => {
    const u = ((t * 0.85 + ph) % 1 + 1) % 1, r = $(id);
    r.style.transform = `scale(${(1 + u * 0.75).toFixed(4)})`; r.style.opacity = (live * (1 - u) * 0.7).toFixed(4);
  });
});
tapAt(19.6, 317, 737);
set('#go', { s: 1 }, 0); tw('#go', { s: [1, 0.94] }, 19.6, 0.12, E.out); to('#go', { s: 1 }, 19.74, 0.25, E.spring);

/* Respuesta de Hilante */
set('#starter', { o: 1, y: 0 }, 0); to('#starter', { o: 0, y: 10 }, 20.25, 0.3, E.io);
set('#hc', { o: 0, y: 16 }, 0); tw('#hc', { o: [0, 1], y: [16, 0] }, 20.5, 0.7, E.out);
set('#hc1', { o: 1 }, 0); to('#hc1', { o: 0 }, 23.6, 0.25, E.soft);
set('#hc2', { o: 0 }, 0); tw('#hc2', { o: [0, 1] }, 23.75, 0.35, E.soft);
set('#man', { o: 0, y: 16 }, 0); tw('#man', { o: [0, 1], y: [16, 0] }, 20.95, 0.7, E.out);
set('#pl', { o: 0, '--ph': 0 }, 0); tw('#pl', { '--ph': [0, 1] }, 23.7, 0.4, E.io); tw('#pl', { o: [0, 1] }, 23.9, 0.4, E.soft);
set('.hstack', { '--h': 22 }, 0); tw('.hstack', { '--h': [22, 44] }, 23.6, 0.35, E.io);

/* Segunda captura, escrita */
const TYPED = 'Entregar el informe el viernes';
set('#phd', { o: 1 }, 0); set('#phd', { o: 0 }, 21.85); set('#phd', { o: 1 }, 23.45);
set('#send1', { '--on': 0, s: 1 }, 0); tw('#send1', { '--on': [0, 1] }, 21.85, 0.2, E.soft); to('#send1', { '--on': 0 }, 23.45, 0.2, E.soft);
tapAt(23.3, 346, 348); tw('#send1', { s: [1, 0.9] }, 23.3, 0.1, E.out); to('#send1', { s: 1 }, 23.42, 0.25, E.spring);
hooks.push((t) => {
  const n = t < 21.85 || t >= 23.45 ? 0 : Math.min(TYPED.length, Math.floor((t - 21.85) / 1.15 * TYPED.length) + 1);
  $('#typed').textContent = TYPED.slice(0, n);
  $('#caret').style.opacity = t >= 21.7 && t < 23.45 ? (n < TYPED.length || Math.floor(t * 2.2) % 2 === 0 ? 1 : 0) : 0;
});

/* Macro: una cosa a la vez */
function check(i, t) { set(ROWS[i], { '--c': 0 }, 0); tw(ROWS[i], { '--c': [0, 1] }, t, 0.42, E.out); tw(ROWS[i], { s: [0.975, 1] }, t, 0.5, E.spring); }
check(1, 30.0); check(3, 31.2); check(2, 32.4);
tapAt(29.98, 49, 385); tapAt(31.18, 49, 527); tapAt(32.38, 49, 456);

/* Agenda: la semana */
const sel = [[0, 33.6], [1, 34.8], [3, 36.0], [4, 37.2]];
CHIPS.forEach((c) => set(c, { '--on': 0 }, 0)); Object.values(PANELS).forEach((p) => set(p, { o: 0, y: 0 }, 0));
sel.forEach(([i, t], k) => {
  const hard = k === 0, end = k < sel.length - 1 ? sel[k + 1][1] : 99;
  if (hard) { set(CHIPS[i], { '--on': 1 }, t); set(PANELS[i], { o: 1 }, t); }
  else { tw(CHIPS[i], { '--on': [0, 1] }, t, 0.25, E.out); tw(PANELS[i], { o: [0, 1], y: [12, 0] }, t + 0.06, 0.45, E.out); tapAt(t - 0.02, 47 + i * 62, 349); }
  if (end < 99) { to(CHIPS[i], { '--on': 0 }, end, 0.25, E.out); to(PANELS[i], { o: 0 }, end - 0.04, 0.12, E.soft); }
});

/* Viernes, 18:03 · todo en orden */
scene('#s4', 38.4, 39.6);
fadeIn('#slate2', 38.55, 0.5); fadeOut('#slate2', 39.2, 0.35);
[1, 2, 3, 4, 5].forEach((i) => set(ROWS[i], { o: 0 }, 38.4));
tapAt(40.78, 49, 314); check(0, 40.8);
to(ROWS[0], { o: 0, y: -8 }, 41.35, 0.4, E.io);
set('#empty', { o: 0, y: 14, '--d1': 0, '--d2': 0 }, 0);
tw('#empty', { o: [0, 1], y: [14, 0] }, 41.65, 0.7, E.out);
tw('#empty', { '--d1': [0, 1] }, 41.6, 0.6, E.io); tw('#empty', { '--d2': [0, 1] }, 42.0, 0.4, E.out);

/* Fundidos a negro */
set('#black', { o: 1 }, 0); to('#black', { o: 0 }, 0.1, 0.7, E.soft);
set('#black', { o: 1 }, 39.6); to('#black', { o: 0 }, 39.6, 0.8, E.soft);
to('#black', { o: 1 }, 42.75, 0.45, E.io); set('#black', { o: 0 }, 43.2);
to('#black', { o: 1 }, 53.4, 1.2, E.io);

/* Cierre */
scene('#s5', 43.2, 99);
reveal('#h7', 43.4, 45.1, { stagger: 0.13 });
set('#tglow', { o: 0, s: 0.8 }, 0); tw('#tglow', { o: [0, 1], s: [0.8, 1] }, 46.6, 1.6, E.out); to('#tglow', { s: 1.08 }, 48.2, 6, E.lin);
set('#tile', { o: 0, s: 0.9, b: 10 }, 0); tw('#tile', { o: [0, 1], s: [0.9, 1], b: [10, 0] }, 46.8, 0.9, E.out); to('#tile', { s: 1.035 }, 47.7, 6.5, E.lin);
set('#wm', { o: 0, y: 22, b: 10 }, 0); tw('#wm', { o: [0, 1], y: [22, 0], b: [10, 0] }, 47.55, 0.9, E.out);
set('#es', { o: 0, y: 14 }, 0); tw('#es', { o: [0, 1], y: [14, 0] }, 48.3, 0.9, E.out);
set('#eu', { o: 0 }, 0); tw('#eu', { o: [0, 1] }, 49.1, 1.0, E.soft);

/* ════════════════ EL HILO ════════════════ */
const cv = $('#thread'), cx = cv.getContext('2d');
// Ovillo del primer acto: una sola línea que se enreda sobre sí misma
const TN = 2600, TANGLE = [];
for (let i = 0; i < TN; i++) {
  const u = i / (TN - 1), a = u * Math.PI * 2;
  const grow = 0.25 + 0.75 * u;
  TANGLE.push([
    960 + grow * (520 * Math.sin(a * 11.3 + 0.6) + 250 * Math.sin(a * 23.7 + 2.1) + 120 * Math.sin(a * 37.1)),
    540 + grow * (300 * Math.sin(a * 13.1 + 1.9) + 150 * Math.cos(a * 19.9 + 0.4) + 70 * Math.sin(a * 41.3 + 1)),
  ]);
}
// Hilos del cierre: dos líneas tranquilas que se cruzan y forman la marca
const MK = { x: 960, y: 366, k: 336 / 1024 };
function endPath(a, b, fromLeft) {
  const n = 260, loop = [];
  const start = fromLeft ? Math.PI / 2 : -Math.PI / 2; // abajo del lazo horizontal · arriba del vertical
  for (let i = 0; i <= n; i++) {
    const th = start + (fromLeft ? -1 : 1) * (i / n) * Math.PI * 2 * (fromLeft ? 1 : -1), c = Math.cos(th), s = Math.sin(th);
    loop.push([MK.x + MK.k * a * Math.sign(c) * Math.abs(c) ** (2 / 1.55), MK.y + MK.k * b * Math.sign(s) * Math.abs(s) ** (2 / 1.55)]);
  }
  const tail = [], y0 = loop[0][1], x0 = loop[0][0], m = 150;
  for (let i = 0; i < m; i++) {
    const u = i / m, x = fromLeft ? lerp(-80, x0, u) : lerp(2000, x0, u);
    tail.push([x, y0 + (1 - u) ** 2 * (fromLeft ? 60 : -60) * Math.sin(u * 5.2)]);
  }
  return { pts: tail.concat(loop), tailN: m };
}
const END_H = endPath(347, 238, true), END_V = endPath(226, 362, false);
function stroke(pts, i0, i1, w, col, glow, alpha) {
  if (i1 - i0 < 2) return;
  cx.beginPath(); cx.moveTo(pts[i0][0], pts[i0][1]);
  for (let i = i0 + 1; i < i1; i++) cx.lineTo(pts[i][0], pts[i][1]);
  cx.lineWidth = w; cx.lineCap = 'round'; cx.lineJoin = 'round'; cx.strokeStyle = col; cx.globalAlpha = alpha;
  cx.shadowColor = glow; cx.shadowBlur = 18; cx.stroke(); cx.shadowBlur = 0; cx.globalAlpha = 1;
}
hooks.push((t) => {
  cx.clearRect(0, 0, 1920, 1080);
  if (t >= 4.6 && t < 11.4) {
    const p = E.in(clamp((t - 4.6) / 6.7)), n = Math.floor(p * TN);
    const g = cx.createLinearGradient(300, 200, 1600, 900); g.addColorStop(0, '#8FA8FF'); g.addColorStop(1, '#C9B6FF');
    cx.save(); cx.translate(960, 540); const sc = 1 + 0.1 * p; cx.scale(sc, sc); cx.rotate(-0.03 * p); cx.translate(-960, -540);
    stroke(TANGLE, 0, n, 1.9, g, 'rgba(140,150,255,.9)', 0.2 + 0.3 * p);
    cx.restore();
  }
  if (t >= 45.2 && t < 49) {
    const fade = 1 - clamp((t - 47.05) / 0.7);
    [[END_H, 45.3, '#9BB3FF'], [END_V, 45.45, '#CDB9FF']].forEach(([P, t0, col]) => {
      const n = P.pts.length, p = E.io(clamp((t - t0) / 1.5)), qv = E.io(clamp((t - t0 - 0.6) / 1.0));
      stroke(P.pts, Math.floor(qv * P.tailN), Math.floor(p * n), 5.5, col, 'rgba(150,160,255,.95)', fade);
    });
  }
});

/* ── Grano de película ── */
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
window.DUR = DUR;
window.seek = (t) => { apply(t); return true; };
const qs = new URLSearchParams(location.search);
if (qs.has('render')) { document.documentElement.classList.add('render'); document.body.classList.add('render'); apply(0); }
else {
  const fit = () => { const k = Math.min(innerWidth / 1920, innerHeight / 1080); $('#stage').style.transform = `scale(${k})`; };
  addEventListener('resize', fit); fit();
  const hud = $('#hud');
  if (qs.has('t')) { apply(parseFloat(qs.get('t'))); hud.textContent = qs.get('t') + ' s'; }
  else {
    const audio = new Audio('out/musica.wav'); let t0 = null, playing = false, at = 0;
    const loop = () => { if (!playing) return; at = audio.currentTime > 0 && !audio.paused ? audio.currentTime : (performance.now() - t0) / 1000; if (at >= DUR) { at = 0; t0 = performance.now(); audio.currentTime = 0; } apply(at); hud.textContent = at.toFixed(1) + ' s · espacio: pausa'; requestAnimationFrame(loop); };
    const toggle = () => { playing = !playing; if (playing) { t0 = performance.now() - at * 1000; audio.currentTime = at; audio.play().catch(() => {}); loop(); } else audio.pause(); };
    apply(0); hud.textContent = 'clic o espacio para reproducir';
    addEventListener('click', toggle); addEventListener('keydown', (e) => { if (e.code === 'Space') toggle(); });
  }
}
