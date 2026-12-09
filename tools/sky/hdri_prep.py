"""Небо из HDRI (Poly Haven, CC0): где в панораме солнце и насколько ярко небо.

Солнце в игре рисует своя лампа (DirectionalLight), поэтому в панораме его диск срезается (шейдер неба
ограничивает яркость), а панорама поворачивается так, чтобы её светлое пятно вокруг солнца стояло там же,
где игровое солнце. Здесь считаем:
  sun_u, sun_v — где в кадре солнце (0..1), phi — его угол для шейдера (atan(x, -z));
  sky_avg — средняя яркость неба над головой без солнца (с весом cos — как её «видит» газон);
  clamp — потолок яркости в шейдере (чуть выше самых ярких облаков).
Пишет world/sky/<имя>.json; саму панораму уменьшает до 4096×2048 и сохраняет .hdr.

    python tools/sky/hdri_prep.py <файл.hdr> [...]
"""
import json, math, os, sys
os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
import numpy as np
import cv2

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "world", "sky")
os.makedirs(OUT, exist_ok=True)

for path in sys.argv[1:]:
    name = os.path.basename(path).replace("_4k.hdr", "").replace(".hdr", "")
    img = cv2.imread(path, cv2.IMREAD_ANYDEPTH | cv2.IMREAD_COLOR)[..., ::-1].astype(np.float32)   # RGB, линейно
    h, w, _ = img.shape
    lum = img @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    # солнце: центр масс самых ярких пикселей
    thr = np.percentile(lum, 99.995)
    ys, xs = np.nonzero(lum >= thr)
    wts = lum[ys, xs]
    # аккуратно с переходом через край по x
    ang = xs / w * 2 * math.pi
    cx = math.atan2((np.sin(ang) * wts).sum(), (np.cos(ang) * wts).sum()) % (2 * math.pi) / (2 * math.pi)
    cy = float((ys * wts).sum() / wts.sum()) / h
    sun_u, sun_v = cx, cy + 0.5 / h
    phi = (sun_u - 0.5) * 2 * math.pi                      # шейдер: u = atan(x, -z) / TAU + 0.5
    sun_el = 90.0 - sun_v * 180.0
    # яркость неба без солнца: маска 6° вокруг солнца
    vv, uu = np.mgrid[0:h, 0:w]
    th = (vv + 0.5) / h * math.pi                          # 0 — зенит
    ph = (uu + 0.5) / w * 2 * math.pi - math.pi
    dirs = np.stack([np.sin(th) * np.sin(ph), np.cos(th), -np.sin(th) * np.cos(ph)], -1)
    sdir = np.array([math.sin(math.radians(90 - sun_el)) * math.sin(phi), math.cos(math.radians(90 - sun_el)),
                     -math.sin(math.radians(90 - sun_el)) * math.cos(phi)])
    near_sun = (dirs @ sdir) > math.cos(math.radians(6.0))
    up = th < math.pi / 2
    wgt = np.cos(th) * np.sin(th)                          # cos (как газон) × площадь пикселя
    m = up & ~near_sun
    sky_avg = float((lum * wgt)[m].sum() / wgt[m].sum())
    clouds_max = float(np.percentile(lum[m], 99.9))
    sun_share = float((lum * wgt)[up & near_sun].sum() / (lum * wgt)[up].sum())
    # уменьшить до 4096×2048 и сохранить .hdr (без солнца выше потолка — меньше «звона» при уменьшении)
    cap = clouds_max * 1.5
    small = np.minimum(img, cap)
    if w > 4096:
        small = cv2.resize(small, (4096, 2048), interpolation=cv2.INTER_AREA)
    exr = os.path.join(OUT, name + ".hdr")
    ok = cv2.imwrite(exr, small[..., ::-1].astype(np.float32))
    info = {"file": name + ".hdr", "sun_u": round(sun_u, 5), "sun_v": round(sun_v, 5), "phi": round(phi, 5),
            "sun_el_deg": round(sun_el, 2), "sky_avg": round(sky_avg, 4), "clouds_max": round(clouds_max, 3),
            "clamp": round(cap, 3), "sun_share": round(sun_share, 3), "src": os.path.basename(path),
            "license": "CC0, Poly Haven (polyhaven.com)"}
    json.dump(info, open(os.path.join(OUT, name + ".json"), "w"), indent=1)
    print(name, "hdr" if ok else "HDR НЕ ЗАПИСАН", info)
