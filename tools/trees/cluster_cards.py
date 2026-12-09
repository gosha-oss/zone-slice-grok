"""Карточки-«гроздья» для больших деревьев: на одной карточке — конец ветки с 7–11 веточками веером.

Из карточек одиночных веточек (textures/trees/<порода>_cards.png, 2×2 по 1024, их делает twig_cards.py)
собирает 4 разные грозди (атлас 2×2 по 1024): веточки расходятся из нижней части клетки вверх и в стороны,
задние темнее (тень от передних), часть отражена. Листва закрывает ~35–45 % клетки — крона из ~1500 таких
карточек выглядит плотной, а треугольников мало (2 на карточку).

    python3 tools/trees/cluster_cards.py <порода> [<порода> ...]
Выход: textures/trees/<порода>_clusters.png и .json (размер карточки в метрах, доля закрытия).
"""
import os, sys, json, math, random
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
TD = os.path.join(ROOT, "textures", "trees")
CELL = 1024

for sp in sys.argv[1:]:
    src = Image.open(os.path.join(TD, sp + "_cards.png")).convert("RGBA")
    meta = json.load(open(os.path.join(TD, sp + "_cards.json")))
    twigs = [src.crop(((i % 2) * CELL, (i // 2) * CELL, (i % 2 + 1) * CELL, (i // 2 + 1) * CELL)) for i in range(4)]
    out = Image.new("RGBA", (CELL * 2, CELL * 2), (0, 0, 0, 0))
    covers = []
    for ci in range(4):
        r = random.Random(100 + ci * 7 + len(sp))
        cell = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
        n = r.randint(7, 11)
        items = []
        for k in range(n):
            ang = r.uniform(-62, 62) * (0.4 + 0.6 * (k + 0.5) / n) * (1 if k % 2 else -1)
            sc = r.uniform(0.50, 0.68)
            depth = r.random()                   # 0 — сзади, 1 — спереди
            bx = CELL * (0.5 + r.uniform(-0.10, 0.10))
            by = CELL * (0.98 - r.uniform(0.0, 0.30))
            items.append((depth, ang, sc, bx, by, r.randrange(4), r.random() < 0.5))
        for depth, ang, sc, bx, by, ti, flip in sorted(items):
            t = twigs[ti]
            if flip:
                t = t.transpose(Image.FLIP_LEFT_RIGHT)
            s = int(CELL * sc)
            t = t.resize((s, s), Image.LANCZOS)
            # тень сзади: темнее и чуть холоднее
            a = np.asarray(t).astype(np.float32)
            k = 0.62 + 0.38 * depth
            a[..., :3] *= np.array([k, k * 1.01, k * 1.03])
            t = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")
            # поворот вокруг основания (низ середины веточки)
            big = Image.new("RGBA", (s * 2, s * 2), (0, 0, 0, 0))
            big.paste(t, (s // 2, 0), t)                 # основание — в центре big (s, s)
            big = big.rotate(ang, resample=Image.BICUBIC, center=(s, s))
            cell.alpha_composite(big, (int(bx - s), int(by - s)))
        al = np.asarray(cell)[..., 3] / 255.0
        covers.append(round(float((al > 0.5).mean()), 3))
        out.paste(cell, ((ci % 2) * CELL, (ci // 2) * CELL))
    out.save(os.path.join(TD, sp + "_clusters.png"))
    card_m = round(meta["card_m"] * 1.9, 3)
    json.dump({"card_m": card_m, "cover": covers, "from": sp + "_cards.png"}, open(os.path.join(TD, sp + "_clusters.json"), "w"))
    print(sp, "гроздья:", card_m, "м, закрытие", covers)
