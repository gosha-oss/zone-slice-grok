#!/usr/bin/env python3
"""
compare_pics.py — картинки «было → стало» для рельефа и мостов.
Запуск:  DBG=1 python3 tools/build_city.py SRC НОВЫЙ  (кладёт в НОВЫЙ файлы _dbg.npz и _bridges.json),
         python3 compare_pics.py СТАРЫЙ НОВЫЙ ПАПКА_КАРТИНОК
"""
import sys, os
OLD, NEW, PICS = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(PICS, exist_ok=True)
import gzip, struct, json, numpy as np, matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.colors import LightSource
from scipy import ndimage
def load(path):
    b=gzip.open(path).read()
    assert b[:4]==b"CTER"; gw,gh=struct.unpack("<II",b[4:12])
    h=np.frombuffer(b[12:12+gw*gh*2],dtype="<i2").reshape(gh,gw).astype(np.float32)/100
    c=np.frombuffer(b[12+gw*gh*2:],dtype=np.uint8).reshape(gh,gw)
    return h,c
Ho,Co=load(os.path.join(OLD,"terrain.bin")); Hn,Cn=load(os.path.join(NEW,"terrain.bin"))
d=np.load(os.path.join(NEW,"_dbg.npz")); corr=d["corr"]; chan=d["chan"]
CELL=8.0
diff=Hn-Ho
print("рельеф: средняя разница %.2f, макс вниз %.2f, макс вверх %.2f"%(diff.mean(),diff.min(),diff.max()))
def shade(H,ve=4.0):
    ls=LightSource(azdeg=315,altdeg=40)
    return ls.hillshade(H,vert_exag=ve,dx=CELL,dy=CELL)
def window(score,size):
    s=ndimage.uniform_filter(score.astype(np.float32),size)
    j,i=np.unravel_index(np.argmax(s),s.shape)
    return max(0,j-size//2),max(0,i-size//2)
S=170
# A: деревья — окно с лесом и его краем
forest=(Cn==2)
sc=ndimage.uniform_filter((corr>2.0).astype(np.float32),S)*ndimage.uniform_filter((corr<0.8).astype(np.float32),S)   # и высокая поправка, и открытое место рядом
j,i=np.unravel_index(np.argmax(sc),sc.shape); j=max(0,j-S//2); i=max(0,i-S//2)
print("окно A",j,i)
sl=(slice(j,j+S),slice(i,i+S))
fig=plt.figure(figsize=(15,8.6),dpi=110)
gs=fig.add_gridspec(2,3,height_ratios=[1.35,1])
lo=min(Ho[sl].min(),Hn[sl].min()); hi=max(Ho[sl].max(),Hn[sl].max())
ls=LightSource(azdeg=315,altdeg=40)
for k,(H,t) in enumerate(((Ho,"было"),(Hn,"стало"))):
    ax=fig.add_subplot(gs[0,k])
    rgb=ls.shade(H[sl],cmap=plt.cm.terrain,vert_exag=3,dx=CELL,dy=CELL,blend_mode="overlay",vmin=lo,vmax=hi)
    ax.imshow(rgb); ax.set_title(t+" (цвет — высота, тень — склоны)",fontsize=12); ax.axis("off")
    ax.plot([8,8+500/CELL],[S-8,S-8],color="w",lw=3); ax.text(8,S-12,"500 м",color="w",fontsize=11)
ax=fig.add_subplot(gs[0,2]); im=ax.imshow(np.minimum(diff[sl],0),cmap="Reds_r",vmin=-5,vmax=0); ax.set_title("насколько стало ниже, м",fontsize=12); ax.axis("off")
fig.colorbar(im,ax=ax,fraction=0.046,pad=0.02)
# профиль по строке с самым большим перепадом поправки
c=corr[sl]; row=int(np.argmax(np.abs(np.diff(ndimage.uniform_filter1d(c,5,axis=1),axis=1)).max(axis=1)))
ax.axhline(row,color="k",lw=1.2); fig.axes[0].axhline(row,color="k",lw=1.2); fig.axes[1].axhline(row,color="k",lw=1.2)
x=np.arange(S)*CELL
axp=fig.add_subplot(gs[1,:])
axp.plot(x,Ho[sl][row],color="#d33",lw=2.2,label="было")
axp.plot(x,Hn[sl][row],color="#1a7f37",lw=2.6,label="стало")
axp.set_title("разрез по чёрной линии: лес завышал землю; рельеф остался прежним, но лес перестал быть «холмом»",fontsize=12)
axp.set_xlabel("метры вдоль линии"); axp.set_ylabel("высота от уровня Днепра, м"); axp.legend(); axp.grid(alpha=.3)
fig.suptitle("1. Поправка на деревья и дома — участок с лесом",fontsize=14)
fig.tight_layout(); fig.savefig(PICS+"/A_derevya.jpg",facecolor="white"); plt.close(fig)
def triple(j,i,fn,title,note,extra=None):
    sl=(slice(j,j+S),slice(i,i+S))
    fig,ax=plt.subplots(1,3,figsize=(15,5.4),dpi=110)
    for a,H,t in ((ax[0],Ho,"было"),(ax[1],Hn,"стало")):
        a.imshow(shade(H)[sl],cmap="gray",vmin=0.2,vmax=0.95); a.set_title(t,fontsize=15); a.axis("off")
    df=diff[sl]
    im=ax[2].imshow(df,cmap="RdBu",vmin=-3,vmax=3); ax[2].set_title("разница высот, м (красное — стало ниже)",fontsize=12); ax[2].axis("off")
    fig.colorbar(im,ax=ax[2],fraction=0.046,pad=0.02)
    for a in ax[:2]:
        a.plot([8,8+500/CELL],[S-8,S-8],color="w",lw=3); a.text(8,S-12,"500 м",color="w",fontsize=11)
    fig.suptitle(title+"\n"+note,fontsize=13)
    fig.tight_layout(); fig.savefig(fn,facecolor="white"); plt.close(fig)
# B: русла — окно с наибольшей длиной русел
j2,i2=window((chan>0.3).astype(np.float32),S)
print("окно B",j2,i2)
triple(j2,i2,PICS+"/B_rusla.jpg","2. Русла ручьёв, канав и оврагов (понижение 0.5–2 м)","Тени: свет с северо-запада, рельеф растянут ×4 для наглядности")
# C: мосты
br=json.load(open(os.path.join(NEW,"_bridges.json")))
pf=[b for b in br if "prof" in b]
print("мостов с профилем",len(pf),[ (b['ref'],b['name'][:12],b['L']) for b in pf])
def pick(ref,name):
    for b in pf:
        if b["ref"]==ref and b["name"].startswith(name): return b
cher=pick("primary","Черкаський"); ovp=pick("primary","проспект Хім")
fig,ax=plt.subplots(2,1,figsize=(13,8.4),dpi=110)
for a,b,t in ((ax[0],cher,"Черкаський міст (автодорога), 1143 м"),(ax[1],ovp,"Путепровід проспект Хіміків, 482 м")):
    p=b["prof"]; s=np.array(p["s"]); g=np.array(p["g"]); lin=np.array(p["lin"])+0.0; D=np.array(p["D"]); w=np.array(p["wat"])
    a.fill_between(s,g.min()-3,g,color="#b59d7a",label="земля (данные высот)")
    if w.any():
        a.fill_between(s,np.where(w>0,g,np.nan),np.where(w>0,g,np.nan)*0+g.min()-3,color="#5aa0d6",alpha=0.0)
        a.axhline(77.0,color="#2b7bba",lw=1.2,ls=":"); a.text(s[5],77.3,"вода 77 м",color="#2b7bba",fontsize=10)
    a.plot(s,lin,color="#d33",lw=2,label="было: прямая между концами")
    a.plot(s,D,color="#1a7f37",lw=2.6,label="стало")
    for (sd,hr,cl) in p["cr"]:
        a.plot([sd,sd],[hr,hr+5.0],color="k",lw=1)
        a.plot([sd],[hr],"ks",ms=4)
    a.set_title(t,fontsize=13); a.set_xlabel("расстояние вдоль моста, м"); a.set_ylabel("высота над морем, м"); a.legend(loc="upper right",fontsize=10)
    lo=min(g.min(),(77 if w.any() else g.min()))-2; a.set_ylim(lo,max(D.max(),lin.max())+4)
ax[1].text(0.01,0.04,"■ с чёрной палочкой — рельсы или дороги под путепроводом; палочка = 5 м просвета",transform=ax[1].transAxes,fontsize=10)
fig.tight_layout(); fig.savefig(PICS+"/C_mosty.jpg",facecolor="white"); plt.close(fig)
