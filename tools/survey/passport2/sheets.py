import sys,os,glob
from PIL import Image
src,dst,n=sys.argv[1],sys.argv[2],int(sys.argv[3]) if len(sys.argv)>3 else 4
fs=sorted(glob.glob(src+'/*.jpg')); os.makedirs(dst,exist_ok=True)
for i in range(0,len(fs),n):
    ims=[Image.open(f) for f in fs[i:i+n]]
    W,H=ims[0].size; S=Image.new('RGB',(W,H),(0,0,0))
    for k,im in enumerate(ims):
        S.paste(im.resize((W//2,H//2)),((k%2)*(W//2),(k//2)*(H//2)))
    S.save(f'{dst}/s{i//n+1:02d}.jpg',quality=82)
print(len(os.listdir(dst)))
