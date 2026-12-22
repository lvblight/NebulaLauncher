"""Aster's aura (1.33.0): flames that rise around the body and leave its middle clear, 8 looping frames for each form, black-hearted or plain.
blender -b -P aura.py -- <out folder>. Original, computed."""
import bpy,sys,os
import numpy as np
OUT=sys.argv[sys.argv.index('--')+1:][0]; N,F=224,8; rng=np.random.default_rng(5)
def field(px,py,seed):                              # smooth noise that repeats every py cells upwards
    g=np.random.default_rng(seed).random((py,px))
    def f(x,y):
        i,j=np.floor(x).astype(int),np.floor(y).astype(int); u,v=x-i,y-j; u,v=u*u*(3-2*u),v*v*(3-2*v); q=lambda a,b:g[(j+b)%py,(i+a)%px]; return (q(0,0)*(1-u)+q(1,0)*u)*(1-v)+(q(0,1)*(1-u)+q(1,1)*u)*v
    return f
n1,n2,n3=field(8,4,1),field(16,8,2),field(32,16,3); st=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
Y,X=np.meshgrid(np.linspace(-1,1,N),np.linspace(-1,1,N),indexing='ij')      # Y up
for name,c in {'calm':(.10,.90,.78),'nova':(1.,.25,.66),'eclipse':(.55,.32,1.)}.items():
    c=np.array(c)
    for dark in (0,1):
        for k in range(F):
            s=k/F; up=np.clip((Y+.95)/1.9,0,1); sway=(n1(X*1.4+4,Y*1.6+20-s*4)-.5)*.42*up+(n2(X*3+2,Y*3.2+20-s*8)-.5)*.16*up; x=X+sway
            a=n2(x*5.5+9,Y*1.6+16-s*8)*.6+n3(x*11,Y*3.2+16-s*16)*.4                                  # tall thin tongues
            half=.50*np.sqrt(np.clip(1-((Y+.38)/.62)**2,0,1))*(Y<-.38)+.50*(1-st(-.38,1.02,Y)**1.15)*(Y>=-.38)   # the outline: round at the feet, a point above
            d=np.abs(x)/np.maximum(half,.02); tongue=1.12-d-(1-a)*(.35+.75*up)+.18                    # what the noise eats away
            v=st(0,.30,tongue)*(1-.86*st(.62,.12,d)*st(.30,-.05,Y))*st(1.0,.86,np.abs(Y))*st(1.0,.86,np.abs(X))
            edge=np.exp(-((tongue-.13)/.11)**2); hot=st(.45,.95,a)*st(1.0,.35,up)
            if dark: col=np.array([.03,.01,.06])*(1-edge[...,None])+c*(1.0+.6*hot[...,None])*edge[...,None]; al=v*(.80+.20*edge)
            else: col=c*(.75+.25*hot[...,None])+(1-c)*(hot*.65)[...,None]; al=v*(.45+.55*hot)
            q=np.ones((N,N,4),np.float32); q[...,:3]=np.clip(col,0,1); q[...,3]=np.clip(al,0,1); im=bpy.data.images.new('a',N,N,alpha=True); im.alpha_mode='STRAIGHT'; im.pixels.foreach_set(q.ravel()); im.filepath_raw=os.path.join(OUT,f"aura{'d' if dark else ''}_{name}_{k}.png"); im.file_format='PNG'; im.save(); bpy.data.images.remove(im)
