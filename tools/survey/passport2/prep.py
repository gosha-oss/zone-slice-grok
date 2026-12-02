# python3 prep.py slug [minarea] — выбор зданий, кадров, список тегов; кадры берутся локально
import json,os,subprocess,sys
s=sys.argv[1]; A=int(sys.argv[2]) if len(sys.argv)>2 else 700
w=json.load(open(s+'_work.json')); ns=[]
for o in w:
    if o['tier'] in('T1','?'):
        t=o['tags']
        if any(k in t for k in('addr:housenumber','amenity','name','shop','building:levels')) or t.get('building')!='yes' or o['area']>A: ns.append(o['n'])
r=subprocess.run(['python3','pick.py',s,','.join(map(str,ns)),'1'],capture_output=True,text=True).stdout
print(r.splitlines()[0][:200])
need=json.load(open(s+'_pneed.json')); loc=set(os.listdir('/home/claude/walk/city/q/'+s+'/shots'))
print(len(need),'кадров; нет локально:',len([x for x in need if x+'.jpg' not in loc]))
e=json.load(open(s+'_entr.json')); per=json.load(open(s+'_t1shots.json')); W={o['n']:o for o in w}
L=[]
for n in sorted(map(int,per)):
    o=W[n];t=o['tags']
    L.append(' '.join(str(x) for x in [n,(t.get('addr:street','').replace('вулиця','').strip()+' '+t.get('addr:housenumber','')).strip()[:22],t.get('building') if t.get('building')!='yes' else '',t.get('amenity',''),(t.get('name') or '')[:20],'эт'+str(t.get('building:levels','?')),o['size'],'вх',''.join(a for a,_ in e[str(n)]['entr']),'пр',e[str(n)]['svc'][1] if e[str(n)]['svc'] else '']))
open(s+'_tags.txt','w').write('\n'.join(L)); print(len(L),'зданий в',s+'_tags.txt')
