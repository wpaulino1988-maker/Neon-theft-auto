"""The alpha of the ad sheet: how well each bit of paper still sticks. Low near corners, along the
seams between the pasted sheets and where the wind got in. The shader tears what is below its limit."""
import numpy as np
from scipy.ndimage import gaussian_filter, zoom
from PIL import Image
def fbm(h,w,rng,base=5,oct=6,gain=.55):
    o=np.zeros((h,w));a=1;t=0
    for k in range(oct):
        n=rng.random((min(h,base*2**k//2+2),min(w,base*2**k+2))); o+=a*zoom(n,(h/n.shape[0],w/n.shape[1]),order=3,mode='nearest')[:h,:w]; t+=a; a*=gain
    return o/t
def cell(H,W,seed):
    rng=np.random.default_rng(seed); y,x=np.mgrid[0:H,0:W]; u=x/W; v=y/H
    n=fbm(H,W,rng); fine=fbm(H,W,rng,40,4,.6)
    s=.30+(n-.5)*1.5+(fine-.5)*.34
    # corners and edges let go first
    for cx,cy,r,k in [(0,0,.34,.8),(1,0,.42,1.0),(0,1,.30,.7),(1,1,.36,.8)]:
        d=np.hypot((u-cx)*2,(v-cy)); s-=k*np.clip(1-d/(r*(.5+rng.random())),0,1)
    # seams of the 6 by 2 sheets
    su=np.abs(((u*6+.5)%1)-.5)/6*2; sv=np.abs(((v*2+.5)%1)-.5)/2
    seam=np.exp(-(np.minimum(np.where((u*6)%6<.3,9,su),np.where((v<.1)|(v>.9),9,sv))/.012)**2)
    s-=.20*seam*(fbm(H,W,rng,9,3)>.5)
    # strips the wind pulled down
    for _ in range(4):
        c=rng.random(); w0=.01+.03*rng.random(); y0=rng.random()*.7; L=.15+.35*rng.random()
        s-=.5*np.exp(-((u-c+.012*np.sin(v*9+c*20)+(n-.5)*.08)/w0)**2)*np.clip((v-y0)/.04,0,1)*np.clip((y0+L-v)/.1,0,1)
    return np.clip((s+.25)/1.0,0,1), np.clip(seam,0,1)
def sheet(S):
    H,W=S//4,S//2; out=np.zeros((S,S))
    for i in range(8):
        a,_=cell(H//2 if S>2048 else H,W//2 if S>2048 else W,100+i)
        if a.shape!=(H,W): a=zoom(a,(H/a.shape[0],W/a.shape[1]),order=1)[:H,:W]
        out[(i//2)*H:(i//2+1)*H,(i%2)*W:(i%2+1)*W]=a
    return (np.clip(.14+.86*out,.14,1)*255).round().astype('uint8')
if __name__=='__main__':
    for f in ['out/billboard_ads.png','out/billboard_ads_4k.png']:
        im=Image.open(f).convert('RGB'); al=sheet(im.width); Image.merge('RGBA',(*im.split(),Image.fromarray(al))).save(f,optimize=False,compress_level=6)
    Image.fromarray(sheet(2048)).resize((1024,1024)).save('/tmp/wear.png'); a=sheet(2048)/255.; print([round(float((a<t).mean()),3) for t in (.3,.4,.5,.6)])
