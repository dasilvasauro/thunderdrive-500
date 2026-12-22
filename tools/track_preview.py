"""Track layout prototyping: turtle commands -> preview PNG + closure error.
Same algorithm as scripts/track/track_data.gd (build_centerline)."""
import math, sys
from PIL import Image, ImageDraw

TRACKS = {
 "oval": [("S",260,0),("T",-22,650,0),("S",260,0),("T",-158,230,0),("S",560,0),("T",-180,240,0)],
 "canyon": [
   ("S",420,0),("T",-95,90,2),("S",160,6),("T",60,140,10),("S",180,16),("T",-120,70,20),
   ("S",260,26),("T",80,160,30),("T",-40,260,30),("S",300,24),("T",150,85,18),("S",140,14),
   ("T",-70,120,10),("S",220,6),("T",95,110,4),("S",250,2),("T",-40,200,0),("T",-140,95,0),("S",120,0),
 ],
 "city": [
   ("S",400,0),("T",90,40,0),("S",260,0),("T",-90,45,0),("S",180,0),("T",90,35,0),("S",300,0),
   ("T",180,32,0),("S",160,0),("T",-60,80,0),("S",200,0),("T",150,50,0),("S",240,0),("T",-90,40,0),("S",150,0),("T",90,40,0),("S",100,0),
 ],
 "super": [("S",700,0),("T",-90,360,0),("S",120,0),("T",-90,330,0),("S",500,0),("T",-90,330,0),("S",120,0),("T",-90,360,0)],
}

def build(cmds, step=2.0):
    x=z=0.0; h=0.0  # heading angle: 0 = -Z ; positive = right turn (clockwise from above)
    pts=[]
    for c in cmds:
        if c[0]=="S":
            n=max(1,int(c[1]/step))
            for i in range(n):
                x+=math.sin(h)*c[1]/n; z-=math.cos(h)*c[1]/n; pts.append((x,z))
        else:
            ang=math.radians(c[1]); r=c[2]; L=abs(ang)*r; n=max(1,int(L/step))
            for i in range(n):
                h+=ang/n; x+=math.sin(h)*L/n; z-=math.cos(h)*L/n; pts.append((x,z))
    return pts, math.degrees(h)

for name,cmds in TRACKS.items():
    if len(sys.argv)>1 and name not in sys.argv[1:]: continue
    pts,hd=build(cmds)
    L=len(pts)*2
    err=math.hypot(pts[-1][0],pts[-1][1])
    xs=[p[0] for p in pts]; zs=[p[1] for p in pts]
    mnx,mxx,mnz,mxz=min(xs),max(xs),min(zs),max(zs)
    sc=760/max(mxx-mnx,mxz-mnz)
    im=Image.new("RGB",(800,800),(20,20,30)); d=ImageDraw.Draw(im)
    P=[((p[0]-mnx)*sc+20,(p[1]-mnz)*sc+20) for p in pts]
    d.line(P,fill=(255,255,0),width=3)
    d.ellipse([P[0][0]-6,P[0][1]-6,P[0][0]+6,P[0][1]+6],fill=(255,0,0))
    d.text((10,10),f"{name} L={L:.0f} heading={hd:.1f} closure={err:.1f}",fill=(255,255,255))
    im.save(f"/tmp/track_{name}.png")
    print(name, "len", L, "heading", round(hd,1), "closure", round(err,1), "end", round(pts[-1][0],1), round(pts[-1][1],1))
