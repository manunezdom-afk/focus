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
  let fila = Promise.resolve()
  let ensayando = 0, movido = 0, aqui = null, telon = true               // con el telón cerrado todavía no se ve el mundo
  const cuadro = () => new Promise((r) => (document.hidden ? setTimeout(r, 30) : requestAnimationFrame(() => r())))
  const falta = (id) => id in ESCENAS && !listas[id], urge = () => aqui && (falta(aqui.id) || (falta(aqui.sig) && (aqui.id === 'cine' || aqui.p > 0.55)))
  /** Con el mundo a la vista, preparar una escena ocupa la GPU y se nota: se hace con la página quieta, salvo que ya haga falta. */
  const turno = async () => {
    if (telon) return
    await motor.alDia(); await cuadro()
    while (!urge() && performance.now() - movido < 220) await cuadro()
  }
  // Reloj del ensayo: antes de la entrada, pero después del «nunca» (−99) que usan las escenas.
  const quieto = { t: -50, dt: 1 / 60, px: 0, py: 0, pv: 0, movil }
  const pone = (e, p, ent = 1, s = 0) => e.tick({ ...quieto, p, e: ent, s, asp: motor.asp, vertical: motor.asp < 0.85 })
  /** Dibuja la escena en miniatura, un material por cuadro: lo que la GPU prepara la primera vez no se nota al llegar. */
  const ensayar = async (e) => {
    ensayando++
    try {
      e.empezar?.(quieto.t - 10)
      e.porPartes = true; pone(e, 0.5); const mallas = [], vistos = new Set()
      e.escena.traverse((o) => { if (o.isMesh || o.isPoints) mallas.push(o) })
      for (const m of mallas) {
        if (vistos.has(m.material.uuid)) continue
        vistos.add(m.material.uuid)
        const antes = mallas.map((o) => o.visible), padres = [], culled = m.frustumCulled
        for (const o of mallas) o.visible = o === m || !!o.getRenderTarget      // con los espejos puestos: el reflejo se prepara a la vez
        for (let q = m.parent; q; q = q.parent) { padres.push([q, q.visible]); q.visible = true }
        m.frustumCulled = false; motor.ensayar(e.escena, e.camara); m.frustumCulled = culled
        for (const [q, v] of padres) q.visible = v
        mallas.forEach((o, i) => { o.visible = antes[i] })
        await turno()
      }
      e.porPartes = false
      for (const [p, ent, s] of [[1, 1, 0.6], [0.75, 1, 0], [0.3, 1, 0], [0, 0.6, 0]]) { pone(e, p, ent, s); motor.ensayar(e.escena, e.camara); await turno() }
      e.reposa?.()
    } finally { e.porPartes = false; ensayando-- }
  }
  const preparar = (id) => (cargando[id] ??= (async () => {
    const { default: Escena } = await ESCENAS[id]()
    await turno()
    const e = new Escena(ctx)
    await e.cargar()
    e.redim?.(motor.asp)
    e.camara.aspect = motor.asp; e.camara.updateProjectionMatrix()
    await motor.precalentar(e.escena, e.camara)
    const mia = fila; let paso; fila = new Promise((r) => { paso = r })     // se ensaya de a una
    try { await mia; await ensayar(e); await motor.alDia() } finally { paso() }
    listas[id] = e; alAvanzar?.(id)
  })().catch((err) => {
    console.warn('[universo] no se pudo preparar', id, err)
    // Una descarga cortada se reintenta al llegar al capítulo; mientras, el texto se lee sobre el fondo.
    if ((fallos[id] = (fallos[id] ?? 0) + 1) < 4) setTimeout(() => { delete cargando[id] }, 1500 * fallos[id])
  }))
  await Promise.all([preparar('umbral'), motor.adelantar()])
  if (listas.umbral) { const u = listas.umbral; u.empezar(quieto.t - 10); pone(u, 0.2); motor.cuadroDe(u.escena, u.camara, u.mira, { tra: 0.5, barrido: 1, dir: [0, 1] }); motor.calibrar(() => motor.cuadroDe(u.escena, u.camara, u.mira)); u.reposa() }

  let lentos = 0, limite = 22, base = 0, antes = 0, oculto = false, perdido = false
  const tiempos = []
  lienzo.addEventListener('webglcontextlost', (e) => { e.preventDefault(); perdido = true; alFallar?.() })
  addEventListener('resize', () => { motor.redim(); for (const e of Object.values(listas)) { e.camara.aspect = motor.asp; e.redim?.(motor.asp) } })
  const ocultar = (v) => { if (v !== oculto) { oculto = v; lienzo.style.visibility = v ? 'hidden' : 'visible' } }

  /** Afloja la calidad si el ritmo no se sostiene. Mira la mediana: un tirón suelto no cuenta. */
  const cuidar = () => {
    const ya = performance.now(), dt = ya - antes; antes = ya
    if (dt > 250 || ensayando) { tiempos.length = 0; return }
    tiempos.push(dt); if (tiempos.length < 40) return
    const ms = tiempos.sort((a, b) => a - b)[20]; tiempos.length = 0
    // Si aflojar no mejora el ritmo, el tope lo pone el navegador (modo de bajo consumo): se recupera la nitidez.
    if (motor.paso === 0) base = ms
    else if (motor.paso >= 2 && ms > base * 0.93) { limite = base * 1.3; lentos = 0; return motor.recuperar() }
    if (ms > limite) { if (++lentos >= 2) { lentos = 0; motor.aflojar() } } else lentos = 0
  }

  return {
    listas, motor,
    /** Prepara las demás escenas con el telón cerrado. Lo que no alcance en `ms` sigue después, sin apuro. */
    async cargarResto(ms) { await Promise.race([Promise.all(Object.keys(ESCENAS).map(preparar)), new Promise((r) => setTimeout(r, ms))]) },
    /** Sube el telón: empieza la entrada. */
    empezar(t) { telon = false; listas.umbral.empezar(t) },
    senal(id, valor) { listas[id]?.senal?.(valor) },
    get oculto() { return oculto },
    /** Dónde va el <video> detrás del hueco: x, y en mitades de pantalla; s escala; r grados. null: pantalla completa. */
    video: null,
    /** est: { id, ant, sig, p, e, s } del guion; m: { t, dt, px, py, pv }. */
    dibujar(est, m) {
      if (perdido) return
      if (!aqui || aqui.id !== est.id || aqui.p !== est.p || aqui.e !== est.e || aqui.s !== est.s) movido = performance.now()
      aqui = { id: est.id, sig: est.sig, p: est.p, e: est.e, s: est.s }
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
      motor.cuadroDe(esc.escena, esc.camara, esc.mira, c ? { tra, barrido: c.barrido, dir: c.dir, caida: entra(tra, 2) * (1 - luz), destello: luz * (c === cEnt ? 10 : 1) * lim((tra - 0.45) / 0.55) ** 2 } : {})
      cuidar()
    },
  }
}
