// Motor de imagen: dibuja la escena activa en rango alto y la revela con
// resplandor, destello horizontal, barridos y grano, como el tráiler.
//
// El lienzo es transparente donde una escena escribe alfa 0 («agujero»): por
// ahí se ve el <video> que vive detrás. Así el tráiler se asoma por la marca
// sin pasar por la GPU ni cambiar de color.
import * as THREE from 'three'

const V = 'varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,0.,1.); }'

export class Motor {
  constructor(lienzo, { movil = false } = {}) {
    this.movil = movil; this.el = lienzo
    const r = this.r = new THREE.WebGLRenderer({ canvas: lienzo, alpha: true, premultipliedAlpha: true, antialias: false, depth: false, stencil: false, powerPreference: 'high-performance' })
    r.outputColorSpace = THREE.LinearSRGBColorSpace        // el revelado codifica sRGB al final
    r.toneMapping = THREE.NoToneMapping
    r.autoClear = false
    r.info.autoReset = false
    this.escala = 1                                          // baja sola si el equipo no alcanza
    this.niveles = movil ? 5 : 6
    this.cam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1)
    this.cuadro = new THREE.Mesh(new THREE.PlaneGeometry(2, 2)); this.cuadro.frustumCulled = false
    this.sc = new THREE.Scene(); this.sc.add(this.cuadro)
    const mat = (uniforms, f) => new THREE.ShaderMaterial({ uniforms, vertexShader: V, fragmentShader: 'varying vec2 v;' + f, depthTest: false, depthWrite: false, blending: THREE.NoBlending })
    this.baja = mat({ m: { value: null }, px: { value: new THREE.Vector2() }, uno: { value: 0 } }, `uniform sampler2D m; uniform vec2 px; uniform float uno;
      vec3 s(vec2 o){ vec3 c=min(texture2D(m,v+o*px).rgb,vec3(40.)); if(uno>.5){ float l=max(c.r,max(c.g,c.b)); c*=smoothstep(.30,1.25,l); c/=1.+l*.12; } return c; }
      void main(){ vec3 c=s(vec2(0.))*.25+(s(vec2(-1.,-1.))+s(vec2(1.,-1.))+s(vec2(-1.,1.))+s(vec2(1.,1.)))*.1875; gl_FragColor=vec4(c,1.); }`)
    this.sube = mat({ m: { value: null }, n: { value: null }, px: { value: new THREE.Vector2() } }, `uniform sampler2D m,n; uniform vec2 px;
      vec3 s(vec2 o){ return texture2D(n,v+o*px).rgb; }
      void main(){ vec3 c=s(vec2(0.))*4.+(s(vec2(-1.,0.))+s(vec2(1.,0.))+s(vec2(0.,-1.))+s(vec2(0.,1.)))*2.+s(vec2(-1.,-1.))+s(vec2(1.,-1.))+s(vec2(-1.,1.))+s(vec2(1.,1.)); gl_FragColor=vec4(texture2D(m,v).rgb+c/16.*.92,1.); }`)
    this.linea = mat({ m: { value: null }, d: { value: 1 }, uno: { value: 1 } }, `float c2(float x){return x*x;} uniform sampler2D m; uniform float d,uno; void main(){ vec3 c=vec3(0.); float w=0.; for(int i=-7;i<=7;i++){ float g=exp(-c2(float(i)/4.)); vec3 s=texture2D(m,v+vec2(float(i)*d,0.)).rgb; if(uno>.5) s=max(s-.55,0.); c+=s*g; w+=g; } gl_FragColor=vec4(c/w,1.); }`)
    this.revela = mat({
      m: { value: null }, b: { value: null }, s: { value: null }, asp: { value: 1 }, semilla: { value: 0 },
      brillo: { value: 0.16 }, raya: { value: 0.35 }, vin: { value: 0.34 }, expo: { value: 1 }, ca: { value: 0.0012 }, grano: { value: 1 },
      tra: { value: 0 }, dir: { value: new THREE.Vector2() }, barrido: { value: 0 }, destello: { value: 0 }, tinte: { value: new THREE.Color(0.42, 0.55, 1) },
    }, `uniform sampler2D m,b,s; uniform float asp,semilla,brillo,raya,vin,expo,ca,grano,tra,barrido,destello; uniform vec2 dir; uniform vec3 tinte;
      float h(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
      vec3 hombro(vec3 x){ const float a=.70; return mix(x,a+(1.-a)*tanh((x-a)/(1.-a)),step(a,x)); }
      void main(){
        vec2 d=v-.5; vec4 c;
        if(tra>.002){
          float j=h(gl_FragCoord.xy+semilla); c=vec4(0.);
          for(int i=0;i<12;i++){ float k=(float(i)+j)/12.; vec2 o=mix(-d*k*tra*.62,dir*(k-.5)*tra*.55,barrido); c+=min(texture2D(m,clamp(v+o,.001,.999)),vec4(30.)); }
          c/=12.;
        } else {
          c=texture2D(m,v); vec2 e=d*dot(d,d)*ca*18.; c.r=texture2D(m,v-e).r; c.b=texture2D(m,v+e).b;
        }
        vec3 q=c.rgb+texture2D(b,v).rgb*(brillo+tra*.12)+texture2D(s,v).rgb*vec3(.45,.6,1.)*raya;
        vec2 z=d*vec2(min(asp,1.2),min(1./asp,1.2))*1.25; q*=1.-vin*smoothstep(.15,1.1,dot(z,z)*1.6);
        q=q*expo+tinte*destello;
        q=hombro(max(q,0.)); q=mix(12.92*q,1.055*pow(max(q,1e-5),vec3(1./2.4))-.055,step(.0031308,q));
        float n=h(gl_FragCoord.xy+semilla)+h(gl_FragCoord.xy+semilla*1.7+19.)-1.;
        q+=n*(1./255.)*(1.1+grano*2.*(1.-smoothstep(.25,.95,q.g)))*mix(.0,1.,c.a);
        gl_FragColor=vec4(q,clamp(c.a+destello,0.,1.));
      }`)
    this.redim()
  }

  redim() {
    // El lienzo mide 100lvh: no cambia cuando el teléfono esconde su barra.
    const w = this.el.clientWidth || innerWidth, h = this.el.clientHeight || innerHeight, tope = this.movil ? 1.05e6 : 2.5e6
    const dpr = Math.min(devicePixelRatio || 1, this.movil ? 1.7 : 1.75, Math.sqrt(tope / (w * h))) * this.escala
    const W = Math.max(2, Math.round(w * dpr)), H = Math.max(2, Math.round(h * dpr))
    if (this.W === W && this.H === H) return
    this.W = W; this.H = H; this.w = w; this.h = h; this.asp = w / h
    this.r.setPixelRatio(1); this.r.setSize(W, H, false)
    this.liberar()
    const rt = (a, b, o = {}) => new THREE.WebGLRenderTarget(Math.max(2, a), Math.max(2, b), { type: THREE.HalfFloatType, depthBuffer: false, generateMipmaps: false, ...o })
    this.a = rt(W, H, { depthBuffer: true, samples: this.movil ? 2 : 4 })
    this.mips = []; let x = W, y = H
    for (let i = 0; i < this.niveles; i++) { x >>= 1; y >>= 1; this.mips.push([rt(x, y), rt(x, y)]) }
    this.ray = [rt(W >> 3, H >> 2), rt(W >> 3, H >> 2)]
  }
  liberar() { this.a?.dispose(); this.mips?.flat().forEach((t) => t.dispose()); this.ray?.forEach((t) => t.dispose()) }

  pasar(m, destino) { this.cuadro.material = m; this.r.setRenderTarget(destino); this.r.render(this.sc, this.cam) }

  /** Dibuja una escena. mira: ajustes de revelado; cruce: { tra, barrido, dir, destello, caida }. */
  cuadroDe(escena, camara, mira = {}, cruce = {}, n = 0) {
    const r = this.r
    r.info.reset()
    r.setRenderTarget(this.a); r.setClearColor(0x000000, 1); r.clear()
    r.render(escena, camara)
    let src = this.a.texture, w = this.W, h = this.H
    this.mips.forEach(([d], i) => { const u = this.baja.uniforms; u.m.value = src; u.px.value.set(1 / w, 1 / h); u.uno.value = i ? 0 : 1; this.pasar(this.baja, d); src = d.texture; w = d.width; h = d.height })
    let up = this.mips[this.niveles - 1][0]
    for (let i = this.niveles - 2; i >= 0; i--) { const [d, o] = this.mips[i], u = this.sube.uniforms; u.m.value = d.texture; u.n.value = up.texture; u.px.value.set(1 / up.width, 1 / up.height); this.pasar(this.sube, o); up = o }
    const L = this.linea.uniforms
    L.m.value = this.mips[1][0].texture; L.uno.value = 1; L.d.value = 0.0045; this.pasar(this.linea, this.ray[0])
    L.m.value = this.ray[0].texture; L.uno.value = 0; L.d.value = 0.022; this.pasar(this.linea, this.ray[1])
    const u = this.revela.uniforms
    u.m.value = this.a.texture; u.b.value = up.texture; u.s.value = this.ray[1].texture
    u.asp.value = this.asp; u.semilla.value = (n % 61) * 3.7
    u.brillo.value = mira.brillo ?? 0.16; u.raya.value = mira.raya ?? 0.35; u.vin.value = mira.vineta ?? 0.34; u.ca.value = mira.ca ?? 0.0012; u.grano.value = mira.grano ?? 1
    u.expo.value = (mira.expo ?? 1) * (1 - (cruce.caida ?? 0))
    u.tra.value = cruce.tra ?? 0; u.barrido.value = cruce.barrido ?? 0; u.destello.value = cruce.destello ?? 0
    if (cruce.dir) u.dir.value.set(...cruce.dir)
    this.pasar(this.revela, null)
  }

  /** Compila los materiales de una escena sin mostrarla, para que no dé un tirón al llegar. */
  async precalentar(escena, camara) {
    const antes = this.r.getRenderTarget()
    this.r.setRenderTarget(this.a)
    try { await this.r.compileAsync(escena, camara) } catch { this.r.compile(escena, camara) }
    this.r.setRenderTarget(antes)
  }
}
