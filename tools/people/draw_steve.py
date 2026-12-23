# Draws what Just Steve wears (run once here, the PNGs go into Git): vest.png, just_steve.png, knot_cap.png, braid.png
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import numpy as np, math
F = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"; r = np.random.default_rng(5)
# --- vest: u goes round the body (front opening in the middle of the picture), v from hem to shoulder
W, H = 2048, 1024; base = np.array([150, 136, 100], np.float32)
n = r.normal(0, 1, (H, W)); weave = (np.indices((H, W)).sum(0) % 4 < 2) * 4.0 + n * 4
big = np.asarray(Image.fromarray((r.random((8, 16)) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC), np.float32) / 255 - .5
im = Image.fromarray(np.clip(base + weave[..., None] + big[..., None] * 26, 0, 255).astype(np.uint8)); d = ImageDraw.Draw(im, "RGBA")
X = lambda u: int(u * W); Y = lambda v: int((1 - v) * H)
dark, light = (58, 50, 34, 200), (205, 192, 152, 150)
def stitch(p, q):
    L = math.dist(p, q); k = int(L / 13)
    for i in range(k):
        a, b = (i + .15) / k, (i + .7) / k; d.line([(p[0] + (q[0] - p[0]) * a, p[1] + (q[1] - p[1]) * a), (p[0] + (q[0] - p[0]) * b, p[1] + (q[1] - p[1]) * b)], fill=light, width=2)
def pocket(u0, v0, u1, v1, flap=.3, zip_=False):
    x0, x1, y0, y1 = X(u0), X(u1), Y(v1), Y(v0)
    for k in range(9, 0, -1):
        d.rectangle((x0 - k, y0 + k // 2, x1 + k, y1 + k + 4), outline=(40, 34, 22, 16), width=1)
    d.rectangle((x0, y0, x1, y1), fill=(160, 146, 108, 120), outline=dark, width=3); fy = int(y0 + (y1 - y0) * flap)
    d.rectangle((x0 - 4, y0 - 4, x1 + 4, fy), fill=(142, 128, 92, 210), outline=dark, width=3)
    for k in range(8):
        d.line((x0 - 4, fy + k, x1 + 4, fy + k), fill=(30, 26, 16, 90 - k * 11))
    for a, b in (((x0 + 7, y1 - 7), (x1 - 7, y1 - 7)), ((x0 + 7, fy + 8), (x0 + 7, y1 - 7)), ((x1 - 7, fy + 8), (x1 - 7, y1 - 7)), ((x0 + 4, fy - 7), (x1 - 4, fy - 7))):
        stitch(a, b)
    c = (x0 + x1) // 2; d.ellipse((c - 9, fy - 26, c + 9, fy - 8), fill=(70, 60, 40, 255), outline=(30, 26, 18, 255), width=2)
for s in (1, -1):
    m = lambda u: .5 + s * u
    a, b = sorted((m(.045), m(.155))); pocket(a, .07, b, .40, .30)
    a, b = sorted((m(.050), m(.105))); pocket(a, .47, b, .66, .34)
    a, b = sorted((m(.112), m(.158))); pocket(a, .47, b, .66, .34)
    stitch((X(m(.180)), Y(0)), (X(m(.180)), Y(1)))
    d.line((X(m(.165)), Y(.44), X(m(.03)), Y(.44)), fill=dark, width=3); d.line((X(m(.36)), Y(.80), X(.5 + s * .5), Y(.80)), fill=dark, width=4); stitch((X(m(.36)), Y(.785)), (X(.5 + s * .5) - s, Y(.785)))
d.line((0, Y(.03), W, Y(.03)), fill=dark, width=3); stitch((0, Y(.045)), (W, Y(.045)))
for u, v, c in ((.402, .735, (196, 52, 40)), (.418, .755, (238, 196, 60)), (.433, .73, (60, 150, 120)), (.446, .757, (232, 232, 226))): # her flies, on a patch of fleece
    x, y = X(u), Y(v); d.ellipse((x - 13, y - 5, x + 13, y + 5), fill=c + (255,), outline=(30, 26, 20, 255)); [d.line((x - 10, y, x - 24, y + k), fill=c + (210,), width=2) for k in (-9, -4, 1, 6)]; d.arc((x + 6, y - 4, x + 22, y + 13), -60, 170, fill=(60, 60, 64, 255), width=2)
im.resize((1024, 512), Image.LANCZOS).save("vest.png")
# --- name tag
S = 4; t = Image.new("RGB", (384 * S, 128 * S), (22, 44, 78)); d = ImageDraw.Draw(t); d.rounded_rectangle((7 * S, 7 * S, 377 * S, 121 * S), 10 * S, fill=(244, 241, 230))
f = ImageFont.truetype(F, 66 * S); b = d.textbbox((0, 0), "Just Steve", font=f); d.text(((384 * S - b[2] - b[0]) / 2, (128 * S - b[3] - b[1]) / 2), "Just Steve", font=f, fill=(20, 30, 52)); t.resize((384, 128), Image.LANCZOS).save("just_steve.png")
# --- patch on the cap
c = Image.new("RGB", (256 * S, 64 * S), (92, 122, 138)); d = ImageDraw.Draw(c); d.rounded_rectangle((4 * S, 4 * S, 252 * S, 60 * S), 16 * S, fill=(236, 226, 200), outline=(180, 70, 50), width=5 * S)
f = ImageFont.truetype(F, 31 * S); b = d.textbbox((0, 0), "KNOT MY BOAT", font=f); d.text(((256 * S - b[2] - b[0]) / 2, (64 * S - b[3] - b[1]) / 2), "KNOT MY BOAT", font=f, fill=(30, 62, 84))
c.resize((256, 64), Image.LANCZOS).save("knot_cap.png")
# --- grey strands for the braid
h, w = 256, 256; s = np.zeros((h, w)); 
for _ in range(900):
    x = r.random() * w; a = r.normal(0, 1); wob = r.random() * 6; y = np.arange(h); xs = (x + np.sin(y / h * math.pi * 2 + wob) * 4).astype(int) % w; s[y, xs] += a
s = np.asarray(Image.fromarray(np.clip(s * 22 + 128, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(.7)), np.float32) / 255 - .5
b = np.clip(np.array([168, 166, 160]) + s[..., None] * 125, 0, 255).astype(np.uint8); b[10:20] = b[10:20] * .3 + np.array([196, 74, 40]) * .7
Image.fromarray(b).save("braid.png")
