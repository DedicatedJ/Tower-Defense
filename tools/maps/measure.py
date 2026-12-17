import sys, statistics as st
from PIL import Image
U=60
name, biome, paths = sys.argv[1], sys.argv[2], eval(sys.argv[3])
im=Image.open(name+'_new.png').convert('RGB'); px=im.load(); W,H=im.size
def road(x,y):
    r,g,b=px[x,y]; br=(r+g+b)/3; mx=max(r,g,b); mn=min(r,g,b)
    if biome=='ember': return g>=80 and r>=130 and r-b>50  # sandstone curb
    if biome=='mire': return br>88 and (mx-mn)<45
    if biome=='frost': return br<200 and (mx-mn)<40 and br>95
def profile(fixed, lo, hi, horiz):
    # contiguous road run along the cross axis, near the middle
    vals=[]
    for t in range(int(lo),int(hi)):
        x,y=(fixed,t) if horiz else (t,fixed)
        if 0<=x<W and 0<=y<H: vals.append((t,road(x,y)))
    if biome=='ember':
        on=[t for t,v in vals if v]
        return [on[0],on[-1]] if len(on)>=6 else None
    best=None; cur=None
    for t,v in vals:
        if v: cur=[t,t] if cur is None else [cur[0],t]
        else:
            if cur and (best is None or cur[1]-cur[0]>best[1]-best[0]): best=cur
            cur=None
    if cur and (best is None or cur[1]-cur[0]>best[1]-best[0]): best=cur
    return best
for p in paths:
    for a,b in zip(p,p[1:]):
        if a[1]==b[1]:  # horizontal at y
            xs=sorted((max(0,a[0]),min(31.4,b[0]))); span=xs[1]-xs[0]
            cs=[];ws=[]
            for k in range(1,10):
                x=int((xs[0]+span*(0.2+0.6*k/10))*U)
                r=profile(x,(a[1]-1.6)*U,(a[1]+1.6)*U,True)
                if r and r[1]-r[0]>40: cs.append((r[0]+r[1])/2/U); ws.append((r[1]-r[0])/U)
            print('H y=%5.2f x %5.1f..%5.1f -> y %.2f width %.2f (n=%d)'%(a[1],xs[0],xs[1],st.median(cs) if cs else -1,st.median(ws) if ws else -1,len(cs)))
        else:
            ys=sorted((max(0,a[1]),min(18,b[1]))); span=ys[1]-ys[0]
            cs=[];ws=[]
            for k in range(1,10):
                y=int((ys[0]+span*(0.2+0.6*k/10))*U)
                r=profile(y,(a[0]-1.6)*U,(a[0]+1.6)*U,False)
                if r and r[1]-r[0]>40: cs.append((r[0]+r[1])/2/U); ws.append((r[1]-r[0])/U)
            print('V x=%5.2f y %5.1f..%5.1f -> x %.2f width %.2f (n=%d)'%(a[0],ys[0],ys[1],st.median(cs) if cs else -1,st.median(ws) if ws else -1,len(cs)))
