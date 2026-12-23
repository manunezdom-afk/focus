// Ciudad: el mes visto como una ciudad de noche. Cada bloque es una actividad; hacia el horizonte pasan los días.
// Al bajar se vuela por la avenida del «Entrenar 18:00», Focus nota que se repite y la fila entera se enciende.
import * as THREE from 'three'
import { Polvo, rotulo } from '../piezas.js'
import { RUIDO, TECHO, azar, encuadre, entra, entraSale, mez, sale, seguir, suave, tramo } from '../util.js'

const G = 1.16, N = 21, NF = 64, OFF = 3                        // paso entre días, días encendidos, filas en la textura de luz
const HW = 0.92, HH = 0.34, HD = 0.64                           // bloque de la costumbre
const colX = (c) => Math.sign(c) * (1.52 + (Math.abs(c) - 1) * G + Math.floor((Math.abs(c) - 1) / 5) * 0.55)
const cuando = (k) => (k <= 0 ? -1 : 0.33 + 0.405 * (k / N) ** 0.62) // en qué p se enciende el día k: primero de a uno, después en cascada
const SUMA = { transparent: true, depthWrite: false, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor, blendSrcAlpha: THREE.ZeroFactor, blendDstAlpha: THREE.OneFactor }

/** Caja con cantos biselados: c dice la esquina y normal la cara. El tamaño lo pone el shader y el bisel no se estira. */
function caja() {
  const c = [], n = [], idx = [], id = (sx, sy, sz, e) => ((sx > 0) * 4 + (sy > 0) * 2 + (sz > 0)) * 3 + e
  for (const x of [-1, 1]) for (const y of [-1, 1]) for (const z of [-1, 1]) for (let e = 0; e < 3; e++) { c.push(x, y, z); n.push(e === 0 ? x : 0, e === 1 ? y : 0, e === 2 ? z : 0) }
  const P = (i) => new THREE.Vector3(c[i * 3] * 0.8 + n[i * 3] * 0.2, c[i * 3 + 1] * 0.8 + n[i * 3 + 1] * 0.2, c[i * 3 + 2] * 0.8 + n[i * 3 + 2] * 0.2)
  const tri = (a, b, d) => { const A = P(a), B = P(b), D = P(d), m = A.clone().add(B).add(D); B.sub(A).cross(D.sub(A)).dot(m) > 0 ? idx.push(a, b, d) : idx.push(a, d, b) }
  const cua = (a, b, d, e) => { tri(a, b, d); tri(b, e, d) }
  for (const s of [-1, 1]) { cua(id(s, -1, -1, 0), id(s, 1, -1, 0), id(s, -1, 1, 0), id(s, 1, 1, 0)); cua(id(-1, s, -1, 1), id(1, s, -1, 1), id(-1, s, 1, 1), id(1, s, 1, 1)); cua(id(-1, -1, s, 2), id(1, -1, s, 2), id(-1, 1, s, 2), id(1, 1, s, 2)) }
  for (const a of [-1, 1]) for (const b of [-1, 1]) { cua(id(a, b, -1, 0), id(a, b, -1, 1), id(a, b, 1, 0), id(a, b, 1, 1)); cua(id(a, -1, b, 0), id(a, -1, b, 2), id(a, 1, b, 0), id(a, 1, b, 2)); cua(id(-1, a, b, 1), id(-1, a, b, 2), id(1, a, b, 1), id(1, a, b, 2)); for (const d of [-1, 1]) tri(id(a, b, d, 0), id(a, b, d, 1), id(a, b, d, 2)) }
  return { c: new THREE.Float32BufferAttribute(c, 3), n: new THREE.Float32BufferAttribute(n, 3), idx }
}

// Lo que comparten bloques, piso, cielo y haces: la luz de la fila, la niebla y la sombra detrás del texto.
const COMUN = /* glsl */ `
uniform sampler2D filas; uniform vec2 res; uniform vec4 zona; uniform float velo,dens,avance,alto; uniform vec4 golpes[7];
const vec3 LAV=vec3(.66,.52,1.);
vec4 fila(float z){ return texture2D(filas,vec2((-z/${G.toFixed(2)}+${(OFF + 0.5).toFixed(1)})/${NF}.,.5)); }
vec3 cielo(vec3 d){ float y=abs(d.y), f=max(0.,-d.z); vec3 c=vec3(.0009,.0014,.0038);
  c+=vec3(.0065,.0125,.044)*exp(-y*8.)*(.3+.7*f*f); c+=vec3(.05,.034,.14)*exp(-y*y*90.-y*5.)*pow(f,34.)*avance; return c; }
float sombra(){ vec2 q=(gl_FragCoord.xy/res*2.-1.-zona.xy)/zona.zw; return 1.-velo*(1.-smoothstep(.45,1.15,length(q))); }
float onda(vec2 p){ float s=0.; for(int i=0;i<7;i++){ vec4 g=golpes[i]; if(g.w<.01) continue; float r=length(p-g.xy)-g.z; s+=g.w*exp(-r*r*5.); } return s; }`

const VERT = /* glsl */ `
attribute vec3 c; attribute vec4 a,b,v,k; uniform vec3 ro,rd; uniform float toca; varying vec3 vW,vN,vL; varying vec4 vV; varying vec3 vH; varying vec4 vK; varying vec3 vCol; varying float vT;
uniform sampler2D filas;
void main(){
  vec3 hd=vec3(b.x,a.w,b.y)*.5; float bi=min(.027,hd.y*.45); vec3 p=c*(hd-bi)+normal*bi;
  vec3 C=vec3(a.x,a.y+hd.y,a.z); vW=C+p; vN=normal; vL=p; vH=hd; vV=v;
  // El puntero alumbra los bloques que quedan cerca de su rayo.
  vec3 q=C-ro; float s=dot(q,rd), d=length(q-rd*s), r=.35+.075*s; float pu=s>0.?toca*exp(-d*d/(r*r))*exp(-s*.05):0.;
  float h=b.z; vCol=h<.45?mix(vec3(.10,.22,.92),vec3(.20,.36,1.),h/.45):h<.72?mix(vec3(.20,.36,1.),vec3(.36,.20,.95),(h-.45)/.27):mix(vec3(.36,.20,.95),vec3(.82,.30,.56),(h-.72)/.28);
  vK=vec4(k.x,k.y,b.w,pu); vT=k.z;
  vec4 w=vec4(vW,1.);
  #ifdef ESPEJO
  w.y=-w.y;
  #endif
  gl_Position=projectionMatrix*viewMatrix*w; }`

const FRAG = /* glsl */ `
${COMUN}${TECHO}
varying vec3 vW,vN,vL; varying vec4 vV; varying vec3 vH; varying vec4 vK; varying vec3 vCol; varying float vT; uniform sampler2D rot; uniform vec2 rotT; uniform vec3 ojo; uniform float pxa;
// Estudio: franja clara al fondo, panel azul a la izquierda y violeta a la derecha. s: qué tan difuso se ve.
vec3 luces(vec3 R,float s,float lejos){
  float fr=smoothstep(.045+s,.0,abs(R.y-.235))*smoothstep(-.35,-.6,R.z)*(1.-.5*smoothstep(.2,.8,abs(R.x)));
  float iz=smoothstep(-.5+s,-.62-s,R.x)*smoothstep(-.02-s,.04+s,R.y)*smoothstep(.85+s,.6-s,R.y), de=smoothstep(.55-s,.68+s,R.x)*smoothstep(-.02-s,.04+s,R.y)*smoothstep(.8+s,.5-s,R.y);
  return (vec3(.72,.84,1.)*fr*4.5*lejos+vec3(.22,.38,1.)*iz*1.5+vec3(.50,.22,1.)*de*1.5)/(1.+s*2.); }
void main(){
  vec3 V=ojo-vW; float dist=length(V); V/=dist; vec3 n=normalize(vN), an=abs(n); float nv=clamp(dot(n,V),0.,1.);
  bool lx=an.x>an.z; float H=lx?(n.x>0.?vV.x:vV.y):(n.z>0.?vV.z:vV.w), hueco=lx?.26:.38;
  float arr=smoothstep(.45,.8,n.y), kk=max(H-vW.y,0.)/hueco, ao=mix(1.-.93*kk/sqrt(1.+kk*kk),1.,arr); ao*=mix(.55,1.,smoothstep(0.,.5,vW.y));
  // Reflejo: el vecino tapa el cielo si está delante.
  vec3 R=reflect(-V,n); float q=hueco/max(lx?abs(R.x):abs(R.z),.02), yh=vW.y+R.y*q, libre=mix(smoothstep(-.10,.12,yh-H),1.,arr);
  float F=.045+.62*pow(1.-nv,5.);
  float cabe=smoothstep(.5,2.6,.027/(dist*pxa)); float canto=smoothstep(.015,.2,1.-max(an.x,max(an.y,an.z)))*mix(.25,1.,cabe), lejos=exp(-dist*.055), roce=mix(1.,smoothstep(.05,.4,nv),canto);
  vec3 capa=luces(R,.02,lejos)*F+luces(R,.28,lejos)*(.04+.4*F); capa*=libre*roce; capa+=cielo(R)*F*libre*1.4;
  float propio=step(0.,vK.x); vec4 fz=fila(vW.z);
  // Cuerpo de vidrio satinado: la luz se junta en los bordes de arriba y de abajo, y se adivina la arista de atrás.
  float u=vL.y/vH.y, borde=pow(min(abs(u),1.),5.); vec3 T=refract(-V,n,.68); vec3 sT=vec3(T.x<0.?-1.:1.,T.y<0.?-1.:1.,T.z<0.?-1.:1.), te=(sT*vH-vL)/(T+sT*1e-3); float tm=max(min(te.x,min(te.y,te.z)),0.);
  vec3 dq=vH-abs(vL+T*tm); float a1=min(dq.x,min(dq.y,dq.z)), a3=max(dq.x,max(dq.y,dq.z)), a2=dq.x+dq.y+dq.z-a1-a3, dentro=exp(-a2*a2*160.)*exp(-tm*.8)*mix(.3,1.,smoothstep(2.,8.,.08/(dist*pxa)));
  float e=vK.z*(1.-.1*alto)+vK.w*2.6;
  vec3 c=vCol*e*(.13+.75*borde*(1.-arr)+.24*arr+.95*dentro)*mix(.35,1.,ao);
  c+=(vCol*.10+vec3(.012,.016,.03))*(vec3(.05,.08,.20)*(.4+.6*max(n.y,0.))+vec3(.16,.28,.8)*max(-n.x*.8+n.y*.45,0.)*.5+vec3(.34,.18,.8)*max(n.x*.8+n.y*.35,0.)*.5)*ao*1.5;
  c+=canto*(vCol*.5+vec3(.10,.14,.26))*(.10+.75*max(n.y,0.)+e*.6+vK.w*1.2)*ao*roce;
  c+=capa*mix(vec3(1.),vCol*1.6+.25,.35)*(1.-.75*propio*arr);
  // La fila encendida ilumina a sus vecinos: luz directa, con la sombra de las torres que hay en medio, y su reflejo en las caras.
  vec2 al=vec2(-vW.x,.42-vW.y); float d2=dot(al,al), ve=smoothstep(-.35,.45,vW.y-vK.y);
  float nl=max(dot(n.xy,al/sqrt(d2+1e-3)),0.)+.35*max(-sign(vW.x)*n.x,0.)*exp(-vW.y*.3)+.10+.14*max(n.y,0.);
  c+=LAV*(vCol*.62+.15)*fz.g*nl*ve*(.62+.45*alto)/(.30+d2)*(1.-propio);
  float tx=-vW.x/(abs(R.x)<1e-3?1e-3:R.x); if(tx>0.&&propio<.5){ vec3 h=vW+R*tx; vec4 fh=fila(h.z); float dia=mix(1.,smoothstep(.12,.8,.5+.5*cos(6.28318*h.z/${G.toFixed(2)})),exp(-tx*.10)); float al2=clamp(1.-h.y/5.2,0.,1.); c+=mix(LAV,vec3(1.),.35)*fh.r*step(0.,h.y)*(al2*al2*al2*.6+1.9*smoothstep(.46,.3,h.y))*(.25+.95*dia)*(F+.05)*ve*exp(-tx*.10)*1.3; }
  c+=LAV*onda(vW.xz)*(.08+.45*borde+.3*arr+.6*canto)*(vCol*.5+.5)*ve*1.1*(1.-propio);
  // Bloques de la costumbre.
  if(propio>.5){ float L=fila(-vK.x*${G.toFixed(2)}).r, fren=smoothstep(.6,.9,n.z), tapa=1.-(1.-pow(abs(vL.x)/vH.x,4.))*(1.-pow(abs(vL.z)/vH.z,3.));
    vec3 luz=mix(vec3(.60,.42,.98),vec3(.92,.80,1.),arr)*(arr*(.74+.40*tapa)+(1.-arr)*(.36+.30*u*u+.22*u)+canto*.55+dentro*.22);
    luz*=1.+.9*alto; c=mix(c+vec3(.05,.03,.07)*(.04+.12*arr+.9*canto),c*.4+luz*.86,min(L,1.)); c+=luz*max(L-1.,0.)*.42;
    vec2 g=vec2(vL.x,vL.y+.004)/rotT+.5; float tx2=texture2D(rot,g).a*step(abs(g.x-.5),.5)*step(abs(g.y-.5),.5)*fren; c=mix(c,vec3(1.45,1.42,1.5)*(.05+min(L,1.4)*1.15),tx2*(.25+.75*min(L,1.)));
  }
  c*=1.-.94*vT*smoothstep(.72,.97,n.y); c*=1.-.8*smoothstep(-.6,-.95,n.y);
  c=max(c,0.);
  float ni=exp(-dist*dens*(1.+.7*exp(-vW.y*1.3))); vec3 vd=-V; c=mix(cielo(normalize(vec3(vd.x,vd.y*.35,vd.z))),c,ni);
  c+=LAV*fz.g*exp(-abs(vW.x)*1.1)*(1.-ni)*.10*(1.-propio);
  gl_FragColor=vec4(techo(c*mix(1.,sombra(),.6+.4*ni)),1.); }`

export default class Ciudad {
  constructor({ movil, renderer }) {
    this.movil = movil; this.r = renderer
    this.escena = new THREE.Scene(); this.camara = new THREE.PerspectiveCamera(46, 1, 0.05, 90)
    this.mira = { brillo: 0.15, raya: 0.4, vineta: 0.42 }
    this.luz = new Float32Array(NF); this.gol = new Float32Array(NF); this.antes = new Float32Array(NF); this.rayo = new THREE.Raycaster(); this.toca = 0; this.ig = 0; this.v2 = new THREE.Vector2(); this.a = new THREE.Vector3(); this.b = new THREE.Vector3(); this.pant = { x: 0, y: 0 }
    this.golpes = Array.from({ length: 7 }, () => new THREE.Vector4(0, 0, 0, 0)); this.nac = new Float32Array(6).fill(-9)
  }

  async cargar() {
    const s = this.escena, mo = this.movil, rot = rotulo('Entrenar  18:00', { px: 110, aire: 0.1, tracking: -0.01 }), alto = 0.112
    this.datos = new Uint16Array(NF * 4); this.filas = new THREE.DataTexture(this.datos, NF, 1, THREE.RGBAFormat, THREE.HalfFloatType); this.filas.minFilter = this.filas.magFilter = THREE.LinearFilter
    const U = this.u = {
      filas: { value: this.filas }, res: { value: new THREE.Vector2(1, 1) }, zona: { value: new THREE.Vector4(-0.6, 0, 0.8, 0.8) }, velo: { value: 0.6 }, dens: { value: 0.055 }, avance: { value: 0 }, alto: { value: 0 }, golpes: { value: this.golpes },
      t: { value: 0 }, rot: { value: rot.tex }, rotT: { value: new THREE.Vector2(rot.w * alto, rot.h * alto) }, ro: { value: new THREE.Vector3() }, rd: { value: new THREE.Vector3(0, 0, -1) }, toca: { value: 0 }, prop: { value: 0 }, ojo: { value: new THREE.Vector3() }, pxa: { value: 0.0008 },
    }
    this.ojoE = { value: new THREE.Vector3() }
    this.armar(U)
    // Cielo: la misma niebla que se come la ciudad.
    const cie = new THREE.Mesh(new THREE.SphereGeometry(70, 32, 20), new THREE.ShaderMaterial({ uniforms: U, side: THREE.BackSide, depthWrite: false, vertexShader: 'varying vec3 d; void main(){ vec4 w=modelMatrix*vec4(position,1.); d=position; gl_Position=projectionMatrix*viewMatrix*w; }', fragmentShader: `${COMUN} varying vec3 d; void main(){ gl_FragColor=vec4(cielo(normalize(d))*mix(1.,sombra(),.6),1.); }` }))
    cie.renderOrder = 5; cie.frustumCulled = false; s.add(cie); this.cie = cie
    // Piso de vidrio negro: atenúa la ciudad reflejada que hay debajo y recibe la luz de la fila.
    const piso = new THREE.Mesh(new THREE.PlaneGeometry(130, 130).rotateX(-Math.PI / 2), new THREE.ShaderMaterial({
      uniforms: U, transparent: true, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.SrcAlphaFactor, blendSrcAlpha: THREE.ZeroFactor, blendDstAlpha: THREE.OneFactor,
      vertexShader: 'varying vec3 vW; void main(){ vec4 w=modelMatrix*vec4(position,1.); vW=w.xyz; gl_Position=projectionMatrix*viewMatrix*w; }',
      fragmentShader: `${COMUN} ${RUIDO} varying vec3 vW; uniform vec3 ojo;
        void main(){ vec3 V=ojo-vW; float dist=length(V); V/=dist; vec2 p=vW.xz; float ma=ruido(p*2.1)*.6+ruido(p*7.)*.4;
          float F=(.09+.91*pow(1.-max(V.y,0.),4.))*mix(.55,1.,ma); vec4 fz=fila(p.y); float x=abs(p.x);
          vec3 c=vec3(.0006,.0009,.0022); c+=LAV*fz.g*(.075/(.12+x*x)*exp(-x*.5))*mix(.6,1.,ma);
          float an=fwidth(x)+.004, riel=smoothstep(an+.008,.0,abs(x-.66)); c+=mix(vec3(.10,.15,.42),LAV*1.6,min(fz.r,1.))*riel*(.10+fz.r*.55)*exp(-dist*.05);
          c+=LAV*onda(p)*.3*exp(-x*.25);
          float ni=exp(-dist*dens*1.5); c=mix(cielo(normalize(vec3(-V.x,-V.y*.35,-V.z))),c,ni); gl_FragColor=vec4(c*mix(1.,sombra(),.6+.4*ni),F*ni*.8); }`,
    })); piso.renderOrder = 6; piso.frustumCulled = false; s.add(piso); this.piso = piso
    // Haces: una lámina de luz por día encendido. Vistas a lo largo se suman en una columna.
    const hz = new THREE.InstancedBufferGeometry(), pl = new THREE.PlaneGeometry(1, 1, 1, 1).translate(0, 0.5, 0); hz.index = pl.index; hz.setAttribute('position', pl.attributes.position); hz.instanceCount = N + 2
    hz.setAttribute('fi', new THREE.InstancedBufferAttribute(new Float32Array(N + 2).map((_, i) => i), 1))
    const haces = new THREE.Mesh(hz, new THREE.ShaderMaterial({ uniforms: U, ...SUMA, side: THREE.DoubleSide,
      vertexShader: `attribute float fi; varying vec2 q; varying float vF,vD; void main(){ q=vec2(position.x*2.,position.y); vF=fi; vec4 m=viewMatrix*vec4(position.x*1.35,.3+position.y*6.5,-fi*${G.toFixed(2)},1.); vD=-m.z; gl_Position=projectionMatrix*m; }`,
      fragmentShader: `${COMUN} uniform float prop; varying vec2 q; varying float vF,vD; void main(){ bool pr=vF>${N}.5; float L=pr?prop*3.6:min(fila(-vF*${G.toFixed(2)}).r,2.4)*(vF<.5?1.+2.4*(1.-avance):1.), w=max(1.-q.x*q.x,0.); w*=w*w; gl_FragColor=vec4((pr?vec3(.22,.42,1.):vec3(.42,.31,1.))*L*(1.+1.1*alto)*pow(clamp(1.-q.y,0.,1.),2.4)*w*.24*smoothstep(1.8,7.,vD)*exp(-vD*.03)*sombra(),0.); }` }))
    haces.renderOrder = 8; haces.frustumCulled = false; s.add(haces)
    // El bloque propuesto: vidrio encendido por los cantos, todavía sin cuerpo.
    const cj = caja(), gn = new THREE.BufferGeometry(); gn.setAttribute('position', cj.c); gn.setAttribute('normal', cj.n); gn.setIndex(cj.idx)
    this.un = { ...U, nace: { value: 0 }, late: { value: 0 } }
    this.nuevo = new THREE.Mesh(gn, new THREE.ShaderMaterial({ uniforms: this.un, ...SUMA, side: THREE.DoubleSide,
      vertexShader: `varying vec3 vN,vW,vL; void main(){ vec3 hd=vec3(${HW},${HH},${HD})*.5; vec3 p=position*(hd-.03)+normal*.03; vL=p; vN=normal; vec4 w=modelMatrix*vec4(p,1.); vW=w.xyz; gl_Position=projectionMatrix*viewMatrix*w; }`,
      fragmentShader: `float c2(float x){return x*x;} ${COMUN} varying vec3 vN,vW,vL; uniform vec3 ojo; uniform float nace,late; uniform sampler2D rot; uniform vec2 rotT; void main(){ vec3 hd=vec3(${HW},${HH},${HD})*.5, d=hd-abs(vL); float a1=min(d.x,min(d.y,d.z)), a3=max(d.x,max(d.y,d.z)), a2=d.x+d.y+d.z-a1-a3; vec3 n=normalize(vN);
        float fr=c2(1.-abs(dot(n,normalize(ojo-vW)))); vec3 c=vec3(.50,.62,1.)*(exp(-a2*a2*1400.)*1.5+exp(-a2*9.)*.16+fr*.22+.035)*(.5+.6*late);
        vec2 g=vL.xy/rotT+.5; c+=vec3(1.)*texture2D(rot,g).a*step(abs(g.x-.5),.5)*step(abs(g.y-.5),.5)*step(.8,n.z)*.9; gl_FragColor=vec4(c*nace,0.); }` }))
    this.nuevo.renderOrder = 9; s.add(this.nuevo)
    // Tráfico: luces que corren por las calles; de cerca dan velocidad y desde lo alto, vida.
    const NT = mo ? 26 : 70, rt = azar(5), tg = new THREE.InstancedBufferGeometry(), tp = new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2); tg.index = tp.index; tg.setAttribute('position', tp.attributes.position); tg.instanceCount = NT
    tg.setAttribute('a', new THREE.InstancedBufferAttribute(new Float32Array(Array.from({ length: NT }, () => { const c = (rt() < 0.5 ? -1 : 1) * (2 + Math.floor(rt() * (mo ? 4 : 11))), id = rt() < 0.5 ? 1 : -1; return [(colX(c) + colX(c - Math.sign(c))) / 2 + id * 0.05, rt() * 60, id * (1.2 + 2.6 * rt()), rt()] }).flat()), 4))
    const tra = new THREE.Mesh(tg, new THREE.ShaderMaterial({ uniforms: U, ...SUMA, side: THREE.DoubleSide,
      vertexShader: `attribute vec4 a; uniform float t,alto; varying vec2 q; varying float vD,vS; void main(){ q=position.xz*2.; vS=sign(a.z); float z=mod(a.y+a.z*t,60.)-${mo ? '36' : '50'}.; vec4 m=viewMatrix*vec4(a.x+position.x*(.09+.05*alto),.04,z+position.z*(.8+.5*abs(a.z)),1.); vD=-m.z; gl_Position=projectionMatrix*m; }`,
      fragmentShader: `${COMUN} varying vec2 q; varying float vD,vS; void main(){ float k=clamp(.5+.5*q.y*vS,0.,1.); gl_FragColor=vec4((vS>0.?vec3(.34,.52,1.):vec3(.85,.24,.62))*k*k*k*max(1.-q.x*q.x,0.)*(2.+1.2*alto)*exp(-vD*.035)*sombra(),0.); }` }))
    tra.renderOrder = 7; tra.frustumCulled = false; s.add(tra)
    this.polvo = new Polvo(mo ? 14 : 34, { caja: [12, 5, 14], centro: [0, 2.2, 0], b: [0.7, 0.5, 1] }); this.polvo.malla.renderOrder = 10; s.add(this.polvo.malla)
  }

  /** Reparte los bloques. Los cercanos a la avenida van primero: son los únicos que se reflejan en el piso. */
  armar(U) {
    const mo = this.movil, r = azar(12), CX = mo ? 6 : 14, R0 = mo ? -19 : -21, R1 = mo ? 34 : 45, alt = new Map(), key = (c, f) => c * 1000 + f, cel = []
    const elige = (o, w) => { let x = r(), i = 0; while (i < w.length - 1 && (x -= w[i]) > 0) i++; return o[i] }
    for (let f = R0; f <= R1; f++) for (let c = -CX; c <= CX; c++) {
      if (!c || (f < -1 && Math.abs(c) > (mo ? (f < -12 ? 1 : 3) : 5))) continue
      const ac = Math.abs(c), fut = suave(N, N + 6, f)                   // pasado el último día hay menos cosas: es lo que viene
      let n = elige([0, 1, 2, 3, 4, 6], [0.09, 0.27, 0.28, 0.2, 0.11, 0.05]); if (ac === 1 && r() < 0.6) n = Math.max(n, c > 0 ? 3 : 2); if (r() < fut * 0.6) n = Math.min(n, 1); if (c < 0 && c > -4 && f < 13 && r() < 0.72) n = Math.min(n, 2); if (ac <= 2 && f > N - 6 && f < N + 5) n = Math.min(n, ac === 1 && f > N - 2 ? 1 : 2)
      const p = []; let y = 0.015
      for (let i = 0; i < n; i++) { const h = elige([0.16, 0.27, 0.42, 0.66], [0.28, 0.32, 0.26, 0.14]); p.push([y, h]); y += h + 0.035 }
      alt.set(key(c, f), n ? y : 0); cel.push({ c, f, p })
    }
    const H = (c, f) => alt.get(key(c, f)) ?? 0, cerca = [], lejos = []
    for (const { c, f, p } of cel) {
      const x = colX(c), d = Math.sign(c), som = []
      let sm = -1; for (let q = 1; q < Math.abs(c); q++) sm = Math.max(sm, 0.5 + (H(d * q, f) - 0.5) * (Math.abs(x) - 0.4) / Math.abs(colX(d * q))); som.push(sm)
      p.forEach(([y, h], i) => (Math.abs(c) <= 2 ? cerca : lejos).push([[x, y, -f * G, h], [0.92, 0.8, r(), (0.16 + 0.74 * r()) ** 2 * 0.8 + 0.02], [H(c + 1, f), H(c - 1, f), H(c, f - 1), H(c, f + 1)], [-9, sm, i < p.length - 1 ? 1 : 0, 0]]))
    }
    for (let f = R0; f <= R1; f++) if (f !== N + 1) cerca.push([[0, 0.015, -f * G, HH], [HW, HD, 0.93, f > N ? 0.02 : 0.075], [0, 0, 0, 0], [f >= 0 && f <= N ? f : f > N ? 50 : 55, -1, 0, 0]])
    const orden = (l) => l.sort((p, q) => q[0][2] - p[0][2]), todo = [...orden(cerca), ...orden(lejos)], M = todo.length
    const { c, n, idx } = caja(), geo = (cuantos) => { const g = new THREE.InstancedBufferGeometry(); g.setAttribute('position', c); g.setAttribute('c', c); g.setAttribute('normal', n); g.setIndex(idx); ['a', 'b', 'v', 'k'].forEach((nom, i) => g.setAttribute(nom, at[i])); g.instanceCount = cuantos; return g }
    const at = [0, 1, 2, 3].map((i) => new THREE.InstancedBufferAttribute(new Float32Array(todo.flatMap((b) => b[i])), 4))
    const malla = new THREE.Mesh(geo(M), new THREE.ShaderMaterial({ uniforms: U, vertexShader: VERT, fragmentShader: FRAG })); malla.frustumCulled = false; this.escena.add(malla)
    const esp = new THREE.Mesh(geo(cerca.length), new THREE.ShaderMaterial({ uniforms: { ...U, ojo: this.ojoE }, defines: { ESPEJO: 1 }, vertexShader: VERT, fragmentShader: FRAG, side: THREE.BackSide })); esp.frustumCulled = false; esp.renderOrder = 2; this.escena.add(esp)
    this.cuantos = M
  }

  /** Luz de cada día: encendido por p, más el golpe al prenderse y un pulso que corre por la fila. */
  encender(p, t, dt) {
    const L = this.luz, cab = ((t * 0.42) % 1.5) * (N + 6) - 3
    for (let k = 0; k <= N; k++) {
      const q = cuando(k), on = k ? suave(q - 0.004, q + 0.01, p) : 1
      if (on > 0.5 && this.antes[k] <= 0.5 && k) { this.gol[k] = 1; const i = this.ig++ % 6; this.golpes[i].set(0, -k * G, 0.2, 1); this.nac[i] = t }
      this.antes[k] = on; this.gol[k] *= Math.exp(-dt / 0.28)
      L[k + OFF] = on * (1 + 1.1 * Math.exp(-Math.max(p - q, 0) / 0.02) * (k ? 1 : 0) + 1.8 * this.gol[k] + 0.75 * Math.exp(-((k - cab) ** 2) / 1.6) + (k ? 0 : 0.12 * Math.sin(t * 2.1)))
    }
    for (let i = 0; i < 6; i++) { const s = t - this.nac[i]; this.golpes[i].z = 0.3 + 5.5 * s; this.golpes[i].w = s < 1.2 ? Math.exp(-s / 0.3) : 0 }
    const D = this.datos, h = THREE.DataUtils.toHalfFloat
    for (let i = 0; i < NF; i++) { let b = 0; for (let j = -4; j <= 4; j++) b += (L[i + j] ?? 0) * Math.exp(-(j * j) / 2.2) * 0.42; D[i * 4] = h(L[i]); D[i * 4 + 1] = h(b); D[i * 4 + 3] = 15360 }
    this.filas.needsUpdate = true
  }

  tick({ p, e, s, t, dt, px, py, pv, vertical }) {
    const U = this.u, c = this.camara, a = this.a, b = this.b
    this.encender(p, t, dt); U.t.value = t; U.avance.value = suave(0.37, 0.72, p)
    // Cámara: llega frenando, vuela a ras, avanza sobre la fila y sube hasta ver el mes entero.
    const lle = sale(e, 2.6), v1 = sale(tramo(0, 0.36, p), 1.9), v2 = entraSale(tramo(0.3, 0.8, p)), sube = suave(0.72, 0.985, p), ss = entra(s, 1.7); U.alto.value = sube; U.dens.value = mez(0.055, 0.044, sube)
    let z = mez(mez(25, 14.5, lle), 2.75, v1); z = mez(z, -4.2, v2); z = mez(z, -8, sube)
    a.set(0.10 * Math.sin(t * 0.4) + px * 0.16, 0.86 + 0.03 * Math.sin(t * 0.63) + 0.36 * suave(0.16, 0.36, p) + 0.1 * v2 + py * 0.08, z)
    b.set(0.02, 0.62 - 0.35 * suave(0.16, 0.36, p) + 0.2 * v2, z - 9)
    a.x = mez(a.x, vertical ? -0.9 : -2.5, sube); a.y = mez(a.y, vertical ? 8 : 6.6, sube); b.x = mez(b.x, vertical ? 0.1 : 0.4, sube); b.y = mez(b.y, vertical ? 0 : 1, sube); b.z = mez(b.z, -27, sube)
    a.x += px * 0.5 * sube; a.y += py * 0.4 * sube
    a.x += 9 * ss; b.x += 17 * ss; a.y -= 5.2 * ss
    c.position.copy(a); c.lookAt(b); c.rotateZ(0.2 * (1 - lle) + 0.03 * Math.sin(t * 0.5) * (1 - sube) - 0.22 * ss)
    c.fov = vertical ? mez(64, 52, sube) : mez(mez(58, 47, lle), 42, sube)
    encuadre(c, vertical ? 0 : mez(0.36, 0.3, sube), vertical ? -0.3 : -0.04); c.updateMatrixWorld()
    vertical ? U.zona.value.set(0, 0.72, 1.6, 0.62) : U.zona.value.set(-0.64, -0.12, 0.9, 1.15); U.velo.value = (vertical ? 0.9 : 0.87) * (1 - ss)
    U.ojo.value.copy(a); this.ojoE.value.set(a.x, -a.y, a.z); this.r.getDrawingBufferSize(this.v2); U.res.value.copy(this.v2); U.pxa.value = (2 * Math.tan((c.fov * Math.PI) / 360)) / Math.max(this.v2.y, 400)
    this.cie.position.set(a.x, 0, a.z); this.piso.position.set(a.x, 0, a.z - 30)
    this.toca = seguir(this.toca, this.movil ? 0 : 0.25 + Math.min(pv, 1) * 0.6, 0.35, dt); U.toca.value = this.toca
    this.pant.x = px; this.pant.y = py; this.rayo.setFromCamera(this.pant, c); U.ro.value.copy(this.rayo.ray.origin); U.rd.value.copy(this.rayo.ray.direction)
    // La propuesta: aparece al final de la fila y late.
    const na = suave(0.84, 0.95, p), la = 0.5 + 0.5 * Math.sin(t * 3.1); this.nuevo.visible = na > 0.002; this.un.nace.value = na; this.un.late.value = la; U.prop.value = na * (0.35 + 0.65 * la)
    const vu = (t * 0.55) % 1; this.golpes[6].set(0, -(N + 1) * G, 0.3 + 4.2 * vu, na * 0.8 * (1 - vu) ** 2 * suave(0, 0.08, vu))
    this.nuevo.position.set(0, HH / 2 + 0.02 + 0.5 * (1 - sale(na)) + 0.05 * la, -(N + 1) * G); this.nuevo.scale.setScalar(mez(0.6, 1.25, sale(na)) * (1 + 0.04 * la))
    this.polvo.malla.position.set(a.x * 0.6, 2.2, z - 6); this.polvo.u.t.value = t; this.polvo.u.h.value = innerHeight; this.polvo.u.op.value = 0.55
    this.mira.brillo = 0.125 + 0.04 * U.avance.value
  }
}
