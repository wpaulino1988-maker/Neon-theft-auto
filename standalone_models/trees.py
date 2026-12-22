rand=random.uniform
def radial(a):
    return V((cos(a),sin(a),0))
up=V((0,0,1))

def blade(root,tip,widthvec,fold,m):
    mid=(root+tip)*.5
    mesh([root,mid-widthvec,mid+fold,mid+widthvec,tip],
         [(0,1,2),(0,2,3),(1,4,2),(2,4,3)],m,True)

def palm(curved):
    bark=mat('Palm | weathered bark','866244',.83)
    ridge=mat('Palm | rings','a37c56',.79)
    green=[mat('Palm | '+str(i),c,.67) for i,c in enumerate(['285132','3a673a','578441','749a42','909e45','89743a'])]
    def trunk(t):
        return V((-.115+(.8*t+2.2*t*t if curved else .63*t+.25*t*t),-.035+.16*sin(pi*t),t*(9.5 if curved else 11.27)))
    group('Bark | old leaf scars')
    for i in range(50):
        t=i/50
        p=trunk(t)
        q=trunk(t+.02)
        r=.241+.186*(1-t)**2+.095*math.exp(-23*t)
        pipe([p-up*.012,p.lerp(q,.18),q+up*.012],[r+.009,r+.022,r-.008],bark,14)
        if i:
            tor(p,q-p,r+.006,.014,ridge,14,5)
    c=trunk(1)
    group('Crown shaft')
    sphere(c,(.393,.385,.562),bark)
    for i in range(11):
        d=radial(tau*i/11)
        sphere(c+d*rand(.24,.46)+up*rand(-.4,.021),(.149,.157,.197),green[4 if i%3 else 5],10,6)
    for i in range(25):
        a=2.39996*i+rand(-.13,.13)
        d=radial(a)
        side=radial(a+pi*.5)
        t=i/24
        length=rand(4.012,4.892)*(1-.651*t**3)
        arch=rand(1.63,2.36)
        end=-2.03+5.95*t
        curl=rand(-.6,.6)
        def point(u):
            return c+d*(u*length)+side*(curl*u*u)+up*(.07+arch*sin(u*pi*.862)+end*u-.66*u*u)
        group('Arching stems')
        pipe([point(j/12) for j in range(13)],[.064*(1-j/14) for j in range(13)],green[4 if i>16 else 2],7)
        group('Leaflets | '+('lower' if i<8 else 'middle' if i<17 else 'upper'))
        for s in [-1,1]:
            for j in range(30):
                v=.104+j*.0288+rand(-.004,.004)
                root=point(v)
                w=rand(.72,1.09)*(.205+.685*sin(pi*v)**.77)*(1-.32*t)
                tip=point(v+.088)+side*(s*w)-up*(w*rand(.36,.99))
                m=green[5 if i<2 else random.choice([0,1,1,2,2,3] if i<18 else [2,3,3,4])]
                blade(root,tip,d*(.074-.033*v)+up*.018,up*(.096*w),m)

def woody(p,q,r,bark):
    mid=p.lerp(q,.53)+V((rand(-.12,.12),rand(-.12,.12),rand(.016,.125)))
    pipe([p,mid,q],[r,r*.79,r*.46],bark,8)

def oak_tree():
    bark=mat('Oak | aged bark','674737',.86)
    leaves=[mat('Oak | '+str(i),c,.73) for i,c in enumerate(['224735','2d5731','3e6936','527e37','698c38','809941'])]
    group('Trunk | buttress roots')
    pipe([(0,0,0),(.014,0,.244),(-.023,0,1.72),(.077,.01,2.47),(-.129,.054,3.166),(.154,.038,4.425),(.012,.117,5.43)],
         [.441,.33,.253,.248,.212,.146,.044],bark,14)
    for i in range(8):
        d=radial(i*pi/4)
        cyl(up*.102+d*.153,d*rand(.523,.929)+up*.041,.154,bark,8,.041)
    for i in range(16):
        a=2.4*i
        d=radial(a)
        z=2.19+.171*i
        p=up*z
        q=d*rand(.813,1.348)+up*(z+rand(.59,1.16))
        group('Scaffold limbs')
        woody(p,q,.144-.005*i,bark)
        for j in range(4):
            v=radial(a+rand(-.9,.9))
            tip=q+v*rand(.682,1.489)*(1-i*.039)+up*rand(.229,1.185)
            group('Branches')
            woody(q,tip,.047,bark)
            for k in range(6):
                f=radial(k*pi/3+rand(-.37,.37))
                cluster=tip+f*rand(.282,.741)+up*rand(-.283,.64)
                group('Twigs')
                cyl(tip,cluster,.018,bark,6,.006)
                group('Canopy | '+str(i//4+1))
                for l in range(24):
                    g=radial(rand(0,tau))
                    start=cluster+g*rand(0,.506)+up*rand(-.288,.285)
                    direction=radial(rand(0,tau))
                    end=start+direction*rand(.183,.392)+up*rand(-.235,.145)
                    shade=int(max(0,min(5,rand(-.65,3.89)+(start.z-4)*.64)))
                    blade(start,end,direction.cross(up)*rand(.073,.148)+up*rand(-.065,.065),up*.054,leaves[shade])

def pine():
    bark=mat('Pine | bark','614432',.87)
    greens=[mat('Spruce | '+str(i),c,.78) for i,c in enumerate(['153933','1d4b3e','265749','38684c','457858'])]
    group('Tapering bole')
    post(0,0,0,12.284,.335,bark,14,.034)
    for i in range(18):
        z=1.52+i*.609
        for j in range(7):
            a=tau*j/7+i*.869+rand(-.187,.187)
            d=radial(a)
            side=d.cross(up)
            size=rand(.827,1.118)*(3.411-i*.174)
            base=up*(z+rand(-.21,.21))
            def point(t):
                return base+size*(d*t-up*(.423*t-.292*t**3))
            group('Whorls')
            pipe([point(k/6) for k in range(7)],[.047-.006*k for k in range(7)],bark,6)
            group('Needle sprays | '+str(i//6+1))
            for k in range(12):
                t=k/12
                for s in [-1,1]:
                    p=point(t)
                    q=point(t+.132)+size*(s*side*rand(.17,.354)*(1-.65*t)+up*rand(-.189,.053))
                    for angle in (0,1.05,-1.05):
                        width=(d*cos(angle)+up*sin(angle))*size*rand(.041,.076)
                        blade(p,q+up*(angle*.084),width,up*.055,random.choice(greens[1:] if t>.611 else greens[:4]))
    for j in range(19):
        d=radial(j*2.4)
        p=up*(11.72+j*.034)
        blade(p,p+d*.294+up*.503,d.cross(up)*.079,d*.046,greens[3])

build('Tall-palm',lambda:palm(False),(.29,-1,.462))
build('Curved-palm',lambda:palm(True),(.195,-1,.483))
build('Broadleaf-oak',oak_tree,(.425,-1,.464))
build('Alpine-pine',pine,(.264,-1,.459))
