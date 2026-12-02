# Входы из OSM и сторона проезда: python3 entr.py slug -> slug_entr.json
import json,sys,math,collections
slug=sys.argv[1]; Q='/home/claude/walk/city/q/'+slug+'/'
d=json.load(open(Q+'district.json')); w=json.load(open(slug+'_work.json'))
B={b['id']:b for b in d['buildings']}
MX,MY=72400,111200
def side(dx,dy):
    a=(math.degrees(math.atan2(dx,dy))+360)%360
    return ['С','СВ','В','ЮВ','Ю','ЮЗ','З','СЗ'][int((a+22.5)//45)%8]
def segd(p,a,b):
    ax,ay=a;bx,by=b;px,py=p;vx,vy=bx-ax,by-ay;L=vx*vx+vy*vy
    t=0 if L==0 else max(0,min(1,((px-ax)*vx+(py-ay)*vy)/L))
    return math.hypot(px-ax-t*vx,py-ay-t*vy)
out={}
for o in w:
    b=B[o['id']]; c=(b['lon']*MX,b['lat']*MY)
    poly=[(p[1]*MX,p[0]*MY) for p in b['pts']]
    es=[]
    for e in d['entrances']:
        p=(e[2]*MX,e[1]*MY)
        if abs(p[0]-c[0])>200 or abs(p[1]-c[1])>200: continue
        dm=min(segd(p,poly[i],poly[i+1]) for i in range(len(poly)-1))
        if dm<1.5: es.append((side(p[0]-c[0],p[1]-c[1]),e[3]))
    # nearest service road side
    best=None
    for r in d['roads']:
        if r['hw']!='service': continue
        for q in r['pts']:
            p=(q[1]*MX,q[0]*MY)
            if abs(p[0]-c[0])>120 or abs(p[1]-c[1])>120: continue
            dm=min(segd(p,poly[i],poly[i+1]) for i in range(len(poly)-1))
            if best is None or dm<best[0]: best=(dm,side(p[0]-c[0],p[1]-c[1]))
    # long axis
    L=max(((poly[i+1][0]-poly[i][0])**2+(poly[i+1][1]-poly[i][1])**2,i) for i in range(len(poly)-1))
    i=L[1]; ax=math.degrees(math.atan2(poly[i+1][0]-poly[i][0],poly[i+1][1]-poly[i][1]))%180
    out[o['n']]={'entr':collections.Counter(s for s,_ in es).most_common(),'n':len(es),'svc':(round(best[0]),best[1]) if best else None,'axis':round(ax),'len':round(math.sqrt(L[0]))}
json.dump(out,open(slug+'_entr.json','w'),ensure_ascii=False)
k=sum(1 for v in out.values() if v['n']); print('зданий с входами OSM:',k,'из',len(out),'| всего входов в районе',len(d['entrances']))
