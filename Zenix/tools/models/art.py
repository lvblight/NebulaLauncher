"""Nebula's own scenery (1.33.0): a nebula, a great planet at dawn, a ringed one and a belt of stones. Original, all computed.
blender -b -P art.py -- <out.png> <launcher|menu> [samples]"""
import bpy,sys,math,random
from mathutils import Vector
A=sys.argv[sys.argv.index('--')+1:]; out,kind=A[0],A[1]; spp=int(A[2]) if len(A)>2 else 96; random.seed(8)
bpy.ops.wm.read_factory_settings(use_empty=True); S=bpy.context.scene; S.render.engine='CYCLES'
try:
    p=bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type='OPTIX'; p.get_devices(); [setattr(d,'use',True) for d in p.devices]; S.cycles.device='GPU'
except Exception as e: print('cpu',e)
S.cycles.samples=spp; S.cycles.use_denoising=True; S.view_settings.view_transform='AgX'; S.view_settings.look='AgX - Medium High Contrast'
S.render.resolution_x,S.render.resolution_y=(2560,1440) if kind=='launcher' else (1280,330)
def tree(m): m.use_nodes=True; t=m.node_tree; t.nodes.clear(); return t
class T:
    def __init__(s,t): s.t=t
    def n(s,k,**p):
        x=s.t.nodes.new(k)
        for a,b in p.items(): setattr(x,a,b)
        return x
    def l(s,a,b): s.t.links.new(a,b)
    def noise(s,v,sc,det=8,dist=0,rough=.6):
        x=s.n('ShaderNodeTexNoise'); x.inputs['Scale'].default_value=sc; x.inputs['Detail'].default_value=det; x.inputs['Distortion'].default_value=dist; x.inputs['Roughness'].default_value=rough; s.l(v,x.inputs['Vector']); return x.outputs[0]
    def ramp(s,f,st):
        x=s.n('ShaderNodeValToRGB'); e=x.color_ramp.elements
        while len(e)<len(st): e.new(.5)
        for q,(p,c) in zip(e,st): q.position=p; q.color=(*c,1)
        s.l(f,x.inputs[0]); return x.outputs[0]
    def mix(s,mode,f,a,b):
        x=s.n('ShaderNodeMix',data_type='RGBA',blend_type=mode); x.inputs[0].default_value=f; s.l(a,x.inputs[6]); s.l(b,x.inputs[7]); return x.outputs[2]
# ---- the sky
w=bpy.data.worlds.new('w'); S.world=w; t=T(tree(w)); co=t.n('ShaderNodeTexCoord').outputs['Generated']
a=t.ramp(t.noise(co,2.6,12,1.1),[(.40,(0,0,0)),(.55,(.030,.012,.10)),(.66,(.16,.035,.30)),(.80,(.75,.22,.62))])
b=t.ramp(t.noise(co,3.7,12,.8),[(.46,(0,0,0)),(.60,(.0,.055,.10)),(.74,(.02,.34,.40)),(.88,(.35,.95,.90))])
stars=t.ramp(t.noise(co,420,1,0,.5),[(.79,(0,0,0)),(.83,(1.3,1.3,1.6))]); big=t.ramp(t.noise(co,300,0,0),[(.86,(0,0,0)),(.89,(5,5,6))])
sky=t.mix('ADD',1,t.mix('ADD',1,a,b),t.mix('ADD',1,stars,big)); bg=t.n('ShaderNodeBackground'); t.l(sky,bg.inputs[0]); bg.inputs[1].default_value=.85; t.l(bg.outputs[0],t.n('ShaderNodeOutputWorld').inputs[0])
# ---- worlds
def ball(at,r,name,seg=192):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg,ring_count=seg//2,radius=r,location=at); o=bpy.context.object; bpy.ops.object.shade_smooth(); m=bpy.data.materials.new(name); o.data.materials.append(m); return o,T(tree(m))
def rock_world(at,r,cols,sc,glow=None,bump=.35):
    o,t=ball(at,r,'p'); v=t.n('ShaderNodeTexCoord').outputs['Object']; mp=t.n('ShaderNodeMapping'); mp.inputs[3].default_value=(1/r,)*3; mp.inputs[2].default_value=(.4,.3,1.1); t.l(v,mp.inputs[0]); v=mp.outputs[0]
    f=t.noise(v,sc,14,.7,.62); p=t.n('ShaderNodeBsdfPrincipled'); t.l(t.ramp(f,cols),p.inputs['Base Color']); p.inputs['Roughness'].default_value=.75
    bp=t.n('ShaderNodeBump'); bp.inputs['Strength'].default_value=bump; bp.inputs['Distance'].default_value=.06*r; t.l(t.noise(v,sc*3,14,.3,.68),bp.inputs['Height']); t.l(bp.outputs[0],p.inputs['Normal'])
    if glow:
        q=t.noise(v,sc*1.7,12,1.4,.55); e=t.ramp(q,[(.490,(0,0,0)),(.5,glow),(.510,(0,0,0))]); t.l(e,p.inputs['Emission Color']); p.inputs['Emission Strength'].default_value=.55
    t.l(p.outputs[0],t.n('ShaderNodeOutputMaterial').inputs[0]); return o
def air(at,r,c,power,k=2.6):                                  # a rim of light, brighter on the sun's side
    o,t=ball(at,r*1.022,'air'); lw=t.n('ShaderNodeLayerWeight'); lw.inputs[0].default_value=.5
    pw=t.n('ShaderNodeMath',operation='POWER'); t.l(lw.outputs['Facing'],pw.inputs[0]); pw.inputs[1].default_value=k
    g=t.n('ShaderNodeNewGeometry'); d=t.n('ShaderNodeVectorMath',operation='DOT_PRODUCT'); t.l(g.outputs['Normal'],d.inputs[0]); d.inputs[1].default_value=SUN
    mr=t.n('ShaderNodeMapRange'); t.l(d.outputs['Value'],mr.inputs[0]); mr.inputs[1].default_value=-.25; mr.inputs[2].default_value=.7
    mu=t.n('ShaderNodeMath',operation='MULTIPLY'); t.l(pw.outputs[0],mu.inputs[0]); t.l(mr.outputs[0],mu.inputs[1]); mu2=t.n('ShaderNodeMath',operation='MULTIPLY'); t.l(mu.outputs[0],mu2.inputs[0]); mu2.inputs[1].default_value=power
    em=t.n('ShaderNodeEmission'); em.inputs[0].default_value=(*c,1); t.l(mu2.outputs[0],em.inputs[1]); tr=t.n('ShaderNodeBsdfTransparent'); ad=t.n('ShaderNodeAddShader'); t.l(em.outputs[0],ad.inputs[0]); t.l(tr.outputs[0],ad.inputs[1]); t.l(ad.outputs[0],t.n('ShaderNodeOutputMaterial').inputs[0]); o.visible_shadow=False
SUN=Vector((-.50,.72,.56)).normalized()
L=bpy.data.lights.new('s','SUN'); L.energy=6.5; L.angle=.01; L.color=(1,.86,.80); o=bpy.data.objects.new('s',L); S.collection.objects.link(o); o.rotation_euler=SUN.to_track_quat('Z','Y').to_euler()
if kind=='launcher': P,R,q,qr=(7.6,17,-6.6),8.2,(2.2,30,5.4),1.75
else: P,R,q,qr=(5.2,17,-4.2),5.2,(.9,30,1.45),.95
rock_world(P,R,[(.30,(.005,.004,.016)),(.46,(.022,.012,.06)),(.56,(.09,.035,.14)),(.70,(.24,.11,.27))],2.1,(.9,.10,.42),.5); air(P,R,(.50,.28,1.),4.5,6.)
rock_world(q,qr,[(.3,(.02,.10,.13)),(.5,(.05,.36,.38)),(.7,(.55,.85,.80))],2.4,None,.2); air(q,qr,(.25,.95,.95),3.,4.)
# its rings
bpy.ops.mesh.primitive_circle_add(vertices=256,radius=qr*2.35,fill_type='NGON',location=q,rotation=(.36,.42,.2)); o=bpy.context.object; m=bpy.data.materials.new('r'); o.data.materials.append(m); t=T(tree(m))
le=t.n('ShaderNodeVectorMath',operation='LENGTH'); t.l(t.n('ShaderNodeTexCoord').outputs['Object'],le.inputs[0]); cb=t.n('ShaderNodeCombineXYZ'); t.l(le.outputs['Value'],cb.inputs[0]); nn=t.noise(cb.outputs[0],7/qr,8,0,.8)
mr=t.n('ShaderNodeMapRange'); t.l(le.outputs['Value'],mr.inputs[0]); mr.inputs[1].default_value=qr*1.35; mr.inputs[2].default_value=qr*2.35; al=t.ramp(mr.outputs[0],[(0,(0,0,0)),(.03,(.8,)*3),(.55,(.55,)*3),(.60,(.08,)*3),(.66,(.6,)*3),(1,(0,0,0))]); mu=t.mix('MULTIPLY',1,al,t.ramp(nn,[(.3,(.1,)*3),(.65,(1,1,1))]))
df=t.n('ShaderNodeEmission'); df.inputs[0].default_value=(.62,.70,.95,1); df.inputs[1].default_value=.75; tr=t.n('ShaderNodeBsdfTransparent'); mx=t.n('ShaderNodeMixShader'); t.l(mu,mx.inputs[0]); t.l(tr.outputs[0],mx.inputs[1]); t.l(df.outputs[0],mx.inputs[2]); t.l(mx.outputs[0],t.n('ShaderNodeOutputMaterial').inputs[0])
# ---- the belt
m=bpy.data.materials.new('st'); t=T(tree(m)); p=t.n('ShaderNodeBsdfPrincipled'); p.inputs['Base Color'].default_value=(.10,.075,.13,1); p.inputs['Roughness'].default_value=.9; t.l(p.outputs[0],t.n('ShaderNodeOutputMaterial').inputs[0])
tx=bpy.data.textures.new('n','VORONOI'); tx.noise_scale=.9; tx2=bpy.data.textures.new('n2','CLOUDS'); tx2.noise_scale=.35; meshes=[]
for i in range(7):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=5,radius=1,location=(i*5,-300,0)); o=bpy.context.object
    for te,s in ((tx,.75),(tx2,.22)): d=o.modifiers.new('d','DISPLACE'); d.texture=te; d.strength=s; d.texture_coords='GLOBAL'
    bpy.ops.object.modifier_apply(modifier='d'); bpy.ops.object.modifier_apply(modifier=o.modifiers[0].name); bpy.ops.object.shade_smooth(); o.data.materials.append(m); meshes.append(o.data)
for i in range(130):
    f=random.random(); x=-13+26*f if kind=='launcher' else -7+14*f; y=random.uniform(9,24); z=(-1.6+.17*x+random.gauss(0,.55)) if kind=='launcher' else (-.55+.12*x+random.gauss(0,.32)); o=bpy.data.objects.new('a',random.choice(meshes)); S.collection.objects.link(o)
    r=random.paretovariate(2.4)*.045; r=min(r,.42)*(1 if kind=='launcher' else .6); o.location=(x,y,z); o.scale=(r,r*random.uniform(.6,1),r*random.uniform(.6,1)); o.rotation_euler=[random.uniform(0,6) for _ in 'xyz']
c=bpy.data.cameras.new('c'); c.lens=32 if kind=='launcher' else 62; o=bpy.data.objects.new('c',c); S.collection.objects.link(o); o.location=(0,0,0); o.rotation_euler=(math.pi/2,0,0); S.camera=o
# ---- bloom
try:
    S.use_nodes=True; ct=getattr(S,'node_tree',None)
except Exception: ct=None
S.render.image_settings.file_format='PNG'; S.render.filepath=out; bpy.ops.render.render(write_still=True); print('DONE',out)
