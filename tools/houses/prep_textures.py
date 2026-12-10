"""Текстуры домов (10.12): настоящие фотосканы Poly Haven (CC0) → два массива слоёв для Godot.

A — стены и отделка, 2K, сетка 4×4 (8192×8192); B — кровля, металл, дерево, 1K, сетка 4×3.
Для каждого слоя: альбедо (снят крупный перепад света — «пятна» фото, чтобы повтор не бросался в глаза),
нормаль (OpenGL), ARM (затенение, шероховатость, металл). Тонируемые слои (штукатурка, плитка, панели)
обесцвечены и приведены к светлому серому — цвет дома даёт паспорт района. Размер слоя в метрах — в json.
Запуск: python3 tools/houses/prep_textures.py <папка со сканами> <папка игры>
"""
import json, os, sys
import cv2, numpy as np

SRC, GAME = sys.argv[1], sys.argv[2]
OUT = os.path.join(GAME, "textures/houses")
os.makedirs(OUT, exist_ok=True)

# имя слоя, скан, размер скана (м), тонировать, сила выравнивания света, сдвиг шероховатости
A = [
    ("brick_red",      "red_brick",             1.4, 0, 0.75, 0.0),
    ("brick_orange",   "brick_wall_006",        3.0, 0, 0.60, 0.0),
    ("brick_silicate", "whitewashed_brick",     2.0, 0, 0.60, 0.0),
    ("brick_yellow",   "yellow_bricks",         2.0, 0, 0.60, 0.0),
    ("panel",          "concrete_wall_008",     2.7, 1, 0.70, 0.0),
    ("plaster",        "white_stucco",          2.0, 1, 0.50, 0.0),
    ("plaster_paint",  "painted_plaster_wall",  2.0, 1, 0.60, 0.0),
    ("plaster_yellow", "yellow_plaster",        2.0, 0, 0.60, 0.0),
    ("plaster_old",    "grey_plaster",          1.0, 1, 0.50, 0.0),
    ("tiles",          "rectangular_facade_tiles", 2.0, 1, 0.50, 0.0),
    ("concrete",       "rough_concrete",        1.2, 0, 0.60, 0.0),
    ("concrete_dirty", "dirty_concrete",        3.0, 0, 0.85, 0.0),
    ("concrete_form",  "concrete",              4.0, 0, 0.70, 0.0),
]
B = [
    ("bitumen",        "bitumen",              20.0, 0, 0.60, 0.0),
    ("slate",          "asbestos_sheet_02",     1.8, 0, 0.60, 0.0),
    ("slate_old",      "asbestos_sheet",        2.0, 0, 0.60, 0.0),
    ("metal_profile",  "box_profile_metal_sheet", 2.0, 1, 0.50, 0.0),
    ("corrugated",     "corrugated_iron",       1.1, 0, 0.50, 0.0),
    ("shutter",        "painted_metal_shutter", 2.0, 1, 0.50, 0.0),
    ("metal_rusty",    "rusty_painted_metal",   2.2, 0, 0.50, 0.0),
    ("metal_green",    "green_metal_rust",      1.0, 1, 0.50, 0.0),
    ("wood_old",       "wood_peeling_paint_weathered", 0.8, 0, 0.50, 0.0),
]

def load(path, size):
    im = cv2.imread(path, cv2.IMREAD_COLOR)
    if im is None:
        raise SystemExit("нет файла " + path)
    if im.shape[0] != im.shape[1]:            # не квадрат — берём квадрат из середины
        s = min(im.shape[:2]); y0 = (im.shape[0] - s) // 2; x0 = (im.shape[1] - s) // 2
        im = im[y0:y0 + s, x0:x0 + s]
    return cv2.resize(im, (size, size), interpolation=cv2.INTER_AREA)

def low_wrap(lum, frac):
    """размытие с заворотом краёв (текстура бесшовная): 3×3 копии в малом размере"""
    small = cv2.resize(lum, (128, 128), interpolation=cv2.INTER_AREA)
    big = np.tile(small, (3, 3))
    big = cv2.GaussianBlur(big, (0, 0), 128 * frac)
    return cv2.resize(big[128:256, 128:256], (lum.shape[1], lum.shape[0]), interpolation=cv2.INTER_CUBIC)

def albedo(name, scan, size, tint, k):
    im = load(os.path.join(SRC, scan + "_diff_2k.jpg"), size).astype(np.float32) / 255.0
    lin = np.power(im, 2.2)
    lum = lin @ np.array([0.0722, 0.7152, 0.2126], np.float32)          # BGR
    low = low_wrap(lum, 0.12)
    flat = np.power(np.clip(low.mean() / np.maximum(low, 1e-4), 0.4, 2.5), k)
    lin = lin * flat[..., None]
    if tint:                                   # серый с сохранением рисунка, средняя яркость ~0,55 (лин.) — цвет даст дом
        l2 = lin @ np.array([0.0722, 0.7152, 0.2126], np.float32)
        l2 = l2 * (0.55 / max(1e-4, l2.mean()))
        lin = np.repeat(l2[..., None], 3, axis=2)
    out = np.power(np.clip(lin, 0, 1), 1 / 2.2)
    return (out * 255 + 0.5).astype(np.uint8), float(lum.mean())

def build(layers, size, cols, rows, tag):
    W, H = size * cols, size * rows
    alb = np.zeros((H, W, 3), np.uint8); nrm = np.zeros((H, W, 3), np.uint8); arm = np.zeros((H, W, 3), np.uint8)
    nrm[...] = (255, 128, 128)        # BGR: синяя ось вверх — плоско
    arm[...] = (0, 230, 255)          # BGR: металл 0, шероховатость 0,9, затенение 1
    meta = []
    for i, (name, scan, sz, tint, k, rb) in enumerate(layers):
        r, c = divmod(i, cols); y, x = r * size, c * size
        a, lm = albedo(name, scan, size, tint, k)
        alb[y:y + size, x:x + size] = a
        nrm[y:y + size, x:x + size] = load(os.path.join(SRC, scan + "_nor_2k.jpg"), size)
        p = os.path.join(SRC, scan + "_arm_2k.jpg")
        if os.path.exists(p):
            arm[y:y + size, x:x + size] = load(p, size)
        meta.append({"layer": i, "name": name, "scan": scan, "size_m": sz, "tint": tint})
        print(tag, i, name, "ср. яркость скана %.3f" % lm)
    q = [cv2.IMWRITE_JPEG_QUALITY, 94]
    cv2.imwrite(os.path.join(OUT, "house_%s_alb.jpg" % tag), alb, q)
    cv2.imwrite(os.path.join(OUT, "house_%s_nrm.jpg" % tag), nrm, [cv2.IMWRITE_JPEG_QUALITY, 97])
    cv2.imwrite(os.path.join(OUT, "house_%s_arm.jpg" % tag), arm, q)
    return meta

meta = {"A": build(A, 2048, 4, 4, "A"), "B": build(B, 1024, 4, 3, "B"),
        "source": "Poly Haven (CC0), фотосканы; обработка tools/houses/prep_textures.py"}
json.dump(meta, open(os.path.join(GAME, "world/houses/house_textures.json"), "w"), ensure_ascii=False, indent=1)
print("ok")
