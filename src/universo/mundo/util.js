// Utilidades del mundo 3D: curvas, azar repetible, texturas y trozos de GLSL.
import * as THREE from 'three'

export const TAU = Math.PI * 2
export const lim = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x))
export const mez = (a, b, k) => a + (b - a) * k
/** 0→1 lineal entre a y b. */
export const tramo = (a, b, x) => lim((x - a) / (b - a))
/** 0→1 suavizado entre a y b. */
export const suave = (a, b, x) => { const k = tramo(a, b, x); return k * k * (3 - 2 * k) }
/** Sube entre a y b, baja entre c y d. */
export const ventana = (a, b, c, d, x) => suave(a, b, x) * (1 - suave(c, d, x))
export const sale = (x, n = 3) => 1 - (1 - lim(x)) ** n
export const entra = (x, n = 3) => lim(x) ** n
export const entraSale = (x) => { x = lim(x); return x < 0.5 ? 4 * x ** 3 : 1 - (-2 * x + 2) ** 3 / 2 }
export const rebote = (x) => (x <= 0 ? 0 : x >= 1 ? 1 : 1 - Math.exp(-6 * x) * Math.cos(9 * x))
/** Acerca un valor a su meta sin depender de los cuadros por segundo. tau en segundos. */
export const seguir = (v, meta, tau, dt) => meta + (v - meta) * Math.exp(-dt / tau)

export function azar(semilla) {
  let s = semilla >>> 0
  return () => { s = (s + 0x6d2b79f5) >>> 0; let x = Math.imul(s ^ (s >>> 15), 1 | s); x = (x + Math.imul(x ^ (x >>> 7), 61 | x)) ^ x; return ((x ^ (x >>> 14)) >>> 0) / 4294967296 }
}

const cargador = new THREE.TextureLoader()
const guardadas = new Map()
/** Textura de /universo/tex/. La misma ruta se descarga una sola vez. */
export function textura(nombre, { srgb = true, repetir = false, mip = true, aniso = 8 } = {}) {
  if (guardadas.has(nombre)) return guardadas.get(nombre)
  const p = cargador.loadAsync(`/universo/tex/${nombre}`).then(async (t) => {
    await t.image.decode?.().catch(() => {})                               // se descomprime fuera del hilo principal
    t.colorSpace = srgb ? THREE.SRGBColorSpace : THREE.NoColorSpace
    t.anisotropy = aniso
    if (repetir) t.wrapS = t.wrapT = THREE.RepeatWrapping
    if (!mip) { t.generateMipmaps = false; t.minFilter = THREE.LinearFilter }
    return t
  })
  guardadas.set(nombre, p); p.catch(() => guardadas.delete(nombre))       // una descarga cortada se puede repetir
  return p
}

/** Lienzo 2D → textura. dibujar(g, w, h). */
export function lienzo(w, h, dibujar) {
  const c = document.createElement('canvas'); c.width = w; c.height = h
  dibujar(c.getContext('2d'), w, h)
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8
  return t
}
export const LETRA = '"Inter Display", system-ui, -apple-system, "Segoe UI", sans-serif'

/** Desplaza la imagen en pantalla sin mover la cámara (nx, ny en mitades de pantalla: −1…1). */
export function encuadre(cam, nx = 0, ny = 0) {
  cam.updateProjectionMatrix()
  cam.projectionMatrix.elements[8] = -nx
  cam.projectionMatrix.elements[9] = -ny
  cam.projectionMatrixInverse.copy(cam.projectionMatrix).invert()
}

/** Hombro para las luces: hasta 1 no toca nada y lo más intenso se queda en 2.4. Va al final de cada material. */
export const TECHO = /* glsl */ `
vec3 techo(vec3 c){ float y=max(c.r,max(c.g,c.b)); return y>1.?c*((1.+1.4*(1.-exp((1.-y)*.55)))/y):max(c,0.); }
`
export const RUIDO = /* glsl */ `
float azar1(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float ruido(vec2 p){ vec2 i=floor(p), f=fract(p); f=f*f*(3.-2.*f);
  return mix(mix(azar1(i),azar1(i+vec2(1.,0.)),f.x),mix(azar1(i+vec2(0.,1.)),azar1(i+vec2(1.,1.)),f.x),f.y); }
float nube(vec2 p){ float a=.5,s=0.; for(int i=0;i<4;i++){ s+=a*ruido(p); p=mat2(1.6,1.2,-1.2,1.6)*p; a*=.5; } return s; }
`
