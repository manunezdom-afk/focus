// Arranque: carga texturas y fuentes, arma la película y expone grab(t) al renderizador.
import * as THREE from 'three';
import { Film, makeEnv } from './engine.js';
import { buildScreens } from './screens.js';
import { Movie } from './scenes.js';

const q = new URLSearchParams(location.search), W = +(q.get('w') ?? 1280), H = +(q.get('h') ?? 720), FPS = +(q.get('fps') ?? 60), Q = +(q.get('q') ?? 1);
try {
  await Promise.all([500, 600, 700].map((w) => document.fonts.load(`${w} 80px "Inter Display"`, 'áéñ¿')));
  const canvas = document.createElement('canvas'); document.body.append(canvas);
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: false, alpha: false, preserveDrawingBuffer: true, powerPreference: 'high-performance' });
  renderer.setPixelRatio(1); renderer.setSize(W, H, false); renderer.toneMapping = THREE.NoToneMapping; renderer.outputColorSpace = THREE.LinearSRGBColorSpace;
  const names = ['d-hoy', 'd-propuesta', 'd-ok', 'd-widgets', 'd-voz', 'd-chat', 'd-agenda', 'd-agenda22', 'd-mes', 'd-pend', 'd-habito', 'l-hoy', 'l-pend', 'l-agenda'];
  const img = (src) => new Promise((ok, no) => { const i = new Image(); i.onload = () => ok(i); i.onerror = () => no(new Error(src)); i.src = src; });
  const raw = Object.fromEntries(await Promise.all([...names.map(async (n) => [n, await img(`assets/screens/${n}.jpg`)]), img('assets/icon.jpg').then((i) => ['icon', i])]));
  const T = buildScreens(raw, renderer);
  const film = new Film(renderer, W, H), movie = new Movie(T, makeEnv(renderer), W, H, q.get('end') ?? 'store');

  function render(t, n) {
    const look = movie.look(t), S = Math.max(1, Math.round((look.samples ?? 8) * Q)), shutter = (look.shutter ?? 0.5) / FPS;
    film.frame(S, (i) => { const f = (i + 0.5) / S; movie.draw(renderer, t + (f - 0.5) * shutter, i, S, W, H); }, look, n);
  }
  window.grab = async (t, n, type, quality) => {
    render(t, n);
    const b = await new Promise((ok) => canvas.toBlob(ok, type, quality));
    if (!b || renderer.getContext().isContextLost()) throw new Error('contexto WebGL perdido'); // si no, saldría en negro
    const u = new Uint8Array(await b.arrayBuffer());
    let s = ''; for (let i = 0; i < u.length; i += 32768) s += String.fromCharCode.apply(null, u.subarray(i, i + 32768)); return btoa(s);
  };
  if (q.has('t')) render(+q.get('t'), 1);
  else if (!q.has('fps')) { // vista previa en vivo, con la música si ya se generó
    const a = new Audio('out/musica.wav'); let t0 = performance.now(); document.body.onclick = () => { a.currentTime = 0; a.play(); t0 = performance.now(); };
    const loop = () => { const t = a.paused ? ((performance.now() - t0) / 1000) % 64 : a.currentTime; render(t, Math.round(t * 60)); requestAnimationFrame(loop); }; loop();
  }
  window.ready = true;
} catch (e) { window.failed = true; throw e; }
