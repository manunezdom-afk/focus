// Presentación de Focus. El texto y los controles funcionan solos; el mundo 3D
// se suma encima cuando está listo. Sin WebGL o con «reducir movimiento», la
// página se lee igual, con imágenes fijas.
import { Guion } from './guion.js'
import { Trailer } from './trailer.js'

const raiz = document.documentElement, $$ = (s, d = document) => [...d.querySelectorAll(s)]
const lim = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x))
const forzar = new URLSearchParams(location.search).get('modo')           // ?modo=plano para revisar la versión fija
const movil = matchMedia('(pointer: coarse)').matches || innerWidth < 820
const sinMovimiento = matchMedia('(prefers-reduced-motion: reduce)')

// Sin aceleración gráfica la escena iría a saltos: ahí también va la versión fija (?modo=3d la fuerza).
function hayWebGL() { try { return !!document.createElement('canvas').getContext('webgl2', { failIfMajorPerformanceCaveat: forzar !== '3d' }) } catch { return false } }

const guion = new Guion($$('[data-cap]')), trailer = new Trailer(document)
const lienzo = document.getElementById('mundo'), marco = document.getElementById('cine')
let mundo = null, y = scrollY, cam = y, t0 = performance.now(), antes = t0, plano = false

/* ── texto: palabras que entran una a una ── */
for (const h of $$('h1, .texto h2, .lema, .final h2')) partir(h)
const dictado = document.querySelector('[data-dictado]'); partir(dictado)
const [dA, dB] = dictado.dataset.dictado.split(' ').map(Number), dichas = $$('.pal', dictado)
function partir(el) {
  const palabras = el.textContent.trim().split(/\s+/); el.textContent = ''
  palabras.forEach((w, i) => { const s = document.createElement('span'); s.className = 'pal'; s.style.setProperty('--i', i); s.textContent = w; el.append(s, i < palabras.length - 1 ? ' ' : '') })
}
const pasos = $$('[data-de]').map((el) => ({ el, sec: guion.de(el.closest('[data-cap]').dataset.cap), de: +el.dataset.de, a: el.dataset.a ? +el.dataset.a : 9, on: null }))
const ruta = $$('.ruta a'), ultimo = guion.sec.at(-1)

/* ── puntero ── */
const pu = { x: 0, y: 0, tx: 0, ty: 0, v: 0 }
const mover = (cx, cy) => { const nx = (cx / innerWidth) * 2 - 1, ny = 1 - (cy / innerHeight) * 2; pu.v = Math.min(1.4, pu.v + Math.hypot(nx - pu.tx, ny - pu.ty) * 1.6); pu.tx = nx; pu.ty = ny }
addEventListener('pointermove', (e) => mover(e.clientX, e.clientY), { passive: true })
addEventListener('touchmove', (e) => { const q = e.touches[0]; if (q) mover(q.clientX, q.clientY) }, { passive: true })

/* ── viajes: los enlaces recorren el mundo en vez de saltar ── */
let viaje = null
const soltar = () => { viaje = null }
for (const e of ['wheel', 'touchstart', 'keydown']) addEventListener(e, soltar, { passive: true })
function ir(id) {
  const s = guion.de(id); if (!s) return
  s.el.tabIndex = -1; s.el.focus({ preventScroll: true })                 // el teclado sigue desde el capítulo de llegada
  const meta = id === 'umbral' ? 0 : id === 'cine' ? s.ini + (s.fin - s.ini) * 0.25 : s.ini + (s.fin - s.ini) * (id === 'amanecer' ? 0.86 : 0.14)
  if (plano) { s.el.scrollIntoView(); return }
  const d = Math.abs(meta - scrollY) / innerHeight
  // Un viaje muy largo cruzaría todas las escenas en segundos, con destellos seguidos: se llega directo.
  if (d > 6) { viaje = null; scrollTo(0, meta); y = cam = meta; return }
  viaje = { a: scrollY, b: meta, t: performance.now(), ms: lim(700 + d * 320, 700, 3200) }
}
/* ── teclado: lo que recibe el foco trae su capítulo a la vista ── */
let ultimoFoco = null
addEventListener('focusin', (e) => {
  const t = e.target, c = t.closest?.('[data-cap]'), mismo = t === ultimoFoco; ultimoFoco = t
  if (plano || mismo || !c || t === c || !t.matches(':focus-visible')) return
  const s = guion.de(c.dataset.cap), d = t.closest('[data-de]'), de = d ? Math.max(0, +d.dataset.de) : 0, a = d ? +(d.dataset.a ?? 1.05) : 1
  requestAnimationFrame(() => { const p = (scrollY - s.ini) / (s.fin - s.ini); if (p < de || p > a) { viaje = null; scrollTo(0, s.ini + (s.fin - s.ini) * (d ? Math.min(1, de + 0.06) : 0.25)) } })
})
for (const a of $$('[data-ir]')) a.addEventListener('click', (e) => { e.preventDefault(); ir(a.dataset.ir); history.replaceState(null, '', a.getAttribute('href')) })
document.querySelector('.logo').addEventListener('click', (e) => { e.preventDefault(); ir('umbral'); history.replaceState(null, '', '/') })
for (const b of $$('[data-trailer]')) b.addEventListener('click', () => { trailer.conSonido(); ir('cine') })

/* ── la propuesta se puede responder ── */
const eco = document.querySelector('[data-eco]')
for (const b of $$('[data-espacio]')) b.addEventListener('click', () => {
  const si = b.dataset.espacio === 'si'
  eco.textContent = si ? 'Listo. Quedó a las 12:30.' : 'Sin problema. Sigue en tus tareas.'
  for (const o of $$('[data-espacio]')) o.setAttribute('aria-pressed', String(o === b))
  mundo?.senal('espacio', si ? 'si' : 'no')
})

function textos(yy) {
  const alto = innerHeight, angosto = innerWidth <= 820 || innerWidth / alto <= 0.85
  for (const q of pasos) {
    // Al salir del capítulo el texto se apaga antes de cruzarse con la barra. El último se queda.
    const p = plano ? 0 : (yy - q.sec.ini) / (q.sec.fin - q.sec.ini), fuera = q.sec !== ultimo && yy > q.sec.fin + alto * (angosto ? 0.015 : 0.09)
    const on = plano || (!fuera && ((p >= q.de && p < q.a) || (q.de === 0 && p < 0 && yy > q.sec.ini - alto * (angosto ? 0.12 : 0.3)) || (q.de <= 0 && q.sec.id === 'umbral' && p <= q.a)))
    if (on !== q.on) { q.on = on; q.el.classList.toggle('on', on) }
  }
  // Al volver atrás la escena olvida la respuesta; la tarjeta también.
  if (eco.textContent && !plano) { const e = guion.de('espacio'); if ((yy - e.ini) / (e.fin - e.ini) < 0.4) { eco.textContent = ''; for (const o of $$('[data-espacio]')) o.removeAttribute('aria-pressed') } }
  const s = guion.de('voz'), k = plano ? 1 : lim(((yy - s.ini) / (s.fin - s.ini) - dA) / (dB - dA)), n = Math.round(k * dichas.length)
  if (n !== textos.n) { textos.n = n; dichas.forEach((d, i) => d.classList.toggle('dicha', i < n)) }
}

function cuadro(ahora) {
  requestAnimationFrame(cuadro)
  const dt = Math.min(0.1, (ahora - antes) / 1000); antes = ahora
  if (viaje) { const k = lim((ahora - viaje.t) / viaje.ms), q = k < 0.5 ? 4 * k ** 3 : 1 - (-2 * k + 2) ** 3 / 2; scrollTo(0, viaje.a + (viaje.b - viaje.a) * q); if (k >= 1) viaje = null }
  y = lim(scrollY, 0, guion.total)
  cam += (y - cam) * (1 - Math.exp(-dt / 0.11)); if (Math.abs(y - cam) < 0.3) cam = y
  const kp = 1 - Math.exp(-dt / 0.12); pu.x += (pu.tx - pu.x) * kp; pu.y += (pu.ty - pu.y) * kp; pu.v *= Math.exp(-dt / 0.35)
  const est = guion.en(cam)
  textos(cam)
  const iAhora = guion.en(y).i; if (iAhora !== cuadro.i) { cuadro.i = iAhora; ruta.forEach((a, i) => (i === iAhora ? a.setAttribute('aria-current', 'true') : a.removeAttribute('aria-current'))) }
  // Qué tan a la vista está el tráiler: asomado por la marca, a pantalla completa, y dentro del teléfono al salir.
  const visto = est.id === 'umbral' ? 0.3 + 0.7 * lim((est.p - 0.5) / 0.4) : est.id === 'cine' ? 1 : est.id === 'dia' ? 1 - lim((est.e + est.p * 6 - 0.35) / 0.9) : 0
  trailer.presencia(visto); marco.style.visibility = visto > 0 ? 'visible' : 'hidden'
  raiz.classList.toggle('en-cine', est.id === 'cine')
  mundo?.dibujar(est, { t: (ahora - t0) / 1000, dt, px: pu.x, py: pu.y, pv: pu.v })
  const v = mundo?.video, tr = v ? `translate(${(v.x * 50).toFixed(3)}%, ${(-v.y * 50).toFixed(3)}%) scale(${v.s.toFixed(4)}) rotate(${(v.r ?? 0).toFixed(2)}deg)` : 'none'
  if (tr !== cuadro.tr) { cuadro.tr = tr; marco.style.transform = tr }
  const sube = Math.round(Math.max(0, y - ultimo.fin)); if (sube !== cuadro.sube) { cuadro.sube = sube; lienzo.style.translate = `0 ${-sube}px` }   // con el pie sube todo, no solo el texto
}

/** Versión fija: el tráiler pasa a su capítulo y cada capítulo lleva una imagen. */
function aplanar() {
  if (plano) return
  const aqui = raiz.classList.contains('vivo') && guion.sec[guion.en(y).i].el      // si falla a mitad de camino, se sigue en el mismo capítulo
  plano = true; mundo = null; raiz.classList.remove('vivo'); raiz.classList.add('plano')
  const c = trailer.sec.querySelector('.cuadro'); c.prepend(marco); marco.style.visibility = 'visible'
  trailer.video.preload = 'metadata'; trailer.quieto = true; trailer.video.pause()
  textos(0); if (aqui) aqui.scrollIntoView()
}

async function arrancar() {
  if (window.__aLaApp) return
  if (forzar === 'plano' || sinMovimiento.matches || !hayWebGL()) return aplanar()
  raiz.classList.add('vivo'); guion.medir()
  // Al girar el teléfono se conserva el avance dentro del capítulo.
  let an = innerWidth
  const medir = () => {
    const s = guion.sec[guion.en(y).i], q = (y - s.ini) / (s.fin - s.ini); guion.medir()
    if (innerWidth !== an) { an = innerWidth; viaje = null; y = cam = s.ini + (s.fin - s.ini) * q; scrollTo(0, y) }
  }
  addEventListener('resize', medir); new ResizeObserver(medir).observe(document.body)
  sinMovimiento.addEventListener('change', () => { if (sinMovimiento.matches) location.reload() })
  requestAnimationFrame(cuadro)
  try {
    const { crearMundo } = await import('./mundo/index.js')
    const m = await crearMundo(lienzo, { movil, alFallar: aplanar })
    window.__mundo = m
    if (m.motor.costo > 40 && forzar !== '3d') return aplanar()               // sin una gráfica capaz iría a saltos (un M2 da 3)
    await m.cargarResto(navigator.connection?.saveData ? 0 : 2600)           // el titular ya se lee; a cambio, nada se traba al bajar
    if (plano) return
    mundo = m; mundo.empezar((performance.now() - t0) / 1000); raiz.classList.add('listo')
    if (!navigator.connection?.saveData) setTimeout(() => trailer.asomar(), 1200)
  } catch (e) { console.warn('[universo]', e); aplanar() }
}
arrancar()
