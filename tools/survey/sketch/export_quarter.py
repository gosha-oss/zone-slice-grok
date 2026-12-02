#!/usr/bin/env python3
"""Пакет данных квартала Момота 1–9 для сборки в Blender/Godot (без Blender): дома, входы, балконы, деревья, заборы, дороги, рельеф.
Координаты игры: x на восток, z на юг, y вверх; 0 по высоте = уровень Днепра."""
import json, importlib.util, math, sys
spec = importlib.util.spec_from_file_location("sq", "/home/claude/walk/sketch/sketch_quarter.py"); sq = importlib.util.module_from_spec(spec); spec.loader.exec_module(sq)
import numpy as np
from shapely.geometry import LineString, box
R = lambda v: round(float(v), 2)
out = {"about": "Квартал Момота 1–9, Луначарка. x восток, z юг, y вверх, 0 = уровень Днепра. Эскиз-данные, не финал.",
       "window": {"x0": sq.WIN[0], "x1": sq.WIN[1], "z0": sq.WIN[2], "z1": sq.WIN[3]}, "buildings": [], "trees": [], "fences": [], "roads": []}
for b in sq.BLD["buildings"]:
    if not sq.inwin(b["cx"], b["cz"], 0): continue
    num = b["tags"].get("addr:housenumber", ""); street = b["tags"].get("addr:street", "")
    pp = sq.PASSPORT.get(num) if "Момота" in street and abs(b["cx"] + 2330) < 160 else None
    rec = {"kind": b["kind"], "height_osm": R(b["h"]), "base_y": R(b["base"]), "lowest_y": R(b["lo"]), "footprint": [[R(x), R(z)] for x, z in b["pts"]],
           "street": street or None, "number": num or None, "passport": None}
    if pp:
        sq.plan_facades(b, pp)
        ents = []
        for (ea, ec, px, pz, ux, uz) in sq.ENTR[id(b)]:
            nx, nz = sq.outward(ea, ec, b["pts"]); ents.append({"x": R(px), "z": R(pz), "nx": R(nx), "nz": R(nz)})
        rec["passport"] = {"floors": int(round((b["h"] - 0.8) / 3.0)), "wall_rgb": list(pp["wall"]), "foot_rgb": list(pp.get("foot", [])) or None,
                           "entrance_side": pp["side"], "entrances": ents, "balcony_sides": pp["bal"],
                           "balcony_edges": [[[R(a[0]), R(a[1])], [R(c[0]), R(c[1])]] for a, c in sq.BALC[id(b)]], "note": pp["note"]}
    out["buildings"].append(rec)
for x, z, h, r, sp, src in sq.TREES: out["trees"].append({"x": R(x), "z": R(z), "h": R(h), "r": R(r), "species": sp, "src": src})
for br in sq.BAR:
    pts = [[R(x), R(z)] for x, z in br["pts"] if sq.inwin(x, z, 0)]
    if len(pts) >= 2: out["fences"].append({"type": br["t"], "pts": pts})
W = box(sq.WIN[0], sq.WIN[2], sq.WIN[1], sq.WIN[3])
for r in sq.ROADS:
    if r["bridge"] or r["cls"] == 7: continue
    g = LineString(r["pts"]).intersection(W)
    for gg in ([g] if g.geom_type == "LineString" else list(getattr(g, "geoms", []))):
        if gg.geom_type == "LineString" and not gg.is_empty: out["roads"].append({"cls": r["cls"], "width": R(r["w"]), "pts": [[R(x), R(z)] for x, z in gg.coords]})
st = 4.0; xs = np.arange(sq.WIN[0], sq.WIN[1] + 0.01, st); zs = np.arange(sq.WIN[2], sq.WIN[3] + 0.01, st)
XX, ZZ = np.meshgrid(xs, zs); H = sq.hgt_arr(XX.ravel(), ZZ.ravel()).reshape(XX.shape)
out["ground"] = {"step": st, "x0": R(xs[0]), "z0": R(zs[0]), "cols": len(xs), "rows": len(zs), "y_cm": [[int(round(v * 100)) for v in row] for row in H]}
json.dump(out, open(sys.argv[1], "w"), ensure_ascii=False, separators=(",", ":"))
print(len(out["buildings"]), "зданий,", sum(1 for b in out["buildings"] if b["passport"]), "с паспортом,", len(out["trees"]), "деревьев,", len(out["fences"]), "заборов,", len(out["roads"]), "дорог")
