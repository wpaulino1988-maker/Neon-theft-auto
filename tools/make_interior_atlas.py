#!/usr/bin/env python3
"""Paints assets/textures/buildings/interior_atlas.png: the rooms behind every tower window.

Four small offices, ray traced from plain boxes and ellipsoids (no photos, no downloads, all our own).
Layout as shaders/building_glass.gdshader reads it: a row per room, columns floor, ceiling, side wall,
back wall, each seen straight on with the furniture that stands before it.

    python3 tools/make_interior_atlas.py <out.png> [pixels per tile, 512] [light samples, 12] [processes]

Needs only numpy.
"""
import struct
import sys
import zlib
from multiprocessing import Pool

import numpy as np

W, H, D = 2.8, 3.4, 3.6  # a room is one window wide, one storey high
rng = np.random.default_rng(7)


def noise(u, v, seed=0):
    """Smooth value noise, 0..1."""
    iu, iv = np.floor(u).astype(np.int64), np.floor(v).astype(np.int64)
    fu, fv = u - iu, v - iv
    fu, fv = fu * fu * (3 - 2 * fu), fv * fv * (3 - 2 * fv)

    def h(a, b):
        n = (a * 374761393 + b * 668265263 + seed * 1274126177) & 0xFFFFFFFF
        n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
        return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0
    return (h(iu, iv) * (1 - fu) + h(iu + 1, iv) * fu) * (1 - fv) + (h(iu, iv + 1) * (1 - fu) + h(iu + 1, iv + 1) * fu) * fv


def pick(i, seed):
    return noise(np.asarray(i, float) + 0.0, np.full(np.shape(i), 0.0), seed)


# ---- surfaces: (point, normal) -> colour in light, 0..1. a, b: the two axes along the face.
def axes(p, n):
    k = np.argmax(np.abs(n), axis=1)
    a = np.where(k == 0, p[:, 2], p[:, 0])
    b = np.where(k == 1, p[:, 2], p[:, 1])
    return a, b


def flat(c, grain=0.03, scale=9.0):
    c = np.array(c, float)

    def f(p, n):
        a, b = axes(p, n)
        return c * (1 - grain + 2 * grain * noise(a * scale, b * scale, 3))[:, None]
    return f


def wood(c, along=0, width=0.14):
    c = np.array(c, float)

    def f(p, n):
        a, b = axes(p, n)
        if along:
            a, b = b, a
        plank = np.floor(b / width)
        grain = noise(a * 2.2 + plank * 7.3, b * 60.0, 5) * 0.6 + noise(a * 9.0, b * 140.0, 6) * 0.4
        seam = np.abs(b / width - plank - 0.5) > 0.485
        return c * ((0.78 + 0.22 * pick(plank, 8)) * (0.80 + 0.34 * grain) * np.where(seam, 0.55, 1.0))[:, None]
    return f


def carpet(c1, c2, tile=0.5):
    c1, c2 = np.array(c1, float), np.array(c2, float)

    def f(p, n):
        a, b = axes(p, n)
        i, j = np.floor(a / tile), np.floor(b / tile)
        t = noise(i * 1.7 + 0.3, j * 2.9 + 0.7, 11)[:, None] * 0.5 + 0.35 * noise(a * 40, b * 6, 12)[:, None]
        return (c1 * (1 - t) + c2 * t) * (0.90 + 0.2 * noise(a * 90, b * 90, 13))[:, None]
    return f


def tiles(c, size=0.6, seam=0.010, dots=True):
    c = np.array(c, float)

    def f(p, n):
        a, b = axes(p, n)
        fa, fb = np.abs(a / size - np.round(a / size)) * size, np.abs(b / size - np.round(b / size)) * size
        k = np.where(np.minimum(fa, fb) < seam, 0.62, 1.0)
        if dots:
            k = k * np.where(noise(a * 55, b * 55, 21) > 0.80, 0.90, 1.0)
        return c * k[:, None]
    return f


def books(p, n):
    """A shelf's worth of spines, new books on every board."""
    row = np.floor(p[:, 1] / 0.36)
    y = p[:, 1] / 0.36 - row
    along = np.where(np.abs(n[:, 0]) > 0.5, p[:, 2], p[:, 0])
    x = along * 24 + row * 13.7
    i = np.floor(x + 0.35 * noise(x, row, 31))
    tall = 0.56 + 0.32 * pick(i, 33)
    hue, val = pick(i, 34), pick(i, 35)
    pal = np.array([[.38, .10, .07], [.09, .16, .27], [.12, .22, .14], [.50, .40, .24], [.62, .58, .48], [.10, .09, .09], [.45, .24, .10]])
    c = pal[np.minimum((hue * 7).astype(int), 6)] * (0.7 + 0.6 * val)[:, None]
    c = np.where((np.abs(y - tall * 0.72) < 0.02)[:, None], c * 1.7, c)
    gap = np.abs(x - np.round(x)) < 0.05
    c = np.where((y > tall)[:, None] | gap[:, None], np.array([.035, .025, .018]), c)
    return np.where((y > 0.93)[:, None], np.array([.20, .11, .06]), c)


def screen(kind):
    def f(p, n):
        a, b = axes(p, n)
        c = np.tile(np.array([.10, .16, .24]), (len(a), 1))
        if kind == 'chart':
            bar = np.floor(a / 0.10)
            c = np.where(((a / 0.10 - bar < 0.65) & (b < 1.32 + 0.52 * pick(bar, 41)) & (b > 1.30))[:, None], np.array([.25, .75, .90]), np.array([.07, .10, .17]))
            c = np.where((b > 1.93)[:, None] & (noise(a * 40, np.floor(b * 30), 42) > .5)[:, None], np.array([.8, .85, .9]), c)
        else:
            line = np.floor(b / 0.022)
            c = np.where(((noise(a * 34, line * 3.1, 43) > .52) & (b / 0.022 - line < .55))[:, None], np.array([.70, .82, .95]), np.array([.12, .20, .32]))
        return c
    return f


def notes(p, n):
    """A pinboard with papers."""
    a, b = axes(p, n)
    i, j = np.floor(a / 0.19), np.floor(b / 0.24)
    fa, fb = a / 0.19 - i, b / 0.24 - j
    on = (fa > .12) & (fa < .88) & (fb > .10) & (fb < .90) & (noise(i * 3.3, j * 5.1, 51) > .35)
    pal = np.array([[.80, .78, .72], [.85, .70, .25], [.75, .80, .82], [.80, .45, .40]])
    c = pal[np.minimum((noise(i * 7.7, j * 2.2, 52) * 4).astype(int), 3)]
    c = c * np.where((np.floor(fb * 9) % 2 == 0) & (fa > .2) & (fa < .8), .72, 1.0)[:, None]
    return np.where(on[:, None], c, np.array([.34, .24, .14]))


def painting(c1, c2):
    c1, c2 = np.array(c1, float), np.array(c2, float)

    def f(p, n):
        a, b = axes(p, n)
        t = noise(a * 3.1 + 2 * noise(a * 5, b * 5, 61), b * 4.0, 62)[:, None]
        return c1 * (1 - t) + c2 * t
    return f


def brick(c):
    c = np.array(c, float)

    def f(p, n):
        a, b = axes(p, n)
        r = np.floor(b / 0.075)
        x = a / 0.22 + 0.5 * (r % 2)
        i = np.floor(x)
        seam = (np.abs(x - np.round(x)) < .03) | (np.abs(b / 0.075 - np.round(b / 0.075)) < .08)
        return c * (np.where(seam, .82, 1.0) * (0.88 + 0.2 * noise(i * 3.1, r * 1.7, 71)))[:, None]
    return f


# ---- things in a room
class Thing:
    def __init__(s, kind, lo, hi, col, glow=0.0):
        s.kind, s.glow = kind, glow
        s.lo, s.hi = np.array(lo, float), np.array(hi, float)
        s.col = col if callable(col) else flat(col)

    def hit(s, o, d):
        """Distance along each ray and the normal there."""
        n = np.zeros_like(o)
        if s.kind == 'box':
            with np.errstate(divide='ignore', invalid='ignore'):
                t0, t1 = (s.lo - o) / d, (s.hi - o) / d
            near, far = np.nan_to_num(np.minimum(t0, t1), nan=-1e9), np.nan_to_num(np.maximum(t0, t1), nan=1e9)
            k = np.argmax(near, axis=1)
            t, out = near[np.arange(len(o)), k], far.min(axis=1)
            n[np.arange(len(o)), k] = -np.sign(d[np.arange(len(o)), k])
            return np.where((t < out) & (t > 1e-4), t, np.inf), n
        c, r = (s.lo + s.hi) / 2, (s.hi - s.lo) / 2
        p, q = (o - c) / r, d / r
        a, b, e = (q * q).sum(1), (p * q).sum(1), (p * p).sum(1) - 1
        disc = b * b - a * e
        t = np.where(disc > 0, (-b - np.sqrt(np.maximum(disc, 0))) / a, np.inf)
        t = np.where(t > 1e-4, t, np.inf)
        at = np.where(np.isfinite(t), t, 0.0)
        n = (p + q * at[:, None]) / r
        return t, n / np.linalg.norm(n, axis=1, keepdims=True)


def box(x0, y0, z0, x1, y1, z1, col, glow=0.0):
    return Thing('box', (x0, y0, z0), (x1, y1, z1), col, glow)


def ball(x, y, z, rx, ry, rz, col, glow=0.0):
    return Thing('ball', (x - rx, y - ry, z - rz), (x + rx, y + ry, z + rz), col, glow)


def person(x, z, skin, shirt, hair, sit=False):
    """z: from the window (0) to the back wall (D)."""
    y = 0.42 if sit else 0.86
    out = [ball(x, y + 0.40, z, .20, .36, .13, shirt), ball(x, y + 0.92, z, .095, .125, .11, skin), ball(x, y + 0.97, z + .025, .105, .115, .115, hair),
           ball(x - .21, y + .36, z - .04, .055, .27, .07, shirt), ball(x + .21, y + .36, z - .04, .055, .27, .07, shirt), ball(x, y + .72, z, .05, .10, .05, skin)]
    if not sit:
        out += [ball(x - .09, .44, z, .085, .47, .09, (.06, .07, .10)), ball(x + .09, .44, z, .085, .47, .09, (.06, .07, .10))]
    return out


def chair(x, z, c=(.05, .05, .06)):
    return [box(x - .23, .42, z - .22, x + .23, .50, z + .22, c), box(x - .21, .55, z + .18, x + .21, 1.02, z + .23, c), box(x - .03, .06, z - .03, x + .03, .42, z + .03, (.3, .3, .32)),
            box(x - .24, .04, z - .03, x + .24, .08, z + .03, (.12, .12, .13)), box(x - .03, .04, z - .24, x + .03, .08, z + .24, (.12, .12, .13))]


def desk(x0, x1, z0, z1, top=(.55, .42, .28), leg=(.12, .12, .13), h=.74):
    return [box(x0, h - .04, z0, x1, h, z1, wood(top)), box(x0 + .03, 0, z0 + .05, x0 + .08, h - .04, z1 - .05, leg), box(x1 - .08, 0, z0 + .05, x1 - .03, h - .04, z1 - .05, leg)]


def monitor(x, z, w=.52, h=.74):
    return [box(x - w / 2, h + .14, z, x + w / 2, h + .48, z + .03, (.03, .03, .035)), box(x - w / 2 + .012, h + .152, z - .004, x + w / 2 - .012, h + .468, z, screen('text'), 0.55), box(x - .02, h, z, x + .02, h + .16, z + .03, (.2, .2, .2))]


def plant(x, z, s=1.0, green=(.07, .20, .06)):
    out = [box(x - .13 * s, 0, z - .13 * s, x + .13 * s, .28 * s, z + .13 * s, (.50, .48, .44))]
    for i in range(11):
        a = i * 2.4
        out.append(ball(x + np.cos(a) * .15 * s, (.50 + .062 * i) * s, z + np.sin(a) * .13 * s, .12 * s, .10 * s, .11 * s, (green[0] * (1 + .4 * (i % 3)), green[1] * (1 + .2 * (i % 2)), green[2])))
    return out


def lights(spots, size, z_top=H, glow=6.0, col=(1, .97, .90)):
    return [box(x - size[0] / 2, z_top - .03, z - size[1] / 2, x + size[0] / 2, z_top + .02, z + size[1] / 2, flat(col, 0.0), glow) for x, z in spots]


TAN, BROWN, DARK, PALE = (.46, .28, .17), (.27, .145, .085), (.115, .062, .040), (.60, .42, .32)


def rooms():
    white = (.74, .73, .70)
    # 1: an open office late in the day
    a = dict(floor=carpet((.17, .17, .18), (.27, .26, .25)), ceil=tiles((.80, .80, .78)), side=flat((.70, .69, .66)), back=flat(white),
             lamps=[(.7, .9), (.7, 2.4), (2.1, .9), (2.1, 2.4)], lamp=(.56, .56), warm=(1.0, .96, .88),
             things=desk(.35, 2.45, 2.75, 3.4) + monitor(.95, 3.15) + monitor(1.75, 3.15) + chair(1.35, 2.35) + person(1.35, 2.42, BROWN, (.55, .57, .60), (.02, .018, .016), True)
             + [box(1.95, 1.25, D - .03, 2.65, 2.35, D, notes), box(.15, 1.55, D - .03, .72, 2.35, D, painting((.70, .72, .70), (.18, .32, .38))), box(2.15, .74, 2.9, 2.32, .92, 3.1, (.78, .76, .72))]
             + [box(0, 0, 1.5, .42, 1.05, 3.0, (.60, .60, .58)), box(0, 1.35, .7, .03, 2.45, 2.2, (.90, .91, .92)), box(.03, 1.75, .9, .034, 1.80, 1.7, (.08, .16, .5)), box(.03, 1.95, .9, .034, 1.99, 1.4, (.6, .12, .10)), box(.05, 1.05, 1.7, .32, 1.30, 2.1, books)] + plant(.35, .55, 1.25))
    # 2: a law office in dark wood
    b = dict(floor=wood((.26, .135, .065), 1), ceil=tiles((.60, .54, .45), .93, .05, False), side=wood((.30, .16, .08), 1, .30), back=wood((.27, .14, .07), 1, .30),
             lamps=[(.7, 1.0), (2.1, 1.0), (.7, 2.6), (2.1, 2.6)], lamp=(.16, .16), warm=(1.0, .80, .52), power=8.0,
             things=[box(.10, .10, D - .32, 1.95, 2.62, D, books), box(.04, 0, D - .34, .10, 2.72, D, wood((.24, .12, .06), 1)), box(1.95, 0, D - .34, 2.01, 2.72, D, wood((.24, .12, .06), 1)), box(.04, 2.62, D - .36, 2.01, 2.74, D, wood((.24, .12, .06)))]
             + desk(.45, 2.35, 2.05, 2.75, (.30, .15, .07), (.22, .11, .05), .76) + [box(.50, .05, 2.10, 2.30, .72, 2.14, wood((.28, .14, .07)))] + chair(1.4, 2.95, (.10, .035, .025)) + person(1.4, 2.98, TAN, (.05, .06, .09), (.07, .045, .03), True)
             + [box(1.93, .76, 2.35, 2.07, .79, 2.45, (.45, .33, .12)), box(1.99, .79, 2.39, 2.01, 1.08, 2.41, (.45, .33, .12)), box(1.84, 1.06, 2.33, 2.16, 1.17, 2.47, (.05, .32, .14), 1.4), box(2.18, 1.35, D - .04, 2.68, 2.15, D, painting((.42, .32, .18), (.10, .16, .16)))]
             + [box(0, 1.30, .8, .04, 2.20, 1.5, painting((.50, .45, .32), (.12, .20, .28))), box(0, 1.30, 1.9, .04, 2.20, 2.6, painting((.45, .20, .12), (.10, .09, .10))), box(0, .0, .9, .50, .45, 2.5, (.20, .06, .04)), box(0, .45, .9, .14, .90, 2.5, (.20, .06, .04)), box(.3, -.01, .3, 2.5, .012, 1.9, carpet((.30, .07, .06), (.16, .05, .08), .22))])
    # 3: a meeting that runs over
    c = dict(floor=carpet((.10, .13, .17), (.17, .20, .24), .6), ceil=flat((.78, .78, .77), .01), side=flat((.44, .52, .55)), back=flat((.30, .36, .40)),
             lamps=[(1.4, .8), (1.4, 1.8), (1.4, 2.8)], lamp=(1.9, .13), warm=(.95, .98, 1.0),
             things=[box(.55, 1.25, D - .06, 2.25, 2.25, D - .02, (.02, .02, .025)), box(.58, 1.28, D - .064, 2.22, 2.22, D - .06, screen('chart'), 0.9)] + desk(.75, 2.05, 1.0, 2.9, (.62, .60, .56), (.2, .2, .21), .73)
             + chair(.45, 2.2, (.42, .20, .08)) + chair(2.35, 1.5, (.42, .20, .08)) + person(.48, 2.2, DARK, (.62, .60, .55), (.015, .013, .012), True) + person(2.32, 2.0, PALE, (.12, .22, .28), (.22, .11, .04), True) + person(2.45, 3.15, BROWN, (.45, .09, .10), (.02, .015, .012))
             + [box(1.15, .73, 1.7, 1.45, .75, 1.95, (.75, .76, .78)), box(1.55, .73, 2.2, 1.62, .85, 2.27, (.8, .8, .78)), box(0, .9, .25, .012, 1.7, 3.3, (.80, .86, .88)), box(0, 0, 1.70, .05, H, 1.76, (.10, .10, .11)), box(0, 2.35, .0, .04, 2.41, D, (.10, .10, .11))])
    # 4: the coffee kitchen of a design studio
    e = dict(floor=wood((.42, .30, .19), 0, .18), ceil=flat((.36, .36, .35), .10, 3.0), side=brick((.66, .63, .58)), back=tiles((.62, .68, .66), .15, .006, False),
             lamps=[(.7, 2.5), (1.4, 2.5), (2.1, 2.5), (1.4, 1.0)], lamp=(.24, .24), warm=(1.0, .86, .64), hang=.75, power=8.0,
             things=[box(0, 0, D - .62, 2.15, .90, D, (.10, .20, .20)), box(0, .90, D - .64, 2.15, .94, D, (.72, .70, .66)), box(2.17, 0, D - .66, 2.8, 2.05, D, (.62, .63, .64)), box(2.22, .95, D - .68, 2.25, 1.70, D - .66, (.25, .25, .26)), box(.05, 1.62, D - .28, 2.1, 1.66, D, wood((.45, .30, .17))), box(.05, 2.02, D - .28, 2.1, 2.06, D, wood((.45, .30, .17)))]
             + [ball(.2 + .17 * i, 1.72, D - .15, .055, .065, .055, col) for i, col in enumerate([(.7, .68, .62), (.7, .68, .62), (.55, .16, .10), (.12, .28, .30), (.7, .68, .62), (.62, .45, .12), (.7, .68, .62)])] + [box(1.45, 1.66, D - .2, 2.0, 1.95, D - .02, books), box(.35, .94, D - .45, .68, 1.33, D - .15, (.05, .05, .055)), box(.42, 1.12, D - .46, .60, 1.16, D - .45, (.9, .25, .1), 1.5)]
             + person(1.55, 2.55, DARK, (.70, .52, .16), (.015, .012, .010)) + desk(.6, 1.35, 1.2, 1.9, (.50, .33, .18), (.1, .1, .1), .92) + [box(0, 1.2, .8, .03, 2.3, 1.55, painting((.80, .32, .22), (.12, .25, .42))), box(0, 1.2, 1.8, .03, 2.3, 2.55, painting((.85, .70, .25), (.10, .35, .32)))] + plant(.32, .45, 1.35)
             + [box(.0, H - .42, .5, 2.8, H - .14, .78, (.48, .49, .50)), box(2.2, H - .30, 0, 2.38, H - .12, D, (.40, .41, .42))])
    return [a, b, c, e]


def trace(room, o, d, samples):
    """Colour seen along parallel rays: lamps with soft shadows, light from all round with soft corners."""
    top = H - room.get('hang', 0.0)
    lamps = lights(room['lamps'], room['lamp'], top, 3.2, room['warm'])
    walls = [box(-.2, -.2, -.2, W + .2, 0, D + .2, room['floor']), box(-.2, H, -.2, W + .2, H + .2, D + .2, room['ceil']), box(-.2, 0, -.2, 0, H, D + .2, room['side']), box(W, 0, -.2, W + .2, H, D + .2, room['side']), box(-.2, 0, D, W + .2, H, D + .2, room['back'])]
    solid = room['things'] + (lamps if 'hang' in room else [])
    allof = walls + room['things'] + lamps
    best, n, who = np.full(len(o), np.inf), np.zeros_like(o), np.full(len(o), -1)
    for i, th in enumerate(allof):
        t, m = th.hit(o, d)
        near = t < best
        best, who = np.where(near, t, best), np.where(near, i, who)
        n[near] = m[near]
    p = o + d * np.minimum(best, 99)[:, None]
    base, glow = np.zeros_like(o), np.zeros(len(o))
    for i, th in enumerate(allof):
        at = who == i
        if at.any():
            base[at], glow[at] = th.col(p[at], n[at]), th.glow
    def blocked(a, v, far):
        b = np.zeros(len(a), bool)
        for th in solid:
            t, _ = th.hit(a, v)
            b |= t < far
        return b
    q = p + n * 2e-3
    light = np.zeros_like(o)
    warm = np.array(room['warm'], float)
    for x, z in room['lamps']:
        for _ in range(max(1, samples // len(room['lamps']))):
            at = np.stack([x + (rng.random(len(o)) - .5) * room['lamp'][0], np.full(len(o), top - .04), z + (rng.random(len(o)) - .5) * room['lamp'][1]], 1)
            v = at - q
            r = np.linalg.norm(v, axis=1)
            v = v / r[:, None]
            e = np.maximum((v * n).sum(1), 0) * np.maximum(v[:, 1], 0.05) / np.maximum(r * r, .10)
            light += (np.where(blocked(q, v, r - .08), 0.0, e) * room.get('power', 6.5) / samples)[:, None] * warm
    soft = np.zeros(len(o))
    for _ in range(samples):
        v = rng.normal(size=o.shape)
        v /= np.linalg.norm(v, axis=1, keepdims=True)
        v = v + n
        v /= np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-6)
        shut = blocked(q, v, .9)
        end = q + v * .5
        inside = (end > 0).all(1) & (end[:, 0] < W) & (end[:, 1] < H) & (end[:, 2] < D)
        soft += np.where(shut, .25, np.where(inside, 1.0, .72)) / samples
    light += (soft * .42)[:, None] * (warm * .7 + .3)
    return np.where(glow[:, None] > 0, base * np.maximum(glow, .001)[:, None], base * light)


def face(room, col, size, samples):
    """One tile. u to the right and v down, as the shader reads them."""
    g = (np.arange(size) + .5) / size
    u, v = [x.ravel() for x in np.meshgrid(g, g)]
    out = np.zeros((size * size, 3))
    for _ in range(2):  # two looks a pixel: calm edges
        a, b = u + (rng.random(len(u)) - .5) / size, v + (rng.random(len(u)) - .5) / size
        one = np.ones_like(a)
        if col == 0:    # floor: x across, v = depth; seen from knee height, so tables stay standing things
            o, d = np.stack([a * W, one * .40, b * D], 1), np.tile([1e-7, -1.0, 1e-7], (len(a), 1))
        elif col == 1:  # ceiling: x across, v = depth
            o, d = np.stack([a * W, one * (H - .9), b * D], 1), np.tile([1e-7, 1.0, 1e-7], (len(a), 1))
        elif col == 2:  # side wall: u = depth
            o, d = np.stack([one * .95, (1 - b) * H, a * D], 1), np.tile([-1.0, 1e-7, 1e-7], (len(a), 1))
        else:           # back wall: x across
            o, d = np.stack([a * W, (1 - b) * H, one * .9], 1), np.tile([1e-7, 1e-7, 1.0], (len(a), 1))
        out += trace(room, o, d, samples) / 2
    return out.reshape(size, size, 3)


def film(c):
    c = np.maximum(c, 0) * 1.05
    c = c * (1 + c / 6.0) / (1 + c * .55)
    return np.where(c <= .0031308, c * 12.92, 1.055 * np.maximum(c, 1e-6) ** (1 / 2.4) - .055)


def save(path, img):
    px = (np.clip(img, 0, 1) * 255 + rng.random(img.shape)).clip(0, 255).astype(np.uint8)
    h, w = px.shape[:2]
    raw = b''.join(b'\0' + px[y].tobytes() for y in range(h))
    part = lambda k, b: struct.pack('>I', len(b)) + k + b + struct.pack('>I', zlib.crc32(k + b))
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + part(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) + part(b'IDAT', zlib.compress(raw, 9)) + part(b'IEND', b''))


def one(job):
    global rng
    r, c, size, samples = job
    rng = np.random.default_rng(100 + r * 4 + c)
    return r, c, film(face(rooms()[r], c, size, samples))


def main():
    size, samples = int(sys.argv[2]) if len(sys.argv) > 2 else 512, int(sys.argv[3]) if len(sys.argv) > 3 else 12
    sheet = np.zeros((4 * size, 4 * size, 3))
    with Pool(int(sys.argv[4]) if len(sys.argv) > 4 else None) as pool:
        for r, c, tile in pool.imap_unordered(one, [(r, c, size, samples) for r in range(4) for c in range(4)]):
            sheet[r * size:(r + 1) * size, c * size:(c + 1) * size] = tile
            print('room', r + 1, 'face', c + 1, flush=True)
    save(sys.argv[1], sheet)


if __name__ == '__main__':
    main()
