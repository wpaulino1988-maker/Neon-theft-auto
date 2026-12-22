"""Street props have separately authored silhouettes at two distances."""
def profile(stations,m,n,c=(0,0),axis=(0,0,1)):
    v=V(axis)
    u=v.orthogonal().normalized()
    w=v.cross(u)
    link([[V((*c,0))+z*v+r*(cos(i*tau/n)*u+sin(i*tau/n)*w) for i in range(n)] for z,r in stations],m,caps=False)

def mast(h):
    group('Anchor | base')
    box((0,0,.06),(.425,.425,.12),ink)
    group('Mast')
    stations=[(.12,.16),(.85,.143),(1.05,.101),(h,.064)] if far else [
        (.12,.184),(.176,.184),(.209,.15),(.86,.135),(.893,.152),(.94,.152),(1.06,.103),(h,.065)]
    profile(stations,ink,6 if far else 12)
    if not far:
        group('Panel | access')
        box((0,.138,.56),(.154,.025,.361),steel)
        for z in [1.31,1.42]:
            post(0,0,z,z+.038,.102,white,8)

def lamp():
    mast(6.43)
    group('Swept neck')
    n=4 if far else 11
    pts=[(0,.663*(1-cos(i*pi/(2*n))),6.429+.663*sin(i*pi/(2*n))) for i in range(n+1)]
    pipe(pts+[(0,1.61,7.092)],.065,ink,6 if far else 10)
    if not far:
        for y in [.777,1.29]:
            cyl((0,y,7.092),(0,y+.118,7.092),.078,steel,8)
    group('Luminaire | cast housing')
    frames=[(1.356,7.092,.067,.076),(1.562,7.095,.194,.127),(1.756,7.099,.247,.148),
            (2.155,7.092,.249,.142),(2.377,7.08,.208,.114),(2.49,7.074,.111,.058)]
    loft(frames,ink,.71,10 if far else 16)
    if not far:
        for i in range(10):
            box((0,1.674+.055*i,7.228),(.308,.023,.059),steel)
        post(0,1.566,7.19,7.276,.06,slate,8)
        box((0,1.967,6.976),(.435,.815,.058),steel,.022)
    group('Lamp lens')
    box((0,1.967,6.941),(.384,.746,.043),led,0 if far else .019)

def signal():
    mast(5.89)
    group('Arm | cantilever')
    cyl((0,0,5.55),(3.02,0,5.55),.098,ink,6 if far else 12,.058)
    cyl((0,0,4.73),(1.435,0,5.55),.041,steel,5 if far else 8)
    if not far:
        for x in [0,1.428,2.58]:
            cyl((x-.055,0,5.55),(x+.108,0,5.55),.103,steel,8)
        for z in [4.73,5.55,5.848]:
            post(0,0,z-.048,z+.055,.114,steel,8)
        post(0,0,5.896,5.965,.092,ink,8,.038)
    group('Signal | mounting')
    x=2.58
    b=0 if far else .023
    box((x,.162,5.287),(.503,.284,1.266),ink,b)
    box((x,.299,5.287),(.62,.055,1.39),brass,b)
    box((x,.339,5.287),(.547,.023,1.322),black)
    for j,(ident,col) in enumerate([('Red','ff3420'),('Amber','e29619'),('Green','009751')]):
        z=5.705-j*.418
        group('Lens rings')
        cyl((x,.338,z),(x,.388,z),.195,ink,8 if far else 16)
        if not far: tor((x,.386,z),(0,1,0),.169,.016,rubber,14,4)
        group('Light | '+ident)
        lens=mat(ident+' lens',col,.184,.14,1.55 if j==0 else .035)
        loft([(.382,z,.158,.158),(.409,z,.144,.144),(.423,z,.046,.046)],lens,1,12 if far else 16,x)
        group('Visors')
        n=8 if far else 12
        rows=[]
        for i in range(n+1):
            a=-.19+(pi+.38)*i/n
            rows.append([(x+r*cos(a),y,z+r*sin(a)) for r,y in
                         [(.196,.362),(.196,.53+.129*sin(a)),(.184,.53+.129*sin(a)),(.184,.362)]])
        if far:
            mesh([p for row in rows for p in row[:2]],[(j,j+1,j+3,j+2) for j in range(0,n*2,2)],ink,True)
        else: link(rows,ink)
    group('Pedestrian button')
    box((0,.115,1.15),(.161,.099,.268),brass,b)
    if not far:
        cyl((0,.16,1.12),(0,.199,1.12),.056,ink,10)
        cyl((0,.199,1.12),(0,.207,1.12),.04,chrome,10)

def bench():
    group('Frame | cast iron')
    for x in [-.723,.723]:
        for s in [-1,1]:
            if not far: box((x,s*.197,.024),(.134,.151,.048),ink)
            cyl((x,s*.197,0 if far else .046),(x,s*.096,.41),.039,ink,4 if far else 8)
        box((x,0,.409),(.086,.581,.065),ink)
        pipe([(x,-.201,.404),(x,-.256,.531),(x,-.354,.912)],.028,ink,4 if far else 8)
        if far:
            pipe([(x,.203,.448),(x,.203,.676),(x,-.304,.676)],.031,ink,4)
        else:
            pipe([(x,.203,.448),(x,.203,.601),(x,.185,.652),(x,.133,.676),(x,-.217,.676),(x,-.304,.652)],.024,ink,8)
            box((x,-.027,.687),(.079,.413,.039),wood)
    if not far: cyl((-.723,0,.285),(.723,0,.285),.025,ink,8)
    group('Slat | seat and back')
    for i in range(11):
        back=i>=6
        j=i-6 if back else i
        p=V((0,-.205-.023*j,.537+.083*j) if back else (0,-.225+j*.089,.46+.012*cos(j*1.19)))
        tilt=rot('X',.268 if back else 0)
        w,h=(.022,.038) if back else (.041,.024)
        m=wood if j%2 else oak
        if far:
            if j%2==0:
                merge=not (back and j==4)
                center=p+(V((0,-.0115,.0415)) if back else V((0,.0445,0))) if merge else p
                box(center,(1.845,2*w if back else .168,.16 if back and merge else 2*h),m,0,tilt)
        else:
            section=[(-w,-h+.006),(-w+.006,-h),(w-.006,-h),(w,-h+.006),(w,h-.006),(w-.006,h),(-w+.006,h),(-w,h-.006)]
            link([[p+tilt@V((x,y,z)) for y,z in section] for x in [-.923,.923]],m,smooth=False)

def bin_model():
    group('Liner')
    post(0,0,0,.802,.249,black,12 if far else 20)
    group('Stave | oiled teak')
    if far:
        post(0,0,.145,.741,.26,wood,12)
    else:
        for j in range(28):
            a=tau*j/28
            box((.249*cos(a),.249*sin(a),.447),(.03,.043,.708),wood if j%3 else oak,0,rot('Z',a))
    group('Ribs | steel banding')
    for z in [.069,.735]:
        post(0,0,z,z+.081,.279,ink,12 if far else 16)
    if not far: post(0,0,.767,.782,.273,chrome,16)
    group('Rolled rim')
    profile([(.813,.277),(.914,.202),(.953,.148),(.789,.134)] if far else
            [(.813,.277),(.858,.273),(.904,.246),(.947,.184),(.956,.154),(.94,.141),(.79,.14)],ink,12 if far else 24)
    if not far: tor((0,0,.951),(0,0,1),.15,.008,chrome,16,4)

def hydrant():
    group('Hardware | foot')
    post(0,0,0,.08,.197,ink,9 if far else 18)
    group('Ribs | barrel')
    profile([(.079,.144),(.675,.133),(.712,.162),(.766,.155),(.85,.063)] if far else
            [(.079,.152),(.143,.133),(.668,.133),(.687,.163),(.747,.163),(.78,.148),
             (.817,.12),(.844,.081),(.858,.059)],red,10 if far else 20)
    if not far:
        group('Hardware | bonnet')
        post(0,0,.729,.751,.168,red,20)
        post(0,0,.711,.721,.165,rubber,20)
        post(0,0,.848,.861,.068,brass,12)
    post(0,0,.852,.92,.041,steel,5)
    group('Couplings')
    for x,y in [(-1,0),(1,0),(0,1)]:
        z=.528 if x else .384
        r=.083 if x else .108
        n=6 if far else 14
        cyl((.09*x,.09*y,z),(.181*x,.181*y,z),r,red,n)
        cyl((.166*x,.166*y,z),(.229*x,.229*y,z),r*1.04,brass,n)
        if not far:
            cyl((.192*x,.192*y,z),(.201*x,.201*y,z),r*1.06,ink,n)
        cyl((.229*x,.229*y,z),(.272*x,.272*y,z),r*.407,steel,5)


build('Street-lamp',lamp,(1,-.53,.385))
build('Traffic-light',signal,(.46,-1,.354))
build('Teak-bench',bench,(.71,-1,.47))
build('Litter-bin',bin_model,(.67,-1,.57))
build('Fire-hydrant',hydrant,(.57,-1,.44))
