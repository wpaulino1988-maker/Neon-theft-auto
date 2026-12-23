#!/usr/bin/env python3
"""Draws core/ui/map/island_map.webp from what dump_map.tscn wrote (needs numpy, scipy, Pillow).
   python3 tools/ui/bake_map.py <folder with map_heights.bin and map_world.json> <out.webp>
The picture holds what never moves: sea, coast, hills, houses. Roads, names and places are drawn
live on top by core/ui/map/island_map.gd, so they are always the game's own."""
import json, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import distance_transform_edt, gaussian_filter, zoom

src, out = sys.argv[1], sys.argv[2]
S, SPAN = 3072, 2400.0
h = np.fromfile(src + '/map_heights.bin', dtype='<f4'); n = int(len(h) ** .5); h = h.reshape(n, n)
h = zoom(h, S / n, order=1)
soft = gaussian_filter(h, 3.2)
land = gaussian_filter(h, 2.0) > 0.25
m = SPAN / S
out_d = distance_transform_edt(~land) * m
in_d = distance_transform_edt(land) * m
gy, gx = np.gradient(gaussian_filter(h, 5.0), m)
shade = np.clip(0.62 + (-gx * 0.62 - gy * 0.78) * 1.25, 0.0, 1.5)
rng = np.random.default_rng(7)
grain = gaussian_filter(rng.standard_normal((S, S)), 1.4) * 0.036
def rgb(*c): return np.array(c, float) / 255
sea_deep, sea_near = rgb(5, 13, 20), rgb(12, 52, 66)
k = np.exp(-out_d / 46.0)[..., None]
sea = sea_deep * (1 - k) + sea_near * k
# the chart's own rings, fading out to sea
for i in range(1, 7):
    ring = np.exp(-((out_d - 17.0 * i ** 1.18) / 1.35) ** 2) * (0.24 * 0.70 ** (i - 1))
    sea += ring[..., None] * rgb(64, 200, 214)
t = np.clip((soft - 1.0) / 26.0, 0, 1)[..., None]
ground = rgb(34, 54, 57) * (1 - t) + rgb(70, 90, 84) * t
sand = np.clip(1 - in_d / 15.0, 0, 1)[..., None] * np.clip(1 - (soft - 1.2) / 2.2, 0, 1)[..., None]
ground = ground * (1 - sand * .75) + rgb(116, 104, 78) * sand * .75
ground *= shade[..., None]
img = np.where(land[..., None], ground, sea) + grain[..., None]
# the coast is a lit tube
edge = np.maximum(out_d, in_d)
cy = rgb(64, 227, 237)
img += np.exp(-(edge / 2.1) ** 2)[..., None] * cy * 0.80 + np.exp(-edge / 9.0)[..., None] * cy * 0.17
img = Image.fromarray((np.clip(img, 0, 1) * 255).astype('uint8'))
# houses, seen from above with the light from the south-west
K = 2
big = img.resize((S * K, S * K), Image.LANCZOS)
sh = Image.new('L', big.size, 0); ds = ImageDraw.Draw(sh); dr = ImageDraw.Draw(big)
def px(x, z): return ((x / SPAN + .5) * S * K, (z / SPAN + .5) * S * K)
boxes = sorted(json.load(open(src + '/map_world.json'))['boxes'], key=lambda b: b[4])
polys = []
for x, y, z, sx, sy, sz, yaw, name in boxes:
    c, s = np.cos(yaw), np.sin(yaw)
    polys.append(([px(x + u * sx / 2 * c + v * sz / 2 * s, z - u * sx / 2 * s + v * sz / 2 * c) for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1))], sy))
for p, sy in polys:
    o = min(sy, 60) / SPAN * S * K * .30
    ds.polygon([(a + o, b - o) for a, b in p], fill=150); ds.polygon(p, fill=150)
big.paste((2, 6, 8), mask=sh.filter(ImageFilter.GaussianBlur(3.0)))
for p, sy in polys:
    f = min(sy, 70) / 70
    dr.polygon(p, fill=tuple(int(a + (b - a) * f) for a, b in zip((66, 88, 90), (150, 172, 168))), outline=(20, 34, 37))
img = big.resize((S, S), Image.LANCZOS)
img.save(out, quality=90, method=6); print('MAP OK', img.size)
