# Выбор уличных кадров: python3 pick.py slug n1,n2,... [k]  (k кадров на здание; жилым — со стороны проезда)
import json,sys
slug=sys.argv[1]; k=int(sys.argv[3]) if len(sys.argv)>3 else 1
w=json.load(open(slug+'_work.json')); e=json.load(open(slug+'_entr.json'))
sel=set(int(x) for x in sys.argv[2].split(',')) if sys.argv[2]!='auto' else None
R=['С','СВ','В','ЮВ','Ю','ЮЗ','З','СЗ']
def near(a,b): 
    d=abs(R.index(a)-R.index(b)); return min(d,8-d)
per={};need=[]
for o in w:
    if sel is not None and o['n'] not in sel: continue
    if sel is None and o['tier'] not in('T1',): continue
    svc=(e.get(str(o['n'])) or {}).get('svc')
    sh=sorted(o['shots'],key=lambda s:((near(s[1],svc[1]) if svc else 0)>1, s[3]>30, s[2]))
    ch=[];sides=set()
    for s in sh:
        if s[1] in sides: continue
        ch.append(s[0]);sides.add(s[1])
        if len(ch)==k: break
    per[o['n']]=ch
    for c in ch:
        if c not in need: need.append(c)
json.dump(per,open(slug+'_t1shots.json','w'))
need.sort(); json.dump(need,open(slug+'_pneed.json','w'))
print(len(per),'зданий',len(need),'кадров; без кадров:',[n for n,c in per.items() if not c])
base="E:\\\\AI_Workspace\\\\01_PROJECTS\\\\Active\\\\Games\\\\Game_01_UNTITLED\\\\01_refs\\\\survey\\\\"+slug+"\\\\shots\\\\"
for i in range(0,len(need),50): print('['+','.join('"'+base+x+'.jpg"' for x in need[i:i+50])+']')
