"""Assemble the standalone models in Blender. Nothing references a game project."""
def place(name,offset,angle=0,objects=None):
    if objects is None:
        with bpy.data.libraries.load(str(dest/'Blender'/(name+'.blend')),link=False) as (src,out):
            out.objects=src.objects
        members=out.objects
    else:
        members=[o.copy() for o in objects]
    for obj in members:
        scene.collection.objects.link(obj)
        obj.rotation_euler.z+=angle
        if objects is not None: obj.rotation_euler.z=angle
        obj.location=offset if objects is not None else V(offset)+rot('Z',angle)@obj.location
    return members

def save_layout(name,scale):
    for area in bpy.context.screen.areas:
        if area.type=='VIEW_3D':
            s=area.spaces.active
            s.clip_end=50000
            s.region_3d.view_distance=scale
            s.shading.color_type='TEXTURE'
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(dest/(name+'.blend')),compress=True)

setup()
place('Last-Chance',(0,0,0))
place('Fishing-skeleton',(.96,-2.565,.732))
save_layout('Fishing-pier',10)
studio('Fishing-pier',(.423,-1,.242))
setup()
place('Atlas-turtle',(0,-62,-616))
place('Island-support',(0,0,0))
sector=place('Waterfall-sector',(0,-1200,0))
for i in range(1,36):
    a=i*tau/36
    place('Waterfall-sector',(1200*sin(a),-1200*cos(a),0),a,sector)
for obj in place('Starfield',(0,1200,-370)):
    obj.scale=(15,6,13)
save_layout('World-edge',4600)
