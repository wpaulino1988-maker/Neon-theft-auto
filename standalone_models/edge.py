def buoy(index):
    sign=mat('Rescue enamel',['e68e19','df501a','b81f26'][index],.347,.17)
    group('Pontoon | ballast')
    profile=[(-.391,.328),(-.112,.667),(.079,.756),(.239,.751),(.441,.521),(.48,.318)]
    link([[(r*cos(j*pi/16),r*sin(j*pi/16),h) for j in range(32)] for h,r in profile],sign)
    for z in [.05,.245]: tor((0,0,z),(0,0,1),.735,.042,rubber,32)
    tor((0,0,.345),(0,0,1),.623,.034,linen)
    post(0,0,.432,.578,.34,ink,24)
    post(0,0,.551,1.464,.134,steel)
    for s in [-1,1]:
        pipe([(s*.413,0,.399),(s*.748,0,1.107),(s*.748,0,2.367)],.037,ink)
        tor((s*.61,0,.348),(0,1,0),.086,.019,chrome,16)
    group('Warning | reflective border')
    box((0,0,1.799),(2.614,.148,1.377),ink,.065)
    box((0,.087,1.799),(2.535,.042,1.293),linen,.02)
    box((0,.116,1.799),(2.467,.029,1.225),sign,.013)
    box((0,.142,1.787),(2.367,.035,1.008),ink,.015)
    for s in [-1,1]:
        for k in range(9):
            box((-.998+k*.245,.142,1.799+s*.552),(.114,.018,.078),linen,.003,rot('Y',.419))
    if index==2:
        text('We ran out',(0,.174,1.978),.383,linen)
        text('of ocean',(0,.174,1.589),.424,linen)
    else:
        text(['Turn back','Seriously'][index],(0,.174,1.799),.465,linen)
    group('Solar beacon')
    post(0,0,2.456,2.541,.191,ink)
    post(0,0,2.538,2.725,.124,mat('Warning glow','ff6b21',.3,0,1.45))
    post(0,0,2.724,2.774,.151,ink)
    for i in range(4):
        post(.132*sin(i*pi/2),.132*cos(i*pi/2),2.539,2.731,.011,steel,6)

def shack():
    blue=mat('Weathered turquoise','2e827e',.75)
    deep=mat('Marine paint','1e5459',.69)
    roof=mat('Oxide','ac4432',.64,.18)
    group('Pier | salt-worn planks')
    for i in range(29):
        box((0,-2.83+i*.204,.657),(6.34+random.uniform(-.06,.06),.198,.129),random.choice([oak,wood,wood]),.008)
    for s in [-1,1]:
        for y in [-2.582,0,2.621]:
            post(s*2.869,y,-1.372,1.171,.143,wood,12)
            for z in [.884,.941,1.012]:
                tor((s*2.869,y,z),(0,0,1),.151,.026,sand,16,6)
        box((s*2.827,0,.491),(.182,6.007,.199),wood,.009)
        for j in [-1,1]:
            pipe([(s*2.869,1.311*j+t*1.308,1.021-.266*(1-t*t)) for t in [k/6 for k in range(-6,7)]],.027,sand,7)
    for y in [-2.68,-1.1,.79,2.73]:
        box((0,y,.406),(6.14,.198,.262),wood)
    group('Shack | lap siding')
    for i in range(15):
        box((0,-.796,.82+.173*i),(4.334,3.14,.171),deep if i%5==0 else blue,.009)
    for s in [-1,1]:
        for t in [-1,1]:
            box((s*2.152,-.794+1.567*t,2.036),(.169,.156,2.652),linen,.009)
    group('Hatch | bait counter')
    box((-.747,.801,2.103),(2.329,.174,1.498),linen,.026)
    box((-.747,.903,2.103),(2.109,.069,1.286),black)
    for x in [-1.601,-1.338,-.864,-.54,-.171,.091]:
        post(x,.981,1.466,1.74,.087,teal)
        post(x,.981,1.74,1.81,.078,brass)
    for s in [-1,1]:
        cyl((-.747+s*1.061,.892,1.009),(-.747+s*1.061,1.286,1.397),.041,wood)
    box((-.747,1.102,1.398),(2.594,.657,.106),oak,.019)
    box((-.747,1.208,2.847),(2.614,.82,.082),roof,.011,rot('X',-.205))
    group('Entrance | screen door')
    box((1.218,.834,1.817),(1.138,.113,2.213),linen,.011)
    box((1.218,.918,1.819),(.981,.096,2.104),deep)
    box((1.218,.975,2.171),(.782,.047,1.159),glass)
    for j in range(5): box((1.218,.991,.903+j*.128),(.802,.061,.081),blue)
    sphere((1.526,1.035,1.481),(.049,.066,.049),brass)
    box((1.209,1.033,2.202),(.66,.05,.26),roof,.009,rot('Y',.073))
    text('OPEN',(1.209,1.069,2.192),.171,linen)
    group('Roof | corrugated sheet')
    for s in [-1,1]:
        slope=rot('Y',s*.321)
        box((s*1.231,-.756,3.715),(2.65,3.89,.121),roof,.019,slope)
        for j in range(21):
            box((s*1.231,-2.618+.185*j,3.783),(2.643,.039,.045),orange if j%13==0 else roof,.008,slope)
        for t in [-1,1]:
            box((s*1.234,-.754+t*1.941,3.714),(2.698,.099,.193),linen,.012,slope)
    cyl((0,-2.751,4.169),(0,1.241,4.169),.081,roof)
    mesh([(-2.16,.775,3.319),(2.16,.775,3.319),(0,.775,4.062)],[(0,1,2)],deep)
    group('Fascia | hand lettering')
    box((0,1.221,3.633),(4.17,.21,1.008),wood,.078)
    box((0,1.342,3.633),(4.01,.064,.878),ink,.029)
    text('Last Chance',(0,1.391,3.819),.483,linen)
    text('Bait & Tackle',(0,1.388,3.417),.349,linen)
    for s in [-1,1]:
        sphere((s*1.692,1.409,3.614),(.2,.046,.098),orange)
        mesh([(s*1.823,1.421,3.614),(s*1.978,1.421,3.735),(s*1.978,1.421,3.501)],[(0,1,2)],orange)
        sphere((s*1.58,1.449,3.637),(.027,.021,.027),black,8,4)
        tor((s*2.291,.061,1.929),(1,0,0),.416,.093,orange)
        for j in range(4):
            a=.785+pi*j/2
            cyl((s*2.291,.061+.41*cos(a-.166),1.929+.41*sin(a-.166)),
                (s*2.291,.061+.41*cos(a+.166),1.929+.41*sin(a+.166)),.097,linen)
    group('Gear | tackle crate')
    for i in range(4):
        box((-2.257,1.657,.806+i*.122),(.773,.591,.116),wood,.006)
    for s in [-1,1]:
        box((-2.257+s*.321,1.948,.966),(.061,.055,.472),sand)
    for i in range(5):
        cyl((-2.42+i*.091,1.723,1.186),(-2.821+i*.177,1.681,2.719+.152*(i%3)),.015,ink,8,.006)

for i,n in enumerate(['Turn-back','Seriously','We-ran-out-of-ocean']):
    build('Buoy-0'+str(i+1)+'-'+n,lambda:buoy(i),(.32,-1,.213))
build('Last-Chance',shack,(.634,-1,.269))

def angler():
    ivory=mat('Sun bleached bone','e8d4a9',.75)
    shade=mat('Aged bone','be9a62',.63)
    straw=mat('Straw','d39843',.78)
    def bone(a,b,r):
        a,b=V(a),V(b)
        pipe([a,a.lerp(b,.22),a.lerp(b,.69),b],[r*1.35,r*.81,r*.78,r*1.27],ivory,9)
        for p in (a,b):
            sphere(p,(r*1.39,r*1.35,r*1.32),ivory,9,6)
    group('Spine | relaxed seated pose')
    for i in range(19):
        t=i/18
        y=-.043-.051*sin(t*pi)+.137*t*t
        sphere((0,y,.104+.031*i),(.036,.038,.021),ivory,10,6)
        sphere((0,y-.032,.109+.031*i),(.017,.031,.013),shade,8,5)
    group('Rib cage')
    for i in range(10):
        z=.265+.0297*i
        w=.118+.031*sin(pi*i/9)-.035*(i/9)**4
        for s in [-1,1]:
            pts=[]
            for j in range(11 if i>1 else 8):
                a=pi*j/10
                pts.append((s*w*sin(a),.045-.113*cos(a)+.027*i/9,z-.039*sin(a*.86)))
            pipe(pts,.009 if i<8 else .011,ivory,7)
    bone((0,.157,.348),(0,.195,.563),.014)
    for s in [-1,1]:
        bone((0,.181,.553),(s*.181,.066,.549),.014)
        group('Pelvis')
        sphere((s*.106,-.009,.117),(.067,.056,.112),ivory,14,9,rot('Y',s*.446))
        bone((s*.133,.033,.082),(0,.091,.067),.026)
        bone((s*.123,0,.086),(0,-.061,.107),.022)
        group('Legs | patella and feet')
        hip=V((s*.112,.029,.093))
        knee=V((s*.183,.473,.073+.036*s))
        ankle=V((s*.199,.567+.069*s,-.356+.022*s))
        bone(hip,knee,.022)
        bone(knee,ankle,.019)
        bone(knee+V((s*.031,0,.009)),ankle+V((s*.027,0,0)),.009)
        sphere(knee+V((0,.031,0)),(.031,.022,.033),ivory)
        for j in range(5):
            p=ankle+V(((j-2)*.015,.114,-.059))
            bone(ankle,p,.0077)
            bone(p,p+V((0,.061-.004*j,-.024)),.0059)
        group('Arms | rod grip')
        shoulder=V((.186*s,.071,.542))
        elbow=V((.218*s,.155,.286))
        wrist=V((.103+.014*s,.409+.059*s,.287+.039*s))
        bone(shoulder,elbow,.018)
        bone(elbow,wrist,.011)
        bone(elbow+V((s*.02,0,0)),wrist+V((s*.017,0,.014)),.009)
        for j in range(4):
            p=wrist+V((s*.017,j*.012,.009*j))
            pipe([p,p+V((-s*.032,.045,.013)),p+V((-s*.055,.053,-.003)),p+V((-s*.06,.042,-.018))],.0063,ivory,7)
    group('Skull | sockets and jaw')
    sphere((0,.105,.783),(.124,.119,.135),ivory,26,16)
    sphere((0,.153,.714),(.091,.087,.087),ivory,22,12)
    for s in [-1,1]:
        sphere((s*.049,.214,.769),(.041,.027,.046),black,20,12)
        sphere((s*.081,.191,.721),(.033,.029,.027),ivory)
        bone((s*.084,.129,.717),(s*.064,.195,.641),.012)
        sphere((s*.009,.239,.719),(.009,.012,.017),black,10,6,rot('Y',-s*.267))
    sphere((0,.221,.678),(.066,.022,.025),black)
    for i in range(9):
        x=(i-4)*.0133
        for z in [.669,.687]:
            box((x,.242-x*x*4.21,z),(.0123,.012,.015),linen,.002)
    pipe([(.067*sin(i*.1*pi),.191-.038*cos(i*.1*pi),.646) for i in range(5,16)],.015,ivory)
    group('Sun hat')
    sphere((0,.086,.863),(.223,.211,.021),straw,28,8,rot('X',-.081))
    post(0,.086,.861,.957,.134,straw,28,.113)
    post(0,.086,.864,.899,.138,red,28,.133)
    for j in range(3): tor((0,.086,.911+j*.016),(0,0,1),.125-.004*j,.003,shade,24,5)
    group('Bamboo rod | spinning reel')
    start=V((.087,.233,.163))
    tip=V((.369,2.146,.891))
    def point(t):
        return start.lerp(tip,t)+V((0,0,.27*sin(pi*t)))
    pipe([point(i/20) for i in range(21)],[.014-.00054*i for i in range(21)],oak,9)
    cyl(point(.018),point(.163),.022,wood)
    for j in range(6):
        p=point(.2+j*.16)
        tor(p+V((0,0,-.015)),(0,1,0),.012,.003,steel,10,5)
    p=point(.185)
    cyl(p,p-V((0,0,.071)),.011,steel)
    cyl(p+V((-.034,0,-.079)),p+V((.034,0,-.079)),.051,ink)
    cyl(p+V((-.039,0,-.079)),p+V((.039,0,-.079)),.039,brass)
    group('Bobber | line')
    cyl(tip,(tip.x,tip.y,-.644),.0019,linen,5)
    sphere((tip.x,tip.y,-.661),(.043,.043,.061),red)
    post(tip.x,tip.y,-.663,-.629,.042,white)
    post(tip.x,tip.y,-.62,-.566,.007,orange,8)

build('Fishing-skeleton',angler,(1.05,-.66,.223))
