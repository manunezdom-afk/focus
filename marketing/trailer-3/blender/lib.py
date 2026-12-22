"""Base común: matemáticas, materiales, luces, movimiento con desenfoque y bucle de render."""
import bpy, math, os, sys, time
import numpy as np
from mathutils import Matrix, Vector, Quaternion

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE)
TEX = os.path.join(ROOT, 'tex'); A2 = os.path.join(ROOT, '../trailer-2/assets'); SCREENS = os.path.join(A2, 'screens')
FPS = 24; HALF = 0.25                      # obturador de 180°: ±1/4 de cuadro
PI = math.pi; TAU = 2 * PI
BLUE = (0.10, 0.22, 1.0); LAV = (0.42, 0.22, 1.0); ICE = (0.62, 0.78, 1.0); WARM = (1.0, 0.55, 0.22)

# ───────── curvas de movimiento ─────────
clamp = lambda x, a=0.0, b=1.0: a if x < a else b if x > b else x
lerp = lambda a, b, k: a + (b - a) * k
def ss(a, b, x): k = clamp((x - a) / (b - a)); return k * k * (3 - 2 * k)
def sss(a, b, x): k = clamp((x - a) / (b - a)); return k * k * k * (k * (k * 6 - 15) + 10)
def eo(a, b, x, p=3): return 1 - (1 - clamp((x - a) / (b - a))) ** p
def ei(a, b, x, p=3): return clamp((x - a) / (b - a)) ** p
def expo(a, b, x, k=6): u = clamp((x - a) / (b - a)); return (1 - math.exp(-k * u)) / (1 - math.exp(-k))
def spring(x, f=9.0, d=6.5): return 0.0 if x <= 0 else 1 - math.exp(-d * x) * math.cos(f * x)
def pulse(x, w): return 0.0 if x < 0 else math.exp(-x / w)
def path(t, keys, ease=ss):
    """keys: [(tiempo, valor o tupla)]; interpola suave entre puntos."""
    if t <= keys[0][0]: return keys[0][1]
    for (a, va), (b, vb) in zip(keys, keys[1:]):
        if t <= b:
            k = ease(a, b, t)
            return tuple(lerp(x, y, k) for x, y in zip(va, vb)) if isinstance(va, (tuple, list)) else lerp(va, vb, k)
    return keys[-1][1]
def catmull(t, keys):
    """Recorrido continuo (sin frenar) por los puntos."""
    n = len(keys)
    if t <= keys[0][0]: return keys[0][1]
    if t >= keys[-1][0]: return keys[-1][1]
    i = max(j for j in range(n) if keys[j][0] <= t); i = min(i, n - 2)
    p = lambda j: np.array(keys[clamp(j, 0, n - 1)][1], float); T = lambda j: keys[clamp(j, 0, n - 1)][0]
    h = T(i + 1) - T(i); k = (t - T(i)) / h
    m0 = (p(i + 1) - p(i - 1)) / max(1e-6, T(i + 1) - T(i - 1)) * h if i > 0 else (p(1) - p(0))
    m1 = (p(i + 2) - p(i)) / max(1e-6, T(i + 2) - T(i)) * h if i < n - 2 else (p(n - 1) - p(n - 2))
    r = (2 * k**3 - 3 * k**2 + 1) * p(i) + (k**3 - 2 * k**2 + k) * m0 + (-2 * k**3 + 3 * k**2) * p(i + 1) + (k**3 - k**2) * m1
    return tuple(r) if r.ndim else float(r)
_rs = np.random.RandomState(5).rand(4096) * 2 - 1
def vn(x, seed=0):
    x = x + seed * 57.31; i = math.floor(x); f = x - i; f = f * f * (3 - 2 * f); return lerp(_rs[i & 4095], _rs[(i + 1) & 4095], f)
def shake(t, amp, freq=7.0, seed=0):
    return Vector((vn(t * freq, seed) + .5 * vn(t * freq * 2.3, seed + 1), vn(t * freq, seed + 2) + .5 * vn(t * freq * 2.3, seed + 3), vn(t * freq, seed + 4))) * amp
def rot(a, axis): return Matrix.Rotation(a, 4, axis)
def trs(loc=(0, 0, 0), r=None, s=1.0): return Matrix.Translation(loc) @ (r or Matrix.Identity(4)) @ Matrix.Scale(s, 4)
STAND = rot(PI / 2, 'X')                   # teléfono de pie: pantalla hacia −Y, arriba +Z
def look(loc, target, roll=0.0):
    d = (Vector(target) - Vector(loc)); q = d.to_track_quat('-Z', 'Y'); return Matrix.Translation(loc) @ q.to_matrix().to_4x4() @ rot(roll, 'Z')

# ───────── nodos y materiales ─────────
def nd(tree, kind, ins=None, **props):
    n = tree.nodes.new('ShaderNode' + kind)
    for k, v in props.items(): setattr(n, k, v)
    for k, v in (ins or {}).items():
        s = n.inputs[k]
        if isinstance(v, bpy.types.NodeSocket): tree.links.new(v, s)
        elif isinstance(v, bpy.types.Node): tree.links.new(v.outputs[0], s)
        else:
            if hasattr(s, 'default_value') and hasattr(s.default_value, '__len__') and not isinstance(v, str):
                v = tuple(v); v = v + (1.0,) if len(s.default_value) == 4 and len(v) == 3 else v
            s.default_value = v
    return n
def mth(tree, op, a, b=0.0, c=0.0, cl=False): return nd(tree, 'Math', {0: a, 1: b, 2: c}, operation=op, use_clamp=cl).outputs[0]
def ramp(tree, fac, stops, interp='LINEAR'):
    n = nd(tree, 'ValToRGB', {0: fac}); e = n.color_ramp.elements; n.color_ramp.interpolation = interp
    while len(e) < len(stops): e.new(0.5)
    for el, (p, c) in zip(e, stops): el.position = p; el.color = tuple(c) + ((1.0,) if len(c) == 3 else ())
    return n.outputs[0]
def pbr(name, base=(.5, .5, .5), metal=0.0, rough=0.5, **ins):
    m = bpy.data.materials.new(name); m.use_nodes = True; t = m.node_tree; b = t.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = tuple(base) + (1,); b.inputs['Metallic'].default_value = metal; b.inputs['Roughness'].default_value = rough
    for k, v in ins.items():
        s = b.inputs[k.replace('_', ' ')]; s.default_value = tuple(v) + (1,) if isinstance(v, tuple) and len(v) == 3 and len(s.default_value) == 4 else v
    return m, b, t
def emit(name, color=(1, 1, 1), power=1.0):
    m = bpy.data.materials.new(name); m.use_nodes = True; t = m.node_tree; t.nodes.clear()
    e = nd(t, 'Emission', {0: color, 1: power}); o = nd(t, 'OutputMaterial', {0: e}); return m, e, t
def img(path, linear=False, cache={}):
    p = os.path.abspath(path)
    if p not in cache or cache[p] not in bpy.data.images.values():
        cache[p] = bpy.data.images.load(p)
        if linear: cache[p].colorspace_settings.name = 'Non-Color'
    return cache[p]
def haze(mat, density, color, start=0.0, sun=None, suncol=(1, .6, .3), sunpow=6.0):
    """Perspectiva aérea dentro del material: sirve para cámara y para reflejos."""
    t = mat.node_tree; out = next(n for n in t.nodes if n.type == 'OUTPUT_MATERIAL'); src = out.inputs[0].links[0].from_socket
    ln = nd(t, 'LightPath').outputs['Ray Length']; d = mth(t, 'MAXIMUM', mth(t, 'SUBTRACT', ln, start), 0.0)
    f = mth(t, 'SUBTRACT', 1.0, mth(t, 'EXPONENT', mth(t, 'MULTIPLY', d, -density)))
    col = nd(t, 'RGB').outputs[0]; col.default_value = tuple(color) + (1,)
    if sun:
        inc = nd(t, 'NewGeometry').outputs['Incoming']; dt = nd(t, 'VectorMath', {0: inc, 1: tuple(-Vector(sun).normalized())}, operation='DOT_PRODUCT').outputs['Value']
        k = mth(t, 'POWER', mth(t, 'MAXIMUM', dt, 0.0), sunpow); col2 = nd(t, 'Mix', {0: k, 6: col, 7: suncol}, data_type='RGBA').outputs[2]
    else: col2 = col
    mx = nd(t, 'MixShader', {0: f, 1: src, 2: nd(t, 'Emission', {0: col2, 1: 1.0})}); t.links.new(mx.outputs[0], out.inputs[0]); return col

# ───────── mallas ─────────
def link(ob): bpy.context.scene.collection.objects.link(ob); return ob
def mesh(name, v, f, mat=None, uv=None, smooth=True, sharp=None):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(p) for p in v], [], [tuple(q) for q in f]); me.update()
    if uv is not None:
        l = me.uv_layers.new(name='UV'); idx = np.empty(len(me.loops), int); me.loops.foreach_get('vertex_index', idx)
        a = np.asarray(uv, np.float32); a = a[idx] if len(a) == len(v) else a; l.data.foreach_set('uv', a.ravel())
    me.polygons.foreach_set('use_smooth', [smooth] * len(me.polygons))
    if sharp: me.set_sharp_from_angle(angle=math.radians(sharp))
    ob = bpy.data.objects.new(name, me)
    if mat: me.materials.append(mat)
    return link(ob)
def rrect(a, b, r, n=2.45, K=20):
    """Contorno de rectángulo con esquinas continuas (como las de un teléfono), en sentido antihorario."""
    r = min(r * 1.12, a, b); th = np.linspace(0, PI / 2, K); c = np.cos(th) ** (2 / n) * r; s = np.sin(th) ** (2 / n) * r; P = []
    for q, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        x, y = (c, s) if q % 2 == 0 else (s, c); P.append(np.stack([sx * (a - r + x), sy * (b - r + y)], 1))
    return np.concatenate(P)
def loft(name, rings, mat, cap0=False, cap1=False, sharp=40, uv=None):
    M, K = len(rings), len(rings[0]); v = np.concatenate([np.asarray(r, float) for r in rings]); f = []
    for i in range(M - 1):
        for j in range(K): a, b = i * K + j, i * K + (j + 1) % K; f.append((a, b, b + K, a + K))
    if cap0: f.append(tuple(range(K - 1, -1, -1)))
    if cap1: f.append(tuple((M - 1) * K + j for j in range(K)))
    return mesh(name, v, f, mat, uv=uv, sharp=sharp)
def parent(ob, p, m=None): ob.parent = p; ob.matrix_parent_inverse = Matrix.Identity(4); ob.matrix_local = m if m is not None else ob.matrix_local; return ob
def empty(name): return link(bpy.data.objects.new(name, None))
def disc(name, r, z, mat, K=64, r0=0.0):
    a = np.linspace(0, TAU, K, endpoint=False); o = np.stack([np.cos(a) * r, np.sin(a) * r, np.full(K, z)], 1)
    return mesh(name, o, [tuple(range(K))], mat, smooth=False) if r0 == 0 else loft(name, [np.stack([np.cos(a) * q, np.sin(a) * q, np.full(K, z)], 1) for q in (r, r0)], mat)
def turned(name, prof, mat, K=96, cap=True, sharp=35):
    a = np.linspace(0, TAU, K, endpoint=False); return loft(name, [np.stack([np.cos(a) * r, np.sin(a) * r, np.full(K, z)], 1) for r, z in prof], mat, cap1=cap, sharp=sharp)
def text(body, size, mat, font='Bold', depth=0.0, bevel=0.0, track=0.98, align='CENTER', name='texto', leading=1.0):
    c = bpy.data.curves.new(name, 'FONT'); c.body = body; c.font = bpy.data.fonts.load(os.path.join(A2, f'fonts/InterDisplay-{font}.woff2'), check_existing=True)
    c.size = size; c.align_x = align; c.align_y = 'CENTER'; c.space_character = track; c.space_line = leading; c.extrude = depth; c.bevel_depth = bevel; c.bevel_resolution = 3; c.resolution_u = 16
    c.materials.append(mat); return link(bpy.data.objects.new(name, c))

# ───────── luces ─────────
def area(loc, target, w, h, color=(1, 1, 1), power=100.0, soft=0.35, name='luz', cam=False):
    """Caja de luz con bordes suaves: el reflejo en el metal se ve como el de un estudio."""
    d = bpy.data.lights.new(name, 'AREA'); d.shape = 'RECTANGLE'; d.size = w; d.size_y = h; d.energy = power; d.color = color[:3]
    if soft > 0:
        d.use_nodes = True; t = d.node_tree; e = next(n for n in t.nodes if n.type == 'EMISSION'); g = nd(t, 'NewGeometry').outputs['Parametric']; s = nd(t, 'SeparateXYZ', {0: g})
        k = []
        for i in (0, 1):
            q = mth(t, 'MINIMUM', s.outputs[i], mth(t, 'SUBTRACT', 1.0, s.outputs[i])); k.append(nd(t, 'MapRange', {0: q, 1: 0.0, 2: soft}, interpolation_type='SMOOTHERSTEP').outputs[0])
        t.links.new(mth(t, 'MULTIPLY', mth(t, 'MULTIPLY', k[0], k[1]), 1.0 / max(.05, (1 - soft) ** 2)), e.inputs[1])
    o = link(bpy.data.objects.new(name, d)); o.matrix_world = look(loc, target); o.visible_camera = cam; return o
def world(color=(0, 0, 0), strength=1.0):
    w = bpy.data.worlds.new('mundo'); bpy.context.scene.world = w; w.use_nodes = True; b = w.node_tree.nodes['Background']; b.inputs[0].default_value = tuple(color) + (1,); b.inputs[1].default_value = strength; return w, b, w.node_tree

# ───────── movimiento ─────────
class Mover:
    """Cada objeto recibe su matriz exacta al abrir y al cerrar el obturador."""
    def __init__(s): s.items = []
    def add(s, ob, fn):
        ob.rotation_mode = 'QUATERNION'
        for f in (0, 1):
            for p in ('location', 'rotation_quaternion', 'scale'): ob.keyframe_insert(p, frame=f)
        an = ob.animation_data; bag = an.action.layers[0].strips[0].channelbag(an.action_slot); cs = {(c.data_path, c.array_index): c for c in bag.fcurves}
        for c in cs.values():
            c.extrapolation = 'LINEAR'
            for k in c.keyframe_points: k.interpolation = 'LINEAR'
        s.items.append((ob, fn, cs)); return ob
    def apply(s, f, t):
        for ob, fn, cs in s.items:
            A = fn(t - HALF / FPS).decompose(); B = fn(t + HALF / FPS).decompose()
            if A[1].dot(B[1]) < 0: B = (B[0], -B[1], B[2])
            for p, a, b in (('location', A[0], B[0]), ('rotation_quaternion', A[1], B[1]), ('scale', A[2], B[2])):
                for i in range(len(a)): c = cs[(p, i)]; k = c.keyframe_points; k[0].co = (f - HALF, a[i]); k[1].co = (f + HALF, b[i]); c.update()
            ob.animation_data.action.update_tag()

class Swarm:
    """Miles de piezas en una sola malla; numpy decide dónde está cada una al abrir y cerrar el obturador."""
    def __init__(s, name, V, F, N, mat, uv=None, atlas=None, seed=1, attr=None, smooth=False):
        s.V = np.asarray(V, np.float32); s.N = N; nv = len(s.V); s.rng = np.random.RandomState(seed)
        fs = [tuple(i + k * nv for i in f) for k in range(N) for f in F]; me = bpy.data.meshes.new(name); me.from_pydata(np.zeros((N * nv, 3)).tolist(), [], fs)
        if uv is not None:
            cells, cols, rows = atlas or (1, 1, 1); pick = s.rng.randint(0, cells, N) if atlas else np.zeros(N, int); s.pick = pick
            cu = pick % cols; cv = pick // cols; U = np.asarray(uv, np.float32); one = np.array([i for f in F for i in f]); L = U[one]
            alluv = np.empty((N, len(one), 2), np.float32); alluv[:, :, 0] = (L[None, :, 0] + cu[:, None]) / cols; alluv[:, :, 1] = 1 - (1 - L[None, :, 1] + cv[:, None]) / rows
            me.uv_layers.new(name='UV').data.foreach_set('uv', alluv.ravel())
        me.polygons.foreach_set('use_smooth', [smooth] * len(me.polygons)); me.materials.append(mat); s.me = me; s.ob = link(bpy.data.objects.new(name, me)); s.attrs = {}
        s.ob.shape_key_add(name='a'); s.k = s.ob.shape_key_add(name='b'); s.k.slider_min = 0; s.k.slider_max = 1
        for f in (0, 1): s.k.value = f; s.k.keyframe_insert('value', frame=f)
        kd = me.shape_keys; an = kd.animation_data; s.c = an.action.layers[0].strips[0].channelbag(an.action_slot).fcurves[0]; s.c.extrapolation = 'LINEAR'
        for p in s.c.keyframe_points: p.interpolation = 'LINEAR'
        s.ob.cycles.use_deform_motion = True
    def attr(s, name, vals):
        """Atributo por pieza (se repite en cada vértice)."""
        a = s.me.attributes.get(name) or s.me.attributes.new(name, 'FLOAT', 'POINT'); a.data.foreach_set('value', np.repeat(np.asarray(vals, np.float32), len(s.V)))
    def vattr(s, name, vals):
        """Atributo por vértice de la pieza modelo (igual para todas)."""
        a = s.me.attributes.new(name, 'FLOAT', 'POINT'); a.data.foreach_set('value', np.tile(np.asarray(vals, np.float32), s.N))
    def coords(s, st):
        P, R, S = st['P'], st['R'], st.get('S', 1.0); V = st.get('V'); V = s.V[None] if V is None else V
        S = np.asarray(S, np.float32); V = V * (S if S.ndim == 0 else S[:, None, None] if S.ndim == 1 else S[:, None, :])
        return (np.einsum('nij,nvj->nvi', R, np.broadcast_to(V, (s.N,) + V.shape[1:])) + P[:, None, :]).astype(np.float32)
    def apply(s, f, t, fn):
        a = s.coords(fn(t - HALF / FPS)); b = s.coords(fn(t + HALF / FPS)); K = s.me.shape_keys.key_blocks
        K[0].data.foreach_set('co', a.ravel()); K[1].data.foreach_set('co', b.ravel()); s.me.vertices.foreach_set('co', a.ravel())
        k = s.c.keyframe_points; k[0].co = (f - HALF, 0); k[1].co = (f + HALF, 1); s.c.update(); s.me.update(); s.me.shape_keys.update_tag()
def qrot(ax, an):
    """Matrices de rotación (N,3,3) a partir de ejes y ángulos."""
    ax = ax / np.linalg.norm(ax, axis=1, keepdims=True); c = np.cos(an); s = np.sin(an); C = 1 - c; x, y, z = ax.T
    return np.stack([np.stack([c + x * x * C, x * y * C - z * s, x * z * C + y * s], 1), np.stack([y * x * C + z * s, c + y * y * C, y * z * C - x * s], 1), np.stack([z * x * C - y * s, z * y * C + x * s, c + z * z * C], 1)], 1)
def basis(fwd, up=(0, 0, 1)):
    """Matrices con +X hacia donde va y +Z hacia arriba."""
    f = fwd / (np.linalg.norm(fwd, axis=1, keepdims=True) + 1e-9); u = np.broadcast_to(np.asarray(up, float), f.shape); l = np.cross(u, f); l /= np.linalg.norm(l, axis=1, keepdims=True) + 1e-9; return np.stack([f, l, np.cross(f, l)], 2)

# ───────── render ─────────
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; sc.render.fps = FPS; sc.frame_start = 0; sc.frame_end = 5000; return sc
def setup(sc, W, H, spp, motion=True, denoise=True, bounces=5, thr=0.02, tree=False):
    r = sc.render; r.resolution_x, r.resolution_y, r.resolution_percentage = W, H, 100; r.engine = 'CYCLES'; r.use_persistent_data = True; r.use_motion_blur = motion; r.motion_blur_shutter = HALF * 2
    p = bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type = 'METAL'; p.get_devices()
    for d in p.devices: d.use = d.type == 'METAL'
    c = sc.cycles; c.device = 'GPU'; c.samples = spp; c.use_adaptive_sampling = True; c.adaptive_threshold = thr; c.adaptive_min_samples = max(8, spp // 4)
    c.use_denoising = denoise; c.denoiser = 'OPENIMAGEDENOISE'; c.denoising_use_gpu = True; c.denoising_input_passes = 'RGB_ALBEDO_NORMAL'; c.denoising_prefilter = 'FAST'; c.denoising_quality = 'HIGH'
    c.max_bounces = bounces; c.diffuse_bounces = 1; c.glossy_bounces = min(4, bounces); c.transmission_bounces = bounces; c.transparent_max_bounces = 12; c.volume_bounces = 0
    c.caustics_reflective = False; c.caustics_refractive = False; c.sample_clamp_indirect = 6; c.sample_clamp_direct = 0; c.blur_glossy = 0.6; c.use_light_tree = tree; c.tile_size = 4096
    i = r.image_settings; i.file_format = 'OPEN_EXR'; i.color_mode = 'RGB'; i.color_depth = '16'; i.exr_codec = 'DWAA'
    sc.view_settings.view_transform = 'Raw'
def unlink(floor, lights):
    """Que el piso no refleje estas luces (el resto de la escena sí)."""
    for l in lights: c = bpy.data.collections.new('sin_' + l.name); c.objects.link(floor); l.light_linking.receiver_collection = c; c.collection_objects[0].light_linking.link_state = 'EXCLUDE'
class Cam:
    """fn(t) → dict(loc, at | m, roll, lens, focus, f, shake)"""
    def __init__(s, sc, fn, mover):
        d = bpy.data.cameras.new('cam'); s.d = d; s.ob = link(bpy.data.objects.new('cam', d)); sc.camera = s.ob; s.fn = fn; d.clip_start = 0.002; d.clip_end = 5000; d.sensor_fit = 'HORIZONTAL'; d.sensor_width = 36
        def m(t):
            q = fn(t); a = q.get('shake', 0.0); M = q['m'] if 'm' in q else look(q['loc'], q['at'], q.get('roll', 0.0))
            if a:
                w = shake(t, a); d_ = (Vector(q['at']) - Vector(q['loc'])).length if 'at' in q else 1.0; M = M @ Matrix.Translation(w * d_) @ rot(w.x * .35, 'Z') @ rot(w.y * .5, 'X') @ rot(w.z * .5, 'Y')
            return M
        s.m = m; mover.add(s.ob, m)
    def apply(s, t):
        q = s.fn(t); s.d.lens = q.get('lens', 50); s.d.shift_y = q.get('sy', 0.0); fs = q.get('f', 0)
        s.d.dof.use_dof = fs > 0
        if fs > 0: s.d.dof.focus_distance = q.get('focus') or (Vector(q['at']) - Vector(q['loc'])).length; s.d.dof.aperture_fstop = fs; s.d.dof.aperture_blades = 0
