"""Zenix mobile lab: the inside of a camper van (original model). blender -b -P camper.py -- out.glb [render_prefix]
Vehicle axes: X right, Y forward, Z up, the floor at z=0. Room: x -1.15..1.15, y -3..3, z 0..2.1; the aisle |x|<.5 stays free.
Walls face inward only: seen from outside they aren't drawn, so a camera behind you still sees the room."""
import bpy,sys,math,struct,json,random
import numpy as np
a=sys.argv[sys.argv.index('--')+1:]; OUT=a[0]; REN=a[1] if len(a)>1 else None
random.seed(4); rng=np.random.default_rng(4)
N=1024; C=256; T=np.ones((N,N,4),np.float32)
NAMES='floor panel steel black wood leaf purple window curtain blue red paper lamp soil glass yellow'.split()
COL=dict(floor='#6b5a49',panel='#d9d2c2',steel='#a7adb2',black='#17191c',wood='#7a5232',leaf='#3f8a3a',purple='#d28bff',window='#6fa3c9',curtain='#8c3b34',blue='#2f9be8',red='#b3392c',paper='#e8dfc4',lamp='#fff0cf',soil='#3a2a1f',glass='#bcd6dc',yellow='#d7a92f')
h=lambda s: np.array([int(s[i:i+2],16)/255 for i in(1,3,5)],np.float32)
yy,xx=np.mgrid[0:C,0:C]
for i,n in enumerate(NAMES):
    t=np.ones((C,C,3),np.float32)*h(COL[n]); g=rng.random((C,C,1)).astype(np.float32)
    if n in('floor','wood'):
        w=43 if n=='floor' else 64; k=xx//w; t*=(.84+.3*rng.random(C//w+1)[k])[...,None]; t*=(1+.09*np.sin(yy*.1+k*2.1+3*np.sin(yy*.021+k)))[...,None]; t[(xx%w)<2]=h('#251a12')
    elif n=='panel': t*=(.97+.05*g); t[(yy%128)<3]*=.72; t[(xx%128)<3]*=.80; t*=(1-.16*(yy/C)**3)[...,None]
    elif n=='steel': t*=(.93+.12*rng.random((C,1)).astype(np.float32))[...,None]
    elif n=='leaf': t*=(.65+.6*g); t*=(1-.25*(np.abs(np.sin((xx+yy)*.09))<.12))[...,None]
    elif n=='window': t=(h('#f1c48f')*(yy/C)[...,None]+h('#4f86b8')*(1-yy/C)[...,None]); t[yy>205]=h('#2c3d2c'); t[(xx<10)|(xx>C-11)|(yy<10)|(yy>C-11)]=h('#3a3d40')
    elif n=='curtain': t*=(.72+.32*np.sin(xx*.2)**2)[...,None]
    elif n=='paper': t[(yy%26)<3]*=.55; t[40:90,40:120]=h('#b3392c')
    elif n=='yellow': t[((xx+yy)//32)%2==0]=h('#17191c')
    else: t*=(.95+.08*g)
    r,c=divmod(i,4); T[r*C:r*C+C,c*C:c*C+C,:3]=np.clip(t,0,1)
V=[];F=[];U=[]
def quad(p,cell):
    r,c=divmod(NAMES.index(cell),4); e=.004; u0,u1=c/4+e,(c+1)/4-e; v1,v0=1-(r/4+e),1-((r+1)/4-e)
    b=len(V); V.extend(p); F.append((b,b+1,b+2,b+3)); U.append([(u0,v0),(u1,v0),(u1,v1),(u0,v1)])
def box(x0,x1,y0,y1,z0,z1,cell,top=None,skip=''):
    P=lambda x,y,z:(x,y,z)
    if 'b' not in skip: quad([P(x0,y1,z0),P(x1,y1,z0),P(x1,y0,z0),P(x0,y0,z0)],cell)
    if 't' not in skip: quad([P(x0,y0,z1),P(x1,y0,z1),P(x1,y1,z1),P(x0,y1,z1)],top or cell)
    if 's' not in skip: quad([P(x0,y0,z0),P(x1,y0,z0),P(x1,y0,z1),P(x0,y0,z1)],cell)
    if 'n' not in skip: quad([P(x1,y1,z0),P(x0,y1,z0),P(x0,y1,z1),P(x1,y1,z1)],cell)
    if 'w' not in skip: quad([P(x0,y1,z0),P(x0,y0,z0),P(x0,y0,z1),P(x0,y1,z1)],cell)
    if 'e' not in skip: quad([P(x1,y0,z0),P(x1,y1,z0),P(x1,y1,z1),P(x1,y0,z1)],cell)
def cyl(x,y,z0,z1,r,cell,n=10,r1=None,cap=True,top=None):
    r1=r if r1 is None else r1; A=[(math.cos(2*math.pi*k/n),math.sin(2*math.pi*k/n)) for k in range(n+1)]
    for k in range(n):
        (c0,s0),(c1,s1)=A[k],A[k+1]; quad([(x+r*c0,y+r*s0,z0),(x+r*c1,y+r*s1,z0),(x+r1*c1,y+r1*s1,z1),(x+r1*c0,y+r1*s0,z1)],cell)
        if cap and k%2==0:
            c2,s2=A[min(k+2,n)]; quad([(x,y,z1),(x+r1*c0,y+r1*s0,z1),(x+r1*c1,y+r1*s1,z1),(x+r1*c2,y+r1*s2,z1)],top or cell)
X,Y,H=1.15,3.0,2.1
# ---- shell, facing inward ----
for i in range(6):
    y0,y1=-3+i,-2+i
    quad([(-X,y0,0),(X,y0,0),(X,y1,0),(-X,y1,0)],'floor'); quad([(-X,y1,H),(X,y1,H),(X,y0,H),(-X,y0,H)],'panel')
    for z0,z1 in((0,1.05),(1.05,H)):
        quad([(-X,y0,z0),(-X,y1,z0),(-X,y1,z1),(-X,y0,z1)],'panel'); quad([(X,y1,z0),(X,y0,z0),(X,y0,z1),(X,y1,z1)],'panel')
for s in(-1,1):
    for x0,x1 in((-X,0),(0,X)):
        p=[(x0,s*Y,0),(x1,s*Y,0),(x1,s*Y,H),(x0,s*Y,H)]; quad(p if s>0 else p[1::-1]+p[:1:-1],'panel')
# windows (set just off the wall) with curtains
for y0,y1 in((.2,1.5),(-1.9,-.9)): quad([(-X+.012,y0,1.15),(-X+.012,y1,1.15),(-X+.012,y1,1.75),(-X+.012,y0,1.75)],'window')
quad([(X-.012,1.5,1.15),(X-.012,.2,1.15),(X-.012,.2,1.75),(X-.012,1.5,1.75)],'window')
for y0,y1 in((.0,.24),(1.46,1.7)):
    box(-X+.01,-X+.05,y0,y1,1.08,1.82,'curtain',skip='w'); box(X-.05,X-.01,y0,y1,1.08,1.82,'curtain',skip='e')
# side door, right side near the back
box(X-.03,X-.005,-1.75,-.95,.02,1.95,'wood',skip='e'); box(X-.07,X-.03,-1.12,-1.02,.95,1.0,'steel'); box(X-.05,X-.02,-1.8,-.9,0,.03,'yellow'); quad([(X-.036,-1.5,1.25),(X-.036,-1.2,1.25),(X-.036,-1.2,1.7),(X-.036,-1.5,1.7)][::-1],'window')
# ---- left: kitchen unit = the lab bench, y -.4..2.6 ----
box(-X,-.56,-.4,2.6,.08,.86,'wood',skip='bw'); box(-X,-.60,-.4,2.6,0,.08,'black',skip='bwt'); box(-X,-.54,-.42,2.62,.86,.90,'steel',skip='w')
for y in(.0,.5,1.0,1.5,2.0): box(-.56,-.545,y+.02,y+.03,.12,.82,'black',skip='w'); box(-.555,-.53,y-.14,y-.02,.70,.72,'steel')
box(-1.08,-.62,1.55,2.3,.90,.93,'black')                                             # hob
for x,y in((-.96,1.75),(-.96,2.1),(-.74,1.75),(-.74,2.1)): cyl(x,y,.93,.945,.085,'red' if (x,y)!=(-.96,2.1) else 'steel',12)
cyl(-.74,1.75,.945,1.17,.12,'steel',14,top='blue'); cyl(-.96,2.1,.945,1.10,.10,'steel',12,top='black')   # pots
box(-X,-.62,1.5,2.35,1.55,1.70,'steel',skip='w'); box(-X,-.85,1.7,2.15,1.70,H,'steel',skip='wt')     # hood
def flask(x,y,z,s,liq):
    cyl(x,y,z,z+.10*s,.075*s,liq,10,.05*s,cap=False); cyl(x,y,z+.10*s,z+.15*s,.05*s,'glass',10,.02*s,cap=False); cyl(x,y,z+.15*s,z+.22*s,.02*s,'glass',8)
flask(-.98,1.15,.90,1.2,'blue'); flask(-.80,1.28,.90,.9,'yellow'); flask(-.95,.82,.90,1.4,'blue'); flask(-.76,.95,.90,.8,'red')
cyl(-.98,1.15,1.164,1.45,.012,'glass',6); box(-.99,-.97,.82,1.15,1.44,1.46,'glass')                      # tube between two flasks
cyl(-.95,.82,1.2,1.45,.012,'glass',6)
box(-1.05,-.70,.05,.55,.90,.905,'steel'); box(-1.02,-.73,.08,.52,.905,.93,'blue')                        # tray of crystal
for _ in range(34):
    x,y=random.uniform(-1.0,-.76),random.uniform(.1,.5); s=random.uniform(.012,.03); box(x-s,x+s,y-s,y+s,.93,.93+s*random.uniform(1.2,2.4),'blue',skip='b')
box(-X,-.80,-.4,1.45,1.80,2.08,'wood',skip='w')                                         # cupboard above
for i,y in enumerate((-.25,-.05,.15)): cyl(-.98,y-.02,.90,1.16,.07,('yellow','paper','red')[i],10,top='black')
# ---- right: packing table and seat, y .1..2.2 ----
box(.58,X,.1,1.7,.74,.78,'wood',skip='e')
for y in(.16,1.60): box(.62,.66,y,y+.04,0,.74,'steel',skip='tb')
box(.80,1.08,.25,.50,.78,.83,'steel'); box(.78,1.10,.23,.52,.83,.845,'black'); box(.70,.80,.28,.46,.78,.80,'lamp')   # scale
for i in range(3):
    for j in range(3-i): box(.80,.98,.72+.15*j+.07*i,.85+.15*j+.07*i,.78+.055*i,.83+.055*i,'blue' if (i+j)%2 else 'glass')   # bags
box(.66,.92,1.28,1.56,.78,.785,'paper'); cyl(1.02,1.42,.78,.98,.05,'red',8)                                    # notes, tape
box(.70,X,1.8,2.7,.0,.45,'curtain',skip='e'); box(.98,X,1.8,2.7,.45,1.05,'curtain',skip='e')                  # bench seat
box(.85,X,-.8,.0,0,1.9,'steel',skip='e')                                                                     # shelf of supplies
for k,z in enumerate((.35,.75,1.15,1.52)):
    box(.70,.86,-.8,.0,z,z+.02,'wood')
    for j in range(4): cy=-.70+.2*j; cyl(.77,cy,z+.02,z+.02+.16+.04*((j+k)%3),.055,('blue','leaf','yellow','paper','red')[(j*2+k)%5],8,top='black')
# ---- back: grow shelves under purple light, y -3..-2.35 ----
for z in(.35,1.15):
    box(-1.1,1.1,-2.98,-2.45,z,z+.03,'steel'); box(-1.05,1.05,-2.78,-2.66,z+.70,z+.73,'purple',skip='t')
    for i in range(3):
        x=-.72+.72*i; cyl(x,-2.72,z+.03,z+.20,.10,'red',10,.13,top='soil'); cyl(x,-2.72,z+.20,z+.42,.012,'leaf',5,cap=False)
        for k in range(16):
            an=k*2.4; q=.09+.10*((k*7)%5)/5; zz=z+.26+.022*k; dx,dy=math.cos(an),math.sin(an); w=.05
            p=[(x,-2.72,zz),(x+dx*q*.6-dy*w,-2.72+dy*q*.6+dx*w,zz+.05),(x+dx*q*1.3,-2.72+dy*q*1.3,zz+.01),(x+dx*q*.6+dy*w,-2.72+dy*q*.6-dx*w,zz+.05)]
            quad(p,'leaf'); quad(p[::-1],'leaf')
for x in(-1.1,1.07): box(x,x+.03,-2.98,-2.45,0,1.95,'steel',skip='b')
# ---- front: curtain to the cab; ceiling lamps, wires, papers on the wall ----
box(-.95,.95,2.93,2.98,.05,1.98,'curtain',skip='n'); box(-1.0,1.0,2.90,2.94,1.98,2.02,'steel')
for y in(-1.4,.4,1.9): box(-.16,.16,y-.28,y+.28,2.06,2.09,'lamp',skip='t')
box(-.3,-.27,-2.4,2.6,2.07,2.10,'black',skip='t')
quad([(X-.011,-.03,1.2),(X-.011,-.03,1.2),(X-.011,-.03,1.2),(X-.011,-.03,1.2)],'paper') if False else None
for y,z in((-2.2,1.25),(-2.0,1.5)): quad([(X-.012,y+.22,z),(X-.012,y,z),(X-.012,y,z+.28),(X-.012,y+.22,z+.28)],'paper')
box(-.45,.45,-1.9,-.9,.004,.012,'red',skip='b')                                                            # mat
# ---- mesh ----
bpy.ops.wm.read_factory_settings(use_empty=True)
me=bpy.data.meshes.new('zenix-camper'); me.from_pydata([(-x,-y,z) for x,y,z in V],[],F); u=me.uv_layers.new(name='UVMap')
for p,uv in zip(me.polygons,U):
    for l,c in zip(p.loop_indices,uv): u.data[l].uv=c
import bmesh
bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.triangulate(bm,faces=bm.faces); bm.to_mesh(me); bm.free()
o=bpy.data.objects.new('zenix-camper',me); sc=bpy.context.scene; sc.collection.objects.link(o)
im=bpy.data.images.new('atlas',N,N); im.pixels.foreach_set(T[::-1].ravel()); im.pack(); m=bpy.data.materials.new('camper'); m.use_nodes=True; m.use_backface_culling=True
nt=m.node_tree; pb=nt.nodes['Principled BSDF']; tx=nt.nodes.new('ShaderNodeTexImage'); tx.image=im; nt.links.new(tx.outputs[0],pb.inputs['Base Color']); pb.inputs['Roughness'].default_value=.55; me.materials.append(m)
bpy.ops.export_scene.gltf(filepath=OUT,export_format='GLB',export_yup=True,export_image_format='JPEG')
px=(np.clip(T,0,1)*255).round().astype(np.uint8); open(OUT[:-4]+'.tex','wb').write(struct.pack('<II',N,N)+px.tobytes())
d=open(OUT,'rb').read(); j=json.loads(d[20:20+struct.unpack('<I',d[12:16])[0]]); pr=j['meshes'][0]['primitives'][0]; ac=j['accessors'][pr['attributes']['POSITION']]
print('CAMPER verts',ac['count'],'tris',j['accessors'][pr['indices']]['count']//3,'min',ac['min'],'max',ac['max'],'bytes',len(d))
if REN:
    from mathutils import Vector as Ve
    w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; bg=w.node_tree.nodes.get('Background') or w.node_tree.nodes.new('ShaderNodeBackground'); ow=w.node_tree.nodes.get('World Output') or w.node_tree.nodes.new('ShaderNodeOutputWorld'); w.node_tree.links.new(bg.outputs[0],ow.inputs[0]); bg.inputs[1].default_value=.5
    for p,e,c in(((0,-1.4,1.9),30,(1,.8,.55)),((0,.4,1.9),30,(1,.85,.6)),((0,1.9,1.9),30,(1,.85,.6)),((0,-2.3,1.0),18,(.75,.3,1))):
        l=bpy.data.lights.new('l','POINT'); l.energy=e; l.color=c; lo=bpy.data.objects.new('l',l); lo.location=(-p[0],-p[1],p[2]); sc.collection.objects.link(lo)
    sc.render.engine='BLENDER_EEVEE'; ca=bpy.data.objects.new('c',bpy.data.cameras.new('c')); sc.collection.objects.link(ca); sc.camera=ca; sc.render.resolution_x=960; sc.render.resolution_y=540
    for n_,p,t,f in(('avant',(.35,-2.2,1.6),(-.25,2,1.0),18),('fond',(-.3,2.4,1.6),(.1,-2.6,1.0),18),('dehors',(3.6,-3.4,2.6),(0,.2,.9),30)):
        p=Ve((-p[0],-p[1],p[2]));t=Ve((-t[0],-t[1],t[2])); ca.location=p; ca.rotation_euler=(t-p).to_track_quat('-Z','Y').to_euler(); ca.data.lens=f; ca.data.clip_start=.02; sc.render.filepath=REN+'-'+n_+'.png'; bpy.ops.render.render(write_still=True)
