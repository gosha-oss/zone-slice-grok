"""Деревья, нарисованные в OSM: natural=tree (точки), natural=tree_row (ряды). Запуск: python3 osm_trees_extract.py -> osm_trees.json"""
import osmium, json
from shapely.geometry import LineString, box
BB = box(31.94, 49.35, 32.14, 49.51)
class H(osmium.SimpleHandler):
    def __init__(s): super().__init__(); s.pts = []; s.rows = []
    def node(s, n):
        t = n.tags
        if t.get('natural') == 'tree' and BB.contains(__import__('shapely.geometry', fromlist=['Point']).Point(n.location.lon, n.location.lat)):
            s.pts.append({'lat': n.location.lat, 'lon': n.location.lon, 'sp': t.get('species') or t.get('genus') or t.get('leaf_type') or '',
                          'h': t.get('height') or ''})
    def way(s, w):
        if w.tags.get('natural') == 'tree_row':
            try: c = [(n.lon, n.lat) for n in w.nodes]
            except Exception: return
            if len(c) >= 2 and LineString(c).intersects(BB): s.rows.append({'pts': c, 'sp': w.tags.get('species') or w.tags.get('genus') or w.tags.get('leaf_type') or ''})
h = H(); h.apply_file('/home/claude/mapsrc/cherkasy_oblast-latest.osm.pbf', locations=True)
json.dump({'trees': h.pts, 'rows': h.rows}, open('osm_trees.json', 'w'), ensure_ascii=False)
from collections import Counter
print('точек', len(h.pts), 'рядов', len(h.rows), Counter(p['sp'] for p in h.pts).most_common(6), Counter(r['sp'] for r in h.rows).most_common(4))
import math
print('длина рядов, м', round(sum(LineString(r['pts']).length*80000 for r in h.rows)))
