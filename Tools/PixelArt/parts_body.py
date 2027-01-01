from solid import *
def nose(P,z0,z1,w0,w1,h0,h1,rd=.1):
    t=np.clip((P[...,2]-z0)/(z1-z0),0,1); q=np.stack([np.abs(P[...,0])-(w0+(w1-w0)*t)+rd,np.abs(P[...,1])-(h0+(h1-h0)*t)+rd,np.abs(P[...,2]-(z0+z1)/2)-(z1-z0)/2+rd],-1); return (np.linalg.norm(mx(q,0),axis=-1)+mn(q.max(-1),0)-rd)*.85
def wingf(m,el,span=1.35,flap='orange'):
    for i in range(el):
        for s in(-1,1): m.add(lambda P,i=i,s=s: box(turn(turn(at(P,(s*.78,-.28+i*.13,.45-i*.24)),'z',s*3*i),'x',12+i*8),(.56,.03,.14),.02),flap if i==1 else 'steel')
    for s in(-1,1): m.add(lambda P,s=s: box(at(P,(s*span,-.12,.2)),(.045,.26,.5),.03)); m.add(lambda P,s=s: box(at(P,(s*(span+.045),-.05,.2)),(.012,.06,.35),.005),'orange')
def front_wing():
    m=Model(yaw=-24,pitch=30)
    for i in range(3):
        for s in(-1,1): m.add(lambda P,i=i,s=s: box(turn(at(P,(s*.78,-.3+i*.2,.5-i*.3)),'x',14+i*10),(.58,.045,.17),.03),('steel','orange','steel')[i])
    for s in(-1,1): m.add(lambda P,s=s: box(at(P,(s*1.38,-.05,.2)),(.05,.34,.6),.05)); m.add(lambda P,s=s: box(at(P,(s*1.435,.02,.2)),(.012,.08,.4),.005),'orange')
    m.add(lambda P: nose(P,-1.9,.95,.42,.17,.42,.14)); m.add(lambda P: nose(at(P,(0,.0,0)),.5,.98,.235,.185,.2,.15),'orange'); m.add(lambda P: nose(at(P,(0,.03,0)),-1.9,.5,.12,.07,.415,.19,.03),'dark',.1); return m
def front_wing_small():
    m=Model(yaw=-24,pitch=30); m.add(lambda P: box(turn(at(P,(0,-.2,.3)),'x',10),(1.2,.04,.26),.03)); m.add(lambda P: nose(P,-1.3,.8,.34,.14,.3,.12),'orange'); m.add(lambda P: nose(at(P,(0,.03,0)),-1.3,.78,.09,.05,.3,.115,.03))
    for s in(-1,1): m.add(lambda P,s=s: box(at(P,(s*1.2,-.1,.3)),(.05,.24,.34),.03))
    for s in(-1,1):
        m.add(lambda P,s=s: box(turn(at(P,(s*.7,-.08,.1)),'x',24),(.48,.03,.13),.02),'orange')
        m.add(lambda P,s=s: box(at(P,(s*1.255,-.05,.35)),(.012,.07,.2),.004),'orange')
        m.add(lambda P,s=s: box(at(P,(s*.24,-.1,.35)),(.03,.14,.14),.01),'dark')
    m.add(lambda P: cyl(Y_(at(P,(0,.3,-.55))),.17,.05,.02),'steel',.2)
    return m
def rwing(m,c=(0,0,0),k=1.):
    T=lambda P: at(P,c)/k; A=lambda f,mat='steel': m.add(lambda P: f(T(P))*k,mat)
    A(lambda P: box(turn(at(P,(0,.35,.1)),'x',-8),(1.2,.06,.34),.04)); A(lambda P: box(turn(at(P,(0,.58,-.22)),'x',-30),(1.2,.045,.17),.03),'orange')
    for s in(-1,1): A(lambda P,s=s: box(at(P,(s*1.2,.3,0)),(.05,.48,.55),.04))
def rear_wing():
    m=Model(yaw=-30,pitch=18); rwing(m)
    for s in(-1,1): m.add(lambda P,s=s: pipe(P,[(s*.45,-.95,-.2),(s*.45,-.3,-.25),(s*.45,.1,-.05),(s*.45,.3,.1)],.085))
    m.add(lambda P: box(at(P,(0,-1,-.15)),(.85,.1,.35),.05),'dark',.12); return m
def wing_set():
    m=Model(yaw=-26,pitch=24); rwing(m,(0,.72,-.6),.85); m.add(lambda P: box(at(P,(0,.55,-.6)),(.07,.45,.2),.03)); wingf(m,2,1.2); m.add(lambda P: nose(P,-1.0,.65,.3,.14,.24,.12)); m.add(lambda P: nose(at(P,(0,.03,0)),-1,.64,.08,.05,.235,.115,.03),'orange'); return m
def tyres(m,xs,r,z,y,w=.15):
    for x in xs:
        for s in(-1,1): m.add(lambda P,x=x,s=s: cyl(at(P,(x,y,s*z)),r,w,.05),'dark',.08); m.add(lambda P,x=x,s=s: cyl(at(P,(x,y,s*(z+w))),r*.55,.025,.01)); m.add(lambda P,x=x,s=s: cyl(at(P,(x,y,s*(z+w+.02))),r*.2,.02,.01),'orange')
def aero_body():
    m=Model(yaw=30,pitch=24); B=[(-1.6,-.4),(-1.6,-.26),(-1.1,-.08),(-.5,0),(.9,.06),(1.5,.0),(1.5,-.4)]
    m.add(lambda P: ext(P,B,.62,.1)); m.add(lambda P: egg(P,(.05,.03,0),(.78,.42,.38)),'dark',.14); m.add(lambda P: ext(P,[(.3,.1),(.5,.44),(1.45,.3),(1.45,.0)],.045,.02)); m.add(lambda P: ext(P,[(-.35,.05),(.1,.47),(.45,.47),(.9,.05)],.13,.04))
    for s in(-1,1):
        for x in(-1.0,1.0): m.add(lambda P,s=s,x=x: cyl(at(P,(x,-.16,s*.5)),.43,.17,.08)); m.add(lambda P,s=s,x=x: cyl(at(P,(x,-.3,s*.6)),.33,.1,.04),'dark',.08); m.add(lambda P,s=s,x=x: cyl(at(P,(x,-.3,s*.71)),.18,.02,.01))
        m.add(lambda P,s=s: box(at(P,(0,-.28,s*.63)),(.62,.05,.02),.01),'orange'); m.add(lambda P,s=s: egg(P,(-1.48,-.15,s*.42),(.09,.07,.13)),'gold',.1); m.add(lambda P,s=s: box(at(P,(1.45,.35,s*.62)),(.2,.25,.03),.02))
    m.add(lambda P: box(at(P,(1.45,.56,0)),(.24,.04,.66),.02),'orange'); return m
def aero_kit():
    m=Model(yaw=-28,pitch=16); m.add(lambda P: box(at(P,(0,-.05,-.4)),(1.1,.36,.8),.14)); m.add(lambda P: nose(Y_(at(P,(0,.5,-.5)))*np.array([1,1,-1.]),-.25,.25,.9,.6,.7,.4,.1)); m.add(lambda P: box(turn(at(P,(0,.5,.02)),'x',-32),(.66,.2,.05),.03),'dark')
    for s in(-1,1): m.add(lambda P,s=s: box(at(P,(s*.72,.12,.4)),(.26,.065,.04),.02),'orange',.1); m.add(lambda P,s=s: box(at(P,(s*.7,.72,.1)),(.05,.3,.1),.02),'dark',.1); m.add(lambda P,s=s: box(at(P,(s*1.15,1.02,.12)),(.045,.2,.3),.03)); m.add(lambda P,s=s: cyl(X_(at(P,(s*.98,-.42,-.35))),.36,.16,.05),'dark',.08)
    m.add(lambda P: box(turn(at(P,(0,1.05,.12)),'x',-10),(1.15,.05,.27),.03)); m.add(lambda P: box(at(P,(0,-.52,.1)),(.78,.17,.36),.03),'dark')
    for x in(-.72,-.36,0,.36,.72): m.add(lambda P,x=x: box(at(P,(x,-.52,.28)),(.035,.2,.3),.02))
    m.add(lambda P: box(at(P,(0,.0,.41)),(.25,.09,.02),.01),'steel',.25); return m
def bodywork():
    m=Model(yaw=-30,pitch=34)
    for s in(-1,1):
        for z,r,w in((.75,.32,.17),(-.85,.38,.24)): m.add(lambda P,s=s,z=z,r=r,w=w: cyl(X_(at(P,(s*.98,-.1,z))),r,w,.07),'dark',.08); m.add(lambda P,s=s,z=z,r=r,w=w: cyl(X_(at(P,(s*.98,-.1,z))),r*.5,w+.02,.02))
        m.add(lambda P,s=s: box(at(P,(s*.86,-.08,-.07)),(.24,.2,.42),.1),'orange')
    m.add(lambda P: box(at(P,(0,-.25,-.1)),(.75,.05,1.1),.03),'dark',.1); m.add(lambda P: nose(at(P,(0,.0,.25)),-.3,1.05,.42,.3,.34,.12,.1),'orange'); m.add(lambda P: box(at(P,(0,-.2,1.3)),(.95,.13,.16),.09)); m.add(lambda P: cyl(turn(at(P,(0,.27,.75)),'x',-76),.2,.04,.02),'steel',.25)
    m.add(lambda P: torus(turn(at(P,(0,.5,-.1)),'x',-50),.3,.06),'dark',.1); m.add(lambda P: box(at(P,(0,.0,-.6)),(.38,.14,.3),.1)); m.add(lambda P: box(turn(at(P,(0,.35,-.95)),'x',-14),(.38,.45,.09),.08)); m.add(lambda P: box(at(P,(0,-.12,-1.3)),(.85,.12,.1),.07)); return m
def floor():
    m=Model(yaw=-28,pitch=58); BP=[(-.3,1.0),(.3,1.0),(.62,.7),(1.05,.5),(1.05,-1.35),(-1.05,-1.35),(-1.05,.5),(-.62,.7)]
    m.add(lambda P: ext(turn(at(P,(0,-.2,0)),'x',-90),BP,.09,.03),'orange',.05)
    for s in(-1,1):
        m.add(lambda P,s=s: box(at(P,(s*.98,-.06,.45)),(.05,.1,.85),.02),'orange',.15)
        for z,r in((-1.1,.3),(1.35,.36)): m.add(lambda P,s=s,z=z,r=r: cyl(X_(at(P,(s*(.92 if z<0 else .8),.05,-z))),r,.2,.07),'dark',.08)
    m.add(lambda P: nose(at(P,(0,.05,0)),-1.55,1.75,.27,.12,.24,.1)); m.add(lambda P: ball(P,(0,.3,.05),.18),'gold'); m.add(lambda P: box(at(P,(0,.27,.32)),(.18,.04,.16),.02),'dark'); m.add(lambda P: box(at(P,(0,-.02,1.8)),(.95,.06,.24),.03)); m.add(lambda P: box(at(P,(0,.4,-1.75)),(.75,.06,.2),.03)); return m
def low_ride():
    m=Model(yaw=26,pitch=20); m.add(lambda P: ext(P,[(-1.3,-.45),(-1.3,-.32),(-.5,-.05),(-.1,0),(.3,.2),(.95,.06),(1.2,-.15),(1.2,-.45)],.26,.07)); m.add(lambda P: box(at(P,(.3,-.3,0)),(.5,.15,.5),.06)); m.add(lambda P: ball(P,(.02,.2,0),.22),'gold'); m.add(lambda P: box(at(P,(-1.3,-.4,0)),(.2,.04,.75),.02),'orange')
    tyres(m,(-.85,),.34,.62,-.28,.15); tyres(m,(.95,),.42,.66,-.2,.2); m.add(lambda P: box(at(P,(1.3,.5,0)),(.22,.045,.6),.02),'orange')
    for s in(-1,1): m.add(lambda P,s=s: box(at(P,(1.28,.32,s*.6)),(.25,.26,.035),.02))
    A=[(-.1,.35),(.1,.35),(.1,.02),(.27,.02),(0,-.3),(-.27,.02),(-.1,.02)]; m.add(lambda P: ext(at(P,(-.5,.85,0)),sc(A,1.45),.11,.03),'orange'); return m
def eye(m,y,x=0,r=.21): m.add(lambda P: cut(cyl(at(P,(x,y,0)),r,.15,.05),cyl(at(P,(x,y,0)),r*.45,1)))
def coilover():
    m=Model(yaw=-20,pitch=16,roll=-40); eye(m,1.45); eye(m,-1.45); m.add(lambda P: rod(P,(0,1.3,0),(0,-.2,0),.1)); m.add(lambda P: cyl(Y_(at(P,(0,-.7,0))),.25,.6,.05))
    def spring(P): a=np.arctan2(P[...,2],P[...,0]); p=.36; y=P[...,1]-.15; w=(y-p*a/(2*math.pi)+p/2)%p-p/2; return mx(hyp(hyp(P[...,0],P[...,2])-.42,w)-.1,np.abs(y)-.86)*.7
    m.add(spring,'orange')
    for y in(1.05,-.78): m.add(lambda P,y=y: cyl(Y_(at(P,(0,y,0))),.54,.07,.03))
    return m
def damper():
    m=Model(yaw=-22,pitch=16); eye(m,1.45,-.4); eye(m,-1.35,-.4); m.add(lambda P: rod(P,(-.4,1.3,0),(-.4,.2,0),.1)); m.add(lambda P: cyl(Y_(at(P,(-.4,-.5,0))),.34,.72,.06)); m.add(lambda P: cyl(Y_(at(P,(-.4,.22,0))),.42,.1,.04),'gold')
    for y in(-.35,-.55): m.add(lambda P,y=y: torus(Y_(at(P,(-.4,y,0))),.34,.035),'dark',.1)
    m.add(lambda P: pipe(P,[(-.2,-1,.1),(.2,-1.15,.15),(.6,-1.0,.1),(.65,-.6,0)],.07),'dark'); m.add(lambda P: cyl(Y_(at(P,(.65,.1,0))),.3,.68,.07)); m.add(lambda P: cyl(Y_(at(P,(.65,.82,0))),.24,.1,.04),'orange'); m.add(lambda P: cyl(Y_(at(P,(.65,.1,0))),.315,.09,.02),'orange'); return m
def sway_bar():
    m=Model(yaw=-26,pitch=24); m.add(lambda P: pipe(P,[(-.72,.0,.75),(-.66,.1,-.05),(-.45,.12,-.25),(.45,.12,-.25),(.66,.1,-.05),(.72,.0,.75)],.13),'orange')
    for s in(-1,1):
        m.add(lambda P,s=s: slab(np.abs(hyp((Q:=X_(at(P,(s*1.25,-.1,.35))))[...,0],Q[...,1])-.66)-.2,Q[...,2],.26,.1),'dark',.08); m.add(lambda P,s=s: cyl(X_(at(P,(s*1.25,-.1,.35))),.5,.14,.04)); m.add(lambda P,s=s: cyl(X_(at(P,(s*1.25,-.1,.35))),.2,.24,.04)); m.add(lambda P,s=s: cyl(at(polar(X_(at(P,(s*1.25,-.1,.35))),5),(.34,0,0)),.07,.16,.01),'dark')
        m.add(lambda P,s=s: rod(P,(s*.72,0,.75),(s*.72,-.55,.75),.07)); m.add(lambda P,s=s: box(at(P,(s*.36,.12,-.25)),(.12,.2,.2),.05)); m.add(lambda P,s=s: ball(P,(s*.72,.0,.75),.16),'gold')
    m.add(lambda P: rod(P,(-1.2,-.45,.3),(1.2,-.45,.3),.07)); return m
def brake_board():
    m=Model(yaw=-20,pitch=10); m.add(lambda P: box(at(P,(0,.45,0)),(1.3,.72,.1),.05),'dark',.1); m.add(lambda P: box(at(P,(0,.45,.08)),(1.2,.62,.04),.02),'steel',.25)
    Z=.15; m.add(lambda P: pipe(P,[(-.98,.68,Z),(-.8,.82,Z),(-.8,.1,Z)],.075),'dark',-.1)
    for x in(-.14,.65): m.add(lambda P,x=x: slab(np.abs(hyp(np.abs(P[...,0]-x),np.clip(np.abs(P[...,1]-.46)-.14,0,None))-.23)-.075,P[...,2]-Z,.03,.01),'dark',-.1)
    m.add(lambda P: box(at(P,(0,-.07,.13)),(1.18,.07,.02),.01),'orange')
    for s in(-.7,.7): m.add(lambda P,s=s: rod(P,(s,-.25,-.08),(s,-1.2,-.08),.1)); m.add(lambda P,s=s: box(at(P,(s,-1.25,-.08)),(.3,.07,.28),.03),'dark',.1)
    return m
def start_lights():
    m=Model(yaw=-18,pitch=10); m.add(lambda P: box(at(P,(0,.45,0)),(1.5,.62,.2),.1),'dark',.12)
    for i in range(4):
        x=-1.08+i*.72; m.add(lambda P,x=x: ring(at(P,(x,.72,.22)),.25,.31,.06,.02)); m.add(lambda P,x=x: egg(P,(x,.72,.2),(.26,.26,.14)),'orange',.12); m.add(lambda P,x=x: ring(at(P,(x,.14,.22)),.2,.26,.05,.02),'dark',.3); m.add(lambda P,x=x: egg(P,(x,.14,.2),(.2,.2,.1)),'dark',-.05)
    for s in(-1,1): m.add(lambda P,s=s: rod(P,(s*1.1,-.15,-.05),(s*1.1,-1.2,-.05),.1)); m.add(lambda P,s=s: box(at(P,(s*1.1,-1.25,-.05)),(.3,.08,.28),.03))
    return m
def podium():
    m=Model(yaw=-28,pitch=20); m.add(lambda P: box(at(P,(0,-.55,0)),(.45,.75,.5),.05)); m.add(lambda P: box(at(P,(-.92,-.8,0)),(.45,.5,.5),.05)); m.add(lambda P: box(at(P,(.92,-.95,0)),(.45,.35,.5),.05)); m.add(lambda P: box(at(P,(.03,-.5,.5)),(.055,.27,.03),.01),'orange'); m.add(lambda P: box(at(P,(0,-.77,.5)),(.16,.05,.03),.01),'orange')
    m.add(lambda P: mx(mx(egg(P,(0,1.25,0),(.44,.62,.44)),P[...,1]-1.3),-egg(P,(0,1.35,0),(.35,.45,.35))),'gold'); m.add(lambda P: rod(P,(0,.35,0),(0,.75,0),.09),'gold'); m.add(lambda P: cyl(Y_(at(P,(0,.3,0))),.27,.09,.03),'gold')
    for s in(-1,1): m.add(lambda P,s=s: torus(at(P,(s*.44,1.02,0)),.18,.05),'gold')
    for x,y,h in((-.92,-.3,0),(.92,-.6,0),(0,.2,0)): m.add(lambda P,x=x,y=y: box(at(P,(x,y-.03,0)),(.48,.045,.53),.02),'orange' if x==0 else 'steel',.0 if x==0 else .15)
    m.add(lambda P: pipe(P,[(-1.02,-.58,.5),(-.92,-.52,.5),(-.82,-.6,.5),(-1.02,-.86,.5),(-.82,-.86,.5)],.035),'dark')
    m.add(lambda P: pipe(P,[(.82,-.8,.5),(.99,-.8,.5),(.9,-.92,.5),(1.0,-1.02,.5),(.82,-1.08,.5)],.033),'dark')
    m.add(lambda P: box(at(P,(0,-1.27,0)),(1.42,.05,.56),.02),'dark',.1)
    m.add(lambda P: ext(at(P,(0,1.02,.43)),[(0,.14),(-.05,.03),(-.14,.02),(-.06,-.05),(-.08,-.15),(0,-.08),(.08,-.15),(.06,-.05),(.14,.02),(.05,.03)],.03,.005),'orange')
    return m
def fuel_nozzle():
    m=Model(yaw=-24,pitch=14); m.add(lambda P: box(turn(at(P,(-.1,.55,0)),'z',10),(.62,.3,.25),.12),'orange'); m.add(lambda P: box(turn(at(P,(-.45,-.2,0)),'z',-8),(.2,.65,.2),.1),'dark',.1); m.add(lambda P: pipe(P,[(.45,.62,0),(.85,.68,0),(1.15,.45,0),(1.3,-.05,0)],.13)); m.add(lambda P: cyl(X_(turn(at(P,(.5,.64,0)),'z',10)),.21,.1,.04))
    m.add(lambda P: pipe(P,[(.2,.3,0),(.15,-.3,0),(-.1,-.72,0),(-.35,-.75,0)],.06)); m.add(lambda P: pipe(P,[(-.5,-.8,0),(-.55,-1.1,0),(-.9,-1.2,0),(-1.2,-.9,0),(-1.25,-.2,0),(-1.2,.7,0)],.13),'dark',.08); m.add(lambda P: drop(P,(1.3,-.62,0),.5),'gold'); m.add(lambda P: box(turn(at(P,(-.1,.6,.25)),'z',10),(.32,.1,.03),.01),'steel',.2)
    for y in(-.6,-.42,-.24,-.06): m.add(lambda P,y=y: box(turn(at(P,(-.44+y*.1,y,0)),'z',-8),(.215,.025,.215),.02),'dark',-.15)
    m.add(lambda P: cut(box(turn(at(P,(-.1,.6,.255)),'z',10),(.38,.15,.02),.01),box(turn(at(P,(-.1,.6,.3)),'z',10),(.3,.08,.1),.01)),'dark')
    for x in(-.55,.38): m.add(lambda P,x=x: cyl(at(P,(x,.5+x*.17,.25)),.05,.03,.01),'gold')
    for x,y in((.8,.66),(1.08,.52)): m.add(lambda P,x=x,y=y: torus(X_(turn(at(P,(x,y,0)),'z',-20)),.13,.035),'steel',-.1)
    for y in(-.5,-.2,.1,.4): m.add(lambda P,y=y: torus(Y_(at(P,(-1.24,y,0))),.13,.025),'dark',.25)
    return m
def stopwatch():
    m=Model(yaw=-26,pitch=14); m.add(lambda P: cyl(P,1,.24,.1)); m.add(lambda P: cyl(at(P,(0,0,.2)),.8,.06,.01),'steel',.3); m.add(lambda P: torus(at(P,(0,0,.24)),.82,.05)); m.add(lambda P: rod(P,(0,.95,0),(0,1.25,0),.13)); m.add(lambda P: cyl(Y_(at(P,(0,1.32,0))),.24,.11,.04),'orange'); m.add(lambda P: rod(P,(.72,.72,0),(.9,.9,0),.12))
    m.add(lambda P: box(at(polar(P,12),(.68,0,.265)),(.07,.025,.01),.004),'dark',-.1); m.add(lambda P: rod(P,(0,-.12,.3),(.32,.42,.3),.04),'orange'); m.add(lambda P: cyl(at(P,(0,0,.3)),.09,.05,.02),'dark')
    m.add(lambda P: cut(cyl(at(P,(0,-.36,.265)),.2,.012,.005),cyl(at(P,(0,-.36,.28)),.16,.05)),'dark',.2)
    m.add(lambda P: rod(P,(0,-.36,.28),(-.08,-.25,.28),.025),'orange')
    return m
