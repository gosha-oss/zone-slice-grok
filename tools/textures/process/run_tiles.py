# -*- coding: utf-8 -*-
"""Прогон плиток: цвет (fixed, если есть, иначе raw) -> normal / ORM / height + лист проверки.
python3 run_tiles.py OUT_DIR ID [ID ...]"""
import sys, os, json, time
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import maps2 as M

RAW = '/mnt/user-data/outputs/raw'; FIX = '/mnt/user-data/outputs/fixed'
P = {i['id']: i for i in json.load(open('/tmp/pk/prompts.json'))}

def src_of(k):
    v2 = f'{FIX}/{k}_v2.jpg'      # повторное лечение после проверки в Blender
    if os.path.exists(v2): return v2
    f = f'{FIX}/{k}.jpg'
    return f if os.path.exists(f) else f'{RAW}/{k}.jpg'

def lit(alb, nrm, ldir):
    n = nrm * 2 - 1
    l = np.array(ldir, np.float32); l /= np.linalg.norm(l)
    d = np.clip((n * l).sum(2), 0, 1)
    a = M.srgb2lin(alb)
    return M.lin2srgb(a * (0.22 + 0.95 * d[..., None]))

def process(k, out):
    cfg = M.CFG[k]
    rgb = np.asarray(Image.open(src_of(k)).convert('RGB')).astype(np.float32) / 255
    h = M.height_map(rgb, cfg)
    n = M.normal_auto(M.down2(h), M.TILT[k])            # нормали сразу 1K, крутизна по таблице
    ao = M.ao_from_h(h, cfg)
    r = M.rough_map(rgb, h, cfg)
    met = np.full_like(r, cfg.get('metal', 0.0))
    d = os.path.join(out, f"{k}_{P[k]['folder']}")
    os.makedirs(d, exist_ok=True)
    Image.open(src_of(k)).convert('RGB').save(f'{d}/{k}_color.jpg', quality=95)
    Image.fromarray((n * 255 + .5).clip(0, 255).astype(np.uint8)).save(f'{d}/{k}_normal.png', optimize=True)
    orm = np.dstack([ao, r, met])
    Image.fromarray((orm * 255 + .5).clip(0, 255).astype(np.uint8)).save(f'{d}/{k}_orm.png', optimize=True)
    hh = (h - h.min()) / (h.max() - h.min() + 1e-6)
    Image.fromarray((hh * 255 + .5).astype(np.uint8)).resize((1024, 1024), Image.LANCZOS).save(f'{d}/{k}_height.png', optimize=True)
    return rgb, n, orm

def sheet(k, rgb, n, orm, out):
    s = 512
    n = np.asarray(Image.fromarray((n * 255 + .5).clip(0, 255).astype(np.uint8)).resize((rgb.shape[1], rgb.shape[0]), Image.BILINEAR)).astype(np.float32) / 255
    def sm(x):
        return np.asarray(Image.fromarray((np.clip(x, 0, 1) * 255).astype(np.uint8)).resize((s, s), Image.LANCZOS)).astype(np.float32) / 255
    # кроп 1:1 из центра (видна мелкая детализация) + общий вид
    c = slice(768, 1280)
    l1 = lit(rgb[c, c], n[c, c], (-0.6, 0.6, 0.55))
    l2 = lit(rgb[c, c], n[c, c], (0.7, -0.3, 0.45))
    tiles = [sm(rgb), sm(n), sm(orm), l1, l2]
    W = np.concatenate([t if t.ndim == 3 else np.dstack([t] * 3) for t in tiles], 1)
    Image.fromarray((W * 255).astype(np.uint8)).save(f'{out}/_check/{k}.jpg', quality=88)

if __name__ == '__main__':
    out = sys.argv[1]; os.makedirs(out + '/_check', exist_ok=True)
    for k in sys.argv[2:]:
        t = time.time()
        rgb, n, orm = process(k, out)
        sheet(k, rgb, n, orm, out)
        print(k, '%.1fs' % (time.time() - t), flush=True)
