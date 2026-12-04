# -*- coding: utf-8 -*-
"""Лист проверки: картинка | проба повтора 3x3 | кадры Google из таблицы.
Запуск: python3 compare.py ID файл.jpg [выход.jpg]   (prompts.json лежит рядом с папкой tools)
Кадры берутся из SURVEY (по умолчанию /mnt/user-data/uploads/survey или E:\\...\\01_refs\\survey)."""
import sys, os, json
from PIL import Image
here = os.path.dirname(os.path.abspath(__file__))
pj = os.path.join(here, "..", "prompts.json")
ID, tex = sys.argv[1], sys.argv[2]
out = sys.argv[3] if len(sys.argv) > 3 else "cmp_%s.jpg" % ID
SURVEY = os.environ.get("SURVEY", "/mnt/user-data/uploads/survey")
items = {i["id"]: i for i in json.load(open(pj))}
refs = []
for r in items[ID]["refs"]:
    if r["frame"]:
        p = os.path.join(SURVEY, r["slug"], "shots", r["frame"] + ".jpg")
        if os.path.exists(p): refs.append(p)
t = Image.open(tex).convert("RGB"); print("size", t.size)
S = 480
a = t.resize((S, int(S * t.height / t.width)))
r3 = 256; t3 = t.resize((r3, int(r3 * t.height / t.width)))
rep = Image.new("RGB", (t3.width * 3, t3.height * 3))
for i in range(3):
    for j in range(3): rep.paste(t3, (i * t3.width, j * t3.height))
imgs = [a, rep.resize((S, int(S * rep.height / rep.width)))]
for p in refs:
    im = Image.open(p).convert("RGB"); im.thumbnail((S * 2, S)); imgs.append(im)
H = max(i.height for i in imgs) + 20
W = sum(i.width for i in imgs) + 10 * (len(imgs) + 1)
sh = Image.new("RGB", (W, H), (30, 30, 30)); x = 10
for i in imgs: sh.paste(i, (x, 10)); x += i.width + 10
sh.save(out, quality=85); print("saved", out, sh.size, "refs:", len(refs))
