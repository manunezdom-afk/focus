// Voz: un campo de miles de teclas de vidrio oscuro que late con cada palabra del dictado.
// La voz sale del teléfono en anillos; al terminar, el campo se calma de golpe, dos citas
// se levantan sobre columnas de teclas y vuelan a la respuesta de la conversación.
import * as THREE from 'three'
import { Cupula, PANT_H, PANT_W, Polvo, Tarjeta, Telefono } from '../piezas.js'
import { TECHO, azar, encuadre, entraSale, lim, mez, rebote, seguir, suave, textura, tramo, ventana } from '../util.js'

/* ───────── el ritmo del dictado (index.html: data-dictado="0.08 0.56") ───────── */
// Fuerza de cada palabra: mañana fútbol a las 9 de la noche y el miércoles cena con mi mamá a las 8 y media.
const PESO = [0.85, 1, 0.4, 0.45, 0.95, 0.35, 0.4, 0.95, 0.35, 0.4, 1, 0.9, 0.4, 0.45, 1, 0.4, 0.45, 0.95, 0.45, 1]
const NP = PESO.length, DA = 0.08, DB = 0.56, PASO = (DB - DA) / NP, INI = DA + PASO / 2
const VUELO = 74          // unidades que avanza un anillo por cada unidad de p
const GOLPE = 0.572       // p en que la onda expansiva sale del teléfono
/** Nivel de la voz en el teléfono: ataque seco y caída, palabra a palabra. */
function nivel(p) {
  const x = (p - INI) / PASO; if (x < 0) return 0
  const i = Math.floor(x), f = x - i, a = i < NP ? PESO[i] : 0, b = i > 0 && i <= NP ? PESO[i - 1] : 0
  return a * suave(0, 0.24, f) * Math.exp(-f * 2.1) + b * Math.exp(-(1 + f) * 2.1)
}

/* ───────── campo de teclas ───────── */
const GI = (27 * Math.PI) / 180   // la cuadrícula va girada: a lo largo de una fila la ranura se vería como una línea que parpadea
const CAMPO = /* glsl */ `
float cuad(float x){ return x*x; }
uniform float t,p,habla,crece,calma,golpe,paso,empuje,cierre; uniform float peso[${NP}]; uniform vec4 gotas[5]; uniform vec4 col[2]; uniform vec3 colB[2]; uniform vec2 punt,giro;
float dictado(float d){ float x=(p-d/${VUELO.toFixed(1)}-${INI.toFixed(5)})/${PASO.toFixed(5)}; if(x<0.||x>${(NP + 3).toFixed(1)}) return 0.;
  float i=floor(x), f=x-i; int k=int(i); float a=k<${NP}?peso[k]:0., b=(k>0&&k<=${NP})?peso[k-1]:0.;
  return a*smoothstep(0.,.24,f)*exp(-f*2.1)+b*exp(-(1.+f)*2.1); }
float silabas(float x){ float s=abs(sin(x*2.9)*sin(x*1.63+.6)); return s*s*.8+.25*pow(abs(sin(x*4.7+1.)),6.); }
// x: altura · y: luz propia · z: luz que rebota entre las teclas vecinas
vec3 campo(vec2 q,float az){
  float d=length(q), lejos=exp(-d/crece), quieto=1.-calma;
  float v=(dictado(d)*1.7+silabas(t-d/4.6)*.42*habla)*lejos;
  float eq=.42*sin(d*3.1-t*7.5)+.26*sin(q.x*2.7+t*4.3)*cos(q.y*2.2-t*5.1)+.12*sin(q.x*5.3-q.y*4.1+t*6.);
  float h=(v*(.34+.80*eq)*clamp(d/1.1,0.,1.)+v*(az-.5)*.16)*quieto; float e=v*quieto*(.62+2.9*max(eq,0.));
  h+=.07*sin(q.x*.8+t*.7)*cos(q.y*.7-t*.6)+.022*sin(q.x*2.3-t*1.1+q.y*1.7);
  // Respira: cada tanto sale del teléfono un anillo suave.
  float r=mod(t*1.5,11.), re=exp(-cuad((d-r)/1.1))*exp(-r*.22); h+=re*.10*(.35+.65*calma); e+=re*(.08+.5*calma);
  // Al final el campo se levanta un poco al pie del teléfono.
  h+=cierre*(.36*exp(-d*d*.42)+.035*sin(d*2.2-t*1.3)); e+=cierre*exp(-d*d*.5)*(.42+.12*sin(t*1.1+az*6.));
  // Onda expansiva
  if(golpe>0.&&golpe<17.){ float g=exp(-cuad((d-golpe)/.75))*exp(-golpe*.10); h+=g*.95; e+=g*1.3+2.6*exp(-cuad((d-golpe-.55)/.26))*exp(-golpe*.10); h-=.22*exp(-cuad((d-golpe+1.6)/.9))*exp(-golpe*.12); }
  // Ola del puntero y anillos que va soltando
  float u=length(q-punt); h+=empuje*(.62*exp(-u*u*.9)-.10*exp(-cuad((u-1.5)/.5))); e+=empuje*.95*exp(-u*u*1.1);
  for(int i=0;i<5;i++){ vec4 g=gotas[i]; float s=t-g.z; if(s<0.||s>4.) continue; float k=exp(-cuad((length(q-g.xy)-2.3*s)/.42))*exp(-s*1.15)*g.w; h+=k*.42; e+=k*.75; }
  // Hueco con la planta del teléfono, para que ninguna tecla lo atraviese
  vec2 pl=abs(vec2(dot(q,giro),dot(q,vec2(-giro.y,giro.x))))-vec2(.47,.05); float hu=smoothstep(.06,.24,length(max(pl,0.)));
  h=mix(min(h,-.05),h,hu); e*=hu; h-=(1.-cierre)*.16*exp(-d*d*2.6);
  // Dos columnas: cada una sostiene una cita
  for(int i=0;i<2;i++){ vec4 c=col[i]; if(c.z<.001) continue; vec2 w=abs(q-c.xy)/colB[i].xy; float m=max(w.x,w.y), k=smoothstep(1.55,.85,m+(az-.5)*.25); h=mix(h,c.z*(1.-.16*az*smoothstep(.7,1.2,m)),k); e=mix(e,c.w*(.55+.45*az),k); }
  return vec3(h,e,v*quieto+re*.1); }
`
class Teclas {
  /** N teclas en una elipse alrededor del teléfono. G: paso de la cuadrícula. */
  constructor({ G, rx, rz, cz, tel }) {
    const m = G * 0.425, b = G * 0.085, L = 1.7, pos = [], nor = [], idx = [], E = [[1, 1], [-1, 1], [-1, -1], [1, -1]]
    const v = (x, y, z, nx, ny, nz) => { pos.push(x, y, z); nor.push(nx, ny, nz); return pos.length / 3 - 1 }
    const arr = E.map(([x, z]) => v(x * (m - b), 0, z * (m - b), 0, 1, 0)); idx.push(arr[0], arr[3], arr[2], arr[0], arr[2], arr[1])
    // Canto: la normal gira de arriba al costado, y así el filo atrapa la luz.
    E.forEach((q, i) => { const w = E[(i + 1) % 4], nx = (q[0] + w[0]) / 2, nz = (q[1] + w[1]) / 2, f = (o, y) => v(o[0] * m, y, o[1] * m, nx, 0, nz)
      const a = f(q, -b), c = f(w, -b), d = f(q, -L), e = f(w, -L); idx.push(arr[i], arr[(i + 1) % 4], a, arr[(i + 1) % 4], c, a, a, c, d, c, e, d) })
    const r = azar(21), P = [], n = Math.ceil(Math.max(rx, rz) * 1.5 / G), co = Math.cos(GI), si = Math.sin(GI)
    for (let i = -n; i <= n; i++) for (let j = -n; j <= n; j++) { const x = (i * co - j * si) * G, z = (i * si + j * co) * G; if ((x / rx) ** 2 + ((z - cz) / rz) ** 2 < 1) P.push([x, z, r(), r()]) }
    P.sort((a, c) => c[1] - a[1])   // de adelante hacia atrás: lo tapado no se sombrea
    const g = this.geo = new THREE.InstancedBufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3)); g.setIndex(idx)
    g.setAttribute('a', new THREE.InstancedBufferAttribute(new Float32Array(P.flat()), 4)); g.instanceCount = this.N = P.length
    const V3 = (...q) => new THREE.Vector3(...q), V4 = (...q) => new THREE.Vector4(...q)
    this.u = {
      t: { value: 0 }, p: { value: 0 }, habla: { value: 0 }, crece: { value: 5 }, calma: { value: 0 }, golpe: { value: -1 }, paso: { value: G }, empuje: { value: 0 }, cierre: { value: 0 }, giro: { value: new THREE.Vector2(1, 0) }, punt: { value: new THREE.Vector2(0, 3) },
      peso: { value: PESO }, gotas: { value: Array.from({ length: 5 }, () => V4(0, 0, -99, 0)) }, col: { value: [V4(0, 0, 0, 0), V4(0, 0, 0, 0)] }, colB: { value: [V3(0.5, 0.2, 0), V3(0.5, 0.2, 0)] },
      telInv: { value: new THREE.Matrix4() }, telPos: { value: V3(0, 1.3, 0) }, pa: tel.u.a, pb: tel.u.b, pm: tel.u.mix, pon: { value: 1 }, luces: { value: 1 },
      zona: { value: V4(-0.5, 0, 0.6, 0.6) }, velo: { value: 0 }, luzH: { value: V3(0.01, 0.015, 0.04) }, fondo: { value: V3(0.0011, 0.0016, 0.004) }, alcance: { value: 11 }, abanico: { value: 10.5 },
    }
    this.malla = new THREE.Mesh(g, new THREE.ShaderMaterial({
      uniforms: this.u,
      vertexShader: `attribute vec4 a; varying vec3 vW,vN,vL; varying vec4 vC; varying vec4 vE; varying float vV; ${CAMPO}
        void main(){ const float co=${Math.cos(GI).toFixed(6)}, si=${Math.sin(GI).toFixed(6)}; mat2 g=mat2(co,si,-si,co);
          vec3 k=campo(a.xy,a.z); vec2 o=g*position.xz; vN=vec3(0.,normal.y,0.); vN.xz=g*normal.xz;
          float s=1.-.03*a.w; vec4 W=vec4(a.x+o.x*s,k.x+position.y+(a.z-.5)*.03,a.y+o.y*s,1.); vW=W.xyz; vL=vec3(position.x,-position.y,position.z);
          // La vecina de enfrente tapa el costado: hasta ahí llega la sombra.
          vV=normal.y>.5?k.x:campo(a.xy+vN.xz*paso,.5).x; vE=vec4(k.y,k.z,a.zw); vec4 c=projectionMatrix*viewMatrix*W; vC=c; gl_Position=c; }`,
      fragmentShader: `${TECHO} varying vec3 vW,vN,vL; varying vec4 vC,vE; varying float vV; uniform sampler2D pa,pb; uniform float pm,pon,luces,velo,alcance,paso,abanico; uniform mat4 telInv; uniform vec3 telPos,luzH,fondo; uniform vec4 zona;
        // Panel de luz rectangular reflejado en metal pulido: borde más blando cuanto más lejos.
        // x: panel ancho · y: tubos encendidos dentro de él, que saltan de tecla en tecla como destellos.
        vec2 panel(vec3 P,vec3 R,vec3 C,vec3 U,vec3 V,vec2 m,float rug){ vec3 N=cross(U,V); float dn=dot(R,N); float k=dot(C-P,N)/dn; if(k<=0.) return vec2(0.); vec3 H=P+R*k-C; float s=rug*k*.4+.08; vec2 q=abs(vec2(dot(H,U),dot(H,V)));
          vec2 b=(1.-smoothstep(max(m-s,0.),m+s,q))*m/(m+s*.5); float g=.12+s*.26, y=mod(q.y+1.1,2.2)-1.1; return vec2(b.x*b.y*(.3+.7*exp(-q.y*q.y*.35)),b.x*b.y*exp(-y*y/(g*g))*.2/g); }
        void main(){
          vec3 V=cameraPosition-vW; float dist=length(V); V/=dist; vec3 N=normalize(vec3(vN.xz/(length(vN.xz)+1e-5)*(1.-clamp(vN.y,0.,1.)),clamp(vN.y,0.,1.)).xzy); float arriba=smoothstep(.55,.95,N.y);
          N=normalize(N+vec3(vE.z-.5,0.,vE.w-.5)*.018*arriba); vec3 R=reflect(-V,N); float NV=max(dot(N,V),0.), rug=.15+.012*dist+min(length(fwidth(vN))*1.1,.9);   // un canto más fino que un píxel se vuelve mate, no parpadea
         
          float k=clamp(.5+vW.x/abanico,0.,1.);
          vec3 tono=mix(vec3(.05,.33,1.),vec3(.15,.17,1.),smoothstep(.0,.5,k)); tono=mix(tono,vec3(.42,.06,1.),smoothstep(.5,.84,k)); tono=mix(tono,vec3(.95,.06,.62),smoothstep(.8,1.,k)*.8);
          float hondo=max(vL.y,0.), vis=vW.y-vV, ao=mix(smoothstep(-.10,.34,vis)*.93+.07,1.,arriba);
          vec3 F0=vec3(.075,.095,.15), F=F0+(1.-F0)*pow(1.-NV,5.);
          vec2 l1=panel(vW,R,vec3(-9.,4.6,-5.),vec3(.5,0.,-.866),vec3(0.,1.,0.),vec2(5.5,3.6),rug), l2=panel(vW,R,vec3(9.,4.2,-5.),vec3(.5,0.,.866),vec3(0.,1.,0.),vec2(5.5,3.4),rug), l3=panel(vW,R,vec3(0.,5.,-11.),vec3(1.,0.,0.),vec3(0.,1.,0.),vec2(9.,3.4),rug);
          vec3 L=vec3(.34,.60,1.)*4.6*l1.x+vec3(.40,.66,1.)*3.*l1.y+vec3(.60,.22,1.)*5.6*l2.x+vec3(.92,.66,1.)*4.*l2.y+vec3(.26,.30,1.)*1.7*l3.x+vec3(.62,.70,1.)*2.*l3.y;
          L*=luces; L+=(luzH*1.6+vec3(.006,.009,.022))*exp(-abs(R.y)*3.)*step(-.02,R.y);
          // La pantalla del teléfono se refleja en las teclas de delante.
          vec3 pl=(telInv*vec4(vW,1.)).xyz, rl=(telInv*vec4(R,0.)).xyz;
          if(rl.z<0.&&pl.z>.06){ float q=(.055-pl.z)/rl.z; vec2 h=pl.xy+rl.xy*q; float s=rug*q*.3+.03; vec2 b=smoothstep(vec2(.446,.969)+s,vec2(.446,.969)-s,abs(h)); vec2 uv=clamp(h/vec2(.8923,1.9388)+.5,0.,1.); float f=uv.y*.8+uv.x*.35, kb=smoothstep(-.06,.06,pm*1.3-.08-(1.15-f)), lod=clamp(4.2+log2(q+.2),2.,7.);
            L+=(textureLod(pa,uv,lod).rgb*(1.-kb)+textureLod(pb,uv,lod).rgb*kb)*b.x*b.y*pon*8.; }
          vec3 c=L*F*mix(ao*ao*.55,1.,arriba);
          // Luz propia: nace arriba, dentro del vidrio, y se apaga hacia abajo; el filo queda encendido.
          vec2 bl=min(abs(vL.xz)/(paso*.425),1.); float e=vE.x/(1.+vE.x*.28), canto=arriba*smoothstep(.62,.98,max(bl.x,bl.y))+(1.-arriba)*(exp(-hondo*26.)+.45*smoothstep(.72,.98,min(bl.x,bl.y))*exp(-hondo*1.4));
          vec3 vivo=mix(tono,vec3(.80,.88,1.),clamp(e*.10+canto*.16,0.,.5));
          c+=vivo*e*(arriba*(.46+.6*canto)+(1.-arriba)*(exp(-hondo*2.2)*1.05+canto*.6)*ao);
          // Rebote: donde hay voz, los costados toman la luz de sus vecinas.
          c+=tono*vE.y*(1.-arriba)*ao*.16+tono*.003*ao;
          vec3 aT=telPos-vW; float d2=dot(aT,aT); c+=vec3(.22,.36,1.)*pon*.045*max(dot(N,aT)/sqrt(d2),0.)/(1.+d2*1.3)*smoothstep(-.4,.5,vW.z);
          float bajo=length(vW.xz*vec2(1.,1.5)); c*=1.-.75*exp(-bajo*bajo*3.);
          c*=smoothstep(.25,1.6,dist)*.6+.4;
          vec2 z=(vC.xy/vC.w-zona.xy)/zona.zw; c*=1.-velo*(1.-smoothstep(.45,1.2,length(z)));
          vec3 n=-V; float f=max(0.,-n.z); vec3 cielo=fondo+luzH*(.25+.9*pow(f,6.)+.28*pow(f,3.)); float lejos=length(vW.xz-vec2(0.,-1.));
          gl_FragColor=vec4(mix(cielo,techo(c),exp(-pow(dist/alcance,2.5))*(1.-smoothstep(7.5,alcance*.88,lejos))),1.); }`,
    }))
    this.malla.frustumCulled = false
  }
}

/* ───────── cámara: una sola línea de tiempo con entrada y salida ───────── */
// u = p, con la entrada antes de 0 y la salida después de 1 (CORTE cada una).
// [u, x, y, z, miraX, miraY, miraZ, fov, giro, encuadreX, encuadreY]
const CORTE = 0.27
const ANCHA = [
  [-0.27, -2.4, 10.5, 4.2, -0.2, 0, -0.6, 50, 0.5, 0.3, 0],
  [-0.1, -5.0, 3.6, 6.6, -0.1, 0.4, 0, 41, 0.12, 0.34, 0.02],
  [0.02, -5.7, 0.78, 6.1, 0, 1.0, 0, 34, -0.1, 0.36, 0.02],
  [0.3, -3.9, 1.12, 6.0, 0, 1.08, 0, 34, -0.075, 0.36, 0.02],
  [0.56, -1.5, 1.62, 5.35, 0, 1.12, 0, 34, -0.03, 0.36, 0.02],
  [0.67, -0.75, 1.72, 5.1, 0, 1.14, 0, 34, 0, 0.36, 0],
  [0.82, -0.52, 1.24, 3.5, 0, 1.05, 0, 33, 0, 0.38, 0],
  [1.0, -0.28, 1.2, 3.2, 0, 1.05, 0, 33, 0, 0.38, 0],
  [1.12, 1.6, 1.75, 3.3, 2.3, 1.5, 0, 38, -0.05, 0.3, 0],
  [1.27, 8.5, 1.6, 3.6, 10.5, 1.2, 0, 46, -0.12, 0.1, 0],
]
const ALTA = [
  [-0.27, -1.4, 11, 4.0, 0, 0, -0.6, 58, 0.4, 0, -0.1],
  [-0.1, -3.2, 4.0, 7.6, 0, 0.4, 0, 48, 0.1, 0, -0.24],
  [0.02, -3.6, 0.95, 7.6, 0, 1.0, 0, 40, -0.08, 0, -0.28],
  [0.3, -2.4, 1.3, 7.3, 0, 1.08, 0, 40, -0.05, 0, -0.28],
  [0.56, -0.9, 1.8, 6.7, 0, 1.12, 0, 40, -0.02, 0, -0.28],
  [0.67, -0.4, 1.9, 6.4, 0, 1.14, 0, 40, 0, 0, -0.37],
  [0.75, -0.32, 1.6, 5.3, 0, 1.12, 0, 39, 0, 0, -0.42],
  [0.83, -0.25, 1.35, 4.2, 0, 1.1, 0, 38, 0, 0, -0.4],
  [1.0, -0.12, 1.28, 4.08, 0, 1.08, 0, 38, 0, 0, -0.36],
  [1.12, 1.2, 1.8, 4.2, 1.8, 1.5, 0, 42, -0.05, 0, -0.28],
  [1.27, 7.5, 1.6, 4.4, 9, 1.2, 0, 50, -0.12, 0, -0.2],
]
/** Hermite entre claves con paso desigual: la cámara nunca se frena en una clave. */
function clave(K, u, out) {
  let i = 0; while (i < K.length - 2 && u > K[i + 1][0]) i++
  const a = K[i], b = K[i + 1], z = K[i - 1] ?? a, c = K[i + 2] ?? b, L = b[0] - a[0], x = lim((u - a[0]) / L), x2 = x * x, x3 = x2 * x
  for (let j = 1; j < a.length; j++) {
    const m0 = i ? ((b[j] - z[j]) / (b[0] - z[0])) * L : b[j] - a[j], m1 = K[i + 2] ? ((c[j] - a[j]) / (c[0] - a[0])) * L : b[j] - a[j]
    out[j] = (2 * x3 - 3 * x2 + 1) * a[j] + (x3 - 2 * x2 + x) * m0 + (3 * x2 - 2 * x3) * b[j] + (x3 - x2) * m1
  }
  return out
}

/* ───────── recortes de charla.webp (792×1721) ───────── */
const TW = 792, TH = 1721
const caja = (x, y, w, h) => ({ rec: [x / TW, y / TH, w / TW, h / TH], w: (w / TW) * PANT_W, h: (h / TH) * PANT_H, x: ((x + w / 2) / TW - 0.5) * PANT_W, y: (0.5 - (y + h / 2) / TH) * PANT_H })
const RESP = caja(105, 401, 650, 161), CITAS = [caja(116, 449, 338, 59), caja(116, 496, 502, 59)], PARCHE = caja(96, 396, 676, 232)

export default class Voz {
  constructor({ env, movil }) {
    this.env = env; this.movil = movil
    this.escena = new THREE.Scene(); this.camara = new THREE.PerspectiveCamera(35, 1, 0.05, 90)
    this.mira = { brillo: 0.17, raya: 0.4, vineta: 0.42 }
    this.k = []; this.punt = new THREE.Vector3(1.5, 0, 2.5); this.rayo = new THREE.Raycaster(); this.piso = new THREE.Plane(new THREE.Vector3(0, 1, 0), -0.15); this.q = new THREE.Vector3(); this.sig = 0
    this.pa = new THREE.Vector3(); this.pb = new THREE.Vector3(); this.qa = new THREE.Quaternion(); this.qb = new THREE.Quaternion(); this.eu = new THREE.Euler(0, 0, 0, 'YXZ'); this.sb = new THREE.Vector3()
  }
  async cargar() {
    const [hoy, charla] = await Promise.all([textura('hoy-2.webp'), textura('charla.webp')]), s = this.escena, mv = this.movil
    this.cupula = new Cupula({ luz: [0.0042, 0.0068, 0.0195], iris: [0.0022, 0.0008, 0.0062] }); s.add(this.cupula.malla)
    const tel = this.tel = new Telefono(this.env, hoy); tel.u.b.value = charla; this.metal = tel.grupo.children[0].material; s.add(tel.grupo)
    const te = this.teclas = new Teclas(mv ? { G: 0.31, rx: 8, rz: 9.2, cz: -1.8, tel } : { G: 0.27, rx: 11.4, rz: 9.7, cz: -2.7, tel }); s.add(te.malla)
    te.u.luzH.value = this.cupula.u.luz.value; te.u.fondo.value = this.cupula.u.fondo.value
    this.polvo = new Polvo(mv ? 20 : 46, { caja: [13, 3.4, 9], centro: [0, 1.7, 0], tam: 0.8, b: [0.7, 0.36, 1] }); s.add(this.polvo.malla)
    this.halo = this.neblina(te.u); s.add(this.halo)
    // Hueco de la respuesta: rellena la pantalla con su propio fondo hasta que llegan las citas.
    this.up = { m: { value: charla }, mix: tel.u.mix, on: tel.u.on, listo: { value: 0 }, sombra: { value: 0 }, tapa: { value: 1 } }
    const parche = this.parche = new THREE.Mesh(new THREE.PlaneGeometry(PARCHE.w, PARCHE.h), new THREE.ShaderMaterial({
      uniforms: this.up, transparent: true, depthWrite: false,
      vertexShader: 'varying vec2 u; void main(){ u=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }',
      fragmentShader: `varying vec2 u; uniform sampler2D m; uniform float mix,on,listo,sombra,tapa; vec3 f(float x,float y){ return textureLod(m,vec2(x/${TW}.,1.-y/${TH}.),2.).rgb; }
        void main(){ float x=96.+u.x*676., y=396.+(1.-u.y)*232.; vec3 c=y<583.?f(x,390.)*(1.-smoothstep(396.,574.,y))+f(x,572.)*smoothstep(396.,574.,y):f(x,580.)*(1.-smoothstep(583.,628.,y))+f(x,632.)*smoothstep(583.,628.,y);
          vec2 q=abs(vec2(x-452.,y-498.))-vec2(290.,58.); float s=length(max(q,0.)); c*=1.-.62*sombra*exp(-s*s/900.);
          float g=(1.-y/${TH}.)*.8+x/${TW}.*.35, k=smoothstep(-.06,.06,mix*1.3-.08-(1.15-g));
          k*=y<583.?tapa:1.-smoothstep(0.,.08,listo*1.1-u.x); k*=smoothstep(0.,.006,u.x)*smoothstep(1.,.98,u.x); gl_FragColor=vec4(c*on,k); }`,
    })); parche.position.set(PARCHE.x, PARCHE.y, 0.0545); parche.renderOrder = 1; tel.grupo.add(parche); tel.vidrio.renderOrder = 2
    // La respuesta, despegada de la pantalla, y las dos citas que caen en ella.
    this.resp = new Tarjeta(this.env, charla, RESP.rec, RESP.w, RESP.h, 0.034, { grueso: 0.016 }); tel.grupo.add(this.resp.grupo)
    this.citas = CITAS.map((c, i) => {
      const o = new Tarjeta(this.env, charla, c.rec, c.w, c.h, 0.024, { grueso: 0.014, canto: i ? 0xa58cff : 0x8fc0ff }); o.meta = new THREE.Object3D(); o.meta.position.set(c.x - RESP.x, c.y - RESP.y, 0.018); this.resp.grupo.add(o.meta); s.add(o.grupo); return o
    })
    for (const o of [this.resp, ...this.citas]) o.grupo.traverse((m) => { if (m.isMesh) m.renderOrder = 3 })
    const l = new THREE.DirectionalLight(0xbfd0ff, 0.5); l.position.set(-3, 4, 3); s.add(l)
  }
  /** La voz también enciende el aire: anillos de luz a ras de las teclas. */
  neblina(u) {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(24, 20).rotateX(-Math.PI / 2), new THREE.ShaderMaterial({
      uniforms: u, transparent: true, depthWrite: false, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor, blendSrcAlpha: THREE.ZeroFactor, blendDstAlpha: THREE.OneFactor,
      vertexShader: 'varying vec3 vW; varying vec4 vC; void main(){ vec4 w=modelMatrix*vec4(position,1.); vW=w.xyz; vC=projectionMatrix*viewMatrix*w; gl_Position=vC; }',
      fragmentShader: `float c2(float x){return x*x;} varying vec3 vW; varying vec4 vC; uniform vec4 zona; uniform float velo,abanico; ${CAMPO}
        void main(){ float d=length(vW.xz), k=clamp(.5+vW.x/abanico,0.,1.); vec3 c=mix(mix(vec3(.05,.33,1.),vec3(.18,.2,1.),smoothstep(0.,.5,k)),vec3(.5,.07,1.),smoothstep(.5,.9,k));
          float a=c2(dictado(d))*.16*(1.-calma)*exp(-d/crece); if(golpe>0.&&golpe<17.) a+=(1.6*exp(-c2((d-golpe-.7)/.10))+.34*exp(-c2((d-golpe)/.8)))*exp(-golpe*.12);
          a*=smoothstep(.35,.9,d)*smoothstep(9.5,5.,d); vec2 z=(vC.xy/vC.w-zona.xy)/zona.zw; a*=1.-velo*(1.-smoothstep(.45,1.2,length(z))); gl_FragColor=vec4(c*a,0.); }`,
    })); m.position.y = 0.42; m.renderOrder = 1; m.frustumCulled = false; return m
  }
  /** Suelta un anillo en el campo. */
  gota(x, z, f, t) { this.teclas.u.gotas.value[this.sig].set(x, z, t, f); this.sig = (this.sig + 1) % 5 }

  reposa() { this.act = 0; this.otra = this.sola = 0; this.punt.set(1.5, 0, 2.5); for (const g of this.teclas.u.gotas.value) g.z = -99 }
  tick({ p, e, s, t, dt, px, py, pv, vertical, asp }) {
    const u = p + (e - 1) * CORTE + s * CORTE, f = this.teclas.u, niv = nivel(p), dicho = tramo(INI, DB, p)
    const calma = suave(0.562, 0.59, p), golpe = (p - GOLPE) * 118, choque = p > GOLPE ? Math.exp(-(p - GOLPE) * 46) : 0
    const habla = ventana(0.04, 0.12, 0.555, 0.575, p), viva = habla * (0.5 + 0.5 * Math.abs(Math.sin(t * 2.9) * Math.sin(t * 1.63 + 0.6)))
    // Campo
    f.abanico.value = vertical ? 6 : mez(10.5, 6.5, suave(0.66, 0.85, p))   // cuánto campo abarca el paso de hielo a violeta
    f.t.value = t; f.p.value = p; f.habla.value = habla; f.crece.value = mez(4, 14, dicho); f.calma.value = calma; f.golpe.value = golpe
    f.luces.value = mez(1, 0.9, suave(0.7, 0.85, p)); f.pon.value = 1 + niv * 1.2 + choque * 3
    // Puntero: levanta una ola y deja anillos detrás. En móvil las olas nacen solas.
    const c = this.camara; this.rayo.setFromCamera(this.q.set(px, py, 0), c)
    const w = this.rayo.ray.intersectPlane(this.piso, this.q), dentro = w && w.z > -9 && w.z < 6 && Math.abs(w.x) < 11
    if (dentro) { this.punt.lerp(w, 1 - Math.exp(-dt / 0.12)); if (pv > 0.25 && t > (this.otra ?? 0)) { this.otra = t + 0.34; this.gota(w.x, w.z, 0.35 + 0.4 * Math.min(pv, 1), t) } }
    if (this.movil && t > (this.sola ?? 0)) { this.sola = t + 1.9; this.gota(3.2 * Math.sin(t * 1.7), 1.2 + 2.2 * Math.cos(t * 2.3), 0.75, t) }
    this.act = pv > 0.03 ? 1 : seguir(this.act ?? 0, 0, 2.2, dt); f.empuje.value = seguir(f.empuje.value, dentro ? this.act * (0.45 + 0.7 * Math.min(pv, 1)) : 0, 0.3, dt); f.punt.value.set(this.punt.x, this.punt.z)
    const fin = suave(0.64, 0.74, p); f.velo.value = vertical ? 0 : mez(0.88, 0.72, fin); f.zona.value.set(-0.62, mez(-0.08, 0.04, fin), 0.7, mez(0.48, 0.36, fin))

    // Teléfono: escucha, se gira de frente y al final se acerca.
    const cerca = entraSale(tramo(0.66, 0.82, p)), g = this.tel, gy = mez(-0.62, -0.16, suave(0.05, 0.6, p))
    g.pose(0, mez(1.36, 0.76, cerca) + 0.028 * Math.sin(t * 1.3) + 0.03 * niv + 0.05 * choque, 0, -0.05 + 0.012 * Math.sin(t * 0.9) - 0.06 * choque, mez(gy, vertical ? -0.1 : -0.2, cerca) + 0.05 * Math.sin(t * 0.6) + px * 0.07, 0.012 * Math.sin(t * 0.8), 1 + 0.014 * niv + 0.02 * choque)
    g.u.mix.value = entraSale(tramo(0.585, 0.665, p)); g.u.on.value = 1.12 + 0.35 * niv + 1.1 * choque
    cerca > 0 ? g.u.brillo.value.set(0.5, 0.02, 0.62, (0.05 + 0.012 * Math.sin(t * 1.1)) * cerca) : g.u.brillo.value.set(0.7765, 0.1267, 0.075 + 0.05 * niv, (0.2 * viva + 0.8 * niv) * (1 - calma))
    g.grupo.updateMatrixWorld(); f.telInv.value.copy(g.grupo.matrixWorld).invert(); f.telPos.value.copy(g.grupo.position); f.giro.value.set(Math.cos(g.grupo.rotation.y), -Math.sin(g.grupo.rotation.y)); f.cierre.value = cerca
    this.metal.envMapIntensity = 1.15 + 0.7 * niv + 2.2 * choque

    // Las dos citas: se levantan sobre sus columnas y vuelan a la respuesta.
    const cae = suave(0.7, 0.76, p)
    const despega = entraSale(tramo(0.782, 0.88, p)), aire = 0.012 * Math.sin(t * 1.1)
    const r = this.resp; r.opacidad(suave(0.758, 0.772, p)); r.u.luz.value = 1 + 0.18 * despega; r.u.barre.value = mez(-0.3, 1.5, tramo(0.79, 0.9, p)); r.canto.emissiveIntensity = 0.3 + 0.9 * ventana(0.77, 0.79, 0.8, 0.9, p)
    r.grupo.position.set(RESP.x - (vertical ? 0.02 : 0.1) * despega, RESP.y - 0.003 * despega + aire * despega, 0.062 + 0.34 * despega); r.grupo.rotation.set(-0.03 * despega, 0.16 * despega, 0.012 * despega); r.grupo.scale.setScalar(1 + 0.17 * despega)
    r.grupo.updateMatrixWorld()
    for (let i = 0; i < 2; i++) {
      const o = this.citas[i], C = CITAS[i], sube = rebote(tramo(0.6 + i * 0.018, 0.69 + i * 0.018, p)), k = entraSale(i ? tramo(0.712, 0.772, p) : tramo(0.7, 0.762, p)), esc = vertical ? 1.75 : 1.95
      const x = i ? (vertical ? 0.24 : 0.36) : (vertical ? -0.42 : -0.6), z = i ? 0.95 : 1.4, alt = i ? 0.74 : 0.44, v = f.col.value[i], b = f.colB.value[i]
      v.set(x, z, alt * sube * (1 - cae), (0.75 + 0.12 * Math.sin(t * 2 + i)) * sube * (1 - cae)); b.set(C.w * esc * 0.5, 0.2, 0)
      o.opacidad(suave(0.605 + i * 0.018, 0.63 + i * 0.018, p) * (p < 0.773 ? 1 : 0))   // al posarse, la tarjeta ya muestra lo mismo
      this.pa.set(x, alt * sube + 0.055 + C.h * esc * 0.5 + 0.012 * Math.sin(t * 1.5 + i * 2), z); this.qa.setFromEuler(this.eu.set(-0.08, -0.12, 0)); o.meta.matrixWorld.decompose(this.pb, this.qb, this.sb)
      o.grupo.position.lerpVectors(this.pa, this.pb, k); o.grupo.position.y += (i ? 0.02 : 0.4) * Math.sin(k * Math.PI); o.grupo.position.z += 0.3 * Math.sin(k * Math.PI)
      o.grupo.quaternion.slerpQuaternions(this.qa, this.qb, k); o.grupo.scale.setScalar(mez(esc, this.sb.x, k)); o.u.luz.value = mez(1.25, 1, k); o.canto.emissiveIntensity = mez(0.9, 0.3, k)
      o.u.barre.value = mez(-0.4, 1.6, tramo(0.63 + i * 0.018, 0.71, p))
    }
    this.up.listo.value = suave(0.8, 0.88, p); this.up.sombra.value = despega; this.parche.visible = p > 0.58

    this.halo.visible = p > DA && p < 0.72
    this.polvo.u.t.value = t; this.polvo.u.h.value = innerHeight; this.polvo.u.op.value = 0.7 + niv * 0.5
    this.cupula.u.t.value = t; this.cupula.u.foco.value = 1

    // Cámara: cae al campo, avanza en arco rasante y se va de lado.
    const K = clave(vertical ? ALTA : ANCHA, u, this.k), quieta = 1 - lim(s * 2)
    const ancho = Math.max(1, (vertical ? 0.46 : 1.55) / asp)   // en pantallas angostas abre el lente para que todo quepa
    c.fov = 2 * THREE.MathUtils.RAD2DEG * Math.atan(Math.tan((K[7] / 2) * THREE.MathUtils.DEG2RAD) * ancho); c.position.set(K[1] + (px * 0.22 + 0.05 * Math.sin(t * 0.43)) * quieta, Math.max(0.45, K[2] + (py * 0.12 + 0.025 * Math.sin(t * 0.61)) * quieta), K[3])
    c.lookAt(K[4], K[5], K[6]); c.rotateZ(K[8] + 0.012 * choque * Math.sin(p * 900)); encuadre(c, K[9], K[10])
    this.mira.brillo = 0.16 + 0.05 * niv + 0.12 * choque; this.mira.raya = 0.35 + 0.4 * choque
  }
}
