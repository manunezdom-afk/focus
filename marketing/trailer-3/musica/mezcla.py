#!/usr/bin/env python3
"""Mezcla y masterización: lee out/pistas/*.npy, ecualiza cada pista, sube y baja el volumen por escena
(así lo épico resalta de verdad) y limita. python3 musica/mezcla.py [--tabla]"""
import os, sys, wave
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from orquesta import *
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'); D = os.path.join(ROOT, 'out/pistas'); dB = lambda v: 10 ** (v / 20)
# pista: (dB, corte grave, estante bajo 60 Hz dB, presencia 2–6 kHz dB, aire > 7 kHz dB)
EQ = dict(lead=(2.0, 110, 0, 3.5, 3), pad=(-1.0, 70, -3, 3.5, 3), brass=(0.5, 60, -2, 4.0, 2), osti=(1.5, 120, 0, 4.0, 3), bass=(-3.5, 34, -7, 0, 0), vox=(1.0, 170, 0, 3.0, 4), braam=(1.0, 32, -7, 4.0, 2), perc=(0.0, 34, -5, 2.5, 1.5), boom=(-3.0, 28, -6, 0, 0), sfx=(0.0, 45, -3, 1.0, 1), salam=(-0.5, 130, 0, 1, 2), salaf=(-1.0, 110, 0, 1, 1))
# Volumen buscado por escena (LUFS): el arco dramático.
ARC = ((0, 2.5, -26), (2.5, 4.5, -19.5), (4.5, 7.5, -13), (7.5, 10, -11), (10, 10.5, -13.5), (10.5, 13.25, -23.5), (13.25, 14.49, -13.5), (15, 16.7, -11.5), (16.7, 21, -15), (21, 25, -14.5), (25, 29.5, -14), (29.5, 32.94, -18.5), (33, 35.5, -11.8), (35.5, 37.46, -17), (37.5, 38.5, -11.0), (38.5, 40, -18.5), (40, 42, -16.5), (42, 44.5, -13), (44.5, 49.2, -23), (49.5, 52.5, -29), (52.5, 53.92, -15), (54, 57, -9.4), (57, 61.88, -9.8), (61.99, 65.76, -8.0), (66, 68, -9.6), (68, 74.6, -19.5))
# Ajustes de una pista en un tramo (dB): en el amanecer manda la melodía, no los tambores.
REL = (('lead', 54, 66, 3.5), ('brass', 54, 66, 1.5), ('pad', 54, 66, 2.0), ('vox', 54, 62, 1.5), ('perc', 54, 57, -1.0), ('perc', 57, 66, -2.2), ('lead', 16.7, 21, 1.0), ('perc', 7.5, 10, -1.0), ('brass', 4.5, 10, 2.0), ('osti', 21, 29.5, 1.5))
def kw(x):
    m = flen(len(x) + 4096); f = np.fft.rfftfreq(m, 1 / SR); z = np.exp(2j * PI * f / SR); H = (1.53512485958697 - 2.69169618940638 / z + 1.19839281085285 / z ** 2) / (1 - 1.69065929318241 / z + .73248077421585 / z ** 2) * (1 - 2 / z + 1 / z ** 2) / (1 - 1.99004745483398 / z + .99007225036621 / z ** 2); return np.fft.irfft(np.fft.rfft(x, m, axis=0) * H[:, None].astype(np.complex64), m, axis=0)[:len(x)]
def lufs(p, a, b): return -.691 + 10 * np.log10(p[int(a * SR):int(b * SR)].mean() + 1e-12)
def shape(x, hp, low, pres, air):
    """Ecualizador en una sola pasada."""
    m = flen(len(x) + 4096); f = np.fft.rfftfreq(m, 1 / SR) + 1e-6; H = 1 / np.sqrt(1 + (hp / f) ** 4); H = H * dB(low / (1 + (f / 62) ** 4)); H = H * dB(pres * np.exp(-(np.log2(f / 3300) / 1.0) ** 2)); H = H * dB(air / (1 + (7000 / f) ** 3)); return np.fft.irfft(np.fft.rfft(x, m, axis=0) * H[:, None].astype(np.float32), m, axis=0)[:len(x)].astype(np.float32)
def main():
    tabla = '--tabla' in sys.argv; mix = 0; P = {}
    for k, (g, *e) in EQ.items():
        f = os.path.join(D, k + '.npy')
        if not os.path.exists(f): continue
        x = shape(np.load(f), *e) * dB(g); q = np.zeros(len(x), np.float32); tt = np.arange(len(x)) / SR
        for n_, a, b, v in REL:
            if n_ == k: q += v * np.clip((tt - a) / .02 + 1, 0, 1) * np.clip((b - tt) / .02, 0, 1)
        if q.any(): x = x * dB(q)[:, None].astype(np.float32)
        mix = mix + x
        if tabla: P[k] = (kw(x) ** 2).sum(1)
    n = len(mix); low = filt(mix, None, 105, 2); mix = mix + low.mean(1, keepdims=True) - low; E = (kw(mix) ** 2).sum(1)
    if tabla:
        print('tramo        total | ' + ' '.join(f'{k:>6s}' for k in P))
        for a, b, _ in ARC: print(f'{a:5.1f}–{b:5.2f} {lufs(E, a, b):6.1f} | ' + ' '.join(f'{lufs(v, a, b) - lufs(E, a, b):6.1f}' for v in P.values()))
        P.clear()
    # Fader por escena: rampas cortas justo antes del golpe; largas donde la música respira.
    pts, v0 = [], None
    for a, b, tgt in ARC: v = float(np.clip(tgt - lufs(E, a, b), -30, 14)); slow = a in (10.5, 68, 49.5); r = .55 if slow else .03; pts += [(a - (0 if slow else r), v0 if v0 is not None else v), (a + (r if slow else 0), v)]; v0 = v
    t = np.arange(n) / SR; q = np.array(pts); c = np.maximum.accumulate(q[:, 0]); mix = mix * dB(np.interp(t, c, q[:, 1]))[:, None]
    # Pegamento suave y saturación mínima.
    b = np.abs(mix).max(1); m = n // 48 * 48; p = b[:m].reshape(-1, 48).max(1); o = np.empty_like(p); y = 0.0; ka, kr = np.exp(-1 / 10), np.exp(-1 / 140)
    for i, v in enumerate(p.tolist()): y = v + (y - v) * (ka if v > y else kr); o[i] = y
    e = np.interp(np.arange(n), np.arange(len(o)) * 48 + 24, o); mix = mix * np.where(e > .55, (e / np.float32(.55)) ** (1 / 1.7 - 1), 1)[:, None]
    a = np.abs(mix); mix = np.where(a > .72, np.sign(mix) * (.72 + .30 * np.tanh((a - .72) / .30)), mix)
    CE = dB(-2.4); p = np.abs(mix).max(1)[:m].reshape(-1, 48).max(1); g = np.minimum(1, CE / np.maximum(p, 1e-9)); k = 6; pad = np.pad(g, k, 'edge'); g = np.min(np.stack([pad[i:len(pad) - 2 * k + i] for i in range(2 * k + 1)]), 0); w = np.hanning(9); w /= w.sum(); g = np.convolve(np.pad(g, 4, 'edge'), w, 'valid'); mix = np.clip(mix * np.interp(np.arange(n), np.arange(len(g)) * 48 + 24, g)[:, None], -CE, CE)
    print(f'limitador: reducción máxima {-20 * np.log10(g.min()):.1f} dB, activo {100 * (g < .97).mean():.0f} % del tiempo'); mix[:240] *= np.linspace(0, 1, 240)[:, None]; mix[-4800:] *= np.linspace(1, 0, 4800)[:, None]
    raw = (mix * 8388607).astype('<i4').reshape(-1, 1).view(np.uint8).reshape(-1, 4)[:, :3].tobytes()
    with wave.open(os.path.join(ROOT, 'out/musica.wav'), 'wb') as w: w.setnchannels(2); w.setsampwidth(3); w.setframerate(SR); w.writeframes(raw)
if __name__ == '__main__': main()
