// Amigo: de noche, sobre una mesa mojada, el teléfono vibra, se enciende y el
// aviso se despega de la pantalla. Al fondo, la ciudad desenfocada.
// El reflejo no usa Agua: la escena se dibuja boca abajo en un lienzo chico
// (luces, aviso y teléfono), se estira en vertical y la mesa mezcla lo nítido
// de los charcos con lo estirado de la piedra. Son ~25 dibujos chicos más.
import * as THREE from 'three'
import { Cupula, Tarjeta, Telefono, marco } from '../piezas.js'
import { TAU, RUIDO, azar, encuadre, entraSale, lienzo, lim, mez, seguir, suave, textura, tramo, ventana } from '../util.js'

const SUMA = { transparent: true, depthWrite: false, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor, blendSrcAlpha: THREE.ZeroFactor, blendDstAlpha: THREE.OneFactor }
const GIRO = -0.13, ALTO = 0.0535, AW = 0.8115, AH = AW * 258 / 900
const val = (o) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, { value: v }]))
/** Sube con un paso de más y se asienta: el gesto del aviso al despegarse. */
const brinco = (x) => { x = lim(x); const k = 1 - Math.exp(-5.2 * x) * Math.cos(5.4 * x); return mez(k, 1, suave(0.75, 1, x)) }

/** El fondo de la pantalla bloqueada sin el aviso dibujado: se repinta esa franja con el mismo degradado y las mismas órbitas. */
function sinAviso(tex) {
  return lienzo(792, 1721, (g) => {
    g.drawImage(tex.image, 0, 0, 792, 1721)
    g.beginPath(); g.rect(0, 1219, 792, 216); g.clip(); g.scale(0.6, 0.6)
    const w = 1320, h = 2868, b = g.createLinearGradient(0, 0, 0, h); b.addColorStop(0, '#0B1230'); b.addColorStop(0.55, '#0A0E1F'); b.addColorStop(1, '#130C2A'); g.fillStyle = b; g.fillRect(0, 0, w, h)
    for (const [x, y, r, c] of [[180, 900, 1100, 'rgba(58,92,232,.60)'], [1240, 1750, 1000, 'rgba(126,72,220,.55)'], [500, 2700, 800, 'rgba(48,80,220,.36)']]) { const q = g.createRadialGradient(x, y, 0, x, y, r); q.addColorStop(0, c); q.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = q; g.fillRect(0, 0, w, h) }
    g.lineWidth = 5; for (const [a, c] of [[0.66, 'rgba(167,187,255,.34)'], [-0.66, 'rgba(195,180,255,.34)']]) { g.strokeStyle = c; g.beginPath(); g.ellipse(660, 1500, 900, 470, a, 0, 7); g.stroke() }
  })
}

/* ───────── luces de la ciudad, muy fuera de foco ───────── */
class Luces {
  constructor(N) {
    const r = azar(21), base = new THREE.PlaneGeometry(2, 2), g = new THREE.InstancedBufferGeometry(); g.index = base.index; g.attributes.position = base.attributes.position; g.instanceCount = N
    const P = new Float32Array(N * 4), Q = new Float32Array(N * 4), A = new Float32Array(N * 3), B = new Float32Array(N * 3)
    const ambar = [1, 0.56, 0.2], crema = [1, 0.8, 0.52], azul = [0.3, 0.5, 1], lila = [0.56, 0.32, 1], rojo = [1, 0.2, 0.2], rosa = [1, 0.42, 0.62], hielo = [0.66, 0.82, 1]
    const elige = (l) => { let k = r(); for (const [c, w] of l) if ((k -= w) <= 0) return c; return l[0][0] }
    for (let i = 0; i < N; i++) {
      const auto = i % 5 === 0, calle = !auto && i % 3 === 0, z = -13 - r() * 13
      // Tres familias: autos a ras del suelo, farolas en fila y ventanas en altura.
      P.set([((i * 0.61803 + r() * 0.03) % 1 * 2 - 1) * 17, auto ? 0.12 + r() * 0.2 : calle ? 1.0 + r() * 0.5 : 0.3 + r() ** 1.5 * 4.6, z, auto ? (r() < 0.5 ? -1 : 1) * (0.5 + r()) : 0], i * 4)
      Q.set([0.62 + 0.75 * r() ** 1.4, r() * TAU, 0.12 + 0.95 * r() ** 3.2 + (calle ? 0.16 : auto ? 0.1 : 0), auto ? 1 : 0], i * 4)
      const frio = auto ? (P[i * 4 + 3] > 0 ? hielo : rojo) : elige([[azul, 0.36], [lila, 0.3], [crema, 0.14], [ambar, 0.14], [hielo, 0.06]])
      A.set(frio, i * 3); B.set(auto ? (P[i * 4 + 3] > 0 ? crema : rojo) : elige([[ambar, 0.36], [crema, 0.2], [lila, 0.24], [rosa, 0.1], [azul, 0.1]]), i * 3)
    }
    g.setAttribute('a', new THREE.InstancedBufferAttribute(P, 4)); g.setAttribute('b', new THREE.InstancedBufferAttribute(Q, 4)); g.setAttribute('ca', new THREE.InstancedBufferAttribute(A, 3)); g.setAttribute('cb', new THREE.InstancedBufferAttribute(B, 3))
    this.u = val({ t: 0, asp: 1, radio: 0.062, hora: 0, corre: 0, estira: 0, luz: 1, zona: new THREE.Vector4(-0.56, 0, 0.6, 0.6), espejo: 0 })
    this.malla = new THREE.Mesh(g, new THREE.ShaderMaterial({
      uniforms: this.u, ...SUMA, side: THREE.DoubleSide,
      vertexShader: `attribute vec4 a,b; attribute vec3 ca,cb; uniform float t,asp,radio,hora,corre,estira,luz,espejo; uniform vec4 zona; varying vec2 vQ,vO; varying vec3 vC; varying float vL,vR;
        void main(){
          float x=a.x+a.w*(t*.35+corre*26.)+(1.-b.w)*corre*(1.2+b.y*.35); x=mod(x+17.,34.)-17.;
          vec4 c=projectionMatrix*viewMatrix*vec4(x,a.y,a.z,1.); vec2 n=c.xy/c.w;
          // Al pasar el tiempo cada luz se vuelve un trazo.
          vL=estira*(1.5+abs(a.w)*7.+b.x*3.); float R=radio*b.x/(1.+min(estira,3.)*.62); vQ=position.xy*vec2(1.+vL,1.)*1.04; vR=min(estira*1.5,1.);
          vec2 e=n; e.x*=mix(1.,-1.,espejo); vec2 q=(e-zona.xy)/zona.zw; float zo=1.-smoothstep(.6,1.25,length(q));
          vO=clamp(n,-1.3,1.3)*vec2(.30,.22);
          float ti=.80+.20*sin(t*(.5+b.x*1.4)+b.y*7.)*sin(t*.31+b.y*3.);
          vC=mix(ca,cb,hora)*b.z*ti*luz*(1.-.90*zo)*(1.-.6*smoothstep(.80,.95,e.y))*(1.+min(estira,3.)*.55)/(1.+vL*.05)*smoothstep(17.,14.5,abs(x));
          // Profundidad fingida: delante de la mesa lejana, detrás del teléfono.
          vec4 f=projectionMatrix*vec4(0.,0.,-8.,1.);
          gl_Position=vec4(n+vQ*R*vec2(1./asp,1.),f.z/f.w,1.); if(c.w<1.) gl_Position=vec4(2.,2.,2.,1.); }`,
      fragmentShader: `varying vec2 vQ,vO; varying vec3 vC; varying float vL,vR;
        vec2 vO_; void main(){ vec2 q=vQ; q.x=sign(q.x)*max(abs(q.x)-vL,0.); float d=length(q), e=mix(.17,.9,vR); vO_=vO*(1.-vR);
          float m=(1.-smoothstep(1.-e,1.,d))*(1.-smoothstep(1.-e,1.,length(q-vO_)/1.12));      // disco, recortado por el lente hacia los bordes
          float aro=smoothstep(.50,.88,d)*(1.-vR); vec3 c=vC*(.80+.22*aro)*mix(vec3(1.),vec3(.95,1.,1.05),aro)*mix(1.,1.-smoothstep(0.,1.,abs(vQ.x)/(1.+vL)),vR);
          gl_FragColor=vec4(c*m,0.); }`,
    }))
    this.malla.frustumCulled = false; this.malla.renderOrder = -5
  }
}

/* ───────── mesa de piedra pulida y mojada ───────── */
const MESA_V = 'varying vec3 vW; void main(){ vec4 w=modelMatrix*vec4(position,1.); vW=w.xyz; gl_Position=projectionMatrix*viewMatrix*w; }'
const MESA_F = `float c2(float x){return x*x;} ${RUIDO} varying vec3 vW; uniform sampler2D tE,tV,tL,tN; uniform vec2 res; uniform float t,calma,vib,lluvia,fuerza; uniform vec4 fono,zona; uniform vec3 A0,A1,Ac,B0,B1,Bc,cP,cC,cie;
  float ggx(float nh,float a){ float a2=a*a, d=nh*nh*(a2-1.)+1.; return a2/(3.1416*d*d); }
  // Lámpara alargada: el punto del tubo más cercano al rayo reflejado.
  float tubo(vec3 N,vec3 V,vec3 a,vec3 b,float ru){ vec3 r=reflect(-V,N), L=a-vW, D=b-a; float q=dot(r,D), k=clamp((dot(r,L)*q-dot(L,D))/(dot(D,D)-q*q),0.,1.); L+=D*k; float d=length(L); L/=d; return ggx(max(dot(N,normalize(V+L)),0.),ru)*max(dot(N,L),0.)/(d*d); }
  vec2 aros(vec2 p,float s,float vel){ p/=s; vec2 i=floor(p), f=fract(p)-.5; float q=azar1(i+s*7.), T=t*vel+q*9., k=fract(T); vec2 c=(vec2(azar1(i+floor(T)*1.7),azar1(i+9.+floor(T)*2.3))-.5)*.5; vec2 d=f-c; float r=length(d)+1e-4, R=k*.24; float w=exp(-c2((r-R)/.022))*cos((r-R)*95.)*(1.-k)*(1.-k); return d/r*w*step(.45,azar1(i+floor(T)+3.)); }
  void main(){
    vec2 p=vW.xz; vec3 V=cameraPosition-vW; float dist=length(V); V/=dist;
    vec4 m1=texture2D(tN,p*.62), mb=texture2D(tN,p*.62,3.), m2=texture2D(tN,p*.173+vec2(.31,.17)), m3=texture2D(tN,p*1.9+vec2(.7,.2));
    float seco=1.-smoothstep(.36,.60,m2.a*.72+m1.a*.28); seco*=1.-calma;                 // manchas donde el agua no llega a cubrir la piedra
    vec2 fino=(m1.xy-.5)*1.5+(m3.xy-.5)*1.0, ola=(m2.xy-.5)*.5;
    vec2 g=(fino*mix(.10,.62,seco)+ola*.35)*(1.-calma*.93);
    // Huella del teléfono: contacto, sombra y anillos de la vibración.
    vec2 q=p-fono.xy; q=vec2(q.x*fono.z-q.y*fono.w,q.x*fono.w+q.y*fono.z); vec2 b=abs(q)-vec2(.4775,1.)+.17; float sd=length(max(b,0.))+min(max(b.x,b.y),0.)-.17;
    vec2 gd=max(b,vec2(0.))+1e-4; gd=normalize(gd)*sign(q); gd=vec2(gd.x*fono.z+gd.y*fono.w,-gd.x*fono.w+gd.y*fono.z);
    float s0=max(sd,0.), an=cos(s0*78.-t*26.)*exp(-s0*3.4)*vib; g+=gd*an*.06;
    if(dist<7.){ vec2 ar=aros(p,.42,.55)+aros(p+3.7,.27,.8); g+=ar*lluvia*.55*(1.-smoothstep(3.,7.,dist))*(1.-seco*.6); }
    vec3 N=normalize(vec3(-g.x*.34,1.,-g.y*.34));
    float nv=max(dot(N,V),.02), F=.035+.965*pow(1.-nv,5.); F=mix(F,min(1.,F*1.6+.05),.6);
    // Reflejo: nítido en el charco, estirado en la piedra.
    vec2 uv=gl_FragCoord.xy/res; uv.x=1.-uv.x; vec2 gs=((mb.xy-.5)*.75+ola*.8)*(1.-calma*.95)+gd*an*.1, de=vec2(-gs.x*.035,gs.y*.16)/(1.+dist*.10);
    #define L(m,o) texture2D(m,clamp(uv+o,.002,.998)).rgb
    vec3 nit=L(tE,de), cor=L(tV,de*1.2), lar=L(tL,de*1.4)*4.2;
    float ch=(1.-seco)*smoothstep(.44,.66,m2.a*.6+mb.a*.4); ch=mix(ch,.95,calma); float gr=.72+.9*(m1.b-.42)+.5*(m3.b-.42);
    vec3 R=mix(mix(lar,cor,.18)*gr,mix(cor*1.3,nit,.46)+lar*.35,ch*.82)*mix(1.,.68,seco);
    vec3 cR=reflect(-V,N); float fz=max(-cR.z,0.); vec3 c=R*F*fuerza+cie*(exp(-max(cR.y,0.)*18.)*(.25+.9*pow(fz,6.))+exp(-max(cR.y,0.)*5.)*.28*pow(fz,3.))*F*.9;
    // Lámparas: una fría a la izquierda y la violeta rasante a la derecha.
    float ru=mix(.085,.34,seco); vec3 Nr=normalize(vec3(-g.x*.9,1.,-g.y*.9));
    float sa=tubo(Nr,V,A0,A1,ru)+.22*tubo(Nr,V,A0,A1,.40), sb=tubo(Nr,V,B0,B1,ru)+.10*tubo(Nr,V,B0,B1,.40);
    sa=sa/(1.+sa*.05); sb=sb/(1.+sb*.05);
    c+=(Ac*sa+Bc*sb)*F;
    // Piedra: casi negra, con la luz que derraman las lámparas y el aviso.
    float al=.010+.020*m1.b+.012*seco; vec3 La=A0-vW, Lb=B0-vW, Lc=cP-vW; float da=dot(La,La), db=dot(Lb,Lb), dc=dot(Lc,Lc);
    vec3 dif=Ac*.10*max(dot(Nr,La/sqrt(da)),0.)/(1.+da*.35)+Bc*.10*max(dot(Nr,Lb/sqrt(db)),0.)/(1.+db*.35)+cC*max(dot(Nr,Lc/sqrt(dc)),0.)/(.25+dc*1.6)+vec3(.006,.009,.02);
    float sombra=(1.-.92*exp(-s0*9.))*(1.-.45*exp(-s0*2.2)); c+=al*dif*sombra; c*=1.-.55*exp(-s0*26.);
    c+=vec3(.40,.52,1.)*vib*exp(-s0*3.2)*pow(max(an/max(vib,.001),0.),3.)*.010;
    vec2 nd=gl_FragCoord.xy/res*2.-1.; float zo=1.-smoothstep(.55,1.3,length((nd-zona.xy)/zona.zw)); c*=1.-.62*zo;
    gl_FragColor=vec4(c,1.); }`

/** Relieve de la piedra horneado una vez: normal en xy, altura en b, agua en a. Se repite sin costura. */
function relieve(r, n) {
  const rt = new THREE.WebGLRenderTarget(n, n, { depthBuffer: false, generateMipmaps: true, minFilter: THREE.LinearMipmapLinearFilter, magFilter: THREE.LinearFilter, wrapS: THREE.RepeatWrapping, wrapT: THREE.RepeatWrapping, anisotropy: 8 })
  const m = new THREE.ShaderMaterial({ blending: THREE.NoBlending, depthTest: false, vertexShader: 'varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,0.,1.); }',
    fragmentShader: `varying vec2 v; float h(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
      float n(vec2 p,float per){ vec2 i=floor(p), f=fract(p); f=f*f*f*(f*(f*6.-15.)+10.); return mix(mix(h(mod(i,per)),h(mod(i+vec2(1.,0.),per)),f.x),mix(h(mod(i+vec2(0.,1.),per)),h(mod(i+1.,per)),f.x),f.y); }
      float fb(vec2 u,float per,int o){ float a=.5,s=0.; for(int i=0;i<7;i++){ if(i>=o) break; s+=a*n(u*per+float(i)*17.,per); per*=2.; a*=.56; } return s; }
      float al(vec2 u){ float a=fb(u,14.,6); return a+.35*pow(abs(fb(u+.3,9.,4)-.47),.6); }
      void main(){ float e=1./${n}.; float a=al(v); vec2 g=vec2(al(v+vec2(e,0.))-a,al(v+vec2(0.,e))-a)/e*.030; gl_FragColor=vec4(clamp(g*.5+.5,0.,1.),clamp(a,0.,1.),clamp(fb(v+.11,3.,6)*1.06,0.,1.)); }` })
  const e = new THREE.Scene(), q = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), m); q.frustumCulled = false; e.add(q)
  r.setRenderTarget(rt); r.render(e, new THREE.Camera()); r.setRenderTarget(null); m.dispose(); return rt.texture
}

export default class Amigo {
  constructor({ env, movil, renderer }) {
    this.env = env; this.movil = movil; this.r = renderer
    this.escena = new THREE.Scene(); this.camara = new THREE.PerspectiveCamera(35, 1, 0.01, 90); this.camara.layers.enable(1)
    this.mira = { brillo: 0.17, raya: 0.3, vineta: 0.42 }
    this.reves = new THREE.PerspectiveCamera(); this.reves.matrixAutoUpdate = this.reves.matrixWorldAutoUpdate = false
    this.v = Array.from({ length: 8 }, () => new THREE.Vector3()); this.tam = new THREE.Vector2(); this.q1 = new THREE.Quaternion(); this.q2 = new THREE.Quaternion(); this.eu = new THREE.Euler(); this.m4 = new THREE.Matrix4()
    this.empuja = 0
  }
  async cargar() {
    const s = this.escena, mv = this.movil, [b1, b2, a1, a2] = await Promise.all(['bloqueo-1.webp', 'bloqueo-2.webp', 'aviso-1.webp', 'aviso-2.webp'].map((n) => textura(n)))
    this.cupula = new Cupula({ luz: [0.010, 0.013, 0.034], iris: [0.004, 0.002, 0.012], nubes: 0.35 }); s.add(this.cupula.malla)
    this.luces = new Luces(mv ? 64 : 110); s.add(this.luces.malla)
    this.telefono(b1, b2); this.mesa(); this.agua()
    this.avisos = [a1, a2].map((t) => { const c = new Tarjeta(this.env, t, [0.003, 0.008, 0.994, 0.984], AW, AH, AW * 0.0665, { canto: 0x9db4ff, grueso: 0.016 }); c.grupo.children[1].geometry = marco(AW + 0.008, AH + 0.008, AW * 0.0665 + 0.004, 0.022, 0.009, 10); c.grupo.visible = false; s.add(c.grupo); return c })
    const l1 = this.fria = new THREE.DirectionalLight(0x9fbcff, 1.6); l1.position.set(-3, 1.6, 1.2); s.add(l1)
    const l2 = this.violeta = new THREE.DirectionalLight(0xa06bff, 3.2); l2.position.set(3, 0.9, -0.6); s.add(l2)
    this.lampara = new THREE.PointLight(0x9fa8ff, 0, 4, 2); s.add(this.lampara)
  }
  telefono(b1, b2) {
    const f = this.fono = new Telefono(this.env, sinAviso(b1)); f.u.b.value = sinAviso(b2); this.escena.add(f.grupo)
    // La pantalla además refleja la ciudad y el aviso, y se desenfoca con la distancia como en la cámara del tráiler.
    this.up = Object.assign(f.u, val({ tE: null, res: this.tam, foco: 2, des: 1, refleja: 1.15 }))
    f.pantalla.material = new THREE.ShaderMaterial({
      uniforms: this.up, blending: THREE.NoBlending,
      vertexShader: 'varying vec2 vUv; varying float vZ; varying vec3 vV; void main(){ vUv=uv; vec4 m=modelViewMatrix*vec4(position,1.); vZ=-m.z; vV=normalize(mat3(modelMatrix)*vec3(0.,0.,1.)); vV=vec3(dot(vV,normalize(cameraPosition-(modelMatrix*vec4(position,1.)).xyz))); gl_Position=projectionMatrix*m; }',
      fragmentShader: `float c2(float x){return x*x;} varying vec2 vUv; varying float vZ; varying vec3 vV; uniform sampler2D a,b,tE; uniform float mix_,on,foco,des,refleja; uniform vec2 res; uniform vec4 brillo;
        void main(){ float r=clamp(abs(vZ-foco)-.12,0.,1.6)*des, f=vUv.y*.8+vUv.x*.35, k=smoothstep(-.06,.06,mix_*1.3-.08-(1.15-f)), bi=clamp(log2(1.+r*3.)*1.5,0.,2.6); vec3 c=vec3(0.), ref=c; vec2 uv=gl_FragCoord.xy/res; uv.x=1.-uv.x;
          for(int i=0;i<10;i++){ float h=float(i)*2.39996, q=sqrt((float(i)+.5)/10.)*r*.0115; vec2 u=vUv+vec2(cos(h),sin(h)*.46)*q; c+=k<.5?texture2D(a,u,bi).rgb:texture2D(b,u,bi).rgb; ref+=min(texture2D(tE,uv+vec2(cos(h),sin(h))*sqrt((float(i)+.5)/10.)*.011).rgb,vec3(3.)); } c/=10.; ref*=.1;
          float l=exp(-c2((mix_*1.3-.08-(1.15-f))*26.))*step(.001,mix_)*step(mix_,.999); c+=vec3(.42,.46,1.)*l*.38;
          vec2 q=(vUv-brillo.xy)*vec2(1.,2.17); c+=vec3(.45,.55,1.)*brillo.w*exp(-dot(q,q)/(brillo.z*brillo.z));
          float F=.045+.955*pow(1.-clamp(vV.x,0.,1.),5.);
          gl_FragColor=vec4(c*on+ref*F*refleja+vec3(.55,.68,1.)*.011*exp(-c2((vUv.x*.55+vUv.y*.9-.98)*3.2)),1.); }`.replace(/mix_/g, 'mezc'),
    }); this.up.mezc = this.up.mix
    f.vidrio.visible = false; f.grupo.children[0].material.color.set(0x454c66); f.pose(0, ALTO, 0, -Math.PI / 2, GIRO, 0)
  }
  mesa() {
    const ms = this.movil ? 2 : 4, rt = (o = {}) => new THREE.WebGLRenderTarget(4, 4, { type: THREE.HalfFloatType, depthBuffer: false, generateMipmaps: false, ...o })
    this.rG = rt({ depthBuffer: true, samples: ms }); this.rE = rt({ depthBuffer: true, samples: ms }); this.rV = rt(); this.rL = rt()
    this.um = val({ tE: this.rE.texture, tV: this.rV.texture, tL: this.rL.texture, tN: relieve(this.r, this.movil ? 512 : 1024), res: this.tam, t: 0, calma: 0, vib: 0, lluvia: 1, fuerza: 1.25, fono: new THREE.Vector4(0, 0, Math.cos(GIRO), Math.sin(GIRO)), zona: this.luces.u.zona.value, A0: new THREE.Vector3(), A1: new THREE.Vector3(), Ac: new THREE.Vector3(), B0: new THREE.Vector3(), B1: new THREE.Vector3(), Bc: new THREE.Vector3(), cP: new THREE.Vector3(), cC: new THREE.Vector3(), cie: this.cupula.u.luz.value })
    this.up.tE.value = this.rG.texture
    const m = this.piso = new THREE.Mesh(new THREE.PlaneGeometry(90, 90), new THREE.ShaderMaterial({ uniforms: this.um, vertexShader: MESA_V, fragmentShader: MESA_F })); m.rotation.x = -Math.PI / 2; m.position.z = -20; m.layers.set(1); m.frustumCulled = false; this.escena.add(m)
    // Estirado vertical del reflejo: primero corto y luego largo, más hacia abajo que hacia arriba.
    this.borra = new THREE.ShaderMaterial({ uniforms: val({ m: null, lar: 0.02, hor: 0.002, sesgo: 0 }), depthTest: false, depthWrite: false, blending: THREE.NoBlending, vertexShader: 'varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,0.,1.); }',
      fragmentShader: 'varying vec2 v; uniform sampler2D m; uniform float lar,hor,sesgo; void main(){ vec3 c=vec3(0.); float w=0.; for(int i=-7;i<=7;i++){ float k=float(i)/7., g=exp(-k*k*2.2); vec2 u=v+vec2(0.,(k+sesgo)*lar); c+=(min(texture2D(m,clamp(u+vec2(hor,0.),.002,.998)).rgb,vec3(9.))+min(texture2D(m,clamp(u-vec2(hor,0.),.002,.998)).rgb,vec3(9.)))*g; w+=2.*g; } gl_FragColor=vec4(c/w,1.); }' })
    this.sb = new THREE.Scene(); const q = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), this.borra); q.frustumCulled = false; this.sb.add(q); this.cb = new THREE.Camera()
  }
  agua() {
    // Gotas posadas alrededor del teléfono y lluvia finísima a contraluz.
    const mv = this.movil, r = azar(5), N = mv ? 90 : 190, g = new THREE.SphereGeometry(1, 9, 5, 0, TAU, 0, Math.PI / 2), M = this.m4, go = new THREE.InstancedMesh(g, new THREE.MeshPhysicalMaterial({ color: 0x03050b, roughness: 0.03, envMap: this.env, envMapIntensity: 1.5 }), N)
    for (let i = 0; i < N;) { const x = (r() * 2 - 1) * 1.5, z = (r() * 2 - 1) * 1.5 + 0.15; if (Math.abs(x) < 0.53 && Math.abs(z) < 1.06) continue; const q = 0.003 + 0.0125 * r() ** 3; M.makeScale(q * (0.85 + 0.35 * r()), q * 0.55, q); M.setPosition(x, 0, z); go.setMatrixAt(i++, M) }
    this.gotas = go; go.layers.set(1); go.frustumCulled = false; this.escena.add(go)
    const n = mv ? 70 : 170, b = new THREE.PlaneGeometry(1, 1), h = new THREE.InstancedBufferGeometry(), A = new Float32Array(n * 4); h.index = b.index; h.attributes.position = b.attributes.position; h.instanceCount = n
    for (let i = 0; i < n; i++) A.set([(r() * 2 - 1) * 3, r(), 1.2 - r() * 5, r()], i * 4)
    h.setAttribute('a', new THREE.InstancedBufferAttribute(A, 4)); this.ul = val({ t: 0, op: 1, hora: 0, zona: this.luces.u.zona.value })
    const l = new THREE.Mesh(h, new THREE.ShaderMaterial({ uniforms: this.ul, ...SUMA, side: THREE.DoubleSide,
      vertexShader: 'attribute vec4 a; uniform float t,hora; uniform vec4 zona; varying float vY; varying vec3 vC; void main(){ float y=fract(a.y-t*(1.5+a.w*.5)*.85)*3.2; vec4 m=viewMatrix*vec4(a.x+y*.05,y,a.z,1.); vec4 k=viewMatrix*vec4(a.x+(y+.13)*.05,y+.13+a.w*.08,a.z,1.); m.xyz=mix(m.xyz,k.xyz,position.y+.5); m.x+=position.x*.0034; vY=position.y*2.; vC=mix(vec3(.45,.6,1.),mix(vec3(.75,.55,1.),vec3(1.,.72,.5),fract(a.w*7.)),.35+.5*hora)*smoothstep(.5,1.6,-m.z)*smoothstep(0.,.25,y); gl_Position=projectionMatrix*m; vC*=smoothstep(.7,1.4,length((gl_Position.xy/gl_Position.w-zona.xy)/zona.zw)); }',
      fragmentShader: 'uniform float op; varying float vY; varying vec3 vC; void main(){ gl_FragColor=vec4(vC*(1.-vY*vY)*op,0.); }' })); l.layers.set(1); l.frustumCulled = false; this.escena.add(l)
  }

  /** Dibuja el mundo boca abajo en chico y lo estira. Se llama con la cámara ya puesta. */
  reflejar() {
    const r = this.r, c = this.camara, k = this.reves, W = this.tam.x, H = this.tam.y, d = this.movil ? 3 : 2, e = this.borra.uniforms
    if (this.rE.width !== Math.ceil(W / d)) { this.rE.setSize(Math.ceil(W / d), Math.ceil(H / d)); this.rG.setSize(Math.ceil(W / d), Math.ceil(H / d)); this.rV.setSize(Math.ceil(W / 4), Math.ceil(H / 4)); this.rL.setSize(Math.ceil(W / 8), Math.ceil(H / 6)) }
    c.updateMatrixWorld(); const m = k.matrixWorld.copy(c.matrixWorld).elements
    for (const i of [5, 9, 13, 0, 2, 3]) m[i] = -m[i]                                     // y del mundo y x de la cámara al revés: queda un giro válido
    k.projectionMatrix.copy(c.projectionMatrix); k.projectionMatrix.elements[8] *= -1; k.projectionMatrixInverse.copy(k.projectionMatrix).invert()
    this.luces.u.espejo.value = 1; this.cupula.malla.visible = false                       // el cielo lo pone la mesa sola: estirado se vería como niebla
    // Dos espejos: el del vidrio del teléfono (sin él) y el de la mesa (con él).
    const y = m[13], ve = (a, h, tel) => { m[13] = y + 2 * h; k.matrixWorldInverse.copy(k.matrixWorld).invert(); this.fono.grupo.visible = tel; r.setRenderTarget(a); r.clear(); r.render(this.escena, k) }
    ve(this.rG, 2 * ALTO, false); ve(this.rE, 0, true)
    this.luces.u.espejo.value = 0; this.cupula.malla.visible = true
    const pasa = (de, a, lar, hor, ses) => { e.m.value = de.texture; e.lar.value = lar; e.hor.value = hor; e.sesgo.value = ses; r.setRenderTarget(a); r.render(this.sb, this.cb) }
    pasa(this.rE, this.rV, 0.035, 0.0015, 0.1); pasa(this.rV, this.rL, 0.2, 0.004, 0.45); r.setRenderTarget(null)
  }

  /** Lleva un aviso de la pantalla (k=0) a flotar frente a la cámara (k=1). */
  aviso(c, k, ap, t, x, y, z, escala, inc, lado) {
    c.opacidad(ap > 0.002 ? 1 : 0); if (ap <= 0.002) return
    const [a, b, v] = this.v; a.set(0, -0.5262, 0.0605 + 0.012 * k); this.fono.grupo.localToWorld(a); b.set(x + 0.012 * Math.sin(t * 0.7), y + 0.018 * Math.sin(t * 1.25), z)
    c.grupo.position.lerpVectors(a, b, k); c.grupo.position.y += 0.10 * Math.sin(lim(k) * Math.PI)
    this.q1.copy(this.fono.grupo.quaternion); c.grupo.position.y = Math.max(c.grupo.position.y, a.y)
    v.copy(this.camara.position).sub(c.grupo.position); const g = Math.atan2(v.x, v.z)
    this.eu.set(inc + 0.022 * Math.sin(t * 0.9 + 1), g * 0.62 + lado + 0.035 * Math.sin(t * 0.6), 0.02 * Math.sin(t * 0.75 + 2) + lado * 0.28, 'YXZ'); this.q2.setFromEuler(this.eu)
    c.grupo.quaternion.slerpQuaternions(this.q1, this.q2, lim(k)); c.grupo.scale.setScalar(mez(mez(0.9, 1, ap), escala, k))
  }

  tick({ p, e, s, t, dt, px, py, pv, vertical, asp }) {
    this.r.getDrawingBufferSize(this.tam)
    const u = this.um, L = this.luces.u, c = this.camara, f = this.fono
    const hora = suave(0.505, 0.59, p), pasa = ventana(0.495, 0.535, 0.555, 0.605, p), fin = suave(0, 0.85, s), q = 1 - e, llega = q * q
    // Vibra dos veces por aviso, y de verdad: con el tiempo, no con el scroll.
    const bz = (Math.sin(t * 5.2) > -0.25 ? 1 : 0.12), vib = Math.max(ventana(0.035, 0.05, 0.10, 0.17, p), ventana(0.578, 0.592, 0.63, 0.70, p)) * bz; this.empuja = seguir(this.empuja, vib, 0.05, dt)
    const w = Math.sin(t * 210) * this.empuja
    f.pose(0.0022 * w, ALTO, 0.0014 * Math.sin(t * 170) * this.empuja, -Math.PI / 2, GIRO + 0.0022 * w, 0)
    // Pantalla: se enciende, y con el paso de la tarde cambia la hora.
    const on = suave(0.036, 0.058, p), pulso = Math.exp(-(((p - 0.062) / 0.022) ** 2)) + 0.8 * Math.exp(-(((p - 0.59) / 0.02) ** 2))
    f.u.on.value = on * (1.18 + 0.5 * pulso - 0.35 * pasa) * (1 - suave(0.22, 0.5, s)); f.u.mix.value = tramo(0.53, 0.585, p)
    // Cámara: arco lento de derecha a izquierda; llega barriendo y se va bajando hacia el reflejo.
    const lejos = vertical ? 2.04 / asp : lim(4.0 / asp, 2.15, 3.8), baja = suave(0, 0.8, s), lado = suave(0.06, 0.78, s), cerca = suave(0.6, 1, p)
    const th = mez(vertical ? 0.14 : 0.30, vertical ? -0.14 : -0.21, entraSale(p) * 0.5 + p * 0.5) + px * 0.17 + 0.012 * Math.sin(t * 0.31) + llega * 0.85, ph = mez(vertical ? 0.2 : 0.225, 0.035, baja) + py * 0.05 + 0.006 * Math.sin(t * 0.43)
    const D = lejos * (1 - 0.05 * cerca) + llega * 0.5 - baja * 0.8, tx = mez(0, vertical ? 1.15 : 1.8, lado) + llega * 1.5, ty = mez(vertical ? 0.33 : 0.36, 0.07, baja), tz = 0.1 - baja * 1.2
    c.position.set(tx + D * Math.sin(th) * Math.cos(ph), Math.max(0.05, ty + D * Math.sin(ph)), tz + D * Math.cos(th) * Math.cos(ph)); c.lookAt(tx, ty, tz)
    c.rotateZ(mez(0.022, -0.022, p) + llega * 0.12 + 0.0012 * w)
    encuadre(c, (vertical ? 0 : 0.37) * (1 - lado), (vertical ? -0.3 : -0.1) * (1 - baja))
    // Avisos
    const k1 = brinco(tramo(0.075, 0.21, p)) * (1 - entraSale(tramo(0.478, 0.526, p))), k2 = brinco(tramo(0.605, 0.745, p)) * (1 - entraSale(tramo(0, 0.32, s))), a1 = suave(0.052, 0.07, p) * (1 - tramo(0.522, 0.532, p)), a2 = suave(0.585, 0.603, p) * (1 - tramo(0.30, 0.34, s))
    this.aviso(this.avisos[0], k1, a1, t, 0, vertical ? 0.60 : 0.62, 0.22, vertical ? 1.33 : 1.27, -0.10, -0.05)
    this.aviso(this.avisos[1], k2, a2, t, vertical ? -0.025 : 0, vertical ? 0.62 : 0.65, 0.36, vertical ? 1.27 : 1.24, -0.10, 0.06)
    const cual = hora < 0.5 ? 0 : 1, ta = this.avisos[cual], ka = cual ? k2 : k1, aa = cual ? a2 : a1
    ta.canto.emissive.setRGB(mez(0.42, 0.70, hora), mez(0.52, 0.50, hora), mez(1, 0.94, hora)); ta.canto.emissiveIntensity = (0.42 + 0.26 * lim(ka) + 0.12 * Math.sin(t * 1.7)) * (1 - 0.6 * fin)
    ta.u.luz.value = (1.0 + 0.12 * lim(ka)) * (1 - 0.7 * fin); ta.u.barre.value = mez(-0.4, 1.7, cual ? tramo(0.63, 0.8, p) : tramo(0.11, 0.28, p))
    this.lampara.position.copy(ta.grupo.position); this.lampara.position.y += 0.05; this.lampara.intensity = aa * (0.25 + 0.5 * lim(ka)) * (1 - fin)
    // Lámparas de la mesa: se colocan para que el brillo caiga siempre junto al teléfono.
    const C = c.position, brillo = (h, x, z, al, l0, l1) => { const g = al / C.y; h[0].set(x + (x - C.x) * g, al, z + (z - C.z) * g); h[1].copy(h[0]); h[0].y = l0; h[1].y = l1 }
    brillo(this.pa ??= [u.A0.value, u.A1.value], -0.62, 0.92, 1.5, 1.3, 2.4); brillo(this.pb ??= [u.B0.value, u.B1.value], vertical ? 0.5 : mez(0.73, 0.86, p), vertical ? -1.4 : mez(-0.75, -0.55, p), 1.9, 0.8, 2.6)
    u.Ac.value.set(mez(0.36, 1, hora), mez(0.52, 0.54, hora), mez(1, 0.27, hora)).multiplyScalar(mez(4.2, 1.35, hora) * (1 - 0.55 * pasa) * (1 - fin)); u.Bc.value.set(mez(0.50, 0.82, hora), mez(0.26, 0.34, hora), mez(1, 0.86, hora)).multiplyScalar(mez(9, 13, hora) * (1 - fin))
    u.cP.value.copy(ta.grupo.position); u.cC.value.set(mez(0.34, 0.6, hora), 0.4, 1).multiplyScalar(aa * lim(ka) * 1.5 * (1 - fin))
    this.fria.intensity = mez(1.7, 1.3, hora) * (1 - 0.8 * fin); this.fria.color.setRGB(mez(0.35, 1, hora), mez(0.5, 0.6, hora), mez(1, 0.42, hora)); this.violeta.intensity = mez(3, 4, hora) * (1 - 0.8 * fin); this.violeta.color.setRGB(mez(0.40, 0.75, hora), mez(0.19, 0.24, hora), mez(1, 0.75, hora))
    u.t.value = t; u.vib.value = this.empuja; u.calma.value = suave(0, 0.7, s); u.lluvia.value = 1 - suave(0, 0.4, s); u.fuerza.value = 1.25 - 0.45 * pasa; this.gotas.visible = s < 0.3;
    // Ciudad
    L.t.value = t; L.asp.value = asp; L.hora.value = hora; L.corre.value = entraSale(tramo(0.495, 0.605, p)); L.estira.value = pasa * 3 + llega * 3 + Math.min(pv, 1) * 0.25; L.luz.value = 0.95 * (1 - 0.86 * fin); L.radio.value = vertical ? 0.042 : 0.062
    vertical ? L.zona.value.set(0, 0.62 + s, 2.2, 0.32) : L.zona.value.set(-0.60, 0.02 + s, 0.60, 0.62)     // la sombra del texto sube con él
    const h = this.cupula.u; h.t.value = t; h.luz.value.set(mez(0.010, 0.020, hora), mez(0.013, 0.011, hora), mez(0.034, 0.029, hora)).lerp(this.v[7].set(0.012, 0.022, 0.05), fin); h.foco.value = 1
    this.ul.t.value = t; this.ul.op.value = 0.055 * (1 - fin); this.ul.hora.value = hora
    this.up.foco.value = c.position.distanceTo(ta.grupo.position) + 0.12; this.up.des.value = vertical ? 0.6 : 1
    this.mira.brillo = 0.16 + 0.05 * pulso; this.mira.ca = 0.0004 + 0.002 * llega
    this.reflejar()
  }
}
