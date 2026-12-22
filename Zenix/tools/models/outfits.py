"""Zenix 3D outfits for Jason. blender -b -P build.py -- quai|foret out.glb   (parts are skinned to the base skeleton)"""
import bpy,bmesh,sys,math,os
import numpy as np
from mathutils import Vector as V, Matrix, Quaternion
from mathutils.bvhtree import BVHTree
a=sys.argv[sys.argv.index('--')+1:]; KIND,OUT=a[0],a[1]; HERE=os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=HERE+'/zenix-operator-jason.glb')
arm=next(o for o in bpy.data.objects if o.type=='ARMATURE'); body=bpy.data.objects['char1']
for o in list(bpy.data.objects):
    if o.type=='MESH' and o is not body: bpy.data.objects.remove(o)
def lin(h):
    c=[int(h[i:i+2],16)/255 for i in (1,3,5)]; return tuple(x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in c)
def srgb(h): return np.array([int(h[i:i+2],16)/255 for i in (1,3,5)])
def pix(im):
    p=np.empty(im.size[0]*im.size[1]*4,dtype=np.float32); im.pixels.foreach_get(p); return p.reshape(im.size[1],im.size[0],4)
# ---- textures: keep skin and black gear as they were, repaint the cloth in a softer multicam -------------------------
cam=next(i for i in bpy.data.images if i.name.startswith('rig_basecolor')); P=pix(cam)
oi=bpy.data.images.load(HERE+'/orig.jpg'); O=pix(oi)
H,W=P.shape[:2]
if O.shape!=P.shape: raise SystemExit('texture size %s %s'%(O.shape,P.shape))
diff=np.abs(P[...,:3]-O[...,:3]).max(-1); r,g,b=O[...,0],O[...,1],O[...,2]
skin=(r>g+.05)&(g>b-.02)&(r>.38)&(r-b>.13)
same=diff<.05
cloth=~same
pal_in=np.array([srgb(x) for x in ('#1f2733','#4a3322','#6f7d45','#d6c79b','#a9824f')])
pal_out=np.array([srgb(x) for x in (('#463f30','#645039','#767853','#ab9b76','#8b724d') if KIND=='quai' else ('#3b3a28','#5a4631','#6b7049','#a3966f','#85734d'))])
C=P[...,:3]; idx=np.stack([((C-q)**2).sum(-1) for q in pal_in],-1); w=1/(idx+.004)**2; w/=w.sum(-1,keepdims=True)
new=(w[...,None]*pal_out[None,None]).sum(2)
shade=np.clip(O[...,:3].mean(-1)/max(.05,float(O[...,:3].mean(-1)[cloth].mean())),.55,1.35)[...,None]
new=np.clip(new*(.45+.55*shade),0,1)
P2=P.copy(); P2[...,:3]=np.where(cloth[...,None],new,P[...,:3])
# ---- body mesh: positions, colours, regions -------------------------------------------------------------------------
me=body.data; mw=body.matrix_world; nv=len(me.vertices)
co=np.empty(nv*3); me.vertices.foreach_get('co',co); co=co.reshape(-1,3); M=np.array(mw); co=co@M[:3,:3].T+M[:3,3]
uvl=me.uv_layers.active; uv=np.empty(len(me.loops)*2); uvl.data.foreach_get('uv',uv); uv=uv.reshape(-1,2)
li=np.empty(len(me.loops),dtype=np.int32); me.loops.foreach_get('vertex_index',li)
# face area: original eyes, brows and skin back
f_ok=(np.abs(co[:,0])<.062)&(co[:,1]<-.055)&(co[:,2]>1.535)&(co[:,2]<1.675)
px=np.clip((uv[:,0]*W).astype(int),0,W-1); py=np.clip((uv[:,1]*H).astype(int),0,H-1)
isface=f_ok[li]; mask=np.zeros((H,W),bool); mask[py[isface],px[isface]]=True
for _ in range(5): mask=mask|np.roll(mask,1,0)|np.roll(mask,-1,0)|np.roll(mask,1,1)|np.roll(mask,-1,1)
P2[mask]=O[mask]
def region(sel,grow=5):
    # every texel of the chosen triangles, not only their corners
    t=TL[sel[li[TL]].all(1)]; m=np.zeros((H,W),bool)
    for a_ in range(9):
        for b_ in range(9-a_):
            c_=8-a_-b_; q=(uv[t[:,0]]*a_+uv[t[:,1]]*b_+uv[t[:,2]]*c_)/8; m[np.clip((q[:,1]*H).astype(int),0,H-1),np.clip((q[:,0]*W).astype(int),0,W-1)]=True
    for _ in range(grow): m=m|np.roll(m,1,0)|np.roll(m,-1,0)|np.roll(m,1,1)|np.roll(m,-1,1)
    return m
me.calc_loop_triangles(); TL=np.empty(len(me.loop_triangles)*3,dtype=np.int32); me.loop_triangles.foreach_get('loops',TL); TL=TL.reshape(-1,3)
gn={g_.name:g_.index for g_ in body.vertex_groups}
dom=np.array([max(v.groups,key=lambda e:e.weight).group if v.groups else -1 for v in me.vertices])
isin=lambda *n_: np.isin(dom,[gn[x] for x in n_ if x in gn])
def dye(m,hexc,keep=.6):
    L_=O[...,:3].mean(-1); ref=float(np.median(L_[m])); sh=np.clip(L_/max(ref,.05),.6,1.4)
    rng=np.random.default_rng(1); weave=1+.05*(rng.random((H,W))-.5)
    P2[m,:3]=np.clip(srgb(hexc)*((1-keep)+keep*sh[m])[:,None]*weave[m][:,None],0,1)
hd=isin('Head','neck','head_end','headfront')
low=hd&(co[:,2]<(1.628 if KIND=='quai' else 1.70))&(co[:,2]>1.44)
low|=(co[:,2]>1.42)&(co[:,2]<1.53)&(np.hypot(co[:,0],co[:,1]+.01)<.10)
face_px=region(low&(np.hypot(co[:,0],co[:,1]+.01)<.125),2)&(((r>g+.015)&(r>.12)&same)|skin)
face_px|=region(hd&(np.abs(co[:,0])<.05)&(co[:,1]<-.080)&(co[:,2]>1.540)&(co[:,2]<(1.628 if KIND=='quai' else 1.70)),4)
dye(face_px,'#6d6350' if KIND=='quai' else '#8f7a5a',.25)
if KIND=='foret':
    vest=isin('Spine','Spine01','Spine02')&(co[:,2]>1.05)&(co[:,2]<1.40)&(np.abs(co[:,0])<.185)
    dye(region(vest,4)&cloth,'#85704f',.75)
    dye(region(isin('LeftHand','RightHand'),4),'#55585c',.5)
cam.pixels.foreach_set(P2.astype(np.float32).ravel()); cam.update(); cam.pack()
gi={g_.index:g_.name for g_ in body.vertex_groups}
head=np.zeros(nv,bool)
for v in me.vertices:
    if v.groups:
        q=max(v.groups,key=lambda e:e.weight); head[v.index]=gi[q.group] in('Head','neck','head_end','headfront')
_k=np.round(co,5); _u,_inv=np.unique(_k,axis=0,return_inverse=True); _inv=_inv.ravel(); _p=_u.copy()
_e=np.empty(len(me.edges)*2,dtype=np.int32); me.edges.foreach_get('vertices',_e); _e=_inv[_e.reshape(-1,2)]
_z=np.where(np.abs(_u[:,0])<.05,1,0)*(_u[:,1]<-.075)*np.clip((_u[:,2]-1.540)/.012,0,1)*np.clip((1.630-_u[:,2])/.012,0,1)*np.clip((.05-np.abs(_u[:,0]))/.012,0,1)
for _ in range(60):
    _s=np.zeros_like(_p); _n=np.zeros(len(_p)); np.add.at(_s,_e[:,0],_p[_e[:,1]]); np.add.at(_s,_e[:,1],_p[_e[:,0]]); np.add.at(_n,_e[:,0],1); np.add.at(_n,_e[:,1],1)
    _p+=(_s/np.maximum(_n,1)[:,None]-_p)*(_z*.6)[:,None]
co=_p[_inv]; _l=(co-M[:3,3])@np.linalg.inv(M[:3,:3]).T; me.vertices.foreach_set('co',_l.ravel()); me.update()
vskin=np.zeros(nv); cnt=np.zeros(nv); np.add.at(vskin,li,(skin)[py,px]); np.add.at(cnt,li,1); vskin=vskin/np.maximum(cnt,1)>.5
bpy.context.view_layer.update()
def tree():
    bm=bmesh.new(); bm.from_mesh(me); bm.transform(mw); t=BVHTree.FromBMesh(bm); bm.free(); return t
T=tree()
def hit(o,d):
    q=T.ray_cast(V(o),V(d).normalized()); return (q[0],q[1]) if q[0] else None
# ---- helpers --------------------------------------------------------------------------------------------------------
def noise_img(name,h,amp,rib=0,n=256):
    rng=np.random.default_rng(3); c=srgb(h); y,x=np.mgrid[0:n,0:n]
    t=1+amp*(rng.random((n,n))-.5)+(amp*np.sin(x*2*np.pi*rib/n)*np.cos(y*2*np.pi*rib/n) if rib else 0)
    im=bpy.data.images.new(name,n,n); q=np.ones((n,n,4),np.float32); q[...,:3]=np.clip(c*t[...,None],0,1); im.pixels.foreach_set(q.ravel()); im.pack(); return im
def mat(name,h,rough=.6,metal=0,img=None):
    m=bpy.data.materials.get(name)
    if m: return m
    m=bpy.data.materials.new(name); m.use_nodes=True; p=m.node_tree.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value=(*lin(h),1); p.inputs['Roughness'].default_value=rough; p.inputs['Metallic'].default_value=metal
    if img:
        t=m.node_tree.nodes.new('ShaderNodeTexImage'); t.image=img; m.node_tree.links.new(t.outputs[0],p.inputs['Base Color'])
    return m
parts=[]
def add(o,m,bone,smooth=True,bevel=0):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    if bevel:
        q=o.modifiers.new('b','BEVEL'); q.width=bevel; q.segments=2; q.limit_method='ANGLE'; bpy.ops.object.modifier_apply(modifier='b')
    o.data.materials.clear(); o.data.materials.append(m)
    if smooth: bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
    parts.append((o,bone)); return o
def box(c,s,m,bone,rot=None,bevel=.003):
    bpy.ops.mesh.primitive_cube_add(size=1,location=c); o=bpy.context.active_object; o.scale=s
    if rot is not None: o.rotation_mode='QUATERNION'; o.rotation_quaternion=rot
    return add(o,m,bone,bevel=bevel)
def tube(p,q,rad,m,bone,n=20,rad2=None):
    p,q=V(p),V(q); d=q-p
    bpy.ops.mesh.primitive_cone_add(vertices=n,radius1=rad,radius2=rad if rad2 is None else rad2,depth=d.length,location=(p+q)/2)
    o=bpy.context.active_object; o.rotation_mode='QUATERNION'; o.rotation_quaternion=d.to_track_quat('Z','Y'); return add(o,m,bone,bevel=min(rad*.2,.002))
def ball(c,r,m,bone,s=(1,1,1)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r,location=c,segments=32,ring_count=20); o=bpy.context.active_object; o.scale=s; return add(o,m,bone)
def mesh(name,vs,fs,m,bone,uvs=None,smooth=True):
    d=bpy.data.meshes.new(name); d.from_pydata([tuple(v) for v in vs],[],fs); d.update()
    if uvs is not None:
        u=d.uv_layers.new(name='UVMap')
        for p in d.polygons:
            for l in p.loop_indices: u.data[l].uv=uvs[d.loops[l].vertex_index]
    o=bpy.data.objects.new(name,d); bpy.context.scene.collection.objects.link(o); return add(o,m,bone,smooth)
def patch(o,d,size,m,bone,lift=.004,n=10):
    """A cloth patch laid on the surface: a grid ray-cast onto the body, so it follows the folds."""
    c=hit(o,d); assert c,'patch'
    nor=V(d).normalized()*-1; up=V((0,0,1)); up=(up-nor*up.dot(nor)).normalized(); right=up.cross(nor).normalized(); o0=c[0]+nor*.12
    vs=[];uvs=[]
    dep=[]
    for j in range(n+1):
        for i in range(n+1):
            q=o0+right*((i/n-.5)*size[0])+up*((j/n-.5)*size[1]); h_=hit(q,-nor); dep.append((q,(h_[0]-q).length if h_ and (h_[0]-q).length<.2 else .12)); uvs.append((i/n,j/n))
    D=np.array([x[1] for x in dep]).reshape(n+1,n+1)
    D=np.minimum(D,np.median(D)+.01)
    for _ in range(6): D=np.minimum(D,(np.roll(D,1,0)+np.roll(D,-1,0)+np.roll(D,1,1)+np.roll(D,-1,1))/4) if False else D
    # flatten: a plane fitted over the highest points
    jj,ii=np.mgrid[0:n+1,0:n+1]; A=np.c_[ii.ravel(),jj.ravel(),np.ones((n+1)**2)]; k=np.linalg.lstsq(A,D.ravel(),rcond=None)[0]; F=(A@k); F+= np.minimum(0,(D.ravel()-F)).min()*.6
    vs=[dep[t][0]-nor*(F[t]-lift) for t in range(len(dep))]
    fs=[(j*(n+1)+i,j*(n+1)+i+1,(j+1)*(n+1)+i+1,(j+1)*(n+1)+i) for j in range(n) for i in range(n)]
    ob=mesh('patch',vs,fs,m,bone,uvs); q=ob.modifiers.new('s','SOLIDIFY'); q.thickness=.004; q.offset=-1; bpy.context.view_layer.objects.active=ob; bpy.ops.object.modifier_apply(modifier='s'); return c[0]
def band(z,cx,cy,m,bone,hgt=.03,lift=.006,n=40):
    """A strap around a limb at height z."""
    vs=[]
    for k in range(n):
        t=2*math.pi*k/n; d=V((math.cos(t),math.sin(t),0)); rr=[]
        for dz in (-hgt/2,hgt/2):
            _st=.17 if d.x*cx>=0 else min(.17,(abs(cx)-.004)/max(.001,abs(d.x))); h_=hit(V((cx,cy,z+dz))+d*_st,-d); rr.append(min((h_[0]-V((cx,cy,z+dz))).length if h_ else .08,_st-.004))
        R=max(rr)+lift
        for dz,q in ((-hgt/2,R),(hgt/2,R),(hgt/2,R-.02),(-hgt/2,R-.02)): vs.append(V((cx,cy,z+dz))+d*q)
    R=[(vs[4*k]-V((cx,cy,z-hgt/2))).length for k in range(n)]
    fs=[(4*k+i,4*((k+1)%n)+i,4*((k+1)%n)+(i+1)%4,4*k+(i+1)%4) for k in range(n) for i in range(4)]
    return mesh('strap',vs,fs,m,bone)
def shell(sel,lift,m,bone,it=12,name='cagoule'):
    """A cloth layer made from the body's own faces: it can't cut through them."""
    bm=bmesh.new(); bm.from_mesh(me); bm.transform(mw); bm.verts.ensure_lookup_table(); keep=set(np.nonzero(sel)[0].tolist())
    bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.index not in keep],context='VERTS')
    bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=.0006)
    for _ in range(it): bmesh.ops.smooth_vert(bm,verts=[v for v in bm.verts if not v.is_boundary],factor=.5,use_axis_x=True,use_axis_y=True,use_axis_z=True)
    bm.normal_update()
    for v in bm.verts: v.co+=v.normal*lift
    d=bpy.data.meshes.new(name); u=bm.loops.layers.uv.active or bm.loops.layers.uv.new('UVMap')
    for f in bm.faces:
        for l in f.loops: l[u].uv=(l.vert.co.x*9+l.vert.co.y*5,l.vert.co.z*9)
    bm.to_mesh(d); bm.free(); o=bpy.data.objects.new(name,d); bpy.context.scene.collection.objects.link(o)
    dm=o.modifiers.new('d','DECIMATE'); bpy.context.view_layer.objects.active=o; dm.ratio=.5; bpy.ops.object.modifier_apply(modifier='d'); return add(o,m,bone)
black=mat('ZNX black polymer','#1c1d1f',.55); rub=mat('ZNX rubber','#111214',.85); tan=mat('ZNX tan polymer','#9b8763',.6); fde=mat('ZNX dark earth','#7d6a4b',.5,.2)
steel=mat('ZNX dark steel','#2a2c30',.35,.8); web=mat('ZNX tan webbing','#8d7b58',.95,0,noise_img('web','#8d7b58',.25,32)); glass=mat('ZNX lens','#0a1c26',.05,.6)
HC=V((0,-.012,1.665))
def headset(m):
    for s in (1,-1):
        h_=hit((s*.4,.018,1.635),(-s,0,0)); x=h_[0].x
        bpy.ops.mesh.primitive_cylinder_add(vertices=40,radius=.037,depth=.034,location=(x+s*.010,.018,1.635),rotation=(0,math.pi/2,0)); o=bpy.context.active_object; o.scale=(1.18,.92,1); add(o,m,'Head',bevel=.008)
        bpy.ops.mesh.primitive_torus_add(major_radius=.035,minor_radius=.009,location=(x-s*.006,.018,1.635),rotation=(0,math.pi/2,0)); o=bpy.context.active_object; o.scale=(1.18,.92,1); add(o,rub,'Head')
        h2=hit((s*.4,.02,1.70),(-s,0,0)); tube((x+s*.012,.02,1.655),(h2[0].x+s*.006,.02,1.705),.005,black,'Head'); box((x+s*.028,.018,1.635),(.004,.03,.035),black,'Head')
        if s>0:
            p=[V((x+.016,-.012,1.612)),V((x+.004,-.065,1.578)),V((.045,-.128,1.562))]; tube(p[0],p[1],.0032,black,'Head',12); tube(p[1],p[2],.0032,black,'Head',12); ball(p[2],.010,rub,'Head',(1.3,.8,.8))
def rifle(kind,origin,q,bone):
    """Slung rifle. Local axes: +X towards the muzzle, +Z up."""
    R=q.to_matrix().to_4x4(); o0=V(origin)
    def L(x,y,z): return o0+(R@V((x,y,z)))
    c1,c2=(fde,black) if kind=='ar' else (black,steel)
    B=lambda c,s,m,rot=0,bv=.003: box(L(*c),s,m,bone,q@Quaternion((0,1,0),rot),bv)
    if kind=='ar':
        B((0,0,0),(.20,.034,.052),c1); B((-.01,0,.034),(.21,.026,.02),c1); B((.235,0,.022),(.27,.042,.046),c1,0,.008)
        for k in range(9): B((.12+k*.028,0,.050),(.014,.022,.009),c1,0,.001)
        for k in range(6):
            for s in(1,-1): B((.135+k*.04,s*.0215,.022),(.024,.002,.011),rub,0,.0005)
        tube(L(.37,0,.022),L(.41,0,.022),.009,steel,bone); tube(L(.40,0,.022),L(.56,0,.022),.019,c1,bone,28)
        for k in range(5): tube(L(.42+k*.028,0,.022),L(.424+k*.028,0,.022),.0202,rub,bone,28)
        tube(L(-.10,0,.018),L(-.23,0,.018),.015,steel,bone); B((-.215,0,-.002),(.13,.036,.05),c1,.0,.01); B((-.283,0,-.02),(.018,.038,.105),rub,0,.006)
        B((-.065,0,-.062),(.036,.028,.085),c1,.35,.008); B((.05,0,-.075),(.062,.024,.125),c1,-.12,.004); B((.05,0,-.142),(.066,.028,.014),rub,-.12)
        tube(L(-.06,0,.082),L(.10,0,.082),.016,black,bone,28); tube(L(.10,0,.082),L(.15,0,.082),.017,black,bone,28,.026); tube(L(.148,0,.082),L(.151,0,.082),.023,glass,bone,28); tube(L(-.06,0,.082),L(-.095,0,.082),.02,black,bone,28)
        for x in(-.03,.07): B((x,0,.058),(.02,.03,.03),black)
        tube(L(.02,0,.098),L(.02,0,.115),.011,black,bone); B((.19,-.036,.03),(.09,.03,.034),black,0,.006); tube(L(.235,-.036,.03),L(.27,-.036,.03),.014,black,bone,24,.019); B((.23,0,-.022),(.05,.026,.05),c1,.2,.008)
    else:
        B((-.02,0,0),(.27,.044,.07),c1,0,.01); B((.215,0,.008),(.22,.05,.062),c1,0,.014); B((.03,0,.085),(.34,.026,.016),c1,0,.005)
        B((-.09,0,.058),(.03,.026,.05),c1,.25); B((.17,0,.06),(.03,.026,.05),c1,-.25)
        for k in range(5):
            for s in(1,-1): B((.135+k*.036,s*.0255,.012),(.022,.002,.014),rub,0,.0005)
        tube(L(.32,0,.014),L(.44,0,.014),.0095,steel,bone); tube(L(.43,0,.014),L(.485,0,.014),.0135,steel,bone,24)
        B((-.105,0,-.066),(.04,.032,.09),c1,.35,.009); B((-.055,0,-.058),(.07,.008,.006),c1); B((-.25,0,-.012),(.20,.03,.075),c1,.06,.012); B((-.352,0,-.02),(.02,.036,.115),rub,.03,.007)
        for k,(x,z,t) in enumerate(((.045,-.065,-.1),(.054,-.10,-.22),(.068,-.135,-.36),(.086,-.166,-.5))): B((x,0,z),(.058,.026,.044),steel,t,.003)
        B((.0,0,.122),(.075,.042,.052),black,0,.006); tube(L(.036,0,.125),L(.041,0,.125),.017,glass,bone,24)
        for x in(-.10,.17): B((x,0,.104),(.014,.012,.026),black)
        B((.24,0,-.055),(.034,.032,.075),c1,0,.008)
    return L
def sling(pts,m,bone):
    for p,q in zip(pts,pts[1:]):
        p,q=V(p),V(q); d=(q-p); mid=(p+q)/2; rot=d.to_track_quat('X','Y'); box(mid,(d.length+.006,.004,.03),m,bone,rot,.001)
face=head&vskin
# ==== outfit 1: the quay (beanie, V shield, slung tan rifle) ==========================================================
if KIND=='quai':
    # The helmet and its straps go; the gaiter and the beanie close what was under them.
    kill=head&(co[:,2]>1.505)&~((np.abs(co[:,0])<.082)&(co[:,1]<-.040)&(co[:,2]>1.53)&(co[:,2]<1.677)&(vskin|((np.abs(co[:,0])<.05)&(co[:,1]<-.095))))
    ff=BVHTree.FromPolygons([V(c) for c in co],[tuple(p.vertices) for p in me.polygons if not kill[list(p.vertices)].any() and head[list(p.vertices)].all()]); kill|=head&(co[:,2]>1.505)&(co[:,2]<1.606)
    knit=mat('ZNX beanie knit','#5a5b5c',.95,0,noise_img('knit','#5a5b5c',.22,64)); gait=mat('ZNX neck gaiter','#6d6350',.95,0,noise_img('gait','#6d6350',.18,48))
    n,m_=64,26; vs=[];uvs=[];rx,ry,rz=.085,.107,.118
    for j in range(m_+1):
        ph=j/m_
        for i in range(n):
            t=2*math.pi*i/n; fr=-math.sin(t); rim=1.672+.008*max(0,fr)-.052*max(0,-fr)-.026*abs(math.cos(t)); top=HC.z+rz
            e=math.sin(ph*math.pi/2); z=rim+(top-rim)*e; k=max(0,1-((z-HC.z)/rz)**2.7)**(1/2.2) if z>HC.z else 1
            fold=.0055 if ph<.36 else (.0055*(1-(ph-.36)/.03) if ph<.39 else 0)
            vs.append(V((math.cos(t)*(rx*k+fold),HC.y+.008+math.sin(t)*(ry*k+fold),z))); uvs.append((i/n*4,ph*3))
    fs=[(j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i) for j in range(m_) for i in range(n)]
    be=mesh('beanie',vs,fs,knit,'Head',uvs)
    # An original line motif on the brim (a gull and waves, not a brand's logo).
    white=mat('ZNX embroidery','#e6e6e2',.9)
    def brim(u,v_):
        t=-math.pi/2+u; j=HC.z+.034+v_; k=max(0,1-((j-HC.z)/rz)**2.7)**(1/2.2); return V((math.cos(t)*(rx*k+.007),HC.y+.008+math.sin(t)*(ry*k+.007),j))
    for L_ in ([(-.42,.012),(-.25,.026),(-.1,.012),(0,.004),(.1,.012),(.25,.028),(.45,.016)],[(-.1,.012),(0,.018),(.1,.012)],[(-.45,-.006),(-.3,0),(-.15,-.006),(0,0),(.15,-.006),(.3,0),(.45,-.006)]):
        for p,q in zip(L_,L_[1:]): tube(brim(*p),brim(*q),.0013,white,'Head',8)
    # Gaiter: rings from under the eyes down into the collar.
    n=48; vs=[];uvs=[]; rows=((1.640,.070,.098,-.004),(1.627,.0705,.099,-.004),(1.612,.071,.100,-.004),(1.600,.074,.106,-.005),(1.580,.074,.106,-.006),(1.560,.072,.101,-.006),(1.540,.069,.090,-.004),(1.520,.067,.078,.0),(1.500,.069,.074,.004),(1.475,.075,.078,.006))
    for j,(z,x_,y_,c_) in enumerate(rows):
        for i in range(n):
            t=2*math.pi*i/n; fr=max(0,-math.sin(t)); w_=.0015*math.sin(i*1.7+j*2.1)
            nose=.012*math.exp(-((t-1.5*math.pi)/.22)**2)*max(0,1-abs(z-1.60)/.03)
            zz=z+(.085*(1-min(1,fr/.70))**.7 if j==0 else .03*(1-min(1,fr/.75)) if j==1 else 0); zz-=(.012*min(1,fr/.75) if j==0 else 0)
            dx,dy=math.cos(t),math.sin(t); ex=math.hypot(dx*x_,dy*y_)+w_; dr=V((dx*x_,dy*y_,0)).normalized(); hh=ff.ray_cast(V((0,c_,zz))+dr*.2,-dr)
            if hh[0] is not None and fr>0: ex=max(ex if fr<.35 else 0,(hh[0]-V((0,c_,zz))).length+.0045)
            vs.append(V((0,c_,zz))+dr*ex); uvs.append((i/n*4,j*.4))
    fs=[(j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i) for j in range(len(rows)-1) for i in range(n)]
    ga=mesh('gaiter',vs,fs,gait,'Head',uvs)
    for o in (ga,be):
        q=o.modifiers.new('s','SUBSURF'); q.levels=1; bpy.context.view_layer.objects.active=o; bpy.ops.object.modifier_apply(modifier='s')
        s_=o.modifiers.new('t','SOLIDIFY'); s_.thickness=.003; s_.offset=-1; bpy.ops.object.modifier_apply(modifier='t')
    ball((0,.012,1.668),1,gait,'Head',(.077,.088,.098))
    # V shield
    n=256; im=bpy.data.images.new('vshield',n,n); q=np.ones((n,n,4),np.float32); yy,xx=np.mgrid[0:n,0:n]; x=(xx/n-.5)*2; y=(yy/n-.5)*2
    inside=np.where(y>-.05,np.abs(x)<.86,np.abs(x)<.86*np.sqrt(np.clip(1-((y+.05)/-.93)**2,0,1)))&(y<.9); ins2=np.where(y>-.05,np.abs(x)<.76,np.abs(x)<.76*np.sqrt(np.clip(1-((y+.05)/-.83)**2,0,1)))&(y<.8)
    q[...,:3]=srgb('#8b7a58'); q[inside,:3]=srgb('#4d2a26'); q[ins2,:3]=srgb('#cdbf9d')
    vy=(y+.52)/1.0; v1=(np.abs(np.abs(x)-.46*vy)<.115)&(vy>0)&(vy<1); v1|=(np.abs(np.abs(x)-.46)<.2)&(vy>.92)&(vy<1.0); q[v1,:3]=srgb('#6e1f22')
    im.pixels.foreach_set(q.ravel()); im.pack()
    patch((.07,-.6,1.345),(0,1,0),(.085,.095),mat('ZNX V shield','#ffffff',.95,0,im),'Spine')
    q=(Matrix.Rotation(math.radians(180),3,'Z')@Matrix.Rotation(math.radians(-52),3,'Y')).to_quaternion()
    q=Quaternion(V((0,1,0)),math.radians(125)).normalized()
    front=min(hit((x,-.6,z),(0,1,0))[0].y for x in(-.1,0,.1) for z in(1.12,1.2,1.3))
    q=Quaternion((0,1,0),math.radians(58)); L=rifle('ar',(.0,front-.030,1.215),q,'Spine')
    sling([L(-.22,.0,.03),(-.17,-.13,1.47),(-.10,-.06,1.51)],web,'Spine'); sling([L(.30,.0,.0),(.17,-.16,1.12),(.20,-.02,1.10)],web,'Spine')
# ==== outfit 2: the forest (helmet, headset, glasses, balaclava, light sticks, black rifle) ===========================
else:
    kill=np.zeros(nv,bool)
    bal=mat('ZNX balaclava','#8f7a5a',.95,0,noise_img('bal','#8f7a5a',.16,64))
    sel=face.copy()
    # close the small non-skin specks (lips, stubble) inside the face
    sel|=head&(np.abs(co[:,0])<.06)&(co[:,1]<-.08)&(co[:,2]>1.545)&(co[:,2]<1.665)
    # wrap-around glasses
    n=36; vs=[]
    yb=min(co[face&(np.abs(co[:,0])<.02)&(co[:,2]>1.63)&(co[:,2]<1.655)][:,1]); 
    for i in range(n+1):
        t=(i/n-.5)*2; x_=t*.071; y_=yb-.018+.055*abs(t)**2.4; hg=.019*(1-.35*abs(t)**3); nz=.010*math.exp(-(t/.12)**2)
        for z,k in((1.640+hg,0),(1.640-hg+nz,0)): vs.append(V((x_,y_+(z-1.64)*-.15,z)))
    fs=[(2*i,2*i+1,2*i+3,2*i+2) for i in range(n)]
    gl=mesh('glasses',vs,fs,glass,'Head'); q_=gl.modifiers.new('s','SOLIDIFY'); q_.thickness=.0025; bpy.context.view_layer.objects.active=gl; bpy.ops.object.modifier_apply(modifier='s')
    for i in range(n): tube(vs[2*i],vs[2*i+2],.0022,black,'Head',8)
    for s in(1,-1): tube((s*.071,yb+.037,1.648),(s*.078,.0,1.650),.003,black,'Head',8)
    headset(tan)
    # night vision, flipped up on the shroud
    h_=hit((0,-.5,1.75),(0,1,0))[0]; y0=h_.y; box((0,y0-.010,1.752),(.032,.018,.036),black,'Head'); box((0,y0-.026,1.772),(.026,.034,.013),fde,'Head',Quaternion((1,0,0),.45)); box((0,y0-.040,1.786),(.070,.018,.016),fde,'Head')
    for s in(1,-1):
        c=V((s*.030,y0-.046,1.796)); d=V((0,-.80,.60)).normalized(); tube(c-d*.026,c+d*.030,.0150,black,'Head',28); tube(c+d*.028,c+d*.044,.0175,fde,'Head',28,.0185); tube(c+d*.0425,c+d*.0445,.0155,glass,'Head',28); tube(c-d*.025,c-d*.040,.0135,rub,'Head',28,.011)
    # helmet: strobe, side light and battery
    h_=hit((.02,.05,2.2),(0,0,-1))[0]; box((h_.x,h_.y,h_.z+.007),(.03,.045,.016),black,'Head',bevel=.005)
    h_=hit((-.4,-.03,1.70),(1,0,0))[0]; tube((h_.x-.012,-.075,1.703),(h_.x-.012,.0,1.703),.0115,black,'Head',24); tube((h_.x-.012,-.076,1.703),(h_.x-.012,-.074,1.703),.0095,glass,'Head',24)
    h_=hit((0,.5,1.70),(0,-1,0))[0]; box((0,h_.y+.012,1.70),(.075,.026,.045),web,'Head',bevel=.006)
    # tricolour patches
    n=192; im=bpy.data.images.new('tricolour',n,n); q=np.ones((n,n,4),np.float32); yy,xx=np.mgrid[0:n,0:n]; e=(xx<8)|(xx>n-9)|(yy<10)|(yy>n-11); q[:n//3,:,:3]=srgb('#b3262b'); q[n//3:2*n//3,:,:3]=srgb('#2646a0'); q[2*n//3:,:,:3]=srgb('#e8e8e8'); q[e,:3]=srgb('#6f6245')
    q[...,:3]*=(1-.08*((xx+yy)%4<2))[...,None]; im.pixels.foreach_set(q.ravel()); im.pack(); fl=mat('ZNX tricolour','#ffffff',.95,0,im)
    patch((.055,-.6,1.36),(0,1,0),(.095,.055),fl,'Spine')
    for s,b_ in((1,'LeftArm'),(-1,'RightArm')): patch((s*.6,-.004,1.33),(-s,0,0),(.066,.042),fl,b_,.005)
    # thigh rig: straps, holster, pink light sticks
    lx,ly=.128,-.015
    for s,b_ in((1,'LeftUpLeg'),(-1,'RightUpLeg')):
        for z in(.735,.665): band(z,s*.128,-.02,black,b_)
        for z in(.545,.445): band(z,s*.147,-.03,black,'LeftLeg' if z<.5 and s>0 else('RightLeg' if z<.5 else b_),.026)
    pink=mat('ZNX light stick','#e58aa8',.25); pw=mat('ZNX light stick cap','#f1ebe4',.4)
    pk=pink.node_tree.nodes['Principled BSDF']; pk.inputs['Emission Color'].default_value=(*lin('#ff7fa8'),1); pk.inputs['Emission Strength'].default_value=.35
    h_=hit((-.135,-.6,.80),(0,1,0))[0]; box((h_.x,h_.y-.010,.815),(.085,.016,.05),web,'RightUpLeg',bevel=.004)
    for k in range(5):
        t=(k-2)*.16; p=V((h_.x+(k-2)*.013,h_.y-.024-.003*(k%2),.822)); d=V((math.sin(t),0,-math.cos(t))); q2=p+d*.135; hq=hit(V((q2.x,-.6,q2.z)),(0,1,0)); q2.y=min(p.y,(hq[0].y if hq else p.y)-.012)
        dd=(q2-p).normalized(); tube(p,p+dd*.028,.0072,pw,'RightUpLeg',14); tube(p+dd*.026,q2,.0068,pink,'RightUpLeg',14); ball(q2,.0068,pink,'RightUpLeg')
    hz=hit((-.6,-.01,.73),(1,0,0))[0]; hol=mat('ZNX holster','#6b4a2f',.8); box((hz.x-.018,-.01,.735),(.036,.075,.15),hol,'RightUpLeg',bevel=.01); box((hz.x-.022,.022,.825),(.028,.036,.075),black,'RightUpLeg',Quaternion((1,0,0),-.25),.008)
    hz=hit((.6,-.01,.73),(-1,0,0))[0]; box((hz.x+.022,-.01,.735),(.044,.10,.14),hol,'LeftUpLeg',bevel=.012); box((hz.x+.025,-.01,.80),(.048,.104,.03),hol,'LeftUpLeg',bevel=.008)
    # wrist computer on the left forearm
    A=V((.48,-.055,1.055)); d=(V((.522,-.074,1.006))-V((.364,.018,1.193))).normalized(); up=V((.55,-.75,.35)); up=(up-d*up.dot(d)).normalized(); h_=T.ray_cast(A+up*.2,-up); A=h_[0] if h_[0] else A+up*.035
    rot=Matrix((d,up.cross(d),up)).transposed().to_quaternion(); box(A+up*.007,(.075,.052,.016),black,'LeftForeArm',rot,.004); box(A+up*.0158,(.06,.038,.002),mat('ZNX screen','#22485c',.1),'LeftForeArm',rot,.0005)
    front=min(hit((x,-.6,z),(0,1,0))[0].y for x in(-.1,0,.1) for z in(1.12,1.2,1.3))
    q=Quaternion((0,1,0),math.radians(47)); L=rifle('g',(.02,front-.036,1.165),q,'Spine'); sling([L(-.33,0,.03),(-.19,-.10,1.47),(-.12,-.03,1.50)],black,'Spine'); sling([L(.25,0,.0),(.20,-.12,1.10),(.22,-.0,1.12)],black,'Spine')
    # grey work gloves: only the black glove texels turn grey
# ---- finish: cut, thin out, skin, export ------------------------------------------------------------------------------
bm=bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
if kill.any(): bmesh.ops.delete(bm,geom=[bm.verts[i] for i in np.nonzero(kill)[0]],context='VERTS')
bm.to_mesh(me); bm.free()
bpy.context.view_layer.objects.active=body; d=body.modifiers.new('d','DECIMATE'); d.ratio=.5
while body.modifiers[0].name!='d': bpy.ops.object.modifier_move_up(modifier='d')
bpy.ops.object.modifier_apply(modifier='d')
# One mesh per bone and material keeps the draw count low.
groups={}
for o,b_ in parts: groups.setdefault((b_,o.data.materials[0].name),[]).append(o)
for (b_,mn),os_ in groups.items():
    bpy.ops.object.select_all(action='DESELECT')
    for o in os_:
        if not o.data.uv_layers: o.data.uv_layers.new(name='UVMap')
        o.data.uv_layers[0].name='UVMap'; o.select_set(True)
    bpy.context.view_layer.objects.active=os_[0]
    if len(os_)>1: bpy.ops.object.join()
    o=bpy.context.active_object; o.name=mn+' '+b_
    o.vertex_groups.new(name=b_).add(list(range(len(o.data.vertices))),1,'REPLACE'); o.parent=arm; o.matrix_parent_inverse=arm.matrix_world.inverted(); q=o.modifiers.new('Armature','ARMATURE'); q.object=arm
tot=0
for o in bpy.data.objects:
    if o.type=='MESH': o.data.calc_loop_triangles(); tot+=len(o.data.loop_triangles)
print('TRIS',tot,'parts',len(groups)); bpy.ops.export_scene.gltf(filepath=OUT,export_format='GLB',export_skins=True,export_yup=True,export_image_format='JPEG',export_jpeg_quality=92); print('OK',os.path.getsize(OUT))
