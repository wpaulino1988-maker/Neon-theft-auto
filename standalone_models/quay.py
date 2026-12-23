def bar():
    group('Anchor | roof mounts')
    for s in [-1,1]:
        box((.392*s,0,.013),(.16,.23,.026),rubber,.008)
        box((.392*s,0,.037),(.098,.153,.039),steel,.008)
    group('Ribs | heat sink')
    box((0,0,.069),(1.204,.275,.04),ink,.018)
    box((0,0,.178),(1.198,.27,.026),ink,.012)
    box((0,0,.13),(1.164,.238,.089),black,.027)
    box((0,0,.132),(.133,.282,.106),steel,.015)
    for s,label,col in [(-1,'Red','ff1624'),(1,'Blue','126aff')]:
        m=mat(label,col,.16,.16,.95)
        group('Optic | '+label+' lens')
        for j in range(4):
            for t in [-1,1]:
                box((s*(.136+j*.13),t*.124,.13),(.119,.026,.078),m,.009)
        box((s*.585,0,.13),(.028,.209,.077),m,.01)
    group('Panel | controller')
    box((0,.142,.13),(.109,.009,.078),ink)
    for i in range(4):
        box((0,.15,.108+.014*i),(.078,.008,.006),steel)

def cleat():
    group('Anchor | base plate')
    box((0,0,.011),(.211,.112,.022),steel,.009)
    group('Cast horns')
    for s in [-1,1]:
        cyl((s*.054,0,.016),(s*.063,0,.079),.024,steel,12,.018)
    pipe([(-.17,0,.105),(-.148,0,.099),(-.093,0,.081),(-.06,0,.078),(.06,0,.078),(.093,0,.081),(.148,0,.099),(.17,0,.105)],
         [.008,.014,.021,.023,.023,.021,.014,.008],steel,12)

def float_block():
    group('Ribs | polyethylene pontoon')
    box((0,0,.196),(1.936,1.156,.392),slate,.108)
    for x in [-.82,-.41,0,.41,.82]:
        box((x,0,.204),(.09,1.193,.399),ink,.03)
    group('Anchor | flange')
    for s in [-1,1]:
        box((0,s*.509,.375),(2,.173,.05),steel,.014)
        for t in [-1,1]:
            box((s*.65,t*.456,.41),(.215,.172,.026),chrome,.009)
    post(.401,.329,.385,.416,.068,orange,12)

def bumper():
    group('Panel | fender rail')
    box((0,0,.116),(1.596,.044,.232),steel,.011)
    group('Ribs | EPDM')
    for i in range(5):
        x=(i-2)*.311
        box((x,.068,.116),(.301,.124,.198),rubber,.046)
        box((x,.128,.116),(.203,.011,.027),slate,.005)
    for s in [-1,1]:
        box((s*.727,.123,.115),(.038,.019,.128),orange,.006)

def lantern():
    group('Anchor | foot')
    box((0,0,.034),(.291,.291,.068),ink,.018)
    group('Fluted pole')
    for a,b,r,t,m in [(.06,.16,.139,.11,steel),(.16,.49,.11,.079,ink),(.49,.54,.09,.09,brass),(.54,2.356,.077,.052,ink),(2.35,2.43,.064,.143,brass),(2.43,2.48,.168,.168,ink),(2.814,2.844,.211,.211,brass),(2.844,2.966,.214,.049,ink)]:
        post(0,0,a,b,r,m,14,t)
    group('Optic | Lantern lens')
    post(0,0,2.47,2.819,.135,mat('Warm diffuser','ffbd62',.24,0,1.42),16)
    group('Protective cage')
    for j in range(6):
        post(.154*cos(j*pi/3),.154*sin(j*pi/3),2.474,2.821,.009,ink,6)
    for z in (2.551,2.753): tor((0,0,z),(0,0,1),.154,.01,brass,16,5)
    sphere((0,0,2.982),(.043,.043,.055),brass,10,6)

def deck(ramp):
    w=2.6 if ramp else 3.5
    group('Slat | timber deck')
    for i in range(20):
        box((0,-1.9+i*.2,.012),(w,.193,.083),oak if i%3 else wood,.007)
    for s in [-1,1]:
        x=s*(w*.5-.093)
        m=steel if ramp else wood
        group('Structure')
        box((x,0,-.102),(.171,4,.203),m,.014)
        if ramp:
            group('Moving | hinge')
            cyl((x-.131,-1.98,-.084),(x+.131,-1.98,-.084),.085,ink,12)
            group('Guard rail')
            pipe([(x,-1.91,0),(x,-1.91,.939),(x,-1.82,1.025),(x,1.82,1.025),(x,1.91,.939),(x,1.91,0)],.035,steel,9)
            post(x,0,0,1,.03,steel,8)
            cyl((x,-1.91,.56),(x,1.91,.56),.021,steel,8)
        else:
            for y in [-1.882,0,1.882]:
                post(x,y,-1.35 if y==0 else -.193,1.073,.104,wood,10)
                post(x,y,1.063,1.127,.116,ink,10,.069)
                for z in [.48,.905]: post(x,y,z,z+.054,.109,sand,10)
            for y in [-.94,.94]:
                for z in [.505,.929]:
                    pipe([(x,y+.94*t,z-.127*(1-t*t)) for t in [k/4 for k in range(-4,5)]],.022,sand,6)

build('Police-light-bar',bar,(.53,-1,.418))
build('Mooring-cleat',cleat,(.541,-1,.585))
build('Dock-fender',bumper,(.617,-1,.345))
build('Pontoon-float',float_block)
build('Pier-lantern',lantern,(.43,-1,.351))
build('Pier-section',lambda:deck(False))
build('Gangway',lambda:deck(True))
