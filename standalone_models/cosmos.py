"""Waterfall, island support, stars and splash, in metres."""
def star(p,r,m):
    pts=[p+V((0,0,r*1.71)),p+V((0,0,-r*1.71)),p+V((r,0,0)),p+V((-r,0,0)),p+V((0,r,0)),p+V((0,-r,0))]
    mesh(pts,[(k,i,j) for k in (0,1) for i,j in [(2,4),(4,3),(3,5),(5,2)]],m)

def stars():
    group('Cold stars | drift volume')
    colors=[mat('Sirius','bdf6ff',.2,0,1.5),mat('Ember','ffe2ac',.2,0,1.5),mat('Nebula','81b5ff',.2,0,1.5)]
    for i in range(925):
        p=V((random.uniform(-135,135),random.uniform(-78,78),random.uniform(-99,99)))
        r=random.uniform(.119,.683)
        m=random.choice(colors)
        if i%21==0:
            for k in range(3):
                axis=V((k==0,k==1,k==2))
                cyl(p-axis*3,p+axis*3,.154,m,4)
            r=1.127
        star(p,r,m)

def falls():
    group('Ocean | curved ten-degree section')
    colors=[mat('Marine '+str(i),s,.215,.23,.14) for i,s in enumerate(
        ['0b436e','0e6290','128ab0','22a9bd','68d6dc','baf4fc'])]
    foam=mat('Foam','d4ffff',.45,0,.463)
    def pt(u,d,h):
        a=radians(10)*(u-.5)
        return V(((1200+d)*sin(a),(1200+d)*cos(a)-1200,h))
    def surface(u,t):
        phase=tau*u
        noise=sin(13*phase+.4*t)+.61*cos(27*phase-t)+.55*sin(32*phase+t*.8)
        if t<0:
            return pt(u,t*131,noise*.37*(t+1))
        if t<1:
            return pt(u,14*sin(t*pi/2)+noise*t,14*(cos(t*pi/2)-1)+noise*.37)
        f=t-1
        return pt(u,14+f*14+noise*(1+f*1.5),-14-185*f+f*(23*sin(phase*7)+16*sin(phase*17)))
    levels=[-1,-.53,-.22,-.1,0,.18,.37,.59,.81,1,1.158,1.359,1.613,1.83,2]
    steps=120
    for i in range(steps):
        u=i/steps
        shade=random.choice([0,1,1,2,2,3])
        for j,(a,b) in enumerate(zip(levels,levels[1:])):
            v=(i+1)/steps
            m=colors[0 if j<4 else min(5,shade+2) if j<8 else shade]
            mesh([surface(u,a),surface(v,a),surface(v,b),surface(u,b)],[(0,1,2,3)],m,True)
    group('Spindrift | whitecaps')
    for i in range(158):
        u=random.uniform(.01,.99)
        t=random.uniform(-.2,.15)
        pts=[surface(u,t+j*.03)+V((0,0,.43)) for j in range(5)]
        pipe(pts,[.014,.263,.409,.321,.046],colors[4+i%2],5)
    for i in range(153):
        u=random.uniform(.012,.988)
        start=random.uniform(.29,1.367)
        end=random.uniform(1.63,2.102)
        pts=[surface(u,start+(end-start)*j/12)+V((0,1.4+.9*sin(j*.45+i),.47)) for j in range(13)]
        w=random.uniform(.138,.852)
        pipe(pts,[w*(.041+sin(pi*j/12)**.6) for j in range(13)],random.choice([colors[3],colors[4],foam]),5)
        for j in range(4):
            p=pts[-1]+V((random.uniform(-1,1),random.uniform(0,3),random.uniform(-17,1)))
            star(p,random.uniform(.18,1.291),foam)
    for i in range(95):
        p=surface((i+.5)/95,.213)+V((0,0,.425))
        sphere(p,(random.uniform(.957,2.377),1.734,random.uniform(1,2.214)),foam,7,4)

def foundation():
    group('Island | underside')
    rock=[mat('Basalt '+str(i),c,.623,.217) for i,c in enumerate(['17344c','245575','316e7b','334669'])]
    light=mat('Deposits','79efff',.247,.3,1.36)
    n=96
    heights=[(0,1070),(-33,1070),(-94,971),(-148,747),(-203,418),(-238,218)]
    for i in range(n):
        a=i*tau/n
        d=V((cos(a),sin(a),0))
        p=V((0,0,-33))+d*random.uniform(761,984)
        cyl(p,p-d*random.uniform(14,207)-V((0,0,random.uniform(33,163))),random.uniform(37,78),random.choice(rock),6,4)
    link([[(r*cos(j*tau/n),r*sin(j*tau/n),z) for j in range(n)] for z,r in heights],rock[0],smooth=False)
    for z,r in [(-33,1054),(-94,970),(-147,747),(-193,487)]:
        tor((0,0,z),(0,0,1),r,5,light,72,5)
    post(0,0,-251,-228,225,brass,48)
    post(0,0,-257,-251,223,light,48)

def splash():
    group('Impact | concentric ripples')
    sea=mat('Blue water','2498d6',.162,.327,.16)
    ice=mat('White water','95f6ff',.182,.157,.611)
    for i in range(3):
        tor((0,0,.024),(0,0,1),1.1+i*.474,.031,ice,62,5)
    group('Crown | suspended droplets')
    for i in range(54):
        a=i*tau/54
        d=V((sin(a),cos(a),0))
        h=random.uniform(.419,1.446)
        p=random.uniform(.69,1.123)
        pts=[d*(p+.549*t*t)+V((0,0,h*t)) for t in [0,.24,.5,.75,1]]
        pipe(pts,[.176,.143,.101,.059,.013],ice if i%3==0 else sea,7)
        for j in range(3):
            v=pts[-1]+d*random.uniform(.044,.57)+V((0,0,random.uniform(.061,.627)))
            r=random.uniform(.018,.067)
            sphere(v,(r,r,r*1.671),ice,7,4)
    for j in range(26):
        d=V((cos(tau*j/26),sin(tau*j/26),0))
        sphere(d*.917+V((0,0,.159)),(.21,.235,.175),ice,9,5)

build('Waterfall-sector',falls,(.384,-1,.553))
build('Island-support',foundation,(.184,-1,-.533))
build('Starfield',stars,(.061,-1,.164))
build('Jetty-splash',splash,(.461,-1,.573))
