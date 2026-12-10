"""Вывески магазинов для домов конструктора (10.12).

Придуманные общие названия по-украински (никаких настоящих марок). Атлас 2048×2560: 2 столбца × 10 строк,
клетка 1024×256 (4:1). Фон клетки ровный — в игре вывеска шире 4:1 добирается полями того же цвета
(цвета фона и букв записаны в signs.json рядом с атласом и продублированы в house_builder.gd).
Шрифты: Roboto Condensed / Open Sans / DejaVu (OFL / свободные), растеризуются в картинку.
Запуск: python3 tools/houses/prep_signs.py <выход.png>
"""
import sys, json, os, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter

FONTS = {
    "cond": ("/usr/share/fonts/truetype/google-fonts/ofl/roboto/Roboto[wdth,wght].ttf", {"wdth": 75, "wght": 700}),
    "sans": ("/usr/share/fonts/truetype/google-fonts/ofl/opensans/OpenSans[wdth,wght].ttf", {"wdth": 87.5, "wght": 700}),
    "serif": ("/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf", None),
    "dejavu": ("/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf", None),
}
# текст, фон, буквы, шрифт, значок
SIGNS = [
    ("ПРОДУКТИ", (168, 30, 32), (250, 248, 240), "cond", None),
    ("АПТЕКА", (12, 140, 76), (255, 255, 255), "sans", "cross"),
    ("КАВА", (62, 40, 30), (236, 214, 170), "serif", None),
    ("КВІТИ", (196, 40, 110), (255, 255, 255), "sans", None),
    ("ОПТИКА", (244, 244, 240), (20, 50, 120), "cond", None),
    ("ХЛІБ", (240, 196, 40), (96, 48, 20), "serif", None),
    ("ПЕРУКАРНЯ", (24, 24, 26), (240, 240, 240), "cond", None),
    ("ГОСПТОВАРИ", (24, 84, 170), (255, 255, 255), "cond", None),
    ("М'ЯСО · КОВБАСИ", (128, 36, 30), (255, 240, 220), "cond", None),
    ("РЕМОНТ ВЗУТТЯ", (246, 170, 20), (20, 20, 20), "dejavu", None),
    ("КАНЦТОВАРИ", (0, 120, 128), (255, 255, 255), "cond", None),
    ("ОВОЧІ · ФРУКТИ", (86, 130, 30), (255, 255, 240), "cond", None),
    ("ЗООТОВАРИ", (236, 110, 20), (255, 255, 255), "sans", None),
    ("ОДЯГ", (220, 220, 216), (30, 30, 34), "sans", None),
    ("ЛОМБАРД", (22, 30, 64), (222, 182, 90), "serif", None),
    ("РЕМОНТ ТЕЛЕФОНІВ", (48, 50, 54), (255, 255, 255), "dejavu", None),
    ("КНИГИ", (120, 26, 40), (250, 236, 200), "serif", None),
    ("МЕБЛІ", (90, 64, 44), (255, 250, 240), "cond", None),
    ("ВЗУТТЯ", (30, 30, 30), (232, 60, 50), "sans", None),
    ("САЛОН КРАСИ", (236, 220, 228), (150, 30, 90), "serif", None),
]
CW, CH = 1024, 256


def font(kind, size):
    path, var = FONTS[kind]
    f = ImageFont.truetype(path, size)
    if var:
        vals = []
        for a in f.get_variation_axes():
            nm = a["name"].decode() if isinstance(a["name"], bytes) else str(a["name"])
            key = "wght" if "eight" in nm else ("wdth" if "idth" in nm else "")
            vals.append(var.get(key, a["default"]))
        f.set_variation_by_axes(vals)
    return f


def cell(text, bg, fg, kind, icon, rnd):
    im = Image.new("RGB", (CW, CH), bg)
    d = ImageDraw.Draw(im)
    pad = 26
    x0 = pad
    if icon == "cross":
        s = CH - 2 * 48
        cx, cy = 60 + s // 2, CH // 2
        t = s // 3
        d.rectangle([cx - s // 2, cy - t // 2, cx + s // 2, cy + t // 2], fill=fg)
        d.rectangle([cx - t // 2, cy - s // 2, cx + t // 2, cy + s // 2], fill=fg)
        x0 = 60 + s + 30
    # подобрать размер: высота букв ~ 58 % клетки, ширина — в поле
    size = int(CH * 0.62)
    while size > 40:
        f = font(kind, size)
        bb = d.textbbox((0, 0), text, font=f)
        if bb[2] - bb[0] <= CW - x0 - pad and bb[3] - bb[1] <= CH * 0.6:
            break
        size -= 4
    bb = d.textbbox((0, 0), text, font=f)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    tx = x0 + (CW - x0 - pad - tw) // 2 - bb[0]
    ty = (CH - th) // 2 - bb[1]
    d.text((tx, ty), text, font=f, fill=fg)
    # тонкая рамка у части вывесок
    if rnd.random() < 0.5:
        d.rectangle([6, 6, CW - 7, CH - 7], outline=tuple(int(c * 0.8) for c in bg), width=4)
    # выгорание и пыль: мягкие пятна, к низу темнее
    noise = Image.effect_noise((CW // 8, CH // 8), 40).resize((CW, CH), Image.BILINEAR).filter(ImageFilter.GaussianBlur(6))
    grad = Image.linear_gradient("L").resize((CW, CH))
    px = im.load(); nz = noise.load(); gr = grad.load()
    for y in range(0, CH):
        for x in range(0, CW):
            k = 1.0 + (nz[x, y] - 128) / 128.0 * 0.06 - gr[x, y] / 255.0 * 0.07
            r, g, b = px[x, y]
            px[x, y] = (min(255, int(r * k)), min(255, int(g * k)), min(255, int(b * k)))
    return im


def main():
    out = sys.argv[1]
    rnd = random.Random(1012)
    atlas = Image.new("RGB", (CW * 2, CH * 10), (0, 0, 0))
    meta = []
    for i, (text, bg, fg, kind, icon) in enumerate(SIGNS):
        im = cell(text, bg, fg, kind, icon, rnd)
        r, c = divmod(i, 2)
        atlas.paste(im, (c * CW, r * CH))
        meta.append({"id": i, "text": text, "bg": bg, "fg": fg})
    atlas.save(out)
    with open(os.path.splitext(out)[0] + ".json", "w") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    print("signs", len(SIGNS))


if __name__ == "__main__":
    main()
