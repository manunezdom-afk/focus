"""Hoja de contactos con el revelado puesto: hoja.py salida.jpg columnas ancho cuadro1.exr …"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from acabado import *
out, cols, W = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]); fs = [f for f in sys.argv[4:] if os.path.exists(f)]; im = []
for f in fs: a = load(f); a = finish(a, vig=vignette(*a.shape[:2])); im.append(resize(a, W, round(W * a.shape[0] / a.shape[1]), 'box').clip(0, 1))
h, w = im[0].shape[:2]; rows = -(-len(im) // cols); S = np.full((rows * (h + 4), cols * (w + 4), 3), .25, F)
for i, a in enumerate(im): y, x = divmod(i, cols); S[y * (h + 4):y * (h + 4) + h, x * (w + 4):x * (w + 4) + w] = a
write(out, S)
