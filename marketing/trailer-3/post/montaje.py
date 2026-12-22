"""Montaje: revela los cuadros de Blender, pone transiciones, franjas de cine, textos y grano, amplía y codifica.

  PY=/Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13
  $PY post/montaje.py h pronto            → out/tramos/h/…  y  out/focus-trailer-3-4k-pronto.mp4
  $PY post/montaje.py h pronto --mitad 1  → 1920×1080 directo, unas tres veces más rápido: out/focus-trailer-3-1080-pronto.mp4
  $PY post/montaje.py h --cuadros 12.5,33.1 --hoja prueba.jpg      (vista rápida, segundos)
  $PY post/montaje.py h pronto --procesos 1 --listos               (solo los tramos que ya tienen todos sus cuadros)
"""
import sys, os, json, subprocess, time, math; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from acabado import *
import OpenImageIO as oiio
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'); FPS, TOTAL = 24, 1800; PI = math.pi
SEG = [('P01', 0, 2.5), ('P02', 2.5, 4.5), ('P03', 4.5, 7.5), ('P04', 7.5, 10), ('P05', 10, 14.5), (None, 14.5, 15), ('P07', 15, 17.5), ('P08', 17.5, 19.5), ('P09', 19.5, 21), ('P10', 21, 25), ('P11', 25, 29.5), ('P12', 29.5, 35.5), ('P13', 35.5, 38.5), ('P13b', 38.5, 40), ('P14', 40, 44.5), ('P15', 44.5, 49.5), ('P16', 49.5, 54), ('P17', 54, 57), ('P18a', 57, 58.5), ('P18b', 58.5, 59), ('P18c', 59, 59.5), ('P18d', 59.5, 60), ('P18e', 60, 61), ('P18f', 61, 61.5), ('P18g', 61.5, 62), ('P19', 62, 66), ('P20', 66, 75)]
# ───────── color por acto ─────────
A1 = dict(ev=.05, con=.34, sat=.90, gain=(.96, 1.0, 1.05), lift=(0, .002, .007), bloom=.11, st=.030)
A3 = dict(ev=.10, con=.15, sat=1.05, bloom=.10, st=.018); A4 = dict(ev=-.02, con=.22, sat=1.05, bloom=.12, st=.026)
LOOK = dict(P01={**A1, 'con': .24}, P02=A1, P03={**A1, 'con': .22}, P04=A1, P05={**A1, 'con': .26, 'sat': .96}, P07={**A3, 'st': .012, 'ev': 0}, P08={**A3, 'ev': -.38}, P09=A3, P16=dict(ev=.05, con=.14, sat=1.0, bloom=.10, st=.010), P17=A4, P18a=A4, P18g=A4, P19=A4, P20=dict(ev=.05, con=.16, sat=1.03, bloom=.12, st=.012), P18d={**A3, 'ev': -.1})
def look(n): return LOOK.get(n, A3)
# ───────── transiciones ─────────
AZ, LA, OR, BL = (.62, .80, 1.0), (.72, .66, 1.0), (1.0, .74, .42), (1.0, .97, .94)
FLASH = [(4.5, AZ, 1.6, .07), (7.5, AZ, .8, .06), (8.5, AZ, .6, .05), (9.25, AZ, .7, .05), (10.0, AZ, 3.2, .10), (15.0, AZ, 3.4, .12), (17.5, LA, .5, .08), (21.0, LA, 2.6, .10), (25.0, AZ, .5, .08), (33.0, LA, .55, .08), (34.25, LA, .22, .08), (37.5, LA, .9, .07), (38.5, LA, .30, .08), (40.0, LA, .45, .08), (54.0, OR, 6.0, .20), (57.0, OR, .8, .07), (58.5, LA, .9, .06), (59.0, LA, .7, .06), (59.5, BL, 1.6, .07), (60.0, AZ, .35, .05), (61.0, LA, 1.1, .06), (61.5, OR, 1.6, .08), (62.0, OR, 2.4, .13), (66.0, BL, 7.0, .26)]
# corte: (tipo, fuerza, ángulo)
MOVE = {2.5: ('barrido', .42, -PI / 2), 7.5: ('barrido', .60, 0), 8.5: ('zoom', .30, 0), 9.25: ('zoom', .45, 0), 17.5: ('zoom', .28, 0), 19.5: ('zoom', .40, .15), 21.0: ('zoom', .50, .5), 25.0: ('barrido', .30, -PI / 2), 29.5: ('barrido', .75, PI), 35.5: ('barrido', .75, PI), 38.5: ('zoom', .45, 0), 40.0: ('zoom', .60, .9), 57.0: ('barrido', .60, 0), 58.5: ('barrido', .55, PI / 2), 59.0: ('zoom', .40, .8), 59.5: ('zoom', .30, 0), 60.0: ('barrido', .50, PI), 61.0: ('zoom', .45, -.9), 61.5: ('barrido', .50, 0), 62.0: ('zoom', .35, 0)}
SWEEP = [(18.5, .9), (22.0, .8), (23.0, .8), (23.5, .7), (24.0, .8), (17.5, .6)]                     # barra de luz que cruza justo en el corte
ABERR = [(4.5, 1.0), (7.5, .8), (10.0, 1.2), (15.0, 1.6), (33.0, 1.1), (37.5, 1.6), (54.0, 1.2), (59.5, 1.4), (62.0, 1.0), (66.0, 1.5)]
SHAKE = [(4.5, .8), (6.5, .8), (7.5, .7), (8.5, .6), (10.0, .9), (15.0, 1.2), (21.0, .5), (25.0, .6), (33.0, .6), (37.5, 1.0), (54.0, 1.1), (57.0, .6), (58.5, .8), (59.5, .9), (61.0, .7), (62.0, 1.1), (64.0, .5), (66.0, .9)]   # sacudida de cámara en los golpes fuertes
MIX = {44.5: 7, 49.5: 8}                                                                            # fundidos (cuadros a cada lado)
def sm(x): x = min(1.0, max(0.0, x)); return x * x * (3 - 2 * x)
def buf(a): return oiio.ImageBuf(np.ascontiguousarray(a.astype(F)))
def aff(a, s=1.0, r=0.0, dx=0.0, dy=0.0, filt='triangle'):
    """Escala, giro y desplazamiento con bordes en espejo."""
    h, w = a.shape[:2]; cx, cy = w / 2, h / 2; c, n = math.cos(r) * s, math.sin(r) * s; M = (c, n, 0, -n, c, 0, cx - cx * c + cy * n + dx, cy - cx * n - cy * c + dy, 1); b = oiio.ImageBufAlgo.warp(buf(a), M, filtername=filt, wrap='mirror', roi=oiio.ROI(0, w, 0, h, 0, 1, 0, a.shape[2])); return np.asarray(b.get_pixels(oiio.FLOAT), F).reshape(h, w, a.shape[2])
def smear(a, s=0.0, r=0.0, dx=0.0, dy=0.0):
    """Desenfoque de movimiento de cámara: 2ⁿ copias a lo largo de la trayectoria, tan juntas que no se distinguen."""
    L = math.hypot(dx, dy) + (abs(s) + abs(r)) * math.hypot(*a.shape[:2]) / 2; n = max(1, min(8, math.ceil(math.log2(max(1, L / 1.6)))))
    if L < .7: return a
    for i in range(n): k = 2 ** i / 2 ** n; a = .5 * (a + aff(a, (1 + s) ** k, r * k, dx * k, dy * k))
    return a
_disc = {}
def defocus(a, rad):
    """Desenfoque de lente (disco) en luz lineal: los puntos se vuelven bokeh."""
    if rad < .8: return a
    h, w = a.shape[:2]; p = int(rad * 2) + 4; H, W_ = h + 2 * p, w + 2 * p; key = (H, W_, round(rad, 1))
    if key not in _disc:
        y, x = np.mgrid[0:H, 0:W_].astype(F); y = np.minimum(y, H - y); x = np.minimum(x, W_ - x); d = np.clip(rad + .5 - np.hypot(x, y), 0, 1); d *= 1 + .35 * np.clip(np.hypot(x, y) / rad, 0, 1) ** 4; _disc.clear(); _disc[key] = np.fft.rfft2(d / d.sum())
    q = np.pad(np.minimum(a, 30), ((p, p), (p, p), (0, 0)), 'reflect'); return np.fft.irfft2(np.fft.rfft2(q, axes=(0, 1)) * _disc[key][..., None], s=(H, W_), axes=(0, 1))[p:p + h, p:p + w].astype(F)
class Montaje:
    def __init__(s, fmt, final='pronto', origen=None):
        s.v = fmt == 'v'; s.fmt, s.final = fmt, final; s.W, s.H = (1080, 1920) if s.v else (3840, 2160); s.src = origen or os.path.join(ROOT, 'out', fmt); j = json.load(open(os.path.join(ROOT, 'tex/textos.json')))[fmt]; s.caps = [c for k, c in j.items() if not k.startswith('cta_') or c.get('final') == final]; s.im, s.vg, s.rad = {}, {}, {}; r = np.random.default_rng(7); k = .62 if s.v else .5
        g = r.standard_normal((int(s.H * k) + 160, int(s.W * k) + 160, 1)).astype(F); g = up(g, s.H + 200, s.W + 200)[..., 0]; g += r.standard_normal(g.shape).astype(F) * .45; s.gr = (g / g.std()).astype(np.float16)
    # ── imagen base ──
    def read(s, n, f):
        p = f'{s.src}/{n}/{f:05d}.exr'; return load(p)
    def seg(s, f): t = f / FPS + 1e-6; return next(x for x in SEG if x[1] <= t < x[2])
    def fit(s, a, like): return a if a.shape == like else resize(a, like[1], like[0])
    def base(s, f):
        n, t0, t1 = s.seg(f); t = f / FPS
        for c, k in MIX.items():
            i = f - round(c * FPS)
            if -k <= i < k:
                a = next(x[0] for x in SEG if abs(x[2] - c) < 1e-6); b = next(x[0] for x in SEG if abs(x[1] - c) < 1e-6); q = sm((i + k + .5) / (2 * k)); B = s.read(b, f); A = s.fit(s.read(a, f), B.shape); S = B.shape[0] / 1080
                if c == 44.5: A = defocus(A, 34 * S * sm((i + k) / (1.3 * k))); B = defocus(B, 30 * S * (1 - sm((i + k) / (2.0 * k))) ** 1.2)
                if c == 49.5: A = defocus(A, 16 * S * q)
                return A * (1 - q) + B * q, (b if q > .5 else a), q
        return (None if n is None else s.read(n, f)), n, None
    # ── un cuadro ──
    def frame(s, f, scale=1.0):
        t = f / FPS; W, H = int(s.W * scale), int(s.H * scale); a, n, _ = s.base(f)
        if a is None: return np.zeros((H, W, 3), F)
        h, w = a.shape[:2]
        for c, (kind, k, ang) in MOVE.items():
            i = f - round(c * FPS)
            if -4 <= i < 5:
                e = (.05, .16, .45, 1.0)[i + 4] if i < 0 else (.80, .42, .20, .09, .03)[i]
                if kind == 'barrido': L = k * w * (1.0 if abs(math.cos(ang)) > .5 else h / w); sg = 1 if i < 0 else -1; o = (.02, .07, .22, .62)[i + 4] if i < 0 else (.42, .16, .06, .02, 0)[i]; X, Y = math.cos(ang), math.sin(ang); a = aff(np.minimum(a, 4 + 20 * (1 - e) ** 6), 1, 0, sg * o * L * X, sg * o * L * Y); a = smear(smear(a, 0, 0, e * L * .34 * X, e * L * .34 * Y), 0, 0, e * L * .24 * X, e * L * .24 * Y)     # un rayo o un reflejo se estira suave, sin bordes duros
                else: a = smear(aff(a, 1 + k * e * (.55 if i < 0 else .22), ang * e * (.30 if i < 0 else -.22)), k * e * .55, ang * e * .35)
        sx = sy = sr = z = 0.0
        for c, amp in SHAKE:
            q = t - c
            if -1e-6 <= q < .75: e = amp * math.exp(-q / .16) * h; sx += e * .0075 * math.sin(q * 61 + c); sy += e * .0110 * math.cos(q * 73 + 2 * c); sr += amp * math.exp(-q / .16) * .0040 * math.sin(q * 47 + 3 * c); z += amp * math.exp(-q / .16) * .020
        if z > .0015: a = aff(a, 1 + z, sr, sx, sy)
        for c, amp in ABERR:
            q = t - c
            if -1e-6 <= q < .42: z = .0065 * amp * math.exp(-q / .10); a = np.concatenate([aff(a[..., :1], 1 + z), a[..., 1:2], aff(a[..., 2:], 1 - z * .8)], 2)
        for c, col, amp, tau in FLASH:
            q = t - c
            if -1e-6 <= q < tau * 7:            # la luz llena el cuadro y se recoge hacia el centro, sin velo gris
                e = amp * math.exp(-(q / tau) ** 1.15)
                if (h, w) not in s.rad: y, x = np.mgrid[0:h, 0:w].astype(F); s.rad[(h, w)] = (((x - w / 2) / (.5 * w)) ** 2 + ((y - h * .52) / (.5 * w)) ** 2)[..., None]
                R = .30 + .55 * min(e, 3); G = np.exp(-s.rad[(h, w)] / (R * R)); a = a * (1 + .75 * min(e, 3) * (.35 + .65 * G)) + np.array(col, F) * (.05 * min(e, 1.5) * G + max(0, e - 1.0) ** 1.3 * .42 * (.25 * min(1, e / 3) + G))
            elif -.09 < q < 0 and amp > 2: a = a * (1 + .4 * amp * (1 + q / .09))
        for c, amp in SWEEP:
            q = (f - round(c * FPS) + 4) / 8
            if 0 <= q <= 1.05: y, x = np.mgrid[0:h, 0:w].astype(F); u = (x + y * .35) / (w + h * .35) - (-.15 + 1.3 * q); e = amp * math.sin(PI * min(1, q)) ** .8; a = a * (1 + np.exp(-(u / .16) ** 2) * 1.6 * e)[..., None] + (np.exp(-(u / .10) ** 2) * .11 + np.exp(-(u / .30) ** 2) * .035)[..., None] * np.array((.62, .74, 1.0), F) * e
        if (h, w) not in s.vg: s.vg[(h, w)] = vignette(h, w, .30)
        k = look(n); st = k.get('st', 0); a = finish(a, k['ev'], k['bloom'], st, k['con'], k['sat'], k.get('lift', (0, 0, 0)), k.get('gain', (1, 1, 1)), s.vg[(h, w)])
        if w < W: a = a + (a - blur3(a)) * .34                                                       # nitidez leve antes de ampliar
        o = resize(a, W, H, 'lanczos3') if (w, h) != (W, H) else a
        k = sm(t / .7) * (1 - sm((t - 74.25) / .7))
        if k < 1: o *= k
        s.texts(o, t, scale); s.bars(o, t, scale); r = np.random.default_rng(f); y, x = r.integers(0, 190, 2); p = 2 if scale == .5 else 1; g = s.gr[y:y + H * p:p, x:x + W * p:p].astype(F); l = np.clip(o[..., 1], 0, 1); g *= (.0085 + .030 * l * (1 - l)) * {1: 1, .5: .8}.get(scale, .35); o += g[..., None]; return np.clip(o, 0, 1, out=o)
    def bars(s, o, t, k):
        """Franjas 2,39:1 en la tormenta y en «Respira.»; se abren de golpe con la música."""
        if s.v: return
        m = (o.shape[0] - o.shape[1] / 2.39) / 2; e = 1.0 if t < 15 else math.exp(-(t - 15) / .10) if t < 49.5 else sm((t - 49.6) / 1.5) if t < 54 else math.exp(-(t - 54) / .09); b = int(round(m * e))
        if b > 0: o[:b] = 0; o[-b:] = 0
    # ── textos ──
    def cap(s, it, px):
        if it['file'] not in s.im:
            b = oiio.ImageInput.open(os.path.join(ROOT, 'tex', it['file'])); a = np.asarray(b.read_image(0, 0, 0, 4, 'float'), F); b.close(); c = a[..., :3] * a[..., 3:]; r = np.concatenate([c, a[..., 3:]], 2)
            def g(x, sg): y = np.fft.fftfreq(x.shape[0])[:, None]; q = np.fft.rfftfreq(x.shape[1])[None]; return np.fft.irfft2(np.fft.rfft2(x, axes=(0, 1)) * np.exp(-2 * (PI * sg) ** 2 * (y * y + q * q))[..., None], s=x.shape[:2], axes=(0, 1)).astype(F)
            s.im[it['file']] = [r] + [g(r, px * q) for q in (.018, .045, .10)] + [g(r[..., 3:], px * .13)]
        return s.im[it['file']]
    def texts(s, o, t, scale):
        for c in s.caps:
            if not c['t0'] - .01 <= t < c['t1'] + .02: continue
            px, word = c['px'], c.get('palabras')
            if c.get('velo'):                                   # el fondo se oscurece un poco detrás del texto
                e = c['velo'] * sm((t - c['t0']) / .4) * (1 - sm((t - c['t1'] + .3) / .3)); x0, y0 = min(i['x'] for i in c['items']), min(i['y'] for i in c['items']); x1, y1 = max(i['x'] + i['w'] for i in c['items']), max(i['y'] + i['h'] for i in c['items']); H, W = o.shape[:2]
                y, x = (np.arange(H, dtype=F) / scale - (y0 + y1) / 2) / ((y1 - y0) * .75), (np.arange(W, dtype=F) / scale - (x0 + x1) / 2) / ((x1 - x0) * .72); o *= 1 - e * (np.exp(-y ** 4)[:, None] * np.exp(-x ** 4)[None])[..., None]
            for it in c['items']:
                q = t - it['t'] + .5 / FPS
                if q <= 0: continue
                D = .16 if word else .62; k = 1 - (1 - min(1, q / D)) ** 3; al = sm(q / (.10 if word else .34)); bl = 3 * (1 - k); dy = (1 - k) * px * (.10 if word else .30); u = max(0, (t - (c['t1'] - .26)) / .26)
                if u > 0: al *= 1 - sm(u); bl = max(bl, 2.4 * u); dy -= px * .10 * u * u
                if word: al *= .80 + .20 * math.exp(-max(0, q - .18) / .18)
                L = s.cap(it, px); i = min(2, int(bl)); m = L[i] + (L[min(3, i + 1)] - L[i]) * (bl - i); sh = L[4]
                if scale != 1: hh, ww = max(1, round(m.shape[0] * scale)), max(1, round(m.shape[1] * scale)); m, sh = resize(m, ww, hh, 'box'), resize(sh, ww, hh, 'box')
                x0, y0 = int(round(it['x'] * scale)), int(math.floor((it['y'] + dy) * scale)); fy = (it['y'] + dy) * scale - y0
                if fy > .02 and al < 1 or dy: m = np.concatenate([m * (1 - fy), np.zeros_like(m[:1])]) + np.concatenate([np.zeros_like(m[:1]), m * fy]); sh = np.concatenate([sh, sh[-1:]])
                a, b = max(0, y0), min(o.shape[0], y0 + m.shape[0]); d, e = max(0, x0), min(o.shape[1], x0 + m.shape[1])
                if a >= b or d >= e: continue
                m, sh = m[a - y0:b - y0, d - x0:e - x0], sh[a - y0:b - y0, d - x0:e - x0]; R = o[a:b, d:e]; R *= 1 - .42 * al * np.clip(sh, 0, 1); R *= 1 - m[..., 3:] * al; R += m[..., :3] * al
                if 'final' in c and 70.2 < t < 71.2: z = (np.arange(d, e) - x0) / m.shape[1] - (t - 70.2) * 1.5 + .2; R -= (np.exp(-(z / .10) ** 2)[None, :, None] * m[..., 3:] * np.array((.30, .22, .0), F)) * (R > .8)
def completo(fmt, f0, f1):
    """¿Están en el disco todos los cuadros que usa este tramo, fundidos incluidos?"""
    def hay(n, f): return n is None or os.path.exists(f'{ROOT}/out/{fmt}/{n}/{f:05d}.exr')
    for f in range(f0, f1):
        t = f / FPS + 1e-6; n = next(x[0] for x in SEG if x[1] <= t < x[2])
        if not hay(n, f): return False
        for c, k in MIX.items():
            if -k <= f - round(c * FPS) < k and not all(hay(x[0], f) for x in SEG if abs(x[2] - c) < 1e-6 or abs(x[1] - c) < 1e-6): return False
    return True
def worker(a):
    fmt, final, f0, f1, out, sc = a; M = Montaje(fmt, final); br = (18, '80M') if fmt == 'h' and sc == 1 else (16, '30M')
    p = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{int(M.W * sc)}x{int(M.H * sc)}', '-r', str(FPS), '-i', '-', '-vf', 'scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd,format=yuv420p', '-c:v', 'libx264', '-preset', 'fast', '-crf', str(br[0]), '-maxrate', br[1], '-bufsize', '120M', '-threads', '4', '-x264-params', 'keyint=48:colorprim=bt709:transfer=bt709:colormatrix=bt709', out + '.tmp.mp4'], stdin=subprocess.PIPE); t = time.time()
    for f in range(f0, f1): p.stdin.write((M.frame(f, sc) * 255 + .5).astype(np.uint8).tobytes())
    p.stdin.close(); assert p.wait() == 0; os.replace(out + '.tmp.mp4', out); print(f'tramo {f0}–{f1} listo en {time.time() - t:.0f} s', flush=True)
if __name__ == '__main__':
    a = sys.argv[1:]; opt = {x[2:]: a[i + 1] for i, x in enumerate(a) if x.startswith('--') and i + 1 < len(a)}; fmt = a[0]; final = a[1] if len(a) > 1 and not a[1].startswith('--') else 'pronto'
    if 'cuadros' in opt:
        M = Montaje(fmt, final, opt.get('origen')); sc = float(opt.get('escala', .25)); im = [M.frame(int(round(float(x) * FPS)), sc) for x in opt['cuadros'].split(',')]; c = int(opt.get('columnas', 3)); h, w = im[0].shape[:2]; r = -(-len(im) // c); S = np.full((r * (h + 4), c * (w + 4), 3), .25, F)
        for i, x in enumerate(im): y, z = divmod(i, c); S[y * (h + 4):y * (h + 4) + h, z * (w + 4):z * (w + 4) + w] = x
        write(opt['hoja'], S); sys.exit()
    import multiprocessing as mp
    sc = .5 if 'mitad' in opt else 1; d = f'{ROOT}/out/tramos/{fmt}{"1080" if sc < 1 else ""}'; os.makedirs(d, exist_ok=True); STEP, FIN = 60, 1620; J, L = [], []                       # desde 67,5 s cada final va aparte
    for f0 in range(0, TOTAL, STEP): o = f'{d}/{f0:05d}{"-" + final if f0 >= FIN else ""}.mp4'; L.append(o); os.path.exists(o) or J.append((fmt, final, f0, f0 + STEP, o, sc))
    if '--listos' in a: J = [j for j in J if completo(fmt, j[2], j[3])]
    if J:
        with mp.get_context('spawn').Pool(int(opt.get('procesos', 3)), maxtasksperchild=4) as P: list(P.imap_unordered(worker, J))
    if (n := sum(not os.path.exists(o) for o in L)): sys.exit(f'faltan {n} de {len(L)} tramos')
    open(f'{d}/lista.txt', 'w').write(''.join(f"file '{os.path.abspath(x)}'\n" for x in L)); suf = '-pronto' if final == 'pronto' else ''; out = f'{ROOT}/out/focus-trailer-3-{"vertical" if fmt == "v" else "1080" if sc < 1 else "4k"}{suf}.mp4'
    subprocess.check_call(['ffmpeg', '-v', 'error', '-y', '-f', 'concat', '-safe', '0', '-i', f'{d}/lista.txt', '-i', f'{ROOT}/out/musica.wav', '-map', '0:v', '-map', '1:a', '-c:v', 'copy', '-c:a', 'aac', '-b:a', '320k', '-movflags', '+faststart', '-metadata', 'title=Focus', out]); print('listo:', os.path.abspath(out), os.path.getsize(out) // 1048576, 'MB')
