"""Small solid models, lit from the top left and turned into pixel icons."""
import numpy as np, math
from PIL import Image
N=48; SS=4
INK=np.array((30,35,69.))
RAMPS=dict(steel=[(52,66,104),(84,106,146),(112,144,190),(138,173,216),(160,198,235),(190,216,238),(216,231,243),(246,251,254)],
 orange=[(112,40,52),(164,54,56),(200,74,54),(228,90,48),(239,106,54),(246,128,72),(250,158,98),(255,198,150)],
 gold=[(140,72,36),(192,106,42),(224,138,50),(240,166,58),(250,196,74),(253,217,100),(254,232,140),(255,246,200)],
 dark=[(20,26,46),(30,39,62),(42,54,77),(53,68,90),(66,84,110),(84,103,128),(106,125,150),(140,158,182)],
 copper=[(84,44,48),(120,66,56),(154,90,66),(182,114,80),(204,140,100),(222,166,124),(236,192,154),(248,220,190)])
L=np.array([-.5,.72,.62]); L/=np.linalg.norm(L)
hyp=np.hypot; mx=np.maximum; mn=np.minimum
def rot(ax,deg):
    c,s=math.cos(math.radians(deg)),math.sin(math.radians(deg))
    return np.array({'x':[[1,0,0],[0,c,-s],[0,s,c]],'y':[[c,0,s],[0,1,0],[-s,0,c]],'z':[[c,-s,0],[s,c,0],[0,0,1]]}[ax])
def at(P,t): return P-np.array(t,float)
def turn(P,ax,deg): return P@rot(ax,deg)
def slab(d2,z,h,r=.03):
    a,b=d2+r,np.abs(z)-h+r; return mn(mx(a,b),0)+hyp(mx(a,0),mx(b,0))-r
def cyl(P,r,h,rd=.03): return slab(hyp(P[...,0],P[...,1])-r,P[...,2],h,rd)
def ring(P,r0,r1,h,rd=.03): q=hyp(P[...,0],P[...,1]); return slab(np.abs(q-(r0+r1)/2)-(r1-r0)/2,P[...,2],h,rd)
def box(P,b,rd=.04):
    q=np.abs(P)-np.array(b)+rd; return np.linalg.norm(mx(q,0),axis=-1)+mn(q.max(-1),0)-rd
def torus(P,R,r): return hyp(hyp(P[...,0],P[...,1])-R,P[...,2])-r
def rod(P,a,b,r):
    a,b=np.array(a,float),np.array(b,float); u=b-a; t=np.clip(((P-a)@u)/max(u@u,1e-9),0,1); return np.linalg.norm(P-a-t[...,None]*u,axis=-1)-r
def pipe(P,pts,r):
    d=None; rr=np.linspace(0,1,len(pts)-1)
    for i,(a,b) in enumerate(zip(pts,pts[1:])):
        e=rod(P,a,b,r if np.isscalar(r) else float(np.interp(rr[i],np.linspace(0,1,len(r)),r))); d=e if d is None else mn(d,e)
    return d
def arc(c,R,a0,a1,n=14,plane='xy'):
    o=[]
    for a in np.linspace(math.radians(a0),math.radians(a1),n):
        u,v=R*math.cos(a),R*math.sin(a); o.append((c[0]+u,c[1]+v,c[2]) if plane=='xy' else (c[0]+u,c[1],c[2]+v))
    return o
def polar(P,n,off=0.):
    a=np.arctan2(P[...,1],P[...,0])-off; w=2*math.pi/n; a=(a+w/2)%w-w/2; q=hyp(P[...,0],P[...,1]); return np.stack([q*np.cos(a),q*np.sin(a),P[...,2]],-1)
def cut(a,b): return mx(a,-b)
def cog(P,r,teeth,h,spokes=0,depth=.16,bore=.12):
    q=polar(P,teeth); t=mx(np.abs(q[...,0]-r*(1-depth/2))-r*depth*.75,np.abs(q[...,1])-r*(.95-(q[...,0]/r)*.28)*2.5/teeth)
    d=mn(hyp(P[...,0],P[...,1])-r*(1-depth),t)
    if spokes:
        s=polar(P,spokes); R=s[...,0]; hole=mx(np.abs(hyp(s[...,0],s[...,1])-r*.53)-r*.19,-(0*R)+r*.085-np.abs(polar(P,spokes)[...,1])) ; d=mx(d,-hole)
    d=mx(d,bore*r-hyp(P[...,0],P[...,1])); return slab(d,P[...,2],h,.025)
class Model:
    def __init__(s,yaw=0,pitch=0,roll=0): s.p=[]; s.M=rot('z',roll)@rot('x',pitch)@rot('y',yaw)
    def add(s,f,mat='steel',lift=0.): s.p.append((f,mat,lift)); return s
    def dist(s,V,ids=False):
        P=V@s.M; D=np.stack([f(P) for f,_,_ in s.p]); return (D.min(0),D.argmin(0)) if ids else D.min(0)
    def march(s,X,Y,steps=90):
        V=np.stack([X,Y,np.full_like(X,2.6)],-1); t=np.zeros(len(X)); live=np.ones(len(X),bool)
        for _ in range(steps):
            i=np.flatnonzero(live)
            if not len(i): break
            d=s.dist(V[i]); V[i,2]-=d*.85; live[i]=(d>.002)&(V[i,2]>-2.6)
        d,k=s.dist(V,True); return V,(d<.02)&(V[:,2]>-2.55),k
    def render(s):
        g=np.linspace(-2.2,2.2,90); X,Y=np.meshgrid(g,g); _,h,_=s.march(X.ravel(),Y.ravel(),50); h=h.reshape(X.shape); xs,ys=X[h],Y[h]
        cx,cy=(xs.min()+xs.max())/2,(ys.min()+ys.max())/2; half=max(np.ptp(xs),np.ptp(ys))/2+.05; px=half*2/(N-3); n=N*SS
        u=(np.arange(n)+.5)/SS-N/2; X,Y=np.meshgrid(cx+u*px,cy-u*px); V,hit,k=s.march(X.ravel(),Y.ravel())
        e=.004; G=np.stack([s.dist(V+e*np.eye(3)[i])-s.dist(V-e*np.eye(3)[i]) for i in range(3)],-1); nrm=G/np.maximum(np.linalg.norm(G,axis=-1,keepdims=True),1e-9)
        ao=np.ones(len(V)); 
        for a in(.05,.12,.24): ao-=np.clip(a-s.dist(V+nrm*a),0,a)/a*.3
        sh=np.ones(len(V)); t=.05
        for _ in range(14): d=s.dist(V+nrm*.02+L*t); sh=mn(sh,np.clip(.5+9*d/t,0,1)); t+=.085
        dif=np.clip(nrm@L,0,1); H=L+np.array([0,0,1.]); H/=np.linalg.norm(H); spec=np.clip(nrm@H,0,1)**28
        up=nrm[:,1]*.75-nrm[:,0]*.55; sky=np.clip((up-.15)/.5,0,1); sky=sky*sky*(3-2*sky)
        v=(.20+.16*(nrm[:,1]*.5+.5)+.13*nrm[:,2].clip(0))*np.clip(ao,.2,1)+.46*dif*(.35+.65*sh)*np.clip(ao,.45,1)+.16*sky*sh+.28*spec*sh+.05*(V[:,1]-V[:,0])/max(half,.1)
        v=np.clip(v+np.array([p[2] for p in s.p])[k],0,.999); col=np.zeros((len(v),3)); mats=np.array([p[1] for p in s.p])[k]
        for m,r in RAMPS.items():
            sel=mats==m; r=np.array(r,float); f=v*(len(r)-1); i=f.astype(int).clip(0,len(r)-2); w=(f-i)[:,None]; col[sel]=(r[i]*(1-w)+r[i+1]*w)[sel]
        blk=lambda a:a.reshape(N,SS,N,SS).swapaxes(1,2).reshape(N,N,SS*SS)
        hb=blk(hit); cover=np.maximum(hb.sum(-1),1); mask=hb.mean(-1)>=.5; kb=blk(np.where(hit,k,-1))
        out=np.zeros((N,N,4)); out[...,:3]=np.stack([(blk(col[:,i])*hb).sum(-1)/cover for i in range(3)],-1); out[mask,3]=255
        kid=np.stack([(kb==i).sum(-1) for i in range(len(s.p))]).argmax(0); own=kb==kid[...,None]; cnt=np.maximum(own.sum(-1),1)
        z=(blk(V[:,2])*own).sum(-1)/cnt; nb=np.stack([(blk(nrm[:,i])*own).sum(-1)/cnt for i in range(3)],-1)
        around=[(dy,dx) for dy in(-1,0,1) for dx in(-1,0,1)]; same=sum((np.roll(kid,o,(0,1))==kid)&np.roll(mask,o,(0,1)) for o in around)
        zz=np.where(mask,z,-9); line=np.zeros((N,N))
        for o in((0,1),(0,-1),(1,0),(-1,0)):
            oz,ok,on,big=(np.roll(x,o,(0,1)) for x in(zz,kid,nb,same)); mm=mask&np.roll(mask,o,(0,1))&(same>=5)&(big>=5); step=oz-zz; slope=px*2.2*np.hypot(nb[...,0],nb[...,1])/np.maximum(nb[...,2],.25)
            line=np.maximum(line,np.where(mm&(step>slope+.06),.9,0)); line=np.maximum(line,np.where(mm&(ok!=kid)&(step>=0),.6,0))
        near=sum(np.roll(line>0,o,(0,1)) for o in around); line[near<3]=0
        up=np.roll(~mask,1,0)|np.roll(~mask,1,1); dn=np.roll(~mask,-1,0)|np.roll(~mask,-1,1); rim=np.where(mask&up&~dn,.25,np.where(mask&dn&~up,-.12,0.))[...,None]; c=out[...,:3]
        c=np.where(rim>0,c+(255-c)*rim*c.mean(-1,keepdims=True)/255,c*(1+rim)); c=c*(1-line[...,None])+INK*line[...,None]
        lum=c@[.3,.59,.11]; ring8=np.stack([np.roll(lum,o,(0,1)) for o in around if o!=(0,0)]); inner=mask&(sum(np.roll(mask,o,(0,1)) for o in around)==9)
        speck=inner&(np.abs(ring8-lum).min(0)>16); mean8=np.stack([np.roll(c,o,(0,1)) for o in around if o!=(0,0)]).mean(0); c[speck]=mean8[speck]
        out[...,:3]=c; out=out.clip(0,255).round().astype(np.uint8)
        p=np.pad(mask,1); edge=(p[:-2,1:-1]|p[2:,1:-1]|p[1:-1,:-2]|p[1:-1,2:])&~mask; out[edge]=tuple(INK.astype(int))+(255,)
        return Image.fromarray(out,'RGBA')

def poly2(P,pts,ax=(0,1)):
    x,y=P[...,ax[0]],P[...,ax[1]]; n=len(pts); d=np.full(x.shape,1e9); s=np.ones(x.shape)
    for i in range(n):
        ax_,ay=pts[i]; bx,by=pts[i-1]; ex,ey=bx-ax_,by-ay; wx,wy=x-ax_,y-ay; t=np.clip((wx*ex+wy*ey)/(ex*ex+ey*ey),0,1)
        d=mn(d,(wx-ex*t)**2+(wy-ey*t)**2); c1=y>=ay; c2=y<by; c3=ex*wy>ey*wx; s=np.where((c1&c2&c3)|(~c1&~c2&~c3),-s,s)
    return s*np.sqrt(d)
def ext(P,pts,h,r=.04): return slab(poly2(P,pts),P[...,2],h,r)
def sector(P,r0,r1,half,h,r=.04,mid=90):
    Q=turn(P,'z',mid-90); a=math.radians(half); q=hyp(Q[...,0],Q[...,1]); return slab(mx(np.abs(q-(r0+r1)/2)-(r1-r0)/2,np.abs(Q[...,0])*math.cos(a)-Q[...,1]*math.sin(a)),Q[...,2],h,r)
def cone(P,r0,r1,h,rd=.03):
    z=P[...,2]; return slab((hyp(P[...,0],P[...,1])-(r0+(r1-r0)*np.clip((z+h)/(2*h),0,1)))*.85,z,h,rd)
def ball(P,c,r): return np.linalg.norm(P-np.array(c,float),axis=-1)-r
def egg(P,c,s): q=(P-np.array(c,float))/np.array(s,float); k=np.linalg.norm(q,axis=-1); return (k-1)*min(s)
def X_(P): return turn(P,'y',90)
def Y_(P): return turn(P,'x',90)
BOLT=[(.12,.5),(-.3,-.06),(-.04,-.06),(-.16,-.5),(.3,.1),(.04,.1),(.26,.5)]
def sc(pts,k,x=0,y=0): return [(a*k+x,b*k+y) for a,b in pts]
def drop(P,c,s): Q=at(P,c)/s; y=Q[...,1]; return (np.sqrt(Q[...,0]**2+Q[...,2]**2+np.where(y>0,y*.55,y)**2)-.5+np.clip(y,0,1)*.28)*s*.7

def dots(m,n,r,z,size,mat='steel',lift=0.,off=0.,h=.03): m.add(lambda P: cyl(at(polar(P,n,off),(r,0,z)),size,h,.012),mat,lift)
def letters(m,r,z,spans,mat='steel',lift=-.05,w=.035,T=lambda P:P,s=1.):
    for mid,half in spans: m.add(lambda P,mid=mid,half=half: mx(sector(T(P),r-w,r+w,half,1,.005,mid),np.abs(T(P)[...,2]-z)-.012)*s,mat,lift)
