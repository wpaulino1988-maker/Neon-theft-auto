"""What stands inside the garages and the pawn shop: one mesh per shop, one shared picture, all made here.

    python3 tools/blender/make_shop_fittings.py <game folder> [--no-pictures]   (with the bpy package)

Writes assets/props_world/shop_fittings.glb: garage (both speed shops), service_bay, pawn_shop, corner_store, corner_market. Each has
two materials at most: the things, and what glows (lamps, screens). Metres, Y up, in the shop's own
coordinates with y = 0 on its floor. core/world/shop_fittings.gd puts them in and makes them solid.
Corner colour: paint times baked shade (linear). Uses the shape kit of make_city_bits.py.
"""
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_city_bits as kit  # noqa: E402
import shop_fittings_skin as skin  # noqa: E402

kit.skin = skin
V, Piece = kit.V, kit.Piece
PI = math.pi


def lin(r, g, b):
    return tuple(((c / 255.0) / 12.92 if c < 11 else (((c / 255.0) + 0.055) / 1.055) ** 2.4) for c in (r, g, b))


WHITE = (1.0, 1.0, 1.0)
RED, BLUE, YELLOW, GREEN, ORANGE = lin(186, 30, 26), lin(26, 78, 150), lin(236, 176, 30), lin(36, 104, 64), lin(222, 98, 24)
CREAM, GREY, BLACK, BROWN, TEAL = lin(232, 222, 200), lin(120, 124, 128), lin(28, 29, 31), lin(116, 70, 38), lin(28, 122, 126)


class Thing(Piece):
    def __init__(self, name="thing", budget=0, ground=None, wall=False):
        super().__init__(name, budget, wall=wall, ground=ground)
        self.tint = WHITE

    def colour(self, c):
        self.tint = c
        return self

    def box(self, *a, **k):
        super().box(*a, **k)
        return self

    def bar(self, *a, **k):
        super().bar(*a, **k)
        return self

    def add(self, other, at=(0, 0, 0), turn=0.0, tip=0.0, roll=0.0, scale=1.0):
        """turn about the upright, tip about x, roll about z (degrees); tip and roll come first."""
        m = Matrix.Translation(V(at)) @ Matrix.Rotation(math.radians(turn), 4, "Y") @ Matrix.Rotation(math.radians(tip), 4, "X") @ Matrix.Rotation(math.radians(roll), 4, "Z") @ Matrix.Scale(scale, 4)
        r = m.to_3x3()
        for pts, nrm, uv, tint, glow, special in other.faces:
            self.faces.append(([m @ p for p in pts], [(r @ n).normalized() for n in nrm], uv, tint, glow, special))
        return self


# ------------------------------------------------------------------ things

def tyre(r=0.33, w=0.21, segs=18):
    t = Thing()
    t.lathe([(r * 0.62, 0.02), (r * 0.70, 0.0), (r * 0.93, 0.012), (r, 0.045)], segs, "rubber")
    t.lathe([(r, 0.045), (r, w - 0.045)], segs, "tread", v=[1.0, 0.0])
    t.lathe([(r, w - 0.045), (r * 0.93, w - 0.012), (r * 0.70, w), (r * 0.62, w - 0.02)], segs, "rubber")
    t.lathe([(r * 0.62, w - 0.02), (r * 0.60, w * 0.5), (r * 0.62, 0.02)], segs, "dark")
    return t


def tyre_stack(n, seed, r=0.33):
    t, rnd = Thing(), random.Random(seed)
    for i in range(n):
        t.add(tyre(r), (rnd.uniform(-0.03, 0.03), 0.212 * i, rnd.uniform(-0.03, 0.03)), rnd.uniform(0, 360))
    return t


def tyre_rack(n, wide):
    """Two rails on the wall with a row of standing tyres; back at z = 0."""
    t = Thing()
    for y in (0.0, 0.95):
        for z in (0.12, 0.46):
            t.colour(ORANGE).bar((-wide / 2, y + 0.06, z), (wide / 2, y + 0.06, z), 0.045, "metal")
        for i in range(n):
            x = -wide / 2 + wide * (i + 0.5) / n
            t.colour(WHITE).add(tyre(0.32, 0.2, 14), (x + 0.1, y + 0.36, 0.30), 0, 0, 90)
    for x in (-wide / 2, 0.0, wide / 2):
        t.colour(ORANGE).box((x - 0.025, 0.0, 0.02), (x + 0.025, 1.75, 0.07), "metal", skip="b")
        for y in (0.0, 0.95):
            t.bar((x, y + 0.03, 0.04), (x, y + 0.03, 0.54), 0.045, "metal")
    return t


def drum(paint, dents=0):
    t = Thing().colour(paint)
    r, pr = 0.29, []
    for y, o in ((0.0, 0.012), (0.03, 0.0), (0.27, 0.0), (0.29, 0.014), (0.31, 0.0), (0.56, 0.0), (0.58, 0.014), (0.60, 0.0), (0.85, 0.0), (0.88, 0.012)):
        pr.append((r + o, y))
    t.lathe(pr, 18, "metal")
    t.lathe([(r + 0.012, 0.88), (r - 0.01, 0.88), (r - 0.012, 0.865), (0.0, 0.865)], 18, "metal")
    t.colour(GREY).lathe([(0.035, 0.865), (0.035, 0.885), (0.0, 0.885)], 8, "steel", centre=(0.16, 0, 0.05))
    return t


def can(paint, r=0.05, h=0.16, make=0, segs=9):
    t = Thing().colour(WHITE)
    t.lathe([(r, 0.0), (r, h - 0.008)], segs, "label", v=[0.98, 0.02], around=0.32)
    for f in t.faces:  # whose make it is
        f[2][:] = [(u + make * 0.32 * skin.BANDS["label"][2] / skin.SIZE, v) for u, v in f[2]]
    t.colour(paint).lathe([(r, h - 0.008), (r * 0.86, h), (0.0, h)] if segs > 6 else [(r, h - 0.008), (0.0, h)], segs, "steel")
    return t


def bottle(paint, h=0.24):
    t = Thing().colour(paint)
    t.box((-0.055, 0.0, -0.035), (0.055, h * 0.72, 0.035), "plastic", skip="tb")
    t.slab([(-0.055, 0.035), (0.055, 0.035), (0.055, -0.035), (-0.055, -0.035)], h * 0.72 - 0.001, h * 0.72, "plastic", bottom=False, sides=False)
    t.colour(BLACK).lathe([(0.018, h * 0.72), (0.018, h), (0.0, h)], 6, "plastic", centre=(0.025, 0, 0))
    return t


def carton(w, h, d, make=None):
    t = Thing().colour(WHITE)
    t.box((-w / 2, 0, -d / 2), (w / 2, h, d / 2), "card", skip="nb" if make is not None else "b")
    if make is not None:
        s = min(1.0, h / 0.48)
        t.quad((-w / 2, 0, d / 2), (w / 2, 0, d / 2), (w / 2, h, d / 2), (-w / 2, h, d / 2), "label", v0=0.5 - s / 2, v1=0.5 + s / 2, u0=make * 0.32)
    return t


def shelves(wide, high, deep, boards, frame=BLUE, goods=None, seed=1):
    """Steel shelving, back at z = 0; goods(thing, x0, x1, y, room, deep, rnd) fills a board."""
    t, rnd = Thing(), random.Random(seed)
    for x in (-wide / 2, wide / 2 - 0.04):
        for z in (0.0, deep - 0.04):
            t.colour(frame).box((x, 0, z), (x + 0.04, high, z + 0.04), "metal", skip="b")
    for i in range(boards):
        y = 0.10 + (high - 0.16) * i / (boards - 1)
        t.colour(GREY).box((-wide / 2, y - 0.03, 0.0), (wide / 2, y, deep), "steel")
        if goods and i < boards - 1:
            goods(t, -wide / 2 + 0.05, wide / 2 - 0.05, y, (high - 0.16) / (boards - 1) - 0.06, deep, rnd)
    return t


def parts(t, x0, x1, y, room, deep, rnd):
    x = x0
    while x < x1 - 0.16:
        kind = rnd.random()
        if kind < 0.62:
            w, h = min(rnd.uniform(0.20, 0.42), x1 - x), min(rnd.uniform(0.16, 0.36), room)
            t.add(carton(w - 0.02, h, deep * rnd.uniform(0.6, 0.85), rnd.randrange(8) if rnd.random() < 0.7 else None), (x + w / 2, y, deep * 0.5), rnd.uniform(-5, 5))
            if h < room - 0.17 and rnd.random() < 0.5:
                t.add(carton(w * 0.7, 0.14, deep * 0.5, rnd.randrange(8)), (x + w / 2, y + h, deep * 0.5), rnd.uniform(-9, 9))
        elif kind < 0.82:
            w = 0.24
            for i in range(2):
                for z in (deep * 0.35, deep * 0.72):
                    t.add(can(GREY, 0.052, min(room, rnd.choice((0.13, 0.17)))), (x + 0.06 + i * 0.11, y, z), rnd.uniform(0, 360))
        else:
            w = 0.26
            for i in range(2):
                t.add(bottle(rnd.choice((RED, YELLOW, BLUE, BLACK)), min(room, 0.26)), (x + 0.07 + i * 0.13, y, deep * 0.7), rnd.uniform(-8, 8))
        x += w + 0.02


def spanner(s):
    t = Thing().colour(WHITE)
    t.box((-0.011 * s, -0.10 * s, 0.0), (0.011 * s, 0.10 * s, 0.010), "steel", skip="f")
    for y in (-0.115 * s, 0.115 * s):
        t.slab([(0.030 * s * math.cos(a), 0.030 * s * math.sin(a)) for a in [i * PI / 4 for i in range(8)]][::-1], 0, 0.012, "steel", bottom=False)
        f = t.faces[-14:]
        t.faces[-14:] = [([V((p.x, y - p.z, p.y)) for p in q[0]], [V((n.x, -n.z, n.y)) for n in q[1]], *q[2:]) for q in f]
    return t


def hand_tool(rnd):
    t, k = Thing(), rnd.randrange(3)
    grip = rnd.choice((RED, YELLOW, BLACK, BLUE))
    if k == 0:  # screwdriver
        t.colour(grip).box((-0.016, 0.06, 0.0), (0.016, 0.17, 0.03), "plastic", skip="f")
        t.colour(WHITE).box((-0.005, -0.12, 0.010), (0.005, 0.06, 0.020), "steel", skip="ft")
    elif k == 1:  # hammer
        t.colour(BROWN).box((-0.014, -0.17, 0.004), (0.014, 0.12, 0.028), "wood", skip="f")
        t.colour(WHITE).box((-0.075, 0.11, 0.0), (0.055, 0.155, 0.04), "steel", skip="f")
    else:  # pliers
        for s in (-1, 1):
            t.colour(grip).bar((s * 0.035, -0.14, 0.012), (s * 0.006, 0.0, 0.012), 0.020, "plastic", h=0.018)
            t.colour(WHITE).bar((s * 0.004, 0.0, 0.012), (s * 0.012, 0.075, 0.012), 0.020, "steel", h=0.016)
    return t


def peg_wall(t, x0, y0, x1, y1, z):
    """Holes stay round: strips no higher than the picture's own band."""
    n = max(1, math.ceil((y1 - y0) / 0.44))
    for i in range(n):
        a, b = y0 + (y1 - y0) * i / n, y0 + (y1 - y0) * (i + 1) / n
        t.quad((x0, a, z), (x1, a, z), (x1, b, z), (x0, b, z), "peg", v0=0.0, v1=min(1.0, (b - a) / 0.43), u0=0.0)
    return t


def pegboard(wide, high, seed):
    """Back at z = 0, foot at y = 0: spanners in order of size, hammers, pliers, a saw, two clamps."""
    t, rnd = Thing(), random.Random(seed)
    peg_wall(t, -wide / 2, 0, wide / 2, high, 0.025)
    for a, b in (((-wide / 2 - 0.03, -0.03), (wide / 2 + 0.03, 0.0)), ((-wide / 2 - 0.03, high), (wide / 2 + 0.03, high + 0.03))):
        t.colour(BROWN).box((a[0], a[1], 0.0), (b[0], b[1], 0.04), "wood", skip="f")
    n = 11
    for i in range(n):
        s = 1.55 - 0.085 * i
        t.add(spanner(s), (-wide / 2 + 0.14 + i * 0.105, high - 0.10 - 0.13 * s, 0.03))
    x = -wide / 2 + 1.42
    while x < wide / 2 - 0.12:
        t.add(hand_tool(rnd), (x, high - 0.28, 0.03), 0, 0, rnd.uniform(-3, 3))
        x += 0.155
    x = -wide / 2 + 0.14
    while x < wide / 2 - 0.62:
        t.add(hand_tool(rnd), (x, 0.24, 0.03), 0, 0, rnd.uniform(-3, 3))
        x += 0.17
    t.colour(ORANGE).box((wide / 2 - 0.50, 0.20, 0.03), (wide / 2 - 0.36, 0.34, 0.055), "plastic", skip="f")  # hand saw
    t.colour(WHITE).quad((wide / 2 - 0.37, 0.21, 0.045), (wide / 2 - 0.08, 0.27, 0.045), (wide / 2 - 0.08, 0.31, 0.045), (wide / 2 - 0.37, 0.33, 0.045), "steel")
    return t


def vice():
    t = Thing().colour(BLUE)
    t.box((-0.09, 0, -0.10), (0.09, 0.035, 0.10), "metal", skip="b")
    t.box((-0.055, 0.035, -0.09), (0.055, 0.10, 0.06), "metal", skip="b")
    t.box((-0.085, 0.10, -0.03), (0.085, 0.17, 0.035), "metal")
    t.box((-0.085, 0.10, 0.075), (0.085, 0.17, 0.125), "metal")
    t.box((-0.035, 0.045, 0.03), (0.035, 0.095, 0.20), "metal")
    t.colour(WHITE).box((-0.085, 0.14, 0.035), (0.085, 0.172, 0.043), "steel")
    t.box((-0.085, 0.14, 0.067), (0.085, 0.172, 0.075), "steel")
    t.bar((0, 0.07, 0.20), (0, 0.07, 0.25), 0.028, "steel")
    t.bar((-0.10, 0.10, 0.245), (0.10, 0.04, 0.245), 0.014, "steel", ends=True)
    return t


def toolbox(paint):
    t = Thing().colour(paint)
    t.box((-0.24, 0, -0.11), (0.24, 0.17, 0.11), "metal", skip="b")
    t.box((-0.245, 0.17, -0.115), (0.245, 0.215, 0.115), "metal")
    t.colour(WHITE).bar((-0.09, 0.25, 0), (0.09, 0.25, 0), 0.02, "steel")
    for x in (-0.09, 0.09):
        t.bar((x, 0.21, 0), (x, 0.25, 0), 0.016, "steel")
        t.box((x * 1.7 - 0.02, 0.13, 0.11), (x * 1.7 + 0.02, 0.19, 0.122), "steel", skip="f")
    return t


def bench(wide, seed):
    """Back at z = 0. A thick old top on steel legs, a full board under it, a vice at the left end."""
    t, rnd = Thing(), random.Random(seed)
    d, h = 0.78, 0.92
    t.colour(WHITE).box((-wide / 2, h - 0.07, 0.0), (wide / 2, h, d), "wood")
    for x in (-wide / 2 + 0.05, 0.0, wide / 2 - 0.11):
        for z in (0.05, d - 0.11):
            t.colour(GREEN).box((x, 0, z), (x + 0.06, h - 0.07, z + 0.06), "metal", skip="tb")
    t.box((-wide / 2 + 0.05, h - 0.17, d - 0.09), (wide / 2 - 0.05, h - 0.07, d - 0.06), "metal", skip="t")
    t.colour(WHITE).box((-wide / 2 + 0.05, 0.22, 0.06), (wide / 2 - 0.05, 0.25, d - 0.08), "wood")
    x = -wide / 2 + 0.3
    while x < wide / 2 - 0.25:
        k = rnd.random()
        if k < 0.4:
            t.add(carton(0.42, rnd.uniform(0.2, 0.36), 0.42, rnd.choice((None, 1, 3, 5))), (x, 0.25, 0.40), rnd.uniform(-8, 8))
        elif k < 0.7:
            t.add(toolbox(rnd.choice((RED, BLUE, GREEN))), (x, 0.25, 0.42), rnd.uniform(-10, 10))
        else:
            for i in range(3):
                t.add(can(GREY, 0.085, 0.2), (x - 0.18 + 0.18 * i, 0.25, 0.38 + 0.08 * (i % 2)), rnd.uniform(0, 360))
        x += 0.55
    t.add(vice(), (-wide / 2 + 0.30, h, d - 0.16))
    t.add(toolbox(RED), (wide / 2 - 0.45, h, 0.26), 6)
    for i in range(4):
        t.add(can(GREY, 0.045, 0.13), (-0.35 + i * 0.115, h, 0.13 + 0.03 * (i % 2)), i * 70)
    t.add(bottle(YELLOW), (0.22, h, 0.15), 10).add(bottle(RED), (0.36, h, 0.17), -12)
    for i, (x, z, a) in enumerate(((-0.55, 0.45, 40), (-0.30, 0.52, 75), (0.10, 0.50, 20))):  # left lying about
        t.add(spanner(1.2 - 0.15 * i), (x, h + 0.001, z), a, -90)
    t.colour(lin(150, 40, 34)).slab([(0.40, 0.62), (0.66, 0.66), (0.72, 0.46), (0.47, 0.40)], h, h + 0.012, "plastic", bottom=False)  # a rag
    return t


def compressor():
    t = Thing().colour(RED)
    r = 0.21
    prof = [(0.0, -0.52), (r * 0.7, -0.50), (r, -0.42), (r, 0.42), (r * 0.7, 0.50), (0.0, 0.52)]
    tank = Thing().colour(RED)
    tank.lathe(prof, 14, "metal")
    t.add(tank, (0, 0.38, 0), 0, 0, 90)
    t.colour(BLACK).box((-0.34, 0.58, -0.14), (0.36, 0.61, 0.14), "metal")
    motor = Thing().colour(GREY)
    motor.lathe([(0.0, -0.16), (0.10, -0.15), (0.11, 0.12), (0.07, 0.17), (0.0, 0.17)], 12, "metal")
    t.add(motor, (-0.14, 0.73, 0), 0, 0, 90)
    t.colour(BLACK).box((0.12, 0.61, -0.09), (0.30, 0.80, 0.09), "metal", skip="b")
    for i in range(4):
        t.box((0.10, 0.80 + i * 0.035, -0.11), (0.32, 0.815 + i * 0.035, 0.11), "steel")
    wheel = Thing()
    wheel.lathe([(0.0, 0.0), (0.06, 0.0), (0.10, 0.01), (0.10, 0.05), (0.06, 0.06), (0.0, 0.06)], 10, "rubber")
    for z in (-0.20, 0.14):
        t.add(wheel, (-0.36, 0.10, z), 0, 90)
    for z in (-0.12, 0.12):
        t.colour(BLACK).bar((0.36, 0.0, z), (0.32, 0.22, z), 0.04, "metal")
        t.bar((0.50, 0.40, z), (0.74, 0.62, z), 0.028, "steel")
    t.bar((0.74, 0.62, -0.13), (0.74, 0.62, 0.13), 0.032, "rubber")
    t.colour(WHITE).lathe([(0.045, 0.0), (0.045, 0.03), (0.0, 0.03)], 8, "steel", centre=(0.05, 0.61, 0.10))
    return t


def jack():
    t = Thing().colour(RED)
    for z in (-0.13, 0.09):
        t.box((-0.36, 0.05, z), (0.28, 0.13, z + 0.04), "metal")
    t.bar((-0.20, 0.11, 0), (0.26, 0.20, 0), 0.11, "metal", h=0.05)
    t.colour(WHITE).lathe([(0.03, 0.20), (0.065, 0.23), (0.065, 0.25), (0.0, 0.25)], 10, "steel", centre=(0.26, 0, 0))
    wheel = Thing().colour(GREY)
    wheel.lathe([(0.0, 0.0), (0.05, 0.0), (0.05, 0.05), (0.0, 0.05)], 8, "steel")
    for x, z in ((-0.32, -0.19), (-0.32, 0.14), (0.24, -0.19), (0.24, 0.14)):
        t.add(wheel, (x, 0.05, z), 0, 90)
    t.colour(BLACK).bar((-0.30, 0.13, 0), (-0.86, 0.82, 0), 0.034, "metal")
    t.bar((-0.86, 0.82, -0.10), (-0.86, 0.82, 0.10), 0.036, "rubber", ends=True)
    return t


def extinguisher():
    t = Thing().colour(RED)
    t.lathe([(0.0, 0.0), (0.075, 0.005), (0.078, 0.36), (0.05, 0.43), (0.022, 0.45), (0.022, 0.48), (0.0, 0.48)], 12, "metal")
    t.colour(CREAM).lathe([(0.0795, 0.12), (0.0795, 0.28)], 8, "label", a0=-1.1, a1=1.1, v=[0.9, 0.1], around=0.5)
    t.colour(BLACK).box((-0.02, 0.47, -0.02), (0.10, 0.50, 0.02), "metal")
    t.bar((0.02, 0.47, 0.03), (0.09, 0.16, 0.06), 0.022, "rubber", sides=4)
    return t


def wall_shelf(wide, seed):
    """One board on two brackets, full of oil and cans; back at z = 0, board at y = 0."""
    t, rnd = Thing(), random.Random(seed)
    t.colour(WHITE).box((-wide / 2, -0.03, 0.0), (wide / 2, 0.0, 0.28), "wood")
    for x in (-wide / 2 + 0.15, wide / 2 - 0.15):
        t.colour(BLACK).bar((x, -0.03, 0.25), (x, -0.24, 0.02), 0.025, "metal")
    x = -wide / 2 + 0.09
    while x < wide / 2 - 0.06:
        if rnd.random() < 0.6:
            t.add(bottle(rnd.choice((RED, YELLOW, BLUE, BLACK, GREEN)), rnd.choice((0.22, 0.27))), (x, 0, 0.15), rnd.uniform(-9, 9))
        else:
            t.add(can(GREY, 0.055, rnd.choice((0.13, 0.18))), (x, 0, 0.15), rnd.uniform(0, 360))
        x += 0.135
    return t


def clock():
    t = Thing().colour(BLACK)
    face = Thing().colour(BLACK)
    face.lathe([(0.20, 0.0), (0.21, 0.02), (0.20, 0.05), (0.185, 0.05)], 16, "plastic")
    face.colour(CREAM).lathe([(0.185, 0.035), (0.0, 0.036)], 16, "plastic")
    t.add(face, (0, 0, 0), 0, 90)
    t.bar((0, 0, 0.045), (0.07, 0.07, 0.045), 0.014, "dark")
    t.bar((0, 0, 0.047), (-0.03, 0.14, 0.047), 0.010, "dark")
    return t


def exhaust(kind):
    """A silencer with its pipe, hung on the wall."""
    t = Thing().colour(WHITE)
    box = Thing().colour(WHITE)
    box.lathe([(0.0, -0.26), (0.06, -0.25), (0.105, -0.21), (0.105, 0.21), (0.06, 0.25), (0.0, 0.26)], 12, "steel")
    t.add(box, (0, 0, 0.13), 0, 0, 90)
    pts = [(-0.25, 0.0), (-0.45, 0.0), (-0.62, 0.08 * kind), (-0.95, 0.08 * kind)]
    for a, b in zip(pts, pts[1:]):
        t.bar((*a, 0.13), (*b, 0.13), 0.055, "steel", sides=6)
    t.bar((0.25, 0.02, 0.13), (0.42, 0.02, 0.13), 0.075, "steel", sides=8)
    return t


def engine_on_stand():
    t = Thing().colour(RED)
    for z in (-0.32, 0.32):  # the stand
        t.bar((-0.45, 0.06, z), (0.50, 0.06, z * 0.6), 0.06, "metal", ends=True)
    t.bar((-0.40, 0.06, -0.32), (-0.40, 0.06, 0.32), 0.06, "metal")
    t.box((-0.44, 0.06, -0.04), (-0.36, 0.92, 0.04), "metal")
    t.colour(GREY).box((-0.36, 0.62, -0.17), (-0.30, 0.92, 0.17), "steel")
    e = Thing().colour(lin(150, 152, 156))
    e.slab([(-0.30, 0.16), (0.30, 0.16), (0.30, -0.16), (-0.30, -0.16)], 0.60, 0.84, "metal")
    e.colour(BLACK).slab([(-0.28, 0.12), (0.24, 0.12), (0.24, -0.12), (-0.28, -0.12)], 0.46, 0.60, "metal", top=False)
    t.add(e)
    for s in (-1, 1):  # two banks leaning out, red covers, four headers each
        b = Thing().colour(lin(168, 170, 174))
        b.box((-0.28, 0.0, -0.085), (0.28, 0.20, 0.085), "metal", skip="b")
        b.colour(ORANGE).box((-0.27, 0.20, -0.075), (0.27, 0.27, 0.075), "metal", skip="b")
        for i in range(4):
            b.colour(BLACK).lathe([(0.016, 0.27), (0.016, 0.30), (0.0, 0.30)], 6, "rubber", centre=(-0.2 + i * 0.133, 0, 0))
        t.add(b, (0, 0.80, s * 0.12), 0, s * 40)
        for i in range(4):
            x = -0.2 + i * 0.133
            t.colour(WHITE).bar((x, 0.88, s * 0.30), (x + 0.02, 0.74, s * 0.38), 0.045, "steel", sides=5)
            t.bar((x + 0.02, 0.74, s * 0.38), (0.26, 0.60, s * 0.36), 0.045, "steel", sides=5)
    t.colour(lin(190, 192, 196)).box((-0.22, 0.98, -0.10), (0.22, 1.06, 0.10), "metal")
    for i in range(4):
        t.colour(WHITE).lathe([(0.035, 1.06), (0.05, 1.15), (0.042, 1.15), (0.03, 1.07)], 8, "steel", centre=(-0.165 + i * 0.11, 0, 0))
    pulley = Thing().colour(BLACK)
    pulley.lathe([(0.0, 0.04), (0.03, 0.04), (0.085, 0.035), (0.075, 0.018), (0.085, 0.0), (0.0, 0.0)], 12, "metal")
    for y, z, s in ((0.62, 0.0, 1.0), (0.82, 0.13, 0.7), (0.84, -0.14, 0.6)):
        t.add(pulley, (0.30, y, z), 0, 0, -90, s)
    return t


def lamp(long=1.5):
    """A strip lamp under the ceiling at y = 0: a tin tray and two glowing tubes."""
    t = Thing().colour(CREAM)
    t.box((-long / 2, -0.06, -0.12), (long / 2, 0.0, 0.12), "plastic", skip="t")
    t.glow = 1.0
    for z in (-0.06, 0.06):
        t.colour((0.92, 0.97, 1.0)).bar((-long / 2 + 0.05, -0.085, z), (long / 2 - 0.05, -0.085, z), 0.035, "plastic", sides=5)
    t.glow = 0.0
    return t


def vending():
    """The cold drinks machine, back at z = 0; its window shines."""
    t = Thing().colour(BLUE)
    w, h, d = 0.55, 1.95, 0.80
    t.box((-w, 0.06, 0.0), (w, h, d - 0.06), "plastic", skip="fnb")
    t.colour(BLACK).box((-w + 0.05, 0.0, 0.05), (w - 0.05, 0.06, d - 0.10), "plastic", skip="fbt")
    t.colour(BLUE)
    for lo, hi in (((-w, 0.06), (-w + 0.07, h)), ((w - 0.30, 0.06), (w, h)), ((-w + 0.07, h - 0.24), (w - 0.30, h)), ((-w + 0.07, 0.06), (w - 0.30, 0.52))):
        t.box((lo[0], lo[1], d - 0.10), (hi[0], hi[1], d), "plastic", skip="f")
    t.colour(BLACK).box((-w + 0.14, 0.18, d), (w - 0.36, 0.40, d + 0.012), "dark", skip="f")
    t.colour(GREY).box((w - 0.24, 1.05, d), (w - 0.06, 1.42, d + 0.015), "steel", skip="f")
    t.glow = 1.0
    t.colour((0.70, 0.90, 1.0)).quad((-w + 0.07, 0.52, d - 0.42), (w - 0.30, 0.52, d - 0.42), (w - 0.30, h - 0.24, d - 0.42), (-w + 0.07, h - 0.24, d - 0.42), "plastic")
    t.colour((1.0, 0.98, 0.9)).quad((-w + 0.10, h - 0.21, d + 0.004), (w - 0.33, h - 0.21, d + 0.004), (w - 0.33, h - 0.04, d + 0.004), (-w + 0.10, h - 0.04, d + 0.004), "label", v0=0.12, v1=0.50, u0=0.0)
    t.glow = 0.0
    for k in range(4):
        y = 0.56 + k * 0.29
        t.colour(GREY).box((-w + 0.07, y - 0.02, d - 0.40), (w - 0.30, y, d - 0.12), "steel", skip="f")
        for i in range(5):
            t.add(can(GREY, 0.055, 0.19, (k * 3 + 1) % 8), (-w + 0.15 + i * 0.147, y, d - 0.22), i * 51 + k * 80)
    return t


def lockers(n):
    t = Thing()
    for i in range(n):
        x = -n * 0.19 + i * 0.38
        t.colour(BLUE if i % 3 else RED).box((x + 0.005, 0.08, 0.0), (x + 0.375, 1.85, 0.45), "metal", skip="f")
        for y in (1.45, 1.52, 1.59):
            t.colour(BLACK).box((x + 0.10, y, 0.45), (x + 0.28, y + 0.018, 0.455), "dark", skip="f")
        t.colour(WHITE).box((x + 0.31, 0.95, 0.45), (x + 0.335, 1.09, 0.475), "steel", skip="f")
    t.colour(BLACK).box((-n * 0.19, 0.0, 0.03), (n * 0.19, 0.08, 0.42), "metal", skip="fbt")
    return t


def paint_lines(x0, z0, x1, z1, w=0.10):
    """A painted bay on the floor."""
    t = Thing().colour(YELLOW)
    y = 0.008
    for a, b in (((x0, z0), (x0 + w, z1)), ((x1 - w, z0), (x1, z1)), ((x0 + w, z0), (x1 - w, z0 + w))):
        t.slab([(a[0], b[1]), (b[0], b[1]), (b[0], a[1]), (a[0], a[1])], 0.0, y, "plastic", bottom=False, sides=False)
    return t


def outline(pts, z0, z1, band, edge=None):
    """A flat shape standing up, facing +z: points (x, y) counter-clockwise."""
    t = Thing()
    c = (sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts))
    n = len(pts)
    for i in range(n):
        a, b = pts[i], pts[(i + 1) % n]
        t.quad((*c, z1), (*a, z1), (*b, z1), (*c, z1), band)
    if edge is not None:
        t.colour(edge)
    for i in range(n):
        a, b = pts[i], pts[(i + 1) % n]
        t.quad((*a, z0), (*b, z0), (*b, z1), (*a, z1), band)
    return t


def guitar(paint, electric):
    """Hung by its head, 1 m long, foot of the body at y = 0."""
    t = Thing()
    if electric:
        half = [(0.0, 0.0), (0.11, 0.015), (0.155, 0.09), (0.125, 0.19), (0.135, 0.27), (0.165, 0.40), (0.115, 0.36), (0.05, 0.30)]
        d = 0.045
    else:
        half = [(0.0, 0.0), (0.12, 0.02), (0.185, 0.11), (0.165, 0.21), (0.115, 0.28), (0.14, 0.38), (0.10, 0.455), (0.03, 0.47)]
        d = 0.09
    pts = half + [(-x, y) for x, y in half[1:]][::-1]
    if electric:
        pts = [(x, y - (0.05 if x < -0.12 and y > 0.35 else 0.0)) for x, y in pts]
    body = Thing()
    body.colour(paint)
    b = outline(pts, 0.0, d, "wood" if not electric else "plastic", None)
    t.faces += [(q[0], q[1], q[2], paint, q[4], q[5]) for q in b.faces]
    if electric:
        t.colour(CREAM).box((-0.05, 0.10, d), (0.06, 0.27, d + 0.004), "plastic", skip="f")
        for y in (0.13, 0.22):
            t.colour(BLACK).box((-0.035, y, d), (0.035, y + 0.025, d + 0.012), "metal", skip="f")
    else:
        t.colour(BLACK).box((-0.045, 0.265, d), (0.045, 0.345, d + 0.002), "dark", skip="f")
        t.colour(BROWN).box((-0.06, 0.12, d), (0.06, 0.145, d + 0.012), "wood", skip="f")
    t.colour(lin(70, 44, 26)).box((-0.024, 0.30, d - 0.012), (0.024, 0.88, d + 0.014), "wood")
    t.colour(BLACK if electric else BROWN).box((-0.04, 0.88, d - 0.012), (0.04, 1.03, d + 0.006), "wood")
    t.colour(WHITE).box((-0.055, 0.90, d - 0.004), (0.055, 0.915, d + 0.002), "steel").box((-0.055, 0.98, d - 0.004), (0.055, 0.995, d + 0.002), "steel")
    return t


def flat_tv(w, on=None):
    t, h = Thing().colour(BLACK), w * 0.57
    t.box((-w / 2, 0, 0.0), (w / 2, h, 0.05), "plastic", skip="f")
    if on is None:
        t.colour(lin(16, 19, 24)).quad((-w / 2 + 0.02, 0.03, 0.052), (w / 2 - 0.02, 0.03, 0.052), (w / 2 - 0.02, h - 0.02, 0.052), (-w / 2 + 0.02, h - 0.02, 0.052), "plastic")
    else:
        t.glow = 1.0
        x0, x1, y0, y1 = -w / 2 + 0.02, w / 2 - 0.02, 0.03, h - 0.02
        sky = ((0.02, 0.10, 0.20), (0.03, 0.16, 0.26), (0.95, 0.42, 0.10), (0.85, 0.16, 0.22), (0.42, 0.06, 0.34), (0.14, 0.04, 0.32))
        if on:
            sky = ((0.10, 0.30, 0.06), (0.14, 0.38, 0.08), (0.30, 0.55, 0.75), (0.24, 0.48, 0.78), (0.18, 0.40, 0.80), (0.12, 0.32, 0.78))
        for i, c in enumerate(sky):
            a, b = y0 + (y1 - y0) * i / 6, y0 + (y1 - y0) * (i + 1) / 6
            t.colour(c).quad((x0, a, 0.052), (x1, a, 0.052), (x1, b, 0.052), (x0, b, 0.052), "plastic")
        m, r = y0 + (y1 - y0) / 3, (y1 - y0) * 0.36
        for i in range(8):  # a sun going down
            a, b = PI * i / 8, PI * (i + 1) / 8
            t.colour((1.0, 0.80, 0.25) if not on else (1.0, 0.95, 0.80)).face([(0, m, 0.054), (r * math.cos(a), m + r * math.sin(a), 0.054), (r * math.cos(b), m + r * math.sin(b), 0.054)], [t.uv("plastic", 0.1, 0.5)] * 3)
        t.glow = 0.0
    return t


def old_tv(s=1.0):
    t = Thing().colour(lin(64, 62, 60))
    w, h = 0.30 * s, 0.44 * s
    t.box((-w, 0, 0.0), (w, h, 0.14 * s), "plastic")
    t.box((-w * 0.7, 0.03, -0.24 * s), (w * 0.7, h * 0.86, 0.0), "plastic", skip="n")
    t.colour(lin(44, 58, 60)).quad((-w + 0.03, 0.09 * s, 0.142 * s), (w - 0.03, 0.09 * s, 0.142 * s), (w - 0.03, h - 0.03, 0.142 * s), (-w + 0.03, h - 0.03, 0.142 * s), "metal")
    for i in range(3):
        t.colour(WHITE).box((w - 0.05 - i * 0.05, 0.025 * s, 0.14 * s), (w - 0.025 - i * 0.05, 0.05 * s, 0.15 * s), "steel", skip="f")
    return t


def radio(paint):
    t = Thing().colour(paint)
    t.box((-0.27, 0, -0.07), (0.27, 0.24, 0.07), "plastic")
    for x in (-0.165, 0.165):
        d = Thing().colour(BLACK)
        d.lathe([(0.085, 0.0), (0.085, 0.012), (0.05, 0.004), (0.0, 0.012)], 12, "rubber")
        t.add(d, (x, 0.11, 0.068), 0, 90)
    t.colour(WHITE).box((-0.06, 0.05, 0.07), (0.06, 0.13, 0.078), "steel", skip="f")
    t.colour(BLACK).box((-0.10, 0.17, 0.07), (0.10, 0.21, 0.076), "dark", skip="f")
    t.colour(WHITE).bar((-0.2, 0.29, 0), (0.2, 0.29, 0), 0.02, "steel")
    for x in (-0.2, 0.2):
        t.bar((x, 0.23, 0), (x, 0.295, 0), 0.02, "steel")
    return t


def amp(s=1.0, paint=BLACK):
    t = Thing().colour(paint)
    t.box((-0.28 * s, 0, -0.14 * s), (0.28 * s, 0.50 * s, 0.14 * s), "plastic", skip="b")
    t.colour(lin(74, 66, 54)).box((-0.25 * s, 0.03 * s, 0.14 * s), (0.25 * s, 0.38 * s, 0.146 * s), "peg", skip="f")
    t.colour(lin(196, 160, 84)).box((-0.25 * s, 0.40 * s, 0.14 * s), (0.25 * s, 0.47 * s, 0.150 * s), "metal", skip="f")
    for i in range(5):
        t.colour(BLACK).box(((-0.20 + i * 0.09) * s, 0.42 * s, 0.15 * s), ((-0.17 + i * 0.09) * s, 0.45 * s, 0.172 * s), "plastic", skip="f")
    return t


def camera():
    t = Thing().colour(BLACK)
    t.box((-0.07, 0, -0.03), (0.07, 0.085, 0.03), "plastic").box((-0.025, 0.085, -0.02), (0.025, 0.115, 0.03), "plastic", skip="b")
    d = Thing().colour(GREY)
    d.lathe([(0.036, 0.0), (0.036, 0.05), (0.028, 0.05), (0.0, 0.035)], 8, "metal")
    return t.add(d, (0, 0.042, 0.03), 0, 90)


def bicycle(paint):
    """Side on, facing +x, wheels on y = 0, flat along z = 0."""
    t = Thing()
    for x in (-0.52, 0.52):
        ring = Thing().colour(BLACK)
        ring.lathe([(0.315, -0.02), (0.34, 0.0), (0.315, 0.02), (0.295, 0.0), (0.315, -0.02)], 16, "rubber")
        t.add(ring, (x, 0.34, 0), 0, 90)
        for i in range(4):
            a = i * PI / 4
            t.colour(WHITE).bar((x - 0.30 * math.cos(a), 0.34 - 0.30 * math.sin(a), 0), (x + 0.30 * math.cos(a), 0.34 + 0.30 * math.sin(a), 0), 0.006, "steel", sides=3)
    t.colour(paint)
    for a, b in (((-0.52, 0.34), (-0.08, 0.30)), ((-0.08, 0.30), (-0.20, 0.80)), ((-0.18, 0.74), (0.36, 0.78)), ((-0.08, 0.30), (0.38, 0.72)), ((-0.52, 0.34), (-0.18, 0.74)), ((0.36, 0.84), (0.52, 0.34))):
        t.bar((*a, 0), (*b, 0), 0.032, "metal", sides=5)
    t.colour(BLACK).box((-0.32, 0.86, -0.06), (-0.10, 0.91, 0.06), "rubber").bar((-0.20, 0.80, 0), (-0.21, 0.87, 0), 0.025, "steel")
    t.colour(WHITE).bar((0.36, 0.84, 0), (0.35, 0.95, 0), 0.025, "steel").bar((0.37, 0.95, -0.22), (0.37, 0.95, 0.22), 0.026, "steel")
    gear = Thing().colour(GREY)
    gear.lathe([(0.0, -0.01), (0.09, -0.01), (0.09, 0.01), (0.0, 0.01)], 10, "steel")
    return t.add(gear, (-0.08, 0.30, 0.03), 0, 90)


def safe():
    t = Thing().colour(lin(46, 58, 54))
    t.box((-0.36, 0.05, 0.0), (0.36, 1.05, 0.62), "metal", skip="b")
    t.box((-0.30, 0.11, 0.62), (0.30, 0.99, 0.66), "metal", skip="f")
    t.colour(lin(196, 160, 84))
    d = Thing().colour(lin(196, 160, 84))
    d.lathe([(0.05, 0.0), (0.05, 0.03), (0.0, 0.035)], 10, "metal")
    t.add(d, (0.05, 0.68, 0.66), 0, 90)
    for i in range(3):
        a = PI / 6 + i * PI / 3 * 2
        t.bar((0.05, 0.46, 0.70), (0.05 + 0.11 * math.cos(a), 0.46 + 0.11 * math.sin(a), 0.70), 0.02, "metal")
    return t


def till():
    """Its keys look at the clerk, behind it (toward -z)."""
    t = Thing().colour(lin(52, 52, 56))
    t.box((-0.20, 0, -0.20), (0.20, 0.11, 0.20), "plastic", skip="b")
    t.slab([(-0.18, 0.18), (0.18, 0.18), (0.18, -0.05), (-0.18, -0.05)], 0.11, 0.24, "plastic", bottom=False)
    t.colour(CREAM).quad((0.16, 0.115, -0.19), (-0.16, 0.115, -0.19), (-0.16, 0.20, -0.055), (0.16, 0.20, -0.055), "peg")
    t.colour(BLACK).box((-0.09, 0.24, 0.05), (0.09, 0.34, 0.09), "plastic", skip="b")
    t.glow = 1.0
    t.colour((0.25, 1.0, 0.55)).quad((-0.075, 0.27, 0.092), (0.075, 0.27, 0.092), (0.075, 0.32, 0.092), (-0.075, 0.32, 0.092), "plastic")
    t.glow = 0.0
    return t


def show_case(wide, rnd):
    """A lit counter with watches, rings and cameras behind its front; back at z = 0."""
    t, d, h = Thing(), 0.62, 1.0
    t.colour(BROWN).box((-wide / 2, 0, 0), (wide / 2, 0.42, d), "wood", skip="b")
    t.box((-wide / 2, 0.42, 0.0), (wide / 2, h, 0.03), "wood", skip="n")
    t.glow = 1.0
    t.colour((0.60, 0.36, 0.17)).quad((-wide / 2 + 0.03, 0.42, 0.03), (wide / 2 - 0.03, 0.42, 0.03), (wide / 2 - 0.03, h, 0.03), (-wide / 2 + 0.03, h, 0.03), "plastic")
    t.glow = 0.0
    for x in (-wide / 2, wide / 2 - 0.03):
        t.colour(GREY).box((x, 0.42, 0.03), (x + 0.03, h, d), "plastic")
    t.box((-wide / 2, h, 0.0), (wide / 2, h + 0.03, d), "plastic")
    t.colour(lin(110, 24, 32)).box((-wide / 2 + 0.03, 0.42, 0.03), (wide / 2 - 0.03, 0.44, d - 0.02), "plastic", skip="b")
    t.box((-wide / 2 + 0.03, 0.70, 0.03), (wide / 2 - 0.03, 0.715, d - 0.22), "plastic")
    t.glow = 1.0
    t.colour((1.0, 0.86, 0.60)).box((-wide / 2 + 0.05, h - 0.03, d - 0.06), (wide / 2 - 0.05, h - 0.005, d - 0.03), "plastic", skip="t")
    t.glow = 0.0
    gold = lin(232, 178, 62)
    x = -wide / 2 + 0.14
    while x < wide / 2 - 0.1:
        k = rnd.random()
        if k < 0.35:
            t.add(camera(), (x, 0.44, d - 0.18), rnd.uniform(-20, 20))
        elif k < 0.75:  # a watch on its cushion
            t.colour(CREAM).box((x - 0.035, 0.44, d - 0.20), (x + 0.035, 0.50, d - 0.11), "plastic", skip="b")
            t.colour(gold if rnd.random() < 0.6 else WHITE).box((x - 0.037, 0.485, d - 0.175), (x + 0.037, 0.508, d - 0.135), "metal")
            t.lathe([(0.026, 0.505), (0.026, 0.516), (0.0, 0.516)], 8, "metal", centre=(x, 0, d - 0.155))
        else:  # a chain on a bust
            t.colour(BLACK).slab([(x - 0.06, d - 0.12), (x + 0.06, d - 0.12), (x + 0.03, d - 0.20), (x - 0.03, d - 0.20)], 0.44, 0.60, "plastic", bottom=False)
            for a, b in (((-0.045, 0.59), (0.0, 0.50)), ((0.0, 0.50), (0.045, 0.59))):
                t.colour(gold).bar((x + a[0], a[1], d - 0.115), (x + b[0], b[1], d - 0.115), 0.014, "metal", sides=3)
        if rnd.random() < 0.8:
            t.colour(rnd.choice((gold, WHITE))).lathe([(0.02, 0.715), (0.02, 0.745), (0.0, 0.75)], 6, "metal", centre=(x + 0.03, 0, d - 0.30))
        x += 0.17
    return t


def glass_bottle(paint, h=0.30):
    t = Thing().colour(paint)
    t.lathe([(0.036, 0.0), (0.037, h * 0.58), (0.014, h * 0.76), (0.012, h)], 5, "plastic")
    t.colour(CREAM).quad((-0.026, h * 0.14, 0.038), (0.026, h * 0.14, 0.038), (0.026, h * 0.46, 0.038), (-0.026, h * 0.46, 0.038), "plastic")
    return t


GLASS = (lin(28, 70, 40), lin(110, 58, 18), lin(200, 208, 206), lin(120, 18, 22), lin(190, 128, 34), lin(30, 60, 110))


def used_goods(t, x0, x1, y, room, deep, rnd):
    x = x0
    while x < x1 - 0.36:
        k, w = rnd.random(), 0.40
        if k < 0.26 and room > 0.36:
            w = 0.66
            make = lambda: t.add(old_tv(min(1.0, room / 0.46)), (x + 0.32, y, deep - 0.18), rnd.uniform(-7, 7))
        elif k < 0.48:
            w = 0.60
            make = lambda: t.add(radio(rnd.choice((BLACK, RED, GREY, TEAL))), (x + 0.29, y, deep - 0.14), rnd.uniform(-7, 7))
        elif k < 0.62 and room > 0.36:
            w = 0.55
            make = lambda: t.add(amp(min(0.9, room / 0.52), rnd.choice((BLACK, BROWN))), (x + 0.26, y, deep - 0.17), rnd.uniform(-5, 5))
        elif k < 0.74:
            w = 0.54
            make = lambda: t.add(toolbox(rnd.choice((RED, BLUE, GREEN, YELLOW))), (x + 0.26, y, deep - 0.16), rnd.uniform(-7, 7))
        elif k < 0.86:
            make = lambda: [t.add(camera(), (x + 0.09 + i * 0.18, y, deep - 0.1), rnd.uniform(-25, 25)) for i in range(2)]
        else:
            make = lambda: t.add(carton(0.36, min(0.26, room), 0.30, rnd.randrange(8)), (x + 0.2, y, deep - 0.2), rnd.uniform(-6, 6))
        if x + w <= x1 + 0.02:  # nothing hangs over the end
            make()
            x += w


def groceries(t, x0, x1, y, room, deep, rnd):
    x = x0
    while x < x1 - 0.12:
        k, n = rnd.random(), rnd.randint(3, 5)
        if k < 0.26:  # a row of the same bottle
            c, h = rnd.choice(GLASS), min(room, rnd.choice((0.27, 0.31)))
            for i in range(n):
                if x < x1 - 0.06:
                    t.add(glass_bottle(c, h), (x + 0.05, y, deep - 0.08), rnd.uniform(-12, 12)); x += 0.092
        elif k < 0.46:
            m = rnd.randrange(8)
            for i in range(n):
                if x < x1 - 0.06:
                    t.add(can(GREY, 0.042, 0.12, m, 6), (x + 0.055, y, deep - 0.08), rnd.uniform(-20, 20)); x += 0.10
        else:  # boxes of the same make
            m, w, h = rnd.randrange(8), rnd.uniform(0.17, 0.25), min(room, rnd.uniform(0.2, 0.32))
            for i in range(n - 1):
                if x < x1 - w:
                    t.add(carton(w - 0.01, h, 0.16, m), (x + w / 2, y, deep - 0.12), rnd.uniform(-3, 3)); x += w
        x += 0.03


def gondola(long, high, wide, boards, goods, seed, frame=CREAM):
    """A shelf you walk round, along z, goods on both sides."""
    t, rnd = Thing(), random.Random(seed)
    one = []
    for side in (0, 1):
        h = Thing()
        h.colour(frame).box((-long / 2, 0.0, 0.0), (long / 2, 0.12, wide / 2 - 0.02), "plastic", skip="bf")
        peg_wall(h, -long / 2, 0.12, long / 2, high, 0.012)
        for i in range(boards):
            y = 0.14 + (high - 0.42) * i / (boards - 1)
            deep = wide / 2 * (1.0 if i == 0 else 0.86)
            h.colour(frame).box((-long / 2, y - 0.025, 0.012), (long / 2, y, deep), "plastic", skip="f")
            goods(h, -long / 2 + 0.05, long / 2 - 0.05, y, (high - 0.42) / (boards - 1) - 0.05, deep - 0.02, rnd)
        t.add(h, (0, 0, 0), 90 if side == 0 else -90)
    for z in (-long / 2 - 0.03, long / 2):
        t.colour(frame).box((-0.03, 0, z), (0.03, high + 0.03, z + 0.03), "plastic", skip="b")
        t.box((-wide / 2 + 0.03, 0, z), (wide / 2 - 0.03, 0.16, z + 0.03), "plastic", skip="b")
    t.box((-0.03, high, -long / 2), (0.03, high + 0.03, long / 2), "plastic")
    return t


def fridge(n, seed):
    """Drinks fridges side by side, back at z = 0: bright inside, their doors left off."""
    t, rnd = Thing(), random.Random(seed)
    w, h, d = 0.72, 2.05, 0.66
    for i in range(n):
        x = (i - (n - 1) / 2) * w
        t.colour(lin(210, 214, 216))
        for lo, hi in (((x - w / 2, 0.0), (x - w / 2 + 0.05, h)), ((x + w / 2 - 0.05, 0.0), (x + w / 2, h)), ((x - w / 2 + 0.05, h - 0.26), (x + w / 2 - 0.05, h)), ((x - w / 2 + 0.05, 0.0), (x + w / 2 - 0.05, 0.22))):
            t.box((lo[0], lo[1], 0.0), (hi[0], hi[1], d), "plastic", skip="fb")
        t.glow = 1.0
        t.colour((0.80, 0.93, 1.0)).quad((x - w / 2 + 0.05, 0.22, 0.24), (x + w / 2 - 0.05, 0.22, 0.24), (x + w / 2 - 0.05, h - 0.26, 0.24), (x - w / 2 + 0.05, h - 0.26, 0.24), "plastic")
        t.colour((1.0, 1.0, 1.0)).quad((x - w / 2 + 0.06, h - 0.23, d + 0.004), (x + w / 2 - 0.06, h - 0.23, d + 0.004), (x + w / 2 - 0.06, h - 0.03, d + 0.004), (x - w / 2 + 0.06, h - 0.03, d + 0.004), "label", u0=(i * 3 + seed) % 8 * 0.32, v0=0.3, v1=0.64)
        t.glow = 0.0
        for k in range(4):
            y = 0.24 + k * 0.385
            t.colour(GREY).box((x - w / 2 + 0.05, y - 0.02, 0.25), (x + w / 2 - 0.05, y, d - 0.06), "steel", skip="f")
            c, tall = rnd.choice(GLASS), rnd.random() < 0.55
            for j in range(6):
                q = x - w / 2 + 0.11 + j * 0.10
                t.add(glass_bottle(c, 0.28) if tall else can(GREY, 0.042, 0.15, (i * 5 + k * 3) % 8, 6), (q, y, d - 0.13), j * 40)
        t.colour(BLACK).box((x + w / 2 - 0.045, 0.9, d), (x + w / 2 - 0.02, 1.35, d + 0.035), "plastic", skip="f")
    t.colour(lin(210, 214, 216)).slab([(-n * w / 2, d), (n * w / 2, d), (n * w / 2, 0), (-n * w / 2, 0)], h - 0.01, h, "plastic", bottom=False, sides=False)
    return t


# ------------------------------------------------------------------ whole rooms

def tiles(t, x0, z0, x1, z1, a, b, size=1.2):
    nx, nz = round((x1 - x0) / size), round((z1 - z0) / size)
    for i in range(nx):
        for k in range(nz):
            xa, xb, za, zb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx, z0 + (z1 - z0) * k / nz, z0 + (z1 - z0) * (k + 1) / nz
            t.colour(a if (i + k) % 2 else b).slab([(xa, zb), (xb, zb), (xb, za), (xa, za)], 0.0, 0.010, "plastic", bottom=False, sides=False)


def ceiling(t, x0, z0, x1, z1, y):
    t.colour(lin(250, 247, 238)).slab([(x0, z1), (x1, z1), (x1, z0), (x0, z0)], y, y + 0.02, "plastic", top=False, sides=False)
    for i in range(1, 11):  # the rails its boards lie on
        x = x0 + (x1 - x0) * i / 11
        t.colour(lin(196, 193, 184)).slab([(x - 0.02, z1), (x + 0.02, z1), (x + 0.02, z0), (x - 0.02, z0)], y - 0.008, y, "plastic", top=False, sides=False)
    for k in range(1, 8):
        z = z0 + (z1 - z0) * k / 8
        t.slab([(x0, z + 0.02), (x1, z + 0.02), (x1, z - 0.02), (x0, z - 0.02)], y - 0.006, y, "plastic", top=False, sides=False)


def garage():
    """Both speed shops: 22 x 16 m, back wall at z = -7.77, floor at 0. Free: the lift (x -6.4 to -2.0), the
    red cabinet at x = 4.5, the mechanic at (6.2, -4.5) and the way in."""
    t = Thing("garage", 21500, ground=0.0)
    back = -7.75
    t.add(shelves(2.6, 2.35, 0.50, 5, BLUE, parts, 3), (-9.2, 0, back))
    t.add(tyre_rack(6, 2.7), (-6.2, 0.35, back))
    t.add(bench(3.6, 5), (-1.9, 0, back))
    t.add(pegboard(3.4, 1.0, 7), (-1.9, 1.25, back))
    t.add(drum(BLUE), (0.62, 0, back + 0.42)).add(drum(RED), (1.32, 0, back + 0.40), 70).add(drum(BLACK), (0.98, 0, back + 1.0), 140)
    t.add(exhaust(1), (1.6, 2.35, back)).add(exhaust(-1), (1.5, 1.95, back)).add(exhaust(1), (1.7, 1.55, back))
    t.add(compressor(), (8.0, 0, back + 0.55), 180)
    t.add(tyre_stack(5, 11), (9.9, 0, -5.9)).add(tyre_stack(4, 12), (9.95, 0, -5.1)).add(tyre_stack(3, 13), (9.2, 0, -6.6))
    t.add(shelves(2.4, 2.1, 0.48, 4, ORANGE, parts, 9), (10.72, 0, -2.6), -90)
    t.add(engine_on_stand(), (2.9, 0, -5.4), 25)
    t.add(jack(), (-0.4, 0, -4.9), 200)
    t.add(extinguisher(), (-10.68, 0.95, -4.6), 90)
    t.add(wall_shelf(1.7, 33), (8.0, 1.55, back)).add(wall_shelf(1.7, 34), (8.0, 2.05, back))
    t.add(tyre_rack(6, 2.7), (-6.2, 2.45, back))
    t.add(clock(), (-1.9, 2.75, back))
    tiles(t, -10.77, -7.77, 10.77, -4.17, lin(208, 206, 198), lin(40, 42, 46), 0.6)
    t.add(lockers(5), (-10.75, 0, -1.9), 90)
    t.add(paint_lines(-6.9, -3.9, -1.5, 3.0)).add(paint_lines(1.2, -3.9, 5.6, 3.0))
    for x in (-7.0, 0.0, 7.0):
        t.add(lamp(2.2), (x, 5.10, -4.2))
    return t


def service_bay():
    """The Service Bay and the other pit stops: 15 x 9 m, back wall at z = -6.8. Free: the red cabinet at x = 4.5,
    the place before the machine and everything in front of z = -3."""
    t = Thing("service_bay", 18500, ground=0.0)
    back = -6.79
    t.add(tyre_stack(6, 21), (-5.8, 0, -5.4)).add(tyre_stack(5, 22), (-5.8, 0, -3.8)).add(tyre_stack(4, 23), (-6.6, 0, -4.6)).add(tyre_stack(3, 24), (-6.65, 0, -6.1))
    t.add(drum(BLUE), (-4.55, 0, back + 0.42)).add(drum(YELLOW), (-3.86, 0, back + 0.40), 100)
    t.add(vending(), (-2.5, 0, back + 0.03))
    t.add(bench(3.4, 25), (0.95, 0, back))
    t.add(pegboard(3.2, 1.0, 27), (0.95, 1.25, back))
    t.add(compressor(), (6.35, 0, back + 0.50), 180)
    t.add(shelves(2.2, 2.0, 0.46, 4, BLUE, parts, 29), (7.28, 0, -4.3), -90)
    t.add(exhaust(1), (4.6, 2.55, back)).add(exhaust(-1), (4.5, 2.95, back)).add(exhaust(1), (4.7, 3.35, back))
    t.add(wall_shelf(1.5, 31), (6.35, 1.55, back)).add(wall_shelf(1.5, 32), (6.35, 2.05, back))
    t.add(tyre_rack(5, 2.3), (-7.29, 1.75, -4.7), 90)
    t.add(clock(), (-4.2, 2.55, back))
    t.add(jack(), (2.6, 0, -4.4), 215)
    t.add(extinguisher(), (-7.22, 0.95, -2.9), 90)
    t.add(paint_lines(-2.3, -2.6, 2.3, 1.6))
    tiles(t, -7.30, -6.81, 7.30, -3.21, lin(158, 160, 158), lin(58, 60, 64), 0.6)
    for x in (-3.8, 3.8):
        t.add(lamp(2.0), (x, 4.34, -3.6))
    return t


def shop_floor(name, budget, goods, back_wall, frame, floor):
    """The robbable stores: 13 x 10 m, back wall at z = -6.82, door at z = 3. Free: the counter in the middle
    (x -1.9 to 1.9, z -5.7 to -4.7), the clerk behind it, the way to the till and the way in."""
    t = Thing(name, budget, ground=0.0)
    for i, x in enumerate((-3.4, 0.6, 3.8)):
        t.add(gondola(4.7, 1.8, 0.98, 4, goods, 41 + i, frame), (x, 0, -1.2))
    t.add(till(), (0.9, 1.045, -5.2))
    tiles(t, -6.32, -6.82, 6.32, 2.82, *floor)
    ceiling(t, -6.32, -6.82, 6.32, 2.82, 4.08)
    back_wall(t)
    for x in (-5.1, -1.4, 2.2, 5.3):  # over the aisles
        t.add(lamp(1.6), (x, 4.07, -2.2), 90)
    t.add(clock(), (0.0, 3.1, -6.81))
    return t


def pawn_wall(t):
    rnd, back = random.Random(51), -6.81
    paints = (RED, lin(196, 122, 50), BLACK, TEAL, lin(214, 160, 90), CREAM, lin(150, 70, 30), YELLOW)
    for i, x in enumerate((-5.75, -5.2, -4.65, -4.1, -3.55, 3.55, 4.1, 4.65, 5.2, 5.75)):
        t.add(guitar(paints[i % 8], i % 3 != 1), (x, 1.55, back + 0.02), 0, 0, rnd.uniform(-2, 2))
    for s in (-1, 1):
        t.add(show_case(2.7, rnd), (s * 4.4, 0, -5.55))
        t.colour(BROWN).box((s * 4.65 - 1.45, 2.66, back), (s * 4.65 + 1.45, 2.72, back + 0.05), "wood", skip="f")
    t.add(safe(), (1.95, 0, back + 0.02))
    for i, (z, y, w, on) in enumerate(((-3.3, 1.75, 1.15, 0), (-2.0, 1.75, 1.15, None), (-0.7, 1.75, 1.15, 1), (0.6, 1.75, 1.15, None), (-2.65, 2.62, 1.3, None), (-0.2, 2.62, 1.5, 0))):
        t.add(flat_tv(w, on), (6.30, y, z), -90)
    for z, c in ((-2.6, RED), (-0.6, TEAL)):
        t.add(bicycle(c), (-6.10, 1.75, z), 90)
        t.colour(WHITE).bar((-6.32, 2.50, z), (-6.02, 2.50, z), 0.025, "steel")
    t.add(amp(1.25), (5.95, 0, -3.9), -90).add(amp(1.05, BROWN), (5.98, 0.625, -3.9), -86)
    t.add(amp(1.1, BROWN), (-5.95, 0, 1.9), 90).add(radio(BLACK), (0.25 - 1.2, 1.045, -5.2), 180)


def store_wall(t):
    rnd, back = random.Random(61), -6.81
    for y in (1.15, 1.62, 2.09, 2.56):  # the good bottles behind the counter
        for s in (-1, 1):
            t.colour(BROWN).box((s * 4.05 - 2.15, y - 0.035, back), (s * 4.05 + 2.15, y, back + 0.24), "wood", skip="f")
            x = s * 4.05 - 2.05
            while x < s * 4.05 + 2.0:
                c, n, h = rnd.choice(GLASS), rnd.randint(3, 6), rnd.choice((0.27, 0.31, 0.34))
                for i in range(n):
                    if x < s * 4.05 + 2.08:
                        t.add(glass_bottle(c, h), (x, y, back + 0.13), rnd.uniform(-14, 14))
                    x += 0.118
                x += 0.07
    t.add(fridge(5, 1), (6.32, 0, -1.4), -90)
    for i, z in enumerate((-3.0, -2.35)):  # cases of beer by the wall
        for k in range(3 - i):
            t.add(carton(0.42, 0.28, 0.42, (3, 5)[i]), (-5.95, 0.28 * k, z), 90 + rnd.uniform(-5, 5))
    t.add(shelves(2.6, 1.9, 0.36, 5, CREAM, groceries, 63), (-6.32, 0, 0.3), 90)
    for i in range(4):
        t.add(carton(0.20, 0.13, 0.16, i * 2), (-1.45 + i * 0.24, 1.045, -4.92), 0)


def pawn_shop():
    return shop_floor("pawn_shop", 32000, used_goods, pawn_wall, GREY, (lin(62, 78, 66), lin(150, 142, 118)))


def corner_store():
    return shop_floor("corner_store", 32000, groceries, store_wall, CREAM, (lin(196, 192, 180), lin(74, 84, 92)))


def corner_market():
    """The 24/7 Downtown: 16 x 14 m, door at z = 7. Free: the counter on the left by the door (x -6.6 to -3.0, z 4.0
    to 5.0), the clerk between it and the front wall, and the three aisles."""
    t = Thing("corner_market", 42000, ground=0.0)
    for i, x in enumerate((-4.5, -0.5, 3.5)):
        t.add(gondola(6.0, 1.8, 0.98, 4, groceries, 71 + i, CREAM), (x, 0, -1.0))
    t.add(till(), (-5.4, 1.045, 4.5), 180)
    for i in range(4):
        t.add(carton(0.20, 0.13, 0.16, i * 2), (-4.6 + i * 0.24, 1.045, 4.22), 0)
    tiles(t, -7.82, -6.82, 7.82, 6.82, lin(196, 192, 180), lin(74, 104, 84))
    ceiling(t, -7.82, -6.82, 7.82, 6.82, 4.22)
    t.add(fridge(7, 72), (7.82, 0, -1.6), -90)
    for i, x in enumerate((-5.2, -2.4, 0.4, 3.2)):  # bread, tins and boxes along the back
        t.add(shelves(2.7, 1.9, 0.36, 5, CREAM, groceries, 73 + i), (x, 0, -6.82))
    for i, z in enumerate((-4.6, -4.05, -3.5)):  # cases of beer by the left wall
        for k in range(3 - i % 2):
            t.add(carton(0.42, 0.28, 0.42, (3, 5, 3)[i]), (-7.5, 0.28 * k, z), 90 + (3, -4, 2)[i])
    for z in (-3.9, 0.3, 4.4):  # over the aisles
        for x in (-6.2, -2.5, 1.5, 5.6):
            t.add(lamp(1.6), (x, 4.21, z), 90)
    t.add(clock(), (0.0, 3.1, -6.81))
    return t


ALL = [garage, service_bay, pawn_shop, corner_store, corner_market]


# ------------------------------------------------------------------ out of Blender

def to_blender(p, mats):
    verts, polys, nrms, uvs, cols, which = [], [], [], [], [], []
    for (pts, ns, uv, tint, glow, _), sh in zip(p.faces, p.shade()):
        i = len(verts)
        verts += [(q.x, -q.z, q.y) for q in pts]
        polys.append(tuple(range(i, i + len(pts))))
        nrms += [(n.x, -n.z, n.y) for n in ns]
        uvs += uv
        lit = glow > 0.5
        which.append(1 if lit else 0)
        cols += [tuple(c * (1.0 if lit else a) for c in tint) + (1.0,) for a in sh]
    me = bpy.data.meshes.new(p.name)
    me.from_pydata(verts, [], polys)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array(uvs, float).ravel())
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    ca.data.foreach_set("color", np.array(cols, float).ravel())
    me.color_attributes.active_color = ca
    for m in mats:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", which)
    me.polygons.foreach_set("use_smooth", [True] * len(polys))
    me.normals_split_custom_set(nrms)
    me.validate(clean_customdata=False)
    ob = bpy.data.objects.new(p.name, me)
    bpy.context.scene.collection.objects.link(ob)


def main(game):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = [bpy.data.materials.new(n) for n in ("things", "glow")]
    ok = True
    for make in ALL:
        p = make()
        n = p.tris()
        print("%-14s %5d triangles (at most %d)%s" % (p.name, n, p.budget, "" if n <= p.budget else "  TOO MANY"))
        ok = ok and n <= p.budget
        to_blender(p, mats)
    out = os.path.join(game, "assets/props_world/shop_fittings.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_normals=True, export_tangents=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_materials="PLACEHOLDER", export_animations=False)
    tex = os.path.join(game, "assets/textures/shop_fittings")
    os.makedirs(tex, exist_ok=True)
    if "--no-pictures" not in sys.argv:
        for part, a in zip(("albedo", "normal", "orm"), skin.build()):
            kit.save_png(a, os.path.join(tex, part + ".png"))
    print("shop_fittings:", "OK" if ok else "FAIL", out)
    return ok


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    sys.exit(0 if main(args[-1]) else 1)
