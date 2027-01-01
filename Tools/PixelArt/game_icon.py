import os; os.environ['ICON_N']='64'
from kit import *
import sys
def icon():
    k=Icon(); mir=lambda p:[(64-x,y) for x,y in p]
    r=10; cx=np.clip(X,r,64-r); cy=np.clip(Y,r,64-r); tile=np.hypot(X-cx,Y-cy)<=r
    cx=np.clip(X,11,53); cy=np.clip(Y,11,53); inner=np.hypot(X-cx,Y-cy)<=6.5
    # red and white kerb frame
    along=np.where((Y<5)|(Y>59),X,Y); red=(along//8).astype(int)%2==0
    k.a[tile]=INK+(255,)
    ring=tile&(np.hypot(X-np.clip(X,r,64-r),Y-np.clip(Y,r,64-r))<=r-1)&~inner
    k.a[ring&red]=(226,54,50,255); k.a[ring&~red]=(245,246,250,255)
    k.a[inner]=INK+(255,)
    sky=np.hypot(X-np.clip(X,11,53),Y-np.clip(Y,11,53))<=5.5
    k.a[sky]=(20,80,143,255)
    k.a[sky&(Y<30)&(((X-32)//6+(Y-5)//6).astype(int)%2==0)]=(30,98,168,255)
    k.a[sky&(Y>=49)]=(50,58,80,255); k.a[sky&(Y>=49)&(Y<50)]=(110,126,156,255)
    # rear tyres, body, front tyres
    for s in(0,1):
        f=(lambda p:p) if s==0 else mir
        k.put(poly(f([(8,30),(17,30),(17,48),(8,48)])),np.clip(.5-(Y-30)*.022,.05,.6),DARK)
    k.bevel(poly([(17,36),(47,36),(50,50),(14,50)]),.42,ORANGE)
    k.put(rect(20,28,44,42),.25,DARK)                                            # seat
    k.bevel(poly([(21,31),(43,31),(46,42),(18,42)]),.5,STEEL)                    # shoulders
    h=ell(32,20.5,11.6,12); k.put(h,np.clip(.58-(X-32)*.022-(Y-20)*.022,.17,.82),ORANGE)
    k.put(rect(30,8,34,15)&h,.9,STEEL,False)
    k.put(poly([(22,18),(42,18),(43,24),(40,27),(24,27),(21,24)]),np.clip(.45-(X-22)*.014,.05,.6),DARK)
    k.put(poly([(24.5,19),(30,19),(27,24),(24,24)]),.85,DARK,False)
    k.put(poly([(26,28.3),(38,28.3),(36,31.6),(28,31.6)]),.7,STEEL,False)
    k.put(*tube([(32+9*math.cos(a),39+3.5*math.sin(a)) for a in np.linspace(math.pi,2*math.pi,50)],1.3),DARK)
    for x in(22,42): k.put(ell(x,39.5,2.9),.72,STEEL)                            # gloves
    k.bevel(poly([(10,47),(54,47),(56,55),(8,55)]),.55,STEEL)                    # bumper
    k.put(rect(10,50.3,54,52.3),.6,RED,False)
    for s in(0,1):
        f=(lambda p:p) if s==0 else mir
        k.put(poly(f([(6,41),(8,39),(14,39),(16,41),(16,56),(14,58),(8,58),(6,56)])),np.clip(.62-(Y-39)*.026,.06,.7),DARK)
        for y in(43,47,51,55):
            for x in((7,8,13,14) if s==0 else (49,50,55,56)): k.px([(x,y)],DARK[0])
    c=(32,48); R=np.hypot(X-c[0],Y-c[1])                                         # the gold coin on the nose
    k.put(R<=8.4,np.clip(.62-(X-32+Y-48)*.03,.1,.99),GOLD); k.put((R<=6.1),.45,GOLD,False); k.put(R<=5.2,np.clip(.72-(X-32+Y-48)*.03,.3,.95),GOLD,False)
    k.px([(x,y) for y,xs in((44,(31,32)),(45,(30,31,32,33)),(46,(29,30)),(47,(30,31,32)),(48,(31,32,33)),(49,(33,34)),(50,(30,31,32,33)),(51,(31,32))) for x in xs],GOLD[0])
    return k.img()
b=icon(); out=sys.argv[1]; b.resize((256,256),0).save(out+'/game_icon.png')
im=Image.new('RGB',(900,530),(120,124,130)); im.paste(b.resize((512,512),0),(8,8),b.resize((512,512),0))
y=10
for s in(128,64,48,32,16):
    q=b.resize((s,s),Image.BOX if s<64 else 0); im.paste(q,(560,y),q)
    if s<64: z=q.resize((s*3,s*3),0) if s>16 else q.resize((96,96),0); im.paste(z,(720,y if s==48 else y+ (60 if s==32 else 110)),z)
    y+=s+14
im.save(out+'/game_icon_sheet.png')
