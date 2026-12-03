#!/usr/bin/env python3
"""Паспорта 19 районов → tools/city_passport.json: OSM id → стиль дома для сборки города.
Запуск: python3 mkstyle.py ПАПКА_ПАСПОРТОВ(*_passport.json) ВЫХОД.json
Стиль: lv этажи, rgb цвет стен, ent маска сторон входа (бит 0 С, 1 СВ, 2 В, 3 ЮВ, 4 Ю, 5 ЮЗ, 6 З, 7 СЗ), bal балконы, roof 0 плоская / 1 скатная, conf уверенность, mt материал (1 кирпич, 2 панель, 3 штукатурка/плитка/обшивка)."""
import json, glob, re, sys, os, collections
SRC, OUT = sys.argv[1], sys.argv[2]
DIRS = [("северо-восток", 1), ("северо-запад", 7), ("юго-восток", 3), ("юго-запад", 5), ("север", 0), ("восток", 2), ("юг", 4), ("запад", 6)]
ADJ = {"северо-восточ": 1, "северо-запад": 7, "юго-восточ": 3, "юго-запад": 5, "северн": 0, "восточн": 2, "южн": 4, "западн": 6}
def dirs(txt):
    t = (txt or "").lower(); m = 0
    if "со всех сторон" in t: return 0b01010101
    for w, b in DIRS:
        while w in t:
            m |= 1 << b; t = t.replace(w, " ", 1)
    for st, b in [("с севера", 0), ("с востока", 2), ("с юга", 4), ("с запада", 6)]:
        if st in (txt or "").lower(): m |= 1 << b
    return m
def levels(s):
    if s is None: return 0
    m = re.findall(r"\d+", str(s))
    if not m: return 0
    v = [int(x) for x in m[:2]]
    return max(1, min(40, round(sum(v) / len(v) + 0.01)))
# цвет стен: первое совпадение по порядку (материал + цвет), слова из колонки «стены и приметы»
COL = [
    (r"красн\w* кирпич|кирпич\w* красн|красно-коричнев", (150, 78, 60)), (r"бел\w* (силикатн\w* )?кирпич|кирпич\w* бел|силикат", (206, 202, 192)),
    (r"жёлт\w* кирпич|кирпич\w* жёлт", (204, 176, 112)), (r"кирпич", (158, 96, 74)),
    (r"розов", (212, 170, 160)), (r"жёлт", (218, 196, 128)), (r"бежев", (212, 198, 166)), (r"зелён\w* (стен|фасад|штукатур|панел)", (150, 176, 140)),
    (r"син\w* (стен|фасад|панел|профлист|сайдинг)|голуб", (120, 150, 184)), (r"сер\w* панел|панел\w* сер|сер\w* бетон|бетон", (170, 168, 162)),
    (r"панел", (190, 186, 174)), (r"бел|светл", (222, 218, 208)), (r"сер", (164, 164, 160)), (r"коричнев", (130, 96, 72)), (r"сайдинг|профлист", (176, 180, 184)),
]
def color(walls):
    t = (walls or "").lower()
    if not t or ("закрыт" in t and not re.search(r"кирпич|панел|плитк|штукатур|бел|сер|жёлт|бежев|розов", t)): return None
    for rx, c in COL:
        if re.search(rx, t): return c
    return None
st = {}; stat = collections.Counter()
for f in sorted(glob.glob(os.path.join(SRC, "*_passport.json"))):
    d = json.load(open(f)); slug = os.path.basename(f).split("_")[0]
    for key, rows in d.items():
        if not isinstance(rows, list): continue
        for r in rows:
            if not isinstance(r, dict) or not r.get("id"): continue
            w = (r.get("walls") or "").lower(); what = (r.get("what") or "").lower()
            s = {"d": slug, "lv": levels(r.get("levels")), "ent": dirs(r.get("entr")), "conf": {"высокая": 2, "средняя": 1}.get(r.get("conf"), 0)}
            c = color(r.get("walls"))
            if c: s["rgb"] = list(c)
            if re.search(r"балкон|лоджи", w) and "без балкон" not in w: s["bal"] = 1
            bd = 0
            for stem, b in ADJ.items():
                if re.search(r"(балкон|лоджи)\w*[^,;.]{0,25}" + stem + r"|" + stem + r"\w*[^,;.]{0,25}(балкон|лоджи)", w): bd |= 1 << b
            for wd, b in DIRS:
                if re.search(r"(балкон|лоджи)\w* (на |с |— )?" + wd, w): bd |= 1 << b
            if bd: s["bald"] = bd; s["bal"] = 1
            if re.search(r"двускатн|вальмов|шифер|черепиц|скатн|мансард", w): s["roof"] = 1
            mt = 1 if "кирпич" in w else 2 if "панел" in w else 3 if re.search(r"штукатур|плитк|сайдинг|профлист", w) else 0
            if mt: s["mt"] = mt
            if "жил" in what or "общежит" in what or "башня" in what: s["res"] = 1
            st[str(r["id"])] = s
            stat["всего"] += 1; stat["этажи"] += s["lv"] > 0; stat["цвет"] += "rgb" in s; stat["вход"] += s["ent"] > 0; stat["балконы"] += "bal" in s; stat["крыша скатная"] += "roof" in s
json.dump(st, open(OUT, "w"), ensure_ascii=False, separators=(",", ":"), sort_keys=True)
print(dict(stat))
