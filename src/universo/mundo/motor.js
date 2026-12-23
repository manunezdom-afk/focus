// Motor de imagen: dibuja la escena activa en rango alto y la revela con
// resplandor, destello horizontal y barridos, como el tráiler.
//
// Reglas para que la imagen quede limpia y vaya fluida:
//  · Nada de azar por píxel (ni grano ni muestras sorteadas): estirado por el navegador se ve como arena.
//  · Las luces se doman antes de promediar las muestras (TECHO); si no, los bordes brillantes salen dentados.
//  · La resolución se decide al cargar, con lo que el equipo rinde de verdad (medir).
//
// El lienzo es transparente donde una escena escribe alfa 0 («agujero»): por
// ahí se ve el <video> que vive detrás. Así el tráiler se asoma por la marca
// sin pasar por la GPU ni cambiar de color.
import * as THREE from 'three'
import { FXAAShader } from 'three/examples/jsm/shaders/FXAAShader.js'
import { TECHO } from './util.js'

// Los materiales de three.js pasan todos por aquí: también se doman.
THREE.ShaderChunk.common += TECHO
THREE.ShaderChunk.opaque_fragment = THREE.ShaderChunk.opaque_fragment.replace('gl_FragColor = vec4( outgoingLight, diffuseColor.a );', 'gl_FragColor = vec4( techo( outgoingLight ), diffuseColor.a );')

const V = 'varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,0.,1.); }'
const PASOS = [[1, 4], [0.85, 4], [0.74, 2], [0.62, 2], [0.52, 0]]            // si el equipo no alcanza: [escala, muestras]

export class Motor {
  constructor(lienzo, { movil = false } = {}) {
    this.movil = movil; this.el = lienzo
    const r = this.r = new THREE.WebGLRenderer({ canvas: lienzo, alpha: true, premultipliedAlpha: true, antialias: false, depth: false, stencil: false, powerPreference: 'high-performance' })
    r.outputColorSpace = THREE.LinearSRGBColorSpace        // el revelado codifica sRGB al final
    r.toneMapping = THREE.NoToneMapping
    r.autoClear = false
    r.info.autoReset = false
    r.debug.checkShaderErrors = false                     // revisarlos detiene la página hasta que la GPU termina cada uno
    this.paso = 0; this.tope = movil ? 1.25e6 : 2.4e6        // píxeles que se dibujan
    this.niveles = movil ? 4 : 5
    this.cam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1)
    this.cuadro = new THREE.Mesh(new THREE.PlaneGeometry(2, 2)); this.cuadro.frustumCulled = false
    this.sc = new THREE.Scene(); this.sc.add(this.cuadro)
    const mat = (uniforms, f) => new THREE.ShaderMaterial({ uniforms, vertexShader: V, fragmentShader: 'varying vec2 v;' + f, depthTest: false, depthWrite: false, blending: THREE.NoBlending })
    // Mitad: las muestras muy brillantes pesan menos, así un punto suelto no centellea en el resplandor.
    this.mitad = mat({ m: { value: null }, px: { value: new THREE.Vector2() } }, `uniform sampler2D m; uniform vec2 px; vec4 s(vec2 o){ vec3 c=min(texture2D(m,v+o*px).rgb,vec3(40.)); float w=1./(1.+max(c.r,max(c.g,c.b))); return vec4(c*w,w); }
      void main(){ vec4 c=s(vec2(0.))+s(vec2(-1.,-1.))+s(vec2(1.,-1.))+s(vec2(-1.,1.))+s(vec2(1.,1.)); gl_FragColor=vec4(c.rgb/c.a,1.); }`)
    this.baja = mat({ m: { value: null }, px: { value: new THREE.Vector2() }, uno: { value: 0 } }, `uniform sampler2D m; uniform vec2 px; uniform float uno;
      vec3 s(vec2 o){ return texture2D(m,v+o*px).rgb; }
      void main(){ vec3 c=s(vec2(0.))*.25+(s(vec2(-1.,-1.))+s(vec2(1.,-1.))+s(vec2(-1.,1.))+s(vec2(1.,1.)))*.1875; if(uno>.5){ float l=max(c.r,max(c.g,c.b)); c*=smoothstep(.22,1.05,l)*1.35; } gl_FragColor=vec4(c,1.); }`)
    this.sube = mat({ m: { value: null }, n: { value: null }, px: { value: new THREE.Vector2() } }, `uniform sampler2D m,n; uniform vec2 px;
      vec3 s(vec2 o){ return texture2D(n,v+o*px).rgb; }
      void main(){ vec3 c=s(vec2(0.))*4.+(s(vec2(-1.,0.))+s(vec2(1.,0.))+s(vec2(0.,-1.))+s(vec2(0.,1.)))*2.+s(vec2(-1.,-1.))+s(vec2(1.,-1.))+s(vec2(-1.,1.))+s(vec2(1.,1.)); gl_FragColor=vec4(texture2D(m,v).rgb+c/16.*.95,1.); }`)
    this.linea = mat({ m: { value: null }, d: { value: 1 }, uno: { value: 1 } }, `float c2(float x){return x*x;} uniform sampler2D m; uniform float d,uno; void main(){ vec3 c=vec3(0.); float w=0.; for(int i=-7;i<=7;i++){ float g=exp(-c2(float(i)/4.)); vec3 s=texture2D(m,v+vec2(float(i)*d,0.)).rgb; if(uno>.5) s=max(s-.55,0.); c+=s*g; w+=g; } gl_FragColor=vec4(c/w,1.); }`)
    // Barrido de las transiciones en dos pasadas de 10: equivalen a 100 muestras seguidas, sin sorteo.
    this.barre = mat({ m: { value: null }, dir: { value: new THREE.Vector2() }, tra: { value: 0 }, barrido: { value: 0 }, fino: { value: 1 } }, `uniform sampler2D m; uniform vec2 dir; uniform float tra,barrido,fino;
      void main(){ vec3 c=vec3(0.); float w=0.; for(int i=0;i<10;i++){ float k=(float(i)+.5)/10., g=fino>.5?1.:mix(1.-.6*k,1.-.75*(2.*k-1.)*(2.*k-1.),barrido), q=fino>.5?(k-.5)*.1:k-.5*barrido; vec2 o=mix(-(v-.5)*q*tra*.62,dir*q*tra*.55,barrido); c+=texture2D(m,clamp(v+o,.002,.998)).rgb*g; w+=g; } gl_FragColor=vec4(c/w,1.); }`)
    this.revela = mat({
      m: { value: null }, b: { value: null }, s: { value: null }, d: { value: null }, asp: { value: 1 },
      brillo: { value: 0.16 }, raya: { value: 0.35 }, vin: { value: 0.34 }, expo: { value: 1 }, tra: { value: 0 }, destello: { value: 0 }, tinte: { value: new THREE.Color(0.42, 0.55, 1) },
    }, `uniform sampler2D m,b,s,d; uniform float asp,brillo,raya,vin,expo,tra,destello; uniform vec3 tinte;
      vec3 hombro(vec3 x){ const float a=.70; return mix(x,a+(1.-a)*tanh((x-a)/(1.-a)),step(a,x)); }
      void main(){
        vec2 e=v-.5; vec4 c=texture2D(m,v);
        if(tra>.002) c.rgb=mix(c.rgb,texture2D(d,v).rgb,smoothstep(0.,.12,tra));
        vec3 q=c.rgb+texture2D(b,v).rgb*(brillo+tra*.12)+texture2D(s,v).rgb*vec3(.45,.6,1.)*raya;
        vec2 z=e*vec2(min(asp,1.2),min(1./asp,1.2))*1.25; q*=1.-vin*smoothstep(.15,1.1,dot(z,z)*1.6);
        q=q*expo+tinte*destello;
        q=hombro(max(q,0.)); q=mix(12.92*q,1.055*pow(max(q,1e-5),vec3(1./2.4))-.055,step(.0031308,q));
        // Medio nivel de 255, fijo: evita franjas en los degradados y no se ve.
        q+=(fract(52.9829189*fract(dot(gl_FragCoord.xy,vec2(.06711056,.00583715))))-.5)/255.*c.a;
        gl_FragColor=vec4(q,clamp(c.a+destello,0.,1.));
      }`)
    this.suaviza = new THREE.ShaderMaterial({ uniforms: { tDiffuse: { value: null }, resolution: { value: new THREE.Vector2() } }, vertexShader: 'varying vec2 vUv; void main(){ vUv=uv; gl_Position=vec4(position.xy,0.,1.); }', fragmentShader: FXAAShader.fragmentShader.replace('_SubpixelBlending = 1.0', '_SubpixelBlending = 0.3'), depthTest: false, depthWrite: false, blending: THREE.NoBlending })
    this.redim()
  }

  get escala() { return PASOS[this.paso][0] }
  /** Un escalón menos de calidad. Devuelve false si ya no queda ninguno. */
  aflojar() { if (this.paso >= PASOS.length - 1) return false; this.paso++; this.redim(); return true }
  recuperar() { this.paso = 0; this.redim() }

  redim() {
    // El lienzo mide 100lvh: no cambia cuando el teléfono esconde su barra.
    const w = this.el.clientWidth || innerWidth, h = this.el.clientHeight || innerHeight, [esc, tope] = PASOS[this.paso]
    // En pantallas densas rinden más los píxeles que las muestras: 2 por píxel y el resto en resolución.
    const fina = (devicePixelRatio || 1) >= 1.5, muestras = this.muestras = Math.min(tope, fina ? 2 : 4)
    const dpr = Math.min(devicePixelRatio || 1, 2, Math.sqrt(this.tope / (w * h))) * esc
    const W = Math.max(2, Math.round(w * dpr)), H = Math.max(2, Math.round(h * dpr))
    if (this.W === W && this.H === H) return
    this.W = W; this.H = H; this.w = w; this.h = h; this.asp = w / h
    this.r.setPixelRatio(1); this.r.setSize(W, H, false)
    this.liberar()
    const rt = (a, b, o = {}) => new THREE.WebGLRenderTarget(Math.max(2, a), Math.max(2, b), { type: THREE.UnsignedInt101111Type, format: THREE.RGBFormat, depthBuffer: false, generateMipmaps: false, ...o })
    this.a = rt(W, H, { type: THREE.HalfFloatType, format: THREE.RGBAFormat, depthBuffer: true, samples: muestras })
    this.plana = rt(W, H, { type: THREE.UnsignedByteType, format: THREE.RGBAFormat })
    let x = W >> 1, y = H >> 1
    const alto = { type: THREE.HalfFloatType, format: THREE.RGBAFormat }       // aquí se ven los degradados: con menos precisión salen franjas
    this.media = [rt(x, y, alto), rt(x, y, alto), rt(x, y, alto)]
    this.mips = []; for (let i = 0; i < this.niveles; i++) { x >>= 1; y >>= 1; this.mips.push([rt(x, y), rt(x, y)]) }
    this.ray = [rt(W >> 3, H >> 2), rt(W >> 3, H >> 2)]
  }
  get todas() { return [this.a, this.plana, ...(this.media ?? []), ...(this.mips?.flat() ?? []), ...(this.ray ?? [])].filter(Boolean) }
  liberar() { this.todas.forEach((t) => t.dispose()) }

  pasar(m, destino) { this.cuadro.material = m; this.r.setRenderTarget(destino); this.r.render(this.sc, this.cam) }

  /** Dibuja una escena. mira: ajustes de revelado; cruce: { tra, barrido, dir, destello, caida }. */
  cuadroDe(escena, camara, mira = {}, cruce = {}) {
    const r = this.r, tra = cruce.tra ?? 0
    r.info.reset()
    r.setRenderTarget(this.a); r.setClearColor(0x000000, 1); r.clear()
    r.render(escena, camara)
    const M = this.mitad.uniforms; M.m.value = this.a.texture; M.px.value.set(1 / this.W, 1 / this.H); this.pasar(this.mitad, this.media[0])
    let src = this.media[0]
    this.mips.forEach(([d], i) => { const u = this.baja.uniforms; u.m.value = src.texture; u.px.value.set(1 / src.width, 1 / src.height); u.uno.value = i ? 0 : 1; this.pasar(this.baja, d); src = d })
    let up = this.mips[this.niveles - 1][0]
    for (let i = this.niveles - 2; i >= 0; i--) { const [d, o] = this.mips[i], u = this.sube.uniforms; u.m.value = d.texture; u.n.value = up.texture; u.px.value.set(1 / up.width, 1 / up.height); this.pasar(this.sube, o); up = o }
    const L = this.linea.uniforms
    L.m.value = this.mips[0][0].texture; L.uno.value = 1; L.d.value = 0.0045; this.pasar(this.linea, this.ray[0])
    L.m.value = this.ray[0].texture; L.uno.value = 0; L.d.value = 0.022; this.pasar(this.linea, this.ray[1])
    if (tra > 0.002) {
      const b = this.barre.uniforms; b.tra.value = tra; b.barrido.value = cruce.barrido ?? 0; if (cruce.dir) b.dir.value.set(...cruce.dir)
      b.fino.value = 1; b.m.value = this.media[0].texture; this.pasar(this.barre, this.media[1])
      b.fino.value = 0; b.m.value = this.media[1].texture; this.pasar(this.barre, this.media[2])
    }
    const u = this.revela.uniforms
    u.m.value = this.a.texture; u.b.value = up.texture; u.s.value = this.ray[1].texture; u.d.value = this.media[2].texture; u.asp.value = this.asp
    u.brillo.value = mira.brillo ?? 0.16; u.raya.value = mira.raya ?? 0.35; u.vin.value = mira.vineta ?? 0.34
    u.expo.value = (mira.expo ?? 1) * (1 - (cruce.caida ?? 0)); u.tra.value = tra; u.destello.value = cruce.destello ?? 0
    this.pasar(this.revela, this.plana)
    const f = this.suaviza.uniforms; f.tDiffuse.value = this.plana.texture; f.resolution.value.set(1 / this.W, 1 / this.H); this.pasar(this.suaviza, null)
  }

  /** Cuánto tarda la GPU en un cuadro, en ms. Espera a que termine de verdad. */
  medir(dibuja, tiempo = 90) {
    const gl = this.r.getContext(), px = new Uint8Array(4), listo = () => { this.r.setRenderTarget(null); gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px) }
    dibuja(); listo(); let mejor = 1e9; const fin = performance.now() + tiempo
    do { const i = performance.now(); dibuja(); dibuja(); listo(); mejor = Math.min(mejor, (performance.now() - i) / 2) } while (performance.now() < fin)
    return mejor
  }
  /** Elige cuántos píxeles dibujar para que un cuadro ocupe, como mucho, un tercio del tiempo disponible. */
  calibrar(dibuja) {
    const ms = this.ms = this.medir(dibuja), [piso, techo, meta] = this.movil ? [0.75e6, 1.7e6, 6.5] : [0.8e6, 3.2e6, 5.5], hoy = this.W * this.H
    this.costo = ms / (hoy / 1e6)                              // milisegundos por millón de píxeles
    this.tope = Math.min(techo, Math.max(piso, hoy * Math.min(meta / ms, 1.6))); this.redim()
  }

  /** Se cumple cuando la GPU termina lo que tiene pendiente. No detiene la página. */
  async alDia() {
    const gl = this.r.getContext(), f = gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE, 0); gl.flush()
    for (let i = 0; f && i < 200 && gl.getSyncParameter(f, gl.SYNC_STATUS) !== gl.SIGNALED; i++) await new Promise((r) => setTimeout(r, 8))
    gl.deleteSync(f)
  }
  /** Manda a compilar a la vez todos los pasos del revelado. */
  adelantar() {
    const sc = new THREE.Scene()
    for (const k of ['mitad', 'baja', 'sube', 'linea', 'barre', 'revela', 'suaviza']) sc.add(new THREE.Mesh(this.cuadro.geometry, this[k]))
    return this.precalentar(sc, this.cam)
  }
  /** Compila los materiales de una escena sin mostrarla. */
  async precalentar(escena, camara) {
    const antes = this.r.getRenderTarget()
    this.r.setRenderTarget(this.a)
    try { await this.r.compileAsync(escena, camara) } catch { this.r.compile(escena, camara) }
    this.r.setRenderTarget(antes)
  }
  /** Dibuja una escena en miniatura: la GPU deja listos programas, texturas y mallas antes de que haga falta. */
  ensayar(escena, camara) {
    this.mini ??= new THREE.WebGLRenderTarget(48, 27, { type: THREE.HalfFloatType, samples: this.muestras })
    this.r.setRenderTarget(this.mini); this.r.setClearColor(0x000000, 1); this.r.clear(); this.r.render(escena, camara); this.r.setRenderTarget(null)
  }
}
