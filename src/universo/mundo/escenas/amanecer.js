// Amanecer: una nota se posa en el agua quieta, sale el sol y las notas se vuelven
// pájaros de papel. La bandada dibuja la marca sobre el horizonte, con el sol detrás.
// Unidades del tráiler (metros): la cámara avanza hacia −Z, donde está el sol.
import * as THREE from 'three'
import { Marca } from '../piezas.js'
import { azar, entra, entraSale, lim, mez, rebote, RUIDO, sale, seguir, suave, TAU, textura, tramo, ventana } from '../util.js'

const V3 = THREE.Vector3, V4 = THREE.Vector4, RAD = Math.PI / 180
const ZM = -262, FIN = 110, ESC = 18, ELS = 8.1        // marca: dónde está, a qué distancia se la mira, tamaño; altura del sol en grados
const NOL = 22, NG = 5

/** Curva suave por claves [x, valor]. */
const curva = (K, x) => {
  const n = K.length - 1; if (x <= K[0][0]) return K[0][1]; if (x >= K[n][0]) return K[n][1]
  let i = 0; while (x > K[i + 1][0]) i++
  const [x0, a] = K[i], [x1, b] = K[i + 1], h = x1 - x0, k = (x - x0) / h, q = k * k, c = q * k
  const m0 = i ? (b - K[i - 1][1]) / (x1 - K[i - 1][0]) : 0, m1 = i + 2 <= n ? (K[i + 2][1] - a) / (K[i + 2][0] - x0) : 0
  return (2 * c - 3 * q + 1) * a + (c - 2 * q + k) * h * m0 + (3 * q - 2 * c) * b + (c - q) * h * m1
}

/* ───────── cielo ─────────
   Las panorámicas traen el sol a 4.2° y el horizonte pegado: se estira la franja baja para subir el sol
   hasta el centro de la marca, y se baja entera para esconderlo antes del alba. */
const CIELO = /* glsl */ `
uniform sampler2D cA,cB,mo; uniform float alba,luzC,azS,elS,solF,bruma,rayos,tC; uniform vec3 sol;
float c2(float x){ return x*x; }                                          // pow de un negativo no está definido
float nubeH(vec2 p){ vec2 x=p*32.+.5,i=floor(x),f=x-i; f=f*f*(3.-2.*f); return textureLod(mo,(i+f-.5)/512.,0.).r*.94; }
vec3 desc(vec3 q){ q*=q; return q/(1.-min(q,vec3(.88))); }
float baja(){ return mix(.9,4.2-.52*elS,smoothstep(0.,.05,alba)); }        // la prealba conserva su franja rosada
float alzada(float el){ return el*mix(.52,1.,smoothstep(11.,60.,el)); }
vec2 ubica(vec3 d,float b){ float az=atan(-d.z,d.x)-azS; return vec2(.5-az/6.28318,1.-(90.-max(alzada(degrees(asin(clamp(d.y,0.,1.))))+b,.55))/100.72); }
vec3 mezcla(vec3 a,vec3 b){ return mix(b*.46,a*luzC,alba); }
vec3 cieloL(vec3 d,float l){ vec2 u=ubica(d,4.2-.52*elS), v=ubica(d,.9); return mezcla(desc(textureLod(cA,u,l).rgb),desc(textureLod(cB,v,l).rgb)); }
vec3 aureola(vec3 d,float g){ return vec3(1.,.51,.18)*(exp(-g/1.5)*1.7+exp(-g/5.5)*.40+exp(-g/18.)*.07)*solF; }
vec3 velo(){ return mix(vec3(.46,.20,.165),vec3(1.05,.42,.095)*luzC,alba); }
`

/** Ruido de nubes horneado en un mosaico de 16 celdas: una lectura en vez de cuatro octavas por píxel. */
function mosaico() {
  const n = 512, d = new Float32Array(n * n), r = azar(77), o = new Uint8Array(n * n)
  for (let k = 0, P = 16, a = 0.533; k < 4; k++, P *= 2, a /= 2) {
    const G = Float32Array.from({ length: P * P }, r), c = n / P, S = Float32Array.from({ length: c }, (_, i) => { const f = i / c; return f * f * (3 - 2 * f) })
    for (let y = 0; y < n; y++) { const j = (y / c) | 0, v = S[y % c], A = j * P, B = ((j + 1) % P) * P; for (let x = 0; x < n; x++) { const i = (x / c) | 0, q = (i + 1) % P, u = S[x % c], m = G[A + i] + (G[A + q] - G[A + i]) * u; d[y * n + x] += a * (m + (G[B + i] + (G[B + q] - G[B + i]) * u - m) * v) } }
  }
  for (let i = 0; i < d.length; i++) o[i] = Math.min(255, d[i] * 255)
  const t = new THREE.DataTexture(o, n, n, THREE.RedFormat); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.magFilter = THREE.LinearFilter; t.minFilter = THREE.LinearMipmapLinearFilter; t.generateMipmaps = true; t.needsUpdate = true
  return t
}

/* ───────── oleaje ─────────
   Suma de senos con cresta afilada (exp(sin)) y arrastre del dominio: cada tren empuja al siguiente y
   las crestas se juntan. «pie» es el tamaño del píxel (o de la malla) en el agua: lo que no cabe se
   quita y se devuelve como aspereza, así el mar lejano no hierve. */
const OLAS = /* glsl */ `
uniform vec4 O[${NOL}]; uniform float mar,tO,desp;
vec3 olas(vec2 p,float pie,out float per){ vec3 o=vec3(0.); per=0.; if(mar<=0.) return o; p.y-=desp; float gr=.62+.76*ruido(p*.021+3.);
  for(int i=0;i<${NOL};i++){ vec4 q=O[i]; float L=6.28318/q.z, v=smoothstep(1.3,4.,L/pie), s=q.w*q.z*.36; per+=s*s*(1.-v*v); if(v<=0.) continue;
    float x=dot(q.xy,p)*q.z+sqrt(9.8*q.z)*tO+float(i)*1.7, w=exp(sin(x)-1.), c=w*cos(x);
    o.x+=(w-.46)*q.w*v; o.yz+=q.xy*c*q.w*q.z*v; p+=q.xy*c*q.w*1.1*v; }
  per*=mar*mar*gr*gr; return o*mar*gr; }
`
const trenes = () => {
  const r = azar(21), o = []; let L = 26
  for (let i = 0; i < NOL; i++) { const an = 0.35 + (r() - 0.5) * (1.5 + i * 0.16), k = TAU / L; o.push(new V4(Math.sin(an), Math.cos(an), k, ((i < 8 ? 0.19 : 0.155) * (0.65 + 0.7 * r())) / k)); L *= 0.79 }
  return o
}
/** La misma ola en la CPU, solo con los trenes grandes: para que la cámara suba con el mar. */
function altura(O, x, z, t, desp) {
  let y = z - desp, h = 0
  for (let i = 0; i < 9; i++) { const q = O[i], f = (q.x * x + q.y * y) * q.z + Math.sqrt(9.8 * q.z) * t + i * 1.7, w = Math.exp(Math.sin(f) - 1), c = w * Math.cos(f) * q.w; h += (w - 0.46) * q.w; x += q.x * c * 1.1; y += q.y * c * 1.1 }
  return h
}

export default class Amanecer {
  constructor({ env, movil, renderer }) {
    this.env = env; this.movil = movil; this.r = renderer
    this.escena = new THREE.Scene(); this.camara = new THREE.PerspectiveCamera(36, 1, 0.06, 2600); this.camara.rotation.order = 'YXZ'
    this.mira = { brillo: 0.16, raya: 0.14, vineta: 0.36, expo: 1, ca: 0.0008, grano: 1 }
    this.desp = 0; this.giro = 0; this.sub = 0; this.tam = new THREE.Vector2(); this.toco = false; this.otra = 0; this.ig = 0
    this.M = new V3(0, 20, ZM); this.dir = new V3(); this.pun = new THREE.Vector2()
  }

  async cargar() {
    const op = { srgb: false, repetir: true }
    const [cA, cB, mapa] = await Promise.all([textura('amanecer.webp', op), textura('prealba.webp', op), textura(this.movil ? 'notas-m.webp' : 'notas.webp')])
    this.O = trenes(); this.gotas = Array.from({ length: NG }, () => new V4(0, 0, -99, 0))
    // Todo comparte los mismos uniformes: cielo, mar y papel ven la misma luz.
    const u = this.u = {
      cA: { value: cA }, cB: { value: cB }, mo: { value: mosaico() }, alba: { value: 0 }, luzC: { value: 0.6 }, azS: { value: 0 }, elS: { value: -2 }, solF: { value: 0 }, bruma: { value: 1 }, rayos: { value: 0 }, tC: { value: 0 }, sol: { value: new V3(0, 0.1, -1) },
      O: { value: this.O }, mar: { value: 0 }, tO: { value: 0 }, desp: { value: 0 }, pxa: { value: 0.0008 }, gotas: { value: this.gotas }, pie: { value: new V4(0, -1, 1, 1) },
      M: { value: this.M }, esc: { value: ESC }, luzM: { value: 0 }, mapa: { value: mapa },
      nP: { value: new V3(0, 2, 0) }, nX: { value: new V3(1, 0, 0) }, nY: { value: new V3(0, 0, -1) }, nN: { value: new V3(0, 1, 0) }, nS: { value: 0.8 }, nL: { value: new V3() },
    }
    this.cielo(); this.oceano(); this.nota(); this.aves()
    this.marca = new Marca(this.env, this.movil ? { N: 200, M: 8 } : {}); this.marca.grupo.scale.setScalar(ESC); this.escena.add(this.marca.grupo)
  }

  /** Cielo a plena resolución. Lo usan el domo y el espejo de «Respira»; el mar agitado se conforma con la panorámica. */
  get fino() {
    return /* glsl */ `
        // Muestreo bicúbico: la panorámica se ve ampliada y así no asoman los píxeles.
        vec3 fino(sampler2D m,vec2 u){ vec2 T=vec2(textureSize(m,0)), x=u*T-.5, f=fract(x); x-=f; vec2 f2=f*f,f3=f2*f, w0=(1.-3.*f+3.*f2-f3)/6., w1=(4.-6.*f2+3.*f3)/6., w3=f3/6., w2=1.-w0-w1-w3, a=w0+w1,b=w2+w3, p=(x-.5+w1/a)/T, q=(x+1.5+w3/b)/T;
          return (textureLod(m,vec2(p.x,p.y),0.).rgb*a.x+textureLod(m,vec2(q.x,p.y),0.).rgb*b.x)*a.y+(textureLod(m,vec2(p.x,q.y),0.).rgb*a.x+textureLod(m,vec2(q.x,q.y),0.).rgb*b.x)*b.y; }
        // Junto al horizonte se promedia a lo ancho: quedan los colores sin los bancos de nubes, que estirados se ven cortados.
        vec3 llano(sampler2D m,vec2 u){ vec3 s=vec3(0.); for(int i=-3;i<=3;i++) s+=textureLod(m,vec2(u.x+float(i)*.012,min(u.y,1.)),3.5).rgb; return s/7.; }
        vec3 base(sampler2D m,vec3 n,float b,vec2 du){ vec2 u=ubica(n,b); float ez=alzada(degrees(asin(clamp(n.y,0.,1.))))+b, k=smoothstep(5.5,9.5,ez); vec3 q=vec3(0.); if(k<1.) q+=llano(m,u+vec2(0.,.010))*(1.-k); if(k>0.) q+=fino(m,u+du)*k; return desc(q); }
        vec3 fondo(vec3 n,vec2 du){ vec3 a=vec3(0.),b=a; if(alba>.002) a=base(cA,n,4.2-.52*elS,du); if(alba<.998) b=base(cB,n,.9,du); return mezcla(a,b); }
        float fb(vec2 p){ return (nubeH(p)*.92+nubeH(p*13.7+vec2(5.3,2.1))*.08)*1.064; }
        // Las mismas capas con que se pintó el cielo del tráiler, otra vez y a la resolución de la pantalla:
        // la panorámica queda de base y estas nubes ponen los bordes nítidos.
        vec3 capa(vec3 c,vec2 P,vec2 es,vec2 um,float se,float wp,float k,vec3 lit,vec3 osc){ vec2 x=P*es+vec2(se,se*1.7); float w=nubeH(x*.5+3.)*1.06; x+=w*wp*vec2(3.,2.); float d=fb(x), l=clamp((d-fb(x-vec2(0.,.16)))*5.+.5,0.,1.), de=smoothstep(um.x,um.y,d); return mix(c,mix(osc,lit,l*(1.-.55*de)+.10),de*k); }
        vec3 cieloF(vec3 n,float g){ float el=degrees(asin(clamp(n.y,-1.,1.))), b=baja(), ez=alzada(max(el,0.))+b, er=radians(ez), az=degrees(atan(n.x,-n.z));
          vec2 P=n.xz/max(length(n.xz),1e-3)*cos(er)/max(sin(er),.012); P.y=-P.y; P.x+=tC*.004;
          vec2 du=(vec2(nubeH(vec2(n.x*9.,el*1.7)),nubeH(vec2(n.x*21.+5.,el*4.)))-.47)*vec2(.010,.004);
          vec3 c=fondo(n,du);
          float cal=exp(-g/20.), fa=smoothstep(1.2,6.5,ez)*(1.-.62*smoothstep(14.,48.,ez));
          vec3 lit=mix(mix(vec3(.050,.046,.105),vec3(.36,.165,.165),cal)*1.6,mix(vec3(.46,.18,.22),vec3(3.3,1.08,.28),pow(cal,1.1))*luzC,alba), osc=mix(mix(vec3(.006,.010,.030),vec3(.050,.032,.062),cal)*1.4,mix(vec3(.050,.046,.120),vec3(.30,.095,.135),cal)*luzC,alba);
          c=capa(c,P,vec2(.62,1.5),vec2(.50,.66),31.,.55,.88*fa,lit,osc);${this.movil ? '' : ' c=capa(c,P,vec2(1.3,2.4),vec2(.53,.67),77.,.35,.62*fa,lit,osc);'}
          // Bancos bajos: alargados, oscuros y con la panza encendida.
          vec2 q=vec2(az*.075+tC*.002,ez*.95+9.); q+=(nubeH(vec2(az*.22,ez*1.6))-.47)*vec2(.9,.55); float d=fb(q), de=smoothstep(mix(.47,.50,alba),mix(.545,.58,alba),d)*exp(-c2((ez-mix(5.4,3.4,alba))/mix(2.0,1.9,alba)))*(1.-.75*exp(-g/5.)*alba), pz=clamp((d-fb(q-vec2(0.,.30)))*3.5+.35,0.,1.);
          c=mix(c,mix(osc*mix(1.0,1.05,alba),mix(c*1.15,lit,.25),pz*.75),de*.82);
          c=mix(c,velo(),exp(-max(el,0.)/mix(3.4,1.6,alba))*(.5*bruma+.10)*(.6+.8*nubeH(vec2(n.x*5.+tC*.02,el*.5))));
          c*=mix(vec3(1.),mix(vec3(.62,.70,.95),vec3(.74,.61,.84),alba),smoothstep(12.,46.,g)); c+=aureola(n,g);
          c.b+=max(c.r-.85,0.)*.16; c.g-=max(c.r-.6,0.)*.05*c.g; return c; }`
  }

  cielo() {
    this.domo = new THREE.Mesh(new THREE.SphereGeometry(2000, 48, 24), new THREE.ShaderMaterial({
      uniforms: this.u, side: THREE.BackSide, depthWrite: false,
      vertexShader: 'varying vec3 d; varying vec4 vC; void main(){ d=position; gl_Position=vC=projectionMatrix*modelViewMatrix*vec4(position,1.); }',
      fragmentShader: `${RUIDO}${CIELO}${this.fino} varying vec3 d; varying vec4 vC;
        void main(){ vec3 n=normalize(d); float g=degrees(acos(clamp(dot(n,sol),-1.,1.))); vec3 c=cieloF(n,g);
          if(rayos>0.){ vec2 r=vec2(dot(n,normalize(cross(sol,vec3(0.,1.,0.)))),n.y-sol.y); float a=atan(r.y,r.x); c+=vec3(1.,.55,.25)*rayos*exp(-g/10.)*smoothstep(.45,.85,ruido(vec2(a*5.,tC*.13))*.6+ruido(vec2(a*13.+4.,tC*.21))*.4)*.32; }
          c+=vec3(1.,.72,.42)*16.*solF*(1.-smoothstep(.6,.95,g));
          // Filtro degradado también arriba: ahí van la barra y el violeta de la hora.
          c*=mix(vec3(1.),vec3(.09,.08,.17),smoothstep(.42,1.05,vC.y/vC.w)*(.45+.55*alba));
          gl_FragColor=vec4(min(c,vec3(30.)),1.); }`,
    }))
    this.domo.renderOrder = 10; this.domo.frustumCulled = false; this.escena.add(this.domo)
  }

  oceano() {
    // Abanico delante de la cámara, con anillos cada vez más separados: el detalle va donde se mira.
    const A = this.movil ? 84 : 168, R = this.movil ? 150 : 290, pos = new Float32Array((A + 1) * (R + 1) * 3), idx = []
    for (let i = 0, o = 0; i <= R; i++) { const r = 0.5 * Math.exp((i / R) * Math.log(3600)); for (let j = 0; j <= A; j++) { const a = (j / A - 0.5) * 122 * RAD; pos[o++] = Math.sin(a) * r; pos[o++] = r; pos[o++] = -Math.cos(a) * r } }
    for (let i = 0; i < R; i++) for (let j = 0; j < A; j++) { const s = i * (A + 1) + j, t = s + A + 1; idx.push(s, s + 1, t, t, s + 1, t + 1) }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setIndex(idx)
    const paso = Math.exp(Math.log(3600) / R) - 1
    this.agua = new THREE.Mesh(g, new THREE.ShaderMaterial({
      uniforms: this.u, side: THREE.DoubleSide,
      vertexShader: `${RUIDO}${CIELO}${this.fino}${OLAS} varying vec3 vW,vZ; varying float vH; varying vec4 vC;
        void main(){ vec4 w=modelMatrix*vec4(position.x,0.,position.z,1.); float z; vH=olas(w.xz,position.y*${paso.toFixed(4)}*1.6,z).x; w.y=vH; vW=w.xyz; gl_Position=vC=projectionMatrix*viewMatrix*w;
          // Color del horizonte en este rumbo: por ahí se funde el mar.
          vec3 hn=normalize(vec3(w.x-cameraPosition.x,0.,w.z-cameraPosition.z)+vec3(0.,.004*length(w.xz-cameraPosition.xz),0.)); float hg=degrees(acos(clamp(dot(hn,sol),-1.,1.))); vZ=mix(fondo(hn,vec2(0.)),velo(),.5*bruma+.10)*mix(vec3(1.),mix(vec3(.62,.70,.95),vec3(.74,.61,.84),alba),smoothstep(12.,46.,hg))+aureola(hn,hg); }`,
      fragmentShader: `${RUIDO}${CIELO}${this.fino}${OLAS} varying vec3 vW,vZ; varying float vH; varying vec4 vC;
        uniform float pxa,esc,luzM,nS; uniform vec4 gotas[${NG}],pie; uniform vec3 M,nP,nX,nY,nN,nL; uniform sampler2D mapa;
        // Ruido con su pendiente exacta: rizos finos sin diferencias finitas.
        vec2 riza(vec2 p){ vec2 i=floor(p),f=fract(p),u=f*f*(3.-2.*f),du=6.*f*(1.-f); float a=azar1(i),b=azar1(i+vec2(1.,0.)),c=azar1(i+vec2(0.,1.)),d=azar1(i+vec2(1.,1.)); return du*(vec2(b-a,c-a)+(a-b-c+d)*u.yx); }
        vec3 tinta(vec2 q){ float g=clamp(q.x*.46-q.y*.58+.5,0.,1.); return mix(mix(vec3(.55,.80,1.),vec3(.48,.50,.97),smoothstep(0.,.42,g)),vec3(.30,.14,.88),smoothstep(.42,.9,g)); }
        void main(){
          vec3 V=cameraPosition-vW; float dist=length(V); V/=dist; float alto=max(cameraPosition.y-vH,.4), px=max(dist*pxa,dist*dist/alto*pxa*.8), per;
          vec3 o=olas(vW.xz,px,per); vec2 g=o.yz, p=vW.xz-vec2(0.,desp);
          float ce=exp(-dist*.055), fi=mix(.0035,.085,mar);
          // Cada capa va girada y torcida por la anterior: sin eso se le ve la cuadrícula al ruido.
          const mat2 g1=mat2(.80,.60,-.60,.80), g2=mat2(.36,.93,-.93,.36), g3=mat2(-.55,.835,-.835,-.55); vec2 tw=p+g*.9+.35*vec2(sin(p.y*.9+tO*.3),sin(p.x*1.1-tO*.4));
          g+=(riza(g1*tw*1.7+vec2(tO*.5,tO*.3))*g1*(1.-.6*mar)+riza(g2*tw*4.1+vec2(-tO*.7,tO*.9))*g2*.8*ce+riza(g3*(tw+g*.3)*9.7+vec2(tO*1.3,-tO))*g3*.75*ce*ce)*fi*(1.-smoothstep(20.,90.,dist)); per+=fi*fi*.35*(1.-ce);
          float an=0.; for(int i=0;i<${NG};i++){ vec4 q=gotas[i]; float s=tO-q.z; if(s<0.||s>9.) continue; vec2 d=vW.xz-q.xy; float r=length(d)+1e-4,Q=1.15*pow(s,.80),w=.22+.34*s,e=exp(-c2((r-Q)/w))*exp(-s/2.6)*q.w; g+=d/r*cos((r-Q)*17./(1.+s*.22))*e*.20; an+=e; }
          vec3 N=normalize(vec3(-g.x,1.,-g.y)); float sg=sqrt(per), NV=max(dot(N,V),.015);
          float F=.02+.98*pow(1.-NV,5.*exp(-2.69*sg))/(1.+22.7*pow(sg,1.5));
          vec3 R=reflect(-V,N); R.y=abs(R.y); R=normalize(R+vec3(0.,sg*.9,0.)); float bor=clamp(log2(1.+sg*170.),0.,5.);
          float gs=degrees(acos(clamp(dot(R,sol),-1.,1.))), es0=smoothstep(.02,.35,mar); vec3 c=vec3(0.);
          if(es0>0.) c+=(mix(cieloL(R,max(bor,3.)),velo(),exp(-degrees(asin(R.y))/1.6)*.5*bruma)*mix(vec3(1.),vec3(.74,.61,.84),smoothstep(12.,46.,gs))+aureola(R,gs+sg*20.)*.55)*es0;
          if(es0<1.) c+=cieloF(R,gs)*(1.-es0);          // agua quieta: espejo del cielo entero
          c*=F;
          // Cuerpo del agua: verde azulado, y más claro donde la luz atraviesa la cresta.
          float contra=pow(max(dot(-V,normalize(vec3(sol.x,.05,sol.z))),0.),6.), cr=smoothstep(.1,1.3,vH+.35*length(g));
          vec3 cuerpo=mix(vec3(.0022,.0034,.0085),vec3(.0045,.034,.052),alba); c+=cuerpo*(1.-F)*(.75+.5*N.y*N.y);
          c+=vec3(.035,.125,.115)*alba*mar*cr*contra*.55*(1.-F);
          // Sol en el agua: cada píxel es un manojo de facetas; brillan las que apuntan al medio vector.
          vec3 H=normalize(V+sol); vec2 ze=H.xz/max(H.y,.05)+g; float s2=2.*(per+mix(.00025,.0022,mar)); float D=exp(-dot(ze,ze)/s2)/(3.1416*s2);
          float chis=D*(.02+.98*pow(1.-max(dot(H,V),0.),5.))*.05/max(H.y*H.y*H.y*H.y,.05)*mix(1.,.20/max(V.y,.05),mar);
          vec2 y=vC.xy/vC.w; float pi=1.-smoothstep(pie.y,pie.x,y.y);
          c+=vec3(1.,.56,.24)*solF*min(chis,7.)*(1.+1.2*smoothstep(.5,1.,luzM))*mix(1.,pie.w,pi);
          // Espuma leve en las crestas más empinadas.
          float es=smoothstep(.62,1.25,vH*.55+length(g)*1.15)*smoothstep(.40,.62,nubeH(p*1.7+g)*.45+(1.-abs(nubeH(p*6.3+g*2.)-.47)*7.)*.35*smoothstep(.35,.6,nubeH(p*21.)))*mar*exp(-dist*.02); c=mix(c,mix(vec3(.05,.06,.09),vec3(.46,.33,.30),alba)*(.7+.5*contra),es*.30);
          // La marca se refleja: el rayo reflejado cruza su plano y se difumina con la aspereza.
          if(luzM>.002&&R.z<-.02){ vec3 q=(vW+R*((M.z-vW.z)/R.z)-M)/esc; float r=length(q.xy)+1e-3, k4=2.*abs(q.x*q.y)/(r*r), b=.03+sg*4.2+.10*mar; float a=smoothstep(.44-b,.44+b,r)*(1.-smoothstep(mix(.70,.50,k4)-b,mix(.70,.50,k4)+b,r)); c+=tinta(clamp(q.xy,-1.,1.))*a*luzM*(F*2.1+.03)*mix(1.,.22,pi);
            vec2 z=(vW.xz-M.xz)/esc; c+=vec3(.16,.13,.62)*luzM*.85*exp(-z.x*z.x*.8-abs(z.y)*.42)*(F+.05); }
          // La nota se refleja: rayo contra el papel.
          float de=dot(R,nN), k=dot(nP-vW,nN)/(abs(de)<1e-4?1e-4:de); if(k>0.&&nS>.01){ vec3 q=vW+R*k-nP; vec2 w=vec2(dot(q,nX),dot(q,nY))/nS; float s=.012+k*.02, a=(1.-smoothstep(.5-s,.5+s,abs(w.x)))*(1.-smoothstep(.5-s,.5+s,abs(w.y))); vec3 t=textureLod(mapa,((clamp(w,-.5,.5)+.5)*.985+.0075+3.)/4.,1.5+k*2.).rgb; c=mix(c,t*nL*F*1.05,a); }
          c+=mix(vec3(.25,.17,.22),vec3(.8,.42,.24),alba)*an*an*.012;
          // Bruma hasta el horizonte, y filtro degradado: el pie de la foto queda en sombra para el texto.
          c=mix(vZ*mix(.94,.78,mar),c,exp(-dist*mix(.012,.0036,mar)));
          c*=mix(1.,pie.z,pi);
          gl_FragColor=vec4(min(max(c,0.),vec3(20.)),1.); }`,
    }))
    this.agua.frustumCulled = false; this.escena.add(this.agua)
  }

  /** La nota de «¡Cumple de mamá!»: una sola, con malla fina para que el papel se curve. */
  nota() {
    this.hoja = new THREE.Mesh(new THREE.PlaneGeometry(1, 1, 16, 16), new THREE.ShaderMaterial({
      uniforms: { ...this.u, cu: { value: new THREE.Vector2() } }, side: THREE.DoubleSide,
      vertexShader: `uniform vec2 cu; varying vec2 vUv; varying vec3 vN,vW; void main(){ vUv=((uv)*.985+.0075+3.)/4.; vec3 p=position; float y=.5-p.y; p.z+=cu.x*y*y+cu.y*p.x*y-.16*p.x*p.x+.10*p.y*p.y; vec3 n=normalize(vec3(-cu.y*y+.32*p.x,2.*cu.x*y+cu.y*p.x-.2*p.y,1.)); vN=normalize(mat3(modelMatrix)*n); vec4 w=modelMatrix*vec4(p,1.); vW=w.xyz; gl_Position=projectionMatrix*viewMatrix*w; }`,
      fragmentShader: `uniform sampler2D mapa; uniform vec3 nL,sol; uniform float solF; varying vec2 vUv; varying vec3 vN,vW; void main(){ vec3 V=normalize(cameraPosition-vW), n=normalize(vN); float l=gl_FrontFacing?1.:-1.; n*=l; vec3 t=texture2D(mapa,vUv).rgb; if(l<0.) t=mix(vec3(.74,.73,.72),texture2D(mapa,vUv).rgb,.18);
          float k=max(dot(n,normalize(vec3(-.45,.75,.8))),0.); vec3 c=t*nL*(.34+.95*k)+t*t*vec3(1.,.5,.22)*solF*(max(dot(n,sol),0.)*1.3+max(-dot(n,sol),0.)*.5); c+=vec3(.10,.07,.12)*nL*pow(1.-abs(dot(n,V)),3.); gl_FragColor=vec4(c,1.); }`,
    }))
    this.hoja.rotation.order = 'YXZ'; this.hoja.frustumCulled = false; this.escena.add(this.hoja)
  }

  /** Notas que se pliegan en pájaros. La hoja va en rombo: pico, cola y puntas de ala son sus cuatro esquinas. */
  aves() {
    const N = this.movil ? 210 : 460, r = azar(12), nor = () => Math.sqrt(-2 * Math.log(r() + 1e-6)) * Math.cos(TAU * r())
    // [x, z] en la hoja → [x, y, z] del ave; z negativo es adelante.
    const eje = [[0, -0.707, 0, 0.13, -0.64], [0, -0.3, 0, 0.085, -0.32], [0, 0, 0, 0.055, 0], [0, 0.3, 0, 0.05, 0.24], [0, 0.707, 0, 0.14, 0.68]]
    const lado = [[0.354, -0.354, 0.035, -0.05, -0.27], [0.53, -0.177, 0.34, 0.05, -0.15], [0.707, 0, 0.94, 0.05, 0.16], [0.53, 0.177, 0.32, 0.05, 0.12], [0.354, 0.354, 0.03, -0.07, 0.2]]
    const P = [...eje, ...lado, ...lado.map((q) => [-q[0], q[1], -q[2], q[3], q[4]])], tri = [[0, 5, 1], [1, 5, 2], [2, 5, 6], [2, 6, 8], [6, 7, 8], [2, 8, 9], [2, 9, 3], [3, 9, 4]]
    const base = new THREE.InstancedBufferGeometry(); base.instanceCount = N
    base.setAttribute('position', new THREE.Float32BufferAttribute(P.flatMap((q) => [q[0], 0, q[1]]), 3)); base.setAttribute('ave', new THREE.Float32BufferAttribute(P.flatMap((q) => q.slice(2)), 3))
    base.setIndex([...tri.flat(), ...tri.flatMap(([a, b, c]) => [a, c, b].map((i) => (i > 4 ? i + 5 : i)))])
    const F = { a: [], b: [], c: [], d: [] }
    for (let i = 0; i < N; i++) {
      const z = 4 + 62 * r() ** 1.25, cerca = i < N * 0.09, q = (r() * 2 - 1)
      F.a.push(q * (2.2 + z * 0.52), 2 - z, r() * 0.62, 0.62 * (0.75 + 0.5 * r()))
      // Bandada: casi todos por delante y por encima; unos pocos salen desde detrás de la cámara y la rozan.
      cerca ? F.b.push((r() < 0.5 ? -1 : 1) * (0.9 + 2.6 * r()), 1.6 + 2.8 * r(), 2 + 13 * r(), 2.5 + 3 * r()) : F.b.push(nor() * 6.5, 2.7 + Math.abs(nor()) * 4.2, 14 - 52 * r(), 1 + 5 * r())
      F.c.push(Math.floor(r() * 15), r() * TAU, 5.2 + 2.4 * r(), 0.5 + 0.38 * r()); F.d.push(r(), r(), r(), r())
    }
    for (const k in F) base.setAttribute(k, new THREE.InstancedBufferAttribute(new Float32Array(F[k]), 4))
    const w = this.w = { nace: { value: 0 }, q: { value: 0 }, junta: { value: 0 }, suelta: { value: 0 }, giro: { value: 0 }, avance: { value: 9 }, cam: { value: new V3() }, punt: { value: this.pun }, empuje: { value: 0 }, ancho: { value: 1 } }
    this.banda = new THREE.Mesh(base, new THREE.ShaderMaterial({
      uniforms: { ...this.u, ...w }, side: THREE.DoubleSide,
      vertexShader: `attribute vec3 ave; attribute vec4 a,b,c,d; uniform float tC,nace,q,junta,suelta,giro,avance,esc,empuje,ancho; uniform vec3 M,cam; uniform vec2 punt; varying vec2 vUv; varying vec3 vW;
        float s01(float x){ x=clamp(x,0.,1.); return x*x*(3.-2.*x); }
        float sup(float co,float si,float A,float B,float n){ return pow(pow(abs(co/A),n)+pow(abs(si/B),n),-1./n); }
        vec3 rot(vec3 v,vec3 k,float an){ float co=cos(an),s=sin(an); return v*co+cross(k,v)*s+k*dot(k,v)*(1.-co); }
        float kA,kC,kJ,kD;
        vec3 sitio(float T){
          // Nace del agua y sube en espiral hasta su lugar en la bandada.
          vec3 B=vec3(cam.x+b.x+.6*sin(T*.9+c.y),b.y+.45*sin(T*1.2+c.y*1.7),cam.z+b.z-b.w*q+1.4*sin(T*.37+c.y*3.));
          vec3 P=mix(vec3(a.x,0.,a.y),B,s01(kA)*kA); P.y=mix(-.6,B.y,s01(kA*1.1)); P.xz+=1.3*sin(kA*3.1416)*vec2(cos(kA*6.+c.y+T*.3),sin(kA*6.+c.y+T*.3));
          if(kC>0.){ // Remolino alrededor del sol que se cierra sobre los dos lazos de la marca.
            float R=.85+1.75*d.z, br=floor(d.x*3.)/3.+(fract(d.x*3.)-.5)*.13, th=mix(br,d.x,kJ)*6.28318+giro+T*(.30-.05*d.z)-(1.-kJ)*log(R)*2.6, co=cos(th), si=sin(th), v=.25+.5*d.w;
            vec2 l=vec2(co,si)*mix(sup(co,si,.441,.459,1.42),sup(co,si,.448,.706,1.84),v); l=fract(d.y*7.)<.5?l:vec2(-l.y,l.x);
            vec3 C=M+vec3(mix(vec2(co*1.15,si*.92)*R,l,kJ)*esc,(d.w-.5)*esc*.9*(1.-kJ)+esc*.06); C.y=max(C.y,2.+4.*d.w); P=mix(P,C,kC); }
          if(kD>0.){ // Libres: unos orbitan la marca y otros cruzan entre ella y nosotros.
            float s=d.y<.5?-1.:1.; vec3 D;
            if(d.z<.17){ float z=mix(17.,64.,d.w), W=z*1.5*ancho+10.; D=vec3((fract(d.x*7.+s*T*(3.4+3.*d.x)/W)-.5)*W,cam.y+z*(.085+.20*fract(d.x*31.))+.05*z*sin(T*.35+c.y),cam.z-z+.12*z*sin(T*.23+c.y)); }
            else { float R=esc*(1.05+2.5*pow(d.w,1.3)), an=d.x*6.28318+s*T*(.17-.018*R/esc); D=M+vec3(cos(an)*R*1.5*mix(.55,1.,ancho),esc*(-.62+2.*d.y*d.y+.2*d.x)+.22*esc*sin(an*2.+c.y),sin(an)*R); D.y=max(D.y,3.); }
            P=mix(P,D,kD); }
          return P; }
        void main(){
          kA=clamp((nace-a.z)/.38,0.,1.); kC=s01((junta-d.y*.34)/.36); kJ=s01((junta-.46-d.y*.12)/.40); kD=s01((suelta-d.x*.45)/.55);
          vec3 P=sitio(tC), vel=(sitio(tC+.12)-P)/.12; vel.z-=avance*mix(1.-kC,.62,kD); float pl=s01((kA-.32)/.42);
          // El puntero abre un hueco en la bandada.
          vec4 cl=projectionMatrix*viewMatrix*vec4(P,1.); vec2 dl=(cl.xy/max(cl.w,.1)-punt)*vec2(projectionMatrix[1][1]/projectionMatrix[0][0],1.); float r=length(dl); vec3 X=vec3(viewMatrix[0][0],viewMatrix[1][0],viewMatrix[2][0]),Y=vec3(viewMatrix[0][1],viewMatrix[1][1],viewMatrix[2][1]);
          P+=(X*dl.x+Y*dl.y)/(r+.02)*exp(-r*r*14.)*empuje*max(cl.w,1.)*.10;
          // Rumbo de vuelo, con alabeo; la hoja suelta gira a su aire.
          vec3 f=normalize(vel+vec3(0.,0.,-1e-3)), ri=normalize(cross(f,vec3(0.,1.,0.))), up=cross(ri,f); float al=.5*sin(tC*1.1+c.y+1.2)*(1.-.5*kD); vec3 r2=ri*cos(al)+up*sin(al), u2=up*cos(al)-ri*sin(al);
          vec3 ej=normalize(vec3(sin(c.y),.6,cos(c.y*1.7))); float w=c.y+tC*(.7+c.w)+kA*5.; vec3 f0=rot(vec3(0.,.6,-.8),ej,w), r0=rot(vec3(1.,0.,0.),ej,w);
          vec3 fx=normalize(mix(f0,f,pl)), rx=mix(r0,r2,pl); rx=normalize(rx-fx*dot(rx,fx)); vec3 ux=cross(rx,fx); if(pl>.99) ux=u2;
          // Aleteo en dos tramos: el codo manda y la punta lo sigue tarde; a ratos planea.
          float pla=.30+.70*clamp(sin(tC*.9+c.y*2.)*1.6+.7,0.,1.), A1=c.w*pla*sin(c.z*tC+c.y)+.16, A2=.6*c.w*pla*sin(c.z*tC+c.y-.95), sg=sign(ave.x), x=abs(ave.x); vec3 m=ave;
          if(x>.1){ float e=min(x,.33), t2=max(x-.33,0.); m.x=sg*(e*cos(A1)+t2*cos(A1+A2)); m.y=ave.y+e*sin(A1)+t2*sin(A1+A2); }
          vec3 h=position; h.y+=.10*sin(c.y+tC*2.+position.x*3.)*(abs(position.x)+abs(position.z)); h=mix(h,m,pl); h.y+=sin(pl*3.1416)*abs(position.x)*.55;
          float s=a.w*smoothstep(0.,.10,kA)*mix(1.,2.5,kC)*mix(1.,.62,kD)*smoothstep(.35,1.4,cl.w); vec4 W=vec4(P+(rx*h.x+ux*h.y-fx*h.z)*s,1.); vW=W.xyz;
          vec2 g=vec2(position.x-position.z,-position.x-position.z)*.7071+.5; vUv=(clamp(g,0.,1.)*.985+.0075+vec2(mod(c.x,4.),floor(c.x/4.)))/4.;
          gl_Position=projectionMatrix*viewMatrix*W; }`,
      fragmentShader: `uniform sampler2D mapa; uniform vec3 sol; uniform float alba,solF; varying vec2 vUv; varying vec3 vW;
        void main(){ vec3 V=cameraPosition-vW; float dist=length(V); V/=dist; vec3 n=normalize(cross(dFdx(vW),dFdy(vW))); n*=sign(dot(n,V)+1e-5);
          vec3 t=texture2D(mapa,vUv).rgb; if(!gl_FrontFacing) t=mix(vec3(.74,.73,.71),t,.3);
          float a=max(dot(n,sol),0.), b=max(-dot(n,sol),0.);
          vec3 c=t*(mix(vec3(.23,.22,.29),vec3(.135,.10,.16),smoothstep(.0,.6,alba))*(.55+.6*max(n.y,0.)+.25*max(n.z,0.))+vec3(1.,.55,.26)*solF*(a*.95+b*b*.34*t));
          c=mix(mix(vec3(.08,.05,.10),vec3(.36,.15,.12),alba),c,exp(-dist*.0022)); gl_FragColor=vec4(c,1.); }`,
    }))
    this.banda.frustumCulled = false; this.escena.add(this.banda)
  }

  gota(x, z, f, t) { this.gotas[this.ig++ % NG].set(x, z, t, f) }

  tick({ p, e, t, dt, px, py, pv, asp, vertical, movil }) {
    const u = this.u, w = this.w, c = this.camara, vert = vertical ? 1 : 0
    const mar = suave(0.245, 0.36, p), vuela = ventana(0.27, 0.36, 0.56, 0.72, p), fin = suave(0.62, 0.82, p), letra = suave(0.59, 0.67, p), entrada = sale(e, 2)
    // Cámara: quieta sobre el espejo, rasante en el vuelo y serena al final.
    const fov = curva([[0, 36], [0.23, 35], [0.33, 50], [0.5, 50], [0.62, 42], [0.8, 36], [1, 35]], p) + vert * curva([[0, 4], [0.24, 4], [0.34, 8], [0.55, 8], [0.7, 3], [0.85, 5]], p)
    const cx0 = curva([[0.22, 0], [0.34, 0.9], [0.46, -1.4], [0.58, 0.6], [0.7, 0]], p), cy0 = curva([[0, 0.86], [0.23, 0.8], [0.3, 1.5], [0.36, 2.5], [0.47, 2.7], [0.58, 4.4], [0.72, 4.6], [1, 4.2]], p)
    const cz0 = curva([[0, 3.6], [0.12, 3.35], [0.235, 2.9], [0.29, -1.5], [0.36, -16], [0.46, -50], [0.56, -92], [0.68, -132], [0.8, -148], [1, ZM + FIN]], p) + vert * 1.5 * (1 - suave(0.24, 0.4, p)) + 1.1 * (1 - entrada)
    this.desp += dt * (vuela * 8.5 + 0.5 * mar)
    u.tO.value = t; u.desp.value = this.desp; u.mar.value = mar
    this.sub = seguir(this.sub, altura(this.O, cx0, cz0 - 2.5, t, this.desp) * mar, 0.28, dt)
    const cal = 0.02 * Math.sin(t * 0.55) * (1 - mar) + 0.10 * Math.sin(t * 0.42) * fin
    c.position.set(cx0 + px * mez(0.16, 1.6, mar), cy0 + cal + this.sub * mez(0.85, 0.35, fin) + py * mez(0.08, 0.7, mar), cz0)
    c.fov = fov; c.updateProjectionMatrix(); const tg = Math.tan((fov * RAD) / 2)
    const hz = curva([[0, 0.13], [0.23, 0.12], [0.33, -0.10], [0.5, -0.06], [0.62, -0.10], [0.8, -0.05], [1, -0.04]], p) + vert * curva([[0, 0.02], [0.25, 0.02], [0.35, 0.1], [0.56, 0.1], [0.8, 0.05]], p)
    c.rotation.set(-Math.atan(hz * tg) + py * 0.012, -px * mez(0.018, 0.03, mar) + curva([[0.24, 0], [0.34, -0.05], [0.46, 0.05], [0.6, 0]], p), curva([[0.235, 0], [0.32, -0.13], [0.45, 0.12], [0.56, -0.07], [0.68, 0]], p) + vuela * 0.02 * Math.sin(t * 0.7) - px * 0.02 * vuela)
    // Marca y sol: el sol sigue siempre al centro del hueco, también cuando el puntero mueve la cámara.
    this.M.set(0, cy0 + (cz0 - ZM) * Math.tan(ELS * RAD), ZM)
    const el = curva([[0.2, -2.2], [0.255, -0.6], [0.3, 2.2], [0.36, 5.2], [0.46, 7.2], [0.58, ELS]], p) * RAD, sigue = suave(0.5, 0.62, p), d = this.dir.copy(this.M).sub(c.position).normalize(), s = u.sol.value
    s.set(0, Math.sin(el), -Math.cos(el)).lerp(d, sigue).normalize(); u.elS.value = Math.asin(s.y) / RAD; u.azS.value = Math.atan2(-s.z, s.x) - Math.PI / 2
    const alba = entra(tramo(0.215, 0.335, p), 1.7), golpe = Math.exp(-(((p - 0.30) / 0.032) ** 2))
    u.alba.value = alba; u.luzC.value = 0.50 + 0.28 * golpe + 0.11 * fin; u.solF.value = suave(0.235, 0.3, p) * (1 + 0.7 * golpe); u.bruma.value = mez(1, 0.25, mar); u.rayos.value = 0.35 * suave(0.27, 0.34, p) + 0.5 * fin; u.tC.value = t
    // La nota cae meciéndose y toca el agua; el anillo nace ahí. Al despertar el mar, se va con el viento.
    const q = tramo(-0.02, 0.105, p + 0.02 * (e - 1)), sw = (1 - q) ** 0.7, va = entra(tramo(0.228, 0.285, p), 1.6), h = this.hoja, bob = Math.sin(t * 1.1) * 0.012 * q
    h.visible = p < 0.29
    h.position.set(0.02 + 0.46 * sw * Math.sin(t * 1.15 + 0.6) + va * 1.6, 0.15 + 1.75 * (1 - q) ** 1.15 + bob + va * 3.4, -2.75 - va * 3)
    h.rotation.set(-Math.PI / 2 + 0.52 + 0.30 * sw * Math.cos(t * 1.15 + 0.6) + 0.02 * Math.sin(t * 0.9) + va * 2.2, 0.14 + 0.05 * Math.sin(t * 0.31), 0.5 * sw * Math.sin(t * 1.15 + 1.8) + 0.02 * Math.sin(t * 0.7) + va * 1.4)
    h.scale.setScalar(0.8); h.material.uniforms.cu.value.set(-0.10 - 0.16 * sw * Math.sin(t * 1.4), 0.10 + 0.2 * sw * Math.cos(t * 1.15)); h.updateMatrixWorld()
    const m = h.matrixWorld.elements; u.nP.value.copy(h.position); u.nX.value.set(m[0], m[1], m[2]).normalize(); u.nY.value.set(m[4], m[5], m[6]).normalize(); u.nN.value.set(m[8], m[9], m[10]).normalize(); u.nS.value = h.visible ? 0.8 : 0
    u.nL.value.set(0.40, 0.41, 0.52).multiplyScalar(mez(0.85, 1, alba))
    if (q >= 0.985 && !this.toco) { this.toco = true; this.gota(h.position.x, h.position.z + 0.1, 1.25, t); this.gota(h.position.x, h.position.z + 0.1, 0.5, t + 0.45); this.otra = t + 3.6 } else if (q < 0.9) this.toco = false
    if (this.toco && t > this.otra && p < 0.25) { this.otra = t + 3.4; this.gota(h.position.x, h.position.z + 0.1, 0.5, t) }
    // Bandada
    this.giro += dt * 0.12
    w.nace.value = tramo(0.238, 0.375, p); w.q.value = tramo(0.27, 0.62, p) * 11; w.junta.value = tramo(0.515, 0.665, p); w.suelta.value = tramo(0.665, 0.80, p)
    w.giro.value = this.giro + suave(0.52, 0.72, p) * 5; w.avance.value = 9; w.cam.value.set(cx0, cy0, cz0); w.ancho.value = lim(asp / 1.6, 0.42, 1.25); this.banda.visible = p > 0.238
    this.pun.set(px, py); w.empuje.value = seguir(w.empuje.value, movil ? 0 : (0.5 + Math.min(pv, 1) * 0.9) * mar, 0.3, dt)
    // La marca nace dibujada por la luz mientras la bandada pasa por sus lazos.
    const dib = entraSale(tramo(0.595, 0.725, p)), k = this.marca, nace = rebote(tramo(0.71, 0.80, p))
    k.grupo.visible = dib > 0.001; k.u.cabeza.value = dib >= 1 ? 2 : dib * 1.06 - 0.02; k.u.tm.value = t; k.u.glow.value = mez(0.7, 0.92, nace) + 1.0 * Math.exp(-(((p - 0.725) / 0.016) ** 2)) + 0.06 * Math.sin(t * 0.9)
    k.grupo.position.copy(this.M); k.grupo.position.y += 0.25 * Math.sin(t * 0.6); k.grupo.rotation.set(-py * 0.10, px * 0.22 + 0.10 * Math.sin(t * 0.31) + (1 - sale(tramo(0.6, 0.82, p))) * -0.7, 0.03 * Math.sin(t * 0.23))
    u.luzM.value = dib * k.u.glow.value
    // Mar y domo siguen a la cámara.
    this.domo.position.copy(c.position); this.agua.position.set(c.position.x, 0, c.position.z); this.agua.rotation.y = c.rotation.y
    this.r.getDrawingBufferSize(this.tam); u.pxa.value = (2 * tg) / Math.max(this.tam.y, 400)
    // Filtro degradado del pie: [empieza, termina, luz al pie, brillo del sol al pie].
    u.pie.value.set(hz - mez(mez(0.06, 0.10, mar), 0.15, letra), mez(mez(-0.75, -0.42, mar), hz - 0.31, letra), mez(mez(0.72, 0.42, mar), 0.27, letra), mez(0.2, 0.03, letra))
    const v = this.mira; v.expo = suave(0, 1, e) * (1 + 0.35 * golpe); v.brillo = mez(0.13, 0.085, alba) + 0.06 * golpe; v.raya = mez(0.05, 0.10, alba) + 0.12 * golpe; v.vineta = mez(0.42, 0.34, mar) - 0.07 * fin; v.ca = 0.0005 + 0.0003 * vuela
  }
}
