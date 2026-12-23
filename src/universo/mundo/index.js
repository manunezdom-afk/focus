// El mundo: carga las escenas en orden, elige cuál se dibuja y cómo se pasa de una a otra.
import { Motor } from './motor.js'
import { estudio } from './piezas.js'
import { entra, lim } from './util.js'

const ESCENAS = {
  umbral: () => import('./escenas/umbral.js'),
  dia: () => import('./escenas/dia.js'),
  voz: () => import('./escenas/voz.js'),
  espacio: () => import('./escenas/espacio.js'),
  ciudad: () => import('./escenas/ciudad.js'),
  amigo: () => import('./escenas/amigo.js'),
  amanecer: () => import('./escenas/amanecer.js'),
}
// Cómo se cruza cada frontera. Sin entrada: corte por el agujero (el tráiler hace de puente).
const CRUCES = {
  'dia>voz': { barrido: 1, dir: [0, 1] }, 'voz>espacio': { barrido: 1, dir: [1, 0.06] }, 'espacio>ciudad': { barrido: 0, luz: 0.5 },
  'ciudad>amigo': { barrido: 1, dir: [1, -0.1] }, 'amigo>amanecer': { barrido: 0 },
}

export async function crearMundo(lienzo, { movil, alFallar, alAvanzar }) {
  const motor = new Motor(lienzo, { movil })
  await document.fonts?.load('600 40px "Inter Display"', 'áñ¿').catch(() => {})
  const ctx = { env: estudio(motor.r), movil, renderer: motor.r }
  const listas = {}, cargando = {}, fallos = {}
  const preparar = (id) => (cargando[id] ??= (async () => {
    const e = new (await ESCENAS[id]()).default(ctx)
    await e.cargar()
    e.redim?.(motor.asp)
    e.camara.aspect = motor.asp; e.camara.updateProjectionMatrix()
    await motor.precalentar(e.escena, e.camara)
    listas[id] = e; alAvanzar?.(id)
  })().catch((err) => {
    console.warn('[universo] no se pudo preparar', id, err)
    // Una descarga cortada se reintenta al llegar al capítulo; mientras, el texto se lee sobre el fondo.
    if ((fallos[id] = (fallos[id] ?? 0) + 1) < 4) setTimeout(() => { delete cargando[id] }, 1500 * fallos[id])
  }))
  await preparar('umbral')

  let n = 0, lentos = 0, limite = 25, base = 0, medidos = 0, suma = 0, oculto = false, perdido = false
  lienzo.addEventListener('webglcontextlost', (e) => { e.preventDefault(); perdido = true; alFallar?.() })
  addEventListener('resize', () => { motor.redim(); for (const e of Object.values(listas)) { e.camara.aspect = motor.asp; e.redim?.(motor.asp) } })
  const ocultar = (v) => { if (v !== oculto) { oculto = v; lienzo.style.visibility = v ? 'hidden' : 'visible' } }

  /** Baja la resolución si el equipo no alcanza a mantener el ritmo. */
  const cuidar = (dt) => {
    if (dt > 0.2) return
    suma += dt; if (++medidos < 45) return
    const ms = (suma / medidos) * 1000; suma = medidos = 0
    // Si bajar no mejora el ritmo, el tope lo pone el navegador (modo de bajo consumo): se recupera la nitidez.
    if (motor.escala === 1) base = ms
    else if (motor.escala < 0.7 && ms > base * 0.93) { limite = base * 1.3; lentos = 0; motor.escala = 1; return motor.redim() }
    if (ms > limite && motor.escala > 0.5) { if (++lentos >= 2) { lentos = 0; motor.escala *= 0.82; motor.redim() } } else lentos = 0
  }

  return {
    listas, motor,
    /** Deja lista el resto en segundo plano, de a una para no trabar la página. */
    async cargarResto() { for (const id of Object.keys(ESCENAS)) { await preparar(id); await new Promise((r) => setTimeout(r, 60)) } },
    empezar: (t) => listas.umbral.empezar(t),
    senal(id, valor) { listas[id]?.senal?.(valor) },
    get oculto() { return oculto },
    /** Dónde va el <video> detrás del hueco: x, y en mitades de pantalla; s escala; r grados. null: pantalla completa. */
    video: null,
    /** est: { id, ant, sig, p, e, s } del guion; m: { t, dt, px, py, pv }. */
    dibujar(est, m) {
      if (perdido) return
      this.video = null
      if (est.id === 'cine') return ocultar(true)
      const esc = listas[est.id]
      if (!esc) { preparar(est.id); return ocultar(true) }
      const cEnt = CRUCES[`${est.ant}>${est.id}`], cSal = CRUCES[`${est.id}>${est.sig}`]
      let tra = 0, c = null
      if (cEnt && est.e < 1) { tra = entra(1 - est.e, 2); c = cEnt }
      if (cSal && est.s > 0) { tra = entra(est.s, 2); c = cSal }
      esc.tick({ ...m, p: est.p, e: est.e, s: est.s, asp: motor.asp, vertical: motor.asp < 0.85, movil })
      if (esc.lleno) return ocultar(true)
      this.video = esc.video ?? null
      ocultar(false)
      const luz = c?.luz ?? 0
      motor.cuadroDe(esc.escena, esc.camara, esc.mira, c ? { tra, barrido: c.barrido, dir: c.dir, caida: entra(tra, 2) * (1 - luz), destello: luz * (c === cEnt ? 10 : 1) * lim((tra - 0.45) / 0.55) ** 2 } : {}, n++)
      cuidar(m.dt)
    },
  }
}
