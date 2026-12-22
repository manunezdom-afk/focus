#!/usr/bin/env python3
"""Partitura del tráiler 3: 75 s a 120 pulsos por minuto (un pulso = 0,5 s; cada corte cae en un golpe).

    python3 musica/musica.py            → out/musica.wav (48 kHz, estéreo, 24 bits)

Actos: ruido y tormenta (re menor) · tiempo detenido · nace la marca · el producto ·
        «Respira.» casi en silencio · amanecer a orquesta completa (si♭–do–re m–fa) · marca final en fa mayor."""
import os, sys, time, wave
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from orquesta import *
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'); DUR = 75.0; NN = int(DUR * SR); t0_ = time.time()

# ───────── mesa de mezcla ─────────
FAM = dict(lead='m', pad='m', brass='m', osti='m', bass='m', vox='m', braam='m', perc='f', boom='f', sfx='f'); TAG = ['sfx']
def tagged(fn, stem):
    def w(*a, **k): x = fn(*a, **k); TAG[0] = stem; return x
    return w
for _s, _f in dict(pad='strings', brass='brass', osti='spicc', bass='bass', braam='braam', boom='boom').items(): globals()[_f] = tagged(globals()[_f], _s)
choir = tagged(choir, 'vox'); bell, piano, pluck = tagged(bell, 'lead'), tagged(piano, 'lead'), tagged(pluck, 'lead')
class Group:
    """Un acto con sus pistas y sus salas. «gate» cierra el acto (colas incluidas)."""
    def __init__(s, a, b, tail=6.0): s.a, s.n = a, int((b - a + tail) * SR); s.b = {}; s.duck = []; s.gates = []
    def bus(s, k):
        if k not in s.b: s.b[k] = np.zeros((s.n, 2), np.float32)
        return s.b[k]
    def put(s, bus, t, x, g=1.0, pan=0.0, room=0.0, hall=0.0, cath=0.0):
        tag = TAG[0]; TAG[0] = 'sfx' if bus != 'mus' else 'pad'; k = tag if bus == 'mus' and FAM.get(tag) == 'm' else 'boom' if bus == 'sfx' and tag == 'boom' else 'pad' if bus == 'mus' else bus
        x = st(np.asarray(x, float)) * g
        if pan: a = (np.clip(pan, -1, 1) + 1) * PI / 4; x = x * np.array([np.cos(a), np.sin(a)]) * 1.414
        i = int(round((t - s.a) * SR)); x = x[-i:] if i < 0 else x; i = max(i, 0); x = x[:s.n - i]
        if len(x) == 0: return
        j = i + len(x); s.bus(k)[i:j] += x; m = FAM[k]
        for q, v in (('room', room), ('hall', hall), ('cath', cath)):
            if v: s.bus(m + q)[i:j] += x * v
    def pump(s, t, depth=.5, rel=.22): s.duck.append((t, depth, rel))
    def render(s):
        """Devuelve las pistas del acto: instrumentos secos más «salam» y «salaf» (reverberación de la música y de los golpes)."""
        tt = s.a + np.arange(s.n) / SR; d = np.ones(s.n, np.float32); o = {k: s.b[k] for k in FAM if k in s.b}
        for t, k, r in s.duck: i = max(0, int((t - s.a - .004) * SR)); j = min(s.n, i + int(r * 6 * SR)); q = tt[i:j] - t; d[i:j] = np.minimum(d[i:j], 1 - k * np.exp(-np.maximum(q, 0) / r))
        for m in 'mf':
            w = [conv(s.b[m + q], IR[q]) for q in ('room', 'hall', 'cath') if m + q in s.b]
            if w: o['sala' + m] = sum(w)
        for k in o:
            if FAM.get(k, k[-1]) == 'm': o[k] = o[k] * d[:, None]
            for a, b, v, f in s.gates: o[k] = o[k] * (1 - (1 - v) * sm((tt - a) / f) * (1 - sm((tt - b) / f)))[:, None].astype(np.float32)
        return o
IR = dict(room=ir(.55, .004, 1.0, 5) * .9, hall=ir(2.4, .018, .9, 6) * .9, cath=ir(5.2, .030, .8, 7) * .9)
G = None; groups = []
def act(a, b, tail=6.0):
    global G; G = Group(a, b, tail); groups.append(G)

# ───────── combinaciones ─────────
# Nota del subgrave de cada golpe, según el acorde que suena (Hz).
SUBS = ((0, 36.7), (6.5, 58.3), (7.5, 38.9), (8.5, 32.7), (9.25, 55), (10, 36.7), (23, 58.3), (24, 32.7), (25, 36.7), (27, 58.3), (29, 32.7), (29.5, 36.7), (33, 58.3), (34.25, 32.7), (35.5, 36.7), (40, 58.3), (42, 32.7), (43, 36.7), (54, 58.3), (56, 32.7), (58, 36.7), (60, 55), (62, 58.3), (64, 32.7), (66, 43.65))
def IMPACT(t, k=1.0, big=1.0, pump=.75, sub=True, bright=1.0):
    """Golpe de tráiler: subgrave, cuerpo, metal y polvo."""
    if sub: G.put('sfx', t, boom(1.6 + 2.0 * big, next(h for q, h in reversed(SUBS) if t >= q - .01), 135, .45 + .75 * big), .80 * k)
    G.put('perc', t, taiko(), .60 * k, hall=.20, cath=.18 * big); G.put('sfx', t, crack(1.4, .06 + .07 * big, 260, 6500), .34 * k * bright, hall=.35, cath=.22 * big)
    if big > .6: G.put('sfx', t, metal(rng.uniform(120, 210), 2.6, 1, .5 + .6 * big), .13 * k * bright, cath=.8); G.put('perc', t, cym(3.6, 1, .9 + .4 * big), .24 * k * bright, hall=.25); G.put('sfx', t + .01, debris(1.4, 300), .16 * k * bright, hall=.4)
    if pump: G.pump(t, pump, .16 + .20 * big)
def CHORD(t, d, notes, fn, g, **k):
    kw = {q: k.pop(q) for q in ('hall', 'cath') if q in k}
    for m in notes: G.put('mus', t, fn(m, d, **k), g, **kw)
def ROLL(t0, t1, fn, v0, v1, g, step=.0625, pw=1.6, **k):
    n = int(round((t1 - t0) / step))
    for i in range(n): q = i / max(1, n - 1); G.put('perc', t0 + i * step + rng.normal() * .003, fn(v0 + (v1 - v0) * q ** pw), g * rng.uniform(.82, 1.08), pan=rng.uniform(-.3, .3), **k)
def OSTI(t0, t1, pat, g0, g1=None, step=.125, oct=(0, 12), acc=4, tau=.085, hall=.16):
    """Motor de cuerdas: semicorcheas con acento al pulso."""
    g1 = g0 if g1 is None else g1; n = int(round((t1 - t0) / step))
    for i in range(n):
        t = t0 + i * step; q = i / max(1, n - 1); m = pat(t, i) if callable(pat) else pat[i % len(pat)]; v = (1.0 if i % acc == 0 else .66) * rng.uniform(.9, 1.08)
        for j, o in enumerate(oct): G.put('mus', t + rng.normal() * .003, spicc(m + o, v, tau), (g0 + (g1 - g0) * q) * (1, .62, .5)[j], pan=(-.18, .22, 0)[j], hall=hall)
def ARP(*tab):
    """Arpegio por acordes: (desde, raíz, 'M' mayor | 'm' menor). Grados 1-5-8-5-3-5-8-10."""
    def f(t, i): _, r0, q = next(x for x in reversed(tab) if t >= x[0] - 1e-6); h = 4 if q == 'M' else 3; return r0 + (0, 7, 12, 7, h, 7, 12, 12 + h)[i % 8]
    return f
def PULSE(t0, t1, root, g, step=.25, d=.21, c=(1400, 500, 240)):
    for i in range(int(round((t1 - t0) / step))): t = t0 + i * step; G.put('mus', t, bass(root(t) if callable(root) else root, d, 1.0 if i % 2 == 0 else .78, c), g)
def pick(tab): return lambda t, i=0: next(v for a, v in reversed(tab) if t >= a - 1e-6)

# ═════════ ACTO 1 · RUIDO (0–10) ═════════
act(0, 10)
CHORD(0, 4.6, (38, 45), strings, .30, a=1.6, dark=True, shape=seq((0, .35), (1, 1)), hall=.4); G.put('mus', 0, strings(26, 4.6, 1, a=1.4, dark=True), .34)
for i in range(5): G.put('sfx', i * .5, tick((2300, 1850)[i % 2]), .15 + .012 * i, pan=(-.25, .25)[i % 2], room=.5, hall=.20)
for i in range(16): t = 2.5 + i * .125; G.put('sfx', t, tick((2300, 1850, 2600, 2050)[i % 4]), (.13 + .010 * i) * (1 if i % 4 == 0 else .6), pan=.6 * np.sin(i * 2.1), room=.5, hall=.16)
for t, m, v in ((.25, 69, .50), (1.0, 74, .55), (1.75, 72, .45), (2.5, 65, .5), (3.25, 64, .55), (4.0, 63, .6)): G.put('mus', t, piano(m, v), .50, pan=.1, hall=.55, cath=.2)
flap = lambda t: 260 + 1500 * np.clip(np.sin(TAU * 2.9 * t + 1.2 * np.sin(TAU * .7 * t)), 0, 1) ** 2
G.put('sfx', 0, crackle(2.6, flap, 1400, 7500), .075, room=.3); G.put('sfx', 2.3, crackle(2.3, lambda t: 900 + 2600 * t / 2.3, 1300, 8000), .085, room=.3, hall=.2)
G.put('sfx', 0, noise(4.6, 180, 900, seq((0, .25), (2.5, .6), (4.6, 2.2)), .5), .55)
for t, v in ((1.5, .40), (2.5, .55), (3.5, .75)): G.put('sfx', t, heart(v), .85)
IMPACT(2.5, .42, .5, .3, bright=.6); G.put('sfx', 2.18, whoosh(.55, .62, 300, 3600), .16)
for m in (62, 63, 69): G.put('mus', 2.5, strings(m, 2.0, 1, a=.5, r=.05, trem=.75, shape=lambda q: .15 + .85 * q ** 2), .62, hall=.3)
G.put('sfx', 2.9, riser(1.6, 1, 73, 294), .32, hall=.2); ROLL(3.5, 4.5, taikom, .12, .75, .40, .125, hall=.2)
# Tormenta.
IMPACT(4.5, 1.0, 1.0); G.put('mus', 4.5, braam(26, 3.4), .60, cath=.42); G.put('mus', 6.5, braam(22, 2.4), .62, cath=.42); G.put('mus', 7.5, braam(27, 2.6, tau=1.0), .66, cath=.42)
for t, v, near in ((4.5, 1.0, 1), (5.5, .62, .8), (6.25, .42, .5), (6.5, 1.0, 1), (7.0, .70, .9), (7.25, .62, .9), (7.5, .6, .7), (8.5, .7, 1), (9.25, .75, 1)): G.put('sfx', t, thunder(3.4, near), .46 * v, pan=rng.uniform(-.4, .4), hall=.22)
G.put('sfx', 4.4, noise(3.2, 45, 420, seq((0, .4), (.15, 2.2), (3.2, 1.7)), .55), .62); G.put('sfx', 4.4, noise(5.7, 500, 3200, seq((0, .4), (.2, .9), (3.0, 1.1), (5.6, 2.4)), .6), .34); G.put('sfx', 4.5, crackle(5.5, lambda t: 1500 + 900 * t, 1200, 8000), .075, hall=.15)
for t, k in zip(np.arange(4.5, 10, .125), 'B..mB.m.B..mm.mmB.m.B.mmB.mmB.mmBmmmBmmm'):
    if k != '.': G.put('perc', t, taiko() if k == 'B' else taikom(), (.62 if k == 'B' else .34) * (.85 + .30 * (t - 4.5) / 5.5), pan=0 if k == 'B' else rng.uniform(-.5, .5), hall=.26, cath=.06); k == 'B' and G.pump(t, .35, .12)
IMPACT(6.5, .80, .8); IMPACT(7.5, .92, 1.0); IMPACT(8.5, .85, .8); IMPACT(9.25, .9, .8)
MOT = pick([(0, (50, 50, 53, 50, 52, 50, 53, 55)), (7.5, (51, 51, 55, 51, 53, 51, 55, 56)), (8.5, (52, 52, 55, 52, 53, 52, 55, 58)), (9.25, (57, 57, 61, 57, 58, 57, 61, 64))]); OSTI(4.5, 9.98, lambda t, i: MOT(t)[i % 8], .95, 1.55)
for t, d, N in ((4.5, 2.0, (50, 57, 62, 63)), (6.5, 1.0, (46, 53, 62, 65)), (7.5, 1.0, (51, 58, 63, 67)), (8.5, .75, (52, 58, 64, 67)), (9.25, .73, (57, 61, 64, 70))):
    CHORD(t, d, N, brass, .60 + .05 * (t - 4.5), v=.85, a=.03, r=.08, shape=lambda q: .72 + .28 * q, hall=.28); CHORD(t, d, [m + 12 for m in N[1:]], choir, .55 + .11 * (t - 4.5), vow='a', a=.06, r=.10, shape=lambda q: .6 + .4 * q, cath=.30)
G.put('sfx', 7.5, riser(2.5, 1, 147, 1175, 300, 11000, 2.0), .62, hall=.2); ROLL(8.75, 10, snare, .15, 1.0, .30, .0625, hall=.2); G.put('perc', 8.6, rcym(1.4), .55); G.put('sfx', 9.4, whoosh(.62, .93, 300, 7000), .30)
G.gates += [(9.985, 99, .10, .02), (10.3, 99, 0, 1.6)]

# ═════════ TIEMPO DETENIDO (10–14.5) ═════════
act(10, 14.5, 1.0)
G.put('sfx', 10, boom(4.2, 30, 105, 1.5, 1.4), .95); G.put('sfx', 10, crack(1.0, .030, 700, 9000), .30, cath=.75)
t = T(4.2); G.put('sfx', 10.02, np.stack([np.sin(TAU * 3140 * t), np.sin(TAU * 3147 * t)], 1) * (np.exp(-t / 1.3) * sm(t / .06))[:, None], .014, cath=.6)
CHORD(10.5, 2.8, (62, 69, 76, 81), choir, .30, vow='u', a=1.1, r=.5, cath=.8, air=.10); CHORD(10.6, 2.7, (38, 50), strings, .22, a=1.2, r=.4, dark=True, cath=.4)
for t, m, v in ((10.5, 69, .62), (11.25, 74, .66), (12.0, 76, .60)): G.put('mus', t, piano(m, v, 3.0), .62, cath=.65)
for q, v in ((11.0, .60), (12.0, .66), (13.0, .78)): G.put('sfx', q, heart(v), 1.0)
G.put('sfx', 10.1, crackle(3.2, 55, 2500, 9000), .040, cath=.5)
d = 1.27; q = T(d) / d; G.put('sfx', 13.23, braam(26, 2.6, tau=.7)[::-1][-len(q):] * (q ** 2.2)[:, None], .85); G.put('perc', 13.23, rcym(d), .75); G.put('sfx', 13.23, riser(d, 1, 98, 1568, 200, 12000, 2.8), .85); G.put('sfx', 13.23, crackle(d, lambda t: 400 + 9000 * (t / d) ** 2, 1200, 9000) * (.3 + q ** 1.5)[:, None], .15); ROLL(13.5, 14.5, taikom, .08, .8, .34, .0625, hall=.1)
G.gates += [(14.49, 99, 0, .010)]

# ═════════ ACTO 2 · NACE LA MARCA (15–21) ═════════
act(15, 21)
IMPACT(15, 1.0, 1.5, .85); G.put('mus', 15, braam(26, 5.0, tau=1.7, top=1.0), .74, cath=.60); G.put('sfx', 15, boom(4.5, 27, 150, 1.7, 2.2), .55); G.put('sfx', 15, metal(82, 4.5, 1, 1.6), .20, cath=.9); ROLL(15.0, 15.26, taiko, 1, .5, .40, .085, hall=.3)
G.put('sfx', 15.05, crackle(2.0, lambda t: 5200 * np.exp(-t / .8) + 1500, 2600, 13000, .0025), .11, hall=.30); G.put('sfx', 15.1, whoosh(1.7, .93, 900, 9500, 1, -.9, .9), .20, hall=.4)
CHORD(15.35, 1.40, (74, 81, 86, 88), strings, .34, a=.8, r=.2, trem=.35, shape=lambda q: .2 + .8 * q ** 2, hall=.5); CHORD(15.35, 1.42, (57, 62, 69, 74), choir, .42, vow='a', vow0='u', a=.6, r=.2, shape=lambda q: .2 + .8 * q ** 2, cath=.6)
IMPACT(16.75, .62, .9, .5, bright=.8)
BIRTH = ((16.75, 1.0, (34, 46, 53, 62, 65, 70)), (17.75, .75, (34, 46, 53, 60, 65, 69)), (18.5, 1.0, (41, 45, 53, 60, 65, 72)), (19.5, 1.45, (36, 48, 55, 60, 67, 74)))
for t, d, N in BIRTH: CHORD(t, d, N[1:4], strings, .50, a=.10, r=.35, hall=.4); CHORD(t, d, N[2:], choir, .50, vow='a', a=.12, r=.5, cath=.55); CHORD(t, d, N[1:3], brass, .46, v=.55, a=.12, r=.4, hall=.4)
MARCA = ((0, 77), (.25, 84), (.5, 86), (.75, 81))                    # motivo de la marca: fa–do–re–la
for i, (q, m) in enumerate(MARCA): G.put('mus', 16.75 + q, bell(m), .46, pan=(-.3, .3)[i % 2], cath=.55); G.put('mus', 18.5 + q, bell(m - 12, 1), .34, pan=(.3, -.3)[i % 2], cath=.5)
for q, m in ((19.5, 79), (19.75, 86), (20.0, 88)): G.put('mus', q, bell(m), .42, cath=.6)
PULSE(17.5, 20.9, pick([(0, 34), (18.5, 41), (19.5, 36)]), .34); IMPACT(17.5, .50, .5, .4); IMPACT(18.5, .55, .6, .45); IMPACT(19.5, .62, .8, .5, bright=.8)
for i in range(14): t = 17.5 + i * .25; i % 2 == 0 and (G.put('perc', t, kick(), .52), G.pump(t, .45, .13)); G.put('perc', t + .125, hat(), .10, pan=.3)
for q in (17.36, 18.36): G.put('sfx', q, whoosh(.5, .35, 700, 6500), .15, hall=.4)
G.put('sfx', 19.95, riser(1.04, 1, 220, 1760, 400, 12000, 2.2), .55); G.put('perc', 19.9, rcym(1.1), .48); G.put('sfx', 20.3, whoosh(.78, .90, 200, 7500, 1, 0, 0), .40)
G.gates += [(20.985, 99, .35, .02)]

# ═════════ ACTO 3 · EL PRODUCTO (21–49.5) ═════════
act(21, 49.5)
def GROOVE(t0, t1, k=1.0, snr=True, busy=1):
    for i in range(int(round((t1 - t0) / .125))):
        t = t0 + i * .125; b = i % 16
        if b in (0, 4, 8, 12): G.put('perc', t, kick(), .66 * k); G.pump(t, .52, .13)
        if b in ((0, 6, 10) if busy == 1 else (0, 3, 6, 8, 11, 14)): G.put('perc', t, taiko(), .30 * k, hall=.15)
        if snr and b in (4, 12): G.put('perc', t, snare(), .27 * k, hall=.28)
        if busy > 1 and b in (2, 7, 9, 13, 15): G.put('perc', t, taikom(), .20 * k, pan=rng.uniform(-.6, .6), hall=.18)
        G.put('perc', t, hat(1, .018 if b % 4 != 2 else .06), (.13 if b % 4 == 2 else .07) * k, pan=(-.35, .35)[i % 2])
IMPACT(21, .85, 1.0); IMPACT(22, .55, .7, .4); IMPACT(23, .55, .7, .4); IMPACT(23.5, .5, .5, .4, sub=False); IMPACT(24, .62, .7, .4)
for q, f in ((21, 210), (22, 260), (23, 180), (23.5, 300), (24, 230)): G.put('sfx', q, metal(f, 2.0, 1, .5), .16, hall=.5, cath=.25); G.put('sfx', q - .20, whoosh(.42, .48, 900, 8000), .13)
GROOVE(21, 24.5, .9); PULSE(21, 25, pick([(0, 26), (23, 34), (24, 36)]), .42, .125, .11, (2400, 900, 300)); OSTI(21, 25, ARP((0, 62, 'm'), (23, 58, 'M'), (24, 60, 'M')), .55, .85, oct=(0,), hall=.25)
for t, d, N in ((21, 1.95, (38, 50, 57, 65)), (23, .95, (34, 46, 53, 62)), (24, .95, (36, 48, 55, 64))): CHORD(t, d, N, strings, .34, a=.06, r=.2, hall=.3); CHORD(t, d, N[1:3], brass, .50, v=.60, a=.06, r=.2, shape=lambda q: .55 + .45 * q, hall=.3)
G.put('sfx', 24.0, whoosh(1.0, .80, 200, 5200, 1, -1, 1), .36); G.put('sfx', 24.0, riser(1.0, 1, 146, 1175), .40); G.put('sfx', 24.62, bell(98, 1, 1.2, .4), .10, hall=.6); G.put('perc', 24.0, rcym(1.0), .32)
# Emerge del agua.
IMPACT(25, .90, 1.0); G.put('sfx', 25, noise(1.8, 350, 7500, lambda t: 7 * np.exp(-t / .28) * sm(t / .01) + .7 * np.exp(-t / .9)), .34, hall=.4); G.put('sfx', 25.05, crackle(1.6, lambda t: 2200 * np.exp(-t / .45), 900, 5200, .008), .11, hall=.35)
P11 = ((25, 2.0, (26, 50, 57, 62, 65)), (27, 2.0, (22, 46, 53, 62, 65)), (29, .5, (24, 48, 55, 60, 64)))
for t, d, N in P11: CHORD(t, d, N[1:], strings, .42, a=.10, r=.25, hall=.35); CHORD(t, d, N[1:3], brass, .56, v=.62, a=.08, r=.25, hall=.35); CHORD(t, d, [m + 12 for m in N[2:]], choir, .22, vow='o', a=.2, r=.4, cath=.5)
GROOVE(25, 29.25, .95); PULSE(25, 29.4, pick([(0, 26), (27, 34), (29, 36)]), .44, .125, .11, (2400, 900, 300)); OSTI(25, 29.4, ARP((0, 62, 'm'), (27, 58, 'M'), (29, 60, 'M')), .60, .72, oct=(0, 12), hall=.25)
IMPACT(26, .60, .8, .5); [G.put('mus', 26 + i * .0625, bell(m), .26, pan=.5 * np.sin(i * 2), cath=.45) for i, m in enumerate((74, 77, 81, 86, 89))]
for q, m in ((27, 86), (27.5, 89)): G.put('mus', q, bell(m), .36, cath=.5); G.put('sfx', q - .12, whoosh(.5, .45, 700, 6000), .16, hall=.3); G.put('mus', q, pluck(m - 12), .55, hall=.4)
ROLL(29.0, 29.5, taikom, .4, 1, .36, .0625, hall=.2); G.put('sfx', 29.0, whoosh(.75, .68, 300, 7000, 1, .9, -.9), .34)
# La voz: un acorde que pronuncia vocales. Cada palabra empuja el campo de barras.
IMPACT(29.5, .60, .7, .4); CHORD(29.5, 3.42, (38, 45, 50), strings, .30, a=.4, r=.05, dark=True, shape=lambda q: .5 + .5 * q, hall=.3); CHORD(31.2, 1.72, (57, 62, 64, 67), strings, .36, a=.6, r=.04, trem=.6, shape=lambda q: .2 + .8 * q * q, hall=.3)
WORDS = (('aa', 30.0), ('uo', 30.2), ('a', 30.45), ('a', 30.5), ('ue', 30.6), ('e', 30.8), ('a', 30.85), ('oe', 30.95), ('i', 31.2), ('e', 31.25), ('eo', 31.35), ('ea', 31.6), ('o', 31.75), ('i', 31.8), ('aa', 31.9), ('a', 32.1), ('a', 32.15), ('oo', 32.25), ('i', 32.4), ('ea', 32.45))
n = int(3.0 * SR); tt = 29.9 + np.arange(n) / SR; amp = np.zeros(n); W = {v: np.zeros(n) for v in 'aeiou'}
for i, (vv, q) in enumerate(WORDS):
    x = tt - q; e = np.where(x > 0, sm(x / .025) * np.exp(-np.maximum(x - .05, 0) / .15), 0) * (.75 + .25 * len(vv)); amp = np.maximum(amp, e); nx = WORDS[i + 1][1] if i + 1 < len(WORDS) else q + .4; on = (tt >= q - .02) & (tt < nx - .02); k = sm((tt - q) / max(.08, (nx - q) * .8)); W[vv[0]] += on * (1 - k if len(vv) > 1 else 1); W[vv[-1]] += on * (k if len(vv) > 1 else 0); G.put('sfx', q, filt(nz(.045, 2), 3200, 9000) * np.exp(-T(.045) / .012)[:, None], .045)
ker = np.hanning(int(.03 * SR)); ker /= ker.sum(); W = {k: np.convolve(v, ker, 'same') for k, v in W.items()}
for m, g in ((38, 1.0), (50, 1.0), (57, .7), (62, .8), (65, .6), (72, .35)): off = int(rng.integers(NT)); x = sum(cut(table('voz' + v, m, a_ch(v), 7, seed=8), n, off) * w[:, None] for v, w in W.items()); G.put('mus', 29.9, np.tanh(x * .55) * amp[:, None], .20 * g, hall=.22)
G.put('sfx', 29.9, noise(3.0, 500, 3600, lambda t: np.interp(t, np.arange(n) / SR, amp) * 1.4), .22, hall=.3)
for i in range(14): G.put('mus', 29.5 + i * .25, bass(26, .2, .8 if i % 2 else 1, (700, 300, 160)), .30)
for q in (30.5, 31.5, 32.0, 32.5, 32.75): G.put('perc', q, taiko(), .34, hall=.2)
G.put('sfx', 31.6, riser(1.36, 1, 110, 880, 300, 11000, 2.4), .62); ROLL(32.0, 32.95, snare, .1, 1, .30, .0625, hall=.15); G.put('perc', 31.9, rcym(1.06), .50)
IMPACT(33, 1.0, 1.2, .8); G.put('mus', 33, braam(34, 2.4, third=4), .62, cath=.45); IMPACT(34.25, .78, .8, .6); G.put('mus', 34.25, braam(36, 1.8, tau=.8, third=4), .46, cath=.4)
for t, d, N in ((33, 1.25, (46, 53, 58, 62, 65)), (34.25, 1.2, (48, 55, 60, 64, 67))): CHORD(t, d, N, strings, .46, a=.05, r=.2, hall=.35); CHORD(t, d, N[:3], brass, .74, v=.88, a=.035, r=.2, hall=.35); CHORD(t, d, [m + 12 for m in N[2:]], choir, .46, vow='a', a=.06, r=.35, cath=.5)
GROOVE(33, 35.375, 1.05, busy=2); PULSE(33, 35.45, pick([(0, 34), (34.25, 36)]), .48, .125, .11, (2800, 1100, 340)); OSTI(33, 35.45, ARP((0, 58, 'M'), (34.25, 60, 'M')), .85, .95)
for i, (q, m) in enumerate(((33, 77), (33.25, 82), (33.5, 86), (34.25, 79), (34.5, 84), (34.75, 88))): G.put('mus', q, bell(m), .30, pan=(-.3, .3)[i % 2], cath=.45)
G.put('sfx', 35.05, whoosh(.75, .60, 300, 6500, 1, -.9, .9), .32)
# Los bloques del día: todo se tensa y cae.
IMPACT(35.5, .55, .7, .4); CHORD(35.5, 1.95, (38, 50, 57), strings, .40, a=.15, r=.05, dark=True, trem=.4, shape=lambda q: .5 + .5 * q, hall=.3); CHORD(36.0, 1.45, (74, 77, 80), strings, .34, a=.5, r=.04, trem=.7, shape=lambda q: q ** 1.6, hall=.3)
for i in range(16): t = 35.5 + i * .125; G.put('mus', t, pluck((62, 69, 65, 69)[i % 4], .8 if i % 4 else 1), .52 + .02 * i, pan=(-.4, .4)[i % 2], hall=.25); i % 4 == 0 and G.put('perc', t, kick(), .55); G.put('sfx', t, tick((2300, 1850)[i % 2]), .10, room=.4)
t = T(.56); ph = np.cumsum(np.geomspace(1900, 170, len(t))) / SR; G.put('sfx', 36.92, np.stack([np.sin(TAU * ph), np.sin(TAU * ph * 1.007)], 1) * ((t / .56) ** 1.4)[:, None], .13, hall=.3); G.put('sfx', 36.7, riser(.77, 1, 98, 392, 200, 6000, 2.6), .55); G.put('sfx', 36.95, noise(.52, 40, 260, lambda t: 5 * (t / .52) ** 2), .5)
IMPACT(37.5, 1.10, 1.5, .9); G.put('mus', 37.5, braam(26, 2.2, tau=.9), .70, cath=.5); G.put('sfx', 37.5, metal(98, 3.0, 1, 1.1), .30, cath=.6); G.put('sfx', 37.5, noise(1.2, 60, 900, lambda t: 9 * np.exp(-t / .12)), .5, hall=.3); G.put('sfx', 37.52, crackle(1.3, lambda t: 7000 * np.exp(-t / .3), 1500, 11000, .003), .13, hall=.3)
ROLL(38.0, 38.5, taikom, .4, .9, .30, .125, hall=.25)
# La propuesta: aire, un toque y listo.
G.put('sfx', 38.36, whoosh(.55, .40, 600, 6000), .20, hall=.4); IMPACT(38.5, .42, .5, .3, bright=.6)
for t, d, N in ((38.5, .75, (41, 53, 60, 65, 69)), (39.25, .78, (36, 52, 60, 67, 72))): CHORD(t, d, N, strings, .32, a=.06, r=.25, hall=.4); CHORD(t, d, N[2:], choir, .20, vow='o', a=.1, r=.4, cath=.5)
for i, m in enumerate((65, 69, 72, 77, 81, 77, 72, 76, 79, 84, 79, 76)): G.put('mus', 38.5 + i * .125, pluck(m), .46, pan=(-.35, .35)[i % 2], hall=.35)
G.put('sfx', 39.25, tick(1500), .34, room=.6); G.put('perc', 39.25, kick(), .5); [G.put('mus', 39.70 + i * .085, bell(m, 1, 2.0, .7), .38, cath=.4) for i, m in enumerate((84, 91))]; G.put('sfx', 39.35, riser(.64, 1, 131, 523, 400, 9000), .30)
# La ciudad del calendario: cada costumbre enciende una nota más alta.
LUZ = ((41.0, 62, .55), (41.5, 65, .60), (42.0, 67, .65), (42.25, 69, .65), (42.5, 72, .70), (42.75, 74, .72), (43.0, 77, .80), (43.25, 79, .80), (43.5, 81, .85), (43.75, 84, .9), (44.0, 86, 1.0))
IMPACT(40, .62, .8, .4)
for t, d, N in ((40, 2.0, (34, 46, 53, 58, 62)), (42, 1.0, (36, 48, 55, 60, 64)), (43, 1.0, (38, 50, 57, 62, 65)), (44, .5, (40, 52, 55, 60, 67))): q = (t - 40) / 4; CHORD(t, d, N[1:], strings, .36 + .22 * q, a=.10, r=.2, hall=.35); CHORD(t, d, [m + 12 for m in N[2:]], choir, .22 + .42 * q, vow='a', vow0='o', a=.12, r=.3, cath=.5); CHORD(t, d, N[1:3], brass, .40 + .42 * q, v=.55 + .4 * q, a=.08, r=.2, hall=.35)
PULSE(40, 44.45, pick([(0, 34), (42, 36), (43, 38), (44, 40)]), .42, .125, .11, (2400, 900, 300)); OSTI(40, 44.45, ARP((0, 58, 'M'), (42, 60, 'M'), (43, 62, 'm'), (44, 60, 'M')), .45, 1.0); GROOVE(41, 44.25, .85)
for i, (t, m, v) in enumerate(LUZ): IMPACT(t, .38 * v, .45, .25, sub=i % 2 == 0, bright=.7); [G.put('mus', t, bell(m + o, 1, 2.6), .30 * v, pan=(-.35, .35)[i % 2], cath=.5) for o in (0, 12)]; G.put('mus', t, brass(m - 12, .22, .9, .025, .15), .60 * v, hall=.35); G.put('sfx', t, whoosh(.42, .12, 900, 7500), .12 * v, hall=.3)
ROLL(43.5, 44.5, snare, .15, 1, .26, .0625, hall=.2); G.put('sfx', 42.9, riser(1.6, 1, 117, 932), .48); G.put('perc', 43.2, rcym(1.3), .42)
# De noche, el aviso.
IMPACT(44.5, .62, 1.2, 0, bright=.35)
G.put('sfx', 44.4, noise(5.2, 60, 380, seq((0, 0), (.6, .8), (4.2, .8), (5.2, 0)), .25), .40); G.put('sfx', 44.4, crackle(5.2, 38, 1800, 7000, .006), .055, cath=.5)
def BUZZ(t0):
    d = .34; t = T(d); x = np.tanh(3 * np.sin(TAU * 172 * t)) * (.75 + .25 * np.sin(TAU * 43 * t)) * sm(t / .015) * sm((d - t) / .03); G.put('sfx', t0, st(filt(x, 120, 2600)) + filt(nz(d, 2), 900, 3800) * (x[:, None] * .10), .30, room=.5, hall=.12)
BUZZ(45.0); BUZZ(47.25); [G.put('mus', q + i * .11, bell(m, 1, 2.8, 1.1), .48, pan=.1, cath=.5) for q, N in ((45.13, (81, 86)), (47.38, (82, 89))) for i, m in enumerate(N)]
for t, d, N in ((44.7, 2.5, (41, 48, 57, 64, 67)), (47.25, 2.2, (34, 53, 58, 62, 72))): CHORD(t, d, N, strings, .27, a=.7, r=.7, dark=True, hall=.5); CHORD(t, d, N[2:], choir, .22, vow='o', a=.6, r=.8, cath=.7, air=.08)
for t, m in ((45.5, 72), (45.75, 76), (46.0, 81), (46.5, 79), (47.75, 77), (48.0, 74), (48.25, 72), (48.75, 69)): G.put('mus', t, piano(m, .62), .50, hall=.4, cath=.25)
for q in (45.5, 46.5, 47.5, 48.5): G.put('sfx', q, heart(.55), .70)
G.gates += [(49.0, 99, 0, 1.8)]

# ═════════ «RESPIRA.» (49.5–54) ═════════
act(49, 54, 1.0)
G.put('sfx', 49.0, noise(5.0, 90, 520, seq((0, 0), (.8, .55), (3.6, .5), (5, 1.2)), .3), .30); G.put('sfx', 49.4, crackle(1.85, lambda t: 130 + 420 * np.clip(np.sin(TAU * .51 * t * 1.6), 0, 1) ** 2, 1500, 6500), .050, cath=.3)
t = T(.5); G.put('sfx', 51.25, st(np.sin(TAU * np.cumsum(780 + 900 * np.exp(-((t - .035) / .03) ** 2) + 500 * t) / SR) * np.exp(-t / .055) * sm(t / .002)), .30, cath=.9); G.put('mus', 51.25, bell(89, 1, 4.0, 2.0), .34, cath=.9); G.put('mus', 51.27, piano(65, .6, 4.0), .60, cath=.6); G.put('mus', 51.27, piano(53, .5, 4.0), .50, cath=.5)
CHORD(51.3, 2.6, (53, 60, 67, 72), choir, .20, vow='u', a=1.2, r=.05, cath=.7, air=.12, shape=lambda q: .6 + 1.3 * q ** 3)
def BREATH(t0, d, up, g): t = T(d); q = t / d; c = np.geomspace(700, 2300, 6); x = np.stack([sweep(nz(d), c if up else c[::-1], 1.7, 2) for _ in (0, 1)], 1); G.put('sfx', t0, norm(x * (sm(q / .35) * sm((1 - q) / .45))[:, None]), g, cath=.25)
BREATH(51.45, .95, True, .085); BREATH(52.45, 1.0, False, .070)
CHORD(52.3, 1.62, (36, 48, 55, 60, 65, 70), strings, .60, a=.9, r=.02, trem=.35, shape=lambda q: .08 + .92 * q ** 2.6, hall=.35); CHORD(52.6, 1.32, (60, 65, 67, 72, 79), choir, .85, vow='a', vow0='u', a=.6, r=.02, shape=lambda q: .06 + .94 * q ** 2.4, cath=.5); CHORD(52.9, 1.02, (36, 43, 48, 53), brass, .90, v=1, a=.3, r=.02, shape=lambda q: .10 + .90 * q ** 2.2, hall=.3)
G.put('sfx', 52.3, riser(1.62, 1, 131, 1047, 250, 13000, 3.0), .95); G.put('perc', 52.2, rcym(1.72), .85); ROLL(52.9, 53.93, taikom, .05, 1, .50, .0625, 2.0, hall=.2); ROLL(53.2, 53.93, snare, .06, 1, .40, .0625, 2.0, hall=.2)
G.gates += [(53.925, 99, 0, .008)]

# ═════════ ACTO 4 · AMANECER (54–66) ═════════
act(54, 66, 1.5)
BARS = ((54, (34, 46, 53, 58, 62, 65)), (56, (36, 48, 55, 60, 64, 67)), (58, (38, 50, 57, 62, 65, 69)), (60, (33, 45, 53, 60, 65, 69)), (62, (34, 46, 53, 58, 62, 65, 70)), (64, (36, 48, 55, 60, 65, 67)), (65, (36, 48, 55, 58, 64, 67)))
THEME = ((54, .5, 65), (54.5, .5, 70), (55, 1.0, 74), (56, 1.0, 76), (57, .5, 74), (57.5, .5, 72), (58, .5, 74), (58.5, .5, 77), (59, 1.0, 81), (60, .5, 79), (60.5, .5, 77), (61, .5, 72), (61.5, .5, 77), (62, 1.0, 82), (63, .5, 81), (63.5, .5, 77), (64, 1.0, 79), (65, .375, 81), (65.375, .375, 82))
IMPACT(54, 1.15, 1.6, .85); G.put('mus', 54, braam(34, 3.4, tau=1.2, third=4), .66, cath=.5); G.put('sfx', 54, boom(4.0, 58.3, 150, 1.5, 2.2), .5); G.put('perc', 54, cym(5.0, 1, 1.9), .42, hall=.3)
for t, N in BARS:
    hi = t >= 62; k = 1.18 if hi else 1.0; d = 1.96 if t < 64 else .97 if t == 64 else .74; CHORD(t, d, N[1:], strings, .52 * k, a=.05, r=.18, hall=.32); CHORD(t, d, N[1:4], brass, .92 * k, v=.95, a=.04, r=.18, shape=lambda q: .82 + .18 * q, hall=.32); CHORD(t, d, [m + 12 for m in N[2:]], choir, .66 * k, vow='a', a=.07, r=.30, shape=lambda q: .8 + .2 * q, cath=.40); G.put('mus', t, st(bass(N[0], d, 1, (900, 700, 600))), .34)
    if hi: CHORD(t, d, [m + 24 for m in N[3:]], choir, .40, vow='a', a=.08, r=.3, cath=.45)
for t, d, m in THEME:
    hi = t >= 62; G.put('lead', t, brass(m - 12, d * .97, 1.0, .035, .14), 1.35, hall=.36); G.put('lead', t, brass(m, d * .97, .95, .030, .14, seed=6), (1.25 if hi else .85), pan=.12, hall=.34); G.put('lead', t, strings(m + 12, d * .98, 1, .05, .16), .80, hall=.34); G.put('lead', t, strings(m, d * .98, 1, .05, .16), .62, hall=.3); hi and G.put('lead', t, choir(m, d * .98, 1, 'a', a=.05, r=.25), .70, cath=.45)
OSTI(54, 65.74, ARP((0, 58, 'M'), (56, 60, 'M'), (58, 62, 'm'), (60, 53, 'M'), (62, 58, 'M'), (64, 60, 'M')), .95, 1.30); PULSE(54, 65.74, pick([(a, N[0]) for a, N in BARS]), .40, .25, .22, (1800, 800, 300)); BAR = pick(BARS); timp = tagged(lambda m, v: st(drum(float(hz(m)), 1.5, .45, .75, .05)) * .5 * v, 'sfx')
A, B = 'B..mB.m.S..mBmmm', 'B.mmB.mBS.mmBmBm'
for i in range(int(11.74 / .125)):
    t = 54 + i * .125; hi = t >= 62; c = (B if hi else A)[i % 16]; k = 1.15 if hi else 1.0; q = t + rng.normal() * .002
    if c == 'B': G.put('perc', q, taiko(), .74 * k, hall=.24, cath=.05); G.pump(t, .42, .12); G.put('perc', q, timp(BAR(t)[1], 1), .55 * k, hall=.35)
    if hi and c in 'BS': [G.put('mus', q, choir(m + 12, .13, 1.25, 'a', a=.018, r=.10, air=.16), .62, cath=.35) for m in BAR(t)[3:]]
    if c == 'S': G.put('perc', q, snare(), .56 * k, hall=.40); G.put('perc', q, taiko(), .50 * k, hall=.2); G.put('perc', q, tom(), .30 * k, hall=.3); G.pump(t, .42, .13)
    if c == 'm': G.put('perc', q, taikom(), .36 * k, pan=rng.uniform(-.6, .6), hall=.24)
    if hi and c == '.': G.put('perc', q, tom(), .20, pan=rng.uniform(-.7, .7), hall=.24)
    if i % 2 == 0: G.put('perc', t, hat(1, .05), .10, pan=(-.4, .4)[i // 2 % 2])
for t in (56, 58, 60, 62, 64): G.put('perc', t, cym(3.6, 1, 1.3), .34 if t < 62 else .46, hall=.25)
for t in (63, 65): G.put('perc', t, cym(2.4, 1, .8), .30, hall=.25)
# Cortes del montaje.
for t, k, b in ((57, .70, .7), (57.5, .48, .5), (58, .55, .5), (58.5, .82, 1.0), (59, .80, .9), (59.5, 1.05, 1.3), (60, .80, .9), (61, .82, 1.0), (61.5, .70, .7), (62, 1.15, 1.5), (64, .80, 1.0)): IMPACT(t, k, b, .5)
for t in (56.72, 58.22, 58.74, 60.72, 61.24): G.put('sfx', t, whoosh(.5, .55, 400, 7500, 1, *((-.9, .9) if rng.random() < .5 else (.9, -.9))), .30, hall=.2)
G.put('sfx', 59.5, metal(98, 2.4, 1, .9), .26, cath=.5); G.put('sfx', 59.5, crackle(.9, lambda t: 6000 * np.exp(-t / .25), 1500, 11000, .003), .11); [(G.put('sfx', 60 + i * .0625, tick(1700 + 160 * i), .26, pan=-.75 + .25 * i, room=.5), G.put('mus', 60 + i * .0625, bell(77 + (0, 4, 7, 12, 16, 19, 24)[i], 1, 1.6, .5), .24, pan=-.75 + .25 * i, cath=.4)) for i in range(7)]
for t0, d, g in ((54, 3.0, .11), (57, 1.5, .05), (61.5, .5, .10), (62, 3.6, .08)): G.put('sfx', t0, crackle(d, lambda t: 900 + 2600 * np.clip(np.sin(TAU * 5.6 * t), 0, 1) ** 3, 900, 5200, .006), g, hall=.15)
G.put('sfx', 54, noise(11.7, 240, 2600, seq((0, 2.0), (.8, .8), (8, .7), (11.7, 1.6)), .35), .22)
G.put('sfx', 63.9, riser(1.86, 1, 175, 1397, 300, 13000, 2.6), .80); G.put('perc', 64.0, rcym(1.76), .80); ROLL(64.75, 65.76, snare, .3, 1, .40, .0625, hall=.2); ROLL(64.75, 65.76, taikom, .4, 1, .40, .0625, hall=.2); G.put('sfx', 65.1, whoosh(.72, .92, 200, 8000, 1, 0, 0), .5)
G.put('sfx', 60.6, riser(1.29, 1, 175, 932, 300, 12000, 2.8), .62); G.put('perc', 60.7, rcym(1.19), .70); ROLL(61.25, 61.88, snare, .2, 1, .42, .0625, hall=.2); ROLL(61.25, 61.88, taikom, .3, 1, .42, .0625, hall=.2)
G.gates += [(61.885, 61.985, .07, .008), (65.76, 99, .16, .02), (65.95, 99, 0, .04)]

# ═════════ LA MARCA (66–75) ═════════
act(66, 75, 1.0)
IMPACT(66, 1.20, 1.8, .6); G.put('sfx', 66, boom(6.0, 43.65, 150, 2.3, 2.2), .62); G.put('mus', 66, braam(29, 5.4, tau=1.9, third=4), .74, cath=.6); G.put('perc', 66, cym(6.0, 1, 2.3), .42, cath=.3); G.put('sfx', 66, metal(87.3, 5.0, 1, 2.0), .16, cath=.8)
dec = lambda q: np.exp(-q * 2.1) * .9 + .1
CHORD(66, 4.6, (41, 53, 60, 65, 69, 72), strings, .60, a=.03, r=1.6, shape=dec, hall=.4); CHORD(66, 3.6, (41, 53, 60, 65), brass, 1.0, v=1, a=.03, r=1.2, shape=lambda q: np.exp(-q * 2.6), hall=.4); CHORD(66, 5.2, (65, 69, 72, 77, 81, 84), choir, .66, vow='a', a=.05, r=1.8, shape=dec, cath=.6); G.put('mus', 66, brass(84, 2.0, 1, .03, .8, shape=lambda q: np.exp(-q * 2.2)), .70, hall=.5)
CHORD(68.5, 5.2, (41, 48, 57, 60), strings, .22, a=1.0, r=1.0, dark=True, hall=.5); CHORD(68.5, 5.0, (65, 69, 72, 79), choir, .16, vow='o', a=1.2, r=1.0, cath=.7, air=.08)
for i, (q, m) in enumerate(MARCA): G.put('mus', 67.5 + q * 1.0, bell(m, 1, 4.0, 1.8), .50, pan=(-.25, .25)[i % 2], cath=.6); G.put('mus', 67.5 + q, piano(m - 12, .7), .50, hall=.4)
for q, m in ((69.0, 72), (69.0, 77), (69.0, 81), (69.0, 53), (70.5, 79), (71.0, 77), (72.0, 65), (72.0, 53)): G.put('mus', q, piano(m, .62, 4.0), .46, hall=.4, cath=.3)
G.put('mus', 69.0, bell(89, 1, 4.0, 1.8), .40, cath=.7); G.put('mus', 72.0, bell(84, 1, 3.4, 1.6), .26, cath=.7); G.put('sfx', 67.0, noise(8.0, 90, 480, seq((0, 0), (1, .5), (6, .45), (8, 0)), .3), .26)
G.gates += [(73.0, 99, 0, 1.95)]

# ───────── pistas a disco ─────────
OUT = os.path.join(ROOT, 'out/pistas'); os.makedirs(OUT, exist_ok=True); full = {}
for g in groups:
    i = int(round(g.a * SR))
    for k, x in g.render().items():
        if k not in full: full[k] = np.zeros((NN, 2), np.float32)
        j = min(NN, i + len(x)); full[k][i:j] += x[:j - i]
    g.b.clear()
for k, x in full.items(): np.save(os.path.join(OUT, k + '.npy'), x)
print(f'pistas: {", ".join(full)} · {time.time() - t0_:.0f} s', flush=True)
import runpy; runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'mezcla.py'), run_name='__main__')
