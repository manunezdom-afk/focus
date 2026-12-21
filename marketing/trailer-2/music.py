#!/usr/bin/env python3
"""Música y diseño sonoro del tráiler 2 de Focus. Todo se sintetiza aquí con numpy:
sin samples ni licencias de terceros. 120 BPM; los golpes caen en los cortes de src/scenes.js.

    python3 music.py            # out/musica.wav (64 s, 48 kHz, estéreo)
"""
import os
import wave
import numpy as np

SR, DUR = 48000, 64.0
N = int(SR * DUR)
rng = np.random.default_rng(21)
mix = {b: np.zeros((N + SR * 6, 2), np.float32) for b in ("dry", "room", "hall", "duck", "duckhall")}


def f(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def T(d):
    return np.arange(int(d * SR)) / SR


def put(bus, t0, s, g=1.0, pan=0.0):
    i = int(round(t0 * SR))
    if s.ndim == 1:
        a = (pan + 1) * np.pi / 4
        s = np.stack([s * np.cos(a), s * np.sin(a)], 1) * 1.2
    if i < 0:
        s, i = s[-i:], 0
    s = s[: mix[bus].shape[0] - i]
    mix[bus][i : i + len(s)] += (s * g).astype(np.float32)


def filt(x, lo=None, hi=None, order=4):
    """Pasabanda suave en frecuencia (Butterworth de fase cero)."""
    n = len(x)
    m = 1 << int(np.ceil(np.log2(n + 2048)))
    X = np.fft.rfft(x, m, axis=0)
    w = np.fft.rfftfreq(m, 1 / SR) + 1e-6
    H = np.ones_like(w)
    if hi:
        H /= np.sqrt(1 + (w / hi) ** (2 * order))
    if lo:
        H /= np.sqrt(1 + (lo / w) ** (2 * order))
    return np.fft.irfft(X * (H[:, None] if x.ndim == 2 else H), m, axis=0)[:n]


def sweep(x, cuts, order=3):
    """Filtro que se abre o cierra: funde entre versiones filtradas a cortes fijos."""
    n, k = len(x), len(cuts)
    pos = np.linspace(0, k - 1, n)
    out = np.zeros_like(x)
    for i, c in enumerate(cuts):
        w = np.clip(1 - np.abs(pos - i), 0, 1)
        out += filt(x, hi=c, order=order) * (w[:, None] if x.ndim == 2 else w)
    return out


def adsr(n, a, r, d=None, s=1.0):
    t = np.arange(n) / SR
    e = np.minimum(t / max(a, 1e-4), 1)
    if d:
        e *= s + (1 - s) * np.exp(-t / d)
    return e * np.clip((n / SR - t) / max(r, 1e-4), 0, 1) ** 1.5


def saw(freq, n, parts=40, det=0.0):
    t = np.arange(n) / SR
    fr, out = freq * 2 ** (det / 1200), np.zeros(n)
    ph = rng.uniform(0, 6.28)
    for h in range(1, int(min(parts, 15000 // fr)) + 1):
        out += np.sin(2 * np.pi * fr * h * t + ph * h) / h
    return out * 0.55


def noise(d, ch=2):
    return rng.standard_normal((int(d * SR), ch)) if ch > 1 else rng.standard_normal(int(d * SR))


# ── instrumentos ─────────────────────────────────────────────
def pad(notes, t0, d, g=0.1, cuts=(500, 1800, 900), a=0.5, r=1.2, bus="duckhall"):
    n = int((d + r) * SR)
    L, R = np.zeros(n), np.zeros(n)
    for m in notes:
        for det in (-9, 4):
            L += saw(f(m), n, 26, det)
        for det in (-4, 9):
            R += saw(f(m), n, 26, det)
    s = np.stack([L, R], 1) / len(notes)
    put(bus, t0, sweep(s, cuts) * adsr(n, a, r)[:, None], g)


def glass(m, t0, g=0.12, pan=0.0, d=1.6, bright=1.0, bus="hall"):
    """Campana de vidrio por modulación de frecuencia."""
    t = T(d)
    x = np.sin(2 * np.pi * f(m) * t + bright * 1.6 * np.exp(-t / 0.12) * np.sin(2 * np.pi * f(m) * 3.51 * t))
    x += 0.35 * np.sin(2 * np.pi * f(m) * 2.002 * t) * np.exp(-t / 0.25)
    put(bus, t0, x * np.exp(-t / (d * 0.26)) * np.minimum(t / 0.002, 1), g, pan)


def bass(m, t0, d, g=0.3, cut=420):
    n = int(d * SR)
    x = saw(f(m), n, 24) * 0.7 + np.sin(2 * np.pi * f(m) * np.arange(n) / SR)
    put("duck", t0, np.tanh(filt(x, hi=cut) * 1.6) * adsr(n, 0.004, 0.05, 0.16, 0.35), g)


KICKS = []


def kick(t0, g=0.85, duck=True):
    t = T(0.42)
    ph = 2 * np.pi * (46 * t + (150 / 34) * (1 - np.exp(-34 * t)))
    x = np.sin(ph) * np.exp(-t / 0.15) + 0.32 * filt(noise(0.42, 1), lo=1800, hi=6000, order=2) * np.exp(-t / 0.005) * np.minimum(t / 0.0008, 1)
    put("dry", t0, np.tanh(x * 1.5), g * 0.7)
    if duck:
        KICKS.append(t0)


def clap(t0, g=0.3):
    t = T(0.3)
    e = sum(np.where(t >= o, np.exp(-(t - o) / (0.006 if o < 0.02 else 0.07)), 0) for o in (0, 0.011, 0.022))
    s = filt(noise(0.3), lo=900, hi=7500, order=2) * e[:, None]
    put("room", t0, s, g * 0.32); put("dry", t0, s, g * 0.24)


def hat(t0, g=0.1, d=0.035, pan=0.2):
    t = T(d * 6)
    put("dry", t0, filt(noise(d * 6, 1), lo=7000, hi=12500, order=2) * np.exp(-t / d), g * 0.5, pan)


def boom(t0, g=1.0, d=3.2, f0=78, f1=30):
    t = T(d)
    ph = 2 * np.pi * (f1 * t + (f0 - f1) / 5 * (1 - np.exp(-5 * t)))
    put("dry", t0, np.tanh(np.sin(ph) * 1.8) * np.exp(-t / (d * 0.28)), g * 0.55)
    s = filt(noise(d), hi=2200, order=1) * np.exp(-t / 0.22)[:, None]
    put("hall", t0, s, g * 0.16)
    c = filt(noise(d), lo=3500, order=2) * np.exp(-t / 0.5)[:, None]
    put("hall", t0, c, g * 0.05)


def riser(t0, t1, g=0.2, lo=300, hi=9000):
    d = t1 - t0
    p = np.linspace(0, 1, int(d * SR))
    s = sweep(noise(d), np.geomspace(lo, hi, 7), 2)[: len(p)] * (p ** 2.4)[:, None]
    put("dry", t0, s, g * 0.35); put("hall", t0, s, g * 0.25)
    t = T(d)
    ph = 2 * np.pi * np.cumsum(110 * 2 ** (p[: len(t)] * 2.6)) / SR
    put("room", t0, (np.sin(ph) + 0.4 * np.sin(2.01 * ph)) * p[: len(t)] ** 3, g * 0.22)


def whoosh(tc, g=0.25, d=0.7, hi=5200, pan=(-0.7, 0.7)):
    """Paso de aire con el máximo en tc, que cruza el estéreo."""
    n = int(d * 2 * SR)
    p = np.linspace(-1, 1, n)
    e = np.exp(-((p * 2.4) ** 2)) * np.where(p < 0, 1, np.exp(-p * 1.4))
    x = filt(noise(d * 2, 1), lo=250, hi=hi, order=2)[:n] * 0.55 + filt(noise(d * 2, 1), hi=420, order=2)[:n] * 0.8
    a = (np.interp(p, [-1, 1], pan) + 1) * np.pi / 4
    put("dry", tc - d, np.stack([x * e * np.cos(a), x * e * np.sin(a)], 1), g * 0.62)
    put("hall", tc - d, np.stack([x * e * np.cos(a), x * e * np.sin(a)], 1), g * 0.3)


def tick(t0, g=0.12, fr=2400, pan=0.0):
    t = T(0.06)
    put("room", t0, (np.sin(2 * np.pi * fr * t) + 0.5 * np.sin(2 * np.pi * fr * 1.73 * t)) * np.exp(-t / 0.008), g, pan)


def pop(t0, m=76, g=0.16, pan=0.0):
    t = T(0.25)
    put("room", t0, np.sin(2 * np.pi * (f(m) * t + 30 * (1 - np.exp(-60 * t)) / 60 * 6)) * np.exp(-t / 0.05), g, pan)
    glass(m + 12, t0, g * 0.45, pan, 1.0, 0.6)


def shimmer(t0, notes, g=0.05, step=0.045):
    for i, m in enumerate(notes):
        glass(m, t0 + i * step, g, np.sin(i * 1.9) * 0.8, 1.8, 0.7)


# ── 0–8 s · ruido en la cabeza ───────────────────────────────
t = T(8.0)
dr = sum(np.sin(2 * np.pi * f(m) * t * (1 + 0.0006 * k)) for k, m in enumerate((26, 26.06, 38, 33.05)))
put("dry", 0, dr * np.clip(t / 1.2, 0, 1) * (0.5 + 0.5 * t / 8), 0.05)
pad((50, 53, 56, 57), 1.0, 6.4, 0.10, (240, 420, 900, 2600), 2.5, 0.35, "hall")
pad((62, 63, 69), 4.0, 3.7, 0.055, (400, 1500, 5200), 2.6, 0.25, "hall")
at, gap = 0.5, 0.5
while at < 7.9:                                      # tictac que se acelera
    tick(at, 0.07 + 0.09 * at / 8, 2100 + 500 * (int(at * 7) % 2), 0.7 * np.sin(at * 9))
    at += gap
    gap = max(0.055, gap * (0.965 if at < 4 else 0.915))
for b in (0.3, 2.0, 4.0, 5.0, 6.0, 6.5, 7.0, 7.25, 7.5, 7.75):
    kick(b, 0.34 + b * 0.03, False)
for i in range(16):                                  # susurros: soplos con forma de sílaba
    t0 = 0.8 + 6.6 * (i / 16) ** 0.75
    d = 0.5
    e = np.sin(np.linspace(0, np.pi, int(d * SR))) ** 2 * (0.55 + 0.45 * np.sin(2 * np.pi * (5 + i % 3) * T(d)))
    put("room", t0, filt(noise(d, 1), lo=900 + 240 * (i % 5), hi=2600 + 420 * (i % 4), order=3) * e, 0.05 + 0.004 * i, np.sin(i * 2.4) * 0.95)
riser(4.6, 8.0, 0.55)

# ── 8–10 s · silencio y un punto de luz ──────────────────────
for b in (8.12, 9.0):
    kick(b, 0.5, False); kick(b + 0.17, 0.3, False)
glass(86, 8.12, 0.05, 0, 2.6, 0.4)
riser(9.05, 10.0, 0.42, 700, 12000)

# ── progresión: Si♭ – Fa – Do – Re m ─────────────────────────
CH = [((46, 53, 58, 62, 65, 69), 34), ((41, 53, 57, 60, 65, 67), 29), ((48, 52, 55, 60, 64, 67), 36), ((50, 53, 57, 62, 65, 72), 38)]
ARP = [(70, 74, 77, 81, 77, 74, 82, 77), (69, 72, 77, 79, 77, 72, 81, 77), (67, 72, 76, 79, 76, 72, 84, 79), (69, 74, 77, 81, 77, 74, 86, 81)]


def bar(b):
    return CH[b % 4], ARP[b % 4]


boom(10.0, 1.15, 4.5); shimmer(10.02, (70, 74, 77, 82, 86, 89, 94, 98), 0.06)
for b in range(21):                                  # compases de 2 s desde el 10
    t0 = 10 + 2 * b
    (ch, lo), ar = bar(b)
    full = 28 <= t0 < 40 or 48 <= t0 < 52
    calm = 20 <= t0 < 24 or 40 <= t0 < 44
    g = 0.27 if t0 < 14 else 0.17 if calm else 0.21
    pad(ch[1:], t0, 2.0, g, (900, 2600, 1500) if not full else (1600, 4200, 2600), 0.12 if t0 > 10 else 0.02, 0.9)
    t = T(2.1)
    put("duck", t0, np.sin(2 * np.pi * f(lo - 0) * t) * adsr(len(t), 0.03, 0.1), 0.10 if not calm else 0.075)
    for i in range(8 if t0 < 14 or calm else 16):    # arpegio de vidrio
        st = 2 / (8 if t0 < 14 or calm else 16)
        v = (0.125 if i % 4 == 0 else 0.08) * (0.75 if calm else 1.0)
        glass(ar[i % 8] + (12 if i % 8 == 6 else 0), t0 + i * st, v, 0.75 * np.sin(i * 1.3 + b), 1.3, 0.8 if not full else 1.15)
    if 14 <= t0 < 20 or 24 <= t0 < 40 or 44 <= t0 < 52:
        for i in range(8):
            bass(lo + (12 if i in (3, 6) else 0), t0 + i * 0.25, 0.23, 0.22 if full else 0.16, 900 if full else 520)

# batería
for b in np.arange(16, 20, 0.5):
    kick(b, 0.62)
for b in np.arange(24, 28, 0.5):
    kick(b, 0.6)
for b in np.arange(28, 40, 0.5):
    kick(b, 0.86)
for b in np.arange(45, 47.6, 0.5):
    kick(b, 0.7)
for b in np.arange(48, 52, 0.5):
    kick(b, 1.0)
for a, z in ((18, 20), (26, 28), (28, 40), (46, 47.6), (48, 52)):
    for b in np.arange(a + 0.5, z, 1.0):
        clap(b, 0.55 if a in (28, 48) else 0.34)
    for i, b in enumerate(np.arange(a, z, 0.125)):
        hat(b, (0.10, 0.045, 0.16, 0.05)[i % 4] * (1.2 if a in (28, 48) else 0.8), 0.05 if i % 4 == 2 else 0.022, 0.35 * (-1) ** i)

# ── efectos en los cortes ────────────────────────────────────
for tc, g in ((13.95, 0.55), (17.0, 0.26), (20.0, 0.5), (25.0, 0.5), (26.5, 0.26), (28.0, 0.55), (31.0, 0.3), (34.0, 0.5), (37.0, 0.32), (40.0, 0.5), (44.0, 0.45), (52.0, 0.6)):
    whoosh(tc, g, 0.75 if g > 0.4 else 0.45, pan=(-0.8, 0.8) if int(tc) % 4 else (0.8, -0.8))
boom(14.0, 0.6, 2.5); boom(28.0, 0.85, 2.6); boom(34.0, 0.55, 2.2); boom(48.0, 1.1, 3.0)
glass(82, 15.0, 0.16, 0, 2.6, 0.5); glass(89, 15.0, 0.09, 0, 2.6, 0.5)                   # se enciende la pantalla
for i, w in enumerate((22.0, 22.2, 22.6, 22.95, 23.35, 23.6, 23.9, 24.25, 24.45)):  # palabras
    tick(w, 0.14, 1500 + 130 * (i % 4), -0.4 + 0.09 * i); glass((74, 77, 81, 82)[i % 4], w, 0.05, -0.4 + 0.09 * i, 0.9, 0.3)
pop(25.75, 74, 0.2, -0.2); pop(26.0, 81, 0.2, 0.2); pop(26.75, 86, 0.18)                  # eventos guardados
tick(30.5, 0.4, 900); pop(30.52, 81, 0.24); shimmer(30.6, (81, 86, 88, 93, 98), 0.05)     # toque en «Agendar»
for i, b in enumerate((35.0, 35.5, 36.0)):
    pop(b, (74, 77, 81)[i], 0.22, -0.3)
pop(36.5, 86, 0.16, -0.3); shimmer(37.0, (74, 77, 81, 86, 89), 0.05)
for m, o in ((86, 0.0), (93, 0.13)):                                                      # aviso
    glass(m, 41.0 + o, 0.26, 0, 2.2, 0.35)
for i in range(6):
    pop(44.25 + i * 0.25, (74, 77, 81, 82, 86, 89)[i], 0.13, (-0.6, 0.6, -0.3, 0.3, -0.7, 0.7)[i])
riser(46.2, 48.0, 0.5)
for i in range(7):                                                                        # cortes del montaje
    b = 48 + i * 0.5
    x = saw(f((46, 53, 48, 55, 50, 57, 50)[i]), int(0.4 * SR), 30) + saw(f((58, 65, 60, 67, 62, 69, 62)[i]), int(0.4 * SR), 30, 7)
    put("room", b, filt(x, hi=3400) * np.exp(-T(0.4) / 0.13), 0.17)
    whoosh(b, 0.22, 0.2, 8000, (0.8, -0.8) if i % 2 else (-0.8, 0.8))
riser(52.2, 54.0, 0.5, 500, 11000)

# ── 54–62 s · cierre ─────────────────────────────────────────
boom(54.0, 1.2, 5.5); shimmer(54.02, (70, 74, 77, 81, 86, 89, 93, 98), 0.075, 0.06)
pad((46, 53, 58, 62, 65, 69, 74), 54, 2.0, 0.2, (3200, 2200), 0.01, 1.4, "hall")
pad((41, 53, 57, 60, 65, 72), 56, 2.0, 0.17, (1800, 2400), 0.2, 1.4, "hall")
pad((48, 55, 60, 64, 67, 72), 58, 1.6, 0.16, (1800, 2600), 0.2, 1.4, "hall")
pad((46, 53, 58, 62, 65, 69, 77), 59.5, 2.4, 0.18, (2400, 1500, 600), 0.1, 2.4, "hall")
for t0, m, g in ((54.0, 34, 0.16), (56, 29, 0.14), (58, 36, 0.13), (59.5, 34, 0.15)):
    t = T(2.2 if t0 < 59 else 4.2); put("dry", t0, np.sin(2 * np.pi * f(m) * t) * adsr(len(t), 0.02, 0.9 if t0 < 59 else 2.4), g)
for t0, m in ((54.5, 77), (55, 81), (55.5, 86), (56, 84), (56.5, 81), (57, 77), (57.5, 79), (58, 84), (58.5, 88), (59, 91), (59.5, 89), (60, 93), (60.5, 98), (61, 89), (61.5, 93), (62, 98)):
    glass(m, t0, 0.2, 0.4 * np.sin(m), 2.6, 0.5)
tick(59.5, 0.25, 1100); pop(59.5, 82, 0.2)


# ── mezcla ───────────────────────────────────────────────────
def reverb(x, d, pre, hi, seed):
    r = np.random.default_rng(seed)
    n = int(d * SR)
    t = np.arange(n) / SR
    ir = r.standard_normal((n, 2)) * np.exp(-t / (d * 0.19))[:, None]
    ir = filt(ir, lo=180, hi=hi, order=1)
    ir = np.vstack([np.zeros((int(pre * SR), 2)), ir]); ir /= np.sqrt((ir ** 2).sum(0))
    m = 1 << int(np.ceil(np.log2(len(x) + len(ir))))
    return np.fft.irfft(np.fft.rfft(x, m, axis=0) * np.fft.rfft(ir, m, axis=0), m, axis=0)[: len(x)]


M = mix["dry"].shape[0]
tt = np.arange(M) / SR
duck = np.ones(M)
for k0 in KICKS:
    i = int(k0 * SR); n = int(0.42 * SR)
    duck[i : i + n] = np.minimum(duck[i : i + n], 1 - 0.62 * np.exp(-np.arange(n) / SR / 0.11))
for b in ("duck", "duckhall"):
    mix[b] *= duck[:, None]
hall_in = mix["hall"] + mix["duckhall"]
wet = reverb(hall_in, 4.2, 0.02, 5200, 3)
# El corte de los 8 s es en seco: la cola del salón se apaga casi por completo.
gate = np.interp(tt, [0, 7.96, 8.04, 9.9, 10.0], [1, 1, 0.10, 0.3, 1])
wet *= gate[:, None]
out = mix["dry"] + mix["duck"] + mix["room"] * 0.8 + reverb(mix["room"], 1.1, 0.008, 7000, 5) * 0.38 + hall_in * 0.62 * np.where((tt > 7.98) & (tt < 8.1), 0.2, 1)[:, None] + wet * 0.62
out = filt(out[:N].astype(np.float64), lo=30, order=2)
out += 0.42 * filt(out, lo=2800, hi=9000, order=1)
out *= np.interp(tt[:N], [0, 0.05, 62.4, 63.9], [0, 1, 1, 0])[:, None]
out /= np.percentile(np.abs(out), 99.9)
out = np.tanh(out * 0.85) * 0.86
os.makedirs(os.path.join(os.path.dirname(os.path.abspath(__file__)), "out"), exist_ok=True)
p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out", "musica.wav")
with wave.open(p, "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((out * 32767).astype("<i2").tobytes())
print("ok", p, "pico", round(float(np.abs(out).max()), 3))
