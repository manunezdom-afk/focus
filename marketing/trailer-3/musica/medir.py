#!/usr/bin/env python3
"""Mide la mezcla: volumen por tramo, balance de bandas, silencios, golpes en los cortes y chasquidos. Dibuja out/musica.jpg."""
import os, sys, wave
import numpy as np
P = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '../out/musica.wav')
w = wave.open(P); SR, n = w.getframerate(), w.getnframes(); b = np.frombuffer(w.readframes(n), np.uint8).reshape(-1, 3).astype(np.int32); x = (((b[:, 0] | b[:, 1] << 8 | b[:, 2] << 16) << 8) >> 8).reshape(-1, 2) / 8388608
def K(x):
    """Ponderación K (ITU-R BS.1770) en frecuencia."""
    m = 1 << int(np.ceil(np.log2(len(x) + 4096))); f = np.fft.rfftfreq(m, 1 / SR) + 1e-6; z = np.exp(2j * np.pi * f / SR); H = (1.53512485958697 - 2.69169618940638 / z + 1.19839281085285 / z ** 2) / (1 - 1.69065929318241 / z + .73248077421585 / z ** 2) * (1 - 2 / z + 1 / z ** 2) / (1 - 1.99004745483398 / z + .99007225036621 / z ** 2); return np.fft.irfft(np.fft.rfft(x, m, axis=0) * H[:, None], m, axis=0)[:len(x)]
k = K(x); L = lambda a, b: -.691 + 10 * np.log10((k[int(a * SR):int(b * SR)] ** 2).mean(0).sum() + 1e-12)
S = [(0, 2.5, 'nota'), (2.5, 4.5, 'lluvia'), (4.5, 7.5, 'tormenta'), (7.5, 10, 'vórtice'), (10, 13.25, 'detenido'), (13.25, 14.5, 'implosión'), (14.52, 14.98, 'negro'), (15, 17.5, 'nace'), (17.5, 21, 'marca'), (21, 25, 'metal'), (25, 29.5, 'hoy'), (29.5, 33, 'voz'), (33, 35.5, 'agenda'), (35.5, 37.5, 'bloques'), (37.5, 38.5, 'caída'), (38.5, 40, 'propuesta'), (40, 44.5, 'ciudad'), (44.5, 49.5, 'aviso'), (49.5, 52.5, 'respira'), (52.5, 53.92, 'subida'), (54, 57, 'AMANECER'), (57, 62, 'montaje'), (62, 65.75, 'PUERTA'), (66, 69, 'marca final'), (69, 74.5, 'cierre')]
B = ((20, 60), (60, 200), (200, 500), (500, 2000), (2000, 6000), (6000, 18000)); print(f"{'tramo':14s} LUFS  pico |  sub  graves  medios-  medios  agudos  aire (dB relativos al total) | corr")
for a, c, nm in S:
    y = x[int(a * SR):int(c * SR)]; X = np.abs(np.fft.rfft(y.mean(1) * np.hanning(len(y)))) ** 2; f = np.fft.rfftfreq(len(y), 1 / SR); t = X.sum() + 1e-20; r = [10 * np.log10(X[(f >= p) & (f < q)].sum() / t + 1e-9) for p, q in B]; cr = np.corrcoef(y[:, 0], y[:, 1])[0, 1] if y.std() > 1e-6 else 0
    print(f'{nm:14s}{L(a, c):6.1f} {20 * np.log10(np.abs(y).max() + 1e-9):5.1f} | ' + ' '.join(f'{v:6.1f}' for v in r) + f' | {cr:5.2f}')
# Integrado con compuerta.
h = int(.1 * SR); e = np.array([(k[i:i + 4 * h] ** 2).mean(0).sum() for i in range(0, len(k) - 4 * h, h)]); l = -.691 + 10 * np.log10(e + 1e-12); g = l > -70; g &= l > -.691 + 10 * np.log10(e[g].mean()) - 10; print(f'integrado {-.691 + 10 * np.log10(e[g].mean()):.1f} LUFS · máximo momentáneo {l.max():.1f} en {l.argmax() * .1:.1f} s')
# ¿Los golpes caen en los cortes?
hop = 240; E = np.sqrt((x[:len(x) // hop * hop].reshape(-1, hop, 2) ** 2).mean((1, 2))) + 1e-6; fl = np.maximum(np.diff(np.log(E), prepend=np.log(E[0])), 0); miss = []
for c in (2.5, 4.5, 6.5, 7.5, 8.5, 9.25, 10, 15, 16.75, 17.5, 18.5, 19.5, 21, 22, 23, 23.5, 24, 25, 26, 29.5, 33, 34.25, 35.5, 37.5, 38.5, 40, 41, 43, 44.5, 45, 47.25, 51.25, 54, 57, 58.5, 59, 59.5, 60, 61, 61.5, 62, 66): i = int(c * SR / hop); j = i - 6 + int(fl[i - 6:i + 8].argmax()); miss.append((c, round((j * hop / SR - c) * 1000), round(float(fl[j]), 2)))
print('golpes (corte, desfase ms, fuerza):', ' '.join(f'{c}:{d:+d}/{v}' for c, d, v in miss))
d = np.abs(np.diff(x, 2, axis=0)).max(1); q = np.flatnonzero(d > .55); print('posibles chasquidos:', len(q), [round(float(v) / SR, 3) for v in q[:12]])
try:
    import OpenImageIO as oiio
except ImportError: sys.exit()
W, HH = 1800, 420; fr = np.geomspace(30, 18000, HH)[::-1]; I = np.zeros((HH + 160, W, 3), np.float32); st_ = len(x) / W; N = 8192; win = np.hanning(N); m = np.pad(x.mean(1), (N, N)); ff = np.fft.rfftfreq(N, 1 / SR)
for i in range(W): s = np.abs(np.fft.rfft(m[int(i * st_) + N // 2:int(i * st_) + N // 2 + N] * win)); v = np.interp(fr, ff, s) * np.sqrt(fr / 1000); q = np.clip((20 * np.log10(v + 1e-6) + 40) / 80, 0, 1); I[:HH, i] = np.stack([q ** 1.2, q ** 2.2, .25 * q + .75 * q ** 4], 1)
for i in range(W): y = x[int(i * st_):int((i + 1) * st_)]; a = min(79, int(np.abs(y).max() * 80)); r = min(79, int(y.std() * 80)); I[HH + 80 - a:HH + 80 + a, i] = (.25, .35, .7); I[HH + 80 - r:HH + 80 + r, i] = (.6, .75, 1)
for s in range(0, 75, 5): I[:, int(s / 75 * W)] = I[:, int(s / 75 * W)] * .5 + .3
o = oiio.ImageOutput.create(P.replace('.wav', '.jpg')); o.open(P.replace('.wav', '.jpg'), oiio.ImageSpec(W, HH + 160, 3, 'uint8')); o.write_image((np.clip(I, 0, 1) * 255).astype(np.uint8)); o.close()
