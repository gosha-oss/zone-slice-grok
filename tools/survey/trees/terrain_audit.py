import osmium, gzip, numpy as np, math, json
from scipy import ndimage
from shapely.geometry import LineString, box
BB = box(31.94, 49.35, 32.14, 49.51)
def load(n): return np.frombuffer(gzip.open(f'/home/claude/mapsrc/{n}.hgt.gz').read(), dtype='>i2').reshape(3601,3601).astype('float32')
dem = np.hstack([load('N49E031')[:, :-1], load('N49E032')])
def elev(lon, lat):
    return ndimage.map_coordinates(dem, [[(50-lat)*3600],[ (lon-31)*3600]], order=1)[0] if False else float(ndimage.map_coordinates(dem, [np.array([(50-lat)*3600]), np.array([(lon-31)*3600])], order=1)[0])
class H(osmium.SimpleHandler):
    def __init__(s): super().__init__(); s.br=[]; s.val=[]; s.wat=0
    def way(s, w):
        t = w.tags
        try: c = [(n.lon, n.lat) for n in w.nodes]
        except Exception: return
        if len(c) < 2: return
        if t.get('bridge') not in (None, 'no') and (t.get('highway') or t.get('railway')):
            ls = LineString(c)
            if not ls.intersects(BB): return
            L = ls.length*(111200*0.5+ 72500*0.5)  # грубо
            L = sum(math.hypot((a[0]-b[0])*72532, (a[1]-b[1])*111218) for a, b in zip(c, c[1:]))
            s.br.append({'name': t.get('name',''), 'type': t.get('highway') or t.get('railway'), 'layer': t.get('layer',''), 'L': round(L), 'ends': (round(elev(*c[0])), round(elev(*c[-1]))), 'mid': round(elev(*c[len(c)//2])), 'at': (round(c[len(c)//2][1],4), round(c[len(c)//2][0],4))})
        if t.get('natural') in ('valley','ravine','gully','ditch') or t.get('waterway') in ('ditch','drain','stream'):
            ls = LineString(c)
            if ls.intersects(BB): s.val.append(t.get('natural') or t.get('waterway'))
h = H(); h.apply_file('/home/claude/mapsrc/cherkasy_oblast-latest.osm.pbf', locations=True)
br = sorted(h.br, key=lambda b: -b['L'])
print('мостов/путепроводов всего', len(br), ', длиннее 40 м:', sum(b['L']>=40 for b in br), ', длиннее 100 м:', sum(b['L']>=100 for b in br))
for b in br[:12]: print(b)
from collections import Counter
print('овраги/канавы/ручьи в OSM', Counter(h.val))
