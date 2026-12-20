"""Blender, body coordinates in metres (right, forward, up). Run with -b -P forge/sculpt.py."""
import bpy, math, sys, os, random
import numpy as np
from math import sin,cos,pi,tau
from mathutils import Vector as V
from pathlib import Path
src=Path(__file__).resolve().parent
out=src.parent/'game'/'models'
bpy.ops.wm.read_factory_settings(use_empty=True)
random.seed(43)
rng=np.random.default_rng(42)
# Each region of the painted palette is 128 texels. Grain, pitting, scuffs,
# seam darkening and colour variation are baked into the diffuse maps.
steel,edge,black,gabardine,red,hide,bronze,ash,ochre,oak,fur,ivory,violet,linen,navy,ember=range(16)
palette=['918681','beb1a0','1b1617','413539','81231c','68432f','a37b52','5e5554','9a7046','5b402c','d46c28','e7c499','896b98','b69971','332831','d25e2f']
def swatch(id):
    y,x=np.mgrid[0:128,0:128]
    def noise(s): return rng.normal(size=(128//s,128//s)).repeat(s,0).repeat(s,1)
    n=noise(16)*.035+noise(8)*.055+noise(4)*.06+noise(2)*.047+noise(1)*.059
    col=np.array(list(bytes.fromhex(palette[id])))/255.
    if id in [steel,edge,bronze,ash]:
        n+=.065*np.sin((x+y*.3)/12)+.07*np.cos((x-y*.15)/5)
        for i in range(75):
            dx=x-rng.integers(128); dy=y-rng.integers(128)
            n+=np.where((abs(dx+dy*rng.uniform(-2,2))<.64)&(abs(dy)<rng.integers(2,15)),rng.uniform(-.39,.45),0)
        n+=np.where((y<5)|(y>120),.2,0)
    else:
        n+=.06*np.sin(x*.31+.8*np.sin(y/36))+.08*np.cos(x*.17)+.029*((x+y)%2)
        if id==oak or id==ochre: n+=.088*np.sin(x*1.25+np.sin(.12*y))
    n-=.20*(1-y/127)**4+.15*(y/127)**8
    dirt=np.clip(-noise(8)*.65-noise(4)*.45-noise(2)*.55-.9,0,1)
    return np.clip(col*(1+n[:,:,None])-dirt[:,:,None]*[.06,.08,.08],.012,1)
def image(name,arr):
    h,w,_=arr.shape
    im=bpy.data.images.new(name,w,h,alpha=False)
    im.pixels.foreach_set(np.dstack((arr,np.ones((h,w)))).astype('f').flatten())
    im.filepath_raw=str(src/(name+'.png')); im.file_format='PNG'; im.save(); im.pack()
    return im
atlas=image('Harness',np.vstack([np.hstack([swatch(i+j*4) for i in range(4)]) for j in range(4)]))
def surface(name,metal,rough):
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    nt=mat.node_tree
    bs=nt.nodes.get("Principled BSDF")
    tex=nt.nodes.new("ShaderNodeTexImage")
    tex.image=atlas; tex.location=(-400,230); tex.interpolation='Closest'
    nt.links.new(tex.outputs['Color'],bs.inputs['Base Color'])
    bs.inputs['Metallic'].default_value=metal
    bs.inputs['Roughness'].default_value=rough
    return mat
mats=[surface("Hammered",.43,.57),surface("Woven",.0,.95)]
def xyz(pt): return (pt[0],-pt[1],pt[2])
def reset():
    global vertices,polys,coords,skin,types,bones
    vertices=[]; polys=[]; coords=[]; skin={}; types=[]; bones={}
    joint("Root",None,(0,0,0))
    joint("Pelvis","Root",(0,0,1.02))
    joint("Spine","Pelvis",(0,0,1.14))
    joint("Head","Spine",(0,0,1.82))
    joint("Mantle","Spine",(0,-.17,1.72))
    for k in (-1,1):
        a,b,c,d,e=limbs(k)
        joint(a,"Pelvis",(.16*k,0,1.06)); joint(b,a,(.19*k,.035,.56))
        joint(c,"Spine",(.34*k,0,1.68)); joint(d,c,(.44*k,0,1.34)); joint(e,d,(.47*k,.2,1.06))
def limbs(k): return [s+('_L' if k<0 else '_R') for s in ('Thigh','Calf','Arm','Elbow','Grip')]
def joint(name,parent,pos):
    bones[name]=(parent,pos)
def point(pt,bone):
    skin.setdefault(bone,[]).append(len(vertices))
    vertices.append(xyz(pt))
    return len(vertices)-1
def face(ids,uv,mat):
    polys.append(ids)
    types.append(int(mat not in [steel,edge,bronze,ash]))
    coords.extend([((mat%4+.026+u*.948)*.25,(mat//4+.026+v*.948)*.25) for u,v in uv])
def shell(bone,mat,rows,wrap=True,ends=True,trim=()):
    n=len(rows[0]); width=n if wrap else n-1
    rings=[[point(p,bone) for p in row] for row in rows]
    for j in range(len(rings)-1):
        low,high=rings[j:j+2]
        for i in range(width):
            l=(i+1)%n; u=i/width; u2=(i+1)/width; v=j/(len(rows)-1); v2=(j+1)/(len(rows)-1)
            face([low[i],low[l],high[l],high[i]],[(u,v),(u2,v),(u2,v2),(u,v2)],edge if j in trim else mat)
    if ends:
        for index in (0,-1):
            ids=rings[index][::-1] if index==0 else rings[index]
            face(ids,[(.5+.45*cos(i*tau/n),.5+.45*sin(i*tau/n)) for i in range(n)],mat)
def loft(b,mat,profile,n=8,warp=None,offset=0,trim=()):
    rows=[]
    for j,(z,x,y,w,d) in enumerate(profile):
        row=[]
        for i in range(n):
            a=offset+i*tau/n
            p=V((x+w*sin(a),y+d*cos(a),z))
            if warp: p=warp(p,j,i,a)
            row.append(p)
        rows.append(row)
    shell(b,mat,rows,trim=trim)
def shaft(b,mat,a,z,r,r2=None,n=7):
    a=V(a); z=V(z); f=(z-a).normalized()
    x=f.cross(V((0,0,1)) if abs(f.z)<.93 else V((1,0,0))).normalized()
    y=x.cross(f)
    shell(b,mat,[[pt+rr*(x*cos(i*tau/n)+y*sin(i*tau/n)) for i in range(n)] for pt,rr in [(a,r),(z,r if r2 is None else r2)]])
def plaque(b,mat,pt,size):
    x,y,z=pt; w,d,h=size
    shell(b,mat,[[(x+sx*w/2,y+sy*d/2,z+sz*h/2) for sx,sy in [(-1,1),(1,1),(1,-1),(-1,-1)]] for sz in [-1,1]])
def cloth(b,mat,profile,n=12,tear=0,fold=.025):
    rows=[]
    for j,(z,x,y,width,bow) in enumerate(profile):
        row=[]
        for i in range(n+1):
            t=i*2/n-1
            hem=tear*(random.random()-.45) if j==0 else 0
            row.append((x+t*width,y+bow*t*t+fold*(cos(t*14+j*.5)+.46*sin(31*t)),z+hem))
        rows.append(row)
    shell(b,mat,rows,False,False)
def blade(b,pt,katana=False):
    a=V(pt); f=V((-.61,.71,-.499) if not katana else (.51,.81,-.31)).normalized()
    x=V((.92,-.22,.62) if katana else (.28,.34,1)).normalized(); x=(x-x.dot(f)*f).normalized(); y=x.cross(f)
    def p(t): return a+f*t+x*(.072*t*t if katana else 0)
    shaft(b,black,p(-.31),p(.14),.033)
    for i in range(7):
        t=i*.055-.27; shaft(b,hide,p(t),p(t+.024),.035,n=6)
    shaft(b,bronze,p(-.38),p(-.30),.052,.042)
    if katana: shaft(b,bronze,p(.11),p(.145),.098,n=10)
    else:
        for s in [-1,1]:
            shaft(b,ash,p(.1),p(.17)+x*s*.237,.049,.025,n=5)
            shaft(b,bronze,p(.175)+x*s*.21,p(.18)+x*s*.264,.04,.019,n=5)
    shaft(b,bronze,p(.145),p(.21),.056,.046)
    rows=[]
    for t,width in [(.20,.089),(.31,.103),(.67,.099),(1.11,.092),(1.47,.074),(1.67,.002)]:
        w=width*(.49 if katana else 1); tt=t*(.94 if katana else .89)
        rows.append([p(tt)+x*w*i+y*w*j for i,j in [(1,0),(.72,.19),(0,.31),(-.72,.19),(-1,0),(-.72,-.19),(0,-.31),(.72,-.19)]])
    base=len(coords); before=len(types); shell(b,edge if katana else steel,rows)
    for index in range(before,len(types)-2):
        if not katana and (index-before)%8 in (0,3,4,7):
            for q in range(4):
                u,v=coords[base+(index-before)*4+q]
                coords[base+(index-before)*4+q]=(u+.25,v)
def legs(k,heavy=True,pants=gabardine):
    thigh,shin,*_=limbs(k)
    x=k*.19
    loft(thigh,pants,[(.50,x,.035,.1,.095),(.74,k*.17,0,.136,.14),(.96,k*.15,0,.145,.16),(1.1,k*.15,0,.135,.13)])
    loft(shin,black,[(.08,x*1.24,0,.079,.094),(.38,x*1.12,-.01,.088,.096),(.61,x,.03,.096,.11)])
    loft(shin,ash if heavy else hide,[(.1,x*1.24,0,.087,.107),(.205,x*1.19,0,.074,.082),(.39,x*1.1,-.005,.098,.1),(.49,x*1.02,.022,.107,.116)])
    loft(shin,ash if heavy else hide,[(.014,x*1.25,.076,.114,.211),(.081,x*1.25,.083,.112,.206),(.14,x*1.24,.043,.094,.155),(.18,x*1.24,0,.084,.093)])
    loft(shin,black,[(0,x*1.25,.076,.115,.213),(.032,x*1.25,.076,.115,.213)])
    if heavy:
        loft(shin,steel,[(.43,x,.06,.12,.128),(.5,x,.07,.143,.15),(.623,x,.061,.118,.128),(.642,x,.06,.09,.107)],7,trim=(2,))
        loft(thigh,ash,[(.7,k*.172,.018,.158,.171),(.96,k*.15,0,.155,.184)])
        loft(thigh,steel,[(.93,k*.217,.026,.148,.194),(1.07,k*.175,.01,.132,.18),(1.22,k*.162,0,.104,.147)],7,lambda p,j,i,a:p+V((0,0,-.043*sin(a)*k)))
        loft(shin,steel,[(.132,x*1.23,.03,.096,.132),(.21,x*1.20,.02,.081,.09)],7)
def hand(b,pt,armored):
    x,y,z=pt
    loft(b,ash if armored else hide,[(z-.093,x,y,.059,.059),(z-.054,x,y+.015,.076,.087),(z+.044,x,y,.077,.089),(z+.102,x,y-.03,.061,.068)],7)
    for j in range(3):
        q=y-.041+.045*j
        shaft(b,black,(x,q,z-.032),(x+.043,q+.02,z-.113),.031,.023,5)
    shaft(b,hide,(x+.03,y+.019,z+.04),(x+.055,y+.054,z-.023),.036,.022,6)
def knight():
    B='Spine'; H='Head'; P='Pelvis'
    loft(B,black,[(1.01,0,0,.23,.17),(1.5,0,0,.29,.202),(1.77,0,0,.245,.144),(1.93,0,0,.124,.119)],10)
    for j in range(3):
        z=1.16+j*.107
        loft(B,ash,[(z,0,0,.242+.014*j,.18+j*.01),(z+.125,0,0,.251+j*.015,.183+j*.01)],10)
    loft(B,steel,[(1.41,0,.01,.302,.211),(1.46,0,.018,.318,.235),(1.625,0,0,.351,.246),(1.752,0,0,.255,.158),(1.772,0,0,.185,.137)],10,lambda p,j,i,a:p+V((0,.027 if i==0 else 0,.076 if i==0 and j<2 else 0)))
    loft(P,hide,[(1.13,0,0,.277,.205),(1.226,0,0,.273,.203)],12)
    plaque(P,steel,(0,.213,1.18),(.167,.045,.086))
    cloth(P,red,[(.52,0,.233,.137,-.02),(.9,0,.215,.122,-.03),(1.14,0,.202,.083,0)],12,.094,.011)
    cloth("Mantle",red,[(.503,0,-.512,.465,.089),(.69,0,-.465,.452,.087),(1.21,0,-.33,.364,.072),(1.65,0,-.261,.302,.038),(1.785,0,-.203,.239,.052)],30,.18,.035)
    for j in range(2):
        loft(B,red,[(1.712+j*.04,0,.015,.269,.278),(1.788+j*.048,0,.025,.288,.284),(1.82+j*.026,0,.023,.234,.21)],12,lambda p,t,i,a:p-V((0,0,.081*max(0,cos(a))**2)))
    loft(H,black,[(1.823,0,0,.12,.135),(1.942,0,.019,.123,.155),(2.024,0,.019,.122,.151),(2.078,0,0,.128,.145)],10)
    loft(H,steel,[(1.819,0,.023,.099,.125),(1.855,0,.018,.132,.154),(1.976,0,.027,.134,.174)],10,lambda p,j,i,a:p+V((0,.032 if i==0 else 0,-.014 if i==0 else 0)))
    loft(H,steel,[(2.011,0,.013,.146,.17),(2.037,0,.011,.147,.172),(2.14,0,0,.125,.141),(2.189,0,0,.052,.082),(2.20,0,.008,.018,.035)],10,lambda p,j,i,a:p+V((0,.022 if i==0 else 0,-.018 if i==0 else 0)))
    for k in (-1,1):
        legs(k)
        loft(H,ash,[(1.871,k*.098,.003,.045,.099),(1.98,k*.101,-.017,.043,.115),(2.043,k*.10,-.009,.039,.115)],6)
        shaft(H,bronze,(k*.134,.015,2.035),(k*.149,.015,2.035),.012,.011,6)
        _,_,arm,fore,grip=limbs(k)
        loft(arm,ash,[(1.286,k*.454,.01,.093,.092),(1.421,k*.422,0,.118,.133),(1.625,k*.353,0,.139,.148),(1.7,k*.344,0,.11,.11)])
        loft(arm,black,[(1.52,k*.4,0,.16,.173),(1.62,k*.386,0,.174,.198)])
        loft(arm,steel,[(1.529,k*.392,0,.177,.212),(1.558,k*.392,0,.19,.218),(1.695,k*.37,0,.154,.181),(1.783,k*.335,0,.104,.115),(1.861,k*.306,0,.02,.033)],8,lambda p,j,i,a:p+V((0,0,-.036*k*sin(a))),trim=(0,))
        loft(fore,ash,[(1.049,k*.487,.184,.073,.08),(1.194,k*.477,.086,.092,.098),(1.34,k*.449,0,.105,.112)])
        loft(fore,steel,[(1.215,k*.478,.083,.116,.135),(1.344,k*.454,.01,.104,.117),(1.389,k*.447,0,.094,.112)],7)
        hand(grip,(k*.487,.197,1.035),True)
    blade("Grip_L",(-.487,.197,1.035))


def mirror_x():
    """Mirror the current character across the body midline (right hand becomes +body right)."""
    global vertices,polys,coords,bones
    vertices=[(-v[0],v[1],v[2]) for v in vertices]
    bones={k:(p,(-pt[0],pt[1],pt[2])) for k,(p,pt) in bones.items()}
    flipped=[]; start=0
    for j,poly in enumerate(polys):
        n=len(poly); seg=coords[start:start+n]; start+=n
        polys[j]=poly[::-1]; flipped.extend(seg[::-1])
    coords=flipped


def export(name,fn):
    reset(); fn()
    data=bpy.data.meshes.new(name)
    data.from_pydata(vertices,[],polys); data.update()
    uv=data.uv_layers.new(name='Atlas')
    assert len(uv.data)==len(coords)
    for i,st in enumerate(coords): uv.data[i].uv=st
    for m in mats: data.materials.append(m)
    for j,f in enumerate(data.polygons): f.material_index=types[j]
    obj=bpy.data.objects.new(name,data)
    bpy.context.collection.objects.link(obj)
    sk=bpy.data.armatures.new(name+'Skeleton')
    rig=bpy.data.objects.new('Rig',sk)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active=rig
    bpy.ops.object.mode_set(mode='EDIT')
    for key,(parent,pt) in bones.items():
        bn=sk.edit_bones.new(key); bn.head=xyz(pt); bn.tail=bn.head+V((0,0,.14))
        if parent: bn.parent=sk.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    for key,ids in skin.items():
        g=obj.vertex_groups.new(name=key); g.add(ids,1,'REPLACE')
    obj.parent=rig; obj.modifiers.new('Bind','ARMATURE').object=rig
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True); rig.select_set(True)
    print("REPORT",name,sum(len(p)-2 for p in polys),"tris",len(bones),"bones",len(coords),"UV loops")
    bpy.ops.wm.save_as_mainfile(filepath=str(src/(name+'.blend')))
    bpy.ops.export_scene.gltf(filepath=str(out/(name+'.glb')),export_format='GLB',use_selection=True,export_animations=False,export_texcoords=True,export_skins=True)
    bpy.data.objects.remove(obj,do_unlink=True); bpy.data.objects.remove(rig,do_unlink=True)
bpy.context.preferences.filepaths.save_version=0
export('Warden',knight)
exec(compile((src/'companions.py').read_text(encoding="utf-8-sig"),"companions.py","exec"))
