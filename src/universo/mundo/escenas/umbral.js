// Umbral: la tormenta de notas detenida alrededor de la marca, sobre agua negra.
// Al bajar, las notas se precipitan al centro y la cámara cruza la marca hacia el tráiler.
import * as THREE from 'three'
import { Agua, Chispas, Cupula, Marca, Notas, Polvo } from '../piezas.js'
import { encuadre, entra, entraSale, mez, rebote, sale, seguir, suave, textura, tramo } from '../util.js'

const Y = 0.98
export default class Umbral {
  constructor({ env, movil, renderer }) {
    this.env = env; this.r = renderer; this.movil = movil
    this.escena = new THREE.Scene(); this.camara = new THREE.PerspectiveCamera(35, 1, 0.01, 90)
    this.mira = { brillo: 0.17, raya: 0.5, vineta: 0.4 }
    this.t0 = null; this.giro = 0; this.punt = new THREE.Vector3(0, Y, 3); this.rayo = new THREE.Raycaster(); this.plano = new THREE.Plane(new THREE.Vector3(0, 0, 1), -0.9); this.piso = new THREE.Plane(new THREE.Vector3(0, 1, 0), 0)
  }
  async cargar() {
    const mapa = await textura(this.movil ? 'notas-m.webp' : 'notas.webp'), s = this.escena
    this.cupula = new Cupula({ luz: [0.0085, 0.0145, 0.038], iris: [0.0035, 0.0018, 0.011], nubes: 0.6 }); s.add(this.cupula.malla)
    this.agua = new Agua(this.r, { res: this.movil ? 512 : 960, calma: 0.075, borron: 0.7 }); s.add(this.agua.malla)
    this.marca = new Marca(this.env, this.movil ? { N: 200, M: 8 } : {}); this.marca.ventana(); this.marca.grupo.position.y = Y; s.add(this.marca.grupo)
    this.notas = new Notas(mapa, this.movil ? 90 : 170, { centro: [0, Y, 0], tam: 0.37 }); s.add(this.notas.malla)
    this.polvo = new Polvo(this.movil ? 30 : 70, { centro: [0, 1.7, 0] }); s.add(this.polvo.malla)
    this.chispas = new Chispas(this.movil ? 60 : 110, { vel: 2.6, tam: 0.007 }); this.chispas.malla.position.y = Y; s.add(this.chispas.malla)
    const l = new THREE.DirectionalLight(0xbfd0ff, 0.6); l.position.set(-2, 4, 3); s.add(l)
  }
  /** Empieza la entrada: la luz dibuja la marca. */
  empezar(t) { this.t0 = t }
  reposa() { this.t0 = null; this.nacio = false; this.otra = this.estela = 0; this.giro = 0 }
  tick({ p, t, dt, px, py, pv, vertical, asp }) {
    if (this.t0 === null) this.t0 = t
    const v = t - this.t0, dib = entraSale(tramo(0.15, 2.3, v)), nace = v - 2.2
    const corre = suave(0.3, 0.82, p), cruza = entraSale(tramo(0.56, 0.985, p)), junta = suave(0.36, 0.8, p)
    // Marca
    const m = this.marca, u = m.u; u.tm.value = t
    u.cabeza.value = dib >= 1 ? 2 : dib * 1.08 - 0.02
    u.glow.value = mez(0.9, 1.0, rebote(tramo(2.1, 3.4, v))) + 1.3 * Math.exp(-Math.max(nace, 0) * 2.6) * (nace > 0 ? 1 : 0) + junta * (1 - suave(0.8, 0.95, p)) * 1.2
    m.grupo.rotation.set(-py * 0.16 * (1 - cruza) + 0.05 * Math.sin(t * 0.5), px * 0.34 * (1 - cruza) + 0.12 * Math.sin(t * 0.37) * (1 - cruza), 0)
    m.grupo.position.y = Y + 0.02 * Math.sin(t * 0.8) * (1 - cruza)
    m.hueco.visible = v > 1.6
    // Notas: giran, y al bajar caen al centro en espiral.
    this.giro += dt * (0.05 + pv * 0.05); const n = this.notas.u
    n.t.value = t; n.giro.value = this.giro + entra(corre, 2) * 5.5; n.junta.value = junta; n.aparece.value = tramo(0.5, 3.2, v); n.luz.value = 0.35 * dib + u.glow.value * 0.95
    this.rayo.setFromCamera({ x: px, y: py }, this.camara)
    const q = this.rayo.ray.intersectPlane(this.plano, new THREE.Vector3()); if (q) this.punt.lerp(q, 1 - Math.exp(-dt / 0.09))
    n.punt.value.copy(this.punt); n.empuje.value = seguir(n.empuje.value, this.movil ? 0 : 0.55 + Math.min(pv, 1) * 0.6, 0.3, dt) * (1 - junta)
    n.velo.value = 1 - suave(0.16, 0.4, p); vertical ? n.zona.value.set(0, -0.56, 1.3, 0.5) : n.zona.value.set(-0.52, 0.02, 0.62, 0.62)
    // Agua: anillo al nacer, gotas bajo la marca y estela del puntero.
    const a = this.agua; a.u.t.value = t; a.u.fuerza.value = mez(0.95, 0.4, cruza)
    if (nace > 0 && !this.nacio) { this.nacio = true; a.gota(0, 0, 1.6, t) }
    if (this.nacio && t > (this.otra ?? 0)) { this.otra = t + 4.2; a.gota(0, 0, 0.5, t) }
    const w = this.rayo.ray.intersectPlane(this.piso, new THREE.Vector3())
    if (w && pv > 0.35 && w.z > -7 && t > (this.estela ?? 0)) { this.estela = t + 0.22; a.gota(w.x, w.z, 0.32, t) }
    this.chispas.a(nace > 0 && nace < 2.6 ? nace : p > 0.74 && p < 0.99 ? (p - 0.74) * 5 : -1)
    this.polvo.u.t.value = t; this.polvo.u.op.value = 0.9 * sale(tramo(0.6, 3, v)); this.polvo.u.h.value = innerHeight
    this.cupula.u.t.value = t; this.cupula.u.foco.value = 0.25 + 0.75 * dib + 0.6 * junta * (1 - cruza)
    // Cámara: flota, retrocede un poco cuando todo se junta y cruza la marca.
    const c = this.camara, lejos = vertical ? 7.3 : Math.max(4.9, 7.6 / Math.max(asp, 1.2)), z = mez(lejos + 0.35 * Math.sin(junta * Math.PI), 0.012, cruza)
    c.fov = mez(35, 52, cruza); c.position.set(px * 0.28 * (1 - cruza), mez(Y + 0.12 + py * 0.12, Y, cruza), z); c.lookAt(0, Y, z - 4)
    c.rotation.z = 0.5 * Math.sin(cruza * Math.PI) * 0.35
    const lado = 1 - suave(0.3, 0.6, p)
    encuadre(c, vertical ? 0 : 0.36 * lado, vertical ? 0.36 * lado : 0.02 * lado)
    // El tráiler se centra en el hueco y se queda en su sitio al cruzar.
    this.video = { x: vertical ? 0 : 0.36 * lado, y: vertical ? 0.36 * lado : 0.02 * lado, s: mez(vertical ? 1.4 : 0.6, 1, suave(0.5, 0.8, p)) }
    this.mira.brillo = 0.15 + 0.1 * junta; this.lleno = cruza > 0.985
  }
}
