"""Draws every key of Zenix's gestures on Aster: blender -b -P gestures.py -- aster.glb gestures.inc out.png [first [count]]. Same reach as the loader's gesture.rs."""
import bpy,sys,re,math
import numpy as np
from mathutils import Vector as V,Quaternion as Q,Matrix
a=sys.argv[sys.argv.index('--')+1:]; GLB,INC,OUT=a[:3]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=GLB); arm=next(o for o in bpy.data.objects if o.type=='ARMATURE'); bpy.context.view_layer.update()
keys=[]; n=None
for l in open(INC,encoding='utf8'):
    if l.startswith('g('): n=l[2:].split(',')[0]; hv=l.rstrip().rstrip(')').split(',')[-1].strip()=='1'
    if l.startswith('k('): v=[x.strip().rstrip('f').strip("'") if "'" not in x else x.strip().strip("'") for x in l.strip()[2:-1].split(',')]; keys.append((n,hv,float(v[0]),[float(x) for x in v[1:4]],[float(x) for x in v[4:7]],v[7],v[8],*map(float,v[9:12])))
F=int(a[3]) if len(a)>3 else 0; C=int(a[4]) if len(a)>4 else 99; keys=keys[F:F+C]
pb=arm.pose.bones; W=arm.matrix_world
def pos(b): return W@pb[b].matrix.translation
def turn(b,q): m=W@pb[b].matrix; t=m.translation; pb[b].matrix=W.inverted()@(Matrix.Translation(t)@q.to_matrix().to_4x4()@Matrix.Translation(-t)@m); bpy.context.view_layer.update()
arc=lambda x,y:x.normalized().rotation_difference(y.normalized())
hip=pos('Hips').copy(); g2b=lambda v:V((-v[0],-v[1],v[2]))        # game: right, ahead, up -> Blender: he faces -Y, his left is +X
TIP={'-':None,'x':None,'u':(0,.25,1),'f':(0,1,0),'o':(.8,.2,.6),'d':(.35,.3,-1),'i':(-1,.2,.35)}
def reach(u,f,h,to,pole,tip):
    s,e,w=pos(u),pos(f),pos(h); A,B=(e-s).length,(w-e).length; d=(to-s); D=max(abs(A-B)+.02,min(d.length,A+B-.004)); d.normalize(); p=(pole-d*pole.dot(d)).normalized(); c=(A*A+D*D-B*B)/(2*A*D); el=s+d*A*c+p*A*math.sqrt(max(0,1-c*c)); turn(u,arc(e-s,el-s)); e,w=pos(f),pos(h); turn(f,arc(w-e,s+d*D-e)); err=(pos(h)-to).length
    if tip: ax=((W@pb[h].matrix).to_3x3()@V((0,1,0))); turn(h,arc(ax,tip))
    return err
sc=bpy.context.scene; sc.render.engine='BLENDER_EEVEE'; sc.render.resolution_x=260; sc.render.resolution_y=330; sc.view_settings.view_transform='Standard'; sc.world=bpy.data.worlds.new('w'); sc.world.use_nodes=True; sc.world.node_tree.nodes['Background'].inputs[0].default_value=(.32,.38,.50,1)
l=bpy.data.objects.new('s',bpy.data.lights.new('s','SUN')); l.data.energy=3; l.rotation_euler=(.9,0,.5); sc.collection.objects.link(l); cam=bpy.data.objects.new('c',bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera=cam; cam.data.type='ORTHO'; cam.data.ortho_scale=2.5
cam.location=hip+V((-4,-6,1.6)); cam.rotation_euler=(hip+V((0,0,.05))-cam.location).to_track_quat('-Z','Y').to_euler(); im=[]
for i,(n,hv,t,L_,R_,lt,rt,pitch,yaw,head) in enumerate(keys):
    for b in pb: b.matrix_basis=Matrix()
    bpy.context.view_layer.update(); X=V((-1,0,0)); turn('Spine02',Q(V((0,0,1)),yaw)@Q(X,pitch)); turn('neck',Q(X,head))
    k=1.02; er=[reach('LeftArm','LeftForeArm','LeftHand',hip+g2b(L_)*k,g2b((-.55,-.35,-.8)),TIP[lt] and g2b((-TIP[lt][0],*TIP[lt][1:]))),reach('RightArm','RightForeArm','RightHand',hip+g2b(R_)*k,g2b((.55,-.35,-.8)),TIP[rt] and g2b(TIP[rt]))]
    if hv: reach('LeftUpLeg','LeftLeg','LeftFoot',hip+g2b((-.11,-.24,-.84)),g2b((-.1,1,0)),None); reach('RightUpLeg','RightLeg','RightFoot',hip+g2b((.11,.10,-.66)),g2b((.1,1,0)),None)
    else:
        pass
    print('KEY',i+F,n,t,'off by %.3f %.3f'%tuple(er)); sc.render.filepath=OUT+'_t.png'; bpy.ops.render.render(write_still=True); q=bpy.data.images.load(OUT+'_t.png'); im.append(np.array(q.pixels[:],np.float32).reshape(330,260,4)); bpy.data.images.remove(q)
cols=9; rows=(len(im)+cols-1)//cols; S=np.ones((330*rows,260*cols,4),np.float32)
for i,x in enumerate(im): r=rows-1-i//cols; S[r*330:(r+1)*330,i%cols*260:(i%cols+1)*260]=x
o=bpy.data.images.new('s',260*cols,330*rows); o.pixels.foreach_set(S.ravel()); o.filepath_raw=OUT; o.file_format='PNG'; o.save()
