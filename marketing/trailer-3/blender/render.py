"""Render de un plano: blender -b -P render.py -- --shot P03 [--frames 0-40 | 3,9,12] --res 1920x1080 --spp 40 --out carpeta"""
import sys, os, time; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from planos import SHOTS, FPS, reset, setup
a = sys.argv[sys.argv.index('--') + 1:]; opt = {a[i][2:]: (a[i + 1] if i + 1 < len(a) and not a[i + 1].startswith('--') else True) for i in range(len(a)) if a[i].startswith('--')}
W, H = map(int, opt.get('res', '1920x1080').split('x')); spp = int(opt.get('spp', 40)); out = opt['out']; os.makedirs(out, exist_ok=True)
for name in opt['shot'].split(','):
    S = SHOTS[name]; f0, f1 = round(S.t0 * FPS), round(S.t1 * FPS); fr = opt.get('frames'); step = int(opt.get('step', 1))
    if fr is None: frames = list(range(f0 - getattr(S, 'pre', 0), f1 + getattr(S, 'post', 0), step))   # con colas para los fundidos
    elif '-' in fr: x, y = map(int, fr.split('-')); frames = list(range(max(f0, x), min(f1, y + 1), step))
    else: frames = [int(x) for x in fr.split(',')]
    todo = [f for f in frames if opt.get('force') or not os.path.exists(f'{out}/{f:05d}.exr')]
    if not todo: continue
    sc = reset(); setup(sc, W, H, max(8, round(spp * getattr(S, 'q', 1.0))), bounces=getattr(S, 'bounces', 5), thr=getattr(S, 'thr', .02), tree=getattr(S, 'arbol', False)); t = time.time(); s = S(sc, W / H); print(f'OK {name} armado {time.time() - t:.1f}s', flush=True)
    for f in todo:
        t = time.time(); s.update(f, f / FPS); sc.frame_set(f); tmp = f'{out}/.{f:05d}.exr'; sc.render.filepath = tmp; sc.render.use_file_extension = False
        bpy.ops.render.render(write_still=True); os.replace(tmp, f'{out}/{f:05d}.exr'); print(f'OK {name} {f} {time.time() - t:.1f}s', flush=True)
