# Список крупных зданий района с кадрами: python3 worklist.py slug
import json,sys,math,collections
slug=sys.argv[1]
Q='/home/claude/walk/city/q/'+slug+'/'
d=json.load(open(Q+'district.json'))
MX,MY=72400,111200
log={}
for l in open(Q+'log.jsonl'):
    try: r=json.loads(l)
    except Exception: continue
    if r.get('status')=='ok': log[r['id']]=r
T1=('apartments','dormitory','school','kindergarten','university','college','hospital','church','chapel','cathedral','public','civic','government','retail','commercial','office','hotel','supermarket','train_station','sports_centre','sports_hall','residential','clinic','fire_station','kiosk','service')
T2P=('industrial','warehouse','garages','garage','hangar','shed','barn','greenhouse','farm_auxiliary','ruins','construction','roof','transformer_tower')
T2H=('house','detached','semidetached_house','terrace','bungalow','cabin','allotment_house')
def side(dx,dy):
    a=(math.degrees(math.atan2(dx,dy))+360)%360
    return ['С','СВ','В','ЮВ','Ю','ЮЗ','З','СЗ'][int((a+22.5)//45)%8]
out=[]
for b in d['buildings']:
    if b['area']<250: continue
    t=b['tags']; bt=t.get('building','yes')
    lv=t.get('building:levels')
    try: lvn=float(lv) if lv else 0
    except: lvn=0
    if bt in T1 or lvn>=3 or t.get('amenity') or t.get('shop') or t.get('office') or t.get('name'): tier='T1'
    elif bt in T2P: tier='T2_пром'
    elif bt in T2H: tier='T2_дом'
    else: tier='?'
    pts=b['pts']; lats=[p[0] for p in pts]; lons=[p[1] for p in pts]
    w=(max(lons)-min(lons))*MX; h=(max(lats)-min(lats))*MY
    shots=[];sat=[]
    for r in log.values():
        dx=(r['lon']-b['lon'])*MX; dy=(r['lat']-b['lat'])*MY; dist=math.hypot(dx,dy)
        if r['kind']=='A':
            if abs(dx)<150 and abs(dy)<80: sat.append((round(dist),r['id']))
            continue
        if r.get('heading') is None or dist>110: continue
        # use camera pos from note if snapped? keep requested
        brg=(math.degrees(math.atan2(-dx,-dy))+360)%360
        off=abs((brg-r['heading']+180)%360-180)
        # nearest footprint vertex distance
        nd=min(math.hypot((r['lon']-p[1])*MX,(r['lat']-p[0])*MY) for p in pts)
        if off<=55 and nd<=70: shots.append((round(nd),r['id'],side(dx,dy),round(off)))
    shots.sort(); sat.sort()
    out.append({'id':b['id'],'lat':round(b['lat'],6),'lon':round(b['lon'],6),'area':b['area'],'size':f'{round(max(w,h))}×{round(min(w,h))}','tier':tier,'tags':t,
                'shots':[[s[1],s[2],s[0],s[3]] for s in shots[:8]],'sat':[s[1] for s in sat[:2]]})
out.sort(key=lambda o:(-o['lat'],o['lon']))
for i,o in enumerate(out): o['n']=i+1
json.dump(out,open(slug+'_work.json','w'),ensure_ascii=False,indent=0)
c=collections.Counter(o['tier'] for o in out); print(len(out),dict(c))
need=set()
for o in out:
    if o['tier'] in('T1','?'):
        need.update(s[0] for s in o['shots'][:5]); need.update(o['sat'][:1])
    else: need.update(o['sat'][:1])
print('need shots',len(need)); json.dump(sorted(need),open(slug+'_need.json','w'))
print('no shots T1/?:',sum(1 for o in out if o['tier'] in('T1','?') and not o['shots']))
