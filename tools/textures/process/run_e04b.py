# -*- coding: utf-8 -*-
"""E04b: люк без герба (Flow, 05.12) — та же обработка, что у E04. python3 run_e04b.py SRC.jpg OUT_DIR"""
import sys, os, json
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
sys.path.insert(0, os.path.dirname(__file__))
import maps2 as M
import cutout as C
from run_decals import largest, soft, maps
from run_special import save_rgba, save_rgb, preview_rgba

src, out = sys.argv[1], sys.argv[2]
rgb = np.asarray(Image.open(src).convert('RGB')).astype(np.float32) / 255.0
L = M.lum_of(rgb)
S = M.gblur(M.sat_of(rgb), 3, False)
m = (S > np.percentile(S, 60)) & (S > 0.12)
m = ndi.binary_closing(m, iterations=10)
m = ndi.binary_fill_holes(largest(m))
a = soft(m, 6, 3)
rm = np.clip(0.85 - 0.3 * np.clip(M.band(L, 0.7, 20, False) / 0.1, 0, 1), 0.5, 0.9) * m + 0.88 * (~m)
d = os.path.join(out, 'E04b_decal_manhole_plain')
os.makedirs(d, exist_ok=True)
col = C.bleed(np.clip(rgb, 0, 1), a, 0.3)
save_rgba(f'{d}/E04b_color.png', col, a)
n, orm = maps(rgb, a, k=2.6, rough_map=rm.astype(np.float32))
save_rgb(f'{d}/E04b_normal.png', n); save_rgb(f'{d}/E04b_orm.png', orm)
os.makedirs(out + '/_check', exist_ok=True)
preview_rgba(f'{d}/E04b_color.png', f'{out}/_check/E04b_decal.jpg')
print('E04b', a.shape, 'alpha_mean', round(float(a.mean()), 3), 'mask px', int(m.sum()))
