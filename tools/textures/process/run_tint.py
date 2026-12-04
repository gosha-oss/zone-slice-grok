# -*- coding: utf-8 -*-
"""Серые версии для покраски по паспорту дома (B08, B09, B10, V02, V03, G03).
<ID>_grey.jpg — нейтральный серый, средняя яркость 0.75 (линейно); ржавчина оставлена своим цветом.
<ID>_tintmask.png — где красить (белое = краска/штукатурка, чёрное = ржавчина, не красить).
Цвет в игре: albedo = mix(grey, grey * rgb_дома / 0.75, tintmask) (всё в линейном цвете)."""
import sys, os, json
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import maps2 as M
from run_tiles import src_of, P

TARGET = 0.75
def run(out, ids):
    for k in ids:
        rgb = np.asarray(Image.open(src_of(k)).convert('RGB')).astype(np.float32) / 255
        lin = M.srgb2lin(rgb)
        L = M.lum_of(lin)
        rust = M.rust_mask(rgb) if k in ('V03', 'B10', 'G03', 'V02') else np.zeros_like(L)
        rust = np.clip(rust * 1.3, 0, 1)
        base = L[rust < 0.2].mean()
        g = np.clip(L / base * TARGET, 0, 1)
        out_lin = np.dstack([g] * 3) * (1 - rust[..., None]) + lin * rust[..., None]
        d = os.path.join(out, f"{k}_{P[k]['folder']}")
        Image.fromarray((M.lin2srgb(out_lin) * 255 + .5).astype(np.uint8)).save(f'{d}/{k}_grey.jpg', quality=95)
        Image.fromarray(((1 - rust) * 255 + .5).astype(np.uint8)).save(f'{d}/{k}_tintmask.png', optimize=True)
        # проверка: покрасить в два цвета домов (жёлто-бежевый и зелёный)
        prev = []
        for house in ((204, 176, 112), (96, 140, 104)):
            hl = M.srgb2lin(np.array(house, np.float32) / 255)
            tinted = out_lin * (1 - (1 - rust[..., None])) + np.dstack([g] * 3) * (hl / TARGET) * (1 - rust[..., None])
            prev.append(M.lin2srgb(np.clip(tinted, 0, 1)))
        v = np.concatenate([rgb, M.lin2srgb(out_lin)] + prev, 1)
        Image.fromarray((v * 255).astype(np.uint8)).resize((2048, 512)).save(f'{out}/_check/{k}_tint.jpg', quality=85)
        print(k, 'base %.3f rust %.3f' % (base, rust.mean()), flush=True)

if __name__ == '__main__':
    run(sys.argv[1], ['B08', 'B09', 'B10', 'V02', 'V03', 'G03'])
