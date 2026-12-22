"""Aster's worlds and effects, made in Blender (1.33.0): blender -b -P planets.py -- <out folder> <world 0-4|fx> [quick]
Each invented planet: 12 turning frames, then 12 broken pieces with molten insides, each turning over 6 frames. All original."""
import bpy,bmesh,math,sys,os,random
import numpy as np
from mathutils import Vector,Euler,noise as mn
a=sys.argv[sys.argv.index('--')+1:]; OUT,WHAT=a[0],a[1]; QUICK=len(a)>2
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene
p=bpy.context.preferences.addons['cycles'].preferences if 'cycles' in bpy.context.preferences.addons else None
if p is None: import addon_utils; addon_utils.enable('cycles'); p=bpy.context.preferences.addons['cycles'].preferences
sc.render.engine='CYCLES'
try:
    p.compute_device_type='OPTIX'; p.get_devices()
    for d in p.devices: d.use=d.type=='OPTIX'
    sc.cycles.device='GPU'
except Exception as e: print('CPU',e); sc.cycles.device='CPU'
sc.cycles.samples=40; sc.cycles.use_denoising=True; sc.render.film_transparent=True; sc.render.use_persistent_data=True; sc.view_settings.view_transform='Standard'; sc.render.image_settings.file_format='PNG'; sc.render.image_settings.color_mode='RGBA'
sc.world=bpy.data.worlds.new('w'); sc.world.use_nodes=True; sc.world.node_tree.nodes['Background'].inputs[0].default_value=(.10,.13,.22,1); sc.world.node_tree.nodes['Background'].inputs[1].default_value=.35
cam=bpy.data.objects.new('c',bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera=cam; cam.data.type='ORTHO'; cam.location=(0,-20,0); cam.rotation_euler=(math.pi/2,0,0)
def sun(rot,e,c=(1,1,1)): l=bpy.data.lights.new('s','SUN'); l.energy=e; l.color=c; l.angle=.05; o=bpy.data.objects.new('s',l); o.rotation_euler=rot; sc.collection.objects.link(o)
sun((math.radians(52),0,math.radians(-42)),4.2,(1,.96,.90)); sun((math.radians(80),0,math.radians(125)),1.1,(.5,.65,1))
class G:                                            # a small node builder
    def __init__(s,name): s.m=bpy.data.materials.new(name); s.m.use_nodes=True; s.t=s.m.node_tree; s.t.nodes.clear(); s.out=s.n('ShaderNodeOutputMaterial'); s.co=s.n('ShaderNodeTexCoord').outputs['Object']
    def n(s,k,**kw):
        q=s.t.nodes.new(k)
        for i,v in kw.items(): setattr(q,i,v)
        return q
    def l(s,x,y): s.t.links.new(x,y)
    def noise(s,scale,detail=10,rough=.6,dist=0,off=(0,0,0),vec=None,stretch=(1,1,1)):
        mp=s.n('ShaderNodeMapping'); s.l(vec or s.co,mp.inputs[0]); mp.inputs['Location'].default_value=off; mp.inputs['Scale'].default_value=stretch; q=s.n('ShaderNodeTexNoise'); s.l(mp.outputs[0],q.inputs['Vector']); q.inputs['Scale'].default_value=scale; q.inputs['Detail'].default_value=detail; q.inputs['Roughness'].default_value=rough; q.inputs['Distortion'].default_value=dist; return q.outputs[0]
    def ramp(s,x,stops,mode='LINEAR'):
        q=s.n('ShaderNodeValToRGB'); q.color_ramp.interpolation=mode; e=q.color_ramp.elements
        while len(e)<len(stops): e.new(.5)
        for i,(p_,c) in enumerate(stops): e[i].position=p_; e[i].color=(*c,1) if len(c)==3 else c
        s.l(x,q.inputs[0]); return q.outputs[0]
    def math(s,op,x,y): 
        q=s.n('ShaderNodeMath',operation=op)
        for i,v in enumerate((x,y)):
            if isinstance(v,(int,float)): q.inputs[i].default_value=v
            else: s.l(v,q.inputs[i])
        return q.outputs[0]
    def mix(s,f,x,y):
        q=s.n('ShaderNodeMix',data_type='RGBA')
        for i,v in ((0,f),(6,x),(7,y)):
            if hasattr(v,'links'): s.l(v,q.inputs[i])
            else: q.inputs[i].default_value=v if i==0 else (*v,1)
        return q.outputs[2]
    def cracks(s,scale,width,warp=.35):
        nn=s.n('ShaderNodeTexNoise'); s.l(s.co,nn.inputs['Vector']); nn.inputs['Scale'].default_value=scale*1.3; nn.inputs['Detail'].default_value=6; ad=s.n('ShaderNodeVectorMath',operation='MULTIPLY_ADD'); s.l(nn.outputs[1],ad.inputs[0]); ad.inputs[1].default_value=(warp,)*3; s.l(s.co,ad.inputs[2]); v=s.n('ShaderNodeTexVoronoi',feature='DISTANCE_TO_EDGE'); s.l(ad.outputs[0],v.inputs['Vector']); v.inputs['Scale'].default_value=scale; return s.ramp(v.outputs[0],[(0,(1,1,1)),(width,(.25,.25,.25)),(width*2.6,(0,0,0))])
    def surf(s,col,rough=.85,bump=None,strength=.5,emi=None,power=0,spec=.3,dist=.05):
        b=s.n('ShaderNodeBsdfPrincipled'); s.l(col,b.inputs['Base Color']); b.inputs['Specular IOR Level'].default_value=spec
        if hasattr(rough,'links'): s.l(rough,b.inputs['Roughness'])
        else: b.inputs['Roughness'].default_value=rough
        if bump: q=s.n('ShaderNodeBump'); s.l(bump,q.inputs['Height']); q.inputs['Strength'].default_value=strength; q.inputs['Distance'].default_value=dist; s.l(q.outputs[0],b.inputs['Normal'])
        if emi: s.l(emi,b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value=power
        s.l(b.outputs[0],s.out.inputs[0]); return s.m
def crust(w):
    g=G('crust')
    if w==0:                                        # Cendra: black basalt, rivers of lava
        h=g.noise(2.2,14,.62,.4); c=g.ramp(h,[(.30,(.012,.010,.012)),(.52,(.055,.038,.036)),(.70,(.17,.10,.075))]); k=g.cracks(3.1,.026); f=g.ramp(g.noise(1.5,5,off=(4,1,2)),[(.47,(.03,.03,.03)),(.60,(1,1,1))]); lk=g.ramp(h,[(.27,(1,1,1)),(.34,(0,0,0))]); e=g.mix(g.math('MAXIMUM',g.math('MULTIPLY',k,f),g.math('MULTIPLY',lk,.6)),(0,0,0),(1,.17,.018)); return g.surf(c,.8,g.math('SUBTRACT',h,g.math('MULTIPLY',k,.12)),.9,e,4.2)
    if w==1:                                        # Glaciel: ice plates and blue faults
        h=g.noise(1.8,14,.58,.6,(3,7,1)); c=g.ramp(h,[(.32,(.05,.19,.38)),(.46,(.26,.52,.74)),(.56,(.72,.86,.95)),(.72,(.95,.98,1))]); k=g.cracks(3.4,.020,.25); c=g.mix(k,c,(.02,.16,.42)); return g.surf(c,.32,g.math('SUBTRACT',h,g.math('MULTIPLY',k,.10)),.55,g.mix(k,(0,0,0),(.05,.35,.9)),.5,.6)
    if w==2:                                        # Verdane: seas, jungle, mountains
        h=g.noise(1.25,15,.60,.25,(1,5,3)); land=g.ramp(h,[(.495,(0,0,0)),(.505,(1,1,1))]); c=g.ramp(h,[(.30,(.004,.022,.075)),(.47,(.010,.090,.19)),(.496,(.03,.30,.34)),(.508,(.50,.43,.25)),(.525,(.05,.15,.028)),(.60,(.030,.095,.020)),(.68,(.20,.16,.10)),(.76,(.85,.87,.90))]); r=g.ramp(h,[(.495,(.18,.18,.18)),(.505,(.9,.9,.9))]); return g.surf(c,r,g.math('MULTIPLY',h,land),1.0,spec=.5)
    if w==3:                                        # Orage: bands of storm
        wv=g.noise(1.3,8,.55,.2,(2,2,2)); sp=g.n('ShaderNodeSeparateXYZ'); g.l(g.co,sp.inputs[0]); z=g.math('ADD',g.math('MULTIPLY',sp.outputs[2],.5),g.math('MULTIPLY',wv,.16)); cb=g.n('ShaderNodeCombineXYZ'); g.l(z,cb.inputs[2]); g.l(g.math('MULTIPLY',wv,.35),cb.inputs[0]); h=g.noise(7.5,7,.60,.5,vec=cb.outputs[0]); c=g.ramp(h,[(.28,(.12,.030,.012)),(.42,(.46,.17,.055)),(.50,(.80,.52,.27)),(.58,(.95,.80,.58)),(.68,(.52,.23,.10)),(.80,(.20,.06,.03))]); return g.surf(c,.75,h,.12)
    h=g.noise(2.0,14,.62,.7,(8,2,6)); c=g.ramp(h,[(.30,(.008,.005,.020)),(.52,(.045,.020,.095)),(.72,(.16,.075,.26))]); v=g.n('ShaderNodeTexVoronoi',feature='F1'); g.l(g.co,v.inputs['Vector']); v.inputs['Scale'].default_value=9; f=g.ramp(g.noise(1.7,5,off=(5,5,1)),[(.50,(0,0,0)),(.64,(1,1,1))]); cr=g.math('MULTIPLY',g.ramp(v.outputs[0],[(.10,(1,1,1)),(.42,(0,0,0))]),f); k=g.math('MAXIMUM',g.math('MULTIPLY',g.cracks(2.2,.018),.7),cr); return g.surf(c,.35,g.math('ADD',h,g.math('MULTIPLY',cr,.16)),.9,g.mix(k,(0,0,0),(.30,.06,1)),3.4,.6)
HOT=[(1,.24,.03),(.35,.75,1),(1,.36,.06),(1,.42,.10),(.60,.18,1)]
def molten(w):                                      # broken faces: dark rock layers and a white-hot heart
    g=G('molten'); ln=g.n('ShaderNodeVectorMath',operation='LENGTH'); g.l(g.co,ln.inputs[0]); r=g.math('ADD',ln.outputs['Value'],g.math('MULTIPLY',g.math('SUBTRACT',g.noise(5,9,.65,.5),.5),.42)); hc=HOT[w]; e=g.ramp(r,[(.20,(1,.88,.66) if w not in(1,4) else (.85,.93,1)),(.46,hc),(.70,tuple(x*.30 for x in hc)),(.86,(0,0,0))]); k=g.cracks(4.5,.05); e=g.mix(g.math('MULTIPLY',k,g.ramp(r,[(.62,(1,1,1)),(1.0,(.15,.15,.15))])),e,hc); c=g.ramp(g.noise(6,12,.65),[(.3,(.014,.011,.011)),(.7,(.11,.080,.066))]); return g.surf(c,.9,g.noise(5,14,.68,.4),1.0,e,2.3,dist=.10)
def air(col,power,lo=.0):                           # the thin glow of air on the edge
    g=G('air'); lw=g.n('ShaderNodeLayerWeight'); lw.inputs[0].default_value=.35; f=g.ramp(lw.outputs['Facing'],[(.30,(0,0,0)),(.70,(.60,.60,.60)),(.84,(.55,.55,.55)),(1,(0,0,0))]); em=g.n('ShaderNodeEmission'); em.inputs[0].default_value=(*col,1); em.inputs[1].default_value=power; tr=g.n('ShaderNodeBsdfTransparent'); mx=g.n('ShaderNodeMixShader'); g.l(g.math('MULTIPLY',f,.42),mx.inputs[0]); g.l(tr.outputs[0],mx.inputs[1]); g.l(em.outputs[0],mx.inputs[2]); g.l(mx.outputs[0],g.out.inputs[0]); return g.m
AIR=[(1,.35,.08),(.45,.80,1),(.35,.75,1),(1,.72,.42),(.55,.22,1)]
def ball(r,sub,mat): bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub,radius=r); o=bpy.context.object; bpy.ops.object.shade_smooth(); o.data.materials.append(mat); return o
def relief(v,w): k={0:.050,1:.030,2:.022,3:0,4:.055}[w]; n=mn.fractal(v*1.9+Vector((w*7.3,2,1)),1.0,2.0,7); return v*(1+k*n)
def shoot(path,w,h,ortho): sc.render.resolution_x,sc.render.resolution_y=w,h; cam.data.ortho_scale=ortho; sc.render.filepath=path; bpy.ops.render.render(write_still=True)
def pixels(path): im=bpy.data.images.load(path); W,H=im.size; a=np.empty(W*H*4,np.float32); im.pixels.foreach_get(a); bpy.data.images.remove(im); return a.reshape(H,W,4)
def save(path,a): H,W=a.shape[:2]; im=bpy.data.images.new('o',W,H,alpha=True); im.alpha_mode='STRAIGHT'; im.pixels.foreach_set(np.clip(a,0,1).astype(np.float32).ravel()); im.filepath_raw=path; im.file_format='PNG'; im.save(); bpy.data.images.remove(im)
if WHAT!='fx':
    w=int(WHAT); mc=crust(w); mm=molten(w); random.seed(40+w)
    pl=ball(1,7 if w in(0,1,4) else 6,mc)
    for v in pl.data.vertices: v.co=relief(v.co,w)
    pl.rotation_euler=(.0,.32,0); extra=[]
    at=ball(1.045,6,air(AIR[w],1.6)); extra.append(at); at.visible_shadow=False
    if w==2:                                        # clouds
        g=G('cloud'); f=g.ramp(g.noise(2.1,14,.62,.9,(2,8,1),stretch=(1,1,1.7)),[(.50,(0,0,0)),(.66,(1,1,1))]); d=g.n('ShaderNodeBsdfDiffuse'); d.inputs[0].default_value=(.95,.97,1,1); tr=g.n('ShaderNodeBsdfTransparent'); mx=g.n('ShaderNodeMixShader'); g.l(f,mx.inputs[0]); g.l(tr.outputs[0],mx.inputs[1]); g.l(d.outputs[0],mx.inputs[2]); g.l(mx.outputs[0],g.out.inputs[0]); cl=ball(1.022,6,g.m); cl.parent=pl; extra.append(cl)
    if w==3:                                        # rings
        bpy.ops.mesh.primitive_torus_add(major_radius=1,minor_radius=.1,major_segments=8,minor_segments=4); bpy.ops.object.delete(); vs,fs=[],[]
        for i in range(160): t=i/160*2*math.pi; vs+=[(math.cos(t)*1.28,math.sin(t)*1.28,0),(math.cos(t)*1.86,math.sin(t)*1.86,0)]; j=(i+1)%160; fs.append((i*2,i*2+1,j*2+1,j*2))
        me=bpy.data.meshes.new('r'); me.from_pydata(vs,[],fs); ri=bpy.data.objects.new('r',me); sc.collection.objects.link(ri); ri.rotation_euler=(math.radians(-17),math.radians(-20),0)
        g=G('ring'); ln=g.n('ShaderNodeVectorMath',operation='LENGTH'); g.l(g.co,ln.inputs[0]); cb=g.n('ShaderNodeCombineXYZ'); g.l(ln.outputs['Value'],cb.inputs[0]); q=g.noise(16,6,.7,vec=cb.outputs[0]); d=g.n('ShaderNodeBsdfTranslucent'); d2=g.n('ShaderNodeBsdfDiffuse'); c=g.ramp(q,[(.3,(.45,.30,.18)),(.7,(1,.88,.70))]); g.l(c,d.inputs[0]); g.l(c,d2.inputs[0]); ad=g.n('ShaderNodeAddShader'); g.l(d.outputs[0],ad.inputs[0]); g.l(d2.outputs[0],ad.inputs[1]); tr=g.n('ShaderNodeBsdfTransparent'); mx=g.n('ShaderNodeMixShader'); g.l(g.ramp(q,[(.36,(.05,.05,.05)),(.52,(.85,.85,.85))]),mx.inputs[0]); g.l(tr.outputs[0],mx.inputs[1]); g.l(ad.outputs[0],mx.inputs[2]); g.l(mx.outputs[0],g.out.inputs[0]); me.materials.append(g.m); extra.append(ri)
    n=12; size=384 if w==3 else 320
    for i in range(n):
        if QUICK and i%6: continue
        pl.rotation_euler=(0,.32,i/n*2*math.pi); shoot(os.path.join(OUT,f'world{w}_{i:02d}.png'),size,size,3.84 if w==3 else 2.2)
    for o in extra+[pl]: o.hide_render=True
    # the break: 12 cells around uneven centres, each cut out of the solid ball
    cen=[]; tries=0
    while len(cen)<12 and tries<9000:
        tries+=1; q=Vector((random.uniform(-1,1) for _ in range(3)))
        if q.length<.98 and q.length>.30 and all((q-c).length>.62-tries*3e-5 for c in cen): cen.append(q)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=6,radius=1); src=bpy.context.object; src.hide_render=True; pcs=[]
    for i,c in enumerate(cen):
        bm=bmesh.new(); bm.from_mesh(src.data)
        for j,o in enumerate(cen):
            if i==j: continue
            ge=bm.verts[:]+bm.edges[:]+bm.faces[:]; r=bmesh.ops.bisect_plane(bm,geom=ge,plane_co=(c+o)/2,plane_no=o-c,clear_outer=True); ed=[e for e in r['geom_cut'] if isinstance(e,bmesh.types.BMEdge)]
            if ed:
                f=bmesh.ops.contextual_create(bm,geom=ed)['faces']
                for x in f: x.material_index=1
        cap=[f for f in bm.faces if f.material_index==1]; cap=bmesh.ops.triangulate(bm,faces=cap)['faces']
        for _ in range(5):
            ed=list({e for f in bm.faces if f.material_index==1 for e in f.edges if e.calc_length()>.07})
            if not ed: break
            bmesh.ops.subdivide_edges(bm,edges=ed,cuts=1,use_grid_fill=False); bmesh.ops.triangulate(bm,faces=[f for f in bm.faces if len(f.verts)>3])
        bm.normal_update()
        for v in bm.verts:
            if any(f.material_index==0 for f in v.link_faces): v.co=relief(v.co,w)
            else: n_=mn.fractal(v.co*3.1+Vector((i,3,1)),1.0,2.1,6); v.co=v.co+v.normal*(n_*.085)
        me=bpy.data.meshes.new('p'); bm.to_mesh(me); bm.free(); me.materials.append(mc); me.materials.append(mm); o=bpy.data.objects.new('p',me); sc.collection.objects.link(o)
        for pg in me.polygons: pg.use_smooth=pg.material_index==0
        vs=np.array([v.co for v in me.vertices]); mid=vs.mean(0); rad=np.linalg.norm(vs-mid,axis=1).max(); pcs.append((o,Vector(mid),rad)); print('PIECE',w,i,len(me.polygons),round(rad,2))
    ax=[Vector((random.gauss(0,1) for _ in range(3))).normalized() for _ in pcs]; from mathutils import Matrix
    cell=128; info=[]
    for fr in range(6):
        if QUICK and fr%3: continue
        for k,(o,mid,rad) in enumerate(pcs):
            x,z=(k%4-1.5)*2.1,(1-k//4)*2.1; o.matrix_world=Matrix.Translation((x,0,z))@Matrix.Scale(.98/rad,4)@Matrix.Rotation(fr/6*2*math.pi,4,ax[k])@Matrix.Translation(-mid)
        pth=os.path.join(OUT,f'grid{w}_{fr}.png'); shoot(pth,cell*4,cell*3,8.4); A=pixels(pth)
        for k in range(len(pcs)): r=2-k//4; save(os.path.join(OUT,f'piece{w}_{k:02d}_{fr}.png'),A[r*cell:(r+1)*cell,(k%4)*cell:(k%4+1)*cell])
    open(os.path.join(OUT,f'pieces{w}.txt'),'w').write('\n'.join('%.3f %.3f %.3f %.3f'%(m.x,m.y,m.z,r) for _,m,r in pcs))
else:                                               # fire, plasma, rock, shards
    FORMS={'calm':(.08,.88,.74),'nova':(1,.16,.55),'eclipse':(.42,.16,1)}
    dm=G('fire'); vol=dm.n('ShaderNodeVolumePrincipled'); bpy.ops.mesh.primitive_cube_add(size=3); cu=bpy.context.object; cu.data.materials.append(dm.m)
    n4=dm.n('ShaderNodeTexNoise',noise_dimensions='4D'); dm.l(dm.co,n4.inputs['Vector']); n4.inputs['Scale'].default_value=1.7; n4.inputs['Detail'].default_value=7; n4.inputs['Roughness'].default_value=.62; n4.inputs['Distortion'].default_value=.6; ln=dm.n('ShaderNodeVectorMath',operation='LENGTH'); dm.l(dm.co,ln.inputs[0]); R=dm.n('ShaderNodeValue'); H=dm.n('ShaderNodeValue'); D=dm.n('ShaderNodeValue')
    s=dm.math('SUBTRACT',dm.math('ADD',R.outputs[0],dm.math('MULTIPLY',dm.math('SUBTRACT',n4.outputs[0],.5),1.7)),ln.outputs['Value']); den=dm.n('ShaderNodeClamp'); dm.l(dm.math('MULTIPLY',s,6),den.inputs[0]); dm.l(dm.math('MULTIPLY',den.outputs[0],D.outputs[0]),vol.inputs['Density']); vol.inputs['Color'].default_value=(.20,.17,.16,1)
    heat=dm.math('MULTIPLY',s,H.outputs[0]); em=dm.ramp(heat,[(.0,(0,0,0)),(.18,(.35,.030,.002)),(.42,(1,.22,.02)),(.72,(1,.62,.16)),(1,(1,.95,.75))]); dm.l(em,vol.inputs['Emission Color']); dm.l(dm.math('MULTIPLY',den.outputs[0],dm.math('MULTIPLY',heat,48)),vol.inputs['Emission Strength']); dm.l(vol.outputs[0],dm.out.inputs['Volume']); sc.cycles.samples=32; sc.cycles.volume_step_rate=2
    N_=12
    for i in range(N_):
        if QUICK and i%4: continue
        u=i/(N_-1); R.outputs[0].default_value=.34+.52*(1-(1-u)**2.6); H.outputs[0].default_value=max(.0,3.4*(1-u)**2.0-.05); D.outputs[0].default_value=9*(1-u**2.2)+.15; n4.inputs['W'].default_value=u*1.3; shoot(os.path.join(OUT,f'boom_{i:02d}.png'),224,224,2.35)
    cu.hide_render=True
    sc.cycles.samples=24
    # a ball of plasma for each form: a white heart, filaments, a hot rim
    for f,c in FORMS.items():
        g=G('pl'); n1=g.n('ShaderNodeTexNoise',noise_dimensions='4D'); g.l(g.co,n1.inputs['Vector']); n1.inputs['Scale'].default_value=2.0; n1.inputs['Detail'].default_value=5; n1.inputs['Distortion'].default_value=1.6; ri=g.math('ABSOLUTE',g.math('SUBTRACT',n1.outputs[0],.5),0); fil=g.ramp(ri,[(0,(1,1,1)),(.030,(.35,.35,.35)),(.11,(0,0,0))]); lw=g.n('ShaderNodeLayerWeight'); lw.inputs[0].default_value=.5; core=g.ramp(lw.outputs['Facing'],[(0,(.80,.80,.80)),(.22,(.42,.42,.42)),(.55,(.22,.22,.22)),(.80,(.50,.50,.50)),(1,(.0,.0,.0))]); al=g.math('MINIMUM',g.math('ADD',fil,core),1.0); hw=g.ramp(lw.outputs['Facing'],[(0,(1,1,1)),(.20,(.2,.2,.2)),(.4,(0,0,0))]); col=g.mix(g.math('MAXIMUM',g.math('MULTIPLY',fil,.8),hw),tuple(.62*x**1.7 for x in c),tuple(.55+.45*x for x in c)); em=g.n('ShaderNodeEmission'); g.l(col,em.inputs[0]); em.inputs[1].default_value=1.0; tr=g.n('ShaderNodeBsdfTransparent'); mx=g.n('ShaderNodeMixShader'); g.l(al,mx.inputs[0]); g.l(tr.outputs[0],mx.inputs[1]); g.l(em.outputs[0],mx.inputs[2]); g.l(mx.outputs[0],g.out.inputs[0]); b=ball(1,5,g.m)
        for i in range(8):
            if QUICK and i%4: continue
            n1.inputs['W'].default_value=1.2*math.sin(i/8*2*math.pi); b.rotation_euler=(i/8*2*math.pi,0,i/8*2*math.pi); shoot(os.path.join(OUT,f'plasma_{f}_{i}.png'),128,128,2.15)
        b.hide_render=True
    # torn rock, for meteors and the ground
    g=G('rock'); hh=g.noise(3,12,.65,.4); k=g.cracks(2.4,.05); rk=ball(.92,5,g.surf(g.ramp(hh,[(.3,(.025,.021,.019)),(.7,(.19,.145,.115))]),.9,hh,1.,g.mix(k,(0,0,0),(1,.20,.02)),3.0,dist=.1))
    for v in rk.data.vertices: q=v.co.copy(); v.co=Vector((q.x,q.y*.8,q.z*.72))*(1+.30*mn.fractal(q*1.3+Vector((3,1,5)),1.,2.,5)-.16*abs(mn.noise(q*2.4)))
    for i in range(6):
        if QUICK and i%3: continue
        rk.rotation_euler=(i/6*2*math.pi,.5,i/6*2*math.pi); shoot(os.path.join(OUT,f'rock_{i}.png'),112,112,2.35)
    rk.hide_render=True
    # glowing faults laid over a planet about to break
    g=G('fault'); k=g.cracks(1.9,.030,.45); em=g.n('ShaderNodeEmission'); em.inputs[0].default_value=(1,.42,.10,1); em.inputs[1].default_value=1.2; g.l(g.mix(k,(1,.12,.01),(1,.66,.26)),em.inputs[0]); tr=g.n('ShaderNodeBsdfTransparent'); mx=g.n('ShaderNodeMixShader'); g.l(k,mx.inputs[0]); g.l(tr.outputs[0],mx.inputs[1]); g.l(em.outputs[0],mx.inputs[2]); g.l(mx.outputs[0],g.out.inputs[0]); g.m.use_backface_culling=True; b=ball(1,6,g.m); bpy.ops.mesh.primitive_circle_add(vertices=8); bpy.ops.object.delete(); shoot(os.path.join(OUT,'fault.png'),320,320,2.2)
print('DONE',WHAT)
