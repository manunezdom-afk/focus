// Tu día: el tráiler resulta estar en la pantalla de un teléfono acostado. El
// teléfono se endereza sobre el agua, se enciende y suelta lo de hoy, los
// pendientes en abanico y la agenda como línea de tiempo.
import * as THREE from 'three'
import { Agua, Chispas, Cupula, PANT_H, PANT_W, Polvo, Tarjeta, Telefono } from '../piezas.js'
import { encuadre, entra, entraSale, lim, mez, rebote, sale, suave, textura, tramo } from '../util.js'

const T = Math.tan((35 / 2) * (Math.PI / 180)), Z = 0.0541            // media altura de la vista a distancia 1; plano de la pantalla
const PX = PANT_W / 792, LARGO = PANT_H / PANT_W                       // un píxel de las capturas, en el mundo
const PRENDE = 1.02                                                    // en w = e + 6p: aquí la pantalla ya es de Focus
const SUMA = { transparent: true, depthWrite: false, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor, blendSrcAlpha: THREE.ZeroFactor, blendDstAlpha: THREE.OneFactor }
// Recortes reales de las capturas (px de 792×1721: x, y, ancho, alto), radio y hora de inicio.
const FICHAS = [
  { v: 0, px: [37, 501, 720, 254], r: 0.047 }, { v: 0, px: [37, 849, 720, 129], r: 0.04 },
  { v: 1, px: [37, 688, 720, 152], r: 0.042 }, { v: 1, px: [37, 956, 720, 149], r: 0.042 }, { v: 1, px: [37, 1110, 720, 117], r: 0.04 },
  { v: 2, px: [37, 819, 720, 139], r: 0.04, h: 11.5 }, { v: 2, px: [37, 980, 720, 139], r: 0.04, h: 13.5 }, { v: 2, px: [37, 1141, 720, 138], r: 0.04, h: 18 },
]
// Cómo se despega cada ficha: hoy [x, y, hondo, giro, tamaño] · abanico [giro, y, hondo] · profundidad en la línea de tiempo.
const HOY = [[-0.1, 0.045, 0.44, 0.02, 0.17], [-0.01, -0.05, 0.27, -0.012, 0.15]], ABANICO = [[-0.15, 0.135, 0.26], [0, 0.01, 0.4], [0.15, -0.095, 0.54]], LINEA = [0.06, 0, 0.08]
const lejos = (q, asp) => Math.log(PANT_H / (2 * T * asp * q))          // logaritmo de la distancia a la que la pantalla acostada mide q
// Los filos reflejan paneles muy intensos en uno o dos píxeles: sin este hombro se ven dentados y de neón.
const domar = (m, k) => { m.onBeforeCompile = (s) => { s.fragmentShader = s.fragmentShader.replace('#include <opaque_fragment>', `#include <opaque_fragment>
  { float y=max(gl_FragColor.r,max(gl_FragColor.g,gl_FragColor.b)); vec3 g=mix(gl_FragColor.rgb,vec3(dot(gl_FragColor.rgb,vec3(.3,.5,.2))),.22); gl_FragColor.rgb=g/(1.+y*${k.toFixed(2)}); }`) }; m.customProgramCacheKey = () => 'domar' + k; return m }
const CAJA = 'float baja(float a,float b,float x){ return 1.-smoothstep(a,b,x); } float caja(vec2 p,vec2 h,float r){ vec2 q=abs(p)-h+r; return length(max(q,0.))+min(max(q.x,q.y),0.)-r; }'
// (smoothstep con los bordes al revés no está definido en GLSL; para eso está baja.)
// El video va acostado: su izquierda es la parte de arriba del teléfono.
const DEL_VIDEO = `uniform sampler2D v; uniform float hayV; vec3 video(vec2 u){ vec2 q=.5+vec2(.5-u.y,(u.x-.5)*${(16 / 9 / LARGO).toFixed(4)})*.904; vec2 o=u-vec2(.5,.5); return mix(mix(vec3(.05,.10,.34),vec3(.16,.09,.38),u.x)*exp(-dot(o,o)*9.),pow(texture2D(v,q).rgb,vec3(2.2)),hayV); }
  vec3 lejano(vec2 u){ vec2 q=vec2(1.-u.y,u.x); return mix(vec3(.06,.10,.34),pow(textureLod(v,q,5.).rgb,vec3(2.2)),hayV); }`

export default class Dia {
  constructor({ env, movil, renderer }) {
    this.env = env; this.r = renderer; this.movil = movil
    this.escena = new THREE.Scene(); this.camara = new THREE.PerspectiveCamera(35, 1, 0.01, 90)
    this.mira = { brillo: 0.16, raya: 0.4, vineta: 0.4 }
    this.w = null; this.tn = -9; this.otra = 0; this.pulso = 0; this.estela = 0
    this.rayo = new THREE.Raycaster(); this.piso = new THREE.Plane(new THREE.Vector3(0, 1, 0), 0); this.pt = new THREE.Vector2()
    this.a3 = new THREE.Vector3(); this.b3 = new THREE.Vector3(); this.c3 = new THREE.Vector3(); this.q = new THREE.Quaternion(); this.q2 = new THREE.Quaternion(); this.eu = new THREE.Euler()
    this.vid = { x: 0, y: 0, s: 1, r: 0 }
  }
  async cargar() {
    const s = this.escena, m = this.movil
    this.tex = await Promise.all(['hoy-2.webp', 'pendientes-2.webp', 'agenda-2.webp'].map((n) => textura(n)))
    this.cupula = new Cupula({ luz: [0.0105, 0.021, 0.064], iris: [0.0022, 0.0012, 0.008] }); s.add(this.cupula.malla)
    this.agua = new Agua(this.r, { res: m ? 512 : 960, calma: 0.045, borron: 0.6, fuerza: 0.9 }); s.add(this.agua.malla)
    this.tel = new Telefono(this.env, this.tex[0]); s.add(this.tel.grupo)
    this.metal = domar(this.tel.grupo.children[0].material, 0.42)
    this.armarPantalla()
    // Resplandor detrás del teléfono: del color del video mientras se ve, y azul e iris después.
    const h = this.halo = new THREE.Mesh(new THREE.PlaneGeometry(5, 6), new THREE.ShaderMaterial({ ...SUMA, uniforms: { v: this.uP.v, hayV: this.uP.hayV, deV: { value: 0 }, f: { value: 0 } },
      vertexShader: 'varying vec2 p; varying float vY; void main(){ p=position.xy; vY=(modelMatrix*vec4(position,1.)).y; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }',
      fragmentShader: `${CAJA}${DEL_VIDEO} varying vec2 p; varying float vY; uniform float deV,f;
        void main(){ float d=max(caja(p,vec2(.44,.96),.14),0.); vec3 c=mix(vec3(.05,.13,.55),vec3(.26,.08,.62),smoothstep(-1.2,1.2,p.x-p.y*.25));
          if(deV>.001){ vec2 u=clamp(p/vec2(${PANT_W},${PANT_H}),-.36,.36)+.5; vec3 k=vec3(0.); for(int i=0;i<4;i++){ vec2 o=vec2(float(i%2)-.5,float(i/2)-.5)*vec2(.24,.26); k+=lejano(u+o); } c=mix(c,k*.42,deV); }
          float borde=baja(1.2,2.4,abs(p.x))*baja(1.7,2.9,abs(p.y))*smoothstep(-.02,.55,vY);      // se apaga antes de tocar el agua: si no, ahí queda un corte recto
          gl_FragColor=vec4(c*(exp(-d*3.4)*.42+exp(-d*11.)*.58)*f*borde,0.); }` }))
    h.position.z = -0.12; this.tel.grupo.add(h)
    this.fichas = FICHAS.map(({ v, px: [x, y, w, a], r, h: hora }) => {
      const f = new Tarjeta(this.env, this.tex[v], [x / 792, y / 1721, w / 792, a / 1721], w * PX, a * PX, r, { grueso: 0.026, luz: 1.18 })
      domar(f.canto, 0.7); f.v = v
      // Filo de luz dentro de la cara: el canto de vidrio visto de frente mide menos de un píxel y se cortaba.
      const m = f.cara.material; f.u.viva = { value: 0 }; f.u.med = { value: new THREE.Vector3(w * PX, a * PX, r * 1.06) }
      m.fragmentShader = `${CAJA} uniform float viva; uniform vec3 med; ${m.fragmentShader.replace('gl_FragColor=vec4(c,op);', `
        float d=caja((vUv-.5)*med.xy,med.xy*.5,med.z), an=max(fwidth(d),.0012); float filo=1.-smoothstep(.6,1.9,abs(d+an*.9)/an);
        c+=viva*(vec3(.50,.62,1.)*filo*(.22+.5*vUv.y*vUv.y+.25*(1.-vUv.x))+vec3(.020,.032,.085)*vUv.y*vUv.y); gl_FragColor=vec4(c,op);`)}`
      f.hora = hora; f.r = r; f.x0 = (x + w / 2 - 396) * PX; f.y0 = (860.5 - y - a / 2) * PX; f.grupo.visible = false; s.add(f.grupo); return f
    })
    // Franja de luz al fondo, justo en el horizonte: recorta el teléfono y se tiende sobre el agua.
    this.franja = new THREE.Mesh(new THREE.PlaneGeometry(64, 9), new THREE.ShaderMaterial({ ...SUMA, uniforms: { f: { value: 0 } }, vertexShader: 'varying vec2 p; void main(){ p=position.xy; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }',
      fragmentShader: CAJA + 'float c2(float x){return x*x;} varying vec2 p; uniform float f; void main(){ float y=max(p.y,0.), x=exp(-p.x*p.x/60.); vec3 c=vec3(.30,.48,1.)*exp(-y*7.)*x*.55+vec3(.10,.16,.60)*exp(-y*1.5)*x*x*.22+vec3(.24,.10,.62)*exp(-y*1.1)*exp(-c2((p.x-7.)/5.))*.12; gl_FragColor=vec4(c*f*baja(2.,4.5,y)*step(0.,p.y),0.); }' }))
    this.franja.position.set(0, 0, -24); s.add(this.franja)
    this.armarRiel()
    this.polvo = new Polvo(m ? 20 : 46, { caja: [9, 3.4, 7], centro: [0, 1.7, -0.6], tam: 0.9 }); s.add(this.polvo.malla); this.polvo.malla.layers.set(1); this.camara.layers.enable(1)   // el polvo no se refleja: en el agua parecía suciedad
    this.gotas = new Chispas(m ? 50 : 90, { vel: 1.7, tam: 0.004, gravedad: 3.4, ancho: [0.9, 0, 0.16], arriba: 0.9, color: [0.55, 0.7, 1] }); this.gotas.u.fuerza.value = 4; this.gotas.malla.position.y = 0.02; s.add(this.gotas.malla)
    // Donde el video no llena la pantalla (vertical), el mundo entra encima de las franjas negras.
    this.velo = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({ uniforms: { k: { value: 1 } }, vertexShader: 'void main(){ gl_Position=vec4(position.xy,0.,1.); }', fragmentShader: 'uniform float k; void main(){ gl_FragColor=vec4(0.,0.,0.,k); }', transparent: true, depthTest: false, depthWrite: false, blending: THREE.CustomBlending, blendSrc: THREE.ZeroFactor, blendDst: THREE.SrcAlphaFactor, blendSrcAlpha: THREE.ZeroFactor, blendDstAlpha: THREE.SrcAlphaFactor }))
    this.velo.renderOrder = 99; this.velo.frustumCulled = false; s.add(this.velo)
  }
  /** Pantalla propia: además del barrido, deja el hueco y la sombra de cada ficha que se despega, y en el reflejo muestra el video. */
  armarPantalla() {
    const u = this.tel.u, vacio = new THREE.DataTexture(new Uint8Array([0, 0, 0, 255]), 1, 1); vacio.needsUpdate = true; this.vacio = vacio
    const el = document.querySelector('#trailer')
    if (el && !this.movil) {                                            // solo tiñe el resplandor y el reflejo borroso: basta una copia chica
      const c = document.createElement('canvas'); c.width = 320; c.height = 180; const g = c.getContext('2d', { alpha: false }), v = this.video3 = new THREE.CanvasTexture(c)
      v.colorSpace = THREE.NoColorSpace; v.generateMipmaps = true; v.minFilter = THREE.LinearMipmapLinearFilter; let n = 0
      this.copiar = () => { if (n++ % 2 === 0 && el.readyState >= 2) { g.drawImage(el, 0, 0, 320, 180); v.needsUpdate = true } }
    }
    const uP = this.uP = { a: u.a, b: u.b, mz: u.mix, on: u.on, hueco: u.hueco, v: { value: vacio }, hayV: { value: 0 }, espejo: { value: 0 }, rec: { value: [0, 1, 2].map(() => new THREE.Vector4()) }, rad: { value: new THREE.Vector3(0.04, 0.04, 0.04) }, alza: { value: new THREE.Vector3() }, somb: { value: new THREE.Vector3() }, late: { value: 0 } }
    const mat = new THREE.ShaderMaterial({ uniforms: uP, blending: THREE.NoBlending,
      vertexShader: 'varying vec2 vUv; void main(){ vUv=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }',
      fragmentShader: `float c2(float x){return x*x;} ${CAJA}${DEL_VIDEO} varying vec2 vUv; uniform sampler2D a,b; uniform float mz,on,hueco,espejo,late; uniform vec4 rec[3]; uniform vec3 rad,alza,somb;
        void main(){ vec2 w=(vUv-.5)*vec2(${PANT_W},${PANT_H});
          float q=mz*1.3-.08-(1.15-vUv.y*.8-vUv.x*.35), k=smoothstep(-.06,.06,q); vec3 c=texture2D(a,vUv).rgb*(1.-k)+texture2D(b,vUv).rgb*k;
          for(int i=0;i<3;i++){ float L=alza[i]; if(L<=0.) continue; float d=caja(w-rec[i].xy,rec[i].zw,rad[i]);
            c=mix(c,vec3(.0030,.0044,.0100),baja(-.0015,.0015,d)*smoothstep(0.,.05,L)); c+=vec3(.05,.08,.20)*baja(0.,.0035,abs(d+.002))*smoothstep(.02,.2,L);
            float o=caja(w-rec[i].xy-vec2(.015,-.05)*L,rec[i].zw*(1.+.08*L),rad[i]+.03*L); c*=1.-.72*somb[i]*(1.-smoothstep(-.05*L-.01,.15*L+.01,o)); }
          c+=vec3(.35,.45,1.)*exp(-c2(q*19.))*step(.001,mz)*step(mz,.999)*.5;
          // La isla sigue ahí mientras se ve el video, y nunca se ilumina.
          float isla=baja(-.0012,.0012,caja(w-vec2(0.,.9044),vec2(.1275,.0365),.0364)); c+=vec3(.5,.6,1.)*late*(1.-isla)*(.25+.75*exp(-dot(w,w)*1.4));
          float z=(1.-hueco)*1.75-.3-(1.15-vUv.y*.8-vUv.x*.35), h=(1.-smoothstep(-.16,.16,z))*(1.-isla);
          c+=vec3(.42,.55,1.)*exp(-c2(z*13.))*.6*step(.001,hueco)*step(hueco,.999); if(espejo>.5) gl_FragColor=vec4(mix(c*on,video(vUv),h),1.); else gl_FragColor=vec4(c*on*(1.-h)+vec3(.42,.55,1.)*exp(-c2(z*16.))*.22*step(.001,hueco)*step(hueco,.999),1.-h); }` })
    this.tel.pantalla.material = mat
    // El reflejo se dibuja con otra cámara: ahí el hueco no serviría de nada.
    this.tel.pantalla.onBeforeRender = (r, s, cam) => { uP.espejo.value = cam === this.camara ? 0 : 1; mat.uniformsNeedUpdate = true }
  }
  /** Línea de tiempo: una vara de luz con marcas cada media hora y un punto por bloque. Va de 11:00 a 19:30. */
  armarRiel() {
    this.uR = { crece: { value: 0 }, pasa: { value: 0 }, alto: { value: 1 } }
    this.riel = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), new THREE.ShaderMaterial({ ...SUMA, side: THREE.DoubleSide, uniforms: this.uR,
      vertexShader: 'varying vec2 q; uniform float alto; void main(){ q=vec2(position.x*.36,.5-position.y); gl_Position=projectionMatrix*modelViewMatrix*vec4(position.x*.36,position.y*alto,0.,1.); }',
      fragmentShader: `float c2(float x){return x*x;} ${CAJA} varying vec2 q; uniform float crece,pasa,alto;
        float punto(float h){ return (h-11.)/8.5; }
        void main(){ float y=q.y, m=baja(crece-.02,crece,y)*smoothstep(0.,.05,y)*baja(.95,1.,y); vec3 base=mix(vec3(.42,.62,1.),vec3(.46,.28,1.),y);
          vec3 c=base*(exp(-c2(q.x/.0022))*1.1+exp(-abs(q.x)*46.)*.10);
          float hh=y*17., ft=abs(fract(hh+.5)-.5)/17.*alto, larga=step(.5,abs(fract(hh*.5+.25)-.5)*2.); float aa=max(fwidth(y)*alto,.0007); float tk=(1.-smoothstep(.6,1.7,ft/aa))*smoothstep(-.062-.03*larga,-.056-.03*larga,q.x)*baja(-.022,-.016,q.x); c+=base*tk*(.16+.3*larga);
          float r=(y-pasa)*alto; c+=vec3(.75,.86,1.)*exp(-c2(q.x/.004))*(exp(-c2(r/.05))*5.+step(r,0.)*exp(r*7.)*1.4);
          for(int i=0;i<3;i++){ float h=i==0?11.5:i==1?13.5:18.; vec3 k=i==0?vec3(1.,.42,.55):i==1?vec3(.45,.78,.9):vec3(.3,.95,.55);
            float d=length(vec2(q.x,(y-punto(h))*alto)), cer=exp(-c2((pasa-punto(h))*14.)); c+=k*(baja(.0095,.0125,d)*(2.2+4.*cer)+exp(-d*34.)*(.35+1.2*cer)); c+=k*baja(.0006,.0016,abs((y-punto(h))*alto))*step(0.,q.x)*baja(.03,.075,q.x)*(.5+cer); }
          gl_FragColor=vec4(c*m*step(.001,crece),0.); }` }))
    this.riel.frustumCulled = false; this.riel.visible = false; this.escena.add(this.riel)
  }
  /** Punto del mundo que cae en (nx, ny) de la pantalla, a la profundidad z. */
  en(nx, ny, z, asp, out) { const c = this.camara.position, d = (c.z - z) * T; return out.set(c.x + (nx - this.sx) * d * asp, this.cy + (ny - this.sy) * d, z) }
  reposa() { this.w = null; this.tn = -9; this.otra = this.estela = 0 }
  tick({ p, e, s, t, px, py, pv, asp, vertical }) {
    const w = e + p * 6, tel = this.tel, c = this.camara, ancho = asp >= 16 / 9, bajo = asp < 14 / 9
    const alej = suave(0, 0.56, e), gira = entraSale(tramo(0.5, 1.2, w)), libre = suave(1.05, 1.9, w), hueco = 1 - suave(0.66, PRENDE, w)
    const kA = suave(0.7, 0.86, p)
    /* ── encendido: pulso y anillo cuando la pantalla pasa a ser de Focus ── */
    if (w > PRENDE && !(this.w > PRENDE)) { this.tn = t; this.agua.gota(0, 0, 2.1, t); this.otra = t + 5 }
    if (w > PRENDE && t > this.otra) { this.otra = t + 5; this.agua.gota(0, 0, 0.55, t) }
    this.w = w; if (pv > 0.35 && libre > 0.5 && t > this.estela) { this.rayo.setFromCamera(this.pt.set(px, py), c); const o = this.rayo.ray.intersectPlane(this.piso, this.a3); if (o && o.z > -7) { this.estela = t + 0.24; this.agua.gota(o.x, o.z, 0.3, t) } }
    const edad = t - this.tn, pul = w > PRENDE ? Math.exp(-edad * 2.4) * suave(0, 0.08, edad) : 0
    /* ── teléfono ── */
    const rz = (Math.PI / 2) * (1 - gira), Y = Math.cos(rz) + 0.4775 * Math.sin(rz) + mez(0.14, 0.035, gira) + (vertical ? 0.36 : 0.04) * kA + 0.012 * Math.sin(t * 1.1) * libre   // las esquinas no tocan el agua al girar
    const ry = (-0.36 - 0.1 * kA + px * 0.2 + 0.045 * Math.sin(t * 0.52)) * libre, rx = (0.03 - py * 0.12 + 0.02 * Math.sin(t * 0.7)) * libre
    tel.pose(0, Y, 0, rx, vertical ? ry * 0.62 : ry, rz - 0.035 * libre * (1 - kA)); tel.grupo.updateMatrixWorld()
    /* ── cámara: siempre nivelada; el objetivo se desplaza para componer sin deformar ── */
    // q: largo de la pantalla acostada respecto del ancho de la vista. Empieza cubriéndola entera.
    const q0 = bajo ? 1.2 : ancho ? 1.28 : (1.16 * LARGO) / asp, q1 = vertical ? 0.9 : Math.min(0.62, 1.02 / asp)
    const hf = vertical ? 0.56 : Math.min(0.74, asp * 0.5)
    const D = Math.exp(mez(mez(lejos(q0, asp), lejos(q1, asp), alej), Math.log(1 / (hf * T)), gira)) * (1 + 0.1 * kA - 0.05 * libre * Math.sin(p * Math.PI) + (vertical ? 0.24 * Math.sin(gira * Math.PI) : 0))
    const tx = vertical ? 0.1 * kA : mez(0.37, 0.61, kA) * gira, ty = vertical ? mez(0, mez(-0.33, -0.17, kA), gira) : mez(0.05 * suave(0.28, 0.56, e), 0.02, gira)
    this.cy = mez(Y, 0.46 + 0.05 * py * libre, gira); c.position.set(px * 0.22 * libre, this.cy, Z + D)
    this.sx = tx + c.position.x / (D * T * asp); this.sy = ty - (Y - this.cy) / (D * T)
    c.position.y += 3.4 * entra(s, 1.7); c.rotation.set(0, 0, 0)
    encuadre(c, this.sx, this.sy); c.updateMatrixWorld()
    /* ── pantalla ── */
    const u = tel.u, segunda = p > 0.55; u.hueco.value = hueco
    u.a.value = this.tex[segunda ? 1 : 0]; u.b.value = this.tex[segunda ? 2 : 1]; u.mix.value = segunda ? tramo(0.655, 0.745, p) : tramo(0.36, 0.45, p)
    u.on.value = 1.15 * (1 - (vertical ? 0.45 : 0.3) * kA) + pul * 1.1; this.uP.late.value = pul * 0.09
    const conV = hueco > 0.001 && this.video3; if (conV) this.copiar(); this.uP.v.value = conV ? this.video3 : this.vacio; this.uP.hayV.value = conV ? 1 : 0
    tel.vidrio.visible = w > 0.1; tel.vidrio.material.envMapIntensity = 0.2 * suave(0.12, 0.5, w)
    this.metal.envMapRotation.set(0.12 * Math.sin(t * 0.31), 0.35 * Math.sin(t * 0.23) + gira * 0.6, 0)
    this.halo.material.uniforms.f.value = (vertical ? 0.2 : 0.28) * (1 + 0.16 * Math.sin(t * 0.8) + (this.video3 ? 1.7 : 0.5) * hueco) * suave(0.1, 0.45, w) * (1 - 0.35 * kA) + pul * 1.2; this.halo.material.uniforms.deV.value = hueco
    /* ── fichas ── */
    this.moverFichas(p, t, px, py, asp, vertical)
    /* ── agua, aire y luz ── */
    const a = this.agua.u; a.t.value = t; a.luzAnillo.value = 1
    this.gotas.a(edad < 2.6 && w > PRENDE ? edad : -1)
    this.polvo.u.t.value = t; this.polvo.u.h.value = innerHeight; this.polvo.u.op.value = 0.8 * suave(0.35, 1.2, w)
    this.cupula.u.t.value = t; this.cupula.u.foco.value = suave(0.15, 1, w) * (0.9 + 0.1 * Math.sin(t * 0.6)) + pul * 1.2
    this.franja.material.uniforms.f.value = suave(0.12, 0.9, w) * (0.8 + 0.12 * Math.sin(t * 0.47)) + pul * 1.5
    this.velo.material.uniforms.k.value = bajo ? suave(0, 0.13, e) : 1; this.velo.visible = bajo && e < 0.13
    this.mira.raya = 0.4 + pul * 0.5; this.mira.brillo = 0.16 + pul * 0.08
    /* ── el video sigue a la pantalla, al píxel ── */
    this.video = hueco > 0.001 ? this.seguirVideo(asp, w, ancho, q0) : null
  }
  seguirVideo(asp, w, ancho, q0) {
    const v = this.vid; if (w <= 0) { v.x = v.y = v.r = 0; v.s = 1; return v }
    const g = this.tel.grupo, c = this.camara, i = this.a3.set(0, PANT_H / 2, Z).applyMatrix4(g.matrixWorld).project(c), d = this.b3.set(0, -PANT_H / 2, Z).applyMatrix4(g.matrixWorld).project(c)
    const vx = ((d.x - i.x) / 2) * asp, vy = (d.y - i.y) / 2, q = Math.hypot(vx, vy) / asp
    v.x = (d.x + i.x) / 2; v.y = (d.y + i.y) / 2; v.r = -Math.atan2(vy, vx) * (180 / Math.PI)
    // Pegado a la pantalla en cuanto asoman los costados del marco; antes, a tamaño completo.
    // Muchos planos del tráiler traen sus propias franjas (2.39:1): se acerca lo justo para dejarlas fuera del marco.
    const cubre = (ancho ? (asp * 9) / 16 : 1) * (asp < 14 / 9 ? 1.106 : Math.max(1.02, 0.622 * Math.min(asp, 16 / 9)))
    v.s = mez(q * cubre, 1, suave(1, ancho ? q0 : 1.16, q)); return v
  }
  moverFichas(p, t, px, py, asp, vertical) {
    const tel = this.tel, g = tel.grupo, c = this.camara, rec = this.uP.rec.value, alza = this.uP.alza.value, somb = this.uP.somb.value, rad = this.uP.rad.value
    const vis = p < 0.4 ? 0 : p < 0.7 ? 1 : 2, orden = suave(0.77, 0.9, p)
    // Línea de tiempo: 1 hora mide lo que mide un bloque, así los huecos entre uno y otro son reales.
    const zL = vertical ? 0.42 : 0.5, D = c.position.z - zL, esc = ((vertical ? 0.62 : Math.min(0.232, 0.155 * asp, 0.36 / asp)) * 2 * D * T * asp) / (720 * PX), hora = 139 * PX * esc
    const cen = this.en(vertical ? 0.06 : 0.2 + 0.05 * (1 - suave(1.3, 1.55, asp)) + 0.07 * suave(1.9, 2.1, asp), vertical ? -0.33 : 0.02, zL, asp, this.c3), giroL = (vertical ? 0.05 : 0.2) + px * 0.16
    this.pulso = (t * 0.13) % 1.25
    let n = 0
    for (let i = 0; i < this.fichas.length; i++) {
      const f = this.fichas[i]; if (f.v !== vis) { f.grupo.visible = false; continue }
      const j = n++, L = f.v === 0 ? rebote(tramo(0.07 + j * 0.035, 0.24 + j * 0.035, p)) * (1 - entraSale(tramo(0.315 - j * 0.02, 0.375 - j * 0.02, p)))
        : f.v === 1 ? rebote(tramo(0.445 + j * 0.022, 0.6 + j * 0.022, p)) * (1 - entraSale(tramo(0.615 + j * 0.01, 0.665 + j * 0.01, p)))
          : sale(tramo(0.74 + j * 0.02, 0.83 + j * 0.02, p), 3)
      rec[j].set(f.x0, f.y0, f.w / 2, f.h / 2); rad.setComponent(j, f.r * 1.22); alza.setComponent(j, lim(L)); somb.setComponent(j, lim(L * 4) * (f.v === 2 ? 1 - orden * 0.8 : 1))
      f.grupo.visible = L > 0.0005; if (!f.grupo.visible) continue
      const a = this.a3, vive = Math.sin(t * (0.9 + j * 0.13) + j * 2.1), m = f.v === 0 ? HOY[j] : ABANICO[j], hondo = f.v === 2 ? 0.24 + j * 0.05 : m[2]
      let x = f.x0, y = f.y0, z = Z - 0.0136 + hondo * L, rx = 0, ryy = 0, rz = 0, k = 1
      if (f.v === 0) { x += (m[0] + px * 0.05 * (2 - j)) * L; y += (m[1] + 0.012 * vive + py * 0.03 * (2 - j)) * L; rx = -0.07 * L; ryy = (0.1 + px * 0.08) * L; rz = m[3] * L; k = 1 + m[4] * L }
      else if (f.v === 1) {                                              // abanico: giran desde la derecha, como cartas en la mano
        const an = m[0] * L, R = 0.62, cx = vertical ? 0.62 : 0.5 + 0.1 * (1 - suave(1.3, 1.55, asp)), cyA = -0.14; k = 1 + (vertical ? 0.1 : 0.17) * L
        x = mez(f.x0, cx - Math.cos(an) * R * 1.02 + px * 0.05 * (j + 1), L); y = mez(f.y0, cyA - Math.sin(an) * R + m[1] + 0.01 * vive + py * 0.02 * (j + 1), L); rz = an; ryy = (0.08 + px * 0.06) * L; rx = -0.04 * L
      } else { x -= 0.12 * L; k = 1 + 0.1 * L }
      a.set(x, y, z).applyMatrix4(g.matrixWorld); this.q.setFromEuler(this.eu.set(rx, ryy, rz)).premultiply(g.quaternion)
      if (f.v === 2 && orden > 0) {
        const o = suave(j * 0.12, 0.76 + j * 0.12, orden), yy = cen.y - (f.hora + 0.5 - 15.25) * hora + 0.008 * vive * o
        this.b3.set(cen.x + Math.sin(giroL) * 0.05 * j + px * 0.03 * (j - 1), yy, zL + LINEA[j] + 0.35 * Math.sin(o * Math.PI)); a.lerp(this.b3, o)
        this.q.slerp(this.q2.setFromEuler(this.eu.set(-0.02 - py * 0.05, giroL + 0.02 * vive, 0)), o); k = mez(k, esc, o)
      }
      const toca = f.v === 2 ? Math.exp(-(((this.pulso - (f.hora - 11) / 8.5) * 14) ** 2)) * orden : 0
      f.grupo.position.copy(a); f.grupo.quaternion.copy(this.q); f.grupo.scale.setScalar(k)
      f.u.barre.value = f.v === 2 ? mez(-1, (this.pulso - (f.hora - 11) / 8.5) * 5, orden) : -0.4 + 1.8 * lim(L)
      f.u.viva.value = lim(L); f.canto.emissiveIntensity = 0.3 + 0.5 * lim(L) + toca * 1.4; f.u.luz.value = mez(1.15, 1.32, lim(L)) + toca * 0.35
    }
    for (let j = n; j < 3; j++) { alza.setComponent(j, 0); somb.setComponent(j, 0) }
    const R = this.riel, creceR = suave(0.78, 0.93, p); R.visible = creceR > 0
    if (R.visible) { const an = (360 * PX * esc + 0.085 * esc); R.position.set(cen.x - Math.cos(giroL) * an, cen.y, zL + Math.sin(giroL) * an); R.rotation.set(0, giroL, 0); this.uR.alto.value = 8.5 * hora; R.scale.set(esc, 1, 1); this.uR.crece.value = creceR * 1.03; this.uR.pasa.value = this.pulso }
  }
}
