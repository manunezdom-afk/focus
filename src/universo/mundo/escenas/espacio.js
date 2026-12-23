// Espacio: el día es una fila de monolitos de vidrio con luz dentro. Queda un hueco,
// Focus lo mide y baja un bloque nuevo que espera flotando a que tú decidas.
import * as THREE from 'three'
import { Reflector } from 'three/examples/jsm/objects/Reflector.js'
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js'
import { Chispas, Cupula, Polvo, rotulo } from '../piezas.js'
import { LETRA, RUIDO, TAU, encuadre, entra, lienzo, lim, mez, sale, seguir, suave, tramo } from '../util.js'

const W = 1.5, F = 0.72, PASO = 1.62                      // ancho, fondo y distancia entre bloques
const FLOTA = 0.5                                         // altura a la que espera la propuesta
const SUMA = { transparent: true, depthWrite: false, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor, blendSrcAlpha: THREE.ZeroFactor, blendDstAlpha: THREE.OneFactor }
const COL = {
  ingles: [[0.40, 0.26, 0.95], [0.30, 0.22, 0.80]], reunion: [[0.95, 0.33, 0.46], [0.66, 0.20, 0.50]],
  iris: [[0.13, 0.27, 1.0], [0.46, 0.17, 1.0]], almuerzo: [[0.95, 0.58, 0.22], [0.74, 0.36, 0.18]], entrenar: [[0.20, 0.86, 0.62], [0.12, 0.60, 0.62]],
}
const LUZ = [0.009, 0.0142, 0.037], IRIS = [0.004, 0.0018, 0.012], FONDO = [0.0011, 0.0016, 0.004]
const v3 = (a) => `vec3(${a.map((x) => x.toFixed(4)).join(',')})`
// La zona del texto se apaga por pantalla. En el reflejo la cámara está bajo el piso y la x va al revés.
const ZONA = `uniform vec4 zona; float penumbra(vec4 cl){ vec2 n=cl.xy/cl.w; if(cameraPosition.y<0.) n.x=-n.x; return 1.-zona.z*(zona.w>.5?smoothstep(zona.x,zona.y,n.y):1.-smoothstep(zona.x,zona.y,n.x)); }`

// Lo lejano se funde con el mismo horizonte de la cúpula: piso, bloques y cielo no dejan costura.
const CIELO = `float cuad(float x){ return x*x; } uniform vec2 niebla; vec3 cielo(vec3 d){ float f=max(0.,-d.z); return ${v3(FONDO)}+${v3(LUZ)}*(.25+.9*pow(f,6.)+.28*pow(f,3.))+${v3(IRIS)}*exp(-cuad((d.x-.45)*1.6))*.49*f; }`

/** Curva suave que pasa por todas las claves [p, ...valores], sin frenar en cada una. */
function camino(claves, p, out) {
  let i = 0; while (i < claves.length - 2 && p > claves[i + 1][0]) i++
  const a = claves[i], b = claves[i + 1], z = claves[i - 1] ?? a, c = claves[i + 2] ?? b, h = b[0] - a[0], k = lim((p - a[0]) / h), k2 = k * k, k3 = k2 * k
  for (let j = 1; j < a.length; j++) {
    const m0 = i ? (b[j] - z[j]) / (b[0] - z[0]) * h : 0, m1 = claves[i + 2] ? (c[j] - a[j]) / (c[0] - a[0]) * h : 0
    out[j - 1] = (2 * k3 - 3 * k2 + 1) * a[j] + (k3 - 2 * k2 + k) * m0 + (-2 * k3 + 3 * k2) * b[j] + (k3 - k2) * m1
  }
  return out
}

/* ───────── monolito de vidrio esmerilado con luz propia ───────── */
class Bloque {
  constructor(esc, geo, env, [c1, c2], hora, titulo, { viva = 0, lejos = 0 } = {}) {
    const A = esc.A
    const sello = lienzo(840, Math.round(840 * A / W), (g, w) => {      // la tipografía va dentro del material: así se graba y se refleja
      const e = w / W, y = (m) => (A - m) * e; g.fillStyle = '#000'; g.fillRect(0, 0, w, A * e); if (!hora) return
      g.fillStyle = '#fff'; g.textBaseline = 'alphabetic'
      g.font = `600 ${0.36 * e}px ${LETRA}`; g.letterSpacing = `${-0.012 * e}px`; g.fillText(hora, 0.3 * e, y(A - 0.62))
      g.font = `500 ${0.196 * e}px ${LETRA}`; g.letterSpacing = `${-0.003 * e}px`; titulo.split('\n').forEach((l, i) => g.fillText(l, 0.31 * e, y(A - 1.08 - i * 0.235)))
    })
    sello.colorSpace = THREE.NoColorSpace
    this.u = { c1: { value: new THREE.Vector3(...c1) }, c2: { value: new THREE.Vector3(...c2) }, sello: { value: sello }, nivel: { value: 1 }, blanco: { value: 0 }, letra: { value: hora ? 1 : 0 }, viva: { value: viva }, lejos: { value: lejos }, op: { value: 1 } }
    const m = this.mat = new THREE.MeshPhysicalMaterial({ color: new THREE.Color(0.02 + c1[0] * 0.05, 0.02 + c1[1] * 0.05, 0.025 + c1[2] * 0.05), roughness: 0.3, metalness: 0, clearcoat: 1, clearcoatRoughness: 0.07, envMap: env, envMapIntensity: 0.85, transparent: viva > 0 })
    m.onBeforeCompile = (s) => {
      Object.assign(s.uniforms, this.u, esc.comun)
      s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vL,vNL,vO,vP; varying vec4 vCl;')
        .replace('#include <project_vertex>', '#include <project_vertex>\nvL=position; vNL=normal; vP=(modelMatrix*vec4(position,1.)).xyz; vO=(inverse(modelMatrix)*vec4(cameraPosition,1.)).xyz; vCl=gl_Position;')
      s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>
          ${RUIDO} ${ZONA} ${CIELO}
          varying vec3 vL,vNL,vO,vP; varying vec4 vCl; uniform vec3 c1,c2,irisCol; uniform sampler2D sello; uniform float t,nivel,blanco,letra,viva,lejos,op,golpe; uniform vec4 iris; uniform vec2 destello;
          const vec3 B=vec3(${(W / 2).toFixed(4)},${(A / 2).toFixed(4)},${(F / 2).toFixed(4)});`)
        .replace('#include <emissivemap_fragment>', `
          vec3 nl=normalize(vNL), rd=refract(normalize(vL-vO),nl,.74); vec3 q1=(sign(rd)*B-vL)/(rd+1e-5*sign(rd)); float lar=clamp(min(min(q1.x,q1.y),q1.z),0.,2.6);
          // Luz por dentro: se suma a lo largo del rayo refractado, así tiene hondura y cambia al moverse.
          float ac=0.; for(int i=0;i<7;i++){ vec3 q=vL+rd*lar*(float(i)+.5)/7.; float y=q.y/(B.y*2.)+.5; ac+=(.075+.85*pow(1.-clamp(y,0.,1.),2.7))*(1.18-.5*abs(q.x)/B.x)*(1.25-.7*abs(q.z)/B.z); }
          ac*=lar/7.*1.25/(.45+lar*.8);
          float gx=clamp(vL.x/(B.x*2.)+.5+rd.x*.2,0.,1.); vec3 cc=mix(c1,c2,gx);
          vec3 em=cc*ac;
          vec2 fr2=vL.xy*vec2(1.,1.)+rd.xy*.35;
          if(viva>0.){ // iris: corrientes de luz que se mueven dentro del vidrio
            float a=nube(fr2*1.25+vec2(t*.06,-t*.10)), b=nube(fr2*1.9+a*2.4+vec2(-t*.05,t*.07)), h=pow(1.-abs(b*2.-1.),4.), y=vL.y/(B.y*2.)+.5;
            em*=.66+.80*b; em+=mix(vec3(.22,.46,1.),vec3(.62,.34,1.),clamp(gx+.4*(a-.45),0.,1.))*h*(.10+.20*pow2(1.-gx*.6))*mix(1.15,.42,y)*viva; }
          else em*=.86+.28*nube(fr2*1.6+c1.xy*9.);
          // Cantos: el vidrio guarda luz en el filo.
          vec3 bo=B-abs(vL); float f1=min(max(bo.x,step(.5,abs(nl.x))*9.),min(max(bo.y,step(.5,abs(nl.y))*9.),max(bo.z,step(.5,abs(nl.z))*9.)));
          em+=mix(cc,vec3(.75,.84,1.),.35)*(exp(-f1*26.)*.34+exp(-f1*6.)*.07);
          em*=nivel;
          // Luces de estudio que resbalan por el vidrio: filo de arriba y dos franjas blandas en la cara.
          vec3 Nw=inverseTransformDirection(normalize(vNormal),viewMatrix), Rw=reflect(normalize(vP-cameraPosition),Nw);
          em+=vec3(.70,.82,1.)*smoothstep(.25,.7,nl.y)*(1.-smoothstep(.80,.97,nl.y))*(cameraPosition.y<0.?.2:.95);
          float fr0=Rw.x*1.1+Rw.y*.42, al0=smoothstep(.25,1.,vL.y/(B.y*2.)+.5); float ba0=.10*smoothstep(.07,.0,abs(fr0-destello.x))+.05*smoothstep(.018,.0,abs(fr0-destello.x-.105))+.08*smoothstep(.06,.0,abs(fr0-destello.y));
          em+=vec3(.66,.78,1.)*ba0*al0*step(.6,nl.z);
          // Lo que alumbran el bloque nuevo y el golpe sobre los demás.
          if(viva<=0.){ vec3 di=iris.xyz-vP; float dd=length(max(abs(di)-B,0.)); em+=irisCol*iris.w*(exp(-dd*3.4)*.42*(.3+1.5*max(dot(Nw,normalize(di)),0.))+exp(-dd*1.1)*.05); }
          vec3 dg=vec3(0.,.05,.42)-vP; float lg=length(dg*vec3(.55,1.,1.)); em+=vec3(.62,.76,1.)*golpe*exp(-lg*(viva>0.?1.7:1.25))*(.35+.65*max(dot(Nw,normalize(dg)),0.))*(viva>0.?1.1:1.5);
          if(nl.z>.6){
            vec2 uv=vec2(vL.x/(B.x*2.)+.5,vL.y/(B.y*2.)+.5); float bl=lejos*3.2;
            // Barra encendida, embutida en el vidrio.
            vec2 bq=abs(vL.xy-vec2(-B.x+.16,B.y-.93))-vec2(.021,.58); float bd=length(max(bq,0.))+min(max(bq.x,bq.y),0.)-.012; float ba=1.-smoothstep(-.004-.03*lejos,.004+.03*lejos,bd);
            vec3 cb=mix(c1,vec3(1.,.97,.98),.36); em+=(cb*ba*2.3+mix(c1,cb,.4)*exp(-max(bd,0.)*11.)*.30)*nivel*step(.01,letra);
            float le=texture2D(sello,uv,bl).r, so=texture2D(sello,uv+vec2(-.0022,.0042),bl).r, re=texture2D(sello,uv+vec2(.0014,.0030),bl+1.).r, ha=texture2D(sello,uv,5.2).r;
            // Grabado: sombra en el filo de arriba, luz en el de abajo y un halo tenue en el vidrio.
            em=mix(em,vec3(.93,.95,1.)*mix(.46,.92,so),le*letra); em*=1.-.34*max(so-le,0.)*letra; em+=(vec3(.55,.62,.8)*max(re-le,0.)*.22+mix(cc,vec3(1.),.5)*ha*.10)*letra;
          }
          float fre=pow(1.-clamp(abs(dot(normal,normalize(vViewPosition))),0.,1.),3.); em+=mix(cc,vec3(.7,.8,1.),.4)*fre*.5*nivel;
          vec2 qb=vL.xy/B.xy; totalEmissiveRadiance=mix(em,mix(cc*2.4,vec3(.84,.91,1.)*8.,exp(-dot(qb,qb)*mix(5.,.35,blanco))),blanco);`)
        .replace('#include <opaque_fragment>', `
          float leja=length(vViewPosition), nie=exp(-max(leja-niebla.x,0.)*niebla.y);
          outgoingLight=mix(cielo(normalize(vP-cameraPosition)),outgoingLight*penumbra(vCl),nie); diffuseColor.a=op*(viva>0.&&zona.w>.5?smoothstep(.05,.5,penumbra(vCl)):1.);
          #include <opaque_fragment>`)
    }
    this.malla = new THREE.Mesh(geo, m); this.malla.position.y = A / 2
  }
}

/* ───────── piso: espejo negro con el marco del hueco, charcos de luz y la onda del golpe ───────── */
class Piso {
  constructor(esc, res) {
    const luces = [[-2 * PASO, 0, COL.ingles[0], 0.5], [-PASO, 0, COL.reunion[0], 1], [PASO, 0, COL.almuerzo[0], 1]]
    const shader = {
      name: 'PisoEspejo',
      uniforms: { tDiffuse: { value: null }, textureMatrix: { value: null }, color: { value: null } },
      vertexShader: 'uniform mat4 textureMatrix; varying vec4 vR,vCl; varying vec3 vW; void main(){ vR=textureMatrix*vec4(position,1.); vec4 w=modelMatrix*vec4(position,1.); vW=w.xyz; gl_Position=projectionMatrix*viewMatrix*w; vCl=gl_Position; }',
      fragmentShader: `float c2(float x){return x*x;} ${RUIDO} ${ZONA} ${CIELO} uniform sampler2D tDiffuse; uniform vec3 color,irisCol; uniform float t,golpe; uniform vec4 iris,marco,onda; varying vec4 vR,vCl; varying vec3 vW;
        float caja(vec2 p,vec2 b,float r){ vec2 q=abs(p)-b+r; return length(max(q,0.))+min(max(q.x,q.y),0.)-r; }
        void main(){
          vec2 p=vW.xz; vec3 V=cameraPosition-vW; float dist=length(V); V/=dist; vec2 g=vec2(0.); vec3 luz=vec3(0.);
          vec2 q=p*vec2(1.1,2.2); float a0=ruido(q*2.+t*.1)+.5*ruido(q*5.-t*.13); g+=vec2(a0-.75)*.0016;
          // Onda del golpe: dos anillos que corren y doblan el reflejo.
          float s=onda.x; if(s>=0.&&s<4.){ float r=length(p*vec2(.86,1.))+1e-4; for(int i=0;i<2;i++){ float si=s-float(i)*.13; if(si<0.) continue; float R=.55+3.6*pow(si,.72)*(1.-.35*float(i)), an=.10+.42*si, k=(r-R)/an, env=exp(-k*k)*exp(-si*1.35); g+=p/r*cos(k*4.6)*env*.05; luz+=vec3(.42,.60,1.)*env*env*(1.1+3.*exp(-si*7.))*(.6+.4*sin(k*9.)); } }
          // Reflejo que se difumina con la distancia al objeto, como un piso pulido de verdad.
          float L=max(p.y-${(F / 2).toFixed(2)},0.)/max(abs(V.z),.05), ro=.0014+.030*L/(L+dist); vec2 uv=vR.xy/vR.w+g; vec3 c=vec3(0.); float w=0., gi=azar1(gl_FragCoord.xy)*6.283;
          for(int i=0;i<${esc.movil ? 10 : 18};i++){ float k=(float(i)+.5)/${esc.movil ? 10 : 18}., an=float(i)*2.39996+gi*.2, m=exp(-k*1.6); vec2 o=vec2(cos(an)*.42,sin(an))*sqrt(k)*ro; c+=min(texture2D(tDiffuse,clamp(uv+o,.002,.998)).rgb,vec3(3.5))*m; w+=m; }
          float f=.055+.945*pow(1.-clamp(V.y,0.,1.),5.); c=c/w*(.10+.92*f)*(1.-.16*smoothstep(.3,.8,nube(p*3.1)));
          // Luz que cada bloque derrama al pie.
          ${luces.map(([x, z, col, k]) => `luz+=${v3(col)}*${(0.055 * k).toFixed(3)}*exp(-max(caja(p-vec2(${x.toFixed(2)},${z.toFixed(2)}),vec2(${(W / 2).toFixed(2)},${(F / 2).toFixed(2)}),.05),0.)*3.2);`).join('\n')}
          float di=max(caja(p-iris.xz,vec2(${(W / 2 - 0.1).toFixed(2)},${(F / 2 - 0.1).toFixed(2)}),.1),0.), al=max(iris.y-${(esc.A / 2).toFixed(3)},0.);
          luz+=irisCol*iris.w*(.40*exp(-di*(2.6/(1.+al*1.3)))/(1.+al*al*1.3)+.05*exp(-di*.7)/(1.+al));
          // Marco del hueco: x intensidad, y barrido (−1…1), z pulso que se abre.
          float d=caja(p,vec2(${(W / 2 - 0.03).toFixed(3)},${(F / 2 - 0.01).toFixed(3)}),.045), aa=max(fwidth(d),.0012), xx=p.x/${(W / 2).toFixed(3)};
          float ve=1.-smoothstep(marco.y-.03,marco.y+.03,xx), li=1.-smoothstep(.0055,.0055+aa*1.3,abs(d)); li*=min(1.,.0075/aa+.35);
          luz+=vec3(.50,.68,1.)*marco.x*ve*(li*4.2+exp(-abs(d)*24.)*.42+exp(-max(d,0.)*5.)*.05+step(d,0.)*.05);
          float ps=marco.z; luz+=vec3(.34,.46,1.)*marco.w*exp(-c2((d-ps*1.25)/(.02+.10*ps)))*(1.-ps)*(1.-ps)*.55*step(0.,d);
          luz+=vec3(.55,.72,1.)*exp(-c2((xx-marco.y)*26.))*smoothstep(.03,-.02,d)*marco.x*2.2*step(marco.y,1.05);
          luz+=vec3(.62,.78,1.)*golpe*(exp(-max(d,0.)*2.)*.55+exp(-max(d,0.)*9.)*1.5)*step(-.04,d);
          c+=luz*(.75+.5*a0); c+=vec3(.0010,.0016,.0040);
          float pe=penumbra(vCl); c=c*pe+cielo(-V)*exp(-V.y*13.)*(1.-pe)*.9; gl_FragColor=vec4(mix(cielo(-V),c,exp(-max(dist-niebla.x,0.)*niebla.y)),1.); }`,
    }
    const m = this.malla = new Reflector(new THREE.PlaneGeometry(70, 70), { textureWidth: res, textureHeight: res, multisample: 0, shader, clipBias: 0.001 })
    // Reflector clona los uniformes: se enlazan después para compartirlos con los bloques.
    this.u = Object.assign(m.material.uniforms, esc.comun, { marco: { value: new THREE.Vector4(0, -1.2, 0, 0) }, onda: { value: new THREE.Vector4(-1, 0, 0, 0) } })
    m.rotation.x = -Math.PI / 2; m.frustumCulled = false
    const dibuja = m.onBeforeRender; m.onBeforeRender = (r, e, c) => { esc.reflejando(true); dibuja.call(m, r, e, c); esc.reflejando(false) }
  }
}

const luzPlano = (u, frag, extra = '') => new THREE.ShaderMaterial({ uniforms: u, side: THREE.DoubleSide, ...SUMA, vertexShader: 'varying vec2 v; varying vec4 vCl; varying vec3 vL; void main(){ v=uv; vL=position; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); vCl=gl_Position; }', fragmentShader: `varying vec2 v; varying vec4 vCl; varying vec3 vL; ${ZONA} ${extra} ${frag}` })

export default class Espacio {
  constructor({ env, movil }) {
    this.env = env; this.movil = movil
    this.escena = new THREE.Scene(); this.camara = new THREE.PerspectiveCamera(35, 1, 0.01, 90)
    this.mira = { brillo: 0.15, raya: 0.2, vineta: 0.4, ca: 0.0004 }
    this.A = innerWidth / innerHeight < 0.85 ? 2.25 : 1.86       // en vertical los monolitos son más altos: llenan mejor
    this.comun = { t: { value: 0 }, zona: { value: new THREE.Vector4(-0.62, 0.1, 0.9, 0) }, niebla: { value: new THREE.Vector2(9, 0.12) }, iris: { value: new THREE.Vector4(0, 9, 0, 0) }, irisCol: { value: new THREE.Vector3(0.26, 0.30, 1) }, golpe: { value: 0 }, destello: { value: new THREE.Vector2(0.1, -0.2) } }
    this.pos = new THREE.Vector3(0, 9, 0); this.vel = new THREE.Vector3(); this.estado = null; this.op = 1; this.tg = -99; this.p = 0; this.k = []; this.aux = new THREE.Vector3()
  }
  async cargar() {
    const s = this.escena, A = this.A, env = this.env, m = this.movil
    this.cupula = new Cupula({ luz: LUZ, iris: IRIS, fondo: FONDO }); s.add(this.cupula.malla)
    const geo = new RoundedBoxGeometry(W, A, F, m ? 3 : 5, 0.05)
    const pone = (nombre, x, z, giro, hora, titulo, o) => { const b = new Bloque(this, geo, env, COL[nombre], hora, titulo, o); b.x = x; b.malla.position.x = x; b.malla.position.z = z; b.malla.rotation.y = giro; s.add(b.malla); return b }
    this.ingles = pone('ingles', -2 * PASO, 0, 0, '', '')
    this.reunion = pone('reunion', -PASO, 0, 0, '11:30', 'Reunión\nde equipo')
    this.almuerzo = pone('almuerzo', PASO, 0, 0, '13:30', 'Almuerzo')
    this.entrenar = pone('entrenar', 6.0, -5, -0.32, '18:00', 'Entrenar', { lejos: 1 })
    this.iris = pone('iris', 0, 0, 0, '12:30', 'Enviar\nla propuesta', { viva: 1 }); this.iris.malla.renderOrder = 1
    this.piso = new Piso(this, m ? 448 : 768); s.add(this.piso.malla)

    // «Libre», de pie en el hueco.
    const r = rotulo('Libre', { px: 160 }), al = 0.34
    this.uLibre = { mapa: { value: r.tex }, op: { value: 0 }, zona: this.comun.zona }
    this.libre = new THREE.Mesh(new THREE.PlaneGeometry(r.w * al, r.h * al), luzPlano(this.uLibre, 'void main(){ float a=texture2D(mapa,v).a, h=texture2D(mapa,v,5.).a; vec2 b=min(v,1.-v)*vec2(4.,3.); h*=smoothstep(0.,1.,b.x)*smoothstep(0.,1.,b.y); gl_FragColor=vec4((vec3(.70,.82,1.)*a*1.05+vec3(.25,.4,1.)*h*.16)*op*penumbra(vCl),0.); }', 'uniform sampler2D mapa; uniform float op;')); s.add(this.libre)
    // Velo que sube del marco: el volumen libre, apenas insinuado.
    this.uVelo = { op: { value: 0 }, bar: { value: -1 }, t: this.comun.t, zona: this.comun.zona }
    const caja = new THREE.BoxGeometry(W - 0.06, 1, F - 0.02), ix = [...caja.index.array]; caja.setIndex([...ix.slice(0, 12), ...ix.slice(24)]); caja.clearGroups()   // sin tapa ni fondo
    this.velo = new THREE.Mesh(caja, luzPlano(this.uVelo, `void main(){ float y=vL.y+.5, x=vL.x/${(W / 2 - 0.03).toFixed(3)}; float ve=1.-smoothstep(bar-.04,bar+.04,x);
      float bo=exp(-(1.-abs(x))*34.)*.8; gl_FragColor=vec4(vec3(.30,.46,1.)*(exp(-y*5.)*.20+bo*exp(-y*2.6)*.35)*ve*op*penumbra(vCl),0.); }`, 'uniform float op,bar,t;')); s.add(this.velo)
    // La línea que mide el hueco de lado a lado: filo al frente y contorno en profundidad.
    this.uMide = { op: { value: 0 }, zona: this.comun.zona }
    const filo = new THREE.Mesh(new THREE.PlaneGeometry(1.1, A), luzPlano(this.uMide, 'void main(){ float x=(v.x-.5)*1.1; float y=smoothstep(0.,.06,v.y)*smoothstep(1.,.9,v.y); float c=exp(-x*x*26000.)*7.+exp(-abs(x)*46.)*.7; float es=step(x,0.)*exp(x*5.)*.13; gl_FragColor=vec4((vec3(.72,.84,1.)*c+vec3(.24,.40,1.)*es)*y*op*penumbra(vCl),0.); }', 'uniform float op;')); filo.position.set(0, A / 2, F / 2)
    const aro = new THREE.Mesh(new THREE.PlaneGeometry(F, A), luzPlano(this.uMide, `void main(){ vec2 q=abs(v-.5)*vec2(${F.toFixed(2)},${A.toFixed(2)}); vec2 b=vec2(${(F / 2).toFixed(2)},${(A / 2).toFixed(2)})-q; float d=min(b.x,b.y); gl_FragColor=vec4(vec3(.55,.72,1.)*(exp(-d*150.)*3.+exp(-d*9.)*.16)*op*penumbra(vCl),0.); }`, 'uniform float op;')); aro.rotation.y = Math.PI / 2; aro.position.set(0, A / 2, 0)
    this.mide = new THREE.Group(); this.mide.add(filo, aro); s.add(this.mide)
    // Fogonazo del golpe y puerta de luz para la salida cuando el hueco quedó libre.
    this.uFogon = { f: { value: 0 }, zona: this.comun.zona }
    this.fogon = new THREE.Mesh(new THREE.PlaneGeometry(6, 2.4), luzPlano(this.uFogon, 'void main(){ vec2 q=(v-vec2(.5,.36))*vec2(6.,2.4); float c=exp(-q.x*q.x*1.3-abs(q.y)*7.)*5.+exp(-length(q*vec2(.7,1.5))*3.2)*1.6+exp(-q.x*q.x*.35-q.y*q.y*900.)*4.; gl_FragColor=vec4(vec3(.66,.80,1.)*c*f*smoothstep(0.,.2,v.x)*smoothstep(1.,.8,v.x)*smoothstep(1.,.7,v.y),0.); }', 'uniform float f;')); this.fogon.position.set(0, 0.36, F / 2 + 0.06); s.add(this.fogon)
    this.uPuerta = { k: { value: 0 }, zona: { value: new THREE.Vector4(-9, -8, 0, 0) } }
    this.puerta = new THREE.Mesh(new THREE.PlaneGeometry(W * 1.2, A * 1.3), luzPlano(this.uPuerta, 'void main(){ vec2 q=(v-.5)*vec2(2.,2.); float a=mix(.004,1.1,k*k); float x=abs(q.x)/a; gl_FragColor=vec4(mix(vec3(.24,.36,1.),vec3(.85,.92,1.),k)*(exp(-x*x*2.)*(2.+9.*k)+exp(-abs(q.x)*4.)*.6)*smoothstep(1.,.55,abs(q.y))*min(k*6.,1.),0.); }', 'uniform float k;')); this.puerta.position.set(0, A * 0.55, -F / 2 - 0.3); s.add(this.puerta)
    this.chispas = new Chispas(m ? 260 : 720, { vel: 6.6, gravedad: 3.6, tam: 0.0062, arriba: 0.5, ancho: [W * 1.02, 0.03, 0.12], color: [0.68, 0.8, 1] }); this.chispas.u.fuerza.value = 5; const cm = this.chispas.malla.material; cm.fragmentShader = cm.fragmentShader.replace('(1.-vQ.y*vQ.y)', 'max(0.,1.-vQ.y*vQ.y)')   // con MSAA el borde se pasa de 1 y restaba luz
     this.chispas.malla.position.set(0, 0.04, F / 2 + 0.05); this.chispas.a(-1); s.add(this.chispas.malla)
    this.polvo = new Polvo(m ? 90 : 240, { caja: [12, 3.6, 8], centro: [0, 1.7, 1], tam: 0.8 }); s.add(this.polvo.malla)
    // Lo que solo suma luz va después del bloque iris (que es transparente y si no lo taparía).
    for (const o of [this.libre, this.velo, filo, aro, this.fogon, this.puerta, this.chispas.malla, this.polvo.malla]) o.renderOrder = 2
  }
  /** En el reflejo sobra lo que casi no se vería. */
  reflejando(si) { this.polvo.malla.visible = !si; this.fogon.visible = !si && this.uFogon.f.value > 0.002 }
  /** La respuesta de la tarjeta: 'si' lo deja caer en el hueco, 'no' lo aparta. */
  senal(valor) {
    if (this.p < 0.4 || valor === this.estado) return
    this.estado = valor; this.cayo = false
    if (valor === 'si') this.vel.y = Math.max(this.vel.y, 2.6)         // toma impulso antes de caer
  }
  golpear(t) { this.cayo = true; this.tg = t }
  /** Integra el bloque desde donde esté: resorte mientras espera o se aparta, gravedad al caer. */
  mover(p, t, dt, vertical) {
    const q = this.pos, v = this.vel, n = Math.max(1, Math.ceil(dt / 0.007)), h = dt / n
    const baja = 1 - sale(tramo(0.2, 0.42, p), 3.2), base = mez(FLOTA, 8.5, baja) + 0.035 * Math.sin(t * 1.5) * (1 - baja)
    const lejos = vertical ? [0.8, 1.5, -5.5] : [-1.3, 2.35, -6.5]
    for (let i = 0; i < n; i++) {
      let tx = 0, ty = base, tz = 0, wy = 15, wh = 9, z = 1
      if (this.estado === 'no') { const k = suave(0.7, 2, q.y); tx = lejos[0] * k; ty = lejos[1] + 0.06 * Math.sin(t * 0.9); tz = lejos[2] * k; wy = 3.4; wh = 2.3; z = 0.82 }
      else if (this.estado === 'si') { ty = FLOTA + 0.35; wy = 8; wh = 8.5 } else if (Math.abs(q.z) > 0.05) { wy = 6; wh = 6 }
      v.x += ((tx - q.x) * wh * wh - 2 * wh * v.x) * h; v.z += ((tz - q.z) * wh * wh - 2 * wh * v.z) * h; q.x += v.x * h; q.z += v.z * h
      if (this.estado === 'si' && Math.hypot(q.x, q.z) < 0.05) {
        v.y -= 27 * h; q.y += v.y * h
        if (q.y <= 0) { q.y = 0; if (!this.cayo) this.golpear(t); v.y = v.y < -1.2 ? -v.y * 0.17 : 0 }
      } else { v.y += ((ty - q.y) * wy * wy - 2 * z * wy * v.y) * h; q.y += v.y * h }
    }
    this.op = seguir(this.op, this.estado === 'no' ? 0.5 : 1, 0.35, dt)
  }
  tick({ p, e, s, t, dt, px, py, vertical, asp }) {
    this.p = p; if (p < 0.4) { this.estado = null; this.tg = -99 }
    this.mover(p, t, dt, vertical)
    const A = this.A, C = this.comun, q = this.pos, g = t - this.tg, pega = Math.exp(-g / 0.13), sentado = this.cayo && this.estado === 'si' ? 1 - Math.exp(-g / 0.5) : 0
    const cerca = Math.hypot(q.x, q.y * 0.8, q.z), ocupa = 1 - suave(1.1, 2.5, cerca), latido = 0.5 + 0.5 * Math.sin(t * TAU * 0.42), sal = entra(s, 1.7)
    C.t.value = t; C.destello.value.set(0.09 + 0.05 * Math.sin(t * 0.21) + px * 0.07, -0.24 + 0.05 * Math.sin(t * 0.17 + 2) + px * 0.07); C.golpe.value = g < 2 ? pega * 1.15 : 0
    // El bloque nuevo.
    const b = this.iris; b.malla.position.set(q.x, q.y + A / 2, q.z); b.malla.visible = q.y < 7.5
    const quieto = 1 - sentado, cae = tramo(FLOTA, 8, q.y); b.malla.rotation.set(0.012 * Math.sin(t * 1.1) * quieto - 0.05 * cae, 0.018 * Math.sin(t * 0.7) * quieto + 0.1 * q.z / -5.5 * (vertical ? 0.5 : -1.6), 0.01 * Math.sin(t * 0.9) * quieto + 0.07 * cae)
    if (q.y < 0.02) b.malla.rotation.set(0, 0, 0)
    this.nIris = seguir(this.nIris ?? 1, this.estado === 'no' ? 0.72 : this.estado === 'si' ? 1.22 : 1.02 + 0.26 * latido, 0.2, dt)
    b.u.nivel.value = this.nIris * (1 + 0.5 * cae) + 1.1 * (g < 2 ? pega : 0); b.u.op.value = this.op; b.u.blanco.value = this.estado === 'no' ? 0 : entra(tramo(0.45, 1, s), 1.6); b.u.letra.value = 1 - tramo(0.35, 0.7, s)
    C.iris.value.set(q.x, q.y + A / 2, q.z, this.nIris * this.op * (1 - tramo(4, 7.5, q.y)) * (1 + 2.5 * sal))
    // Los vecinos respiran y se estremecen con el golpe.
    for (const [o, k] of [[this.reunion, -1], [this.almuerzo, 1], [this.ingles, -0.5]]) {
      const w = g < 1.6 ? Math.exp(-g * 6.5) : 0, a = Math.cos(g * 44) * w; o.malla.position.set(o.x + k * (0.05 * w * (1 - Math.exp(-g * 60)) + 0.014 * a), A / 2 + Math.abs(k) * 0.03 * w * Math.abs(Math.sin(g * 22)), 0); o.malla.rotation.z = -k * 0.012 * a
      o.u.nivel.value = 0.9 + 0.05 * Math.sin(t * 0.8 + k * 2)
    }
    this.entrenar.u.nivel.value = 1.5
    // El hueco: la línea lo mide, queda encendido y dice «Libre» mientras nadie lo ocupe.
    const med = suave(0.045, 0.185, p), bar = mez(-1.12, 1.12, med), midiendo = med > 0.001 && med < 0.999 ? Math.min(1, Math.sin(med * Math.PI) * 5) : 0
    this.mide.visible = midiendo > 0; this.mide.position.x = bar * W / 2; this.uMide.op.value = midiendo
    const lleno = this.estado === 'si' && this.cayo ? 1 : 0; this.mk = seguir(this.mk ?? 0, 1 - 0.86 * lleno, 0.25, dt)
    const M = this.piso.u.marco.value; M.set((0.55 + 0.45 * latido) * this.mk, bar < 1.1 ? bar : 1.2, (t * 0.42) % 1, med * this.mk * (p > 0.4 && this.estado !== 'si' ? 1 : 0.35))
    this.uLibre.op.value = suave(0.6, 1, med) * (1 - ocupa) * (0.86 + 0.14 * latido) * (1 - sal); this.libre.position.set(0, A * 0.42 + 0.015 * Math.sin(t * 1.2), 0.05); this.libre.visible = this.uLibre.op.value > 0.004
    const alv = mez(1.15, Math.max(0.1, q.y), ocupa); this.velo.scale.y = alv; this.velo.position.y = alv / 2 + 0.004; this.uVelo.op.value = (0.7 + 0.5 * latido + ocupa * 0.9) * this.mk * (1 - lleno); this.uVelo.bar.value = bar < 1.1 ? bar : 1.3; this.velo.visible = med > 0 && !lleno
    // Golpe
    this.uFogon.f.value = g < 1.5 ? Math.exp(-g / 0.10) * 0.34 + 0.07 * Math.exp(-g / 0.5) : 0; this.fogon.visible = this.uFogon.f.value > 0.002
    this.piso.u.onda.value.x = g < 4 ? g : -1; this.chispas.a(g < 2.6 ? g : -1)
    this.uPuerta.k.value = this.estado === 'no' ? tramo(0.05, 0.95, s) : 0; this.puerta.visible = this.uPuerta.k.value > 0
    this.polvo.u.t.value = t; this.polvo.u.h.value = innerHeight; this.polvo.u.op.value = 0.55
    this.cupula.u.t.value = t; this.cupula.u.foco.value = 1
    for (const o of [this.reunion, this.almuerzo, this.iris, this.entrenar, this.ingles]) o.mat.envMapRotation.set(0, 0.10 * Math.sin(t * 0.23) + px * 0.12, 0)
    C.niebla.value.set(vertical ? 14.5 : 9, 0.12)
    const lj = vertical ? lim(0.462 / asp, 0.8, 1.12) : lim(1.6 / asp, 0.94, 1.4)      // la fila cabe igual en pantallas más angostas
    // Cámara: entra lanzada desde la izquierda, recorre la fila y se planta baja frente al hueco.
    const k = camino(vertical ? CAM_V : CAM_H, p, this.k), c = this.camara, ent = entra(1 - e, 2.2), tm = g < 1.4 ? Math.exp(-g / 0.17) * 0.075 : 0
    let x = k[0] * lj - ent * 8.5 + px * 0.22, y = k[1] + py * 0.1 + ent * 0.35, z = k[2] * lj - ent * 1.6, ax = k[3] - ent * 3.6, ay = k[4]
    const mt = this.estado === 'no' ? 0.9 : q.y + A * 0.5
    x = mez(x, 0, lim(sal * 1.4)); y = mez(y, mt, lim(sal * 1.3)); z = mez(z, F / 2 + 0.16, sal); ax = mez(ax, 0, lim(sal * 1.6)); ay = mez(ay, mt, lim(sal * 1.4))
    c.fov = k[5] + 26 * sal; c.position.set(x + tm * Math.sin(t * 61), y + tm * Math.sin(t * 53 + 1), z - 0.12 * (g < 1.4 ? Math.exp(-g / 0.3) : 0)); this.aux.set(ax + tm * 0.6 * Math.sin(t * 71 + 2), ay + tm * 0.8 * Math.sin(t * 47), Math.min(0, z - 4)); c.lookAt(this.aux)
    c.rotation.z += -0.1 * ent + tm * 0.25 * Math.sin(t * 57) + 0.12 * Math.sin(sal * Math.PI)
    const lado = 1 - lim(sal * 1.5); const corre = vertical ? 0 : lim((1.6 - asp) * 0.43, 0, 0.13); encuadre(c, (k[6] + corre) * lado, k[7] * lado)
    vertical ? C.zona.value.set(k[8], k[8] + 0.34, 0.93 * lado, 1) : C.zona.value.set(-0.46 + corre, -0.06 + corre, 0.95 * lado, 0)
    this.mira.brillo = 0.15 + 0.05 * (g < 1 ? pega : 0) + 0.14 * sal; this.mira.ca = 0.0004 + 0.0009 * (g < 1 ? pega : 0) + 0.002 * sal
  }
}
// p, cámara xyz, mira xy, fov, encuadre xy (y borde de la penumbra en vertical).
const CAM_H = [
  [0, -3.0, 1.02, 9.6, -0.3, 0.80, 35, 0.31, 0], [0.2, 0.5, 0.92, 8.1, 0.02, 0.86, 35, 0.39, 0], [0.42, 1.6, 0.72, 7.4, 0.05, 1.08, 35, 0.40, 0],
  [0.6, 2.3, 0.46, 7.2, 0.05, 1.14, 35, 0.36, 0], [1, 1.9, 0.40, 6.9, 0.05, 1.14, 35, 0.35, 0],
]
const CAM_V = [
  [0, -2.6, 1.2, 13, -0.9, 1.1, 35, 0, -0.34, 0.08], [0.2, -0.4, 1.1, 14.2, 0, 1.1, 35, 0, -0.36, 0.08], [0.42, 0.6, 0.9, 14, 0, 1.3, 35, 0, -0.42, 0],
  [0.6, 1.0, 0.6, 13.2, 0, 1.4, 35, 0, -0.43, 0], [1, 0.8, 0.5, 12.8, 0, 1.4, 35, 0, -0.43, 0],
]
