// Guion y puesta en escena. 120 BPM: cada compás dura 2 s y los cortes caen en el pulso.
//   0 ruido · 8 silencio · 10 marca · 14 Hoy · 20 voz · 28 propuesta · 34 costumbres
//   40 avisos · 44 widgets · 48 montaje · 52 cierre
import * as THREE from 'three';
import { k, E, clamp, lerp, inv, pulse, rng, SW, SH, PX, Phone, Card, Text, Ribbon, Dust, Orbit, Strings, makeBackdrop } from './engine.js';
import { PHRASE } from './screens.js';

export const DUR = 64;
const halton = (i, b) => { let f = 1, r = 0; while (i > 0) { f /= b; r += f * (i % b); i = Math.floor(i / b); } return r; };
const GREEN = new THREE.Color(0.25, 1, 0.68), LAV = new THREE.Color(0.62, 0.5, 1), ICE = new THREE.Color(0.5, 0.65, 1), HALO = new THREE.Color(0.16, 0.32, 1.15), HALV = new THREE.Color(0.40, 0.22, 1.1);

export class Movie {
  constructor(T, env, W, H, end) {
    this.T = T; this.V = H > W; this.asp = W / H;
    const S = (this.scene = new THREE.Scene()), O = (this.over = new THREE.Scene()), V = this.V;
    this.cam = new THREE.PerspectiveCamera(24, this.asp, 0.05, 200);
    const ow = V ? this.asp : this.asp; this.ocam = new THREE.OrthographicCamera(-ow, ow, 1, -1, -5, 5);
    this.bg = makeBackdrop(); S.add(this.bg.mesh); this.bg.u.asp.value = this.asp;
    this.all = []; const reg = (o, obj, to = S) => { to.add(obj); this.all.push(obj); return o; };

    this.ph = [0, 1, 2, 3, 4].map(() => { const p = new Phone(T['d-hoy']).light(env, S.environmentRotation); return reg(p, p.group); });
    this.rib = new Ribbon(); reg(this.rib, this.rib.group);
    this.dust = new Dust(); reg(this.dust, this.dust.mesh);
    this.orb = [new Orbit(1.35, 1.35, 0.0032, 0x7f9bff), new Orbit(1.6, 1.6, 0.0026, 0xa98bff), new Orbit(1.9, 1.9, 0.0022, 0x6f86ff)]; this.orb.forEach((o) => reg(o, o.mesh));
    this.str = new Strings(); reg(this.str, this.str.mesh);

    // Destello: disco suave que mira a la cámara.
    this.glows = [0, 1, 2, 3, 4].map(() => {
      const u = { i: { value: 0 }, c: { value: new THREE.Color(0.5, 0.62, 1) }, p: { value: 2.2 } };
      const m = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({ uniforms: u, transparent: true, depthWrite: false, depthTest: false, blending: THREE.AdditiveBlending, vertexShader: 'varying vec2 q; void main(){ q=position.xy; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }', fragmentShader: 'varying vec2 q; uniform float i,p; uniform vec3 c; void main(){ float d=length(q); float a=pow(max(0.,1.-d),p); gl_FragColor=vec4(c*a*i,1.); }' }));
      m.renderOrder = -5; S.add(m); this.all.push(m); m.userData.u = u; return m;
    });

    // Tarjetas recortadas de las pantallas. Coordenadas en píxeles de la captura.
    const card = (n, ...a) => { const c = new Card(T[n], ...a); return reg(c, c.group); };
    this.c = {
      prox: card('d-hoy', 60, 836, 1200, 421, 72), imp: card('d-hoy', 60, 1415, 1200, 215, 62),
      prop: card('d-propuesta', 60, 644, 1200, 593, 72), ok: card('d-ok', 60, 644, 1200, 350, 66), hab: card('d-habito', 60, 723, 1200, 533, 72),
      rec: card('d-chat', 174, 667, 1086, 271, 34), fut: card('d-agenda22', 60, 1901, 1200, 232, 66),
      w1: card('d-widgets', 115, 229, 508, 508, 68), w2: card('d-widgets', 697, 229, 508, 508, 68), w3: card('d-widgets', 115, 781, 1090, 509, 68), w4: card('d-widgets', 115, 1333, 1090, 509, 68),
    };
    this.c.aviso = reg(...((c) => [c, c.group])(new Card(T.aviso, 0, 0, 1200, 344, 84, { tw: 1200, th: 344 })));
    this.c.aviso.home.set(0, (0.5 - (1790 + 172) / 2868) * SH, 0.056);
    this.icon = reg(...((c) => [c, c.group])(new Card(T.icon, 0, 0, 1024, 1024, 229, { tw: 1024, th: 1024, scale: 2 / 1024 })));
    this.cta = reg(...((c) => [c, c.group])(new Card(T.cta(end === 'pronto' ? 'Muy pronto en el App Store' : 'Descárgala en el App Store'), 0, 0, 1500, 230, 104, { tw: 1500, th: 230, scale: (V ? 0.98 : 1.3) / 1500 })), O); this.cta.u.ex.value = 2; this.cta.u.r.value = this.cta.h / 2;
    this.days = []; for (let r = 0; r < 4; r++) for (let c = 0; c < 7; c++) { const mk = (tx) => { const d = new Card(tx, 0, 0, 300, 300, 58, { tw: 300, th: 300, scale: 0.36 / 300 }); S.add(d.group); this.all.push(d.group); return d; }; this.days.push({ r, c, a: mk(T.day[`${r}${c}`]), b: c ? null : mk(T.day[`${r}x`]) }); }

    // Titulares (capa plana) y pensamientos (en el espacio).
    this.ti = {}; const ti = (id, s, o = {}) => { const x = new Text(s, o); O.add(x.mesh); this.all.push(x.mesh); this.ti[id] = x; };
    const big = V ? 0.135 : 0.235, mid = V ? 0.118 : 0.198, al = V ? 'center' : 'left';
    ti('h1', 'Tu cabeza', { size: big }); ti('h2', V ? 'no es una\nagenda.' : 'no es una agenda.', { size: big });
    ti('logo', 'Focus', { size: V ? 0.17 : 0.25, stag: 0.05, dur: 0.9 });
    ti('dia', 'Todo tu día,\nde un vistazo.', { size: mid, align: al }); ti('lp', 'Lo próximo.', { size: mid, align: al }); ti('li', 'Lo importante.', { size: mid, align: al });
    ti('voz', V ? 'Dilo como\nte salga.' : 'Dilo como te salga.', { size: big }); ti('ag', 'Focus\nlo agenda.', { size: mid, align: al });
    ti('esp', 'Encuentra\nel espacio.', { size: mid, align: al }); ti('tu', 'Tú decides.', { size: mid, align: al });
    ti('cos', 'Aprende tus\ncostumbres.', { size: mid, align: al }); ti('iph', 'Las aprende\nen tu iPhone.', { size: mid, align: al });
    ti('ami', 'Te lo recuerda\ncomo un amigo.', { size: mid, align: al }); ti('wid', 'Tu día,\nsin abrir la app.', { size: mid });
    ti('todo', V ? 'Todo en un\nsolo lugar.' : 'Todo en un solo lugar.', { size: V ? 0.11 : 0.16 });
    ti('menos', 'Menos en la cabeza.', { size: V ? 0.096 : 0.15 }); ti('mas', 'Más en la vida.', { size: V ? 0.096 : 0.15 });
    ti('pie', 'Empieza sin cuenta  ·  usefocus.me', { size: V ? 0.046 : 0.058, weight: 500, track: 0, c0: 0xb9c4ea, c1: 0xb9c4ea, stag: 0.008 });
    this.bigw = ['Hoy', 'Pendientes', 'Agenda', 'Mes', 'De día', 'De noche'].map((s, i) => { const x = new Text(s, { size: 1, weight: 700, track: -0.035, stag: 0.012, dur: 0.28, rise: 0.15, world: true, c0: i === 4 ? 0x2f4fd0 : 0x6f8cff, c1: i === 4 ? 0x7a55d8 : 0xa67cff }); S.add(x.mesh); this.all.push(x.mesh); return x; });

    // La frase dictada, palabra por palabra.
    const g = document.createElement('canvas').getContext('2d'); g.font = '600 200px "Inter Display"';
    const ph = V ? 0.08 : 0.142, w = (s) => (g.measureText(s).width / 200 - 0.018 * s.length) * ph;
    const key = new Set(['mañana', 'fútbol', '9', 'noche', 'miércoles', 'cena', 'mamá', '8', 'media']);
    const lines = V ? [[0, 5], [5, 10], [10, 12], [12, 15], [15, 20]] : [[0, 5], [5, 10], [10, 15], [15, 20]];
    this.words = []; lines.forEach(([a, b], li) => {
      let x = 0; const sp = ph * 0.25, row = [];
      for (let i = a; i < b; i++) { const [s, t0] = PHRASE[i], o = new Text(s, { size: ph, align: 'left', track: -0.018, stag: 0.012, dur: 0.45, c0: 0xffffff, c1: key.has(s) ? 0xb9c6ff : 0xffffff }); O.add(o.mesh); this.all.push(o.mesh); row.push({ o, t0, x, key: key.has(s) }); x += w(s) + sp; }
      row.forEach((q) => this.words.push({ ...q, x: V ? q.x - (x - sp) / 2 : q.x, y: -(li - (lines.length - 1) / 2) * ph * 1.22 }));
    });

    const r = rng(12), say = ['¿a qué hora era?', 'llamar al dentista', 'comprar los regalos', '¿era el jueves?', 'responder el correo', 'pagar la luz', 'la clase de inglés', 'el cumpleaños de Ana', '¿dónde lo anoté?', 'renovar el seguro', 'pedir hora', 'el informe', 'entrenar', 'devolver los libros', '¿y el regalo?', 'la reunión del lunes', 'que no se me olvide', '¿ya lo mandé?', 'buscar a mi hermano', 'el presupuesto', '¿mañana o pasado?', 'comprar los pasajes', 'llamar al banco', 'estudiar para el examen'];
    this.th = []; for (let i = 0; i < 84; i++) {
      const tx = new Text(say[i % say.length], { size: 0.3 + 0.24 * r(), weight: 500, px: 128, world: false, c0: 0xdfe6ff, c1: 0x8f9fe0, stag: 0, dur: 0.6, rise: 0 });
      const a = i * 2.39996 + r() * 0.5, rad = 0.95 + 1.55 * r(); S.add(tx.mesh); this.all.push(tx.mesh);
      this.th.push({ tx, x: Math.cos(a) * rad * (V ? 0.62 : 1.65), y: Math.sin(a) * rad * (V ? 1.7 : 0.92), z: i === 0 ? -5.2 : -4.5 - i * 0.78 - r() * 1.2, r: (r() - 0.5) * 0.16 });
    }
    this.th[0].x = V ? 0 : -0.9; this.th[0].y = V ? 0.9 : 0.55;
  }

  /** Cámara: posición, mira, campo de visión; f = distancia de foco y ap = apertura. */
  view(p, l, fov = 24, { ap = 0, f = 0, roll = 0 } = {}) { this.C = { p, l, fov, ap, f, roll }; }
  glow(i, x, y, z, s, a, c, p = 2.2) { const m = this.glows[i]; m.visible = a > 0.001; m.position.set(x, y, z); m.scale.setScalar(s); m.userData.u.i.value = a; m.userData.u.p.value = p; if (c) m.userData.u.c.value.copy(c === ICE ? HALO : c === LAV ? HALV : c); m.quaternion.identity(); }
  /** Cuelga una tarjeta de un teléfono, en su sitio, y la despega l unidades. */
  lift(ph, c, l, o = {}) {
    if (c.group.parent !== ph.group) ph.group.add(c.group);
    const h = c.home, [dx, dy, dz] = o.to ?? [0, 0, 0.5];
    c.set(h.x + dx * l, h.y + dy * l, h.z + dz * l, { s: 1 + (o.s ?? 0.12) * l, op: l > 0.004 ? 1 : 0, sh: 0.55 * clamp(l * 3), edge: clamp(l * 2) * (o.edge ?? 0.55), sweep: o.sweep ?? -1, rx: (o.rx ?? 0) * l, ry: (o.ry ?? 0) * l, gain: 1 + 0.1 * l });
    c.sh.col.value.setRGB(0, 0, 0); c.u.tint.value.copy(o.tint ?? ICE);
    ph.u.hole.value.set(...c.holeRect); ph.u.holeA.value = clamp(l * 6) * (o.hole ?? 0.97);
  }
  free(c, ...a) { if (c.group.parent !== this.scene) this.scene.add(c.group); return c.set(...a); }

  look(t) {
    const flash = 0.8 * pulse(t, 10, 0.07) + 0.35 * pulse(t, 14, 0.08) + 0.25 * pulse(t, 28, 0.07) + 0.75 * pulse(t, 54, 0.1);
    const heavy = (t > 6 && t < 8) || (t > 13 && t < 14.6) || (t > 17 && t < 20) || (t > 52 && t < 54);
    return {
      samples: (t > 52.9 && t < 54) || (t > 19.6 && t < 20) ? 32 : heavy ? 20 : t < 6 || (t > 28 && t < 34) || (t > 37 && t < 48) ? 14 : 9, shutter: t < 8 ? 0.9 : 0.6,
      bloom: t < 8 ? 0.13 : t < 14 ? 0.15 : k(t, [50, 0.11], [50.02, 0.03], [50.48, 0.03], [50.5, 0.11]), streak: t > 50 && t < 50.5 ? 0 : 0.3, flash: Math.min(1, flash) * (t > 7.9 ? 1 : 0),
      fade: k(t, [0, 0], [0.8, 1], [62.9, 1], [63.7, 0, E.io2]) * (t >= 8 && t < 8.1 ? 0 : 1), vig: t > 50 && t < 50.5 ? 0.08 : 0.34, ca: 0.0004 + 0.004 * (pulse(t, 10, 0.2) * (t > 10) + pulse(t, 54, 0.2) * (t > 54)) + 0.003 * inv(7, 8, t) * (t < 8),
    };
  }

  draw(R, t, i, n, W, H) {
    for (const o of this.all) o.visible = false;
    for (const p of this.ph) { p.u.holeA.value = 0; p.u.glow.value.w = 0; p.u.on.value = 1; p.u.gain.value = 1; p.u.wipe.value = 9; p.metal.envMapIntensity = 1.15; }
    this.rib.u.sweep.value = -9; this.rib.u.amp.value = 0; this.rib.u.op.value = 1; this.rib.u.t.value = t; this.rib.u.gain.value = 1; this.dust.u.t.value = t; this.dust.u.h.value = H; this.dust.u.keep.value = 1; this.dust.u.size.value = 1; this.str.u.t.value = t;
    const b = this.bg.u; b.t.value = t; b.light.value = 0; b.focus.value = 0; b.blue.value = 0.8; b.iris.value = 0.7; b.c.value.set(0, 0);
    this.scene.environmentRotation.set(0, 0, 0); this.view([0, 0, 6], [0, 0, 0]);
    (t < 8 ? this.noise : t < 14 ? this.mark : t < 20 ? this.hoy : t < 28 ? this.voz : t < 34 ? this.propone : t < 40 ? this.costumbres : t < 44 ? this.avisos : t < 48 ? this.widgets : t < 52 ? this.montaje : this.cierre).call(this, t);

    // Submuestra: antialias, apertura del lente y obturador.
    const c = this.cam, { p, l, fov, ap, f, roll } = this.C, jx = (halton(i + 1, 2) - 0.5) * 2 / W, jy = (halton(i + 1, 3) - 0.5) * 2 / H;
    c.fov = this.V ? (2 * Math.atan(Math.tan((fov * Math.PI) / 360) * 1.0) * 180) / Math.PI : fov; c.updateProjectionMatrix();
    c.up.set(Math.sin(roll), Math.cos(roll), 0); c.position.set(...p); c.lookAt(...l); c.updateMatrixWorld();
    const e = c.projectionMatrix.elements;
    if (ap > 0) {
      const q = (i * 7) % n, rr = Math.sqrt((q + 0.5) / n) * ap, a = q * 2.39996, ox = rr * Math.cos(a), oy = rr * Math.sin(a), F = f || Math.hypot(p[0] - l[0], p[1] - l[1], p[2] - l[2]);
      c.position.addScaledVector(new THREE.Vector3().setFromMatrixColumn(c.matrixWorld, 0), ox).addScaledVector(new THREE.Vector3().setFromMatrixColumn(c.matrixWorld, 1), oy);
      e[8] += (-e[0] * ox) / F; e[9] += (-e[5] * oy) / F;
    }
    e[8] -= jx; e[9] -= jy; R.render(this.scene, c);
    this.ocam.updateProjectionMatrix(); this.ocam.projectionMatrix.elements[12] += jx; this.ocam.projectionMatrix.elements[13] += jy; R.render(this.over, this.ocam);
  }

  /* 0–8 · Ruido en la cabeza */
  noise(t) {
    const b = this.bg.u, suck = E.in3(inv(6.9, 8, t)), z = -(1.0 * t + 0.62 * Math.max(0, t - 1) ** 2.05 + 9 * suck);
    b.blue.value = 0.35 + 0.35 * inv(2, 7, t); b.iris.value = 0.15 + 0.5 * inv(4, 8, t); b.focus.value = 0.5 * suck;
    this.view([0, 0, z], [0, 0, z - 10], (this.V ? 62 : 40) + 26 * suck, { ap: 0.05, f: 6.5, roll: 0.02 * Math.sin(t * 0.7) + 0.5 * suck });
    for (const [i, o] of this.th.entries()) {
      const d = z - o.z; if (d < 0.25 || d > 30) continue;
      const ang = Math.hypot(o.x * (this.V ? 1.6 : 0.62), o.y) / d, mid = lerp(1, clamp((ang - 0.125) / 0.08), inv(1.3, 1.8, t) * (1 - inv(6.8, 7.2, t))), head = 1 - (this.V ? 0.62 : 0.5) * inv(1.3, 1.8, t) * (1 - inv(6.8, 7.3, t));
      const op = clamp((30 - d) / 14) * clamp((d - 0.25) / 1.6) * (i ? clamp((t - 0.9) / 1.2) : 1) * 0.85 * mid * head * clamp((ang - 0.05) / 0.08 + suck * 9), q = 1 - suck;
      o.tx.at(t, i ? -9 : 0.35, Infinity, { x: o.x * q, y: o.y * q, z: o.z, op, drift: 0 }); o.tx.mesh.rotation.z = o.r + suck * 2 * (i % 2 ? 1 : -1);
    }
    const D = this.dust; D.mesh.visible = true; D.mesh.position.set(0, 0, z - 6); D.mesh.rotation.set(0, 0, t * 0.05); D.mesh.scale.setScalar(lerp(3.2, 0.1, suck)); D.u.morph.value = 0; D.u.burst.value = 1; D.u.swirl.value = 3.5 * suck; D.u.op.value = 0.32 * inv(0.5, 3, t) + 0.5 * suck; D.u.size.value = 1.4;
    this.glow(0, 0, 0, z - 8, 3.4 * suck + 0.01, 1.2 * suck);
    this.ti.h1.at(t, 1.5, 3.4, {}); this.ti.h2.at(t, 3.75, 7.0, {});
  }

  /* 8–14 · Silencio, estallido y la marca orbital */
  mark(t) {
    const b = this.bg.u, V = this.V;
    if (t < 10) {
      const beat = pulse(t, 8.12, 0.22) + pulse(t, 9.0, 0.22) + 0.5 * (pulse(t, 8.29, 0.15) + pulse(t, 9.17, 0.15)), g = E.in3(inv(9.1, 10, t));
      b.blue.value = b.iris.value = 0.12 + 0.12 * beat; b.focus.value = 0.12 * beat + 0.9 * g;
      const s = 0.05 + 0.035 * beat + 0.2 * g + 0.004 * Math.sin(t * 90) * g; this.glow(0, 0, 0, 0, s * 5, 0.55 + 0.7 * beat + 1.6 * g, ICE, 5); this.glow(1, 0, 0, 0, s, 9 * inv(8.1, 8.2, t), new THREE.Color(1, 1, 1), 2);
      return;
    }
    const out = E.in5(inv(13.0, 14, t)), s = (V ? 0.62 : 0.8) * (1 + 13 * out), y = (V ? 0.18 : 0.26) * (1 - out);
    const ry = k(t, [10, -3.4], [12.5, -0.0, E.out3], [14, 0.35, E.in2]) + 0.05 * Math.sin(t), rx = k(t, [10, 0.9], [12.4, 0, E.out3], [14, -0.1]), rz = 1.2 * out;
    b.blue.value = 0.9; b.iris.value = 0.85; b.focus.value = 0.55 * (1 - out) + 1.2 * pulse(t, 10, 0.4);
    this.view([0, 0, 6], [0, 0, 0]);
    this.rib.pose(0, y, 0, rx, ry, rz, s); this.rib.u.op.value = E.io2(inv(10.75, 11.7, t)); this.rib.u.sweep.value = k(t, [11.9, -1.4], [13.0, 1.4, E.io2]);
    const D = this.dust; D.mesh.visible = t < 13.8; D.mesh.position.set(0, y, 0); D.mesh.rotation.set(rx, ry, rz, 'YXZ'); D.mesh.scale.setScalar(1); D.u.scaleB.value = s;
    D.u.burst.value = k(t, [10, 0.02], [10.7, 0.78, E.outX], [12, 0.62]); D.u.swirl.value = 2.4 * (t - 10); D.u.morph.value = E.io2(inv(10.3, 11.75, t)); D.u.op.value = k(t, [10, 0.9], [10.25, 0.42], [11.2, 0.42], [12.1, 0.05], [13.6, 0]); D.u.size.value = 1.25;
    this.glow(0, 0, y, -0.6, 2.4 * (1 + out), 0.16 * (1 - out) + 1.2 * pulse(t, 10, 0.25), ICE, 2);
    this.orb[0].set(E.io2(inv(11, 12, t)) * (1 - out) * 0.8, t * 0.45, 1.25, 0.25, 0, 0, y, 0, 0.82); this.orb[1].set(E.io2(inv(11.2, 12.2, t)) * (1 - out) * 0.7, -t * 0.35, -1.2, 0.45, 0, 0, y, 0, 0.78);
    this.ti.logo.at(t, 11.5, 13.05, { y: V ? -0.42 : -0.6 });
    if (t > 13.3) { const p = this.ph[0].show(this.T['d-hoy']); p.pose(0, 0, lerp(-26, -9, E.out2(inv(13.3, 14, t))), 0.1, -1.0 - 0.2 * inv(13.3, 14, t)); p.u.on.value = 0; p.metal.envMapIntensity = 2.4; this.scene.environmentRotation.y = 2.4; }
  }

  /* 14–20 · Hoy, de un vistazo */
  hoy(t) {
    const V = this.V, p = this.ph[0].show(this.T['d-hoy']), b = this.bg.u;
    if (t < 17) {
      const a = E.out5(inv(14, 16.4, t)), x = V ? 0 : lerp(0, -0.98, E.io3(inv(14.3, 15.9, t)));
      p.pose(x, V ? -0.32 : 0, lerp(-9, V ? -0.9 : 0.75, a), 0.1 - 0.06 * a, lerp(-1.2, 0.42, E.out3(inv(14, 16.8, t))) - 0.05 * inv(16, 17, t), 0.02);
      p.u.on.value = E.io2(inv(14.92, 15.15, t)) * (1 + 0.9 * pulse(t, 15.05, 0.18)); p.u.wipe.value = k(t, [14.92, 0.1], [15.6, 1.7, E.out3]); this.scene.environmentRotation.y = 2.4 - 1.5 * (t - 14);
      p.metal.envMapIntensity = lerp(1.9, 1.15, inv(15, 16, t)); b.blue.value = lerp(0.25, 0.9, inv(14.9, 15.6, t)); b.iris.value = lerp(0.2, 0.8, inv(14.9, 15.6, t));
      this.glow(0, x, 0, -0.6, 1.9, 0.10 * inv(14.9, 15.3, t) + 0.4 * pulse(t, 15, 0.25) * (t > 15), ICE, 1.6);
      this.orb[0].set(inv(15, 15.8, t), t * 0.5, 1.32, 0.18, 0, x, 0, 0, 0.72); this.orb[1].set(inv(15.2, 16, t) * 0.8, -t * 0.4, 1.12, -0.5, 0, x, 0, 0, 0.72);
      this.ti.dia.at(t, 15.3, 16.75, { x: V ? 0 : -0.06, y: V ? 0.74 : 0 });
      this.view([0, 0, 6], [0, 0, 0], V ? 28 : 24);
    } else {
      const u = t - 17, l1 = E.back(inv(17.1, 17.8, t)) * (1 - E.io3(inv(18.35, 18.8, t))), l2 = E.back(inv(18.5, 19.2, t)), out = E.in3(inv(19.55, 20, t));
      p.pose(V ? 0 : -0.42, 0, 0, -0.42, 0.36 + 0.05 * u, 0.1); this.scene.environmentRotation.y = 0.4 * u;
      const C = p.u.holeA; this.lift(p, this.c.prox, l1 * 0.5, { sweep: k(t, [17.3, -0.3], [18.2, 1.5]), s: 0.25 }); const h1 = C.value, r1 = p.u.hole.value.clone(); this.lift(p, this.c.imp, l2 * 0.5, { sweep: k(t, [18.7, -0.3], [19.6, 1.5]), s: 0.25 }); if (h1 > C.value) { C.value = h1; p.u.hole.value.copy(r1); }
      const y = V ? k(t, [17, 0.42], [20, 0.36, E.lin]) : k(t, [17, 0.42], [18.3, 0.36, E.lin], [19, 0.1], [20, 0.06, E.lin]);
      this.view([(V ? 0.05 : 0.3) - 0.1 * u, y - 0.45 + 0.9 * out, (V ? 3.4 : 2.75) - 0.1 * u - 1.5 * out], [V ? 0 : 0.17, y - 0.05 + 0.3 * out, 0], V ? 30 : 27, { ap: 0.03, roll: -0.02, f: V ? 3.1 : 2.55 });
      this.ti.lp.at(t, 17.15, 18.35, { x: V ? 0 : 0.36, y: V ? 0.74 : 0.0 }); this.ti.li.at(t, 18.55, 19.6, { x: V ? 0 : 0.36, y: V ? 0.74 : 0.0 });
      b.blue.value = 0.9;
    }
  }

  amp(t) { let a = 0.2; for (const [, w] of PHRASE) a += 0.62 * Math.exp(-(((t - w - 0.08) / 0.12) ** 2)); return Math.min(1.05, a) * (0.86 + 0.14 * Math.sin(t * 31)); }

  /* 20–28 · Voz */
  voz(t) {
    const V = this.V, p = this.ph[0], b = this.bg.u, T = this.T; b.iris.value = 0.95;
    if (t < 25) {
      const e = E.io5(inv(21.35, 22.15, t)), x = V ? 0 : -1.12, n = PHRASE.filter((w) => t >= w[1]).length, go = E.in3(inv(24.72, 25, t));
      const am = t < 21.9 ? 0.35 + 0.4 * Math.abs(Math.sin(t * 3.4)) * E.out3(inv(20, 20.7, t)) : this.amp(t), S = this.str;
      S.mesh.visible = true; S.mesh.position.set(V ? 0 : 0.45 * e, (V ? -0.1 : -0.28) - (V ? -0.42 : 0.42) * e, V ? -1.6 : -0.4); S.u.amp.value = am * (V ? 0.5 : 0.72) * (1 - 0.1 * e) * (1 - go); S.u.L.value = 2.7; S.u.op.value = 0.75 * E.out2(inv(20, 20.5, t)) * (1 - go); S.u.pinch.value = 0;
      if (t > 21.3) {
        p.show(T.voz(n)).pose(x, lerp(-2.6, V ? -0.62 : 0, e), V ? -0.5 : 0.45, 0.02, lerp(1.1, 0.34, e) + 0.03 * (t - 22), 0, 1);
        p.u.glow.value.set(0.5, 1 - 1840 / 2868, 0.22, 0.16 * am * e);
        const m = this.rib; if (m.group.parent !== this.scene) this.scene.add(m.group);
      }
      this.ti.voz.at(t, 20.1, 21.2, { y: V ? 0.5 : 0.36 });
      for (const w of this.words) w.o.at(t, w.t0, w.key ? 24.98 : 24.66, { x: (V ? 0 : -0.26) + w.x, y: (V ? 0.64 : 0.34) + w.y, drift: 0 }), (w.o.u.gain.value = w.key ? 1 + 0.55 * E.io2(inv(24.55, 24.75, t)) : 1);
      this.view([0.12 * Math.sin(t * 0.6), 0, 6 - 0.12 * (t - 20) - 0.8 * go], [0, 0, 0], V ? 28 : 24);
    } else {
      const u = t - 25, e = E.out5(inv(25, 26.1, t)), x = V ? 0 : 0.78, sl = E.io3(inv(26.42, 26.85, t)), out = E.in3(inv(27.55, 28, t));
      p.show(T['d-chat'], T['d-agenda22'], sl, 1).pose(lerp(V ? 0 : -1.12, x, e) + 0.0, V ? -0.36 : lerp(0.0, -0.06, e), lerp(0.6, V ? -0.2 : 0.95, e) + 2.6 * out, 0.03, lerp(0.34, -0.38, e) - 0.05 * u - 0.7 * out, 0, 1);
      if (t < 26.5) this.lift(p, this.c.rec, E.back(inv(25.45, 25.95, t)) * (1 - E.io3(inv(26.15, 26.42, t))) * 0.6, { sweep: k(t, [25.6, -0.3], [26.3, 1.5]), to: V ? [-0.1, 0, 0.6] : [-0.3, 0, 0.6], s: V ? 0.35 : 0.85 });
      else { this.c.fut.u.tint.value.copy(GREEN); this.lift(p, this.c.fut, E.back(inv(26.8, 27.3, t)) * 0.62, { sweep: k(t, [26.95, -0.3], [27.7, 1.5]), tint: GREEN, edge: 1.0, to: V ? [0.02, 0.1, 0.6] : [-0.36, 0.1, 0.6], s: V ? 0.3 : 0.9 }); }
      this.scene.environmentRotation.y = 0.35 * u; this.glow(0, x, V ? -0.3 : 0, -0.8, 2, 0.09, LAV, 1.5);
      const D = this.dust; if (t < 26.2) { D.mesh.visible = true; D.mesh.position.set(0, 0, 0); D.mesh.rotation.set(0, 0, 0); D.mesh.scale.setScalar(0.9); D.u.morph.value = 0; D.u.burst.value = lerp(1.1, 0.25, E.io3(inv(25, 26, t))); D.u.swirl.value = 3 * u; D.u.op.value = 0.5 * (1 - inv(25.4, 26.2, t)); }
      this.ti.ag.at(t, 25.35, 27.5, { x: V ? 0 : -1.6, y: V ? 0.76 : 0 });
      this.view([0, 0, 6 - 0.1 * u], [0, 0, 0], V ? 28 : 24);
    }
  }

  /* 28–34 · Focus propone, tú decides */
  propone(t) {
    const V = this.V, u = t - 28, p = this.ph[0], T = this.T, e = E.out5(inv(28, 29.4, t)), out = E.in3(inv(33.5, 34, t)), x = V ? 0 : 0.86;
    const up = E.spring(inv(28.45, 29.6, t)), dn = E.io3(inv(31.0, 31.45, t)), tap = pulse(t, 30.5, 0.16) * (t > 30.4);
    const sl = E.io2(inv(31.25, 31.6, t)), ok = E.back(inv(31.6, 32.2, t));
    p.show(T['d-propuesta'], T['d-ok'], sl).pose(x + 0.05 * u, V ? -0.38 : -0.3, lerp(-3, V ? -0.2 : 1.05, e) + 2.2 * out, 0.02 + 0.02 * Math.sin(t), lerp(1.4, -0.46, e) + 0.045 * u + 0.8 * out, 0.0, 1);
    const l = up * (1 - dn) * 0.85; this.lift(p, this.c.prop, l, { to: V ? [0, 0.1, 0.8] : [-0.36, 0.0, 0.7], s: V ? 0.3 : 0.62, sweep: k(t, [28.8, -0.3], [30, 1.6], [30.45, -0.3], [31.1, 1.6]), tint: LAV, edge: 0.8 });
    this.c.prop.u.press.value.set(0.36, 0.216, k(t, [30.45, 0.02], [31, 0.9, E.out3]), 0.7 * (t > 30.45 ? 1 - inv(30.45, 30.95, t) : 0)); this.c.prop.group.scale.multiplyScalar(1 - 0.035 * tap);
    if (t > 31.45) this.lift(p, this.c.ok, ok * 0.8, { to: V ? [0, 0.1, 0.7] : [-0.36, 0.05, 0.7], s: V ? 0.32 : 0.66, sweep: k(t, [31.8, -0.3], [32.9, 1.6]), tint: GREEN, edge: 1 });
    this.scene.environmentRotation.y = -0.3 * u + 0.8; this.glow(0, x, 0, -0.8, 2.1, 0.10 + 0.25 * tap, LAV, 1.5);
    this.orb[0].set(0.8 * inv(28.5, 29.5, t) * (1 - out), t * 0.42, 1.3, 0.2, 0, x, -0.2, 0.5, 0.75); this.orb[2].set(0.6 * inv(28.8, 29.8, t) * (1 - out), -t * 0.3, 1.1, -0.45, 0, x, -0.2, 0.5, 0.62);
    this.ti.esp.at(t, 28.4, 30.3, { x: V ? 0 : -1.62, y: V ? 0.76 : 0.1 }); this.ti.tu.at(t, 30.6, 33.35, { x: V ? 0 : -1.62, y: V ? 0.76 : 0.1 });
    this.view([0, 0.02 * u, 6 - 0.09 * u], [0, 0, 0], V ? 28 : 24, { ap: 0.016, f: V ? 5.2 : 4.4 });
  }

  /* 34–40 · Costumbres */
  costumbres(t) {
    const V = this.V, u = t - 34, b = this.bg.u; b.blue.value = 0.7; b.iris.value = 0.9;
    const mv = E.io3(inv(36.75, 37.6, t)), out = E.in3(inv(39.5, 40, t)), P = 0.405, on = [35, 35.5, 36, 36.5];
    const G = (this.grid ??= (() => { const g = new THREE.Group(); this.scene.add(g); this.all.push(g); return g; })()); G.visible = true;
    G.position.set(V ? 0.42 : lerp(-0.68, -0.56, mv), V ? lerp(-0.25, 0.15, mv) : lerp(-0.02, 0.06, mv), V ? -1.6 : 0.1); G.rotation.set(-0.5 + 0.03 * u, 0.40 - 0.03 * u, 0.07, 'YXZ'); G.scale.setScalar(0.8);
    for (const d of this.days) {
      const e = E.out5(inv(34 + 0.035 * (d.c + d.r * 1.6), 35.1 + 0.035 * (d.c + d.r * 1.6), t)), x = (d.c - 3) * P, y = (1.5 - d.r) * P, h = !d.c ? E.spring(inv(on[d.r], on[d.r] + 0.7, t)) : 0;
      const dim = d.c ? lerp(1, 0.42, inv(36.4, 37.2, t)) : 1, z = lerp(-1.6, 0, e) + 0.045 * Math.sin(t * 1.3 + d.c * 0.7 + d.r) + 0.26 * h;
      if (d.a.group.parent !== G) { G.add(d.a.group); if (d.b) G.add(d.b.group); }
      d.a.set(x, y, z, { op: e * dim, edge: 0.10, s: 1 + 0.05 * h, sh: 0.3 }); d.a.u.tint.value.copy(ICE);
      if (d.b) { d.b.set(x, y, z + 0.002, { op: e * clamp(h * 2), s: 1 + 0.05 * h, edge: (d.r < 3 ? 0.7 : 0.9 + 0.7 * Math.sin(t * 6)) * clamp(h), sweep: k(t, [on[d.r], -0.3], [on[d.r] + 0.8, 1.6]), gain: 1 + 0.9 * pulse(t, on[d.r], 0.2) }); d.b.u.tint.value.copy(d.r < 3 ? GREEN : LAV); }
    }
    const c = E.spring(inv(37, 38.1, t)); // la propuesta sale del lunes que falta
    this.free(this.c.hab, V ? lerp(-0.8, 0, c) : lerp(-1.7, 0.86, c), V ? lerp(-0.4, -0.72, c) : lerp(-0.5, -0.42, c), lerp(0, 0.9, c) + 1.6 * out, { op: clamp(c * 3), s: lerp(0.25, V ? 1.45 : 1.6, c), ry: lerp(0.4, -0.2, c) + 0.02 * u, rx: 0.02, sh: 0.6, edge: 0.75, sweep: k(t, [37.5, -0.3], [38.7, 1.6]) }); this.c.hab.u.tint.value.copy(LAV); this.c.hab.sh.col.value.setRGB(0, 0, 0);
    this.ti.cos.at(t, 34.35, 36.45, { x: V ? 0 : 0.5, y: V ? 0.76 : 0.06 }); this.ti.iph.at(t, 37.35, 39.4, { x: V ? 0 : 0.24, y: V ? 0.76 : 0.5 });
    this.view([0.0, 0, 6 - 0.12 * u], [0, 0, 0], V ? 28 : 24, { ap: 0.03, f: lerp(5.9, 4.8, mv) });
  }

  /* 40–44 · Avisos con palabras */
  avisos(t) {
    const V = this.V, u = t - 40, p = this.ph[0], e = E.out5(inv(40, 41.2, t)), out = E.in3(inv(43.55, 44, t)), x = V ? 0 : -0.92, l = E.spring(inv(41, 42.1, t));
    p.show(this.T.lock).pose(x, (V ? -0.1 : 0.1) - 0.3 * out, lerp(-3, V ? -0.6 : 0.6, e) - 5 * out, 0.02, lerp(-1.3, 0.42, e) - 0.04 * u, 0, 1); p.u.gain.value = 1.05; p.u.on.value = E.io2(inv(40.05, 40.5, t));
    this.lift(p, this.c.aviso, l, { to: V ? [-0.16, 0.12, 0.75] : [0.72, 0.02, 0.6], s: V ? 0.42 : 0.85, hole: 0, sweep: k(t, [41.3, -0.3], [42.4, 1.6]), edge: 0.8 }); this.c.aviso.u.op.value = clamp(l * 2.5); this.c.aviso.u.gain.value = 1 + 0.6 * pulse(t, 41, 0.18) * (t > 41);
    this.scene.environmentRotation.y = 0.4 * u + 0.4; this.glow(0, x, 0, -0.8, 2.1, 0.09 + 0.3 * pulse(t, 41, 0.3) * (t > 41), ICE, 1.5);
    this.ti.ami.at(t, 41.25, 43.45, { x: V ? 0 : 0.0, y: V ? 0.76 : 0.42 });
    this.view([0, 0, 6 - 0.1 * u], [0, 0, 0], V ? 28 : 24, { ap: 0.022, f: 5.0 });
  }

  /* 44–48 · Widgets */
  widgets(t) {
    const V = this.V, u = t - 44, out = E.in3(inv(47.4, 48, t)), c = this.c;
    const L = V ? [[c.w1, -0.36, 0.92, 0.0, 1.62], [c.w2, 0.37, 0.88, 0.0, 1.62], [c.w4, 0.02, -0.46, 0.0, 1.62], [c.w3, -0.02, -1.08, 0.0, 1.62]]
      : [[c.w1, -1.48, 0.62, 0.1, 1.85], [c.w2, 1.5, 0.6, 0.15, 1.85], [c.w3, -1.08, -0.74, 0.3, 1.6], [c.w4, 1.1, -0.75, 0.1, 1.6]];
    L.forEach(([w, x, y, z, s], i) => {
      const e = E.spring(inv(44.2 + i * 0.25, 45.4 + i * 0.25, t)), f = 0.03 * Math.sin(t * 0.9 + i * 2), sg = Math.sign(x) || 1;
      this.free(w, x * (1 + 0.5 * out) * lerp(0.2, 1, e), y * lerp(0.2, 1, e) + f, lerp(-5, z, e) + 5 * out * (i % 2 ? 1 : 0.7), { op: clamp(e * 2) * (1 - inv(47.7, 48, t)), s, ry: -sg * (V ? 0.12 : 0.3) + 0.06 * Math.sin(t * 0.7 + i), rx: 0.08 * Math.sign(y) + 0.03 * Math.sin(t + i), sh: 0.4, edge: 0.7, sweep: k(t, [44.6 + i * 0.25, -0.3], [46.4 + i * 0.25, 1.6]) }); w.u.tint.value.copy(i % 2 ? LAV : ICE); w.sh.col.value.setRGB(0, 0, 0);
    });
    this.orb[0].set(0.9 * inv(44.3, 45, t) * (1 - out), t * 0.4, 1.18, 0.15, 0, 0, 0, -0.5, 1.05); this.orb[1].set(0.8 * inv(44.5, 45.2, t) * (1 - out), -t * 0.33, 1.3, -0.35, 0, 0, 0, -0.5, 1.15); this.orb[2].set(0.6 * inv(44.6, 45.4, t) * (1 - out), t * 0.25, 1.0, 0.6, 0, 0, 0, -0.5, 1.1);
    this.ti.wid.at(t, 44.45, 47.35, { y: V ? 0.14 : 0.02 }); this.glow(0, 0, 0, -1, 2.2, 0.08, LAV, 1.5);
    this.view([0.16 * Math.sin(u * 0.5), 0, 6 - 0.12 * u], [0, 0, 0], V ? 28 : 24, { ap: 0.02 });
  }

  /* 48–52 · Montaje al pulso */
  montaje(t) {
    const V = this.V, T = this.T, q = Math.min(6, Math.floor((t - 48) / 0.5)), u = t - 48 - q * 0.5, b = this.bg.u;
    if (q < 6) {
      const s = ['d-hoy', 'd-pend', 'd-agenda', 'd-mes', 'l-hoy', 'd-hoy'][q], sg = q % 2 ? 1 : -1, e = E.outX(clamp(u / 0.45)), p = this.ph[0].show(T[s]);
      p.pose(V ? 0 : sg * lerp(1.7, 1.12, e), V ? -0.22 : 0, lerp(1.4, V ? 0 : 0.7, e), 0.06 * sg * (1 - e), -sg * (lerp(1.25, 0.34, e) - 0.12 * u), sg * 0.02, 1); this.scene.environmentRotation.y = q * 1.1 + u * 1.5; p.u.on.value = 1 + 0.35 * pulse(u, 0, 0.09);
      if (q === 4) { b.light.value = 1; p.u.on.value = 1; }
      const w = this.bigw[q], fit = Math.min(V ? 0.3 : 0.86, (V ? 1.2 : 2.4) / w.width); w.at(t, 48 + q * 0.5 - 0.06, Infinity, { x: V ? 0 : -sg * lerp(0.45, 0.68, e), y: V ? 1.02 : 0, z: 0, s: fit * lerp(1.12, 1, e), drift: 0 }); w.u.gain.value = q === 4 ? 1 : 0.95;
      if (q !== 4) this.glow(0, 0, 0, -1.6, 2.6, 0.12 + 0.3 * pulse(u, 0, 0.1), q % 2 ? LAV : ICE, 1.5);
    } else this.fan(t);
    this.view([0, 0, 6], [0, 0, 0], V ? 28 : 24);
  }
  fan(t) {
    const V = this.V, T = this.T, e = E.out5(inv(51, 52, t)), g = E.in3(inv(52.7, 54, t)), sp = 5 * g; this.ti.todo.at(t, 51.3, 53.0, { y: V ? 0.74 : -0.76 });
    ['d-hoy', 'd-pend', 'd-agenda22', 'd-propuesta', 'd-mes'].forEach((s, i) => {
      const j = i - 2, a = Math.abs(j), rad = 1 - E.in3(inv(52.9, 53.9, t)), an = j * 0.0 + sp * (0.8 + 0.1 * i), x = j * (V ? 0.46 : 0.98) * e * rad, y = (V ? -0.12 : 0.2) - 0.03 * a * a * e;
      const cx = x * Math.cos(an) , cz = -a * (V ? 0.55 : 0.42) * e * rad + x * Math.sin(an);
      this.ph[i].show(T[s]).pose(cx, y * rad, cz - 0.6, 0.03, -j * 0.24 * e + an * 1.1, 0, (V ? 0.8 : 0.84) * lerp(1, 0.02, E.in3(inv(53.1, 54, t))));
    });
    this.scene.environmentRotation.y = 1.2 * (t - 51); this.glow(0, 0, 0, -1.6, 3, 0.1, ICE, 1.5);
  }

  /* 52–64 · Cierre */
  cierre(t) {
    const V = this.V, b = this.bg.u, D = this.dust;
    if (t < 54) {
      const g = E.in3(inv(52.7, 54, t)); this.fan(t); b.focus.value = 1.3 * g;
      D.mesh.visible = true; D.mesh.position.set(0, 0, 0); D.mesh.rotation.set(0, 0, 0); D.mesh.scale.setScalar(1); D.u.morph.value = 0; D.u.burst.value = lerp(1.3, 0.02, g); D.u.swirl.value = 6 * g; D.u.op.value = 0.9 * inv(52.6, 53.4, t); this.glow(1, 0, 0, 0.5, 0.1 + 1.0 * g, 3.5 * g, ICE, 3);
      this.view([0, 0, 6 - 0.5 * g], [0, 0, 0], V ? 28 : 24); return;
    }
    const s = V ? 0.36 : 0.40, y0 = V ? 0.7 : 0.66, y = lerp(0, y0, E.io5(inv(54.35, 55.3, t))), sc = lerp(V ? 0.75 : 0.95, s, E.io5(inv(54.35, 55.3, t))), ic = E.io2(inv(54.95, 55.45, t));
    b.focus.value = 0.35 + 1.1 * pulse(t, 54, 0.45); b.blue.value = 0.85; b.iris.value = 0.85;
    this.rib.pose(0, y, 0.1, k(t, [54, 0.7], [55.1, 0, E.out3]), k(t, [54, -2.3], [55.15, 0, E.out3]), 0, sc); this.rib.u.sweep.value = k(t, [54.3, -1.4], [55.2, 1.4]); this.rib.u.op.value = 1 - E.io2(inv(55.3, 55.7, t)); if (t > 55.72) this.rib.group.visible = false;
    this.free(this.icon, 0, y - 0.03 * sc, 0, { s: sc, op: ic, sh: 0, edge: 0.35 * ic, sweep: k(t, [56, -0.4], [57.6, 1.6], [59.4, -0.4], [61, 1.6]) }); this.icon.u.tint.value.copy(ICE); this.icon.sh.op.value = 0.35 * ic; this.icon.sh.col.value.setRGB(0.05, 0.08, 0.4); this.icon.sh.soft.value = 0.14;
    D.mesh.visible = true; D.mesh.position.set(0, y, 0); D.mesh.rotation.set(0, 0, 0); D.mesh.scale.setScalar(1); D.u.scaleB.value = sc; D.u.morph.value = 0; D.u.burst.value = k(t, [54, 0.05], [55.2, 1.15, E.outX], [64, 1.5, E.lin]); D.u.swirl.value = 0.6 * (t - 54); D.u.op.value = k(t, [54, 0.7], [54.3, 0.35], [55.6, 0.16], [64, 0.1]); D.u.keep.value = 0.5;
    this.glow(0, 0, y, -0.6, 1.8, 0.14 + 1.2 * pulse(t, 54, 0.25), ICE, 2); this.orb[0].set(0.75 * E.io2(inv(55, 56, t)), t * 0.32, 1.3, 0.16, 0, 0, y, 0, V ? 0.42 : 0.58); this.orb[1].set(0.6 * E.io2(inv(55.2, 56.2, t)), -t * 0.26, 1.22, -0.4, 0, 0, y, 0, V ? 0.42 : 0.58);
    this.ti.logo.at(t, 54.9, Infinity, { y: V ? 0.05 : 0.02, drift: 0 });
    const ty = V ? -0.14 : -0.3; this.ti.menos.at(t, 55.6, 57.35, { y: ty }); this.ti.mas.at(t, 57.5, 58.85, { y: ty });
    const c = E.spring(inv(59.5, 60.5, t)); this.cta.set(0, V ? -0.17 : -0.38, 0, { s: lerp(0.8, 1, c), op: clamp(c * 2), sh: 0.5, edge: 0.5, sweep: k(t, [60.1, -0.3], [61.5, 1.6]) }); this.cta.sh.col.value.setRGB(0.06, 0.08, 0.42);
    this.ti.pie.at(t, 60.0, Infinity, { y: V ? -0.33 : -0.63, drift: 0 });
    this.view([0, 0, 6], [0, 0, 0], V ? 28 : 24);
  }
}
