import json,sys,os
from PIL import Image,ImageDraw,ImageFont
slug,sd=sys.argv[1],sys.argv[2]
per=json.load(open(slug+'_t1shots.json'))
w={o['n']:o for o in json.load(open(slug+'_work.json'))}
order=[];lab={}
for n,ch in sorted(per.items(),key=lambda kv:-int(kv[0])):
    o=w[int(n)]; sd_={s[0]:s for s in o['shots']}
    for c in ch:
        if c not in lab: order.append(c); lab[c]=[]
        lab[c].append(f"{n}:{sd_[c][1]}{sd_[c][2]}м")
f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',40)
os.makedirs(slug+'_ps',exist_ok=True); idx=[]
N=6
for i in range(0,len(order),N):
    S=Image.new('RGB',(1560,568))
    for k,c in enumerate(order[i:i+N]):
        im=Image.open(f'{sd}/{c}.jpg').convert('RGB').resize((1488,812))
        d=ImageDraw.Draw(im); t=c+'  '+' '.join(lab[c])
        d.rectangle([450,0,450+d.textlength(t,font=f)+16,50],fill=(0,0,0)); d.text((458,3),t,fill=(255,255,0),font=f)
        S.paste(im.resize((520,284)),((k%3)*520,(k//3)*284))
    S.save(f'{slug}_ps/p{i//N+1:02d}.jpg',quality=85); idx.append(order[i:i+N])
print(len(idx))
