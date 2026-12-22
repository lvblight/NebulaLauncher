"""Zenix yacht (original model). blender -b -P yacht.py -- level(0..2) out.glb [render_prefix]
Vehicle axes: X right, Y forward (bow), Z up, water line z=0. The loader turns glTF +Z into forward."""
import bpy,sys,math,struct,os
import numpy as np
a=sys.argv[sys.argv.index('--')+1:]; LV=int(a[0]); OUT=a[1]; REN=a[2] if len(a)>2 else None
Q=[1,.6,.36][LV]; seg=lambda n: max(6,int(round(n*Q)))
# ---- decks shared with the menu (y0,y1,half width,z) -----------------------------------------------------------------
D=[(-36,-20,5.9,.9),(-24,31,6.1,3.4),(-19,9,5.7,6.4),(-14,5,5.5,9.4),(-4.5,1.5,4.2,12.2)]
RAMPS=[(-29,-24,4.9,.9,3.4),(-29,-24,-4.9,.9,3.4),(-24,-19,3.9,3.4,6.4),(-19,-14,-3.7,6.4,9.4),(-9.1,-4.5,4.7,9.4,12.2)]  # y0,y1,x centre,z0,z1 (1.2 m wide)
POOL=(-2.6,2.6,-34,-28); PADS=[(0,21,5.2,3.4),(-1.0,-9.4,3.9,9.4)]
# ---- atlas: 4x4 cells of 256 px --------------------------------------------------------------------------------------
N=1024; C=256; rng=np.random.default_rng(5); T=np.ones((N,N,4),np.float32)
NAMES='teak white silver glass warm led black navy gold cream carpet marble water pad wood lamp'.split()
COL=dict(teak='#a5794f',white='#eef0f2',silver='#a9b2ba',glass='#0d1820',warm='#ffc27a',led='#36a8ff',black='#15171a',navy='#1c2c47',gold='#c79c4b',cream='#e3d9c6',carpet='#6b5846',marble='#e9e6e0',water='#2fa3c8',pad='#4a5057',wood='#5a3820',lamp='#fff1d2')
h=lambda s: np.array([int(s[i:i+2],16)/255 for i in(1,3,5)],np.float32)
yy,xx=np.mgrid[0:C,0:C]
for i,n in enumerate(NAMES):
    t=np.ones((C,C,3),np.float32)*h(COL[n]); g=rng.random((C,C,1)).astype(np.float32)
    if n in('teak','wood'):
        w=32; k=xx//w; t*=(.86+.28*rng.random(C//w+1)[k])[...,None]; t*=(1+.10*np.sin(yy*.11+k*2.3+3*np.sin(yy*.02+k)))[...,None]; t[(xx%w)<2]=h('#241a12' if n=='teak' else '#3a2415')
    elif n=='marble': v=np.abs(np.sin(xx*.03+4*np.sin(yy*.017)+2*np.sin(xx*.05+yy*.04))); t*=(1-.22*(v<.06)-.05*v)[...,None]
    elif n=='carpet': t*=(.88+.24*g)
    elif n=='water': t*=(1+.18*np.sin(xx*.12+2*np.sin(yy*.09))*np.sin(yy*.13+xx*.03))[...,None]
    elif n=='warm': t*=(1-.35*(yy/C))[...,None]
    elif n=='pad': t*=(.94+.12*g)
    else: t*=(.985+.03*g)
    r,c=divmod(i,4); T[r*C:r*C+C,c*C:c*C+C,:3]=np.clip(t,0,1)
V=[];F=[];U=[];S=[]
def quad(p,cell,uv=None,flip=False,smooth=False):
    r,c=divmod(NAMES.index(cell),4); m=.03; b=len(V); p=[tuple(x) for x in p]
    if uv is None: uv=((0,0),(1,0),(1,1),(0,1))[:len(p)] if len(p)<=4 else [(.5+.45*math.cos(2*math.pi*k/len(p)),.5+.45*math.sin(2*math.pi*k/len(p))) for k in range(len(p))]
    if flip: p=p[::-1]; uv=uv[::-1]
    V.extend(p); F.append(tuple(range(b,b+len(p)))); S.append(smooth); U.append([((c+m+(1-2*m)*u)/4,(r+m+(1-2*m)*v)/4) for u,v in uv])
def box(x0,x1,y0,y1,z0,z1,cell,top=None,skip=''):
    P=lambda i,j,k:((x0,x1)[i],(y0,y1)[j],(z0,z1)[k])
    for n,q in dict(b=[(0,1,0),(1,1,0),(1,0,0),(0,0,0)],t=[(0,0,1),(1,0,1),(1,1,1),(0,1,1)],s=[(0,0,0),(1,0,0),(1,0,1),(0,0,1)],n=[(1,1,0),(0,1,0),(0,1,1),(1,1,1)],w=[(0,1,0),(0,0,0),(0,0,1),(0,1,1)],e=[(1,0,0),(1,1,0),(1,1,1),(1,0,1)]).items():
        if n not in skip: quad([P(*v) for v in q],top if(n=='t' and top) else cell)
def cyl(x,y,z0,z1,r,cell,n=16,r1=None,cap=True):
    n=seg(n); r1=r if r1 is None else r1; ring=lambda R,z:[(x+R*math.cos(2*math.pi*k/n),y+R*math.sin(2*math.pi*k/n),z) for k in range(n)]
    A,B=ring(r,z0),ring(r1,z1)
    for k in range(n): quad([A[k],A[(k+1)%n],B[(k+1)%n],B[k]],cell,smooth=True)
    if cap and r1>.01: quad(B,cell)
def dome(x,y,z,r,cell):
    n,m=seg(16),seg(8)
    P=lambda i,j:(x+r*math.cos(2*math.pi*i/n)*math.cos(-.5+(math.pi/2+.5)*j/m),y+r*math.sin(2*math.pi*i/n)*math.cos(-.5+(math.pi/2+.5)*j/m),z+r*math.sin(-.5+(math.pi/2+.5)*j/m))
    for i in range(n):
        for j in range(m): quad([P(i,j),P(i+1,j),P(i+1,j+1),P(i,j+1)][:4 if j<m-1 else 3],cell,smooth=True)
# ---- hull ------------------------------------------------------------------------------------------------------------
L0,L1=-36.,37.
def beam(y): t=max(0,(y-4)/(L1-4)); return 6.35*(1-t**2.3)**.9*(1-.06*max(0,(-20-y)/16)) if y<L1 else 0
def wl(y): t=max(0,(y-2)/(33.5-2)); return 6.0*(1-min(1,t)**1.9) if y<33.5 else 0
def sheer(y): return 1.15 if y<-29.5 else (1.15+(y+29.5)/5.5*2.35 if y<-24 else 3.5+1.35*max(0,(y-6)/31)**1.5)
ys=sorted(set(np.round(np.concatenate([np.linspace(-36,-24,seg(6)+1),np.linspace(-24,8,seg(9)+1),np.linspace(8,37,seg(20)+1)]),2)))
def side(y):
    b,w,s=beam(y),wl(y),sheer(y); keel=-1.7 if y<26 else -1.7+(y-26)*.17; r=lambda t:w+(b-w)*max(0,t)**1.5
    zs=[.0,.30,.62,max(.7,s*.55),s]; return [(0.,keel),(w*.86,-1.1 if y<29 else keel*.6)]+[(r(z/s),z) for z in zs]
def sx(y,z): # half width of the hull at a height
    p=side(y)
    for (x0,z0),(x1,z1) in zip(p,p[1:]):
        if z0<=z<=z1: return x0+(x1-x0)*(z-z0)/max(1e-6,z1-z0)
    return p[-1][0]
bands=['navy','navy','white','led','white','white']
for s in(1,-1):
    for y0,y1 in zip(ys,ys[1:]):
        A,B=side(y0),side(y1)
        for k in range(len(A)-1):
            if k==0 and y1<=-27.9 and y0>=-34.1: pass
            if k==0 and y0<-28 and y1>-34:  # the pool well stays open to the sea
                continue
            q=[(s*A[k][0],y0,A[k][1]),(s*B[k][0],y1,B[k][1]),(s*B[k+1][0],y1,B[k+1][1]),(s*A[k+1][0],y0,A[k+1][1])]
            quad(q,bands[k],flip=s<0,smooth=k!=3)
        # inner face of the bulwark
        zi=max(.9 if y0<-24 else 3.4,0); 
        quad([(s*(sx(y0,zi)-.18),y0,zi),(s*(max(0,sx(y1,zi)-.18)),y1,zi),(s*max(0,B[-1][0]-.18),y1,B[-1][1]),(s*max(0,A[-1][0]-.18),y0,A[-1][1])],'white',flip=s>0)
        quad([(s*max(0,A[-1][0]-.18),y0,A[-1][1]),(s*max(0,B[-1][0]-.18),y1,B[-1][1]),(s*B[-1][0],y1,B[-1][1]),(s*A[-1][0],y0,A[-1][1])],'wood',flip=s>0)
    # hull windows: a lit row, and a long dark band above
    for y in np.arange(-18,26,2.2 if LV<2 else 4.4):
        w=1.25; z0,z1=1.35,2.15; e=.03; quad([(s*(sx(y,z0)+e),y,z0),(s*(sx(y+w,z0)+e),y+w,z0),(s*(sx(y+w,z1)+e),y+w,z1),(s*(sx(y,z1)+e),y,z1)],'warm' if int(y*3)%3 else 'glass',flip=s<0)
st=side(L0); quad([(-x,L0,z) for x,z in st[::-1]]+[(x,L0,z) for x,z in st[1:]],'white')
# ---- decks -----------------------------------------------------------------------------------------------------------
def width(i,y):
    y0,y1,w,z=D[i]
    if i==0: return min(w,beam(y)-.15)
    if i==1: return max(.05,min(w,beam(y)-.15))
    fa=2.2; ff=[0,0,7,6,3][i]; k=1
    if y<y0+fa: k=min(k,(1-((y0+fa-y)/fa)**2.6*.45))
    if y>y1-ff: k=min(k,(1-((y-y1+ff)/ff)**2)**.5*.62+.38)
    return w*k
def floor(i,z,y0,y1,cell,holes=(),down=False,ins=0,step=3.0):
    ny=max(2,int((y1-y0)/step*(1 if LV<2 else .6))); g=sorted(set([round(y0+(y1-y0)*k/ny,3) for k in range(ny+1)]+[v for hh in holes for v in(hh[2],hh[3]) if y0<v<y1]))
    for a_,b_ in zip(g,g[1:]):
        wa,wb=width(i,a_)-ins,width(i,b_)-ins; xs=[-1,-.5,0,.5,1] if LV<2 else [-1,0,1]
        hs=[hh for hh in holes if hh[2]<=a_+1e-3 and hh[3]>=b_-1e-3]
        if hs:
            hh=hs[0]; cuts=[(-wa,hh[0],-wb,hh[0]),(hh[1],wa,hh[1],wb)]
        else: cuts=[(xs[k]*wa,xs[k+1]*wa,xs[k]*wb,xs[k+1]*wb) for k in range(len(xs)-1)]
        for xa0,xa1,xb0,xb1 in cuts: quad([(xa0,a_,z),(xa1,a_,z),(xb1,b_,z),(xb0,b_,z)],cell,flip=down)
floor(0,.9,-36,-20,'teak',[POOL])
x0,x1,y0,y1=POOL
for q in([(x0,y0,-2.2),(x0,y1,-2.2),(x0,y1,.9),(x0,y0,.9)],[(x1,y1,-2.2),(x1,y0,-2.2),(x1,y0,.9),(x1,y1,.9)],[(x1,y0,-2.2),(x0,y0,-2.2),(x0,y0,.9),(x1,y0,.9)],[(x0,y1,-2.2),(x1,y1,-2.2),(x1,y1,.9),(x0,y1,.9)]): quad(q,'water')
for q in((x0-.3,x1+.3,y0-.3,y0),(x0-.3,x1+.3,y1,y1+.3),(x0-.3,x0,y0,y1),(x1,x1+.3,y0,y1)): box(*q,.9,.98,'marble',skip='b')
for q in((x0+.01,x0+.05,y0,y1),(x1-.05,x1-.01,y0,y1)): box(*q,.62,.72,'led')
floor(1,3.4,-24,33.5,'teak'); floor(1,3.05,-24,-20,'white',down=True)
box(-5.7,5.7,-20.2,-20,.9,3.1,'wood')
def slab(i,th=.38):
    y0,y1,w,z=D[i]; floor(i,z,y0,y1,'teak'); floor(i,z-th,y0,y1,'cream',down=True); g=np.linspace(y0,y1,seg(18)+1)
    for s in(1,-1):
        for a_,b_ in zip(g,g[1:]):
            A=s*width(i,a_);B=s*width(i,b_); quad([(A,a_,z-th),(B,b_,z-th),(B,b_,z+.05),(A,a_,z+.05)],'white',flip=s<0,smooth=True)
            quad([(A*.985,a_,z-th-.05),(B*.985,b_,z-th-.05),(B*.985,b_,z-th),(A*.985,a_,z-th)],'lamp',flip=s<0)
    for y,f in((y0,False),(y1,True)): W=width(i,y); quad([(-W,y,z-th),(W,y,z-th),(W,y,z+.05),(-W,y,z+.05)],'white',flip=f)
for i in(2,3,4): slab(i)
def rail(i,y0,y1,aft=True,gap=()):
    z=D[i][3]; step=1.6/Q; n=int((y1-y0)/step); g=[y0+(y1-y0)*k/n for k in range(n+1)]
    for s in(1,-1):
        for a_,b_ in zip(g,g[1:]):
            A,B=s*(width(i,a_)-.12),s*(width(i,b_)-.12)
            quad([(A,a_,z+1.02),(B,b_,z+1.02),(B+s*.06,b_,z+1.02),(A+s*.06,a_,z+1.02)],'silver',flip=s<0); quad([(A,a_,z+.95),(B,b_,z+.95),(B,b_,z+1.02),(A,a_,z+1.02)],'silver'); quad([(A,a_,z+.95),(B,b_,z+.95),(B,b_,z+1.02),(A,a_,z+1.02)],'silver',flip=True)
            box(A-.02,A+.02,a_-.02,a_+.02,z,z+1,'silver',skip='bt')
    if aft:
        W=width(i,y0)-.12; xs=np.arange(-W,W+.01,1.3/Q)
        for u,v in zip(xs,xs[1:]):
            if any(p-.75<(u+v)/2<p+.75 for p in gap): continue
            box(u,v,y0+.05,y0+.1,z+.96,z+1.02,'silver'); box(u,u+.04,y0+.05,y0+.09,z,z+.96,'silver',skip='bt')
rail(2,-19,-10,gap=(3.9,)); rail(3,-14,-3.5,gap=(-3.7,)); rail(4,-3.3,1.5,aft=False); LAND=(4.05,5.35,-4.5,-3.3)
box(*LAND,11.95,12.2,'teak'); box(3.4,4.1,-4.5,-3.3,12.19,12.202,'teak')  # the landing at the top of the bar's stairs
box(4.05,5.35,-3.36,-3.3,13.16,13.22,'silver'); box(5.29,5.35,-4.5,-3.3,13.16,13.22,'silver'); box(5.29,5.33,-3.34,-3.3,12.2,13.16,'silver',skip='bt'); box(5.29,5.33,-4.5,-4.46,12.2,13.16,'silver',skip='bt')
for u in np.arange(-3.4,3.4,1.3/Q): box(u,min(u+1.3/Q,3.4),-4.45,-4.4,13.16,13.22,'silver'); box(u,u+.04,-4.45,-4.41,12.2,13.16,'silver',skip='bt')
for q,s in((-1,0),(1,0)): pass
W=width(1,-24)-.12
for u in np.arange(-3.9,3.9,1.3/Q): box(u,u+1.3/Q,-23.95,-23.9,4.36,4.42,'silver'); box(u,u+.04,-23.95,-23.9,3.4,4.36,'silver',skip='bt')
for y0,y1,x,z0,z1 in RAMPS:
    n=int(round((z1-z0)/.2)); n=n if LV<2 else n//2
    for k in range(n):
        a_=y0+(y1-y0)*k/n; z=z0+(z1-z0)*(k+1)/n; box(x-.6,x+.6,a_,a_+(y1-y0)/n+.05,z-.09,z,'teak')
    for s in(-.62,.62): quad([(x+s,y0,z0-.05),(x+s,y1,z1-.25),(x+s,y1,z1),(x+s,y0,z0+.2)],'white'); quad([(x+s,y0,z0-.05),(x+s,y1,z1-.25),(x+s,y1,z1),(x+s,y0,z0+.2)],'white',flip=True)
# ---- cabins: open windows between posts, door aft -----------------------------------------------------------------------
def cabin(i,y0,y1,w,ztop,cell,rake=0,front=.55):
    z=D[i][3]; H=ztop-z; n=max(2,int((y1-y0)/2.6*max(Q,.6))); g=[y0+(y1-y0)*k/n for k in range(n+1)]; hw=lambda y:w*(1 if y<y1-4 else 1-(1-front)*((y-y1+4)/4)**2)
    floor_=[]
    for s in(1,-1):
        for a_,b_ in zip(g,g[1:]):
            A,B=s*hw(a_),s*hw(b_)
            for lo,hi,c in((0,.75,'white'),(H-.5,H,'white')):
                for off,fl in((0,s<0),(-.14*s,s>0)): quad([(A+off,a_,z+lo),(B+off,b_,z+lo),(B+off,b_,z+hi),(A+off,a_,z+hi)],c if off==0 else cell,flip=fl)
            quad([(A-.14*s,a_,z+.75),(B-.14*s,b_,z+.75),(B,b_,z+.75),(A,a_,z+.75)],'silver',flip=s>0)
            box(min(A,A-.16*s),max(A,A-.16*s),a_-.07,a_+.07,z+.75,z+H-.5,'black',skip='bt')
    W=hw(y0)
    for s in(1,-1): box(min(s*1.5,s*W),max(s*1.5,s*W),y0-.08,y0+.08,z,z+.75,'white'); box(s*1.5-.08,s*1.5+.08,y0-.08,y0+.08,z+.75,z+H,'black')
    box(-W,W,y0-.08,y0+.08,z+H-.5,z+H,'white')
    W=hw(y1); box(-W,W,y1-.1,y1+.1,z,z+1.0,'white'); box(-W,W,y1-.1,y1+.1,z+H-.5,z+H,'white')
    for k in range(5): x=-W+2*W*k/4; box(x-.06,x+.06,y1-.1,y1+.1,z+1,z+H-.5,'black')
    # floor and ceiling lights
    for a_,b_ in zip(g,g[1:]):
        A,B=hw(a_)-.15,hw(b_)-.15; quad([(-A,a_,z+.02),(A,a_,z+.02),(B,b_,z+.02),(-B,b_,z+.02)],cell2); 
        for x in(-2,2): quad([(x-.12,a_+.4,z+H-.02),(x+.12,a_+.4,z+H-.02),(x+.12,b_-.4,z+H-.02),(x-.12,b_-.4,z+H-.02)],'lamp',flip=True)
cell2='marble'; cabin(1,-15,9,5.0,6.02,'cream')
cell2='carpet'; cabin(2,-9,6,4.5,9.02,'wood')
cell2='carpet'; cabin(3,-3,3.5,3.9,11.82,'cream')
def sofa(x0,x1,y0,y1,z,back='w',c='cream'):
    box(x0,x1,y0,y1,z,z+.42,c); t=.22
    b=dict(w=(x0,x0+t,y0,y1),e=(x1-t,x1,y0,y1),s=(x0,x1,y0,y0+t),n=(x0,x1,y1-t,y1))[back]; box(*b,z+.42,z+.85,c)
def table(x,y,z,w,l,c='wood',hh=.72): box(x-w/2,x+w/2,y-l/2,y+l/2,z+hh-.06,z+hh,c); box(x-w*.2,x+w*.2,y-l*.2,y+l*.2,z,z+hh-.06,'gold')
def chair(x,y,z,s=1): box(x-.25,x+.25,y-.25,y+.25,z,z+.45,'navy'); box(x+s*.2-.05,x+s*.2+.05,y-.25,y+.25,z+.45,z+.95,'navy')
Z=3.42 # salon
sofa(-4.6,-3.7,-12.5,-8,Z,'w'); sofa(-3.7,-1.4,-8.9,-8,Z,'n'); sofa(3.7,4.6,-12.5,-8,Z,'e'); table(-2.4,-10.6,Z,1.1,1.8,'marble',.42); table(2.6,-10.4,Z,.9,1.4,'marble',.42)
table(0,-3,Z,1.5,4.6)
for k in range(5 if LV<2 else 3):
    for s in(1,-1): chair(s*1.15,-4.8+k*(.9 if LV<2 else 1.8),Z,s)
box(-4.5,-3.7,1.5,6,Z,Z+1.1,'wood','marble'); box(-4.8,-4.55,1.5,6,Z+1.2,Z+2.1,'warm')
for k in range(4): cyl(-3.2,2.1+k*1.1,Z,Z+.72,.2,'gold',8)
box(1.4,4.6,3.2,3.35,Z,Z+2.5,'wood'); box(1.8,4.2,3.12,3.2,Z+1,Z+2.2,'black'); sofa(1.8,4.2,-.2,.8,Z,'s','navy')
Z=6.42 # owner's cabin and lounge
box(-1.2,1.2,2.6,4.9,Z,Z+.5,'cream'); box(-1.5,1.5,4.9,5.1,Z,Z+1.3,'wood'); box(-1.1,-.1,4.2,4.8,Z+.5,Z+.65,'white'); box(.1,1.1,4.2,4.8,Z+.5,Z+.65,'white'); box(-1.2,1.2,2.6,3.6,Z+.5,Z+.54,'navy')
box(-4.3,-1.6,1.4,1.55,Z,Z+2.5,'wood'); box(1.6,4.3,1.4,1.55,Z,Z+2.5,'wood'); sofa(-4.1,-3.2,-6.5,-1.5,Z,'w','navy'); sofa(3.2,4.1,-6.5,-1.5,Z,'e','navy'); table(0,-4,Z,1.6,2.8,'navy',.8)
Z=9.42 # wheelhouse
box(-2.4,2.4,1.9,2.6,Z,Z+.95,'black','navy')
for x in(-1.7,-.6,.5,1.6): box(x-.45,x+.45,2.5,2.56,Z+1,Z+1.55,'led')
for x in(-.9,.9): box(x-.3,x+.3,.6,1.2,Z+.3,Z+.55,'black'); box(x-.3,x+.3,.5,.62,Z+.55,Z+1.35,'black'); cyl(x,.9,Z,Z+.3,.08,'silver',8)
# outside: loungers, sofas, hot tub, bar, tender, helicopter pads
for x in(-4.6,-3.5,3.5,4.6): box(x-.35,x+.35,-35,-33.2,.92,1.2,'cream'); box(x-.35,x+.35,-33.5,-33.2,1.2,1.6,'cream')
box(-3,3,-21.2,-20.6,.92,2,'wood','marble'); box(-3,3,-20.25,-20.18,1.5,2.8,'warm')
for k in range(5): cyl(-2.4+k*1.2,-22,.92,1.65,.2,'gold',8)
sofa(-2.6,2.6,-17.6,-16.6,3.42,'n'); table(0,-19.3,3.42,1.2,2.6,'wood',.45); sofa(-2.2,2.2,-11.4,-10.4,6.42,'n','navy'); table(0,-13.4,6.42,1.1,2.4,'marble',.45)
box(-3.2,-.8,-1.6,.9,12.22,12.8,'marble'); quad([(-3,-1.4,12.82),(-1,-1.4,12.82),(-1,.7,12.82),(-3,.7,12.82)],'water'); sofa(1,3.4,-.4,.8,12.22,'n')
def pad(x,y,r,z):
    n=seg(40); R=lambda q,zz:[(x+q*math.cos(2*math.pi*k/n),y+q*math.sin(2*math.pi*k/n),zz) for k in range(n)]
    quad(R(r,z+.04),'pad'); A,B=R(r*.8,z+.055),R(r*.87,z+.055)
    for k in range(n): quad([A[k],B[k],B[(k+1)%n],A[(k+1)%n]],'white',flip=False)
    h_=r*.36
    for bx in((-h_*.8,-h_*.5,-h_,h_),(h_*.5,h_*.8,-h_,h_),(-h_*.5,h_*.5,-h_*.15,h_*.15)): quad([(x+bx[0],y+bx[2],z+.06),(x+bx[1],y+bx[2],z+.06),(x+bx[1],y+bx[3],z+.06),(x+bx[0],y+bx[3],z+.06)],'white')
    for k in range(0,n,max(1,n//12)): X,Y,_=A[k]; e=r*1.0/r; X=x+r*.95*math.cos(2*math.pi*k/n);Y=y+r*.95*math.sin(2*math.pi*k/n); box(X-.07,X+.07,Y-.07,Y+.07,z+.04,z+.12,'led',skip='b')
for p in PADS: pad(*p)
# mast, radars, domes
box(-.5,.5,-2.6,-1.2,12.2,14.6,'white'); box(-2.6,2.6,-2.2,-1.5,14.6,14.8,'white'); box(-1.5,1.5,-1.0,-.75,15.0,15.2,'silver'); cyl(0,-1.9,14.8,18.2,.09,'silver',8,.03)
for x in(-2.1,2.1): dome(x,-1.85,15.25,.62,'white')
box(-.1,.1,-1.0,-.75,14.8,15,'black'); cyl(0,-1.9,18.2,18.35,.08,'lamp',8)
# bow: windlass, anchor pocket, jack staff; superstructure front slope
for s in(1,-1): cyl(s*.8,30.5,3.42,3.95,.25,'silver',10); quad([(s*(sx(30.5,2.2)+.03),30.5,2.0),(s*(sx(31.5,2.2)+.03),31.5,2.0),(s*(sx(31.5,2.8)+.03),31.5,2.8),(s*(sx(30.5,2.8)+.03),30.5,2.8)],'black',flip=s<0)
box(-3.4,3.4,10.4,12.2,3.4,3.85,'cream'); box(-3.4,3.4,12.1,12.4,3.85,4.2,'cream')
for i,(y,z0,z1,w) in enumerate(((9.1,3.4,6.02,2.7),)): pass
# ---- mesh ------------------------------------------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
me=bpy.data.meshes.new('zenix-yacht'); me.from_pydata([(-x,-y,z) for x,y,z in V],[],F); u=me.uv_layers.new(name='UVMap')
for p,uv,s in zip(me.polygons,U,S):
    p.use_smooth=s
    for l,c in zip(p.loop_indices,uv): u.data[l].uv=c
import bmesh
bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=.0008); bmesh.ops.triangulate(bm,faces=bm.faces)
for e in bm.edges: e.smooth=len(e.link_faces)==2 and all(f.smooth for f in e.link_faces) and e.calc_face_angle(3)<.6
bm.to_mesh(me); bm.free(); o=bpy.data.objects.new('zenix-yacht',me); sc=bpy.context.scene; sc.collection.objects.link(o)
im=bpy.data.images.new('atlas',N,N); im.pixels.foreach_set(T.ravel()); im.pack(); m=bpy.data.materials.new('yacht'); m.use_nodes=True; pb=m.node_tree.nodes['Principled BSDF']; tx=m.node_tree.nodes.new('ShaderNodeTexImage'); tx.image=im; m.node_tree.links.new(tx.outputs[0],pb.inputs['Base Color']); pb.inputs['Roughness'].default_value=.35; me.materials.append(m)
bpy.ops.export_scene.gltf(filepath=OUT,export_format='GLB',export_yup=True,export_image_format='JPEG')
# texture beside the model: u32 width, u32 height, RGBA rows top first (glTF V runs down)
px=(np.clip(T[::-1],0,1)*255).round().astype(np.uint8); open(OUT[:-4]+'.tex','wb').write(struct.pack('<II',N,N)+px.tobytes())
d=open(OUT,'rb').read(); import json; j=json.loads(d[20:20+struct.unpack('<I',d[12:16])[0]]); pr=j['meshes'][0]['primitives'][0]; print('LEVEL',LV,'verts',j['accessors'][pr['attributes']['POSITION']]['count'],'tris',j['accessors'][pr['indices']]['count']//3,'bytes',len(d))
if REN:
    from mathutils import Vector as Ve
    em=tx  # lit cells glow in the picture as the menu's lights make them do
    nt=m.node_tree; pb.inputs['Emission Strength'].default_value=1
    lit=np.zeros((N,N,4),np.float32); lit[...,3]=1
    for n_,k in(('warm',2.2),('led',4),('lamp',2.5)): r,c=divmod(NAMES.index(n_),4); lit[r*C:r*C+C,c*C:c*C+C,:3]=np.clip(T[r*C:r*C+C,c*C:c*C+C,:3],0,1)
    li=bpy.data.images.new('lit',N,N); li.pixels.foreach_set(lit.ravel()); t2=nt.nodes.new('ShaderNodeTexImage'); t2.image=li; nt.links.new(t2.outputs[0],pb.inputs['Emission Color']); pb.inputs['Emission Strength'].default_value=3
    w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; bg=w.node_tree.nodes.get('Background') or w.node_tree.nodes.new('ShaderNodeBackground'); ow=w.node_tree.nodes.get('World Output') or w.node_tree.nodes.new('ShaderNodeOutputWorld'); w.node_tree.links.new(bg.outputs[0],ow.inputs[0]); bg.inputs[0].default_value=(.32,.36,.5,1); bg.inputs[1].default_value=.55
    bpy.ops.mesh.primitive_plane_add(size=900); sea=bpy.context.active_object; ms=bpy.data.materials.new('sea'); ms.use_nodes=True; q=ms.node_tree.nodes['Principled BSDF']; q.inputs['Base Color'].default_value=(.008,.035,.06,1); q.inputs['Roughness'].default_value=.12; no=ms.node_tree.nodes.new('ShaderNodeTexNoise'); no.inputs['Scale'].default_value=300; bu=ms.node_tree.nodes.new('ShaderNodeBump'); bu.inputs['Strength'].default_value=.25; ms.node_tree.links.new(no.outputs[0],bu.inputs['Height']); ms.node_tree.links.new(bu.outputs[0],q.inputs['Normal']); sea.data.materials.append(ms)
    def light(t,p,e,c,r=.3,d=None):
        l=bpy.data.lights.new('l',t); l.energy=e; l.color=c; lo=bpy.data.objects.new('l',l); lo.location=(-p[0],-p[1],p[2]); sc.collection.objects.link(lo)
        if d: lo.rotation_euler=Ve(d).to_track_quat('-Z','Y').to_euler()
        return l
    light('SUN',(0,0,0),1.3,(1,.72,.5),d=(-.8,.5,-.35))
    for y in range(-34,34,6):
        for s in(1,-1): light('POINT',(s*(wl(y)+1.2),y,.5),160,(.1,.45,1))
    for y in range(-13,9,5): light('POINT',(0,y,5.6),160,(1,.68,.38))
    for y in(-7,-2,3): light('POINT',(0,y,8.6),130,(1,.68,.38))
    light('POINT',(0,1,11.5),90,(1,.7,.4)); light('POINT',(0,-31,.4),200,(.1,.5,1)); light('POINT',(0,-22,2.7),120,(1,.68,.38))
    sc.render.engine='BLENDER_EEVEE'; sc.view_settings.view_transform='AgX'; ca=bpy.data.objects.new('c',bpy.data.cameras.new('c')); sc.collection.objects.link(ca); sc.camera=ca; sc.render.resolution_x=1280; sc.render.resolution_y=720
    for n_,p,t,f in(('large',(48,-46,17),(0,-1,4),32),('proue',(34,58,14),(0,6,4),32),('poupe',(9,-58,11),(0,-20,4),32),('dessus',(38,-20,52),(0,0,3),32),('salon',(0,-14,5.1),(-.6,4,4.4),20),('piscine',(5.2,-37.5,4.6),(-.6,-27,1),24)):
        p=Ve((-p[0],-p[1],p[2]));t=Ve((-t[0],-t[1],t[2])); ca.location=p; ca.rotation_euler=(t-p).to_track_quat('-Z','Y').to_euler(); ca.data.lens=f; ca.data.clip_end=2000; sc.render.filepath=REN+'-'+n_+'.png'; bpy.ops.render.render(write_still=True)
