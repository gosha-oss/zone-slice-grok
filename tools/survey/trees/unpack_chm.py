"""Распаковка полосы карты высот крон Meta/WRI (cherkasy_chm_pack.bin) в GeoTIFF EPSG:3857.
Формат пакета: [8 байт длина json][json][сырые полосы плитки 1][сырые полосы плитки 2].
Каждая полоса = одна строка 65536 px, zlib + горизонтальный предиктор (2), uint8 = высота кроны в метрах.
Запуск: python3 -I unpack_chm.py <pack.bin> <out.tif> [col0 col1]
"""
import sys, json, zlib, struct
import numpy as np
import rasterio
from rasterio.transform import Affine

pack, out = sys.argv[1], sys.argv[2]
C0, C1 = (int(sys.argv[3]), int(sys.argv[4])) if len(sys.argv) > 4 else (29300, 45500)

raw = open(pack, 'rb').read()
hl = struct.unpack('<Q', raw[:8])[0]
meta = json.loads(raw[8:8 + hl].decode())
pos = 8 + hl
px, ox = meta['px'], meta['ox']
rows = []
top_y = None
for q in ('120303321', '120303323'):
    m = meta['tiles'][q]
    n = m['r1'] - m['r0'] + 1
    assert sum(m['bc']) == m['len']
    if top_y is None:
        top_y = m['oy'] - m['r0'] * px   # верх первой плитки; вторая стыкуется (проверка ниже)
    for bc in m['bc']:
        row = np.frombuffer(zlib.decompress(raw[pos:pos + bc]), dtype=np.uint8)
        assert row.size == m['width']
        row = np.cumsum(row.astype(np.uint16), dtype=np.uint64).astype(np.uint8)  # предиктор 2, mod 256
        rows.append(row[C0:C1])
        pos += bc
assert pos == len(raw), (pos, len(raw))
# шов между плитками: нижняя строка плитки 321 (65535) -> верхняя строка плитки 323 (0)
m1, m2 = meta['tiles']['120303321'], meta['tiles']['120303323']
assert m1['r1'] == 65535 and m2['r0'] == 0
assert abs((m1['oy'] - 65536 * px) - m2['oy']) < 0.01
arr = np.vstack(rows)
H, W = arr.shape
T = Affine(px, 0, ox + C0 * px, 0, -px, top_y)
with rasterio.open(out, 'w', driver='GTiff', height=H, width=W, count=1, dtype='uint8', crs='EPSG:3857',
                   transform=T, compress='deflate', tiled=True, blockxsize=512, blockysize=512,
                   predictor=2) as dst:
    dst.write(arr, 1)
print('ok', H, W, 'x0', T.c, 'y0', T.f, 'px', px, 'max', int(arr.max()), 'cover>=3m',
      round(float((arr >= 3).mean()), 4))
