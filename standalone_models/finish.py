"""Pack palette and detail normals into UV tiles. The second material is reserved for lenses."""
import numpy as np

street_names={'Fire-hydrant','Litter-bin','Teak-bench','Street-lamp','Traffic-light'}
repeat_names=street_names|{'Tall-palm','Curved-palm','Alpine-pine','Broadleaf-oak','Beach-umbrella','Lounger',
                          'Lifeguard-tower','Car-wash','Gas-station','Pit-stop','Speed-shop-front','Market-front'}

def bake_height(kind,n):
    y,x=np.mgrid[-1:1:complex(n),-1:1:complex(n)]
    h=np.zeros_like(x)
    def stud(px,py,r):
        d=np.hypot(x-px,y-py)/r
        h[:]+=(np.clip(1.12-d,0,.34)*.51+np.clip(1.54-d,0,.21)*.15)*r
        h[:]-=.12*r*((d<.69)&(abs(y-py)<r*.12))
    if kind=='Anchor':
        for a in (-.73,.73):
            for b in (-.73,.73): stud(a,b,.107)
    if kind=='Hardware':
        for j in range(8): stud(.85*cos(j*pi/4),.85*sin(j*pi/4),.073)
        h+=.016*np.exp(-((np.hypot(x,y)-.7)/.023)**2)
    if kind=='Slat':
        for a in [-.79,.79]: stud(a,0,.093)
        h+=.0018*np.sin(y*97+np.sin(x*7))+.002*np.sin(y*54+x*3)
    if kind=='Stave':
        for b in [-.81,.81]: stud(0,b,.088)
        h+=.002*np.sin(x*49+y*4)+.002*np.sin(x*32+y)
    if kind=='Panel':
        for b in [-.76,.76]: stud(0,b,.106)
        h+=.027*np.exp(-((np.maximum(abs(x),abs(y))-.898)/.038)**2)
    if kind=='Ribs':
        h+=.025*np.exp(-((abs(y)-.65)/.12)**2)
    if kind=='LED':
        h+=.015*(np.cos(9*pi*x)+np.cos(9*pi*y))
    dy,dx=np.gradient(h,2/n)
    out=np.stack([-dx,-dy,np.ones_like(h)],axis=-1)
    return .5+.5*out/np.linalg.norm(out,axis=-1,keepdims=True)

def texture(name,values,linear=True):
    n=values.shape[0]
    im=bpy.data.images.new(name,width=n,height=n,alpha=False)
    im.colorspace_settings.name='Non-Color' if linear else 'sRGB'
    im.pixels.foreach_set(values.astype('f').ravel())
    im.update()
    im.pack()
    return im

def atlas(objects,name,lenses=False):
    if not objects: return
    normal_detail=name in street_names or module in ("quay","interiors")
    keys={}
    faces=[]
    for o in objects:
        m=o.data.materials[0]
        shader=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
        rough=shader.inputs['Roughness'].default_value
        metal=shader.inputs['Metallic'].default_value
        glow=shader.inputs['Emission Strength'].default_value
        rgb=tuple(m.diffuse_color[:3])
        layer=o.data.uv_layers.new(name='Detail')
        part=o.name.split(' |')[0]
        for f in o.data.polygons:
            kind=''
            if normal_detail:
                if part=='Optic': kind='LED'
                if part=='Grain': kind='Slat'
                normal=tuple(abs(x) for x in f.normal)
                if part=='Anchor' and normal[2]>.999: kind='Anchor'
                if part=='Hardware' and normal[2]>.999: kind='Hardware'
                if part=='Slat' and (normal[2]>.95 or normal[1]>.95) and f.area>.075: kind='Slat'
                if part=='Stave' and f.area>.02: kind='Stave'
                if part=='Panel' and normal[1]>.999: kind='Panel'
                if part=='Ribs' and normal[2]<.21: kind='Ribs'
                if lenses: kind='LED'
            key=(rgb,rough,metal,glow,kind)
            tile=keys.setdefault(key,len(keys))
            faces.append((o,layer,f,tile,kind))
    dim=2**math.ceil(math.log2(max(2,sqrt(len(keys)))))
    size=128 if normal_detail else 8
    w=dim*size
    color=np.ones((w,w,4))
    norm=np.ones_like(color)
    orm=np.ones_like(color)
    emission=np.ones_like(color)
    for (rgb,rough,metal,glow,kind),i in keys.items():
        x=i%dim*size
        y=i//dim*size
        region=np.s_[y:y+size,x:x+size,:3]
        color[region]=[max(0,1.055*max(0,k)**(1/2.4)-.055) for k in rgb]
        orm[region]=(1,rough,metal)
        emission[region]=color[region]*min(1,glow/1.5)**.4545
        if normal_detail: norm[region]=bake_height(kind,size)
    for o,layer,f,i,kind in faces:
        coords=[o.data.vertices[j].co for j in f.vertices]
        axes=sorted(range(3),key=lambda j:abs(f.normal[j]))[:2]
        if kind=='Slat': axes.sort(key=lambda j:j!=0)
        if kind in ('Panel','Stave','Ribs'): axes.sort(key=lambda j:j==2)
        bounds=[min(p[j] for p in coords) for j in axes]
        spans=[max(1e-6,max(p[j] for p in coords)-a) for j,a in zip(axes,bounds)]
        for loop,p in zip(f.loop_indices,coords):
            uv=[.07+.86*(p[j]-a)/d for j,a,d in zip(axes,bounds,spans)]
            layer.data[loop].uv=((i%dim+uv[0])/dim,(i//dim+uv[1])/dim)
    label=name+(' • optics' if lenses else ' • body')
    m=mat(label,'ffffff')
    nodes=m.node_tree.nodes
    wire=m.node_tree.links.new
    bs=next(n for n in nodes if n.type=='BSDF_PRINCIPLED')
    def tex(suffix,arr,pos,linear):
        t=nodes.new('ShaderNodeTexImage')
        t.image=texture(label+suffix,arr,linear)
        t.location=pos
        return t.outputs[0]
    wire(tex(' albedo',color,(-830,550),False),bs.inputs['Base Color'])
    split=nodes.new('ShaderNodeSeparateColor')
    split.location=(-430,166)
    wire(tex(' ORM',orm,(-830,183),True),split.inputs[0])
    wire(split.outputs[1],bs.inputs['Roughness'])
    wire(split.outputs[2],bs.inputs['Metallic'])
    if normal_detail:
        normal=nodes.new('ShaderNodeNormalMap')
        normal.location=(-430,-233)
        wire(tex(' detail normal',norm,(-830,-233),True),normal.inputs['Color'])
        wire(normal.outputs[0],bs.inputs['Normal'])
    if any(k[3]>0 for k in keys):
        wire(tex(' glow',emission,(-830,-638),False),bs.inputs['Emission Color'])
        bs.inputs['Emission Strength'].default_value=1.5
    for o in objects:
        o.data.materials[0]=m

def pack_prop(name):
    objects=[o for o in scene.objects if o.type=='MESH']
    lights=[o for o in objects if o.name.startswith(('Light |','Lamp lens')) and
            (' lens' in o.name or 'Opal' in o.name)]
    atlas([o for o in objects if o not in lights],name)
    atlas(lights,name,True)
    for o in lights:
        o.name='Lamp lens' if name=='Street-lamp' else o.name.split(' •')[0].replace('Light | ','')+' lens'

def simplify(asset):
    """Reduce each component separately so small pieces stay attached to their assembly."""
    for o in list(scene.objects):
        if o.type=='FONT':
            o.data.extrude=0
            o.data.bevel_depth=0
            o.data.resolution_u=3
            continue
        if o.type!='MESH': continue
        mod=o.modifiers.new('Distance mesh','DECIMATE')
        mod.ratio={'Gas-station':.62,'Market-front':.37,'Speed-shop-front':.452,'Pit-stop':.445,
                   'Bank-front':.337,'Car-wash':.348,'Lifeguard-tower':.436}.get(asset,.263)
        mod.use_collapse_triangulate=True
        bpy.context.view_layer.objects.active=o
        bpy.ops.object.modifier_apply(modifier=mod.name)
        if not len(o.data.polygons): bpy.data.objects.remove(o,do_unlink=True)
