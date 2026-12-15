#!/usr/bin/env python3
"""Música y diseño sonoro del tráiler de Focus, sintetizados desde cero (sin samples
ni licencias de terceros). Genera out/musica.wav, sincronizada con trailer.js:
pulso de 100 BPM (0,6 s por tiempo) a partir del segundo 13,2.

    python3 music.py
"""
import os
import wave
import numpy as np

SR = 44100
DUR = 55.0
N = int(SR * DUR)
BEAT = 0.6
rng = np.random.default_rng(14)

buses = {k: np.zeros((N, 2)) for k in ("piano", "pad", "bass", "drums", "bell", "fx", "act1")}
sends = {"piano": 0.34, "pad": 0.45, "bass": 0.0, "drums": 0.10, "bell": 0.5, "fx": 0.4, "act1": 0.55}


def mtof(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def put(bus, t0, sig, pan=0.0, gain=1.0):
    """Mezcla una señal mono en un bus estéreo (pan de -1 a 1, potencia constante)."""
    i = int(round(t0 * SR))
    if i >= N or i + len(sig) <= 0:
        return
    if i < 0:
        sig, i = sig[-i:], 0
    sig = sig[: N - i]
    a = (pan + 1) * np.pi / 4
    buses[bus][i : i + len(sig), 0] += sig * np.cos(a) * gain
    buses[bus][i : i + len(sig), 1] += sig * np.sin(a) * gain


def env_ad(n, attack, tau):
    t = np.arange(n) / SR
    return np.minimum(t / attack, 1.0) * np.exp(-t / tau)


def piano(note, t0, vel=0.7, dur=3.5, pan=0.0, bus="piano", soft=1.0):
    """Piano de fieltro: parciales levemente inarmónicos, cada uno con su propia caída."""
    f = mtof(note)
    n = int(SR * dur)
    t = np.arange(n) / SR
    out = np.zeros(n)
    tau0 = 2.6 * (196.0 / f) ** 0.45
    K = int(min(14, 9000 // f))
    for k in range(1, K + 1):
        fk = k * f * np.sqrt(1 + 0.00035 * k * k)
        amp = (1.0 / k ** (1.35 + 0.5 * soft)) * (0.6 + 0.4 * np.cos(k * 0.9)) ** 2
        amp *= vel ** (1 + 0.12 * k)                      # tocar fuerte abre el timbre
        tau = tau0 / (1 + 0.42 * (k - 1))
        for det, w in ((0.0, 0.6), (0.9, 0.4)):          # dos cuerdas apenas desafinadas
            ph = rng.uniform(0, 2 * np.pi)
            out += w * amp * np.sin(2 * np.pi * fk * (1 + det * 0.0006) * t + ph) * np.exp(-t / tau)
    out *= np.minimum(t / 0.006, 1.0)
    thump = rng.standard_normal(n) * np.exp(-t / 0.012) * 0.02 * vel   # golpe del macillo
    out = (out + thump) * np.minimum((dur - t) / 0.15, 1.0)
    put(bus, t0, out, pan, 0.22 * vel)


def bell(note, t0, vel=0.5, dur=2.2, pan=0.0, bus="bell"):
    f = mtof(note)
    n = int(SR * dur)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for ratio, amp, tau in ((1, 1.0, 0.7), (2.0, 0.28, 0.4), (2.76, 0.16, 0.22), (5.4, 0.06, 0.09)):
        out += amp * np.sin(2 * np.pi * f * ratio * t) * np.exp(-t / tau)
    out *= np.minimum(t / 0.004, 1.0)
    put(bus, t0, out, pan, 0.10 * vel)


def pad(notes, t0, t1, vel=0.5, attack=1.2, release=1.8, bright=1.0):
    n = int(SR * (t1 - t0 + release))
    t = np.arange(n) / SR
    env = np.minimum(t / attack, 1.0) * np.minimum(np.maximum((t1 - t0 + release - t) / release, 0), 1.0)
    env = env ** 1.5
    for note in notes:
        f = mtof(note)
        for det, pan in ((-0.004, -0.7), (0.0, 0.0), (0.0045, 0.7)):
            sig = np.zeros(n)
            lfo = 1 + 0.15 * np.sin(2 * np.pi * rng.uniform(0.08, 0.2) * t + rng.uniform(0, 6))
            for k in range(1, 7):
                sig += np.sin(2 * np.pi * f * k * (1 + det) * t + rng.uniform(0, 6)) / k ** (2.6 - 0.7 * bright)
            put("pad", t0, sig * env * lfo, pan, 0.016 * vel)


def bass(note, t0, dur, vel=0.6):
    f = mtof(note)
    n = int(SR * (dur + 0.3))
    t = np.arange(n) / SR
    env = np.minimum(t / 0.02, 1.0) * np.exp(-t / (dur * 1.2)) * np.minimum(np.maximum((dur + 0.3 - t) / 0.3, 0), 1.0)
    sig = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2 * f * t) + 0.1 * np.sin(2 * np.pi * 3 * f * t)
    put("bass", t0, sig * env, 0.0, 0.2 * vel)


def bandnoise(dur, fc, bw, seed):
    """Ruido filtrado con una campana en el espectro."""
    n = int(SR * dur)
    x = np.random.default_rng(seed).standard_normal(n)
    X = np.fft.rfft(x)
    fr = np.fft.rfftfreq(n, 1 / SR)
    X *= np.exp(-0.5 * ((fr - fc) / bw) ** 2)
    y = np.fft.irfft(X, n)
    return y / (np.max(np.abs(y)) + 1e-9)


def kick(t0, vel=0.7):
    n = int(SR * 0.45)
    t = np.arange(n) / SR
    ph = 2 * np.pi * (46 * t + (105 - 46) * 0.045 * (1 - np.exp(-t / 0.045)))
    put("drums", t0, np.sin(ph) * np.exp(-t / 0.16) * np.minimum(t / 0.003, 1), 0, 0.5 * vel)


def snap(t0, vel=0.5, pan=0.15):
    y = bandnoise(0.14, 2300, 900, int(t0 * 1000) % 9973)
    t = np.arange(len(y)) / SR
    put("drums", t0, y * np.exp(-t / 0.035), pan, 0.16 * vel)
    put("drums", t0 + 0.011, y * np.exp(-t / 0.05), -pan, 0.09 * vel)


def shaker(t0, vel=0.3, pan=-0.3):
    y = bandnoise(0.09, 7500, 2200, int(t0 * 1000) % 7919)
    t = np.arange(len(y)) / SR
    put("drums", t0, y * np.minimum(t / 0.012, 1) * np.exp(-t / 0.028), pan, 0.07 * vel)


def tick(t0, vel=0.4, f=2400, pan=0.0, bus="fx"):
    n = int(SR * 0.05)
    t = np.arange(n) / SR
    put(bus, t0, np.sin(2 * np.pi * f * t) * np.exp(-t / 0.006), pan, 0.08 * vel)


def tap(t0, vel=0.5):
    n = int(SR * 0.12)
    t = np.arange(n) / SR
    sig = np.sin(2 * np.pi * (180 * t + 60 * 0.02 * (1 - np.exp(-t / 0.02)))) * np.exp(-t / 0.03)
    put("fx", t0, sig, 0.1, 0.16 * vel)
    tick(t0, vel * 0.5, 3200, 0.1)


def whoosh(t0, dur, vel=0.4, fc=1800, bw=1400, rise=0.6, pan=0.0, bus="fx"):
    y = bandnoise(dur, fc, bw, int(t0 * 977) % 6007)
    t = np.arange(len(y)) / SR
    env = np.where(t < dur * rise, (t / (dur * rise)) ** 2.2, np.exp(-(t - dur * rise) / (dur * (1 - rise) * 0.35 + 1e-6)))
    put(bus, t0, y * env, pan, 0.14 * vel)


def check(t0, vel=0.6):
    """Marcar una tarea: dos notas rápidas hacia arriba."""
    bell(81, t0, vel, 1.4, 0.1)
    bell(88, t0 + 0.075, vel * 0.9, 1.8, 0.2)
    tick(t0, vel * 0.6, 3000, 0.1)


# ─────────────── ACTO 1 · el ruido (0 – 11,4 s) ───────────────
t = np.arange(int(SR * 11.4)) / SR
grow = np.clip(t / 11.4, 0, 1)
drone = np.zeros_like(t)
for f, a in ((36.71, 0.9), (73.42, 1.0), (73.42 * 1.006, 0.7), (110.0, 0.5), (146.83 * 0.997, 0.3)):
    drone += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6))
drone *= (0.25 + 0.75 * grow ** 1.5) * np.minimum(t / 2.5, 1) * (1 + 0.2 * np.sin(2 * np.pi * 0.31 * t))
put("act1", 0, drone, 0, 0.05)
# la tensión: una segunda menor que crece
tens = (np.sin(2 * np.pi * 155.56 * t) + np.sin(2 * np.pi * 311.13 * 1.003 * t) * 0.5 + np.sin(2 * np.pi * 466.16 * t) * 0.3) * np.clip((t - 6.5) / 4.9, 0, 1) ** 2
put("act1", 0, tens, -0.3, 0.03)
high = (np.sin(2 * np.pi * 880 * t) + np.sin(2 * np.pi * 932.33 * t)) * np.clip((t - 9.2) / 2.2, 0, 1) ** 2.5
put("act1", 0, high, 0.3, 0.02)

piano(38, 1.3, 0.55, 5, 0, "act1")
piano(50, 1.33, 0.4, 5, 0.1, "act1")
tick(0.5, 0.3, 1800, 0, "act1")

THOUGHTS = [4.70, 5.60, 6.40, 7.05, 7.60, 8.10, 8.50, 8.85, 9.15, 9.40, 9.62, 9.80, 9.96, 10.10, 10.22, 10.32]
TENSE = [62, 69, 65, 70, 64, 73, 67, 68, 72, 75, 66, 71, 77, 63, 74, 80]
for i, (tt, nn) in enumerate(zip(THOUGHTS, TENSE)):
    piano(nn, tt, 0.42 + 0.03 * i, 3.0, rng.uniform(-0.7, 0.7), "act1", soft=0.6)
    tick(tt, 0.25, 1500 + 90 * i, rng.uniform(-0.5, 0.5), "act1")
piano(86, 10.45, 0.8, 1.2, 0, "act1", soft=0.3)
piano(87, 10.47, 0.7, 1.2, 0.2, "act1", soft=0.3)

# un reloj que se acelera
tt, gap = 4.6, 0.6
while tt < 11.36:
    tick(tt, 0.22 + 0.5 * (tt - 4.6) / 6.8, 1100, 0.0, "act1")
    tt += gap
    gap = max(0.085, gap * 0.94)
whoosh(7.4, 4.0, 0.55, 2600, 2200, rise=0.995, bus="act1")
whoosh(9.9, 1.5, 0.5, 5200, 2600, rise=0.995, bus="act1")

# corte en seco
gate = np.ones(N)
c = int(11.4 * SR)
gate[c:] = 0
gate[c - 220 : c] = np.linspace(1, 0, 220)
buses["act1"] *= gate[:, None]
kick(11.4, 0.5)

# ─────────────── «Suéltalo.» (11,95 s) ───────────────
whoosh(11.75, 1.6, 0.16, 700, 500, rise=0.45)
for nn, dv in ((50, 0.0), (62, 0.02), (66, 0.035), (69, 0.05), (74, 0.07)):
    piano(nn, 11.95 + dv, 0.42, 5.5, (nn - 62) / 30)

# ─────────────── ACTOS 2 y 3 · música ───────────────
CH = {
    "D":  dict(pad=[50, 57, 62, 64, 66], bass=38, arp=[62, 66, 69, 74, 76, 78]),
    "Bm": dict(pad=[47, 54, 57, 62, 66], bass=35, arp=[59, 62, 66, 71, 74, 78]),
    "G":  dict(pad=[43, 50, 55, 57, 59, 62], bass=31, arp=[59, 62, 67, 71, 74, 79]),
    "A":  dict(pad=[45, 52, 57, 61, 64], bass=33, arp=[57, 61, 64, 69, 73, 76]),
}
# (inicio, tiempos, acorde, energía)  0 = íntimo · 1 = en marcha · 2 = pleno · 3 = respiro
BARS = [
    (13.2, 4, "D", 0), (15.6, 4, "Bm", 0), (18.0, 4, "G", 0), (20.4, 4, "A", 0), (22.8, 2, "A", 0),
    (24.0, 4, "D", 1), (26.4, 4, "Bm", 1),
    (28.8, 4, "G", 2), (31.2, 4, "D", 2), (33.6, 4, "A", 2), (36.0, 4, "Bm", 2),
    (38.4, 4, "G", 3), (40.8, 4, "D", 3),
    (43.2, 4, "G", 3), (45.6, 2, "A", 1),
]
ROLL = [0, 2, 3, 2, 4, 2, 3, 2]
ACC = [0.8, 0.45, 0.62, 0.45, 0.72, 0.45, 0.62, 0.5]
for t0, nb, name, lvl in BARS:
    ch = CH[name]
    t1 = t0 + nb * BEAT
    pad(ch["pad"], t0, t1, vel=[0.55, 0.7, 0.85, 0.6][lvl], attack=1.6 if t0 == 13.2 else 0.5, release=1.6, bright=[0.6, 0.9, 1.2, 0.7][lvl])
    if lvl == 0:                                   # negras, casi nada
        for b in range(nb):
            idx = [0, 3, 2, 4][b % 4]
            piano(ch["arp"][idx], t0 + b * BEAT + rng.normal(0, 0.006), 0.5 if b == 0 else 0.36, 3.0, (idx - 2.5) / 6)
        piano(ch["bass"] + 12, t0, 0.42, 4.0, -0.1)
    elif lvl in (1, 2):                            # corcheas
        for e in range(nb * 2):
            idx = ROLL[e % 8]
            v = ACC[e % 8] * (0.62 if lvl == 1 else 0.78)
            piano(ch["arp"][idx], t0 + e * BEAT / 2 + rng.normal(0, 0.005), v, 2.4, (idx - 2.5) / 5)
            if lvl == 2 and e % 4 == 0:
                piano(ch["arp"][idx] + 12, t0 + e * BEAT / 2 + 0.004, v * 0.5, 2.0, 0.3)
        piano(ch["bass"] + 12, t0, 0.55, 4.0, -0.1)
        bass(ch["bass"], t0, BEAT * 1.8, 0.5 if lvl == 1 else 0.75)
        if nb == 4:
            bass(ch["bass"], t0 + 2.5 * BEAT, BEAT * 1.2, 0.4 if lvl == 1 else 0.6)
    else:                                          # respiro: blancas
        for b in range(0, nb, 2):
            idx = [0, 3][(b // 2) % 2]
            piano(ch["arp"][idx], t0 + b * BEAT, 0.42, 4.0, 0.0)
            piano(ch["arp"][idx + 2], t0 + b * BEAT + 0.03, 0.3, 4.0, 0.25)
        piano(ch["bass"] + 12, t0, 0.42, 4.5, -0.1)
        bass(ch["bass"], t0, BEAT * 3, 0.35)
    if lvl == 2:
        for b in range(nb):
            if b % 2 == 0:
                kick(t0 + b * BEAT, 0.7)
            else:
                snap(t0 + b * BEAT, 0.6)
            shaker(t0 + b * BEAT, 0.3)
            shaker(t0 + (b + 0.5) * BEAT, 0.55)
    if lvl == 1 and t0 >= 24.0 and t0 < 28:
        for b in range(nb):
            shaker(t0 + (b + 0.5) * BEAT, 0.3 + 0.08 * b)
            if t0 >= 26.4:
                kick(t0 + b * BEAT, 0.3 + 0.1 * b)

# melodía de campanas sobre el tramo pleno
MEL = {28.8: [(0, 83), (1, 86), (2.5, 81)], 31.2: [(0, 78), (1, 81), (2.5, 86), (3.5, 88)],
       33.6: [(0, 88), (1.5, 85), (2.5, 81)], 36.0: [(0, 86), (1, 90), (2.5, 86), (3.5, 83)]}
for t0, notes in MEL.items():
    for b, nn in notes:
        bell(nn, t0 + b * BEAT, 0.55, 2.4, 0.25)
        piano(nn - 12, t0 + b * BEAT, 0.5, 2.5, 0.2)

# subidas hacia los cortes
whoosh(27.0, 1.8, 0.4, 4200, 2600, rise=0.99)
whoosh(37.3, 1.1, 0.25, 3800, 2400, rise=0.99)
kick(38.4, 0.55)
whoosh(45.3, 1.5, 0.45, 4600, 2800, rise=0.99)
for i in range(8):                                 # el hilo se cierra: escala que sube
    piano([57, 61, 64, 69, 73, 76, 81, 85][i], 45.6 + i * 0.15, 0.35 + 0.05 * i, 2.0, -0.4 + 0.1 * i)

# acorde final
for nn, dv, v in ((26, 0, 0.75), (38, 0, 0.8), (50, 0.01, 0.7), (57, 0.02, 0.6), (62, 0.03, 0.65), (66, 0.045, 0.6), (69, 0.06, 0.55), (74, 0.075, 0.6), (78, 0.09, 0.5)):
    piano(nn, 46.8 + dv, v, 7.5, (nn - 60) / 40)
pad([38, 50, 57, 62, 66, 69, 74], 46.8, 51.5, vel=0.95, attack=0.25, release=3.2, bright=1.1)
bass(26, 46.8, 3.5, 0.8)
kick(46.8, 0.8)
bell(86, 46.8, 0.6, 3.5, 0.2)
bell(90, 47.55, 0.5, 3.5, -0.2)
bell(93, 48.3, 0.4, 3.5, 0.3)
piano(86, 49.2, 0.3, 4, 0.2)
piano(81, 49.8, 0.26, 4, -0.1)
piano(78, 50.4, 0.24, 4, 0.1)
piano(74, 51.0, 0.22, 4.0, 0.0)

# ─────────────── sonidos de interfaz ───────────────
tap(16.2); whoosh(16.3, 0.5, 0.25, 1500, 900, rise=0.4)
for i, wt in enumerate([17.2, 17.48, 17.84, 18.12, 18.27, 18.55]):
    bell([86, 88, 90, 86, 88, 93][i], wt, 0.16, 0.6, 0.35)
bell(81, 19.05, 0.3, 1.2, 0.3)
tap(19.6); whoosh(19.78, 0.5, 0.22, 1200, 800, rise=0.3)
bell(81, 20.5, 0.5, 1.8, 0.35); bell(86, 20.6, 0.5, 2.0, 0.35)
for i in range(15):
    tick(21.87 + i * 0.077, 0.1 + 0.04 * rng.random(), 2600 + 300 * rng.random(), 0.35)
tap(23.3)
bell(78, 23.75, 0.45, 1.8, 0.35); bell(81, 23.84, 0.45, 1.8, 0.35); bell(86, 23.93, 0.5, 2.0, 0.35)
for i, nn in enumerate([74, 76, 78, 81, 83, 86]):   # cada pensamiento aterriza en su sitio
    tl = 24.9 + i * BEAT
    whoosh(tl - 0.5, 0.56, 0.3, 2400, 1500, rise=0.9, pan=-0.5 if i % 2 == 0 else 0.5)
    bell(nn, tl, 0.6, 2.0, 0.0)
    piano(nn - 12, tl, 0.5, 2.4, 0.0)
for ct in (30.0, 31.2, 32.4):
    tap(ct - 0.02, 0.4); check(ct)
for ct in (34.8, 36.0, 37.2):
    tap(ct - 0.02, 0.45)
tick(38.55, 0.3, 1800)
tap(40.78, 0.5); check(40.8, 0.75)
bell(74, 42.0, 0.6, 3, -0.1); bell(78, 42.05, 0.55, 3, 0.1); bell(81, 42.1, 0.55, 3, 0.25); bell(86, 42.15, 0.5, 3.2, 0.35)

# ─────────────── mezcla ───────────────
gains = {"piano": 1.0, "pad": 1.0, "bass": 0.9, "drums": 0.8, "bell": 0.9, "fx": 0.8, "act1": 1.0}
dry = sum(buses[k] * gains[k] for k in buses)
send = sum(buses[k] * gains[k] * sends[k] for k in buses)

# reverberación: sala amplia y oscura
L = int(SR * 3.2)
tt = np.arange(L) / SR
ir = np.zeros((L, 2))
fr = np.fft.rfftfreq(L, 1 / SR)
shape = 1 / (1 + (fr / 3600) ** 2) * (fr > 120)
for chn in range(2):
    nz = np.random.default_rng(100 + chn).standard_normal(L) * np.exp(-tt / 0.62)
    nz[: int(0.018 * SR)] = 0
    ir[:, chn] = np.fft.irfft(np.fft.rfft(nz) * shape, L)
ir /= np.sqrt((ir ** 2).sum(axis=0))
M = 1 << int(np.ceil(np.log2(N + L)))
wet = np.zeros((N, 2))
for chn in range(2):
    wet[:, chn] = np.fft.irfft(np.fft.rfft(send[:, chn], M) * np.fft.rfft(ir[:, chn], M), M)[:N]
# tras el corte del segundo 11,4 la cola se apaga rápido: silencio de verdad
duck = np.ones(N)
a, b = int(11.4 * SR), int(11.95 * SR)
duck[a:b] = np.exp(-np.arange(b - a) / (0.09 * SR))
k = int(0.25 * SR)
duck[b : b + k] = np.linspace(duck[b - 1], 1, k)
wet *= duck[:, None]

mix = dry + wet * 0.9
tm = np.arange(N) / SR
master = np.minimum(tm / 0.3, 1) * np.clip((54.9 - tm) / 2.6, 0, 1) ** 1.6
mix *= master[:, None]
mix = np.tanh(mix * 1.5) / 1.5
mix *= 0.89 / np.max(np.abs(mix))

os.makedirs(os.path.join(os.path.dirname(os.path.abspath(__file__)), "out"), exist_ok=True)
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out", "musica.wav")
with wave.open(path, "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((mix * 32767).astype("<i2").tobytes())
rms = lambda a0, b0: 20 * np.log10(np.sqrt(np.mean(mix[int(a0 * SR) : int(b0 * SR)] ** 2)) + 1e-9)
print("ok", path)
for a0, b0 in ((0, 4.6), (4.6, 11.4), (11.4, 13.2), (13.2, 24), (24, 28.8), (28.8, 38.4), (38.4, 43.2), (43.2, 46.8), (46.8, 52)):
    print(f"  {a0:5.1f}–{b0:5.1f} s  {rms(a0, b0):6.1f} dB RMS")
