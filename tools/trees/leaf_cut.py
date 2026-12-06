"""Вырезка отдельных листьев с картинки ветки на пурпурном фоне (пакет 01_generated_2K, Z08–Z16).

python3 tools/trees/leaf_cut.py <картинка.jpg> <папка выхода> [--min 6000] [--erode 4] [--keep green|any] [--orient petiole|tip|none]

--keep any — оставлять и цветы (для клумб); --orient tip — тонкий конец (кончик травинки) вверх; none — не поворачивать.

Каждый лист — PNG с прозрачностью, повернут черенком вниз (точка крепления — середина низа),
плюс leaves.json: размер в пикселях, площадь, средний цвет. Цветы (жёлтые/белые) и голая ветка отбрасываются.
"""
import os, sys, json, math
import numpy as np
from PIL import Image
from scipy import ndimage

src, out = sys.argv[1], sys.argv[2]
args = sys.argv[3:]
MIN = int(args[args.index("--min") + 1]) if "--min" in args else 6000
ER = int(args[args.index("--erode") + 1]) if "--erode" in args else 4
KEEP = args[args.index("--keep") + 1] if "--keep" in args else "green"
ORIENT = args[args.index("--orient") + 1] if "--orient" in args else "petiole"
os.makedirs(out, exist_ok=True)

a = np.asarray(Image.open(src).convert("RGB"), dtype=np.float32) / 255.0
r, g, b = a[..., 0], a[..., 1], a[..., 2]
mag = np.clip((np.minimum(r, b) - g - 0.12) / 0.20, 0.0, 1.0)   # пурпур: и красный, и синий высокие (красные цветы не трогает)
alpha = np.clip((1.0 - ndimage.gaussian_filter(mag, 0.7) - 0.3) / 0.4, 0.0, 1.0)
mask = alpha > 0.5
# тонкие черенки и ветка отваливаются после сжатия маски
core = ndimage.binary_erosion(mask, iterations=ER)
lab, n = ndimage.label(core)
res = []
for k in range(1, n + 1):
    m = ndimage.binary_dilation(lab == k, iterations=ER + 1) & mask
    area = int(m.sum())
    if area < MIN:
        continue
    px = a[m]
    mean = px.mean(0)
    sat = px.max(1) - px.min(1)
    green = (px[:, 1] > px[:, 0] * 0.95) & (px[:, 1] > px[:, 2] * 1.15)
    if KEEP == "green" and green.mean() < 0.55:          # цветы, плоды, голая ветка
        continue
    ys, xs = np.nonzero(m)
    cy, cx = ys.mean(), xs.mean()
    # точка крепления: черенок — самый большой тонкий отросток листа (то, что пропадает при «открытии» маски)
    sub = m[max(0, ys.min() - 2):ys.max() + 3, max(0, xs.min() - 2):xs.max() + 3]
    oy, ox = max(0, ys.min() - 2), max(0, xs.min() - 2)
    thin = sub & ~ndimage.binary_opening(sub, structure=np.ones((3, 3)), iterations=5)
    tl, tn = ndimage.label(thin)
    if tn:
        sizes = ndimage.sum(thin, tl, range(1, tn + 1))
        kk = int(np.argmax(sizes)) + 1
        ty, tx = np.nonzero(tl == kk)
        by, bx = ty.mean() + oy, tx.mean() + ox
    else:                             # черенка не нашли: главная ось листа, нижний конец — более узкий
        cov = np.cov(np.vstack([xs - cx, ys - cy]))
        w, v = np.linalg.eigh(cov); ax = v[:, 1]
        t = (xs - cx) * ax[0] + (ys - cy) * ax[1]
        lo = t < np.percentile(t, 10); hi = t > np.percentile(t, 90)
        e = (xs[lo].mean(), ys[lo].mean()) if lo.sum() < hi.sum() else (xs[hi].mean(), ys[hi].mean())
        bx, by = e
    ang = math.degrees(math.atan2(by - cy, bx - cx))    # направление от центра к черенку
    pad = 6
    y0, y1 = max(0, ys.min() - pad), min(a.shape[0], ys.max() + pad + 1)
    x0, x1 = max(0, xs.min() - pad), min(a.shape[1], xs.max() + pad + 1)
    # цвет края без пурпура: ближайший сплошной пиксель листа
    solid = m & (alpha > 0.97)
    idx = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    rgb = np.where(solid[..., None], a, a[idx[0], idx[1]])
    al = np.where(m, alpha, 0.0)
    crop = np.dstack([rgb, al])[y0:y1, x0:x1]
    im = Image.fromarray((crop * 255).astype(np.uint8), "RGBA")
    # повернуть так, чтобы черенок смотрел вниз (в картинке вниз = +y, угол 90°)
    if ORIENT == "petiole":
        im = im.rotate(ang - 90.0, resample=Image.BICUBIC, expand=True)
    elif ORIENT == "tip":                 # тонкий конец — вверх
        im = im.rotate(ang + 90.0, resample=Image.BICUBIC, expand=True)
    bb = im.getbbox(); im = im.crop(bb)
    name = "leaf_%02d.png" % len(res)
    im.save(os.path.join(out, name))
    res.append({"file": name, "w": im.size[0], "h": im.size[1], "area": area,
                "rgb": [round(float(x), 3) for x in mean]})
json.dump(res, open(os.path.join(out, "leaves.json"), "w"), indent=1)
print(len(res), "листьев из", n, "кусков")
