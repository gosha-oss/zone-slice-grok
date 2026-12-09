"""Текстуры растений-фотосканов Poly Haven (CC0) для площади: цвет + альфа → PNG RGBA, нормали, ORM. См. ph_plants.py."""
import os, sys
import numpy as np
from PIL import Image

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "textures", "pilot")
for name in ["grass_bermuda_01", "dandelion_01", "shrub_sorrel_01", "weed_plant_02"]:
    t = os.path.join(SRC, name, "textures")
    diff = Image.open(os.path.join(t, name + "_diff_2k.jpg")).convert("RGB")
    al = Image.open(os.path.join(t, name + "_alpha_2k.jpg")).convert("L")
    rgba = diff.copy(); rgba.putalpha(al)
    rgba.save(os.path.join(OUT, "scan_" + name + "_alb.png"))
    Image.open(os.path.join(t, name + "_nor_gl_2k.jpg")).convert("RGB").save(os.path.join(OUT, "scan_" + name + "_nrm.png"))
    arm = np.asarray(Image.open(os.path.join(t, name + "_arm_2k.jpg")).convert("RGB"))
    Image.fromarray(np.dstack([arm[..., 0], arm[..., 1], np.zeros_like(arm[..., 0])])).save(os.path.join(OUT, "scan_" + name + "_orm.png"))
    print(name, "ok")
