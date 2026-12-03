# ПРОБА: вырезка текстур из уличных кадров (только для проверки вида, в игру не идёт). Кадры не в репозитории.
import numpy as np
from PIL import Image, ImageFilter, ImageOps
S = "/mnt/user-data/uploads/survey/lunacharka/shots/"
def warp(img, quad, size):
    # quad: TL, TR, BR, BL в пикселях кадра -> прямоугольник size
    W, H = size
    src = np.array(quad, float); dst = np.array([(0, 0), (W, 0), (W, H), (0, H)], float)
    A = []; b = []
    for (x, y), (u, v) in zip(dst, src):
        A.append([x, y, 1, 0, 0, 0, -u * x, -u * y]); b.append(u)
        A.append([0, 0, 0, x, y, 1, -v * x, -v * y]); b.append(v)
    c = np.linalg.solve(np.array(A), np.array(b))
    return img.transform(size, Image.PERSPECTIVE, tuple(c), Image.BICUBIC)
def seamless(im, k=0.12):
    a = np.asarray(im).astype(float); H, W = a.shape[:2]
    out = a.copy()
    bw = max(2, int(W * k)); bh = max(2, int(H * k))
    # горизонтальный шов: смешать правый край с левым
    for i in range(bw):
        t = (i + 0.5) / bw
        out[:, W - bw + i] = a[:, W - bw + i] * (1 - t) + a[:, i] * t
    a2 = out.copy()
    for j in range(bh):
        t = (j + 0.5) / bh
        out[H - bh + j, :] = a2[H - bh + j, :] * (1 - t) + a2[j, :] * t
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))
def flat(im, r=None):
    # убрать перепад освещения по кадру (крупный градиент), чтобы при повторе не было полос
    a = np.asarray(im).astype(float); r = r or max(im.size) // 3
    blur = np.asarray(im.filter(ImageFilter.GaussianBlur(r))).astype(float)
    m = a.reshape(-1, 3).mean(0)
    return Image.fromarray(np.clip(a / np.maximum(blur, 1) * m, 0, 255).astype(np.uint8))
out = {}
p278 = Image.open(S + "P0278.jpg").convert("RGB")
d054 = Image.open(S + "D054.jpg").convert("RGB")
d064 = Image.open(S + "D064.jpg").convert("RGB")
# 1. модуль фасада с плиткой (Момота 1, 5): 1 этаж × 1 шаг окна, 3.6 × 2.8 м
m = warp(p278, [(728, 144), (828, 144), (828, 212), (728, 212)], (512, 400))
out["facade_tile_module"] = seamless(m, 0.06)
# 2. модуль панельного фасада (Момота 3, 7, 9): по кадру D054
m = warp(d054, [(103, 341), (213, 342), (208, 408), (96, 407)], (512, 400))
out["facade_panel_module"] = seamless(m, 0.06)
# 3. чистая плитка (торцы, цоколь)
t = p278.crop((935, 332, 1060, 458)).resize((512, 512), Image.LANCZOS)
out["tile_plain"] = seamless(flat(t), 0.2)
# 4. подъезд Момота 1: плитка + дверь
out["entrance_m1"] = warp(p278, [(694, 318), (896, 318), (896, 520), (694, 520)], (512, 512))
# 5. балкон остеклённый и балкон в сайдинге (фронт)
out["balcony_glazed"] = warp(p278, [(400, 196), (507, 196), (507, 250), (398, 250)], (512, 256))
out["balcony_siding"] = warp(p278, [(380, 250), (506, 250), (504, 299), (382, 297)], (512, 200))
# 6. красный кирпич (ТП, гаражи)
b = d064.crop((655, 352, 758, 452)).resize((512, 496), Image.LANCZOS)
out["brick_red"] = seamless(flat(b), 0.15)
import os
os.makedirs("out", exist_ok=True)
for k, v in out.items():
    v.save("out/%s.jpg" % k, quality=92); print(k, v.size)
# лист для проверки
sheet = Image.new("RGB", (1536, 1024), (30, 30, 30)); x = y = 0
for k, v in out.items():
    tv = v.copy(); tv.thumbnail((500, 330))
    if x + 512 > 1536: x = 0; y += 340
    sheet.paste(tv, (x, y)); x += 512
sheet.save("/tmp/tex_sheet.jpg", quality=88)
# проверка повтора модулей 4×3
for k in ("facade_tile_module", "facade_panel_module", "brick_red", "tile_plain"):
    v = out[k]; g = Image.new("RGB", (v.width * 4 // 2, v.height * 3 // 2))
    vv = v.resize((v.width // 2, v.height // 2))
    for i in range(4):
        for j in range(3): g.paste(vv, (i * vv.width, j * vv.height))
    g.save("/tmp/rep_%s.jpg" % k, quality=85)
