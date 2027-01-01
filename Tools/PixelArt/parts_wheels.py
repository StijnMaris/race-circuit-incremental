from solid import *
def rotor(m,mat='steel',hub='steel',pat='',t=.09,wave=0,lift=0.,hr=.47):
    if mat=='dark': lift+=.06
    dots(m,5,hr*.68,t+.25,.07,'dark' if hub!='dark' else 'steel',-.05,.93,.02)
    def face(P,z):
        q=hyp(P[...,0],P[...,1]); R=1+wave*np.cos(10*np.arctan2(P[...,1],P[...,0])); return slab(mx(q-R,.4-q),P[...,2]-z,.05,.02)*(.8 if wave else 1)
    m.add(lambda P: face(P,t),mat,lift); m.add(lambda P: face(P,-t),mat,lift); m.add(lambda P: box(at(polar(P,16),(.7,0,0)),(.26,.045,t),.01),'dark')
    z=t+.052
    if pat=='drill':
        for q,o in((.64,0),(.85,.175)): m.add(lambda P,q=q,o=o: cyl(at(polar(P,9,o),(q,0,z)),.062,.008,.004),'dark',-.3 if mat!='dark' else -.5)
    if pat=='slot': m.add(lambda P: box(at(turn(at(polar(P,8),(.74,0,0)),'z',28),(0,0,z)),(.22,.04,.008),.004),'dark',-.4)
    m.add(lambda P: cut(cyl(at(P,(0,0,t+.08)),hr,.17,.05),mn(cyl(P,.17,1),cyl(at(polar(P,5,.3),(hr*.68,0,0)),.05,1))),hub)
def clamp(m,mid,mat='orange',half=27,r0=.6,r1=1.12):
    m.add(lambda P: sector(at(P,(0,0,.02)),r0,r1,half,.27,.07,mid),mat)
    for s in(-1,1):
        a=math.radians(mid+s*half*.62); m.add(lambda P,a=a: cyl(at(P,((r0+r1)/2*math.cos(a),(r0+r1)/2*math.sin(a),.28)),.07,.04,.02),'steel')
def brake_pads():
    m=Model(yaw=-22,pitch=24)
    for c in((.32,.42,-.3),(-.3,-.38,.3)):
        m.add(lambda P,c=c: sector(at(P,(c[0],c[1]-1.25,c[2])),.85,1.6,34,.06,.03)); m.add(lambda P,c=c: box(at(P,(c[0],c[1]+.38,c[2])),(.2,.12,.06),.03))
        m.add(lambda P,c=c: cut(sector(at(P,(c[0],c[1]-1.25,c[2]+.15)),.94,1.5,30,.11,.03),box(at(P,(c[0],c[1],c[2]+.3)),(.035,1,.12),.01)),'copper')
    for c in((.32,.42,-.3),(-.3,-.38,.3)):
        for x in(-.3,.3): m.add(lambda P,c=c,x=x: cyl(at(P,(c[0]+x,c[1]-.02-abs(x)*.25,c[2]+.27)),.055,.012,.005),'dark',0)
        for x in(-.6,.6): m.add(lambda P,c=c,x=x: cyl(at(P,(c[0]+x,c[1]+.12,c[2]+.07)),.06,.03,.01),'dark')
        m.add(lambda P,c=c: box(at(P,(c[0],c[1]+.38,c[2]+.07)),(.09,.05,.02),.01),'orange')
    return m
def brake_disc():
    m=Model(yaw=34,pitch=14); rotor(m,'steel','dark'); dots(m,14,.76,.142,.045,'dark',-.3); dots(m,5,.32,.34,.07,'gold',0,.3); clamp(m,180,'steel',24)
    return m
def brake_hydraulic():
    m=Model(yaw=-30,pitch=22); m.add(lambda P: cyl(X_(at(P,(0,-.35,0))),.36,.85,.06)); m.add(lambda P: cyl(X_(at(P,(.72,-.35,0))),.45,.1,.04)); m.add(lambda P: rod(P,(.8,-.35,0),(1.3,-.35,0),.11))
    m.add(lambda P: box(at(P,(-.15,.42,0)),(.56,.36,.36),.1),'gold',.05); m.add(lambda P: box(at(P,(-.15,.2,0)),(.58,.16,.38),.1),'orange'); m.add(lambda P: cyl(Y_(at(P,(-.15,.9,0))),.34,.13,.05),'dark')
    m.add(lambda P: pipe(P,[(-.75,-.4,.3),(-1.05,-.4,.4)]+arc((-1.05,-.05,.4),.35,-90,-200,8)+[(-1.25,.9,.35)],.07),'dark')
    for x in(-.5,.1): m.add(lambda P,x=x: cyl(at(P,(x,-.35,.36)),.1,.06,.02))
    for y in(.3,.42,.54): m.add(lambda P,y=y: box(at(P,(.15,y,.37)),(.09,.018,.012),.004),'dark')
    for i in range(12): a=math.radians(i*30); m.add(lambda P,a=a: box(at(P,(-.15+.34*math.cos(a),.9,.34*math.sin(a))),(.03,.11,.03),.01),'dark',.2)
    for x in(-.65,-.2,.4): m.add(lambda P,x=x: torus(X_(at(P,(x,-.35,0))),.36,.025),'steel',-.15)
    m.add(lambda P: cyl(at(polar(X_(at(P,(.83,-.35,0))),4,.78),(.32,0,0)),.06,.04,.01),'dark')
    return m
def brake_caliper():
    m=Model(yaw=-26,pitch=14); O=lambda P: at(P,(0,-.4,0)); m.add(lambda P: cut(cyl(O(P),1.05,.09,.02),cyl(O(P),.2,1))); m.add(lambda P: cyl(at(O(P),(0,0,.1)),.42,.12,.04),'dark',.1)
    m.add(lambda P: cyl(at(polar(O(P),5,.3),(.29,0,.22)),.055,.03,.01),'gold'); m.add(lambda P: cyl(at(polar(O(P),16),(.74,0,.09)),.05,.01,.004),'dark',-.3)
    m.add(lambda P: cut(sector(O(P),.62,1.42,46,.4,.12),sector(O(P),.3,1.15,60,.14,.01)),'orange')
    for a in(62,118): m.add(lambda P,a=a: cut(cyl(at(turn(O(P),'z',a-90),(0,1.02,.4)),.22,.07,.03),cyl(at(turn(O(P),'z',a-90),(0,1.02,.47)),.11,.06)))
    m.add(lambda P: box(at(O(P),(0,1.03,.41)),(.14,.25,.03),.02),'steel',.15)
    return m
def brake_slotted():
    m=Model(yaw=34,pitch=14); rotor(m,pat='slot'); clamp(m,-60)
    dots(m,8,.74,.142,.03,'dark',-.3,.45)
    return m
def brake_vented(): m=Model(yaw=56,pitch=16); rotor(m,t=.24,pat='drill'); return m
def brake_wave(): m=Model(yaw=30,pitch=14); rotor(m,wave=.055,hub='gold',pat='drill'); return m
def brake_carbon(): m=Model(yaw=34,pitch=14); rotor(m,'dark',pat='drill',lift=.1); clamp(m,25); return m
def brake_glow():
    m=Model(yaw=34,pitch=14); rotor(m,'dark','dark',lift=.08)
    m.add(lambda P: ring(at(P,(0,0,.09)),.6,.95,.06,.01),'orange',.02); m.add(lambda P: ring(at(P,(0,0,.1)),.7,.86,.06,.01),'gold',.06)
    m.add(lambda P: box(at(turn(at(polar(P,10),(.78,0,0)),'z',28),(0,0,.165)),(.17,.02,.008),.004),'dark'); clamp(m,25,'steel'); return m
def brake_wire():
    m=Model(yaw=30,pitch=14); rotor(m,'steel','dark',pat='drill'); clamp(m,150,'orange',30)
    F=lambda P: at(turn(P,'y',-30),(.5,-.35,.75)); m.add(lambda P: ext(F(P),sc(BOLT,2.0),.13,.03),'gold',.08); return m
def brake_carbon_red(): m=Model(yaw=34,pitch=14); rotor(m,'dark','gold',pat='slot',lift=.1,hr=.42); clamp(m,165); return m
def brake_classic():
    m=Model(yaw=30,pitch=14); rotor(m,'steel','orange',pat='drill',hr=.42); clamp(m,215,'gold',36,.55,1.2)
    return m
def brake_duct():
    m=Model(yaw=-20,pitch=14); D=lambda P: at(P,(.5,.42,-.35))/.95
    m.add(lambda P: cut(cyl(D(P),1,.1,.02),cyl(D(P),.2,1))*.95); m.add(lambda P: ring(at(D(P),(0,0,.1)),.9,.96,.01,.004)*.95,'dark'); m.add(lambda P: cyl(at(polar(D(P),14),(.76,0,.1)),.05,.01,.004)*.95,'dark',-.3); m.add(lambda P: cyl(at(D(P),(0,0,.1)),.42,.12,.04)*.95,'dark',.1)
    H=[(.5,.42,0),(.45,.3,.35),(.1,-.1,.5),(-.3,-.45,.5)]; m.add(lambda P: pipe(P,H,.25),'orange')
    for c in((.42,.25,.38),(.25,.07,.44),(.08,-.12,.5),(-.1,-.28,.5)): m.add(lambda P,c=c: torus(turn(turn(at(P,c),'z',45),'y',90),.25,.05),'orange',-.15)
    m.add(lambda P: cut(box(at(P,(-.72,-.72,.55)),(.62,.42,.34),.08),box(at(P,(-.72,-.72,.85)),(.5,.3,.3),.03))); m.add(lambda P: box(at(P,(-.72,-.72,.52)),(.52,.32,.03),.01),'dark',-.05)
    for y in(-.86,-.72,-.58): m.add(lambda P,y=y: box(at(P,(-.72,y,.8)),(.52,.025,.03),.01))
    return m
def clutch():
    m=Model(yaw=32,pitch=14); m.add(lambda P: cyl(P,1,.05,.02)); m.add(lambda P: cut(ring(at(P,(0,0,.08)),.58,.98,.07,.025),box(at(polar(P,10),(.8,0,.1)),(.3,.035,.2),.005)),'copper')
    dots(m,10,.79,.155,.055,'dark',-.1,math.pi/10)
    m.add(lambda P: cut(cyl(at(P,(0,0,.12)),.5,.1,.03),cyl(P,.14,1))); m.add(lambda P: rod(at(polar(P,4,.78),(.33,0,.22)),(0,-.1,0),(0,.1,0),.1),'orange'); m.add(lambda P: ring(at(P,(0,0,.2)),.11,.21,.1,.03))
    return m
def exhaust():
    m=Model(yaw=-20,pitch=16); m.add(lambda P: pipe(P,[(-1.1,1,0),(-1.1,.3,0)]+arc((-.65,.2,0),.45,180,290,9)+[(-.1,-.1,0)],.17)); m.add(lambda P: cyl(Y_(at(P,(-1.1,1.0,0))),.33,.07,.03),'orange')
    Q=lambda P: X_(turn(at(P,(.45,.25,0)),'z',40)); m.add(lambda P: cyl(Q(P),.42,.68,.08))
    for z in(-.5,.5): m.add(lambda P,z=z: torus(at(Q(P),(0,0,z)),.42,.04),'dark',.1)
    m.add(lambda P: cut(cyl(at(Q(P),(0,0,.82)),.2,.2,.03),cyl(at(Q(P),(0,0,1.0)),.14,.16)),'gold'); m.add(lambda P: cut(cyl(at(Q(P),(0,0,-.82)),.2,.2,.03),cyl(at(Q(P),(0,0,-1)),.14,.16)),'gold'); m.add(lambda P: box(at(turn(at(P,(.45,.25,0)),'z',40),(0,0,.42)),(.24,.15,.03),.02),'orange')
    for y in(.1,.45,.75): m.add(lambda P,y=y: torus(Y_(at(P,(-1.1,y,0))),.17,.025),'steel',-.2)
    Q2=lambda P: turn(at(P,(.45,.25,0)),'z',40)
    for x in(-.35,.35):
        for y in(-.1,.1): m.add(lambda P,x=x,y=y: cyl(at(Q2(P),(x,y,.41)),.035,.03,.01),'dark')
    m.add(lambda P: cyl(at(polar(Y_(at(P,(-1.1,1.07,0))),3,.4),(.26,0,0)),.05,.03,.01),'dark')
    m.add(lambda P: box(at(Q2(P),(0,0,.45)),(.16,.03,.015),.005),'steel',.2)
    return m
def axle():
    m=Model(yaw=-38,pitch=20,roll=12); m.add(lambda P: cyl(X_(P),.11,1.6,.03))
    for s in(-1,1):
        m.add(lambda P,s=s: cut(cyl(X_(at(P,(s*1.2,0,0))),.56,.07,.03),cyl(at(polar(X_(at(P,(s*1.2,0,0))),5),(.38,0,0)),.06,1))); m.add(lambda P,s=s: cyl(X_(at(P,(s*1.0,0,0))),.25,.16,.04)); m.add(lambda P,s=s: cyl(X_(at(P,(s*.62,0,0))),.3,.11,.04),'orange')
    m.add(lambda P: cog(X_(at(P,(.1,0,0))),.78,22,.05,5,.1,.1),'dark',.15)
    for s in(-1,1): m.add(lambda P,s=s: cyl(X_(at(P,(s*1.45,0,0))),.17,.05,.02),'gold')
    for s in(-1,1): m.add(lambda P,s=s: cyl(at(polar(X_(at(P,(s*.62,0,0))),6),(.3,0,0)),.05,.07,.01),'dark')
    for x in(-.35,.45): m.add(lambda P,x=x: torus(X_(at(P,(x,0,0))),.11,.03),'dark')
    return m
def wheel(m,w=.38,rim=.6,rmat='steel',spokes=10,stripe=None,tread='',c=(0,0,0),s=1.,hub='orange',tl=.06):
    T=lambda P: at(P,c)/s; A=lambda f,mat='steel',l=0.: m.add(lambda P: f(T(P))*s,mat,l)
    def body(P):
        q=hyp(P[...,0],P[...,1]); d=slab(np.abs(q-(1.04+rim-.04)/2)-(1.04-rim+.04)/2,P[...,2],w,.13)
        if tread:
            for z in((-.33*w,.33*w) if w<.5 else (-.5*w,0,.5*w)): d=mx(d,-(hyp(q-1.05,P[...,2]-z)-.055))
        if tread=='block': G=polar(turn(P,'z',0),22); d=mx(d,-(mx(np.abs(G[...,1]+G[...,2]*.25)-.025,.97-q)))
        return d
    A(body,'dark',tl); z=w-.12
    if stripe: A(lambda P: ring(at(P,(0,0,w-.005)),rim+.16,rim+.235,.015,.006),stripe,.1)
    A(lambda P: ring(at(P,(0,0,z)),rim-.1,rim+.01,.14,.03),rmat); A(lambda P: cyl(at(P,(0,0,-.1)),rim-.04,.05),'dark',-.1)
    if spokes: A(lambda P: box(at(polar(P,spokes),(rim*.5,0,z)),(rim*.45,min(.3*rim*6.28/spokes/2,.075),.06),.02),rmat)
    else: A(lambda P: cyl(at(P,(0,0,z-.02)),rim-.08,.07,.05),rmat); A(lambda P: cyl(at(polar(P,5),(rim*.58,0,z+.06)),.05,.03,.01),'dark')
    A(lambda P: torus(at(P,(0,0,w-.03)),1.0,.035),'dark',.16)
    if not stripe: A(lambda P: torus(at(P,(0,0,w-.005)),rim+.15,.035),'dark',.16)
    if not tread:
        for zz in(-.45*w,.45*w): A(lambda P,zz=zz: torus(at(P,(0,0,zz)),1.03,.03),'dark',.16)
    A(lambda P: ring(at(P,(0,0,z+.1)),rim-.05,rim-.005,.06,.01),rmat,.12)
    A(lambda P: cyl(at(P,(0,0,z+.04)),rim*.26,.09,.03)); A(lambda P: cyl(at(P,(0,0,z+.12)),rim*.15,.06,.02),hub)
def tyre_scrap():
    m=Model(yaw=24,pitch=12)
    def flat(P):
        k=np.clip((-.15-P[...,1])/.6,0,1); Q=np.stack([P[...,0]/(1+.24*k),P[...,1],P[...,2]/(1+.3*k)],-1); q=hyp(Q[...,0],Q[...,1])
        return mx(slab(np.abs(q-.78)-.28,Q[...,2],.36,.13),-.74-P[...,1])*.75
    m.add(flat,'dark',.12); R=lambda P: at(P,(0,-.08,0))
    m.add(lambda P: ring(at(R(P),(0,0,.24)),.43,.55,.14,.03)); m.add(lambda P: cyl(at(R(P),(0,0,.05)),.5,.05),'dark',-.1); m.add(lambda P: box(at(polar(R(P),5,.3),(.25,0,.24)),(.24,.07,.06),.02),'copper',.1); m.add(lambda P: cyl(at(R(P),(0,0,.28)),.15,.09,.03))
    N=lambda P: turn(at(P,(.68,.82,.2)),'z',-40); m.add(lambda P: rod(N(P),(0,-.25,0),(0,.42,0),.065)); m.add(lambda P: cyl(Y_(at(N(P),(0,.46,0))),.19,.05,.02),'orange')
    for p in([(-.62,.32,.37),(-.75,.42,.37),(-.72,.58,.36),(-.84,.64,.28)],[(-.1,.68,.37),(-.16,.8,.37),(-.04,.93,.3)]): m.add(lambda P,p=p: pipe(P,p,.035),'dark',-.5)
    return m
def tyre_rental():
    m=Model(yaw=-40,pitch=16); wheel(m,.5,.42,'steel',5,tread='block',hub='gold')
    for z in(-.16,.16): m.add(lambda P,z=z: torus(at(P,(0,0,z)),1.03,.02),'dark',-.15)
    return m
def tyre_soft(): m=Model(yaw=-42,pitch=14); wheel(m,.66,.42,'steel',0,'orange'); return m
def tyre_track(): m=Model(yaw=40,pitch=14); wheel(m,.42,.6,'gold',5,tread='g'); return m
def tyre_gt(): m=Model(yaw=24,pitch=10); wheel(m,.4,.62,'steel',10,'gold'); return m
def tyre_formula():
    m=Model(yaw=0,pitch=32)
    for y in(-.5,.5): m.add(lambda P,y=y: slab(np.abs(hyp(P[...,0],P[...,2])-.79)-.29,P[...,1]-y,.46,.16),'dark',.08); m.add(lambda P,y=y: torus(Y_(at(P,(0,y+.455,0))),.84,.03),'gold',.1)
    m.add(lambda P: torus(Y_(at(P,(0,.8,0))),.5,.06)); m.add(lambda P: cyl(Y_(at(P,(0,.1,0))),.5,.05),'dark',-.15)
    for y in(-.5,.5):
        for dy in(-.3,.3): m.add(lambda P,y=y,dy=dy: torus(Y_(at(P,(0,y+dy,0))),1.075,.016),'dark',.22)
    m.add(lambda P: box(at(polar(Y_(at(P,(0,.72,0))),8),(.27,0,0)),(.22,.035,.05),.02))
    m.add(lambda P: cyl(Y_(at(P,(0,.75,0))),.13,.09,.03),'orange')
    return m
def tyre_wide(): m=Model(yaw=-64,pitch=16); wheel(m,.95,.5,'gold',6,'gold'); return m
def tyre_race():
    m=Model(yaw=30,pitch=12); wheel(m,.38,.58,'steel',5,'gold',c=(-.25,.25,-.3))
    G=lambda P: turn(turn(at(P,(.5,-.5,.75)),'y',-30),'z',10)/1.25; A=lambda f,mat='steel',l=0.: m.add(lambda P: f(G(P))*1.25,mat,l)
    A(lambda P: cyl(X_(at(P,(.1,0,0))),.27,.45,.08),'orange'); A(lambda P: cyl(X_(at(P,(-.45,0,0))),.2,.14,.04)); A(lambda P: cyl(X_(at(P,(-.7,0,0))),.13,.16,.03)); A(lambda P: box(turn(at(P,(.3,-.48,0)),'z',12),(.15,.36,.14),.06),'dark',.12); A(lambda P: cyl(X_(at(P,(.58,0,0))),.21,.06,.03)); return m
def tyre_endurance():
    m=Model(yaw=34,pitch=12); wheel(m,.38,.58,'steel',8,'gold',c=(-.3,.25,-.25)); C=lambda P: turn(at(P,(.62,-.55,.7)),'y',-24); m.add(lambda P: cyl(C(P),.58,.12,.05),'orange'); m.add(lambda P: cyl(at(C(P),(0,0,.1)),.46,.05,.02),'steel',.3); m.add(lambda P: pipe(C(P),[(0,.3,.17),(0,0,.17),(.2,-.08,.17)],.035),'dark',-.1); return m
def tyre_racing(): m=Model(yaw=-26,pitch=10); wheel(m,.44,.68,'orange',0,'orange',hub='gold'); return m
