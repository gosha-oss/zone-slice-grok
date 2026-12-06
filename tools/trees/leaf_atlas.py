"""Атлас листьев 4×4 для деревьев: из вырезанных листьев (tools/trees/leaf_cut.py).

python3 tools/trees/leaf_atlas.py <папка листьев> <выход.png> [--size 2048] [--flip 10,3]

В каждой клетке лист стоит черенком вниз, точка крепления — середина нижнего края клетки.
Рядом пишется <выход>.json: для каждой клетки — доля ширины и высоты, занятая листом (для размеров в 3D).
Край листа чуть подрезан (без тёмной каймы от пурпурного фона), цвет за краем продолжен — без ореолов в мипмапах.
"""
import os, sys, json
import numpy as np
from PIL import Image
from scipy import ndimage

src, out = sys.argv[1], sys.argv[2]
args = sys.argv[3:]
SIZE = int(args[args.index("--size") + 1]) if "--size" in args else 2048
FLIP = [int(x) for x in args[args.index("--flip") + 1].split(",")] if "--flip" in args else []
L = json.load(open(os.path.join(src, "leaves.json")))[:16]
cell = SIZE // 4
pad = cell // 24
atlas = np.zeros((SIZE, SIZE, 4), np.float32)
info = []
for i, l in enumerate(L):
    im = Image.open(os.path.join(src, l["file"])).convert("RGBA")
    if i in FLIP:
        im = im.rotate(180, expand=True)
    w, h = im.size
    k = min((cell - 2 * pad) / w, (cell - pad) / h)
    im = im.resize((max(1, int(w * k)), max(1, int(h * k))), Image.LANCZOS)
    a = np.asarray(im, np.float32) / 255.0
    al = a[..., 3]
    al = ndimage.grey_erosion(al, size=(3, 3))                     # без каймы
    a[..., 3] = np.clip((al - 0.15) / 0.7, 0.0, 1.0)
    cx, cy = (i % 4) * cell, (i // 4) * cell
    x0 = cx + (cell - im.size[0]) // 2
    y0 = cy + cell - im.size[1] - 2                                # черенок у нижнего края клетки
    atlas[y0:y0 + im.size[1], x0:x0 + im.size[0]] = a
    info.append({"cell": i, "w": round(im.size[0] / cell, 4), "h": round(im.size[1] / cell, 4),
                 "rgb": l["rgb"]})
# цвет под прозрачным: ближайший лист (иначе мипмапы темнеют по краю)
solid = atlas[..., 3] > 0.5
idx = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
rgb = atlas[..., :3][idx[0], idx[1]]
atlas[..., :3] = np.where(solid[..., None], atlas[..., :3], rgb)
Image.fromarray((np.clip(atlas, 0, 1) * 255).astype(np.uint8), "RGBA").save(out)
json.dump({"size": SIZE, "grid": 4, "leaves": info}, open(os.path.splitext(out)[0] + ".json", "w"), indent=1)
print("атлас", out, len(info), "листьев")
