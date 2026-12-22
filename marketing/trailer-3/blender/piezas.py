"""Piezas del tráiler: teléfono, marca orbital, notas de papel, aves, agua, cielo y chispas."""
from lib import *

mm = 0.01                                    # 1 unidad = 100 mm

class Phone:
    """Teléfono genérico (sin logotipos) con medidas de uno real de 6,9″. Mira hacia +Z; arriba es +Y."""
    W, H, T = 78.0, 163.4, 8.75
    def __init__(s, screen=None, tone=(0.105, 0.115, 0.15), rough=0.27, back=(0.016, 0.019, 0.032), detail=True, glow=1.0, name='tel'):
        s.root = empty(name); W, H = s.W / 2, s.H / 2; R = 13.0
        def ring(d, z, r=R): p = rrect(W - d, H - d, max(r - d, 1), K=22) * mm; return np.column_stack([p, np.full(len(p), z * mm)])
        # Marco: metal microarenado y cepillado a lo largo del perímetro.
        ti, b, t = pbr(name + '_ti', tone, 1.0, rough); uv = nd(t, 'UVMap').outputs[0]
        br = nd(t, 'TexNoise', {'Vector': nd(t, 'Mapping', {0: uv, 3: (0.9, 34.0, 1.0)}).outputs[0], 'Scale': 6.0, 'Detail': 3.0}).outputs[0]
        fine = nd(t, 'TexNoise', {'Vector': nd(t, 'Mapping', {0: uv, 3: (14.0, 60.0, 1.0)}).outputs[0], 'Scale': 9.0, 'Detail': 2.0}).outputs[0]
        t.links.new(nd(t, 'MapRange', {0: br, 1: .3, 2: .7, 3: rough - .07, 4: rough + .09}).outputs[0], b.inputs['Roughness'])
        bump = nd(t, 'Bump', {'Height': mth(t, 'ADD', br, mth(t, 'MULTIPLY', fine, .5)), 'Strength': 0.10, 'Distance': 0.0004}); t.links.new(bump.outputs[0], b.inputs['Normal'])
        ob = nd(t, 'TexCoord').outputs['Object']; sp = nd(t, 'SeparateXYZ', {0: ob}); X, Y = mth(t, 'ABSOLUTE', sp.outputs[0]), mth(t, 'ABSOLUTE', sp.outputs[1])
        band = lambda v, c, w: mth(t, 'LESS_THAN', mth(t, 'ABSOLUTE', mth(t, 'SUBTRACT', v, c * mm)), w * mm)
        ant = mth(t, 'MAXIMUM', mth(t, 'MULTIPLY', band(Y, H - 15.5, .55), mth(t, 'GREATER_THAN', X, (W - 3) * mm)), mth(t, 'MULTIPLY', band(X, W - 15.5, .55), mth(t, 'GREATER_THAN', Y, (H - 3) * mm)))
        t.links.new(nd(t, 'Mix', {0: ant, 6: tone, 7: tuple(c * .42 for c in tone)}, data_type='RGBA').outputs[2], b.inputs['Base Color']); t.links.new(mth(t, 'SUBTRACT', 1.0, ant), b.inputs['Metallic'])
        prof = [(1.05, 3.9), (1.00, 4.16), (.80, 4.22), (.52, 4.14), (.30, 3.96), (.14, 3.68), (.04, 3.32), (0, 2.9)]; prof += [(d, -z) for d, z in reversed(prof)]
        rings = [ring(d, z) for d, z in prof]; K = len(rings[0]); per = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(rings[7][:, :2], axis=0), axis=1))]) / mm / 100; uvs = np.array([(per[j], i / 16) for i in range(len(rings)) for j in range(K)])
        s.frame = parent(loft(name + '_marco', rings, ti, uv=uvs, sharp=60), s.root)
        # Vidrio frontal negro y la pantalla casi al ras: apagada, no se nota la frontera.
        gl, g, gt = pbr(name + '_vidrio', (0.002, 0.002, 0.003), 0, 0.035, IOR=1.52, Specular_IOR_Level=0.55)
        fr = [(1.06, 3.9), (1.08, 4.12), (1.16, 4.26), (1.34, 4.345), (1.66, 4.375), (2.1, 4.375)]
        s.glass = parent(loft(name + '_frente', [ring(d, z) for d, z in fr], gl, cap1=True, sharp=70), s.root)
        s.mat, s.b, st = pbr(name + '_pantalla', (0.002, 0.002, 0.003), 0, 0.035, IOR=1.52, Specular_IOR_Level=0.55, Emission_Strength=glow)
        s.t = st; s.ta = nd(st, 'TexImage', extension='EXTEND'); s.tb = nd(st, 'TexImage', extension='EXTEND'); s.mix = nd(st, 'Mix', {0: 0.0, 6: s.ta, 7: s.tb}, data_type='RGBA'); st.links.new(s.mix.outputs[2], s.b.inputs['Emission Color'])
        a, h, r = 73.27 / 2, 159.2 / 2, 10.2; p = rrect(a, h, r, K=22) * mm; v = np.column_stack([p, np.full(len(p), 4.388 * mm)])
        s.screen = parent(mesh(name + '_lcd', v, [tuple(range(len(v)))], s.mat, uv=np.column_stack([p[:, 0] / (2 * a * mm) + .5, p[:, 1] / (2 * h * mm) + .5]), smooth=False), s.root)
        if screen: s.show(screen)
        # Espalda de vidrio satinado.
        bk, bb, bt = pbr(name + '_espalda', back, 0.0, 0.34, IOR=1.5, Coat_Weight=0.35, Coat_Roughness=0.22, Sheen_Weight=0.0)
        s.back = parent(loft(name + '_dorso', [ring(d, -z) for d, z in reversed(fr)], bk, cap0=True, sharp=70), s.root)
        # Botones.
        def pill(w, l, d, m, nm):
            p = rrect(w / 2, l / 2, w / 2, n=2.05, K=10); R_ = [np.column_stack([rrect(w / 2 - q, l / 2 - q, max(w / 2 - q, .1), n=2.05, K=10), np.full(len(p), z)]) * mm for q, z in ((0, -.6), (0, d - .22), (.07, d - .08), (.2, d), (.45, d))]
            return loft(nm, R_, m, cap1=True, sharp=50)
        bt_, _, _ = pbr(name + '_boton', tuple(c * 1.05 for c in tone), 1.0, 0.22)
        for y, l, sd in ((45, 8.5, -1), (28.5, 11.5, -1), (13.5, 11.5, -1), (23, 18.5, 1)):
            parent(pill(3.0, l, .42, bt_, name + '_b'), s.root, Matrix.Translation((sd * W * mm, y * mm, 0)) @ rot(sd * PI / 2, 'Y'))
        if detail: s.cam(name, ti, bk, tone); s.base(name, pill, tone)
    def cam(s, name, ti, bk, tone):
        """Módulo de cámaras: aro pulido, conos negros, lente con tratamiento antirreflejo."""
        cx, cy = -(s.W / 2 - 21.5), s.H / 2 - 22.0; g = s.root; z0 = -4.375
        def ring(a, r, z): p = rrect(a, a, r, n=2.6, K=18) * mm; return np.column_stack([-p[:, 0] + cx * mm, p[:, 1] + cy * mm, np.full(len(p), z * mm)])
        parent(loft(name + '_isla', [ring(18.9, 11.6, z0 + .1), ring(18.8, 11.5, z0 - .35), ring(18.55, 11.3, z0 - .95), ring(18.1, 10.8, z0 - 1.35), ring(17.3, 10, z0 - 1.5), ring(16.6, 9.4, z0 - 1.5)], bk, cap1=True, sharp=70), g)
        ar, _, _ = pbr(name + '_aro', tuple(min(1, c * 1.7) for c in tone), 1.0, 0.13); nk, _, _ = pbr(name + '_cono', (.004, .004, .005), 0, .42); 
        cv, cb, ct = pbr(name + '_zafiro', (1, 1, 1), 0, 0.0, IOR=1.6, Transmission_Weight=1.0, Thin_Film_Thickness=340.0, Thin_Film_IOR=1.36); cb.inputs['Thin Wall'].default_value = True
        ln, lb, _ = pbr(name + '_lente', (.003, .002, .008), 0, .02, IOR=1.75, Specular_IOR_Level=.8, Coat_Weight=1.0, Coat_Roughness=.02, Thin_Film_Thickness=410.0, Thin_Film_IOR=1.45)
        iris, _, _ = pbr(name + '_iris', (.012, .013, .02), .8, .3); s.lens = []
        for x, y, k in ((8.6, 8.7, 1), (8.6, -8.7, 1), (-8.3, 0, 1)):
            e = empty(name + '_obj'); parent(e, g, Matrix.Translation(((cx + x) * mm, (cy + y) * mm, (z0 - 1.5) * mm)) @ rot(PI, 'Y')); m = mm * k; s.lens.append(e)
            for ob in (turned('aro', [(8.35 * m, -.2 * mm), (8.35 * m, 1.35 * mm), (8.22 * m, 1.72 * mm), (7.95 * m, 1.9 * mm), (7.6 * m, 1.92 * mm), (7.38 * m, 1.8 * mm), (7.3 * m, 1.5 * mm), (7.3 * m, .9 * mm)], ar, cap=False, sharp=60),
                       turned('cono', [(7.32 * m, 1.45 * mm), (6.7 * m, 1.3 * mm), (6.7 * m, 1.0 * mm), (6.1 * m, .9 * mm), (6.1 * m, .5 * mm), (5.4 * m, .35 * mm), (5.4 * m, -.1 * mm), (4.7 * m, -.25 * mm), (4.7 * m, -.8 * mm), (3.9 * m, -1.0 * mm), (3.9 * m, -1.6 * mm)], nk, cap=False, sharp=20),
                       turned('iris', [(3.95 * m, -.92 * mm), (3.55 * m, -.95 * mm)], iris, cap=False),
                       turned('lente', [(3.95 * m, -1.5 * mm)] + [(3.9 * m * math.cos(q), (-1.55 + 1.15 * math.sin(q)) * mm) for q in np.linspace(0.05, 1.5, 14)], ln, sharp=60),
                       turned('zafiro', [(7.3 * m, 1.62 * mm), (6.0 * m, 1.7 * mm), (3.0 * m, 1.73 * mm), (.4 * m, 1.74 * mm)], cv, sharp=60)): parent(ob, e)
        fl, _, ft = pbr(name + '_flash', (.75, .68, .52), 0, .18, IOR=1.5, Coat_Weight=1.0); wv = nd(ft, 'TexWave', {'Vector': nd(ft, 'TexCoord').outputs['Object'], 'Scale': 150.0}, wave_type='RINGS', rings_direction='Z'); ft.links.new(nd(ft, 'Bump', {'Height': wv.outputs[1], 'Strength': .5, 'Distance': .0005}).outputs[0], ft.nodes['Principled BSDF'].inputs['Normal'])
        for x, y, r, m in ((-11.2, 12.2, 2.7, fl), (-11.2, -12.2, 2.5, nk)): e = turned('flash', [((r + .25) * mm, -.05 * mm), (r * mm, .05 * mm), ((r - .3) * mm, .06 * mm)], m); parent(e, g, Matrix.Translation(((cx + x) * mm, (cy + y) * mm, (z0 - 1.5) * mm)) @ rot(PI, 'Y'))
    def base(s, name, pill, tone):
        nk, _, _ = pbr(name + '_hueco', (.002, .002, .002), 0, .6); d = lambda o, x: parent(o, s.root, Matrix.Translation((x * mm, -s.H / 2 * mm, 0)) @ rot(PI / 2, 'X') @ rot(PI / 2, 'Z') @ Matrix.Translation((0, 0, -.40 * mm)))
        d(pill(3.0, 9.0, .43, nk, name + '_usb'), 0)
        for i in range(6):
            for sd in (-1, 1): d(turned('par', [(.75 * mm, 0), (.75 * mm, .42 * mm), (.6 * mm, .425 * mm)], nk, K=20), sd * (11 + i * 2.7))
    def show(s, a, b=None, k=0.0):
        p = lambda q: q if os.path.isabs(q) else os.path.join(SCREENS if os.path.exists(os.path.join(SCREENS, q)) else TEX, q)
        s.ta.image = img(p(a)); s.tb.image = img(p(b or a)); s.mix.inputs[0].default_value = k
    def glow(s, v): s.b.inputs['Emission Strength'].default_value = v
    def hole(s, sl, color=(.0065, .009, .020)):
        """Hueco del color del fondo de la app, para cuando la tarjeta se despega."""
        m, b, _ = pbr('hueco', (.002, .002, .003), 0, .035, IOR=1.52, Emission_Color=color, Emission_Strength=1.15); s.gaps = getattr(s, 'gaps', []) + [b]; a, h = sl.size; p = rrect(a / 2 + .006, h / 2 + .006, .05, K=12); v = np.column_stack([p, np.full(len(p), 4.394 * mm)]); sl.gap = parent(mesh('hueco', v, [tuple(range(len(v)))], m, smooth=False), s.root, Matrix.Translation(sl.c)); return sl.gap
    def gapglow(s, v):
        for b in getattr(s, 'gaps', []): b.inputs['Emission Strength'].default_value = v

# ───────── marca orbital: la misma geometría que el ícono ─────────
CS = 1 / 512
def _sup(th, a, b, n): c, s = np.cos(th), np.sin(th); r = (np.abs(c / a) ** n + np.abs(s / b) ** n) ** (-1 / n); return r * c, r * s
def ribbon_pt(loop, th, v, depth=0.9):
    ox, oy = _sup(th, 229.5, 361.5, 1.84); ix, iy = _sup(th, 226, 235, 1.42); mx, my, dx, dy = (ox + ix) / 2, (oy + iy) / 2, (ox - ix) / 2, (oy - iy) / 2
    W = 63.27; pw = np.hypot(dx, dy); sg = np.tanh(np.cos(th) * 6); z = np.sqrt(np.maximum(0, W * W - pw * pw)) * sg * depth; q = v * 2 - 1
    x, y, zz = (mx + dx * q) * CS, (my + dy * q) * CS, z * q * CS
    return np.stack([-y, x, zz - .004] if loop else [x, y, zz + .004], -1)
class Mark:
    """Dos cintas de vidrio luminoso. De frente (+Z) se lee exactamente como el ícono."""
    def __init__(s, glow=1.0, name='marca', N=420, M=16, depth=0.9, thick=0.012, rough=0.12):
        s.root = empty(name); s.mats = []; s.obs = []
        for l in range(2):
            th = np.linspace(0, TAU, N, endpoint=False); P = np.stack([ribbon_pt(l, th, np.full(N, j / M), depth) for j in range(M + 1)], 1)
            du = np.roll(P, -1, 0) - np.roll(P, 1, 0); dv = np.gradient(P, axis=1); n = np.cross(du, dv); n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-9
            tk = thick * np.sqrt(np.clip(1 - (np.linspace(-1, 1, M + 1) ** 2) ** 4, 0, 1))[None, :, None] / 2 + .0006
            A, B = P + n * tk, P - n * tk; ring = np.concatenate([A, B[:, ::-1]], 1); K = ring.shape[1]; v = ring.reshape(-1, 3); f = [(i * K + j, i * K + (j + 1) % K, ((i + 1) % N) * K + (j + 1) % K, ((i + 1) % N) * K + j) for i in range(N) for j in range(K)]
            vv = np.concatenate([np.linspace(0, 1, M + 1), np.linspace(1, 0, M + 1)]); uv = np.stack(np.broadcast_arrays((np.arange(N) / N)[:, None], vv[None]), -1).reshape(-1, 2)
            m, b, t = pbr(f'{name}_{l}', (.5, .6, 1), 0, rough, IOR=1.5, Coat_Weight=1.0, Coat_Roughness=.03)
            ob = nd(t, 'TexCoord').outputs['Object']; sp = nd(t, 'SeparateXYZ', {0: ob}); g = mth(t, 'ADD', mth(t, 'ADD', mth(t, 'MULTIPLY', sp.outputs[0], .46), mth(t, 'MULTIPLY', sp.outputs[1], -.58)), .5)
            col = ramp(t, g, [(0, (.60, .83, 1)), (.42, (.52, .55, .97)), (.75, (.38, .22, .92)), (1, (.26, .10, .80))]); u = nd(t, 'SeparateXYZ', {0: nd(t, 'UVMap').outputs[0]})
            deep = nd(t, 'Mix', {0: nd(t, 'MapRange', {0: u.outputs[1], 1: 0, 2: 1, 3: .62, 4: 0.0}).outputs[0], 6: col, 7: (.05, .09, .62)}, data_type='RGBA').outputs[2]
            edge = mth(t, 'POWER', mth(t, 'ABSOLUTE', mth(t, 'SUBTRACT', mth(t, 'MULTIPLY', u.outputs[1], 2.0), 1.0)), 14.0); fres = nd(t, 'LayerWeight', {0: .35}).outputs[1]
            s_gl = nd(t, 'Value'); s_gl.outputs[0].default_value = glow; s_head = nd(t, 'Value'); s_head.outputs[0].default_value = 2.0
            on = nd(t, 'MapRange', {0: mth(t, 'SUBTRACT', s_head, u.outputs[0]), 1: 0, 2: .03}).outputs[0]; hot = mth(t, 'POWER', nd(t, 'MapRange', {0: mth(t, 'ABSOLUTE', mth(t, 'SUBTRACT', s_head, u.outputs[0])), 1: .035, 2: 0}).outputs[0], 2.5)
            em = mth(t, 'ADD', .42, mth(t, 'ADD', mth(t, 'MULTIPLY', edge, 1.7), mth(t, 'MULTIPLY', fres, .9))); em = mth(t, 'ADD', mth(t, 'MULTIPLY', mth(t, 'MULTIPLY', em, s_gl), on), mth(t, 'MULTIPLY', hot, 26.0))
            t.links.new(deep, b.inputs['Base Color']); t.links.new(nd(t, 'Mix', {0: mth(t, 'MINIMUM', mth(t, 'ADD', edge, hot), 1.0), 6: deep, 7: (.80, .88, 1)}, data_type='RGBA').outputs[2], b.inputs['Emission Color']); t.links.new(em, b.inputs['Emission Strength'])
            o = mesh(f'{name}_{l}', v, f, m, uv=uv); parent(o, s.root); s.obs.append(o); s.mats.append((s_gl, s_head))
    def glow(s, v):
        for a, _ in s.mats: a.outputs[0].default_value = v
    def draw(s, k):
        """0 → 1: la luz recorre las cintas y las va dejando encendidas."""
        for i, (_, h) in enumerate(s.mats): h.outputs[0].default_value = k * 1.08 - .02
        for o in s.obs: o.hide_render = k <= 0

# ───────── papel ─────────
def paper(name='papel', hz=0.0, hcol=(.01, .016, .035), trans=0.22, white=False):
    m = bpy.data.materials.new(name); m.use_nodes = True; t = m.node_tree; b = t.nodes['Principled BSDF']; o = next(n for n in t.nodes if n.type == 'OUTPUT_MATERIAL')
    col = nd(t, 'RGB').outputs[0]; col.default_value = (.86, .85, .82, 1)
    if not white: col = nd(t, 'TexImage', extension='EXTEND', interpolation='Cubic'); col.image = img(os.path.join(TEX, 'notas.png')); col = col.outputs[0]
    if not white:   # por detrás, el papel es liso y la tinta apenas se trasluce
        lum = nd(t, 'Mix', {0: .16, 6: (.80, .79, .77), 7: col}, data_type='RGBA').outputs[2]; col = nd(t, 'Mix', {0: nd(t, 'NewGeometry').outputs['Backfacing'], 6: col, 7: lum}, data_type='RGBA').outputs[2]
    t.links.new(col, b.inputs['Base Color']); b.inputs['Roughness'].default_value = .72; b.inputs['Specular IOR Level'].default_value = .25
    mx = nd(t, 'MixShader', {0: trans, 1: b, 2: nd(t, 'BsdfTranslucent', {0: col})}); t.links.new(mx.outputs[0], o.inputs[0]);
    return (m, haze(m, hz, hcol)) if hz else (m, None)
def sheet(n=6, size=.76):
    g = np.linspace(-.5, .5, n + 1); X, Y = np.meshgrid(g, g); V = np.stack([X.ravel() * size, Y.ravel() * size, np.zeros(X.size)], 1); F = [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i) for j in range(n) for i in range(n)]
    return V, F, np.stack([X.ravel() + .5, Y.ravel() + .5], 1)
class Notes(Swarm):
    """Notas adhesivas que se curvan y aletean."""
    def __init__(s, N, mat, seed=3, n=6, size=.76, name='notas'):
        V, F, U = sheet(n, size); super().__init__(name, V, F, N, mat, uv=U, atlas=(16, 4, 4), seed=seed, smooth=True); r = s.rng; s.size = size
        s.c1, s.c2, s.ph, s.wf = r.uniform(.25, .95, N) * r.choice([1, 1, -.6], N), r.uniform(-.5, .5, N), r.uniform(0, TAU, N), r.uniform(5, 11, N); s.ax = r.normal(size=(N, 3)); s.a0 = r.uniform(0, TAU, N); s.sp = r.uniform(-2.6, 2.6, N)
    def curl(s, t, amp=1.0):
        X, Y = s.V[None, :, 0] / s.size, s.V[None, :, 1] / s.size; y = .5 - Y; z = s.c1[:, None] * .34 * y ** 2 + s.c2[:, None] * .22 * X * y + amp * .035 * np.sin(s.ph[:, None] + s.wf[:, None] * t + 5 * y + 2 * X)
        return np.stack([np.broadcast_to(s.V[None, :, 0], z.shape), np.broadcast_to(s.V[None, :, 1], z.shape), z * s.size], 2).astype(np.float32)

# ───────── mar ─────────
def ocean(size=120, rep=3, res=12, wave=3.0, wind=16, chop=1.0, seed=1, align=.2, small=.02, mat=None, foam=False, depth=200):
    me = bpy.data.meshes.new('mar'); o = link(bpy.data.objects.new('mar', me)); m = o.modifiers.new('mar', 'OCEAN'); m.geometry_mode = 'GENERATE'; m.size = 1; m.spatial_size = size; m.repeat_x = m.repeat_y = rep; m.resolution = m.viewport_resolution = res
    m.wave_scale = wave; m.wind_velocity = wind; m.choppiness = chop; m.random_seed = seed; m.wave_alignment = align; m.wave_scale_min = small; m.depth = depth; o.location = (-size * (rep - 1) / 2, -size * (rep - 1) / 2, 0)
    if foam: m.use_foam = True; m.foam_coverage = .05; m.foam_layer_name = 'espuma'
    if mat: me.materials.append(mat)
    o.cycles.use_motion_blur = False; return o, m
def water(base=(.002, .005, .010), rough=.06, ripple=.12, scale=1.6, detail=4, foam=False, time=True, stretch=(1, 1.8, 1), soft=1.0):
    m, b, t = pbr('agua', base, 0, rough, IOR=1.333, Specular_IOR_Level=.5); g = nd(t, 'NewGeometry').outputs['Position']; mp = nd(t, 'Mapping', {0: g, 3: stretch}); w = nd(t, 'Value'); h = []
    for k, (sc, am) in enumerate(((scale, 1.0), (scale * 3.7, .35))): h.append(mth(t, 'MULTIPLY', nd(t, 'TexNoise', {'Vector': mp.outputs[0], 'W': mth(t, 'MULTIPLY', w, 1 + k), 'Scale': sc, 'Detail': detail, 'Roughness': .55}, noise_dimensions='4D').outputs[0], am))
    cd = nd(t, 'CameraData').outputs['View Distance']; near = nd(t, 'MapRange', {0: cd, 1: 2.0, 2: 14.0, 3: soft, 4: 1.0}, interpolation_type='SMOOTHSTEP').outputs[0]; bp = nd(t, 'Bump', {'Height': mth(t, 'ADD', h[0], h[1]), 'Strength': near, 'Distance': ripple}); t.links.new(bp.outputs[0], b.inputs['Normal'])
    if foam: a = nd(t, 'Attribute', attribute_name='espuma').outputs['Color']; k = nd(t, 'MapRange', {0: nd(t, 'SeparateXYZ', {0: a}).outputs[0], 1: .05, 2: .7}).outputs[0]; t.links.new(nd(t, 'Mix', {0: k, 6: base, 7: (.5, .55, .6)}, data_type='RGBA').outputs[2], b.inputs['Base Color']); t.links.new(nd(t, 'MapRange', {0: k, 3: rough, 4: .7}).outputs[0], b.inputs['Roughness'])
    return m, w, bp, t
def bolt(a, b, seed, r=.06, depth=7, spread=.18, branch=.35):
    """Relámpago por subdivisión con ramas, como tubos finos."""
    R = np.random.RandomState(seed); segs = []
    def go(p, q, d, w):
        pts = [np.array(p, float), np.array(q, float)]; L = np.linalg.norm(pts[1] - pts[0])
        for k in range(d):
            n = [pts[0]]
            for u, v in zip(pts, pts[1:]): n += [(u + v) / 2 + R.normal(size=3) * L * spread / 2.05 ** k * np.array([1, 1, .35]), v]
            pts = n
        segs.append((pts, w))
        if w > .3:
            for i in R.choice(np.arange(len(pts) // 6, len(pts) - 8), 5, False):
                if R.rand() < branch + .3: dr = (pts[-1] - pts[0]) / L + R.normal(size=3) * .55; go(pts[i], pts[i] + dr * L * R.uniform(.12, .32), d - 2, w * .4)
    go(a, b, depth, 1.0); V, F = [], []
    for pts, w in segs:
        for i, p in enumerate(pts):
            k = len(V); q = r * w * (1 - .7 * i / len(pts)); V += [p + np.array([q * math.cos(c), q * math.sin(c), 0]) for c in (0, 2.1, 4.2)]
            if i: F += [(k - 3 + j, k - 3 + (j + 1) % 3, k + (j + 1) % 3, k + j) for j in range(3)]
    return V, F

# ───────── agua quieta con ondas, chispas y tarjetas ─────────
class Pool:
    """Espejo de agua negra: anillos que nacen en un punto, con o sin luz."""
    def __init__(s, size=60, rough=.03, base=(.0015, .002, .004), hz=.05, hcol=(.003, .005, .012), calm=.012, n=3, center=(0, 0), ringcol=(.45, .62, 1)):
        m, b, t = pbr('espejo', base, 0, rough, IOR=1.36); s.t = t; g = nd(t, 'NewGeometry').outputs['Position']; nz = nd(t, 'TexNoise', {'Vector': g, 'W': 0.0, 'Scale': 1.1, 'Detail': 3}, noise_dimensions='4D'); s.w = nz.inputs['W']; h = mth(t, 'MULTIPLY', nz.outputs[0], calm); em = None; s.r = []
        for i in range(n):
            c = nd(t, 'CombineXYZ', {0: center[0], 1: center[1], 2: 0}); d = nd(t, 'VectorMath', {0: nd(t, 'VectorMath', {0: g, 1: c.outputs[0]}, operation='SUBTRACT').outputs[0], 1: (1, 1, 0)}, operation='MULTIPLY').outputs[0]; d = nd(t, 'VectorMath', {0: d}, operation='LENGTH').outputs['Value']
            r, w, a, e, k = [nd(t, 'Value') for _ in range(5)]; u = mth(t, 'SUBTRACT', d, r); env = mth(t, 'EXPONENT', mth(t, 'MULTIPLY', mth(t, 'POWER', mth(t, 'DIVIDE', mth(t, 'ABSOLUTE', u), w), 2.0), -1.0)); h = mth(t, 'ADD', h, mth(t, 'MULTIPLY', mth(t, 'MULTIPLY', mth(t, 'SINE', mth(t, 'MULTIPLY', u, k)), env), a)); q = mth(t, 'MULTIPLY', env, e); em = q if em is None else mth(t, 'ADD', em, q); s.r.append((c, r, w, a, e, k))
            for x, v in ((r, 0), (w, 1), (a, 0), (e, 0), (k, 12)): x.outputs[0].default_value = v
        t.links.new(nd(t, 'Bump', {'Height': h, 'Strength': 1.0, 'Distance': 1.0}).outputs[0], b.inputs['Normal']); b.inputs['Emission Color'].default_value = tuple(ringcol) + (1,); t.links.new(em, b.inputs['Emission Strength']); s.h = haze(m, hz, hcol) if hz else None
        S = size; s.ob = mesh('agua', [(-S, -S, 0), (S, -S, 0), (S, S, 0), (-S, S, 0)], [(0, 1, 2, 3)], m)
    def ring(s, i, t, t0, speed=2.4, amp=.03, width=.5, light=0.0, k=11, life=2.2, center=None, r0=0.0):
        c, r, w, a, e, kk = s.r[i]; q = t - t0
        if center: c.inputs[0].default_value, c.inputs[1].default_value = center
        on = q > 0 and q < life * 3; r.outputs[0].default_value = r0 + speed * max(q, 0) ** .85; w.outputs[0].default_value = width * (1 + .6 * max(q, 0)); f = math.exp(-q / life) * ss(0, .06, q) if on else 0; a.outputs[0].default_value = amp * f; e.outputs[0].default_value = light * f * f; kk.outputs[0].default_value = k

class Sparks(Swarm):
    """Chispas con velocidad, freno y gravedad; se estiran según lo que corren."""
    def __init__(s, N, src, t0, t1, speed=(1, 5), life=(.4, 1.3), g=2.2, drag=2.2, size=.006, color=(.72, .82, 1), power=30, seed=4, dirfn=None, name='chispas'):
        V = np.array([(1, 0, 0), (0, 1, 0), (0, 0, 1), (0, -1, 0), (0, 0, -1), (-1, 0, 0)], float) * .5; F = [(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1), (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4)]; s.mat = emit(name, color, power)[0]; super().__init__(name, V, F, N, s.mat, seed=seed); r = s.rng
        s.e = np.sort(r.uniform(t0, t1, N)) if t1 > t0 else np.full(N, t0); s.p0 = src(s.e, r); d = r.normal(size=(N, 3)); d /= np.linalg.norm(d, axis=1, keepdims=True); s.v0 = (d if dirfn is None else dirfn(s.e, r, d)) * r.uniform(*speed, N)[:, None] ; s.life = r.uniform(*life, N); s.gv, s.k, s.sz = g, drag, size * r.uniform(.5, 1.5, N); s.ob.visible_shadow = False
    def __call__(s, t):
        q = t - s.e; on = (q > 0) & (q < s.life); q = np.clip(q, 0, 9)[:, None]; ex = np.exp(-s.k * q); P = s.p0 + s.v0 * (1 - ex) / s.k; P[:, 2] -= s.gv * q[:, 0] ** 2 / 2; v = s.v0 * ex; v[:, 2] -= s.gv * q[:, 0]; sp = np.linalg.norm(v, axis=1); f = np.where(on, np.clip(1 - q[:, 0] / s.life, 0, 1) ** .6, 0)
        return dict(P=P, R=basis(v + 1e-6), S=np.stack([(s.sz * 2 + sp * .030) * f, s.sz * f, s.sz * f], 1))

class Slab:
    """Tarjeta recortada de una pantalla real, con grosor de vidrio."""
    def __init__(s, src, rect, r=44, thick=.018, glow=1.15, w=1320, h=2868, name='tarjeta', edge=(.55, .66, 1), full=None):
        p = src if os.path.isabs(src) else os.path.join(SCREENS if os.path.exists(os.path.join(SCREENS, src)) else TEX, src); x0, y0, x1, y1 = rect; k = .7327 / (full or 1320); a, b = (x1 - x0) / 2 * k, (y1 - y0) / 2 * k; s.size = (2 * a, 2 * b); s.k = k; s.c = Vector((((x0 + x1) / 2 / w - .5) * w * k, (.5 - (y0 + y1) / 2 / h) * h * k, 0)); R = r * k; K = 12
        s.root = empty(name); m, bs, t = pbr(name, (.002, .002, .004), 0, .06, IOR=1.5, Emission_Strength=glow); ti = nd(t, 'TexImage', extension='EXTEND'); ti.image = img(p); t.links.new(ti.outputs[0], bs.inputs['Emission Color']); s.b = bs; s.ti = ti
        o = rrect(a, b, R, K=K); v = np.column_stack([o, np.full(len(o), thick / 2)]); uv = np.column_stack([((o[:, 0] / a + 1) / 2 * (x1 - x0) + x0) / w, 1 - ((1 - o[:, 1] / b) / 2 * (y1 - y0) + y0) / h]); parent(mesh(name + '_cara', v, [tuple(range(len(v)))], m, uv=uv, smooth=False), s.root)
        g, gb, _ = pbr(name + '_canto', (.03, .04, .09), 0, .12, IOR=1.5, Emission_Color=edge, Emission_Strength=.55, Coat_Weight=1.0); s.eb = gb; rg = lambda q, z: np.column_stack([rrect(a + q, b + q, R + q, K=K), np.full(len(o), z)]); parent(loft(name + '_borde', [rg(-.0015, -thick / 2 - .001), rg(.0025, -thick / 2 + .001), rg(.0035, 0), rg(.0025, thick / 2 - .0005), rg(0, thick / 2 + .0002)], g, cap0=True, sharp=50), s.root)
def rbox(w, d, h, r=.05, K=6, seg=3):
    """Caja con cantos redondeados, base en z=0. Devuelve vértices y caras."""
    R = []; 
    for q in range(seg + 1): a = q / seg * PI / 2; R.append((r * (1 - math.sin(a)), r * (1 - math.cos(a))))
    prof = [(i, z) for i, z in R] + [(i, h - z) for i, z in reversed(R)]; rings = [np.column_stack([rrect(w / 2 - i, d / 2 - i, max(r - i, .001), n=2, K=K), np.full(4 * K, z)]) for i, z in prof]; M, N = len(rings), 4 * K; V = np.concatenate(rings); F = [(i * N + j, i * N + (j + 1) % N, (i + 1) * N + (j + 1) % N, (i + 1) * N + j) for i in range(M - 1) for j in range(N)] + [tuple(range(N - 1, -1, -1)), tuple((M - 1) * N + j for j in range(N))]; return V, F

# ───────── amanecer ─────────
SUN = Vector((0, math.cos(math.radians(4.2)), math.sin(math.radians(4.2))))
def dawn(strength=1.0):
    """Cielo pintado (tex/cielo.exr) como entorno: ilumina, se refleja y se ve."""
    w, b, t = world((0, 0, 0), strength); e = nd(t, 'TexEnvironment'); e.image = img(os.path.join(TEX, 'cielo.exr')); e2 = nd(t, 'TexEnvironment'); e2.image = img(os.path.join(TEX, 'prealba.exr')); s = nd(t, 'Mix', {0: 0.0, 6: e, 7: e2}, data_type='RGBA'); t.links.new(s.outputs[2], b.inputs[0]); w.cycles.sampling_method = 'MANUAL'; w.cycles.sample_map_resolution = 1024; return b, s
def sunlamp(power=5.0, angle=1.6, color=(1, .58, .28)):
    d = bpy.data.lights.new('sol', 'SUN'); d.energy = power; d.angle = math.radians(angle); d.color = color; o = link(bpy.data.objects.new('sol', d)); o.matrix_world = look(SUN * 100, (0, 0, 0)); return o
def bird():
    """Ave de papel plegado: cuerpo, cuello, cola y dos alas con doblez."""
    V = np.array([(.62, 0, .13), (.34, 0, .085), (.30, 0, -.035), (.14, 0, .05), (0, 0, -.11), (-.22, 0, .05), (-.66, 0, .15), (.13, .34, .05), (-.21, .32, .05), (-.13, .88, .05), (.13, -.34, .05), (-.21, -.32, .05), (-.13, -.88, .05), (.02, .045, -.02), (.02, -.045, -.02)], float)
    F = [(0, 2, 1), (1, 2, 3), (2, 4, 3), (3, 4, 13), (4, 5, 13), (3, 14, 4), (4, 14, 5), (5, 4, 6), (3, 7, 8), (3, 8, 5), (7, 9, 8), (3, 11, 10), (3, 5, 11), (10, 11, 12)]; return V, F
class Flock(Swarm):
    """Bandada: aletea por numpy y conserva la letra de las notas en las alas."""
    def __init__(s, N, mat, seed=7, size=1.0, name='aves'):
        V, F = bird(); U = np.column_stack([np.clip(V[:, 1] / 1.8 + .5, .02, .98), np.clip(V[:, 0] / 1.5 + .5, .02, .98)]); super().__init__(name, V * size, F, N, mat, uv=U, atlas=(16, 4, 4), seed=seed); r = s.rng; s.size = size; s.f = r.uniform(5.2, 7.6, N); s.ph = r.uniform(0, TAU, N); s.am = r.uniform(.45, .80, N); s.glide = r.uniform(0, TAU, N)
    def wings(s, t):
        k = .35 + .65 * np.clip(np.sin(t * .9 + s.glide) * 1.6 + .6, 0, 1); a = s.am * k * np.sin(s.f * t + s.ph) + .16; b = .55 * s.am * k * np.sin(s.f * t + s.ph - .9); V = np.repeat(s.V[None], s.N, 0).copy() / s.size; z0 = .05
        for i, sg in ((7, 1), (8, 1), (10, -1), (11, -1)): y = abs(s.V[i, 1] / s.size); V[:, i, 1] = sg * y * np.cos(a); V[:, i, 2] = z0 + y * np.sin(a)
        for i, sg in ((9, 1), (12, -1)): V[:, i, 1] = sg * (.33 * np.cos(a) + .55 * np.cos(a + b)); V[:, i, 2] = z0 + .33 * np.sin(a) + .55 * np.sin(a + b)
        return (V * s.size).astype(np.float32)

def fadetext(body, size, power=1.2, color=(.93, .95, 1), font='SemiBold', **k):
    """Texto de luz que aparece por transparencia (sin silueta negra antes de tiempo)."""
    m = bpy.data.materials.new('letra'); m.use_nodes = True; t = m.node_tree; t.nodes.clear(); a = nd(t, 'Value'); a.outputs[0].default_value = 0; e = nd(t, 'Emission', {0: color, 1: power}); nd(t, 'OutputMaterial', {0: nd(t, 'MixShader', {0: a, 1: nd(t, 'BsdfTransparent'), 2: e})}); o = text(body, size, m, font, **k); o.visible_shadow = False
    def f(v): a.outputs[0].default_value = v; o.hide_render = bool(v <= .001)
    return o, f, e
