"""Orquesta sintetizada con numpy: cuerdas, metales, coro, tambores, golpes y efectos.
Nada de muestras ni licencias de terceros. Las secciones usan «PADsynth»: cada armónico es una banda
estrecha con fases al azar, que es como suena un grupo de personas tocando la misma nota."""
import zlib
import numpy as np

SR = 48000; PI = np.pi; TAU = 2 * PI
rng = np.random.default_rng(33)
def T(d): return np.arange(int(round(d * SR))) / SR
def hz(m): return 440.0 * 2 ** ((np.asarray(m, float) - 69) / 12)
def sm(x): x = np.clip(x, 0, 1); return x * x * (3 - 2 * x)
def st(x): return x if x.ndim == 2 else np.stack([x, x], 1)
def nz(d, ch=1): n = int(round(d * SR)); return rng.standard_normal((n, ch) if ch > 1 else n)
def norm(x, p=1.0): return x * (p / (np.abs(x).max() + 1e-9))
def seq(*pts):
    """Curva por tramos con suavizado: seq((t, v), …) → función."""
    a = np.array(pts, float); return lambda t: np.interp(t, a[:, 0], a[:, 1])

def flen(n):
    """Largo cómodo para la FFT (2ᵃ·3ᵇ·5ᶜ)."""
    best = 1 << int(np.ceil(np.log2(n)))
    for a in (1, 3, 5, 9, 15, 25, 27, 45, 75, 81, 125, 135): k = a << max(0, int(np.ceil(np.log2(n / a)))); best = k if n <= k < best else best
    return best
# ───────── filtros ─────────
def filt(x, lo=None, hi=None, order=3):
    n = len(x); m = flen(n + 4096); X = np.fft.rfft(x, m, axis=0); w = np.fft.rfftfreq(m, 1 / SR) + 1e-6; H = np.ones_like(w)
    if hi: H /= np.sqrt(1 + (w / hi) ** (2 * order))
    if lo: H /= np.sqrt(1 + (lo / w) ** (2 * order))
    return np.fft.irfft(X * (H[:, None] if x.ndim == 2 else H), m, axis=0)[:n]
def sweep(x, cuts, width=None, order=3):
    """Filtro en movimiento: funde entre versiones fijas. Con «width» es pasabanda (en octavas)."""
    n, k = len(x), len(cuts); pos = np.linspace(0, k - 1, n); out = np.zeros_like(x)
    for i, c in enumerate(cuts):
        w = np.clip(1 - np.abs(pos - i), 0, 1); y = filt(x, lo=c / 2 ** (width / 2) if width else None, hi=c * (2 ** (width / 2) if width else 1), order=order); out += y * (w[:, None] if x.ndim == 2 else w)
    return out
def env(d, a=.01, r=.2, hold=None, k=4.0):
    """Ataque suave, sostén y salida exponencial."""
    t = T(d); h = d - a - r if hold is None else hold; e = sm(t / max(a, 1e-4)); q = t - a - h; return e * np.where(q > 0, np.exp(-np.maximum(q, 0) / max(r, 1e-4) * k), 1) * sm((d - t) / .012)

# ───────── tablas de sección ─────────
NT = 1 << 17; FR = np.fft.rfftfreq(NT, 1 / SR); DF = SR / NT; _tab = {}
def res(f, c, b): return 1 / (1 + ((f - c) / b) ** 2)
def table(key, m, amp, bw=26.0, bws=1.0, seed=0, width=1.1, fmax=15000):
    k = (key, round(float(m), 3), seed)
    if k in _tab: return _tab[k]
    r = np.random.default_rng(zlib.crc32(f'{seed}/{m:.3f}'.encode())); f0 = float(hz(m)); h = np.arange(1, max(2, int(fmax / f0)) + 1); A = amp(f0 * h, h); S = np.zeros(len(FR)); ph = r.uniform(0, TAU, len(FR)); dl = r.normal(size=len(FR)) * width
    for a, n in zip(A, h):
        if a < 1e-5: continue
        fc = f0 * n; sg = max((2 ** (bw / 1200) - 1) * f0 * n ** bws / 2, DF * 1.2); i0, i1 = max(int((fc - 4 * sg) / DF), 1), min(int((fc + 4 * sg) / DF) + 2, len(FR) - 1)
        if i1 > i0: g = np.exp(-((FR[i0:i1] - fc) / sg) ** 2); S[i0:i1] += a * g / np.sqrt((g * g).sum())
    x = np.stack([np.fft.irfft(S * np.exp(1j * ph), NT), np.fft.irfft(S * np.exp(1j * (ph + dl)), NT)], 1); _tab[k] = (x / x.std()).astype(np.float32); return _tab[k]
def cut(tab, n, off): return tab[(off + np.arange(n)) % NT].astype(np.float64)

def a_str(c=5200): return lambda f, h: h ** -.9 * (1 + .9 * res(f, 290, 90) + .7 * res(f, 480, 160) + .5 * res(f, 1200, 500) + .9 * res(f, 2800, 900)) / np.sqrt(1 + (f / c) ** 6)
def strings(m, d, v=1.0, a=.14, r=.30, trem=0.0, shape=None, dark=False):
    n = int((d + r) * SR); off = int(rng.integers(NT)); x = cut(table('str' + 'd' * dark, m, a_str(1900 if dark else 5200), 27, seed=1), n, off); t = np.arange(n) / SR; e = sm(t / a) * np.where(t > d, np.exp(-(t - d) / r * 4), 1)
    if shape is not None: e = e * shape(t / d)
    if trem: e = e * (1 - trem * (.5 + .5 * np.sin(TAU * 13.5 * t + 1.7 * np.sin(TAU * .9 * t) + rng.uniform(0, TAU))))
    return x * e[:, None] * v * .1
def spicc(m, v=1.0, tau=.085, d=.36):
    """Arco corto: cuerpo oscuro, brillo que muere antes y el roce del arco."""
    n = int(d * SR); t = np.arange(n) / SR; off = int(rng.integers(NT)); a = cut(table('strd', m, a_str(1900), 27, seed=1), n, off); b = cut(table('str', m, a_str(), 27, seed=1), n, off); k = int(.06 * SR); a /= a[:k].std() + 1e-6; b /= b[:k].std() + 1e-6
    x = a * np.exp(-t / tau)[:, None] * .75 + b * np.exp(-t / (tau * .6))[:, None] * (.35 + .55 * v); x *= sm(t / .006)[:, None]; q = filt(nz(.05), 1600, 6500, 2) * np.exp(-T(.05) / .012); x[:len(q)] += q[:, None] * .16 * v; return x * v * .16

def a_br(c): return lambda f, h: h ** -.30 * (1 + 1.3 * res(f, 520, 220) + .8 * res(f, 1250, 450) + .35 * res(f, 2400, 700)) / np.sqrt(1 + (f / c) ** 5)
def brass(m, d, v=1.0, a=.07, r=.28, shape=None, top=1.0, seed=2, bw=12):
    """Metales: el brillo crece con la fuerza, como en un trombón de verdad."""
    n = int((d + r) * SR); t = np.arange(n) / SR; off = int(rng.integers(NT)); C = [cut(table(f'br{c}', m, a_br(c), bw, .9, seed), n, off) for c in (620, 1500, 4300)]; e = sm(t / a) * np.where(t > d, np.exp(-(t - d) / r * 4), 1) * (.80 + .20 * np.exp(-t / .22))
    if shape is not None: e = e * shape(t / d)
    b = np.clip((e * v) ** 1.25 * top + .22 * v * np.exp(-((t - a) / .05) ** 2), 0, 1); w1 = np.clip(1 - np.abs(b * 2 - 1), 0, 1); w0, w2 = np.clip(1 - 2 * b, 0, 1), np.clip(2 * b - 1, 0, 1); return (C[0] * w0[:, None] + C[1] * w1[:, None] + C[2] * w2[:, None]) * (e * v)[:, None] * .11

VOW = {'a': ((700, 110, 1), (1150, 130, .60), (2700, 220, .24), (3400, 260, .17), (4600, 420, .07)), 'o': ((430, 90, 1), (800, 110, .50), (2600, 200, .09), (3300, 260, .07)), 'u': ((330, 80, 1), (700, 90, .20), (2500, 200, .03)), 'e': ((500, 90, 1), (1750, 150, .36), (2550, 200, .26), (3500, 300, .10)), 'i': ((300, 70, 1), (2250, 180, .30), (3000, 220, .24), (3700, 300, .10))}
def a_ch(v, k=1.0): return lambda f, h: sum(g * res(f, c * k, b * k) for c, b, g in VOW[v]) * (f / 200) ** -.30 + .004
def choir(m, d, v=1.0, vow='a', vow0=None, a=.22, r=.55, shape=None, seed=3, bw=34, air=.05):
    n = int((d + r) * SR); t = np.arange(n) / SR; off = int(rng.integers(NT)); k = 1.14 if m > 69 else 1.0; x = cut(table('ch' + vow, m, a_ch(vow, k), bw, seed=seed), n, off)
    if vow0: y = cut(table('ch' + vow0, m, a_ch(vow0, k), bw, seed=seed), n, off); q = sm(t / d * 1.15)[:, None]; x = y * (1 - q) + x * q
    e = sm(t / a) * np.where(t > d, np.exp(-(t - d) / r * 4), 1)
    if shape is not None: e = e * shape(t / d)
    if air: b = nz(n / SR, 2); x = x + sum(filt(b, c * .85, c * 1.18, 2) * g for c, _, g in VOW[vow][:3]) * air * 9
    return x * e[:, None] * v * .1

# ───────── percusión ─────────
def drum(f0, d=1.2, hard=1.0, tau=.55, bend=.55):
    t = T(d); ph = TAU * np.cumsum(f0 * (1 + bend * np.exp(-t / .024))) / SR; x = 0
    for q, a, k in ((1, 1, 1), (1.593, .50, .55), (2.135, .34, .42), (2.295, .28, .36), (2.653, .22, .30), (2.917, .18, .25), (3.5, .12, .18)): x = x + a * np.exp(-t / (tau * k)) * np.sin(ph * q * (1 + .004 * rng.normal()) + rng.uniform(0, 1))
    x = np.tanh(1.6 * x) + hard * (filt(nz(d), 350, 4200, 2) * np.exp(-t / .010) * 1.5 + filt(nz(d), 90, 650, 2) * np.exp(-t / .055) * .9); return x * sm(t / .0012) * sm((d - t) / .05)
_bank = {}
def bank(name, make, n=5):
    if name not in _bank: _bank[name] = [make() for _ in range(n)]
    return _bank[name][int(rng.integers(n))]
def ensemble(f0, k, spread, d, hard, tau):
    """Varios tambores casi a la vez: cada uno afinado y ubicado distinto."""
    n = int((d + .05) * SR); o = np.zeros((n, 2))
    for i in range(k): x = drum(f0 * 2 ** (rng.normal() * .05), d, hard * rng.uniform(.6, 1.2), tau * rng.uniform(.8, 1.2)) * rng.uniform(.6, 1); j = int(abs(rng.normal()) * spread * SR); p = (rng.uniform(-.8, .8) + 1) * PI / 4; o[j:j + len(x)] += np.stack([x * np.cos(p), x * np.sin(p)], 1)[:n - j]
    return norm(np.tanh(o * .5))
def taiko(v=1.0): return bank('taiko', lambda: ensemble(73.4, 6, .007, 1.4, 1.35, .46)) * v
def taikom(v=1.0): return bank('taikom', lambda: ensemble(87.3, 5, .006, .9, 1.1, .34)) * v
def tom(v=1.0): return bank('tom', lambda: ensemble(146.8, 4, .005, .6, 1.3, .20)) * v
def snare(v=1.0):
    def mk(): d = .9; t = T(d); x = np.stack([filt(nz(d), 900, 11000, 2) * np.exp(-t / .11) + filt(nz(d), 180, 900, 2) * np.exp(-t / .07) * 1.3 for _ in (0, 1)], 1); return norm(np.tanh(1.5 * (x + (np.sin(TAU * np.cumsum(174.6 * (1 + .4 * np.exp(-t / .012))) / SR) * np.exp(-t / .09) * 1.3)[:, None])))
    return bank('snare', mk) * v
def kick(v=1.0):
    def mk(): d = .55; t = T(d); return st(norm(np.tanh(2.2 * np.sin(TAU * np.cumsum(46 + 150 * np.exp(-t / .020) + 300 * np.exp(-t / .004)) / SR) * np.exp(-t / .19)) + filt(nz(d), 2500, 9000) * np.exp(-t / .004) * .35))
    return bank('kick', mk, 1) * v
def hat(v=1.0, tau=.022):
    def mk(): d = .16; t = T(d); return norm(filt(nz(d, 2), 6500, 15000, 2) * np.exp(-t / tau)[:, None])
    return bank(f'hat{tau}', mk) * v
def cym(d=4.0, v=1.0, tau=1.1):
    t = T(d); x = filt(nz(d, 2), 3600, 16000, 2) * (np.exp(-t / tau) * .8 + np.exp(-t / .09))[:, None]; f = np.exp(rng.uniform(np.log(1900), np.log(12500), 70))
    for q in f: x += np.stack([np.sin(TAU * q * t + rng.uniform(0, 6)), np.sin(TAU * q * 1.0006 * t + rng.uniform(0, 6))], 1) * (np.exp(-t / (tau * rng.uniform(.5, 1.6))) * .085)[:, None]
    return norm(x * sm(t / .003)[:, None] * sm((d - t) / .2)[:, None]) * v
def rcym(d=1.5, v=1.0): return cym(d, v, d * .42)[::-1].copy()
def boom(d=3.0, f1=34, f2=120, tau=.9, drive=1.8): t = T(d); return norm(np.tanh(drive * np.sin(TAU * np.cumsum(f1 + (f2 - f1) * np.exp(-t / .055)) / SR) * np.exp(-t / tau) * sm(t / .002))) * sm((d - t) / .1)
def metal(f0=170, d=2.4, v=1.0, tau=.8):
    t = T(d); x = np.zeros((len(t), 2))
    for i, q in enumerate((1, 1.483, 1.932, 2.546, 2.63, 3.147, 3.9, 4.51, 5.44, 6.72, 8.3, 9.9)): a = .9 ** i * np.exp(-t / (tau / (1 + .28 * i))); x += np.stack([a * np.sin(TAU * f0 * q * t + rng.uniform(0, 6)), a * np.sin(TAU * f0 * q * 1.0015 * t + rng.uniform(0, 6))], 1)
    return norm(np.tanh(x * .5) + filt(nz(d, 2), 2000, 9000) * np.exp(-t / .02)[:, None] * .5) * v
def crack(d=1.6, tau=.10, lo=400, hi=7000): t = T(d); return norm(np.tanh(1.4 * filt(nz(d, 2), lo, hi, 2) * (np.exp(-t / tau) + .18 * np.exp(-t / (tau * 5)))[:, None]) * sm(t / .001)[:, None])
def debris(d=1.4, rate=260, tau=.35, lo=1800, hi=9000):
    n = int(d * SR); x = np.zeros((n, 2)); k = rng.poisson(rate * d); p = (rng.exponential(tau, k) * SR).astype(int); p = p[p < n]; x[p, rng.integers(0, 2, len(p))] = rng.normal(size=len(p)) * np.exp(-p / SR / tau * .5); return norm(filt(x, lo, hi, 2))
def thunder(d=4.0, near=1.0):
    t = T(d); s = np.zeros(len(t)); k = rng.exponential(.10, 90); k = k[k < 1.1]; s[(k * SR).astype(int)] = rng.uniform(.3, 1, len(k)) * np.exp(-k / .5); g = np.fft.irfft(np.fft.rfft(s, 2 * len(s)) * np.fft.rfft(np.exp(-t / .03), 2 * len(s)))[:len(s)]
    c = np.stack([sweep(nz(d), [7000, 3200, 1100, 420, 260, 200], order=2) for _ in (0, 1)], 1) * g[:, None]; r = filt(nz(d, 2), 26, 150, 2) * (np.interp(t, np.linspace(0, d, 26), np.abs(rng.normal(size=26)) + .35) * np.exp(-t / (d * .34)) * sm(t / .05))[:, None]; return norm(norm(c) * near + norm(r) * .85)

# ───────── golpes grandes ─────────
def braam(root, d=3.6, v=1.0, fifth=True, tau=1.25, top=1.0, third=None):
    """El bramido de tráiler: metales graves a todo pulmón, saturados, con gruñido y subgrave."""
    n = int(d * SR); t = np.arange(n) / SR; off = int(rng.integers(NT)); N = [(root, .8), (root + 12, 1.0), (root + 12.07, .7), (root + 24, .55), (root + 23.94, .4)] + ([(root + 19, .55), (root + 31, .22)] if fifth else []) + ([(root + 24 + third, .30)] if third else []); lay = []
    for c in (620, 1500, 4300): x = sum(cut(table(f'br{c}', m, a_br(c), 9, .9, 4), n, off + 977 * i) * w for i, (m, w) in enumerate(N)); lay.append(x)
    b = np.exp(-t / (tau * .55)) * top; w2, w1, w0 = np.clip(2 * b - 1, 0, 1), np.clip(1 - np.abs(2 * b - 1), 0, 1), np.clip(1 - 2 * b, 0, 1); x = lay[0] * w0[:, None] + lay[1] * w1[:, None] + lay[2] * w2[:, None]
    x = np.tanh(x * .95) * (1 + .30 * np.sin(TAU * 25 * t + 2 * np.sin(TAU * 3 * t)) * np.exp(-t / .7))[:, None]; e = sm(t / .018) * (np.exp(-np.maximum(t - .28, 0) / tau)) * sm((d - t) / .15); x = x * e[:, None]; f = float(hz(root)); sub = np.sin(TAU * f * t) * np.exp(-t / (tau * .9)) * sm(t / .01); return norm(x + sub[:, None] * .9) * v

# ───────── aire, subidas y barridos ─────────
def whoosh(d=.8, peak=.55, lo=250, hi=4200, v=1.0, p0=-.7, p1=.7, width=1.6):
    t = T(d); q = t / d; e = np.where(q < peak, (q / peak) ** 2.4, np.exp(-(q - peak) / (1 - peak) * 3.6)); c = [lo * (hi / lo) ** (1 - abs(x - peak) / max(peak, 1 - peak)) for x in np.linspace(0, 1, 9)]; x = sweep(nz(d), c, width, 2) * e; p = (p0 + (p1 - p0) * sm(q) + 1) * PI / 4; return norm(np.stack([x * np.cos(p), x * np.sin(p)], 1) * sm((d - t) / .02)[:, None]) * v
def riser(d=2.0, v=1.0, f0=110, f1=880, lo=300, hi=9000, pw=2.4):
    """Sube el ruido, sube la nota y el temblor se acelera; termina en seco."""
    t = T(d); q = t / d; e = q ** pw; a = np.stack([sweep(nz(d), np.geomspace(lo, hi, 10), 1.8, 2) for _ in (0, 1)], 1); a = norm(a) * .75; s = np.zeros((len(t), 2))
    for k in range(6): ph = np.cumsum(f0 * (f1 / f0) ** (q ** 1.25) * 2 ** (rng.normal() * .012) * (1, 2)[k % 2]) / SR + rng.uniform(); w = 2 * (ph % 1) - 1; s[:, k % 2] += w; s[:, 1 - k % 2] += w * .4
    s = norm(sweep(s, np.geomspace(500, 7000, 7), order=2)) * .55; g = 1 - .45 * (.5 + .5 * np.sin(TAU * np.cumsum(4 + 20 * q ** 2) / SR)); return norm((a + s * g[:, None]) * e[:, None] * sm((d - t) / .006)[:, None]) * v
def noise(d, lo, hi, e, move=0.0, ch=2):
    t = T(d); x = filt(nz(d, ch), lo, hi, 2); x /= x.std(); w = e(t) if callable(e) else e
    if move: w = w * (1 - move + move * np.interp(t, np.linspace(0, d, max(4, int(d * 7))), rng.uniform(0, 1.6, max(4, int(d * 7)))))
    return x * w[:, None] * .1
def crackle(d, rate, lo=1500, hi=9000, dec=.004):
    """Granitos: papel que se arruga, chispas."""
    n = int(d * SR); t = np.arange(n) / SR; r = rate(t) if callable(rate) else np.full(n, float(rate)); hit = rng.random((n, 2)) < (r / SR)[:, None]; x = np.where(hit, rng.normal(size=(n, 2)) * rng.random((n, 2)) ** 1.5, 0); k = np.exp(-T(dec * 7) / dec) * rng.normal(size=len(T(dec * 7))); m = 1 << int(np.ceil(np.log2(n + len(k)))); x = np.fft.irfft(np.fft.rfft(x, m, axis=0) * np.fft.rfft(k, m)[:, None], m, axis=0)[:n]; return filt(x, lo, hi, 2)

# ───────── melódicos cristalinos ─────────
def bell(m, v=1.0, d=3.2, tau=1.3):
    t = T(d); f = float(hz(m)); x = 0
    for q, a, k in ((1, 1, 1), (2.0, .42, .62), (3.01, .22, .40), (4.17, .15, .27), (5.43, .09, .20), (6.79, .06, .15), (.5, .18, 1.1)): x = x + a * np.exp(-t / (tau * k)) * np.stack([np.sin(TAU * f * q * t), np.sin(TAU * f * q * 1.0012 * t + .5)], 1).T
    return (x.T * sm(t / .002)[:, None] * sm((d - t) / .1)[:, None]) * v * .35
def piano(m, v=1.0, d=3.6):
    """Piano de fieltro: armónicos apenas estirados y un golpe blando de martillo."""
    t = T(d); f = float(hz(m)); x = np.zeros((len(t), 2)); B = 3.5e-4
    for h in range(1, 13):
        fh = f * h * np.sqrt(1 + B * h * h)
        if fh > 7000: break
        a = h ** -1.35 * np.exp(-h * .10) * (.7 + .3 * np.sin(h * PI / 7.3) ** 2); k = 2.0 * (440 / f) ** .35 / (1 + .32 * h); e = a * (.72 * np.exp(-t / (k * .42)) + .28 * np.exp(-t / (k * 1.8))); x += np.stack([e * np.sin(TAU * fh * t + h), e * np.sin(TAU * fh * 1.0007 * t + h + .3)], 1)
    x += (filt(nz(d), 120, 900, 2) * np.exp(-t / .018) * .35)[:, None]; return x * sm(t / .004)[:, None] * sm((d - t) / .15)[:, None] * v * .42
def pluck(m, v=1.0, d=.9, c=(5200, 2200, 900, 500)):
    t = T(d); f = float(hz(m)); s = np.stack([(2 * ((f * q * t + p) % 1) - 1) for q, p in ((.9975, .1), (1.0025, .6))], 1) + .5 * np.stack([(2 * ((f * 2 * q * t + p) % 1) - 1) for q, p in ((1.003, .3), (.997, .8))], 1); return sweep(s, c, order=2) * (np.exp(-t / (d * .22)) * sm(t / .002) * sm((d - t) / .03))[:, None] * v * .22
def bass(m, d=.23, v=1.0, c=(1400, 500, 240), sub=1.0):
    t = T(d); f = float(hz(m)); s = sum(2 * ((f * q * t + p) % 1) - 1 for q, p in ((1, 0), (1.006, .4), (.994, .7), (2.001, .2))) * .3; return st((np.tanh(1.5 * sweep(s, c, order=2)) * .6 + np.sin(TAU * f * t) * .75 * sub) * sm(t / .004) * sm((d - t) / .02) * np.exp(-t / (d * 1.4))) * v * .6
def tick(f=2300, v=1.0): d = .09; t = T(d); return st(norm((np.sin(TAU * f * t) * np.exp(-t / .006) + .6 * np.sin(TAU * f * 1.74 * t) * np.exp(-t / .004) + .5 * np.sin(TAU * f * .31 * t) * np.exp(-t / .016)) + filt(nz(d), 3000, 11000) * np.exp(-t / .0016) * .5)) * v
def heart(v=1.0):
    d = .7; t = T(d); o = np.zeros(len(t))
    for q, a, f in ((0, 1, 52), (.20, .72, 62)): x = t - q; o += np.where(x > 0, a * np.sin(TAU * f * x + 2.0 * (1 - np.exp(-np.maximum(x, 0) / .02))) * np.exp(-np.maximum(x, 0) / .075) * sm(x / .006), 0)
    return st(filt(o, 28, 240, 2)) * v

# ───────── salas ─────────
def ir(rt, pre=.012, bright=1.0, seed=5):
    r = np.random.default_rng(seed); n = int(rt * 1.25 * SR); t = np.arange(n) / SR; x = r.standard_normal((n, 2)); o = 0
    for lo, hi, k, g in ((None, 260, 1.05, .8), (260, 1800, 1.0, 1.0), (1800, 5200, .62, .85 * bright), (5200, None, .34, .60 * bright)): o = o + filt(x, lo, hi, 3) * (np.exp(-6.9 * t / (rt * k)) * g)[:, None]
    o *= sm(t / .022)[:, None]; o = np.concatenate([np.zeros((int(pre * SR), 2)), o]); return o / np.sqrt((o ** 2).sum(0)).mean()
_H = {}
def conv(x, h):
    m = flen(len(x) + len(h)); k = (id(h), m)
    if k not in _H: _H[k] = np.fft.rfft(h.astype(np.float32), m, axis=0)
    return np.fft.irfft(np.fft.rfft(x.astype(np.float32), m, axis=0) * _H[k], m, axis=0)[:len(x)]
