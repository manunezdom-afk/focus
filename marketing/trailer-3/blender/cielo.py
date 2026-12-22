"""Pinta el cielo del amanecer (nubes iluminadas desde abajo) como panorámica HDR. El sol está hacia +Y."""
import numpy as np, OpenImageIO as oiio, os, sys
W, H, EL = 4096, 2048, np.radians(4.2); F = np.float32
u = (np.arange(W) + .5) / W; v = 1 - (np.arange(H) + .5) / H; az = (.5 - u) * 2 * np.pi; el = (v - .5) * np.pi
ca, sa, ce, se = np.cos(az)[None], np.sin(az)[None], np.cos(el)[:, None], np.sin(el)[:, None]
dx, dy, dz = (ca * ce).astype(F), (sa * ce).astype(F), np.broadcast_to(se, (H, W)).astype(F); sun = np.array([0, np.cos(EL), np.sin(EL)], F)
g = np.degrees(np.arccos(np.clip(dx * sun[0] + dy * sun[1] + dz * sun[2], -1, 1))); e = np.degrees(el)[:, None]; e = np.broadcast_to(e, (H, W)); day = .5 + .5 * dy / np.maximum(ce, 1e-3)
rng = np.random.RandomState(9); P = rng.rand(512, 512).astype(F)
def vnoise(x, y):
    i, j = np.floor(x).astype(int), np.floor(y).astype(int); a, b = x - i, y - j; a, b = a * a * a * (a * (a * 6 - 15) + 10), b * b * b * (b * (b * 6 - 15) + 10); q = lambda m, n: P[m & 511, n & 511]
    return (q(i, j) * (1 - a) + q(i + 1, j) * a) * (1 - b) + (q(i, j + 1) * (1 - a) + q(i + 1, j + 1) * a) * b
def fbm(x, y, o=7, r=.52):
    s, a, n = 0, 1.0, 0
    for k in range(o): s = s + a * vnoise(x, y); n += a; a *= r; x, y = x * 1.93 + 17.3 + y * .31, y * 1.93 + 5.1 - x * .13
    return s / n
ss = lambda a, b, x: (lambda k: k * k * (3 - 2 * k))(np.clip((x - a) / (b - a), 0, 1))
mix = lambda a, b, k: a + (b - a) * k[..., None]
C = lambda *c: np.array(c, F)
def pinta(name, alba):
    up = np.maximum(e, 0); hz, md = np.exp(-up / 5.5), np.exp(-up / 21)
    Z = (C(.014, .046, .165), C(.040, .082, .230), C(.27, .165, .245), C(.17, .13, .24), C(1.55, .60, .20)) if alba else (C(.004, .010, .036), C(.012, .026, .085), C(.030, .048, .125), C(.020, .034, .095), C(.40, .19, .14)); B = lambda c: np.broadcast_to(c, (H, W, 3))
    sky = mix(B(Z[0]), mix(B(Z[1]), B(Z[2]), day ** 2.2), md)
    sky = mix(sky, mix(B(Z[3]), B(Z[4]), day ** (3.0 if alba else 7.0)), hz if alba else np.exp(-up / 3.6))
    if alba: sky = sky + (np.exp(-g / 2.6) * 6)[..., None] * C(1, .55, .20) + (np.exp(-g / 11) * 1.25)[..., None] * C(1, .44, .16) + (np.exp(-g / 32) * .20)[..., None] * C(1, .42, .32)
    z = np.maximum(dz, .012); px, py = dx / z, dy / z; fade = ss(1.2, 6.5, e)
    # Tres capas: velos altos, bandas medias y un banco denso junto al horizonte.
    def layer(sx, sy, o, a, b, seed, warp=.6):
        x, y = px * sx + seed, py * sy + seed * 1.7; w = fbm(x * .5 + 3, y * .5, 3); d = fbm(x + w * warp * 3, y + w * warp * 2, o); d2 = fbm(x + w * warp * 3, y - .16 + w * warp * 2, o); return ss(a, b, d), np.clip((d - d2) * 5 + .5, 0, 1)
    warm = np.exp(-g / 20); lit = mix(B(C(.34, .165, .235)), B(C(4.8, 1.60, .48)), warm ** 1.05) if alba else mix(B(C(.022, .034, .085)), B(C(.20, .11, .13)), warm); dark = mix(B(C(.045, .052, .125)), B(C(.36, .145, .155)), warm) if alba else B(C(.005, .009, .026))
    for (sx, sy, o, a, b, sd, k, wp) in ((.30, .85, 7, .50, .80, 4.0, .55, .8), (.62, 1.5, 7, .52, .68, 31.0, .88, .55), (1.3, 2.4, 6, .57, .68, 77.0, .70, .35)): d, l = layer(sx, sy, o, a, b, sd, wp); sky = mix(sky, mix(dark, lit, l * (1 - .55 * d) + .10), d * k * fade * (1 - .62 * ss(14, 48, e) if alba else 1))
    x = np.degrees(az)[None] * 1.0; bank = fbm(np.broadcast_to(x * .16, (H, W)), e * .55 + 40, 6); d = ss(.47, .60, bank) * np.exp(-((e - 2.6) / 2.1) ** 2) * (1 - np.exp(-g / 5) * .85); sky = mix(sky, (mix(B(C(.10, .075, .16)), B(C(1.5, .52, .20)), warm ** 1.4 * .8) if alba else B(C(.010, .015, .040))), d * .82)
    below = ss(.4, -1.2, e); sky = mix(sky, sky[np.argmin(np.abs(np.degrees(el) - .4))][None] * C(.75, .75, .8), below); sky = sky + ((g < .50) * 95.0 + np.exp(-(g / .8) ** 2) * 8)[..., None] * C(1, .62, .30) * (e > 0)[..., None] if alba else sky
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../tex/' + name); o = oiio.ImageOutput.create(out); s = oiio.ImageSpec(W, H, 3, 'half'); s.attribute('compression', 'dwaa'); o.open(out, s); o.write_image(sky.astype(F)); o.close(); print(name, os.path.getsize(out) // 1024, 'KB')
pinta('cielo.exr', True); pinta('prealba.exr', False)
