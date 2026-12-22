def parasol():
    group('Teak pole | sliding runner')
    post(0,0,0,2.37,.032,wood,24)
    for z in [.08,1.23,1.68,2.295]:
        post(0,0,z,z+.086,.041,brass)
    sphere((0,0,2.415),(.061,.061,.091),wood)
    coral=mat('Coral canvas','e6543c',.8)
    N=12
    def panel(i,u,v):
        a=tau*(i+u)/N
        r=.021+v*1.464*(1-.026*sin(pi*u))
        z=2.351-.324*v-.274*v*v+.035*sin(u*pi)*sin(v*pi)-.064*sin(u*pi)*v*v
        return V((r*cos(a),r*sin(a),z))
    for i in range(N):
        group('Folding ribs')
        pts=[panel(i,0,j/8) for j in range(9)]
        pipe([p-V((0,0,.018)) for p in pts],.012,oak,8)
        cyl((0,0,1.751),pts[4]-V((0,0,.024)),.012,wood,8)
        sphere(pts[-1],(.022,.022,.022),brass,10,6)
        group('Gores | double-stitched valance')
        m=coral if i%2 else linen
        rows=[[panel(i,k/10,j/8) for k in range(11)] for j in range(9)]
        rows.append([p-V((0,0,.098+.058*sin(pi*k/10))) for k,p in enumerate(rows[-1])])
        mesh(sum(rows,[]),[(j,j+1,j+12,j+11) for j in range(99) if j%11!=10],m,True)
        pipe(rows[-1],.007,linen,6)
        pipe(pts,.006,linen,6)
        # Raised vent
        mesh([V((0,0,2.405))]+[panel(i,k/10,.263)+V((0,0,.059)) for k in range(11)],
             [(0,k+1,k+2) for k in range(10)],m,True)
        pipe([panel(i,k/10,.263)+V((0,0,.059)) for k in range(11)],.006,linen,6)

def lounger():
    group('Frame | oiled hardwood')
    angle=-.68
    tilt=rot('X',angle)
    def back(x,y,z):
        return V((0,-.314,.339))+tilt@V((x,y,z))
    for x in [-.354,.354]:
        box((x,0,.291),(.066,2.02,.088),wood,.014)
        for y in [-.724,.752]:
            box((x,y,.136),(.068,.073,.272),wood,.011)
            box((x,y,.014),(.074,.08,.028),rubber,.006)
        box(back(x,-.422,0),(.052,.851,.063),oak,.012,tilt)
        cyl((x,-.828,.344),back(x,-.612,0),.022,steel)
        for i in range(5):
            box((x,-.937+i*.066,.338),(.049,.019,.018),brass,.004)
        cyl((x-.041,-.32,.352),(x+.041,-.32,.352),.043,brass)
        cyl((x-.025,-.819,.119),(x+.025,-.819,.119),.118,rubber,24)
        cyl((x-.031,-.819,.119),(x+.031,-.819,.119),.081,oak,24)
        cyl((x-.04,-.819,.119),(x+.04,-.819,.119),.022,chrome)
    for j in range(15):
        box((0,-.265+.086*j,.316),(.671,.072,.037),oak,.006)
    for j in range(9):
        box(back(0,-.048-.092*j,0),(.667,.077,.033),oak,.006,tilt)
    group('Cushion | piping')
    box((0,.349,.392),(.669,1.295,.111),linen,.051)
    box(back(0,-.433,.081),(.672,.829,.108),linen,.048,tilt)
    for s in [-1,1]:
        cyl((s*.331,-.253,.397),(s*.331,.948,.397),.007,teal,8)
        cyl(back(s*.33,-.793,.09),back(s*.33,-.085,.09),.007,teal,8)
    for z in [-.754,-.669,-.586]:
        box(back(0,z,.137),(.64,.032,.009),teal,.004,tilt)
    box(back(0,-.669,.188),(.462,.186,.105),teal,.049,tilt)
    group('Striped towel')
    for i in range(15):
        y=.461+i*.025
        m=teal if i%4<2 else linen
        box((.046,y,.461),(.719,.0255,.026),m,.003)
        box((.401,y,.343),(.024,.0255,.229),m,.004)
        for j in [-.006,.006]:
            cyl((.401,y+j,.236),(.405,y+j,.191+.018*sin(i)),.003,m,6)

def tower():
    aqua=mat('Lagoon siding','4db9bb',.53)
    coral=mat('Coral rescue enamel','e75238',.36)
    group('Braced stilts')
    for s in [-1,1]:
        for t in [-1,1]:
            box((1.19*s,1.16*t,1.168),(.182,.182,2.336),wood,.012)
            box((1.19*s,1.16*t,.118),(.201,.201,.236),steel,.01)
        for t in [-1,1]:
            cyl((s*1.19,t*1.16,.398),(s*1.19,-t*1.16,2.246),.065,oak,8)
            cyl((s*1.19,t*1.16,.398),(-s*1.19,t*1.16,2.246),.065,oak,8)
        box((1.15*s,0,2.269),(.171,3.394,.217),wood,.012)
    for j in range(24):
        box((0,-1.644+j*.143,2.415),(3.464,.138,.098),oak if j%3 else wood,.008)
    group('Cabin | clapboard')
    box((0,-.168,2.926),(2.375,2.16,.949),aqua,.023)
    box((0,-.168,3.885),(2.304,2.104,1.024),glass,.034)
    for z in [2.54,2.69,2.84,2.99,3.14,3.29]:
        box((0,-.168,z),(2.399,2.187,.036),teal,.008)
    for z in [2.50,3.39,4.392]:
        box((0,-.168,z),(2.485,2.269,.084),white,.012)
    for s in [-1,1]:
        for t in [-1,1]:
            box((s*1.155,t*1.04-.168,3.452),(.094,.094,1.992),white,.009)
        for j in [-1,0,1]:
            box((s*1.154,j*.52-.168,3.887),(.064,.048,.992),white,.006)
            box((j*.583,s*1.051-.168,3.887),(.048,.064,.992),white,.006)
    group('Roof | standing seam')
    roof=rot('X',.106)
    box((0,-.167,4.572),(3.352,3.008,.165),coral,.025,roof)
    for j in range(-6,7):
        box((j*.262,-.176,4.669),(.029,2.998,.042),coral,.007,roof)
    box((0,1.298,4.597),(3.338,.101,.146),white,.01)
    post(-.984,-.988,4.44,5.612,.021,steel)
    sphere((-.984,-.988,5.615),(.038,.038,.038),white)
    group('Rescue equipment')
    box((0,.946,2.99),(2.147,.059,.576),coral,.021)
    text('L I F E G U A R D',(0,.984,3.032),.204,white)
    text('S O U T H   B E A C H     /     0 3',(0,.986,2.837),.072,linen)
    for s in [-1,1]:
        for j in range(5):
            box((s*1.644,-1.612+j*.799,2.903),(.075,.075,.929),white,.007)
        for z in [2.738,3.04,3.366]:
            box((s*1.644,0,z),(.077,3.313,.069),white,.008)
            box((s*1.012,1.607,z),(1.292,.073,.069),white,.008)
            box((0,-1.607,z),(3.277,.073,.069),white,.008)
        box((s*.399,1.607,2.893),(.074,.071,.97),white,.007)
        tor((1.699*s,0,2.994),(1,0,0),.282,.061,orange,36,10)
        for j in range(4):
            a=pi*j/2+.782
            cyl((1.699*s,.282*cos(a-.138),2.994+.282*sin(a-.138)),
                (1.699*s,.282*cos(a+.138),2.994+.282*sin(a+.138)),.063,linen,16)
    group('Access stairs')
    for j in range(11):
        box((0,3.59-j*.174,.171+j*.208),(.801,.208,.089),oak,.007)
    for x in [-.403,.403]:
        cyl((x,3.647,.039),(x,1.66,2.407),.069,wood,8)
        pipe([(x,3.586,.122),(x,3.586,1.064),(x,1.602,3.366)],.03,white)
        post(x,2.539,1.304,2.256,.031,white)

build('Beach-umbrella',parasol,(.79,-1,.32))
build('Lounger',lounger,(1.44,-.97,.899))
build('Lifeguard-tower',tower,(.82,-1.34,.373))
