"""Prepara las texturas y letras de la web de presentación a partir de los tráileres.

Uso:  python preparar.py <carpeta marketing con trailer-2 y trailer-3 ya generados>
Requiere numpy, pillow, OpenEXR, fonttools y brotli. Escribe en public/universo/.
"""
import sys, pathlib, subprocess
import numpy as np
from PIL import Image, ImageDraw, ImageFont

MK = pathlib.Path(sys.argv[1]).resolve()
OUT = pathlib.Path(__file__).resolve().parents[2] / 'public' / 'universo'
T2, T3 = MK / 'trailer-2' / 'assets', MK / 'trailer-3' / 'tex'
TEX, LET = OUT / 'tex', OUT / 'fuentes'
for d in (TEX, LET): d.mkdir(parents=True, exist_ok=True)

def webp(im, name, q=82, **k):
    p = TEX / name; im.save(p, 'WEBP', quality=q, method=6, **k); print(f'{name:22} {im.size[0]}×{im.size[1]}  {p.stat().st_size/1024:.0f} KB')

# Notas manuscritas: atlas de 4×4.
n = Image.open(T3 / 'notas.png').convert('RGB')
webp(n.resize((2048, 2048), Image.LANCZOS), 'notas.webp', 80)
webp(n.resize((1024, 1024), Image.LANCZOS), 'notas-m.webp', 78)

def tareas(im):
    """La pestaña se llama «Tareas»; las capturas son de cuando decía «Pendientes». Repinta solo esa palabra."""
    x0, x1, y0, y1 = 256, 364, 1642, 1664                               # caja del rótulo, a 792×1721
    a = np.asarray(im).astype(np.float32).copy()
    tinta = a[1602:1605, 313:329].mean((0, 1))                          # el color del ícono de arriba
    izq, der = a[y0:y1, x0 - 3:x0].mean(1), a[y0:y1, x1:x1 + 3].mean(1); k = np.linspace(0, 1, x1 - x0)[None, :, None]
    a[y0:y1, x0:x1] = izq[:, None] * (1 - k) + der[:, None] * k
    f = ImageFont.truetype('/System/Library/Fonts/SFNS.ttf', 143); f.set_variation_by_axes([100, 17, 400, 560])
    m = Image.new('L', ((x1 - x0) * 8, (y1 - y0) * 8)); ImageDraw.Draw(m).text((436, 138), 'Tareas', 255, f, anchor='ms')
    m = np.asarray(m.resize((x1 - x0, y1 - y0), Image.LANCZOS)).astype(np.float32)[..., None] / 255
    a[y0:y1, x0:x1] = a[y0:y1, x0:x1] * (1 - m) + tinta * m
    return Image.fromarray(np.clip(a + .5, 0, 255).astype(np.uint8))

# Pantallas reales de la app (y las dos pantallas bloqueadas dibujadas para el tráiler).
for src, dst in [(T2/'screens/d-hoy.jpg', 'hoy-2'), (T2/'screens/d-pend.jpg', 'pendientes-2'), (T2/'screens/d-agenda.jpg', 'agenda-2'),
                 (T2/'screens/d-chat.jpg', 'charla'), (T2/'screens/d-propuesta.jpg', 'propuesta'), (T2/'screens/d-ok.jpg', 'listo'), (T3/'lock1.jpg', 'bloqueo-1'), (T3/'lock2.jpg', 'bloqueo-2')]:
    im = Image.open(src).convert('RGB').resize((792, 1721), Image.LANCZOS)
    webp(tareas(im) if dst.endswith('-2') else im, f'{dst}.webp', 84)
for i in (1, 2): webp(Image.open(T3 / f'aviso{i}.png').convert('RGBA').resize((900, 258), Image.LANCZOS), f'aviso-{i}.webp', 88)

# Cielos: rango alto guardado en 8 bits. t = sqrt(c/(1+c)); al leer, q=t², c=q/(1-q).
import OpenEXR
for f, dst in (('cielo', 'amanecer'), ('prealba', 'prealba')):
    c = OpenEXR.File(str(T3 / f'{f}.exr')).channels()['RGB'].pixels.astype(np.float32)
    c = c[: int(c.shape[0] * 0.56)]                                    # del cenit a unos grados bajo el horizonte
    h, w = c.shape[0] // 2, c.shape[1] // 2
    c = c[: h * 2, : w * 2].reshape(h, 2, w, 2, 3).mean((1, 3))
    gain = 1.0 if f == 'cielo' else 4.0                                 # la prealba es muy oscura: se guarda ×4
    t = np.sqrt((c * gain) / (1 + c * gain)); t += (np.random.default_rng(3).random(t.shape) - .5) / 255
    webp(Image.fromarray((np.clip(t, 0, 1) * 255 + .5).astype(np.uint8)), f'{dst}.webp', 90)

# Letra: solo los caracteres del español.
UNI = 'U+0020-007E,U+00A0,U+00A1,U+00AB,U+00B7,U+00BB,U+00BF,U+00C1,U+00C9,U+00CD,U+00D1,U+00D3,U+00DA,U+00DC,U+00E1,U+00E9,U+00ED,U+00F1,U+00F3,U+00FA,U+00FC,U+2013,U+2014,U+2018,U+2019,U+201C,U+201D,U+2026,U+2192'
for w in ('Medium', 'SemiBold'):
    p = LET / f'inter-display-{w.lower()}.woff2'
    subprocess.run([sys.executable, '-m', 'fontTools.subset', str(T2 / f'fonts/InterDisplay-{w}.woff2'), f'--unicodes={UNI}', '--layout-features=kern,liga,calt,ccmp,mark,tnum,case,ss03,cv11', '--flavor=woff2', f'--output-file={p}'], check=True); print(p.name, f'{p.stat().st_size/1024:.0f} KB')
(LET / 'LICENCIA.txt').write_text((T2 / 'fonts/LICENSE.txt').read_text())
