"""The writing for Knot My Boat: one picture, boat_shop_signs.png, 2048 x 1536.

    python tools/models/make_boat_shop_signs.py <folder with the fonts> assets/textures/boat_shop [knot_my_boat_board.png]
Needs Pillow, numpy and scipy. Fonts (all free: SIL Open Font License, Permanent Marker is Apache 2.0):
tilt-warp, lobster, barlow-condensed 600 and 800, permanent-marker, as <name>-latin-<weight>-normal.ttf.
Alpha: 1 is plain paint, 0.5 is a neon tube (glows at night), never 0. All jokes and marks are our own.
"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy.ndimage import distance_transform_edt as edt, gaussian_filter as blur, zoom

FONTS, OUT = Path(sys.argv[1]), Path(sys.argv[2])
W, H = 2048, 1536
rng = np.random.default_rng(5)
F = {'warp': 'tilt-warp-latin-400', 'lob': 'lobster-latin-400', 'b6': 'barlow-condensed-latin-600', 'b8': 'barlow-condensed-latin-800', 'pen': 'permanent-marker-latin-400'}
font = lambda k, s: ImageFont.truetype(str(FONTS / f'{F[k]}-normal.ttf'), s)
WHITE_RIM = (238, 233, 220)
CREAM, CORAL, MINT, NAVY, YEL = (244, 238, 222), (236, 104, 84), (142, 214, 196), (22, 50, 66), (240, 192, 92)
sheet = np.zeros((H, W, 4), np.float32); sheet[..., 3] = 1
LAYOUT = {'main': (0, 0, 2048, 512), 'notmine': (0, 512, 768, 160), 'bait': (768, 512, 512, 256), 'chalk': (1280, 512, 384, 512),
          'wall': (1664, 512, 384, 384), 'ice': (0, 672, 384, 192), 'hours': (384, 672, 384, 192), 'service': (0, 864, 768, 160), 'open': (768, 768, 512, 128), 'finds': (768, 896, 512, 128), 'steve': (1664, 896, 384, 128)}
LAYOUT.update({'tackle': (0, 1024, 512, 256), 'worms': (512, 1024, 512, 256), 'shrimp': (1024, 1024, 512, 256), 'reel': (1536, 1024, 256, 256), 'spool': (1792, 1024, 256, 256),
               'sinkers': (0, 1280, 512, 256), 'flares': (512, 1280, 512, 256), 'lures': (1024, 1280, 512, 128), 'teeth': (1024, 1408, 512, 128), 'sun': (1536, 1280, 256, 256), 'crackers': (1792, 1280, 256, 256)})
S = 2  # drawn at twice the size


def noise(h, w, sx, sy):
    n = rng.standard_normal((max(2, h // sy + 3), max(2, w // sx + 3))); z = zoom(n, (h / (n.shape[0] - 2), w / (n.shape[1] - 2)), order=3)[:h, :w]
    return z


def boards(h, w, c, rows, wear=.5):
    """Painted boards, laid flat, with grain, gaps and rubbed edges."""
    img = np.ones((h, w, 3), np.float32) * np.array(c, np.float32) / 255
    grain = blur(rng.standard_normal((h, w)), (.7, 26)); grain /= grain.std(); img *= (1 + .035 * grain)[..., None]
    img *= (1 + .05 * noise(h, w, 260, 120))[..., None]
    y = np.arange(h); d = np.full(h, 1e9)
    for k in range(1, rows): d = np.minimum(d, abs(y - k * h / rows))
    gap = np.clip(1 - d / (1.6 * S), 0, 1)[:, None]; edge = np.exp(-d / (7. * S))[:, None]
    bare = np.array((.50, .43, .36)) * (1 + .12 * grain)[..., None]
    chip = np.clip((noise(h, w, 46, 14) + .55 * noise(h, w, 9, 5) + 1.2 * edge - 2.35 + wear * .8) * 3, 0, 1)
    return img, bare, chip, gap


def text_mask(h, w, items):
    im = Image.new('L', (w, h), 0); d = ImageDraw.Draw(im)
    for s, k, size, x, y, anchor, *wide in items:
        f = font(k, int(size * S))
        if wide and f.getlength(s) > wide[0] * S: f = font(k, int(size * S * wide[0] * S / f.getlength(s)))
        d.text((x * S, y * S), s, 255, f, anchor)
    return np.asarray(im, np.float32) / 255


def over(img, c, m): return img * (1 - m[..., None]) + np.array(c, np.float32) / (255 if max(c) > 1 else 1) * m[..., None]


def put(name, img, glow=None):
    x, y, w, h = LAYOUT[name]
    a = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).resize((w, h), Image.LANCZOS); sheet[y:y + h, x:x + w, :3] = np.asarray(a, np.float32) / 255
    if glow is not None:
        g = np.asarray(Image.fromarray((np.clip(glow, 0, 1) * 255).astype(np.uint8)).resize((w, h), Image.LANCZOS), np.float32) / 255; sheet[y:y + h, x:x + w, 3] = 1 - .5 * g


def finish(img, bare, chip, gap, art_chip=1.):
    img = img * (1 - chip[..., None] * art_chip) + bare * chip[..., None] * art_chip
    return img * (1 - .8 * gap[..., None])


def rope_fill(mask, across):
    """Fills letters as if they were coiled out of rope: strands lie aslant along each stroke's edge."""
    d = edt(mask > .5); gy, gx = np.gradient(blur(d, 3)); h, w = mask.shape; yy, xx = np.mgrid[:h, :w]; n = np.hypot(gx, gy) + 1e-3
    band = d / across; k = np.floor(band); r = band - k                       # rope lies in rows, edge inwards
    prof = np.sqrt(np.clip(1 - (2 * r - 1) ** 2, 0, 1)); tx, ty = -gy / n, gx / n
    along = np.where(np.abs(tx) > np.abs(ty), xx, yy) * np.where(np.abs(tx) > np.abs(ty), np.sign(tx), np.sign(ty))
    strand = .5 + .5 * np.cos(2 * np.pi * (along / (across * .95) + 1.1 * (r - .5) * (1 - 2 * (k % 2))))
    lit = np.clip(.55 + .45 * (-(gx + 1.2 * gy) / n) * (1 - 2 * r), .2, 1.1)
    fib = blur(rng.standard_normal((h, w)), (1.2, 1.2)); fib /= fib.std()
    return np.array((.90, .75, .52)) * ((.30 + .70 * prof) * (.52 + .50 * strand ** .6) * lit * (1 + .05 * fib) * 1.55)[..., None]


def main_sign():
    x, y, w, h = LAYOUT['main']; w, h = w * S, h * S; img, bare, chip, gap = boards(h, w, NAVY, 4, .38)
    # band and border
    yy, xx = np.mgrid[:h, :w]; e = np.minimum(np.minimum(xx, w - xx), np.minimum(yy, h - yy)) / S
    img = over(img, CREAM, ((e > 13) & (e < 21)).astype(np.float32))
    k = text_mask(h, w, [('KNOT', 'warp', 300, 96, 336, 'ls')]); m = text_mask(h, w, [('MY BOAT', 'warp', 262, 890, 326, 'ls')])
    # fat letters: grow KNOT so it reads as rope
    kd = edt(k < .5); kf = np.clip(9 * S - kd, 0, 1); shadow = lambda q, dx, dy: np.roll(np.roll(q, dy * S, 0), dx * S, 1)
    img = over(img, (6, 20, 28), blur(shadow(kf, 6, 8), 3 * S) * .85); img = over(img, (6, 20, 28), shadow(m, 6, 7) * .9)
    img = over(img, CORAL, m); inner = np.clip(edt(m > .5) / S - 5, 0, 1); img = over(img, (246, 138, 112), inner * np.clip(1.2 - yy / (h * .62), 0, 1) * .55)
    # coral stripe wave under the words
    wave = (np.abs(yy - (374 * S + 7 * S * np.sin(xx / (31. * S)))) < 5.5 * S) & (xx > 96 * S) & (xx < w - 96 * S)
    img = over(img, MINT, wave.astype(np.float32))
    t = text_mask(h, w, [('BAIT, TACKLE, NO QUESTIONS ASKED', 'b8', 82, 1024, 474, 'ms')]); img = over(img, CREAM, t)
    img = finish(img, bare, chip, gap, .8); rf = rope_fill(kf, 20 * S); img = img * (1 - kf[..., None]) + rf * kf[..., None]
    # the rope goes on from the K and the T, tied round the border
    tube_im = Image.new('L', (w, h), 0); d = ImageDraw.Draw(tube_im)
    # neon: a tube round MY BOAT and along the wave
    do = edt(m < .5) / S; tube = np.clip(3.4 - np.abs(do - 11), 0, 1); wv = np.clip(3.2 - np.abs(yy - (374 * S + 7 * S * np.sin(xx / (31. * S)))) / S, 0, 1) * ((xx > 96 * S) & (xx < w - 96 * S))
    ko = edt(kf < .5) / S; ktube = np.clip(3.4 - np.abs(ko - 9), 0, 1)
    img = over(img, (255, 214, 196), tube); img = over(img, (206, 255, 240), wv); img = over(img, (255, 232, 176), ktube)
    glow = np.maximum(np.maximum(tube, wv), ktube)
    put('main', img, glow)


def small(name, bg, rows, items, colours, wear=.45, extra=None):
    x, y, w, h = LAYOUT[name]; w, h = w * S, h * S; img, bare, chip, gap = boards(h, w, bg, rows, wear); yy, xx = np.mgrid[:h, :w]
    e = np.minimum(np.minimum(xx, w - xx), np.minimum(yy, h - yy)) / S
    if colours.get('border'): img = over(img, colours['border'], ((e > 7) & (e < 12)).astype(np.float32))
    for it, c in zip(items, colours['text']): img = over(img, c, text_mask(h, w, [it]))
    if extra is not None: img = extra(img, w, h)
    put(name, finish(img, bare, chip, gap))


def fish(img, w, h, cx, cy, L, c, eye=(20, 30, 36)):
    im = Image.new('L', (w, h), 0); d = ImageDraw.Draw(im); L *= S; cx *= S; cy *= S
    P = [(cx + L * .5 * np.cos(a), cy + L * .2 * np.sin(a) * (1 + .15 * np.cos(a))) for a in np.linspace(0, 2 * np.pi, 60)]; d.polygon(P, 255)
    d.polygon([(cx - L * .42, cy), (cx - L * .72, cy - L * .2), (cx - L * .62, cy), (cx - L * .72, cy + L * .2)], 255); d.polygon([(cx - L * .1, cy - L * .17), (cx + L * .12, cy - L * .32), (cx + L * .2, cy - L * .15)], 255)
    img = over(img, c, np.asarray(im, np.float32) / 255); im = Image.new('L', (w, h), 0); d = ImageDraw.Draw(im); r = L * .025
    d.ellipse((cx + L * .3 - r, cy - L * .05 - r, cx + L * .3 + r, cy - L * .05 + r), 255); d.arc((cx + L * .3, cy - L * .02, cx + L * .5, cy + L * .12), 100, 200, 255, int(L * .015))
    return over(img, eye, np.asarray(im, np.float32) / 255)


main_sign()
small('notmine', CREAM, 1, [('NOT MY BOAT EITHER', 'b8', 104, 384, 116, 'ms', 700)], {'text': [NAVY]}, .7)
small('bait', YEL, 3, [('LIVE BAIT', 'b8', 128, 256, 126, 'ms', 440), ('mostly', 'pen', 54, 372, 204, 'ms')], {'text': [NAVY, CORAL], 'border': NAVY}, .5, lambda i, w, h: fish(i, w, h, 170, 186, 170, NAVY, YEL))
small('ice', (196, 226, 236), 1, [('ICE', 'b8', 150, 192, 146, 'ms')], {'text': [(34, 92, 140)], 'border': (34, 92, 140)}, .1)
small('hours', CREAM, 2, [('OPEN 8 TO 10', 'b8', 66, 192, 82, 'ms'), ("NOT HERE? I'M FISHING.", 'pen', 27, 192, 142, 'ms')], {'text': [NAVY, CORAL], 'border': NAVY}, .4)
small('service', CORAL, 1, [('BOATS FIXED', 'b8', 104, 206, 112, 'ms', 316), ('BOATS FOUND', 'b8', 104, 562, 112, 'ms', 316)], {'text': [CREAM, CREAM], 'border': CREAM}, .45)
small('open', (236, 246, 246), 1, [('BAIT. NOT LUNCH.', 'b8', 76, 256, 90, 'ms', 440)], {'text': [CORAL]}, -.6)
small('finds', NAVY, 1, [('LOST IT? I FOUND IT.', 'b8', 70, 256, 86, 'ms', 440)], {'text': [CREAM], 'border': CREAM}, .4)
small('steve', CREAM, 1, [('JUST STEVE', 'b8', 80, 192, 90, 'ms', 330)], {'text': [NAVY], 'border': CORAL}, .2)
small('wall', NAVY, 4, [('THINGS', 'b8', 104, 192, 116, 'ms'), ("WE DON'T", 'b8', 88, 192, 206, 'ms'), ('ASK ABOUT', 'b8', 82, 192, 290, 'ms')], {'text': [CREAM, CORAL, CREAM], 'border': CREAM}, .4)


def chalk():
    x, y, w, h = LAYOUT['chalk']; w, h = w * S, h * S; img = np.ones((h, w, 3), np.float32) * np.array((.075, .10, .095)); smear = np.clip(noise(h, w, 170, 60) * .5 + .4, 0, 1); img += .05 * smear[..., None]
    rows = [('TODAY', 74, 192, 92, CREAM, 'ms'), ('shrimp', 46, 40, 172, MINT, 'ls'), ('fresh', 46, 344, 172, CREAM, 'rs'), ('squid', 46, 40, 236, MINT, 'ls'), ('fresh', 46, 344, 236, CREAM, 'rs'),
            ('worms', 46, 40, 300, MINT, 'ls'), ('maybe', 46, 344, 300, CREAM, 'rs'), ('advice', 46, 40, 364, MINT, 'ls'), ('free', 46, 344, 364, CREAM, 'rs'), ('questions', 46, 40, 428, MINT, 'ls'), ('no', 50, 344, 428, CORAL, 'rs')]
    dust = np.clip(.78 + .3 * noise(h, w, 5, 5) + .2 * rng.standard_normal((h, w)), .25, 1)
    for s, z, px, py, c, a in rows: img = over(img, c, text_mask(h, w, [(s, 'pen', z, px, py, a)]) * dust)
    im = Image.new('L', (w, h), 0); d = ImageDraw.Draw(im); d.line([(60 * S, 108 * S), (326 * S, 104 * S)], 255, 4 * S); d.line([(236 * S, 446 * S), (352 * S, 440 * S)], 0, 1)
    put('chalk', over(img, CORAL, np.asarray(im, np.float32) / 255 * dust))


def tag(name, bg, items, colours, shapes=()):
    """A printed label: flat colour, bands and shapes, then the words. shapes: (kind, box in label pixels, colour)."""
    x, y, w, h = LAYOUT[name]; im = Image.new('RGB', (w * S, h * S), bg); d = ImageDraw.Draw(im)
    for kind, box, c in shapes: getattr(d, kind)([v * S for v in box], fill=c)
    img = np.asarray(im, np.float32) / 255
    for it, c in zip(items, colours): img = over(img, c, text_mask(h * S, w * S, [it]))
    return img


def swim(img, name, cx, cy, L, c): return fish(img, LAYOUT[name][2] * S, LAYOUT[name][3] * S, cx, cy, L, c)


TEAL, RED, SAND = (26, 104, 108), (206, 58, 48), (250, 226, 164)
put('tackle', tag('tackle', CREAM, [('HOOK, LINE', 'b8', 104, 256, 104, 'ms', 460), ('& TINKER', 'lob', 92, 256, 184, 'ms', 460), ('holds everything but your tongue', 'b6', 34, 256, 232, 'ms', 460)], [NAVY, CORAL, NAVY], [('rectangle', (0, 0, 512, 16), CORAL), ('rectangle', (0, 194, 512, 200), CORAL)]))
put('worms', swim(tag('worms', TEAL, [('WORMS', 'b8', 142, 256, 146, 'ms', 330), ('probably', 'pen', 52, 256, 212, 'ms')], [CREAM, YEL], [('rectangle', (0, 0, 512, 14), YEL), ('rectangle', (0, 242, 512, 256), YEL)]), 'worms', 452, 84, 70, YEL))
put('shrimp', swim(tag('shrimp', CORAL, [('BAIT', 'b8', 116, 256, 104, 'ms', 360), ('EXPECTATIONS', 'b8', 78, 256, 174, 'ms', 400), ('live shrimp. lower yours.', 'b6', 38, 256, 224, 'ms', 420)], [CREAM, CREAM, NAVY], [('rectangle', (0, 0, 512, 12), CREAM)]), 'shrimp', 84, 78, 84, CREAM))
put('reel', tag('reel', NAVY, [('REEL', 'b8', 100, 128, 98, 'ms', 226), ('PROBLEMS', 'b8', 66, 128, 156, 'ms', 226), ('now with handle', 'b6', 30, 128, 222, 'ms', 226)], [YEL, CREAM, NAVY], [('rectangle', (0, 186, 256, 256), YEL)]))
put('spool', tag('spool', WHITE_RIM, [('KNOT', 'b8', 78, 128, 104, 'ms', 180), ('AGAIN', 'b8', 62, 128, 158, 'ms', 170), ('12 LB', 'b6', 36, 128, 200, 'ms')], [CREAM, YEL, CREAM], [('ellipse', (6, 6, 250, 250), NAVY)]))
put('sinkers', tag('sinkers', (44, 48, 54), [('SINK OR SINK', 'b8', 104, 256, 124, 'ms', 440), ('lead weights. they know one thing.', 'b6', 36, 256, 196, 'ms', 440)], [CREAM, YEL], [('rectangle', (0, 0, 512, 22), YEL), ('rectangle', (0, 234, 512, 256), YEL)]))
put('flares', tag('flares', RED, [('LAST RESORT', 'b8', 112, 256, 120, 'ms', 460), ('FLARES. TRY SHOUTING FIRST.', 'b8', 44, 256, 204, 'ms', 460)], [CREAM, RED], [('rectangle', (0, 154, 512, 226), CREAM)]))
put('lures', tag('lures', NAVY, [("LURES. YOU'RE IN HERE, AREN'T YOU?", 'b8', 50, 256, 80, 'ms', 470)], [CREAM], [('rectangle', (0, 0, 512, 8), CORAL), ('rectangle', (0, 120, 512, 128), CORAL)]))
put('teeth', tag('teeth', CREAM, [('TEETH. ASK FIRST.', 'pen', 56, 256, 84, 'ms', 460)], [NAVY]))
put('sun', tag('sun', SAND, [('SPF', 'b8', 84, 128, 128, 'ms'), ('NO', 'b8', 96, 128, 206, 'ms'), ("it won't help", 'b6', 30, 128, 242, 'ms')], [CREAM, RED, NAVY], [('ellipse', (58, 26, 198, 166), CORAL)]))
put('crackers', swim(tag('crackers', YEL, [('FISH-ISH', 'lob', 74, 128, 92, 'ms', 226), ('CRACKERS', 'b8', 44, 128, 206, 'ms', 220), ('no fish were asked', 'b6', 27, 128, 238, 'ms', 220)], [RED, NAVY, NAVY], [('rectangle', (0, 0, 256, 18), RED)]), 'crackers', 134, 134, 96, CORAL))


chalk()
if len(sys.argv) > 3:  # the counter board from the Signs work, knot_my_boat_board.png
    x, y, w, h = LAYOUT['wall']; sheet[y:y + h, x:x + w, :3] = np.asarray(Image.open(sys.argv[3]).convert('RGB').resize((w, h), Image.LANCZOS), np.float32) / 255
OUT.mkdir(parents=True, exist_ok=True); Image.fromarray((np.clip(sheet, 0, 1) * 255).round().astype(np.uint8), 'RGBA').save(OUT / 'boat_shop_signs.png', optimize=True)
print('boat_shop_signs.png', (OUT / 'boat_shop_signs.png').stat().st_size >> 10, 'KB')
