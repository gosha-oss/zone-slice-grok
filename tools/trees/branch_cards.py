"""Карточки веток из готовой вырезки ветки (RGBA, ветка черенком вниз): 4 варианта в атлас 2×2 по 1024.

Для пород, у которых ветка — уже целая «веточка» (сосна, туя, абрикос), а не отдельные листья
(для листьев — twig_cards.py). Варианты: как есть, зеркально, с наклоном, чуть меньше; оттенок слегка разный.
--recolor r,g,b — сдвинуть цвет хвои к этому (sRGB 0–1), напр. для голубой ели из туи.

    python3 tools/trees/branch_cards.py <вырезка.png> <порода> <высота карточки, м> [--recolor 0.32,0.42,0.40]
Выход: textures/trees/<порода>_cards.png и .json (как у twig_cards.py) — дальше cluster_cards.py <порода>.
"""
import os, sys, json, random
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
TD = os.path.join(ROOT, "textures", "trees")
CELL = 1024
src, sp, card_m = sys.argv[1], sys.argv[2], float(sys.argv[3])
args = sys.argv[4:]
recolor = [float(x) for x in args[args.index("--recolor") + 1].split(",")] if "--recolor" in args else None

im = Image.open(src).convert("RGBA")
a = np.asarray(im)
ys, xs = np.nonzero(a[..., 3] > 20)
im = im.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
# основание — самая нижняя непрозрачная точка (черенок)
a = np.asarray(im)
h, w = a.shape[:2]
bot = np.nonzero(a[h - 8:, :, 3].max(axis=0) > 40)[0]
base_x = int(bot.mean()) if len(bot) else w // 2

def tint(img, k, warm):
    f = np.asarray(img).astype(np.float32)
    rgb = f[..., :3] / 255.0
    if recolor is not None:
        lum = (rgb * [0.3, 0.55, 0.15]).sum(-1, keepdims=True)
        tgt = np.array(recolor, np.float32)
        tl = (tgt * [0.3, 0.55, 0.15]).sum()
        rgb = rgb * 0.25 + (lum / max(tl, 1e-3)) * tgt * 0.75
    rgb = rgb * k * np.array([1.0 + warm, 1.0, 1.0 - warm])
    f[..., :3] = np.clip(rgb, 0, 1) * 255
    return Image.fromarray(f.astype(np.uint8), "RGBA")

out = Image.new("RGBA", (CELL * 2, CELL * 2), (0, 0, 0, 0))
r = random.Random(11 + len(sp))
covers = []
for ci in range(4):
    t = im
    bx = base_x
    if ci in (1, 3):
        t = t.transpose(Image.FLIP_LEFT_RIGHT)
        bx = w - 1 - base_x
    sc = (CELL * 0.96) / max(h, w * 1.02) * (0.92 if ci == 3 else 1.0)
    t = t.resize((max(1, int(w * sc)), max(1, int(h * sc))), Image.LANCZOS)
    bx = int(bx * sc)
    t = tint(t, r.uniform(0.9, 1.05), r.uniform(-0.03, 0.04))
    big = Image.new("RGBA", (CELL * 2, CELL * 2), (0, 0, 0, 0))
    # основание ветки — в точку (CELL, 2*CELL - 1) большого листа, поворот вокруг неё
    big.alpha_composite(t, (CELL - bx, CELL * 2 - t.size[1]))
    if ci == 2:
        big = big.rotate(r.uniform(-14, 14), resample=Image.BICUBIC, center=(CELL, CELL * 2 - 1))
    cell = big.crop((CELL // 2, CELL, CELL // 2 + CELL, CELL * 2))
    al = np.asarray(cell)[..., 3] / 255.0
    covers.append(round(float((al > 0.5).mean()), 3))
    # цвет за краем прозрачности — растянуть, чтобы в мип-картах не было тёмной каймы
    c = np.asarray(cell).astype(np.float32)
    m = c[..., 3:4] / 255.0
    from scipy import ndimage
    rgb = c[..., :3]
    acc = rgb * m
    wsum = m.copy()
    for s in (2, 6, 16, 40):
        acc_b = ndimage.gaussian_filter(acc, (s, s, 0)); w_b = ndimage.gaussian_filter(wsum, (s, s, 0))
        fill = acc_b / np.maximum(w_b, 1e-4)
        rgb = np.where(m > 0.02, rgb, np.where(w_b > 1e-3, fill, rgb))
    c[..., :3] = rgb
    cell = Image.fromarray(np.clip(c, 0, 255).astype(np.uint8), "RGBA")
    out.paste(cell, ((ci % 2) * CELL, (ci // 2) * CELL))
out.save(os.path.join(TD, sp + "_cards.png"))
json.dump({"card_m": card_m, "cover": covers, "from": os.path.basename(src)}, open(os.path.join(TD, sp + "_cards.json"), "w"))
print(sp, "карточки:", card_m, "м, закрытие", covers)
