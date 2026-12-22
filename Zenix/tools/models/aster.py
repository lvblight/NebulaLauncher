"""Aster, an original armoured energy fighter made for Zenix on Jason's skeleton, sculpted from distance fields.
blender -b -P aster.py -- base.glb form out.glb     form: calm nova eclipse
Writes out.glb and out.tex (u32 w, u32 h, RGBA rows). The base file only gives the skeleton and its skin weights."""
import bpy,sys,os,math,json,struct,tempfile
import numpy as np, openvdb
from mathutils import Vector as V
from mathutils.kdtree import KDTree
BASE,FORM,OUT,*LUCIA=sys.argv[sys.argv.index('--')+1:]   # a fourth file: Lucia's skeleton, the armour refitted to her
HERE=os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=BASE)
arm=next(o for o in bpy.data.objects if o.type=='ARMATURE'); body=bpy.data.objects['char1']
names=[g.name for g in body.vertex_groups]; bm=body.data; M=np.array(body.matrix_world)
bc=np.empty(len(bm.vertices)*3); bm.vertices.foreach_get('co',bc); bc=bc.reshape(-1,3)@M[:3,:3].T+M[:3,3]
step=max(1,len(bc)//30000); kd=KDTree(len(bc[::step])); bw=[]
for i,v in enumerate(bm.vertices):
    if i%step==0: kd.insert(V(bc[i]),i//step); bw.append([(names[g.group],g.weight) for g in v.groups if g.weight>.01])
kd.balance()
for o in list(bpy.data.objects):
    if o.type=='MESH': bpy.data.objects.remove(o)
# ---- distance fields ---------------------------------------------------------------------------------------------------
L=lambda *a:np.array(a,np.float32)
def rc(p,a,b,r1,r2):
    a,b=L(*a),L(*b); ba=b-a; t=np.clip(((p-a)@ba)/(ba@ba),0,1); return np.linalg.norm(p-a-t[...,None]*ba,axis=-1)-(r1+(r2-r1)*t)
def el(p,c,r,ax=None):
    q=p-L(*c)
    if ax is not None: q=q@ax.T.astype(np.float32)
    k0=np.linalg.norm(q/L(*r),axis=-1); k1=np.linalg.norm(q/(L(*r)**2),axis=-1); return k0*(k0-1)/np.maximum(k1,1e-6)
def su(a,b,k): h=np.maximum(k-np.abs(a-b),0)/k; return np.minimum(a,b)-h*h*k*.25
def ss(a,b,k): return -su(-a,b,k)
def U(k,*d):
    r=d[0]
    for x in d[1:]: r=su(r,x,k)
    return r
def bon(a,b,up=(0,1,0)):
    x=L(*b)-L(*a); x/=np.linalg.norm(x); z=np.cross(x,L(*up)); z/=np.linalg.norm(z); return np.stack([x,np.cross(z,x),z])
SH,EL,WR=(.187,-.004,1.407),(.364,.018,1.193),(.522,-.074,1.006)
HD=L(*WR)-L(*EL); HD/=np.linalg.norm(HD); HE=L(*WR)+HD*.09
HP,KN,AN,TO=(.107,-.008,.875),(.153,-.036,.497),(.177,.043,.131),(.200,-.068,.040)
mir=lambda p:np.concatenate([np.abs(p[...,:1]),p[...,1:]],-1)
lerp=lambda a,b,t:tuple(L(*a)+(L(*b)-L(*a))*t)
def torso(p):
    p=mir(p)
    ch=el(p,(.0,-.002,1.315),(.185,.118,.165)); la=el(p,(.105,.022,1.29),(.085,.085,.17)); pe=el(p,(.078,-.070,1.345),(.092,.050,.068))
    wa=el(p,(0,-.004,1.10),(.142,.098,.17)); hi=el(p,(0,0,.955),(.158,.112,.115)); tr=rc(p,(.02,.018,1.50),(.17,.004,1.425),.072,.068)
    return U(.05,ch,la,pe,wa,hi,tr)
def neck(p): return U(.03,rc(p,(0,.012,1.44),(0,-.002,1.60),.072,.063),rc(mir(p),(.052,-.045,1.46),(.060,.0,1.61),.017,.016),rc(mir(p),(.05,.03,1.44),(.03,.03,1.60),.04,.03))
def arm_(p):
    p=mir(p); ua=bon(SH,EL); fa=bon(EL,WR)
    de=el(p,lerp(SH,EL,.12),(.094,.075,.078),ua); bi=el(p,tuple(L(*lerp(SH,EL,.56))+L(-.004,-.022,.006)),(.090,.050,.052),ua); tri=el(p,tuple(L(*lerp(SH,EL,.50))+L(.004,.026,-.004)),(.102,.048,.052),ua)
    core=rc(p,SH,EL,.050,.040); f1=el(p,lerp(EL,WR,.24),(.104,.057,.052),fa); f2=rc(p,EL,WR,.041,.029); br=el(p,tuple(L(*lerp(EL,WR,.18))+L(.018,-.012,.012)),(.075,.028,.030),fa)
    return U(.022,core,de,bi,tri,f1,f2,br)
def hand(p):
    p=mir(p); ax=bon(WR,HE,(1,0,0)); side=ax[1]; nrm=ax[2]; pc=L(*WR)+HD*.052
    d=su(el(p,tuple(pc),(.052,.040,.020),ax),rc(p,WR,tuple(pc),.027,.028),.02)
    fr=1 if side[1]<0 else -1
    for k,(s,l) in enumerate(((.030,.070),(.010,.080),(-.010,.074),(-.029,.058))):
        a=pc+HD*.038+side*s*fr; b=a+HD*l*.55+nrm*(-.012 if nrm[0]>0 else .012); c=b+HD*l*.40+nrm*(-.022 if nrm[0]>0 else .022)
        d=su(d,np.minimum(rc(p,a,b,.0112,.0104),rc(p,b,c,.0104,.0090)),.010)
    a=pc-HD*.012+side*.034*fr; b=a+HD*.032+side*.026*fr; c=b+HD*.030+side*.004*fr
    return su(d,np.minimum(rc(p,a,b,.0145,.0120),rc(p,b,c,.0120,.0100)),.014)
def folds(p,a): return a*(np.sin(p[...,2]*46+np.sin(p[...,0]*23+1.3)*1.7+p[...,1]*15)+.6*np.sin(p[...,0]*39-p[...,2]*31+p[...,1]*21))
def leg(p):
    p=mir(p); return U(.05,rc(p,HP,KN,.094,.062),el(p,(.120,-.04,.70),(.080,.080,.20)),rc(p,KN,AN,.060,.040),el(p,(.165,.030,.37),(.056,.060,.13)))

# ---- Aster: a dark suit, pale asymmetric plates, a faceless helmet with a light slit and a swept crest --------------
def suit(p): return np.minimum(U(.03,torso(p)-.004,neck(p)-.004,leg(p)-.004),arm_(p)-.003)
def shell(d,off,th): return np.abs(d-off)-th
def chest(p):
    d=shell(torso(p),.018,.008); z=p[...,2]; low=1.185+.34*np.abs(p[...,0]+.03); d=np.maximum(d,low-z)
    top=1.452-.55*np.maximum(.10-np.abs(p[...,0]),0); d=np.maximum(d,z-top); d=np.maximum(d,np.abs(p[...,0])-.172)
    return np.maximum(d,-(np.abs(p[...,0]-.045-.25*(z-1.30))-.0035))          # one slanted seam
def abdomen(p):
    d=shell(torso(p),.012,.006); z=p[...,2]; d=np.maximum(d,np.abs(z-1.10)-.062); d=np.maximum(d,np.abs(p[...,0])-.10)
    return np.maximum(d,-(np.abs(((z-1.04)%.040)-.020)-.0028))
def pauldron(p):                                                              # only the left shoulder carries the big one
    c=(.212,-.004,1.425); a=np.maximum(shell(el(p,c,(.098,.092,.088)),.0,.007),1.402-p[...,2]-.35*(p[...,0]-.21))
    b=np.maximum(shell(el(p,(.240,-.002,1.392),(.098,.088,.086)),.0,.006),1.360-p[...,2]-.55*(p[...,0]-.24)); s=p*L(-1,1,1)
    return U(.006,a,b,np.maximum(shell(el(s,(.200,-.004,1.410),(.074,.074,.070)),.0,.006),1.395-p[...,2]))
def gauntlet(p):
    q=mir(p); a=lerp(EL,WR,.30); al=(q-L(*a))@HD; ln=np.linalg.norm(L(*WR)-L(*a)); big=np.where(p[...,0]<0,.012,.0)
    d=rc(q,a,WR,.054,.046)-big*np.clip(al/ln,0,1); d=np.maximum(d,np.maximum(-al,al-ln*.96)); return np.maximum(d,-(np.abs(al-ln*.55)-.004))
def shin(p):
    q=mir(p); d=np.maximum(shell(leg(p),.014,.007),np.maximum(p[...,2]-.52+.8*np.abs(q[...,0]-.158),.17-p[...,2])); return np.maximum(d,p[...,1]-.02)
def boots(p):
    q=mir(p); d=U(.05,rc(q,lerp(KN,AN,.55),AN,.058,.056),el(q,(.186,.0,.070),(.056,.105,.062)),el(q,(.202,-.105,.046),(.054,.088,.046))); return np.maximum(np.maximum(d,.004-p[...,2]),p[...,2]-.27)
def hips(p): return np.maximum(shell(U(.03,torso(p),el(p,(0,0,.955),(.160,.114,.115))),.012,.009),np.abs(p[...,2]-1.0-.10*p[...,0])-.026)
def cloth(p):                                                                 # a half skirt on the right side
    z=p[...,2]; t=np.clip((1.0-z)/.46,0,1); r=1+.55*t+.05*np.sin(np.arctan2(p[...,1],p[...,0])*11)*t
    d=np.abs(el(p/np.stack([r,r,np.ones_like(r)],-1),(0,0,.98),(.176,.132,9.)))-.0045; return np.maximum(np.maximum(d,p[...,0]+.035-.10*t),np.maximum(z-.995,.54+.9*np.maximum(p[...,0]+.20,0)-z))
def helm(p):
    d=U(.03,el(p,(0,.004,1.700),(.096,.114,.108)),el(p,(0,-.030,1.640),(.074,.082,.078)),rc(mir(p),(.040,-.055,1.605),(0,-.092,1.592),.028,.022))
    q=mir(p); d=su(d,el(q,(.094,.004,1.668),(.012,.034,.040)),.008); return ss(d,-(-visor(p)-.0025),.004) if False else np.maximum(d,-(visor(p)-.001))
def visor(p):
    q=mir(p); z=1.668+.22*q[...,0]; return np.maximum(np.maximum(el(p,(0,-.004,1.682),(.092,.112,.100)),np.abs(p[...,2]-z)-.0125+.05*q[...,0]),p[...,1]+.035)
def core(p): return np.maximum(np.maximum(torso(p)-.036,p[...,1]),np.abs(p[...,0]+.02)+np.abs(p[...,2]-1.340)*.70-.030)
def lines(p):
    q=mir(p); ax=L(*EL)-L(*SH); ax/=np.linalg.norm(ax); al=(q-L(*SH))@ax; arm1=np.maximum(arm_(p)-.0065,np.abs(al-.165)-.005); th=np.maximum(leg(p)-.0085,np.abs(p[...,2]-.70-.25*(q[...,0]-.12))-.006)
    seam=np.maximum(rc(q,lerp(EL,WR,.30),WR,.052,.044),np.abs((q-L(*lerp(EL,WR,.30)))@HD-np.linalg.norm(L(*WR)-L(*EL))*.70*.55)-.004); return np.minimum(np.minimum(arm1,th),seam)
# ---- colours ---------------------------------------------------------------------------------------------------------
def rgb(h): return np.array([int(h[i:i+2],16)/255 for i in (1,3,5)])
GLOW,PLATE,CLOTH,GROW={'calm':('#27e0c8','#d9dde2','#0f5b63',1.0),'nova':('#ff4fb0','#f0e6ec','#6a1650',1.35),'eclipse':('#8d5bff','#3a3644','#241640',1.7)}[FORM]
PAL={'suit':'#23262e','plate':PLATE,'cloth':CLOTH,'metal':'#7b8492','glow':GLOW}
S=1024; T=np.ones((S,S,3),np.float32); CELL={}
for i,(k,h) in enumerate(PAL.items()):
    x=8+i*72; CELL[k]=(x+32,560,1000); g=np.linspace(0,1,464)[:,None]; c=rgb(h); dark=c*(.80 if k=='glow' else .38); lite=np.clip(c*1.08+(.22 if k=='glow' else .04),0,1)
    T[552:1016,x:x+64]=np.where(g>.62,c+(lite-c)*(g-.62)/.38,dark+(c-dark)*np.clip(g/.62,0,1))[:,None,:]
# ---- meshes ----------------------------------------------------------------------------------------------------------
parts=[]
def finish(name,vs,fs,uv,bone=None,smooth=60):
    me=bpy.data.meshes.new(name); me.from_pydata([tuple(map(float,v)) for v in vs],[],fs); me.update(); u=me.uv_layers.new(name='UVMap'); li=np.empty(len(me.loops),np.int32); me.loops.foreach_get('vertex_index',li)
    u.data.foreach_set('uv',np.asarray(uv,np.float32)[li].ravel()); o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o)
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o; bpy.ops.object.shade_smooth_by_angle(angle=math.radians(smooth))
    gr={}
    for i,v in enumerate(me.vertices):
        if bone: w=[(bone,1.)]
        else:
            acc={}
            for co,j,d in kd.find_n(v.co,6):
                for n,x in bw[j]: acc[n]=acc.get(n,0)+x/(d+.004)
            t=sorted(acc.items(),key=lambda e:-e[1])[:4]; s=sum(x for _,x in t) or 1; w=[(n,x/s) for n,x in t]
        for n,x in w: gr.setdefault(n,[]).append((i,x))
    for n,l in gr.items():
        g=o.vertex_groups.new(name=n)
        for i,x in l: g.add([i],x,'REPLACE')
    parts.append(o); return o
def cell_uv(k,shade): x,a,b=CELL[k]; return np.stack([np.full(len(shade),x/S),1-(a+np.clip(shade,.02,.98)*(b-a))/S],-1)
def sculpt(name,fn,lo,hi,h,k,ratio=.35,bone=None,ao=None,face=False,fn_smooth=60):
    ax=[np.arange(l,u+h,h,dtype=np.float32) for l,u in zip(lo,hi)]; P=np.stack(np.meshgrid(*ax,indexing='ij'),-1); d=fn(P).astype(np.float32)
    g=openvdb.FloatGrid(background=float(h*4)); g.copyFromArray(np.clip(d,-h*4,h*4)); pts,quads=g.convertToQuads(0.0); vs=pts*h+L(*lo); fs=[tuple(int(x) for x in q[::-1]) for q in quads]
    me=bpy.data.meshes.new('t'); me.from_pydata([tuple(map(float,v)) for v in vs],[],fs); o=bpy.data.objects.new('t',me); bpy.context.scene.collection.objects.link(o); bpy.context.view_layer.objects.active=o
    m=o.modifiers.new('d','DECIMATE'); m.ratio=ratio*.27; bpy.ops.object.modifier_apply(modifier='d'); me=o.data; n=len(me.vertices); vs=np.empty(n*3,np.float32); me.vertices.foreach_get('co',vs); vs=vs.reshape(-1,3); fs=[tuple(p.vertices) for p in me.polygons]; bpy.data.objects.remove(o)
    e=.002; G=np.stack([fn(vs+L(*(e if i==j else 0 for j in range(3))))-fn(vs-L(*(e if i==j else 0 for j in range(3)))) for i in range(3)],-1); G/=np.maximum(np.linalg.norm(G,axis=1,keepdims=True),1e-9)
    # volume outward?
    A=vs[np.array([q[0] for q in fs])]; B=vs[np.array([q[1] for q in fs])]; C=vs[np.array([q[2] for q in fs])]
    if (np.cross(B-A,C-A)*G[np.array([q[0] for q in fs])]).sum()<0: fs=[q[::-1] for q in fs]
    a=(ao or fn); sh=.5*np.clip(a(vs+G*.025)/.025,0,1)+.5*np.clip(a(vs+G*.008)/.008,0,1); shade=.10+.62*sh**1.5+.14*np.clip(G[:,2],-1,1)
    uv=cell_uv(k,shade)
    if face:
        fr=(vs[:,1]<-.030)&(G[:,1]<-.12)&(vs[:,2]>1.580); fu=np.stack([(vs[:,0]/.22+.5)*.5,1-(1.79-vs[:,2])/.22*.5],-1)
        # split where the picture ends: whole triangles take one or the other
        keep=[all(fr[i] for i in q) for q in fs]; ids={}; nv=list(vs); nu=list(uv); nf=[]
        for q,kp in zip(fs,keep):
            if kp:
                r=[]
                for i in q:
                    if i not in ids: ids[i]=len(nv); nv.append(vs[i]); nu.append(fu[i])
                    r.append(ids[i])
                nf.append(tuple(r))
            else: nf.append(q)
        vs,uv,fs=np.array(nv),np.array(nu),nf
    print('PART',name,len(vs),len(fs)); return finish(name,vs,fs,uv,bone,fn_smooth)
def lock(root,mid,tip,w,flat=.62,n=7,s=6):
    a,b,c=map(lambda q:L(*q),(root,mid,tip)); vs=[];uv=[];pr=None
    for i in range(n):
        t=i/(n-1); q=(1-t)**2*a+2*t*(1-t)*b+t*t*c; d=2*(1-t)*(b-a)+2*t*(c-b); d/=np.linalg.norm(d)+1e-9; out=q-L(0,.01,1.70); out-=d*(out@d); out/=np.linalg.norm(out)+1e-9; sd=np.cross(d,out); r=w*(1-t**1.55)*(1 if t>.02 else .92)
        for k in range(s):
            g=2*math.pi*k/s; ridge=1+.10*(k%2); vs.append(q+sd*math.cos(g)*r*ridge+out*math.sin(g)*r*flat*ridge); uv.append(.34+.50*max(0,math.sin(g))+.16*t-(.16 if k%2 else 0)-(.25*(1-t)**6))
    fs=[(i*s+k,i*s+(k+1)%s,(i+1)*s+(k+1)%s,(i+1)*s+k) for i in range(n-1) for k in range(s)]
    A,B_,C=(vs[x] for x in fs[0][:3]); 
    if np.cross(B_-A,C-A)@(A-(a))<0: fs=[f_[::-1] for f_ in fs]
    return vs,fs,uv

sculpt('suit',suit,(-.56,-.20,.06),(.56,.20,1.62),.0065,'suit',.30)
sculpt('hands',lambda p:hand(p)-.002,(-.70,-.22,.78),(.70,.02,1.04),.004,'suit',.35)
sculpt('chest',chest,(-.22,-.20,1.15),(.22,.18,1.50),.003,'plate',.14)
sculpt('abdomen',abdomen,(-.18,-.16,1.02),(.18,.15,1.18),.003,'metal',.16)
sculpt('pauldron',pauldron,(-.32,-.13,1.30),(.37,.13,1.55),.0045,'plate',.30)
sculpt('gauntlet',gauntlet,(-.62,-.18,.92),(.62,.09,1.20),.0045,'plate',.30)
sculpt('shin',shin,(-.30,-.16,.14),(.30,.06,.56),.0035,'plate',.16)
sculpt('boots',boots,(-.30,-.23,-.01),(.30,.15,.30),.006,'metal',.30)
sculpt('hips',hips,(-.24,-.19,.92),(.24,.19,1.06),.0035,'metal',.16)
sculpt('cloth',cloth,(-.36,-.27,.50),(.10,.27,1.02),.0035,'cloth',.14)
sculpt('helm',helm,(-.13,-.15,1.53),(.13,.14,1.83),.0028,'plate',.22,'Head')
sculpt('visor',visor,(-.11,-.13,1.62),(.11,.0,1.73),.002,'glow',.25,'Head')
sculpt('core',core,(-.07,-.21,1.28),(.05,-.06,1.40),.0025,'glow',.50)
sculpt('lines',lines,(-.60,-.18,.66),(.60,.14,1.42),.0045,'glow',.40)
# the crest: five blades of light swept back from the brow, longer as the form rises
vs,fs,sh_=[],[],[]
for x,z,l,w in ((0,1.800,.23,.026),(.030,1.790,.19,.020),(-.030,1.790,.19,.020),(.058,1.765,.14,.016),(-.058,1.765,.14,.016)):
    l*=GROW; a,b,c=lock((x,-.035,z-.012),(x*1.3,.05+l*.35,z+.045*GROW),(x*1.9,.05+l,z-.01+.05*(GROW-1)),w,.45); o0=len(vs); vs+=a; fs+=[tuple(q+o0 for q in f_) for f_ in b]; sh_+=c
finish('crest',vs,fs,cell_uv('glow',np.array(sh_)),'Head',35)
# ---- one mesh, one picture, export -----------------------------------------------------------------------------------
im=bpy.data.images.new('atlas',S,S); im.colorspace_settings.name='sRGB'; px=np.ones((S,S,4),np.float32); px[...,:3]=np.clip(T,0,1); im.pixels.foreach_set(px[::-1].ravel()); im.pack()
open(os.path.splitext(OUT)[0]+'.tex','wb').write(struct.pack('<II',S,S)+(px*255+.5).astype(np.uint8).tobytes())
mt=bpy.data.materials.new('ZNX atlas'); mt.use_nodes=True; p=mt.node_tree.nodes['Principled BSDF']; p.inputs['Roughness'].default_value=.75; t=mt.node_tree.nodes.new('ShaderNodeTexImage'); t.image=im; mt.node_tree.links.new(t.outputs[0],p.inputs['Base Color'])
bpy.ops.object.select_all(action='DESELECT')
for o in parts: o.data.materials.clear(); o.data.materials.append(mt); o.select_set(True)
bpy.context.view_layer.objects.active=parts[0]; bpy.ops.object.join(); o=bpy.context.active_object; o.name='char1'
o.parent=arm; o.matrix_parent_inverse=arm.matrix_world.inverted(); q=o.modifiers.new('Armature','ARMATURE'); q.object=arm
if LUCIA:                                  # each bone's piece is moved, turned, stretched to her bone and slimmed, then blended
    from mathutils import Matrix
    J={b.name:arm.matrix_world@b.head_local for b in arm.data.bones}; seen=set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=LUCIA[0]); new=[x for x in bpy.data.objects if x not in seen]; her=next(x for x in new if x.type=='ARMATURE')
    for x in new:
        if x.type=='MESH': bpy.data.objects.remove(x)
    H={b.name:her.matrix_world@b.head_local for b in her.data.bones}; F={}
    CH={'Spine02':('Spine01',.84),'Spine01':('Spine',.84),'Spine':('neck',.84),'neck':('Head',.80)}
    for sd in ('Left','Right'): CH.update({sd+'Shoulder':(sd+'Arm',.80),sd+'Arm':(sd+'ForeArm',.76),sd+'ForeArm':(sd+'Hand',.78),sd+'UpLeg':(sd+'Leg',.88),sd+'Leg':(sd+'Foot',.86),sd+'Foot':(sd+'ToeBase',.88)})
    for n in J:
        c,k=CH.get(n,(None,{'Hips':.90,'Head':.90}.get(n,.86))); R=Matrix.Identity(3); u=None; q=1.
        ref=n if c else n.replace('Hand','ForeArm').replace('ToeBase','Foot')
        if ref in CH:
            c2=CH[ref][0]; dj=J[c2]-J[ref]; dh=H[c2]-H[ref]; R=dj.rotation_difference(dh).to_matrix(); u=dj.normalized(); q=dh.length/dj.length if c else k
        F[n]=(J[n],H[n],R,u,k,q)
    gn=[g.name for g in o.vertex_groups]
    for v in o.data.vertices:
        r=V((0,0,0)); tw=0
        for g in v.groups:
            a,b,R,u,k,q=F[gn[g.group]]; d=v.co-a; d=d*k if u is None else (d-u*d.dot(u))*k+u*d.dot(u)*q; r+=(b+R@d)*g.weight; tw+=g.weight
        v.co=r/tw
    o.modifiers.clear(); bpy.data.objects.remove(arm); arm=her; o.parent=arm; o.matrix_parent_inverse=arm.matrix_world.inverted(); q=o.modifiers.new('Armature','ARMATURE'); q.object=arm
o.data.calc_loop_triangles(); print('TRIS',len(o.data.loop_triangles),'VERTS',len(o.data.vertices))
bpy.ops.export_scene.gltf(filepath=OUT,export_format='GLB',export_skins=True,export_yup=True,export_image_format='JPEG',export_jpeg_quality=92,export_animations=False); print('OK',os.path.getsize(OUT))
