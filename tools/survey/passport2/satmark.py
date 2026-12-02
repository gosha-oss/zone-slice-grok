# Спутниковые кадры с контурами крупных зданий: python3 satmark.py slug shots_dir
import json,sys,math,os
from PIL import Image,ImageDraw,ImageFont
slug,sd=sys.argv[1],sys.argv[2]
Q='/home/claude/walk/city/q/'+slug+'/'
w=json.load(open(slug+'_work.json'))
d={b['id']:b for b in json.load(open(Q+'district.json'))['buildings']}
for i,o in enumerate(w): o.setdefault('n',i+1)
json.dump(w,open(slug+'_work.json','w'),ensure_ascii=False,indent=0)
pts=[p for p in json.load(open(Q+'points.json')) if p['kind']=='A']
os.makedirs(slug+'_sat',exist_ok=True)
f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',26)
for p in pts:
    fn=f'{sd}/{p["id"]}.jpg'
    if not os.path.exists(fn): continue
    im=Image.open(fn).convert('RGB'); W,H=im.size
    mpp=156543.03392*math.cos(math.radians(p['lat']))/2**p.get("zoom",19)*(1487/W)
    def xy(lat,lon): return (W/2+(lon-p['lon'])*72400*(111200/111320)/mpp*1.0, H/2-(lat-p['lat'])*111200/mpp)
    def xy(lat,lon):
        x=(lon-p['lon'])*111320*math.cos(math.radians(p['lat']))/mpp
        y=(lat-p['lat'])*111320/mpp/1.0
        return (W/2+x,H/2-y)
    dr=ImageDraw.Draw(im)
    for o in w:
        b=d[o['id']]; c=xy(b['lat'],b['lon'])
        if not(-50<c[0]<W+50 and -50<c[1]<H+50): continue
        col={'T1':(255,60,60),'?':(255,230,0),'T2_дом':(0,255,255),'T2_пром':(255,140,0)}.get(o['tier'],(255,230,0))
        dr.line([xy(a,bb) for a,bb in b['pts']],fill=col,width=3)
        t=str(o['n']); dr.rectangle([c[0]-2,c[1]-2,c[0]+dr.textlength(t,font=f)+2,c[1]+28],fill=(0,0,0)); dr.text(c,t,fill=col,font=f)
    dr.text((330,8),p['id'],fill=(255,255,255),font=f)
    im.save(f'{slug}_sat/{p["id"]}.jpg',quality=80)
print(len(os.listdir(slug+'_sat')))
