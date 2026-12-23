// El tráiler: un solo <video>, detrás del mundo 3D. Se asoma sin sonido por la
// marca y, en su capítulo, ocupa la pantalla con sus controles.
export class Trailer {
  constructor(raiz) {
    this.video = raiz.querySelector('#trailer'); this.marco = raiz.querySelector('#cine'); this.sec = raiz.querySelector('[data-cap="cine"]')
    const $ = (s) => this.sec.querySelector(s)
    this.bPlay = $('[data-cine="play"]'); this.bSonido = $('[data-cine="sonido"]'); this.bGrande = $('[data-cine="grande"]'); this.linea = $('[data-cine="linea"]'); this.invita = $('[data-cine="invita"]'); this.toque = $('[data-cine="toque"]')
    this.activo = false; this.quieto = false; this.volumen = 1
    const v = this.video
    v.muted = true
    this.invita.addEventListener('click', () => this.conSonido())
    this.bPlay.addEventListener('click', () => this.alternar()); this.toque.addEventListener('click', () => this.alternar())
    this.bSonido.addEventListener('click', () => { v.muted = !v.muted; if (!v.muted) { v.volume = 1; this.sec.classList.add('con-sonido') } this.pintar() })
    this.bGrande.addEventListener('click', () => this.grande())
    this.linea.addEventListener('pointerdown', () => { this.arrastra = true }); for (const e of ['pointerup', 'pointercancel']) addEventListener(e, () => { this.arrastra = false })
    this.linea.addEventListener('input', () => { if (v.duration) v.currentTime = (this.linea.value / 1000) * v.duration })
    this.linea.addEventListener('keydown', (e) => { const s = { ArrowRight: 5, ArrowUp: 5, ArrowLeft: -5, ArrowDown: -5 }[e.key]; if (s && v.duration) { e.preventDefault(); v.currentTime = Math.min(v.duration, Math.max(0, v.currentTime + s)) } })
    for (const e of ['play', 'pause', 'volumechange', 'ended', 'loadedmetadata']) v.addEventListener(e, () => this.pintar())
    v.addEventListener('timeupdate', () => { if (v.duration && !this.arrastra) this.linea.value = Math.round((v.currentTime / v.duration) * 1000); this.linea.setAttribute('aria-valuetext', `${Math.floor(v.currentTime)} de ${Math.floor(v.duration || 75)} segundos`) })
    v.addEventListener('ended', () => { if (v.muted) { v.currentTime = 0; v.play().catch(() => {}) } else this.sec.classList.remove('con-sonido') })
    this.pintar()
  }
  /** Reproduce sin sonido si el navegador lo permite. */
  asomar() { if (!this.quieto && this.video.paused) this.video.play().catch(() => {}) }
  conSonido() { const v = this.video; this.quieto = false; v.muted = false; v.volume = 1; v.currentTime = 0; this.sec.classList.add('con-sonido'); v.play().catch((e) => { if (e.name !== 'NotAllowedError') return; v.muted = true; v.play().catch(() => {}) }) }
  alternar() { const v = this.video; if (v.paused) { this.quieto = false; v.play().catch(() => {}) } else { this.quieto = true; v.pause() } }
  grande() {
    const v = this.video
    if (document.fullscreenElement) document.exitFullscreen()
    else if (v.requestFullscreen) v.requestFullscreen().catch(() => {})
    else v.webkitEnterFullscreen?.()                        // iPhone
  }
  /** visto 0→1: cuánto del tráiler está a la vista. Baja el volumen al irse y pausa fuera de cuadro. */
  presencia(visto) {
    const v = this.video
    if (visto <= 0.01) { if (!v.paused && !document.fullscreenElement) { v.pause(); this.auto = true } return }
    if (this.auto) { this.auto = false; if (!this.quieto) v.play().catch(() => {}) }
    if (!v.muted) v.volume = Math.min(1, Math.max(0, visto))
  }
  pintar() {
    const v = this.video, on = !v.paused && !v.ended
    this.bPlay.setAttribute('aria-label', on ? 'Pausar el tráiler' : 'Reproducir el tráiler'); this.bPlay.classList.toggle('on', on)
    this.bSonido.setAttribute('aria-label', v.muted ? 'Activar el sonido' : 'Quitar el sonido'); this.bSonido.classList.toggle('on', !v.muted)
    this.sec.classList.toggle('en-pausa', !on)
  }
}
