import numpy as np, math, os
from PIL import Image, ImageDraw
N=int(os.environ.get('ICON_N','48'))
INK=(33,33,62)
STEEL=[(58,72,108),(88,112,158),(124,160,208),(161,199,238),(200,224,244),(248,252,255)]
DARK=[(24,28,46),(36,44,62),(50,63,82),(70,84,106),(98,114,138),(140,158,182)]
ORANGE=[(122,34,44),(176,50,36),(222,78,34),(240,104,44),(255,150,84),(255,206,150)]
COPPER=[(84,44,40),(122,66,48),(160,92,58),(192,122,76),(218,158,106),(242,200,150)]
RED=[(104,20,42),(150,28,44),(196,38,44),(226,54,50),(246,104,84),(255,176,150)]
GOLD=[(128,66,24),(180,100,24),(226,146,30),(250,190,50),(255,220,110),(255,246,196)]
Y,X=np.mgrid[0:N,0:N].astype(float); X+=.5; Y+=.5
LX,LY=-.55,-.83
class Icon:
    def __init__(s): s.a=np.zeros((N,N,4),np.uint8)
    def put(s,m,v,ramp,ink=True):
        """m: bool mask, v: 0..1 brightness, ramp: 6 colours. Draws an ink ring outside the mask first."""
        if ink:
            p=np.pad(m,1); r=(p[:-2,1:-1]|p[2:,1:-1]|p[1:-1,:-2]|p[1:-1,2:])&~m
            s.a[r]=INK+(255,)
        k=np.clip((np.broadcast_to(v,(N,N))*6).astype(int),0,5); c=np.array(ramp,np.uint8)[k]
        s.a[m,:3]=c[m]; s.a[m,3]=255
    def bevel(s,m,base,ramp,ink=True,hi=.3,lo=.25):
        p=np.pad(m,1); v=np.full((N,N),float(base)); v=v+(24-Y)*.004
        v[m&~(p[:-2,1:-1]&p[1:-1,:-2])]+=hi; v[m&~(p[2:,1:-1]&p[1:-1,2:])]-=lo
        s.put(m,np.clip(v,0,.99),ramp,ink)
    def px(s,pts,c):
        for x,y in pts: s.a[y,x]=tuple(c)+(255,)
    def img(s): return Image.fromarray(s.a,'RGBA')
def poly(pts):
    im=Image.new('L',(N*8,N*8)); ImageDraw.Draw(im).polygon([(x*8,y*8) for x,y in pts],fill=255)
    return np.asarray(im.resize((N,N),Image.BOX))>127
def ell(cx,cy,rx,ry=None): ry=ry or rx; return ((X-cx)/rx)**2+((Y-cy)/ry)**2<=1
def rect(x0,y0,x1,y1): return (X>x0)&(X<x1)&(Y>y0)&(Y<y1)
def curve(pts,n=40):
    out=[]; P=[pts[0]]+list(pts)+[pts[-1]]
    for i in range(1,len(P)-2):
        for t in np.linspace(0,1,n,endpoint=False):
            a,b,c,d=(np.array(P[i+k],float) for k in(-1,0,1,2))
            out.append(.5*((2*b)+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
    return np.array(out+[np.array(pts[-1],float)])
def tube(path,r,taper=None):
    """Rounded metal tube. r is one radius, or a list spread along the path."""
    path=np.array(path,float); n=len(path)
    R=np.full(n,float(r)) if np.isscalar(r) else np.interp(np.linspace(0,1,n),np.linspace(0,1,len(r)),r)
    dx=X[...,None]-path[:,0]; dy=Y[...,None]-path[:,1]; q=np.hypot(dx,dy)/R; i=q.argmin(-1)
    g=np.take_along_axis
    d=g(q,i[...,None],-1)[...,0]; nx=g(dx,i[...,None],-1)[...,0]/R[i]; ny=g(dy,i[...,None],-1)[...,0]/R[i]
    v=.42+.42*(nx*LX+ny*LY)+.22*np.sqrt(np.clip(1-d*d,0,1)); return d<=1,np.clip(v,0,.99)
def line(a,b,n=60): return [(a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t) for t in np.linspace(0,1,n)]
