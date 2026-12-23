// Piezas que comparten las escenas: la marca orbital, el agua negra, el
// teléfono, las notas de papel, las chispas y el estudio de luces.
// La geometría de la marca y del teléfono es la misma de los tráileres.
import * as THREE from 'three'
import { Reflector } from 'three/examples/jsm/objects/Reflector.js'
import { TAU, azar, RUIDO, TECHO, LETRA, lienzo } from './util.js'

const UVV = 'varying vec2 vUv; void main(){ vUv=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }'

/* ───────── luces de estudio para los reflejos ───────── */
export function estudio(renderer) {
  const s = new THREE.Scene(); s.background = new THREE.Color(0.004, 0.006, 0.014)
  const panel = (w, h, x, y, z, col, i) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: new THREE.Color(col).multiplyScalar(i), side: THREE.DoubleSide })); m.position.set(x, y, z); m.lookAt(0, 0, 0); s.add(m) }
  panel(2.2, 9, -9, 1, 1.5, 0x9db8ff, 15); panel(1.6, 9, 9, 0, -1, 0xb79cff, 14); panel(9, 1.4, 0, 9, -1, 0xffffff, 10)
  panel(7, 1, 0, -9, 2, 0x4a63ff, 5); panel(1, 6, 4.5, 2, 8.5, 0xdfe8ff, 5); panel(5, 5, 0, 1, -9.5, 0x24327a, 1.6)
  const p = new THREE.PMREMGenerator(renderer), rt = p.fromScene(s, 0.012, 0.1, 60); p.dispose(); return rt.texture
}

/* ───────── cúpula: cielo de tinta con luz en el horizonte ───────── */
export class Cupula {
  /** luz: color del horizonte; alto: grosor de la franja; giro: hacia dónde mira la luz (x). */
  constructor({ luz = [0.045, 0.07, 0.16], fondo = [0.0011, 0.0016, 0.004], iris = [0.012, 0.006, 0.034], nubes = 0 } = {}) {
    this.u = { t: { value: 0 }, luz: { value: new THREE.Vector3(...luz) }, fondo: { value: new THREE.Vector3(...fondo) }, iris: { value: new THREE.Vector3(...iris) }, nubes: { value: nubes }, foco: { value: 1 } }
    this.malla = new THREE.Mesh(new THREE.SphereGeometry(60, 40, 24), new THREE.ShaderMaterial({
      uniforms: this.u, side: THREE.BackSide, depthWrite: false,
      vertexShader: 'varying vec3 d; void main(){ d=normalize(position); gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }',
      fragmentShader: `float c2(float x){return x*x;} ${RUIDO} varying vec3 d; uniform vec3 luz,fondo,iris; uniform float t,nubes,foco;
        void main(){ vec3 n=normalize(d); float y=max(n.y,0.), f=max(0.,-n.z);
          vec3 c=fondo; c+=luz*(exp(-y*18.)*(.25+.9*pow(f,6.))+exp(-y*5.)*.28*pow(f,3.))*foco;
          c+=iris*exp(-c2((n.x-.45)*1.6))*exp(-c2((y-.35)*2.4))*f;
          if(nubes>0.){ float k=nube(vec2(n.x/(y+.12),1./(y+.12))*1.4+t*.02); c+=luz*nubes*smoothstep(.42,.9,k)*exp(-y*2.2)*(.15+f*.5); }
          gl_FragColor=vec4(c,1.); }`,
    }))
    this.malla.renderOrder = -10; this.malla.frustumCulled = false
  }
}

/* ───────── marca orbital ───────── */
const CS = 1 / 512
const sup = (th, a, b, n) => { const c = Math.cos(th), s = Math.sin(th), r = (Math.abs(c / a) ** n + Math.abs(s / b) ** n) ** (-1 / n); return [r * c, r * s] }
export function puntoCinta(lazo, th, v, out = []) {
  const o = sup(th, 229.5, 361.5, 1.84), i = sup(th, 226, 235, 1.42)
  const mx = (o[0] + i[0]) / 2, my = (o[1] + i[1]) / 2, dx = (o[0] - i[0]) / 2, dy = (o[1] - i[1]) / 2, W = 63.27, pw = Math.hypot(dx, dy)
  const z = Math.sqrt(Math.max(0, W * W - pw * pw)) * Math.tanh(Math.cos(th) * 6) * 0.9, q = v * 2 - 1
  const x = (mx + dx * q) * CS, y = (my + dy * q) * CS, zz = z * q * CS
  out[0] = lazo ? -y : x; out[1] = lazo ? x : y; out[2] = zz + (lazo ? -0.004 : 0.004); return out
}
function geoCinta(lazo, N, M, grueso) {
  const P = [], a = new THREE.Vector3(), b = new THREE.Vector3(), n = new THREE.Vector3(), p = []
  const pt = (i, j) => { puntoCinta(lazo, ((i + N) % N) / N * TAU, j / M, p); return new THREE.Vector3(p[0], p[1], p[2]) }
  const pos = [], uv = [], idx = [], K = 2 * (M + 1)
  for (let i = 0; i <= N; i++) {
    const cara = [], dorso = []
    for (let j = 0; j <= M; j++) {
      const c = pt(i % N, j)
      a.copy(pt((i + 1) % N, j)).sub(pt((i - 1 + N) % N, j)); b.copy(pt(i % N, Math.min(M, j + 1))).sub(pt(i % N, Math.max(0, j - 1)))
      n.crossVectors(a, b).normalize()
      const q = (j / M) * 2 - 1, tk = grueso * Math.sqrt(Math.max(0, 1 - q ** 8)) / 2 + 0.0006
      cara.push([c.x + n.x * tk, c.y + n.y * tk, c.z + n.z * tk, j / M]); dorso.unshift([c.x - n.x * tk, c.y - n.y * tk, c.z - n.z * tk, j / M])
    }
    for (const q of [...cara, ...dorso]) { pos.push(q[0], q[1], q[2]); uv.push(i / N, q[3]) }
  }
  for (let i = 0; i < N; i++) for (let j = 0; j < K; j++) { const s = i * K + j, t = i * K + ((j + 1) % K); idx.push(s, s + K, t, t, s + K, t + K) }
  const g = new THREE.BufferGeometry()
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); g.setIndex(idx); g.computeVertexNormals()
  // Une las normales de la costura (primer y último anillo).
  const N3 = g.attributes.normal; for (let j = 0; j < K; j++) { n.fromBufferAttribute(N3, j).add(a.fromBufferAttribute(N3, N * K + j)).normalize(); N3.setXYZ(j, n.x, n.y, n.z); N3.setXYZ(N * K + j, n.x, n.y, n.z) }
  return g
}
export class Marca {
  /** Dos cintas de vidrio con luz propia. glow: brillo; cabeza 0→1: la luz las va dibujando. */
  constructor(env, { N = 300, M = 12 } = {}) {
    this.grupo = new THREE.Group()
    this.u = { glow: { value: 1 }, cabeza: { value: 2 }, tm: { value: 0 }, onda: { value: 0 } }
    this.mats = []
    for (let l = 0; l < 2; l++) {
      const m = new THREE.MeshPhysicalMaterial({ color: 0xffffff, roughness: 0.14, metalness: 0, clearcoat: 1, clearcoatRoughness: 0.03, envMap: env, envMapIntensity: 1.1, side: THREE.DoubleSide, emissive: 0xffffff })
      m.onBeforeCompile = (s) => {
        Object.assign(s.uniforms, this.u)
        s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vO; varying vec2 vC; uniform float tm,onda;')
          .replace('#include <begin_vertex>', `#include <begin_vertex>
            vO=position; vC=uv; float an=uv.x*6.28318; float w=sin(an*3.+tm*5.)*.5+sin(an*5.-tm*7.3)*.3+sin(an*2.+tm*3.1)*.4; transformed*=1.+onda*w*.16; transformed.z+=onda*.12*sin(an*4.+tm*6.);`)
        s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>
            varying vec3 vO; varying vec2 vC; uniform float glow,cabeza; vec3 cCinta; float cBorde,cPunta;`)
          .replace('#include <color_fragment>', `#include <color_fragment>
            if(vC.x>cabeza) discard;
            float g=clamp(vO.x*.46-vO.y*.58+.5,0.,1.);
            cCinta=mix(vec3(.60,.83,1.),vec3(.52,.55,.97),smoothstep(0.,.42,g)); cCinta=mix(cCinta,vec3(.38,.22,.92),smoothstep(.42,.75,g)); cCinta=mix(cCinta,vec3(.26,.10,.80),smoothstep(.75,1.,g));
            cCinta=mix(cCinta,vec3(.05,.09,.62),(1.-vC.y)*.62);
            cBorde=pow(abs(vC.y*2.-1.),14.); cPunta=pow(max(0.,1.-abs(cabeza-vC.x)/.035),2.5);
            diffuseColor.rgb=cCinta;`)
          .replace('#include <emissivemap_fragment>', `
            float fr=pow(1.-abs(dot(normalize(normal),normalize(vViewPosition))),3.);
            totalEmissiveRadiance=mix(cCinta,vec3(.80,.88,1.),min(cBorde+cPunta,1.))*((.42+cBorde*1.7+fr*.9)*glow+cPunta*26.);`)
      }
      this.mats.push(m)
      const malla = new THREE.Mesh(geoCinta(l, N, M, 0.012), m); malla.frustumCulled = false; this.grupo.add(malla)
    }
  }
  /** Ventana con la forma del hueco: escribe alfa 0 y deja ver el video. */
  ventana(escala = 0.985) {
    const f = new THREE.Shape(), n = 160
    for (let i = 0; i <= n; i++) {
      const th = (i / n) * TAU, a = sup(th, 226, 235, 1.42), b = sup(th + Math.PI / 2, 226, 235, 1.42)
      // El hueco visto es la intersección de los dos lazos: el radio menor en cada ángulo.
      const r = Math.min(Math.hypot(...a), Math.hypot(...b)) * CS * escala
      f[i ? 'lineTo' : 'moveTo'](Math.cos(th) * r, Math.sin(th) * r)
    }
    this.hueco = new THREE.Mesh(new THREE.ShapeGeometry(f), agujero()); this.hueco.position.z = -0.02; this.grupo.add(this.hueco)
    return this.hueco
  }
}
/** Material que perfora el lienzo. */
export const agujero = () => new THREE.ShaderMaterial({ vertexShader: 'void main(){ gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }', fragmentShader: 'void main(){ gl_FragColor=vec4(0.); }', blending: THREE.NoBlending, side: THREE.DoubleSide })

/* ───────── agua negra que refleja ───────── */
/** Relieve de olas horneado una vez: suma de senos que se repite sin costura. Con niveles, lo lejano se alisa solo. */
let ondas
function relieveDeOndas(r) {
  if (ondas) return ondas
  const q = azar(31), K = []
  for (let i = 0; i < 26; i++) { const m = 1 + 8 * (i / 25) ** 1.5, an = q() * TAU; const x = Math.round(Math.cos(an) * m), y = Math.round(Math.sin(an) * m); if (x || y) K.push(`f(vec2(${x}.,${y}.),${(q() * 6.28).toFixed(3)},${(1 / Math.hypot(x, y) ** 1.25).toFixed(3)});`) }
  const rt = new THREE.WebGLRenderTarget(256, 256, { type: THREE.HalfFloatType, format: THREE.RGBAFormat, depthBuffer: false, generateMipmaps: true, minFilter: THREE.LinearMipmapLinearFilter, magFilter: THREE.LinearFilter, wrapS: THREE.RepeatWrapping, wrapT: THREE.RepeatWrapping, anisotropy: 8 })
  const m = new THREE.ShaderMaterial({ depthTest: false, blending: THREE.NoBlending, vertexShader: 'varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,0.,1.); }', fragmentShader: `varying vec2 v; vec2 g=vec2(0.); void f(vec2 k,float fa,float a){ g+=normalize(k)*cos(dot(k,v)*6.28318+fa)*a; } void main(){ ${K.join('')} gl_FragColor=vec4(g*.32,0.,1.); }` })
  const e = new THREE.Scene(), c = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), m); c.frustumCulled = false; e.add(c)
  const antes = r.getRenderTarget(); r.setRenderTarget(rt); r.render(e, new THREE.Camera()); r.setRenderTarget(antes); m.dispose(); return (ondas = rt.texture)
}
/** Que un Reflector guarde su imagen con niveles: el desenfoque sale de leer un nivel más chico, sin muestras sueltas. */
export function conNiveles(reflector) { const t = reflector.getRenderTarget().texture; t.generateMipmaps = true; t.minFilter = THREE.LinearMipmapLinearFilter }
export class Agua {
  /** Plano y=0. gota(x, z, fuerza) suelta un anillo. calma: alto del oleaje. borron: cuánto se difumina el reflejo. */
  constructor(renderer, { lado = 60, res = 960, calma = 0.016, tinte = [0.0012, 0.0018, 0.004], niebla = 0.045, fuerza = 0.85, borron = 1 } = {}) {
    const N = 5, vertical = innerHeight > innerWidth, rx = vertical ? Math.round(res * 0.75) : res, ry = Math.round(res * (vertical ? 1.3 : 0.6))   // el reflejo guarda la proporción de la pantalla
    this.gotas = Array.from({ length: N }, () => new THREE.Vector4(0, 0, -99, 0)); this.sig = 0
    const shader = {
      name: 'AguaNegra',
      uniforms: { tDiffuse: { value: null }, textureMatrix: { value: null }, color: { value: null }, ondas: { value: null }, t: { value: 0 }, gotas: { value: null }, calma: { value: calma }, tinte: { value: new THREE.Vector3(...tinte) }, niebla: { value: niebla }, fuerza: { value: fuerza }, borron: { value: borron }, nivel: { value: Math.max(1.5, Math.log2(0.0048 * borron * ry) + 0.35) }, luzAnillo: { value: 0.5 } },
      vertexShader: 'uniform mat4 textureMatrix; varying vec4 vR; varying vec3 vW; void main(){ vR=textureMatrix*vec4(position,1.); vec4 w=modelMatrix*vec4(position,1.); vW=w.xyz; gl_Position=projectionMatrix*viewMatrix*w; }',
      fragmentShader: `float c2(float x){return x*x;} ${TECHO} uniform sampler2D tDiffuse,ondas; uniform vec4 gotas[${N}]; uniform vec3 tinte,color; uniform float t,calma,niebla,fuerza,borron,nivel,luzAnillo; varying vec4 vR; varying vec3 vW;
        void main(){
          vec2 p=vW.xz; float dist=length(vW-cameraPosition); float luz=0.;
          vec2 g=texture2D(ondas,p*.092+t*vec2(.0070,.0052)).xy+.55*texture2D(ondas,mat2(.80,.60,-.60,.80)*p*.205+t*vec2(-.0105,.0080)).xy; g*=calma/(1.+dist*.09);
          for(int i=0;i<${N};i++){ vec4 o=gotas[i]; float s=t-o.z; if(s<0.||s>6.) continue; vec2 d=p-o.xy; float r=length(d)+1e-4, R=2.1*pow(s,.85), an=.36+.46*s; float env=exp(-c2((r-R)/an))*exp(-s/1.7)*o.w; g+=d/r*cos((r-R)*6.5)*env*.085; luz+=env*env; }
          vec3 V=normalize(cameraPosition-vW); float f=.05+.95*pow(1.-max(V.y,0.),4.);
          // El reflejo se estira hacia abajo y se difumina leyendo niveles más chicos de la misma imagen.
          vec2 uv=vR.xy/vR.w+g*vec2(.62,1.25); vec3 c=vec3(0.); float w=0.;
          for(int i=0;i<11;i++){ float k=(float(i)-5.)/5., m=exp(-k*k*1.8); c+=textureLod(tDiffuse,clamp(uv+vec2(0.,k*.024*borron),.004,.996),nivel).rgb*m; w+=m; }
          float lejos=smoothstep(5.,24.,dist); c=c/w*mix(fuerza*(.35+.65*f),1.,lejos); c+=tinte*(1.+4.*dot(g,g)); c+=vec3(.45,.62,1.)*luz*luzAnillo*.10;
          gl_FragColor=vec4(techo(c*mix(exp(-max(dist-4.,0.)*niebla),1.,lejos)+tinte*.6*(1.-lejos)),1.); }`,   // a lo lejos refleja el cielo tal cual: sin línea de horizonte
    }
    this.malla = new Reflector(new THREE.PlaneGeometry(lado, lado), { textureWidth: rx, textureHeight: ry, multisample: 0, shader, clipBias: 0.002 })
    conNiveles(this.malla)
    this.malla.rotation.x = -Math.PI / 2; this.malla.frustumCulled = false
    // La cámara del reflejo ve la escena volteada en x: el encuadre lateral también se voltea,
    // o una franja del agua quedaría fuera de su imagen.
    const refleja = this.malla.onBeforeRender
    this.malla.onBeforeRender = (r, e, c) => { const m = c.projectionMatrix.elements, x = m[8]; m[8] = -x; refleja.call(this.malla, r, e, c); m[8] = x }
    this.u = this.malla.material.uniforms; this.u.gotas.value = this.gotas; this.u.ondas.value = relieveDeOndas(renderer)
  }
  gota(x, z, fuerza, t) { const g = this.gotas[this.sig++ % this.gotas.length]; g.set(x, z, t, fuerza) }
}

/* ───────── notas de papel ───────── */
export class Notas {
  /** N notas en remolino. mapa: atlas 4×4. u.junta 0→1 las lleva al centro; u.vel las acelera. */
  constructor(mapa, N, { radio = [1.5, 5.6], alto = [0.12, 3.6], tam = 0.34, semilla = 3, centro = [0, 0.98, 0] } = {}) {
    const base = new THREE.PlaneGeometry(1, 1, 6, 6), g = new THREE.InstancedBufferGeometry(); g.index = base.index; g.attributes.position = base.attributes.position; g.attributes.uv = base.attributes.uv; g.instanceCount = N
    const r = azar(semilla), A = new Float32Array(N * 4), B = new Float32Array(N * 4), C = new Float32Array(N * 4)
    for (let i = 0; i < N; i++) {
      const k = r() ** 0.8
      A.set([radio[0] + (radio[1] - radio[0]) * k, r() * TAU, alto[0] + (alto[1] - alto[0]) * r() ** 1.15, 0.55 + 0.75 * r()], i * 4)
      B.set([r() * 2 - 1, r() * 2 - 1, r() * 2 - 1, r() * TAU], i * 4); C.set([Math.floor(r() * 16), r(), r(), r()], i * 4)
    }
    g.setAttribute('a', new THREE.InstancedBufferAttribute(A, 4)); g.setAttribute('b', new THREE.InstancedBufferAttribute(B, 4)); g.setAttribute('c', new THREE.InstancedBufferAttribute(C, 4))
    this.u = { mapa: { value: mapa }, t: { value: 0 }, giro: { value: 0 }, junta: { value: 0 }, tam: { value: tam }, luz: { value: 1 }, centro: { value: new THREE.Vector3(...centro) }, punt: { value: new THREE.Vector3(0, -9, 0) }, empuje: { value: 0 }, sol: { value: new THREE.Vector3(-0.4, 0.9, 0.5) }, amb: { value: new THREE.Vector3(0.022, 0.03, 0.066) }, niebla: { value: 0.1 }, aparece: { value: 1 }, zona: { value: new THREE.Vector4(-0.5, 0, 0.6, 0.6) }, velo: { value: 0 } }
    this.malla = new THREE.Mesh(g, new THREE.ShaderMaterial({
      uniforms: this.u, side: THREE.DoubleSide,
      vertexShader: `attribute vec4 a,b,c; uniform float t,giro,junta,tam,empuje,aparece,velo; uniform vec3 centro,punt; uniform vec4 zona; varying vec2 vUv; varying vec3 vN,vW; varying float vR,vS;
        vec3 rot(vec3 v,vec3 k,float an){ float co=cos(an),s=sin(an); return v*co+cross(k,v)*s+k*dot(k,v)*(1.-co); }
        void main(){
          float j=clamp(junta*1.7-c.y*.7,0.,1.); j=j*j*(3.-2.*j);
          float an=a.y+giro*(1.25/(.55+a.x*.42))+j*(5.+c.z*3.); float ra=a.x*(1.-j)+.0;
          vec3 P=vec3(cos(an)*ra,a.z+.10*sin(t*.5+b.w)*(1.-j),sin(an)*ra*.86); P.y=mix(P.y,centro.y,j); P.xz+=centro.xz;
          vec3 d=P-punt; float q=length(d); P+=d/(q+.001)*empuje*exp(-q*q*1.1)*.9;
          // La zona del texto queda despejada: lo cercano se aparta y lo lejano se apaga.
          vec4 cl=projectionMatrix*viewMatrix*vec4(P,1.); vec2 zq=(cl.xy/max(cl.w,.01)-zona.xy)/zona.zw; float zo=(1.-smoothstep(.55,1.25,length(zq)))*velo; vS=1.-.8*zo;
          float cerca=mix(smoothstep(.5,1.5,cl.w),smoothstep(2.6,4.6,cl.w),(1.-smoothstep(.8,1.7,length(zq)))*velo);
          vec3 k=normalize(b.xyz+1e-3); float s=cerca*tam*a.w*(1.-smoothstep(.72,1.,j))*smoothstep(c.w*.7,c.w*.7+.3,aparece);
          vec3 p=vec3(position.xy,0.); float y=.5-position.y; p.z=(b.x*.55*y*y+b.y*.3*position.x*y+.05*sin(b.w+t*(3.+c.z*4.)+5.*y))*1.;
          vec3 n=normalize(vec3(-b.y*.3*y,b.x*1.1*y+b.y*.3*position.x,1.)); float w=b.w+t*(.25+c.z*.5)+j*6.;
          p=rot(p,k,w); n=rot(n,k,w); vec4 W=modelMatrix*vec4(P+p*s,1.); vW=W.xyz; vN=n; vR=c.z;
          vec2 at=vec2(mod(c.x,4.),floor(c.x/4.)); vUv=(uv*.985+.0075+at)/4.;
          gl_Position=projectionMatrix*viewMatrix*W; }`,
      fragmentShader: `${TECHO} uniform sampler2D mapa; uniform vec3 centro,sol,amb; uniform float luz,niebla; varying vec2 vUv; varying vec3 vN,vW; varying float vR,vS;
        void main(){ vec3 V=cameraPosition-vW; float dist=length(V); V/=dist; vec3 n=normalize(vN); float lado=gl_FrontFacing?1.:-1.; n*=lado;
          vec3 pap=texture2D(mapa,vUv).rgb; if(lado<0.) pap=mix(vec3(.72,.71,.69),pap,.16);
          vec3 L=centro-vW; float d2=dot(L,L); L/=sqrt(d2); float nl=dot(n,L);
          vec3 c=pap*(amb+vec3(.10,.125,.21)*max(dot(n,normalize(sol)),0.)+vec3(.62,.72,1.)*luz*(max(nl,0.)+.35*max(-nl,0.))*2.4/(1.+d2*1.1));
          gl_FragColor=vec4(techo(mix(vec3(.0014,.002,.0046),c*vS*mix(.45,1.,smoothstep(1.2,4.,dist)),exp(-dist*dist*niebla*.06))),1.); }`,
    }))
    this.malla.frustumCulled = false
  }
}

/* ───────── polvo y chispas ───────── */
export class Polvo {
  /** Motas de luz fuera de foco que flotan. caja: [ancho, alto, hondo]. Ninguna mide menos de 10 píxeles: más chicas parecen píxeles sueltos. */
  constructor(N, { caja = [10, 4, 8], centro = [0, 1.6, 0], tam = 1, semilla = 9, a = [0.42, 0.6, 1], b = [0.62, 0.4, 1] } = {}) {
    const r = azar(semilla), P = new Float32Array(N * 3), R = new Float32Array(N * 3)
    for (let i = 0; i < N; i++) { P.set([(r() - 0.5) * caja[0], (r() - 0.5) * caja[1], (r() - 0.5) * caja[2]], i * 3); R.set([r(), r(), r()], i * 3) }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(P, 3)); g.setAttribute('r', new THREE.BufferAttribute(R, 3))
    this.u = { t: { value: 0 }, h: { value: 900 }, tam: { value: tam }, op: { value: 1 }, a: { value: new THREE.Vector3(...a) }, b: { value: new THREE.Vector3(...b) } }
    this.malla = new THREE.Points(g, new THREE.ShaderMaterial({
      uniforms: this.u, transparent: true, depthWrite: false, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor, blendSrcAlpha: THREE.ZeroFactor, blendDstAlpha: THREE.OneFactor,
      vertexShader: `attribute vec3 r; uniform float t,h,tam; uniform vec3 a,b; varying vec3 vC; void main(){ vec3 p=position+.22*vec3(sin(t*.31+r.y*40.),cos(t*.27+r.z*40.),sin(t*.23+r.x*40.)); vec4 m=modelViewMatrix*vec4(p,1.); gl_Position=projectionMatrix*m; float q=tam*h*(.010+.022*r.x*r.x)*projectionMatrix[1][1]/max(-m.z,.1); gl_PointSize=clamp(q,10.,h*.06); vC=mix(a,b,r.y)*(.55+.45*sin(t*(.3+r.z*.6)+r.y*50.))*smoothstep(.6,2.,-m.z)*min(q*q/100.,1.)*.17; }`,
      fragmentShader: 'float c2(float x){return x*x;} uniform float op; varying vec3 vC; void main(){ vec2 q=gl_PointCoord*2.-1.; float d=dot(q,q); if(d>1.) discard; gl_FragColor=vec4(vC*c2(1.-d)*op,0.); }',
    }))
    this.malla.position.set(...centro); this.malla.frustumCulled = false
  }
}
export class Chispas {
  /** Estallido en función de k (0→1, fuera de rango no se ve): trazos con freno y gravedad. */
  constructor(N, { vel = 3, gravedad = 2.2, tam = 0.006, semilla = 4, color = [0.72, 0.82, 1], arriba = 0.4, ancho = [0, 0, 0] } = {}) {
    const r = azar(semilla), base = new THREE.PlaneGeometry(1, 1), g = new THREE.InstancedBufferGeometry(); g.index = base.index; g.attributes.position = base.attributes.position; g.instanceCount = N
    const D = new Float32Array(N * 4), O = new Float32Array(N * 4)
    for (let i = 0; i < N; i++) { const th = r() * TAU, z = r() * 2 - 1, q = Math.sqrt(1 - z * z), v = vel * (0.25 + r() ** 1.6); D.set([Math.cos(th) * q * v, (z * 0.7 + arriba) * v, Math.sin(th) * q * v, 0.45 + 0.55 * r()], i * 4); O.set([(r() - 0.5) * ancho[0], (r() - 0.5) * ancho[1], (r() - 0.5) * ancho[2], r()], i * 4) }
    g.setAttribute('d', new THREE.InstancedBufferAttribute(D, 4)); g.setAttribute('o', new THREE.InstancedBufferAttribute(O, 4))
    this.u = { s: { value: -1 }, gr: { value: gravedad }, tam: { value: tam }, col: { value: new THREE.Vector3(...color) }, fuerza: { value: 5 } }
    this.malla = new THREE.Mesh(g, new THREE.ShaderMaterial({
      uniforms: this.u, transparent: true, depthWrite: false, side: THREE.DoubleSide, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor, blendSrcAlpha: THREE.ZeroFactor, blendDstAlpha: THREE.OneFactor,
      vertexShader: `attribute vec4 d,o; uniform float s,gr,tam; varying float vA; varying vec2 vQ; void main(){ float q=max(s,0.); float ex=exp(-2.2*q); vec3 P=o.xyz+d.xyz*(1.-ex)/2.2; P.y-=gr*q*q*.5; vec3 ve=d.xyz*ex; ve.y-=gr*q;
          vec4 a=modelViewMatrix*vec4(P,1.), b=modelViewMatrix*vec4(P-ve*.03,1.); vec2 di=normalize((a.xy-b.xy)+1e-5), pe=vec2(-di.y,di.x); vec4 m=mix(b,a,position.x+.5); m.xy+=pe*position.y*tam*2.+di*position.x*tam;
          vA=(s<0.||s>d.w*2.4)?0.:pow(1.-s/(d.w*2.4),1.5); vQ=position.xy*2.; gl_Position=vA>0.?projectionMatrix*m:vec4(2.,2.,2.,1.); }`,
      fragmentShader: 'uniform vec3 col; uniform float fuerza; varying float vA; varying vec2 vQ; void main(){ vec2 k=max(vec2(0.),1.-vQ*vQ); gl_FragColor=vec4(col*min(fuerza*vA,2.4)*k.x*k.y*k.y,0.); }',   // trazo suave por los cuatro lados: con el borde duro se veía como un guion suelto
    }))
    this.malla.frustumCulled = false
  }
  /** segundos desde el estallido (negativo: apagado). */
  a(seg) { this.u.s.value = seg; this.malla.visible = seg >= 0 && seg < 2.6 }
}

/* ───────── teléfono (sin logotipos). Alto = 2. ───────── */
export const PANT_W = 0.8923, PANT_H = 1.9388
const BW = 0.955, BH = 2, BD = 0.107
function esquinas(w, h, r, n = 18) {
  const pts = [], R = r * 1.22, e = 2.55
  const c = (cx, cy, a0) => { for (let i = 0; i <= n; i++) { const a = a0 + (i / n) * Math.PI / 2, co = Math.cos(a), s = Math.sin(a); pts.push([cx + R * Math.sign(co) * Math.abs(co) ** (2 / e), cy + R * Math.sign(s) * Math.abs(s) ** (2 / e)]) } }
  c(w / 2 - R, h / 2 - R, 0); c(-w / 2 + R, h / 2 - R, Math.PI / 2); c(-w / 2 + R, -h / 2 + R, Math.PI); c(w / 2 - R, -h / 2 + R, 1.5 * Math.PI); return pts
}
/** Placa con esquinas continuas y UV de 0 a 1. */
export function placa(w, h, r) {
  const g = new THREE.ShapeGeometry(new THREE.Shape(esquinas(w, h, r).map((p) => new THREE.Vector2(...p)))), p = g.attributes.position, uv = g.attributes.uv
  for (let i = 0; i < p.count; i++) uv.setXY(i, p.getX(i) / w + 0.5, p.getY(i) / h + 0.5)
  return g
}
/** Marco: barre un perfil redondeado por el contorno, con normales suaves. d: grosor, b: radio del canto. */
export function marco(w, h, r, d, b, n = 18) {
  const o = esquinas(w, h, r, n), N = o.length, prof = [], pos = [], nor = [], idx = []
  for (let i = 0; i <= 6; i++) { const a = (i / 6) * Math.PI / 2; prof.push([b * (1 - Math.sin(a)), d / 2 - b + b * Math.cos(a), Math.sin(a), Math.cos(a)]) }
  for (let i = 0; i <= 6; i++) { const a = Math.PI / 2 + (i / 6) * Math.PI / 2; prof.push([b * (1 - Math.sin(a)), -d / 2 + b + b * Math.cos(a), Math.sin(a), Math.cos(a)]) }
  for (let i = 0; i < N; i++) { const p = o[i], a = o[(i + N - 1) % N], c = o[(i + 1) % N]; let tx = c[0] - a[0], ty = c[1] - a[1]; const L = Math.hypot(tx, ty); tx /= L; ty /= L; for (const [ins, z, no, nz] of prof) { pos.push(p[0] - ty * ins, p[1] + tx * ins, z); nor.push(ty * no, -tx * no, nz) } }
  const m = prof.length; for (let i = 0; i < N; i++) for (let j = 0; j < m - 1; j++) { const a = i * m + j, c = ((i + 1) % N) * m + j; idx.push(a, a + 1, c, c, a + 1, c + 1) }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3)); g.setIndex(idx); return g
}
export class Telefono {
  /** u.a/u.b: pantallas; u.mix: 0→1 barre de una a otra; u.on: brillo; u.hueco 1: la pantalla deja ver el video. */
  constructor(env, tex) {
    this.grupo = new THREE.Group()
    const metal = new THREE.MeshPhysicalMaterial({ color: 0x9aa3bd, metalness: 1, roughness: 0.24, side: THREE.DoubleSide, envMap: env, envMapIntensity: 1.15 })
    const negro = new THREE.MeshPhysicalMaterial({ color: 0x010103, roughness: 0.12, envMap: env, envMapIntensity: 0.5 })
    const dorso = new THREE.MeshPhysicalMaterial({ color: 0x1a2140, roughness: 0.42, metalness: 0.6, envMap: env })
    const add = (g, m, x = 0, y = 0, z = 0, ry = 0) => { const o = new THREE.Mesh(g, m); o.position.set(x, y, z); o.rotation.y = ry; this.grupo.add(o); return o }
    add(marco(BW, BH, 0.16, BD, 0.02), metal)
    const cara = placa(BW - 0.028, BH - 0.028, 0.148); add(cara, negro, 0, 0, BD / 2 - 0.0012); add(cara, dorso, 0, 0, -BD / 2 + 0.0012, Math.PI)
    const bt = marco(0.02, 0.16, 0.009, 0.036, 0.006, 4), bs = marco(0.02, 0.09, 0.009, 0.036, 0.006, 4)
    add(bs, metal, -BW / 2 - 0.001, 0.56); add(bt, metal, -BW / 2 - 0.001, 0.36); add(bt, metal, -BW / 2 - 0.001, 0.16); add(bt, metal, BW / 2 + 0.001, 0.3)
    this.u = { a: { value: tex }, b: { value: tex }, mix: { value: 0 }, on: { value: 1 }, hueco: { value: 0 }, brillo: { value: new THREE.Vector4(0.5, 0.5, 0.1, 0) } }
    const gp = placa(PANT_W, PANT_H, 0.128)
    this.pantalla = add(gp, new THREE.ShaderMaterial({
      uniforms: this.u, vertexShader: UVV, blending: THREE.NoBlending,
      fragmentShader: `float c2(float x){return x*x;} ${TECHO} varying vec2 vUv; uniform sampler2D a,b; uniform float mix,on,hueco; uniform vec4 brillo;
        void main(){ float f=vUv.y*.8+vUv.x*.35, k=smoothstep(-.06,.06,mix*1.3-.08-(1.15-f)); vec3 c=texture2D(a,vUv).rgb*(1.-k)+texture2D(b,vUv).rgb*k;
          float l=exp(-c2((mix*1.3-.08-(1.15-f))*14.))*step(.001,mix)*step(mix,.999); c+=vec3(.35,.45,1.)*l*.9;
          vec2 q=(vUv-brillo.xy)*vec2(1.,2.17); c+=vec3(.45,.55,1.)*brillo.w*exp(-dot(q,q)/(brillo.z*brillo.z));
          gl_FragColor=vec4(techo(c*on)*(1.-hueco),1.-hueco); }`,
    }), 0, 0, BD / 2 + 0.0006)
    this.vidrio = add(gp, new THREE.MeshPhysicalMaterial({ color: 0, roughness: 0.1, envMap: env, envMapIntensity: 0.16, transparent: true, depthWrite: false, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor, blendSrcAlpha: THREE.ZeroFactor, blendDstAlpha: THREE.OneFactor }), 0, 0, BD / 2 + 0.0012)
  }
  pose(x, y, z, rx = 0, ry = 0, rz = 0, s = 1) { this.grupo.position.set(x, y, z); this.grupo.rotation.set(rx, ry, rz, 'YXZ'); this.grupo.scale.setScalar(s); return this }
}

/* ───────── tarjeta: recorte de una pantalla real, o lienzo propio, con canto de vidrio ───────── */
export class Tarjeta {
  /** recorte en fracciones de la textura [x, y, w, h] desde arriba a la izquierda. w, h: tamaño en el mundo. */
  constructor(env, tex, recorte, w, h, r, { canto = 0x8fa6ff, grueso = 0.03, luz = 1 } = {}) {
    this.grupo = new THREE.Group(); this.w = w; this.h = h
    this.u = { mapa: { value: tex }, rec: { value: new THREE.Vector4(recorte[0], 1 - recorte[1] - recorte[3], recorte[2], recorte[3]) }, op: { value: 1 }, luz: { value: luz }, barre: { value: -1 }, pulsa: { value: new THREE.Vector4(0.5, 0.5, 0, 0) }, asp: { value: w / h } }
    this.cara = new THREE.Mesh(placa(w, h, r), new THREE.ShaderMaterial({
      uniforms: this.u, transparent: true, vertexShader: UVV,
      fragmentShader: `float c2(float x){return x*x;} varying vec2 vUv; uniform sampler2D mapa; uniform vec4 rec,pulsa; uniform float op,luz,barre,asp;
        void main(){ vec3 c=texture2D(mapa,rec.xy+vUv*rec.zw).rgb*luz; float s=vUv.x*.8+vUv.y*.35; c+=vec3(.55,.65,1.)*exp(-c2((s-barre)*7.))*.22;
          float q=length((vUv-pulsa.xy)*vec2(asp,1.)); c+=vec3(.7,.78,1.)*pulsa.w*exp(-c2((q-pulsa.z)/.06)); gl_FragColor=vec4(c,op); }`,
    })); this.cara.position.z = grueso / 2 + 0.0005; this.grupo.add(this.cara)
    this.canto = new THREE.MeshPhysicalMaterial({ color: 0x0a0d1c, roughness: 0.14, clearcoat: 1, envMap: env, emissive: canto, emissiveIntensity: 0.32, transparent: true, side: THREE.DoubleSide })
    this.grupo.add(new THREE.Mesh(marco(w + 0.006, h + 0.006, r + 0.003, grueso, Math.min(0.01, grueso / 2.2), 10), this.canto))
    const d = new THREE.Mesh(placa(w, h, r), this.canto); d.rotation.y = Math.PI; d.position.z = -grueso / 2 + 0.0005; this.grupo.add(d)
  }
  opacidad(v) { this.u.op.value = v; this.canto.opacity = v; this.grupo.visible = v > 0.004; return this }
}

/** Texto en un lienzo transparente → textura. Devuelve { tex, w, h } en unidades de alto de letra. */
export function rotulo(texto, { px = 120, peso = 600, color = '#fff', aire = 0.3, tracking = -0.02 } = {}) {
  const c = document.createElement('canvas').getContext('2d'); c.font = `${peso} ${px}px ${LETRA}`; c.letterSpacing = `${px * tracking}px`
  const a = Math.ceil(px * aire), W = Math.ceil(c.measureText(texto).width) + a * 2, H = Math.ceil(px * 1.24) + a * 2
  const tex = lienzo(W, H, (g) => { g.font = `${peso} ${px}px ${LETRA}`; g.letterSpacing = `${px * tracking}px`; g.fillStyle = color; g.textBaseline = 'alphabetic'; g.fillText(texto, a, a + px * 0.96) })
  return { tex, w: W / px, h: H / px }
}
