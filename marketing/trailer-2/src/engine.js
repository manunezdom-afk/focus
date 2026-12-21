// Motor del tráiler: utilidades de tiempo, objetos 3D y tubería de imagen.
// Todo es función del tiempo, así que un cuadro se ve igual en vivo o renderizado.
import * as THREE from 'three';

/* ───────────── tiempo ───────────── */
export const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
export const lerp = (a, b, k) => a + (b - a) * k;
export const inv = (a, b, x) => clamp((x - a) / (b - a));
export const E = {
  lin: (x) => x,
  in2: (x) => x * x, in3: (x) => x * x * x, in5: (x) => x ** 5,
  out2: (x) => 1 - (1 - x) ** 2, out3: (x) => 1 - (1 - x) ** 3, out5: (x) => 1 - (1 - x) ** 5,
  outX: (x) => (x >= 1 ? 1 : 1 - 2 ** (-10 * x)),
  io2: (x) => (x < 0.5 ? 2 * x * x : 1 - (-2 * x + 2) ** 2 / 2),
  io3: (x) => (x < 0.5 ? 4 * x * x * x : 1 - (-2 * x + 2) ** 3 / 2),
  io5: (x) => (x < 0.5 ? 16 * x ** 5 : 1 - (-2 * x + 2) ** 5 / 2),
  sine: (x) => 0.5 - 0.5 * Math.cos(Math.PI * x),
  back: (x) => 1 + 2.1 * (x - 1) ** 3 + 1.1 * (x - 1) ** 2,
  spring: (x) => (x >= 1 ? 1 : 1 - Math.exp(-6.5 * x) * Math.cos(9 * x)),
};
/** Fotogramas clave: k(t, [t0, v0], [t1, v1, ease], …). Valores: número o arreglo. */
export function k(t, ...ks) {
  if (t <= ks[0][0]) return ks[0][1];
  for (let i = 1; i < ks.length; i++) {
    if (t <= ks[i][0]) {
      const [t0, a] = ks[i - 1], [t1, b, e = E.io3] = ks[i];
      const p = e(clamp((t - t0) / (t1 - t0)));
      return Array.isArray(a) ? a.map((v, j) => lerp(v, b[j], p)) : lerp(a, b, p);
    }
  }
  return ks[ks.length - 1][1];
}
export const pulse = (t, t0, tau = 0.25) => (t < t0 ? 0 : Math.exp(-(t - t0) / tau));
export function rng(seed) {
  let s = seed >>> 0;
  return () => { s = (s + 0x6d2b79f5) >>> 0; let x = Math.imul(s ^ (s >>> 15), 1 | s); x = (x + Math.imul(x ^ (x >>> 7), 61 | x)) ^ x; return ((x ^ (x >>> 14)) >>> 0) / 4294967296; };
}
export const lin = (hex, m = 1) => new THREE.Color(hex).multiplyScalar(m);

/* ───────────── medidas del teléfono (17 Pro Max, alto = 2) ───────────── */
export const SW = 0.8923, SH = 1.9388, PX = SW / 1320;
const BW = 0.955, BH = 2.0, BD = 0.107, SR = 0.128, BR = 0.16;

/** Contorno de rectángulo con esquinas continuas (superelipse), en sentido antihorario. */
function squircle(w, h, r, n = 22) {
  const pts = [], R = r * 1.22, e = 2.55;
  const corner = (cx, cy, a0) => {
    for (let i = 0; i <= n; i++) {
      const a = a0 + (i / n) * Math.PI / 2, c = Math.cos(a), s = Math.sin(a);
      pts.push([cx + R * Math.sign(c) * Math.abs(c) ** (2 / e), cy + R * Math.sign(s) * Math.abs(s) ** (2 / e)]);
    }
  };
  corner(w / 2 - R, h / 2 - R, 0); corner(-w / 2 + R, h / 2 - R, Math.PI / 2);
  corner(-w / 2 + R, -h / 2 + R, Math.PI); corner(w / 2 - R, -h / 2 + R, 1.5 * Math.PI);
  return pts;
}
export function plateGeo(w, h, r) {
  const s = new THREE.Shape(squircle(w, h, r).map((p) => new THREE.Vector2(...p)));
  const g = new THREE.ShapeGeometry(s), p = g.attributes.position, uv = g.attributes.uv;
  for (let i = 0; i < p.count; i++) uv.setXY(i, p.getX(i) / w + 0.5, p.getY(i) / h + 0.5);
  return g;
}
/** Marco: barre un perfil redondeado por el contorno, con normales suaves. */
function frameGeo(w, h, r, d, b) {
  const o = squircle(w, h, r, 26), n = o.length, prof = [];
  for (let i = 0; i <= 8; i++) { const a = (i / 8) * Math.PI / 2; prof.push([b * (1 - Math.sin(a)), d / 2 - b + b * Math.cos(a), Math.sin(a), Math.cos(a)]); }
  for (let i = 0; i <= 8; i++) { const a = Math.PI / 2 + (i / 8) * Math.PI / 2; prof.push([b * (1 - Math.sin(a)), -d / 2 + b + b * Math.cos(a), Math.sin(a), Math.cos(a)]); }
  const pos = [], nor = [], idx = [], m = prof.length;
  for (let i = 0; i < n; i++) {
    const p = o[i], a = o[(i + n - 1) % n], c = o[(i + 1) % n];
    let tx = c[0] - a[0], ty = c[1] - a[1]; const L = Math.hypot(tx, ty); tx /= L; ty /= L;
    const nx = ty, ny = -tx;
    for (const [ins, z, no, nz] of prof) { pos.push(p[0] - nx * ins, p[1] - ny * ins, z); nor.push(nx * no, ny * no, nz); }
  }
  for (let i = 0; i < n; i++) for (let j = 0; j < m - 1; j++) {
    const a = i * m + j, c = ((i + 1) % n) * m + j;
    idx.push(a, a + 1, c, c, a + 1, c + 1);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
  g.setIndex(idx); return g;
}

const VUV = 'varying vec2 vUv; void main(){ vUv=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }';

/* ───────────── teléfono ───────────── */
let phoneGeo;
export class Phone {
  constructor(tex) {
    phoneGeo ??= {
      frame: frameGeo(BW, BH, BR, BD, 0.02), face: plateGeo(BW - 0.028, BH - 0.028, BR - 0.012), screen: plateGeo(SW, SH, SR),
      btn: frameGeo(0.02, 0.16, 0.009, 0.036, 0.006), btnS: frameGeo(0.02, 0.09, 0.009, 0.036, 0.006),
    };
    const G = phoneGeo;
    this.group = new THREE.Group();
    this.body = new THREE.Group(); this.group.add(this.body);
    const metal = this.metal = new THREE.MeshPhysicalMaterial({ color: 0x9aa3bd, metalness: 1, roughness: 0.24, side: THREE.DoubleSide, envMapIntensity: 1.15 });
    this.body.add(new THREE.Mesh(G.frame, metal));
    const black = new THREE.MeshPhysicalMaterial({ color: 0x010103, roughness: 0.12, metalness: 0, envMapIntensity: 0.5 });
    const face = new THREE.Mesh(G.face, black); face.position.z = BD / 2 - 0.0012; this.body.add(face);
    const back = new THREE.Mesh(G.face, new THREE.MeshPhysicalMaterial({ color: 0x1a2140, roughness: 0.42, metalness: 0.6 }));
    back.rotation.y = Math.PI; back.position.z = -BD / 2 + 0.0012; this.body.add(back);
    for (const [x, y, g] of [[-BW / 2 - 0.001, 0.56, G.btnS], [-BW / 2 - 0.001, 0.36, G.btn], [-BW / 2 - 0.001, 0.16, G.btn], [BW / 2 + 0.001, 0.3, G.btn]]) {
      const b = new THREE.Mesh(g, metal); b.position.set(x, y, 0); this.body.add(b);
    }
    this.u = {
      a: { value: tex }, b: { value: tex }, mixv: { value: 0 }, on: { value: 1 }, slide: { value: 0 }, gain: { value: 1 }, wipe: { value: 2 },
      hole: { value: new THREE.Vector4() }, holeA: { value: 0 }, glow: { value: new THREE.Vector4(0, 0, 0, 0) },
    };
    this.screen = new THREE.Mesh(G.screen, new THREE.ShaderMaterial({
      uniforms: this.u, vertexShader: VUV,
      fragmentShader: `varying vec2 vUv; uniform sampler2D a,b; uniform float mixv,on,slide,gain,holeA,wipe; uniform vec4 hole,glow;
      void main(){
        vec2 ua=vUv+vec2(slide*mixv,0.), ub=vUv-vec2(slide*(1.-mixv),0.);
        vec3 ca=texture2D(a,ua).rgb, cb=texture2D(b,ub).rgb, c;
        if(slide>0.) c = ub.x>=0. ? cb : ca; else c=mix(ca,cb,mixv);
        vec2 q=abs(vUv-hole.xy)-hole.zw; float h=1.-smoothstep(-.004,.004,max(q.x,q.y));
        c=mix(c,vec3(.0065,.009,.02),h*holeA);
        float g=glow.w*exp(-dot((vUv-glow.xy)*vec2(1.,2.17),(vUv-glow.xy)*vec2(1.,2.17))/(glow.z*glow.z+1e-5));
        c+=vec3(.45,.55,1.)*g;
        float w=smoothstep(wipe,wipe-.25,distance(vUv*vec2(1.,2.17),vec2(.5,1.08)));
        gl_FragColor=vec4(c*on*gain*w,1.);
      }`,
    }));
    this.screen.position.z = BD / 2 + 0.0006; this.group.add(this.screen);
    this.glass = new THREE.Mesh(G.screen, new THREE.MeshPhysicalMaterial({ color: 0, roughness: 0.1, metalness: 0, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, envMapIntensity: 0.16 }));
    this.glass.position.z = BD / 2 + 0.0012; this.group.add(this.glass);
    this.mats = [metal, black, back.material, this.glass.material];
  }
  /** El entorno va en cada material: con scene.environment, three ignora envMapIntensity. */
  light(env, rot) { for (const m of this.mats) { m.envMap = env; m.envMapRotation = rot; } return this; }
  /** Pantalla: a → b con mezcla m; slide=1 desliza en vez de fundir. */
  show(a, b = a, m = 0, slide = 0) { this.u.a.value = a; this.u.b.value = b; this.u.mixv.value = m; this.u.slide.value = slide; return this; }
  pose(x, y, z, rx = 0, ry = 0, rz = 0, s = 1) { this.group.position.set(x, y, z); this.group.rotation.set(rx, ry, rz, 'YXZ'); this.group.scale.setScalar(s); this.group.visible = true; return this; }
}

/* ───────────── tarjetas recortadas de pantallas reales ───────────── */
export class Card {
  /** tex + recorte en píxeles de la textura; r = radio en píxeles. */
  constructor(tex, x, y, w, h, r, { tw = 1320, th = 2868, scale = PX } = {}) {
    this.w = w * scale; this.h = h * scale;
    this.home = new THREE.Vector3(((x + w / 2) / tw - 0.5) * SW, (0.5 - (y + h / 2) / th) * SH, BD / 2 + 0.002);
    this.holeRect = [(x + w / 2) / tw, 1 - (y + h / 2) / th, w / tw / 2, h / th / 2];
    this.group = new THREE.Group();
    this.u = {
      map: { value: tex }, rect: { value: new THREE.Vector4(x / tw, 1 - (y + h) / th, w / tw, h / th) }, size: { value: new THREE.Vector2(this.w, this.h) },
      r: { value: r * scale }, op: { value: 1 }, sweep: { value: -1 }, edge: { value: 0 }, gain: { value: 1 }, tint: { value: new THREE.Color(0.55, 0.65, 1) }, press: { value: new THREE.Vector4(0, 0, 0, 0) }, ex: { value: 2.4 },
    };
    const m = 0.12;
    this.mesh = new THREE.Mesh(new THREE.PlaneGeometry(this.w, this.h), new THREE.ShaderMaterial({
      uniforms: this.u, transparent: true, depthWrite: false, vertexShader: VUV,
      fragmentShader: `varying vec2 vUv; uniform sampler2D map; uniform vec4 rect,press; uniform vec2 size; uniform float r,op,sweep,edge,gain,ex; uniform vec3 tint;
      float sd(vec2 p,vec2 b,float r){ vec2 q=abs(p)-b+r; vec2 m=max(q,0.); return min(max(q.x,q.y),0.)+pow(pow(m.x,ex)+pow(m.y,ex),1./ex)-r; }
      void main(){
        vec2 p=(vUv-.5)*size; float d=sd(p,size*.5,ex<2.1?r:r*1.12); float aa=fwidth(d);
        vec3 c=texture2D(map,rect.xy+vUv*rect.zw).rgb*gain;
        float s=vUv.x*.8+vUv.y*.35; float sw=exp(-pow((s-sweep)*7.,2.));
        c+=tint*sw*.16;
        float rim=exp(-pow(d/(.0045),2.)); c+=tint*rim*(edge*(.35+1.6*sw)+.0);
        vec2 q=(vUv-press.xy)*vec2(size.x/size.y,1.); float rr=length(q);
        c+=vec3(.7,.78,1.)*press.w*exp(-pow((rr-press.z)/.05,2.));
        gl_FragColor=vec4(c,(1.-smoothstep(-aa,aa,d))*op);
      }`,
    }));
    const sh = this.sh = { op: { value: 0 }, size: { value: new THREE.Vector2(this.w + m * 4, this.h + m * 4) }, inner: { value: new THREE.Vector2(this.w, this.h) }, col: { value: new THREE.Color(0, 0, 0) }, soft: { value: 0.09 } };
    this.shadow = new THREE.Mesh(new THREE.PlaneGeometry(this.w + m * 4, this.h + m * 4), new THREE.ShaderMaterial({
      uniforms: sh, transparent: true, depthWrite: false, vertexShader: VUV,
      fragmentShader: `varying vec2 vUv; uniform vec2 size,inner; uniform float op,soft; uniform vec3 col;
      void main(){ vec2 p=(vUv-.5)*size; vec2 q=abs(p)-inner*.5+.05; float d=length(max(q,0.))+min(max(q.x,q.y),0.)-.05; gl_FragColor=vec4(col,op*smoothstep(soft*1.7,-soft,d)); }`,
    }));
    this.shadow.position.z = -0.01; this.group.add(this.shadow, this.mesh);
  }
  set(x, y, z, { rx = 0, ry = 0, rz = 0, s = 1, op = 1, sh = 0, edge = 0, sweep = -1, gain = 1 } = {}) {
    this.group.visible = op > 0.002; this.group.position.set(x, y, z); this.group.rotation.set(rx, ry, rz, 'YXZ'); this.group.scale.setScalar(s);
    this.u.op.value = op; this.sh.op.value = sh * op; this.u.edge.value = edge; this.u.sweep.value = sweep; this.u.gain.value = gain; return this;
  }
}

/* ───────────── texto por letras, con desenfoque y brillo ───────────── */
export class Text {
  constructor(str, { size = 0.3, weight = 600, family = 'Inter Display', track = -0.022, lead = 1.08, align = 'center', c0 = 0xffffff, c1 = 0xc9c2ff, px = 256, stag = 0.022, dur = 0.7, rise = 0.32, world = false } = {}) {
    const pad = 0.34, cv = document.createElement('canvas'), g = cv.getContext('2d'), font = `${weight} ${px}px "${family}", system-ui`;
    g.font = font; g.fontKerning = 'normal';
    const lines = str.split('\n'), chars = []; let n = 0; this.width = 0;
    lines.forEach((ln, li) => {
      const cs = [...ln]; let run = '';
      const xs = cs.map((c, i) => { const x = g.measureText(run + c).width - g.measureText(c).width + i * track * px; run += c; return x; });
      const w = (g.measureText(ln).width + (cs.length - 1) * track * px) / px;
      this.width = Math.max(this.width, w * size);
      const off = align === 'center' ? -w / 2 : align === 'right' ? -w : 0;
      cs.forEach((c, i) => { if (c !== ' ') chars.push({ c, x: xs[i] / px + off, w: g.measureText(c).width / px, y: -(li - (lines.length - 1) / 2) * lead, i: n, lx: (xs[i] / px) / w }); n++; });
    });
    this.n = n;
    const cellH = Math.ceil((1.1 + pad * 2) * px), maxW = 4096; let cx = 0, cy = 0;
    for (const o of chars) { const cw = Math.ceil((o.w + pad * 2) * px); if (cx + cw > maxW) { cx = 0; cy += cellH; } o.cx = cx; o.cy = cy; o.cw = cw; cx += cw; }
    cv.width = maxW; cv.height = cy + cellH; g.font = font; g.fillStyle = '#fff'; g.textBaseline = 'alphabetic';
    const base = (pad + 0.86) * px;
    for (const o of chars) g.fillText(o.c, o.cx + pad * px, o.cy + base);
    const tex = new THREE.CanvasTexture(cv); tex.colorSpace = THREE.NoColorSpace; tex.anisotropy = 8; tex.minFilter = THREE.LinearMipmapLinearFilter;
    const P = [], U = [], C = [], I = [], idx = [];
    chars.forEach((o, j) => {
      const x0 = o.x - pad, x1 = x0 + o.cw / px, yT = o.y + 0.86 - 0.36 + pad, yB = yT - cellH / px;
      for (const [x, y, u, v] of [[x0, yB, o.cx, o.cy + cellH], [x1, yB, o.cx + o.cw, o.cy + cellH], [x1, yT, o.cx + o.cw, o.cy], [x0, yT, o.cx, o.cy]]) {
        P.push(x * size, y * size, 0); U.push(u / cv.width, 1 - v / cv.height); C.push((o.x + o.w / 2) * size, o.y * size, o.lx); I.push(o.i);
      }
      const b = j * 4; idx.push(b, b + 1, b + 2, b, b + 2, b + 3);
    });
    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); geo.setAttribute('uv', new THREE.Float32BufferAttribute(U, 2));
    geo.setAttribute('aC', new THREE.Float32BufferAttribute(C, 3)); geo.setAttribute('aI', new THREE.Float32BufferAttribute(I, 1)); geo.setIndex(idx);
    this.u = {
      map: { value: tex }, t: { value: 0 }, o: { value: -1 }, stag: { value: stag }, dur: { value: dur }, em: { value: size }, rise: { value: rise }, op: { value: 1 }, sweep: { value: -1 },
      c0: { value: new THREE.Color(c0) }, c1: { value: new THREE.Color(c1) }, res: { value: new THREE.Vector2(cv.width, cv.height) }, px: { value: px }, blur: { value: 0 }, gain: { value: 1 },
    };
    this.mesh = new THREE.Mesh(geo, new THREE.ShaderMaterial({
      uniforms: this.u, transparent: true, depthTest: world, depthWrite: false, side: THREE.DoubleSide,
      vertexShader: `attribute vec3 aC; attribute float aI; uniform float t,o,stag,dur,em,rise; varying vec2 vUv; varying float vB,vA,vX,vY;
      void main(){
        vUv=uv; float p=clamp((t-aI*stag)/dur,0.,1.); p=1.-pow(1.-p,4.);
        float q=o<0.?0.:clamp((o-aI*stag*.35)/.38,0.,1.); q=q*q;
        vec2 d=position.xy-aC.xy; float s=mix(1.22,1.,p)*mix(1.,.94,q);
        vec3 pos=vec3(aC.xy+d*s,0.); pos.y+=em*(-rise*(1.-p)+rise*.8*q); pos.x+=aC.x*(1.-p)*.05;
        vB=(1.-p)+q; vA=p*(1.-q); vX=aC.z; vY=d.y/em+.5;
        gl_Position=projectionMatrix*modelViewMatrix*vec4(pos,1.);
      }`,
      fragmentShader: `uniform sampler2D map; uniform vec3 c0,c1; uniform vec2 res; uniform float px,op,sweep,blur,gain; varying vec2 vUv; varying float vB,vA,vX,vY;
      void main(){
        float b=vB+blur, a;
        if(b<.012) a=texture2D(map,vUv).a;
        else { float R=b*px*.2; float l=log2(max(R*.55,1.)); a=0.; float w=0.;
          for(int i=0;i<14;i++){ float f=(float(i)+.5)/14.; float an=float(i)*2.39996; vec2 of=vec2(cos(an),sin(an))*sqrt(f)*R/res; float g=exp(-f*1.6); a+=textureLod(map,vUv+of,l).a*g; w+=g; } a/=w; }
        vec3 c=mix(c0,c1,clamp(vX*.75+(1.-vY)*.3,0.,1.));
        c+=vec3(.6,.7,1.)*1.6*exp(-pow((vX-sweep)*9.,2.));
        gl_FragColor=vec4(c*gain,a*vA*op);
      }`,
    }));
    this.mesh.frustumCulled = false; this.mesh.visible = false;
  }
  /** Entra en t0 y sale en t1 (Infinity: se queda). */
  at(t, t0, t1 = Infinity, { x = 0, y = 0, z = 0, s = 1, op = 1, sweep = -1, drift = 0.012 } = {}) {
    const on = t >= t0 && t < t1 + 0.75; this.mesh.visible = on; if (!on) return this;
    this.u.t.value = t - t0; this.u.o.value = t1 === Infinity ? -1 : t - t1; this.u.op.value = op; this.u.sweep.value = sweep;
    this.mesh.position.set(x, y, z); this.mesh.scale.setScalar(s * (1 + drift * (t - t0))); return this;
  }
}

/* ───────────── marca orbital en 3D ───────────── */
// Dos cintas cuyo ancho gira de frente a canto: de frente reproducen el ícono.
const CS = 1 / 512, sup = (th, a, b, n) => { const c = Math.cos(th), s = Math.sin(th), r = (Math.abs(c / a) ** n + Math.abs(s / b) ** n) ** (-1 / n); return [r * c, r * s]; };
export function ribbonPoint(loop, th, v, out = []) {
  const o = sup(th, 229.5, 361.5, 1.84), i = sup(th, 226, 235, 1.42);
  const mx = (o[0] + i[0]) / 2, my = (o[1] + i[1]) / 2, dx = (o[0] - i[0]) / 2, dy = (o[1] - i[1]) / 2;
  const W = 63.27, pw = Math.hypot(dx, dy), z = Math.sqrt(Math.max(0, W * W - pw * pw)) * Math.sign(Math.cos(th) || 1) * 0.9;
  const s = v * 2 - 1; let x = (mx + dx * s) * CS, y = (my + dy * s) * CS; const zz = z * s * CS;
  if (loop) { const q = x; x = -y; y = q * 1.0; }
  out[0] = x; out[1] = y; out[2] = zz + (loop ? -0.004 : 0.004); return out;
}
export class Ribbon {
  constructor() {
    this.group = new THREE.Group();
    this.u = { t: { value: 0 }, op: { value: 1 }, amp: { value: 0 }, light: { value: new THREE.Vector3(-0.5, 0.7, 0.6) }, gain: { value: 1 }, sweep: { value: -9 }, reveal: { value: 1 } };
    const N = 360, M = 14;
    for (let l = 0; l < 2; l++) {
      const pos = [], uv = [], idx = [], p = [];
      for (let i = 0; i <= N; i++) for (let j = 0; j <= M; j++) { ribbonPoint(l, (i / N) * Math.PI * 2, j / M, p); pos.push(...p); uv.push(i / N, j / M); }
      for (let i = 0; i < N; i++) for (let j = 0; j < M; j++) { const a = i * (M + 1) + j, b = a + M + 1; idx.push(a, b, a + 1, b, b + 1, a + 1); }
      const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); g.setIndex(idx); g.computeVertexNormals();
      const m = new THREE.Mesh(g, new THREE.ShaderMaterial({
        uniforms: { ...this.u, loop: { value: l } }, transparent: true, side: THREE.DoubleSide, depthWrite: true,
        vertexShader: `uniform float t,amp,loop; varying vec3 vN,vP,vO; varying vec2 vUv;
        void main(){ vUv=uv; vec3 p=position; float a=uv.x*6.28318; float w=sin(a*3.+t*5.+loop*1.7)*.5+sin(a*5.-t*7.3+loop)*.3+sin(a*2.+t*3.1)*.4;
          p*=1.+amp*w*.16; p.z+=amp*.12*sin(a*4.+t*6.+loop*2.); vO=position; vN=normalize(normalMatrix*normal); vec4 mv=modelViewMatrix*vec4(p,1.); vP=mv.xyz; gl_Position=projectionMatrix*mv; }`,
        fragmentShader: `uniform vec3 light; uniform float op,gain,sweep,t,loop,reveal; varying vec3 vN,vP,vO; varying vec2 vUv;
        vec3 lin(vec3 c){ return pow(c,vec3(2.2)); }
        void main(){
          vec3 V=normalize(-vP), N=normalize(vN); float f=dot(N,V); if(f<0.){ N=-N; f=-f; }
          float g=clamp(dot(vO.xy,normalize(vec2(.62,-.78)))*.72+.5,0.,1.);
          vec3 c=mix(lin(vec3(.80,.92,1.)),lin(vec3(.77,.72,.98)),smoothstep(0.,.55,g)); c=mix(c,lin(vec3(.58,.40,.95)),smoothstep(.5,1.,g));
          vec3 L=normalize(light), H=normalize(L+V); float dif=.5+.5*dot(N,L); float sp=pow(max(dot(N,H),0.),46.);
          float edge=smoothstep(0.,.05,vUv.y)*smoothstep(1.,.95,vUv.y); float grad=mix(.62,1.12,vUv.y);
          vec3 deep=lin(vec3(.23,.31,.82)); float fr=pow(1.-f,2.2);
          vec3 col=mix(deep,c,.22+.78*smoothstep(.12,.95,f))*(.22+.78*dif)*grad;
          col+=vec3(.75,.85,1.)*sp*.9; col+=lin(vec3(.62,.70,1.))*fr*.55; col+=vec3(.8,.88,1.)*(1.-edge)*.35;
          float s=vO.x*.8+vO.y*.45; col+=vec3(.8,.9,1.)*.75*exp(-pow((s-sweep)*5.,2.));
          float rv=step(fract(vUv.x+loop*.25),reveal);
          gl_FragColor=vec4(col*gain,op*.95*rv);
        }`,
      }));
      this.group.add(m);
    }
  }
  pose(x, y, z, rx, ry, rz, s) { this.group.position.set(x, y, z); this.group.rotation.set(rx, ry, rz, 'YXZ'); this.group.scale.setScalar(s); this.group.visible = true; return this; }
}

/* ───────────── partículas ───────────── */
export class Dust {
  constructor(n = 52000) {
    const r = rng(7), A = new Float32Array(n * 3), B = new Float32Array(n * 3), R = new Float32Array(n * 4), p = [];
    for (let i = 0; i < n; i++) {
      const th = r() * 6.28318, ph = Math.acos(2 * r() - 1), rad = 0.35 + 2.9 * r() ** 0.6;
      A.set([rad * Math.sin(ph) * Math.cos(th) * 1.6, rad * Math.cos(ph) * 0.9, rad * Math.sin(ph) * Math.sin(th)], i * 3);
      ribbonPoint(i % 2, r() * 6.28318, r(), p); B.set(p, i * 3); R.set([r(), r(), r(), r()], i * 4);
    }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(A, 3)); g.setAttribute('b', new THREE.BufferAttribute(B, 3)); g.setAttribute('r', new THREE.BufferAttribute(R, 4));
    this.u = { t: { value: 0 }, morph: { value: 0 }, burst: { value: 1 }, swirl: { value: 0 }, op: { value: 1 }, size: { value: 1 }, h: { value: 1080 }, keep: { value: 1 }, scaleB: { value: 1 } };
    this.mesh = new THREE.Points(g, new THREE.ShaderMaterial({
      uniforms: this.u, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
      vertexShader: `attribute vec3 b; attribute vec4 r; uniform float t,morph,burst,swirl,size,h,keep,scaleB; varying vec3 vC; varying float vA;
      void main(){
        float m=clamp(morph*1.6-r.x*.6,0.,1.); m=m*m*(3.-2.*m);
        vec3 a=position*burst; a+=.10*vec3(sin(t*.7+r.y*40.),cos(t*.6+r.z*40.),sin(t*.5+r.w*40.))*burst;
        float an=swirl*(1.-m)*(.6+r.y)/(.35+length(a.xy)); float c=cos(an),s=sin(an); a.xy=mat2(c,-s,s,c)*a.xy;
        vec3 p=mix(a,b*scaleB,m); p+=normalize(a+1e-4)*sin(m*3.1416)*.14*r.z;
        vec4 mv=modelViewMatrix*vec4(p,1.); gl_Position=projectionMatrix*mv;
        float tw=.55+.45*sin(t*(2.+r.y*5.)+r.z*50.);
        gl_PointSize=clamp(size*h*(.0011+.0030*r.w*r.w)*projectionMatrix[1][1]/max(-mv.z,.05),1.,h*.02);
        vC=mix(vec3(.30,.48,1.),vec3(.58,.34,1.),r.y)*(1.+1.2*r.w*r.w); vA=tw*step(r.x,keep);
      }`,
      fragmentShader: `uniform float op; varying vec3 vC; varying float vA; void main(){ vec2 q=gl_PointCoord*2.-1.; float d=dot(q,q); if(d>1.) discard; gl_FragColor=vec4(vC*pow(1.-d,1.6)*op*vA,1.); }`,
    }));
    this.mesh.frustumCulled = false;
  }
}

/* ───────────── órbitas de luz ───────────── */
export class Orbit {
  constructor(rx, ry, w = 0.0035, col = 0x8fa8ff) {
    const N = 420, pos = [], uv = [], idx = [];
    for (let i = 0; i <= N; i++) { const a = (i / N) * 6.28318, c = Math.cos(a), s = Math.sin(a); for (let j = 0; j < 5; j++) { const b = (j / 4) * 6.28318; pos.push(c * (rx + w * Math.cos(b)), s * (ry + w * Math.cos(b)), w * Math.sin(b)); uv.push(i / N, j / 4); } }
    for (let i = 0; i < N; i++) for (let j = 0; j < 4; j++) { const a = i * 5 + j; idx.push(a, a + 5, a + 1, a + 5, a + 6, a + 1); }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); g.setIndex(idx);
    this.u = { head: { value: 0 }, len: { value: 0.35 }, op: { value: 1 }, col: { value: new THREE.Color(col) }, base: { value: 0.05 } };
    this.mesh = new THREE.Mesh(g, new THREE.ShaderMaterial({
      uniforms: this.u, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide, vertexShader: VUV,
      fragmentShader: `varying vec2 vUv; uniform float head,len,op,base; uniform vec3 col; void main(){ float d=fract(head-vUv.x); float k=pow(max(0.,1.-d/len),2.4); gl_FragColor=vec4(col*(base+2.6*k+5.*pow(max(0.,1.-d/.012),2.))*op,1.); }`,
    }));
    this.mesh.frustumCulled = false;
  }
  set(op, head, rx, ry, rz, x = 0, y = 0, z = 0, s = 1) { this.mesh.visible = op > 0.002; this.u.op.value = op; this.u.head.value = head; this.mesh.rotation.set(rx, ry, rz); this.mesh.position.set(x, y, z); this.mesh.scale.setScalar(s); }
}

/* ───────────── hebras de voz ───────────── */
export class Strings {
  constructor(n = 34, seg = 260) {
    const pos = [], idx = [];
    for (let l = 0; l < n; l++) { const b = pos.length / 3; for (let i = 0; i <= seg; i++) for (const s of [-1, 1]) pos.push(i / seg, s, l / (n - 1)); for (let i = 0; i < seg; i++) { const a = b + i * 2; idx.push(a, a + 2, a + 1, a + 2, a + 3, a + 1); } }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setIndex(idx);
    this.u = { t: { value: 0 }, amp: { value: 0 }, op: { value: 1 }, L: { value: 3.2 }, w: { value: 0.0022 }, pinch: { value: 0 } };
    this.mesh = new THREE.Mesh(g, new THREE.ShaderMaterial({
      uniforms: this.u, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide,
      vertexShader: `uniform float t,amp,L,w,pinch; varying float vX,vL,vI;
      float f(float x,float l){ float e=exp(-pow(x*mix(1.25,4.,pinch),2.)); float a=sin(x*5.5+t*2.6+l*2.4)*.42+sin(x*11.-t*4.1+l*4.2)*.26+sin(x*19.+t*6.7+l*1.3)*.13; return a*e*(.18+.82*l)*amp + .02*sin(x*2.+t+l*6.); }
      void main(){ float x=position.x*2.-1., l=position.z; float y=f(x,l), d=(f(x+.004,l)-y)/(.004*L); float k=w*sqrt(1.+d*d);
        vec3 p=vec3(x*L,y+position.y*k,(l-.5)*.5*(1.-pinch)); vX=x; vL=l; vI=position.y; gl_Position=projectionMatrix*modelViewMatrix*vec4(p,1.); }`,
      fragmentShader: `uniform float op,t; varying float vX,vL,vI; void main(){ vec3 c=mix(vec3(.16,.32,1.),vec3(.62,.34,1.),clamp(vL*.7+vX*.35+.15,0.,1.)); float e=smoothstep(1.,.35,abs(vX)); float h=.55+.45*sin(vX*4.-t*3.+vL*9.); gl_FragColor=vec4(c*e*(1.-vI*vI)*(.35+1.1*h*pow(vL,1.5))*op,1.); }`,
    }));
    this.mesh.frustumCulled = false;
  }
}

/* ───────────── fondo ───────────── */
export function makeBackdrop() {
  const u = { t: { value: 0 }, asp: { value: 16 / 9 }, blue: { value: 1 }, iris: { value: 1 }, c: { value: new THREE.Vector2(0, 0) }, light: { value: 0 }, focus: { value: 0 } };
  const m = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({
    uniforms: u, depthTest: false, depthWrite: false,
    vertexShader: 'varying vec2 p; void main(){ p=position.xy; gl_Position=vec4(position.xy,1.,1.); }',
    fragmentShader: `varying vec2 p; uniform float t,asp,blue,iris,light,focus; uniform vec2 c;
    float g(vec2 q,vec2 o,vec2 s){ q=(q-o)/s; return exp(-dot(q,q)); }
    void main(){ vec2 q=vec2(p.x*max(asp,1.),p.y*max(1.,1./asp))-c;
      vec3 k=vec3(.0012,.0017,.0042);
      k+=blue*vec3(.005,.018,.082)*g(q,vec2(-.95+.18*sin(t*.23),.62+.12*cos(t*.31)),vec2(1.05,.72));
      k+=iris*vec3(.024,.010,.066)*g(q,vec2(1.15+.15*cos(t*.19),-.35+.2*sin(t*.27)),vec2(.95,.8));
      k+=focus*vec3(.022,.042,.20)*g(q,vec2(0.),vec2(.62,.62));
      vec3 w=vec3(.90,.925,.975)+vec3(-.17,-.07,.02)*g(q,vec2(-.9,.7),vec2(1.2,.9))+vec3(-.06,-.12,.02)*g(q,vec2(1.1,.2),vec2(1.,.9));
      gl_FragColor=vec4(mix(k,w,light),1.); }`,
  }));
  m.renderOrder = -1000; m.frustumCulled = false; return { mesh: m, u };
}

/** Estudio de luces para los reflejos del metal y del vidrio. */
export function makeEnv(renderer) {
  const s = new THREE.Scene(); s.background = new THREE.Color(0.004, 0.006, 0.014);
  const panel = (w, h, x, y, z, col, i) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: new THREE.Color(col).multiplyScalar(i), side: THREE.DoubleSide })); m.position.set(x, y, z); m.lookAt(0, 0, 0); s.add(m); };
  panel(2.2, 9, -9, 1, 1.5, 0x9db8ff, 15); panel(1.6, 9, 9, 0, -1, 0xb79cff, 14); panel(9, 1.4, 0, 9, -1, 0xffffff, 10);
  panel(7, 1, 0, -9, 2, 0x4a63ff, 5); panel(1.0, 6, 4.5, 2, 8.5, 0xdfe8ff, 5); panel(5, 5, 0, 1, -9.5, 0x24327a, 1.6);
  const p = new THREE.PMREMGenerator(renderer), rt = p.fromScene(s, 0.012, 0.1, 60); p.dispose(); return rt.texture;
}

/* ───────────── imagen final: acumulación, resplandor y revelado ───────────── */
export class Film {
  constructor(renderer, W, H) {
    this.r = renderer; this.W = W; this.H = H;
    const rt = (w, h, depth = false) => new THREE.WebGLRenderTarget(w, h, { type: THREE.HalfFloatType, depthBuffer: depth, minFilter: THREE.LinearFilter, magFilter: THREE.LinearFilter, generateMipmaps: false });
    this.a = rt(W, H, true); this.acc = rt(W, H);
    this.mips = []; let w = W, h = H; for (let i = 0; i < 7; i++) { w = Math.max(2, w >> 1); h = Math.max(2, h >> 1); this.mips.push([rt(w, h), rt(w, h)]); }
    this.streak = [rt(W >> 3, H >> 2), rt(W >> 3, H >> 2)];
    this.cam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1); this.quad = new THREE.Mesh(new THREE.PlaneGeometry(2, 2)); this.quad.frustumCulled = false; this.sc = new THREE.Scene(); this.sc.add(this.quad);
    const V = 'varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,0.,1.); }';
    const mk = (u, f, o = {}) => new THREE.ShaderMaterial({ uniforms: u, vertexShader: V, fragmentShader: 'varying vec2 v;' + f, depthTest: false, depthWrite: false, ...o });
    this.add = mk({ m: { value: null }, w: { value: 1 } }, 'uniform sampler2D m; uniform float w; void main(){ gl_FragColor=vec4(min(texture2D(m,v).rgb,vec3(24.))*w,1.); }', { blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor, blendEquation: THREE.AddEquation, transparent: true });
    this.down = mk({ m: { value: null }, px: { value: new THREE.Vector2() }, first: { value: 0 }, th: { value: 0.75 } }, `uniform sampler2D m; uniform vec2 px; uniform float first,th;
      vec3 s(vec2 o){ vec3 c=texture2D(m,v+o*px).rgb; if(first>.5){ float l=max(c.r,max(c.g,c.b)); c*=smoothstep(th*.35,th*1.6,l); c/=1.+l*.12; } return c; }
      void main(){ vec3 c=s(vec2(0.))*.125; c+=(s(vec2(-1.,-1.))+s(vec2(1.,-1.))+s(vec2(-1.,1.))+s(vec2(1.,1.)))*.125; c+=(s(vec2(-2.,0.))+s(vec2(2.,0.))+s(vec2(0.,-2.))+s(vec2(0.,2.)))*.0625; c+=(s(vec2(-2.,-2.))+s(vec2(2.,-2.))+s(vec2(-2.,2.))+s(vec2(2.,2.)))*.03125; gl_FragColor=vec4(c,1.); }`);
    this.up = mk({ m: { value: null }, n: { value: null }, px: { value: new THREE.Vector2() }, k: { value: 1 } }, `uniform sampler2D m,n; uniform vec2 px; uniform float k;
      vec3 s(vec2 o){ return texture2D(n,v+o*px).rgb; }
      void main(){ vec3 c=s(vec2(0.))*4.+(s(vec2(-1.,0.))+s(vec2(1.,0.))+s(vec2(0.,-1.))+s(vec2(0.,1.)))*2.+s(vec2(-1.,-1.))+s(vec2(1.,-1.))+s(vec2(-1.,1.))+s(vec2(1.,1.)); gl_FragColor=vec4(texture2D(m,v).rgb+c/16.*k,1.); }`);
    this.line = mk({ m: { value: null }, d: { value: 1 }, first: { value: 1 } }, `uniform sampler2D m; uniform float d,first; void main(){ vec3 c=vec3(0.); float w=0.; for(int i=-10;i<=10;i++){ float g=exp(-pow(float(i)/5.5,2.)); vec3 s=texture2D(m,v+vec2(float(i)*d,0.)).rgb; if(first>.5) s=max(s-.55,0.); c+=s*g; w+=g; } gl_FragColor=vec4(c/w,1.); }`);
    this.out = mk({ m: { value: this.acc.texture }, b: { value: null }, s: { value: null }, bloom: { value: 0.5 }, stk: { value: 0.25 }, ca: { value: 0.0012 }, vig: { value: 0.32 }, seed: { value: 0 }, fade: { value: 1 }, grain: { value: 1 }, flash: { value: 0 }, asp: { value: W / H } }, `
      uniform sampler2D m,b,s; uniform float bloom,stk,ca,vig,seed,fade,grain,flash,asp;
      float h(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
      vec3 roll(vec3 x){ const float a=.72; return mix(x,a+(1.-a)*tanh((x-a)/(1.-a)),step(a,x)); }
      void main(){ vec2 d=(v-.5); vec2 e=d*dot(d,d)*ca*18.;
        vec3 c=vec3(texture2D(m,v-e).r,texture2D(m,v).g,texture2D(m,v+e).b);
        c+=texture2D(b,v).rgb*bloom; c+=texture2D(s,v).rgb*vec3(.45,.6,1.)*stk; c+=flash*vec3(.42,.55,1.);
        vec2 z=d*vec2(min(asp,1.2),min(1./asp,1.2))*1.25; c*=1.-vig*smoothstep(.15,1.1,dot(z,z)*1.6);
        c=roll(max(c*fade,0.)); c=mix(12.92*c,1.055*pow(max(c,1e-5),vec3(1./2.4))-.055,step(.0031308,c));
        vec2 g=floor(gl_FragCoord.xy/max(1.,floor(1080.*asp/1920.*0.+1.)));
        float n=h(g+seed)+h(g+seed*1.7+19.)-1.; c+=n*(1./255.)*(1.1+grain*1.5*(1.-smoothstep(.25,.95,c.g)));
        gl_FragColor=vec4(c,1.); }`);
  }
  pass(mat, target) { this.quad.material = mat; this.r.setRenderTarget(target); this.r.render(this.sc, this.cam); }
  /** draw(s, S) dibuja la submuestra s de S en el destino actual. */
  frame(S, draw, look, frameNo) {
    const r = this.r; r.autoClear = false;
    r.setRenderTarget(this.acc); r.setClearColor(0, 0); r.clear();
    for (let i = 0; i < S; i++) {
      r.setRenderTarget(this.a); r.setClearColor(0, 1); r.clear(); draw(i, S);
      this.add.uniforms.m.value = this.a.texture; this.add.uniforms.w.value = 1 / S; this.pass(this.add, this.acc);
    }
    let src = this.acc.texture, w = this.W, h = this.H;
    this.mips.forEach(([d], i) => { const u = this.down.uniforms; u.m.value = src; u.px.value.set(1 / w, 1 / h); u.first.value = i === 0 ? 1 : 0; this.pass(this.down, d); src = d.texture; w = d.width; h = d.height; });
    let n = this.mips[6][0]; for (let i = 5; i >= 0; i--) { const [d, o] = this.mips[i], u = this.up.uniforms; u.m.value = d.texture; u.n.value = n.texture; u.px.value.set(1 / n.width, 1 / n.height); u.k.value = 0.92; this.pass(this.up, o); n = o; }
    const L = this.line.uniforms; L.m.value = this.mips[1][0].texture; L.first.value = 1; L.d.value = 0.0035; this.pass(this.line, this.streak[0]);
    L.m.value = this.streak[0].texture; L.first.value = 0; L.d.value = 0.016; this.pass(this.line, this.streak[1]);
    const o = this.out.uniforms; o.b.value = n.texture; o.s.value = this.streak[1].texture; o.seed.value = (frameNo % 977) * 3.7;
    o.bloom.value = look.bloom ?? 0.16; o.stk.value = look.streak ?? 0.35; o.vig.value = look.vig ?? 0.34; o.fade.value = look.fade ?? 1; o.flash.value = look.flash ?? 0; o.ca.value = look.ca ?? 0.0012; o.grain.value = look.grain ?? 1;
    this.pass(this.out, null);
  }
}
