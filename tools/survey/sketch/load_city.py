import sys, math, numpy as np, pickle
sys.argv=["build_city.py","/home/claude/mapsrc","/tmp/probe_out2"]
src=open("/home/claude/zone-slice-grok/tools/build_city.py",encoding="utf-8").read()
cut=src.index("# ---------- детали дорог")
g={"__name__":"probe"}
exec(compile(src[:cut],"build_city_head","exec"),g)
b=g["buildings"]
print(len(b))
import collections
st=collections.Counter(x["tags"].get("addr:street","") for x in b)
print([k for k in st if "омот" in k or "анченк" in k or "Онопр" in k or "Лісен" in k or "Лисен" in k])
sel=[x for x in b if "омот" in x["tags"].get("addr:street","")]
print(len(sel))
for x in sorted(sel,key=lambda x:x["tags"].get("addr:housenumber","")):
    print(x["tags"].get("addr:street"),x["tags"].get("addr:housenumber"),x["kind"],round(x["h"],1),round(x["cx"]),round(x["cz"]),len(x["ent"]))
# сохранить нужное
pickle.dump({"buildings":[{k:v for k,v in x.items()} for x in b],"X0":g["X0"],"Z0":g["Z0"],"CELL":g["CELL"],"GW":g["GW"],"GH":g["GH"],"LAT0":g["LAT0"],"LON0":g["LON0"],"MLAT":g["MLAT"],"MLON":g["MLON"]},open("/tmp/sk_buildings.pkl","wb"))
np.save("/tmp/sk_Hf.npy",g["Hf"])
roads=[{"cls":r["cls"],"w":r["w"],"pts":r["pts"],"y":list(map(float,r["y"])),"bridge":r["bridge"],"name":r["name"]} for r in g["roads"]]
pickle.dump(roads,open("/tmp/sk_roads.pkl","wb"))
bar=[]
for t,ids in g["raw_barriers"]:
    bar.append({"t":t.get("barrier"),"pts":[g["nodes"][n] for n in ids if n in g["nodes"]]})
pickle.dump(bar,open("/tmp/sk_barriers.pkl","wb"))
print("заборов",len(bar))
