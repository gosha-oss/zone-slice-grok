#!/usr/bin/env python3
"""Собирает текстуры города для Godot: три «листа» (цвет, рельеф, ORM) по 8×7 слоёв
и файл world/city_tex.gd с номерами слоёв и размерами плиток.

Запуск:  python3 make_city_arrays.py <папка 02_processed> <папка проекта Godot>
Вход — то, что сделал пакет обработки (materials.json и папки <ID>_<имя>).
Выход — textures/city/city_alb.webp, city_nrm.webp, city_orm.webp (+ .import)
и world/city_tex.gd. Листы большие, в git не кладутся (см. .gitignore).
"""
import json
import os
import sys

from PIL import Image

COLS, ROWS = 8, 7
SZ = 1024          # слой цвета и рельефа
SZ_ORM = 512       # слой ORM

# порядок слоёв: (код в коде игры, ID материала, часть набора или None)
LAYERS = [
    ("A01", "A01"), ("A02", "A02"), ("A03", "A03"), ("A04", "A04"), ("A05", "A05"), ("A06", "A06"),
    ("A07", "A07"), ("A08", "A08"), ("A09", "A09"), ("A10", "A10"), ("A11", "A11"), ("A12", "A12"),
    ("B01", "B01"), ("B02", "B02"), ("B03", "B03"), ("B04", "B04"), ("B05", "B05"), ("B06", "B06"),
    ("B07", "B07"), ("B08", "B08"), ("B09", "B09"), ("B10", "B10"), ("B11", "B11"), ("B12", "B12"),
    ("V01", "V01"), ("V02", "V02"), ("V03", "V03"), ("V04", "V04"),
    ("G01", "G01"), ("G02", "G02"), ("G03", "G03"), ("G04", "G04"), ("G05", "G05"), ("G06", "G06"),
    ("G07", "G07"), ("G08", "G08"),
    ("Z01", "Z01"), ("Z02", "Z02"), ("Z03", "Z03"), ("Z04", "Z04"), ("Z05", "Z05"), ("Z06", "Z06"), ("Z07", "Z07"),
    ("WIN1", "D01", 1), ("WIN2", "D01", 2), ("WIN3", "D01", 3), ("WIN4", "D01", 4), ("WIN5", "D01", 5), ("WIN6", "D01", 6),
    ("DOOR1", "D03", 1), ("DOOR2", "D03", 2), ("DOOR3", "D03", 3), ("DOOR4", "D03", 4), ("DOOR5", "D03", 5), ("DOOR6", "D03", 6),
]
# правка цвета слоя при сборке листа: насыщенность (1 = как есть) и яркость.
# Z06 сосна: Flow дал слишком оранжевую кору — у старой сосны внизу ствол серо-коричневый.
# B06 панель с галькой: светлые пятна цемента складываются в ромбы на повторе — крупные пятна убираем
# (крупную неровность даёт игра сама).
ADJUST = {"Z06": {"sat": 0.55, "bri": 0.9}, "B06": {"flat": 48}}


def flatten(im, r):
    """Убрать крупные пятна света, оставить мелкий рисунок (плитка остаётся без шва)."""
    import numpy as np
    from PIL import ImageFilter
    w, h = im.size
    big = Image.new("RGB", (w * 3, h * 3))
    for i in range(3):
        for j in range(3):
            big.paste(im, (i * w, j * h))
    blur = big.filter(ImageFilter.GaussianBlur(r)).crop((w, h, 2 * w, 2 * h))
    a = np.asarray(im).astype(np.float32)
    b = np.asarray(blur).astype(np.float32) + 1.0
    out = a / b * b.reshape(-1, 3).mean(0)
    return Image.fromarray(np.clip(out, 0, 255).astype("uint8"))
# шероховатость для частей наборов без своей карты ORM
PART_ROUGH = {"D01": 0.32, "D03": 0.62}


def to_lin(c):
    c = c / 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


LUT = [to_lin(i) for i in range(256)]


def fit(im, size, tile):
    """Привести к квадрату size. Плитку уменьшаем без шва: ровно вдвое — усреднением 2×2,
    иначе — через окружение копиями (3×3) и обрезку."""
    if im.size == (size, size):
        return im
    if tile and im.size == (size * 2, size * 2):
        return im.resize((size, size), Image.BOX)
    if not tile:
        return im.resize((size, size), Image.LANCZOS)
    w, h = im.size
    big = Image.new(im.mode, (w * 3, h * 3))
    for i in range(3):
        for j in range(3):
            big.paste(im, (i * w, j * h))
    big = big.resize((size * 3, size * 3), Image.LANCZOS)
    return big.crop((size, size, size * 2, size * 2))


def mean_lin(im):
    small = im.convert("RGB").resize((64, 64), Image.BOX)
    px = list(small.getdata())
    r = sum(LUT[p[0]] for p in px) / len(px)
    g = sum(LUT[p[1]] for p in px) / len(px)
    b = sum(LUT[p[2]] for p in px) / len(px)
    return r, g, b


def main():
    src, dst = sys.argv[1], sys.argv[2]
    mats = {m["id"]: m for m in json.load(open(os.path.join(src, "materials.json"), encoding="utf-8"))}
    out_dir = os.path.join(dst, "textures", "city")
    os.makedirs(out_dir, exist_ok=True)
    alb = Image.new("RGBA", (COLS * SZ, ROWS * SZ), (128, 128, 128, 255))
    nrm = Image.new("RGB", (COLS * SZ, ROWS * SZ), (128, 128, 255))
    orm = Image.new("RGB", (COLS * SZ_ORM, ROWS * SZ_ORM), (255, 230, 0))
    info = []
    for li, entry in enumerate(LAYERS):
        code, mid = entry[0], entry[1]
        part = entry[2] if len(entry) > 2 else None
        m = mats[mid]
        x, y = (li % COLS), (li // COLS)
        kind = m["kind"]
        mode = "tile"
        scale = (float(m["metres_per_texture"] or 1.0),) * 2
        if part is not None:
            p = [q for q in m["parts"] if q["part"] == part][0]
            c = Image.open(os.path.join(src, p["file"])).convert("RGBA")
            n = Image.open(os.path.join(src, p["normal"])).convert("RGB")
            o = Image.new("RGB", (SZ_ORM, SZ_ORM), (255, int(PART_ROUGH.get(mid, 0.6) * 255), 0))
            ca, na = fit(c, SZ, False), fit(n, SZ, False)
            mode, scale = "card", (1.0, 1.0)
        else:
            tile = kind in ("tile", "cutout")
            if m.get("grey"):
                g = Image.open(os.path.join(src, m["grey"])).convert("RGB")
                t = Image.open(os.path.join(src, m["tintmask"])).convert("L")
                c = g.copy()
                c.putalpha(t.resize(g.size, Image.LANCZOS))
                mode = "tint"
            else:
                c = Image.open(os.path.join(src, m["color"])).convert("RGBA")
                if kind == "cutout":
                    mode = "cut"
            if kind == "single":
                mode, scale = "card", (1.0, 1.0)
            elif c.size[0] != c.size[1]:
                # неквадратная плитка: по вертикали метров меньше/больше
                scale = (scale[0], scale[0] * c.size[1] / c.size[0])
            n = Image.open(os.path.join(src, m["normal"])).convert("RGB")
            o = Image.open(os.path.join(src, m["orm"])).convert("RGB")
            ca, na = fit(c, SZ, tile), fit(n, SZ, tile)
            o = fit(o, SZ_ORM, tile)
        if code in ADJUST:
            from PIL import ImageEnhance
            adj = ADJUST[code]
            a_ch = ca.getchannel("A")
            rgb = ca.convert("RGB")
            if "flat" in adj:
                rgb = flatten(rgb, adj["flat"])
            rgb = ImageEnhance.Brightness(ImageEnhance.Color(rgb).enhance(adj.get("sat", 1.0))).enhance(adj.get("bri", 1.0))
            ca = rgb.convert("RGBA")
            ca.putalpha(a_ch)
        alb.paste(ca, (x * SZ, y * SZ))
        nrm.paste(na, (x * SZ, y * SZ))
        orm.paste(o, (x * SZ_ORM, y * SZ_ORM))
        mr, mg, mb = mean_lin(ca if mode != "tint" else ca.convert("RGB"))
        info.append({"code": code, "id": mid, "part": part, "mode": mode, "scale": scale, "mean": (mr, mg, mb)})
        print(li, code, mode, scale, "mean %.3f %.3f %.3f" % (mr, mg, mb))
    alb.save(os.path.join(out_dir, "city_alb.webp"), quality=92, method=4)
    nrm.save(os.path.join(out_dir, "city_nrm.webp"), quality=90, method=4)  # меньше 25 МБ — для переноса на ПК
    orm.save(os.path.join(out_dir, "city_orm.webp"), quality=92, method=4)
    imp = """[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[params]

compress/mode=2
compress/high_quality=false
compress/channel_pack=%d
mipmaps/generate=true
slices/horizontal=%d
slices/vertical=%d
"""
    for name, pack in (("city_alb", 0), ("city_nrm", 2), ("city_orm", 1)):
        ip = os.path.join(out_dir, name + ".webp.import")
        if os.path.exists(ip):   # не трогаем: Godot хранит там свой номер ресурса
            continue
        with open(ip, "w") as f:
            f.write(imp % (pack, COLS, ROWS))
    # код с номерами слоёв
    lines = [
        "class_name CityTex",
        "extends RefCounted",
        "## Сделано tools/textures/make_city_arrays.py — руками не править.",
        "## Номера слоёв в листах textures/city/*.webp, размер плитки в метрах (по горизонтали, по вертикали)",
        "## и средний цвет слоя (линейный), чтобы перекрашивать под цвет из паспорта.",
        "",
    ]
    for li, it in enumerate(info):
        lines.append("const %s := %d" % (it["code"], li))
    lines.append("const COUNT := %d" % (COLS * ROWS))
    sc = ", ".join("Vector2(%.4g, %.4g)" % it["scale"] for it in info)
    lines.append("const SCALES: Array[Vector2] = [%s]" % sc)
    mn = ", ".join("Color(%.4f, %.4f, %.4f)" % it["mean"] for it in info)
    lines.append("const MEANS: Array[Color] = [%s]" % mn)
    with open(os.path.join(dst, "world", "city_tex.gd"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print("ok", len(info), "слоёв")


if __name__ == "__main__":
    main()
