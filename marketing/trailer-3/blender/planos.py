"""Guion: cada plano es una clase con su decorado, su cámara y su movimiento. 120 pulsos por minuto: 12 cuadros por pulso."""
from piezas import *

SHOTS = {}
def plano(name, t0, t1, **kw):
    def d(c): c.name, c.t0, c.t1 = name, t0, t1; [setattr(c, k, v) for k, v in kw.items()]; SHOTS[name] = c; return c
    return d
def flick(t, times, w=.09):
    """Relámpago: golpe, apagón corto y rebote."""
    v = 0.0
    for q, a in times:
        x = t - q
        if x >= -.02: v += a * (pulse(x + .001, w) + .75 * pulse(x - .125, w * .9) + .35 * pulse(x - .29, w * 1.6))
    return v
class Base:
    def __init__(s, sc, ar): s.sc, s.ar, s.mv, s.sw = sc, ar, Mover(), []; s.v = ar < 1; s.build(); s.seco(); s.cam = Cam(sc, s.lente, s.mv)
    arbol = False                                                       # el árbol de luces de Cycles solo mejora la tormenta; en lo demás duplica el tiempo y no se nota
    VZ, VY = 1.0, 0.0                                                   # solo vertical: acercamiento y cuánto baja el motivo (fracción del alto); número o función de t
    def lente(s, t):
        q = s.camera(t)
        if not s.v: return q
        z, y = (x(t) if callable(x) else x for x in (s.VZ, s.VY)); return {**q, 'lens': q.get('lens', 50) * z, 'f': q.get('f', 0) * z, 'shake': q.get('shake', 0) / z ** .6, 'sy': y / s.ar}
    def seco(s):
        if s.v and isinstance(getattr(s, 'p', None), Pool): unlink(s.p.ob, [o for o in s.sc.collection.all_objects if o.type == 'LIGHT' and o.data.type == 'AREA' and o.visible_glossy])
    def z(s, h, v): return v if s.v else h
    def update(s, f, t):
        s.mv.apply(f, t); s.cam.apply(t)
        for w, fn in s.sw: w.apply(f, t, fn)
        s.tick(t)
    def tick(s, t): pass
def light_set(o, e): o.data.energy = e

# ═════════ ACTO 1 · RUIDO ═════════
class Papeles(Base):
    """Notas en el vacío: caen, giran, se congelan y se comprimen en un punto."""
    arbol = True
    N, seed, density, R = 700, 3, .055, (1.4, 11.0)
    FL = [(7.5, 1), (8.5, 1.3), (9.25, 1.5)]
    def build(s):
        s.m, s.h = paper('papel', s.density, (.010, .017, .040)); s.n = Notes(s.N, s.m, s.seed); r = s.n.rng; N = s.N
        s.r0 = s.R[0] + (s.R[1] - s.R[0]) * r.rand(N) ** .8; s.th = r.uniform(0, TAU, N); s.h0 = r.uniform(-9, 9, N); s.w = 2.3 / (s.r0 + .8) ** .72 * r.uniform(.8, 1.25, N); s.vz = r.uniform(.15, .9, N); s.sw.append((s.n, s.state))
        s.wd = world((.004, .007, .018), 1.0)[1]; s.key = area((3.5, 3, 13), (0, 0, 0), 7, 7, (.74, .85, 1), 3000, .4); s.rim = area((-9, 8, 2), (0, 0, 0), 5, 12, (.30, .48, 1), 2200, .4); s.rim2 = area((9, 7, -3), (0, 0, 0), 5, 10, (.50, .34, 1), 1300, .4)
        s.extra()
    def extra(s): pass
    def tau(s, t): return t
    def state(s, t):
        q = s.tau(t); a = s.th + s.w * q; z = (s.h0 + s.vz * q + 9) % 18 - 9; r = s.r0 * (1 + .10 * np.sin(s.n.ph + q * 1.3)); P = np.stack([np.cos(a) * r, np.sin(a) * r, z], 1)
        return dict(P=P, R=qrot(s.n.ax, s.n.a0 + s.n.sp * q), V=s.n.curl(q), S=np.float32(1))
    def tick(s, t):
        k = flick(t, s.FL); light_set(s.key, 3000 * (1 + 5 * k)); light_set(s.rim, 2200 * (1 + 3 * k)); s.h.default_value = (.010 + .05 * k, .017 + .07 * k, .040 + .11 * k, 1)

@plano('P01', 0.0, 2.5)
class Nota(Base):
    """Una sola nota cae frente al lente."""
    arbol = True
    VZ = 1.15
    def build(s):
        m, _ = paper(); s.n = Notes(5, m, 5, n=22); s.n.c1[:] = (.55, .7, -.5, .8, .5); s.sw.append((s.n, s.state)); L = s.n.me.uv_layers[0].data; u = np.empty(len(L) * 2, np.float32); L.foreach_get('uv', u); u = u.reshape(5, -1, 2); c = np.floor(u.mean(1) * 4); u += (np.array([[0, 3], [2, 3], [1, 0], [3, 3], [1, 3]])[:, None] - c[:, None]) / 4; L.foreach_set('uv', u.ravel())
        world((.002, .003, .008)); s.k = area((-1.5, -1.05, 1.5), (0, 0, 0), .5, .5, (.90, .94, 1), 21, .4); area((.5, 1.7, 1.9), (0, 0, 0), 1.0, .5, (.80, .90, 1), 80, .4); area((-1.9, 1.4, -.2), (0, 0, 0), .4, 2.6, (.25, .42, 1), 55, .4); area((1.9, 1.2, -.5), (0, 0, 0), .4, 2.2, (.55, .34, 1), 34, .4)
    def state(s, t):
        q = t; P = np.array([(-.10 + .16 * math.sin(q * 1.5), .05 * math.sin(q), 1.42 - 1.02 * q + .16 * q * q), (1.5 - .2 * q, 1.7, 2.7 - 1.15 * q), (-1.5 + .1 * q, 2.6, 3.4 - 1.2 * q), (.5 - .1 * q, 4.2, 4.0 - 1.4 * q), (-.62 - .16 * (q - 2), -1.35, 4.9 - 2.05 * q)])
        ex = [(PI / 2 - .42 + .34 * math.sin(q * 1.35), .16 * math.sin(q * 1.9 + .6), -.40 + .34 * q), (1.1 + q, .4, q * .7), (.8 - q * .7, .3, 1 + q), (1.9, q, .5), (1.2 + .8 * q, .7, .3 + q)]
        from mathutils import Euler
        return dict(P=P, R=np.array([Euler(e, 'XYZ').to_matrix() for e in ex]), V=s.n.curl(q, .8), S=np.float32(1))
    def camera(s, t): return dict(loc=(.18 - .05 * t, s.z(-2.35, -2.9), .10 - .03 * t), at=(-.03, 0, .02 - .02 * t), lens=s.z(50, 62), f=1.7, focus=s.z(2.33, 2.88), shake=.004)
    def tick(s, t): light_set(s.k, 21 * ss(0, .9, t))

@plano('P02', 2.5, 4.5)
class Lluvia(Papeles):
    """Se suman más: caemos con ellas."""
    N, seed, density, R = 420, 8, .075, (.9, 9.0); FL = [(3.5, .5)]
    def extra(s): s.n.sp *= .55
    def state(s, t):
        q = t - 2.5; d = super().state(6 + q * .55); P = d['P'].copy(); P[:, 2] = (s.h0 - s.vz * 2.2 * q - 2.6 * q * q * .5 + 9) % 18 - 9; d['P'] = P; return d
    def camera(s, t): q = t - 2.5; return dict(loc=(.5 - .5 * q, -5.2 + .5 * q, 1.7 - 1.0 * q), at=(.1, 0, .5 - .9 * q), roll=-.10 + .12 * q, lens=s.z(30, 30), f=.9, focus=3.9 - .5 * q, shake=.006)

@plano('P04', 7.5, 10.0)
class Vortice(Papeles):
    """Dentro del remolino: tres golpes de cámara."""
    N, density = 900, .05
    def tau(s, t): return 4 + (t - 7.5) * 1.5 + .35 * max(0, t - 7.5) ** 2
    def extra(s):
        m, _ = paper('heroe'); s.hero = Notes(1, m, 5, n=22, name='heroe'); L = s.hero.me.uv_layers[0].data; u = np.empty(len(L) * 2, np.float32); L.foreach_get('uv', u); u = u.reshape(-1, 2); u += (np.array([1, 0]) - np.floor(u.mean(0) * 4)) / 4; L.foreach_set('uv', u.ravel()); s.sw.append((s.hero, s.hs))
    def hs(s, t):
        from mathutils import Euler
        k = clamp((t - 8.5) / .75); e = Euler((PI / 2 + .5 - .55 * k, .25 - .3 * k, 1.7 * (1 - k) ** 1.6 - .06), 'XYZ').to_matrix(); return dict(P=np.array([(.9 * (1 - k) ** 1.3, 3.6 - 4.25 * k ** .8, .5 * (1 - k))]), R=np.array([e]), V=s.hero.curl(t, 1.4), S=np.float32(1 if 8.4 < t < 9.3 else 0))
    def camera(s, t):
        if t < 8.5: q = t - 7.5; a = -1.9 - 1.15 * q; return dict(loc=(3.4 * math.cos(a), 3.4 * math.sin(a), -2.5 + 2.2 * q), at=(3.0 * math.cos(a - 1.25), 3.0 * math.sin(a - 1.25), -1.2 + 2.9 * q), roll=.35 - .5 * q, lens=s.z(20, 20), f=1.4, focus=3.2, shake=.012)
        if t < 9.25: return dict(loc=(0, -1.9, 0), at=(0, 1, .02), lens=s.z(40, 46), f=1.0, focus=max(.5, 1.9 + 3.6 - 4.25 * clamp((t - 8.5) / .75) ** .8), shake=.010)
        q = t - 9.25; return dict(loc=(.35, -.2, -6.4 + 5.2 * q * q / .75), at=(0, .05, 20), roll=1.9 * q + 1.1 * q * q, lens=s.z(19, 17), shake=.012)

@plano('P05', 10.0, 14.5)
class Congelado(Papeles):
    """Todo se detiene. Después, el papel se comprime en un punto de luz."""
    VZ = 1.85
    N, density, seed = 900, .060, 3; FL = [(10.0, .9)]
    def extra(s):
        s.n.c1 *= 1; m, b, t = pbr('letra', (.10, .13, .24), .0, .28, Emission_Color=(.86, .91, 1), Emission_Strength=.95, Coat_Weight=.6)
        nz = nd(t, 'SeparateXYZ', {0: nd(t, 'VectorTransform', {0: nd(t, 'NewGeometry').outputs['Normal']}, vector_type='NORMAL', convert_from='WORLD', convert_to='OBJECT')}).outputs[2]; t.links.new(nd(t, 'Mix', {0: nd(t, 'MapRange', {0: nz, 1: .82, 2: .98}).outputs[0], 6: (.012, .018, .045, 1), 7: (.86, .91, 1, 1)}, data_type='RGBA').outputs[2], b.inputs['Emission Color'])      # solo el frente brilla; los costados quedan en sombra
        s.tx = text(('Tu cabeza\nno es una\nagenda.' if s.v else 'Tu cabeza\nno es una agenda.'), s.z(.80, .62), m, depth=.03, bevel=.006, leading=.98); s.tx.matrix_world = STAND; s.tm = b
        near = np.hypot(np.cos(s.th + s.w * 9) * s.r0, np.sin(s.th + s.w * 9) * s.r0); s.core = turned('nucleo', [(.001, -1), (.6, -.8), (1, 0), (.6, .8)], emit('nucleo', (.75, .85, 1), 60)[0], K=24); s.pl = link(bpy.data.objects.new('pl', bpy.data.lights.new('pl', 'POINT'))); s.pl.data.color = (.6, .72, 1); s.pl.data.shadow_soft_size = .2
    def tau(s, t): return 9.0 + .05 * (t - 10.0)
    def state(s, t):
        d = super().state(t); P = d['P'].copy(); c = np.abs(P[:, 1]) + .3 * np.abs(P[:, 0]); blk = (P[:, 1] < .9) & (P[:, 1] > -5.6) & (np.abs(P[:, 0]) < s.z(3.6, 1.9)) & (np.abs(P[:, 2]) < s.z(1.0, 1.5)); P[blk, 2] += np.where(P[blk, 2] >= 0, 1.35, -1.35) * s.z(1, 1.3)
        k = np.clip((t - 13.25 - .30 * (np.linalg.norm(P, axis=1) / 12)) / .82, 0, 1) ** 2.6; a = 2.6 * k; c, z = np.cos(a), np.sin(a); Q = np.stack([P[:, 0] * c - P[:, 1] * z, P[:, 0] * z + P[:, 1] * c, P[:, 2]], 1) * (1 - k)[:, None]
        d['P'] = Q; d['S'] = (1 - .93 * k).astype(np.float32); return d
    def camera(s, t):
        q = t - 10; a = -PI / 2 - .30 + .125 * q; r = s.z(6.9, 6.9) - .22 * q; e = ei(13.35, 14.4, t, 2); return dict(loc=(r * math.cos(a), r * math.sin(a), .42 - .10 * q), at=(0, 0, 0), roll=-.05 + .02 * q, lens=s.z(36, 40) * (1 - .10 * e), f=1.1, focus=r, shake=.0012 + .012 * e)
    def tick(s, t):
        super().tick(t); k = ss(13.35, 13.75, t); s.tx.scale = (1 - k * .96,) * 3; s.tx.hide_render = k > .97; s.tm.inputs['Emission Strength'].default_value = .95 * ss(10.05, 10.5, t) * (1 + 3 * k); c = ei(13.5, 14.3, t, 2) * (1 - ss(14.36, 14.5, t)); r = .004 + .10 * c; s.core.scale = (r,) * 3; s.core.hide_render = c < .01; s.pl.data.energy = 9000 * c

@plano('P03', 4.5, 7.5)
class Tormenta(Base):
    """El mar de noche y una tromba hecha de notas."""
    arbol = True
    FL = [(4.5, 1.2), (5.5, .8), (6.25, .5), (6.5, 1.3), (7.0, .9), (7.25, .8)]
    def build(s):
        s.hs = []; m, s.w, _, _ = water(rough=.09, ripple=.10, scale=.9); s.hs.append(haze(m, .0085, (0, 0, 0))); s.oc, s.om = ocean(140, 5, 12, wave=9.5, wind=22, chop=1.35, seed=4, align=.25, mat=m)
        pm, h = paper('papel', .0085, (0, 0, 0), .3); s.hs.append(h); V, F, U = sheet(1, 1.0); s.sp = Swarm('tromba', V, F, 15000, pm, uv=U, atlas=(16, 4, 4), seed=2); r = s.sp.rng; N = 15000; s.h0 = r.rand(N); s.th = r.uniform(0, TAU, N); s.rr = np.abs(r.normal(size=N)) * .30 + .82; s.ax = r.normal(size=(N, 3)); s.a0 = r.uniform(0, TAU, N); s.sc_ = r.uniform(.45, .95, N).astype(np.float32); s.out = r.rand(N) ** 6 * 26; s.sw.append((s.sp, s.state))
        # Techo de nubes que se enciende con cada relámpago.
        cm = bpy.data.materials.new('nube'); cm.use_nodes = True; t = cm.node_tree; t.nodes.clear(); g = nd(t, 'NewGeometry').outputs['Position']; n1 = nd(t, 'TexNoise', {'Vector': g, 'Scale': .013, 'Detail': 9, 'Roughness': .58, 'Distortion': .7}).outputs[0]; n2 = nd(t, 'TexNoise', {'Vector': g, 'Scale': .05, 'Detail': 6, 'Roughness': .6}).outputs[0]
        d = nd(t, 'VectorMath', {0: g, 1: (0, 0, 62)}, operation='DISTANCE').outputs['Value']; near = nd(t, 'MapRange', {0: d, 1: 15, 2: 190, 3: 1, 4: 0}, interpolation_type='SMOOTHERSTEP').outputs[0]; s.cf = nd(t, 'Value'); k = mth(t, 'POWER', nd(t, 'MapRange', {0: mth(t, 'ADD', mth(t, 'MULTIPLY', n1, .75), mth(t, 'MULTIPLY', n2, .25)), 1: .34, 2: .68}).outputs[0], 1.6)
        st = mth(t, 'ADD', mth(t, 'MULTIPLY', k, .035), mth(t, 'MULTIPLY', mth(t, 'MULTIPLY', k, near), mth(t, 'MULTIPLY', s.cf, 1.5))); nd(t, 'OutputMaterial', {0: nd(t, 'Emission', {0: (.42, .58, 1), 1: st})}); s.hs.append(haze(cm, .0045, (0, 0, 0)))
        mesh('nubes', [(-420, -300, 62), (420, -300, 62), (420, 700, 62), (-420, 700, 62)], [(0, 3, 2, 1)], cm); s.wd = world((.004, .007, .014))[1]
        bm = emit('rayo', (.72, .84, 1), 1)[0]; s.be = bm.node_tree.nodes['Emission']; s.b = []
        for i, (a, b) in enumerate((((-46, 95, 62), (-38, 88, 0)), ((38, 70, 62), (47, 74, 0)), ((-12, 120, 62), (6, 130, 0)))): V, F = bolt(a, b, 11 + i * 7, .13); s.b.append(mesh(f'rayo{i}', V, F, bm))
        s.pt = [area((x, y, 50), (0, 40, 0), 26, 26, (.62, .76, 1), 1, 0) for x, y in ((-40, 85), (42, 66), (0, 118))]; s.moon = area((30, 150, 58), (0, 20, 0), 90, 30, (.30, .44, 1), 26000, .4); s.top = area((0, 34, 60), (0, 40, 0), 24, 24, (.70, .82, 1), 1, 0)
    def axis(s, h, t): return np.stack([5.5 * np.sin(h * 2.6 + t * .55) * h, 42 + 4 * np.cos(h * 2.1 + t * .4) * h], 1)
    def state(s, t):
        q = t - 4.5; h = (s.h0 + .035 * q) % 1; r = (1.5 + 15 * h ** 1.9) * s.rr + s.out * (.25 + h); a = s.th + (5.2 / (.9 + 2.2 * h) + 1.2) * (1.5 + q * .8); A = s.axis(h, t); P = np.stack([A[:, 0] + np.cos(a) * r, A[:, 1] + np.sin(a) * r, .6 + h * 60], 1); return dict(P=P, R=qrot(s.ax, s.a0 + q * 5), S=s.sc_)
    def camera(s, t):
        q = t - 4.5
        if t < 6.5: return dict(loc=(-9 + 1.5 * q, -26 + 5.0 * q, 6.2 + .8 * math.sin(q * 2)), at=(1.5, 42, s.z(19, 21)), roll=.03 * math.sin(q * 1.7), lens=s.z(24, 17), shake=.0035)
        q = t - 6.5; return dict(loc=(15 - 3 * q, 12 + 8 * q, 6.0 + 1.6 * q), at=(0, 42, 21 + 7 * q), roll=-.10 + .10 * q, lens=s.z(20, 16), shake=.006)
    def tick(s, t):
        k = flick(t, s.FL); s.om.time = 3 + (t - 4.5) * 1.5; s.w.outputs[0].default_value = t; s.cf.outputs[0].default_value = k; i = [x for x, (q, _) in enumerate(s.FL) if t >= q - .02]; i = (i[-1] if i else 0) % 3; vis = flick(t, s.FL, .055)
        for j, b in enumerate(s.b): b.hide_render = not (j == i and vis > .12); light_set(s.pt[j], 620000 * k if j == i else 0)
        s.be.inputs[1].default_value = 190 * min(1.4, vis); light_set(s.top, 26000 * k)
        c = (.0030 + .011 * k, .0055 + .017 * k, .012 + .030 * k, 1)
        for h in s.hs: h.default_value = c
        s.wd.inputs[0].default_value = c

# ═════════ ACTO 2 · NACE LA MARCA ═════════
class Agua(Base):
    """Marca sobre agua negra. La comparten los planos del nacimiento."""
    Z = 1.18; ON = 15.0; calm = .010
    def build(s):
        world((.0012, .002, .005)); s.p = Pool(size=80, hz=.035, hcol=(.0016, .0030, .0080), calm=s.calm); s.mk = Mark(); s.mv.add(s.mk.root, s.pose); s.l1 = area((-3.2, -1.6, 3.0), (0, 0, 1.2), .5, 3.2, (.60, .76, 1), 60, .4); s.l2 = area((3.4, 1.0, 2.0), (0, 0, 1.2), .4, 3.6, (.58, .38, 1), 80, .4); s.l3 = area((0, 1.0, 4.2), (0, 0, 1.0), 2.4, .5, (1, 1, 1), 34, .4); s.extra()
    def extra(s): pass
    def pose(s, t): return trs((0, 0, s.Z), rot(.55 * (1 - eo(15, 19.5, t, 2)) + .02 * math.sin(t), 'Z') @ STAND)

@plano('P07', 15.0, 17.5)
class Nace(Agua):
    """Golpe: un anillo de luz corre por el agua y las cintas se encienden con chispas."""
    VZ, VY = 1.7, .03
    calm = .016
    def head(s, t): return eo(15.02, 16.75, t, 1.7)
    def extra(s):
        def src(e, r):
            u = np.array([s.head(x) for x in e]); lp = np.arange(len(e)) % 2; P = np.empty((len(e), 3))
            for l in (0, 1): i = lp == l; P[i] = ribbon_pt(l, u[i] * TAU, r.rand(i.sum()))
            for i, x in enumerate(e): v = s.pose(float(x)) @ Vector(P[i]); P[i] = v
            return P
        s.sp = Sparks(1500, src, 15.02, 16.75, (.5, 3.6), (.35, 1.25), 1.9, 2.4, .0036, (.70, .82, 1), 44); s.sw.append((s.sp, s.sp)); R = lambda e, r, d: np.column_stack([d[:, 0], d[:, 1], np.abs(d[:, 2]) * .22 + .03])
        s.s2 = Sparks(1100, lambda e, r: np.zeros((len(e), 3)) + [0, 0, .03], 15.0, 15.0, (3, 15), (.5, 1.6), 1.2, 2.0, .0045, (.60, .76, 1), 36, seed=9, dirfn=R, name='estallido'); s.sw.append((s.s2, s.s2)); s.pl = link(bpy.data.objects.new('pl', bpy.data.lights.new('pl', 'POINT'))); s.pl.location = (0, -.2, .5); s.pl.data.color = (.62, .78, 1); s.pl.data.shadow_soft_size = .3
    def camera(s, t): q = t - 15; return dict(loc=(-2.0 + 1.0 * q, s.z(-4.9, -6.3) + .52 * q, .26 + .10 * q), at=(0, 0, s.z(.98, 1.05)), roll=.05 - .02 * q, lens=s.z(27, 30), f=2.4, focus=4.6 - .4 * q, shake=.0015 + .02 * pulse(q, .22))
    def tick(s, t):
        q = t - 15; s.p.w.default_value = t * .25; s.p.ring(0, t, 15.0, 5.4, .050, .40, 3.4, 9, 1.0); s.p.ring(1, t, 15.10, 3.0, .040, .55, .35, 12, 1.4); s.p.ring(2, t, 16.5, 2.6, .025, .5, .5, 12, 1.6); s.mk.draw(s.head(t)); s.mk.glow(1.0 + 2.2 * pulse(t - 16.75, .30)); k = 2600 * pulse(q, .16) + 60 * s.head(t) + 700 * pulse(t - 16.75, .2); s.pl.data.energy = k; e = ss(16.4, 17.0, t)
        light_set(s.l1, 60 * e); light_set(s.l2, 80 * e); light_set(s.l3, 34 * e)

@plano('P08', 17.5, 19.5)
class Cintas(Agua):
    """Dos miradas de cerca: la luz resbala por el vidrio."""
    def camera(s, t):
        if t < 18.5: q = t - 17.5; return dict(loc=(-.92 + .55 * q, -.86, 1.62 - .18 * q), at=(-.30 + .42 * q, 0, 1.44 - .06 * q), roll=.42 - .22 * q, lens=s.z(58, 40), f=5.0, focus=.98, shake=.002)
        q = t - 18.5; return dict(loc=(.95 - .62 * q, -1.15 + .05 * q, .42 + .20 * q), at=(.32 - .30 * q, .05, 1.02 + .12 * q), roll=-.34 + .28 * q, lens=s.z(46, 32), f=4.5, focus=1.22, shake=.002)
    def tick(s, t):
        a = -1.4 + 2.6 * (t - 17.5); s.l1.matrix_world = look((2.6 * math.sin(a), -2.2, 2.2), (0, 0, 1.2)); light_set(s.l1, 135); s.l2.matrix_world = look((3.0 * math.cos(a * .8), 1.2 - 2.0 * math.sin(a * .8), 1.0), (0, 0, 1.2)); light_set(s.l2, 170); light_set(s.l3, 50); s.mk.glow(.34); s.p.w.default_value = t * .25

@plano('P09', 19.5, 21.0)
class Portal(Agua):
    """El nombre, y la cámara cruza la marca."""
    VZ, VY = (lambda s, t: lerp(2.2, 1.0, ei(20.0, 20.8, t, 2))), .02
    Z = 1.62
    def extra(s):
        m, b, _ = pbr('nombre', (.8, .85, 1), 0, .25, Emission_Color=(.88, .93, 1), Emission_Strength=1.25); s.tb = b; s.tx = text('Focus', .60, m, 'SemiBold', .02, .004); s.tx.matrix_world = trs((0, -.35, .40), STAND)
        V = np.array([(1, 0, 0), (0, 1, 0), (0, 0, 1), (0, -1, 0), (0, 0, -1), (-1, 0, 0)], float) * .5; F = [(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1), (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4)]; N = 520; s.st = Swarm('estelas', V, F, N, emit('estelas', (.42, .56, 1), 14)[0], seed=6); r = s.st.rng; a, d = r.uniform(0, TAU, N), .28 + 3.2 * r.rand(N) ** 1.4; s.sp = np.stack([np.cos(a) * d, r.uniform(.8, 26, N), s.Z + np.sin(a) * d], 1); s.sp[:, 2] = np.where(s.sp[:, 2] < .06, .06 + r.rand(N) * .4, s.sp[:, 2]); s.sz = r.uniform(.4, 1.3, N); s.sw.append((s.st, s.lines)); s.R = np.tile(np.array([[0, -1, 0], [1, 0, 0], [0, 0, 1]], float), (N, 1, 1))
    def lines(s, t): k = ei(20.15, 20.9, t, 2); P = s.sp.copy(); P[:, 1] -= 6 * k; return dict(P=P, R=s.R, S=np.stack([s.sz * 3.4 * k + 1e-4, .0035 * s.sz * (k > 0), .0035 * s.sz * (k > 0)], 1))
    def pose(s, t): return trs((0, 0, s.Z), rot(.9 * ei(20.1, 21.0, t, 2), 'Y') @ STAND)
    def camera(s, t): q = t - 19.5; k = ei(20.0, 20.92, t, 3.2); return dict(loc=(0, lerp(s.z(-5.2, -7.6) + .22 * q, 6.0, k), lerp(1.22, s.Z, ss(20, 20.7, t))), at=(0, 30, lerp(1.22, s.Z, ss(20, 20.7, t))), roll=.55 * k, lens=s.z(34, 34) * (1 - .32 * k), shake=.0010 + .006 * k)
    def tick(s, t): light_set(s.l1, 60); light_set(s.l2, 80); light_set(s.l3, 40); s.mk.glow(.95 + 3 * ei(20.2, 20.8, t, 2)); s.p.w.default_value = t * .25; s.tb.inputs['Emission Strength'].default_value = 1.25 * ss(19.5, 19.72, t)

# ═════════ ACTO 3 · EL PRODUCTO ═════════
TI = (.33, .345, .385)
@plano('P10', 21.0, 25.0)
class Metal(Base):
    """Detalles del teléfono al ritmo del pulso, y un giro que termina de frente."""
    VZ = lambda s, t: 1.15 if t < 22 else 1.55 if t < 23 else 1.5 if t < 23.5 else 1.15 if t < 24 else 2.2
    def build(s):
        world((.0015, .002, .004)); s.ph = Phone('d-hoy.jpg', tone=TI, rough=.24, back=(.020, .026, .050)); s.mv.add(s.ph.root, s.pose); s.k = [area((0, 0, 3), (0, 0, 0), w, h, c, 1, .42) for w, h, c in ((.34, 2.6, (.80, .89, 1)), (.30, 3.0, (.40, .55, 1)), (1.6, .5, (1, 1, 1)), (.9, .9, (.60, .42, 1)))]
    def put(s, i, loc, at, e): s.k[i].matrix_world = look(loc, at); light_set(s.k[i], e)
    def pose(s, t):
        if t < 24: return STAND.copy()
        return rot(TAU * 1.5 * (1 - eo(24.0, 25.05, t, 3)) + .10, 'Z') @ STAND
    def camera(s, t):
        if t < 22: q = t - 21; return dict(loc=(.86, -.62 + .06 * q, -.62 + .20 * q), at=(.385, -.01, -.05 + .26 * q), roll=-.62 + .10 * q, lens=s.z(62, 44), f=7, focus=.86, shake=.0015)
        if t < 23: q = t - 22; return dict(loc=(.42 - .62 * q, 1.06, .98 - .16 * q), at=(-.165, .06, .60), roll=.30 - .22 * q, lens=s.z(66, 44), f=8, focus=1.15 - .06 * q, shake=.0015)
        if t < 23.5: q = t - 23; return dict(loc=(-.92, -.50 + .16 * q, .52 - .24 * q), at=(-.40, 0, .28 - .14 * q), roll=.55, lens=s.z(72, 50), f=8, shake=.002)
        if t < 24: q = t - 23.5; return dict(loc=(.34 - .24 * q, -.56, -1.12), at=(.06 - .12 * q, 0, -.78), roll=-.28 + .1 * q, lens=s.z(58, 40), f=8, shake=.002)
        q = t - 24; return dict(loc=(0, s.z(-5.6, -5.0) + .5 * q, .10), at=(0, 0, .0), lens=s.z(56, 44), f=3, shake=.0008 + .006 * pulse(1.0 - q, .1))
    def tick(s, t):
        g = 0.0
        if t < 22: q = t - 21; s.put(0, (1.9, -1.2, -1.9 + 3.6 * q), (.4, 0, -.3 + .9 * q), 34); s.put(1, (1.6, 1.6, .3), (.4, 0, .1), 30); s.put(2, (-2.6, .8, 1.6), (0, 0, 0), 14); s.put(3, (.2, -2.4, -1.4), (.3, 0, 0), 5)
        elif t < 23: q = t - 22; s.put(0, (-1.9 + 2.8 * q, 1.5, 1.5), (-.17, 0, .6), 26); s.put(1, (-1.8, .5, .4), (-.17, 0, .6), 44); s.put(2, (.3, .5, 2.3), (-.17, 0, .6), 22); s.put(3, (1.6, .55, .1), (-.17, 0, .5), 30)
        elif t < 23.5: q = t - 23; s.put(0, (-1.7, -1.0, 1.4 - 2.4 * q), (-.39, 0, .25), 26); s.put(1, (-1.2, 1.5, .4), (-.39, 0, .2), 30); s.put(2, (.8, -1.8, 1.2), (0, 0, 0), 14); s.put(3, (-.6, -2.2, -.8), (-.3, 0, 0), 8)
        elif t < 24: q = t - 23.5; s.put(0, (-1.3 + 3.2 * q, -.9, -2.1), (0, 0, -.8), 24); s.put(1, (1.7, 1.0, -1.2), (0, 0, -.8), 30); s.put(2, (0, -2.0, .8), (0, 0, -.6), 10); s.put(3, (-1.7, .8, -1.2), (0, 0, -.8), 24)
        else: g = ss(24.62, 24.9, t); s.put(0, (-2.4, -1.3, .5), (0, 0, 0), 90); s.put(1, (2.4, -.9, .2), (0, 0, 0), 90); s.put(2, (0, -1.2, 3.2), (0, 0, 0), 60); s.put(3, (0, 2.2, 1.5), (0, 0, 0), 60)
        s.ph.glow(1.15 * g)

@plano('P11', 25.0, 29.5)
class Hoy(Base):
    """El teléfono emerge del agua, se enciende y suelta sus tarjetas."""
    VZ, VY = (lambda s, t: lerp(2.2, 2.9, sss(25, 27, t))), (lambda s, t: lerp(.125, .045, ss(26, 29.2, t)))
    X = .78
    def build(s):
        world((.0014, .0022, .0055)); s.x = 0 if s.v else s.X; s.p = Pool(size=80, hz=.030, hcol=(.0018, .0032, .0085), calm=.012, center=(s.x, 0)); s.ph = Phone('d-hoy.jpg', tone=TI, rough=.24, detail=False, back=(.020, .026, .050)); s.mv.add(s.ph.root, s.pose)
        area((s.x - 2.5, -1.5, 1.4), (s.x, 0, .9), .45, 3.2, (.62, .77, 1), 62, .4); area((s.x + 2.4, -.7, 1.3), (s.x, 0, .9), .35, 3.2, (.55, .36, 1), 74, .4); area((s.x, .6, 3.6), (s.x, 0, .9), 2.0, .5, (1, 1, 1), 34, .4); s.bk = area((s.x, 3.4, .9), (s.x, 0, 1.0), 3.2, 2.2, (.14, .24, 1), 60, .5); s.bk.visible_glossy = False
        s.sl = [(Slab('d-hoy.jpg', (60, 834, 1262, 1258), 72), .30, .02, 27.0), (Slab('d-hoy.jpg', (60, 1420, 1262, 1632), 60), .20, -.05, 27.5)]
        for sl, *_ in s.sl: s.ph.hole(sl)
        for i, (sl, dz, dy, t0) in enumerate(s.sl): s.mv.add(sl.root, lambda t, sl=sl, dz=dz, dy=dy, t0=t0: s.pose(t) @ Matrix.Translation(sl.c + Vector((0, dy * s.lift(t, t0), .052 + dz * s.lift(t, t0)))) @ rot(-.10 * s.lift(t, t0), 'X') @ Matrix.Scale(1 + .16 * s.lift(t, t0), 4))
        drop = lambda e, r: np.column_stack([s.x + r.uniform(-.38, .38, len(e)), r.uniform(-.05, .05, len(e)), .02 + 0 * e]); s.sp = Sparks(420, drop, 25.0, 25.7, (.4, 2.0), (.4, .9), 6.0, .8, .009, (.5, .62, .9), .5, seed=3, dirfn=lambda e, r, d: np.column_stack([d[:, 0] * .8, d[:, 1] * .8, np.abs(d[:, 2]) + .5]), name='gotas'); s.sw.append((s.sp, s.sp))
    def lift(s, t, t0): return spring(t - t0, 6.0, 5.0)
    def pose(s, t): z = lerp(-.98, .98, eo(24.85, 26.5, t, 2.6)) + .02 * math.sin((t - 26) * 1.3); return trs((s.x, 0, z), rot(-.42 + .52 * ss(25, 28.8, t), 'Z') @ rot(.03 * math.sin(t * .9), 'X') @ STAND)
    def camera(s, t): q = t - 25; k = sss(25.4, 29.4, t); return dict(loc=(lerp(-1.6, -.15, k) if not s.v else lerp(-.8, 0, k), lerp(s.z(-5.0, -5.6), s.z(-4.45, -5.2), k), lerp(.40, .98, k)), at=(s.z(.30, 0), 0, lerp(.66, s.z(.86, 1.12), k)), roll=.03 - .03 * k, lens=s.z(46, 40), f=2.6, focus=4.6, shake=.0012 + .010 * pulse(q, .2))
    def tick(s, t):
        s.p.w.default_value = t * .3; s.p.ring(0, t, 24.95, 2.2, .060, .55, .5, 11, 1.5, r0=.2); s.p.ring(1, t, 25.5, 1.8, .035, .5, 0, 14, 1.6, r0=.25); s.p.ring(2, t, 26.0, 4.2, .022, .4, 1.8, 10, 1.1, r0=.3); k = t - 26.0; g = 0 if k < 0 else 1.15 * min(1, ss(0, .12, k)) + 2.2 * pulse(k, .10); s.ph.glow(g); s.ph.gapglow(g); light_set(s.bk, 60 + 240 * pulse(k, .25))
        for sl, dz, dy, t0 in s.sl:
            on = t >= t0
            for o in sl.root.children: o.hide_render = not on
            sl.gap.hide_render = not on

WORDS = [('mañana', 30.0), ('fútbol', 30.2), ('a', 30.45), ('las', 30.5), ('9', 30.6), ('de', 30.8), ('la', 30.85), ('noche', 30.95), ('y', 31.2), ('el', 31.25), ('miércoles', 31.35), ('cena', 31.6), ('con', 31.75), ('mi', 31.8), ('mamá', 31.9), ('a', 32.1), ('las', 32.15), ('8', 32.25), ('y', 32.4), ('media', 32.45)]
def voice(t):
    """Envolvente de la voz: un empujón por palabra."""
    v = 0.0
    for i, (w, q) in enumerate(WORDS):
        x = t - q
        if x > -.03: v += (.55 + .45 * min(1, len(w) / 6)) * (ss(-.03, .05, x) if x < .05 else math.exp(-(x - .05) / .16))
    return min(v, 1.6)
_VT = np.arange(28, 36, 1 / 96); _VE = np.array([voice(x) for x in _VT])

@plano('P12', 29.5, 35.5)
class Voz(Base):
    """Un campo de miles de barras de metal que se mueve con la voz y desemboca en el teléfono."""
    VZ, VY = (lambda s, t: lerp(1.5, 2.6, ss(30, 33, t)) if t < 33 else 2.7), .08
    HIT, HIT2 = 33.0, 34.25
    def build(s):
        world((.0012, .0018, .0045)); G = .215; GI = math.radians(27)            # la cuadrícula va girada: si la cámara mira a lo largo de una fila, la ranura se ve como una línea negra que parpadea
        X, Y = np.meshgrid(np.arange(-60, 60) * G, np.arange(-60, 60) * G); X, Y = (X * math.cos(GI) - Y * math.sin(GI)).ravel(), (X * math.sin(GI) + Y * math.cos(GI)).ravel(); k = (np.abs(X) < 9.9) & (Y > -8.3) & (Y < 6.0); s.X, s.Y = X[k], Y[k]; N = len(s.X); s.d = np.hypot(s.X, s.Y); V, F = rbox(G * .84, G * .84, 2.0, .022, K=2, seg=1); V[:, 2] -= 2.0
        m, b, t = pbr('barra', (.085, .095, .130), 1.0, .30); e = nd(t, 'Attribute', attribute_name='e').outputs['Fac']; tp = nd(t, 'Attribute', attribute_name='top').outputs['Fac']; hu = nd(t, 'Attribute', attribute_name='hue').outputs['Fac']
        t.links.new(mth(t, 'MULTIPLY', e, mth(t, 'POWER', tp, 5.0)), b.inputs['Emission Strength']); t.links.new(ramp(t, hu, [(0, (.10, .26, 1)), (.5, (.24, .30, 1)), (1, (.46, .20, 1))]), b.inputs['Emission Color']); haze(m, .045, (.0016, .0028, .0075))
        s.b = Swarm('barras', V, F, N, m, seed=5); s.b.vattr('top', np.clip(1 + V[:, 2] / .55, 0, 1)); s.b.attr('hue', np.clip(.5 + s.X / 12, 0, 1)); s.b.attr('e', np.zeros(N)); s.I = np.tile(np.array(rot(GI, 'Z').to_3x3()), (N, 1, 1)); s.jit = s.b.rng.uniform(-.02, .02, N); s.sw.append((s.b, s.state))
        s.ph = Phone('voz_00.jpg', tone=TI, rough=.24, detail=False, back=(.020, .026, .050)); s.mv.add(s.ph.root, s.pose); s.pl = area((0, -.8, 1.3), (0, -2.5, 0), 1.0, 1.4, (.36, .46, 1), 8, .3); s.pl.visible_glossy = False
        area((-9, 6, 5), (0, 0, 0), 2, 12, (.42, .60, 1), 1500, .4); area((9, 4, 4), (0, 0, 0), 2, 12, (.56, .34, 1), 1500, .4); area((0, 12, 6), (0, 0, 0), 16, 1.6, (.70, .82, 1), 900, .4); s.k1 = area((-2.6, -2.2, 2.4), (0, 0, 1.2), .45, 3.0, (.66, .80, 1), 60, .4); s.k2 = area((2.5, -1.4, 2.2), (0, 0, 1.2), .35, 3.0, (.58, .40, 1), 60, .4)
    def env(s, x): return np.interp(x, _VT, _VE)
    def h(s, t):
        d = s.d; ph = t - d / 5.2; v = s.env(ph) * np.exp(-d / 9.5); calm = 1 - ss(33.0, 33.5, t); w = .05 * np.sin(s.X * 1.1 + t * 1.3) * np.cos(s.Y * .9 - t) + .78 * v * (.42 * np.sin(d * 3.1 - t * 9) + .22 * np.sin(s.X * 2.7 + t * 5) * np.cos(s.Y * 2.2 - t * 6)) * np.clip(d / 1.1, 0, 1)
        g = np.zeros_like(d)
        for q, a in ((s.HIT, 1.0), (s.HIT2, .6)):
            x = t - q
            if x > 0: g += a * .62 * np.exp(-((d - 7.2 * x ** .9) / .75) ** 2) * math.exp(-x / .8)
        return w * calm + g + s.jit, v * calm + 2.4 * g
    def state(s, t): h, _ = s.h(t); return dict(P=np.stack([s.X, s.Y, h * np.clip((s.d - .35) / .5, 0, 1) - .25 * np.exp(-(s.d / .55) ** 2)], 1), R=s.I, S=np.float32(1))
    def pose(s, t): k = pulse(t - s.HIT, .18); return trs((0, 0, 1.36 + .03 * math.sin(t * 1.4) + .05 * k), rot(lerp(-.55, .06, ss(29.5, 33.0, t)) + .10 * math.sin((t - 33) * .7) * ss(33, 34, t), 'Z') @ rot(-.05, 'X') @ STAND, 1 + .02 * k)
    def camera(s, t):
        if t < 33: return dict(loc=catmull(t, [(29.5, (-6.4, -7.0, .95)), (30.7, (-3.7, -6.4, 1.25)), (32.0, (-1.4, -5.5, 1.55)), (33.0, (s.z(-.65, 0), s.z(-4.6, -5.2), 1.52))]), at=catmull(t, [(29.5, (-.5, 0, 1.0)), (31.5, (.2, 0, 1.05)), (33.0, (s.z(.62, 0), 0, s.z(1.20, 1.3)))]), roll=lerp(-.13, 0, ss(29.5, 32.4, t)), lens=s.z(lerp(27, 38, ss(30.5, 33, t)), 32), f=2.0, focus=max(3.2, lerp(10.6, 4.55, ss(29.5, 33, t))), shake=.0016)
        q = t - 33; return dict(loc=(s.z(-.65 + .18 * q, 0), s.z(-4.5 + .16 * q, -5.0), 1.52), at=(s.z(.62, 0), 0, s.z(1.22, 1.3)), lens=s.z(44, 34), f=2.4, focus=4.5, shake=.0012 + .016 * pulse(q, .16) + .008 * pulse(t - s.HIT2, .14))
    def tick(s, t):
        _, e = s.h(t); s.b.attr('e', np.clip(e, 0, 3) * .95 + .012); n = sum(t >= q for _, q in WORDS)
        if t < s.HIT: s.ph.show(f'voz_{n:02d}.jpg')
        elif t < s.HIT2: s.ph.show('d-chat.jpg')
        else: s.ph.show('d-agenda22.jpg')
        s.ph.glow(1.15 + 1.6 * pulse(t - s.HIT, .09) + 1.2 * pulse(t - s.HIT2, .09)); light_set(s.pl, 8 + 16 * voice(t) + 120 * pulse(t - s.HIT, .2))

@plano('P13', 35.5, 38.5)
class Bloques(Base):
    """El día como monolitos: queda un hueco y el bloque nuevo cae justo ahí."""
    VZ, VY = 1.3, .05
    HIT = 37.5; HR = 2.55
    def build(s):
        world((.0012, .002, .005)); s.p = Pool(size=90, hz=.030, hcol=(.0018, .0032, .0085), calm=.0, rough=.07, base=(.006, .007, .010)); X = lambda h: (h - 13) * s.HR; s.X = X; s.nb = None
        wt = emit('blanco', (.92, .95, 1), 1.5)[0]; gr = emit('gris', (.60, .68, .92), .55)[0]
        def mono(x0, x1, a, b, c1, c2, name):
            w = x1 - x0 - .09; V, F = rbox(w, .62, 1.62, .045, K=5, seg=4); m, bs, t = pbr(name, tuple(.05 + .10 * q for q in c1), 0, .16, IOR=1.5, Coat_Weight=1.0, Coat_Roughness=.04); g = nd(t, 'SeparateXYZ', {0: nd(t, 'TexCoord').outputs['Generated']}); col = ramp(t, g.outputs[0], [(0, c1), (1, c2)]); k = mth(t, 'ADD', .055, mth(t, 'MULTIPLY', mth(t, 'POWER', mth(t, 'SUBTRACT', 1.0, g.outputs[2]), 2.8), .66)); gv = nd(t, 'Value'); gv.outputs[0].default_value = 1.0
            t.links.new(col, bs.inputs['Emission Color']); t.links.new(mth(t, 'MULTIPLY', k, gv), bs.inputs['Emission Strength']); r = empty(name); parent(mesh(name, V, F, m, sharp=40), r); bar = rbox(.05, .02, 1.16, .009, K=3, seg=2); parent(mesh(name + '_barra', *bar, emit(name + '_b', c1, 4.5)[0]), r, Matrix.Translation((-w / 2 + .17, -.318, .23)))
            for tx, z, sz, mt, f in ((a, 1.16, .34, wt, 'SemiBold'), (b, .62, .195, wt, 'Medium')): o = text(tx, sz, mt, f, .002, 0, align='LEFT', leading=1.02); parent(o, r, trs((-w / 2 + .32, -.3165, z), STAND))
            r.location = ((x0 + x1) / 2, 0, .004); return r, gv
        mono(X(9.5), X(11.42), '9:30', 'Clase de inglés', (.40, .26, .95), (.30, .22, .8), 'ingles'); mono(X(11.5), X(12.5), '11:30', 'Reunión\nde equipo', (.95, .36, .48), (.70, .24, .50), 'reunion'); mono(X(13.5), X(14.5), '13:30', 'Almuerzo', (.95, .62, .26), (.75, .40, .22), 'almuerzo'); mono(X(14.62), X(16.4), '15:00', 'Llamada con Ana', (.20, .70, .85), (.16, .45, .8), 'llamada')
        s.nb, s.nv = mono(X(12.5), X(13.5), '12:30', 'Enviar\nla propuesta', (.16, .28, 1), (.40, .20, 1), 'nuevo'); s.mv.add(s.nb, s.fall)
        for h in range(10, 17): mesh('raya', [(X(h) - .006, -.75, .004), (X(h) + .006, -.75, .004), (X(h) + .006, -.42, .004), (X(h) - .006, -.42, .004)], [(0, 1, 2, 3)], gr)
        # Contorno del hueco libre, que late.
        a, d = s.HR / 2 - .07, .33; o, i = rrect(a, d, .06), rrect(a - .018, d - .018, .05); gm, s.ge, _ = emit('hueco', (.42, .58, 1), 3); c = X(13.0); loft('hueco', [np.column_stack([q + [c, 0], np.full(len(q), .008)]) for q in (o, i)], gm); lt = text('Libre', .34, emit('libre', (.55, .68, 1), 1.7)[0], 'SemiBold'); lt.matrix_world = trs((c, 0, .62), STAND); s.lib = lt; s.gl = area((c, 0, .02), (c, 0, 3), 2.2, .5, (.30, .44, 1), 16, .4)
        area((-6, -5, 6), (0, 0, .5), 1.0, 6, (.66, .80, 1), 420, .4); area((7, -3, 5), (0, 0, .5), 1.0, 6, (.60, .44, 1), 420, .4); area((0, 5, 4), (0, 0, .6), 14, .8, (.55, .70, 1), 420, .4); D = lambda e, r, q: np.column_stack([q[:, 0] * 1.2, -np.abs(q[:, 1]) - .2, np.abs(q[:, 2]) * .8 + .08])
        s.sp = Sparks(900, lambda e, r: np.column_stack([c + r.uniform(-1.2, 1.2, len(e)), np.full(len(e), -.32), np.full(len(e), .03)]), s.HIT, s.HIT, (1, 9), (.25, .9), 4.5, 2.4, .0045, (.66, .78, 1), 40, dirfn=D); s.sw.append((s.sp, s.sp)); s.c = c
    def fall(s, t): k = clamp((t - 36.95) / (s.HIT - 36.95)); z = 11 * (1 - k ** 2.4); b = .10 * math.exp(-(t - s.HIT) / .09) * abs(math.sin((t - s.HIT) * 26)) if t > s.HIT else 0; return trs((s.c, 0, .004 + z + b), rot(.05 * (1 - k), 'Y'))
    def camera(s, t):
        k = sss(35.3, 37.4, t); q = t - s.HIT; j = pulse(q, .15); x = lerp(-6.6, -.35, k); return dict(loc=(x + .10 * max(q, 0), lerp(-4.0, s.z(-5.7, -8.6), k) + .25 * max(q, 0), lerp(.50, .92, k)), at=(lerp(-3.2, .05, k), 0, lerp(.80, s.z(1.02, 1.0), k)), roll=lerp(-.10, 0, k), lens=s.z(30, 32), f=2.2, focus=lerp(5.0, s.z(5.4, 8.4), k), shake=.0014 + .034 * j)
    def tick(s, t):
        q = t - s.HIT; p = .5 + .5 * math.sin(t * TAU * 1.0); on = q < 0; s.ge.inputs[1].default_value = (1.6 + 3.4 * p) if on else 7 * pulse(q, .5) + .8; s.lib.hide_render = not on or t > 37.35; light_set(s.gl, (10 + 14 * p) if on else 0); s.p.ring(0, t, s.HIT, 7.5, .030, .45, 2.6, 9, .8, center=(s.c, 0), r0=.6); s.p.ring(1, t, s.HIT + .1, 4.0, .02, .5, .4, 12, 1.0, center=(s.c, 0), r0=.6); s.nv.outputs[0].default_value = 1.15 + 5 * pulse(q, .14)

@plano('P13b', 38.5, 40.0)
class Decide(Base):
    """La propuesta en el teléfono: un toque y queda."""
    VZ, VY = 2.1, .06
    TAP = 39.25; A, B = 'd-propuesta.jpg', 'd-ok.jpg'; RECT, RR = (60, 644, 1262, 1238), 72
    def build(s):
        world((.0014, .002, .005)); s.ph = Phone(s.A, tone=TI, rough=.24, detail=False, back=(.020, .026, .050)); s.mv.add(s.ph.root, s.pose); s.sl = Slab(s.A, s.RECT, s.RR, thick=.022); s.ph.hole(s.sl); s.mv.add(s.sl.root, s.card)
        area((-2.3, -1.4, .6), (0, 0, 0), .42, 3.2, (.64, .78, 1), 60, .4); area((2.3, -.8, .3), (0, 0, 0), .34, 3.2, (.58, .38, 1), 76, .4); area((0, .9, 2.4), (0, 0, 0), 2.0, .5, (1, 1, 1), 34, .4); s.gl = area((0, -.9, .4), (0, 0, .35), .8, .4, (.40, .46, 1), 0, .5); s.gl.visible_glossy = False
    def pose(s, t): return trs((s.z(-.62, 0), 0, 0), rot(.34 - .26 * eo(38.4, 40.0, t, 2), 'Z') @ rot(-.04, 'X') @ STAND)
    def card(s, t): k = eo(38.5, 39.0, t, 3) * (1 - ei(39.45, 39.75, t, 2)); p = .035 * (ss(39.15, 39.25, t) - ss(39.25, 39.42, t)); return s.pose(t) @ Matrix.Translation(s.sl.c + Vector((0, 0, .05 + (.30 - p) * k))) @ Matrix.Scale(1 + .16 * k - p, 4)
    def camera(s, t): q = t - 38.5; return dict(loc=(s.z(-.19, .05) + .10 * q, s.z(-3.3, -4.4) + .30 * q, .42), at=(s.z(-.11, 0), 0, s.z(.20, .22)), lens=s.z(50, 44), f=2.4, focus=s.z(3.0, 4.1) - .3 * q, shake=.0012 + .008 * pulse(t - 38.5, .15) + .006 * pulse(t - s.TAP, .12))
    def tick(s, t):
        k = pulse(t - s.TAP, .14); s.sl.b.inputs['Emission Strength'].default_value = 1.15 * (1 + 1.1 * k); s.sl.eb.inputs['Emission Strength'].default_value = .55 + 5 * k; light_set(s.gl, 60 * k); done = t >= 39.7; s.ph.show(s.B if done else s.A); s.ph.glow(1.15 + 1.2 * pulse(t - 39.7, .10))
        for o in list(s.sl.root.children) + [s.sl.gap]: o.hide_render = done

class Ciudad(Base):
    """El calendario como una ciudad de noche: cada día es una torre de eventos."""
    NX, NY, G = 35, 46, 1.16; BEATS = [41.0, 41.5, 42.0, 42.25, 42.5, 42.75, 43.0, 43.25, 43.5, 43.75]; K0 = 40.0
    def build(s):
        world((.0014, .0022, .0060)); G, nx, ny = s.G, s.NX, s.NY; ix, iy = np.meshgrid(np.arange(nx), np.arange(ny)); s.ix, s.iy = ix.ravel(), iy.ravel(); N = nx * ny; R = np.random.RandomState(12); cx = (nx - 1) / 2; x, y = (s.ix - cx) * G + np.floor(s.ix / 7) * .55 - .55 * 2, s.iy * G; s.sc.cycles.transparent_max_bounces = 60; s.x, s.y = x, y; H = (.004, .0065, .0165); D = .050
        V, F = rbox(1.0, 1.0, .20, .035, K=3, seg=2); m, b, t = pbr('dia', (.030, .036, .060), .35, .26, IOR=1.5, Coat_Weight=.8, Coat_Roughness=.08); uv = nd(t, 'SeparateXYZ', {0: nd(t, 'UVMap').outputs[0]}); dy = nd(t, 'Attribute', attribute_name='dia').outputs['Fac']; cu = mth(t, 'DIVIDE', mth(t, 'ADD', mth(t, 'MODULO', dy, 8.0), nd(t, 'Clamp', {0: uv.outputs[0]}).outputs[0]), 8.0); cv = mth(t, 'SUBTRACT', 1.0, mth(t, 'DIVIDE', mth(t, 'ADD', mth(t, 'FLOOR', mth(t, 'DIVIDE', mth(t, 'ADD', dy, .01), 8.0)), mth(t, 'SUBTRACT', 1.0, nd(t, 'Clamp', {0: uv.outputs[1]}).outputs[0])), 4.0)); im = nd(t, 'TexImage', {0: nd(t, 'CombineXYZ', {0: cu, 1: cv}).outputs[0]}, extension='EXTEND'); im.image = img(os.path.join(TEX, 'dias.png'), True); nz = nd(t, 'SeparateXYZ', {0: nd(t, 'NewGeometry').outputs['Normal']}).outputs[2]; e = nd(t, 'Attribute', attribute_name='e').outputs['Fac']
        num = mth(t, 'MULTIPLY', im.outputs[0], mth(t, 'GREATER_THAN', nz, .9)); t.links.new(mth(t, 'ADD', mth(t, 'MULTIPLY', num, mth(t, 'ADD', .55, mth(t, 'MULTIPLY', e, 1.6))), mth(t, 'MULTIPLY', e, .16)), b.inputs['Emission Strength']); t.links.new(nd(t, 'Mix', {0: mth(t, 'MINIMUM', e, 1.0), 6: (.62, .72, 1), 7: (.62, .50, 1)}, data_type='RGBA').outputs[2], b.inputs['Emission Color']); haze(m, D, H, 1.5)
        U = np.column_stack([(V[:, 0] + .50) / .46, (V[:, 1] + .50) / .46]); s.g = Swarm('dias', V, F, N, m, uv=U, seed=1); s.g.attr('dia', (s.iy * 7 + s.ix % 7 + (s.ix // 7) * 3) % 31)
        s.g.attr('e', np.zeros(N)); s.P = np.stack([x, y, np.zeros(N)], 1); s.I = np.tile(np.eye(3), (N, 1, 1)); s.sw.append((s.g, lambda t: dict(P=s.P, R=s.I, S=np.float32(1))))
        # Eventos apilados sobre cada día; los del lunes son la costumbre que se repite.
        s.hab = (s.ix % 7 == 0) & (s.ix // 7 == 2); ex, ey, ez, eh, ec, own = [], [], [], [], [], []
        for i in range(N):
            z = .24; n = R.choice([1, 2, 3, 4, 6], p=[.2, .3, .28, .15, .07]) if not s.hab[i] else 1
            for q in range(n): h = R.choice([.14, .24, .40, .62]) if not s.hab[i] else .30; ex.append(x[i]); ey.append(y[i] + .17); ez.append(z); eh.append(h); ec.append(R.rand()); own.append(i); z += h + .05
        M = len(ex); V2, F2 = rbox(.86, .54, 1.0, .03, K=2, seg=1); m2, b2, t2 = pbr('evento', (.030, .036, .066), .2, .22, IOR=1.5, Coat_Weight=1.0, Coat_Roughness=.05); e2 = nd(t2, 'Attribute', attribute_name='e').outputs['Fac']; hu = nd(t2, 'Attribute', attribute_name='hue').outputs['Fac']; tp = nd(t2, 'Attribute', attribute_name='top').outputs['Fac']; edge = mth(t2, 'POWER', mth(t2, 'ABSOLUTE', mth(t2, 'SUBTRACT', mth(t2, 'MULTIPLY', tp, 2), 1)), 6)
        t2.links.new(ramp(t2, hu, [(0, (.10, .22, .95)), (.45, (.20, .36, 1)), (.7, (.36, .20, .95)), (.93, (.80, .30, .55)), (1, (.60, .40, 1))]), b2.inputs['Emission Color']); t2.links.new(mth(t2, 'MULTIPLY', e2, mth(t2, 'ADD', .16, edge)), b2.inputs['Emission Strength']); haze(m2, D, H, 1.5); s.e = Swarm('eventos', V2, F2, M, m2, seed=2); s.e.vattr('top', V2[:, 2]); s.own = np.array(own); s.ehab = s.hab[s.own]; s.e.attr('hue', np.where(s.ehab, 1.0, np.array(ec) * .9)); s.EP = np.stack([ex, ey, ez], 1); s.eh = np.array(eh); s.e.attr('e', np.zeros(M)); s.EI = np.tile(np.eye(3), (M, 1, 1)); s.base = s.e.rng.uniform(.15, .9, M) ** 2; s.sw.append((s.e, s.ev)); s.wk = s.iy[s.own]
        # Haces que suben desde cada repetición.
        bv = [(-.40, 0, 0), (.40, 0, 0), (.40, 0, 1), (-.40, 0, 1)]; bm = bpy.data.materials.new('haz'); bm.use_nodes = True; t = bm.node_tree; t.nodes.clear(); a = nd(t, 'Attribute', attribute_name='e').outputs['Fac']; q = nd(t, 'Attribute', attribute_name='top').outputs['Fac']; w = nd(t, 'Attribute', attribute_name='lado').outputs['Fac']; k = mth(t, 'MULTIPLY', mth(t, 'MULTIPLY', a, mth(t, 'POWER', mth(t, 'SUBTRACT', 1, q), 2.2)), mth(t, 'SUBTRACT', 1, mth(t, 'POWER', w, 2))); nd(t, 'OutputMaterial', {0: nd(t, 'AddShader', {0: nd(t, 'BsdfTransparent'), 1: nd(t, 'Emission', {0: (.42, .34, 1), 1: k})})}); s.hy = np.unique(s.iy); nb = len(s.hy)
        gv = [(x_, 0, z_) for z_ in np.linspace(0, 1, 7) for x_ in np.linspace(-.40, .40, 5)]; gf = [(j * 5 + i, j * 5 + i + 1, j * 5 + i + 6, j * 5 + i + 5) for j in range(6) for i in range(4)]; s.bm = Swarm('haces', gv, gf, nb, bm, seed=3); s.bm.vattr('top', [p[2] for p in gv]); s.bm.vattr('lado', [abs(p[0]) / .40 for p in gv]); s.bm.attr('e', np.zeros(nb)); hx = x[s.hab][0]; s.hx = hx; s.BP = np.stack([np.full(nb, hx), s.hy * G + .17, np.full(nb, .54)], 1); s.BI = np.tile(np.eye(3), (nb, 1, 1)); s.sw.append((s.bm, lambda t: dict(P=s.BP, R=s.BI, S=(np.tile([1.0, 1.0, 5.5], (nb, 1)) * (s.lit(s.hy, t) > 0)[:, None]).astype(np.float32)))); s.bm.ob.visible_shadow = False
        tm = emit('entrenar', (1, 1, 1), 1.0); s.tm = []
        for w in range(2, 13): mm_, em_, _ = emit(f'ent{w}', (.95, .94, 1), 0.0); o = text('Entrenar  19:00', .118, mm_, 'SemiBold'); o.matrix_world = trs((hx, w * G - .104, .39), STAND); s.tm.append((w, em_, o))
        area((-20, 24, 14), (0, 20, 0), 6, 40, (.36, .52, 1), 5200, .4); area((22, 20, 12), (0, 20, 0), 6, 40, (.54, .30, 1), 4200, .4); area((0, 70, 16), (0, 20, 0), 60, 8, (.40, .54, 1), 9000, .4); s.extra()
    def extra(s): pass
    W0, WB = 4, 1
    def lit(s, wk, t):
        """Encendido de cada semana: van prendiendo de dos en dos con el pulso."""
        e = np.zeros(len(wk))
        for i, q in enumerate(s.BEATS):
            a = s.W0 + i * 2 if i < 6 else s.W0 + 12 + (i - 6) * 6; b = a + (2 if i < 6 else 6); on = (wk >= a) & (wk < b); x = t - q
            if x > 0: e += on * (1 + 2.6 * math.exp(-x / .16)) * min(1, x / .04)
        return e
    def ev(s, t): gr = np.clip((t - s.K0) * 3.4 + 1.2 - s.EP[:, 1] / 22, 0, 1) ** .5 if t < s.K0 + 3 else 1.0; return dict(P=s.EP, R=s.EI, S=np.stack([np.ones_like(s.eh), np.ones_like(s.eh), s.eh], 1))
    def tick(s, t):
        s.e.attr('e', np.where(s.ehab, .10 + 1.9 * s.lit(s.wk, t), s.base * .85)); s.g.attr('e', np.where(s.hab, np.clip(s.lit(s.iy, t), 0, 3), 0)); s.bm.attr('e', .42 * s.lit(s.hy, t))
        for (w, em_, o), k in zip(s.tm, s.lit(np.array([w for w, *_ in s.tm]), t)): em_.inputs[1].default_value = 2.4 * min(1, k); o.hide_render = bool(k <= 0)

@plano('P14', 40.0, 44.5, post=7)
class Costumbres(Ciudad):
    VZ = 1.15
    def camera(s, t):
        hx = s.hx; k = sss(42.4, 44.6, t); y = catmull(t, [(40.0, -3.4), (41.2, -.2), (42.4, 2.5), (44.5, 5.4), (45.0, 6.1)]); z = lerp(.92, 6.6, k); x = lerp(hx + .10, hx + s.z(1.9, .3), k); return dict(loc=(x, y - 2.2 * k, z), at=(lerp(hx + .02, hx + s.z(2.1, .2), k), y + 9 + 8 * k, lerp(.72, .2, k)), roll=lerp(.16, 0, ss(40, 41.5, t)), lens=s.z(26, 21), f=1.8, focus=4.2 + 7 * k, shake=.0016 + sum(.0035 * pulse(t - q, .10) for q in s.BEATS))

@plano('P15', 44.5, 49.5, pre=7, post=8)
class Aviso(Base):
    """De noche, sobre piedra mojada: vibra, se enciende y el aviso se levanta."""
    VZ, VY = 2.0, .04
    B1, B2 = 45.0, 47.25
    def build(s):
        world((.0022, .0032, .0075)); R = np.random.RandomState(4); m, b, t = pbr('piedra', (.012, .013, .017), 0, .3, IOR=1.45, Coat_Weight=1.0, Coat_IOR=1.33); g = nd(t, 'NewGeometry').outputs['Position']; n1 = nd(t, 'TexNoise', {'Vector': g, 'Scale': 1.1, 'Detail': 8, 'Roughness': .62}).outputs[0]; n2 = nd(t, 'TexNoise', {'Vector': g, 'Scale': 26, 'Detail': 5, 'Roughness': .6}).outputs[0]; wet = nd(t, 'MapRange', {0: n1, 1: .40, 2: .60}, interpolation_type='SMOOTHERSTEP').outputs[0]
        t.links.new(nd(t, 'MapRange', {0: wet, 3: .30, 4: .018}).outputs[0], b.inputs['Coat Roughness']); t.links.new(nd(t, 'MapRange', {0: n2, 3: .28, 4: .62}).outputs[0], b.inputs['Roughness']); t.links.new(nd(t, 'Bump', {'Height': mth(t, 'ADD', n2, mth(t, 'MULTIPLY', n1, .6)), 'Strength': .55, 'Distance': .010}).outputs[0], b.inputs['Normal'])
        # Ondas de la vibración en la película de agua.
        d = nd(t, 'VectorMath', {0: nd(t, 'VectorMath', {0: g, 1: (1, .56, 0)}, operation='MULTIPLY').outputs[0]}, operation='LENGTH').outputs['Value']; s.rp = nd(t, 'Value'); s.ra = nd(t, 'Value'); s.rr = nd(t, 'Value'); env = mth(t, 'EXPONENT', mth(t, 'MULTIPLY', mth(t, 'POWER', mth(t, 'DIVIDE', mth(t, 'ABSOLUTE', mth(t, 'SUBTRACT', d, s.rr)), .34), 2), -1)); hw = mth(t, 'MULTIPLY', mth(t, 'MULTIPLY', mth(t, 'SINE', mth(t, 'SUBTRACT', mth(t, 'MULTIPLY', d, 46), s.rp)), env), mth(t, 'MULTIPLY', s.ra, wet)); t.links.new(nd(t, 'Bump', {'Height': mth(t, 'ADD', hw, mth(t, 'MULTIPLY', mth(t, 'MULTIPLY', n2, .0015), mth(t, 'SUBTRACT', 1, wet))), 'Strength': 1.0, 'Distance': 1.0}).outputs[0], b.inputs['Coat Normal'])
        S = 40; mesh('piedra', [(-S, -S, 0), (S, -S, 0), (S, S, 0), (-S, S, 0)], [(0, 1, 2, 3)], m); s.ph = Phone('lock0.jpg', tone=TI, rough=.24, detail=False, back=(.020, .026, .050)); s.mv.add(s.ph.root, s.pose)
        s.c = [Slab('aviso1.png', (0, 0, 1200, 344), 76, thick=.020, w=1200, h=344, glow=1.2), Slab('aviso2.png', (0, 0, 1200, 344), 76, thick=.020, w=1200, h=344, glow=1.2)]
        for i, c in enumerate(s.c): s.mv.add(c.root, lambda t, i=i: s.card(i, t))
        # Luces de ciudad muy desenfocadas.
        for i in range(70):
            c = [(1, .62, .28), (.36, .52, 1), (.55, .34, 1), (1, .84, .6), (.95, .30, .34)][R.choice(5, p=[.34, .26, .18, .16, .06])]; x, z, y = R.uniform(-15, 15), R.uniform(.05, 4.4) ** 1.0, R.uniform(13, 24); o = disc(f'luz{i}', R.uniform(.04, .11), 0, emit(f'bk{i}', c, R.uniform(5, 26))[0], K=16); o.matrix_world = trs((x, y, z), rot(PI / 2, 'X'))
        area((-3.4, 2.4, 2.8), (0, 0, 0), .5, 3.2, (.44, .60, 1), 46, .4); area((3.0, 2.8, 2.0), (0, 0, 0), .4, 3.0, (.60, .36, 1), 40, .4); s.gl = area((0, -.1, .75), (0, -.3, 0), .9, 1.3, (.40, .48, 1), 0, .3); s.gl.visible_glossy = False
    def buzz(s, t): return sum(math.exp(-((t - q - .16) / .13) ** 2) for q in (s.B1, s.B2))
    def pose(s, t): k = s.buzz(t); w = math.sin(t * 210) * k; return trs((.0035 * w, .002 * math.sin(t * 170) * k, .0475), rot(-.16 + .004 * w, 'Z'))
    def card(s, i, t):
        t0 = (s.B1, s.B2)[i] + .12; k = spring(t - t0, 5.2, 4.6) if t > t0 else 0; out = ss(47.05, 47.3, t) if i == 0 else 0; base = s.pose(t) @ Matrix.Translation((0, -.42, .07)); up = Vector((s.z(.0, 0), -.40, .60 + .02 * math.sin(t * 1.6) + .55 * out)); f = base.translation.lerp(up, k); return Matrix.Translation(f) @ rot(lerp(-.16, .05 * math.sin(t * .8), k), 'Z') @ rot(lerp(0, 1.12, k), 'X') @ Matrix.Scale(max(.001, lerp(.92, 1.36, k) * (1 - out)), 4)
    def camera(s, t): q = t - 44.5; k = ss(44.5, 49.5, t); return dict(loc=(lerp(1.25, -.75, k) * s.z(1, .5), s.z(-2.75, -3.5) + .10 * q, 1.18 - .05 * q), at=(0, .10, lerp(.20, .40, ss(45, 46.2, t))), roll=.03 - .06 * k, lens=s.z(41, 38), f=.62, focus=lerp(2.75, 2.42, ss(45.1, 45.9, t)) + s.z(0, .75), shake=.0010 + .003 * s.buzz(t))
    def tick(s, t):
        on = t >= s.B1; second = t >= s.B2; g = (1.0 * min(1, (t - s.B1) / .08) + .8 * pulse(t - s.B1, .10) + .6 * pulse(t - s.B2, .10)) if on else 0; s.ph.show('lock0.jpg' if t < s.B2 else 'lock3.jpg'); s.ph.glow(g); light_set(s.gl, 13 * min(1, g)); q = min((t - x for x in (s.B1, s.B2) if t >= x), default=0); s.rr.outputs[0].default_value = .5 + 2.1 * q; s.ra.outputs[0].default_value = .0040 * math.exp(-q / .8) * (q > 0); s.rp.outputs[0].default_value = q * 24
        for i, c in enumerate(s.c):
            v = (t >= s.B1 + .12 and t < 47.32) if i == 0 else t >= s.B2 + .12
            for o in c.root.children: o.hide_render = not v

# ═════════ PAUSA Y ACTO 4 · AMANECER ═════════
@plano('P16', 49.5, 54.0, pre=8)
class Respira(Base):
    """Silencio: una nota toca el agua quieta y empieza a aclarar."""
    VZ, VY = 2.1, .04
    TOUCH = 51.25
    def build(s):
        s.b, s.mx = dawn(1.0); s.mx.inputs[0].default_value = 1.0; s.p = Pool(size=1500, hz=0, calm=.004, rough=.02, base=(.002, .004, .008)); m, _ = paper('papel', trans=.3); s.n = Notes(1, m, 5, n=18, size=.80); s.n.c1[:] = -.34; s.n.c2[:] = .14; s.sw.append((s.n, s.note))
        s.tx, s.tf, _ = fadetext('Respira.', s.z(1.10, .80), 1.15, track=1.03); s.tx.visible_glossy = False; s.tx.matrix_world = trs((0, 4.6, s.z(.86, 1.0)), STAND); s.k = area((-1.6, -3.4, 2.2), (0, .1, .5), 1.0, 1.0, (.86, .90, 1), 170, .4); s.k.visible_glossy = False
    def note(s, t):
        from mathutils import Euler
        q = clamp((t - 49.5) / (s.TOUCH - 49.5)); z = .115 + 2.05 * (1 - q) ** 1.15; sw = (1 - q) ** .7; x = .10 + .46 * sw * math.sin(t * 3.2); f = max(0, t - s.TOUCH); z += .007 * math.sin(f * 5) * math.exp(-f / .9) if f else 0; e = Euler((.17 + .30 * sw * math.cos(t * 3.2), .62 * sw * math.sin(t * 3.2 + 1.2), -.16 + .05 * (t - 51)), 'XYZ').to_matrix(); return dict(P=np.array([(x, .75, z)]), R=np.array([e]), V=s.n.curl(t if q < 1 else s.TOUCH, .5 * sw + .02), S=np.float32(1))
    def camera(s, t): q = (t - 49.5) / 4.5; return dict(loc=(-.10 + .06 * q, s.z(-3.3, -4.3) + .42 * q, .52 - .05 * q), at=(0, 4.6, .66), lens=s.z(34, 34), f=1.3, focus=lerp(s.z(3.95, 5.0), s.z(7.7, 8.7), sss(51.5, 52.3, t)), shake=.0007)
    def tick(s, t):
        k = ss(52.6, 54.0, t); s.b.inputs[1].default_value = lerp(1.25, .30, ei(53.0, 54, t, 2)) if t < 54 else .3; s.mx.inputs[0].default_value = 1 - ei(52.8, 54.0, t, 2.2); s.p.w.default_value = t * .12; s.p.ring(0, t, s.TOUCH, 1.15, .010, .34, 0, 24, 1.9, center=(.10, .75)); s.p.ring(1, t, s.TOUCH + .35, .9, .005, .26, 0, 30, 1.6, center=(.10, .75)); light_set(s.k, 170 * ss(49.5, 50.2, t)); s.tf(ss(51.35, 52.1, t))

class Amanecer(Base):
    """Mar abierto con el sol saliendo. Lo comparten el vuelo, el teléfono y la marca gigante."""
    OC = dict(size=80, rep=5, res=13, wave=2.1, wind=8.5, chop=1.15, seed=3, align=.30, small=.005); T0 = 54.0; EV = .62; NB = 340; HZ = .0034
    def build(s):
        s.b, s.mx = dawn(s.EV); s.sun = sunlamp(1.9); s.sun.visible_glossy = False; m, s.w, s.bp, wt = water((.003, .026, .050), .030, .075, 2.6, 7, soft=.12); wb = next(n for n in wt.nodes if n.type == 'BSDF_PRINCIPLED'); wb.inputs['Emission Color'].default_value = (.010, .075, .125, 1); wb.inputs['Emission Strength'].default_value = .42; s.fill = area((0, 0, 0), (0, 1, 0), 3, 3, (1, .92, .88), 900, .3); s.fill.visible_glossy = False; haze(m, s.HZ * .8, (.115, .105, .185), 22, SUN, (1.05, .46, .17), 9); s.oc, s.om = ocean(mat=m, **s.OC); s.oc.location.y += 150
        pm, h = paper('papel', s.HZ, (.16, .12, .18), .55); s.fl = Flock(s.NB, pm, size=s.BS); s.flock_init(); s.sw.append((s.fl, s.flock)); s.extra()
    BS = .62; q = 1.5; thr = .006
    def extra(s): pass
    def base(s, t): return np.array([0, 9.0 * (t - s.T0), 0])            # punto que avanza con la bandada
    def flock_init(s): r = s.fl.rng; N = s.NB; s.o = np.stack([r.normal(size=N) * 5.5, r.uniform(-16, 26, N), 2.4 + np.abs(r.normal(size=N)) * 3.6], 1); k = 26; s.o[:k] = np.stack([r.uniform(-2.6, 2.8, k), r.uniform(-9.5, -3.0, k), r.uniform(1.0, 3.6, k)], 1); s.vel = np.stack([r.normal(size=N) * .55, r.uniform(1.0, 6.5, N), r.normal(size=N) * .5 + .7], 1)
    def flight(s, t):
        q = t - s.T0; r = s.fl; P = s.base(t) + s.o + s.vel * q; P[:, 0] += .55 * np.sin(t * 1.1 + r.ph); P[:, 2] += .40 * np.sin(t * 1.4 + r.ph * 1.7); P[:, 2] = np.maximum(P[:, 2], 1.0); return P
    def flock(s, t): P = s.flight(t); D = s.flight(t + .08) - P; return dict(P=P, R=s.bank(D, t), V=s.fl.wings(t), S=np.float32(1))
    def bank(s, D, t): B = basis(D); a = .5 * np.sin(t * 1.1 + s.fl.ph + 1.2); c, z = np.cos(a), np.sin(a); L, U = B[:, :, 1].copy(), B[:, :, 2].copy(); B[:, :, 1] = L * c[:, None] + U * z[:, None]; B[:, :, 2] = U * c[:, None] - L * z[:, None]; return B
    def tick(s, t): s.om.time = 5 + (t - s.T0) * 1.1; s.w.outputs[0].default_value = t * .9; s.fill.matrix_world = s.cam.m(t) @ Matrix.Translation((0, 1.2, 1.5)); s.more(t)
    def more(s, t): pass

@plano('P17', 54.0, 57.0)
class Vuelo(Amanecer):
    """Estalla la luz: volamos a ras del agua entre las notas, que ahora son aves."""
    VZ, VY = 1.3, .13
    def camera(s, t): q = t - 54; y = 9.0 * q * (1 + .12 * q); return dict(loc=(.9 * math.sin(q * .9 + .3), y - 5.0, 1.45 + .55 * q + .25 * math.sin(q * 1.6)), at=(1.0 * math.sin(q * .7), y + 30, 3.9 + .5 * q), roll=.14 * math.sin(q * 1.15 + .4), lens=s.z(24, 19), f=0, shake=.0010 + .010 * pulse(q, .25))
    def more(s, t): q = t - 54; s.b.inputs[1].default_value = s.EV * (1 + 1.1 * pulse(q, .35))

@plano('P19', 62.0, 66.0)
class Puerta(Amanecer):
    """La marca, enorme, sobre el mar; las aves la cruzan y nosotros con ellas."""
    VZ, VY = (lambda s, t: lerp(1.9, 1.0, ss(64.3, 65.9, t))), (lambda s, t: lerp(.10, 0, ss(63.0, 64.2, t)))
    T0 = 62.0; NB = 420; BS = .85; R = 15.0; Y = 118.0; Z = 15.5
    def extra(s): s.mk = Mark(depth=.9, thick=.016); s.mv.add(s.mk.root, lambda t: trs((0, s.Y, s.Z), rot(.10 * math.sin((t - 62) * .5), 'Z') @ rot(.05 * (t - 62), 'Y') @ STAND, s.R / .70)); s.gl = area((0, s.Y - 3, s.Z), (0, 0, 0), 20, 20, (.50, .56, 1), 60000, .4); s.gl.visible_glossy = False
    def cy(s, t): return catmull(t, [(62, 0.0), (63, 13.0), (64, 34.0), (65, 72.0), (65.7, 122.0), (66.1, 160.0)])
    def flock_init(s): r = s.fl.rng; N = s.NB; s.o = np.stack([r.normal(size=N) * 9, r.uniform(-14, 90, N), 4 + np.abs(r.normal(size=N)) * 7], 1); s.vel = np.stack([r.normal(size=N) * .4, r.uniform(11, 19, N), r.normal(size=N) * .4], 1)
    def flight(s, t):
        q = t - 62; P = s.o + s.vel * q + np.stack([.9 * np.sin(t * 1.1 + s.fl.ph), 0 * s.fl.ph, .7 * np.sin(t * 1.4 + s.fl.ph * 1.7)], 1); k = np.clip(1 - np.abs(P[:, 1] - s.Y) / 95, 0, 1) ** 1.2; r0 = np.hypot(P[:, 0], P[:, 2] - s.Z); f = np.where(r0 > 6.0, 1 - k * (1 - 6.0 / np.maximum(r0, 6.0)), 1); P[:, 0] *= f; P[:, 2] = s.Z + (P[:, 2] - s.Z) * f; return P
    def camera(s, t): y = s.cy(t); k = ss(62.4, 65.0, t); return dict(loc=(lerp(-5.0, 0, k), y - 16, lerp(3.0, s.Z, sss(62.6, 65.2, t))), at=(0, s.Y + 40, lerp(s.z(13.5, 13.5), s.Z, k)), roll=-.10 * (1 - k) + .30 * ei(64.7, 66, t, 2), lens=s.z(30, 27) * (1 - .30 * ei(64.8, 66, t, 2)), shake=.0010 + .005 * ei(64.5, 66, t, 2))
    def more(s, t): s.mk.glow(1.15 + 1.6 * ei(64.6, 65.8, t, 2)); s.b.inputs[1].default_value = s.EV * (1 + .8 * pulse(t - 62, .3))

# ═════════ MONTAJE ═════════
@plano('P18a', 57.0, 58.5)
class SobreElMar(Amanecer):
    """El teléfono vuela sobre el agua, en modo claro; cambia de pantalla con cada pulso."""
    VZ, VY = 1.9, .06
    T0 = 57.0; NB = 150; SC = 3.0
    def extra(s): s.ph = Phone('l-hoy.jpg', tone=(.50, .50, .52), rough=.22, detail=False, back=(.55, .55, .60), glow=1.0); s.mv.add(s.ph.root, s.pose)
    def flock_init(s): super().flock_init(); s.o[:, 2] += 1.2; s.o[:26, 1] += 10
    def pose(s, t): q = t - 57; f = sum(spring((t - x) * 1.2, 7, 6.5) if t > x else 0 for x in (57.5, 58.0)); return trs((s.z(1.0, 0), 9 * q, 4.15 + .16 * math.sin(q * 3)), rot(-.34 + .26 * q + TAU * f, 'Z') @ rot(-.10, 'X') @ rot(.10 * math.sin(q * 2.2), 'Y') @ STAND, s.SC)
    def camera(s, t): q = t - 57; return dict(loc=(-1.9 + 1.5 * q, 9 * q - s.z(8.2, 9.6) + .5 * q, 2.7 + .5 * q), at=(s.z(.15, 0), 9 * q, 4.0), roll=.08 - .10 * q, lens=s.z(36, 32), f=0, shake=.0015 + .012 * pulse(q, .15))
    def more(s, t): s.ph.show('l-hoy.jpg' if t < 57.62 else 'l-pend.jpg' if t < 58.12 else 'l-agenda.jpg')

@plano('P18b', 58.5, 59.0)
class Picada(Ciudad):
    """Caída libre sobre el calendario encendido."""
    BEATS = [58.5] * 10; K0 = 50.0
    def extra(s): s.base = s.base * 2.4
    def camera(s, t): q = max(0, (t - 58.5) / .5); k = q ** 1.5; return dict(loc=(s.hx + 3.2 - 2.9 * k, 2 + 13 * k, 13.5 - 11.6 * k), at=(s.hx + .6 - .4 * k, 14 + 16 * k, .6), roll=-.75 + .75 * k, lens=s.z(21, 18), shake=.004)

@plano('P18c', 59.0, 59.5)
class Onda(Voz):
    VZ, VY = 2.2, .05
    HIT, HIT2 = 58.93, 59.25
    def pose(s, t): return trs((0, 0, 1.45), rot(-.5 + 2.4 * (t - 59), 'Z') @ STAND)
    def camera(s, t): q = t - 59; a = -1.9 + 1.0 * q; return dict(loc=(6.3 * math.cos(a), 6.3 * math.sin(a), 4.9 - 1.7 * q), at=(0, 0, .75), roll=.18 - .3 * q, lens=s.z(27, 21), shake=.006)
    def tick(s, t): _, e = s.h(t); s.b.attr('e', np.clip(e, 0, 3) * 1.3 + .02); s.ph.show('d-agenda.jpg'); s.ph.glow(1.3)

@plano('P18d', 59.5, 60.0)
class Impacto(Bloques):
    VZ, VY = 1.15, 0
    HIT = 59.5
    def build(s): super().build(); s.sp.sz *= .45; s.sp.mat.node_tree.nodes['Emission'].inputs[1].default_value = 22
    def fall(s, t): b = .10 * math.exp(-(t - s.HIT) / .09) * abs(math.sin((t - s.HIT) * 26)) if t > s.HIT else 0; return trs((s.c, 0, .004 + b + max(0, s.HIT - t) * 40))
    def camera(s, t): q = t - s.HIT; return dict(loc=(1.9 - .5 * q, -3.0 - .5 * q, .30 + .15 * q), at=(.05, 0, 1.02), roll=.16 - .1 * q, lens=s.z(26, 22), f=2.4, focus=3.2, shake=.003 + .045 * pulse(q, .13))

@plano('P18e', 60.0, 61.0)
class Sala(Base):
    """Una fila de teléfonos que se encienden uno tras otro."""
    VZ = 1.5
    SC = ['d-mes.jpg', 'd-pend.jpg', 'd-hoy.jpg', 'd-widgets.jpg', 'l-hoy.jpg', 'l-agenda.jpg', 'l-pend.jpg']
    def build(s):
        world((.0014, .0022, .0055)); s.p = Pool(size=80, hz=.03, hcol=(.0018, .0032, .0085), calm=.008); s.ph = []; A = s.z(.36, .30); R = s.z(5.2, 5.2)
        for i, sc in enumerate(s.SC): a = (i - 3) * A; p = Phone(sc, tone=TI if i < 4 else (.50, .50, .53), rough=.24, detail=False, back=(.020, .026, .050), name=f't{i}'); s.ph.append(p); s.mv.add(p.root, lambda t, a=a, i=i: trs((R * math.sin(a), -R * math.cos(a) + R, .98 + .03 * math.sin(t * 2 + i)), rot(a, 'Z') @ STAND))
        area((-5, -4, 4), (0, 0, 1), 1, 4, (.62, .77, 1), 260, .4); area((5, -4, 4), (0, 0, 1), 1, 4, (.58, .40, 1), 260, .4); area((0, 3.5, 4.2), (0, 0, .8), 9, .7, (.8, .88, 1), 160, .4)
    def camera(s, t): q = t - 60; k = eo(60, 61.1, t, 1.8); return dict(loc=(lerp(-3.4, .25, k), lerp(-3.0, s.z(-3.7, -4.6), k), lerp(.55, 1.05, k)), at=(lerp(-.9, 0, k), 0, .98), roll=-.10 + .10 * k, lens=s.z(30, 34), f=2.6, focus=lerp(3.4, s.z(3.7, 4.6), k), shake=.0012 + .008 * pulse(q, .15))
    def tick(s, t):
        s.p.ring(0, t, 60.0, 6, .02, .5, 1.2, 9, .8, center=(0, 0))
        for i, p in enumerate(s.ph): x = t - 60 - i * .0625; p.glow(0 if x < 0 else 1.15 + 2.2 * pulse(x, .07))

@plano('P18f', 61.0, 61.5)
class Giro(Agua):
    def pose(s, t): return trs((0, 0, s.Z), rot(-.7 + 3.6 * (t - 61), 'Z') @ rot(.5 * math.sin((t - 61) * 5), 'X') @ STAND)
    def camera(s, t): q = t - 61; return dict(loc=(-.55 + .9 * q, -1.62 + .5 * q, 1.05 + .4 * q), at=(0, 0, 1.18), roll=.7 - 1.5 * q, lens=s.z(30, 24), f=5, focus=1.5, shake=.003)
    def tick(s, t): a = 7 * (t - 61); s.l1.matrix_world = look((2.6 * math.sin(a), -2.2, 2.2), (0, 0, 1.2)); light_set(s.l1, 130); s.l2.matrix_world = look((3.0 * math.cos(a), -1.2, 1.0), (0, 0, 1.2)); light_set(s.l2, 130); s.mk.glow(.46); s.p.w.default_value = t * .25; s.p.ring(0, t, 61.0, 5, .03, .4, 2.0, 10, .8)

@plano('P18g', 61.5, 62.0)
class AvesCerca(Amanecer):
    """Una nota hecha ave pasa rozando el lente."""
    VZ, VY = 1.15, .10
    T0 = 61.5; NB = 170; BS = .62
    def flock_init(s): r = s.fl.rng; N = s.NB; s.o = np.stack([r.normal(size=N) * 3.4, r.uniform(-3, 30, N), 3.0 + r.normal(size=N) * 1.7], 1); s.vel = np.stack([r.normal(size=N) * .5, r.uniform(-1.4, 1.0, N), r.normal(size=N) * .4], 1); s.o[:3] = [(-.75, -2.4, 3.05), (1.15, -1.0, 3.7), (-1.9, .6, 2.4)]; s.vel[:3] = [(.9, 2.2, .1), (-.3, .8, 0), (.4, .4, .1)]
    def camera(s, t): q = t - 61.5; y = 9 * q; return dict(loc=(.1, y - 4.6, 2.9), at=(-.1 + .5 * q, y + 6, 3.25), roll=.12 - .2 * q, lens=s.z(38, 28), f=1.6, focus=2.9 + 1.0 * q, shake=.003)

@plano('P20', 66.0, 75.0)
class Final(Base):
    """Hora azul: la marca sobre el agua en calma, con su reflejo."""
    VZ, VY = 2.5, .03
    def build(s):
        s.b, s.mx = dawn(1.0); s.mx.inputs[0].default_value = 1.0; s.p = Pool(size=1500, hz=0, calm=.0035, rough=.02, base=(.002, .004, .008), ringcol=(.55, .66, 1)); s.mk = Mark(); s.mv.add(s.mk.root, lambda t: trs((0, 0, s.z(2.72, 3.55)), rot(.9 * (1 - eo(65.6, 68.5, t, 3)), 'Z') @ STAND, s.z(1.30, 1.25)))
        s.tx, s.tf, _ = fadetext('Focus', s.z(.92, .92), 1.15, track=.97); s.tx.matrix_world = trs((0, -.1, s.z(1.12, 1.95)), STAND); s.tx.visible_glossy = False; area((-4, -3, 4.5), (0, 0, 2.6), .7, 4, (.64, .80, 1), 150, .4); area((4.4, -1, 3.4), (0, 0, 2.6), .6, 4, (.62, .42, 1), 170, .4)
    def camera(s, t): k = eo(66, 72.2, t, 2.2); return dict(loc=(0, lerp(s.z(-7.2, -10.6), s.z(-9.4, -12.4), k), lerp(1.15, 1.45, k)), at=(0, 0, lerp(s.z(1.9, 2.4), s.z(1.32, 1.75), k)), lens=s.z(36, 33), f=0, shake=.0006 + .008 * pulse(t - 66, .2))
    def tick(s, t): q = t - 66; s.b.inputs[1].default_value = 1.35; s.mk.glow(.95 + 6 * pulse(q, .28)); s.tf(ss(66.55, 67.3, t)); s.p.w.default_value = t * .15; s.p.ring(0, t, 66.0, 5.0, .030, .55, 1.6, 8, 1.3); s.p.ring(1, t, 66.2, 3.0, .018, .5, .2, 11, 1.8)
