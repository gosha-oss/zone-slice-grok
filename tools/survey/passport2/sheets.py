import sys,os,glob
from PIL import Image
src,dst=sys.argv[1],sys.argv[2]
fs=sorted(glob.glob(src+'/*.jpg')); os.makedirs(dst,exist_ok=True)
for f in glob.glob(dst+'/*.jpg'): os.remove(f)
N=6
for i in range(0,len(fs),N):
    S=Image.new('RGB',(1560,568))
    for k,f in enumerate(fs[i:i+N]):
        S.paste(Image.open(f).convert('RGB').resize((520,284)),((k%3)*520,(k//3)*284))
    S.save(f'{dst}/s{i//N+1:02d}.jpg',quality=85)
print(len(os.listdir(dst)))
