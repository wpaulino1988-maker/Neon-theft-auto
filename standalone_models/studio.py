"""Standalone Blender model workshop. Coordinates are right, forward, up in metres."""
import bpy, bmesh, sys, math, random
from math import sin, cos, pi, tau, sqrt, radians
from pathlib import Path
from mathutils import Vector as V, Matrix

args = sys.argv[sys.argv.index('--')+1:]
dest = Path(args[0]).resolve()
for folder in ['Blender', 'GLB', 'Renders']:
    (dest / folder).mkdir(parents=True, exist_ok=True)

def srgb(hexcode):
    return tuple(((int(hexcode[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4))+(1,)

def mat(name, code, rough=.47, metal=0., glow=0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = srgb(code)
    shader = next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    for k,v in [('Base Color',m.diffuse_color),('Roughness',rough),('Metallic',metal)]:
        shader.inputs[k].default_value=v
    if glow:
        shader.inputs['Emission Color'].default_value=m.diffuse_color
        shader.inputs['Emission Strength'].default_value=glow
    return m

def setup():
    global ink,steel,chrome,brass,white,black,red,glass,teal,orange,sand,wood,oak,linen,led,slate,rubber,parts,scene
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene
    scene.unit_settings.system='METRIC'
    parts={}
    ink=mat('Powder coat | midnight','26323e',.33,.45)
    steel=mat('Galvanised steel','89979e',.33,.76)
    chrome=mat('Polished aluminium','dbe3e8',.21,.86)
    brass=mat('Satin brass','dca758',.29,.71)
    white=mat('Pearl enamel','f1eee5',.28,.2)
    black=mat('Recess','101820',.44)
    red=mat('Vermilion enamel','dc3927',.29,.24)
    glass=mat('Reflective marine glass','155169',.115,.58)
    teal=mat('Lagoon','118b91',.31,.24)
    orange=mat('Safety orange','fb601c',.29,.22)
    sand=mat('Limestone','dbcbb4',.72)
    wood=mat('Oiled teak','a66437',.49)
    oak=mat('Honey teak','c78449',.51)
    linen=mat('Canvas','f5edd6',.85)
    led=mat('Opal diffuser','d5f4ff',.22,.1,1.35)
    slate=mat('Slate','485664',.59)
    rubber=mat('Rubber','1b2027',.76)

def group(name):
    global current
    current=name

def mesh(v,f,m,smooth=False,bevel=0):
    vs,fs=parts.setdefault((current,m,smooth,bevel),([],[]))
    n=len(vs)
    vs.extend((x,-y,z) for x,y,z in v)
    fs.extend(tuple(n+i for i in reversed(face)) for face in f)

def flush():
    for (label,m,smooth,bevel),(vs,fs) in parts.items():
        data=bpy.data.meshes.new(label)
        data.from_pydata(vs, [], fs)
        data.materials.append(m)
        bm=bmesh.new()
        bm.from_mesh(data)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        if far and module=='interiors' and asset_name in ('Warehouse-crate','Parcels','Tool-cabinet'):
            bevel=0
        if bevel:
            bmesh.ops.bevel(bm,geom=list(bm.edges),offset=bevel,segments=1 if module in ("quay","interiors") else 3,affect='EDGES',clamp_overlap=True)
        if smooth:
            for f in bm.faces: f.smooth=True
            for e in bm.edges:
                if e.is_manifold: e.smooth=e.calc_face_angle()<.78
        bm.to_mesh(data)
        bm.free()
        data.update()
        o=bpy.data.objects.new(label+' • '+m.name,data)
        scene.collection.objects.link(o)
    parts.clear()

def rot(axis,a):
    return Matrix.Rotation(a,3,axis)

def box(c,size,m,b=0,r=None):
    x,y,z=[a*.5 for a in size]
    pts=[(i*x,j*y,k*z) for k in [-1,1] for j in [-1,1] for i in [-1,1]]
    mesh([V(c)+(r@V(p) if r else V(p)) for p in pts],
         [(0,2,3,1),(4,5,7,6),(0,1,5,4),(2,6,7,3),(0,4,6,2),(1,3,7,5)],m,False,b)

def link(rings,m,caps=True,smooth=True,loop=False):
    n=len(rings[0])
    f=[]
    for i in range(len(rings) if loop else len(rings)-1):
        a=i*n
        b=((i+1)%len(rings))*n
        for j in range(n):
            k=(j+1)%n
            f.append((a+j,a+k,b+k,b+j))
    if caps and not loop:
        f.extend([tuple(reversed(range(n))),tuple(range(b,b+n))])
    mesh([v for row in rings for v in row],f,m,smooth)

def pipe(points,r,m,n=12):
    pts=list(map(V,points))
    rings=[]
    u=None
    for i,p in enumerate(pts):
        d=(pts[min(i+1,len(pts)-1)]-pts[max(0,i-1)]).normalized()
        if u is None: u=d.orthogonal().normalized()
        v=d.cross(u).normalized()
        u=v.cross(d)
        radius=r[i] if isinstance(r,(list,tuple)) else r
        rings.append([p+radius*(cos(t*tau/n)*u+sin(t*tau/n)*v) for t in range(n)])
    link(rings,m,smooth=n>7)

def cyl(a,b,r,m,n=16,end=None):
    pipe([a,b],r if end is None else [r,end],m,n)

def post(x,y,z1,z2,r,m,n=16,end=None):
    cyl((x,y,z1),(x,y,z2),r,m,n,end)

def tor(c,axis,R,r,m,n=32,k=8):
    d=V(axis).normalized()
    u=d.orthogonal().normalized()
    v=d.cross(u)
    rings=[]
    for j in range(n):
        a=tau*j/n
        e=cos(a)*u+sin(a)*v
        rings.append([V(c)+(R+r*cos(tau*i/k))*e+r*sin(tau*i/k)*d for i in range(k)])
    link(rings,m,loop=True)

def sphere(c,size,m,n=20,k=12,r=None):
    rings=[]
    for i in range(k+1):
        a=pi*(.001+.998*i/k)
        row=[]
        for j in range(n):
            q=V((size[0]*sin(a)*cos(j*tau/n),size[1]*sin(a)*sin(j*tau/n),size[2]*cos(a)))
            row.append(V(c)+(r@q if r else q))
        rings.append(row)
    link(rings,m)

def loft(frames,m,power=1,n=40,x=0):
    """Station tuples give longitudinal position, height, half breadth and half depth."""
    def sp(v):
        return math.copysign(abs(v)**power,v)
    link([[(x+w*sp(cos(t*tau/n)),y,h+d*sp(sin(t*tau/n))) for t in range(n)]
          for y,h,w,d in frames],m)

def text(s,c,height,m,side=0):
    font=bpy.data.curves.new(s,'FONT')
    font.body=s
    font.align_x='CENTER'
    font.align_y='CENTER'
    font.size=height
    font.extrude=height*.012
    font.bevel_depth=height*.004
    font.resolution_u=5
    font.materials.append(m)
    obj=bpy.data.objects.new(current+' • '+s,font)
    scene.collection.objects.link(obj)
    obj.location=(c[0],-c[1],c[2])
    obj.rotation_euler=(pi/2,0,side)

def studio(name,view):
    scene.render.engine='CYCLES'
    scene.cycles.samples=3 if far else 6
    scene.cycles.max_bounces=4
    scene.cycles.use_denoising=True
    scene.render.resolution_percentage=53 if far else 100
    scene.render.resolution_x=1100
    scene.render.resolution_y=850
    scene.world=bpy.data.worlds.new('Soft daylight')
    scene.world.use_nodes=True
    bg=next(n for n in scene.world.node_tree.nodes if n.type=='BACKGROUND')
    bg.inputs[0].default_value=(.67,.77,.93,1)
    bg.inputs[1].default_value=.58
    bpy.context.view_layer.update()
    bb=[o.matrix_world@V(p) for o in scene.objects if o.type!="EMPTY" for p in o.bound_box]
    lo=V(map(min,zip(*bb)))
    hi=V(map(max,zip(*bb)))
    mid=(lo+hi)/2
    scale=(hi-lo).length
    cam=bpy.data.objects.new('Portrait',bpy.data.cameras.new('Portrait'))
    scene.collection.objects.link(cam)
    scene.camera=cam
    vec=V(view).normalized()
    cam.location=mid+vec*scale*2.1
    q=(-vec).to_track_quat('-Z','Y')
    cam.rotation_euler=q.to_euler()
    proj=[q.inverted()@(p-cam.location) for p in bb]
    w=max(max(abs(p.x/p.z),abs(p.y/p.z)*1100/850) for p in proj)
    cam.data.clip_end=scale*450
    cam.data.lens=16/w
    for pos,energy,width,color in [((.55,-.75,1.17),34,.88,(1,.88,.73)),((-.8,.35,.9),43,.60,(.76,.88,1)),((.25,.8,.55),18,.46,(1,.94,.84))]:
        d=bpy.data.lights.new('Softbox','AREA')
        d.energy=energy*scale**2
        d.shape='DISK'
        d.size=width*scale
        d.color=color
        ob=bpy.data.objects.new('Softbox',d)
        ob.location=mid+V(pos)*scale
        ob.rotation_euler=(mid-ob.location).to_track_quat('-Z','Y').to_euler()
        scene.collection.objects.link(ob)
    bpy.ops.mesh.primitive_plane_add(size=scale*500,location=(0,0,lo.z-.002))
    bpy.context.object.data.materials.append(mat('Backdrop','97abb7',.81))
    if module=='cosmos':
        bpy.context.object.hide_render=True
        bg.inputs[0].default_value=(.004,.012,.048,1)
        for obj in scene.objects:
            if obj.type=='LIGHT': obj.data.energy*=.48
    scene.render.filepath=str(dest/'Renders'/(name+'.png'))
    bpy.ops.render.render(write_still=True)

def build(name,fn,view=(.85,-1,.47)):
    if len(args)>1 and name not in args[1:]: return
    setup()
    global asset_name
    asset_name=name
    random.seed(74)
    group(name)
    fn()
    flush()
    bpy.context.view_layer.update()
    if far and name not in street_names and name not in ('Warehouse-crate','Parcels','Tool-cabinet'):
        simplify(name)
    if module in ('quay','interiors'):
        atlas([o for o in scene.objects if o.type=="MESH"],name)
        for obj in scene.objects:
            if obj.name.startswith(('Optic','Moving')):
                pivot=sum((V(p) for p in obj.bound_box),V())/8
                obj.data.transform(Matrix.Translation(-pivot))
                obj.location=pivot
    elif module in {'edge','cosmos'} or name in street_names or name in repeat_names or name in {'Bank-front','Mini-sub','Jet-ski'}:
        pack_prop(name)
        labels=[o for o in scene.objects if o.type=='FONT']
        for o in labels: o.data.materials[0]=labels[0].data.materials[0]
    if name=='Traffic-light':
        for o in scene.objects:
            if o.name.endswith(' lens'):
                centre=sum((V(v) for v in o.bound_box),V())/8
                o.data.transform(Matrix.Translation(-centre))
                o.location=centre
        bpy.context.view_layer.update()
    if name=='Street-lamp':
        head=bpy.data.objects.new('Lamp head',None)
        scene.collection.objects.link(head)
        head.location=(0,-1.39,7.092)
        head.empty_display_size=.15
        bpy.context.view_layer.update()
        for o in list(scene.objects):
            if o.name.startswith(('Lamp lens','Luminaire')):
                o.parent=head
                o.matrix_parent_inverse=head.matrix_world.inverted()
    for area in bpy.context.screen.areas:
        if area.type=='VIEW_3D':
            area.spaces.active.shading.color_type='MATERIAL'
            area.spaces.active.region_3d.view_distance=max(max(o.dimensions) for o in scene.objects)*1.8
    if far: name+='-far'
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(dest/'Blender'/(name+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(dest/'GLB'/(name+'.glb')),export_format='GLB',export_yup=True,export_apply=True)
    print('EXPORT',name,flush=True)
    studio(name,view)
    print('RENDER',name,flush=True)

module = args.pop(1)
far=module.endswith('-far')
module=module.removesuffix('-far')
finish=Path(__file__).with_name('finish.py')
exec(compile(finish.read_text(encoding='utf8'),str(finish),'exec'))
source = Path(__file__).with_name(module+'.py')
exec(compile(source.read_text(encoding='utf8'),str(source),'exec'))
