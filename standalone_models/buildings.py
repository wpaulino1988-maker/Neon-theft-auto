"""Exterior studies. The storefronts have a short return and a back wall."""
def window(x,y,z,w,h,divisions,frame,light=False):
    box((x,y,z),(w,.114,h),frame,.014)
    box((x,y+.066,z),(w-.161,.055,h-.162),glass,.009)
    for j in range(1,divisions):
        box((x-w/2+j*w/divisions,y+.118,z),(.058,.097,h-.104),frame,.009)
    box((x,y+.116,z+h*.243),(w,.096,.068),frame,.008)
    box((x,y+.05,z-h*.5),(w+.154,.32,.112),frame,.011)
    if light:
        for j in range(divisions):
            box((x-w/2+(j+.5)*w/divisions,y+.102,z+h*.421),(.68*w/divisions,.024,.023),led)

def doors(y,z,w,h,frame):
    group('Entry | transom')
    box((0,y,z+h*.5),(w+.218,.168,h+.096),frame,.018)
    box((0,y+.094,z+h*.5),(w,.044,h),black)
    for s in [-1,1]:
        x=s*(w*.25+.012)
        group('Door | '+('left' if s<0 else 'right'))
        box((x,y+.146,z+h*.5),(w*.5-.04,.084,h-.047),frame,.013)
        box((x,y+.198,z+h*.524),(w*.5-.205,.044,h-.302),glass,.012)
        for height in [.136,h*.433,h-.154]:
            box((x,y+.224,z+height),(w*.5-.106,.032,.072),frame,.008)
        x=s*.18
        pipe([(x,y+.202,z+.86),(x,y+.342,z+.86),(x,y+.342,z+1.416),(x,y+.202,z+1.416)],.024,brass)
        for k in [.86,1.416]:
            cyl((x,y+.193,z+k),(x,y+.244,z+k),.05,brass)
    box((0,y+.176,z+.024),(w+.212,.496,.048),steel,.009)

def strip(x,y,z,width,m):
    box((x,y,z),(width,.162,.113),ink,.013)
    box((x,y,z-.062),(width-.127,.124,.021),m,.006)

def market(front=0,kiosk=False):
    w=12 if kiosk else 13
    depth=5 if kiosk else 2.56
    group('Shop | brick and stucco')
    box((0,front-depth/2,2.19),(w,depth,4.38),sand,.042)
    for y,z,h,m in [(0,.189,.378,slate),(0,.497,.179,white),(0,3.309,.164,white),
                    (0,4.242,.174,white),(0,4.409,.166,ink)]:
        box((0,front-depth/2+y,z),(w+.213,depth+.216,h),m,.014)
    for s in [-1,1]:
        group('Shop | display glazing')
        window(s*(w/4+.617),front+.04,1.916,w/2-1.917,2.509,3,ink,True)
        for x in [1.331,w/2-.16]:
            box((s*x,front+.144,1.748),(.294,.294,3.46),white,.017)
            box((s*x,front+.153,.319),(.356,.367,.638),slate,.012)
            for j in range(7):
                box((s*x,front+.298,.837+j*.343),(.287,.021,.018),sand)
        box((s*(w/4+.617),front+.198,1.325),(w/2-2,.022,.094),teal)
    doors(front+.072,.026,2.257,2.522,ink)
    window(0,front+.102,2.928,2.356,.571,3,ink)
    group('Shop | marquee')
    box((0,front+.121,3.787),(w+.02,.311,.889),teal,.032)
    text('C O A S T   /   M A R K E T',(0,front+.292,3.794),.569,white)
    for s in [-1,1]:
        for j in range(3):
            box((s*4.936,front+.283,3.637+j*.141),(1.346,.031,.054),white,.01)
    if kiosk: return
    for s in [-1,1]:
        for i in range(13):
            m=teal if i%2==0 else linen
            x=s*(1.522+.382*i)
            box((x,.653,3.096),(.383,1.022,.069),m,.009,rot('X',-.308))
            box((x,1.141,2.853),(.383,.048,.184),m,.015)
        for x in (1.531,5.989):
            cyl((s*x,.217,2.498),(s*x,1.139,2.966),.023,ink)
        post(s*1.68,.746,0,.712,.068,ink)
        post(s*1.68,.746,.519,.609,.072,brass)

def bank():
    group('Stonework | podium and parapet')
    box((0,-1.958,4.053),(24,3.916,7.329),sand,.04)
    for j in range(3):
        box((0,-.6,.077+j*.148),(25.46-.28*j,7.96-j*.676,.151),sand,.018)
    for z,w,d,h,m in [(.759,24.328,4.237,.619,slate),(1.126,24.441,4.36,.159,white),
                      (6.563,24.51,6.006,.26,white),(7.498,24.529,6.21,.201,white),
                      (7.721,24.98,6.52,.246,sand),(7.909,25.433,6.73,.142,ink)]:
        box((0,-1.12 if z>6 else -1.952,z),(w,d,h),m,.024)
    for j in range(33):
        box(((j-16)*.727,1.867,7.363),(.291,.266,.241),white,.009)
    for s in [-1,1]:
        for x in [4.316,8.994]:
            x*=s
            group('Fluted columns | capitals')
            for z,h,w,m in [(.664,.446,1.293,slate),(.968,.162,1.162,white),
                            (6.138,.173,1.135,white),(6.342,.235,1.344,sand)]:
                box((x,1.052,z),(w,w,h),m,.029)
            post(x,1.052,1.051,6.073,.464,sand,32,.371)
            for j in range(16):
                d=radial_bank(j)
                cyl(V((x,1.052,1.23))+d*.453,V((x,1.052,5.86))+d*.37,.035,white,8)
            for z,r in [(1.086,.512),(1.211,.482),(5.864,.421),(5.996,.504)]:
                tor((x,1.052,z),(0,0,1),r,.059,white,32)
        group('Reveals and pilasters')
        for x,w in [(2.865,1.456),(6.652,3.103),(10.823,1.705)]:
            window(s*x,.071,3.694,w,4.463,3 if w>2 else 2,ink)
            for j in range(3):
                box((s*x,.24,2.395+j*.911),(w-.05,.041,.039),brass)
            for z in [1.374,6.028]:
                box((s*x,.163,z),(w+.26,.412,.181),white,.013)
        for x in [1.924,11.847]:
            box((s*x,.128,3.752),(.332,.321,5.471),white,.014)
        for j in range(11):
            box((s*11.851,.304,1.473+j*.459),(.322,.022,.024),sand)
    group('Portal')
    window(0,.124,4.883,3.532,2.179,5,brass)
    doors(.141,.449,3.267,3.201,brass)
    box((0,.679,3.767),(4.093,1.617,.169),ink,.025)
    box((0,1.493,3.786),(4.115,.066,.083),brass,.009)
    for s in [-1,1]:
        cyl((s*1.817,.227,4.978),(s*1.817,1.436,3.832),.018,brass)
        for j in range(2):
            post(s*(1.541+j*.344),1.922,.15,.946,.026,brass)
        pipe([(s*1.541,1.139,1.246),(s*1.541,1.756,1.246),(s*1.541,2.928,.909)],.039,brass)
        post(s*1.541,1.166,.444,1.247,.025,brass)
        post(s*1.541,2.888,.154,.94,.025,brass)
    group('Frieze | bronze lettering')
    box((0,1.194,6.948),(24.075,1.443,.923),ink,.019)
    for z in (6.555,7.345): box((0,1.92,z),(23.98,.044,.046),brass)
    text('M E T R O    R E S E R V E    B A N K',(0,1.943,6.945),.771,brass)
    for s in (-1,1):
        for j in range(3):
            box((s*(8.821+j*.568),1.94,6.948),(.288,.063,.288),brass,.011,rot('Y',pi/4))

def radial_bank(j):
    return V((cos(j*pi/8),sin(j*pi/8),0))

def gas():
    market(-1.37,True)
    group('Forecourt | canopy')
    for z,w,d,h,m in [(4.572,14,8,.393,white),(4.814,14.128,8.149,.387,teal),
                      (5.047,14.177,8.189,.098,orange),(5.15,14.244,8.234,.128,white)]:
        box((0,3.493,z),(w,d,h),m,.046)
    for s in [-1,1]:
        for y in [.568,6.304]:
            box((s*5.635,y,2.23),(.431,.431,4.46),white,.047)
            box((s*5.635,y,.496),(.494,.494,.992),ink,.047)
            for z in (1.203,3.971):
                box((s*5.635,y,z),(.473,.473,.215),teal,.026)
            strip(s*3.519,y,4.369,2.439,led)
    box((0,7.606,4.83),(5.77,.214,.892),teal,.06)
    text('T I D E   /   F U E L',(0,7.729,4.833),.592,white)
    for s in [-1,1]:
        group('Pump islands')
        x=s*3.176
        box((x,3.5,.112),(1.267,4.373,.224),slate,.086)
        for y in (1.688,5.312):
            for u in (-1,1):
                post(x+u*.396,y,.213,.999,.071,orange)
                post(x+u*.396,y,.758,.859,.073,white)
        for i,y in enumerate([2.392,4.608]):
            group('Fuel pump')
            box((x,y,.74),(.84,.734,1.104),teal,.057)
            box((x,y,1.67),(.874,.722,.96),white,.043)
            box((x,y,2.213),(.989,.766,.207),orange,.041)
            for t in [-1,1]:
                box((x,y+.365*t,1.711),(.721,.058,.571),ink,.021)
                box((x,y+.401*t,1.8),(.533,.027,.235),glass,.01)
                for j in range(3):
                    box((x-.194+j*.183,y+.402*t,1.531),(.137,.022,.069),[red,teal,brass][j],.007)
                pipe([(x+.36*t,y,2.124),(x+.653*t,y,2.064),(x+.75*t,y,1.73),
                      (x+.745*t,y,.591),(x+.643*t,y,.421),(x+.536*t,y,.572),(x+.511*t,y,1.409)],.028,rubber)
                box((x+.473*t,y,1.495),(.111,.126,.316),orange,.024,rot('Y',-.287*t))
            text('0'+str((0 if s<0 else 2)+i+1),(x,y+.391,2.219),.187,white)
            text('88.90',(x,y+.429,1.795),.113,led)

build('Bank-front',bank,(.388,-1,.283))
build('Market-front',market,(.412,-1,.322))
build('Gas-station',gas,(.652,-1,.333))

def garage(speed=False):
    group('Bays | painted siding')
    w,h,d=(22,6.2,6) if speed else (15,4.78,9)
    half=w/2
    accent=red if speed else orange
    box((0,-d/2,.07),(w,d,.14),slate,.02)
    box((0,-d+.12,h/2),(w,.24,h),white,.024)
    box((0,-d/2,h-.19),(w+.438,d+.51,.38),slate,.044)
    for s in [-1,1]:
        box((s*(half-.121),-d/2,h/2),(.242,d,h),white,.017)
        for j in range(int(d*4)):
            box((s*(half+.021),-.119-.25*j,h/2),(.047,.038,h-.404),steel)
        for z in [.372,h-.643]:
            box((s*half,-d/2,z),(.091,d,.292),accent)
        for j in range(3):
            strip(s*3.15,-1.035-j*2.14,h-.427,3.791,led)
    group('Fascia')
    box((0,.08,h-.41),(w+.42,.55,.901),ink,.036)
    box((0,.087,h+.086),(w+.621,.625,.114),accent,.022)
    box((0,.14,h-.878),(w+.677,.515,.088),steel,.019)
    text('A P E X   /   S P E E D   S H O P' if speed else 'C R O S S R O A D S    /    S E R V I C E',(0,.371,h-.418),.587,white)
    for s in [-1,1]:
        for i in range(3):
            box((s*(half-.518-i*.303),.371,h-.412),(.139,.054,.618),accent,.01,rot('Y',.347))
    if speed:
        group('Showroom')
        for s in [-1,1]:
            box((s*9,-.15,2.71),(4,.3,5.42),slate,.014)
            window(s*8.998,.051,2.658,3.371,3.699,3,ink,True)
            box((s*9,.16,.547),(3.834,.123,.202),red,.009)
            for i in [-1,1]:
                box((s*9+i*1.85,.105,2.653),(.118,.201,5.281),steel)
            for z in [.517,1.447,2.377]:
                tor((s*8.539,-4.86,z),(0,1,0),.306,.121,rubber,24)
            box((s*6.13,-2.262,2.045),(.312,.41,3.81),accent,.024)
            box((s*6.13,-2.262,.223),(.714,.751,.17),ink,.017)
            box((s*5.306,-2.262,.442),(1.629,.174,.168),steel,.027)
            box((s*6.97,.097,2.29),(.187,.2,4.461),ink)
        for j in range(4):
            box((0,-.017,4.512+j*.204),(14.026,.13,.191),steel,.009)
        window(0,-d+.243,2.584,9.3,3,8,ink)
        return
    for x in [-7.178,0,7.178]:
        box((x,0,1.97),(.6,.539,3.884),ink,.023)
        box((x,.012,.703),(.643,.628,1.307),accent,.019)
        for j in range(4):
            box((x,.34,.375+j*.235),(.601,.024,.087),ink,.007,rot('Y',.24))
    for s in [-1,1]:
        x=3.572*s
        group('Shutter tracks')
        for j in range(3 if s<0 else 11):
            box((x,-.083,3.811-j*.176),(6.554,.165,.167),steel,.009)
        for t in [-1,1]:
            box((x+t*3.227,-.017,1.988),(.105,.22,3.673),chrome)
            box((x+t*2.35,-4.49,.144),(.074,8.67,.008),white)
        text('01' if s<0 else '02',(x,.028,3.625),.446,ink)
        window(x,-d+.24,2.569,5.26,1.84,4,ink)
        group('Roll cabinet')
        box((x,-7.942,.696),(3.6,1.098,1.111),red,.052)
        box((x,-7.942,1.297),(3.68,1.175,.121),ink,.017)
        for j in range(5):
            box((x,-7.366,.368+.174*j),(3.38,.083,.042),steel)
    group('Shop tyres')
    for x in [-6.163,5.994]:
        for i in range(5):
            tor((x,-2.122,.276+i*.266),(0,0,1),.342,.129,rubber,28)
            tor((x,-2.122,.279+i*.266),(0,0,1),.466,.008,slate,28,5)

def wash():
    group('Tunnel | enamel shell')
    box((0,0,.075),(8,13,.15),slate,.026)
    box((0,0,4.623),(8.21,13.252,.346),white,.042)
    box((0,0,4.825),(8.25,13.39,.141),teal,.022)
    for s in [-1,1]:
        box((s*3.771,0,.657),(.437,13,1.252),white,.028)
        box((s*3.771,0,3.914),(.437,13,1.108),white,.028)
        box((s*3.771,0,2.356),(.15,12.864,2.249),glass)
        for j in range(9):
            box((s*3.771,-6.363+1.59*j,2.363),(.515,.182,4.471),teal,.012)
        for z in [.359,1.276,3.47,4.129]:
            box((s*3.775,0,z),(.589,13.175,.14),teal,.01)
        box((s*1.293,0,.187),(.142,12.995,.076),steel,.023)
        for j in range(25):
            box((s*1.293,-6+j*.5,.232),(.176,.129,.055),ink,.009)
        group('Portals')
        box((0,s*6.546,4.29),(8.073,.523,1.059),ink,.064)
        for t in [-1,1]:
            box((t*3.593,s*6.535,2.128),(.813,.615,4.162),ink,.06)
            for z in [.781,1.4,2.019]:
                box((t*3.59,s*6.864,z),(.581,.054,.205),teal,.009,rot('Y',t*.456))
            box((t*3.193,s*6.863,1.972),(.084,.055,3.637),led,.021)
        box((0,s*6.834,3.788),(6.503,.074,.065),led)
        text('S A L T   /   S P R A Y',(0,s*6.819,4.313),.66,white,0 if s>0 else pi)
        group('Wash gantry | drive motors')
        for y in [3.863,-2.911]:
            x=s*2.63
            post(x,y,.163,4.438,.106,steel)
            post(x,y,3.624,4.212,.327,orange)
            for j in range(19):
                post(x,y,.332+j*.168,.493+j*.168,.721,teal if j%5<3 else white,24,.663)
            for j in range(24):
                a=tau*j/24
                for k in range(4):
                    box((x+.716*cos(a),y+.716*sin(a),.768+k*.784),(.073,.088,.741),teal if k%2 else white,0,rot('Z',a+.374))
        group('Spray nozzles')
        for j in range(8):
            cyl((s*3.562,5.712,.47+j*.388),(s*3.299,5.712,.47+j*.388),.053,chrome,8)
    for y in [-4.4,1.531,5.467]:
        strip(0,y,4.386,6.585,led)
    for j in range(26):
        box((-2.525+j*.202,-.532,2.916),(.195,.047,2.684+.159*cos(j)),teal if j%2 else ink,.009)

build('Pit-stop',garage,(.447,-1,.287))
build('Speed-shop-front',lambda:garage(True),(.432,-1,.257))
build('Car-wash',wash,(.765,-1,.332))
