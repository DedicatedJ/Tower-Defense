from PIL import Image, ImageDraw
U=60; W,H=1920,1080
HUD=[(460,6,360,40),(1004,6,270,44),(960,10,36,36),(6,630,284,84),(1004,630,270,84),(880,630,116,84)]
EMB=dict(ground=(92,74,66), road=(120,92,64), curb=(170,150,120))
MIR=dict(ground=(52,62,50), road=(84,86,80), curb=(130,134,120))
MEA=dict(ground=(140,138,62), road=(140,94,56), curb=(214,208,190))
FRO=dict(ground=(222,230,238), road=(150,156,166), curb=(110,116,128))
M={
 # Radiant map 3: drawn as wide as the generated plate drew it (54 of the 64 world px
 # towers keep off), so the level data stays as it is; the keep is mid-field
 'celestial_citadel':dict(MEA, width=1.68, gate=(880,437,1043,545),
   paths=[[(-1,2.5),(28.67,2.5),(28.67,14.5),(3.33,14.5),(3.33,6),(23.33,6),(23.33,11),(10,11),(10,8.5),(16.67,8.5)]],
   obst=[], keep=(16.67,8.5)),
 'cinder_flats':dict(EMB,
   paths=[[(-1,3),(6,3),(6,9),(12,9),(12,4),(18,4),(18,11),(24,11),(24,6),(31.4,6)],
          [(-1,14),(18,14),(18,11)]],
   obst=[(13.6,6,16.4,9)], keep=(31.4,6)),
 'ashen_causeway':dict(EMB,
   paths=[[(-1,8),(4,8),(4,3),(10,3),(10,13),(16,13),(16,3),(22,3),(22,13),(27,13),(27,8),(31.4,8)]],
   obst=[(5.5,10,8.5,14)], keep=(31.4,8)),
 'fenwatch_crossing':dict(MIR,
   paths=[[(7,-1),(7,6),(14,6),(14,12),(21,12),(21,5),(31.4,5)],
          [(-1,11),(10,11),(10,14),(14,14),(14,12)]],
   obst=[(16,7,19.5,10.5)], keep=(31.4,5)),
 'drowned_road':dict(MIR,
   paths=[[(-1,4),(5,4),(5,13),(11,13),(11,3),(17,3),(17,13),(23,13),(23,3),(28,3),(28,10),(31.4,10)]],
   obst=[(6.5,5.5,9.5,9.5)], keep=(31.4,10)),
 'rimeglass_ford':dict(FRO,
   paths=[[(4,-1),(4,5),(12,5),(12,12),(19,12),(19,4),(26,4),(26,9),(31.4,9)],
          [(-1,13),(8,13),(8,9),(12,9)]],
   obst=[(13.6,6.4,17.6,10.6)], keep=(31.4,9)),
 'whiteveil_pass':dict(FRO,
   paths=[[(8,-1),(8,4),(2,4),(2,13),(9,13),(9,7),(15,7),(15,13),(21,13),(21,3),(27,3),(27,12),(31.4,12)]],
   obst=[(3.5,5.5,7,11)], keep=(31.4,12)),
}
for name,m in M.items():
    im=Image.new('RGB',(W,H),m['ground']); d=ImageDraw.Draw(im)
    def seg(a,b,w,col):
        x0,x1=sorted((a[0]*U,b[0]*U)); y0,y1=sorted((a[1]*U,b[1]*U))
        d.rectangle([x0-w/2,y0-w/2,x1+w/2,y1+w/2],fill=col)
    for (x0,y0,x1,y1) in m['obst']: d.rectangle([x0*U,y0*U,x1*U,y1*U],fill=(20,20,24))
    rw=m.get('width',1.375)*U
    for p in m['paths']:
        for a,b in zip(p,p[1:]): seg(a,b,rw,m['curb'])
    for p in m['paths']:
        for a,b in zip(p,p[1:]): seg(a,b,rw-16,m['road'])
    ex,ey=m['keep']; d.rectangle(m.get('gate',[ex*U-10,ey*U-65,ex*U+70,ey*U+65]),fill=(128,128,128))
    im.save(name+'_guide.png')
    o=im.copy(); od=ImageDraw.Draw(o)
    for (x,y,w,h) in HUD:
        k=1.5; od.rectangle([x*k,y*k,(x+w)*k,(y+h)*k],outline=(255,0,0),width=4)
    o.resize((640,360)).save(name+'_hud.png')
out=Image.new('RGB',(1290,370*((len(M)+1)//2)),'white')
for i,n in enumerate(M): out.paste(Image.open(n+'_hud.png'),((i%2)*650,(i//2)*370))
out.save('guides.png')
