def mast(h):
    group('Base | anchor bolts')
    box((0,0,.047),(.41,.41,.094),ink,.022)
    for x in [-.153,.153]:
        for y in [-.153,.153]:
            post(x,y,.094,.105,.034,steel)
            post(x,y,.105,.14,.024,chrome,6)
    group('Mast | service panel')
    for z1,z2,r,t,m in [(.094,.153,.185,.171,steel),(.153,.22,.17,.149,ink),(.22,.873,.146,.133,ink),
                       (.873,.907,.148,.148,steel),(.907,1.06,.139,.103,ink),(1.06,h,.101,.065,ink)]:
        post(0,0,z1,z2,r,m,24,t)
    box((0,.139,.543),(.145,.026,.355),steel,.012)
    box((0,.154,.543),(.124,.012,.331),ink,.006)
    for z in [.409,.677]:
        cyl((0,.16,z),(0,.17,z),.011,chrome,6)
    for z in [1.31,1.42]:
        post(0,0,z,z+.038,.102,white)

def lamp():
    mast(6.43)
    group('Swept neck')
    pts=[(0,.663*(1-cos(i*pi/32)),6.429+.663*sin(i*pi/32)) for i in range(17)]
    pipe(pts+[(0,1.61,7.092)],.065,ink,20)
    for y in [.777,1.29]:
        cyl((0,y,7.092),(0,y+.118,7.092),.078,steel)
    group('Luminaire | cast housing')
    loft([(1.356,7.092,.067,.076),(1.562,7.095,.194,.127),(1.756,7.099,.247,.148),
          (2.155,7.092,.249,.142),(2.377,7.08,.208,.114),(2.49,7.074,.111,.058)],ink,.71)
    for i in range(10):
        box((0,1.674+.055*i,7.228),(.308,.023,.059),steel)
    post(0,1.566,7.19,7.276,.06,slate)
    box((0,1.967,6.976),(.435,.815,.058),steel,.027)
    group('Lamp lens')
    box((0,1.967,6.941),(.384,.746,.043),led,.019)
    for i in range(4):
        for j in range(8):
            sphere((-.129+i*.086,1.667+.086*j,6.916),(.031,.035,.016),white,6,2)

def signal():
    mast(5.89)
    group('Arm | braced cantilever')
    cyl((0,0,5.55),(3.02,0,5.55),.098,ink,24,.058)
    cyl((0,0,4.73),(1.435,0,5.55),.041,steel)
    for x in [0,1.428,2.58]:
        cyl((x-.055,0,5.55),(x+.108,0,5.55),.103,steel)
    for z in [4.73,5.55,5.848]:
        post(0,0,z-.048,z+.055,.114,steel)
    sphere((0,0,5.921),(.099,.099,.049),ink)
    group('Signal | mounting')
    x=2.58
    box((x,.162,5.287),(.503,.284,1.266),ink,.062)
    box((x,.289,5.287),(.645,.052,1.413),ink,.025)
    box((x,.321,5.287),(.603,.024,1.371),brass,.011)
    box((x,.339,5.287),(.547,.023,1.322),black,.01)
    for j,(ident,col) in enumerate([('Red','ff3420'),('Amber','e29619'),('Green','009751')]):
        z=5.705-j*.418
        group('Light | '+ident)
        cyl((x,.338,z),(x,.39,z),.195,ink,32)
        tor((x,.386,z),(0,1,0),.169,.016,rubber,20,5)
        lens=mat(ident+' lens',col,.184,.14,1.55 if j==0 else .035)
        sphere((x,.382,z),(.157,.036,.157),lens,18,8)
        group('Visors')
        rings=[]
        for i in range(25):
            a=-.19+(pi+.38)*i/24
            rings.append([(x+r*cos(a),y,z+r*sin(a)) for r,y in
                          [(.196,.362),(.196,.53+.129*sin(a)),(.184,.53+.129*sin(a)),(.184,.362)]])
        link(rings,ink)
    group('Pedestrian button')
    box((0,.115,1.15),(.161,.099,.268),brass,.019)
    cyl((0,.16,1.12),(0,.199,1.12),.056,ink)
    cyl((0,.199,1.12),(0,.207,1.12),.04,chrome)

def bench():
    group('Frame | cast iron')
    for x in [-.723,.723]:
        for s in [-1,1]:
            box((x,s*.197,.024),(.134,.151,.048),ink,.014)
            pipe([(x,s*.197,.047),(x,s*.184,.124),(x,s*.087,.347),(x,s*.105,.411)],.037,ink)
            for d in [-1,1]:
                post(x+d*.045,s*.197,.048,.063,.012,steel,6)
        box((x,0,.409),(.086,.581,.065),ink,.021)
        pipe([(x,-.201,.404),(x,-.256,.531),(x,-.346,.787),(x,-.354,.912)],.028,ink)
        pipe([(x,.203,.448),(x,.203,.601),(x,.185,.652),(x,.133,.676),(x,-.217,.676),(x,-.304,.652)],.024,ink)
        box((x,-.027,.687),(.079,.413,.039),wood,.018)
    cyl((-.723,0,.285),(.723,0,.285),.025,ink)
    group('Slatted teak | seat')
    for j in range(6):
        y=-.225+j*.089
        z=.46+.012*cos(j*1.19)
        box((0,y,z),(1.845,.081,.049),wood if j%2 else oak,.011)
        for s in (-1,1):
            post(.723*s,y,z+.024,z+.026,.009,steel,8)
    group('Slatted teak | back')
    for j in range(5):
        z=.537+.083*j
        y=-.205-.023*j
        box((0,y,z),(1.845,.045,.076),oak if j%2 else wood,.009,rot('X',.268))
        for s in (-1,1):
            cyl((s*.723,y,z),(s*.723,y+.026,z),.009,steel,8)

def bin_model():
    group('Liner')
    post(0,0,0,.095,.259,ink,20)
    post(0,0,.085,.78,.238,black,20)
    group('Staves')
    for j in range(28):
        a=tau*j/28
        box((.249*cos(a),.249*sin(a),.447),(.03,.043,.708),wood if j%3 else oak,0,rot('Z',a))
    group('Rim | brushed stainless')
    for z in [.1,.728,.777]:
        post(0,0,z,z+.039,.272,ink,24)
    post(0,0,.767,.782,.273,chrome,24)
    for j in range(12):
        a=tau*j/12
        cyl((.265*cos(a),.265*sin(a),.749),(.278*cos(a),.278*sin(a),.749),.01,steel,5)
    group('Lid | rolled opening')
    link([[(r*cos(a*tau/24),r*sin(a*tau/24),z) for a in range(24)] for r,z in
          [(.277,.819),(.273,.858),(.246,.904),(.184,.947),(.154,.956),(.141,.94),(.14,.79)]],ink,False)
    tor((0,0,.951),(0,0,1),.15,.008,chrome,24,4)
    post(0,0,.814,.82,.142,black,24)

def hydrant():
    group('Body | painted cast iron')
    for a,b,r,q,m in [(0,.054,.197,.197,ink),(.054,.08,.184,.184,red),(.08,.16,.143,.133,red),(.16,.69,.133,.133,red),
                      (.686,.714,.161,.161,red),(.714,.722,.159,.159,rubber),(.722,.747,.163,.163,red),(.844,.861,.068,.068,brass),(.861,.92,.041,.041,steel)]:
        post(0,0,a,b,r,m,5 if a==.861 else 16,q)
    sphere((0,0,.743),(.149,.149,.119),red,16,6)
    for z in [.145,.19,.626]:
        tor((0,0,z),(0,0,1),.134,.012,red,16,4)
    for i in range(8):
        a=i*pi/4
        for r,z in [(.166,.08),(.144,.747)]:
            post(r*cos(a),r*sin(a),z,z+.024,.016,steel,5)
    group('Couplings')
    for x,y in [(-1,0),(1,0),(0,1)]:
        z=.528 if x else .384
        r=.083 if x else .108
        for a,b,k,m,n in [(.09,.166,1,red,12),(.166,.191,1.03,brass,12),(.191,.203,.99,ink,12),(.203,.227,.952,brass,12),(.227,.264,.412,steel,5)]:
            cyl((a*x,a*y,z),(b*x,b*y,z),r*k,m,n)
        for i in range(8):
            a=tau*i/8
            c=V((.212*x,.212*y,z))+V((y*r*cos(a),-x*r*cos(a),r*sin(a)))
            box(c,(.018,.018,.018),brass)
        # Alternate links along the catenary, spaced by arc length.
        a=V((.211*x,.211*y,z-r))
        b=V((.119*x+.063*y,.119*y-.063*x,z-.109))
        curve=[a.lerp(b,i/60)-V((0,0,.119*sin(pi*i/60))) for i in range(61)]
        lengths=[0]
        for i in range(60):
            lengths.append(lengths[-1]+(curve[i+1]-curve[i]).length)
        lateral=V((y,-x,0))
        for i in range(10):
            k=min(range(61),key=lambda j:abs(lengths[j]-lengths[-1]*i/9))
            tangent=curve[min(60,k+1)]-curve[max(0,k-1)]
            axis=tangent.cross(lateral).normalized()
            tor(curve[k],axis if i%2 else axis.cross(tangent).normalized(),.019,.0045,steel,6,3)

build('Street-lamp',lamp,(1,-.53,.385))
build('Traffic-light',signal,(.46,-1,.354))
build('Teak-bench',bench,(.71,-1,.47))
build('Litter-bin',bin_model,(.67,-1,.57))
build('Fire-hydrant',hydrant,(.57,-1,.44))
