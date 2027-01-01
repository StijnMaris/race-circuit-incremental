from solid import *
def chain():
    m=Model(yaw=-26,pitch=20,roll=38); xs=[-1.5,-.5,.5,1.5]
    def plate(P,a,b,z):
        x=P[...,0]-(a+b)/2; w=(b-a)/2; d=mn(hyp(np.abs(x)-w,P[...,1])-.36,mx(np.abs(x)-w,np.abs(P[...,1])-.22)); return slab(d,np.abs(P[...,2])-z,.06,.025)
    for i in range(3): m.add(lambda P,i=i: plate(P,xs[i],xs[i+1],.34 if i%2==0 else .2))
    for x in xs: m.add(lambda P,x=x: cyl(at(P,(x,0,0)),.23,.2,.03),'gold'); m.add(lambda P,x=x: cyl(at(P,(x,0,0)),.17,.47,.03),'orange')
    return m
def gear_pair():
    m=Model(yaw=26,pitch=16); m.add(lambda P: cog(at(P,(.42,-.34,0)),.95,16,.17,6,.15,.1)); m.add(lambda P: cog(turn(at(P,(-.78,.68,.0)),'z',8),.62,10,.17,0,.2,.1))
    for c,r in(((.42,-.34),.3),((-.78,.68),.28)): m.add(lambda P,c=c,r=r: ring(at(P,(*c,.06)),r*.6,r,.19,.03)); m.add(lambda P,c=c,r=r: cyl(at(P,(*c,.03)),r*.62,.19,.03),'orange')
    return m
def paddles():
    m=Model(yaw=-18,pitch=12)
    for s in(-1,1):
        m.add(lambda P,s=s: ext(at(P*np.array([s,1,1.]),(0,0,.1)),[(.3,.35),(.75,.95),(1.15,.85),(1.2,-.1),(.85,-.7),(.35,-.35)],.08,.05),'dark',.12); m.add(lambda P,s=s: ext(at(P*np.array([s,1,1.]),(0,0,.17)),[(.75,.75),(1.05,.7),(1.07,.4),(.7,.45)],.04,.02),'orange')
        m.add(lambda P,s=s: box(at(P,(s*.85,0,.2)),(.17,.045,.03),.01),'steel',.2); m.add(lambda P,s=s: pipe(P*np.array([s,1,1.]),[(.9,.75,-.3),(1.15,.45,-.3),(1.15,-.45,-.3),(.9,-.8,-.3)],.16),'dark')
    m.add(lambda P: box(at(P,(1,0,.2)),(.045,.17,.03),.01),'steel',.2); m.add(lambda P: box(at(P,(0,0,0)),(.45,.62,.2),.1)); m.add(lambda P: cyl(at(P,(0,.15,.2)),.22,.13,.05),'orange')
    for x in(-.2,.2): m.add(lambda P,x=x: cyl(at(P,(x,-.35,.2)),.09,.05,.02),'gold')
    for s in(-1,1):
        for x,y in((.45,-.1),(1.0,-.35)): m.add(lambda P,s=s,x=x,y=y: cyl(at(P,(s*x,y,.2)),.055,.04,.01),'orange' if x<.5 else 'steel')
        for y in(-.45,-.2,.05,.3): m.add(lambda P,s=s,y=y: torus(Y_(at(P,(s*1.15,y,-.3))),.16,.02),'dark',-.2)
    for i in range(5): m.add(lambda P,i=i: cyl(at(P,(-.28+i*.14,.5,.2)),.04,.03,.01),('steel','gold','gold','orange','orange')[i],.1)
    return m
def gear_cluster():
    m=Model(yaw=-40,pitch=20); m.add(lambda P: cyl(X_(P),.14,1.6,.03))
    for x,r,n,c in((-1.05,.45,11,'steel'),(-.45,.66,15,'steel'),(.2,.86,19,'steel'),(.88,1.06,24,'steel')): m.add(lambda P,x=x,r=r,n=n: cog(X_(at(P,(x,0,0))),r,n,.17,0,.13,.05),c); m.add(lambda P,x=x,r=r: cyl(X_(at(P,(x+.24,0,0))),.24,.1,.03),'orange' if x==.2 else 'steel')
    return m
def gearbox():
    m=Model(yaw=-34,pitch=22); m.add(lambda P: box(at(P,(0,0,-.1)),(.85,.62,.5),.12))
    for i in range(4): m.add(lambda P,x=-.56+i*.37: box(at(P,(x,0,-.1)),(.05,.68,.56),.03))
    m.add(lambda P: box(at(P,(0,-.72,-.1)),(1.0,.08,.62),.03)); m.add(lambda P: cyl(Y_(at(P,(.45,.72,-.1))),.17,.14,.04),'gold')
    m.add(lambda P: cog(at(P,(-.3,.1,.62)),.62,12,.1,0,.2,.1),'orange'); m.add(lambda P: cog(turn(at(P,(.55,-.32,.62)),'z',12),.42,9,.1,0,.22,.1)); m.add(lambda P: cyl(at(P,(-.3,.1,.7)),.2,.1,.03)); m.add(lambda P: cyl(at(P,(.55,-.32,.7)),.13,.1,.03),'dark'); return m
def bell(m,x,r0,r1,h,face):
    m.add(lambda P: cut(cone(X_(at(P,(x,0,0))),r0,r1,h,.05),cone(X_(at(P,(x+(-.12 if face<0 else .12),0,0))),r0-.14,r1-.14,h,.02))); m.add(lambda P: cyl(at(polar(X_(at(P,(x+face*h,0,0))),10),(max(r0,r1)+.0,0,0)),.075,.07,.02))
def transaxle():
    m=Model(yaw=-28,pitch=18); m.add(lambda P: cut(cyl(P,.82,.42,.08),cyl(at(P,(0,0,.4)),.68,.36,.02))); m.add(lambda P: cog(at(P,(0,0,.28)),.62,14,.1,0,.18,.2),'orange'); m.add(lambda P: cyl(at(P,(0,0,.38)),.24,.1,.03)); m.add(lambda P: cyl(at(polar(P,8,.2),(.75,0,.42)),.05,.03,.01),'dark')
    m.add(lambda P: box(at(P,(0,.35,-.75)),(.45,.4,.4),.1)); m.add(lambda P: cyl(at(polar(P,5),(.38,0,.38)),.05,.02,.01),'dark')
    for s in(-1,1):
        m.add(lambda P,s=s: cone(X_(at(P,(s*.85,0,0)))*np.array([1,1,s*1.]),.36,.22,.2,.04)); m.add(lambda P,s=s: rod(P,(s*.9,0,0),(s*1.7,0,0),.1)); m.add(lambda P,s=s: cyl(X_(at(P,(s*1.7,0,0))),.44,.07,.03)); m.add(lambda P,s=s: cyl(at(polar(X_(at(P,(s*1.7,0,0))),5),(.3,0,0)),.06,.11,.01),'gold')
    return m
def sequential():
    m=Model(yaw=-28,pitch=20); m.add(lambda P: box(at(P,(.2,-1.05,0)),(.75,.13,.55),.06)); m.add(lambda P: cone(Y_(at(P,(.2,-.68,0)))*np.array([1,1,-1.]),.42,.16,.28,.05),'dark',.1)
    m.add(lambda P: rod(P,(.2,-.9,0),(.3,.3,0),.11)); m.add(lambda P: box(turn(at(P,(.33,.72,0)),'z',-4),(.24,.48,.22),.13),'orange'); m.add(lambda P: cyl(Y_(at(P,(.36,1.22,0))),.12,.06,.03))
    T=[(0,.3),(-.3,-.05),(-.12,-.05),(-.12,-.34),(.12,-.34),(.12,-.05),(.3,-.05)]; m.add(lambda P: ext(at(P,(-.72,.75,.1)),sc(T,1.15),.1,.03),'gold'); m.add(lambda P: ext(at(P,(-.72,-.2,.1))*np.array([1,-1,1.]),sc(T,1.15),.1,.03))
    for y in(.48,.72,.96): m.add(lambda P,y=y: box(turn(at(P,(.33,y,.0)),'z',-4),(.265,.04,.245),.02),'dark',.1)
    for x in(-.42,.82):
        for z in(-.4,.4): m.add(lambda P,x=x,z=z: cyl(Y_(at(P,(x,-.91,z))),.07,.04,.02),'dark')
    for i in range(3): m.add(lambda P,i=i: torus(Y_(at(P,(.2,-.86+i*.15,0))),.4-i*.07,.035),'dark',.2)
    m.add(lambda P: box(at(P,(.2,-1.03,.56)),(.35,.045,.02),.005),'orange')
    return m
def gear_knob():
    m=Model(yaw=-28,pitch=22); m.add(lambda P: box(at(P,(0,-1.15,0)),(.95,.09,.65),.05)); m.add(lambda P: cone(Y_(at(P,(0,-.75,0)))*np.array([1,1,-1.]),.56,.17,.33,.05),'dark',.1)
    for i in range(3): m.add(lambda P,i=i: torus(Y_(at(P,(0,-.95+i*.2,0))),.47-i*.11,.055),'dark',.15)
    m.add(lambda P: rod(P,(0,-.6,0),(0,.5,0),.1)); m.add(lambda P: cyl(Y_(at(P,(0,.28,0))),.2,.07,.03),'orange'); m.add(lambda P: ball(P,(0,.78,0),.52),'copper'); m.add(lambda P: cyl(turn(at(P,(0,.78,0)),'x',-50),.2,.54,.02),'steel',.1)
    for x in(-.8,.8):
        for z in(-.5,.5): m.add(lambda P,x=x,z=z: cyl(Y_(at(P,(x,-1.05,z))),.075,.04,.02),'dark')
    m.add(lambda P: box(at(P,(0,-1.14,.66)),(.5,.04,.02),.005),'orange')
    for y in(.55,.68): m.add(lambda P,y=y: torus(Y_(at(P,(0,y,0))),math.sqrt(.52**2-(y-.78)**2),.015),'copper',-.2)
    K=lambda P: turn(at(P,(0,.78,0)),'x',-50)
    for x in(-.08,0,.08): m.add(lambda P,x=x: box(at(K(P),(x,0,.545)),(.012,.1,.015),.004),'dark')
    m.add(lambda P: box(at(K(P),(0,0,.545)),(.08,.012,.015),.004),'dark')
    return m
def manual_box():
    m=Model(yaw=30,pitch=20); bell(m,-1.0,.85,.5,.32,-1); m.add(lambda P: cyl(X_(at(P,(-.95,0,0))),.25,.15,.04),'dark'); m.add(lambda P: box(at(P,(-.1,-.02,0)),(.65,.48,.45),.1))
    for x in(-.5,-.2,.1,.4): m.add(lambda P,x=x: box(at(P,(x,-.02,0)),(.045,.53,.5),.03))
    m.add(lambda P: cone(X_(at(P,(.95,-.08,0))),.38,.22,.45,.05)); m.add(lambda P: rod(P,(1.3,-.08,0),(1.65,-.08,0),.12)); m.add(lambda P: box(at(P,(.1,.52,0)),(.3,.09,.25),.04),'dark',.1); m.add(lambda P: rod(P,(.1,.5,0),(.3,1.15,0),.075)); m.add(lambda P: ball(P,(.33,1.28,0),.22),'orange'); return m
def camshaft():
    m=Model(yaw=-28,pitch=12,roll=32); m.add(lambda P: cyl(X_(P),.14,1.85,.03))
    for x,a in((-1.35,1),(-.75,-1),(-.15,1),(.45,-1)):
        def lobe(P,x=x,a=a): y=np.clip(P[...,1]*a,0,.62); return slab(hyp(P[...,2],P[...,1]*a-y)-(.34-y*.3),P[...,0]-x,.14,.04)*.85
        m.add(lobe)
    for x in(-1.05,-.45,.15,.78): m.add(lambda P,x=x: cyl(X_(at(P,(x,0,0))),.2,.07,.02),'gold')
    m.add(lambda P: cog(X_(at(P,(1.3,0,0))),.82,16,.1,0,.16,.1),'orange'); m.add(lambda P: cyl(X_(at(P,(1.45,0,0))),.3,.1,.03)); return m
def engine_map():
    m=Model(yaw=-26,pitch=28)
    for i in range(6):
        c=-.7+i*.28
        for s in(-1,1): m.add(lambda P,c=c,s=s: box(at(P,(c,s*1.1,-.04)),(.075,.17,.05),.02),'gold'); m.add(lambda P,c=c,s=s: box(at(P,(s*1.1,c,-.04)),(.17,.075,.05),.02),'gold')
    m.add(lambda P: box(P,(1,1,.16),.05),'dark',.16); m.add(lambda P: ring(at(P,(-.8,.8,.16)),.03,.08,.02,.005),'steel'); 
    for i,(h,c) in enumerate(((.22,'steel'),(.38,'steel'),(.55,'gold'),(.72,'orange'))): m.add(lambda P,i=i,h=h: box(at(P,(-.54+i*.36,-.62+h,.2)),(.12,h,.09),.02),c)
    m.add(lambda P: cut(box(at(P,(0,0,.16)),(.9,.9,.015),.005),box(at(P,(0,0,.16)),(.84,.84,.1),.005)),'dark',.3)
    for i,y in enumerate((.72,.58)): m.add(lambda P,i=i,y=y: box(at(P,(-.1-.1*i,y,.165)),(.4-.1*i,.025,.01),.004),'steel',-.1)
    m.add(lambda P: cyl(at(P,(.68,.66,.17)),.07,.02,.01),'orange')
    return m
def dyno():
    m=Model(yaw=-24,pitch=14); m.add(lambda P: cut(box(at(P,(0,.25,0)),(1.3,.88,.13),.06),box(at(P,(0,.25,.15)),(1.15,.73,.07),.01))); m.add(lambda P: box(at(P,(0,.25,.04)),(1.17,.75,.03),.01),'dark')
    for x in(-.58,0,.58): m.add(lambda P,x=x: box(at(P,(x,.25,.075)),(.012,.73,.006),.002),'dark',.2)
    for y in(0,.5): m.add(lambda P,y=y: box(at(P,(0,y,.075)),(1.15,.012,.006),.002),'dark',.2)
    for p,c in(([(-1,-.3),(-.6,-.15),(-.2,.25),(.2,.6),(.6,.78),(1,.7)],'orange'),([(-1,.1),(-.6,.38),(-.2,.45),(.2,.35),(.6,.1),(1,-.25)],'steel')): m.add(lambda P,p=p: pipe(P,[(a,b,.1) for a,b in p],.05),c,.1)
    m.add(lambda P: box(at(P,(0,-.78,-.05)),(.16,.25,.08),.03)); m.add(lambda P: box(at(P,(0,-1.02,.05)),(.6,.06,.35),.04))
    for x in(-1.24,1.24):
        for y in(-.55,1.05): m.add(lambda P,x=x,y=y: cyl(at(P,(x,y,.13)),.035,.02,.01),'dark')
    return m
def power_unit():
    m=Model(yaw=-26,pitch=18); m.add(lambda P: box(at(P,(0,-.45,0)),(.58,.5,.6),.1)); m.add(lambda P: box(at(P,(0,-1,0)),(.45,.12,.5),.05))
    for s in(-1,1):
        B=lambda P,s=s: turn(at(P,(s*.62,.3,0)),'z',-s*38); m.add(lambda P,B=B: box(B(P),(.34,.5,.6),.07)); m.add(lambda P,B=B: box(at(B(P),(0,.55,0)),(.3,.1,.56),.05),'orange')
        for z in(-.35,0,.35): m.add(lambda P,s=s,z=z: pipe(P,[(s*.85,-.05,z),(s*1.12,-.2,z),(s*1.1,-.55,z*.6),(s*.9,-.85,z*.4)],.085),'gold')
    m.add(lambda P: box(at(P,(0,.62,0)),(.27,.42,.45),.06),'dark',.1); m.add(lambda P: ext(at(P,(0,.64,.47)),sc(BOLT,.72),.05,.015),'gold',.1)
    for c,r in(((0,-.35),.27),((-.32,-.78),.17),((.32,-.78),.17)): m.add(lambda P,c=c,r=r: cyl(at(P,(*c,.66)),r,.08,.03)); m.add(lambda P,c=c,r=r: cyl(at(P,(*c,.74)),r*.4,.04,.015),'dark')
    for s in(-1,1):
        for z in(-.35,0,.35): m.add(lambda P,s=s,z=z: cyl(Y_(at(turn(at(P,(s*.62,.3,0)),'z',-s*38),(0,.66,z))),.08,.04,.02),'steel')
        for y in(-.15,.1,.35): m.add(lambda P,s=s,y=y: box(at(turn(at(P,(s*.62,.3,0)),'z',-s*38),(0,y,.6)),(.28,.02,.02),.005),'steel',-.25)
    m.add(lambda P: cyl(at(polar(at(P,(0,-.35,.74)),5),(.18,0,0)),.03,.02,.005),'dark')
    for y in(.35,.95): m.add(lambda P,y=y: box(at(P,(0,y,.46)),(.22,.02,.02),.005),'orange')
    return m
def two_stroke():
    m=Model(yaw=-32,pitch=22)
    for i in range(6): m.add(lambda P,y=.0+i*.19: box(at(P,(0,y,0)),(.66,.055,.58),.05))
    m.add(lambda P: box(at(P,(0,.45,0)),(.46,.6,.4),.1),'dark'); m.add(lambda P: box(at(P,(0,1.1,0)),(.45,.08,.4),.05)); m.add(lambda P: rod(P,(0,1.1,0),(0,1.5,0),.1)); m.add(lambda P: rod(P,(0,1.5,0),(0,1.6,0),.12),'gold')
    m.add(lambda P: cyl(at(P,(0,-.55,0)),.58,.5,.1)); m.add(lambda P: box(at(P,(0,-1,0)),(.78,.12,.55),.05)); m.add(lambda P: cut(cyl(at(P,(0,-.55,.55)),.3,.1,.04),cyl(at(P,(0,-.55,.7)),.13,.1)),'orange')
    m.add(lambda P: cut(cyl(X_(at(P,(.78,.2,0))),.24,.3,.04),cyl(X_(at(P,(1.05,.2,0))),.16,.2))); return m
def turbine():
    m=Model(yaw=30,pitch=14); m.add(lambda P: cut(ring(P,.92,1.12,.3,.08),cyl(P,.9,1))); m.add(lambda P: cyl(at(P,(0,0,-.2)),.92,.05),'dark',-.1)
    def fan(P): a=hyp(P[...,0],P[...,1]); t=np.radians(a*42); Q=np.stack([P[...,0]*np.cos(t)+P[...,1]*np.sin(t),-P[...,0]*np.sin(t)+P[...,1]*np.cos(t),P[...,2]],-1); Q=polar(Q,11); return box(turn(at(Q,(.52,0,.02)),'x',38),(.34,.03,.2),.02)*.7
    m.add(fan); m.add(lambda P: cone(at(P,(0,0,.1)),.3,.14,.22,.06),'orange'); m.add(lambda P: cyl(at(P,(0,0,.34)),.11,.06,.03),'gold')
    dots(m,12,1.02,.29,.045,'dark',0,.1)
    m.add(lambda P: torus(at(P,(0,0,.3)),1.1,.02),'steel',-.2)
    m.add(lambda P: torus(at(P,(0,0,.16)),.26,.025),'orange',-.2)
    return m
def twin_turbo():
    m=Model(yaw=-20,pitch=12)
    for s in(-1,1):
        m.add(lambda P,s=s: torus(at(P,(s*.72,-.35,0)),.42,.25)); m.add(lambda P,s=s: cut(cyl(at(P,(s*.72,-.35,.2)),.43,.15,.04),cyl(at(P,(s*.72,-.35,.35)),.34,.2))); m.add(lambda P,s=s: cyl(at(P,(s*.72,-.35,.1)),.36,.06),'dark',-.05)
        m.add(lambda P,s=s: box(turn(at(polar(at(P,(s*.72,-.35,.22)),7),(.19,0,0)),'x',35),(.15,.035,.08),.01)); m.add(lambda P,s=s: rod(P,(s*.72,-.35,.1),(s*.72,-.35,.34),.09),'orange')
        m.add(lambda P,s=s: pipe(P,[(s*1.14,-.3,-.05),(s*1.14,.3,-.05)]+[(s*x,y,-.05) for x,y,_ in arc((.8,.35,0),.34,0,90,8)]+[(s*.3,.69,-.05)],.19)); m.add(lambda P,s=s: torus(Y_(at(P,(s*1.14,.14,-.05))),.19,.06),'orange'); m.add(lambda P,s=s: torus(X_(at(P,(s*.48,.69,-.05))),.19,.06),'orange')
    m.add(lambda P: box(at(P,(0,.69,-.05)),(.36,.27,.27),.06)); return m
def electric_motor():
    m=Model(yaw=-34,pitch=20); m.add(lambda P: cyl(X_(P),.72,.8,.05)); m.add(lambda P: box(at(polar(X_(P),18),(.74,0,0)),(.07,.035,.62),.02))
    for x in(-.85,.85): m.add(lambda P,x=x: cyl(X_(at(P,(x,0,0))),.84,.13,.05))
    m.add(lambda P: cyl(X_(at(P,(1.02,0,0))),.36,.1,.04),'orange'); m.add(lambda P: rod(P,(1,0,0),(1.5,0,0),.13)); m.add(lambda P: box(at(P,(0,-.85,0)),(.75,.08,.5),.04)); m.add(lambda P: ext(at(P,(-.05,.02,.8)),sc(BOLT,1.15),.09,.03),'gold',.08); return m
def fuel_tank():
    m=Model(yaw=-26,pitch=20); m.add(lambda P: np.where(1,hyp(hyp(P[...,1],P[...,2]),np.clip(np.abs(P[...,0])-.75,0,None)*1.3)-.7,0)*.8)
    for x in(-.6,.6): m.add(lambda P,x=x: cyl(X_(at(P,(x,0,0))),.75,.1,.03),'dark',.1); m.add(lambda P,x=x: box(at(P,(x,-.78,0)),(.14,.12,.45),.03))
    m.add(lambda P: cyl(Y_(at(P,(0,.72,0))),.28,.12,.04)); m.add(lambda P: cyl(Y_(at(P,(0,.9,0))),.22,.1,.04),'orange'); m.add(lambda P: drop(P,(0,-.08,.68),.52),'orange')
    for x in(-.6,.6):
        m.add(lambda P,x=x: cyl(at(P,(x,.1,.75)),.07,.04,.02),'steel',.1)
        m.add(lambda P,x=x: cyl(at(P,(x,-.3,.7)),.05,.04,.02),'steel')
    m.add(lambda P: cyl(at(polar(Y_(at(P,(0,.85,0))),6),(.24,0,0)),.035,.03,.01),'dark')
    m.add(lambda P: box(at(P,(.0,.38,.6)),(.3,.07,.03),.01),'steel',.2)
    return m
def fuel_cell():
    m=Model(yaw=-32,pitch=26); m.add(lambda P: box(P,(1,.66,.75),.07),'dark',.14)
    for a in(-1,1):
        for b in(-1,1): m.add(lambda P,a=a,b=b: box(at(P,(a*.97,0,b*.72)),(.08,.7,.08),.02)); m.add(lambda P,a=a,b=b: box(at(P,(0,a*.64,b*.72)),(1.04,.07,.08),.02)); m.add(lambda P,a=a,b=b: box(at(P,(a*.97,b*.64,0)),(.08,.07,.78),.02))
    m.add(lambda P: cyl(Y_(at(P,(-.4,.74,0))),.34,.1,.03)); m.add(lambda P: cyl(Y_(at(P,(-.4,.9,0))),.24,.1,.04),'orange'); m.add(lambda P: pipe(P,[(.5,.6,0),(.5,.95,0),(.65,1.1,0),(1.05,1.1,0)],.1)); m.add(lambda P: drop(P,(0,-.08,.78),.55),'gold',.05)
    for a in(-1,1):
        for b in(-1,1): m.add(lambda P,a=a,b=b: cyl(at(P,(a*.97,b*.62,.8)),.05,.03,.01),'dark')
    m.add(lambda P: cyl(at(polar(Y_(at(P,(-.4,.83,0))),8),(.29,0,0)),.035,.03,.01),'dark')
    for x in(-.5,.5): m.add(lambda P,x=x: box(at(P,(x,0,.76)),(.025,.55,.015),.005),'dark',.3)
    m.add(lambda P: box(at(P,(.98,.0,0)),(.03,.3,.4),.01),'gold')
    return m
def air_filter():
    m=Model(yaw=36,pitch=18); m.add(lambda P: slab((hyp((Q:=X_(at(P,(-.25,0,0))))[...,0],Q[...,1])-(.8+.18*Q[...,2])*(1+.035*np.cos(26*np.arctan2(Q[...,1],Q[...,0]))))*.7,Q[...,2],.68,.02),'orange')
    for x,r in((-.98,.78),(.48,.98)): m.add(lambda P,x=x,r=r: cyl(X_(at(P,(x,0,0))),r,.1,.05))
    m.add(lambda P: cyl(X_(at(P,(-1.07,0,0))),.4,.06,.03)); m.add(lambda P: pipe(P,[(.5,0,0),(.9,0,0)]+arc((.9,-.45,0),.45,90,0,8)+[(1.35,-.95,0)],.34)); m.add(lambda P: torus(Y_(at(P,(1.35,-.7,0))),.34,.06),'dark',.1)
    m.add(lambda P: cyl(X_(at(P,(.62,0,0))),.42,.05,.02),'dark',.1)
    m.add(lambda P: box(at(P,(.62,.44,0)),(.08,.07,.12),.02),'gold')
    m.add(lambda P: cyl(at(polar(X_(at(P,(-1.14,0,0))),6),(.28,0,0)),.05,.03,.01),'dark')
    m.add(lambda P: torus(X_(at(P,(-1.08,0,0))),.6,.02),'steel',-.2)
    m.add(lambda P: box(at(P,(-.98,.05,.78)),(.05,.2,.03),.01),'orange')
    return m
def fuel_gauge():
    m=Model(yaw=-24,pitch=16); m.add(lambda P: cut(cyl(P,1.1,.22,.06),cyl(at(P,(0,0,.3)),.93,.2,.02))); m.add(lambda P: cyl(at(P,(0,0,.06)),.95,.04),'dark')
    for i in range(7): a=math.radians(210-i*40); m.add(lambda P,a=a: box(at(turn(P,'z',math.degrees(a)),(.76,0,.12)),(.13,.045,.03),.01),('orange','gold','steel','steel','steel','steel','steel')[i],.1)
    m.add(lambda P: rod(P,(-.12,-.1,.2),(.5,.4,.2),.055),'orange'); m.add(lambda P: cyl(at(P,(0,0,.18)),.17,.1,.04)); m.add(lambda P: drop(P,(0,-.55,.1),.34),'gold')
    for i in range(13): a=210-i*20; m.add(lambda P,a=a: box(at(turn(P,'z',a),(.84,0,.11)),(.04,.02,.02),.005),'steel',.05)
    dots(m,6,1.01,.215,.05,'dark',0,.5)
    m.add(lambda P: pipe(P,[(-.33,-.3,.11),(-.5,-.3,.11),(-.5,-.62,.11),(-.33,-.62,.11)],.03),'orange')
    m.add(lambda P: box(at(P,(-.44,-.46,.11)),(.07,.025,.02),.005),'orange')
    m.add(lambda P: pipe(P,[(.52,-.3,.11),(.36,-.3,.11),(.36,-.62,.11)],.03),'steel')
    m.add(lambda P: box(at(P,(.43,-.46,.11)),(.07,.025,.02),.005),'steel')
    return m
