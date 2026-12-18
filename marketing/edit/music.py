#!/usr/bin/env python3
"""Música del edit vertical de Focus, sintetizada desde cero con numpy (sin samples ni
licencias de terceros). Estilo phonk: cencerro afinado, 808 saturado, bombo, palmas y
platillos a 150 BPM. Genera out/musica.wav, sincronizada con edit.js:

    intro lenta 0 – 6,4 s · drop 6,4 s · silencio 17,6 s · cierre 19,2 s

    python3 music.py
"""
import os
import wave
import numpy as np

SR = 44100
DUR = 23.2
N = int(SR * DUR)
BEAT, STEP, BAR, DROP = 0.4, 0.1, 1.6, 6.4
rng = np.random.default_rng(18)

buses = {k: np.zeros((N, 2)) for k in ("kick", "bass", "drums", "mel", "pad", "fx", "intro", "bell")}
sends = {"kick": 0.0, "bass": 0.0, "drums": 0.12, "mel": 0.26, "pad": 0.5, "fx": 0.45, "intro": 0.8, "bell": 0.6}


def bar(n, steps=0):
    """Inicio del compás n (1…) del drop, más semicorcheas."""
    return DROP + (n - 1) * BAR + steps * STEP


def mtof(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def put(bus, t0, sig, pan=0.0, gain=1.0):
    i = int(round(t0 * SR))
    if i >= N or i + len(sig) <= 0:
        return
    if i < 0:
        sig, i = sig[-i:], 0
    sig = sig[: N - i]
    a = (pan + 1) * np.pi / 4
    buses[bus][i : i + len(sig), 0] += sig * np.cos(a) * gain
    buses[bus][i : i + len(sig), 1] += sig * np.sin(a) * gain


def spectral(x, shape):
    """Filtra una señal multiplicando su espectro por shape(frecuencias)."""
    n = len(x)
    return np.fft.irfft(np.fft.rfft(x) * shape(np.fft.rfftfreq(n, 1 / SR)), n)


def bandnoise(dur, fc, bw, seed):
    n = int(SR * dur)
    x = np.random.default_rng(seed).standard_normal(n)
    y = spectral(x, lambda fr: np.exp(-0.5 * ((fr - fc) / bw) ** 2))
    return y / (np.max(np.abs(y)) + 1e-9)


def highnoise(dur, fc, seed):
    n = int(SR * dur)
    x = np.random.default_rng(seed).standard_normal(n)
    y = spectral(x, lambda fr: 1 / (1 + (fc / np.maximum(fr, 1)) ** 6))
    return y / (np.max(np.abs(y)) + 1e-9)


# ─────────────── instrumentos ───────────────
def kick(t0, vel=1.0, bus="kick"):
    n = int(SR * 0.42)
    t = np.arange(n) / SR
    f = 47 + 150 * np.exp(-t / 0.028)
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * np.exp(-t / 0.15) * np.minimum(t / 0.0015, 1)
    click = np.random.default_rng(3).standard_normal(n) * np.exp(-t / 0.003) * 0.25
    put(bus, t0, np.tanh((body + click) * 2.6) * np.minimum((0.42 - t) / 0.03, 1), 0, 0.62 * vel)


def sub808(note, t0, dur, vel=1.0, glide=0.0):
    """808 saturado: los armónicos de la saturación son lo que se oye en un teléfono."""
    n = int(SR * (dur + 0.12))
    t = np.arange(n) / SR
    f = mtof(note) * (1 + 0.9 * np.exp(-t / 0.018)) * 2 ** (glide * np.clip(t / dur, 0, 1) ** 2 / 12)
    ph = 2 * np.pi * np.cumsum(f) / SR
    env = np.minimum(t / 0.004, 1) * np.exp(-t / (dur * 1.1)) * np.minimum(np.maximum((dur + 0.12 - t) / 0.1, 0), 1)
    sig = np.tanh(np.sin(ph) * 4.5) * 0.72 + np.tanh(np.sin(2 * ph) * 2.0) * 0.2 + np.sin(3 * ph) * 0.1
    put("bass", t0, sig * env, 0, 0.44 * vel)


def clap(t0, vel=1.0, pan=0.0):
    y = bandnoise(0.3, 1700, 1100, int(t0 * 1000) % 9973 + 5)
    t = np.arange(len(y)) / SR
    env = np.zeros_like(t)
    for d in (0.0, 0.011, 0.023):
        env += (t >= d) * np.exp(-np.maximum(t - d, 0) / 0.008)
    env = env * 0.6 + (t >= 0.03) * np.exp(-np.maximum(t - 0.03, 0) / 0.085)
    put("drums", t0, np.tanh(y * env * 2.2), pan, 0.34 * vel)


def snare(t0, vel=1.0):
    y = bandnoise(0.2, 3200, 2400, int(t0 * 977) % 6007 + 3)
    t = np.arange(len(y)) / SR
    tone = np.sin(2 * np.pi * (185 * t + 60 * 0.02 * (1 - np.exp(-t / 0.02))))
    put("drums", t0, np.tanh((y * np.exp(-t / 0.05) + 0.6 * tone * np.exp(-t / 0.04)) * 1.8), 0.0, 0.3 * vel)


def hat(t0, vel=0.5, open_=False, pan=0.2):
    dur = 0.3 if open_ else 0.07
    y = highnoise(dur, 8200, int(t0 * 1000) % 7919 + 1)
    t = np.arange(len(y)) / SR
    put("drums", t0, y * np.minimum(t / 0.001, 1) * np.exp(-t / (0.085 if open_ else 0.016)), pan, 0.16 * vel)


def cowbell(note, t0, vel=1.0, dur=0.42, bus="mel", pan=0.0, tail=0.16):
    """Cencerro tipo 808: dos ondas cuadradas a una quinta apretada, con ataque seco."""
    n = int(SR * dur)
    t = np.arange(n) / SR
    f1 = mtof(note)
    sig = np.zeros(n)
    for f, a in ((f1, 1.0), (f1 * 1.4815, 0.85)):
        k = 1
        while f * k < 15000:
            sig += a * np.sin(2 * np.pi * f * k * t) / k
            k += 2
    env = (0.55 * np.exp(-t / 0.022) + 0.45 * np.exp(-t / tail)) * np.minimum(t / 0.0008, 1) * np.minimum((dur - t) / 0.02, 1)
    sig = np.tanh(sig * env * 1.9)
    sig = spectral(sig, lambda fr: (fr / (fr + f1 * 0.8)) ** 2 * (1 / (1 + (fr / 9000) ** 4)))
    put(bus, t0, sig, pan, 0.30 * vel)


def bell(note, t0, vel=0.5, dur=2.4, pan=0.0):
    f = mtof(note)
    n = int(SR * dur)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for ratio, amp, tau in ((1, 1.0, 0.8), (2.0, 0.28, 0.45), (2.76, 0.16, 0.25), (5.4, 0.06, 0.1)):
        out += amp * np.sin(2 * np.pi * f * ratio * t) * np.exp(-t / tau)
    put("bell", t0, out * np.minimum(t / 0.004, 1), pan, 0.11 * vel)


def pad(notes, t0, t1, vel=0.5, attack=1.0, release=1.2, bright=1.0, bus="pad"):
    n = int(SR * (t1 - t0 + release))
    t = np.arange(n) / SR
    env = np.minimum(t / attack, 1.0) * np.minimum(np.maximum((t1 - t0 + release - t) / release, 0), 1.0)
    for note in notes:
        f = mtof(note)
        for det, pan in ((-0.005, -0.7), (0.0, 0.0), (0.0055, 0.7)):
            sig = np.zeros(n)
            lfo = 1 + 0.18 * np.sin(2 * np.pi * rng.uniform(0.1, 0.3) * t + rng.uniform(0, 6))
            for k in range(1, 9):
                sig += np.sin(2 * np.pi * f * k * (1 + det) * t + rng.uniform(0, 6)) / k ** (2.4 - 0.7 * bright)
            put(bus, t0, sig * env * lfo, pan, 0.018 * vel)


def boom(t0, vel=1.0, tau=0.9):
    """Golpe grave de cine: caída de tono larga y una ráfaga de ruido oscuro."""
    n = int(SR * 2.6)
    t = np.arange(n) / SR
    f = 34 + 70 * np.exp(-t / 0.09)
    body = np.tanh(np.sin(2 * np.pi * np.cumsum(f) / SR) * 2.4) * np.exp(-t / tau)
    y = bandnoise(1.2, 300, 420, int(t0 * 131) % 5003 + 9)
    ty = np.arange(len(y)) / SR
    put("fx", t0, body * np.minimum(t / 0.002, 1), 0, 0.6 * vel)
    put("fx", t0, y * np.exp(-ty / 0.22), 0, 0.3 * vel)


def crash(t0, vel=1.0, tau=0.7):
    y = highnoise(2.4, 4200, int(t0 * 173) % 4999 + 2)
    t = np.arange(len(y)) / SR
    put("fx", t0, y * np.exp(-t / tau) * np.minimum(t / 0.002, 1), -0.2, 0.2 * vel)
    put("fx", t0 + 0.004, y[::-1] * np.exp(-t / tau) * np.minimum(t / 0.002, 1), 0.2, 0.16 * vel)


def sweep(t0, dur, vel=0.5, f0=400, f1=9000, rise=0.985, pan=0.0):
    """Ruido que sube (o baja) de tono: riser, platillo al revés y silbido de los latigazos."""
    n = int(SR * dur)
    x = np.random.default_rng(int(t0 * 911) % 6151 + 4).standard_normal(n)
    out = np.zeros(n)
    t = np.arange(n) / SR
    bands = 14
    for b in range(bands):                    # banco de bandas que se van encendiendo una tras otra
        fc = f0 * (f1 / f0) ** (b / (bands - 1))
        y = spectral(x, lambda fr: np.exp(-0.5 * ((fr - fc) / (fc * 0.22)) ** 2))
        c = (b + 0.5) / bands * dur
        out += y * np.exp(-0.5 * ((t - c) / (dur / bands * 1.3)) ** 2) * (fc / f0) ** 0.25
    out /= np.max(np.abs(out)) + 1e-9
    env = np.where(t < dur * rise, (t / (dur * rise)) ** 1.8, np.exp(-(t - dur * rise) / 0.02))
    put("fx", t0, out * env, pan, 0.26 * vel)


def tone_riser(t0, dur, vel=0.4, f0=110, f1=880):
    n = int(SR * dur)
    t = np.arange(n) / SR
    f = f0 * (f1 / f0) ** ((t / dur) ** 1.6)
    ph = 2 * np.pi * np.cumsum(f) / SR
    sig = (np.sin(ph) + 0.4 * np.sin(2.01 * ph) + 0.2 * np.sin(3.02 * ph)) * (t / dur) ** 2 * (0.75 + 0.25 * np.sin(2 * np.pi * (6 + 18 * t / dur) * t))
    put("fx", t0, sig * np.minimum((dur - t) / 0.01, 1), 0, 0.12 * vel)


# ─────────────── intro (0 – 6,4 s): lenta, sumergida ───────────────
G = 43                                               # sol 1 en la octava del 808 = 31; aquí sol 2
pad([43, 50, 55, 58, 62], 0.0, 3.2, vel=0.9, attack=1.4, release=1.0, bright=0.5, bus="intro")
pad([39, 46, 51, 55, 58, 62], 3.2, 6.1, vel=1.0, attack=0.6, release=0.3, bright=0.8, bus="intro")
boom(0.05, 0.55, 1.1)
boom(3.2, 0.8, 1.0)
# la melodía del drop, a media velocidad y una octava abajo, como oída bajo el agua
MEL = {
    "A1": [(0, 12), (3, 12), (6, 15), (8, 12), (11, 10), (14, 8)],
    "A2": [(0, 12), (3, 12), (6, 15), (8, 17), (11, 15), (14, 13)],
    "A3": [(0, 12), (3, 12), (6, 15), (8, 12), (11, 10), (14, 8)],
    "A4": [(0, 7), (3, 8), (6, 10), (8, 12), (10, 13), (12, 12), (14, 15), (15, 17)],
}
for st, nn in MEL["A1"]:
    cowbell(55 + nn - 12, st * 0.2 + 0.0, 0.5, 0.9, bus="intro", pan=-0.2, tail=0.4)
for st, nn in MEL["A2"][:5]:
    cowbell(55 + nn - 12, 3.2 + st * 0.2, 0.62, 0.9, bus="intro", pan=0.2, tail=0.4)
for i, tt in enumerate([0.50, 0.85, 1.15, 1.45, 1.75, 2.00, 2.20, 2.40, 2.58, 2.74]):   # cada pensamiento
    bell([79, 82, 86, 84, 91, 87, 89, 94, 86, 91][i], tt, 0.2 + 0.02 * i, 1.6, rng.uniform(-0.6, 0.6))
kick(4.0, 0.35, bus="intro"); kick(4.8, 0.45, bus="intro"); kick(5.2, 0.5, bus="intro")
sweep(3.9, 2.36, 0.75, 300, 11000)
tone_riser(4.4, 1.86, 0.8, 98, 784)
for tt, v in ((5.6, 0.6), (5.8, 0.7), (6.0, 0.8), (6.1, 0.9), (6.2, 1.0)):                 # el tartamudeo
    snare(tt, v); kick(tt, 0.5 * v)
for tt in (5.7, 5.9, 6.05, 6.15):
    snare(tt, 0.35)

# ─────────────── drop (6,4 – 16 s) ───────────────
ROOT = [31, 31, 27, 29, 31, 31]                      # sol · sol · mi♭ · fa
ORDER = ["A1", "A2", "A3", "A4", "A1", "A2"]
KSTEPS = (0, 6, 10)
kicks = []
for n in range(1, 7):
    hi = n >= 5                                      # segunda mitad: más arriba
    for st in KSTEPS:
        kick(bar(n, st), 1.0 if st == 0 else 0.85); kicks.append(bar(n, st))
    sub808(ROOT[n - 1], bar(n, 0), 0.52, 1.0)
    sub808(ROOT[n - 1], bar(n, 6), 0.32, 0.85)
    sub808(ROOT[n - 1], bar(n, 10), 0.36, 0.9)
    sub808(ROOT[n - 1] + 12, bar(n, 14), 0.17, 0.7, glide=-12 if n % 2 == 0 else 0)
    clap(bar(n, 4), 1.0); clap(bar(n, 12), 1.0)
    for st in range(16):
        hat(bar(n, st), 0.55 if st % 2 == 0 else 0.26, pan=0.25 if st % 4 else -0.1)
    if hi:
        hat(bar(n, 2), 0.7, True); hat(bar(n, 10), 0.7, True)
    if n % 2 == 0:
        for k in range(4):                           # redoble de platillo al final del compás
            hat(bar(n, 14) + k * 0.05, 0.3 + 0.1 * k, pan=-0.3)
    for st, nn in MEL[ORDER[n - 1]]:
        cowbell(67 + nn, bar(n, st), 1.0)
        if hi:
            cowbell(79 + nn, bar(n, st), 0.42, pan=0.35)
    ghost = [2, 5, 9, 13] if hi else [5, 13]
    for st in ghost:                                 # notas fantasma una octava abajo
        cowbell(67 + MEL[ORDER[n - 1]][0][1] - 12, bar(n, st), 0.3, 0.2, pan=-0.35, tail=0.06)
boom(DROP, 1.0, 0.5); crash(DROP, 1.0)
crash(bar(5), 0.8); boom(bar(5), 0.5, 0.4)
pad([55, 58, 62, 67], DROP, bar(5), vel=0.5, attack=0.05, release=0.3, bright=1.3)
pad([55, 58, 62, 67, 70, 74], bar(5), bar(7), vel=0.6, attack=0.05, release=0.3, bright=1.5)
# silbidos en los movimientos grandes de cámara
sweep(bar(3, 11), 0.5, 0.45, 500, 6000, rise=0.75, pan=-0.4)      # el giro del teléfono
sweep(bar(4, 11), 0.5, 0.5, 400, 9000, rise=0.92, pan=0.3)       # zoom hacia las tareas
for k in range(4):                                                # cuatro tareas marcadas
    bell(86 + [0, 3, 5, 7][k], bar(5, 4 * k) + 0.02, 0.3, 1.0, 0.3)

# ─────────────── compás 7 (16 – 17,6 s): cortes cada vez más rápidos ───────────────
b7 = bar(7)
for k in range(4):
    kick(b7 + k * 0.2, 1.0); kicks.append(b7 + k * 0.2)
    sub808(31, b7 + k * 0.2, 0.16, 0.9)
    cowbell(79, b7 + k * 0.2, 1.0, 0.2, tail=0.07)
    hat(b7 + k * 0.2 + 0.1, 0.5)
for k in range(4):
    snare(b7 + 0.8 + k * 0.1, 0.7 + 0.1 * k); kick(b7 + 0.8 + k * 0.1, 0.7)
    cowbell(79 + [0, 1, 3, 5][k], b7 + 0.8 + k * 0.1, 0.9, 0.12, tail=0.05)
for k in range(8):
    snare(b7 + 1.2 + k * 0.05, 0.35 + 0.08 * k)
sub808(43, b7 + 1.2, 0.36, 0.9, glide=-24)
sweep(b7 + 0.7, 0.9, 0.85, 500, 12000)
tone_riser(b7 + 0.8, 0.8, 0.9, 196, 1568)

# ─────────────── compás 8 (17,6 s): todo se detiene ───────────────
b8 = bar(8)
boom(b8, 1.1, 1.3); crash(b8, 0.9, 1.0)
pad([43, 50, 55, 58, 62, 67], b8, b8 + 1.5, vel=1.0, attack=0.02, release=0.25, bright=0.9)
for i, nn in enumerate([79, 82, 86, 91]):
    bell(nn, b8 + i * 0.1, 0.5 - 0.05 * i, 2.2, -0.3 + 0.2 * i)
bell(81, b8 + 0.38, 0.5, 1.2, 0.1); bell(88, b8 + 0.46, 0.45, 1.6, 0.2)        # la tarea, hecha
boom(b8 + 0.8, 0.7, 0.6); cowbell(67 + 12, b8 + 0.8, 0.8, 0.8, tail=0.35)      # «A HECHO.»
cowbell(67 + 19, b8 + 0.8, 0.4, 0.8, tail=0.35, pan=0.3)
sweep(b8 + 0.95, 0.65, 0.8, 600, 12000)

# ─────────────── cierre (19,2 s) ───────────────
b9 = bar(9)
boom(b9, 1.25, 1.5); crash(b9, 1.0, 1.2); kick(b9, 1.0)
sub808(31, b9, 1.5, 1.0)
pad([43, 50, 55, 58, 62, 67, 74], b9, b9 + 2.2, vel=1.0, attack=0.02, release=1.6, bright=1.0)
for tt, nn, v in ((b9, 79, 1.0), (b9 + 0.4, 74, 0.6), (b9 + 0.8, 79, 0.5), (b9 + 1.2, 82, 0.42), (b9 + 1.6, 86, 0.34)):
    cowbell(nn, tt, v, 1.0, tail=0.4)
for i, nn in enumerate([86, 91, 94]):
    bell(nn, b9 + 0.4 * i, 0.5, 3.0, -0.2 + 0.2 * i)
kick(b9 + 0.4, 0.55); clap(b9 + 1.6, 0.35)

# ─────────────── mezcla ───────────────
# la intro va filtrada (grave y lejana) hasta el tartamudeo
for ch in range(2):
    buses["intro"][:, ch] = spectral(buses["intro"][:, ch], lambda fr: 1 / (1 + (fr / 1500) ** 4))
# bombeo: melodía y colchón se agachan con cada bombo
t = np.arange(N) / SR
duck = np.ones(N)
for k in kicks:
    i = int(k * SR)
    seg = np.arange(min(N - i, int(0.3 * SR))) / SR
    duck[i : i + len(seg)] = np.minimum(duck[i : i + len(seg)], 1 - 0.55 * np.exp(-seg / 0.09))
buses["mel"] *= duck[:, None]
buses["pad"] *= (duck ** 1.6)[:, None]

gains = {"kick": 0.9, "bass": 0.62, "drums": 1.5, "mel": 2.3, "pad": 1.3, "fx": 0.8, "intro": 1.5, "bell": 1.5}
dry = sum(buses[k] * gains[k] for k in buses)
send = sum(buses[k] * gains[k] * sends[k] for k in buses)

L = int(SR * 2.4)
tt = np.arange(L) / SR
ir = np.zeros((L, 2))
fr = np.fft.rfftfreq(L, 1 / SR)
shape = 1 / (1 + (fr / 5200) ** 2) * (fr > 160)
for ch in range(2):
    nz = np.random.default_rng(200 + ch).standard_normal(L) * np.exp(-tt / 0.42)
    nz[: int(0.012 * SR)] = 0
    ir[:, ch] = np.fft.irfft(np.fft.rfft(nz) * shape, L)
ir /= np.sqrt((ir ** 2).sum(axis=0))
M = 1 << int(np.ceil(np.log2(N + L)))
wet = np.zeros((N, 2))
for ch in range(2):
    wet[:, ch] = np.fft.irfft(np.fft.rfft(send[:, ch], M) * np.fft.rfft(ir[:, ch], M), M)[:N]

mix = dry + wet * 0.85
# fuera el subgrave que ningún teléfono reproduce: solo quita margen al resto
for ch in range(2):
    mix[:, ch] = spectral(mix[:, ch], lambda fr: 1 / (1 + (38 / np.maximum(fr, 1)) ** 4))
# silencio en seco justo antes del drop (6,26 – 6,4 s)
gate = np.ones(N)
a, b = int(6.262 * SR), int(DROP * SR)
gate[a:b] = 0
gate[a - 200 : a] = np.linspace(1, 0, 200)
mix *= gate[:, None]
master = np.minimum(t / 0.05, 1) * np.clip((DUR - 0.05 - t) / 1.6, 0, 1) ** 1.4
level = np.where(t < DROP, 0.8, 1.0)                 # la intro, un escalón por debajo del drop
mix *= (master * level)[:, None]
mix = np.tanh(mix * 2.1) / 2.1                     # limitador suave: fuerte, sin recortar
mix *= 0.93 / np.max(np.abs(mix))

out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")
os.makedirs(out, exist_ok=True)
path = os.path.join(out, "musica.wav")
with wave.open(path, "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((mix * 32767).astype("<i2").tobytes())
rms = lambda a0, b0: 20 * np.log10(np.sqrt(np.mean(mix[int(a0 * SR) : int(b0 * SR)] ** 2)) + 1e-9)
print("ok", path)
seg = mix[int(DROP * SR) : int(16 * SR)].mean(axis=1)       # reparto por bandas en el drop
for lo, hi in ((0, 150), (150, 800), (800, 5000), (5000, 22050)):
    y = spectral(seg, lambda fr: ((fr >= lo) & (fr < hi)).astype(float))
    print(f"  drop {lo:5d}–{hi:5d} Hz  {20 * np.log10(np.sqrt(np.mean(y ** 2)) + 1e-9):6.1f} dB")
for a0, b0 in ((0, 3.2), (3.2, 5.6), (5.6, 6.26), (6.27, 6.39), (6.4, 12.8), (12.8, 16), (16, 17.6), (17.6, 19.2), (19.2, 21), (21, 23.2)):
    print(f"  {a0:5.2f}–{b0:5.2f} s  {rms(a0, b0):6.1f} dB RMS")
