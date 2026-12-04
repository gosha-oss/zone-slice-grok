# ORM -> до 1024 по большей стороне (везде); нормали не-плиток -> до 1024 (с перенормировкой)
import os, sys, numpy as np, json
from PIL import Image
sys.path.insert(0, '/tmp/tp/code'); import maps2 as M
out = sys.argv[1]; tiles = set(M.CFG.keys()) - {'G02'}
def shrink(p, normal=False):
    im = Image.open(p); w, h = im.size; s = 1024 / max(w, h)
    if s >= 1: return
    nw, nh = max(4, int(w * s) // 4 * 4), max(4, int(h * s) // 4 * 4)
    a = np.asarray(im.convert('RGB').resize((nw, nh), Image.BOX if normal else Image.LANCZOS)).astype(np.float32) / 255
    if normal:
        n = a * 2 - 1; n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-6; a = n * 0.5 + 0.5
    Image.fromarray((a * 255 + .5).clip(0, 255).astype(np.uint8)).save(p, optimize=True)
for d in sorted(os.listdir(out)):
    if d.startswith('_') or not os.path.isdir(f'{out}/{d}'): continue
    k = d[:3]
    for f in os.listdir(f'{out}/{d}'):
        p = f'{out}/{d}/{f}'
        if f.endswith('_orm.png'): shrink(p)
        elif f.endswith('_normal.png'): shrink(p, True)
print('ok')
