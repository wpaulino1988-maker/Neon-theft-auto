"""The celestial sea turtle. Authoring unit 100 m. Two packed materials and no external textures."""
from mathutils import noise
from math import atan2
setup()
random.seed(3201)
rng=np.random.default_rng(113)
rand=random.uniform
up=V((0,0,1))
jade=mat('Chelonia','277473')
scales=mat('Flippers','224b57')
under=mat('Undershell','6e9d97')
shell=mat('Night sky','103761')
pearl=mat('Nacre','b1b896',.36,.25)
bronze=mat('Bronze','ab692f',.36,.63)
gilt=mat('Rose gold','ffc378',.3,.64)
onyx=mat('Obsidian','030b1c',.122,.26)
abyss=mat('Crevice','08152a',.51)
ice=mat('Starlight','bdfbff',.23,.21,1.5)
aqua=mat('Aurora','20d3f4',.24,.15,1.1)
sun=mat('Supernova','ffb747',.3,.27,1.45)
sea=mat('Deep lapis','102556',.39,.36)
iris=mat('Amber','d47421',.18,.33)
eye=mat('Pupil','030613',.077,.2)
special=[jade,scales,under,shell]

def spline(keys,steps):
    out=[]
    for i in range(len(keys)-1):
        a,b,c,d=[V(keys[max(0,min(j,len(keys)-1))]) for j in (i-1,i,i+1,i+2)]
        for j in range(steps):
            t=j/steps
            out.append(b+.5*t*((c-a)+t*((2*a-5*b+4*c-d)+t*(3*b-3*c+d-a))))
    return out+[V(keys[-1])]

def stroke(points,width,m,steps=4,sides=9):
    pts=spline(points,steps)
    widths=[width*(.12+.88*sin(pi*i/(len(pts)-1))**.57) for i in range(len(pts))]
    pipe(pts,widths,m,sides)

def fbm(n,start=4):
    result=np.zeros((n,n),'f')
    for k in range(7):
        g=start*2**k
        grid=rng.normal(size=(g+1,g+1)).astype('f')
        a=np.arange(n)*g/n
        i=a.astype(int)
        t=(a-i)**2*(3-2*(a-i))
        row=grid[:,i]*(1-t)+grid[:,i+1]*t
        result+=((1-t[:,None])*row[i]+t[:,None]*row[i+1])*(.574**k)
    return result

def field(n,density,hue,edge,light):
    v,u=np.mgrid[0:n,0:n].astype('f')/n
    f=fbm(n,9)
    g=fbm(n,18)
    x=(u+.004*f)*density
    y=(v+.005*g)*density
    ix=np.floor(x).astype(int)
    iy=np.floor(y).astype(int)
    seed=rng.uniform(.1,.9,(density+8,density+8,3)).astype('f')
    near=np.ones_like(u)*8
    second=near.copy()
    value=near.copy()
    for a in range(-1,2):
        for b in range(-1,2):
            px,py,var=seed[ix+3+a,iy+3+b].transpose(2,0,1)
            d=np.hypot(x-ix-a-px,y-iy-b-py)
            value=np.where(d<near,var,value)
            second=np.minimum(second,np.maximum(d,near))
            near=np.minimum(near,d)
    gap=second-near
    scale=np.clip(gap*8,0,1)
    tone=(.51+value*.73+f*.082+g*.063)*(.66+.34*scale)
    c=tone[:,:,None]*np.array(hue)
    c+=(1-np.clip(gap*14,0,1))[:,:,None]*np.array(edge)
    c+=np.clip((g+f*.63-1.54)*.61,0,1)[:,:,None]*np.array(light)
    h=scale*.87+g*.057-near*.38
    return c/255.,h,np.zeros_like(c)

def nebula(n):
    v,u=np.mgrid[0:n,0:n].astype('f')/n
    a,b,c=fbm(n,4),fbm(n,8),fbm(n,21)
    distance=np.abs(v-.226-.461*u-.066*a-.021*c)
    veil=np.exp(-distance*5.4)*np.clip(.43+b*.26+c*.17,0,1)
    edge=np.exp(-distance*23)*np.clip(.61+a*.28+c*.25,0,1)
    gold=np.exp(-np.abs(distance-.089)*123)*np.clip(.19+b*.41,0,1)
    albedo=np.stack([.037+.046*b+.24*veil,.086+.052*a+.334*veil,.22+.084*c+.32*veil],axis=-1)
    albedo+=edge[:,:,None]*np.array([.03,.224,.219])
    albedo+=gold[:,:,None]*np.array([.8,.59,.21])
    albedo+=np.clip(-a*.35,0,.6)[:,:,None]*np.array([.188,.02,.226])
    dust=np.clip((rng.random((n,n))-.995)*226,0,1)
    emit=(veil*.32+edge*.42)[:,:,None]*np.array([.136,.706,1])+dust[:,:,None]*np.array([.58,.84,1])
    emit+=gold[:,:,None]*np.array([.76,.41,.228])
    return albedo+dust[:,:,None],c*.068+gold*.22,emit

def skin_atlas(objects):
    n=1024
    color=np.ones((n*2,n*2,4),'f')
    normals=color.copy()
    glow=color.copy()
    for i in range(4):
        if i==3:
            c,h,e=nebula(n)
        else:
            c,h,e=field(n,*[(25,[22,87,91],[124,132,92],[221,151,74]),
                             (42,[17,71,87],[58,94,82],[77,176,151]),
                             (37,[126,132,101],[35,47,32],[85,92,57])][i])
        y,x=i//2*n,i%2*n
        region=np.s_[y:y+n,x:x+n,:3]
        color[region]=np.clip(c,0,1)
        glow[region]=np.clip(e,0,1)
        dy,dx=np.gradient(h)
        vec=np.stack([-dx*2.11,-dy*2.11,np.ones_like(h)],axis=-1)
        normals[region]=.5+.5*vec/np.linalg.norm(vec,axis=-1,keepdims=True)
    m=mat('Celestial shell and skin','ffffff',.378,.228)
    nodes=m.node_tree.nodes
    wire=m.node_tree.links.new
    bs=next(t for t in nodes if t.type=='BSDF_PRINCIPLED')
    for j,(name,data,socket) in enumerate([('Ocean scales',color,'Base Color'),('Scale relief',normals,'Normal'),('Nebula',glow,'Emission Color')]):
        tex=nodes.new('ShaderNodeTexImage')
        tex.image=texture(name,data,j==1)
        tex.location=(-843,460-j*416)
        if j==1:
            bump=nodes.new('ShaderNodeNormalMap')
            bump.location=(-395,0)
            wire(tex.outputs[0],bump.inputs['Color'])
            wire(bump.outputs[0],bs.inputs[socket])
        else: wire(tex.outputs[0],bs.inputs[socket])
    bs.inputs['Emission Strength'].default_value=1.78
    for o in objects:
        i=special.index(o.data.materials[0])
        layer=o.data.uv_layers.new(name='Ocean')
        coords=[]
        for vertex in o.data.vertices:
            x,y,z=vertex.co
            if i==0:
                u=.5+atan2(x,z+.04)/tau
                v=.5+(-y-7.4)/8.5
            elif i==1:
                u=.5+x/27
                v=.5-y/20
            else:
                u=.5+x/14
                v=.5-y/17
            coords.append(((i%2+.013+.974*min(1,max(0,u)))/2,(i//2+.013+.974*min(1,max(0,v)))/2))
        for loop in o.data.loops: layer.data[loop.index].uv=coords[loop.vertex_index]
        o.data.materials[0]=m

def head():
    group('Head | cranium and bill')
    stations=[(4.01,-.804,1.882,1.192),(5.483,-.739,1.508,1.092),(6.452,-.431,1.213,1.031),
              (7.405,.021,1.298,1.179),(7.98,.268,1.489,1.333),(8.663,.363,1.634,1.417),
              (9.365,.363,1.574,1.337),(10.05,.239,1.333,1.11),(10.696,.133,.951,.863),
              (11.066,-.033,.596,.566),(11.234,-.23,.298,.347),(11.28,-.382,.058,.16)]
    rings=[]
    for y,z,w,h in spline(stations,8):
        ring=[]
        for i in range(88):
            a=i*tau/88
            neck=max(0,min(1,(7.59-y)*1.1))
            f=.019*neck*sin(y*20+sin(a)*1.5)+.0051*sin(a*17+y*6)
            x=cos(a)*w*(1+f)
            top=z+sin(a)*h*(1+f)
            eye_dist=((y-9.599)/.625)**2+((top-.595)/.491)**2
            x*=1-.131*math.exp(-eye_dist*1.7)
            ring.append((x,y,top))
        rings.append(ring)
    link(rings,jade)
    group('Beak | lower jaw and gular folds')
    loft(spline([(5.087,-1.019,1.391,.857),(6.674,-.983,1.186,.697),(8.158,-.636,1.382,.584),
                 (9.218,-.605,1.491,.527),(10.27,-.552,1.069,.432),(10.83,-.5,.76,.316),
                 (11.19,-.477,.211,.131)],6),under,.807,52)
    for s in [-1,1]:
        lip=[(s*1.418,8.757,-.33),(s*1.489,9.164,-.279),(s*1.457,9.593,-.226),
             (s*1.303,10.081,-.185),(s*.932,10.682,-.223),(s*.551,11.074,-.294),(s*.032,11.296,-.528)]
        stroke(lip,.053,abyss)
        stroke([V(p)+up*.078 for p in lip[2:]],.057,pearl)
        stroke([V(p)-up*.074 for p in lip],.033,bronze)
        for j in range(7):
            y=5.716+j*.221
            stroke([(s*1.106,y-.096,-1.19+j*.051),(s*1.342,y,-.701+j*.064),(s*1.237,y+.068,-.113+j*.062)],.044,deepgreen)
        # Low, angled nostrils in the tapered upper beak.
        p=V((s*.401,10.993,.498))
        sphere(p,(.118,.079,.052),abyss,16,9,rot('X',-.681))
        group('Eye | amber iris and corneal catchlight')
        c=V((s*1.391,9.573,.599))
        r=rot('Z',s*.413)
        def eye_point(dx,dy,dz):
            return c+r@V((s*dx,dy,dz))
        sphere(c,(.243,.484,.382),abyss,40,20,r)
        sphere(eye_point(.142,0,0),(.193,.364,.309),eye,40,20,r)
        sphere(eye_point(.254,0,0),(.096,.268,.261),iris,40,20,r)
        for j in range(44):
            a=j*tau/44
            cyl(eye_point(.335,.161*cos(a),.157*sin(a)),eye_point(.306,.245*cos(a),.226*sin(a)),.008,gilt if j%3 else bronze,6)
        sphere(eye_point(.299,0,0),(.087,.153,.179),eye,32,16,r)
        sphere(eye_point(.373,.064,.089),(.027,.046,.046),ice,12,8,r)
        for t in [-1,1]:
            pts=[eye_point(.113+.036*sin(a*pi/16),.467*cos(a*pi/16),t*.353*sin(a*pi/16)) for a in range(17)]
            stroke(pts,.087 if t>0 else .059,deepgreen,2)
            stroke([p+V((s*.038,0,.055*t)) for p in pts],.026,gilt,2)
        stroke([eye_point(.012,-.841,.201),eye_point(.124,-.405,.422),eye_point(.097,0,.486),
                eye_point(.056,.427,.319),eye_point(.021,.629,.018)],.102,jade)
        group('Temporal shields')
        for j in range(5):
            for k in range(3):
                y=7.736+j*.276+.061*k
                z=.017+.272*k+.076*sin(j)
                x=1.464+.133*sin((y-7.815)*2.37)-.036*(z-.26)**2
                sphere((s*x,y,z),(.045,.126,.119),deepgreen if (j+k)%3 else bronze,8,5)
        stroke([(s*1.261,7.397,.619),(s*1.514,7.939,.871),(s*1.528,8.519,1.039),
                (s*1.408,9.089,1.18),(s*1.042,9.911,1.116)],.035,gilt)
    group('Forehead | compass')
    for s in [-1,1]:
        stroke([(0,8.158,1.69),(s*.516,8.887,1.721),(0,9.647,1.58)],.027,gilt)
    sphere((0,8.893,1.792),(.141,.174,.046),aqua,20,9)

def limbs():
    group('Plastron and margins')
    sphere((0,-.623,-.562),(5.93,6.883,1.957),under,68,30)
    sphere((0,-.701,-.317),(6.004,6.939,1.472),scales,78,32)
    for s in [-1,1]:
        group('Foreflipper | '+str(s))
        keys=[(3.12,3.362,-.631,1.226),(4.708,3.632,-.495,1.47),(6.344,3.895,-.221,1.819),
              (7.589,3.643,-.444,1.871),(8.814,3.007,-.967,1.618),(10.324,1.536,-1.576,1.213),
              (11.639,-.283,-1.992,.686),(12.381,-2.023,-2.065,.289),(12.563,-2.924,-1.938,.034)]
        def paddle(keys,hind):
            rows=spline(keys,8)
            rings=[]
            for i,(x,y,z,w) in enumerate(rows):
                t=i/(len(rows)-1)
                lift=(.751 if s<0 and not hind else -.301)*sin(pi*t)
                rings.append([(s*x,y+w*cos(a*pi/22),z+lift+w*(.295*sin(a*pi/22)+.105*cos(a*pi/22))+
                               .035*sin(i*.659)*sin(a*pi/22)) for a in range(44)])
            link(rings,scales)
            for j in [0,3,5,18,21]:
                pts=[row[j] for row in rings]
                stroke(pts,.037 if j==0 else .019,pearl if j==0 else gilt if j==3 else deepgreen,1,6)
            for j in range(6,len(rows)-4,3):
                q=rings[j]
                for k in [2,4,6]:
                    p=V(q[k])
                    if j%2==0 and k==6: continue
                    radius=.023+.052*sin(j*pi/len(rows))
                    sphere(p,(radius*.824,radius*1.397,radius*.52),aqua if k==4 and j%3==0 else bronze,9,5)
            for j in range(12,len(rows)-7,5):
                stroke([rings[j][15],rings[j+1][17],rings[j+2][19],rings[j+4][21]],.021,pearl,3,6)
        paddle(keys,False)
        group('Hind flipper | '+str(s))
        paddle([(1.861,-4.761,-1.282,1.362),(2.783,-6.101,-1.134,1.825),
                (3.893,-7.294,-.971,1.776),(4.918,-8.184,-1.216,1.112),
                (5.863,-8.814,-1.412,.112)],True)
    loft([(-9.29,-.612,.033,.033),(-8.334,-.821,.386,.372),(-6.426,-.654,1.154,.936)],scales)

def carapace():
    group('Carapace | ocean sky')
    def dome(x,y,h=0):
        return V((6.363*x,7.337*y-.62,.062+3.573*sqrt(max(.001,1-.982*(x*x+y*y)))+h))
    link([[dome(r*cos(j*tau/112),r*sin(j*tau/112)) for j in range(112)] for r in [cos(j*pi/100) for j in range(50)]],shell)
    for z,r,w,m in [(0,.989,.147,bronze),(.309,.999,.184,sea),(.528,.999,.057,gilt),(.144,.997,.032,aqua)]:
        link([[(cos(a*pi/64)*(6.363*r+w*cos(b*pi/5)),sin(a*pi/64)*(7.337*r+w*cos(b*pi/5))-.62,z+w*sin(b*pi/5)) for b in range(10)] for a in range(128)],m,loop=True)
    def arc(r,m,w):
        pipe([dome(r*cos(j*tau/128),r*sin(j*tau/128),.031) for j in range(129)],w,m,8)
    for r in (.891,.912,.968): arc(r,gilt,.025)
    arc(.938,aqua,.021)
    for j in range(36):
        a=tau*j/36
        pipe([dome(r*cos(a),r*sin(a),.024) for r in (.892,.923,.955,.981,.999)],.031,bronze,8)
        sphere(dome(.936*cos(a+.079),.936*sin(a+.079),.046),(.063,.063,.084),sun,10,6)
    group('Gilded scute seams')
    def trail(points,width,m,lift):
        path=spline(points,10)
        pipe([dome(x,y,lift) for x,y in path],width,m,7)
    for s in [-1,1]:
        line=[(0,-.879),(.241*s,-.674),(.193*s,-.536),(.321*s,-.349),(.228*s,-.164),(.337*s,.025),(.225*s,.222),(.307*s,.403),(.182*s,.574),(.22*s,.701),(0,.884)]
        for path in [line]+[[line[i],(s*.574,b*.94),(s*sqrt(.89**2-b*b),b)] for i,b in [(2,-.59),(4,-.197),(6,.236),(8,.588)]]:
            trail(path,.064,abyss,.012)
            trail(path,.019,gilt,.079)
    for i in [2,4,6,8]:
        x,y=line[i]
        trail([(-x,y),(0,y+.04),(x,y)],.046,bronze,.041)
    group('Star chart | celestial inlay')
    for points in [[(-.691,-.331),(-.492,-.231),(-.399,.022),(-.537,.268),(-.341,.495),(-.067,.59),(.049,.733)],
                   [(-.399,.022),(-.14,.084),(.148,.018),(.359,-.174),(.486,-.396),(.676,-.29),(.609,-.07),(.359,-.174)],
                   [(.148,.018),(.278,.329),(.462,.421),(.602,.279),(.791,.131)],
                   [(-.14,.084),(-.192,-.239),(.082,-.441),(-.043,-.679),(-.268,-.638)]]:
        trail(points,.017,aqua,.113)
        for j,(x,y) in enumerate(points):
            p=dome(x,y,.121)
            r=.093 if j%3 else .139
            sphere(p,(r,r,r),ice,12,7)
            for d in (V((1,0,-x)),V((0,1,-y))):
                pipe([p-d*r*2.8,p,p+d*r*2.8],[.002,r*.478,.002],sun,6)
    for i in range(371):
        a=rand(0,tau)
        r=sqrt(rand(.004,.774))
        p=dome(r*cos(a),r*sin(a),.072)
        k=rand(.009,.034)
        sphere(p,(k,k,k),ice if i%3 else sun,6,4)

deepgreen=mat('Patina','194345',.478,.231)
head()
limbs()
carapace()
flush()
meshes=list(scene.objects)
skin_atlas([o for o in meshes if o.data.materials[0] in special])
atlas([o for o in meshes if o.data.materials[0].name!='Celestial shell and skin'],'Celestial inlay')
for o in meshes:
    o.data.transform(Matrix.Scale(100,4))
    o.data.update()
bpy.context.view_layer.update()
name='Atlas-turtle'
if far:
    simplify(name)
    name+='-far'
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        space=area.spaces.active
        space.clip_end=50000
        space.region_3d.view_distance=3300
        space.shading.color_type='TEXTURE'
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(dest/'Blender'/(name+'.blend')),compress=True)
bpy.ops.export_scene.gltf(filepath=str(dest/'GLB'/(name+'.glb')),export_format='GLB',export_apply=True,export_yup=True)
module='cosmos'
studio(name,(.81,-1,.868))
