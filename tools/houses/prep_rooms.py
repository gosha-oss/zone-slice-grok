"""Атлас комнат для окон домов (10.12).

16 сферических фото интерьеров Poly Haven (CC0, 1k .hdr) → один атлас 4096×2048 (4×4 клетки 1024×512).
Каждое фото: экспозиция по среднему геометрическому, мягкий тон-маппинг (ACES), sRGB, лёгкое
размытие (за стеклом комната не должна быть резче улицы). Порядок клеток = номер комнаты в шейдере:
 0–9 жилые, 10–13 конторы/подъезды, 14–15 магазины/кафе.
Запуск: python3 tools/houses/prep_rooms.py <папка_с_hdr> <выход.jpg>
"""
import sys, json, os
import numpy as np
import cv2

ROOMS = [
    # жилые
    "combination_room", "hotel_room", "kiara_interior", "lebombo", "lythwood_lounge",
    "lythwood_room", "reading_room", "small_empty_house", "small_empty_room_1", "wooden_lounge",
    # конторы, лестницы, пустые
    "unfinished_office", "small_empty_room_3", "church_meeting_room", "old_room",
    # магазины / кафе
    "comfy_cafe", "decor_shop",
]
# поправка экспозиции на комнату (стопы): у некоторых фото окно занимает полкадра
EV = {"lebombo": -0.4, "kiara_interior": -0.2, "comfy_cafe": 0.2, "decor_shop": 0.1, "old_room": 0.3,
      "unfinished_office": -0.2, "small_empty_room_3": 0.0}


def aces(x):
    a, b, c, d, e = 2.51, 0.03, 2.43, 0.59, 0.14
    return np.clip((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0)


def to_srgb(x):
    return np.where(x <= 0.0031308, 12.92 * x, 1.055 * np.power(np.maximum(x, 1e-8), 1 / 2.4) - 0.055)


def main():
    src, out = sys.argv[1], sys.argv[2]
    W, H = 1024, 512
    atlas = np.zeros((H * 4, W * 4, 3), np.uint8)
    meta = []
    for i, name in enumerate(ROOMS):
        p = os.path.join(src, name + "_1k.hdr")
        im = cv2.imread(p, cv2.IMREAD_ANYDEPTH | cv2.IMREAD_COLOR)
        if im is None:
            raise SystemExit("нет файла " + p)
        im = cv2.resize(im, (W, H), interpolation=cv2.INTER_AREA).astype(np.float32)
        lum = 0.2126 * im[..., 2] + 0.7152 * im[..., 1] + 0.0722 * im[..., 0]
        # среднее геометрическое по средней полосе (стены), без пересвеченных окон
        band = lum[int(H * 0.3):int(H * 0.75)]
        band = band[band < np.percentile(band, 92)]
        g = float(np.exp(np.mean(np.log(np.maximum(band, 1e-4)))))
        k = 0.22 / g * (2.0 ** EV.get(name, 0.0))
        x = im * k
        # пересвет окон внутри комнаты гасим отдельно — иначе за стеклом видно «второе окно» белым пятном
        x = x / (1.0 + np.maximum(x - 1.2, 0.0) * 0.6)
        y = to_srgb(aces(x))
        y = (np.clip(y, 0, 1) * 255.0 + 0.5).astype(np.uint8)
        y = cv2.GaussianBlur(y, (0, 0), 1.1)
        # шов по долготе: края клетки свести (чтобы в шейдере не было линии на стыке 0/360°)
        r, c = divmod(i, 4)
        atlas[r * H:(r + 1) * H, c * W:(c + 1) * W] = y
        meta.append({"id": i, "room": name, "gain": round(k, 4)})
        print(i, name, "gain", round(k, 3))
    cv2.imwrite(out, atlas, [cv2.IMWRITE_JPEG_QUALITY, 92])
    with open(os.path.splitext(out)[0] + ".json", "w") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
