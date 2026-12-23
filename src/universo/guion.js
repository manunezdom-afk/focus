// Traduce la posición del scroll en «en qué capítulo voy y cuánto llevo».
// Cada <section data-cap> tiene un cuadro fijo (sticky) mientras dura.
//   p: 0→1 con el cuadro fijo · e: 0→1 al entrar · s: 0→1 al salir
const lim = (x) => Math.min(1, Math.max(0, x))

export class Guion {
  constructor(secciones) { this.sec = secciones.map((el) => ({ el, id: el.dataset.cap })); this.medir() }
  medir() {
    // El alto del cuadro fijo (svh), no el de la ventana: la barra del navegador móvil no debe mover la cámara.
    const vh = this.sec[0].el.firstElementChild.offsetHeight || innerHeight, y = scrollY
    for (const s of this.sec) { const r = s.el.getBoundingClientRect(); s.ini = r.top + y; s.fin = Math.max(s.ini + 1, r.bottom + y - vh) }
    this.sec.forEach((s, i) => {
      const a = this.sec[i - 1], b = this.sec[i + 1]
      s.desde = a ? (a.fin + s.ini) / 2 : -Infinity
      s.hasta = b ? (s.fin + b.ini) / 2 : Infinity
      // Tras el tráiler no hay corte: el video sigue en el hueco mientras la cámara se aleja.
      if (a?.id === 'cine') s.desde = a.hasta = a.fin
      if (a?.id === 'umbral') s.desde = a.hasta = a.fin
    })
    this.total = document.documentElement.scrollHeight - innerHeight
  }
  de(id) { return this.sec.find((s) => s.id === id) }
  en(y) {
    let i = this.sec.findIndex((s) => y < s.hasta); if (i < 0) i = this.sec.length - 1
    const s = this.sec[i]
    return {
      i, id: s.id, ant: this.sec[i - 1]?.id, sig: this.sec[i + 1]?.id,
      p: lim((y - s.ini) / (s.fin - s.ini)),
      e: s.desde === -Infinity ? 1 : lim((y - s.desde) / Math.max(1, s.ini - s.desde)),
      s: s.hasta === Infinity ? 0 : lim((y - s.fin) / Math.max(1, s.hasta - s.fin)),
    }
  }
  /** Progreso de una sección cualquiera, para el texto (0 antes, 1 después). */
  progreso(s, y) { return lim((y - s.ini) / (s.fin - s.ini)) }
}
