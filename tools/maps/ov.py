import sys
from PIL import Image, ImageDraw
U=60
src=sys.argv[1]; paths=eval(sys.argv[2]); w=float(sys.argv[3]); out=sys.argv[4]
im=Image.open(src).convert('RGB').resize((1920,1080)); d=ImageDraw.Draw(im)
hw=w/32/2*U
for p in paths:
    for a,b in zip(p,p[1:]):
        d.line([(a[0]*U,a[1]*U),(b[0]*U,b[1]*U)],fill=(255,0,0),width=2)
        if a[1]==b[1]:
            for s in (-1,1): d.line([(a[0]*U,a[1]*U+s*hw),(b[0]*U,b[1]*U+s*hw)],fill=(0,255,255),width=1)
        else:
            for s in (-1,1): d.line([(a[0]*U+s*hw,a[1]*U),(b[0]*U+s*hw,b[1]*U)],fill=(0,255,255),width=1)
if len(sys.argv)>5:
    x0,y0,x1,y1=eval(sys.argv[5]); im=im.crop((int(x0*U),int(y0*U),int(x1*U),int(y1*U)))
im.save(out)
