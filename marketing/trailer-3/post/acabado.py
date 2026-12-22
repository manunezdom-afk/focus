"""Revelado: de luz lineal a imagen de cine (brillo de lente, hombro suave, color, viñeta y grano)."""
import numpy as np, OpenImageIO as oiio
F = np.float32

def load(p):
    b = oiio.ImageInput.open(p)
    if b is None: raise FileNotFoundError(p)
    a = b.read_image(0, 0, 0, 3, 'float'); b.close(); a = np.asarray(a, F); return np.nan_to_num(a, nan=0, posinf=60, neginf=0).clip(0, 60)
def resize(a, w, h, filt='lanczos3'):
    if a.shape[1] == w and a.shape[0] == h: return a
    s = oiio.ImageBuf(np.ascontiguousarray(a)); return np.asarray(oiio.ImageBufAlgo.resize(s, filtername=filt, roi=oiio.ROI(0, w, 0, h, 0, 1, 0, a.shape[2])).get_pixels(oiio.FLOAT), F).reshape(h, w, a.shape[2])
def half(a):
    h, w = a.shape[0] // 2 * 2, a.shape[1] // 2 * 2; a = a[:h, :w]; return (a[::2, ::2] + a[1::2, ::2] + a[::2, 1::2] + a[1::2, 1::2]) * .25
def blur3(a):
    p = np.pad(a, ((2, 2), (0, 0), (0, 0)), 'edge'); a = (p[:-4] + 4 * p[1:-3] + 6 * p[2:-2] + 4 * p[3:-1] + p[4:]) / 16
    p = np.pad(a, ((0, 0), (2, 2), (0, 0)), 'edge'); return (p[:, :-4] + 4 * p[:, 1:-3] + 6 * p[:, 2:-2] + 4 * p[:, 3:-1] + p[:, 4:]) / 16
def up(a, h, w):
    y = (np.arange(h) + .5) * a.shape[0] / h - .5; x = (np.arange(w) + .5) * a.shape[1] / w - .5
    y0 = np.clip(np.floor(y).astype(int), 0, a.shape[0] - 1); y1 = np.minimum(y0 + 1, a.shape[0] - 1); x0 = np.clip(np.floor(x).astype(int), 0, a.shape[1] - 1); x1 = np.minimum(x0 + 1, a.shape[1] - 1)
    fy = np.clip(y - y0, 0, 1)[:, None, None].astype(F); fx = np.clip(x - x0, 0, 1)[None, :, None].astype(F); r = a[y0] * (1 - fy) + a[y1] * fy; return r[:, x0] * (1 - fx) + r[:, x1] * fx
def glow(a, k=.10, levels=6, tint=(1.0, .98, 1.06), thr=.0):
    """Difusión de lente: reparte un poco de luz en halos cada vez más anchos."""
    s = np.minimum(a, 24); s = np.maximum(s - thr, 0) if thr else s; pyr = []; q = s
    for _ in range(levels):
        q = blur3(half(q)); pyr.append(q)
        if min(q.shape[:2]) < 10: break
    acc = pyr[-1]
    for p in reversed(pyr[:-1]): acc = up(blur3(acc), *p.shape[:2]) * .92 + p
    acc = up(acc, *a.shape[:2]) / len(pyr); return a * (1 - k * .5) + acc * k * np.array(tint, F)
def streak(a, k=.05, thr=2.0, length=5, tint=(.45, .62, 1.0)):
    """Destello anamórfico horizontal sobre las luces fuertes."""
    s = np.maximum(a.max(2, keepdims=True) - thr, 0); s = np.minimum(s, 20)
    if s.max() <= 0: return a
    q = half(half(s)); w = q.shape[1]; f = np.fft.rfft(np.pad(q[:, :, 0], ((0, 0), (w // 2, w // 2)), 'constant'), axis=1); n = 2 * (w // 2) + w; x = np.minimum(np.arange(n), n - np.arange(n)); ker = np.exp(-x / (w * .07 * length / 5)); ker /= ker.sum()
    r = np.fft.irfft(f * np.fft.rfft(ker)[None], n=n, axis=1)[:, w // 2: w // 2 + w, None]; return a + up(blur3(r.astype(F)), *a.shape[:2]) * np.array(tint, F) * k * 14
def shoulder(a, p=.62):
    r = 1 - p; hi = p + r * (1 - np.exp(-np.maximum(a - p, 0) / r)); y = np.where(a > p, hi, a)
    m = a.max(2, keepdims=True); w = np.clip((m - 1.0) / 6.0, 0, 1) ** .8 * .55; L = y.max(2, keepdims=True); return y * (1 - w) + L * w
def srgb(a): a = np.clip(a, 0, 1); return np.where(a <= .0031308, a * 12.92, 1.055 * np.power(np.maximum(a, 1e-8), 1 / 2.4) - .055).astype(F)
def lin(a): return np.where(a <= .04045, a / 12.92, ((a + .055) / 1.055) ** 2.4).astype(F)
def vignette(h, w, k=.30):
    y, x = np.mgrid[0:h, 0:w].astype(F); r = np.hypot((x / w - .5) * 1.0, (y / h - .5) * .9) / .67; return (1 - k * np.clip(r, 0, 1.2) ** 2.6)[..., None]
def grade(a, con=.12, sat=1.0, lift=(0, 0, 0), gain=(1, 1, 1)):
    a = a * np.array(gain, F) + np.array(lift, F) * (1 - a); s = a * a * (3 - 2 * a); a = a + (s - a) * con; l = (a @ np.array([.2126, .7152, .0722], F))[..., None]; return np.clip(l + (a - l) * sat, 0, 1)
def grain(h, w, rng, k=.018):
    g = rng.standard_normal((h // 2 + 1, w // 2 + 1, 1)).astype(F); g = up(g, h, w) * 1.3 + rng.standard_normal((h, w, 1)).astype(F) * .55; return g * k
def finish(a, ev=0.0, bloom=.10, st=.03, con=.12, sat=1.04, lift=(0, 0, 0), gain=(1, 1, 1), vig=None):
    a = a * (2.0 ** ev); a = streak(a, st) if st else a; a = glow(a, bloom) if bloom else a
    if vig is not None: a = a * vig
    return grade(srgb(shoulder(a)), con, sat, lift, gain)
def write(p, a, q=92):
    a8 = (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8); o = oiio.ImageOutput.create(p); s = oiio.ImageSpec(a.shape[1], a.shape[0], a.shape[2], 'uint8')
    if p.endswith('jpg'): s.attribute('Compression', f'jpeg:{q}')
    o.open(p, s); o.write_image(a8); o.close()
