def wrench():
    group('Forged steel')
    box((0,0,.005),(.021,.208,.01),chrome,.003)
    box((0,0,.01),(.012,.145,.001),steel,.0004)
    tor((0,-.108,.005),(0,0,1),.017,.006,chrome,16,6)
    pipe([(.024*cos(a),.115+.023*sin(a),.005) for a in [2.25+i*.25 for i in range(20-4)]],.008,chrome,8)

def fishing():
    group('Rod')
    pipe([(0,2.28*t,1.57*t-.24*t*t+.011) for t in [i/10 for i in range(11)]],[.013-.001*i for i in range(11)],ink,8)
    cyl((0,0,.012),(0,.367,.259),.023,oak)
    for i in range(1,6):
        t=i/5
        tor((0,2.28*t,1.57*t-.24*t*t-.003),(0,1,.5),.016,.003,chrome,10,4)
    cyl((0,2.28,1.327),(0,2.28,.018),.002,linen,4)
    cyl((0,.32,.21),(0,.38,.135),.012,steel)
    group('Moving | reel')
    cyl((-.052,.38,.135),(.052,.38,.135),.053,ink)
    cyl((-.033,.38,.135),(.033,.38,.135),.057,brass)
    pipe([(.052,.38,.135),(.066,.38,.192),(.102,.38,.192)],.008,chrome)
    group('Ribs | bait bucket')
    link([[(-.32+r*cos(j*pi/10),.27+r*sin(j*pi/10),z) for j in range(20)] for r,z in [(.112,0),(.156,.308),(.145,.312),(.105,.019)]],steel)
    pipe([(-.32+.153*cos(j*pi/14),.27,.249+.214*sin(j*pi/14)) for j in range(15)],.006,ink,6)
    tor((-.32,.27,.302),(0,0,1),.154,.009,chrome,20,5)

def parcels():
    for x,z,w,d,h in [(0,.2,.55,.45,.4),(.04,.56,.42,.36,.32)]:
        group('Folded carton')
        box((x,0,z),(w,d,h),oak,.008)
        for s in [-1,1]:
            box((x+s*w*.247,0,z+h/2),(w*.49,d,.005),oak,.002)
        box((x,0,z+h/2+.003),(.063,d+.005,.003),sand)
        for s in [-1,1]:
            box((x,s*(d/2+.001),z+h*.331),(.063,.003,h*.336),sand)
        group('Shipping label')
        box((x-.101,d/2+.003,z),(.143,.004,.09),linen)
        if far: continue
        for i in range(15):
            box((x-.154+i*.006,d/2+.006,z-.018),(.002+i%3*.001,.002,.033),ink)
        for i in range(3):
            box((x-.12,d/2+.006,z+.012+i*.009),(.079-.01*i,.002,.003),ink)

def crate():
    group('Freight')
    box((0,0,1.131),(2.24,2.24,2.01),wood)
    for s in [-1,1]:
        box((s*.917,0,.081),(.251,2.33,.162),wood)
        for j in range(2):
            r=rot('Z',j*pi/2)
            group('Timber')
            for i in range(0 if far else 9):
                box(r@V((-.996+i*.249,s*1.131,1.131)),(.244,.042,2.012),oak if i%3 else wood,0,r)
            group('Slat | battens')
            for t in [-1,1]:
                if not far: box(r@V((t*1.08,s*1.174,1.131)),(.148,.069,2.115),wood,0,r)
                box(r@V((0,s*1.174,1.131+t*.981)),(2.184,.069,.147),wood,0,r)
            box(r@V((0,s*1.174,1.131)),(2.532,.067,.132),wood,0,r@rot('Y',s*.733))
            if far: continue
            for t in [-1,1]:
                box(r@V((t*.797,s*1.216,1.131)),(.073,.017,2.145),steel,0,r)
        box((s*.797,0,2.159),(.073,2.431,.035),steel)

def cabinet():
    group('Tool chest')
    box((0,0,.554),(1.514,.681,.893),red,.036)
    box((0,0,1.026),(1.568,.725,.083),steel,.016)
    for s in [-1,1]:
        for t in [-1,1]:
            cyl((s*.602-.038,t*.249,.085),(s*.602+.038,t*.249,.085),.085,rubber,6 if far else 12)
        for i in range(5):
            group('Moving | drawer %s %s'%(s,i))
            box((s*.361,.369,.234+i*.159),(.686,.076,.149),red,.009)
            box((s*.361,.414,.275+i*.159),(.62,.033,.029),steel,.006)
    group('Backboard')
    box((0,-.315,1.458),(1.514,.048,.78),ink,.011)
    for i in range(0 if far else 9):
        box((-.6+i*.149,-.267,1.472),(.016,.039,.382-.024*i),chrome)
        box((-.6+i*.149,-.267,1.329),(.052,.042,.122),orange,.012)

def gantry():
    group('Anchor | footing')
    for s in [-1,1]:
        box((s*8.5,0,.093),(1.463,1.54,.186),ink)
        for a in [-1,1]:
            for b in [-1,1]: post(s*8.5+a*.472,b*.47,.18,7,.083,chrome,8)
            for i in range(6):
                cyl((s*8.5+.472*(-1)**i,a*.47,.184+1.1*i),(s*8.5-.472*(-1)**i,a*.47,1.284+1.1*i),.054,steel,6)
            for z in [5.74,7]: cyl((-9,a*.47,z),(9,a*.47,z),.082,chrome,8)
    group('Checkered banner')
    box((0,0,6.37),(17.981,.827,1.279),ink)
    for s in [-1,1]:
        for j in range(4):
            for i in range(12):
                if (i+j)%2: box((s*(4.615+i*.317),.434,5.905+j*.308),(.317,.045,.308),white)
    # Flat lettering keeps the banner readable at distance.
    text('START   /   FINISH',(0,.455,6.395),1.012,white)
    font=next(o.data for o in scene.objects if o.type=='FONT')
    font.bevel_depth=0
    font.extrude=0
    font.resolution_u=3
    for i in range(5):
        group('Start pods')
        box(((i-2)*.58,0,5.276),(.532,.432,.984),black,.056)
        for z,m in [(5.48,red),(5.058,teal)]:
            group('Optic | start %s %s'%(i,z))
            cyl(((i-2)*.58,.2,z),((i-2)*.58,.259,z),.183,m,14)

def stool():
    group('Anchor | pedestal')
    post(0,0,0,.068,.232,chrome,24,.17)
    post(0,0,.062,.58,.054,chrome)
    tor((0,0,.254),(0,0,1),.186,.014,chrome,22,6)
    for i in range(3): cyl((0,0,.254),(.186*cos(i*tau/3),.186*sin(i*tau/3),.254),.012,chrome,6)
    group('Moving | swivel seat')
    post(0,0,.554,.608,.259,chrome,24)
    link([[(r*cos(i*pi/12),r*sin(i*pi/12),z) for i in range(24)] for z,r in [(.602,.251),(.691,.26),(.723,.233),(.734,.169)]],red)
    tor((0,0,.685),(0,0,1),.259,.006,linen,24,4)

def booth():
    for s in [-1,1]:
        group('Vinyl')
        box((0,s*.995,.194),(1.799,.666,.388),ink,.034)
        box((0,s*.993,.437),(1.804,.697,.157),red,.059)
        for i in range(10):
            box((-.81+i*.18,s*1.286,.83),(.18,.175,.764),linen if i in [1,8] else red,.039,rot('X',-s*.127))
        box((0,s*1.325,1.207),(1.84,.209,.063),chrome,.029)
        post(s*.571,0,0,.74,.056,chrome)
        post(s*.571,0,0,.037,.194,chrome)
    group('Table')
    box((0,0,.744),(1.792,.943,.076),chrome,.033)
    box((0,0,.782),(1.766,.927,.028),linen,.013)

def lift():
    for s in [-1,1]:
        group('Anchor | plate')
        box((s*2,0,.069),(.677,.692,.138),steel,.019)
        box((s*2,0,1.954),(.321,.38,3.756),teal,.032)
        post(s*1.831,0,.194,3.688,.056,chrome)
        group('Panel | control')
        box((s*2,.228,1.268),(.213,.117,.371),ink,.018)
        for j,m in enumerate([red,white,orange]):
            cyl((s*2,.279,1.18+j*.086),(s*2,.312,1.18+j*.086),.031,m,8)
        for t in [-1,1]:
            group('Moving | lift arm %s %s'%(s,t))
            box((s*1.329,t*.54,.369),(1.408,.182,.149),orange,.022,rot('Z',-s*t*.69))
            post(.808*s,t*.964,.392,.557,.057,chrome)
            post(.808*s,t*.964,.541,.609,.121,rubber,12)
    group('Header')
    box((0,0,3.796),(4.335,.375,.224),teal,.029)

def dj():
    group('Console')
    box((0,0,.546),(3.34,.86,1.092),ink,.063)
    box((0,0,1.093),(3.422,.924,.103),slate,.031)
    for z in [.172,.972]: box((0,.433,z),(3.144,.018,.031),led)
    for s in [-1,1]:
        group('Monitor')
        box((s*2.231,0,.74),(.783,.741,1.48),black,.047)
        for z,r in [(.471,.296),(1.139,.156)]:
            cyl((s*2.231,.365,z),(s*2.231,.421,z),r,rubber,20,r*.71)
            tor((s*2.231,.39,z),(0,1,0),r,.019,teal,24,5)
            sphere((s*2.231,.415,z),(r*.37,.07,r*.37),slate,12,6)
        group('Deck')
        box((s*.927,0,1.182),(.832,.792,.08),black,.021)
        group('Moving | platter '+str(s))
        post(s*.927,0,1.221,1.259,.324,steel,28)
        post(s*.927,0,1.259,1.268,.298,ink,28)
        post(s*.927,0,1.268,1.276,.103,orange,16)
        pipe([(s*1.26,.277,1.222),(s*1.26,.277,1.31),(s*1.109,-.094,1.284)],.014,chrome)
    group('Mixer')
    for i in range(6):
        x=-.32+i*.128
        box((x,-.136,1.152),(.03,.329,.012),black)
        box((x,-.219+.061*(i%4),1.176),(.084,.041,.041),chrome)
        for j in range(3): post(x,.098+j*.092,1.144,1.202,.032,[teal,orange,ink][j],8)

def lounge():
    for j in range(11):
        a=(j-5)*.206
        r=rot('Z',a)
        for y,z,w,d,h,m in [(1.816,.183,.417,.827,.366,ink),(1.77,.424,.388,.727,.199,mat_velvet),(2.085,.746,.436,.208,.786,mat_velvet),(1.404,.204,.295,.04,.034,brass)]:
            box(r@V((0,-y,z)),(w,d,h),m,.058 if h>.1 else .007,r)

def sofa():
    global mat_velvet
    mat_velvet=mat('Aubergine velvet','78244e',.85)
    lounge()

build('Mechanic-wrench',wrench,(.94,-.437,1.84))
build('Rod-and-bucket',fishing,(1,-.47,.474))
build('Parcels',parcels)
build('Warehouse-crate',crate)
build('Tool-cabinet',cabinet,(.52,-1,.37))
build('Start-gantry',gantry,(.29,-1,.213))
build('Diner-stool',stool)
build('Diner-booth',booth,(1,-.46,.514))
build('Hydraulic-lift',lift)
build('DJ-console',dj,(.452,-1,.68))
build('Lounge-sofa',sofa,(.34,-1,.526))
