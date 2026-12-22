# One picture for the whole outfit: the loader binds a single colour texture per character.
# blender -b -P atlas.py -- in.glb out.glb   (writes out.tex beside it: u32 w, u32 h, RGBA rows)
import bpy,sys,json,struct,os,tempfile,numpy as np
src,dst=sys.argv[sys.argv.index('--')+1:]
b=open(src,'rb').read(); n=struct.unpack('<I',b[12:16])[0]; j=json.loads(b[20:20+n]); blob=bytearray(b[28+n:]); acc,bv=j['accessors'],j['bufferViews']
S,BODY,CELL,PAD=2048,1780,256,6
def image(i):
    im=j['images'][i]; v=bv[im['bufferView']]; o=v.get('byteOffset',0); p=os.path.join(tempfile.mkdtemp(),'i.'+im['mimeType'].split('/')[1]); open(p,'wb').write(blob[o:o+v['byteLength']])
    m=bpy.data.images.load(p); m.colorspace_settings.name='Non-Color'; a=np.empty(m.size[0]*m.size[1]*4,np.float32); m.pixels.foreach_get(a); return a.reshape(m.size[1],m.size[0],4)[::-1,:,:3]
def sample(a,u,v,wrap):
    h,w=a.shape[:2]; x=u*w-.5; y=v*h-.5; x0,y0=np.floor(x).astype(int),np.floor(y).astype(int); fx,fy=(x-x0)[...,None],(y-y0)[...,None]
    ix=(lambda k,m:k%m) if wrap else (lambda k,m:np.clip(k,0,m-1))
    return (a[ix(y0,h),ix(x0,w)]*(1-fx)+a[ix(y0,h),ix(x0+1,w)]*fx)*(1-fy)+(a[ix(y0+1,h),ix(x0,w)]*(1-fx)+a[ix(y0+1,h),ix(x0+1,w)]*fx)*fy
def shrink(a,t):
    while a.shape[0]>=2*t: a=(a[::2,::2]+a[1::2,::2]+a[::2,1::2]+a[1::2,1::2])/4
    return a
def srgb(c): c=np.clip(np.array(c[:3]),0,1); return np.where(c<=.0031308,c*12.92,1.055*c**(1/2.4)-.055)
def uv(p):
    a=acc[p['attributes']['TEXCOORD_0']]; v=bv[a['bufferView']]; assert a['componentType']==5126 and v.get('byteStride',8)==8
    return np.frombuffer(blob,np.float32,a['count']*2,v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,2)
prims=[(m.get('name',''),p) for m in j['meshes'] for p in m['primitives']]; seen=[p['attributes']['TEXCOORD_0'] for _,p in prims]; assert len(set(seen))==len(seen)
A=np.zeros((S,S,3),np.float32); cells=[(BODY+8,y) for y in range(0,S-CELL+1,CELL)]+[(x,BODY+8) for x in range(0,BODY-CELL+1,CELL)]
groups={}
for name,p in prims: groups.setdefault(p['material'],[]).append((name,p))
tris=lambda ps:sum(acc[p['indices']]['count'] for _,p in ps)
order=sorted(groups,key=lambda m:-tris(groups[m])); ci=0
for k,m in enumerate(order):
    pb=j['materials'][m].get('pbrMetallicRoughness',{}); tex=pb.get('baseColorTexture'); img=image(j['textures'][tex['index']]['source']) if tex else None
    us=[uv(p) for _,p in groups[m]]; allu=np.concatenate(us)
    if k==0:
        assert img is not None and allu.min()>-.01 and allu.max()<1.01; ox,oy,size=0,0,BODY; lo,hi=np.zeros(2),np.ones(2); img=shrink(img,BODY)
    else: (ox,oy),size=cells[ci],CELL; ci+=1; lo,hi=(allu.min(0),allu.max(0)) if tex else (np.zeros(2),np.ones(2)); hi=np.maximum(hi,lo+1e-3)
    full=size+(8 if k==0 else 0); g=(np.arange(full)+.5-PAD)/(size-2*PAD)
    if tex:
        uu,vv=np.meshgrid(lo[0]+g*(hi[0]-lo[0]),lo[1]+g*(hi[1]-lo[1])); A[oy:oy+full,ox:ox+full]=sample(img,uu,vv,k>0)
    else: A[oy:oy+full,ox:ox+full]=srgb(pb.get('baseColorFactor',[1,1,1]))
    for u in us:
        t=np.clip((u-lo)/(hi-lo),0,1) if tex else np.full_like(u,.5)
        u[:]=(np.array([ox,oy])+PAD+t*(size-2*PAD))/S
    print('CELL',j['materials'][m].get('name'),tris(groups[m])//3,(ox,oy))
px=np.ones((S,S,4),np.float32); px[...,:3]=np.clip(A,0,1); q=(px*255+.5).astype(np.uint8)
open(os.path.splitext(dst)[0]+'.tex','wb').write(struct.pack('<II',S,S)+q.tobytes())
o=bpy.data.images.new('atlas',S,S); o.colorspace_settings.name='Non-Color'; o.pixels.foreach_set(px[::-1].ravel()); jp=os.path.join(tempfile.mkdtemp(),'a.jpg'); o.file_format='JPEG'; o.filepath_raw=jp; o.save()
# new file: same buffers without the old pictures
old={im['bufferView'] for im in j['images']}; out=bytearray(); newbv=[]; ren={}
for i,v in enumerate(bv):
    if i in old: continue
    while len(out)%4: out.append(0)
    ren[i]=len(newbv); s=v.get('byteOffset',0); newbv.append({**v,'byteOffset':len(out)}); out+=blob[s:s+v['byteLength']]
for a in acc: a['bufferView']=ren[a['bufferView']]
while len(out)%4: out.append(0)
d=open(jp,'rb').read(); newbv.append({'buffer':0,'byteOffset':len(out),'byteLength':len(d)}); out+=d
while len(out)%4: out.append(0)
j['bufferViews']=newbv; j['buffers']=[{'byteLength':len(out)}]; j['images']=[{'name':'atlas','mimeType':'image/jpeg','bufferView':len(newbv)-1}]; j['samplers']=[{}]; j['textures']=[{'source':0,'sampler':0}]
j['materials']=[{'name':'ZNX atlas','pbrMetallicRoughness':{'baseColorTexture':{'index':0},'metallicFactor':0,'roughnessFactor':.75}}]
j.pop('extensionsUsed',None); j.pop('extensionsRequired',None)
for _,p in prims: p['material']=0
t=json.dumps(j,separators=(',',':')).encode(); t+=b' '*(-len(t)%4)
open(dst,'wb').write(struct.pack('<4sII',b'glTF',2,28+len(t)+len(out))+struct.pack('<I4s',len(t),b'JSON')+t+struct.pack('<I4s',len(out),b'BIN\0')+out); print('DONE',dst,len(out)//1024,'KB')
