"""Зоны земли для пород деревьев: леса, парки, вода, промзоны, жильё и т.д. из OSM (внутри города).
Запуск: python3 zones_extract.py  ->  zones_city.json  (список {cls, tags, wkt} в lon/lat)
"""
import osmium, json
from shapely import wkt as swkt
from shapely.geometry import box
from shapely.ops import unary_union

# рамка города с запасом (lon/lat)
BBOX = box(31.94, 49.35, 32.14, 49.51)
fac = osmium.geom.WKTFactory()

def classify(t):
    lu, nat, lei = t.get('landuse'), t.get('natural'), t.get('leisure')
    if nat == 'water' or t.get('waterway') == 'riverbank' or lu in ('reservoir', 'basin'): return 'water'
    if nat in ('wood',) or lu == 'forest': return 'forest'
    if nat in ('scrub', 'heath', 'grassland') : return 'scrub'
    if nat in ('wetland',): return 'wetland'
    if nat in ('sand', 'beach'): return 'sand'
    if lei in ('park', 'garden', 'nature_reserve', 'playground', 'recreation_ground') or lu in ('recreation_ground', 'village_green'): return 'park'
    if lei in ('pitch', 'stadium', 'sports_centre'): return 'sport'
    if lu == 'cemetery' or t.get('amenity') == 'grave_yard': return 'cemetery'
    if lu in ('allotments', 'orchard', 'vineyard', 'farmyard', 'greenhouse_horticulture'): return 'garden_plots'
    if lu in ('farmland', 'meadow', 'grass', 'plant_nursery'): return 'field'
    if lu in ('industrial', 'quarry', 'landfill', 'railway', 'brownfield', 'construction', 'garages'): return 'industrial'
    if lu in ('commercial', 'retail', 'military') : return 'commercial'
    if lu == 'residential': return 'residential'
    return None

class H(osmium.SimpleHandler):
    def __init__(self):
        super().__init__(); self.out = []
    def area(self, a):
        t = {k: v for k, v in a.tags}
        c = classify(t)
        if c is None: return
        try:
            g = swkt.loads(fac.create_multipolygon(a))
        except Exception:
            return
        if not g.intersects(BBOX): return
        g = g.intersection(BBOX)
        if g.is_empty: return
        self.out.append({'cls': c, 'tags': {k: t[k] for k in ('landuse', 'natural', 'leisure') if k in t}, 'wkt': g.wkt})

h = H()
h.apply_file('/home/claude/mapsrc/cherkasy_oblast-latest.osm.pbf', locations=True)
from collections import Counter
print(Counter(z['cls'] for z in h.out))
json.dump(h.out, open('/home/claude/walk/trees/zones_city.json', 'w'), ensure_ascii=False)
