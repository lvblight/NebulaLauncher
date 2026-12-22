"""Aster, second sculpt (1.33.0): Zenix's own energy fighter. Same skeleton and body fields as aster.py; layered plates with
trimmed edges, a masked face with two eyes, a mane of light, tabards, and a 2K picture painted texel by texel.
blender -b -P aster2.py -- base.glb form out.glb [lucia.glb]"""
import os,sys
HERE=os.path.dirname(os.path.abspath(__file__))
SRC=next(p for p in (os.path.join(HERE,'aster.py'),os.path.join(HERE,'..','aster','aster.py')) if os.path.exists(p))
TXT=open(SRC,encoding='utf8').read()
exec(TXT.split('# ---- Aster: a dark suit')[0].replace('__file__','SRC'))
sx=lambda a,b,k=.005:-su(-a,-b,k)
hexd=lambda a,b:np.maximum(np.abs(a)*.866+np.abs(b)*.5,np.abs(b))
ELn=lambda p:mir(p)
# ---- body with muscles
def torso2(p):
    q=mir(p); d=torso(p)
    for z,w in ((1.205,.026),(1.150,.027),(1.092,.028)): d=su(d,el(q,(.034,-.092 if z>1.1 else -.088,z),(.031,.022,w)),.012)
    d=su(d,el(q,(.105,-.050,1.125),(.030,.050,.085)),.02); d=su(d,el(q,(.120,.045,1.36),(.075,.055,.090)),.025)
    return ss(d,-(np.abs(p[...,0])-.0015)+0*d-.0,.001) if False else d
def suit(p): return np.minimum(U(.03,torso2(p)-.003,neck(p)-.003,leg(p)-.003),arm_(p)-.003)
# plates: base field, offset, half thickness, cut (<0 inside)
def plate(base,off,th,cut,k=.005): return (lambda p:sx(np.abs(base(p)-off)-th,cut(p),k)),cut
def c_chest(p):
    q=np.abs(p[...,0]); z=p[...,2]; lo=np.where(p[...,1]<.02,1.232+.42*np.maximum(q-.03,0)-.25*np.maximum(.03-q,0),1.21+.25*q)
    hi=1.462-.55*np.maximum(.085-q,0)*np.where(p[...,1]<0,1,.4); s=np.linalg.norm(mir(p)-L(*SH)-L(.012,0,-.012),axis=-1)
    return np.maximum(np.maximum(lo-z,z-hi),.098-s)
chest,_=plate(torso,.020,.0085,c_chest)
def c_abs(p):
    q=np.abs(p[...,0]); z=p[...,2]; r=np.maximum(np.abs(((z-1.036)%.056)-.028)-.0245,np.maximum(1.036-z,z-1.204)); return np.maximum(np.maximum(r,.004-q),np.maximum(q-.070+.12*(1.2-z),p[...,1]+.02))
abdo,_=plate(torso2,.009,.006,c_abs,.004)
def c_side(p):
    q=np.abs(p[...,0]); z=p[...,2]; t=z-1.12-.6*(q-.13); return np.maximum(np.maximum(np.abs(((t+.09)%.045)-.0225)-.0185,np.abs(t)-.068),np.maximum(.088-q,np.abs(p[...,1]-.0)-.085))
side,_=plate(torso2,.008,.005,c_side,.004)
UA=bon(SH,EL); ud=UA[0]
def pads(p):
    q=mir(p); r=None
    for i,(t,rad) in enumerate(((-.02,(.088,.096,.088)),(.20,(.082,.086,.080)),(.38,(.072,.074,.070)))):
        c=L(*SH)+(L(*EL)-L(*SH))*t+L(.010,0,.010 if i==0 else .002); e=el(q,tuple(c),rad,UA); cut=-((q-c)@L(.62,0,.78))+(-.020 if i==0 else .020); x=sx(np.abs(e)-.0065,np.maximum(cut,(L(*SH)[0]-.055)-q[...,0]),.006); r=x if r is None else np.minimum(r,x)
    return r
def c_pads(p):
    q=mir(p); r=None
    for i,(t,rad) in enumerate(((-.02,(.088,.096,.088)),(.20,(.082,.086,.080)),(.38,(.072,.074,.070)))):
        c=L(*SH)+(L(*EL)-L(*SH))*t+L(.010,0,.010 if i==0 else .002); e=np.abs(el(q,tuple(c),rad,UA)); cut=-((q-c)@L(.62,0,.78))+(-.020 if i==0 else .020); v=np.where(e<.010,cut,-9.); r=np.where((r is None)|(e<.010),v,r) if r is not None else v
    return r
def fins(p):                                     # blades: shoulders (left ones bigger), elbows, helm
    q=mir(p); big=np.where(p[...,0]>0,1.,.72); d=9+0*q[...,0]
    for a,b,w in (((.205,.0,1.475),(.300,.060,1.640),.030),((.250,.0,1.460),(.375,.055,1.560),.026)):
        a,b=L(*a),L(*b); ba=b-a; t=np.clip(((q-a)@ba)/(ba@ba),0,1); c=q-a-(ba*t[...,None])*big[...,None]; r=w*(1-t)**.8+.0015; n=np.cross(ba/np.linalg.norm(ba),L(0,1,0)); d=np.minimum(d,np.maximum(np.linalg.norm(c*L(1,2.6,1),axis=-1)-r,0*r-9))
    return d*.6
def gaunt(p):
    q=mir(p); a=L(*lerp(EL,WR,.18)); ln=np.linalg.norm(L(*WR)-a); al=((q-a)@HD)/ln; d=rc(q,tuple(a),WR,.064,.044)-.010*np.clip(.35-al,0,1); d=np.maximum(-(d+.016),d); d=sx(d,np.maximum(-al,al-.97)*ln,.005)
    f=bon(EL,WR); out=f[1] if f[1][0]>0 else -f[1]; c=q-a-HD*ln*.35; s=c@HD; o=c@out; w=np.abs(c@f[2]); fin=np.maximum(w-.007+.05*np.maximum(o-.05,0),np.maximum(np.maximum(.03-o,o-.105+.9*np.maximum(s,0)+.0*s),-s-.075-.4*(o-.05))); return np.minimum(d,fin*.7)
def c_gaunt(p): q=mir(p); a=L(*lerp(EL,WR,.18)); ln=np.linalg.norm(L(*WR)-a); al=((q-a)@HD); return np.maximum(-al,al-ln*.97)
def knuck(p):
    q=mir(p); pc=L(*WR)+HD*.060; ax=bon(WR,HE,(1,0,0)); n=ax[2]; n=n if n[0]>0 else -n; c=q-pc-n*.018; return sx(el(q,tuple(pc),(.050,.043,.0245),ax),-(c@n)-.006,.004)
def c_shin(p):
    q=mir(p); z=p[...,2]; return np.maximum(np.maximum(z-.565+1.1*np.abs(q[...,0]-.155),.155+.35*np.maximum(-p[...,1]-.0,0)-z),p[...,1]-.030)
shin,_=plate(leg,.014,.008,c_shin)
def c_knee(p): q=mir(p); return hexd((q[...,0]-.152)*1.15,(p[...,2]-.560)*.8)-.045+np.maximum(p[...,1]+.01,0)*4
knee,_=plate(leg,.027,.007,c_knee)
def c_thigh(p):
    q=mir(p); z=p[...,2]; return np.maximum(np.maximum(.105-q[...,0]+.18*(.9-z),z-.935),np.maximum(.715+.9*np.abs(p[...,1]+.01)-z,np.abs(p[...,1]+.01)-.095))
thigh,_=plate(leg,.021,.0075,c_thigh)
def boots(p):
    q=mir(p); d=U(.035,rc(q,lerp(KN,AN,.62),AN,.059,.055),el(q,(.186,.004,.070),(.053,.100,.060)),el(q,(.202,-.112,.036),(.050,.092,.040))); toe=el(q,(.203,-.142,.030),(.049,.066,.034)); return sx(np.minimum(d,toe-.003),np.maximum(.002-p[...,2],p[...,2]-.255),.006)
def c_belt(p): return np.abs(p[...,2]-.998-.10*np.abs(p[...,0])+.02*0)-.027
belt,_=plate(lambda p:U(.03,torso(p),el(p,(0,0,.955),(.160,.114,.115))),.014,.010,c_belt)
def buckle(p): h=hexd(p[...,0],p[...,2]-.990); return sx(np.maximum(h-.040,np.abs(p[...,1]+.128)-.016),-(h-.024)-9,.004)
def tab(p,y0,y1,w0,w1,z1,ph,sp=0):
    z=p[...,2]; x=p[...,0]; t=np.clip((.985-z)/(.985-z1),0,1.2); y=y0+(y1-y0)*t**1.25+.012*t*np.sin(x*62+ph+t*3)+.006*np.sin(t*9+ph); w=w0+(w1-w0)*t
    end=z1+.55*np.abs(x) if sp==0 else z1+1.1*np.abs(np.abs(x)-w*.52); cut=np.maximum(np.abs(x)-w,np.maximum(z-.990,end-z)); return sx((np.abs(p[...,1]-y)-.0045)*.8,cut,.004),cut
front=lambda p:tab(p,-.122,-.205,.062,.075,.56,.4)[0]
back=lambda p:tab(p,.128,.335,.115,.165,.30,2.,1)[0]
cloth=lambda p:np.minimum(front(p),back(p))
def c_cloth(p): return np.where(p[...,1]<0,tab(p,-.122,-.205,.062,.075,.56,.4)[1],tab(p,.128,.335,.115,.165,.30,2.,1)[1])
def collar(p): q=p-L(0,.012,1.475); r=np.linalg.norm(q[...,:2]*L(1,1.05),axis=-1); h=.040+.030*np.clip(q[...,1]/.09,-.9,1); return sx(np.abs(r-.116-.45*q[...,2])-.0075,np.maximum(q[...,2]-h,-.030-q[...,2]),.005)
c_collar=lambda p:np.maximum((p[...,2]-1.475)-(.040+.030*np.clip((p[...,1]-.012)/.09,-.9,1)),-9)
# ---- head
def skull(p):
    q=mir(p); d=U(.03,el(p,(0,.004,1.700),(.094,.112,.106)),el(p,(0,-.030,1.640),(.070,.080,.076))); d=su(d,rc(q,(.046,-.050,1.610),(.008,-.100,1.588),.024,.017),.02)
    d=su(d,el(q,(.052,-.074,1.652),(.026,.022,.020)),.02); d=su(d,rc(p,(0,-.112,1.692),(0,-.114,1.664),.008,.007),.018); return d
eyeS=lambda p:(lambda q:np.maximum(np.abs(p[...,2]-1.682-.42*(q[...,0]-.040))-.0105+.10*np.abs(q[...,0]-.040),np.abs(q[...,0]-.041)-.030))(mir(p))
def helm(p):
    q=mir(p); d=skull(p); brow=rc(q,(.004,-.112,1.690),(.088,-.052,1.735),.013,.011); d=su(d,brow,.010); d=su(d,rc(q,(.093,.0,1.70),(.096,.045,1.655),.020,.014),.012)
    e=np.where(p[...,1]<0,eyeS(p),9.); d=ss(d,np.maximum(e,np.abs(skull(p))-.007),.003); g=np.maximum(np.maximum(np.abs(((q[...,0]+.0075)%.015)-.0075)-.0024,q[...,0]-.036),np.abs(p[...,2]-1.612+.25*q[...,0])-.013); return ss(d,np.maximum(np.where(p[...,1]<-.05,g,9.),np.abs(skull(p))-.005),.002)
crown=lambda p:sx(np.abs(skull(p)-.010)-.006,np.maximum(1.742+.35*np.abs(p[...,1]+.02)*0-.9*np.maximum(-p[...,1]-.02,0)*0-p[...,2]+.6*np.maximum(-.03-p[...,1],0)*0,np.abs(p[...,0])-.030-.25*np.maximum(p[...,1],0)),.004)
c_crown=lambda p:np.maximum(1.742-p[...,2],np.abs(p[...,0])-.030-.25*np.maximum(p[...,1],0))
core=lambda p:el(p,(0,float(CORE_Y),CORE_Z),(.027,.016,.029))
CORE_Z=1.338; _y=np.linspace(-.25,0,500); CORE_Y=_y[np.argmax(torso(np.stack([0*_y,_y,0*_y+CORE_Z],-1))-.0285<0)]; print('CORE',CORE_Y)
ring=lambda p:np.maximum(np.abs(hexd(p[...,0],(p[...,2]-CORE_Z)*.92)-.039)-.0075,np.abs(p[...,1]-CORE_Y)-.015)*.9
# ---- colours --------------------------------------------------------------------------------------------------------
def rgb(h): return np.array([int(h[i:i+2],16)/255 for i in (1,3,5)],np.float32)
C={'calm':dict(glow='#1fe6d0',plate='#dfe4ea',trim='#c79a4b',cloth='#0d4a57',suit='#1d2129',metal='#6d7787',grow=1.0),
   'nova':dict(glow='#ff3fa4',plate='#f6eef2',trim='#e0a83c',cloth='#7a1246',suit='#2a1a26',metal='#8a7a8c',grow=1.35),
   'eclipse':dict(glow='#8a4dff',plate='#25222e',trim='#9a8cc8',cloth='#1d0f38',suit='#121118',metal='#4b4860',grow=1.75)}[FORM]
# ---- meshes ---------------------------------------------------------------------------------------------------------
parts=[]; INFO=[]
def mesh(name,vs,fs,kind,cut=None,bone=None,smooth=50):
    me=bpy.data.meshes.new(name); me.from_pydata([tuple(map(float,v)) for v in vs],[],[tuple(map(int,f)) for f in fs]); me.update(); o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o)
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o; bpy.ops.object.shade_smooth_by_angle(angle=math.radians(smooth)); gr={}
    for i,v in enumerate(me.vertices):
        if bone: w=[(bone,1.)]
        else:
            acc={}
            for co,j,d in kd.find_n(v.co,8):
                for n,x in bw[j]: acc[n]=acc.get(n,0)+x/(d+.012)
            t=sorted(acc.items(),key=lambda e:-e[1])[:4]; s=sum(x for _,x in t) or 1; w=[(n,x/s) for n,x in t]
        for n,x in w: gr.setdefault(n,[]).append((i,x))
    for n,l in gr.items():
        g=o.vertex_groups.new(name=n)
        for i,x in l: g.add([i],x,'REPLACE')
    a=me.attributes.new('part','INT','FACE'); a.data.foreach_set('value',np.full(len(me.polygons),len(INFO),np.int32)); INFO.append((name,kind,cut)); parts.append(o); print('PART',name,len(vs),len(fs)); globals().__setitem__('NT',globals().get('NT',0)+len(fs)); print('SUM',NT)
def sculpt(name,fn,lo,hi,h,tris,kind,cut=None,bone=None):
    ax=[np.arange(l,u+h,h,dtype=np.float32) for l,u in zip(lo,hi)]; d=np.concatenate([fn(np.stack(np.meshgrid(ax[0][i:i+24],ax[1],ax[2],indexing='ij'),-1)).astype(np.float32) for i in range(0,len(ax[0]),24)])
    g=openvdb.FloatGrid(background=float(h*4)); g.copyFromArray(np.clip(d,-h*4,h*4)); pts,quads=g.convertToQuads(0.0); vs=pts*h+L(*lo)
    e=.0015
    def grad(v): return np.stack([fn(v+L(*(e if i==j else 0 for j in range(3))))-fn(v-L(*(e if i==j else 0 for j in range(3)))) for i in range(3)],-1)/(2*e)
    for _ in range(2):                                  # pull the points onto the true surface: clean edges
        G=grad(vs); vs=vs-G*np.clip(fn(vs)/np.maximum((G*G).sum(-1),.2),-h,h)[:,None]*.8
    me=bpy.data.meshes.new('t'); me.from_pydata([tuple(map(float,v)) for v in vs],[],[tuple(int(x) for x in q[::-1]) for q in quads]); o=bpy.data.objects.new('t',me); bpy.context.scene.collection.objects.link(o); bpy.context.view_layer.objects.active=o
    m=o.modifiers.new('d','DECIMATE'); m.ratio=min(1,tris/(2*len(quads))); bpy.ops.object.modifier_apply(modifier='d'); me=o.data; n=len(me.vertices); vs=np.empty(n*3,np.float32); me.vertices.foreach_get('co',vs); vs=vs.reshape(-1,3); fs=[tuple(p.vertices) for p in me.polygons]; bpy.data.objects.remove(o)
    G=grad(vs); q=np.array([f[:3] for f in fs]); A,B,D=vs[q[:,0]],vs[q[:,1]],vs[q[:,2]]
    if (np.cross(B-A,D-A)*G[q[:,0]]).sum()<0: fs=[f[::-1] for f in fs]
    mesh(name,vs,fs,kind,cut,bone)
exec('def lock'+TXT.split('def lock')[1].split("sculpt('suit'")[0])
sculpt('suit',suit,(-.56,-.20,.06),(.56,.20,1.62),.0060,9500,'suit')
sculpt('hands',lambda p:hand(p)-.002,(-.70,-.22,.78),(.70,.02,1.04),.0036,5200,'suit')
sculpt('chest',chest,(-.24,-.22,1.15),(.24,.20,1.50),.0036,3600,'plate',c_chest)
sculpt('abdo',abdo,(-.10,-.18,1.02),(.10,.0,1.22),.0026,1900,'metal',c_abs)
sculpt('side',side,(-.22,-.14,1.01),(.22,.14,1.24),.0030,1700,'metal',c_side)
sculpt('pads',pads,(-.36,-.12,1.24),(.36,.12,1.54),.0040,3600,'plate',c_pads)
sculpt('fins',fins,(-.40,-.05,1.42),(.40,.10,1.67),.0036,900,'trim')
sculpt('gaunt',gaunt,(-.64,-.20,.92),(.64,.12,1.24),.0040,2700,'plate',c_gaunt)
sculpt('knuck',knuck,(-.66,-.16,.86),(.66,.0,1.02),.0036,700,'plate')
sculpt('shin',shin,(-.30,-.16,.12),(.30,.06,.60),.0036,2000,'plate',c_shin)
sculpt('knee',knee,(-.28,-.18,.48),(.28,.03,.64),.0034,800,'trim',c_knee)
sculpt('thigh',thigh,(-.30,-.15,.68),(.30,.13,.96),.0040,1500,'plate',c_thigh)
sculpt('boots',boots,(-.30,-.24,-.01),(.30,.15,.28),.0050,2300,'metal')
sculpt('belt',belt,(-.24,-.19,.94),(.24,.19,1.06),.0034,1500,'trim',c_belt)
sculpt('buckle',buckle,(-.06,-.16,.93),(.06,-.10,1.05),.0026,300,'glow')
sculpt('cloth',cloth,(-.20,-.26,.26),(.20,.40,1.01),.0040,2600,'cloth',c_cloth)
sculpt('collar',collar,(-.18,-.17,1.43),(.18,.18,1.57),.0030,1000,'trim',c_collar)
sculpt('helm',helm,(-.13,-.16,1.53),(.13,.14,1.83),.0024,5200,'plate',None,'Head')
sculpt('crown',crown,(-.09,-.14,1.70),(.09,.14,1.84),.0028,600,'trim',c_crown,'Head')
sculpt('eyes',lambda p:np.maximum(np.maximum(np.abs(skull(p)+.004)-.003,eyeS(p)-.001),p[...,1]+.02),(-.09,-.14,1.64),(.09,-.02,1.73),.0018,500,'glow',None,'Head')
sculpt('ring',ring,(-.06,CORE_Y-.03,1.28),(.06,CORE_Y+.03,1.40),.0022,500,'trim')
sculpt('core',core,(-.05,CORE_Y-.03,1.29),(.05,CORE_Y+.03,1.39),.0024,300,'glow')
import random; random.seed(7); vs,fs=[],[]                        # the mane: blades of light, swept up and back
G_=C['grow']
for row,(n,y,z,l,up) in enumerate(((3,-.055,1.785,.15,.75),(5,-.015,1.800,.20,.60),(5,.030,1.790,.23,.38),(5,.065,1.755,.23,.15),(4,.085,1.710,.21,-.12),(4,.088,1.665,.17,-.40))):
    for i in range(n):
        u=(i/(n-1)-.5)*2; x=u*(.060 if row<4 else .055); l2=l*G_*random.uniform(.85,1.12); up2=up*(1.35 if FORM=='eclipse' else 1.)+(.45 if FORM=='nova' else 0); zz=z-.030*abs(u)**2
        a,b,c=lock((x,y,zz-.012),(x*1.5+u*.02,y+.05+l2*.30,zz+.05+up2*l2*.45),(x*1.9+u*.05*G_,y+.03+l2*.80,zz+up2*l2+.02),.027*(1+.15*(G_-1)),.42,7,6); k=len(vs); vs+=a; fs+=[tuple(q+k for q in f) for f in b]
mesh('mane',vs,fs,'mane',None,'Head',35)
# ---- one mesh, one layout --------------------------------------------------------------------------------------------
bpy.ops.object.select_all(action='DESELECT')
for o in parts: o.select_set(True)
bpy.context.view_layer.objects.active=parts[0]; bpy.ops.object.join(); o=bpy.context.active_object; o.name='char1'; me=o.data
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.quads_convert_to_tris(); bpy.ops.uv.smart_project(angle_limit=math.radians(62),island_margin=.0022,area_weight=.3,scale_to_bounds=False); bpy.ops.object.mode_set(mode='OBJECT')
me=o.data; me.uv_layers.active.name='UVMap'; S=2048
# AO by the card
sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=48; sc.cycles.device='CPU'; sc.world=bpy.data.worlds.new('w'); sc.world.light_settings.distance=.16
im=bpy.data.images.new('ao',S,S,float_buffer=True); mt=bpy.data.materials.new('b'); mt.use_nodes=True; tn=mt.node_tree.nodes.new('ShaderNodeTexImage'); tn.image=im; mt.node_tree.nodes.active=tn; me.materials.clear(); me.materials.append(mt)
bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o; bpy.ops.object.bake(type='AO',margin=4); ao=np.empty(S*S*4,np.float32); im.pixels.foreach_get(ao); AO=ao.reshape(S,S,4)[...,0]
# rows bottom-up everywhere below
nl=len(me.loops); uv=np.empty(nl*2,np.float32); me.uv_layers.active.data.foreach_get('uv',uv); uv=uv.reshape(-1,3,2)*S; li=np.empty(nl,np.int32); me.loops.foreach_get('vertex_index',li); co=np.empty(len(me.vertices)*3,np.float32); me.vertices.foreach_get('co',co); co=co.reshape(-1,3)[li].reshape(-1,3,3)
nn=np.empty(nl*3,np.float32); me.corner_normals.foreach_get('vector',nn); nn=nn.reshape(-1,3,3); pid=np.empty(len(me.polygons),np.int32); me.attributes['part'].data.foreach_get('value',pid)
POS=np.zeros((S,S,3),np.float32); NOR=np.zeros((S,S,3),np.float32); ID=np.full((S,S),-1,np.int16)
for t in range(len(uv)):
    a,b,c=uv[t]; x0,y0=np.floor(uv[t].min(0)-1).astype(int); x1,y1=np.ceil(uv[t].max(0)+1).astype(int); x0,y0=max(x0,0),max(y0,0); x1,y1=min(x1,S),min(y1,S)
    de=(b[0]-a[0])*(c[1]-a[1])-(c[0]-a[0])*(b[1]-a[1])
    if abs(de)<1e-9 or x1<=x0 or y1<=y0: continue
    X,Y=np.meshgrid(np.arange(x0,x1)+.5,np.arange(y0,y1)+.5); w1=((X-a[0])*(c[1]-a[1])-(c[0]-a[0])*(Y-a[1]))/de; w2=((b[0]-a[0])*(Y-a[1])-(X-a[0])*(b[1]-a[1]))/de; w0=1-w1-w2; m=(w0>-.02)&(w1>-.02)&(w2>-.02)
    if not m.any(): continue
    W=np.stack([w0[m],w1[m],w2[m]],-1); s=np.s_[y0:y1,x0:x1]; POS[s][m]=W@co[t]; NOR[s][m]=W@nn[t]; ID[s][m]=pid[t]
NOR/=np.maximum(np.linalg.norm(NOR,axis=-1,keepdims=True),1e-6)
def noise(p,f,seed=0):
    r=0
    for k,(a,b,c,ph) in enumerate(((1,.3,-.5,.3),(-.4,1,.6,1.7),(.5,-.6,1,2.9),(.9,.8,.2,4.1),(-.7,.4,.9,5.2))): r=r+np.sin((p[:,0]*a+p[:,1]*b+p[:,2]*c)*f*(1+.37*k)+ph+seed+1.7*np.sin((p[:,2]*a-p[:,0]*c)*f*.6+ph))
    return r/5
OUTC=np.zeros((S,S,3),np.float32); cg,cp,ct,cc,cs,cm=(rgb(C[k]) for k in('glow','plate','trim','cloth','suit','metal')); st=lambda a,b,x:np.clip((x-a)/(b-a),0,1)**2*(3-2*np.clip((x-a)/(b-a),0,1))
mix=lambda a,b,t:a+(b-a)*(np.asarray(t)*np.ones(len(a),np.float32))[:,None]
for i,(name,kind,cut) in enumerate(INFO):
    m=ID==i; P,N,A=POS[m],NOR[m],AO[m]
    if not len(P): continue
    q=mir(P); n1,n2=noise(P,60),noise(P,260,2.); up=.5+.5*N[:,2]; base={'plate':cp,'trim':ct,'cloth':cc,'suit':cs,'metal':cm,'glow':cg,'mane':cg}[kind]; col=np.tile(base,(len(P),1)); gl=np.zeros(len(P))
    if kind=='suit':
        w=np.sin(P[:,2]*1500)*np.sin((q[:,0]+P[:,1])*1500); col=col*(1+.16*w+.10*n1)[:,None]; mus=st(.30,.95,A); col=mix(col*.55,col*1.75,mus*up)
        if name=='suit':
            ax=ud; al=(q-L(*SH))@ax; ra=arm_(P)<.012; v1=np.abs(np.abs(P[:,1]+.0-.03*np.sin(al*30))-.030)-.0016; gl=np.where(ra&(al>.05)&(v1<0)&(np.abs(al-.17)>.012),1,gl); gl=np.where(ra&(np.abs(al-.205)<.004),1,gl)
            lg=(leg(P)<.012)&(P[:,2]<.86); xl=.107+(.153-.107)*np.clip((.875-P[:,2])/.378,0,1); v2=np.abs(P[:,1]+.02-.055*np.sin((P[:,2]-.6)*9))-.0020; gl=np.where(lg&(q[:,0]>xl)&(v2<0),1,gl)
            v3=np.abs(np.abs(P[:,0])-.020-.45*np.maximum(P[:,2]-1.15,0))-.002; gl=np.where((P[:,1]>.03)&(P[:,2]>.98)&(P[:,2]<1.52)&(v3<0),1,gl)
    elif kind in('plate','metal','trim'):
        col=col*(1+.05*n1+.03*n2)[:,None]; col=mix(col*.52,col*1.06,st(-.7,.9,N[:,2]))
        if cut is not None:
            b=-cut(P); edge=st(.0072,.0060,b); tr=ct if kind!='trim' else np.clip(ct*1.25,0,1); col=mix(col,np.tile(tr,(len(P),1))*(.75+.45*up)[:,None],edge); g=np.exp(-((b-.0092)/.0013)**2); col=col*(1-.72*g)[:,None]
            chip=st(.35,.7,n2+.5*n1)*st(.004,.0,b); col=mix(col,np.clip(col*1.5+.12,0,1),chip*.7)
        if name=='chest':
            z=P[:,2]; ln=np.minimum(np.abs(z-1.300-.20*q[:,0]),np.where(z>1.30,np.abs(q[:,0]-.058-.35*(z-1.372)),9)); ln=np.where(P[:,1]<0,ln,np.minimum(np.abs(q[:,0]-.045-.2*(1.4-z)),np.abs(z-1.36+.3*q[:,0]))); col=col*(1-.7*np.exp(-(ln/.0016)**2))[:,None]; vn=np.abs(((z-1.335)%.012)-.006)-.0022; gl=np.where((P[:,1]<0)&(q[:,0]>.095)&(q[:,0]<.135)&(np.abs(z-1.348)<.019)&(vn<0),1,gl)
        if name=='pads': s=(q-L(*SH))@ud; gl=np.where((np.abs(s-.030)<.0028)|(np.abs(s-.108)<.0024),1,gl)
        if name=='gaunt': a_=L(*lerp(EL,WR,.18)); al=((q-a_)@HD); gl=np.where((np.abs(al-.040)<.0025)|(np.abs(al-.118)<.0025),1,gl); col=col*(1-.6*np.exp(-((al-.080)/.0016)**2))[:,None]
        if name=='shin': gl=np.where((np.abs(q[:,0]-.158)<.0028)&(P[:,2]>.22)&(P[:,2]<.45),1,gl); r_=np.abs(P[:,2]-.33-.9*np.abs(q[:,0]-.158)); col=col*(1-.6*np.exp(-(r_/.0017)**2))[:,None]
        if name=='thigh': gl=np.where((np.abs(P[:,1]+.01)<.0026)&(P[:,2]<.90)&(P[:,2]>.77),1,gl)
        if name=='boots': col=mix(col,np.tile(ct*.9,(len(P),1)),st(-.158,-.161,P[:,1])); col=col*(1-.7*np.exp(-((P[:,1]+.1595)/.002)**2))[:,None]; col=mix(col,np.tile(cs,(len(P),1)),st(.022,.018,P[:,2])); gl=np.where(np.abs(P[:,2]-.0245)<.0022,1,gl)
        if name=='helm':
            f=P[:,1]<-.03; j=np.abs(P[:,2]-1.640-.30*q[:,0]); col=np.where((f&(P[:,2]<1.640+.30*q[:,0]))[:,None],mix(np.tile(cm*.8,(len(P),1)),np.tile(cp*.9,(len(P),1)),.25)*(.55+.6*up)[:,None],col); col=col*(1-.75*np.exp(-(j/.0014)**2)*f)[:,None]; e=eyeS(P); col=col*(1-.85*st(.0065,.0005,e)*f)[:,None]; gl=np.where(f&(np.abs(q[:,0]-.047-.35*(1.64-P[:,2]))<.0017)&(P[:,2]<1.632)&(P[:,2]>1.600),1,gl)
            s_=np.abs(q[:,0]-.055-.10*(P[:,2]-1.75)); col=col*(1-.6*np.exp(-(s_/.0014)**2)*(P[:,2]>1.735))[:,None]
    elif kind=='cloth':
        b=-cut(P); t=np.clip((.985-P[:,2])/.6,0,1); fold=np.where(P[:,1]<0,np.sin(P[:,0]*62+.4+t*3),np.sin(P[:,0]*62+2+t*3)); col=col*(1+.40*fold*np.sign(-P[:,1])+.08*np.sin(P[:,2]*2200)*np.sin(P[:,0]*2200))[:,None]; col=mix(col*1.25,col*.75,t); col=mix(col,np.tile(ct,(len(P),1))*(.7+.3*fold)[:,None],st(.0105,.0090,b)*st(.0035,.0050,b)); w=np.abs(q[:,0]-.028-.012*np.sin(P[:,2]*55))-.0022; gl=np.where((P[:,1]<0)&(w<0)&(P[:,2]<.90)&(P[:,2]>.66),.8,gl)
        r_=hexd(P[:,0],P[:,2]-.72); gl=np.where((P[:,1]>0)&((np.abs(r_-.055)<.0028)|(np.abs(r_-.034)<.002)|(r_<.012)),.85,gl)
    if kind=='glow': gl=np.ones(len(P))
    if kind=='mane':
        d=np.linalg.norm(P-L(0,.0,1.72),axis=-1); t=st(.09,.30*G_,d); s_=.5+.5*np.sin(P[:,0]*420+P[:,2]*160+P[:,1]*90); dark=cg*.30; col=mix(np.tile(dark,(len(P),1)),np.tile(cg,(len(P),1)),np.clip(t*1.6+.25*s_,0,1)); col=mix(col,np.tile(np.clip(cg*.45+.62,0,1),(len(P),1)),np.clip((t-.45)*1.5,0,1)*(.55+.45*s_)); A=np.maximum(A,.55)
    col=col*(.30+.75*np.clip(A,0,1)**1.3)[:,None] if kind!='glow' else col
    hot=np.clip(cg*.75+.33,0,1); col=mix(col,np.tile(hot,(len(P),1)),gl); OUTC[m]=np.clip(col,0,1)
has=ID>=0
for _ in range(6):                                        # bleed past every island's edge
    acc=np.zeros_like(OUTC); cnt=np.zeros((S,S),np.float32)
    for dy,dx in((0,1),(0,-1),(1,0),(-1,0)): h=np.roll(has,(dy,dx),(0,1)); acc+=np.roll(OUTC,(dy,dx),(0,1))*h[...,None]; cnt+=h
    new=(~has)&(cnt>0); OUTC[new]=acc[new]/cnt[new][:,None]; has|=new
px=np.ones((S,S,4),np.float32); px[...,:3]=OUTC
im=bpy.data.images.new('atlas',S,S); im.colorspace_settings.name='sRGB'; im.pixels.foreach_set(px.ravel()); im.pack(); open(os.path.splitext(OUT)[0]+'.tex','wb').write(struct.pack('<II',S,S)+(px[::-1]*255+.5).astype(np.uint8).tobytes())
mt=bpy.data.materials.new('ZNX atlas'); mt.use_nodes=True; p=mt.node_tree.nodes['Principled BSDF']; p.inputs['Roughness'].default_value=.6; t=mt.node_tree.nodes.new('ShaderNodeTexImage'); t.image=im; mt.node_tree.links.new(t.outputs[0],p.inputs['Base Color']); me.materials.clear(); me.materials.append(mt); me.attributes.remove(me.attributes['part'])
o.parent=arm; o.matrix_parent_inverse=arm.matrix_world.inverted(); q=o.modifiers.new('Armature','ARMATURE'); q.object=arm
exec('if LUCIA:'+TXT.split('\nif LUCIA:')[1])
