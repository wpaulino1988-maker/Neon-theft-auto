import subprocess
from PIL import Image
r=subprocess.run(["node","shot.mjs","ads.html","ads_4k.png","2048","2048","2"],capture_output=True,text=True); print(r.stdout[-400:],r.stderr[-300:])
im=Image.open('ads_4k.png').convert('RGB'); im.save('out/billboard_ads_4k.png',optimize=True); im.resize((2048,2048),Image.LANCZOS).save('out/billboard_ads.png',optimize=True); print(im.size)
