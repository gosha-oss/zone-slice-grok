"""Земля клумбы из фотоскана Poly Haven farm_soil (CC0): темнее и чуть серее (полевой чернозём, политый),
карты в формате площади: _alb.jpg, _nrm.png (OpenGL), _orm.png (R — AO, G — шероховатость, B — 0).

    python tools/trees/ph_soil.py <папка farm_soil> [имя=bed_soil_ph]
"""
import os, sys, glob
import numpy as np
from PIL import Image

src = sys.argv[1]
name = sys.argv[2] if len(sys.argv) > 2 else "bed_soil_ph"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "textures", "pilot")
g = lambda k: glob.glob(os.path.join(src, f"*_{k}_2k.jpg"))[0]
a = np.asarray(Image.open(g("Diffuse")).convert("RGB")).astype(np.float64) / 255.0
lin = a ** 2.2
l = lin @ [0.2126, 0.7152, 0.0722]
lin = lin * 0.85 + l[..., None] * 0.15          # чуть серее
lin = lin * 0.58                                  # темнее: чернозём, влажный
lin = lin * [1.0, 0.96, 0.90]                     # чуть теплее
alb = np.clip(lin, 0, 1) ** (1 / 2.2)
Image.fromarray((alb * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name + "_alb.jpg"), quality=92)
Image.open(g("nor_gl")).convert("RGB").save(os.path.join(OUT, name + "_nrm.png"))
ao = np.asarray(Image.open(g("AO")).convert("L")).astype(np.float64) / 255.0
ro = np.asarray(Image.open(g("Rough")).convert("L")).astype(np.float64) / 255.0
ro = np.clip(ro * 0.9, 0, 1)                      # влажная земля чуть глаже
orm = np.dstack([ao, ro, np.zeros_like(ao)])
Image.fromarray((orm * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name + "_orm.png"))
print("земля клумбы:", name, "средний тон", np.round(alb.reshape(-1, 3).mean(0), 3))
